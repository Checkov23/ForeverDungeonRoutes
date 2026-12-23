local _, DR = ...
local L = DR.L

-- Export format: "!FDR1!" followed by base64 of a small line based text:
--   K <key>            dungeon key
--   N <name>
--   P <kind> <floor> <x,y,x,y,...> [title] [wing]
--   S <kind> <floor> <x> <y> <name> [note] [encounterID,encounterID,...] [wing] [skip]
--   O <floor> <x> <y> <text>                 (note)
--   L <floor> <x> <y> <to> <label>           (link to another floor)
-- Fields are tab separated, coordinates are integers 0..10000. The wing (wings in any order, DR:GetNextStopIndex) is only
-- written where there is one, and so is "skip": a boss that may be left out (since 1.7.3) goes out as "optional", what it is
-- for older versions, which pass over the field (as a boss their run would never end without it), and comes back as a boss.
-- The Barrow Deeps had one level until 1.7.3 and has three since 1.7.4. Everything still goes out on the one level, so that
-- nothing is missing for older versions, with today's level as one more field at the end, which they pass over:
--   M 3                                      (the lines below carry today's level)
--   P ... [title] [wing] [level]   S ... [wing] [skip] [level]   O <floor> <x> <y> <text> [level]
--   V <floor> <x> <y> <to> <label> <level>   (as L, between two of the levels: a line older versions do not know)

local PREFIX = "!FDR1!"
local SCALE = 10000
-- text: bytes, not letters. The longest notes of the standard routes have 220 letters, which take up to three bytes each
-- (until 1.6.6 the limit was 200, and many Russian notes lost their end).
local LIMITS = { paths = 300, points = 20000, stops = 120, notes = 200, links = 60, text = 800 }

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_DECODE = {}
for i = 1, 64 do
	B64_DECODE[B64:byte(i)] = i - 1
end

local function base64Encode(data)
	local out = {}
	for i = 1, #data, 3 do
		local a, b, c = data:byte(i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		local c1 = math.floor(n / 262144) % 64
		local c2 = math.floor(n / 4096) % 64
		local c3 = math.floor(n / 64) % 64
		local c4 = n % 64
		out[#out + 1] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1)
			.. (b and B64:sub(c3 + 1, c3 + 1) or "=") .. (c and B64:sub(c4 + 1, c4 + 1) or "=")
	end
	return table.concat(out)
end

local function base64Decode(text)
	text = text:gsub("%s", "")
	if #text % 4 ~= 0 or text:find("[^%w%+/=]") then
		return nil
	end
	local out = {}
	for i = 1, #text, 4 do
		local a, b, c, d = text:byte(i, i + 3)
		local va, vb = B64_DECODE[a], B64_DECODE[b]
		local vc, vd = B64_DECODE[c], B64_DECODE[d]
		if not va or not vb then return nil end
		local n = va * 262144 + vb * 4096 + (vc or 0) * 64 + (vd or 0)
		out[#out + 1] = string.char(math.floor(n / 65536) % 256)
		if c ~= 61 then
			if not vc then return nil end
			out[#out + 1] = string.char(math.floor(n / 256) % 256)
		end
		if d ~= 61 then
			if not vd then return nil end
			out[#out + 1] = string.char(n % 256)
		end
	end
	return table.concat(out)
end

-- The two raids show other map pictures since 1.7.4 (Santiago Reyes' instead of our own drawings), and The Barrow Deeps has
-- three levels instead of one. Points are kept as parts of the picture. In the export they stay on the pictures of 1.7.0,
-- given here as { north min, west min, north max, west max } in the game world: in a raid not everyone has the same version,
-- and a text from before still fits. Own routes from before move along once (DR:MoveSavedRaidRoutes).
local OLD_BARROW = { 40.12, -1036.2, 1607.41, 1313.58 }
local OLD_MAPS = {
	[1030521] = OLD_BARROW, [1030522] = OLD_BARROW, [1030523] = OLD_BARROW,
	[1029811] = { -5931.37, 3263.93, -4139.81, 5949.96 },
	[1029812] = { -5692.5, 3225.15, -4438.08, 5105.86 },
	[1029813] = { -5146.44, 4825.85, -4933.53, 5145.05 },
	[1029814] = { -4849.35, 14172.24, -4714.21, 14374.85 },
}
local OLD_RAIDS = { barrowdeeps = true, hyjalsummit = true }

-- A point of today's map as it was until 1.7.3: floor, u, v on the picture of 1.7.0, 0..1 (older versions take nothing
-- beyond their picture). On every other floor as it is.
function DR.ToOldMap(floor, u, v)
	local old, info = OLD_MAPS[floor], DR.Floors[floor]
	local f = info and info.frame
	if not old or not f then return floor, u, v end
	u, v = u - f[3], v - f[6]
	local det = f[1] * f[5] - f[2] * f[4]
	local north, west = (f[5] * u - f[2] * v) / det, (f[1] * v - f[4] * u) / det
	return old == OLD_BARROW and 1030521 or floor, DR.Clamp((old[4] - west) / (old[4] - old[2]), 0, 1),
		DR.Clamp((old[3] - north) / (old[3] - old[1]), 0, 1)
end

-- And back: floor, u, v on the map of today. level: the one of the three levels of The Barrow Deeps it is on; without it
-- the point goes where a room lies at that place, first on the level last, then in the caves.
function DR.FromOldMap(key, floor, u, v, level, last)
	local old = OLD_MAPS[floor]
	if not old then return floor, u, v end
	local north, west = old[3] - v * (old[3] - old[1]), old[4] - u * (old[4] - old[2])
	if OLD_MAPS[level] ~= old then
		level = last or floor
		if floor == 1030521 then
			for _, id in ipairs({ level, 1030521, 1030522, 1030523 }) do
				local x, y = DR:WorldToFloor(id, north, west)
				if DR.Room:At(key, id, x, y) then return id, x, y end
			end
		end
	end
	return level, DR:WorldToFloor(level, north, west)
end

-- Today's level of a point in The Barrow Deeps, for the field at the end of its line; nil everywhere else.
local function barrowLevel(entry)
	return OLD_MAPS[entry.floor] == OLD_BARROW and entry.floor or nil
end

local function clean(text)
	text = tostring(text or "")
	text = text:gsub("[\t\r\n|]", " ")
	return text:sub(1, LIMITS.text)
end

local function int(v)
	return tostring(math.floor(DR.Clamp(v, 0, 1) * SCALE + 0.5))
end

-- the three fields floor, x, y of an entry
local function place(entry)
	local floor, x, y = DR.ToOldMap(entry.floor, entry.x, entry.y)
	return tostring(floor) .. "\t" .. int(x) .. "\t" .. int(y)
end

-- a line with the fields at its end that only some entries have, up to the last one there is
local function withMore(line, ...)
	local gap = ""
	for i = 1, select("#", ...) do
		local field = select(i, ...)
		gap = gap .. "\t"
		if field then
			line, gap = line .. gap .. field, ""
		end
	end
	return line
end

function DR:ExportRoute(key, route)
	local lines = { "K\t" .. clean(key), "N\t" .. clean(self:GetRouteName(route)) }
	if key == "barrowdeeps" then lines[3] = "M\t3" end
	for _, path in ipairs(route.paths) do
		local nums = {}
		for i = 1, #path.pts - 1, 2 do
			local _, x, y = DR.ToOldMap(path.floor, path.pts[i], path.pts[i + 1])
			nums[i], nums[i + 1] = int(x), int(y)
		end
		local floor = DR.ToOldMap(path.floor, 0, 0)
		lines[#lines + 1] = withMore(table.concat({ "P", path.kind, tostring(floor), table.concat(nums, ","),
			clean(path.title) }, "\t"), path.wing, barrowLevel(path))
	end
	for _, stop in ipairs(route.stops) do
		local fights = {}
		for i, id in ipairs(stop.encounters or {}) do
			fights[i] = tostring(id)
		end
		local skip = stop.kind == "boss" and stop.skip
		local line = table.concat({ "S", skip and "optional" or stop.kind, place(stop),
			clean(stop.name), clean(self.LocText(stop, "note")), table.concat(fights, ",") }, "\t")
		lines[#lines + 1] = withMore(line, stop.wing, skip and "skip", barrowLevel(stop))
	end
	for _, note in ipairs(route.notes) do
		lines[#lines + 1] = withMore(table.concat({ "O", place(note), clean(self.LocText(note, "text")) }, "\t"), barrowLevel(note))
	end
	for _, link in ipairs(route.links or {}) do
		local level = barrowLevel(link)
		lines[#lines + 1] = withMore(table.concat({ level and "V" or "L", place(link), tostring(link.to), clean(link.label) }, "\t"), level)
	end
	return PREFIX .. base64Encode(table.concat(lines, "\n"))
end

local VALID_PATH = { main = true, side = true }
local VALID_STOP = { boss = true, rare = true, optional = true }

local function split(line)
	local fields = {}
	for field in (line .. "\t"):gmatch("([^\t]*)\t") do
		-- no | in imported text: it would start colour codes, links or pictures in WoW texts
		fields[#fields + 1] = (field:gsub("|", ""))
	end
	return fields
end

local function coord(text)
	local n = tonumber(text)
	if not n or n < 0 or n > SCALE then return nil end
	return n / SCALE
end

local function floorID(text)
	local n = tonumber(text)
	if not n or n < 1 or n ~= math.floor(n) then return nil end
	return n
end

local function wingOf(text)
	local n = tonumber(text)
	return n and n >= 1 and n <= 20 and n == math.floor(n) and n or nil
end

local function validKey(key)
	return DR:GetDungeon(key) ~= nil
end

-- Moves a route of the two raids from the pictures of 1.7.0 onto the maps of today. levels: the points already name the
-- level of The Barrow Deeps they are on. Without it a path stays on its level as long as that has a room there (the
-- prison reaches under the caves) and is parted at the change.
local function moveRaidRoute(key, route, levels)
	local function move(floor, u, v, last)
		return DR.FromOldMap(key, floor, u, v, levels and floor, last)
	end
	local paths = {}
	for _, path in ipairs(route.paths) do
		local pts, piece = path.pts, nil
		for i = 1, #pts - 1, 2 do
			local floor, x, y = move(path.floor, pts[i], pts[i + 1], piece and piece.floor)
			if not piece or piece.floor ~= floor then
				piece = {}
				for field, value in pairs(path) do piece[field] = value end
				piece.floor, piece.pts = floor, {}
				if i > 1 then
					local _, u, v = DR.FromOldMap(key, path.floor, pts[i - 2], pts[i - 1], floor)
					piece.pts[1], piece.pts[2] = u, v
				end
				paths[#paths + 1] = piece
			end
			table.insert(piece.pts, x)
			table.insert(piece.pts, y)
		end
	end
	for i = #paths, 1, -1 do
		if #paths[i].pts < 4 then table.remove(paths, i) end -- only its first point was on that level
	end
	route.paths = paths
	for _, list in ipairs({ route.stops, route.notes, route.links or {} }) do
		for _, entry in ipairs(list) do
			entry.floor, entry.x, entry.y = move(entry.floor, entry.x, entry.y)
		end
	end
	DR:RecalcProgress(route)
end

-- Once after the update to 1.7.4: the player's own routes of the two raids, and for each character the own marker there and
-- the stops ticked off by hand in the recording (Recorder.lua). A broken entry is reported and does not hold up the others.
function DR:MoveSavedRaidRoutes()
	local db, cdb = self.db, self.cdb
	local routes, places = not db.raidMaps, not cdb.raidMaps
	db.raidMaps, cdb.raidMaps = true, true
	local function moveSaved(key, route)
		local ok, err = pcall(moveRaidRoute, key, route)
		if not ok then geterrorhandler()(err) end
	end
	for key in pairs(OLD_RAIDS) do
		for _, route in pairs(routes and db.routes[key] or {}) do
			moveSaved(key, route)
		end
		if places then
			local spots = { cdb.markers[key] }
			for _, event in ipairs(cdb.recording and cdb.recording.key == key and cdb.recording.events or {}) do
				if event.floor then spots[#spots + 1] = event end
			end
			moveSaved(key, { paths = {}, stops = {}, notes = spots })
		end
	end
end

-- Returns key, route or nil, error message.
function DR:ImportRoute(text)
	text = strtrim(text or "")
	if text:sub(1, #PREFIX) ~= PREFIX then
		return nil, L["This is not a Forever Dungeon Routes export."]
	end
	local data = base64Decode(text:sub(#PREFIX + 1))
	if not data then
		return nil, L["The text is damaged or incomplete."]
	end
	local key, levels
	local route = { paths = {}, stops = {}, notes = {}, links = {} }
	local points = 0
	for line in data:gmatch("[^\n]+") do
		local f = split(line)
		local tag = f[1]
		if tag == "K" then
			key = f[2]
		elseif tag == "N" then
			route.name = f[2]
		elseif tag == "M" then
			levels = true
		elseif tag == "P" then
			local floor = floorID(levels and f[7] or f[3])
			if not VALID_PATH[f[2]] or not floor then return nil, L["The text is damaged or incomplete."] end
			local pts = {}
			for num in (f[4] or ""):gmatch("[^,]+") do
				local v = coord(num)
				if not v then return nil, L["The text is damaged or incomplete."] end
				pts[#pts + 1] = v
			end
			if #pts >= 4 and #pts % 2 == 0 then
				points = points + #pts / 2
				local title = f[5] ~= "" and f[5] or nil
				table.insert(route.paths, { kind = f[2], floor = floor, title = title, pts = pts, wing = wingOf(f[6]) })
			end
		elseif tag == "S" then
			local floor, x, y = floorID(levels and f[11] or f[3]), coord(f[4]), coord(f[5])
			if not VALID_STOP[f[2]] or not floor or not x or not y then return nil, L["The text is damaged or incomplete."] end
			local note = f[7] ~= "" and f[7] or nil
			local skip = f[10] == "skip" or nil
			local stop = { kind = skip and "boss" or f[2], floor = floor, x = x, y = y, name = f[6] or "", note = note,
				wing = wingOf(f[9]), skip = skip }
			for id in (f[8] or ""):gmatch("%d+") do
				stop.encounters = stop.encounters or {}
				if #stop.encounters < 8 then
					table.insert(stop.encounters, tonumber(id))
				end
			end
			table.insert(route.stops, stop)
		elseif tag == "O" then
			local floor, x, y = floorID(levels and f[6] or f[2]), coord(f[3]), coord(f[4])
			if not floor or not x or not y then return nil, L["The text is damaged or incomplete."] end
			table.insert(route.notes, { floor = floor, x = x, y = y, text = f[5] or "" })
		elseif tag == "L" or tag == "V" then
			local floor, x, y, to = floorID(levels and f[7] or f[2]), coord(f[3]), coord(f[4]), floorID(f[5])
			if not floor or not x or not y or not to then return nil, L["The text is damaged or incomplete."] end
			table.insert(route.links, { floor = floor, x = x, y = y, to = to, label = f[6] or "" })
		end
		if #route.paths > LIMITS.paths or points > LIMITS.points or #route.stops > LIMITS.stops
			or #route.notes > LIMITS.notes or #route.links > LIMITS.links then
			return nil, L["The route is too large."]
		end
	end
	if not key or not validKey(key) then
		return nil, L["The text is damaged or incomplete."]
	end
	-- Only what lies on a floor of this dungeon can be shown.
	local dungeon = self:GetDungeon(key)
	for _, list in ipairs({ route.paths, route.stops, route.notes, route.links }) do
		for i = #list, 1, -1 do
			if self:GetDungeonForFloor(list[i].floor) ~= dungeon then
				table.remove(list, i)
			end
		end
	end
	if OLD_RAIDS[key] then moveRaidRoute(key, route, levels) end
	-- names of the game's bosses come back in the player's language
	for _, stop in ipairs(route.stops) do
		local encounter = self:FindEncounterByName(key, stop.name)
		if encounter and encounter.name == stop.name then
			DR.SetNames(stop, encounter)
		end
	end
	if #route.paths == 0 and #route.stops == 0 and #route.notes == 0 then
		return nil, L["The route is empty."]
	end
	self:RecalcProgress(route)
	return key, route
end
