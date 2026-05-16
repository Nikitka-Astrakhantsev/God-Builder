--[[
    level_rewards_server.lua
    Модуль, отвечающий за систему наград за уровень
--]]
-- ============================================================
-- ХАРДКОД, ВЕЛИКИЙ И УЖАСНЫЙ
-- ============================================================
local hardodeData = require('hardcode_rewards')

local HARDCODED_REWARDS_DATA = hardodeData.get_rewards_data()


-- ============================================================
-- КОНСТАНТЫ МОДУЛЯ
-- ============================================================

local MAX_KIT_IN_REWARD = 4
local MAX_ITEMS_IN_KIT = 5
local FUTURE_LEVEL_MAPPING = {
    [0] = 1,
    [1] = 2,
    [2] = 4,
    [3] = 4,
    [4] = 6,
    [5] = 6,
    [6] = 8,
    [7] = 8,
    [8] = 10,
    [9] = 10,
    [10] = 12,
    [11] = 12,
    [12] = 15,
    [13] = 15,
    [14] = 15,
    [15] = 18,
    [16] = 18,
    [17] = 18,
    [18] = 21,
    [19] = 21,
    [20] = 21,
    [21] = 24,
    [22] = 24,
    [23] = 24,
    [24] = 27,
    [25] = 27,
    [26] = 27,
    [27] = 30,
    [28] = 30,
    [29] = 30,
    [30] = 30,
}

-- ============================================================
-- ГЛОБАЛЬНЫЙ ОБЪЕКТ МОДУЛЯ
-- ============================================================

LevelRewardsServer = LevelRewardsServer or {}
LevelRewardsServer.__index = LevelRewardsServer

-- ============================================================
-- 1. ИНИЦИАЛИЗАЦИЯ И ЗАГРУЗКА ДАННЫХ
-- ============================================================

function LevelRewardsServer:Init()
    self.RewardsData = HARDCODED_REWARDS_DATA
    self.PlayerLastRewardLevel = {}
    
    self:RegisterListeners()
end

-- ============================================================
-- 2. РЕГИСТРАЦИЯ СЛУШАТЕЛЕЙ СОБЫТИЙ
-- ============================================================

function LevelRewardsServer:RegisterListeners()
    ListenToGameEvent('dota_player_gained_level', Dynamic_Wrap(self, 'OnPlayerLevelUp'), self)
    ListenToGameEvent('game_rules_state_change', Dynamic_Wrap(self, 'OnGameRulesStateChange'), self)

    CustomGameEventManager:RegisterListener("request_item_rewards_bind", function(_, event)
        local playerID = event.PlayerID or event.player_id
        local command = "toggle_item_rewards_ui" .. tostring(playerID)
        Convars:RegisterCommand(command, function()
            CustomGameEventManager:Send_ServerToPlayer(PlayerResource:GetPlayer(playerID),"toggle_item_rewards_ui",{})
        end, "Toggle item rewards UI for player", 0)
        CustomGameEventManager:Send_ServerToPlayer(PlayerResource:GetPlayer(playerID), "item_rewards_bind_registered", {command=command})
    end)
    
    CustomGameEventManager:RegisterListener("try_get_kit", function(_, event)
        local playerID = event.PlayerID
        local rawKitNumber = event.kit_number or event.player_id
        
        local kitIndex = tonumber(rawKitNumber) + 1
        
        if not playerID then
            print("[LevelRewardsServer] ERROR - Invalid playerID")
            return
        end
        
        if not kitIndex then
            print("[LevelRewardsServer] ERROR - Invalid kit_number: '" .. tostring(rawKitNumber) .. "'")
            return
        end
        
        local player = PlayerResource:GetPlayer(playerID)
        if not player then
            print("[LevelRewardsServer] ERROR - Could not get player for PlayerID=" .. playerID)
            return
        end
        
        local success = self:TryGrantKit(playerID, kitIndex)
        
        if success then
            CustomGameEventManager:Send_ServerToPlayer(player, 'item_rewards_success', {})
        else
            CustomGameEventManager:Send_ServerToPlayer(player, 'item_rewards_failed', {})
        end
    end)
    
    CustomGameEventManager:RegisterListener('request_future_rewards', function(_, event)
        local playerID = event.PlayerID or event.player_id

        if not playerID then
            print("[LevelRewardsServer] ERROR - Invalid playerID for future rewards")
            return
        end
        
        local player = PlayerResource:GetPlayer(playerID)
        if not player then
            print("[LevelRewardsServer] ERROR - Could not get player for PlayerID=" .. playerID)
            return
        end
        
        local reward_index = FUTURE_LEVEL_MAPPING[self.PlayerLastRewardLevel[playerID]]
        if not reward_index then return end
        
        local kits = self:GetRewardKits(reward_index)
        if not kits then return end
        
        CustomGameEventManager:Send_ServerToPlayer(player, 'item_rewards_future_reward', {kits=kits, lvl=reward_index})
    end)
end

-- ============================================================
-- 3. ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ
-- ============================================================

function LevelRewardsServer:GetRewardKits(level)
    local level_key = 'level_' .. tostring(level)
    local levelKits = self.RewardsData[level_key]
    
    if not levelKits then
        print("[LevelRewardsServer] WARNING - No kits found for " .. level_key)
        return nil
    end
    
    return levelKits
end

function LevelRewardsServer:SpendAllSkillpoints(hero)
    if not hero or hero:IsNull() then return end
    
    local points = hero:GetAbilityPoints()
    if points <= 0 then return end
    
    local statAbility = hero:FindAbilityByName("attribute_bonus")
    if statAbility then
        local currentLevel = statAbility:GetLevel()
        local maxLevel = statAbility:GetMaxLevel()
        local levelsToAdd = math.min(points, maxLevel - currentLevel)
        
        for _ = 1, levelsToAdd do
            hero:UpgradeAbility(statAbility)
        end
        
        points = hero:GetAbilityPoints()
    end
    
    if points > 0 then
        local totalStats = points * 2
        hero:ModifyStrength(totalStats)
        hero:ModifyAgility(totalStats)
        hero:ModifyIntellect(totalStats)
        hero:SetAbilityPoints(0)
    end
end

function LevelRewardsServer:_AutoSpendSkillpoints(hero)
    if not hero or hero:IsNull() then return end
    
    self:SpendAllSkillpoints(hero)
    
    local heroRef = hero
    Timers:CreateTimer(0.2, function()
        if heroRef and not heroRef:IsNull() then
            LevelRewardsServer:SpendAllSkillpoints(heroRef)
        end
    end)
end

-- ============================================================
-- 4. ОБРАБОТЧИКИ ИГРОВЫХ СОБЫТИЙ
-- ============================================================

function LevelRewardsServer:OnGameRulesStateChange()
    if GameRules:State_Get() == DOTA_GAMERULES_STATE_PRE_GAME then
        Timers:CreateTimer(4.0, function()
            for playerID = 0, DOTA_MAX_PLAYERS - 1 do
                if PlayerResource:IsValidPlayerID(playerID) then
                    local player = PlayerResource:GetPlayer(playerID)
                    if player then
                        local capturedPlayerID = playerID
                        self:OnPlayerLevelUp({player_id = capturedPlayerID, level = 1})
                    end
                end
            end
        end)
    end
end

function LevelRewardsServer:OnPlayerLevelUp(event)
    local playerID = event.player_id
    local level = event.level
    
    if not PlayerResource:IsValidPlayerID(playerID) then
        print("[LevelRewardsServer] ERROR - Invalid PlayerID=" .. playerID)
        return
    end
    
    local player = PlayerResource:GetPlayer(playerID)
    if not player then
        print("[LevelRewardsServer] ERROR - Could not get player for PlayerID=" .. playerID)
        return
    end
    
    local hero = player:GetAssignedHero()
    if not hero or hero:IsNull() then
        print("[LevelRewardsServer] ERROR - No hero assigned to PlayerID=" .. playerID)
        return
    end
    
    self:_AutoSpendSkillpoints(hero)
    
    local reward = self:GetRewardKits(event.level)
    if not reward then return end
    
    if reward.length > 0 then
        CustomGameEventManager:Send_ServerToPlayer(player, 'item_rewards_new_reward', reward)
    end
end

-- ============================================================
-- 5. ЛОГИКА ВЫДАЧИ НАГРАД
-- ============================================================

function LevelRewardsServer:TryGrantKit(playerID, kitIndex)
    if not PlayerResource:IsValidPlayerID(playerID) then
        print("[LevelRewardsServer] TryGrantKit: FAILED - Invalid PlayerID=" .. playerID)
        return false
    end
    
    local player = PlayerResource:GetPlayer(playerID)
    if not player then
        print("[LevelRewardsServer] TryGrantKit: FAILED - Could not get player object")
        return false
    end
    
    local hero = player:GetAssignedHero()
    if not hero or hero:IsNull() then
        print("[LevelRewardsServer] TryGrantKit: FAILED - No hero assigned")
        return false
    end
    
    local lastRewardLevel = self.PlayerLastRewardLevel[playerID] or 0
    local kitLevel = FUTURE_LEVEL_MAPPING[lastRewardLevel]
    local heroLevel = hero:GetLevel()
    
    if heroLevel < kitLevel then
        print(string.format("[LevelRewardsServer] TryGrantKit: FAILED - Hero level too low (need %d, have %d)", kitLevel, heroLevel))
        return false
    end
    
    local reward = self:GetRewardKits(kitLevel)
    if not reward then return false end
    
    if reward.length == 0 then
        print("[LevelRewardsServer] TryGrantKit: FAILED - No kits available for level " .. kitLevel)
        return false
    end
    
    if kitIndex < 1 or kitIndex > reward.length then
        print(string.format("[LevelRewardsServer] TryGrantKit: FAILED - Kit index %d out of range [1-%d]", kitIndex, reward.length))
        return false
    end
    
    local kit = reward.kits[kitIndex].kit

    if not kit then
        print(string.format("[LevelRewardsServer] TryGrantKit: FAILED - Kit %d is nil", kitIndex))
        return false
    end
    
    local itemsGranted = 0
    for _, itemObj in ipairs(kit) do
        local count = itemObj.count
        local itemName = itemObj.name
        for _= 1, count do
            local item = CreateItem(itemName, hero, hero)
            
            if item then
                item:SetPurchaseTime(0)
                item:SetSellable(false)
                local addResult = hero:AddItem(item)
                
                if addResult then
                    itemsGranted = itemsGranted + 1
                else
                    print(string.format("[LevelRewardsServer] TryGrantKit: WARNING - Could not add item '%s' (inventory full?)", itemName))
                end
            else
                print(string.format("[LevelRewardsServer] TryGrantKit: ERROR - Failed to create item '%s'", itemName))
                return false
            end
        end
    end
    
    self.PlayerLastRewardLevel[playerID] = kitLevel
    
    return true
end