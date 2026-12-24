local Activities = {}
local box = { "Алая", "Бирюзовая", "Фиолетовая" }
local ribbon = { "Золотая", "Серебряная", "Мятная" }
local routes = { "Город", "Гора", "Озеро" }
local parts = { box, ribbon, routes }
local fish = { "Серебряная форель", "Ледяной окунь", "Снежная плотва", "Северный голец", "Кристальная рыбка" }

function Activities.reset(player)
	player.mode, player.step, player.deadline, player.begins = "", 0, 0, 0
	player.checkpoint, player.hits = 0, {}
	player.gear, player.combo = { 1, 1, 1 }, 0
	player.bite, player.lastThrow, player.lastHit = 0, -10, -10
	player.sled = false
	player.reel = 0
end

function Activities.start(player, mode, tick, config, emit)
	Activities.reset(player)
	player.mode, player.begins = mode, tick.now + 2.5
	player.deadline = player.begins + config.modes[mode].seconds
	if mode == "aim" then emit(player, "warp", { spot = "arena" }) end
end

local function recipe(step)
	return { step % 3 + 1, (step * 2 + 1) % 3 + 1, (step + math.floor(step / 3) + 2) % 3 + 1 }
end

local function description(value)
	return box[value[1]] .. " · " .. ribbon[value[2]] .. " · " .. routes[value[3]]
end

function Activities.packing(player)
	local order, rows = recipe(player.step), {}
	for slot, names in ipairs(parts) do
		rows[slot] = { order = names[order[slot]], chosen = names[player.gear[slot]], matched = order[slot] == player.gear[slot] }
	end
	return rows
end

-- The server owns the clock and the strike zone. Only the animation is predicted.
function Activities.line(player, tick)
	local cycle = 2.05 - player.step * 0.14
	local center = ({0.63, 0.39, 0.71, 0.31, 0.56})[player.step + 1]
	local width = 0.21 - player.step * 0.016
	local elapsed = tick.now - player.reel
	local position = 1 - math.abs(elapsed / cycle % 2 - 1)
	return { position = position, elapsed = elapsed, cycle = cycle, center = center, width = width, inside = math.abs(position - center) <= width }
end

function Activities.detail(player, tick)
	if player.mode == "sort" then
		return "Заказ · " .. description(recipe(player.step)) .. "\nВыбрано · " .. description(player.gear) .. "\nСерия " .. player.combo
	elseif player.mode == "fish" then
		if not tick.fishing then return "Вернись к проруби" end
		if player.reel > 0 then return fish[player.step + 1] .. " · Вытащи рыбу в зелёной зоне" end
		if player.bite == 0 then return "Подойди к проруби и забрось удочку" end
		if tick.now < player.bite then return "Поплавок на воде…" end
		return "КЛЮЁТ! Подсекай"
	elseif player.mode == "post" then
		return "Следующая дверь · " .. tick.cabins[player.step + 1]
	elseif player.mode == "climb" then
		return "Возврат к флагу " .. player.checkpoint .. " · Следуй по стрелкам"
	elseif player.mode == "sled" then
		return "A / D — руль   W — разгон   S — тормоз\n" .. (tick.steerHint or "")
	end
	return "ЛКМ — бросок · Серия " .. player.combo .. "\nПопадай каждые 3 с для бонуса времени."
end

function Activities.prompt(player, tick)
	if tick.now < player.begins then return "" end
	local mode = player.mode
	if mode == "sort" and tick.sort > 0 then
		return tick.sort == 4 and "Отправить посылку" or ({ "Сменить коробку", "Сменить ленту", "Сменить маршрут" })[tick.sort]
	elseif mode == "post" and tick.door == player.step + 1 then
		return "Вручить посылку"
	elseif mode == "fish" and tick.fishing then
		if player.reel > 0 then return "Тянуть леску" end
		if player.bite == 0 then return "Забросить удочку" end
		if tick.now >= player.bite then return "Подсечь" end
		return ""
	elseif mode == "aim" and tick.arena then
		return "Бросить снежок"
	end
	return ""
end

function Activities.update(player, action, tick, config, emit)
	local mode = player.mode
	if tick.now < player.begins then return end
	if mode == "sort" and action == "use" then
		if tick.sort >= 1 and tick.sort <= 3 then
			player.gear[tick.sort] = player.gear[tick.sort] % 3 + 1
			emit(player, "sound", { id = "switch" })
		elseif tick.sort == 4 then
			local order = recipe(player.step)
			if player.gear[1] == order[1] and player.gear[2] == order[2] and player.gear[3] == order[3] then
				player.step += 1
				player.combo += 1
				if player.combo % 3 == 0 then player.deadline += 3 end
				emit(player, "notice", { text = "Посылка отправлена · серия " .. player.combo .. (player.combo % 3 == 0 and " · +3 с" or "") })
			else
				player.combo = 0
				player.deadline -= 5
				emit(player, "notice", { text = "Проверь этикетку заказа · −5 секунд" })
			end
		end
	elseif mode == "sled" then
		if not player.sled then
			player.sled = true
			emit(player, "sled_start", {})
		end
		if tick.sledMiss then return "miss" end
		player.step = math.max(player.step, tick.sled)
	elseif mode == "aim" and action == "throw" and tick.arena and tick.now - player.lastThrow > 0.27 then
		player.lastThrow = tick.now
		local id = "t" .. tick.target
		local hit = tick.target >= 1 and tick.target <= 10 and not player.hits[id]
		if hit then
			player.hits[id] = true
			player.combo = tick.now - player.lastHit <= 3 and player.combo + 1 or 1
			player.lastHit = tick.now
			if player.combo % 3 == 0 then
				player.deadline += 3
				emit(player, "notice", { text = "Серия " .. player.combo .. " · +3 с" })
			end
			player.step += 1
		else
			player.combo = 0
		end
		emit(player, "shot", { target = tick.target, hit = hit, impact = tick.impact })
	elseif mode == "climb" then
		if tick.icefall or (player.step > 0 and tick.pad < player.step and tick.height < config.heights[player.step] - 2.4) then
			emit(player, "sound", { id = "error" })
			player.step = player.checkpoint
			emit(player, "warp", { spot = "checkpoint", step = player.checkpoint })
		elseif tick.pad == player.step + 1 then
			player.step = tick.pad
			if config.checks[tostring(tick.pad)] then
				player.checkpoint = tick.pad
				emit(player, "notice", { text = "Контрольная точка · " .. tick.pad })
			end
		end
	elseif mode == "fish" then
		if not tick.fishing then
			player.reel, player.bite = 0, 0
		elseif player.reel > 0 then
			local line = Activities.line(player, tick)
			if line.elapsed > 6.5 then
				player.reel = 0
				emit(player, "notice", { text = "Леска ослабла. Забрось ещё раз." })
			elseif action == "use" then
				-- Permit a short late pull to account for network transit.
				local late = Activities.line(player, {now = tick.now - 0.16})
				if line.inside or late.inside then
					emit(player, "caught", { index = player.step })
					player.step += 1
					local perfect = math.abs(line.position - line.center) < 0.08
					if perfect then player.deadline += 2 end
					emit(player, "notice", { text = fish[player.step] .. (perfect and " · Точно в центр! +2 с" or " · В улове!") })
					emit(player, "sound", { id = "splash" })
				else
					emit(player, "notice", { text = "Рыба сорвалась. Тяни в зелёной зоне!" })
				end
				player.reel = 0
			end
		elseif player.bite > 0 and tick.now > player.bite + 1.42 then
			player.bite = 0
			emit(player, "notice", { text = "Рыба сорвалась. Забрось ещё раз." })
		elseif action == "use" and tick.fishing then
			if player.bite == 0 then
				player.bite = tick.now + 1.32 + (tick.now * 0.73 + player.step * 0.47) % 1.56
				emit(player, "sound", { id = "splash" })
			elseif tick.now >= player.bite then
				player.bite, player.reel = 0, tick.now
				emit(player, "sound", { id = "switch" })
			end
		end
	elseif mode == "post" and action == "use" and tick.door == player.step + 1 then
		player.step += 1
		emit(player, "notice", { text = "Посылка доставлена · " .. player.step .. "/5" })
	end
	if player.step >= config.modes[mode].goal then return "won" end
end

return Activities
