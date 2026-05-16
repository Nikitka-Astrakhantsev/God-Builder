-- vscripts/precache_hero_sync.lua

function Precache(context)
    local data = _G.SkillShop_PrecacheData
    if not data then print("[Precache] ERROR: No data!"); return end
    
    local heroUnitName = data.hero_unit_name
    local heroShortName = data.hero_short_name

    print("[Precache] Starting full hero precache for: " .. heroUnitName)

    -- 1. Грузим самого юнита (модель, звуки, слоты)
    PrecacheUnitByNameAsync(heroUnitName, function()
        print("[Precache] Core unit resources ready.")
    end)

    -- 2. Явно загружаем ВСЕ СПОСОБНОСТИ героя
    --    Это ключевой шаг, который мы упускали.
    local heroKv = LoadKeyValues("scripts/npc/npc_heroes.txt")
    if heroKv and heroKv[heroUnitName] then
        local abilities = heroKv[heroUnitName].AbilityList
        if abilities then
            for _, abilityName in pairs(abilities) do
                -- Сообщаем клиенту загрузить ресурсы для каждой конкретной способности
                PrecacheResource("ability", abilityName, context)
                print("[Precache] Ability precached: " .. abilityName)
            end
        end
    end

    -- 3. Грузим папку с визуальными эффектами (для всего остального)
    local particle_folder = "particles/units/heroes/hero_" .. heroShortName
    PrecacheResource("particle_folder", particle_folder, context)
    print("[Precache] Particle folder loaded: " .. particle_folder)

    -- 4. Только после всего этого вызываем колбэк о полной готовности
    if data.callback then
        print("[Precache] All resources requested. Calling callback.")
        data.callback()
    end
end