// item_rewards.js
'use strict';

const ItemRewards = (function() {
    // --- Состояния интерфейса ---
    const STATE_CHOICE = 'choice';
    const STATE_FUTURE = 'future';
    const MAX_KITS_IN_REWARD = 5
    const MAX_ITEMS_IN_KIT = 4

    // --- Приватные переменные ---
    let _rewardsPanel = null;
    let _notification = null;
    let _kitSlotsContainer = null;
    let _explainerLabel = null;
    let _currentKits = null;
    let _currentState = STATE_FUTURE;
    let _rewardQueue = [];
    let future_level = -1;

    let pid = null;

    // --- Инициализация ---

    function _initReferences() {
        _rewardsPanel = $('#RewardsPanel');
        _notification = $('#RewardNotification');
        _kitSlotsContainer = $('#KitButtonsContainer');
        _explainerLabel = $('#ExplainerText');
    }

    function _initSubscriptions() {
        GameEvents.Subscribe('item_rewards_new_reward', _onNewReward);
        GameEvents.Subscribe('item_rewards_success', _onGetKitSuccess);
        GameEvents.Subscribe('item_rewards_failed', _onGetKitFailed);
        GameEvents.Subscribe('item_rewards_future_reward', _onFutureRewards);
        GameEvents.Subscribe('item_rewards_bind_registered', function(data) {
            Game.CreateCustomKeyBind('F2', data.command);
        });
        GameEvents.Subscribe('toggle_item_rewards_ui', _toggleUI);
    }

    // --- Обработчики событий ---

    function _onNewReward(data) {
        Game.EmitSound('General.ItemReceived');
        data = _normalizeKitData(data)
        
        if (_currentState === STATE_CHOICE) {
            _rewardQueue.push(data);
        } else {
            _currentState = STATE_CHOICE;
            _currentKits = data || [];
            if (!_rewardsPanel.visible) {
                _notification.visible = true
            }
            _updateExplainerText($.Localize('#ChooseSetPrompt'));
            _renderKits(true);
        }
    }

    function _onGetKitSuccess() {
        if (_rewardQueue.length > 0) {
            _currentKits = _rewardQueue.shift() || [];
            _renderKits(true);
            _updateExplainerText($.Localize('#ChooseSetPrompt'));
        } else {
            _currentKits = null;
            _currentState = STATE_FUTURE;
            _clearKitSlots();
            _requestFutureRewards();
        }
    }

    function _onGetKitFailed() {
        $.Msg('[ItemRewards] Failed to get kit');
    }

    function _onFutureRewards(data) {
        const kits = _normalizeKitData(data.kits)
        future_level = data.lvl || -1

        
        if (_currentState === STATE_FUTURE) {
            _currentKits = kits || [];
            _updateExplainerText($.Localize('#NextLevelPreview') + future_level);
            _renderKits(false);
        }
    }

    // --- Управление UI ---

    function _toggleUI() {
        if (!_rewardsPanel) {
            _initReferences();
        }

        if (_rewardsPanel && _rewardsPanel.visible) {
            _hideUI();
        } else {
            _showUI();
        }
    }

    function _showUI() {
        if (!_rewardsPanel) {
            $.Msg('[ItemRewards] _rewardsPanel is null');
            return;
        }
        _notification.visible = false
        _rewardsPanel.visible = true;
    }

    function _hideUI() {
        if (_rewardsPanel) {
            _rewardsPanel.visible = false;
            if (_currentState == STATE_CHOICE) {
                _notification.visible = true
            }
        }
    }

    function _requestFutureRewards() {
        GameEvents.SendCustomGameEventToServer('request_future_rewards', {player_id: pid});
    }

    // --- Рендеринг ---

    function _renderKits(isClickable) {
        _clearKitSlots();

        if (!_kitSlotsContainer) {
            $.Msg('[ItemRewards] _kitSlotsContainer not found');
            return;
        }
        
        for (let i = 0; i < _currentKits.length; i++) {
            const kitSlot = _kitSlotsContainer.FindChildTraverse('KitSlot' + i);
            if (!kitSlot) continue;

            const kit_items = _currentKits[i]; 
            if (!kit_items || kit_items.length === 0) continue;
            
            _createKitButton(kit_items, i, kitSlot, isClickable);
        }
    }

    function _createKitButton(items, kitIndex, kitSlot, isClickable) {
        const button = $.CreatePanel('Button', kitSlot, 'KitButton_' + kitIndex);
        button.AddClass('KitButton');

        for (let i = 0; i < items.length; i++) {    
            const item = items[i];
            const count = item.count;
            
            const wrapper = $.CreatePanel('Panel', button, 'ItemWrapper_' + kitIndex + '_' + i);
            wrapper.AddClass('ItemImageWrapper');
            
            const itemImage = $.CreatePanel('DOTAItemImage', wrapper, 'ItemImage');
            itemImage.itemname = item.name;
            
            const countLabel = $.CreatePanel('Label', wrapper, 'ItemCount');
            countLabel.AddClass('ItemCount');
            countLabel.text = count.toString();
            
            if (count <= 1) {
                countLabel.visible = false;
            }
        }

        if (isClickable) {
            button.SetPanelEvent('onactivate', () => {
                Game.EmitSound('ui.shop_purchase');
                GameEvents.SendCustomGameEventToServer('try_get_kit', {
                    player_id: pid,
                    kit_number: kitIndex
                });
            });
        }
        else {
            button.enabled = false
        }

        return button;
    }

    function _clearKitSlots() {
        if (!_kitSlotsContainer) return;

        for (let i = 0; i < MAX_KITS_IN_REWARD; i++) {
            const slot = _kitSlotsContainer.FindChildTraverse('KitSlot' + i);
            if (slot) {
                slot.RemoveAndDeleteChildren();
            }
        }
    }

    function _updateExplainerText(text) {
        if (_explainerLabel) {
            _explainerLabel.text = text;
        }
    }

    // --- Вспомогательные функции ---
    function _normalizeKitData(rawData) {
        return Object.values(rawData.kits).map(kit => 
            Object.values(kit.kit)
        );
    }

    // --- Публичный API ---
    return {
        init: function() {
            _initReferences();
            _initSubscriptions();
            pid = Game.GetLocalPlayerID();
            GameEvents.SendCustomGameEventToServer("request_item_rewards_bind", {player_id: pid});
        },

        Toggle: function() {
            _toggleUI();
        },

        Show: function() {
            _showUI();
        },

        Hide: function() {
            _hideUI();
        }
    };
})();

// Автоматическая инициализация при загрузке скрипта
(function() {
    $.Schedule(0.1, function() {
        ItemRewards.init();
    });
})();

// Экспорт для вызова из других скриптов
$.GetContextPanel().ToggleRewardsUI = function() {
    ItemRewards.Toggle();
};