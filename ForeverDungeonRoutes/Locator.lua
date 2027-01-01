local _, DR = ...

-- Where the player stands inside a dungeon. Since 1.6.1 the locator uses the two-dimensional screen
-- position of the navigation marker instead of C_Navigation.GetDistance. It tracks known flight masters in turn,
-- reads the raw position of Blizzard's navigation frame and fits the player and camera to their world geometry.
-- Marker positions outside the visible screen remain useful; the separate PositionFilter.lua confirms large changes.
-- Secret marker data stops locating for this game session without errors.
--
-- The old distance solver remains only for clients without C_Navigation.GetFrame.
--
-- A session runs only while this addon's map is shown in a known instance (or a group member asks for positions there)
-- and the opt-in setting is on. It hides the
-- game's marker while measuring, pauses for combat, ghosts, tooltips and the world map, and restores the player's
-- quest, map pin or waypoint when it ends. Quest changes during a session are applied to the saved tracking. Before
-- every switch it verifies that nobody else changed the tracking; a foreign choice is left untouched.

local Locator = {}
DR.Locator = Locator

local TAXI = (Enum and Enum.SuperTrackingMapPinType and Enum.SuperTrackingMapPinType.TaxiNode) or 2
-- the kinds of tracking (SuperTrackManagerSharedDocumentation of 1.60.1.71091), for clients without the enum
local TYPE = Enum and Enum.SuperTrackingType
	or { Quest = 0, UserWaypoint = 1, Corpse = 2, Scenario = 3, Content = 4, PartyMember = 5, MapPin = 6, Vignette = 7 }
local ANCHORS = 6          -- flight masters per round
local MIN_READINGS = 4     -- distances the calculation needs at least
local FIX_READINGS = 5     -- distances for a fix: with four, noisy ones fitted a wrong place within a few yards
-- Since 1.5.3 four while the player walks, as in OneForAll (OneForAll © Smoergi): a new place after nearly every
-- distance; the arrow on the map glides over the few yards of noise (MapView.lua).
local MOVE_READINGS = 4
local BURST = 0.25         -- seconds between two rounds while the player walks
local SETTLE = 0.3         -- seconds the player stands still before the last round
local STEP_SETTLE = 0.1    -- seconds after a switch before the game's distance (and its marker) shows the new pin
local STEP_TIMEOUT = 0.7   -- one after the other: seconds without the distance of a flight master, then the next
local AGE_MOVING, AGE_STILL = 1.2, 6 -- one after the other: seconds a distance counts while walking, standing
local SAME_READING = 3     -- yards: a distance that changed less within the call may still be the one to the last target
local MAX_RESIDUAL = 4     -- yards: distances of one moment that disagree more than this give no fix
local MAX_RESIDUAL_MOVING = 12 -- yards: one after the other while walking (the distances are a moment apart)
local SILENT_SWITCHES = 36 -- switches in a row without a single distance: the game no longer answers
local BENCH = 10           -- since 1.5.3: seconds a flight master whose distance came late sits out of the round
local BACK_OFF = 5         -- seconds without a session after the player (or another addon) changed the tracking
local MIN_STEP = 5         -- yards walked before the way the player walks turns the arrow
local VIEW_FRESH = 2       -- seconds a view direction counts
local VIEW_TURN_CONFIRM = math.rad(60) -- a large projection turn needs a second agreeing estimate
local VIEW_TURN_AGREE = math.rad(30)  -- agreement between two projection estimates
local VIEW_TURN_WAIT = 2               -- seconds the first large turn stays pending
local VIEW_HISTORY = 6                 -- independent estimates used for direction consensus and turn rate
local VIEW_RATE_MAX = math.rad(240)    -- angular speed limit, not an extra solver pass
local VIEW_RATE_CLUSTER = math.rad(90) -- samples close enough to estimate angular speed
local VIEW_RATE_SCATTER = math.rad(20) -- maximum residual spread for extrapolating a turn
local frameTime = 1 / 60               -- smoothed frame duration for timing, not solver work
-- seconds without a view while the place holds, then the next flight master is tried; since 1.5.3 about as fast as a
-- distance comes (before half a second, and one round of tries per stand only: turning the camera while standing froze
-- the arrow, which OneForAll avoids by switching on all the time; OneForAll © Smoergi)
local VIEW_SEARCH = 0.12
-- since 1.5.3: how far the player can have walked (yards, yards a second; sprint, travel form), for places from fewer
-- than FIX_READINGS distances and for the distances of a stand at the start of a walk
local WALK_SLACK, WALK_SPEED = 3, 14
-- seconds a fix counts as the place while the player walks; since 1.5.3 three, as in OneForAll (OneForAll © Smoergi):
-- with one the arrow turned faint and bright again between two places
local MOVING_FRESH = 3
local IDLE_CHECK = 0.25    -- seconds between two looks whether a session may run
local REST = 5             -- one after the other: seconds without switching after a whole round gave no place (standing)
local CALIBRATE = 3        -- switches per stand to learn the camera's field of view, as long as it is not known
local CALIBRATE_GAP = 0.6  -- seconds between two of them
local K_MIN, K_MAX = 0.45, 2.55 -- tan of half the view across the screen: about 48 to 137 degrees
local QUEST_OFFER = (Enum and Enum.SuperTrackingMapPinType and Enum.SuperTrackingMapPinType.QuestOffer) or 1
-- the game's alphas of its navigation marker per state (SuperTrackedFrame.lua of 1.60.1.71091), back after a session
local NAV_ALPHA = { Occluded = 0.6, InRange = 1.0 }
local SOLVE_BUDGET = 2 -- milliseconds of projection work per frame; the search resumes on the next frame

local fix          -- { x, y, z, instance, t, residual, n }
local heading      -- { x, y }: the way the player walks, a unit vector in world coordinates (x north, y west)
local ref          -- { x, y }: the place that way is measured from
local view = {}    -- yaw (like the game's facing: 0 north, turning left), at (when read)
local stale = false    -- moved or fought since the fix while no session ran: the map draws it faint (Held)
local moving = false   -- the player moves (PLAYER_STARTED_MOVING, PLAYER_STOPPED_MOVING, IsPlayerMoving)
local stillSince = 0   -- since when the player stands still
local movingSince = 0  -- since when the player walks (since 1.5.3: the place of the stand counts until MOVING_FRESH)
local running      -- the session: { anchors, saved, instance, mx, my }
local motion       -- accepted projection fixes, their short movement estimate and the chosen floor (Motion.lua)
local readings = {}    -- one after the other: [nodeID] = { d, t }
local cur = 0          -- one after the other: index in running.anchors of the flight master tracked
local switchedAt = 0
local lastValue        -- the distance before the last switch (a new pin shows another one)
local lastBurst = 0
local lastSwitch = 0   -- any switch: the game's marker needs a moment before it stands at the new flight master
local tried = {}       -- flight masters tried for the view since the last view: [nodeID] = true (search)
local standMoved = false -- since 1.5.3: a distance at the start of a walk did not fit the place of the stand
local silent = 0       -- switches in a row without a distance
local blocked          -- why the locator stopped for the game session ("no answer"), or nil
local waitUntil = 0
local markerHidden = false
-- distances within the call are taken until a round with them gives no fix; then, for the game session, only
-- distances some time after the switch count (the way of 1.4.0, which a game test confirmed on 28.11.2026)
local trustCall = true
local anchorsFor = {} -- [instanceID .. faction] = { nodeID, ... }
local refused = {}    -- [nodeID] = true: the game did not track this flight master
local bench = {}      -- since 1.5.3: [nodeID] = it sits out of the round until then (BENCH, its distance came late)
local last            -- the last fix or try, for /fdr pos: { readings, frames, residual, anchors, refused, why }
local pending         -- the player's tracking to give back once the world map closes: { saved, anchors }
local tries = 0       -- one after the other: distances and timeouts since the last fix
local restUntil = 0   -- one after the other: no switching until then while the player stands (REST)
local calibrations = 0 -- switches to learn the field of view in this stand
local gaveUp = {}     -- [instanceID] = true: fewer flight masters answer there than a place needs
local seen            -- the last reading of the marker: { id, bearing, off, t }
local calibrating     -- a switch of calibrate: { from = the reading before it, at = when }
local leftover        -- a flight master of a session the game kept tracked after the giving back
local fovLearned = { ks = {} } -- the field of view found on the screen: ks (estimates), k, key (setting and shape)
local projectionFor = {} -- [instanceID .. faction] = anchors and the instance's world rectangle
local lastOutside -- last world position the game revealed before the instance
local watched = false -- a group member has this dungeon's map open (Group.lua)

local function now()
	return GetTime and GetTime() or time()
end

local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local result = { pcall(fn, ...) }
	if not result[1] then return nil end
	return unpack(result, 2)
end

local function supported()
	return C_SuperTrack and C_Navigation and type(C_SuperTrack.SetSuperTrackedMapPin) == "function"
		and type(C_SuperTrack.GetSuperTrackedMapPin) == "function"
		and (type(C_Navigation.GetFrame) == "function" or type(C_Navigation.GetDistance) == "function")
		and DR.TaxiNodes ~= nil
end

local function wrap(a)
	while a > math.pi do a = a - 2 * math.pi end
	while a < -math.pi do a = a + 2 * math.pi end
	return a
end

-- What the player tracks now, to put it back after a session; nil where something of it is secret (then none).
local function noteTracking()
	local st = C_SuperTrack
	local saved = {}
	saved.kind = call(st.GetHighestPrioritySuperTrackingType)
	saved.pinType, saved.pinID = call(st.GetSuperTrackedMapPin)
	saved.quest = call(st.GetSuperTrackedQuestID)
	saved.waypoint = call(st.IsSuperTrackingUserWaypoint)
	saved.contentType, saved.contentID = call(st.GetSuperTrackedContent)
	saved.vignette = call(st.GetSuperTrackedVignette)
	for _, v in pairs(saved) do
		if issecretvalue and issecretvalue(v) then return nil end
	end
	if type(saved.quest) == "number" and saved.quest > 0 then
		saved.watched = DR.Safe(call(C_QuestLog and C_QuestLog.GetQuestWatchType, saved.quest)) ~= nil
	end
	return saved
end

local function tracksAnything(saved)
	return saved.kind ~= nil or saved.waypoint == true or (type(saved.quest) == "number" and saved.quest > 0)
end

local function forgetQuest(saved)
	saved.quest, saved.watched = 0, nil
	if saved.kind == TYPE.Quest then saved.kind = nil end
end

-- What the game's own upkeep of the tracking does meanwhile (Blizzard_QuestSuperTracking.lua of 1.60.1.71091), done to
-- the player's noted tracking: while a session runs the game sees a flight master tracked and does nothing itself. A
-- quest taken from its offer pin replaces the pin, a new quest is tracked when nothing else is (not a world quest or
-- bonus objective), a quest no longer watched or turned in is forgotten.
local function upkeep(saved, event, questID, tracked)
	if type(questID) ~= "number" or questID <= 0 then return end
	if event == "QUEST_ACCEPTED" then
		if saved.kind == TYPE.MapPin and saved.pinType == QUEST_OFFER and saved.pinID == questID then
			saved.kind, saved.pinType, saved.pinID = nil, nil, nil
		end
		if not tracksAnything(saved) and call(QuestUtils_IsQuestWorldQuest, questID) ~= true
			and call(QuestUtils_IsQuestBonusObjective, questID) ~= true then
			saved.kind, saved.quest = TYPE.Quest, questID
			saved.watched = DR.Safe(call(C_QuestLog and C_QuestLog.GetQuestWatchType, questID)) ~= nil
		end
	elseif (event == "QUEST_WATCH_LIST_CHANGED" and tracked == false) or event == "QUEST_TURNED_IN" then
		if saved.quest == questID then forgetQuest(saved) end
	end
end

-- Gives the noted tracking back. A quest that left the quest log meanwhile, or that was watched and is not any more,
-- is not tracked again (the game would have let it go), nor is a flight master (the session's own).
local function restoreTracking(saved)
	local st = C_SuperTrack
	if not saved then return end
	if type(saved.quest) == "number" and saved.quest > 0 and C_QuestLog then
		local inLog = call(C_QuestLog.GetLogIndexForQuestID, saved.quest)
		if type(C_QuestLog.GetLogIndexForQuestID) == "function" and DR.Safe(inLog) == nil then
			forgetQuest(saved)
		elseif saved.watched and type(C_QuestLog.GetQuestWatchType) == "function"
			and DR.Safe(call(C_QuestLog.GetQuestWatchType, saved.quest)) == nil then
			forgetQuest(saved)
		end
	end
	local kind = saved.kind
	-- the session's flight master goes first, should the game keep a map pin beside a quest or a waypoint
	if not (kind == TYPE.MapPin and saved.pinType and saved.pinID) and DR.Safe(call(st.GetSuperTrackedMapPin)) == TAXI then
		call(st.ClearSuperTrackedMapPin)
	end
	if kind == TYPE.MapPin and saved.pinType and saved.pinID then
		call(st.SetSuperTrackedMapPin, saved.pinType, saved.pinID)
	elseif (kind == TYPE.UserWaypoint or (kind == nil and saved.waypoint)) and saved.waypoint then
		call(st.SetSuperTrackedUserWaypoint, true)
	elseif kind == TYPE.Content and saved.contentType and saved.contentID then
		call(st.SetSuperTrackedContent, saved.contentType, saved.contentID)
	elseif kind == TYPE.Vignette and saved.vignette then
		call(st.SetSuperTrackedVignette, saved.vignette)
	elseif type(saved.quest) == "number" and saved.quest > 0 then
		call(st.SetSuperTrackedQuestID, saved.quest)
	else
		call(st.ClearSuperTrackedMapPin)
	end
end

-- The middle of an instance's floors in world coordinates (x north, y west): of the world rectangles, or of the
-- frame of a picture floor (Data/Pictures.lua) at the middle of the map.
local function instanceMiddle(instanceID)
	local sx, sy, n = 0, 0, 0
	for _, dungeon in ipairs(DR:GetDungeonsForInstance(instanceID)) do
		for _, floor in ipairs(dungeon.floors) do
			local info = DR.Floors[floor]
			local w, f = info and info.world, info and info.frame
			if w then
				sx, sy, n = sx + (w[1] + w[3]) / 2, sy + (w[2] + w[4]) / 2, n + 1
			elseif f then
				local det = f[1] * f[5] - f[2] * f[4]
				if det ~= 0 then
					local du, dv = 0.5 - f[3], 0.5 - f[6]
					sx, sy, n = sx + (du * f[5] - f[2] * dv) / det, sy + (f[1] * dv - du * f[4]) / det, n + 1
				end
			end
		end
	end
	if n == 0 then return nil end
	return sx / n, sy / n
end

-- Flight masters of the player's side around the instance's middle, one per direction (ANCHORS sectors), the
-- nearest in each: distances from all sides fix a place best.
local function pickAnchors(instanceID)
	local faction = DR.Safe(UnitFactionGroup and UnitFactionGroup("player"))
	local side = faction == "Alliance" and 1 or faction == "Horde" and 2 or 3
	local cacheKey = tostring(instanceID) .. ":" .. side
	local list = anchorsFor[cacheKey]
	if list then return list end
	local mx, my = instanceMiddle(instanceID)
	if not mx then return nil end
	local sectors, rest = {}, {}
	for id, node in pairs(DR.TaxiNodes) do
		if node[2] == 3 or side == 3 or node[2] == side then
			local dx, dy = node[3] - mx, node[4] - my
			local dist = math.sqrt(dx * dx + dy * dy)
			local s = math.floor(((math.atan2(dy, dx) + math.pi) / (2 * math.pi)) * ANCHORS) % ANCHORS + 1
			local entry = { id = id, dist = dist }
			if not sectors[s] or dist < sectors[s].dist then
				if sectors[s] then table.insert(rest, sectors[s]) end
				sectors[s] = entry
			else
				table.insert(rest, entry)
			end
		end
	end
	list = {}
	for s = 1, ANCHORS do
		if sectors[s] then table.insert(list, sectors[s].id) end
	end
	table.sort(rest, function(a, b) return a.dist < b.dist end)
	for _, entry in ipairs(rest) do
		if #list >= ANCHORS + 3 then break end -- a few spares for flight masters the game refuses
		table.insert(list, entry.id)
	end
	anchorsFor[cacheKey] = list
	return list
end

-- Solve a 3 x 3 system A p = b (Gauss with pivoting); nil when it has no single answer.
local function solve3(A, b)
	local m = { { A[1][1], A[1][2], A[1][3], b[1] }, { A[2][1], A[2][2], A[2][3], b[2] }, { A[3][1], A[3][2], A[3][3], b[3] } }
	for col = 1, 3 do
		local pivot = col
		for r = col + 1, 3 do
			if math.abs(m[r][col]) > math.abs(m[pivot][col]) then pivot = r end
		end
		if math.abs(m[pivot][col]) < 1e-12 then return nil end
		m[col], m[pivot] = m[pivot], m[col]
		for r = col + 1, 3 do
			local f = m[r][col] / m[col][col]
			for c = col, 4 do m[r][c] = m[r][c] - f * m[col][c] end
		end
	end
	local p = {}
	for r = 3, 1, -1 do
		local s = m[r][4]
		for c = r + 1, 3 do s = s - m[r][c] * p[c] end
		p[r] = s / m[r][r]
	end
	return p
end

-- Gauss-Newton from one start: x, y, z and the root mean square misfit in yards, or nil.
local function newton(readings, x, y, z)
	for _ = 1, 25 do
		local JtJ = { { 1e-6, 0, 0 }, { 0, 1e-6, 0 }, { 0, 0, 1e-6 } }
		local Jtr = { 0, 0, 0 }
		for _, r in ipairs(readings) do
			local dx, dy, dz = x - r.x, y - r.y, z - r.z
			local range = math.sqrt(dx * dx + dy * dy + dz * dz)
			if range < 1e-6 then return nil end
			local j = { dx / range, dy / range, dz / range }
			local misfit = range - r.d
			for a = 1, 3 do
				Jtr[a] = Jtr[a] + j[a] * misfit
				for b = 1, 3 do JtJ[a][b] = JtJ[a][b] + j[a] * j[b] end
			end
		end
		local step = solve3(JtJ, Jtr)
		if not step then return nil end
		x, y, z = x - step[1], y - step[2], z - step[3]
		if x ~= x or y ~= y or z ~= z then return nil end -- not a number: the start led nowhere
		if math.abs(step[1]) + math.abs(step[2]) + math.abs(step[3]) < 1e-4 then break end
	end
	local sum = 0
	for _, r in ipairs(readings) do
		local range = math.sqrt((x - r.x) ^ 2 + (y - r.y) ^ 2 + (z - r.z) ^ 2)
		sum = sum + (range - r.d) ^ 2
	end
	return x, y, z, math.sqrt(sum / #readings)
end

-- x and y from the differences of the equations (straight lines, least squares), the height taken as the flight
-- masters' mean height: a start close to the answer.
local function linearStart(readings, meanZ)
	local a1 = readings[1]
	local q1 = a1.x * a1.x + a1.y * a1.y + (a1.z - meanZ) ^ 2
	local s11, s12, s22, v1, v2 = 0, 0, 0, 0, 0
	for i = 2, #readings do
		local r = readings[i]
		local ax, ay = r.x - a1.x, r.y - a1.y
		local rhs = (a1.d * a1.d - r.d * r.d + r.x * r.x + r.y * r.y + (r.z - meanZ) ^ 2 - q1) / 2
		s11, s12, s22 = s11 + ax * ax, s12 + ax * ay, s22 + ay * ay
		v1, v2 = v1 + ax * rhs, v2 + ay * rhs
	end
	local det = s11 * s22 - s12 * s12
	if math.abs(det) < 1e-9 then return nil end
	return (v1 * s22 - s12 * v2) / det, (s11 * v2 - v1 * s12) / det
end

-- The place whose straight distances to the flight masters fit the measured ones best (least squares). The flight
-- masters stand at much the same height, so a place below them fits nearly as well as its mirror image above them:
-- Gauss-Newton runs from four heights (HEIGHT_STARTS around their mean) and the best fit wins. Checked in a copy of
-- this calculation (28.11.2026) at 2,130 random places on the 71 floors with a world rectangle, both factions: always
-- the right place (from one start only, 12 to 23 % were wrong); with the distances rounded to whole yards (1,420
-- places) within 1.6 yards. Returns x, y, z and the misfit in yards.
local HEIGHT_STARTS = { -900, -300, 300, 900 }
function Locator.Solve(readings, startX, startY)
	if #readings < MIN_READINGS then return nil end
	local meanZ = 0
	for _, r in ipairs(readings) do meanZ = meanZ + r.z end
	meanZ = meanZ / #readings
	local sx, sy = linearStart(readings, meanZ)
	if not sx or sx ~= sx or sy ~= sy then sx, sy = startX or 0, startY or 0 end
	local best
	for _, dz in ipairs(HEIGHT_STARTS) do
		local x, y, z, misfit = newton(readings, sx, sy, meanZ + dz)
		if x and (not best or misfit < best[4]) then best = { x, y, z, misfit } end
	end
	if not best then return nil end
	return best[1], best[2], best[3], best[4]
end

local function inCombat()
	return DR.Safe(InCombatLockdown and InCombatLockdown()) == true
		or DR.Safe(UnitAffectingCombat and UnitAffectingCombat("player")) == true
end

local function dead()
	return DR.Safe(UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) == true
end

-- Whether the locator is on and needed now, fight and death aside: in a dungeon with the map open, or requested by
-- a group member looking at it, where the game tells no place.
local function needed()
	if blocked or not supported() or not DR.db or DR.db.locate == false or not DR.db.showPlayer then return false end
	if not DR.currentKey or not DR.currentInstanceID or not DR.Window then return false end
	if not watched and not DR.Window:IsShown() then return false end
	if gaveUp[DR.currentInstanceID] then return false end -- too few flight masters answer here (afterTry)
	local inInstance = DR.Safe(IsInInstance())
	if inInstance ~= true then return false end
	local x, y = UnitPosition("player")
	if type(DR.Safe(x)) == "number" and type(DR.Safe(y)) == "number" then return false end -- the game tells it
	return true
end

-- Whether a session may run now at all.
function Locator:Wanted()
	return not inCombat() and not dead() and needed()
end

-- Whether only a fight keeps the locator from running (since 1.5.5): the map says so in its lower left corner, as the
-- arrow stays faint at the last place until the first new place after the fight (a hint that the
-- locating is paused in a fight).
function Locator:PausedForFight()
	return inCombat() and not dead() and needed()
end

local function tooltipShown()
	return GameTooltip ~= nil and GameTooltip:IsShown() == true
end

-- The game's world map with its quest log (QuestMapFrame): every change of the tracking closes the quest details there
-- when the quest shown is not the tracked one (QuestMapFrame_UpdateSuperTrackedQuest), so no session while it is open
-- (since 1.4.3, GitHub issue 3 by tryptotran).
local function worldMapShown()
	return WorldMapFrame ~= nil and WorldMapFrame:IsShown() == true
end

-- The game's navigation marker (the sign that points to what is tracked) is hidden while a session runs, so that it
-- does not jump from flight master to flight master; the game's own alphas come back after it.
local function showMarker(shown)
	if markerHidden == not shown then return end
	local states, marker = Enum and Enum.NavigationState, SuperTrackedFrame
	if not states or not marker or type(marker.SetTargetAlphaForState) ~= "function" then return end
	for name, alpha in pairs(NAV_ALPHA) do
		if states[name] then call(marker.SetTargetAlphaForState, marker, states[name], shown and alpha or 0) end
	end
	markerHidden = not shown
end

-- Moving outside a session makes the place a stale one; standing still starts the wait for the last round.
local function setMoving(on)
	if on == moving then return end
	moving = on
	if motion then motion:SetMoving(on, now()) end
	if running then
		running.samples, running.search, running.solveAt = {}, nil, 0
	end
	if on then
		calibrations, restUntil, calibrating, standMoved = 0, 0, nil, false
		if next(tried) then tried = {} end
		movingSince = now()
		if fix and not running then stale = true end
	else
		stillSince, tries = now(), 0
	end
end

-- true or false; nil where the game does not say.
local function movingNow()
	local m = DR.Safe(call(IsPlayerMoving))
	if type(m) == "boolean" then return m end
	return nil
end

local function distanceNow()
	local d = DR.Safe(call(C_Navigation.GetDistance))
	if type(d) == "number" and d > 0 and d < 1e6 then return d end
	return nil
end

local function trackedIs(id)
	local kind, typeID = call(C_SuperTrack.GetSuperTrackedMapPin)
	return DR.Safe(kind) == TAXI and DR.Safe(typeID) == id
end

local function refusedCount()
	local n = 0
	for _ in pairs(refused) do n = n + 1 end
	return n
end

-- A new place; the way the player walks follows once the place is MIN_STEP yards from where it was measured last
-- (places a few yards apart turned the arrow at random, OneForAll found).
local function setFix(x, y, z, residual, n, instance)
	if fix and fix.instance ~= instance then ref, heading = nil, nil end
	fix = { x = x, y = y, z = z, instance = instance, t = now(), residual = residual, n = n }
	stale, tries = false, 0
	if not ref then
		ref = { x = x, y = y }
	else
		local dx, dy = x - ref.x, y - ref.y
		local d = math.sqrt(dx * dx + dy * dy)
		if d >= MIN_STEP then
			heading = { x = dx / d, y = dy / d }
			ref = { x = x, y = y }
		end
	end
	DR:Fire("POSITION_CHANGED", Locator:Spot())
end

-- Where the game's navigation marker of the tracked flight master stands across the screen: -1 the left edge, 1 the
-- right one; nil when it is off the screen (behind the player or beside the view) or the game does not say. As in
-- OneForAll (OneForAll © Smoergi).
local function screenOffset()
	local nav = call(C_Navigation.GetFrame)
	if not nav or not WorldFrame then return nil end
	if DR.Safe(call(C_Navigation.WasClampedToScreen)) == true then return nil end
	-- the game's own marker shows nothing without a valid place on the screen (SuperTrackedFrame.lua)
	if DR.Safe(call(C_Navigation.HasValidScreenPosition)) == false then return nil end
	local x = DR.Safe(call(nav.GetCenter, nav))
	local wx = DR.Safe(call(WorldFrame.GetCenter, WorldFrame))
	local w = DR.Safe(call(WorldFrame.GetWidth, WorldFrame))
	local s = DR.Safe(call(nav.GetEffectiveScale, nav)) or 1
	local ws = DR.Safe(call(WorldFrame.GetEffectiveScale, WorldFrame)) or 1
	if type(x) ~= "number" or type(wx) ~= "number" or type(w) ~= "number" or w <= 0 then return nil end
	local off = (x * s - wx * ws) / (w * ws / 2)
	if off ~= off or math.abs(off) > 0.95 then return nil end
	return off
end

-- The field of view belongs to the game's setting cameraFov and to the shape of the window: how the game spreads the
-- setting across a wide window is not known, so the factor is learned on the screen (below) for each of them.
local function fovKey()
	local w = DR.Safe(call(WorldFrame and WorldFrame.GetWidth, WorldFrame))
	local h = DR.Safe(call(WorldFrame and WorldFrame.GetHeight, WorldFrame))
	local shape = type(w) == "number" and type(h) == "number" and h > 0 and ("%.2f"):format(w / h) or "?"
	return tostring(DR.Safe(call(GetCVar, "cameraFov"))) .. "/" .. shape
end

-- tan of half the camera's field of view across the screen: as learned for this setting and window, else from the
-- setting cameraFov (90 at first) as if it were the view across (the bounds as in OneForAll, OneForAll © Smoergi)
local function fovK()
	local key = fovKey()
	if fovLearned.key ~= key then fovLearned = { ks = {}, key = key } end
	if fovLearned.k then return fovLearned.k end
	local fov = tonumber(DR.Safe(call(GetCVar, "cameraFov"))) or 90
	fov = math.max(30, math.min(120, fov))
	return math.tan(math.rad(fov) / 2)
end

-- The factor from two markers read one right after the other while the player stands (the idea of OneForAll, solved
-- anew; the limits and the middle of the last nine as in OneForAll, OneForAll © Smoergi): both give the same view, b1 + atan(o1 k) = b2 + atan(o2 k), with d = b2 - b1 that is the quadratic
-- tan(d) o1 o2 k^2 - (o1 - o2) k + tan(d) = 0. Only markers on both sides of the middle (o1 o2 <= 0) count: on one side
-- both roots fit exactly (their product is 1 / (o1 o2)), on both sides one root is positive. It must fit within a
-- degree; the middle of the last nine is taken once three lie within a tenth of it.
local function solveK(a, b)
	local d = wrap(b.bearing - a.bearing)
	local p, q, tn = a.off, b.off, math.tan(d)
	if p * q > 0 or math.abs(p - q) < 0.3 or math.abs(d) > math.rad(80) then return nil end
	local qa, qb, qc = tn * p * q, -(p - q), tn
	local roots = {}
	if math.abs(qa) < 1e-9 then
		if math.abs(qb) > 1e-9 then roots[1] = -qc / qb end
	else
		local disc = qb * qb - 4 * qa * qc
		if disc < 0 then return nil end
		local s = math.sqrt(disc)
		roots[1], roots[2] = (-qb + s) / (2 * qa), (-qb - s) / (2 * qa)
	end
	for _, k in ipairs(roots) do
		if k >= K_MIN and k <= K_MAX and math.abs(wrap(math.atan(p * k) - math.atan(q * k) - d)) < math.rad(1) then
			return k
		end
	end
	return nil
end

local function learnK(a, b)
	local k = solveK(a, b)
	if not k then return end
	local ks = fovLearned.ks
	ks[#ks + 1] = k
	if #ks > 9 then table.remove(ks, 1) end
	if #ks >= 3 then
		local sorted = {}
		for i, v in ipairs(ks) do sorted[i] = v end
		table.sort(sorted)
		local middle, agree = sorted[math.floor((#sorted + 1) / 2)], 0
		for _, v in ipairs(ks) do
			if math.abs(v - middle) <= 0.1 * middle then agree = agree + 1 end
		end
		if agree >= 3 then fovLearned.k = middle end
	end
end
Locator.SolveK = solveK -- for the checks in tools/szenario.lua
Locator.LearnK = learnK
function Locator:FieldOfView() return fovLearned.k, #fovLearned.ks end

-- The view direction (since 1.5.0, as in OneForAll; OneForAll © Smoergi): a flight master in front of the camera stands
-- left or right of the screen's middle by the angle between the view and the way to it, whose bearing the place gives.
-- Smoothed a little; a big turn is taken at once.
local function readView(t)
	if not fix or t - lastSwitch < STEP_SETTLE then return end
	local kind, id = call(C_SuperTrack.GetSuperTrackedMapPin)
	kind, id = DR.Safe(kind), DR.Safe(id)
	local node = kind == TAXI and id and DR.TaxiNodes[id]
	if not node then return end
	local off = screenOffset()
	if not off then return end
	local bearing = math.atan2(node[4] - fix.y, node[3] - fix.x)
	local reading = { id = id, bearing = bearing, off = off, t = t, still = not moving }
	fovK() -- forgets what was learned when the setting or the window changed
	-- only the pair around a switch of calibrate (the camera kept still in between as far as can be told); a switch of
	-- the search comes after the camera turned the marker away, its pair would not share one view
	if calibrating and calibrating.from.id ~= id then
		if t - calibrating.at < 0.5 and reading.still then learnK(calibrating.from, reading) end
		calibrating = nil
	end
	seen = reading
	local yaw = wrap(bearing + math.atan(off * fovK()))
	if view.yaw and t - view.at < VIEW_FRESH and math.abs(wrap(yaw - view.yaw)) < math.rad(60) then
		yaw = wrap(view.yaw + wrap(yaw - view.yaw) * 0.6)
	end
	view.yaw, view.at = yaw, t
	view.targetYaw, view.rate = yaw, 0
	if next(tried) then tried = {} end -- a flight master in view: should it leave it, the search starts anew
end

-- The flight masters of a round: the first ANCHORS the game takes, the one nearest the view (or the way the player
-- walks) last, so that it stays tracked until the next round; the spares behind them.
local function roundOrder(r)
	local main, spare = {}, {}
	for _, id in ipairs(r.anchors) do
		if not refused[id] then
			if #main < ANCHORS then main[#main + 1] = id else spare[#spare + 1] = id end
		end
	end
	local aim = view.yaw and now() - view.at <= VIEW_FRESH and view.yaw or nil
	if not aim and heading then aim = math.atan2(heading.y, heading.x) end
	if aim and fix then
		local off = {}
		for _, id in ipairs(main) do
			local n = DR.TaxiNodes[id]
			off[id] = math.abs(wrap(math.atan2(n[4] - fix.y, n[3] - fix.x) - aim))
		end
		table.sort(main, function(a, b) return off[a] > off[b] end)
	end
	for _, id in ipairs(spare) do main[#main + 1] = id end
	return main
end

-- The end of a session: the player's tracking comes back, unless the player (or another addon) chose something else
-- meanwhile (giveBack false). While the world map with its quest log is open, it comes back only once the map closes:
-- each change of the tracking closes the quest details there (GitHub issue 3), and a click on a quest in the
-- objective tracker opens them while the session still holds a flight master.
local function ownAnchor(anchors, id)
	for _, a in ipairs(anchors or {}) do
		if a == id then return true end
	end
	return false
end

-- What the game tracks, in one line: to see whether it changed (world map open, see the event handler).
local function trackKey()
	local st = C_SuperTrack
	local pinType, pinID = call(st.GetSuperTrackedMapPin)
	return table.concat({ tostring(DR.Safe(call(st.GetHighestPrioritySuperTrackingType))), tostring(DR.Safe(pinType)),
		tostring(DR.Safe(pinID)), tostring(DR.Safe(call(st.GetSuperTrackedQuestID))),
		tostring(DR.Safe(call(st.IsSuperTrackingUserWaypoint))) }, ":")
end

-- Gives the noted tracking back; a flight master of the session still tracked afterwards (the game did not take it)
-- is a leftover, which the next session does not take for the player's choice.
local function giveBack(saved, anchors)
	restoreTracking(saved)
	local kind, id = call(C_SuperTrack.GetSuperTrackedMapPin)
	kind, id = DR.Safe(kind), DR.Safe(id)
	leftover = kind == TAXI and ownAnchor(anchors, id) and id or nil
	-- the player's own flight master, given back as noted, is no leftover (third review)
	if leftover and saved and saved.kind == TYPE.MapPin and saved.pinType == TAXI and saved.pinID == leftover then
		leftover = nil
	end
end

local function stop(giveBackNow)
	local r = running
	if not r then return end
	if motion then motion:SetMoving(false, now()) end
	running = nil
	calibrating = nil
	if moving and fix then stale = true end -- the player walks on without a session: the place gets old
	if giveBackNow ~= false and worldMapShown() then
		pending = { saved = r.saved, anchors = r.anchors, key = trackKey() }
		return -- the game's marker stays hidden until then
	end
	if giveBackNow ~= false then giveBack(r.saved, r.anchors) end
	showMarker(true)
end

local function givePendingBack()
	if not pending or worldMapShown() then return end
	local p = pending
	pending = nil
	giveBack(p.saved, p.anchors)
	showMarker(true)
end

-- Whether the game tracks one of the session's flight masters, or still exactly what the player tracked when it began
-- (before the game took a switch: some flight masters it refuses, and it might take one only a moment later).
local function trackedOwn(r)
	local kind, id = call(C_SuperTrack.GetSuperTrackedMapPin)
	return DR.Safe(kind) == TAXI and ownAnchor(r.anchors, DR.Safe(id))
end

local function asAtStart(r)
	local state, s = noteTracking(), r.start
	if not state or not s then return false end
	return state.kind == s.kind and state.pinType == s.pinType and state.pinID == s.pinID and state.quest == s.quest
		and state.waypoint == s.waypoint and state.contentType == s.contentType and state.contentID == s.contentID
		and state.vignette == s.vignette
end

-- Before each switch: is the tracking still the session's? If not, the player or another addon chose something
-- (SUPER_TRACKING_CHANGED arrives only later) and that choice stays; no session for a while.
local function stillOurs()
	local r = running
	if not r or trackedOwn(r) or asAtStart(r) then return true end
	stop(false)
	waitUntil = now() + BACK_OFF
	return false
end

local function track(id)
	call(C_SuperTrack.SetSuperTrackedMapPin, TAXI, id)
end

local function projectionSetup(instanceID)
	local faction = DR.Safe(UnitFactionGroup and UnitFactionGroup("player"))
	local side = faction == "Alliance" and 1 or faction == "Horde" and 2 or 3
	local cacheKey = tostring(instanceID) .. ":" .. side
	local cached = projectionFor[cacheKey]
	if cached then return cached.anchors, cached.home end
	local home = { minX = math.huge, minY = math.huge, maxX = -math.huge, maxY = -math.huge, tall = 1600 }
	for _, dungeon in ipairs(DR:GetDungeonsForInstance(instanceID)) do
		for _, floor in ipairs(dungeon.floors) do
			local info = DR.Floors[floor]
			local w, f = info and info.world, info and info.frame
			if w then
				home.minX, home.maxX = math.min(home.minX, w[1]), math.max(home.maxX, w[3])
				home.minY, home.maxY = math.min(home.minY, w[2]), math.max(home.maxY, w[4])
			elseif f then
				local det = f[1] * f[5] - f[2] * f[4]
				if det ~= 0 then
					for _, p in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
						local du, dv = p[1] - f[3], p[2] - f[6]
						local x, y = (du * f[5] - f[2] * dv) / det, (f[1] * dv - du * f[4]) / det
						home.minX, home.maxX = math.min(home.minX, x), math.max(home.maxX, x)
						home.minY, home.maxY = math.min(home.minY, y), math.max(home.maxY, y)
					end
				end
			end
		end
	end
	if home.minX == math.huge then return nil end
	home.x, home.y = (home.minX + home.maxX) / 2, (home.minY + home.maxY) / 2
	home.z = fix and fix.instance == instanceID and fix.z or lastOutside and lastOutside.z or 0
	if lastOutside and lastOutside.x >= home.minX - 100 and lastOutside.x <= home.maxX + 100
		and lastOutside.y >= home.minY - 100 and lastOutside.y <= home.maxY + 100 then
		home.x, home.y = lastOutside.x, lastOutside.y
	end
	local list = {}
	for id, node in pairs(DR.TaxiNodes) do
		if node[2] == 3 or side == 3 or node[2] == side then
			local dx = math.max(home.minX - node[3], 0, node[3] - home.maxX)
			local dy = math.max(home.minY - node[4], 0, node[4] - home.maxY)
			if dx * dx + dy * dy >= 500 * 500 then
				list[#list + 1] = { id = id, d = (node[3] - home.x) ^ 2 + (node[4] - home.y) ^ 2 }
			end
		end
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	local anchors, sectors, chosen = {}, {}, {}
	for _, entry in ipairs(list) do
		local node = DR.TaxiNodes[entry.id]
		local sector = math.floor((math.atan2(node[4] - home.y, node[3] - home.x) + math.pi)
			/ (2 * math.pi) * 16) % 16 + 1
		if not sectors[sector] then
			sectors[sector] = true
			chosen[entry.id] = true
			anchors[#anchors + 1] = entry.id
		end
	end
	for _, entry in ipairs(list) do
		if #anchors >= 24 then break end
		if not chosen[entry.id] then anchors[#anchors + 1] = entry.id end
	end
	projectionFor[cacheKey] = { anchors = anchors, home = home }
	return anchors, home
end

local function markerCenter(nav)
	local result = { pcall(nav.GetCenter, nav) }
	if not result[1] then return nil end
	if issecretvalue and (issecretvalue(result[2]) or issecretvalue(result[3])) then return false end
	local x, y = DR.Safe(result[2]), DR.Safe(result[3])
	if type(x) ~= "number" or type(y) ~= "number" then return nil end
	return x, y
end

local function projectionSwitch(r, t)
	if not stillOurs() then return end
	for _ = 1, #r.anchors do
		r.cursor = r.cursor % #r.anchors + 1
		local id = r.anchors[r.cursor]
		if not refused[id] then
			track(id)
			if running ~= r then return end
			r.current = { id = id, at = t, frames = 0 }
			lastSwitch = t
			return
		end
	end
	gaveUp[r.instance] = true
	stop()
end

local function turnWindow()
	return math.max(VIEW_TURN_WAIT, 12 * frameTime)
end

local function historyWindow()
	return math.max(1, 12 * frameTime)
end

local function rateWindow()
	return math.max(0.5, 3 * frameTime)
end

-- Estimate angular speed from a short history of raw solutions. The mean is only used for the
-- residuals; the arrow still follows the accepted raw direction. Outlier-heavy histories return no
-- rate at all. This is a small, bounded calculation, not another position solve.
local function viewRate(center)
	local history = view.history or {}
	local count, sumT, sumO, sumTT, sumTO = 0, 0, 0, 0, 0
	for _, sample in ipairs(history) do
		local off = wrap(sample.yaw - center)
		if math.abs(off) <= VIEW_RATE_CLUSTER then
			count = count + 1
			sumT, sumO, sumTT, sumTO = sumT + sample.at, sumO + off, sumTT + sample.at * sample.at,
				sumTO + sample.at * off
		end
	end
	if count < 3 then return 0 end
	local spread = count * sumTT - sumT * sumT
	if spread <= 1e-9 then return 0 end
	local rate = (count * sumTO - sumT * sumO) / spread
	local meanT, meanO = sumT / count, sumO / count
	local squared = 0
	for _, sample in ipairs(history) do
		local off = wrap(sample.yaw - center)
		if math.abs(off) <= VIEW_RATE_CLUSTER then
			local error = off - meanO - rate * (sample.at - meanT)
			squared = squared + error * error
		end
	end
	if math.sqrt(squared / count) > VIEW_RATE_SCATTER then return 0 end
	return DR.Clamp(rate, -VIEW_RATE_MAX, VIEW_RATE_MAX)
end

-- Projection solves are independent estimates of the same view. A large turn needs both a pending
-- candidate and a majority of recent solutions in its direction. Alternating mirrored estimates never
-- get that majority, while two nearby estimates can confirm a real turn.
local function recordProjectionView(yaw, t)
	if type(yaw) ~= "number" or yaw ~= yaw then return end
	yaw = wrap(yaw)
	view.history = view.history or {}
	view.history[#view.history + 1] = { yaw = yaw, at = t }
	if #view.history > VIEW_HISTORY then table.remove(view.history, 1) end
	for i = #view.history, 1, -1 do
		if t - view.history[i].at > historyWindow() then table.remove(view.history, i) end
	end
	local previous = view.yaw
	local difference = previous and math.abs(wrap(yaw - previous)) or nil
	if difference and difference > VIEW_TURN_CONFIRM then
		local agreeing = 0
		for _, sample in ipairs(view.history) do
			if math.abs(wrap(sample.yaw - yaw)) <= VIEW_TURN_AGREE then agreeing = agreeing + 1 end
		end
		if view.turnYaw and t - view.turnAt <= turnWindow()
			and math.abs(wrap(yaw - view.turnYaw)) <= VIEW_TURN_AGREE
			and agreeing * 2 > #view.history then
			view.turnYaw, view.turnAt = nil, nil
		else
			view.turnYaw, view.turnAt, view.at, view.rate = yaw, t, t, 0
			return view.yaw, view.turnYaw, view.rate
		end
	end
	view.turnYaw, view.turnAt = nil, nil
	local target = yaw
	if previous and t - view.at < turnWindow() and difference and difference < math.rad(60) then
		yaw = wrap(previous + wrap(target - previous) * 0.6)
	end
	view.yaw, view.targetYaw, view.at = yaw, target, t
	view.rate = viewRate(target)
	return view.yaw, view.turnYaw, view.rate
end
Locator.RecordProjectionView = recordProjectionView -- deterministic checks without the solver

-- The display approaches the accepted direction, never extrapolates beyond it, and stops at the
-- short rate window even when no new solution arrives. A pending outlier keeps the previous direction.
function Locator:ViewAngle()
	if not view.yaw then return nil end
	local target = view.targetYaw or view.yaw
	local delta = wrap(target - view.yaw)
	local step = (view.rate or 0) * DR.Clamp(now() - view.at, 0, rateWindow())
	if delta == 0 or step == 0 then return view.yaw end
	if math.abs(step) >= math.abs(delta) then return target end
	return wrap(view.yaw + step)
end

function Locator:ViewTiming()
	return frameTime, turnWindow(), historyWindow(), rateWindow()
end

local function projectionSearch(r, t)
	local search = r.search
	if not search then return end
	local px, py, pz, yaw, pitch, residual, count = DR.Projection.Step(search, SOLVE_BUDGET)
	if not search.done then return end
	r.search, r.solveAt = nil, t
	if search.error then
		blocked = "projection error"
		stop()
		if geterrorhandler then geterrorhandler()(search.error) end
		return
	end
	local fresh = not moving or t - search.newest <= 0.8
	local pose, reason, limitedZoom
	if px and fresh then
		if motion then
			pose, reason, limitedZoom = motion:Accept({ x = px, y = py, z = pz, yaw = yaw, pitch = pitch,
				residual = residual, count = count, zoom = search.zoom or 0 }, t)
		else
			pose, reason = { x = px, y = py, z = pz, yaw = yaw, pitch = pitch }, true
		end
	end
	if px and fresh then recordProjectionView(yaw, t) end
	if reason == true then
		setFix(pose.x, pose.y, pose.z, residual, count, r.instance)
		fix.projection, fix.floor = true, motion and motion:Floor() or nil
		r.estimate = { pose.x, pose.y, pose.z, pose.yaw, pose.pitch }
	elseif limitedZoom then
		for _, sample in pairs(r.samples) do sample.zoom = math.min(sample.zoom, limitedZoom) end
	end
	last = { readings = search.count, residual = residual, anchors = #r.anchors, refused = refusedCount(),
		why = reason == true and "fix" or (not px and "no consistent projection")
			or (not fresh and "old search") or reason or "no stable fix", projection = true }
end

local function projectionStep(r, t)
	if motion then motion:Prepare() end
	projectionSearch(r, t)
	if running ~= r then return end
	local current = r.current
	if not current then projectionSwitch(r, t) return end
	current.frames = current.frames + 1
	if not trackedIs(current.id) then
		if t - current.at >= 0.5 then
			if stillOurs() then
				refused[current.id] = true
				projectionSwitch(r, t)
			end
		end
		return
	end
	local g = DR.Projection.Geometry()
	if g == false then
		blocked = "secret marker size"
		stop()
		return
	end
	if not g then
		if t - current.at >= 0.8 then
			silent = silent + 1
			if silent >= SILENT_SWITCHES then blocked = "no navigation marker" stop() return end
			projectionSwitch(r, t)
		end
		return
	end
	local nav = call(C_Navigation.GetFrame)
	local x, y
	if nav then x, y = markerCenter(nav) end
	if x == false then
		blocked = "secret marker position"
		stop()
		return
	end
	if x and DR.Safe(call(C_Navigation.HasValidScreenPosition)) ~= false then
		if not moving and current.x and (math.abs(x - current.x) > 3 or math.abs(y - current.y) > 3) then
			r.samples, r.search = {}, nil -- a larger camera move invalidates observations from the previous view
			current.frames = 1
		end
		local screenA = (x * (g.markerScale or 1) - g.cx) / g.focal
		if current.screenA and current.readAt and t > current.readAt then
			local rate = wrap(math.atan(screenA) - math.atan(current.screenA)) / (t - current.readAt)
			if math.abs(rate) <= VIEW_RATE_MAX then
				view.sampleRate = view.sampleRate and view.sampleRate * 0.75 + rate * 0.25 or rate
			end
		end
		current.screenA, current.readAt = screenA, t
		current.x, current.y = x, y
		if current.frames >= 2 then
			local n = DR.TaxiNodes[current.id]
			local rawZoom = DR.Safe(call(GetCameraZoom)) or 0
			if r.zoom and math.abs(rawZoom - r.zoom) > 0.1 then r.samples, r.search = {}, nil end
			r.zoom = rawZoom
			r.samples[current.id] = { id = current.id, x = x, y = y, xw = n[3], yw = n[4], zw = n[5],
				zoom = motion and motion:Camera(rawZoom, t) or rawZoom,
				kind = DR.Safe(call(C_Navigation.WasClampedToScreen)) == true and "side" or "free", t = t }
			silent = 0
		end
	end
	if current.frames < 2 then return end
	local list = {}
	local newest = 0
	local oldest = moving and t - 0.5 or t - 1.2
	for _, s in pairs(r.samples) do
		if s.t >= oldest then
			list[#list + 1] = s
			newest = math.max(newest, s.t)
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	local stale = not moving and r.search and r.estimate and not r.search.raysOnly and newest - (r.search.newest or 0) >= 2
	if #list >= 6 and (not r.search or stale or (not r.search.raysOnly and #list >= r.search.count + 6))
		and t - r.solveAt >= 0.1 then
		if r.estimate and motion then r.estimate.vx, r.estimate.vy, r.estimate.at = motion:Velocity() end
		if r.estimate then r.estimate.rate, r.estimate.moving = view.sampleRate, moving end
		r.search = DR.Projection.Start(list, g, r.home, r.estimate)
		if r.search then
			r.search.zoom = list[1].zoom
			r.search.newest = 0
			for _, s in ipairs(list) do r.search.newest = math.max(r.search.newest, s.t) end
		end
	end
	projectionSwitch(r, t)
end

-- A whole round within one frame, where the game answers within the call: each flight master in turn, its distance
-- read right after the switch (it jumps away from the one before). A round that gives no place ends this way for the
-- game session: then one flight master after the other.
local function burst(t)
	local r = running
	if not stillOurs() then return end
	lastBurst, lastSwitch = t, t
	local list, before = {}, distanceNow()
	for _, id in ipairs(roundOrder(r)) do
		if #list >= ANCHORS then break end
		track(id)
		if running ~= r then return end -- SUPER_TRACKING_CHANGED ended the session meanwhile
		local after = distanceNow()
		if after and trackedIs(id) and (not before or math.abs(after - before) > SAME_READING) then
			local n = DR.TaxiNodes[id]
			list[#list + 1] = { x = n[3], y = n[4], z = n[5], d = after, id = id }
			before = after
		end
	end
	local x, y, z, residual = Locator.Solve(list, r.mx, r.my)
	local good = x and #list >= FIX_READINGS and residual <= MAX_RESIDUAL
	if good then
		setFix(x, y, z, residual, #list, r.instance)
		silent = 0
	else
		trustCall = false
		cur = 0 -- one after the other starts anew (a flight master of an earlier search is not the one tracked)
	end
	last = { readings = #list, frames = 1, residual = residual, anchors = #r.anchors, refused = refusedCount(),
		why = good and "fix" or (x and "misfit") or "too few" }
end

-- One after the other: the next flight master the game takes (or the one of index want).
-- Whether the flight master at index i belongs to the round: since 1.5.3 one after the other only over the first
-- ANCHORS the game takes, the spares step in for refused ones, as in OneForAll (OneForAll © Smoergi). Over the whole
-- list (up to nine) the distances of a moment were older, and the arrow trailed the player by about four yards. A
-- flight master whose distance did not come in time sits out BENCH seconds, a spare takes its place (with two slow
-- ones among six, four distances never came within a moment of each other); only where too few are left, those
-- sitting out fill the round up.
local function roundOf(r, t)
	local round, n = {}, 0
	for pass = 1, 2 do -- first those that answer in time, then (only where too few) those sitting out
		for k, id in ipairs(r.anchors) do
			local out = bench[id] ~= nil and bench[id] > t
			if n < ANCHORS and not refused[id] and out == (pass == 2) then round[k], n = true, n + 1 end
		end
	end
	return round
end

local function switchNext(r, t, want)
	if not stillOurs() then return end
	local n = #r.anchors
	local round = not want and roundOf(r, t) or nil -- the search and the calibration pick any flight master of the list
	for _ = 1, n do
		cur = want or (cur % n + 1)
		want = nil
		local id = r.anchors[cur]
		if not refused[id] and (not round or round[cur]) then
			lastValue = distanceNow()
			track(id)
			switchedAt, lastSwitch = t, t
			return
		end
	end
end

-- Flight masters that still answer here.
local function usableCount(r)
	local usable = 0
	for _, id in ipairs(r.anchors) do
		if not refused[id] then usable = usable + 1 end
	end
	return usable
end

-- One after the other: the distances of the last moments together (while standing only those since the stop).
local function solveRecent(r, t)
	local since = moving and t - AGE_MOVING or math.max(stillSince, t - AGE_STILL)
	-- since 1.5.3: in the first AGE_MOVING seconds of a walk the distances of the stand just left count too (the player
	-- is still near it), so the first new place comes with the first new distance instead of after four, unless a new
	-- distance did not fit the place of the stand (step: the player was moved while standing). OneForAll gets this by
	-- measuring on while the player stands (OneForAll © Smoergi); here the stand rests.
	if moving and not standMoved and t - movingSince <= AGE_MOVING then since = math.min(since, stillSince) end
	local list = {}
	for _, id in ipairs(r.anchors) do
		local rd = readings[id]
		if rd and rd.t >= since then
			local n = DR.TaxiNodes[id]
			list[#list + 1] = { x = n[3], y = n[4], z = n[5], d = rd.d, id = id }
		end
	end
	-- standing, as many as a round has (fewer only where the game refuses flight masters): noisy distances of five
	-- still fitted a wrong place now and then; walking, four (since 1.5.3, MOVE_READINGS)
	local need = MOVE_READINGS
	if not moving then
		need = math.max(FIX_READINGS, math.min(ANCHORS, usableCount(r)))
	end
	if #list < need then return end
	local x, y, z, residual = Locator.Solve(list, r.mx, r.my)
	local good = x and residual <= (moving and MAX_RESIDUAL_MOVING or MAX_RESIDUAL)
	-- since 1.5.3 (review of 02.12.2026): a place from fewer than FIX_READINGS distances only near a fresh one, at most as
	-- far as the player can have walked since; with four distances the misfit tells almost nothing (wrong places 20 to
	-- over 100 yards off passed it). Without such a fresh place, five as before.
	if good and #list < FIX_READINGS then
		local base = fix ~= nil and not stale and fix.instance == r.instance and fix or nil
		good = base ~= nil and math.sqrt((x - base.x) ^ 2 + (y - base.y) ^ 2)
			<= WALK_SLACK + WALK_SPEED * (t - math.max(base.t, movingSince))
	end
	if good then setFix(x, y, z, residual, #list, r.instance) end
	last = { readings = #list, residual = residual, anchors = #r.anchors, refused = refusedCount(),
		why = good and "fix" or (x and "misfit") or "too few" }
end

-- One after the other: as many distances as flight masters answer, without a place, while the player stands rest the
-- switching for REST seconds (else it would switch on and on, which made the game stutter and the arrows at the
-- minimap flicker in 1.4.0); with fewer flight masters answering than a place needs, the session ends for this
-- instance (step).
local function restAfterRound(r, t)
	tries = tries + 1
	if not moving and (not fix or fix.t < stillSince) and tries >= math.min(ANCHORS, usableCount(r)) then
		tries = 0
		restUntil = t + REST
		return true
	end
	return false
end

-- One after the other: a frame; the distance of the tracked flight master once it shows, or the next one. A flight
-- master the game did not take when it was switched to counts as refused.
local function step(r, t)
	if cur == 0 then switchNext(r, t) return end
	if t - switchedAt < STEP_SETTLE then return end
	local id = r.anchors[cur]
	local d = distanceNow()
	if trackedIs(id) and d and d ~= lastValue then
		readings[id] = { d = d, t = t }
		lastValue, silent = d, 0
		if moving and not standMoved and fix and t - movingSince <= AGE_MOVING then
			local n = DR.TaxiNodes[id]
			local expect = math.sqrt((n[3] - fix.x) ^ 2 + (n[4] - fix.y) ^ 2 + (n[5] - (fix.z or n[5])) ^ 2)
			if math.abs(d - expect) > WALK_SLACK + WALK_SPEED * (t - movingSince) then standMoved = true end
		end
		solveRecent(r, t)
		if not restAfterRound(r, t) then switchNext(r, t) end
		return
	end
	if t - switchedAt >= STEP_SETTLE + STEP_TIMEOUT then
		if not stillOurs() then return end -- a choice of the player is no refusal
		if not trackedIs(id) then
			refused[id] = true
		else
			-- tracked, but its distance did not come in time: it sits out BENCH seconds (roundOf)
			bench[id] = t + BENCH
		end
		silent = silent + 1
		if silent >= SILENT_SWITCHES then
			blocked = "no answer"
			stop()
			return
		end
		if usableCount(r) < FIX_READINGS then
			gaveUp[r.instance] = true
			stop()
			return
		end
		switchNext(r, t)
	end
end

-- Whether the place holds: the player stands, and the place was found after standing SETTLE seconds.
local function holds()
	return not moving and fix ~= nil and not stale and fix.instance == running.instance and fix.t >= stillSince + SETTLE
end

-- The place holds: no rounds, the flight master whose marker is in view stays tracked (the view every frame). Without
-- a view for VIEW_SEARCH seconds the next one is tried, since 1.5.3 on and on until one is in view, about as fast as
-- OneForAll switches all the time (OneForAll © Smoergi): each one of the list (the spares too) once, nearest to the view
-- seen last first, then again from the nearest (before 1.5.3: every half second, one round of the list per stand).
local function search(t)
	if t - lastSwitch < VIEW_SEARCH or (view.at and view.at > t - VIEW_SEARCH) then return end
	if not call(C_Navigation.GetFrame) then return end
	local aim = view.yaw or (heading and math.atan2(heading.y, heading.x))
	local pick, best
	for i, id in ipairs(running.anchors) do
		local n = DR.TaxiNodes[id]
		if n and i ~= cur and not refused[id] and not tried[id] then
			local off = aim and fix and math.abs(wrap(math.atan2(n[4] - fix.y, n[3] - fix.x) - aim)) or i
			if not best or off < best then pick, best = i, off end
		end
	end
	if not pick then
		tried = {} -- all of the list tried: again from the nearest
		return
	end
	tried[running.anchors[pick]] = true
	switchNext(running, t, pick)
end

-- The place holds and a marker is in view, but the field of view is not known yet: now and then another flight
-- master that should stand on the screen, so that two markers one after the other teach it (learnK); at most
-- CALIBRATE switches per stand. False where none was due.
local function calibrate(t)
	if fovLearned.k or calibrations >= CALIBRATE or t - lastSwitch < CALIBRATE_GAP then return false end
	local kind, tracked = call(C_SuperTrack.GetSuperTrackedMapPin)
	if not seen or DR.Safe(kind) ~= TAXI or seen.id ~= DR.Safe(tracked) or t - seen.t > 0.3 or not view.yaw then
		return false
	end
	local reach = math.atan(0.8 * fovK())
	for i, id in ipairs(running.anchors) do
		local n = DR.TaxiNodes[id]
		if id ~= seen.id and not refused[id] and n then
			local bearing = math.atan2(n[4] - fix.y, n[3] - fix.x)
			-- on the other side of the middle than the marker read (only such pairs tell the factor, solveK)
			local side = wrap(bearing - view.yaw) * wrap(seen.bearing - view.yaw)
			if math.abs(wrap(bearing - view.yaw)) < reach and math.abs(wrap(bearing - seen.bearing)) > math.rad(12)
				and side <= 0 then
				calibrations = calibrations + 1
				calibrating = { from = seen, at = t }
				switchNext(running, t, i)
				return true
			end
		end
	end
	calibrations = CALIBRATE -- no second flight master in view from here
	return false
end

local function begin(t)
	local instanceID = DR.currentInstanceID
	local projected = DR.Projection ~= nil and type(C_Navigation.GetFrame) == "function"
	local anchors, home
	if projected then
		anchors, home = projectionSetup(instanceID)
	else
		anchors = pickAnchors(instanceID)
	end
	if not anchors or #anchors < MIN_READINGS then
		waitUntil = t + BACK_OFF
		return
	end
	local saved = noteTracking()
	if not saved then
		waitUntil = t + BACK_OFF
		return
	end
	-- a flight master of an earlier session still tracked (a giving back the game did not take) is not the player's;
	-- one the player tracked on purpose (also one of these) is
	if saved.kind == TYPE.MapPin and saved.pinType == TAXI and leftover ~= nil and saved.pinID == leftover then
		saved.kind, saved.pinType, saved.pinID = nil, nil, nil
	end
	leftover = nil -- used once: a later choice of the same flight master is the player's
	local mx, my = instanceMiddle(instanceID)
	-- start: what was tracked, unchanged, for stillOurs
	running = { anchors = anchors, saved = saved, start = noteTracking(), instance = instanceID, mx = mx, my = my,
		projection = projected, home = home, samples = {}, cursor = 0, solveAt = 0 }
	motion = projected and DR.Motion and DR.Motion:New(instanceID) or nil
	if motion then motion.moving = moving end
	readings, cur, lastValue, lastBurst, tries, tried = {}, 0, nil, 0, 0, {}
	showMarker(false)
end

local frame = CreateFrame("Frame")
Locator.frame = frame
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_LEAVING_WORLD")
frame:RegisterEvent("SUPER_TRACKING_CHANGED")
frame:RegisterEvent("PLAYER_STARTED_MOVING")
frame:RegisterEvent("PLAYER_STOPPED_MOVING")
frame:RegisterEvent("QUEST_ACCEPTED")
frame:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
frame:RegisterEvent("QUEST_TURNED_IN")
frame:SetScript("OnEvent", function(_, event, ...)
	if event == "SUPER_TRACKING_CHANGED" then
		-- while a session runs, only its own flight masters may be tracked: anything else is the player's (or another
		-- addon's) choice, which stays; no session for a while then. The same while the tracking waits to be given
		-- back (world map open): a new choice is the player's, nothing to give back then.
		-- With the world map open the session switches nothing: any change from the tracking when it opened is the
		-- player's, also a flight master clicked there that happens to be one of the session's.
		if running then
			local kind, typeID = call(C_SuperTrack.GetSuperTrackedMapPin)
			kind, typeID = DR.Safe(kind), DR.Safe(typeID)
			local foreign
			if running.paused then
				foreign = trackKey() ~= running.paused
			else
				foreign = not (kind == TAXI and ownAnchor(running.anchors, typeID))
			end
			if foreign then
				stop(false)
				waitUntil = now() + BACK_OFF
			end
		end
		if pending and trackKey() ~= pending.key then
			pending = nil
			showMarker(true)
		end
		return
	end
	if event == "QUEST_ACCEPTED" or event == "QUEST_WATCH_LIST_CHANGED" or event == "QUEST_TURNED_IN" then
		local saved = running and running.saved or (pending and pending.saved)
		if saved then upkeep(saved, event, ...) end
		return
	end
	if event == "PLAYER_STARTED_MOVING" or event == "PLAYER_STOPPED_MOVING" then
		setMoving(event == "PLAYER_STARTED_MOVING")
		return
	end
	stop()
	if event == "PLAYER_REGEN_DISABLED" then
		-- the last place stays on the map, faint (MapView), until the first fix after the fight
		if fix then stale = true end
	else
		fix, stale, heading, ref, view, seen = nil, false, nil, nil, {}, nil
	end
end)
frame:SetScript("OnUpdate", function(_, elapsed)
	frameTime = frameTime + 0.1 * (math.min(elapsed or (1 / 60), 0.2) - frameTime)
	local m = movingNow()
	if m ~= nil then setMoving(m) end
	local t = now()
	if DR.Safe(IsInInstance()) ~= true then
		local x, y, z = UnitPosition("player")
		x, y, z = DR.Safe(x), DR.Safe(y), DR.Safe(z)
		if type(x) == "number" and type(y) == "number" then lastOutside = { x = x, y = y, z = z or 0, t = t } end
	end
	givePendingBack()
	if t < waitUntil then return end
	if not Locator:Wanted() then
		stop()
		waitUntil = t + IDLE_CHECK
		return
	end
	-- the world map with its quest log open: no switching and nothing given back meanwhile (GitHub issue 3); no new
	-- session either; one that runs goes on once the map closes
	if worldMapShown() then
		if running and not running.paused then running.paused = trackKey() end -- what was tracked when it opened
		waitUntil = t + IDLE_CHECK
		return
	end
	if running then running.paused = nil end
	if not running then
		begin(t)
		if not running then return end
	end
	if running.projection then
		if not tooltipShown() then projectionStep(running, t) end
		return
	end
	readView(t)
	if tooltipShown() then return end -- no switching while a tooltip is shown
	if holds() then
		if not calibrate(t) then search(t) end
	elseif trustCall then
		if t - lastBurst >= BURST then burst(t) end
	elseif t >= restUntil then -- moving ends a rest (setMoving)
		step(running, t)
	end
end)

-- Whether the place shown is an old one (from before moving or fighting while no session ran, or too old while the
-- player walks): the map draws it faint. Too old: MOVING_FRESH seconds of walking without a new place; since 1.5.3
-- counted from the start of the walk at the latest (before, the place of a longer stand, where no rounds run, was
-- old at the first step, and the arrow turned faint each time the player set off).
function Locator:Held()
	if not fix then return false end
	-- the start of the walk counts only for a place found in the stand before it (review of 02.12.2026: else each short
	-- stop made an old place bright for three more seconds)
	local since = fix.t >= stillSince and math.max(fix.t, movingSince) or fix.t
	return stale or inCombat() or (moving and now() - since > MOVING_FRESH)
end

-- The last position found in the instance the player is in (Held tells whether it is an old one): x (north),
-- y (west), instanceID.
function Locator:Predicted()
	if not fix or blocked or not DR.db or DR.db.locate == false then return nil end
	if fix.instance ~= DR.currentInstanceID then return nil end
	if motion then
		local x, y, z = motion:Predict(now())
		if x then return x, y, z, motion:Floor(), fix.instance end
	end
	return fix.x, fix.y, fix.z, fix.floor, fix.instance
end

function Locator:Get()
	local x, y, _, _, instance = self:Predicted()
	return x, y, instance
end

function Locator:Floor()
	return motion and motion:Floor() or fix and fix.floor or nil
end

-- Group.lua asks for positions only while somebody watches the same instance. It is deliberately separate from
-- Window:IsShown: receiving a request must not open the map, and closing it must not discard the last known place.
function Locator:Watched(on)
	watched = on and true or false
end

-- A copy for sharing, never the solver's own state. A fix found before combat or a walk without a session is marked
-- as a last known place instead of a live one.
function Locator:Spot()
	local x, y, z, _, instance = self:Predicted()
	if not x then return nil end
	local hx, hy = self:Heading()
	return { x = x, y = y, z = z, instance = instance, t = fix.t, hx = hx, hy = hy, live = not self:Held() }
end

-- When the place of Get was found (since 1.5.3: the map's arrow takes a new place in the same frame), nil without one.
function Locator:FixTime()
	if not self:Get() then return nil end
	return fix.t
end

-- Which way the map's arrow points (the game gives no facing inside dungeons): the view direction while one was read
-- in the last VIEW_FRESH seconds (since 1.5.0), else the way the player walks (since 1.4.2); x and y of a unit vector
-- in world coordinates (x north, y west), nil before either is known.
function Locator:Heading()
	if not self:Get() then return nil end
	local yaw = self:ViewAngle()
	if yaw and now() - view.at <= turnWindow() then return math.cos(yaw), math.sin(yaw) end
	if heading then return heading.x, heading.y end
	return nil
end

-- For /fdr pos: a short line about the locator.
function Locator:Describe()
	if not supported() then return "locator: not available in this client" end
	if blocked then return "locator: stopped (" .. blocked .. ")" end
	local state = DR.db and DR.db.locate == false and "off" or "on"
	local text = "locator: " .. state
	if fix then
		if fix.projection then
			text = text .. (", fix %.1fs old, marker error %.1f px from %d markers"):format(now() - fix.t, fix.residual, fix.n)
		else
			text = text .. (", fix %.1fs old, misfit %.1f yd from %d distances"):format(now() - fix.t, fix.residual, fix.n)
		end
		if self:Held() then
			text = text .. (inCombat() and ", kept through the fight" or ", kept until you stand still")
		end
	end
	if last then
		local frames = last.frames and (" in %d frame%s"):format(last.frames, last.frames == 1 and "" or "s") or ""
		local unit = last.projection and "markers" or "distances"
		text = text .. (", last round %s: %d " .. unit .. "%s, %d flight masters, %d refused"):format(tostring(last.why),
			last.readings, frames, last.anchors, last.refused)
	end
	if motion and motion:Status() then text = text .. ", " .. motion:Status() end
	if running then
		local sampleCount = 0
		for _ in pairs(running.samples or {}) do sampleCount = sampleCount + 1 end
		text = text .. (running.search and ", live, searching within the frame budget" or ", live")
			.. (", %d collected markers"):format(sampleCount)
	end
	if pending then text = text .. ", gives the tracking back when the world map closes" end
	if DR.currentInstanceID and gaveUp[DR.currentInstanceID] then text = text .. ", too few flight masters answer here" end
	if running and not moving and now() < restUntil then text = text .. ", rests after a round without a place" end
	if view.yaw and now() - view.at <= VIEW_FRESH then
		text = text .. (", view %d deg"):format(math.floor(math.deg(view.yaw) % 360 + 0.5))
	end
	if fovLearned.k then text = text .. (", field of view %d deg learned"):format(math.floor(math.deg(2 * math.atan(fovLearned.k)) + 0.5)) end
	if not trustCall then text = text .. ", waits for the game's distances" end
	return text
end

-- For the tests: whether a session runs, and the flight masters chosen for an instance.
function Locator:Busy()
	return running ~= nil
end
Locator.PickAnchors = pickAnchors
function Locator:Refused() return refusedCount() end -- for the checks: flight masters refused

-- For the tests: forget everything (fix, refusals, stop) as after a reload.
function Locator:Reset()
	stop()
	pending, motion = nil, nil
	if DR.Motion then DR.Motion.ClearTrace() end
	fix, heading, ref, view, blocked, silent, waitUntil, last = nil, nil, nil, {}, nil, 0, 0, nil
	stale, moving, stillSince, movingSince, trustCall = false, false, 0, 0, true
	readings, cur, lastValue, lastBurst, lastSwitch, tried, standMoved = {}, 0, nil, 0, 0, {}, false
	anchorsFor, refused, bench = {}, {}, {}
	tries, restUntil, calibrations, gaveUp, seen, fovLearned = 0, 0, 0, {}, nil, { ks = {} }
	calibrating, leftover = nil, nil
	projectionFor, lastOutside = {}, nil
	frameTime = 1 / 60
	watched = false
	showMarker(true)
end
