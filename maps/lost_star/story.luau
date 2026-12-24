local output = script.Output
local players = {}
local Progress
local Activities
local config
local store

local function emit(player, cue, data)
	return output:Invoke(player.peer, cue, data)
end

local function stop(player)
	if player.sled then emit(player, "sled_stop", {}) end
	Activities.reset(player)
end

local function notice(player, text)
	emit(player, "notice", { text = text })
end

local function freePrompt(player, tick)
	local doc = player.doc
	for _, gift in ipairs(tick.reachableGifts or { tick.gift }) do
		if gift ~= "" and not doc.gifts[gift] and (gift ~= "switch" or doc.gate) then
			return "Забрать подарок", "gift", gift
		end
	end
	if tick.mode ~= "" then
		return "Начать " .. config.modes[tick.mode].title, "round"
	end
	if tick.bell > 0 and not doc.gifts.bells then return "Ударить в колокол " .. tick.bell, "bell" end
	if tick.clock > 0 and not doc.gifts.clock then return "Повернуть часы · " .. tick.clock, "clock" end
	if tick.gate and not doc.gate then return "Открыть ворота фабрики", "gate" end
	if tick.daily > 0 and not doc.daily["day_" .. tick.daily] then
		return tick.daily > tick.day and ("Подарок · " .. (17 + tick.daily) .. " декабря") or "Открыть подарок домика", "daily"
	end
	if tick.bob then return "Поговорить с Bob", "bob" end
	if tick.finale then return doc.finale and "Повторить финал" or "Восстановить звезду", "finale" end
	if tick.lift then return "Подняться на гору", "lift" end
	return "", ""
end

local function publish(player, tick, force)
	local doc = player.doc
	if not doc then return end
	local prompt, nearby, detail, fish, countdown, gift, packing = "", "", "", "", 0, nil, nil
	if player.mode == "" then
		prompt, nearby, gift = freePrompt(player, tick)
	else
		countdown = math.max(0, math.ceil(player.begins - tick.now))
		prompt = Activities.prompt(player, tick)
		detail = Activities.detail(player, tick)
		if player.mode == "sort" then packing = Activities.packing(player) end
		if player.mode == "fish" and player.reel > 0 then
			fish = "reel"
		elseif player.mode == "fish" and player.bite > 0 then
			fish = tick.now < player.bite and "wait" or "bite"
		end
	end
	local left = math.max(0, math.ceil(player.deadline - tick.now))
	local signature = player.mode .. ":" .. player.step .. ":" .. tick.day .. ":" .. left .. ":" .. countdown .. ":" .. prompt .. ":" .. (gift or "") .. ":" .. detail .. ":" .. tick.utcDay
	if not force and player.signature == signature then return end
	player.signature = signature
	emit(player, "state", {
		loaded = true, mode = player.mode, step = player.step, left = left, countdown = countdown,
		total = player.mode ~= "" and config.modes[player.mode].goal or 0,
		gifts = doc.gifts, count = Progress.count(doc.gifts), shards = Progress.count(doc.stars), coins = doc.coins,
		purchases = doc.purchases, effect = doc.effect, prices = Progress.prices,
		daily = doc.daily, day = tick.day, intro = doc.intro, finale = doc.finale, gate = doc.gate,
		questFlags = doc.questDay == tick.utcDay and doc.quests or {}, hits = player.hits,
		prompt = prompt, detail = detail, fishing = fish, line = fish == "reel" and Activities.line(player, tick) or nil, nearby = nearby, nextMode = tick.mode, nearbyGift = gift or "", packing = packing,
	})
end

local function read(player)
	if config.preview then return emit(player, "preview_read", { account = player.account }) end
	return store:GetAsync(player.account)
end

local function commit(player, tick)
	if player.saving or tick.now < player.retry then return end
	player.saving = true
	local operation = player.pending
	local fresh, earned = false, 0
	local function update(previous)
		local result
		result, fresh, earned = Progress.write(previous, config, operation, tick.utcDay)
		return result
	end
	local ok, saved = pcall(function()
		if config.preview then
			local doc = update(read(player))
			assert(emit(player, "preview_write", { account = player.account, document = doc }))
			return doc
		end
		return store:UpdateAsync(player.account, update)
	end)
	player.saving = false
	if players[player.peer] ~= player then return end
	if not ok then
		player.retry = tick.now + 4
		notice(player, "Сохранение недоступно. Повторяем запрос…")
		return
	end
	player.pending, player.doc = nil, Progress.read(saved, config)
	publish(player, tick, true)
	if operation.kind == "shop" then
		notice(player, not fresh and "Не хватает снежинок" or (operation.id == "off" and "Эффект снят" or "Эффект включён"))
		return
	end
	if not fresh then
		if earned > 0 then notice(player, "Ежедневное задание · +" .. earned .. " снежинок") end
		return
	end
	if operation.kind == "gift" or operation.kind == "round" then
		emit(player, "found", { id = operation.id, name = config.gifts[operation.id].name, coins = earned })
	elseif operation.kind == "daily" then
		emit(player, "found", { id = operation.id, name = "Подарок Winter Lodge", coins = earned })
	elseif operation.kind == "gate" then
		emit(player, "gate", {})
	elseif operation.kind == "finale" or operation.kind == "intro" then
		if operation.kind == "finale" then emit(player, "warp", { spot = "square" }) end
		emit(player, "cinema", { id = operation.kind, coins = earned })
	end
end

local function beginWrite(player, tick, kind, id, mode)
	player.pending = { kind = kind, id = id, mode = mode }
	commit(player, tick)
end

local function puzzle(player, tick, name, key, pattern)
	local step = (player[name] or 0) + 1
	if key == pattern[step] then
		player[name] = step
		emit(player, "bell", { tone = key })
		if step == #pattern then beginWrite(player, tick, "gift", name) end
	else
		player[name] = key == pattern[1] and 1 or 0
		emit(player, "sound", { id = "error" })
		notice(player, "Последовательность сбилась. Порядок есть на табличке.")
	end
end

local function interact(player, tick)
	local _, kind, gift = freePrompt(player, tick)
	if kind == "gift" then
		beginWrite(player, tick, "gift", gift)
	elseif kind == "round" then
		Activities.start(player, tick.mode, tick, config, emit)
	elseif kind == "bell" then
		puzzle(player, tick, "bells", tick.bell, config.bells)
	elseif kind == "clock" then
		puzzle(player, tick, "clock", tick.clock, config.clock)
	elseif kind == "bob" then
		emit(player, "bob", {})
	elseif kind == "lift" then
		emit(player, "warp", { spot = "lift" })
	elseif kind == "gate" then
		beginWrite(player, tick, "gate", "gate")
	elseif kind == "finale" then
		if player.doc.finale then
			emit(player, "warp", { spot = "square" })
			emit(player, "cinema", { id = "finale", coins = 0 })
		elseif Progress.count(player.doc.gifts) >= 20 and Progress.count(player.doc.stars) == 5 then
			beginWrite(player, tick, "finale", "finale")
		else
			notice(player, "Пьедестал ждёт 5 осколков и 20 подарков")
		end
	elseif kind == "daily" then
		local id = "day_" .. tick.daily
		if tick.daily > tick.day then
			notice(player, "Подарок откроется " .. (17 + tick.daily) .. " декабря")
		elseif config.daily[id] then
			beginWrite(player, tick, "daily", id)
		else
			notice(player, "У этой коробки ещё нет предмета в каталоге Bobux")
		end
	end
end

script.Input.Event:Connect(function(message)
	local peer, action, tick = message.peer, message.action, message.tick
	if action == "configure" then
		Progress = require(script.Progress)
		Activities = require(script.Activities)
		if not tick.preview then store = game:GetService("DataStoreService"):GetDataStore("LostStarProgress") end
		config = tick
		return
	end
	if action == "leave" then
		players[peer] = nil
		return
	end
	if not config then return end
	local player = players[peer]
	if not player then
		player = { peer = peer, account = tick.account, retry = 0 }
		Activities.reset(player)
		players[peer] = player
	end
	if not player.doc then
		if player.loading or tick.now < player.retry then return end
		player.loading = true
		local ok, stored = pcall(read, player)
		player.loading = false
		if players[peer] ~= player then return end
		if not ok then
			player.retry = tick.now + 5
			notice(player, "Не удалось загрузить прогресс. Повторяем подключение…")
			return
		end
		player.doc = Progress.read(stored, config)
		if not player.doc.intro then beginWrite(player, tick, "intro", "intro") end
		publish(player, tick, true)
		return
	end
	if player.pending then
		commit(player, tick)
		return
	end
	if tick.outside then
		stop(player)
		emit(player, "warp", { spot = "spawn" })
	elseif action == "cancel" and player.mode ~= "" then
		local wasSled = player.sled
		stop(player)
		if wasSled then emit(player, "warp", { spot = "lift" }) end
		notice(player, "Испытание завершено")
	elseif player.mode == "" then
		if action == "use" then
			interact(player, tick)
		elseif Progress.prices[action] or action == "off" then
			beginWrite(player, tick, "shop", action)
		end
	elseif tick.now > player.deadline then
		local wasSled = player.sled
		stop(player)
		if wasSled then emit(player, "warp", { spot = "lift" }) end
		notice(player, "Время вышло. Можно начать снова.")
	else
		local result = Activities.update(player, action, tick, config, emit)
		if result == "won" then
			local mode = player.mode
			stop(player)
			if mode == "sled" then emit(player, "warp", { spot = "sled_finish" }) end
			beginWrite(player, tick, "round", "trial_" .. mode, mode)
			emit(player, "sound", { id = "win" })
			notice(player, "Испытание пройдено!")
		elseif result == "miss" then
			stop(player)
			emit(player, "warp", { spot = "lift" })
			emit(player, "sound", { id = "error" })
			notice(player, "Ворота пропущены. Направляй сани между фонарями.")
		end
	end
	publish(player, tick, false)
end)
