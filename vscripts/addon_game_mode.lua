--[[
    addon_game_mode.lua
    Точка входа для серверной логики кастомной игры.
--]]


if CAddonTemplateGameMode == nil then
    CAddonTemplateGameMode = class({})
end


function Precache(context)
    
end



-- 3. Функция Activate()
--    Вызывается движком, когда игра активируется, и все игроки подключились.
--    Это идеальное место для инициализации логики игрового режима.
function Activate()
    GameRules.AddonTemplate = CAddonTemplateGameMode()
    GameRules.AddonTemplate:InitGameMode()
end

-- 4. Основной класс игрового режима и его методы
function CAddonTemplateGameMode:InitGameMode()
    print(">>> МОЯ КАСТОМНАЯ ИГРА ЗАПУЩЕНА! <<<")

    GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_GOODGUYS, 3)
    GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_BADGUYS, 3)
    GameRules:SetHeroRespawnEnabled(true)
    -- GameRules:SetWhiteListEnabled(true)

    -- Модули
    require("skill_shop_server")
    SkillShopServer:Init()
    require("level_rewards_server")
    LevelRewardsServer:Init()
    GameRules:GetGameModeEntity():SetModifyGoldFilter(function(_, event)
        event.gold = event.gold * 2.6
        return true
    end, self)
    GameRules:GetGameModeEntity():SetModifyExperienceFilter(function(_, event)
        event.gold = event.experience * 2.6
        return true
    end, self)
    GameRules:GetGameModeEntity():SetBountyRuneSpawnInterval(60*3)
    GameRules:GetGameModeEntity():SetUseDefaultDOTARuneSpawnLogic(true)
    GameRules:GetGameModeEntity():SetFreeCourierModeEnabled(true)

end
 