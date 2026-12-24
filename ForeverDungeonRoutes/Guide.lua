local _, DR = ...
local L = DR.L

-- Boss guides (since 1.8.0): a click on a boss plays the fight as a short film seen from above. This file knows what
-- stands where at a moment; GuideStage.lua draws it, GuidePage.lua is the page with the steps and the player, Board.lua
-- what the raid leader draws on it. Nothing here moves by itself: every value follows from the guide and a time, so the
-- film can be stopped, jumped through and played backwards. A replay of a real raid (Replay.lua) is the same kind of table
-- and is read and shown by the same parts.
--
-- The data (Data/Guides.lua, written by werkzeug/guides.py) is in seconds and in yards from the middle of the arena's
-- picture, x to the east, y to the north; angles as on a compass (0 north, 90 east).

local Guide = {}
DR.Guide = Guide

Guide.ROLES = { "tank", "healer", "melee", "ranged" }
-- the figure of the raid that stands for whoever watches
Guide.VIEWER = { tank = "T1", healer = "H1", melee = "M1", ranged = "R1" }

local floor, sin, cos, atan2, sqrt, rad, deg = math.floor, math.sin, math.cos, math.atan2, math.sqrt, math.rad, math.deg

-- Which bosses have a guide ----------------------------------------------------------------------------

-- The guide of a stop of a route, by the boss's encounter; nil where there is none.
function Guide:KeyOf(stop)
	if not stop or not stop.encounters or not DR.GuideKeys then return nil end
	for _, id in ipairs(stop.encounters) do
		if DR.GuideKeys[id] then return DR.GuideKeys[id] end
	end
	return nil
end

-- The guides of a route, in the order of its stops: { { key, index of the stop }, ... }
function Guide:OfRoute(route)
	local list, seen = {}, {}
	for i, stop in ipairs(route and route.stops or {}) do
		local key = self:KeyOf(stop)
		if key and not seen[key] then
			seen[key] = true
			list[#list + 1] = { key = key, index = i }
		end
	end
	return list
end

-- Reading ------------------------------------------------------------------------------------------------

local function number(text)
	return tonumber(text)
end

-- "0 9.8 -0.4;1.6 3 0": times and places of a figure
local function readPath(text)
	local path = { t = {}, x = {}, y = {} }
	for t, x, y in text:gmatch("(%-?[%d.]+) (%-?[%d.]+) (%-?[%d.]+)") do
		local n = #path.t + 1
		path.t[n], path.x[n], path.y[n] = number(t), number(x), number(y)
	end
	return path
end

-- "0 270;1.2 T1": from when on it is which value (a number or a name)
local function readList(text)
	local list = {}
	for t, value in text:gmatch("(%-?[%d.]+) ([^;]+)") do
		list[#list + 1] = { number(t), number(value) or value }
	end
	return list
end

-- "18.4 26.6;40": from when to when a figure is there
local function readSpans(text)
	local spans = {}
	for part in text:gmatch("[^;]+") do
		local from, to = part:match("^(%-?[%d.]+) ?(%-?[%d.]*)$")
		spans[#spans + 1] = { number(from), number(to) or math.huge }
	end
	return spans
end

-- Everything of a guide or a replay that is written as text, read; pathOf reads the way of a figure.
function Guide.Ready(g, pathOf)
	g.paths, g.looks, g.lives, g.kinds, g.targets = {}, {}, {}, {}, {}
	g.raid, g.foes = {}, {}
	for name, text in pairs(g.move) do g.paths[name] = pathOf(text) end
	for name, text in pairs(g.look or {}) do g.looks[name] = readList(text) end
	for name, text in pairs(g.life or {}) do g.lives[name] = readSpans(text) end
	for name, text in pairs(g.kind or {}) do -- "0 K1;20 K2", or the one kind it always is
		g.kinds[name] = text:find(" ", 1, true) and readList(text) or { { 0, text } }
	end
	for name, text in pairs(g.focus or {}) do g.targets[name] = readList(text) end
	for name in pairs(g.paths) do
		local list = g.kinds[name] and g.foes or g.raid
		list[#list + 1] = name
	end
	table.sort(g.foes)
	table.sort(g.raid)
	g.move, g.look, g.life, g.kind, g.focus = nil, nil, nil, nil, nil
	g.phases = 1
	for _, step in ipairs(g.steps) do g.phases = math.max(g.phases, step.phase or 1) end
	g.bosses = 0 -- how many figures are bosses (B, B2, ...)
	for _, name in ipairs(g.foes) do
		if name:sub(1, 1) == "B" then g.bosses = g.bosses + 1 end
	end
	-- the fight is on from the first time the boss turns to somebody or casts
	g.pull = g.casts and g.casts[1] and g.casts[1][1] or 3
	for _, turn in ipairs(g.looks.B or {}) do
		if type(turn[2]) == "string" then g.pull = math.min(g.pull, turn[1]) break end
	end
	-- when the last boss has fallen; nil where one of them stays to the end
	g.down = g.bosses > 0 and 0 or nil
	for _, name in ipairs(g.foes) do
		if g.down and name:sub(1, 1) == "B" then
			local spans = g.lives[name]
			local to = spans and spans[#spans][2] or math.huge
			g.down = to < math.huge and math.max(g.down, to) or nil
		end
	end
	-- Two spells can be shown at once. Each keeps its bar for all of its time: the upper one if that is free, else the lower
	-- one, else it waits for the first that is.
	-- And one that ends because its caster dies was not interrupted.
	local free = { -1, -1 }
	for _, cast in ipairs(g.casts or {}) do
		for _, span in ipairs(cast.cut and g.lives[cast[3]] or {}) do
			if math.abs(span[2] - cast.cut) < 0.5 then cast.fell = true end
		end
		local row = (free[1] <= cast[1] or free[2] > cast[1] and free[1] <= free[2]) and 1 or 2
		local from, stop = math.max(cast[1], free[row]), cast.cut or cast[2]
		if from < stop then cast.row, cast.from, free[row] = row, from, stop end
	end
	return g
end

local current

-- A guide, ready to play. The last one stays; its data is built anew when another boss is opened.
function Guide:Get(key)
	if current and current.key == key then return current end
	local make = DR.GuideData and DR.GuideData[key]
	if not make then return nil end
	local g = make()
	g.key = key
	g.text = DR.GuideText and DR.GuideText[key] or {}
	current = Guide.Ready(g, readPath)
	return current
end

-- Texts --------------------------------------------------------------------------------------------------

-- The name of a spell in the client's language, from the client's own tables; a replay can have spells the guide does not name.
function Guide:SpellName(g, id)
	local name = g.text.spells and g.text.spells[id]
	if not name and C_Spell and C_Spell.GetSpellName then name = DR.Safe(C_Spell.GetSpellName(id)) end
	return name or "?"
end

-- A text of the guide; {1250494} in it becomes the spell's name, in color where one is given ("ffd100"). n: its number, or
-- the text itself.
function Guide:Text(g, n, color)
	local text = type(n) == "string" and n or n and g.text[n]
	if not text then return "" end
	return (text:gsub("{(%d+)}", function(id)
		local name = self:SpellName(g, number(id))
		return color and ("|cff" .. color .. name .. "|r") or name
	end))
end

-- What a creature is called. A replay also has some the guide does not tell of, under the English name of the log. The client
-- knows those in its own language, though it has to ask the server first: until then the English name stays.
local called, askAgain = {}, {}
function Guide:CreatureName(g, kind)
	if type(kind.name) ~= "string" then return self:Text(g, kind.name) end
	local npc = kind[1]
	if not called[npc] and C_TooltipInfo and C_TooltipInfo.GetHyperlink and GetTime() >= (askAgain[npc] or 0) then
		askAgain[npc] = GetTime() + 2
		local ok, data = pcall(C_TooltipInfo.GetHyperlink, "unit:Creature-0-0-0-0-" .. npc .. "-0000000000")
		data = ok and DR.Safe(data)
		local line = type(data) == "table" and type(DR.Safe(data.lines)) == "table" and data.lines[1]
		local name = line and DR.Safe(line.leftText)
		if type(name) == "string" and name ~= "" then called[npc] = name end
	end
	return called[npc] or kind.name
end

-- What a step is called: its title, in a replay the spell of the boss or who died there.
function Guide:Title(g, step)
	if step.title then return self:Text(g, step.title) end
	if step[1] == "spell" then return self:SpellName(g, step.spells[1]) end
	if step[1] == "dead" then return L["Dies: %s"]:format(self:ClassName(g, step.who)) end
	if step[1] == "phase" then return L["Phase %d"]:format(step.phase or 1) end
	return L["Pull"]
end

-- The class of a player in a replay, in the client's language and with its colour; the role where the class is unknown.
function Guide:ClassName(g, name)
	local class = g.class and g.class[name]
	local text = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or self:RoleName(self.RoleOf(name))
	return text, class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] or nil
end

-- The role of a figure of the raid, by the letter of its name.
function Guide.RoleOf(name)
	local letter = name:sub(1, 1)
	return letter == "T" and "tank" or letter == "H" and "healer" or letter == "M" and "melee" or "ranged"
end

-- Whether a line is for whoever plays this role: lines without a role are for everybody.
function Guide:IsFor(role, wanted)
	return role == nil or role == wanted or (role == "dps" and (wanted == "melee" or wanted == "ranged"))
end

-- Where and when -------------------------------------------------------------------------------------------

-- The last entry of a list { { time, ... }, ... } that has begun.
local function latest(list, t)
	local found
	for i = 1, #list do
		if list[i][1] > t then break end
		found = i
	end
	return found
end

-- The place of a figure at a time, in yards, and whether it walks: places from a log always tremble a little, under a yard a
-- second somebody stands. Nil for a name the guide does not have.
function Guide:Place(g, name, t)
	local path = g.paths[name]
	if not path then return nil end
	local T = path.t
	local n = #T
	if t <= T[1] then return path.x[1], path.y[1], false end
	if t >= T[n] then return path.x[n], path.y[n], false end
	local low, high = 1, n
	while high - low > 1 do
		local middle = floor((low + high) / 2)
		if T[middle] <= t then low = middle else high = middle end
	end
	local span = T[high] - T[low]
	local f = span > 0 and (t - T[low]) / span or 1
	local dx, dy = path.x[high] - path.x[low], path.y[high] - path.y[low]
	return path.x[low] + dx * f, path.y[low] + dy * f, dx * dx + dy * dy > span * span
end

-- A place: a figure's name or a fixed point { x, y }.
function Guide:Point(g, where, t)
	if type(where) == "table" then return where[1], where[2] end
	return self:Place(g, where, t)
end

-- The compass angle from one point to another.
function Guide.Angle(x0, y0, x1, y1)
	return deg(atan2(x1 - x0, y1 - y0)) % 360
end

local TURN = 0.35 -- a turn takes so many seconds

local function facingOf(self, g, name, entry, t)
	local to = entry[2]
	if type(to) ~= "string" then return to end
	local x0, y0 = self:Place(g, name, t)
	local x1, y1 = self:Place(g, to, t)
	if not x1 then return 180 end
	return Guide.Angle(x0, y0, x1, y1)
end

-- The shorter way round from one angle to another, -180 to 180.
local function way(from, to)
	return (to - from + 180) % 360 - 180
end

-- Where an enemy looks: a figure it follows with its eyes, or an angle; it turns in TURN seconds.
function Guide:Facing(g, name, t)
	local list = g.looks[name]
	local i = list and latest(list, t)
	if not i then return 180 end
	local now = facingOf(self, g, name, list[i], t)
	local since = t - list[i][1]
	if i > 1 and since < TURN then
		-- which way round is settled where the turn begins: whom it turns to may walk on meanwhile
		local before = facingOf(self, g, name, list[i - 1], list[i][1])
		local first = facingOf(self, g, name, list[i], list[i][1])
		return (before + (way(before, first) + way(first, now)) * since / TURN) % 360
	end
	return now
end

-- The figure an enemy looks at; nil while it looks into a direction.
function Guide:Watched(g, name, t)
	local list = g.looks[name]
	local i = list and latest(list, t)
	local to = i and list[i][2]
	return type(to) == "string" and to or nil
end

-- Whether an enemy is there, and how far it has come in or gone out (0 to 1, for a soft appearance).
local FADE = 0.4
function Guide:Presence(g, name, t)
	local spans = g.lives[name]
	if not spans then return 1 end
	for i = 1, #spans do
		local from, to = spans[i][1], spans[i][2]
		if t >= from and t < to + FADE then
			if t >= to then return 1 - (t - to) / FADE end
			return from <= 0 and 1 or math.min(1, (t - from) / FADE)
		end
	end
	return 0
end

-- What an enemy is at a time: its entry in npcs { creature, size in yards, display, name = }.
function Guide:Kind(g, name, t)
	local list = g.kinds[name]
	local i = list and (latest(list, t) or 1)
	return i and g.npcs[list[i][2]] or nil
end

function Guide:Target(g, name, t)
	local list = g.targets[name]
	local i = list and latest(list, t)
	local target = i and list[i][2]
	return target ~= "-" and target or nil
end

-- Steps ----------------------------------------------------------------------------------------------------

function Guide:StepAt(g, t)
	for i = #g.steps, 1, -1 do
		if t >= g.steps[i][2] then return i end
	end
	return 1
end

function Guide:StepStart(g, index)
	local step = g.steps[index]
	return step and step[2] or 0
end

-- The two lines on the plan: what happens (for everybody) and what the viewer's role does; numbers of texts, and which
-- line of the step each is.
function Guide:Lines(g, t, role)
	local step = g.steps[self:StepAt(g, t)]
	local all, own, allIndex, ownIndex
	for i, line in ipairs(step.lines) do
		if line[1] and step[2] + line[1] <= t then
			if not line[3] then
				all, allIndex = line[2], i
			elseif self:IsFor(line[3], role) then
				own, ownIndex = line[2], i
			end
		end
	end
	return all, own, allIndex, ownIndex
end

-- What the plan shows at a time (yards: left, bottom, right, top): every step has its own cut-out, and the view glides
-- there in the first moments of the step.
local GLIDE = 1.3
Guide.GLIDE = GLIDE
local function viewIn(g, i, t)
	local v = g.steps[i].view
	local since = t - g.steps[i][2]
	if i == 1 or since >= GLIDE then return v[1], v[2], v[3], v[4] end
	-- from where the view really was: in a replay a step can be shorter than the way to it
	local left, bottom, right, top = viewIn(g, i - 1, g.steps[i][2])
	local f = since / GLIDE
	f = f * f * (3 - 2 * f)
	return left + (v[1] - left) * f, bottom + (v[2] - bottom) * f, right + (v[3] - right) * f, top + (v[4] - top) * f
end

function Guide:View(g, t)
	return viewIn(g, self:StepAt(g, t), t)
end

-- The boss's health in percent, as far as the guide tells it.
function Guide:Health(g, t)
	local step = g.steps[self:StepAt(g, t)]
	if not step.hp then return nil end
	if g.down and t >= g.down then return 0 end
	local f = math.min(1, math.max(0, (t - step[2]) / step[3]))
	return step.hp[1] + (step.hp[2] - step.hp[1]) * f
end

-- The viewer's role -------------------------------------------------------------------------------------------

-- What a class does by the talent tree with the most points, where the game assigned no role (a raid put together by hand).
local BY_TREE = {
	WARRIOR = { "melee", "melee", "tank" },
	PALADIN = { "healer", "tank", "melee" },
	HUNTER = { "ranged", "ranged", "ranged" },
	ROGUE = { "melee", "melee", "melee" },
	PRIEST = { "healer", "healer", "ranged" },
	SHAMAN = { "ranged", "melee", "healer" },
	MAGE = { "ranged", "ranged", "ranged" },
	WARLOCK = { "ranged", "ranged", "ranged" },
	DRUID = { "ranged", "melee", "healer" },
}
local FALLBACK = { PRIEST = "healer", PALADIN = "healer", SHAMAN = "healer", DRUID = "healer" }

local function talentTree()
	local info = C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo
	if not info then return nil end
	local best, most = nil, 0
	for tree = 1, 3 do
		local ok, _, _, _, _, _, _, points = pcall(info, tree)
		points = ok and DR.Safe(points)
		if type(points) == "number" and points > most then best, most = tree, points end
	end
	return best
end

-- The role to give tips for: the player's own choice, else the one the group gave, else by the talents.
function Guide:Role()
	if DR.cdb and DR.cdb.guideRole then return DR.cdb.guideRole end
	local _, class = UnitClass("player")
	class = DR.Safe(class)
	local tree = talentTree()
	local byTree = class and BY_TREE[class] and (tree and BY_TREE[class][tree] or FALLBACK[class] or BY_TREE[class][1])
	local given = DR.Safe(UnitGroupRolesAssigned("player"))
	if given == "TANK" then return "tank" end
	if given == "HEALER" then return "healer" end
	if given == "DAMAGER" and (byTree == "tank" or byTree == "healer") then
		return (class == "PRIEST" or class == "DRUID") and "ranged" or "melee"
	end
	return byTree or "melee"
end

function Guide:SetRole(role)
	DR.cdb.guideRole = role
	DR:Fire("GUIDE_ROLE", role)
end

function Guide:RoleName(role)
	if role == "tank" then return L["Tank"] end
	if role == "healer" then return L["Healer"] end
	if role == "ranged" then return L["Ranged"] end
	return L["Melee"]
end

-- Geometry for the stage and the board ----------------------------------------------------------------------------

-- The point d yards from a point in the direction of a compass angle.
function Guide.Ray(x, y, angle, d)
	local a = rad(angle)
	return x + sin(a) * d, y + cos(a) * d
end

function Guide.Distance(x0, y0, x1, y1)
	return sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
end
