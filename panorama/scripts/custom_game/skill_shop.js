"use strict";

// Главный объект интерфейса SkillShop
const SkillShop = (function() {
    // --- Приватные переменные ---
    let _panel = null;
    let _buildSlotsContainer = null;
    let _selectedHeroPanel = null;
    let _selectedHeroSlotsContainer = null;
    let _panelTop = null;
    let _searchPanel = null
    let _heroButtons = null;

    
    let _currentHero = null;
    let _playerBuildData = [];
    let displayNameToButtonMap = {}

    // Переменные для drag'n'drop
    let _ghostContainer = null;
    let _isDragging = false;
    const DRAG_THRESHOLD = 5;
    let ghost_scaleX = null;
    let ghost_scaleY = null;
    const GHOST_OFFSET_X = 10;
    const GHOST_OFFSET_Y = 10;
    let _dragTickHandler = null
    let _dragStartX = 0;
    let _dragStartY = 0;

    // Переменные для цен
    let _normalSkillPriceLabel = null;
    let _ultimateSkillPriceLabel = null;
    let pid = null;
    const MAX_ABILITY_SLOTS = 6

    // --- Инициализация ---
    function init() {
        _panel = $.GetContextPanel();
        _buildSlotsContainer = $('#BuildSlotsContainer');
        _panelTop = $('#CenterGroup');
        _selectedHeroPanel = $('#SelectedHeroPanel');
        _selectedHeroSlotsContainer = $('#SelectedHeroSlotsContainer');
        _normalSkillPriceLabel = $('#NormalSkillPrice');
        _ultimateSkillPriceLabel = $('#UltimateSkillPrice');
        _searchPanel = $('#SearchEntry')
        _heroButtons = $("#HeroGridContainer").FindChildrenWithClassTraverse("HeroButton");

        pid = Game.GetLocalPlayerID();
        
        if (!_panel || !_buildSlotsContainer || !_selectedHeroPanel || !_selectedHeroSlotsContainer) {
            $.Msg('[SkillShop] UI elements not found, retrying in 0.5s');
            $.Schedule(0.5, init);
            return;
        }

        $.Schedule(0.1, function() {
            _panel.visible = false;
            _selectedHeroPanel.visible = false;
            $.Msg('[SkillShop] Initialized and hidden');
        });
        
        subscribeToServerEvents();
        GameEvents.SendCustomGameEventToServer("request_skill_shop_bind", {player_id: pid});

        
        BuildHeroButtonMap()
    }

    function BuildHeroButtonMap() {
        const internalToDisplayName = {
            "abaddon" : "abaddon",
            "abyssal_underlord" : "underlord",
            "alchemist" : "alchemist",
            "ancient_apparition" : "ancient apparition",
            "antimage" : "antimage",
            "arc_warden" : "arc warden",
            "axe" : "axe",
            "bane" : "bane",
            "batrider" : "batrider",
            "beastmaster" : "beastmaster",
            "bloodseeker" : "bloodseeker",
            "bounty_hunter" : "bounty hunter",
            "brewmaster" : "brewmaster",
            "bristleback" : "bristleback",
            "broodmother" : "broodmother",
            "centaur" : "centaur",
            "chaos_knight" : "chaos knight",
            "chen" : "chen",
            "clinkz" : "clinkz",
            "crystal_maiden" : "crystal maiden",
            "dark_seer" : "dark_seer",
            "dark_willow" : "dark willow",
            "dawnbreaker" : "dawnbreaker",
            "dazzle" : "dazzle",
            "death_prophet" : "death prophet",
            "disruptor" : "disruptor",
            "doom_bringer" : "doom",
            "dragon_knight" : "dragon knight",
            "drow_ranger" : "drow ranger",
            "earth_spirit" : "earth spirit",
            "earthshaker" : "earthshaker",
            "elder_titan" : "elder titan",
            "ember_spirit" : "ember spirit",
            "enchantress" : "enchantress",
            "enigma" : "enigma",
            "faceless_void" : "faceless void",
            "furion" : "natures prophet",
            "grimstroke" : "grimstroke",
            "gyrocopter" : "gyrocopter",
            "hoodwink" : "hoodwink",
            "huskar" : "huskar",
            "invoker" : "invoker",
            "jakiro" : "jakiro",
            "juggernaut" : "juggernaut",
            "keeper_of_the_light" : "keeper of the light",
            "kez" : "kez",
            "kunkka" : "kunkka",
            "largo" : "largo",
            "legion_commander" : "legion commander",
            "leshrac" : "leshrac",
            "lich" : "lich",
            "life_stealer" : "life stealer",
            "lina" : "lina",
            "lion" : "lion",
            "lone_druid" : "lone druid",
            "luna" : "luna",
            "lycan" : "lycan",
            "magnataur" : "magnus",
            "marci" : "marci",
            "mars" : "mars",
            "medusa" : "medusa",
            "meepo" : "meepo",
            "mirana" : "mirana",
            "monkey_king" : "monkey king",
            "morphling" : "morphling",
            "muerta" : "muerta",
            "naga_siren" : "naga siren",
            "necrolyte" : "necrophos",
            "nevermore" : "shadow fiend",
            "night_stalker" : "night stalker",
            "nyx_assassin" : "nyx assassin",
            "obsidian_destroyer" : "obsidian destroyer",
            "ogre_magi" : "ogre magi",
            "omniknight" : "omniknight",
            "oracle" : "oracle",
            "pangolier" : "pangolier",
            "phantom_assassin" : "phantom assassin",
            "phantom_lancer" : "phantom lancer",
            "phoenix" : "phoenix",
            "primal_beast" : "primal beast",
            "puck" : "puck",
            "pudge" : "pudge",
            "pugna" : "pugna",
            "queenofpain" : "queen of pain",
            "rattletrap" : "clockwerk",
            "razor" : "razor",
            "riki" : "riki",
            "ringmaster" : "ringmaster",
            "rubick" : "rubick",
            "sand_king" : "sand king",
            "shadow_demon" : "shadow demon",
            "shadow_shaman" : "shadow shaman",
            "shredder" : "timbersaw",
            "silencer" : "silencer",
            "skeleton_king" : "wraith king",
            "skywrath_mage" : "skywrath mage",
            "slardar" : "slardar",
            "slark" : "slark",
            "snapfire" : "snapfire",
            "sniper" : "sniper",
            "spectre" : "spectre",
            "spirit_breaker" : "spirit breaker",
            "storm_spirit" : "storm spirit",
            "sven" : "sven",
            "techies" : "techies",
            "templar_assassin" : "templar assassin",
            "terrorblade" : "terrorblade",
            "tidehunter" : "tidehunter",
            "tinker" : "tinker",
            "tiny" : "tiny",
            "treant" : "treant protector",
            "troll_warlord" : "troll warlord",
            "tusk" : "tusk",
            "undying" : "undying",
            "ursa" : "ursa",
            "vengefulspirit" : "vengeful spirit",
            "venomancer" : "venomancer",
            "viper" : "viper",
            "visage" : "visage",
            "void_spirit" : "void spirit",
            "warlock" : "warlock",
            "weaver" : "weaver",
            "windrunner" : "windrunner",
            "winter_wyvern" : "winter wyvern",
            "wisp" : "io",
            "witch_doctor" : "witch doctor",
            "zuus": "zeus"
        }
        for (let i = 0; i < _heroButtons.length; i++) {
            const button = _heroButtons[i]
            const internalName = button.id.replace("grid_button_", "");
            const displayName = internalToDisplayName[internalName];

            if (displayName) {
                displayNameToButtonMap[displayName.toLowerCase()] = button;
            }
        }
    }

    function OnSearchTextChanged() {
        const searchText = _searchPanel.text.toLowerCase().trim();
        let currentSearchResults = [];
        if (searchText === "") {
            ClearAllHighlights()
            return;
        }
        for (let displayName in displayNameToButtonMap) {
            if (displayName.includes(searchText)) {
                currentSearchResults.push(displayNameToButtonMap[displayName]);
            }
        }
        const brightLevel = GetBrightLevel(_heroButtons.length, currentSearchResults.length)
        HighlightSearchResults(currentSearchResults, brightLevel);

    }

    function GetBrightLevel(n, k) {
        const ratio = k / n;
        if (ratio <= 0.045) return 4;
        if (ratio <= 0.45) return 3;
        if (ratio <= 0.7) return 2;
        return 1;
    }

    function HighlightSearchResults(buttons, lvl) {
        ClearAllHighlights();
        for (let i = 0; i < buttons.length; i++) {
            let button = buttons[i];
            button.SetHasClass(`BrightLevel${lvl}`, true)
        }
    }

    function ClearAllHighlights() {
        for (let i = 0; i < _heroButtons.length; i++) {
            let button = _heroButtons[i];
            for (let i = 1; i <= 4; i++) {
                button.SetHasClass(`BrightLevel${i}`, false)
            }
        }
    }

    function subscribeToServerEvents() {
        GameEvents.Subscribe('skill_shop_send_build', function(data) {
            const buildArray = Object.values(data.build);
            updatePlayerBuild(buildArray);
            updatePrices(data.normal_cost || 0, data.ultimate_cost || 0);
        });

        GameEvents.Subscribe('skill_shop_operation_success', function(data) {
            const buildArray = Object.values(data.build);
            updatePlayerBuild(buildArray);
            updatePrices(data.normal_cost || 0, data.ultimate_cost || 0);
        });

        GameEvents.Subscribe('skill_shop_send_hero_abilities', function(data) {
            let abilitiesArray = [];
            if (data.abilities) {
                if (Array.isArray(data.abilities)) {
                    abilitiesArray = data.abilities;
                } else {
                    abilitiesArray = Object.values(data.abilities);
                }
            }
            updateSelectedHeroAbilities(abilitiesArray);
        });

        GameEvents.Subscribe('skill_shop_operation_failed', function(data) {
            $.Msg('[SkillShop] Operation failed:', data.reason);
        });

        GameEvents.Subscribe('skill_shop_bind_registered', function(data) {
            Game.CreateCustomKeyBind('F5', data.command);
        });
        
        GameEvents.Subscribe('toggle_skill_shop_ui', toggleVisibility);
    }

    // --- Переключение видимости ---
    function toggleVisibility() {
        if (!_panel) return;
        resetDragState()
        
        _panel.visible = !_panel.visible;
        
        if (_panel.visible) {
            GameEvents.SendCustomGameEventToServer('skill_shop_request_build', {player_id: pid});
        } else {
            _currentHero = null;
            updateSelectedHeroAbilities(null)
        }
    }

    // --- Обновление панели билда игрока ---
    function updatePlayerBuild(buildData) {
        _playerBuildData = buildData;
        clearContainer(_buildSlotsContainer);

        const buildMap = Object.fromEntries(
            (buildData || []).map(ability => [ability.hud_index, ability])
        );
        
        for (let i = 0; i < MAX_ABILITY_SLOTS; i++) {
            const ability = buildMap[i] || null;
            createBuildSlot(ability, i);
        }
    }

    function createGhostIcon(abilityName, x, y) {
        const ghostContainer = $.CreatePanel('Panel', _panel.GetParent(), 'GhostDragContainer');
        ghostContainer.AddClass('GhostDragContainer');
        ghostContainer.style.width = '64px';
        ghostContainer.style.height = '64px';
        ghostContainer.style.opacity = '0.7';
        ghostContainer.hittest = false;
        ghostContainer.style.backgroundColor = '#00000099'; // 40% затемнение
        
        const ghostImage = $.CreatePanel('DOTAAbilityImage', ghostContainer, 'GhostAbilityImage');
        ghostImage.abilityname = abilityName;
        ghostImage.AddClass('GhostAbilityImage');
        
        ghostContainer.style.x = x + 'px';
        ghostContainer.style.y = y + 'px';
        
        return ghostContainer;
    }

    function resetDragState() {
        _dragStartX = 0;
        _dragStartY = 0;
        _isDragging = false;
        if (_dragTickHandler) {
            $.CancelScheduled(_dragTickHandler);
            _dragTickHandler = null;
        }
        if (_ghostContainer) {
            _ghostContainer.visible = false;
            _ghostContainer.DeleteAsync(0);
            _ghostContainer = null;
        }
    }

    function tickDrag() {
        if (!_ghostContainer) {
            _dragTickHandler = null;
            resetDragState()
            return;
        }
        
        const cursorPos = GameUI.GetCursorPosition();
        const currentMouseX = cursorPos[0];
        const currentMouseY = cursorPos[1];

        const tempScaleY = ghost_scaleY ? ghost_scaleY : 1
        const tempScaleX = ghost_scaleX ? ghost_scaleX : 1
        
        const dx = currentMouseX - _dragStartX;
        const dy = currentMouseY - _dragStartY;
        const distance = Math.sqrt(dx * dx + dy * dy);
        
        if (!_isDragging && distance >= DRAG_THRESHOLD) {
            _isDragging = true;
            _ghostContainer.visible = true;
        }
        
        if (_isDragging) {
            _ghostContainer.style.x = (currentMouseX/tempScaleY - 32) + 'px';
            _ghostContainer.style.y = (currentMouseY/tempScaleX - 32) + 'px';
        }
        
        // Продолжаем тикать
        _dragTickHandler = $.Schedule(0.016, tickDrag); // ~60 fps
    }


    // --- Создание одного слота билда ---
    function createBuildSlot(ability, index) {
        const buttonId = `BuildSlot_${index}`;
        const button = $.CreatePanel('Button', _buildSlotsContainer, buttonId);
        button.AddClass('SkillButton');
        
        if (ability) {
            const abilityName = ability.name;
            const upgradePrice = ability.upgrade_price;
            
            const abilityImage = $.CreatePanel('DOTAAbilityImage', button, `BuildAbility_${index}`);
            abilityImage.abilityname = abilityName;
            
            button.SetPanelEvent('onmousedown', (panelId, data) => {
                resetDragState()
                const cursorPos = GameUI.GetCursorPosition();
                _dragStartX = cursorPos[0];
                _dragStartY = cursorPos[1];
                _isDragging = false;
                _ghostContainer = createGhostIcon(abilityName, _dragStartX, _dragStartY);
                if (_ghostContainer) {
                    _ghostContainer.visible = false;
                }
                tickDrag()
            });

            button.SetPanelEvent('onmouseup', (panelId, data) => {
                const cursorPos = GameUI.GetCursorPosition();
                const currentMouseX = cursorPos[0];
                const currentMouseY = cursorPos[1];
                
                if (_isDragging) {
                    // Отладка: сравниваем мышь и госта
                    const ghostX = _ghostContainer ? _ghostContainer.actualxoffset : 0;
                    const ghostY = _ghostContainer ? _ghostContainer.actualyoffset : 0;
                    if (!ghost_scaleY) {
                        ghost_scaleX = (ghostX + 32) / currentMouseX
                        ghost_scaleY = (ghostY + 32) / currentMouseY
                    }
                    $.Msg(`[SkillShop] MOUSE: (${currentMouseX}, ${currentMouseY})`);
                    $.Msg(`[SkillShop] GHOST: (${ghostX}, ${ghostY})`);
                    $.Msg(`[SkillShop] GHOST SCALINGS: (${ghost_scaleX}, ${ghost_scaleY})`);
                    
                    if (currentMouseY > 650*ghost_scaleY) {
                        GameEvents.SendCustomGameEventToServer('skill_shop_sell', {
                            ability: abilityName,
                            player_id: pid
                        });
                    }
                } else {
                    GameEvents.SendCustomGameEventToServer('skill_shop_upgrade', {
                        ability: abilityName,
                        player_id: pid
                    });
                }
                resetDragState();
            });

            if (upgradePrice > 0) {
                const tooltip = $.CreatePanel('Label', _panelTop, `Tooltip_${abilityName}_${index}`);
                tooltip.AddClass('Tooltip');
                tooltip.text = $.Localize('#UpgradeCostLabel') + upgradePrice;
                
                button.SetPanelEvent('onmouseover', () => {
                    tooltip.visible = true;
                });
                
                button.SetPanelEvent('onmouseout', () => {
                    tooltip.visible = false;
                });
            }
        } else {
            button.SetPanelEvent('onactivate', () => {});
            button.SetPanelEvent('oncontextmenu', () => true);
        }
        
        return button;
    }

    // --- Обработчик клика по герою ---
    function onHeroSelected(heroName) {
        if (!_panel.visible) return;
        
        _currentHero = heroName;
        $.Msg(`[SkillShop] Hero selected: ${heroName}`);
        
        GameEvents.SendCustomGameEventToServer('skill_shop_request_hero_abilities', {
            hero: heroName,
            player_id: pid
        });
    }

    // --- Обновление панели способностей выбранного героя ---
    function updateSelectedHeroAbilities(abilities) {
        clearContainer(_selectedHeroSlotsContainer);
        
        if (!abilities || abilities.length === 0) {
            _selectedHeroPanel.visible = false;
            return;
        }
        
        abilities.forEach(abilityName => {
            const button = $.CreatePanel('Button', _selectedHeroSlotsContainer, `Ability_${abilityName}`);
            button.AddClass('SkillButton');
            
            const abilityImage = $.CreatePanel('DOTAAbilityImage', button, `AbilityImage_${abilityName}`);
            abilityImage.abilityname = abilityName;
            
            button.SetPanelEvent('onactivate', () => {
                $.Msg(`[SkillShop] Buy requested: ${abilityName} from hero ${_currentHero}`);
                GameEvents.SendCustomGameEventToServer('skill_shop_buy', {
                    ability: abilityName,
                    player_id: pid
                });
            });
            
            button.SetPanelEvent('oncontextmenu', () => true);
        });

        _selectedHeroPanel.visible = true;
    }

    function updatePrices(normalCost, ultimateCost) {
        if (_normalSkillPriceLabel && normalCost !== undefined) {
            _normalSkillPriceLabel.text = normalCost.toString();
        }
        if (_ultimateSkillPriceLabel && ultimateCost !== undefined) {
            _ultimateSkillPriceLabel.text = ultimateCost.toString();
        }
    }

    // --- Вспомогательная функция: очистка контейнера ---
    function clearContainer(container) {
        if (!container) return;
        container.RemoveAndDeleteChildren();
    }

    // --- Публичный API ---
    return {
        init: init,
        onHeroSelected: onHeroSelected,
        updatePlayerBuild: updatePlayerBuild,
        updateSelectedHeroAbilities: updateSelectedHeroAbilities,
        OnSearchTextChanged: OnSearchTextChanged,
    };
})();

// Автоматическая инициализация при загрузке скрипта
(function() {
    $.Schedule(0.1, function() {
        SkillShop.init();
    });
})();