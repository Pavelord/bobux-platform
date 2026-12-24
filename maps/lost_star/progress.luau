local Progress = {}
Progress.prices = { trail = 50, halo = 150, wisp = 300 }

local function validFlags(source, allowed)
	local flags = {}
	if type(source) == "table" then
		for key, value in pairs(source) do
			if value == true and allowed[key] then flags[key] = true end
		end
	end
	return flags
end

function Progress.count(flags)
	local total = 0
	for _ in pairs(flags) do total += 1 end
	return total
end

function Progress.read(source, config)
	source = type(source) == "table" and source or {}
	return {
		version = 1,
		purchases = validFlags(source.purchases, Progress.prices),
		effect = Progress.prices[source.effect] and type(source.purchases) == "table" and source.purchases[source.effect] == true and source.effect or "",
		gifts = validFlags(source.gifts, config.gifts),
		stars = validFlags(source.stars, config.modes),
		daily = validFlags(source.daily, config.daily),
		quests = validFlags(source.quests, { gift = true, round = true, variety = true, star = true }),
		dailyMode = config.modes[source.dailyMode] and source.dailyMode or "",
		questDay = tonumber(source.questDay) or -1,
		coins = math.max(0, math.floor(tonumber(source.coins) or 0)),
		finale = source.finale == true,
		full = source.full == true,
		gate = source.gate == true,
		intro = source.intro == true,
	}
end

function Progress.write(previous, config, operation, utcDay)
	local doc = Progress.read(previous, config)
	if doc.questDay ~= utcDay then
		doc.questDay = utcDay
		doc.quests = {}
		doc.dailyMode = ""
	end
	local key, kind = operation.id, operation.kind
	if (kind == "gift" or kind == "round") and not config.gifts[key] then return doc, false, 0 end
	if kind == "round" and (not config.modes[operation.mode] or key ~= "trial_" .. operation.mode) then return doc, false, 0 end
	if kind == "daily" and not config.daily[key] then return doc, false, 0 end
	local fresh, earned = false, 0
	if kind == "shop" then
		local price = Progress.prices[key]
		if key == "off" then
			doc.effect = ""
		elseif price then
			if not doc.purchases[key] then
				if doc.coins < price then return doc, false, 0 end
				doc.coins -= price
				doc.purchases[key] = true
			end
			doc.effect = key
		else
			return doc, false, 0
		end
		return doc, true, 0
	elseif kind == "gift" or kind == "round" then
		if not doc.gifts[key] then
			doc.gifts[key], fresh = true, true
			earned = config.gifts[key].coins
			if kind == "gift" and not doc.quests.gift then
				doc.quests.gift = true
				earned += config.questBonus
			end
			if kind == "round" and Progress.count(doc.stars) < 5 and not doc.stars[operation.mode] then
				doc.stars[operation.mode] = true
				if not doc.quests.star then
					doc.quests.star = true
					earned += config.questBonus
				end
			end
		end
		if kind == "round" then
			if not doc.quests.round then
				doc.quests.round = true
				doc.dailyMode = operation.mode
				earned += config.questBonus
			elseif not doc.quests.variety and doc.dailyMode ~= operation.mode then
				doc.quests.variety = true
				earned += config.questBonus
			end
		end
		if not doc.full and Progress.count(doc.gifts) == 30 then
			doc.full = true
			earned += config.fullBonus
		end
	elseif kind == "daily" and not doc.daily[key] then
		doc.daily[key], fresh = true, true
		earned = config.daily[key]
	elseif kind == "finale" and not doc.finale and Progress.count(doc.gifts) >= 20 and Progress.count(doc.stars) == 5 then
		doc.finale, fresh = true, true
		earned = config.finaleBonus
	elseif kind == "gate" and not doc.gate then
		doc.gate, fresh = true, true
	elseif kind == "intro" and not doc.intro then
		doc.intro, fresh = true, true
	end
	doc.coins += earned
	return doc, fresh, earned
end

return Progress
