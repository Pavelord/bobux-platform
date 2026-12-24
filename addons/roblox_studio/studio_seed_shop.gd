extends RefCounted

# A creator template made entirely of editable Instances and ordinary Luau.
# No platform currency, hidden native purchase handler or client-owned balance.
static func plan(_options: Dictionary = {}) -> Dictionary:
	var network := "SeedShopNetwork_%d" % Time.get_ticks_usec()
	var actions: Array = [
		{"type": "create_instance", "id": "shop_network", "class": "Folder", "name": network, "parent": "ReplicatedStorage"},
		{"type": "create_instance", "id": "shop_request", "class": "RemoteEvent", "name": "Request", "parent": "action:shop_network"},
		{"type": "create_instance", "id": "shop_state", "class": "RemoteEvent", "name": "State", "parent": "action:shop_network"},
		{"type": "create_script", "name": "SeedShopServer", "parent": "ServerScriptService", "script_type": "Script", "source": SERVER.replace("__NETWORK__", network)},
		{"type": "create_instance", "id": "shop_gui", "class": "ScreenGui", "name": "SeedShop", "parent": "StarterGui", "properties": {"ResetOnSpawn": false}},
		{"type": "create_instance", "id": "shop_panel", "class": "Frame", "name": "Panel", "parent": "action:shop_gui", "properties": {"Size": _size(350, 370), "Position": _position(20, 140), "BackgroundColor3": [0.05, 0.12, 0.10], "Attributes": {"PrefabId": "seed_shop"}}},
	]
	for entry in [
		["Title", "Seed Shop", 12, 8, 326, 32, false],
		["Balance", "Монеты: …", 12, 44, 326, 30, false],
		["Inventory", "Семена: …", 12, 78, 326, 52, false],
		["Status", "Загрузка…", 12, 132, 326, 46, false],
		["BuyCarrot", "Морковь · 10", 12, 184, 326, 38, true],
		["BuyWheat", "Пшеница · 20", 12, 228, 326, 38, true],
		["BuySunflower", "Подсолнух · 30", 12, 272, 326, 38, true],
		["Retry", "Повторить запрос", 12, 320, 326, 34, true],
	]:
		actions.append({"type": "create_instance", "class": "TextButton" if entry[6] else "TextLabel", "name": entry[0], "parent": "action:shop_panel", "properties": {"Text": entry[1], "Position": _position(entry[2], entry[3]), "Size": _size(entry[4], entry[5]), "TextSize": 18, "TextColor3": [0.95, 0.98, 0.95], "BackgroundColor3": [0.12, 0.32, 0.22] if entry[6] else [0.05, 0.12, 0.10], "BorderSizePixel": 0}})
	actions.append({"type": "create_script", "name": "SeedShopClient", "parent": "action:shop_panel", "script_type": "LocalScript", "source": CLIENT.replace("__NETWORK__", network)})
	return {"ok": true, "message": "Добавлен Seed Shop: GUI, два RemoteEvent и редактируемые серверный/клиентский Luau. Для долговременных данных настройте persistence на игровом сервере.", "actions": actions}

static func _size(x: int, y: int) -> Dictionary:
	return {"x": {"scale": 0, "offset": x}, "y": {"scale": 0, "offset": y}}

static func _position(x: int, y: int) -> Dictionary:
	return _size(x, y)

const SERVER := """
local Players = game:GetService('Players')
local network = game:GetService('ReplicatedStorage'):WaitForChild('__NETWORK__')
local request, state = network.Request, network.State
local store = game:GetService('DataStoreService'):GetDataStore('SeedShop_v1')
local prices = {Carrot = 10, Wheat = 20, Sunflower = 30}
local busy, lastRequest = {}, {}
local function profile(old)
    if old == nil then return {schema = 1, revision = 0, coins = 100, inventory = {}, receipts = {}} end
    assert(type(old) == 'table' and old.schema == 1 and type(old.coins) == 'number' and old.coins >= 0
        and type(old.inventory) == 'table' and type(old.receipts) == 'table', 'Invalid saved shop profile')
    return old
end
local function send(player, data, status, id)
    state:FireClient(player, {coins = data.coins, inventory = data.inventory, revision = data.revision, status = status, requestId = id})
end
request.OnServerEvent:Connect(function(player, action, item, id)
    if player == nil or not player:IsA('Player') or player.Parent ~= Players then return end
    if action ~= 'sync' and action ~= 'buy' then return end
    if type(id) ~= 'string' or #id < 1 or #id > 96 then return end
    if action == 'buy' and (type(item) ~= 'string' or prices[item] == nil) then return end
    local user = tostring(player.UserId)
    if busy[user] or (lastRequest[user] and os.clock() - lastRequest[user] < 0.05) then return end
    busy[user], lastRequest[user] = true, os.clock()
    local ok, data, status = pcall(function()
        if action == 'sync' then return profile(store:GetAsync('player_' .. user)), 'ready' end
        local result = store:UpdateAsync('player_' .. user, function(old)
            local value = profile(old)
            for _, receipt in ipairs(value.receipts) do
                if receipt.id == id then
                    assert(receipt.item == item, 'Request ID reused for another item')
                    return value
                end
            end
            local outcome = 'insufficient'
            if value.coins >= prices[item] then
                value.coins -= prices[item]
                value.inventory[item] = (value.inventory[item] or 0) + 1
                outcome = 'purchased'
            end
            value.revision += 1
            table.insert(value.receipts, {id = id, item = item, status = outcome})
            -- Explicit bounded retry history; same-ID retries inside this
            -- window are atomic with the balance and inventory mutation.
            if #value.receipts > 128 then table.remove(value.receipts, 1) end
            return value
        end)
        for _, receipt in ipairs(result.receipts) do
            if receipt.id == id then return result, receipt.status end
        end
        error('Missing committed receipt')
    end)
    busy[user] = nil
    if ok then send(player, data, status, id)
    else
        warn('Seed Shop save failed: ' .. tostring(data))
        state:FireClient(player, {status = 'unavailable', requestId = id})
    end
end)
Players.PlayerRemoving:Connect(function(player) busy[tostring(player.UserId)] = nil; lastRequest[tostring(player.UserId)] = nil end)
"""

const CLIENT := """
local panel = script.Parent
local network = game:GetService('ReplicatedStorage'):WaitForChild('__NETWORK__')
local request, state = network.Request, network.State
local sequence, revision, pending = 0, -1, nil
local session = game:GetService('HttpService'):GenerateGUID(false)
local function send()
    if pending then request:FireServer(pending.action, pending.item, pending.id) end
end
local function begin(action, item)
    if pending then return end
    sequence += 1
    pending = {action = action, item = item or '', id = session .. ':' .. tostring(sequence)}
    panel.Status.Text = 'Ожидаем подтверждение…'
    local id = pending.id
    send()
    task.spawn(function()
        for attempt = 1, 3 do
            task.wait(2)
            if not pending or pending.id ~= id then return end
            send()
        end
        if pending and pending.id == id then panel.Status.Text = 'Нет ответа. Нажмите повторить запрос.' end
    end)
end
state.OnClientEvent:Connect(function(reply)
    if type(reply) ~= 'table' then return end
    if type(reply.revision) == 'number' and reply.revision >= revision then
        revision = reply.revision
        panel.Balance.Text = 'Монеты: ' .. tostring(reply.coins)
        local inventory = reply.inventory or {}
        panel.Inventory.Text = 'Морковь: ' .. tostring(inventory.Carrot or 0) .. '  Пшеница: ' .. tostring(inventory.Wheat or 0) .. '  Подсолнух: ' .. tostring(inventory.Sunflower or 0)
    end
    if pending and reply.requestId == pending.id then
        if reply.status == 'unavailable' then panel.Status.Text = 'Сохранение недоступно. Повторите запрос.'; return end
        pending = nil
        panel.Status.Text = reply.status == 'purchased' and 'Семена куплены' or (reply.status == 'insufficient' and 'Недостаточно монет' or 'Выберите семена')
    end
end)
panel.BuyCarrot.Activated:Connect(function() begin('buy', 'Carrot') end)
panel.BuyWheat.Activated:Connect(function() begin('buy', 'Wheat') end)
panel.BuySunflower.Activated:Connect(function() begin('buy', 'Sunflower') end)
panel.Retry.Activated:Connect(function() if pending then send() else begin('sync') end end)
begin('sync')
"""
