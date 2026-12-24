-- Runs on the room host. The native bridge provides sampled positions,
-- collision results, and presentation through two ordinary bindables.
local output = script.Output
local players = {}
local config
local store
local challengeGifts = {
	obby = "frost_obby",
	delivery = "christmas_delivery",
	snowball = "snowball_challenge",
}
local totals = { obby = 14, delivery = 5, snowball = 10 }
local allowedGifts = {}
for _, id in pairs(challengeGifts) do
	allowedGifts[id] = true
end

local function emit(peer, kind, data)
	return output:Invoke(peer, kind, data)
end

local function progress(value)
	local ids = {}
	if type(value) == "table" and type(value.gifts) == "table" then
		for id, owned in pairs(value.gifts) do
			if allowedGifts[id] and owned == true then
				ids[id] = true
			end
		end
	end
	return ids
end

local function nearby(a, b, radius)
	return math.abs(a[2] - b[2]) < 2.6
		and (a[1] - b[1]) ^ 2 + (a[3] - b[3]) ^ 2 <= radius ^ 2
end

local function nearStand(position)
	local closest = ""
	for id, point in pairs(config.stands) do
		if nearby(position, point, 5.1) then
			closest = id
		end
	end
	return closest
end

local function publish(player, tick, force)
	local timeLeft = math.max(0, math.ceil(player.deadline - tick.now))
	local prompt = ""
	if player.loaded and not player.pending then
		if player.mode == "" then
			prompt = nearStand(tick.position)
		elseif player.mode == "delivery" and nearby(tick.position, config.doors[player.step + 1], 2.65) then
			prompt = "drop"
		end
	end
	local signature = player.mode .. ":" .. player.step .. ":" .. timeLeft .. ":" .. prompt
	if not force and player.last == signature then
		return
	end
	player.last = signature
	local count = 0
	for _ in pairs(player.gifts) do
		count += 1
	end
	emit(player.peer, "state", {
		loaded = player.loaded, gifts = player.gifts, count = count,
		mode = player.mode, step = player.step, total = totals[player.mode] or 0,
		left = timeLeft, hits = player.hits, prompt = prompt,
	})
end

local function notify(player, text)
	emit(player.peer, "notice", { text = text })
end

local function clearRound(player)
	player.mode, player.step, player.deadline = "", 0, 0
	player.checkpoint, player.hits, player.lastThrow = 0, {}, -10
end

local function loadPlayer(player, tick)
	if not player.account or player.loading or tick.now < player.retry then
		return
	end
	player.loading = true
	local ok, value = pcall(function()
		if config.preview then
			return emit(player.peer, "preview_read", { account = player.account })
		end
		return store:GetAsync(player.account)
	end)
	player.loading = false
	if players[player.peer] ~= player then
		return
	end
	if ok then
		player.gifts, player.loaded = progress(value), true
		publish(player, tick, true)
	else
		player.retry = tick.now + 5
		notify(player, "Сохранения недоступны. Повторяем подключение…")
	end
end

local function saveGift(player, tick)
	if not player.pending or player.saving or tick.now < player.retry then
		return
	end
	local id = player.pending
	if player.gifts[id] then
		player.pending = nil
		return
	end
	player.saving = true
	local fresh = false
	local function update(previous)
		local gifts = progress(previous)
		fresh = not gifts[id]
		gifts[id] = true
		return { version = 1, gifts = gifts }
	end
	local ok, saved = pcall(function()
		if config.preview then
			local previous = emit(player.peer, "preview_read", { account = player.account })
			local document = update(previous)
			assert(emit(player.peer, "preview_write", { account = player.account, document = document }))
			return document
		end
		return store:UpdateAsync(player.account, update)
	end)
	player.saving = false
	if players[player.peer] ~= player then
		return
	end
	if not ok then
		player.retry = tick.now + 5
		notify(player, "Подарок сохраняется. Повторяем запрос…")
		return
	end
	player.pending = nil
	player.gifts = progress(saved)
	publish(player, tick, true)
	if fresh and player.gifts[id] then
		emit(player.peer, "gift", { id = id })
	end
end

local function roundWon(player, tick)
	local id = challengeGifts[player.mode]
	clearRound(player)
	publish(player, tick, true)
	if player.gifts[id] then
		notify(player, "Испытание пройдено!")
	else
		player.pending = id
		saveGift(player, tick)
	end
end

local function start(player, mode, tick)
	clearRound(player)
	player.mode = mode
	if mode == "delivery" then
		player.deadline = tick.now + 90
	elseif mode == "snowball" then
		player.deadline = tick.now + 60
		emit(player.peer, "warp", { spot = "firing_line" })
	end
end

local function stepObby(player, tick)
	if tick.pad == player.step + 1 then
		player.step += 1
		if config.checkpoints[player.step] then
			player.checkpoint = player.step
			if player.step ~= totals.obby then
				notify(player, "Контрольная точка")
			end
		end
		if player.step == totals.obby then
			roundWon(player, tick)
			return
		end
	end
	if player.step > 0 and (tick.position[2] < config.heights[player.step] - 1.45 or not tick.inCourse) then
		player.step = player.checkpoint
		emit(player.peer, "warp", { spot = "checkpoint", step = player.checkpoint })
	end
end

local function applyAction(player, action, tick)
	if action == "use" then
		if player.mode == "" then
			local stand = nearStand(tick.position)
			if stand ~= "" then start(player, stand, tick) end
		elseif player.mode == "delivery" and nearby(tick.position, config.doors[player.step + 1], 2.65) then
			player.step += 1
			emit(player.peer, "delivery", { step = player.step })
			if player.step == totals.delivery then roundWon(player, tick) end
		end
	elseif action == "cancel" and player.mode ~= "" then
		clearRound(player)
		notify(player, "Испытание сброшено")
	elseif action == "throw" and player.mode == "snowball" and tick.atLine and tick.now - player.lastThrow >= 0.25 then
		player.lastThrow = tick.now
		local id = tick.target
		local hit = id >= 1 and id <= totals.snowball and not player.hits["t" .. id]
		emit(player.peer, "throw", { impact = tick.impact, hit = hit, target = id })
		if hit then
			player.hits["t" .. id] = true
			player.step += 1
			if player.step == totals.snowball then roundWon(player, tick) end
		end
	end
end

script.Input.Event:Connect(function(peer, action, tick)
	if action == "configure" then
		config = tick
		for _, id in ipairs(config.hidden) do allowedGifts[id] = true end
		if not config.preview then
			store = game:GetService("DataStoreService"):GetDataStore("WinterfestGifts")
		end
		return
	end
	if action == "leave" then
		players[peer] = nil
		return
	end
	if not config then return end
	local player = players[peer]
	if not player then
		player = { peer = peer, account = tick.account, gifts = {}, retry = 0 }
		clearRound(player)
		players[peer] = player
		publish(player, tick, true)
	end
	if not player.loaded then
		loadPlayer(player, tick)
		return
	end
	if player.pending then
		saveGift(player, tick)
		return
	end
	if player.deadline > 0 and tick.now >= player.deadline then
		clearRound(player)
		notify(player, "Время вышло. Испытание можно начать снова.")
	end
	applyAction(player, action, tick)
	if player.mode == "obby" and action == "tick" then
		stepObby(player, tick)
	end
	if not player.pending and action == "tick" then
		for _, id in ipairs(tick.visibleGifts) do
			if not player.gifts[id] then
				player.pending = id
				saveGift(player, tick)
				break
			end
		end
	end
	publish(player, tick, false)
end)
