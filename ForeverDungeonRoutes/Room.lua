local _, DR = ...

-- Where in the dungeon the player is, as close as the game allows. Inside dungeons addons get no
-- position, but the game names the room the player is in (the subzone text, from its building
-- data). Data/Rooms.lua knows where these rooms lie on the floor maps; it is generated from the
-- game's own building files. Not every dungeon has named rooms, and between them nothing is known.

local Room = {}
DR.Room = Room

local current, currentKey -- room of Data/Rooms.lua the player is in, and its dungeon
local currentSky -- whether the game says indoors, only where that tells the floor (skyTells)

-- Rooms that tell no wing (since 1.5.2), by their English name in Data/Rooms.lua: Blackrock Spire's entrance hall
-- bears the name of the instance and lies on the way into both parts, and in the upper part the bridge from the Furnace
-- to the Spire Throne belongs to the game's building part Hordemar City of the lower one. Named by the game there, they
-- made the map jump to the lower part in the middle of a run of the upper one.
-- Such a room lights up in its own wing, and it switches to it only as long as no surer sign has shown
-- the wing on this visit: a room of the wing that is not one of these, or a boss of it (Room:Confirm). So a run of the
-- lower part after one of the upper part still switches at the entrance hall, and in the middle of a run nothing jumps.
-- The idea of telling sure from unsure signs comes from OneForAll (OneForAll © Smoergi); the code is this addon's own.
local NO_WING = { [229] = { ["Blackrock Spire"] = true, ["Hordemar City"] = true } }

local sure = {} -- the wing a surer sign showed, and on which visit (DR.visit, counted by Core.lua on entering)

function Room:Confirm(key)
	sure.visit, sure.key = DR.visit, key
end

local function confirmed()
	return sure.visit ~= nil and sure.visit == DR.visit and sure.key == DR.currentKey
end

local function passage(room)
	local names = DR.currentInstanceID and NO_WING[DR.currentInstanceID]
	return names ~= nil and names[room.name] == true
end

-- The room of the current instance with this name: in the current wing, else in the one other
-- wing that has it. A name that several other wings share tells nothing.
local function roomNamed(text)
	if type(text) ~= "string" or text == "" or not DR.currentInstanceID then return nil end
	local found, foundKey, count = nil, nil, 0
	for _, dungeon in ipairs(DR:GetDungeonsForInstance(DR.currentInstanceID)) do
		for _, room in ipairs(DR.Rooms[dungeon.key] or {}) do
			if room.name == text or DR.LocText(room, "name") == text then
				if dungeon.key == DR.currentKey then return room, dungeon.key end
				if not (passage(room) and confirmed()) then
					found, foundKey, count = room, dungeon.key, count + 1
				end
				break
			end
		end
	end
	if count == 1 then return found, foundKey end
	return nil
end

-- The game's map tells the wing only where every wing has maps of the game (since 1.5.2): Blackrock Spire's upper part
-- has none, its floors are the addon's own, so there a map of the lower part tells nothing.
local function mapTellsWing(instanceID)
	for _, dungeon in ipairs(DR:GetDungeonsForInstance(instanceID)) do
		for _, floor in ipairs(dungeon.floors) do
			if floor >= 1000000 then return false end
		end
	end
	return true
end

-- The room the player is in, while it belongs to the current dungeon.
function Room:Get()
	if current and currentKey == DR.currentKey then return current end
	return nil
end

function Room:OnFloor(room, floor)
	for _, box in ipairs(room.boxes) do
		if box[1] == floor then return true end
	end
	return false
end

-- The floor that shows most of the room (of those for which fits, if given, says yes).
function Room:MainFloor(room, fits)
	local area, best, bestArea = {}, nil, nil
	for _, box in ipairs(room.boxes) do
		if not fits or fits(box[1]) then
			area[box[1]] = (area[box[1]] or 0) + box[4] * box[5]
		end
	end
	for floor, a in pairs(area) do
		if not bestArea or a > bestArea or (a == bestArea and floor < best) then
			best, bestArea = floor, a
		end
	end
	return best
end

-- The floor of a dungeon in the open air, if it has one (outdoors in Data/Pictures.lua: Hyjal Summit). Every other place
-- there has a name, so where the game names none and says outdoors, the player is on this floor.
function Room:OpenFloor(key)
	local dungeon = key and DR:GetDungeon(key)
	for _, floor in ipairs(dungeon and dungeon.floors or {}) do
		if DR.Floors[floor] and DR.Floors[floor].outdoors then return floor end
	end
	return nil
end

-- Does the open sky tell the floor here (outdoors, indoors in Data/Pictures.lua)? Hyjal Summit's Undergrove is the lake and,
-- under the same name, the shaft and the tunnel below it: there going in or out counts as a new room. Without a room it
-- tells the floor where the dungeon has one in the open air.
local function skyTells(room)
	if not room then return Room:OpenFloor(DR.currentKey) ~= nil end
	local several, marked = false, false
	for _, box in ipairs(room.boxes) do
		local floor = DR.Floors[box[1]]
		several = several or box[1] ~= room.boxes[1][1]
		marked = marked or (floor and (floor.outdoors or floor.indoors)) or false
	end
	return several and marked
end

-- Middle of the room on a floor (weighted by the size of its parts), in map coordinates.
function Room:Center(room, floor)
	local su, sv, sum = 0, 0, 0
	for _, box in ipairs(room.boxes) do
		if box[1] == floor then
			local a = box[4] * box[5]
			su, sv, sum = su + box[2] * a, sv + box[3] * a, sum + a
		end
	end
	if sum == 0 then return nil end
	return su / sum, sv / sum
end

-- The room at a point of a floor (map coordinates 0..1), if a room lies there.
function Room:At(key, floor, x, y)
	for _, room in ipairs(DR.Rooms[key] or {}) do
		for _, box in ipairs(room.boxes) do
			if box[1] == floor then
				local dx, dy = (x - box[2]) * DR.MAP_W, (y - box[3]) * DR.MAP_H
				local c, s = math.cos(box[6]), math.sin(box[6])
				if math.abs(dx * c + dy * s) <= box[4] / 2 and math.abs(-dx * s + dy * c) <= box[5] / 2 then
					return room
				end
			end
		end
	end
	return nil
end

-- Reads the subzone. A room of another wing of the instance tells the wing. Before that the game's
-- map, which can come a moment after entering (Scarlet Monastery: each wing has its own map), unless the room the game
-- names belongs to the wing shown: since 1.5.2 the room is the surer sign (a map that said one wing and a room that said
-- another switched back and forth without end). A switch fires DUNGEON_CHANGED, which comes back here: that call is left
-- out, this one goes on with the new wing.
local updating

local function update()
	local id = DR.currentInstanceID
	local text = DR.currentKey and DR.Safe(GetSubZoneText()) or nil
	if DR.currentKey and id and #DR:GetDungeonsForInstance(id) > 1 and mapTellsWing(id) then
		local wing = DR:WingFromMap(id)
		local _, hereKey = roomNamed(text)
		if wing and wing ~= DR.currentKey and hereKey ~= DR.currentKey then
			DR.currentKey = wing
			DR.db.wings[id] = wing
			DR:Fire("DUNGEON_CHANGED", wing)
		end
	end
	local room, key
	if DR.currentKey then
		room, key = roomNamed(text)
	end
	if room and key ~= DR.currentKey then
		DR.currentKey = key
		DR.db.wings[DR.currentInstanceID] = key
		DR:Fire("DUNGEON_CHANGED", key)
	end
	if room and not passage(room) then
		Room:Confirm(key)
	end
	local sky = nil
	if skyTells(room) then
		sky = DR.Safe(IsIndoors())
	end
	if room ~= current or key ~= currentKey or sky ~= currentSky then
		current, currentKey, currentSky = room, key, sky
		DR:Fire("ROOM_CHANGED", room)
	end
end

function Room:Update()
	if updating then return end
	updating = true
	xpcall(update, geterrorhandler())
	updating = false
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ZONE_CHANGED_INDOORS")
frame:RegisterEvent("ZONE_CHANGED")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("MINIMAP_UPDATE_ZOOM") -- the game fires it on the way in or out of a building
frame:SetScript("OnEvent", function(_, event)
	if not DR.db then return end
	if event == "MINIMAP_UPDATE_ZOOM" then
		-- at once, and a second later in case the game still gave the old answer
		if skyTells(Room:Get()) then
			Room:Update()
			C_Timer.After(1, function() Room:Update() end)
		end
		return
	end
	if event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
		-- after Core has found the dungeon for the new zone, and once more a second later for a map
		-- the game names late after the loading screen
		C_Timer.After(0, function() Room:Update() end)
		C_Timer.After(1, function() Room:Update() end)
	else
		Room:Update()
	end
end)

DR:On("DUNGEON_CHANGED", function() Room:Update() end)
