local _, DR = ...
local L = DR.L

-- Route layout (built-in and user routes share it):
--   id      "default" (or "default:<variant>") for built-in routes, "u<number>" for user routes
--   builtin true for the routes that ship with the addon, they are read-only
--   name    route name; built-in routes are shown as "Standard route" plus their variant name
--   paths   { kind = "main"|"side", floor = uiMapID, t0, t1 (main only), title, pts = { x1, y1, x2, y2, ... } }
--   stops   { kind = "boss"|"rare"|"optional", floor, x, y, name, nameDE (nameFR, ...), note, noteDE,
--             encounters = { encounterID, ... } (the game's boss fights that tick the stop off) }
--             Paths and stops of wings that can be done in any order have wing = number (Hyjal Summit, GetNextStopIndex).
--             skip = true marks a boss on the route that some groups leave out, or whose death the game does not report:
--             the run ends without it too (since 1.7.3, GetNextStopIndex).
--   notes   { floor, x, y, text, textDE }
--   links   { floor, x, y, to = uiMapID, label }
-- Coordinates are normalized to the dungeon map (0..1 across the map art).

-- Texts come in the language of the game client: the English text in a field, the other languages
-- in the same field with a suffix (nameDE, nameFR, ...). The game's own names (bosses, dungeons, map
-- levels, rooms) exist in every language of the client; the notes are written for the routes in English and
-- German and translated into the other languages of the client.
DR.LOCALE_SUFFIXES = { "DE", "FR", "ES", "PT", "RU", "KO", "CN", "TW" }
local SUFFIX = ({ deDE = "DE", frFR = "FR", esES = "ES", esMX = "ES", ptBR = "PT", ruRU = "RU",
	koKR = "KO", zhCN = "CN", zhTW = "TW" })[GetLocale()]

function DR.LocText(entry, field)
	if SUFFIX then
		local text = entry[field .. SUFFIX]
		if not text and entry.area and field == "name" then
			-- a room of which only the game itself has the name in every language (Hyjal Summit's Verdant Labyrinth and
			-- Southern Peaks, Data/Pictures.lua): asked until the game answers, then kept like the other names
			text = DR.Safe(C_Map.GetAreaInfo(entry.area))
			if text ~= "" then entry[field .. SUFFIX] = text end
		end
		if text and text ~= "" then return text end
	end
	return entry[field]
end

-- Takes over a game name in all languages (source), or forgets the other languages (no source),
-- for instance when the player renames a stop.
function DR.SetNames(target, source, field)
	field = field or "name"
	if source then
		target[field] = source[field]
	end
	for _, suffix in ipairs(DR.LOCALE_SUFFIXES) do
		target[field .. suffix] = source and source[field .. suffix] or nil
	end
end

-- Whether a text is one of the names of an entry, in any language, ignoring case, spaces and
-- punctuation. Only ASCII signs are dropped: letters of other scripts (Cyrillic, Hangul, Chinese)
-- are bytes above 127 in UTF-8 and stay.
local function plain(text)
	return ((text or ""):lower():gsub("[%s%p%c]", ""))
end

local function hasName(entry, wanted)
	if wanted == "" then return false end
	if plain(entry.name) == wanted then return true end
	for _, suffix in ipairs(DR.LOCALE_SUFFIXES) do
		if plain(entry["name" .. suffix]) == wanted then return true end
	end
	return false
end

-- The same for other files (since 1.6.0, Quests.lua: a stop of an own route stands for the boss a quest goal names).
function DR.HasName(entry, text)
	return hasName(entry, plain(text))
end

-- Stops and notes can also show on twin floors with the same art (alt = { uiMapID, ... }).
function DR.OnFloor(entry, floor)
	if entry.floor == floor then return true end
	if entry.alt then
		for _, other in ipairs(entry.alt) do
			if other == floor then return true end
		end
	end
	return false
end

function DR:BuildIndex()
	self.byKey, self.byFloor = {}, {}
	for _, dungeon in ipairs(self.Dungeons) do
		self.byKey[dungeon.key] = dungeon
		for _, floor in ipairs(dungeon.floors) do
			self.byFloor[floor] = dungeon
		end
	end
end

function DR:GetDungeon(key)
	return key and self.byKey[key]
end

function DR:GetDungeonForFloor(floor)
	return floor and self.byFloor[floor]
end

function DR:GetKeyForFloor(floor)
	local dungeon = self:GetDungeonForFloor(floor)
	return dungeon and dungeon.key
end

-- All dungeons of an instance (Scarlet Monastery and Dire Maul have several wings).
function DR:GetDungeonsForInstance(instanceID)
	local list = {}
	if not instanceID then return list end
	for _, dungeon in ipairs(self.Dungeons) do
		if dungeon.instanceID == instanceID then
			table.insert(list, dungeon)
		end
	end
	return list
end

function DR:GetKeyName(key)
	local dungeon = self:GetDungeon(key)
	if dungeon then
		return DR.LocText(dungeon, "name")
	end
	return key or ""
end

-- How a dungeon fits a character level, as a colour like quest difficulty (hex RRGGBB): red and
-- orange below the range, green inside, light grey and grey above it.
function DR:GetLevelColor(key, level)
	local dungeon = self:GetDungeon(key)
	if not dungeon or not dungeon.levels or type(level) ~= "number" or level < 1 then return nil end
	local lo, hi = dungeon.levels[1], dungeon.levels[2]
	if level < lo - 2 then return "ff4c4c" end
	if level < lo then return "ff9933" end
	if level <= hi then return "40d040" end
	if level <= hi + 5 then return "d9d9d9" end
	return "8c8c8c"
end

function DR.PlayerLevel()
	local level = DR.Safe(UnitLevel("player"))
	return type(level) == "number" and level or nil
end

-- "18-24", or one number where the range is one level (raids: 60).
function DR:GetLevelRange(key)
	local dungeon = self:GetDungeon(key)
	if not dungeon or not dungeon.levels then return nil end
	local lo, hi = dungeon.levels[1], dungeon.levels[2]
	return lo == hi and tostring(lo) or (lo .. "-" .. hi)
end

function DR:GetLevelText(key)
	local range = self:GetLevelRange(key)
	return range and (L["Level"] .. " " .. range) or nil
end

function DR:GetFloorName(floor)
	local info = self.Floors[floor]
	if info then
		return DR.LocText(info, "name")
	end
	return tostring(floor)
end

-- Map art of a floor: the game's 12 tiles, or for a floor the game has no art for a picture in the
-- addon folder (image = { file, right, bottom }: path below the addon folder and the used part of the
-- texture), drawn by someone named in credit.
function DR.FloorHasArt(floor)
	local info = floor and DR.Floors[floor]
	return info ~= nil and ((info.tiles ~= nil and #info.tiles == 12) or info.image ~= nil)
end

-- Routes ----------------------------------------------------------------------------------

-- A dungeon has one built-in route or a list of them (Stratholme: living and undead side).
function DR:GetBuiltInRoutes(key)
	local builtIn = key and self.DefaultRoutes[key]
	if not builtIn then return {} end
	if builtIn.paths then return { builtIn } end
	return builtIn
end

function DR:GetRoutes(key)
	local list = {}
	if not key then return list end
	for _, route in ipairs(self:GetBuiltInRoutes(key)) do
		table.insert(list, route)
	end
	local user = self.db.routes[key]
	if user then
		local own = {}
		for _, route in pairs(user) do
			table.insert(own, route)
		end
		table.sort(own, function(a, b)
			if (a.created or 0) ~= (b.created or 0) then
				return (a.created or 0) < (b.created or 0)
			end
			return a.id < b.id
		end)
		for _, route in ipairs(own) do
			table.insert(list, route)
		end
	end
	return list
end

function DR:GetRoute(key, id)
	if not key or not id then return nil end
	for _, route in ipairs(self:GetBuiltInRoutes(key)) do
		if route.id == id then return route end
	end
	local user = self.db.routes[key]
	return user and user[id]
end

function DR:GetActiveRoute(key)
	if not key then return nil end
	local route = self:GetRoute(key, self.db.active[key])
	if route then return route end
	return self:GetRoutes(key)[1]
end

function DR:SetActiveRoute(key, id)
	self.db.active[key] = id
	self:Fire("ROUTE_CHANGED", key)
end

function DR:IsBuiltIn(route)
	return route ~= nil and route.builtin == true
end

-- Standard routes for separate parts of one dungeon (Stratholme: the living side on one floor, the undead side on the
-- other). Since 1.3.1 the addon switches between them by itself: on a floor shown where the active standard route has
-- no stop, and at the fight or kill of a boss that only the other route has. Only between standard routes whose stops
-- share no floor, so variants of the same ground (Maraudon, Dire Maul North, the raids' "all bosses" and "efficient")
-- stay as chosen, and never away from an own route. A run clock that is running goes over to the new route; the ticks
-- belong to one route and stay behind with the old one.
local function stopFloors(route)
	local floors = {}
	for _, stop in ipairs(route and route.stops or {}) do
		if stop.floor then floors[stop.floor] = true end
		for _, other in ipairs(stop.alt or {}) do floors[other] = true end
	end
	return floors
end

function DR:RouteHasStopOn(route, floor)
	return floor ~= nil and stopFloors(route)[floor] == true
end

local function separateParts(a, b)
	local floorsA = stopFloors(a)
	for floor in pairs(stopFloors(b)) do
		if floorsA[floor] then return false end
	end
	return true
end

-- The standard route for another part of the dungeon that passes test, when the active one is a standard route
-- that does not; also returns the active route.
local function otherPart(key, test)
	local active = DR:GetActiveRoute(key)
	if not DR:IsBuiltIn(active) or test(active) then return nil end
	for _, route in ipairs(DR:GetBuiltInRoutes(key)) do
		if route ~= active and test(route) and separateParts(active, route) then
			return route, active
		end
	end
	return nil
end

local function switchPart(key, from, to)
	local progress = DR.cdb and DR.cdb.progress[key]
	if progress and progress.routeId == from.id and progress.started and not progress.finished then
		DR.cdb.progress[key] = { routeId = to.id, done = {}, time = time(), started = progress.started }
	end
	DR:SetActiveRoute(key, to.id)
	return to
end

-- A floor is shown (window or small map): the standard route with stops there, if the active one has none (see
-- above). Returns the route switched to, or nil.
function DR:MatchRouteToFloor(key, floor)
	if not key or not floor then return nil end
	local route, active = otherPart(key, function(r) return self:RouteHasStopOn(r, floor) end)
	return route and switchPart(key, active, route)
end

function DR:GetRouteName(route)
	if not route then return "" end
	if route.builtin then
		local name = self.LocText(route, "name")
		if name and name ~= "" then
			return L["Standard route"] .. ": " .. name
		end
		return L["Standard route"]
	end
	if route.name and route.name ~= "" then
		return route.name
	end
	return L["Unnamed route"]
end

local function nextId()
	local id = "u" .. DR.db.nextRouteId
	DR.db.nextRouteId = DR.db.nextRouteId + 1
	return id
end

local function store(key, route)
	DR.db.routes[key] = DR.db.routes[key] or {}
	DR.db.routes[key][route.id] = route
	DR:SetActiveRoute(key, route.id)
	return route
end

function DR:NewRoute(key, name)
	return store(key, {
		id = nextId(), name = name or L["New route"], created = time(),
		paths = {}, stops = {}, notes = {}, links = {},
	})
end

function DR:CopyRoute(key, source)
	local copy = self.DeepCopy(source)
	copy.builtin = nil
	DR.SetNames(copy, nil)
	copy.id = nextId()
	copy.name = self:GetRouteName(source) .. " " .. L["(copy)"]
	copy.created = time()
	copy.basedOn = source.source or source.basedOn
	copy.source = nil
	copy.likes, copy.listHash, copy.listAuthor = nil, nil, nil -- a copy is a route of its own
	return store(key, copy)
end

function DR:AddImportedRoute(key, route)
	route.id = nextId()
	route.created = time()
	return store(key, route)
end

function DR:RenameRoute(key, route, name)
	if self:IsBuiltIn(route) then return end
	route.name = name
	self:Fire("ROUTE_CHANGED", key)
end

function DR:DeleteRoute(key, route)
	if self:IsBuiltIn(route) then return end
	local user = self.db.routes[key]
	if not user or not user[route.id] then return end
	user[route.id] = nil
	if next(user) == nil then
		self.db.routes[key] = nil
	end
	if self.db.active[key] == route.id then
		self.db.active[key] = nil
	end
	self.cdb.progress[key] = nil
	self:Fire("ROUTE_CHANGED", key)
end

-- Spread the color gradient of the main path over its pieces in drawing order.
function DR:RecalcProgress(route)
	local total, lengths = 0, {}
	for i, path in ipairs(route.paths) do
		if path.kind == "main" then
			local len, pts = 0, path.pts
			for j = 3, #pts - 1, 2 do
				local dx, dy = pts[j] - pts[j - 2], (pts[j + 1] - pts[j - 1]) * (668 / 1002)
				len = len + math.sqrt(dx * dx + dy * dy)
			end
			lengths[i] = len
			total = total + len
		end
	end
	local run = 0
	for i, path in ipairs(route.paths) do
		if path.kind == "main" then
			path.t0 = total > 0 and run / total or 0
			run = run + lengths[i]
			path.t1 = total > 0 and run / total or 1
		end
	end
end

-- Labels for the stop pins: bosses are numbered in route order, rares get R, optional ones +.
function DR:GetStopLabels(route)
	local labels, n = {}, 0
	for i, stop in ipairs(route.stops) do
		if stop.kind == "boss" then
			n = n + 1
			labels[i] = tostring(n)
		elseif stop.kind == "rare" then
			labels[i] = "R"
		else
			labels[i] = "+"
		end
	end
	return labels
end

function DR:GetStopName(stop)
	local name = DR.LocText(stop, "name")
	if not name or name == "" then
		return L["Boss"]
	end
	return name
end

-- Boss fights (encounters) ----------------------------------------------------------------

-- The game's boss fights of a dungeon: { ids = { encounterID, ... }, name, nameDE, ... } each.
function DR:GetEncounters(key)
	local dungeon = self:GetDungeon(key)
	return dungeon and self.Encounters[dungeon.instanceID] or {}
end

function DR:FindEncounterByName(key, name)
	local wanted = plain(name)
	for _, encounter in ipairs(self:GetEncounters(key)) do
		if hasName(encounter, wanted) then
			return encounter
		end
	end
	return nil
end

function DR:GetStopEncounter(key, stop)
	if not stop.encounters then return nil end
	for _, encounter in ipairs(self:GetEncounters(key)) do
		for _, id in ipairs(encounter.ids) do
			if id == stop.encounters[1] then return encounter end
		end
	end
	return nil
end

local function stopMatches(stop, encounterID, encounterName)
	if stop.encounters then
		for _, id in ipairs(stop.encounters) do
			if id == encounterID then return true end
		end
		return false
	end
	-- stops of own routes without a linked fight: the name decides
	return hasName(stop, plain(encounterName))
end

-- The game reported a boss kill: tick off its stops in the active route of the current dungeon.
-- Returns how many stops were ticked.
local function hasEncounter(route, encounterID, encounterName)
	for _, stop in ipairs(route and route.stops or {}) do
		if stopMatches(stop, encounterID, encounterName) then return true end
	end
	return false
end

-- A new copy of the dungeon after a reset. WoW: Forever gives addons no instance ID (the GUIDs of
-- creatures are secret there), so the addon knows it at two moments: a boss that already died in
-- this run is fought or killed again (only possible in a new copy; stops ticked by hand do not
-- count), or the game reports the reset (OnSystemMessage). The game reports each kill twice
-- (ENCOUNTER_END and BOSS_KILL), hence the gap.
local KILL_AGAIN_GAP = 60

local function killedBefore(key, route, encounterID, encounterName)
	local progress = route and DR.cdb.progress[key]
	if not progress or progress.routeId ~= route.id or not progress.killed then return false end
	for i, stop in ipairs(route.stops) do
		local t = progress.killed[i]
		if t and time() - t >= KILL_AGAIN_GAP and stopMatches(stop, encounterID, encounterName) then return true end
	end
	return false
end

-- The fight or kill of a boss that only the standard route for another part of the dungeon has (Stratholme): that
-- route becomes the active one (see MatchRouteToFloor). Returns the route switched to, or nil.
function DR:MatchRouteToEncounter(key, encounterID, encounterName)
	if not key then return nil end
	local route, active = otherPart(key, function(r) return hasEncounter(r, encounterID, encounterName) end)
	return route and switchPart(key, active, route)
end

-- In instances with several wings (Scarlet Monastery, Dire Maul, Blackrock Spire) a boss that belongs to another wing
-- shows where the player is, since the game gives no position there: the current dungeon switches to that wing. At the
-- kill, and since 1.5.2 already at the pull (the map of the upper Blackrock Spire showed the lower part until its boss
-- died). Returns the current dungeon.
function DR:SwitchToWingOfEncounter(encounterID, encounterName)
	local key = self.currentKey
	if key and not hasEncounter(self:GetActiveRoute(key), encounterID, encounterName) then
		for _, wing in ipairs(self:GetDungeonsForInstance(self.currentInstanceID)) do
			if wing.key ~= key and hasEncounter(self:GetActiveRoute(wing.key), encounterID, encounterName) then
				key = wing.key
				self.currentKey = key
				self.db.wings[self.currentInstanceID] = key
				self:Fire("DUNGEON_CHANGED", key)
				break
			end
		end
	end
	-- a boss is a surer sign of the wing than a room both wings pass through (Room.lua, NO_WING)
	if key and self.Room and hasEncounter(self:GetActiveRoute(key), encounterID, encounterName) then
		self.Room:Confirm(key)
	end
	return key
end

-- A switch of wings during a visit (a room, a boss or the position showed the other wing): the clock of the wing the
-- player is in runs from the entering, and the one of the wing left is dropped where nothing was done there yet (since
-- 1.5.2; until then the new wing's clock never started and the old one ran on).
local lastKey
DR:On("DUNGEON_CHANGED", function(key)
	local old = lastKey
	lastKey = key
	if not (key and old and old ~= key and DR.enteredAt) then return end
	local was, now = DR:GetDungeon(old), DR:GetDungeon(key)
	if not (was and now and was.instanceID == now.instanceID) then return end
	local progress = DR.cdb.progress[old]
	if progress and progress.started == DR.enteredAt and not progress.finished and next(progress.done or {}) == nil then
		DR.cdb.progress[old] = nil
		DR:Fire("PROGRESS_CHANGED", old)
	end
	DR:StartRun(key, DR.enteredAt)
end)

-- The bosses before a stop whose death the game does not report (stop.skip without a boss fight: Bossman Toof in
-- Krol'dok), ticked off already or not: with a boss further on down, they are down as well.
function DR:GetUnreported(route, index)
	local list = {}
	for i = 1, index - 1 do
		local stop = route.stops[i]
		if stop.kind == "boss" and stop.skip and not stop.encounters then
			list[#list + 1] = i
		end
	end
	return list
end

-- A boss of the current dungeon died: tick its stop off (in the wing it belongs to, SwitchToWingOfEncounter).
function DR:MarkEncounterKilled(encounterID, encounterName)
	if not self.currentKey then return 0 end
	local key = self:SwitchToWingOfEncounter(encounterID, encounterName)
	self:MatchRouteToEncounter(key, encounterID, encounterName)
	local route = self:GetActiveRoute(key)
	if not route then return 0 end
	if killedBefore(key, route, encounterID, encounterName) then
		self:NewInstance(key)
	end
	local count = 0
	for i, stop in ipairs(route.stops) do
		if stopMatches(stop, encounterID, encounterName) and not self:IsStopDone(key, route, i) then
			for _, before in ipairs(self:GetUnreported(route, i)) do
				self:SetStopDone(key, route, before, true)
			end
			self:SetStopDone(key, route, i, true)
			local progress = self.cdb.progress[key]
			progress.killed = progress.killed or {}
			progress.killed[i] = time()
			count = count + 1
		end
	end
	return count
end

-- A boss fight starts: was this boss killed earlier in the run, the player is in a new copy. Since 1.3.0 the map
-- also shows the floor of the boss (Window.lua), a secret fight shows nothing.
function DR:OnEncounterStart(encounterID, encounterName)
	encounterID, encounterName = DR.Safe(encounterID), DR.Safe(encounterName)
	if type(encounterID) ~= "number" or not self.currentKey then return end
	if type(encounterName) ~= "string" then encounterName = nil end
	self:SwitchToWingOfEncounter(encounterID, encounterName)
	self:MatchRouteToEncounter(self.currentKey, encounterID, encounterName)
	local keys = { self.currentKey }
	for _, wing in ipairs(self:GetDungeonsForInstance(self.currentInstanceID)) do
		if wing.key ~= self.currentKey then keys[#keys + 1] = wing.key end
	end
	for _, key in ipairs(keys) do
		if killedBefore(key, self:GetActiveRoute(key), encounterID, encounterName) then
			self:NewInstance(key)
		end
	end
	self:Fire("ENCOUNTER_STARTED", encounterID, encounterName)
end

-- The stop of a route for one of the game's boss fights: the first that is still open, else the first one.
function DR:GetEncounterStop(key, route, encounterID, encounterName)
	local first
	for i, stop in ipairs(route and route.stops or {}) do
		if stopMatches(stop, encounterID, encounterName) then
			if not self:IsStopDone(key, route, i) then return stop, i end
			first = first or i
		end
	end
	if first then return route.stops[first], first end
	return nil
end

-- The ticks of the old copy go; the new run started when the player entered.
function DR:NewInstance(key)
	if not self.cdb.progress[key] then return end
	self:ResetProgress(key, key == self.currentKey and self.enteredAt or nil)
	self:Print("%s: %s", self:GetKeyName(key), L["Progress reset."])
end

-- An instance was reset (the game's message to the player who reset it, or a group member's addon
-- that got it): its dungeons start over. Not while the player is inside, the game refuses a reset then.
function DR:InstanceWasReset(instanceID)
	if not instanceID or instanceID == self.currentInstanceID then return end
	for _, dungeon in ipairs(self:GetDungeonsForInstance(instanceID)) do
		if self.cdb.progress[dungeon.key] then
			self:ResetProgress(dungeon.key)
			self:Print("%s: %s", self:GetKeyName(dungeon.key), L["Progress reset."])
		end
	end
end

-- Patterns of the game's message "%s has been reset." in the language of the client. Korean picks
-- the particle after the name (|1이;가;), Russian puts the name in quotes.
local function resetPatterns()
	local format = DR.Safe(INSTANCE_RESET_SUCCESS)
	if type(format) ~= "string" then return {} end
	local formats = { format }
	local a, b = format:match("|1([^;]*);([^;]*);")
	if a then
		formats = { (format:gsub("|1[^;]*;[^;]*;", a, 1)), (format:gsub("|1[^;]*;[^;]*;", b, 1)) }
	end
	local patterns = {}
	for _, f in ipairs(formats) do
		local p = f:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
		p = p:gsub("%%%%s", "(.+)", 1)
		patterns[#patterns + 1] = "^" .. p .. "$"
	end
	return patterns
end

function DR:OnSystemMessage(text)
	text = DR.Safe(text)
	if type(text) ~= "string" then return end
	local name
	for _, pattern in ipairs(resetPatterns()) do
		name = text:match(pattern)
		if name then break end
	end
	if not name then return end
	local seen = {}
	for _, dungeon in ipairs(self.Dungeons) do
		local id = dungeon.instanceID
		if not seen[id] and DR.Safe(GetRealZoneText(id)) == name then
			seen[id] = true
			self:InstanceWasReset(id)
			if self.Group then self.Group:SendReset(id) end
		end
	end
end

-- The first floor of a route, so a freshly chosen route opens where it starts.
function DR:GetRouteStartFloor(route)
	if not route then return nil end
	for _, path in ipairs(route.paths) do
		if path.kind == "main" then return path.floor end
	end
	local first = route.paths[1] or route.stops[1] or route.notes[1]
	return first and first.floor
end

-- Progress (per character) ----------------------------------------------------------------

local function getProgress(key, route, create)
	local progress = DR.cdb.progress[key]
	if progress and progress.routeId ~= route.id then
		if not create then return nil end
		progress = nil
	end
	if not progress and create then
		progress = { routeId = route.id, done = {}, time = time() }
		DR.cdb.progress[key] = progress
	end
	return progress
end

function DR:IsStopDone(key, route, index)
	if not key or not route then return false end
	local progress = getProgress(key, route, false)
	return progress ~= nil and progress.done[index] == true
end

-- A click on a stop: the group hears of it as well (Group.lua), bosses that die tick off everywhere anyway.
function DR:ToggleStopDone(key, route, index)
	local done = not self:IsStopDone(key, route, index)
	self:SetStopDone(key, route, index, done)
	self:Fire("STOP_DONE_BY_HAND", key, route, index, done)
end

local function hasBoss(route)
	for _, stop in ipairs(route.stops) do
		if stop.kind == "boss" then return true end
	end
	return false
end

function DR.FormatDuration(seconds)
	seconds = math.max(0, math.floor(seconds + 0.5))
	local h, m, s = math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60
	if h > 0 then
		return ("%d:%02d:%02d"):format(h, m, s)
	end
	return ("%d:%02d"):format(m, s)
end

local MAX_RUNS = 10 -- runs kept per dungeon (tooltip of the run time)

-- The last boss of a run fell: note the time, the run and the best time of the dungeon.
local function finishRun(key, progress)
	progress.finished = time()
	local duration = progress.finished - progress.started
	local route = DR:GetActiveRoute(key)
	DR.db.runs[key] = DR.db.runs[key] or {}
	table.insert(DR.db.runs[key], 1, { time = duration, date = progress.finished, route = route and DR:GetRouteName(route) })
	while #DR.db.runs[key] > MAX_RUNS do table.remove(DR.db.runs[key]) end
	local best = DR.db.best[key]
	if duration > 0 and (not best or duration < best) then
		DR.db.best[key] = duration
		DR:Print(L["New best time for %s: %s"], DR:GetKeyName(key), DR.FormatDuration(duration))
	else
		DR:Print(L["%s done in %s."], DR:GetKeyName(key), DR.FormatDuration(duration))
	end
end

function DR:SetStopDone(key, route, index, done)
	local progress = getProgress(key, route, true)
	progress.done[index] = done and true or nil
	progress.time = time()
	if done and route.stops[index] then progress.wing = route.stops[index].wing end -- where the run is now (GetNextStopIndex)
	if not done then
		-- a finished run goes on only where a boss is open again, not for one it can end without (stop.skip, since 1.7.3)
		if self:GetNextStopIndex(key, route) then progress.finished = nil end
		if progress.killed then progress.killed[index] = nil end
	elseif progress.started and not progress.finished and hasBoss(route) and self:GetNextStopIndex(key, route) == nil then
		finishRun(key, progress)
	end
	self:Fire("PROGRESS_CHANGED", key)
end

function DR:ResetProgress(key, since)
	self.cdb.progress[key] = nil
	self:ClearMarker(key)
	self:Fire("PROGRESS_CHANGED", key)
	self:Fire("RUN_RESET", key)
	if key == self.currentKey then
		self:StartRun(key, since)
	end
end

-- The own marker (since 1.3.2, BobMonkhaus on CurseForge: "a manually movable marker so tanks can track where they are
-- on the route"): WoW gives addons no position inside dungeons, so the player puts a pin on the map by hand
-- (Shift-click, MapView.lua) and drags it along. One per dungeon and character; a new run takes it away.
function DR:GetMarker(key)
	return key and self.cdb and self.cdb.markers and self.cdb.markers[key] or nil
end

-- In the drawn map's coordinates. MapView keeps it on what the map shows: on the drawn map 0..1; the map turned north up
-- (since 1.3.5) can show a little beyond the drawn map, so the marker may lie there, and only far-off values are cut.
function DR:SetMarker(key, floor, x, y)
	if not key or not floor or not x or not y then return end
	self.cdb.markers = self.cdb.markers or {}
	self.cdb.markers[key] = { floor = floor, x = math.max(-1, math.min(2, x)), y = math.max(-1, math.min(2, y)) }
	self:Fire("MARKER_CHANGED", key)
end

function DR:ClearMarker(key)
	if not self:GetMarker(key) then return end
	self.cdb.markers[key] = nil
	self:Fire("MARKER_CHANGED", key)
end

-- Runs: the clock starts when the player enters the dungeon (or starts a new run inside it) and
-- stops at the last boss of the active route. In a raid that keeps its ticks over several evenings (DR:IsOldRun) the
-- time between them does not count.
function DR:StartRun(key, since)
	local route = key and self:GetActiveRoute(key)
	if not route then return end
	local progress = getProgress(key, route, true)
	if not progress.started then
		progress.started = since or time()
		self:Fire("PROGRESS_CHANGED", key)
	elseif self:GetDungeon(key).weekly and not progress.finished then
		local away = time() - math.max(progress.time, progress.left or 0)
		if away > DR.PROGRESS_MAX_AGE then
			progress.started, progress.left = progress.started + away, time()
			self:Fire("PROGRESS_CHANGED", key)
		end
	end
end

-- Start, end (when finished) and best time of a dungeon's run, for the window and the small display.
function DR:GetRunTimes(key)
	local route = key and self:GetActiveRoute(key)
	local progress = route and getProgress(key, route, false)
	return progress and progress.started, progress and progress.finished, key and self.db.best[key]
end

-- The next boss of a route: the first one still open. Where wings can be done in any order (stop.wing: Hyjal Summit after
-- Bandalar), the next boss of a wing already begun comes first, whatever its place in the route; of several begun, the wing
-- of the last stop ticked off. A boss some groups leave out (stop.skip, since 1.7.3) is passed once a later one is down, so
-- it does not stay "next" to the end, and the run can end without it.
function DR:GetNextStopIndex(key, route)
	if not route then return nil end
	local progress = getProgress(key, route, false)
	local furthest = 0 -- the last boss of the route that is down
	for i, stop in ipairs(route.stops) do
		if stop.kind == "boss" and self:IsStopDone(key, route, i) then furthest = i end
	end
	local first, inBegun, begun = nil, nil, {}
	for i, stop in ipairs(route.stops) do
		if stop.kind == "boss" then
			if self:IsStopDone(key, route, i) then
				if stop.wing then begun[stop.wing] = true end
			elseif stop.wing and begun[stop.wing] then
				if stop.wing == progress.wing then return i end
				inBegun = inBegun or i
			elseif not (stop.skip and i < furthest) then
				first = first or i
			end
		end
	end
	return inBegun or first
end

-- The bosses down and all bosses of a route (the numbered stops), and how many optional and rare stops are ticked
-- off besides. The window and the small display count the same since 1.3.0 (the window counted every stop before),
-- in step with "All bosses down" and the end of a run.
function DR:CountBosses(key, route)
	local done, total, optional, rare = 0, 0, 0, 0
	for i, stop in ipairs(route and route.stops or {}) do
		local ticked = self:IsStopDone(key, route, i)
		if stop.kind == "boss" then
			total = total + 1
			if ticked then done = done + 1 end
		elseif ticked and stop.kind == "rare" then
			rare = rare + 1
		elseif ticked then
			optional = optional + 1
		end
	end
	return done, total, optional, rare
end
