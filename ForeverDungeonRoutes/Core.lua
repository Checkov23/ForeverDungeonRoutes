local ADDON, DR = ...
_G.ForeverDungeonRoutes = DR

local L = DR.L

DR.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"

local DB_DEFAULTS = {
	showArrows = true,
	gameMinimap = true, -- the game's minimap pictures instead of the map art (Data/Minimaps.lua); since 1.3.7 the default
	showPlayer = true,  -- own position and group on the map, where the game reveals it (not in dungeons)
	locate = false,     -- the own position inside dungeons from flight-master navigation markers (since 1.4.0,
	                    -- Locator.lua; gear button "My position in dungeons"); since 1.4.1 off at first
	position183PromptShown = false, -- the explicit opt-in offer for the independent 1.8.3 position solver
	showStops = true,   -- stop list beside the map
	showRoom = false,   -- rooms glow on the map: the player's own (gold) and, with showGroup, the group's (blue);
	                    -- since 1.0.13 off at first, since 1.0.14 for the group too; the map follows the rooms either way
	showRoomName = false, -- the name of the player's room in the lower left of the map ("You are in: ...") always: from
	                    -- 1.3.0 always, since 1.5.3 at first only while the map shows no arrow of the player (the arrow
	                    -- shows where one is, and the map is less full); this setting shows it always
	showGroup = false,  -- the others in the group with this addon (since 1.2.4): a small number in their room and a
	                    -- legend in the corner of the map with name and room; since 1.6.4 also their shared position;
	                    -- off at first, a group display chosen in the settings stays as it is
	onEnter = "mini",   -- on entering a dungeon: "mini" (small map), "window" (the route map) or "none"
	mini = {},          -- point, relativePoint, x, y, width, height of the small map
	miniSolid = false,  -- the small map always fully visible, not only under the mouse (since 1.7.3, issue 4 on GitHub)
	centerMap = false,  -- the map opens closer, on the player's room or the next boss, and moves along (since 1.7.3, two
	                    -- wishes on CurseForge; Window.lua, centerOnRun)
	centerMe = true,    -- the own arrow stays in the middle of the map with every step (since 1.8.2, a wish on CurseForge;
	                    -- Window.lua, keeping; gear button and right click on the crosshair). On from the start, but there
	                    -- is an arrow only with locate: without it this does nothing (DR:CentersMe), nor where that finds
	                    -- no place (Window.lua, knowsArrow)
	centerZoom = 2,     -- how close the map is then: 1 the whole map, up to 4, as last set by the wheel
	centerMeTold = false, -- whether the chat has said once that the map does this, and how to switch it off
	autoCheck = true,   -- tick bosses off when the game reports the kill
	bossClick = "guide", -- since 1.8.0 what a click on a boss with a guide does: "guide" (opens it, the right button
	                    -- ticks the boss off) or "done" (the other way round, as before 1.8.0)
	replaySpeed = 1,    -- since 1.8.0 how fast a replay on the page of a boss runs: 1, 2 or 4 times
	boards = {},        -- since 1.8.0 what the player drew on the plans of the boss guides: [guide's key] = { items, marks }
	                    -- as Board.lua writes them
	talks = true,       -- since 1.8.0 a small window tells when the leader explains a boss to the group (BoardTools.lua)
	-- markBar (since 1.8.0): point, relativePoint, x, y of the bar with the raid marks once it was moved (MarkBar.lua)
	bossPictures = true, -- since 1.5.0 the picture of the boss in its ring on the map, where the game's journal has it
	showQuests = true,  -- since 1.6.0 where the dungeon holds what the quests in the log need (Quests.lua; the "!" on the
	                    -- map and the gear button)
	minimapButton = true, -- round button at the minimap
	minimapAngle = 225, -- where the button sits around the minimap, degrees
	showTracker = false, -- small display of the run inside dungeons
	tracker = {},       -- point, relativePoint, x, y of the small display
	showWeekly = true,  -- the weekly quest of Booty Bay on the screen (since 1.3.14, Weekly.lua; only at level 60)
	weeklyPos = {},     -- point, relativePoint, x, y of it
	weekly = {},        -- this week's quest, as one of the characters saw it: week = its start, quest = questID
	best = {},          -- [dungeonKey] = fastest run in seconds
	list = {},          -- route list: [hash] = { key, name, author, stops, seen, holders = { player, ... }, text }
	published = {},     -- own routes in the route list: [dungeonKey] = { [routeId] = true }
	listChannel = false, -- route list also over the chat channel FDRoutes (since 1.3.6 only when the player turns it on)
	liked = {},         -- routes of the list this player recommended: [hash] = "sent" or "done"
	runs = {},          -- last runs: [dungeonKey] = { { time = seconds, date = epoch, route = name }, ... }
	listScale = 1,      -- text size of the stop list
	theme = "gildednew", -- window style (Theme.lua); new installs since 1.9.0 (before "gilded"), a style chosen before stays
	-- lookAsked (since 1.9.0): the choice between the window styles with a layout of their own was shown (LookChoice.lua)
	lineWidth = 3,      -- 3 to 6; since 1.3.13 the thinnest by default (until then 4, UpgradeSettings)
	lineColor = "gradient", -- colour of the route line (since 1.3.0): "gradient" (turquoise to orange), "white",
	                        -- "magenta" or "cyan" (MapView.lua, LINE_COLORS)
	fadeWalked = false, -- the route line up to the last stop ticked off drawn faint (since 1.3.12, gear button "Route
	                    -- line"; a wish on CurseForge: in dungeons that go back and forth the rest stands out)
	alpha = 1,
	mapAlpha = 1,       -- the map pictures and the ground behind them on the small map (since 1.3.9, gear button
	                    -- "Opacity"; since 1.3.10 the small map only, the window shows the map in full): route, stops
	                    -- and signs stay, the small map turns see-through (a wish on CurseForge: the route over the own
	                    -- minimap)
	lockWindow = false, -- the padlock on the map (since 1.3.2): window and small map stay where they are and keep their
	                    -- size, and Escape no longer closes the window
	window = {},        -- point, relativePoint, x, y, width, height
	active = {},        -- [dungeonKey] = routeId ("default" or a user route id)
	routes = {},        -- [dungeonKey] = { [routeId] = route }
	wings = {},         -- [instanceID] = dungeonKey last seen, for instances with several wings
	nextRouteId = 1,
	-- raidMaps (since 1.7.4): the own routes of the two raids moved onto their new maps once (DR:MoveSavedRaidRoutes)
}

DR.DB_DEFAULTS = DB_DEFAULTS -- for "Defaults" on the page under Options > AddOns (Window.lua, since 1.7.3)

local CHAR_DEFAULTS = {
	progress = {},      -- [dungeonKey] = { routeId = id, done = { [stopIndex] = true }, time = epoch,
	                    --   started = epoch (entered), finished = epoch (last boss) }
	markers = {},       -- the own marker (since 1.3.2): [dungeonKey] = { floor = uiMapID, x = 0..1, y = 0..1 }
	-- weeklyDone (since 1.3.14): the weekly quest turned in, week = its start, quest = questID
	-- weeklyHidden: the week in which the X hid the weekly quest, true where the game did not tell the week
	-- kraulStops (since 1.5.2, in 1.5.1 kraulRoogugMoved): changes of the Razorfen Kraul standard route whose old ticks
	--   were cleared once (DR.UpgradeCharacter); newPlaces (since 1.7.3): the same for three more standard routes;
	--   barrowPlaces (since 1.7.4): the ticks of The Barrow Deeps moved along with the new order once
	-- raidMaps (since 1.7.4): the own marker and the recording in the two raids moved onto their new maps once
	-- guideRole (since 1.8.0): whose tips the boss guides show ("tank", "healer", "melee", "ranged"), once chosen by hand;
	--   until then the group's role or the talents decide (Guide.lua)
}

-- Settings of 0.3.0 that are gone since the addon draws its own map, of the minimap ping
-- experiment of 0.5.4 (Forever reports no ping position inside dungeons) and, since 1.5.5, of the
-- band at the top of the map about the own marker (markerHint, 1.3.2 to 1.5.4: "done" once a marker
-- was set or the band clicked away; the key stands in the "?" of the map).
local OBSOLETE = { "showOnMap", "showPanel", "panelCollapsed", "learnedFloors", "pingPosition", "pingTurn",
	"markerHint" }
local OBSOLETE_CHAR = { "ping" }

-- 1.0.1: "open automatically in dungeons" became the choice what shows on entering a dungeon; who
-- had it on keeps the route map, everyone else gets the small map.
local positionPromptPending = false

function DR.UpgradeSettings(db)
	if not db.locate183OptIn then
		db.locate = false
		db.locate183OptIn = true
	end
	positionPromptPending = db.locateProjectionOptIn == true and db.position183PromptShown ~= true
	if db.onEnter == nil and db.autoOpen ~= nil then
		db.onEnter = db.autoOpen and "window" or "mini"
	end
	db.autoOpen = nil
	-- Since 1.3.6 the route list uses the server channel FDRoutes only when the player turns it on (gear button): joined
	-- by default, it took a chat channel number, shifted the player's own channels and came back after /leave
	-- (CurseForge 8754639, 20.11.2026). Off once for everyone, as hardly anyone knew it was on; on again stays on.
	if not db.listChannelOptIn then
		db.listChannel = false
		db.listChannelOptIn = true
	end
	-- Since 1.3.7 the map shows the game's minimap pictures first, as the minimap in the game does (they make it
	-- easier to find one's way), with the switch "Minimap | Map" on every map. On once for everyone, as until
	-- then it was off unless chosen; the drawn map chosen again stays.
	if not db.gameMinimapFirst then
		db.gameMinimap = true
		db.gameMinimapFirst = true
	end
	-- Since 1.3.13 the route line is the thinnest by default (the thin one shows the most and is used
	-- most). Once for everyone who still has the old default 4, as every player has it saved; a width chosen later stays.
	if not db.lineWidthThin then
		if db.lineWidth == 4 then db.lineWidth = 3 end
		db.lineWidthThin = true
	end
	-- Since 1.4.1 the own position in dungeons (Locator.lua) is off at first: 1.4.0 had it on for everyone and measured
	-- all the time, and players saw the arrows at the minimap flicker, the game stutter and tooltips vanish (CurseForge,
	-- 29.11.2026). Off once for everyone; on again (gear button) stays on.
	if not db.locateOptIn then
		db.locate = false
		db.locateOptIn = true
	end
	-- Since 1.6.2 off once again: the first projection version could exceed the game's script time limit. The search
	-- now works within a small frame budget, but nobody has to try it: turning it on again in the gear menu stays on.
	if not db.locateProjectionOptIn then
		db.locate = false
		db.locateProjectionOptIn = true
	end
end

-- The stops of Razorfen Kraul's standard route changed places: in 1.5.1 Roogug moved from first to after Overlord Ramtusk,
-- where WoW: Forever moved him (CurseForge, 01.12.2026), and in 1.5.2 Death Speaker Jargba came before Aggem Thorncurse,
-- the way groups go there. Progress is kept by the place of a stop, so ticks of a run there saved by an older version
-- are cleared once per character and change (kraulStops counts the changes, kraulRoogugMoved was 1.5.1's mark for the
-- first); own copies of the route keep their stops and their ticks.
local KRAUL_STOPS = 2
-- The same once for the standard routes whose stops changed places in 1.7.3 (new order in Blackmaw Hold and on the Shaper's
-- Terrace, a rare more in the Drowned City).
local NEW_PLACES = { "blackmawhold", "shapersterrace", "drownedcity" }
-- The standard route of The Barrow Deeps begins with the Well of Sorrow since 1.7.4 (it was the fifth stop). The raid stays
-- locked for the week, so the ticks of a running week move along instead of being cleared: old place -> new place.
local BARROW_PLACES = { 2, 3, 4, 5, 1 }
function DR.UpgradeCharacter(cdb)
	-- the mark of 1.5.1 first: 1.5.2 removes it on every load, so it is only there when 1.5.1 ran last (back and forth)
	local stand = (cdb.kraulRoogugMoved and 1) or cdb.kraulStops or 0
	if stand < KRAUL_STOPS then
		local kraul = cdb.progress and cdb.progress.razorfenkraul
		if kraul and kraul.routeId == "default" then
			cdb.progress.razorfenkraul = nil
		end
		cdb.kraulStops = KRAUL_STOPS
	end
	cdb.kraulRoogugMoved = nil
	if not cdb.newPlaces then
		for _, key in ipairs(NEW_PLACES) do
			local progress = cdb.progress and cdb.progress[key]
			if progress and progress.routeId == "default" then cdb.progress[key] = nil end
		end
		cdb.newPlaces = true
	end
	if not cdb.barrowPlaces then
		local progress = cdb.progress and cdb.progress.barrowdeeps
		if progress and progress.routeId == "default" then
			for _, field in ipairs({ "done", "killed" }) do
				local old = progress[field]
				if old then
					progress[field] = {}
					for i, value in pairs(old) do progress[field][BARROW_PLACES[i] or i] = value end
				end
			end
		end
		cdb.barrowPlaces = true
	end
end

-- Whether the map keeps the own arrow in its middle (setting centerMe): only with the own position, else there is none.
function DR:CentersMe()
	return self.db.centerMe and self.db.locate ~= false and self.Locator ~= nil
end

-- What the experimental position does and that the group sees it, below the line why the addon asks (first); only a click on
-- "Try it" switches it on, and where the player asked for the arrow in the middle of the map (centers) that too. Asked this
-- way once, the addon does not come up with it by itself any more.
local function offerPosition(first, centers)
	positionPromptPending = false
	DR.db.positionPromptShown = true
	DR.db.position183PromptShown = true
	DR.Dialog.Confirm(L["Forever Dungeon Routes"],
		first
			.. "\n" .. L["Find your position in the dungeon again, and see group members who also use this feature."]
			.. "\n" .. L["Your position is shared only with your group, only while someone is watching this dungeon. Nothing is stored."]
			.. "\n" .. L["You can switch it anytime: %s > %s."]:format(L["Settings"], L["My position in dungeons (experimental)"])
			.. "\n" .. L["Problems? Please report them with /fdr report."],
		function()
			DR.db.locate = true
			if centers then DR.db.centerMe = true end
			DR:Fire("SETTINGS_CHANGED", "locate")
			-- the question may have come from the map of another dungeon: to the player's, like the click with the position on.
			-- With the map closed before the answer there is nothing to move: once opened it finds the player by itself
			if centers and DR.Window:IsShown() and DR.Window:GetShownKey() ~= DR.currentKey then DR:Redetect() end
		end, L["Try it"], L["Not now"], "navigation")
end

-- The player wants the own arrow in the middle of the map (DR:SetCenterMe, since 1.8.2), but the position that puts it there is
-- off. An open dialog stays: the player asked with a click and can do so again.
function DR:AskForPosition()
	if self.db.locate ~= false or not self.Locator or self.Dialog.IsShown() then return end
	offerPosition(L["Your arrow on the map needs your position in the dungeon, and that is switched off."], true)
end

-- One explicit invitation after the update. If another dialog is open, wait rather than replace it;
-- only an actually shown invitation is remembered, and accepting it is the only thing that turns locating on.
function DR:OfferPositionNavigation()
	if not positionPromptPending or not self.db then return end
	if self.db.locate ~= false or not self.Locator or not self.Dialog then
		positionPromptPending = false
		return
	end
	if self.Dialog.IsShown() then
		C_Timer.After(3, function() DR:OfferPositionNavigation() end)
		return
	end
	offerPosition(L["Try experimental dungeon navigation?"])
end

-- Progress older than this is considered a finished run and is cleared on the next visit.
DR.PROGRESS_MAX_AGE = 3 * 60 * 60

-- Is what was last noted at this time from an earlier run? A raid with a weekly lockout (weekly in Data/Dungeons.lua)
-- keeps its dead bosses until the weekly reset, so the ticks last over several evenings there.
function DR:IsOldRun(key, noted)
	if time() - noted <= DR.PROGRESS_MAX_AGE then return false end
	local week = self:GetDungeon(key).weekly and DR.Weekly.ThisWeek()
	return not week or noted < week
end

local function applyDefaults(target, defaults)
	for k, v in pairs(defaults) do
		if target[k] == nil then
			if type(v) == "table" then
				target[k] = {}
				applyDefaults(target[k], v)
			else
				target[k] = v
			end
		end
	end
end

function DR:Print(msg, ...)
	if select("#", ...) > 0 then
		msg = msg:format(...)
	end
	DEFAULT_CHAT_FRAME:AddMessage("|cffc2a878" .. L["Forever Dungeon Routes"] .. ":|r " .. msg)
end

function DR.DeepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in pairs(value) do
		copy[k] = DR.DeepCopy(v)
	end
	return copy
end

function DR.Clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

-- In restricted instances WoW: Forever (Midnight rules) returns secret values for unit and
-- instance data. They cannot be compared, used as table keys or turned into text, so every such
-- value goes through Safe() first and is treated as unknown when it is secret.
local issecret = issecretvalue or function() return false end

function DR.Safe(value)
	if issecret(value) then return nil end
	return value
end

function DR.CurrentInstance()
	local inInstance, instanceType = IsInInstance()
	inInstance, instanceType = DR.Safe(inInstance), DR.Safe(instanceType)
	local instanceID = DR.Safe((select(8, GetInstanceInfo())))
	return inInstance, instanceType, instanceID
end

-- Simple callback list so map, window and editor stay in sync.
local listeners = {}

function DR:On(event, fn)
	listeners[event] = listeners[event] or {}
	table.insert(listeners[event], fn)
end

function DR:Fire(event, ...)
	local list = listeners[event]
	if not list then return end
	for _, fn in ipairs(list) do
		local ok, err = pcall(fn, ...)
		if not ok then
			geterrorhandler()(err)
		end
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
frame:RegisterEvent("ENCOUNTER_END")
frame:RegisterEvent("BOSS_KILL")
frame:RegisterEvent("ENCOUNTER_START")
frame:RegisterEvent("CHAT_MSG_SYSTEM")
frame:RegisterEvent("PLAYER_LEAVING_WORLD")
frame:SetScript("OnEvent", function(_, event, arg1, arg2, _, _, arg5)
	if event == "ENCOUNTER_END" or event == "BOSS_KILL" then
		-- ENCOUNTER_END: encounterID, name, difficulty, group size, success (1 = kill)
		-- BOSS_KILL: encounterID, name
		if DR.db and (event == "BOSS_KILL" or DR.Safe(arg5) == 1) then
			DR:OnBossKilled(arg1, arg2)
		end
		return
	end
	if event == "ENCOUNTER_START" then
		-- encounterID, name, difficulty, group size: a boss that already died here means a new copy
		if DR.db then DR:OnEncounterStart(arg1, arg2) end
		return
	end
	if event == "CHAT_MSG_SYSTEM" then
		-- "<instance> has been reset."
		if DR.db then DR:OnSystemMessage(arg1) end
		return
	end
	if event == "PLAYER_LEAVING_WORLD" then
		-- a loading screen, /reload or logout: until when the player was inside (DR:StartRun)
		local progress = DR.currentKey and DR.cdb.progress[DR.currentKey]
		if progress then progress.left = time() end
		return
	end
	if event == "ADDON_LOADED" then
		if arg1 ~= ADDON then return end
		ForeverDungeonRoutesDB = ForeverDungeonRoutesDB or {}
		ForeverDungeonRoutesCharDB = ForeverDungeonRoutesCharDB or {}
		DR.UpgradeSettings(ForeverDungeonRoutesDB)
		applyDefaults(ForeverDungeonRoutesDB, DB_DEFAULTS)
		applyDefaults(ForeverDungeonRoutesCharDB, CHAR_DEFAULTS)
		DR.UpgradeCharacter(ForeverDungeonRoutesCharDB)
		for _, key in ipairs(OBSOLETE) do
			ForeverDungeonRoutesDB[key] = nil
		end
		for _, key in ipairs(OBSOLETE_CHAR) do
			ForeverDungeonRoutesCharDB[key] = nil
		end
		DR.db = ForeverDungeonRoutesDB
		DR.cdb = ForeverDungeonRoutesCharDB
		DR:BuildIndex()
		DR:MoveSavedRaidRoutes()
		DR:InitEditor()
		DR:AddOptionsPage()
		frame:UnregisterEvent("ADDON_LOADED")
		C_Timer.After(1, function() DR:OfferPositionNavigation() end)
	elseif DR.db then
		DR:OnZoneChanged()
		if event == "PLAYER_ENTERING_WORLD" then
			-- once more a little later: after login or reload inside a dungeon the game may name the instance
			-- and its map only after the loading screen (since 1.2.1)
			C_Timer.After(2, function() DR:OnZoneChanged() end)
		end
	end
end)

-- Whether the player is in a dungeon or raid the addon knows (Window: the crosshair stays there).
function DR:InKnownInstance()
	local inInstance, instanceType, instanceID = DR.CurrentInstance()
	return inInstance == true and (instanceType == "party" or instanceType == "raid")
		and #self:GetDungeonsForInstance(instanceID) > 0
end

-- Finds the dungeon and its wing once more, as on entering (instance and the game's map, else the rooms and
-- kills), and the map shows where the player is: an "internal reload" for a player who loaded the addon
-- inside a dungeon and sees another one. The crosshair on the map does this.
function DR:Redetect()
	self:OnZoneChanged()
	if self.currentKey then
		self.Room:Update()
	end
	self.Window:FollowPlayer()
end

-- Called on login, reload and zone changes: find the dungeon the player is in, start a fresh run
-- when the last one is old, and open the map if wanted.
function DR:OnZoneChanged()
	local inInstance, instanceType, instanceID = DR.CurrentInstance()
	local key
	if inInstance and (instanceType == "party" or instanceType == "raid") then
		key = DR:FindCurrentDungeon(instanceID)
	end
	local previous = DR.currentKey
	DR.currentKey = key
	DR.currentInstanceID = key and DR:GetDungeon(key).instanceID or nil
	if key ~= previous then
		-- the visit begins before anyone hears of it (since 1.5.2: Room.lua counts the signs of the wing per visit, by
		-- this number, as two visits can begin in the same second)
		if key then
			DR.enteredAt = time()
			DR.visit = (DR.visit or 0) + 1
		end
		DR:Fire("DUNGEON_CHANGED", key)
		-- a room the game names right away can show another wing of the instance (Room.lua; a /reload in the other
		-- wing): go on with that one (since 1.5.2; until then the map opened on the remembered wing and stayed there)
		key = DR.currentKey
	end
	if not key then return end
	local progress = DR.cdb.progress[key]
	if progress and progress.time and DR:IsOldRun(key, progress.time) then
		DR.cdb.progress[key] = nil
		DR:Fire("PROGRESS_CHANGED", key)
	end
	if key == previous then return end
	DR:StartRun(key, DR.enteredAt)
	if DR.db.onEnter == "window" then
		DR.Window:Open(key)
	elseif DR.db.onEnter == "mini" then
		if not DR.Window:IsShown() then
			DR.Window:OpenMini(key)
		end
	elseif not DR.hinted and not DR.Window:IsShown() then
		DR.hinted = true
		DR:Print(L["Route map for %s: type /fdr or use the key binding."], DR:GetKeyName(key))
	end
end

-- A boss died: tick it off in the route, unless the setting is off or the game keeps it secret.
function DR:OnBossKilled(encounterID, encounterName)
	encounterID, encounterName = DR.Safe(encounterID), DR.Safe(encounterName)
	if type(encounterID) ~= "number" then return end
	if type(encounterName) ~= "string" then encounterName = nil end
	DR:Fire("BOSS_KILLED", encounterID, encounterName)
	if not DR.db.autoCheck then return end
	DR:MarkEncounterKilled(encounterID, encounterName)
end

function DR:ToggleWindow()
	DR.Window:Toggle()
end

function DR:ToggleSmallMap()
	DR.Window:ToggleMini()
end

local windowToo = false -- the window came with the guide

-- The key binding and /fdr guide (since 1.8.0): the guide of the next open boss opens, and everything is as before when it is
-- pressed again: a window that only came for the guide goes with it, the small map comes back.
function DR:ToggleGuide()
	local page = DR.GuidePage
	if not page then return end -- files the game only finds after a start
	if page:IsOpen() then
		if windowToo then DR.Window:GetFrame():Hide() else page:Close() end
		return
	end
	local key = (DR.Window:IsShown() and DR.Window:GetShownKey()) or DR.currentKey or DR.Window:GetShownKey()
	local route = key and DR:GetActiveRoute(key)
	local first, following
	for _, boss in ipairs(DR.Guide:OfRoute(route)) do
		first = first or boss.index
		if not following and not DR:IsStopDone(key, route, boss.index) then following = boss.index end
	end
	if first then
		local open = DR.Window:IsShown() and not DR.Window:IsMini()
		page:Open(key, route, following or first)
		windowToo = not open and page:IsOpen()
	else
		DR:Print(L["There is no boss guide for this dungeon yet."])
	end
end

DR:On("GUIDE_CLOSED", function() windowToo = false end)

SLASH_FOREVERDUNGEONROUTES1 = "/fdr"
SLASH_FOREVERDUNGEONROUTES2 = "/foreverdungeonroutes"
SlashCmdList.FOREVERDUNGEONROUTES = function(input)
	local cmd = strtrim(input or ""):lower()
	if cmd == "" or cmd == "toggle" then
		DR.Window:Toggle()
	elseif cmd == "send" then
		local key = DR.Window:GetShownKey() or DR.currentKey
		local route = key and DR:GetActiveRoute(key)
		if route then
			DR.Share:SendRoute(key, route)
		end
	elseif cmd == "guide" then
		DR:ToggleGuide()
	elseif cmd == "way" then
		DR:SetEntranceWaypoint(DR.Window:GetShownKey() or DR.currentKey)
	elseif cmd == "reset" then
		local key = DR.Window:GetShownKey() or DR.currentKey
		if key then
			DR:ResetProgress(key)
			DR:Print(L["Progress reset."])
		end
	elseif cmd == "menu" then
		-- the addon's own menu list of controller mode (Dialogs.lua) also with the mouse, to try it; until /reload
		DR.ownMenu = not DR.ownMenu
		DR:Print("menu list as in controller mode: %s", DR.ownMenu and "on" or "off")
	elseif cmd == "quests" then
		-- since 1.6.0: the quests of the log with goals in the shown dungeon, and what the game says about them
		if not DR.QuestGoals then -- a file of 1.6.0, which the game only finds after a start
			DR:Print("quests: the quest goals come after a restart of the game (quit and start it again), /reload is not enough")
		else
			-- the dungeon on the screen, else the one the player is in (as opening the map), else the last one shown
			-- (since the quest work of 04.12.2026; before, the last one shown even with the map closed)
			local key = (DR.Window:IsShown() and DR.Window:GetShownKey()) or DR.currentKey or DR.Window:GetShownKey()
			for _, line in ipairs(DR.QuestGoals:Describe(key)) do
				DR:Print("%s", line)
			end
		end
	elseif cmd == "report" or cmd == "bug" then
		-- a text to copy for a report on CurseForge or GitHub (since 1.3.3, Window.lua)
		DR:ShowReport()
	elseif cmd == "trace" then
		local history = DR.Motion and DR.Motion.Trace() or {}
		if #history == 0 then DR:Print("No position decisions recorded yet.") end
		for _, entry in ipairs(history) do
			DR:Print("%.2f %s: %.2f %.2f %.2f, floor %s%s", entry.at, entry.kind,
				entry.x or 0, entry.y or 0, entry.z or 0, tostring(entry.floor),
				entry.detail and (", " .. entry.detail) or "")
		end
	elseif cmd == "pos" then
		-- the locator first (since 1.4.0), so the position line stays the last one
		if DR.Locator then
			DR:Print(DR.Locator:Describe())
		end
		local _, _, instanceID = DR.CurrentInstance()
		local x, y, mapInstance = DR:GetUnitWorldPosition("player")
		local z = DR.Safe((select(3, UnitPosition("player"))))
		local key, floor, u, v = DR:LocatePlayer()
		local subzone, room = DR.Safe(GetSubZoneText()), DR.Room:Get()
		DR:Print("instance %s/%s, world %s %s %s, dungeon %s, floor %s, map %s %s, subzone \"%s\", room %s",
			tostring(instanceID), tostring(mapInstance), x and ("%.1f"):format(x) or "-",
			y and ("%.1f"):format(y) or "-", type(z) == "number" and ("%.1f"):format(z) or "-",
			tostring(key), tostring(floor), u and ("%.3f"):format(u) or "-", v and ("%.3f"):format(v) or "-",
			type(subzone) == "string" and subzone or "-", room and room.name or "-")
	else
		DR:Print(L["Commands: /fdr (show or hide the map), /fdr send (route to the group), /fdr way (waypoint to the entrance), /fdr reset (new run), /fdr pos (position check), /fdr report (report a problem or idea)"] .. ", /fdr trace")
	end
end

-- Key bindings (Bindings.xml) and the addon list beside the minimap.
BINDING_HEADER_FOREVERDUNGEONROUTES = L["Forever Dungeon Routes"]
BINDING_NAME_FOREVERDUNGEONROUTES_TOGGLE = L["Show or hide the route map"]
BINDING_NAME_FOREVERDUNGEONROUTES_MINI = L["Show or hide the small map"]
BINDING_NAME_FOREVERDUNGEONROUTES_GUIDE = L["Show or hide the guide of the next boss"]

function ForeverDungeonRoutes_OnAddonCompartmentClick()
	DR.Window:Toggle()
end
