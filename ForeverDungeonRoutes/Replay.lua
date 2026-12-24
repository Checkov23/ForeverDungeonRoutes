local _, DR = ...
local L = DR.L
local Guide = DR.Guide

-- Replays (since 1.8.0): how the fastest raids played a boss, on the plan of its guide. The fights (Data/Replays.lua, written
-- by werkzeug/replays.py) come from Warcraft Logs, which allowed it. Under every replay stands where it is from, with the link
-- to its report; players are a class and a role, their names are not in the addon.
--
-- A replay becomes the same kind of table as a guide, so Guide.lua, GuideStage.lua and GuidePage.lua play both. Only its ways
-- are packed: five characters a point, the tenths of a second since the point before, then x and y.

local Replay = {}
DR.Replay = Replay

local SITE = "https://forever.warcraftlogs.com"
local ZONES = { hyjalsummit = 3002, barrowdeeps = 3003, onyxia = 3001 } -- the site's numbers of the raids in its rankings
local BOSSES = { onyxia = 251084 } -- and of a boss where it is not the game's
local WIDE, STEPS = 300, 8280 -- yards from one side to the other, in so many steps
local NONE = {}

-- The replays of a boss, the fastest first: { guild, server, region, time, day, code, fight }.
function Replay:List(key)
	return key and DR.ReplayData and DR.ReplayData[key] or NONE
end

local function digit(byte)
	return byte > 92 and byte - 36 or byte - 35 -- from "#" to "~" without the backslash
end

local function readPath(text)
	local path = { t = {}, x = {}, y = {} }
	local t, n = 0, 0
	for i = 1, #text, 5 do
		local a, b, c, d, e = text:byte(i, i + 4)
		t, n = t + digit(a), n + 1
		path.t[n] = t / 10
		path.x[n] = (digit(b) * 91 + digit(c)) / STEPS * WIDE - WIDE / 2
		path.y[n] = (digit(d) * 91 + digit(e)) / STEPS * WIDE - WIDE / 2
	end
	return path
end

local current

-- The replay with this number of a boss, ready to play; nil where there is none.
function Replay:Get(key, number)
	local source = self:List(key)[number]
	if not source then return nil end
	if current and current.replay == source then return current end
	local guide = Guide:Get(key)
	if not guide then return nil end
	local g = source.make()
	g.key, g.number, g.replay, g.half, g.text = key, number, source, guide.half, guide.text
	-- what the guide knows of a creature (size, face, name in every language) is not written twice
	for kind, npc in pairs(g.npcs) do
		if not npc[2] then
			local as
			for name, known in pairs(guide.npcs) do
				if known[1] == npc[1] and (not as or name < as) then as = name end
			end
			g.npcs[kind] = guide.npcs[as] or { npc[1], 2, 0 }
		end
	end
	for _, step in ipairs(g.steps) do step.lines = NONE end
	current = Guide.Ready(g, readPath)
	return current
end

-- "1:38"; whole seconds as on Warcraft Logs, not rounded up
function Replay.Clock(seconds)
	seconds = math.floor(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- "2026-12-24" the way the player's country writes a day.
function Replay.Day(text)
	local year, month, day = (text or ""):match("^(%d+)%-(%d+)%-(%d+)$")
	if not year or not FormatShortDate then return text or "" end
	return FormatShortDate(tonumber(day), tonumber(month), tonumber(year))
end

-- The report of a replay and the ranking of a boss on Warcraft Logs.
function Replay:ReportLink(source)
	return ("%s/reports/%s?fight=%d&view=replay"):format(SITE, source.code, source.fight)
end

function Replay:RankingLink(dungeonKey, key)
	local zone = ZONES[dungeonKey]
	for encounter, itsKey in pairs(DR.GuideKeys or NONE) do
		if itsKey == key and zone then
			return ("%s/zone/rankings/%d?boss=%d&metric=speed"):format(SITE, zone, BOSSES[key] or encounter)
		end
	end
	return nil
end

-- The game cannot open web pages: the link stands ready to be copied.
function Replay:ShowLink(title, link)
	DR.Dialog.AskLine(title, L["The game cannot open web pages. Copy the link with Ctrl+C (Mac: Cmd+C) and open it in your browser."], link)
end
