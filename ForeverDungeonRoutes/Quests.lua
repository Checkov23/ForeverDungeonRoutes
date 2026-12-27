local _, DR = ...
local L = DR.L

-- Quest goals on the map (since 1.6.0). For the quests in the player's log, where in the dungeon to find what they ask
-- for: a dot at each place, a mark on a stop whose boss is a goal, each quest in a color of its own (since 1.8.1), and in
-- the tooltips the goals with the progress the game tells. The places come from the CMaNGOS world database (classic
-- 1.12, Data/Quests.lua); Forever may have moved some. Forever's own quests (the new dungeons since the quest work of
-- 04.12.2026, and since 05.12.2026 some new quests in classic dungeons whose goal a boss drops) come from a table
-- compiled from quest databases (tools/forever_quests.json), with stops but no places. Since 05.12.2026 some classic
-- quests that Forever also has under a new number, or as a quest of its own for the other faction, get the goals of
-- the old number under the new one too (aliases at the end of Data/Quests.lua, the same tables).
--
-- Unknown is not done: a goal the game tells nothing about (no objective found for it, or the quest log not loaded
-- yet) stays on the map until the game says the quest is complete, and its tooltip says the progress is unknown.

local QuestGoals = {}
DR.QuestGoals = QuestGoals

local THROTTLE = 0.3 -- seconds: the quest log reports often (each quest item looted), the map follows at most this often
local GRID = 200     -- places of different goals closer than 1/200 of the map (5 pixels of the large map) are one dot

-- One color for each quest with an open goal in the dungeon (since 1.8.1, a wish on CurseForge: with several quests in the
-- log all dots were yellow). The first has the game's quest yellow, so with one quest all is as before; the others stand
-- apart from it and from each other on the drawn maps and on the minimap pictures. A ninth quest begins again.
local COLORS = {
	{ 1.00, 0.82, 0.00 }, -- quest yellow
	{ 0.30, 0.74, 1.00 }, -- light blue
	{ 1.00, 0.42, 0.80 }, -- pink
	{ 0.62, 0.95, 0.20 }, -- lime
	{ 1.00, 0.48, 0.12 }, -- orange
	{ 0.72, 0.56, 1.00 }, -- violet
	{ 0.35, 0.95, 0.88 }, -- turquoise
	{ 1.00, 0.30, 0.26 }, -- red
}
local slots = {}     -- [dungeonKey] = { [questID] = number of its color }

local cache = {}     -- [dungeonKey] = the quests of the log with goals there, worked out once per change of the log
local drawn = {}     -- [dungeonKey] = what the map shows of them (shown): the map is drawn again only when it changes
local asked = {}     -- [questID] = true: the game was asked once to load the quest's title
local askedItem = {} -- [itemID] = true: the game was asked once to load the item's name
local defaults = {}  -- [dungeonKey] = { [English name] = stop of a default route }: the goals name their bosses so

local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, value = pcall(fn, ...)
	if not ok then return nil end
	return DR.Safe(value)
end

local function onQuest(id)
	local api = C_QuestLog
	if api and api.IsOnQuest then
		return call(api.IsOnQuest, id) == true
	end
	return false
end

local function title(id)
	local api = C_QuestLog
	local text = api and call(api.GetTitleForQuestID, id)
	if type(text) == "string" and text ~= "" then return text end
	if not asked[id] and api and api.RequestLoadQuestByID then
		asked[id] = true
		call(api.RequestLoadQuestByID, id)
	end
	return nil
end

-- The game's objectives of a quest, or nil while it tells nothing. Each field is checked (a secret or missing value
-- stays nil: unknown); an entry that cannot be read stays in the list, empty, so the others keep their places.
local function objectives(id)
	local api = C_QuestLog
	local list = api and call(api.GetQuestObjectives, id)
	if type(list) ~= "table" then return nil end
	local out = {}
	for _, o in ipairs(list) do
		o = DR.Safe(o)
		local entry = {}
		if type(o) == "table" then
			local kind, text = DR.Safe(o.type), DR.Safe(o.text)
			local finished, have, need = DR.Safe(o.finished), DR.Safe(o.numFulfilled), DR.Safe(o.numRequired)
			entry.kind = type(kind) == "string" and kind or nil
			entry.text = type(text) == "string" and text ~= "" and text or nil
			entry.have = type(have) == "number" and have or nil
			entry.need = type(need) == "number" and need or nil
			-- not "and finished or nil": an objective still open (false) would turn unknown
			if type(finished) == "boolean" then entry.finished = finished end
		end
		out[#out + 1] = entry
	end
	return out
end

-- The name of an item in the player's language, or nil (the game is asked once to load it).
local function itemName(id)
	local api = C_Item
	local name = api and call(api.GetItemNameByID, id)
	if type(name) == "string" and name ~= "" then return name end
	if not askedItem[id] and api and api.RequestLoadItemDataByID then
		askedItem[id] = true
		call(api.RequestLoadItemDataByID, id)
	end
	return nil
end

-- How many of an item the bags hold, or nil: the game counts an item objective by the same bags.
local function bagCount(id)
	local count = C_Item and call(C_Item.GetItemCount, id)
	return type(count) == "number" and count or nil
end

-- The stops of a dungeon's default routes by their English name (one route, or several as in Dire Maul North).
local function defaultStops(key)
	local found = defaults[key]
	if found then return found end
	found = {}
	local std = DR.DefaultRoutes and DR.DefaultRoutes[key]
	for _, route in ipairs(std and (std.stops and { std } or std) or {}) do
		for _, stop in ipairs(route.stops or {}) do
			if stop.name and not found[stop.name] then found[stop.name] = stop end
		end
	end
	defaults[key] = found
	return found
end

-- Whether a stop of a route stands for the default stop a goal names: the same name, the same fight, or one of the
-- names of the default stop in any language (a stop of an own route, renamed or made in German). Where both stops know
-- their fight, the fight alone decides (since the quest work of 04.12.2026: the names in nine languages cost hundreds
-- of comparisons per drawing in Scholomance; the tick of a boss goes by the fight as well, stopMatches in Routes.lua).
local function sameStop(key, stop, name)
	if stop.name == name then return true end
	local std = defaultStops(key)[name]
	if not std then return false end
	local fight, other = DR:GetStopEncounter(key, stop), DR:GetStopEncounter(key, std)
	if fight and other then return fight == other end
	return type(stop.name) == "string" and DR.HasName ~= nil and DR.HasName(std, stop.name)
end

local function onRoute(key, route, name)
	for _, stop in ipairs(route and route.stops or {}) do
		if sameStop(key, stop, name) then return true end
	end
	return false
end

-- The stop a goal names: the route's own where it has it (an own route may have moved or renamed it; true), else the
-- default route's.
local function stopFor(key, route, name)
	for _, stop in ipairs(route and route.stops or {}) do
		if sameStop(key, stop, name) then return stop, true end
	end
	return defaultStops(key)[name], false
end

-- How well an objective's text names a thing: 3 the name and then its count ("Name: 3/10", also with the wide colon of
-- Chinese), 2 the name first ("Edwin VanCleef slain: 0/1"), 1 somewhere inside, nil not at all.
local function named(text, name)
	local at = text and name and text:find(name, 1, true)
	if not at then return nil end
	if at > 1 then return 1 end
	local rest = text:sub(#name + 1)
	if rest == "" or rest:find("^%s*:") or rest:find("^%s*\239\188\154") then return 3 end
	return 2
end

-- The names an objective of a goal is found by: an item's name as the game knows it, a boss's name in the player's
-- language as the default route has it.
local function names(key, goal)
	if goal[1] == "item" then
		local name = goal.id and itemName(goal.id)
		return name and { name } or nil
	end
	if goal[1] == "monster" and goal.stops then
		local list, std = {}, defaultStops(key)
		for _, stopName in ipairs(goal.stops) do
			list[#list + 1] = std[stopName] and DR.LocText(std[stopName], "name") or stopName
		end
		return list
	end
	return nil
end

-- The game's objective for each goal of the data, and how it was found. Many quests ask for several things of one
-- kind and count (the four gems of the Fanglords), so neither tells them apart: a goal finds its objective by its name
-- in the objective's text, where one objective names it best; else by its place among the objectives of its kind (n,
-- the order of the quest's slots), but only where the game lists as many of the kind as the data (of), none of the
-- list unreadable, the count fits and an item whose name the game knows stands in the text. Each objective serves one
-- goal. A goal without one stays unknown (for an item the bags still tell, see progress).
local function match(key, goals, objs)
	local used, out, how = {}, {}, {}
	for gi, goal in ipairs(goals) do
		local best, top, tie = nil, 0, false
		for _, name in ipairs(names(key, goal) or {}) do
			for oi, o in ipairs(objs) do
				local score = o.kind == goal[1] and named(o.text, name)
				if score and score > top then
					best, top, tie = oi, score, false
				elseif score and score == top and oi ~= best then
					tie = true
				end
			end
		end
		if best and not tie and not used[best] then
			used[best], out[gi], how[gi] = true, objs[best], "name"
		end
	end
	local total = {}
	for _, o in ipairs(objs) do
		if not o.kind then return out, how end -- an entry unreadable: the places of the others are uncertain
		total[o.kind] = (total[o.kind] or 0) + 1
	end
	for gi, goal in ipairs(goals) do
		if not out[gi] and goal.n and (goal.of == nil or total[goal[1]] == goal.of) then
			local seen = 0
			for oi, o in ipairs(objs) do
				if o.kind == goal[1] then
					seen = seen + 1
					if seen == goal.n then
						local name = goal[1] == "item" and goal.id and itemName(goal.id)
						if not used[oi] and o.need == goal[2] and not (name and o.text and not o.text:find(name, 1, true)) then
							used[oi], out[gi], how[gi] = true, o, "place"
						end
						break
					end
				end
			end
		end
	end
	return out, how
end

-- A goal of the data with what the game says about it. An item goal also counts the bags (the game counts its
-- objective by them): an objective found by its place that does not fit them is another one, and without an objective
-- the bags tell the progress. Done only where the game says so: the quest complete, the objective finished, or the
-- bags holding enough.
local function progress(goal, o, how, quest, index)
	local entry = { kind = goal[1], count = goal[2], n = goal.n, of = goal.of, item = goal.id, stops = goal.stops,
		pts = goal.pts, quest = quest, index = index, done = quest.complete, known = false }
	local bag = goal[1] == "item" and goal.id and bagCount(goal.id) or nil
	local need = o and o.need or goal[2]
	if o and bag and how == "place" and o.have and math.min(o.have, need) ~= math.min(bag, need) then
		o, need = nil, goal[2]
	end
	if o then
		entry.how, entry.text, entry.have, entry.need = how, o.text, o.have, o.need
		if o.finished ~= nil then
			entry.known, entry.done = true, quest.complete or o.finished
		elseif bag then
			entry.known, entry.done = true, quest.complete or bag >= need
			entry.have, entry.need = entry.have or math.min(bag, need), need
		end
	elseif bag then
		entry.how, entry.known, entry.done = "bag", true, quest.complete or bag >= need
		entry.have, entry.need = math.min(bag, need), need
	end
	return entry
end

-- What the map shows of a dungeon's quests: which goals are open (their dots, the marks at the stops, the "!").
local function shown(list)
	local parts = {}
	for _, quest in ipairs(list) do
		parts[#parts + 1] = quest.id .. (quest.complete and "+" or "")
		for _, goal in ipairs(quest.goals) do
			parts[#parts + 1] = goal.done and "d" or "o"
		end
	end
	return table.concat(parts, "|")
end

-- Gives the quests with an open goal their colors: a quest keeps its color as long as it has one, whatever else is
-- accepted or done meanwhile; a new one takes the first color that is free.
local function giveColors(key, list)
	local before, now, used, new = slots[key] or {}, {}, {}, {}
	for _, quest in ipairs(list) do
		local open = false
		for _, goal in ipairs(quest.goals) do
			open = open or not goal.done
		end
		local slot = open and before[quest.id]
		if slot then
			now[quest.id], used[slot] = slot, true
		elseif open then
			new[#new + 1] = quest.id
		end
	end
	local slot = 1
	for _, id in ipairs(new) do
		while used[slot] do slot = slot + 1 end
		now[id], used[slot] = slot, true
	end
	slots[key] = now
end

-- The quests of the log with goals in this dungeon, each with its goals and what the game says about them:
-- { { id, key, title, complete, goals = { { kind, count, n, of, item, stops, pts, quest, index, done, known, how,
--   text, have, need }, ... } }, ... }
function QuestGoals:Active(key)
	if not key then return {} end
	if cache[key] then return cache[key] end
	local list = {}
	local data = DR.QuestData and DR.QuestData[key]
	if data then
		for id, goals in pairs(data) do
			if onQuest(id) then
				local api = C_QuestLog
				local quest = { id = id, key = key, title = title(id), complete = api and call(api.IsComplete, id) == true,
					goals = {} }
				local matched, how = match(key, goals, objectives(id) or {})
				for gi, goal in ipairs(goals) do
					quest.goals[gi] = progress(goal, matched[gi], how[gi], quest, gi)
				end
				list[#list + 1] = quest
			end
		end
		table.sort(list, function(a, b) return a.id < b.id end)
	end
	giveColors(key, list)
	cache[key] = list
	drawn[key] = drawn[key] or shown(list)
	return list
end

-- The color of a quest on the map and in the tooltips (since 1.8.1).
local function colorOf(quest)
	local slot = slots[quest.key] and slots[quest.key][quest.id] or 1
	return COLORS[(slot - 1) % #COLORS + 1]
end

-- The colors of the quests a dot or mark stands for, in the order of its goals: at most three, the tooltip names them all.
function QuestGoals:Colors(goals)
	local colors, seen = {}, {}
	for _, goal in ipairs(goals) do
		if not seen[goal.quest.id] and #colors < 3 then
			seen[goal.quest.id] = true
			colors[#colors + 1] = colorOf(goal.quest)
		end
	end
	return colors[1], colors[2], colors[3]
end

-- Whether a quest of the log still needs something in this dungeon (its dots and marks, the line in the key to the signs).
function QuestGoals:HasOpen(key)
	for _, quest in ipairs(self:Active(key)) do
		for _, goal in ipairs(quest.goals) do
			if not goal.done then return true end
		end
	end
	return false
end

-- The open goals of the quests of the log in this dungeon, quest by quest (the tooltip of the "!", since 1.6.0).
function QuestGoals:Open(key)
	local list = {}
	for _, quest in ipairs(self:Active(key)) do
		for _, goal in ipairs(quest.goals) do
			if not goal.done then list[#list + 1] = goal end
		end
	end
	return list
end

-- Whether the addon knows quest goals in this dungeon: the "!" on the map stands there whatever the log holds (since
-- the quest review of 04.12.2026), so the quest goals can be switched on and off before the first quest.
function QuestGoals:Has(key)
	return key ~= nil and DR.QuestData ~= nil and DR.QuestData[key] ~= nil
end

-- Whether the game tells if the quests of this dungeon are in the log: a secret or missing answer is unknown, not none.
function QuestGoals:LogAnswers(key)
	local data = key and DR.QuestData and DR.QuestData[key]
	local id = data and next(data)
	local api = C_QuestLog
	return id ~= nil and api ~= nil and type(call(api.IsOnQuest, id)) == "boolean"
end

-- The open goals a stop of a route stands for (or a default stop's English name), or nil: its boss is the goal or drops
-- it, also where many bosses drop the item (since the quest work of 04.12.2026; before, those stops got only a dot,
-- hidden under the stop).
function QuestGoals:AtStop(key, stop)
	if type(stop) == "string" then stop = { name = stop } end
	if type(stop) ~= "table" then return nil end
	local found
	for _, quest in ipairs(self:Active(key)) do
		for _, goal in ipairs(quest.goals) do
			if not goal.done and goal.stops then
				for _, name in ipairs(goal.stops) do
					if sameStop(key, stop, name) then
						found = found or {}
						found[#found + 1] = goal
						break
					end
				end
			end
		end
	end
	return found
end

-- The places of the open goals on a floor: { { u, v, goals = { goal, ... } }, ... }; places closer than GRID come once,
-- with all their goals. A boss of a goal that the route shown lacks (an own route, or another route of the dungeon)
-- gets a dot where its default route has it; a boss the route has gets the mark at its stop wherever the stop is now
-- (AtStop; the data name the stops instead of a copy of their place, which a moved stop would leave behind).
function QuestGoals:Places(key, floor, route)
	local places, at = {}, {}
	-- boss: the stop a dot stands for, named in its tooltip (since the quest work of 04.12.2026)
	local function add(u, v, goal, boss)
		local id = math.floor(u * GRID + 0.5) .. ":" .. math.floor(v * GRID + 0.5)
		local place = at[id]
		if not place then
			place = { u = u, v = v, goals = {} }
			at[id] = place
			places[#places + 1] = place
		end
		place.boss = place.boss or boss
		for _, other in ipairs(place.goals) do
			if other == goal then return end
		end
		place.goals[#place.goals + 1] = goal
	end
	for _, quest in ipairs(self:Active(key)) do
		for _, goal in ipairs(quest.goals) do
			if not goal.done then
				local pts = goal.pts and goal.pts[floor]
				for i = 1, pts and #pts - 1 or 0, 2 do
					add(pts[i], pts[i + 1], goal)
				end
				for _, name in ipairs(goal.stops or {}) do
					local stop, own = stopFor(key, route, name)
					if stop and stop.x and stop.y and DR.OnFloor(stop, floor) and not own then
						add(stop.x, stop.y, goal, stop)
					end
				end
			end
		end
	end
	return places
end

-- The goal as the quest log has it now: the map is drawn again only when what it shows changes (shown), so the goal a
-- dot or mark holds may be older than the progress.
local function fresh(goal)
	local quest = goal.quest
	for _, now in ipairs(QuestGoals:Active(quest.key)) do
		if now.id == quest.id then return now.goals[goal.index] or goal end
	end
	return goal
end

-- The map levels a goal shows on, in the order of the dungeon's levels: its dots, and its boss at the stop of the route
-- shown or, where that lacks it, of the default route (as the map draws them, Places and AtStop).
local function levelsOf(key, goal, route)
	local list = {}
	local dungeon = DR:GetDungeon(key)
	for _, floor in ipairs(dungeon and dungeon.floors or {}) do
		local here = goal.pts ~= nil and goal.pts[floor] ~= nil
		for _, name in ipairs(not here and goal.stops or {}) do
			local stop = stopFor(key, route, name)
			if stop and DR.OnFloor(stop, floor) then
				here = true
				break
			end
		end
		if here then list[#list + 1] = floor end
	end
	return list
end

-- The goals in a tooltip: the quest's title in the color of its dots (since 1.8.1), below each goal with the game's words
-- and progress (or the count in the bags), or a line saying the progress is unknown. With a floor (the "!", since 1.6.0) a
-- goal that shows only on other levels of the map says which.
function QuestGoals:AddLines(tooltip, goals, floor, route)
	local last
	for _, old in ipairs(goals) do
		local goal = fresh(old)
		if goal.quest.id ~= last then
			last = goal.quest.id
			local color = colorOf(goal.quest)
			tooltip:AddLine(goal.quest.title or L["Quest"], color[1], color[2], color[3], true)
		end
		local text = goal.known and goal.text
		if goal.known and not text and goal.have and goal.need then
			local name = goal.item and itemName(goal.item)
			text = (name and (name .. ": ") or "") .. goal.have .. "/" .. goal.need
		end
		if text then
			tooltip:AddLine(text, 1, 1, 1, true)
		else
			tooltip:AddLine(L["Quest goal, progress unknown"], 0.75, 0.75, 0.75, true)
		end
		if floor then
			local names, here = {}, false
			for _, level in ipairs(levelsOf(goal.quest.key, goal, route)) do
				if level == floor then here = true end
				names[#names + 1] = DR:GetFloorName(level)
			end
			if not here and #names > 0 then
				tooltip:AddLine(L["On another map level"] .. ": " .. table.concat(names, ", "), 0.7, 0.7, 0.7, true)
			end
		end
	end
end

-- For /fdr quests: what the addon knows and what the game says, to check the display (with how each goal found its
-- objective: by name, by place, or the bags).
function QuestGoals:Describe(key)
	local data = key and DR.QuestData and DR.QuestData[key]
	if not key then
		return { "quests: no dungeon shown or entered" }
	end
	local setting = DR.db and DR.db.showQuests == false and "off" or "on"
	if not data then -- not "0" and "none of these quests is in your log": the addon knows no goals here (raids)
		return { ("quests: dungeon %s, the addon has no quest goals here yet, setting %s")
			:format(key, setting) }
	end
	local count = 0
	for _ in pairs(data) do
		count = count + 1
	end
	local lines = { ("quests: dungeon %s, quests of the addon with goals here %d, setting %s"):format(key, count, setting) }
	for _, quest in ipairs(self:Active(key)) do
		lines[#lines + 1] = ("%d %s%s"):format(quest.id, quest.title or "?", quest.complete and " (complete)" or "")
		for _, goal in ipairs(quest.goals) do
			local floors = {}
			for floor, pts in pairs(goal.pts or {}) do
				floors[#floors + 1] = floor .. ":" .. math.floor(#pts / 2)
			end
			table.sort(floors)
			local state = "unknown"
			if goal.known then
				state = goal.text or (tostring(goal.have) .. "/" .. tostring(goal.need))
			end
			lines[#lines + 1] = ("  %s %s x%d%s: %s%s%s%s%s"):format(goal.kind, tostring(goal.n), goal.count,
				goal.item and (" item " .. goal.item) or "", state, goal.how and (" (by " .. goal.how .. ")") or "",
				goal.done and ", done" or "",
				goal.stops and (", stops " .. table.concat(goal.stops, "/")) or "",
				#floors > 0 and (", places " .. table.concat(floors, " ")) or "")
		end
		local objs = objectives(quest.id)
		if objs then
			local parts = {}
			for _, o in ipairs(objs) do
				local state = o.finished == true and "finished" or o.finished == false and "open" or "finished ?"
				parts[#parts + 1] = ("%s %s/%s %s%s"):format(o.kind or "?", tostring(o.have), tostring(o.need), state,
					o.text and (" \"" .. o.text .. "\"") or "")
			end
			lines[#lines + 1] = "  game: " .. (#parts > 0 and table.concat(parts, "; ") or "no objectives")
		else
			lines[#lines + 1] = "  game: no answer about the objectives"
		end
	end
	if #lines == 1 then
		lines[2] = self:LogAnswers(key) and "  none of these quests is in your log"
			or "  the game does not answer which quests are in your log"
	end
	return lines
end

-- The quest log changed: the map follows when what it shows would change (each dungeon looked at so far); a new
-- count alone is read by the tooltips (fresh).
local pending = false

function QuestGoals:Changed()
	pending = false
	local keys = {}
	for key in pairs(cache) do
		keys[#keys + 1] = key
	end
	for _, key in ipairs(keys) do
		cache[key] = nil
	end
	for _, key in ipairs(keys) do
		local now = shown(self:Active(key))
		if now ~= drawn[key] then
			drawn[key] = now
			DR:Fire("QUESTS_CHANGED", key)
		end
	end
end

local function later()
	if pending then return end
	pending = true
	if not pcall(C_Timer.After, THROTTLE, function() QuestGoals:Changed() end) then
		QuestGoals:Changed()
	end
end

-- The game loads names of all kinds of items and quests (bags, chat links): only the ones asked for above matter
-- (ITEM_DATA_LOAD_RESULT: an item's name came, so an objective may now be found by it). BAG_UPDATE_DELAYED (since the
-- quest work of 04.12.2026): a goal the game has no objective for counts the bags, and the bags change without the log.
local frame = CreateFrame("Frame")
for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_DATA_LOAD_RESULT",
	"ITEM_DATA_LOAD_RESULT", "BAG_UPDATE_DELAYED" }) do
	pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", function(_, event, id)
	id = DR.Safe(id)
	if event == "ITEM_DATA_LOAD_RESULT" and not (id and askedItem[id]) then return end
	if event == "QUEST_DATA_LOAD_RESULT" and not (id and asked[id]) then return end
	later()
end)
