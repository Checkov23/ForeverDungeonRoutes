local _, DR = ...
local L = DR.L

-- Playing together: where the others in the group are (the room the game names for each of
-- them, as close as the game allows), checkmarks set by hand for the whole group, and a stop one
-- player shows to all. Addon messages to the group (prefix FDRGroup); during boss fights the
-- game holds them back until the fight is over.
--   P <key> <room>                   I am in this dungeon, in this room (English name; empty: none)
--   W                                where are you? (answered with P)
--   D <key> <stop> <0|1>             I ticked this stop by hand (English name of the stop)
--   S <key> <floor> <x> <y> <stop>   look at this stop
--   R <instanceID>                   I reset this instance (the game said so): start over there
--   V <instanceID>                   I am looking at this dungeon (renewed every 10 seconds)
--   U                                I closed the map; no new position requests
--   X                                forget my position and request (privacy opt-out)
--   Q <instanceID> <floor> <x> <y> <z> <hx> <hy> <L|K>
--                                    a position, live or last known; only requested positions are sent

local PREFIX = "FDRGroup"
local SHOW_SECONDS = 30   -- how long a shown stop stays marked on the map
local STATE_GAP = 2       -- seconds between two room messages of the player
local ASK_GAP = 10        -- seconds between two "where are you?"
local WATCH_GAP = 10      -- renew a request while the dungeon map is open
local WATCH_FRESH = 25    -- requests expire instead of keeping a locator alive forever
local POSITION_GAP = 1    -- a sender updates at most once a second
local POSITION_HEARTBEAT = 5
local POSITION_FADE = 12
local POSITION_FRESH = 60 -- after this the map forgets a received position
local POSITION_KEY = "position"

local Group = {}
DR.Group = Group

local members = {}        -- [player] = { key, room }
local shownStop           -- { key, floor, x, y, name, from, untilTime }
local lastState, lastStateTime, stateTimer = nil, 0, false
local lastAsk = 0
local watchers = {}       -- [player] = { instance, t }; transient, never saved
local positions = {}      -- [player] = { instance, floor, x, y, ... }; transient, never saved
local watching, lastWatch = nil, 0
local lastPositionText, lastPositionAt = nil, 0
local sweepPending = false
local receivedAt = {}
local maySendPosition

local function clock()
	return GetTime and GetTime() or time()
end

local function clean(s)
	return (tostring(s or ""):gsub("[\t\r\n|]", " ")):sub(1, 80)
end

local function send(text)
	local kind = text:sub(1, 1)
	if (kind == "V" or kind == "U" or kind == "X" or kind == "Q")
		and maySendPosition and not maySendPosition() then return end
	local channel = DR.Share:Channel()
	if channel then
		DR.Share:Queue(PREFIX, channel, { text })
	end
end

-- The player reset an instance (Routes.lua): the others with the addon start over there too.
function Group:SendReset(instanceID)
	send("R\t" .. tostring(instanceID))
end

-- Where the player is ---------------------------------------------------------------------------

local function myState()
	local key = DR.currentKey
	if not key then return "P\t\t" end
	local room = DR.Room:Get()
	return "P\t" .. key .. "\t" .. (room and clean(room.name) or "")
end

-- Tells the group the player's dungeon and room when they change (at most every STATE_GAP seconds).
local function sendState(force)
	if not DR.Share:Channel() then
		lastState = nil
		return
	end
	local state = myState()
	if not force and state == lastState then return end
	local wait = STATE_GAP - (time() - lastStateTime)
	if not force and wait > 0 then
		if not stateTimer then
			stateTimer = true
			C_Timer.After(wait, function()
				stateTimer = false
				sendState()
			end)
		end
		return
	end
	lastState, lastStateTime = state, time()
	send(state)
end

-- When the group changes everybody asks at the same moment (rosterChanged): one answer for all of them, and not all answers
-- at once (since 1.8.0). Forty players would else send forty messages each.
local answering = false
local function answerSoon()
	if answering then return end
	answering = true
	C_Timer.After(0.5 + math.random() * 1.5, function()
		answering = false
		sendState(true)
	end)
end

-- Rooms of the others on a floor: { { room, names = { name, ... } }, ... }.
function Group:RoomsOn(key, floor)
	local out, byRoom = {}, {}
	for player, m in pairs(members) do
		if m.key == key and m.room then
			for _, room in ipairs(DR.Rooms[key] or {}) do
				if room.name == m.room then
					if DR.Room:OnFloor(room, floor) then
						local entry = byRoom[room]
						if not entry then
							entry = { room = room, names = {} }
							byRoom[room] = entry
							out[#out + 1] = entry
						end
						table.insert(entry.names, DR.Share.SenderName(player))
					end
					break
				end
			end
		end
	end
	for _, entry in ipairs(out) do
		table.sort(entry.names)
	end
	return out
end

-- The others in a dungeon, sorted by name (the legend of the map, since 1.2.4): { { player, name, room }, ... };
-- room is a room of Data/Rooms.lua, nil where the game names none for them or names one the addon does not know.
function Group:InDungeon(key)
	local out = {}
	for player, m in pairs(members) do
		if m.key == key then
			local found
			for _, room in ipairs(DR.Rooms[key] or {}) do
				if room.name == m.room then
					found = room
					break
				end
			end
			out[#out + 1] = { player = player, name = DR.Share.SenderName(player), room = found }
		end
	end
	table.sort(out, function(a, b)
		if a.name ~= b.name then return a.name < b.name end
		return a.player < b.player
	end)
	return out
end

-- Checkmarks ------------------------------------------------------------------------------------

DR:On("STOP_DONE_BY_HAND", function(key, route, index, done)
	local stop = route and route.stops[index]
	if stop and stop.name and stop.name ~= "" then
		send(table.concat({ "D", key, clean(stop.name), done and "1" or "0" }, "\t"))
	end
end)

local function applyTick(key, name, done)
	local route = DR:GetDungeon(key or "") and DR:GetActiveRoute(key)
	if not route or not name or name == "" then return end
	for i, stop in ipairs(route.stops) do
		if stop.name == name and DR:IsStopDone(key, route, i) ~= done then
			DR:SetStopDone(key, route, i, done)
		end
	end
end

-- Showing a stop --------------------------------------------------------------------------------

function Group:GetShownStop()
	if shownStop and time() <= shownStop.untilTime then return shownStop end
	return nil
end

local function show(from, key, floor, x, y, name)
	shownStop = { key = key, floor = floor, x = x, y = y, name = name, from = from, untilTime = time() + SHOW_SECONDS }
	if from then
		local where = DR.Floors[floor] and DR:GetFloorName(floor)
		DR:Print(L["%s shows: %s"], DR.Share.SenderName(from), name .. (where and (" (" .. DR:GetKeyName(key) .. ", " .. where .. ")") or ""))
	end
	DR:Fire("GROUP_STOP_SHOWN", key, floor)
	C_Timer.After(SHOW_SECONDS + 1, function() DR:Fire("GROUP_STOP_SHOWN", key, floor) end)
end

-- Shows a stop of the route to the group (and on the own map).
function Group:ShowStop(key, route, index)
	local stop = route and route.stops[index]
	if not stop or not stop.floor or not stop.x then return end
	if not DR.Share:Channel() then
		DR:Print(L["You are not in a group."])
		return
	end
	local name = clean(DR:GetStopName(stop))
	-- in the two raids the place as it was until 1.7.3 (Serialize.lua), and today's level at the end: not all have the same version
	local floor, x, y = DR.ToOldMap(stop.floor, stop.x, stop.y)
	send(table.concat({ "S", key, tostring(floor), ("%.4f"):format(x), ("%.4f"):format(y), name, tostring(stop.floor) }, "\t"))
	show(nil, key, stop.floor, stop.x, stop.y, name)
	DR:Print(L["Shown to the group: %s"], name)
end

-- Positions in dungeons -------------------------------------------------------------------------
-- The game's channel does not itself prove that a sender belongs to this party or raid. Match the
-- full name and realm against the roster, not only the short name shown by Ambiguate.
local function rosterUnit(sender)
	if not DR.Share:Channel() then return nil end
	local n = DR.Safe(GetNumGroupMembers())
	if type(n) ~= "number" or n < 1 or n > 40 then return nil end
	local raid = DR.Safe(IsInRaid()) == true
	local myRealm = DR.Safe(GetNormalizedRealmName and GetNormalizedRealmName())
	for i = raid and 1 or 0, raid and n or (n - 1) do
		local unit = raid and ("raid" .. i) or (i == 0 and "player" or ("party" .. i))
		local name, realm = UnitName(unit)
		name, realm = DR.Safe(name), DR.Safe(realm)
		if type(name) == "string" then
			if type(realm) ~= "string" or realm == "" then realm = myRealm end
			local full = type(realm) == "string" and realm ~= "" and (name .. "-" .. realm) or name
			if sender == full or sender == name then
				local _, class = UnitClass(unit)
				return unit, DR.Safe(class)
			end
		end
	end
	return nil
end
Group.RosterUnit = rosterUnit -- also for Board.lua

maySendPosition = function()
	if not DR.Share:Channel() then return false end
	if DR.Safe(InCombatLockdown and InCombatLockdown()) == true
		or DR.Safe(UnitAffectingCombat and UnitAffectingCombat("player")) == true then return false end
	if C_ChatInfo.InChatMessagingLockdown and DR.Safe(C_ChatInfo.InChatMessagingLockdown()) == true then return false end
	return not (C_ChatInfo.AreOutgoingAddonChatMessagesRestricted
		and DR.Safe(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted()) == true)
end

local function syncWatch()
	local wanted = false
	if DR.db and DR.db.locate ~= false and DR.db.showPlayer and DR.currentInstanceID then
		for _, w in pairs(watchers) do
			if w.instance == DR.currentInstanceID and time() - w.t <= WATCH_FRESH then
				wanted = true
				break
			end
		end
	end
	if DR.Locator then DR.Locator:Watched(wanted) end
	return wanted
end

local function sendWatch()
	local instance
	if DR.Window and DR.Window:IsShown() and DR.currentKey and DR.currentInstanceID
		and DR.Window:GetShownKey() == DR.currentKey then
		instance = DR.currentInstanceID
	end
	local t = clock()
	if instance == watching and (not instance or t - lastWatch < WATCH_GAP) then return end
	local previous = watching
	watching = instance
	if not maySendPosition() then return end
	if instance then
		send("V\t" .. tostring(instance))
		lastWatch = t
	elseif previous then
		send("U")
	end
end

-- The map can move between the window and the small map; coalesce those visibility events.
local watchRefreshPending = false
local function refreshWatch()
	if watchRefreshPending then return end
	watchRefreshPending = true
	C_Timer.After(0, function()
		watchRefreshPending = false
		sendWatch()
	end)
end

function Group:SendPosition()
	if not syncWatch() or not DR.Locator or not maySendPosition() then return end
	local spot = DR.Locator:Spot()
	if not spot or spot.instance ~= DR.currentInstanceID or not DR.currentKey then return end
	local preferred = DR.Window:GetShownKey() == DR.currentKey and select(2, DR.Window:GetShown()) or nil
	local floor = DR:PlayerFloor(DR.currentKey, spot.x, spot.y, preferred)
	if not floor then return end
	local live = spot.live and "L" or "K"
	local fields = { "Q", tostring(spot.instance), tostring(floor), ("%.2f"):format(spot.x), ("%.2f"):format(spot.y),
		("%.2f"):format(spot.z or 0), "", "", live }
	if type(spot.hx) == "number" and type(spot.hy) == "number" then
		local length = math.sqrt(spot.hx * spot.hx + spot.hy * spot.hy)
		if length > 0.5 and length < 1.5 then
			fields[7], fields[8] = ("%.4f"):format(spot.hx / length), ("%.4f"):format(spot.hy / length)
		end
	end
	local text = table.concat(fields, "\t")
	local t = clock()
	if t - lastPositionAt < POSITION_GAP then return end
	if text == lastPositionText and t - lastPositionAt < POSITION_HEARTBEAT then return end
	DR.Share:Latest(PREFIX, DR.Share:Channel(), text, POSITION_KEY)
	lastPositionText, lastPositionAt = text, t
end

local function forgetOwnPosition()
	DR.Share:CancelLatest(PREFIX, POSITION_KEY)
	lastPositionText, lastPositionAt = nil, 0
	if maySendPosition() then send("X") end
end

local function expirePositions()
	local changed = false
	for sender, p in pairs(positions) do
		if time() - p.t > POSITION_FRESH then
			positions[sender], receivedAt[sender] = nil, nil
			changed = true
		end
	end
	for sender, w in pairs(watchers) do
		if time() - w.t > WATCH_FRESH then
			watchers[sender] = nil
			changed = true
		end
	end
	syncWatch()
	if changed then DR:Fire("GROUP_POSITIONS_CHANGED") end
end

local function scheduleSweep()
	if sweepPending or not (next(watchers) or (next(positions) and DR.Window:IsShown())) then return end
	sweepPending = true
	C_Timer.After(2, function()
		sweepPending = false
		expirePositions()
		if next(watchers) then Group:SendPosition() end
		scheduleSweep()
	end)
end

local function finite(value, bound)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
		and math.abs(value) <= bound
end

local function receivePosition(sender, f)
	if #f ~= 9 then return end
	local unit, class = rosterUnit(sender)
	local instance, floor = tonumber(f[2]), tonumber(f[3])
	local x, y, z = tonumber(f[4]), tonumber(f[5]), tonumber(f[6])
	if not unit or not finite(instance, 1e6) or instance ~= math.floor(instance) then return end
	local dungeon = DR:GetDungeonForFloor(floor)
	if not dungeon or dungeon.instanceID ~= instance or not finite(x, 1e6) or not finite(y, 1e6)
		or not finite(z, 1e6) or (f[9] ~= "L" and f[9] ~= "K") then return end
	local u, v = DR:WorldToFloor(floor, x, y)
	if not u or u < -0.02 or u > 1.02 or v < -0.02 or v > 1.02 then return end
	local t = clock()
	if receivedAt[sender] and t - receivedAt[sender] < 0.2 then return end
	local hx, hy = tonumber(f[7] or ""), tonumber(f[8] or "")
	local hu, hv
	if hx and hy and finite(hx, 2) and finite(hy, 2) then
		local length = math.sqrt(hx * hx + hy * hy)
		if length >= 0.5 and length <= 1.5 then
			hu, hv = DR:WorldToFloor(floor, x + hx / length * 10, y + hy / length * 10)
			hu, hv = hu and (hu - u), hv and (hv - v)
		end
	end
	local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	positions[sender] = { instance = instance, floor = floor, u = u, v = v, hu = hu, hv = hv, t = time(),
		live = f[9] == "L", r = color and color.r or 0.55, g = color and color.g or 0.78,
		b = color and color.b or 1 }
	receivedAt[sender] = t
	DR:Fire("GROUP_POSITIONS_CHANGED")
	scheduleSweep()
end

-- Received positions on the shown floor, in a stable order for the pin pool and its tooltips.
function Group:PositionsOnFloor(key, floor)
	local dungeon = DR:GetDungeon(key)
	if not dungeon then return {} end
	local out = {}
	for sender, p in pairs(positions) do
		if p.instance == dungeon.instanceID and p.floor == floor and time() - p.t <= POSITION_FRESH then
			local age = time() - p.t
			out[#out + 1] = { player = sender, name = DR.Share.SenderName(sender), u = p.u, v = p.v,
				hu = p.hu, hv = p.hv, r = p.r, g = p.g, b = p.b, age = age,
				alpha = (not p.live or age >= POSITION_FADE) and 0.45 or 1 }
		end
	end
	table.sort(out, function(a, b) return a.player < b.player end)
	return out
end

-- Messages ----------------------------------------------------------------------------------------

function Group:OnMessage(prefix, text, channel, sender)
	prefix, text, sender = DR.Safe(prefix), DR.Safe(text), DR.Safe(sender)
	if prefix ~= PREFIX or type(text) ~= "string" or #text > 255 or type(sender) ~= "string"
		or #sender > 100 or DR.Share.IsMe(sender) then return end
	local f = {}
	for field in (text .. "\t"):gmatch("([^\t]*)\t") do
		f[#f + 1] = field
	end
	if f[1] == "P" then
		if f[2] and f[2] ~= "" and DR:GetDungeon(f[2]) then
			members[sender] = { key = f[2], room = f[3] ~= "" and f[3] or nil }
		else
			members[sender] = nil
		end
		DR:Fire("GROUP_ROOMS_CHANGED")
	elseif f[1] == "W" then
		answerSoon()
	elseif f[1] == "V" or f[1] == "U" or f[1] == "X" or f[1] == "Q" then
		if channel ~= DR.Share:Channel() then return end
		if f[1] == "V" then
			local instance = tonumber(f[2])
			if #f ~= 2 or not rosterUnit(sender) or not finite(instance, 1e6)
				or instance ~= math.floor(instance) or #DR:GetDungeonsForInstance(instance) == 0 then return end
			watchers[sender] = { instance = instance, t = time() }
			syncWatch()
			Group:SendPosition()
			scheduleSweep()
		elseif f[1] == "U" then
			watchers[sender] = nil
			syncWatch()
		elseif f[1] == "X" then
			watchers[sender], positions[sender], receivedAt[sender] = nil, nil, nil
			syncWatch()
			DR:Fire("GROUP_POSITIONS_CHANGED")
		else
			receivePosition(sender, f)
		end
	elseif f[1] == "D" then
		applyTick(f[2], f[3], f[4] == "1")
	elseif f[1] == "R" then
		DR:InstanceWasReset(tonumber(f[2] or ""))
	elseif f[1] == "S" then
		local floor, x, y = tonumber(f[3]), tonumber(f[4]), tonumber(f[5])
		if DR:GetDungeon(f[2] or "") and floor and DR.Floors[floor] and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
			floor, x, y = DR.FromOldMap(f[2], floor, x, y, tonumber(f[7]))
			show(sender, f[2], floor, x, y, clean(f[6] ~= "" and f[6] or "?"))
		end
	end
end

-- The group changed: start over and ask where everyone is.
local function rosterChanged()
	local channel = DR.Share:Channel()
	if not channel then
		members, watchers, positions, receivedAt = {}, {}, {}, {}
		DR.Share:CancelLatest(PREFIX, POSITION_KEY)
		watching, lastPositionText, lastPositionAt = nil, nil, 0
		syncWatch()
		DR:Fire("GROUP_ROOMS_CHANGED")
		DR:Fire("GROUP_POSITIONS_CHANGED")
		lastState = nil
		return
	end
	local removed = false
	for sender in pairs(watchers) do
		if not rosterUnit(sender) then watchers[sender], removed = nil, true end
	end
	for sender in pairs(positions) do
		if not rosterUnit(sender) then positions[sender], receivedAt[sender], removed = nil, nil, true end
	end
	if removed then DR:Fire("GROUP_POSITIONS_CHANGED") end
	syncWatch()
	sendWatch()
	members = {}
	DR:Fire("GROUP_ROOMS_CHANGED")
	if time() - lastAsk >= ASK_GAP then
		lastAsk = time()
		send("W")
		sendState(true)
	end
	scheduleSweep()
end

DR:On("ROOM_CHANGED", function() sendState() end)
DR:On("DUNGEON_CHANGED", function()
	forgetOwnPosition()
	watchers, positions, receivedAt = {}, {}, {}
	watching = nil
	syncWatch()
	sendState()
	refreshWatch()
	DR:Fire("GROUP_POSITIONS_CHANGED")
end)
DR:On("POSITION_CHANGED", function() Group:SendPosition() end)
DR:On("WINDOW_HIDDEN", refreshWatch)
DR:On("MAP_WINDOW_SHOWN", refreshWatch)
DR:On("SHOWN_CHANGED", refreshWatch)
DR:On("SETTINGS_CHANGED", function(key)
	if key == "locate" then
		if DR.db.locate == false then forgetOwnPosition() end
		syncWatch()
		Group:SendPosition()
	elseif key == "showPlayer" then
		syncWatch()
	end
end)

C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
local events = CreateFrame("Frame")
Group.frame = events
local watchTick = 0
events:SetScript("OnUpdate", function(_, elapsed)
	watchTick = watchTick + elapsed
	if watchTick < 2 then return end
	watchTick = 0
	sendWatch()
	scheduleSweep()
end)
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
events:SetScript("OnEvent", function(_, event, ...)
	if event == "CHAT_MSG_ADDON" then
		Group:OnMessage(...)
	elseif event == "GROUP_ROSTER_UPDATE" then
		rosterChanged()
	elseif event == "PLAYER_REGEN_DISABLED" then
		DR.Share:CancelLatest(PREFIX, POSITION_KEY)
		lastPositionText, lastPositionAt = nil, 0
	else
		forgetOwnPosition()
		watchers, positions, receivedAt = {}, {}, {}
		watching = nil
		syncWatch()
		DR:Fire("GROUP_POSITIONS_CHANGED")
	end
end)
