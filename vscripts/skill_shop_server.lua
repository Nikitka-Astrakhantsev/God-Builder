-- skill_shop_server.lua
-- Модуль для обработки запросов от интерфейса SkillShop
-- Это серверная часть мода для Dota 2 (использует Source 2 / Panorama / Dota 2 Lua API)

require("timers")

-- ============================================================
-- КОНСТАНТЫ И КОНФИГУРАЦИЯ
-- ============================================================
local hardcodedSkillshopData = require("hardcode_skillshop")
local HARDCODED_ABILITIES_DATA = hardcodedSkillshopData.get_abilities_data()
local HARDCODED_HERO_NAMES = hardcodedSkillshopData.get_hero_names()
local HARDCODED_INNATE_ABILITIES = hardcodedSkillshopData.get_innate_abilities()
local HARDCODED_SKIP_ABILITIES = hardcodedSkillshopData.get_skip_abilities()
local HARDCODED_REMOVE_ABILITIES = hardcodedSkillshopData.get_remove_abilities()


local PRICE_CONFIG = {
    normal = {
        buy = { 500, 900, 1600, 2400, 3200 },
        upgrade = { 800, 1300, 1900 }
    },
    ultimate = {
        buy = { 4000, 6000, 10000, 25000 },
        upgrade = { 3500, 6000 }
    }
}

local ABILITY_ACTION = {
    REMOVE = "REMOVE",
    SKIP_SYSTEM = "SKIP",
    KEEP_INNATE = "PROBABLY INNATE",
}

local PLACEHOLDER_ABILITIES = {
    "placeholder_slot_0",
    "placeholder_slot_1",
    "placeholder_slot_2",
    "placeholder_slot_3",
    "placeholder_slot_4",
    "placeholder_slot_5",
}

local MAX_ABILITY_SLOTS = 6
local MAX_ULTIMATE_SLOTS = 4
local HOTKEY_MAP = { [1] = 0, [2] = 1, [3] = 2, [4] = 3, [5] = 4, [6] = 5 }

-- ============================================================
-- ГЛОБАЛЬНЫЙ ОБЪЕКТ МОДУЛЯ
-- ============================================================

SkillShopServer = SkillShopServer or {}
SkillShopServer.__index = SkillShopServer

-- ============================================================
-- 1. ИНИЦИАЛИЗАЦИЯ И ЗАГРУЗКА ДАННЫХ
-- ============================================================

function SkillShopServer:Init()
    print("[SkillShopServer] Init started")
    
    local success = self:LoadAllDataFromKV()
    if not success then
        print("[SkillShopServer] CRITICAL: Failed to load abilities data")
        return
    end
    
    self.DonorCache = {}
    self.playerBuilds = {}
    self.heroesStripped = {}
    self.PlayerBuyLock = {}
    
    self:RegisterListeners()
    
    print("[SkillShopServer] Init complete")
end

function SkillShopServer:LoadAllDataFromKV()
    local kvData = HARDCODED_ABILITIES_DATA
    if not kvData or not kvData.DOTAAbilities then
        print("[SkillShopServer] ERROR: Failed to load abilities_data")
        self.heroData = {}
        return false
    end

    self.heroData = {}
    local heroCount = 0
    local totalAbilities = 0

    for heroName, heroData in pairs(kvData.DOTAAbilities) do
        self.heroData[heroName] = {
            abilities = {},
            abilityTypes = {}
        }
        
        if heroData.abilities then
            for _, abilityName in pairs(heroData.abilities) do
                table.insert(self.heroData[heroName].abilities, abilityName)
                self.heroData[heroName].abilityTypes[abilityName] = "normal"
                totalAbilities = totalAbilities + 1
            end
        end
        
        if heroData.ultimates then
            for _, abilityName in pairs(heroData.ultimates) do
                table.insert(self.heroData[heroName].abilities, abilityName)
                self.heroData[heroName].abilityTypes[abilityName] = "ultimate"
                totalAbilities = totalAbilities + 1
            end
        end
        
        heroCount = heroCount + 1
    end

    print(string.format("[SkillShopServer] Loaded %d heroes, %d abilities", heroCount, totalAbilities))
    return true
end

function SkillShopServer:LoadDonors()
    self.DonorCache = self.DonorCache or {}
    
    for playerId = 0, DOTA_MAX_TEAM_PLAYERS*2 do
        if PlayerResource:IsValidPlayer(playerId) then
            local hero = PlayerResource:GetPlayer(playerId):GetAssignedHero()
            if hero then
                local heroUnitName = hero:GetUnitName()
                local heroShortName = string.match(heroUnitName, "npc_dota_hero_(.+)")
                if heroShortName then
                    self.DonorCache[heroUnitName] = heroShortName
                end
            end
        end
    end
end

-- ============================================================
-- 2. ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ
-- ============================================================

function SkillShopServer:IsPlaceholder(ability)
    if not ability then return false end
    local name = ability:GetAbilityName()
    for _, placeholderName in ipairs(PLACEHOLDER_ABILITIES) do
        if name == placeholderName then
            return true
        end
    end
    return false
end

function SkillShopServer:SendToPlayer(playerId, eventName, data)
    local player = PlayerResource:GetPlayer(playerId)
    if player then
        CustomGameEventManager:Send_ServerToPlayer(player, eventName, data)
    else
        print("[SkillShopServer] ERROR: Invalid player " .. playerId)
    end
end

function SkillShopServer:SendError(playerId, reason)
    self:SendToPlayer(playerId, "skill_shop_operation_failed", { reason = reason })
end

function SkillShopServer:SendSuccess(playerId, buildInfo)
    EmitSoundOnClient("ui.buy", PlayerResource:GetPlayer(playerId))
    local normalPrice, ultimatePrice = self:GetCurrentPrices(playerId)
    self:SendToPlayer(playerId, "skill_shop_operation_success", { build = buildInfo, normal_cost = normalPrice, ultimate_cost = ultimatePrice })
end

function GetTableKeys(tbl)
    local keys = {}
    for k, _ in pairs(tbl) do
        table.insert(keys, k)
    end
    return keys
end

function SkillShopServer:IsUltimate(abilityName)
    local heroShortName = self:ExtractHeroNameFromAbility(abilityName)
    if not heroShortName then return false end

    local heroKey = "npc_dota_hero_" .. heroShortName
    local heroData = self.heroData[heroKey]

    if not heroData or not heroData.abilityTypes then return false end
    return heroData.abilityTypes[abilityName] == "ultimate"
end

function SkillShopServer:ExtractHeroNameFromAbility(abilityName)
    for _, heroName in ipairs(HARDCODED_HERO_NAMES) do
        if string.find(abilityName, "^" .. heroName .. "_") then
            return heroName
        end
    end
    return nil
end

function SkillShopServer:GetOnlyAbilityNames(playerBuild)
    local names = {}
    for _, skillData in ipairs(playerBuild) do
        table.insert(names, skillData.name)
    end
    return names
end

function SkillShopServer:GetAllUpgradePrices(playerBuild)
    local prices = {}
    for _, skillData in ipairs(playerBuild) do
        table.insert(prices, {name = skillData.name, upgrade_price = self:GetAbilityUpgradePrice(skillData.name, skillData.lvl) or 0, hud_index = skillData.hud_index})
    end
    return prices
end

function SkillShopServer:IsAbilityRemovable(ability, abilityName)
    local abilityType = ability:GetAbilityType()

    if abilityType ~= 0 and abilityType ~= 1 then
        return ABILITY_ACTION.SKIP_SYSTEM
    end

    if HARDCODED_REMOVE_ABILITIES[abilityName] then
        return ABILITY_ACTION.REMOVE
    end

    if HARDCODED_INNATE_ABILITIES[abilityName] then
        return ABILITY_ACTION.KEEP_INNATE
    end

    if HARDCODED_SKIP_ABILITIES[abilityName] then
        return ABILITY_ACTION.SKIP_SYSTEM
    end

    local maxLevel = ability:GetMaxLevel()
    if maxLevel > 1 then
        return ABILITY_ACTION.REMOVE
    else
        return ABILITY_ACTION.KEEP_INNATE
    end
end

-- ============================================================
-- 3. УПРАВЛЕНИЕ БИЛДОМ ИГРОКА
-- ============================================================

function SkillShopServer:AddNewAbility(hero, abilityName)
    for i = 0, MAX_ABILITY_SLOTS do
        local ability = hero:GetAbilityByIndex(i)
        if ability and self:IsPlaceholder(ability) then
            local placeholderName = ability:GetAbilityName()
            hero:RemoveAbility(placeholderName)
            
            local addedAbility = hero:AddAbility(abilityName)
            if addedAbility then
                addedAbility:SetAbilityIndex(i)
                return addedAbility, i
            else
                print("[SkillShopServer] ERROR: Failed to add ability " .. abilityName)
                return nil, nil
            end
        end
    end
    
    print("[SkillShopServer] ERROR: No placeholder slot available")
    return nil, nil
end

function SkillShopServer:GetPlayerBuild(playerId)
    if not self.playerBuilds then
        self.playerBuilds = {}
    end
    
    if not self.playerBuilds[playerId] then
        self.playerBuilds[playerId] = {}
        for i = 1, MAX_ABILITY_SLOTS do
            self.playerBuilds[playerId][i] = nil
        end
    end
    
    return self.playerBuilds[playerId]
end

function SkillShopServer:CompactBuild(build)
    local newBuild = {}
    for i = 1, MAX_ABILITY_SLOTS do
        local ability = build[i]
        if ability then
            table.insert(newBuild, ability)
        end
    end
    
    for i = 1, MAX_ABILITY_SLOTS do
        build[i] = newBuild[i]
    end
end

-- ============================================================
-- 4. РАСЧЁТ ЦЕН
-- ============================================================

function SkillShopServer:CountPurchasedAbilitiesByType(playerId)
    local build = self:GetPlayerBuild(playerId)
    local counts = { normal = 0, ultimate = 0 }

    for index, ability in ipairs(build) do
        if ability and ability.name then
            local isUlt = self:IsUltimate(ability.name)
            if isUlt then 
                counts.ultimate = counts.ultimate + 1
            else 
                counts.normal = counts.normal + 1
            end
        end
    end
    return counts
end

function SkillShopServer:GetCurrentPrices(playerId)
    local counts = self:CountPurchasedAbilitiesByType(playerId)
    
    local normalNextIndex = counts.normal + 1
    local ultimateNextIndex = counts.ultimate + 1
    
    local normalPrice = nil
    local ultimatePrice = nil
    
    if normalNextIndex <= #PRICE_CONFIG.normal.buy then
        normalPrice = PRICE_CONFIG.normal.buy[normalNextIndex]
    end
    
    if ultimateNextIndex <= #PRICE_CONFIG.ultimate.buy then
        ultimatePrice = PRICE_CONFIG.ultimate.buy[ultimateNextIndex]
    end
    
    return normalPrice, ultimatePrice
end

function SkillShopServer:GetAbilityBuyPrice(playerId, abilityName)
    local isUlt = self:IsUltimate(abilityName)
    local normalPrice, ultimatePrice = self:GetCurrentPrices(playerId)
    
    return isUlt and ultimatePrice or normalPrice
end

function SkillShopServer:GetAbilityUpgradePrice(abilityName, currentLevel)
    local isUlt = self:IsUltimate(abilityName)
    local priceTable = isUlt and PRICE_CONFIG.ultimate.upgrade or PRICE_CONFIG.normal.upgrade

    local upgradeIndex = currentLevel
    if upgradeIndex > #priceTable then
        return nil
    end
    return priceTable[upgradeIndex]
end

function SkillShopServer:GetOriginalBuyPrice(playerId, abilityName)
    local build = self:GetPlayerBuild(playerId)
    local isUlt = self:IsUltimate(abilityName)

    local countBefore = 0
    for i = 1, MAX_ABILITY_SLOTS do
        if build[i].name == abilityName then return build[i].buyPrice end
    end

    print("[SkillShopServer] GetOriginalBuyPrice ERROR:" .. abilityName .. "not found in player's build!")
    return nil
end

-- ============================================================
-- 5. УДАЛЕНИЕ СПОСОБНОСТЕЙ
-- ============================================================

function SkillShopServer:StripAllHeroAbilities()
    for playerId = 0, DOTA_MAX_TEAM_PLAYERS*2 do
        if PlayerResource:IsValidPlayer(playerId) then
            local hero = PlayerResource:GetPlayer(playerId):GetAssignedHero()
            if hero and not hero:IsNull() then
                self:StripHeroAbilities(hero, playerId)
            end
        end
    end
end

function SkillShopServer:StripHeroAbilities(hero, playerId)
    local heroName = hero:GetUnitName()
    local heroEntIndex = hero:entindex()

    if not self.heroesStripped then
        self.heroesStripped = {}
    end
    if self.heroesStripped[heroEntIndex] then
        return
    end
    self.heroesStripped[heroEntIndex] = true

    local toRemove = {}
    local innateAbilityName = nil
    local abilityCount = hero:GetAbilityCount()

    for i = 0, abilityCount - 1 do
        local ability = hero:GetAbilityByIndex(i)
        if ability and not ability:IsNull() then
            local abilityName = ability:GetAbilityName()
            
            if not ability:IsAttributeBonus() then
                local action = self:IsAbilityRemovable(ability, abilityName)
                
                if action == ABILITY_ACTION.REMOVE then
                    table.insert(toRemove, abilityName)
                elseif action == ABILITY_ACTION.KEEP_INNATE then
                    innateAbilityName = abilityName
                    table.insert(toRemove, abilityName)
                end
            end
        end
    end

    for _, name in ipairs(toRemove) do
        hero:RemoveAbility(name)
    end

    for slot = 0, 5 do
        hero:AddAbility("placeholder_slot_" .. slot)
    end

    hero:RemoveAbility("placeholder_slot_4")
    if innateAbilityName then
        hero:AddAbility(innateAbilityName)
    end

    if playerId and not self.playerBuilds[playerId] then
        self.playerBuilds[playerId] = {}
        for i = 1, MAX_ABILITY_SLOTS do
            self.playerBuilds[playerId][i] = nil
        end
    end

    print("[SkillShopServer] Stripped " .. heroName)
end

-- ============================================================
-- 6. БИЗНЕС-ЛОГИКА МАГАЗИНА
-- ============================================================

function SkillShopServer:GetHeroShopAbilities(heroName)
    if self.heroData and self.heroData[heroName] then
        return self.heroData[heroName].abilities or {}
    end
    return {}
end

function SkillShopServer:TryBuyAbility(playerId, abilityName)
    if self.PlayerBuyLock[playerId] then
        self:SendError(playerId, "#shop_error_already_processing")
        return
    end
    
    self.PlayerBuyLock[playerId] = true

    local hero = PlayerResource:GetPlayer(playerId):GetAssignedHero()
    local build = self:GetPlayerBuild(playerId)

    -- Check free slot
    local freeSlot = nil
    for i = 1, MAX_ABILITY_SLOTS do
        if build[i] == nil then
            freeSlot = i
            break
        end
    end
    
    if not freeSlot then
        self:SendError(playerId, "#shop_error_slots_full")
        self.PlayerBuyLock[playerId] = false
        return
    end

    -- Check duplicate
    for i = 1, MAX_ABILITY_SLOTS do
        if build[i] and build[i].name == abilityName then
            self:SendError(playerId, "#shop_error_already_have")
            self.PlayerBuyLock[playerId] = false
            return
        end
    end
    
    -- Check limits
    local isUlt = self:IsUltimate(abilityName)
    local counts = self:CountPurchasedAbilitiesByType(playerId)
    
    if isUlt and counts.ultimate >= MAX_ULTIMATE_SLOTS then
        self:SendError(playerId, "#shop_error_max_ultimates")
        self.PlayerBuyLock[playerId] = false
        return
    end
    if not isUlt and (#build + 1) >= MAX_ABILITY_SLOTS then
        self:SendError(playerId, "#shop_error_max_normals")
        self.PlayerBuyLock[playerId] = false
        return
    end

    -- Check gold
    local price = self:GetAbilityBuyPrice(playerId, abilityName)
    if not price then
        self:SendError(playerId, "#shop_error_cant_buy_more")
        self.PlayerBuyLock[playerId] = false
        return
    end

    local currentGold = hero:GetGold()
    if currentGold < price then
        self:SendError(playerId, "#shop_error_not_enough_gold")
        self.PlayerBuyLock[playerId] = false
        return
    end

    local abilityHeroName = self:ExtractHeroNameFromAbility(abilityName)
    if not abilityHeroName then
        self:SendError(playerId, "#shop_error_cant_find_hero")
        self.PlayerBuyLock[playerId] = false
        return
    end

    local heroUnitName = "npc_dota_hero_" .. abilityHeroName
    
    local selfRef = self
    local buildRef = build
    local priceRef = price
    local freeSlotRef = freeSlot
    local heroRef = hero
    local abilityNameRef = abilityName
    local playerIdRef = playerId

    local function addAbilityCallback()
        local ability, hudIndex = selfRef:AddNewAbility(heroRef, abilityNameRef)
        if ability then
            heroRef:SpendGold(priceRef, DOTA_ABILITY_BEHAVIOR_NO_TARGET)
            ability:SetLevel(1)
            ability:SetHidden(false)
            ability:SetActivated(true)
            
            buildRef[freeSlotRef] = {name = abilityNameRef, lvl = 1, hud_index = hudIndex, buyPrice = priceRef}
            
            local buildInfo = selfRef:GetAllUpgradePrices(buildRef)
            selfRef:SendSuccess(playerIdRef, buildInfo)
        else
            selfRef:SendError(playerIdRef, "#shop_error_cant_add_ability")
        end
        selfRef.PlayerBuyLock[playerId] = false
    end

    if not self.DonorCache[heroUnitName] then
        local function onResourcesLoaded()
            Timers:CreateTimer(0.3, function()
                addAbilityCallback()
                self.DonorCache[heroUnitName] = true
                _G.SkillShop_PrecacheData = nil
            end)
        end

        _G.SkillShop_PrecacheData = {
            hero_unit_name = heroUnitName,
            hero_short_name = abilityHeroName,
            callback = onResourcesLoaded
        }
        
        local precacheEntity = SpawnEntityFromTableSynchronous("logic_script", {
            vscripts = "precache_hero_async.lua"
        })
        
        if not precacheEntity then
            print("[SkillShopServer] ERROR: Failed to spawn precache entity")
            _G.SkillShop_PrecacheData = nil
            Timers:CreateTimer(0.3, function()
                addAbilityCallback()
            end)
        else
            UTIL_Remove(precacheEntity)
        end
    else
        addAbilityCallback()
    end
end

function SkillShopServer:TryUpgradeAbility(playerId, abilityName)
    local hero = PlayerResource:GetPlayer(playerId):GetAssignedHero()
    local build = self:GetPlayerBuild(playerId)

    local buildEntry = nil
    local slotIndex = nil
    for i = 1, MAX_ABILITY_SLOTS do
        if build[i] and build[i].name == abilityName then
            buildEntry = build[i]
            slotIndex = i
            break
        end
    end
    
    if not buildEntry then
        return false, "#shop_error_ability_not_found"
    end

    local ability = hero:FindAbilityByName(abilityName)
    if not ability then
        return false, "#shop_error_ability_not_found"
    end

    local currentLevel = buildEntry.lvl
    local isUlt = self:IsUltimate(abilityName)
    local maxLevel = isUlt and 3 or 4

    if currentLevel >= maxLevel then
        return false, "#shop_error_max_level"
    end

    local price = self:GetAbilityUpgradePrice(abilityName, currentLevel)
    if not price then
        return false, "#shop_error_max_level"
    end

    local currentGold = hero:GetGold()
    if currentGold < price then
        return false, "#shop_error_not_enough_gold"
    end

    hero:SpendGold(price, DOTA_ABILITY_BEHAVIOR_NO_TARGET)
    
    local newLevel = currentLevel + 1
    ability:SetLevel(newLevel)
    build[slotIndex].lvl = newLevel
    
    return true, nil
end

function SkillShopServer:TrySellAbility(playerId, abilityName)
    local hero = PlayerResource:GetPlayer(playerId):GetAssignedHero()
    local heroName = hero:GetUnitName()
    
    local build = self:GetPlayerBuild(playerId)
    local slot_index = nil
    local slot_lvl = nil
    for i, x in ipairs(build) do
        if x and x.name == abilityName then
            slot_index = i
            slot_lvl = x.lvl
        end
    end

    if not slot_index then
        print("[SkillShopServer] ERROR: Player " .. playerId .. " doesn't have " .. abilityName)
        return
    end

    local ability = hero:FindAbilityByName(abilityName)
    local hudIndex = ability:GetAbilityIndex()
    local buyPrice = self:GetOriginalBuyPrice(playerId, abilityName)
    if not buyPrice then return end

    local totalUpgradeCost = 0
    local currentLevel = ability and slot_lvl or 1
    for level = 1, currentLevel - 1 do
        local upgradePrice = self:GetAbilityUpgradePrice(abilityName, level)
        if upgradePrice then
            totalUpgradeCost = totalUpgradeCost + upgradePrice
        end
    end

    local totalSpent = buyPrice + totalUpgradeCost
    local refund = math.floor(totalSpent * 0.7)

    hero:ModifyGold(refund, true, 0)
    if ability then
        hero:RemoveAbility(abilityName)
        hero:AddAbility("placeholder_slot_" .. hudIndex)
    end

    build[slot_index] = nil
    self:CompactBuild(build)
    
    return true, nil
end

-- ============================================================
-- 7. РЕГИСТРАЦИЯ СОБЫТИЙ
-- ============================================================

function SkillShopServer:RegisterListeners()
    local selfRef = self

    CustomGameEventManager:RegisterListener("request_skill_shop_bind", function(_, event)
        local playerID = event.PlayerID or event.player_id
        local command = "toggle_skill_shop_ui" .. tostring(playerID)
        Convars:RegisterCommand(command, function()
            CustomGameEventManager:Send_ServerToPlayer(PlayerResource:GetPlayer(playerID),"toggle_skill_shop_ui",{})
        end, "Toggle skill shop UI for player", 0)
        CustomGameEventManager:Send_ServerToPlayer(PlayerResource:GetPlayer(playerID), "skill_shop_bind_registered", {command=command})
    end)

    ListenToGameEvent("game_rules_state_change", function()
        local state = GameRules:State_Get()
        if state == DOTA_GAMERULES_STATE_PRE_GAME then
            Timers:CreateTimer(2.5, function()
                selfRef:LoadDonors()
                selfRef:StripAllHeroAbilities()
            end)
        end
        if state == DOTA_GAMERULES_STATE_GAME_IN_PROGRESS then GameRules:SetTimeOfDay(0.25) end
    end, self)

    CustomGameEventManager:RegisterListener("skill_shop_request_build", function(_, event)
        local playerId = event.PlayerID or event.player_id
        local normalPrice, ultimatePrice = self:GetCurrentPrices(playerId)
        local build = self:GetPlayerBuild(playerId)
        local buildInfo = self:GetAllUpgradePrices(build)
        self:SendToPlayer(playerId, "skill_shop_send_build", { build = buildInfo, normal_cost = normalPrice, ultimate_cost = ultimatePrice })
    end)

    CustomGameEventManager:RegisterListener("skill_shop_request_hero_abilities", function(_, event)
        local playerId = event.PlayerID or event.player_id
        local heroName = event.hero
        local abilities = self:GetHeroShopAbilities(heroName)
        self:SendToPlayer(playerId, "skill_shop_send_hero_abilities", { abilities = abilities })
    end)

    CustomGameEventManager:RegisterListener("skill_shop_buy", function(_, event)
        local playerId = event.PlayerID or event.player_id
        local abilityName = event.ability
        self:TryBuyAbility(playerId, abilityName)
    end)

    CustomGameEventManager:RegisterListener("skill_shop_upgrade", function(_, event)
        local playerId = event.PlayerID or event.player_id
        local abilityName = event.ability

        local success, reason = self:TryUpgradeAbility(playerId, abilityName)
        if success then
            local build = self:GetPlayerBuild(playerId)
            local buildInfo = self:GetAllUpgradePrices(build)
            self:SendSuccess(playerId, buildInfo)
        else
            self:SendError(playerId, reason)
        end
    end)

    CustomGameEventManager:RegisterListener("skill_shop_sell", function(_, event)
        local playerId = event.PlayerID or event.player_id
        local abilityName = event.ability

        local success, reason = self:TrySellAbility(playerId, abilityName)
        if success then
            local build = self:GetPlayerBuild(playerId)
            local buildInfo = self:GetAllUpgradePrices(build)
            self:SendSuccess(playerId, buildInfo)
        else
            self:SendError(playerId, reason)
        end
    end)
end