local _, DR = ...
local L = DR.L

-- The dungeon map inside the window: the game's own map art, the route on top, stops, notes,
-- floor links, the own position where it is known, and native or addon-shared group positions.
-- The art comes in twelve tiles of 256 pixels
-- (4 across, 3 down) of which the map uses the top left 1002 by 668 pixels; route coordinates
-- are 0..1 across that part. Mouse wheel zooms, dragging pans.

local MAP_W, MAP_H = 1002, 668
local TILE = 256
local MAX_ZOOM = 4
local ZOOM_STEP = 1.25
local DRAG_START = 5        -- pixels the mouse moves before a press becomes a pan
local UPDATE_INTERVAL = 0.1 -- seconds between position updates
local HELD_ALPHA = 0.45     -- the own place kept through a fight or, since 1.4.1, while moving (Locator.lua): faint
-- Since 1.5.3 the own arrow glides (View:GlidePlayer): every frame it closes part of the way to the place and the turn
-- found last, instead of jumping ten times a second; a place farther away than GLIDE_JUMP is drawn at once.
local GLIDE = 0.1           -- seconds: in this time the drawn arrow closes about two thirds of the way to a new place
local GLIDE_TURN = 0.08     -- seconds: the same for its turn
local GLIDE_JUMP = 0.20     -- map widths: a new place farther than this is a jump (another floor, a long gap), no walk
-- Since 1.8.2 (a wish on CurseForge) the map can keep the own arrow in its middle, like the game's minimap (setting
-- centerMe, View:KeepPlayer): the arrow stands still and the map glides along under it.
local KEEP = 0.4            -- seconds: so far the arrow is behind its place meanwhile (follow), calmer, as the whole map moves
local PING_EDGE = 22        -- pixels: the ring of a stop shown to the group stays so far inside the picture (PlacePing)
local KEEP_PAN = 0.25       -- seconds: the same for the way of the map to an arrow that is not in its middle yet
local KEEP_STAND = 2.5      -- yards: so far the place found for a standing player may waver before the map moves again
local KEEP_COLOR = { 0.45, 0.80, 1.00 } -- the crosshair while the map does this (else gold), like the glow of the arrow
local MOUSE_RESTS = 0.1     -- seconds without a move of the mouse: signs passing under it show no tooltip then
local PLAYER_ARROW = "Interface\\Minimap\\MinimapArrow" -- since 1.5.0 the arrow of the game's minimap for the player
local PLAYER_ARROW_SIZE = 38                          -- its size (the marker of the player is 28)
local PLAYER_GLOW = { 0.55, 0.85, 1.00, 0.65 }        -- and the soft glow under it
local OTHER_LEVELS = { grey = 0.55, alpha = 0.5 }      -- since 1.5.0 the minimap pictures of the other levels, under
local BOSS_PICTURE = 30     -- since 1.5.0 the size of a stop with the picture of its boss (else 24)
local ROOM_ALPHA = 0.45     -- the room the player is in: lowest opacity of its pulsing glow
local ROOM_PULSE = 0.3      -- ... and how much brighter it gets
local ROOM_COLOR = { 1.00, 0.80, 0.30 }
local ROOM_GLOW = 1.35      -- the soft glow over a part of a room is this much larger, its edge fades out
-- A room whose glow covers more of the map than this (Chapel Gardens in the Cathedral, Ironclad Cove, Shadowforge
-- City, the Spiral of Thorns ...) glows faint and still: pulsing it would pulse the whole map.
local BIG_ROOM, BIG_ROOM_ALPHA = 0.3, 0.2
local HELP_MIN_W = 240      -- the "?" of the key to the signs only on a map at least this wide (since 1.3.0)
local SWITCH_H, SWITCH_PAD = 20, 9 -- the switch between minimap pictures and drawn map (since 1.3.7): height, room
                                   -- beside each word
local SWITCH_ON = { 1, 0.86, 0.5 }    -- the word of what the map shows (as the room's name)
local SWITCH_OFF = { 0.62, 0.62, 0.62 }
local ADDON_PATH = "Interface\\AddOns\\ForeverDungeonRoutes\\"
-- The classic maps' tiles, shipped with the addon since 1.3.3 (tiles\<file ID>.blp, Blizzard's files unchanged): the
-- Russian, Spanish (Mexico) and Italian clients of WoW: Forever lack the game's own and drew the maps green (found by
-- OpenMap, 07.11.2026, build 1.60.1.70862). On those clients a tile of the addon the game does not know yet (an update
-- with /reload only) asks for a restart; elsewhere the game's own tile stands in until then.
local TILE_PATH = ADDON_PATH .. "tiles\\"
local WITHOUT_GAME_TILES = { ruRU = true, esMX = true, itIT = true }
local MEDIA = ADDON_PATH .. "media\\"

DR.MAP_W, DR.MAP_H = MAP_W, MAP_H
DR.ROOM_GLOW = ROOM_GLOW

-- Color of the main path runs from the first to the last stop.
local GRADIENT = {
	{ 0.00, 0.37, 0.84, 0.82 },
	{ 0.55, 1.00, 0.84, 0.36 },
	{ 1.00, 1.00, 0.50, 0.25 },
}
local SIDE_COLOR = { 0.89, 0.87, 0.82 }
local CASING_COLOR = { 0.05, 0.04, 0.03, 0.78 }
local ARROW_COLOR = { 0.06, 0.05, 0.03, 1 }    -- since 1.3.8 the dark edge of the arrows
local ARROW_FILL = { 1.00, 0.97, 0.88, 1 }     -- and their light inside (since 1.3.8)
local START_SIZE = 26                          -- the sign at the start of the route (since 1.3.8)
-- Since 1.3.12 (option "Fade the route up to the last stop ticked off", a wish on CurseForge): the line up to there
-- faint and under the rest, the sign at the start as faint as a ticked-off stop. A stop counts where the main line of
-- its floor passes it at most WALK_REACH pixels of the drawn map away, at the first pass that comes within WALK_SLACK
-- of the closest one. Sublevels of the lines: faint casing -8, faint line -7, casing -6, faint arrows -4 and -3,
-- the edge of the drawn map while editing -2, line 0, arrows 3 and 4.
local WALKED_ALPHA = 0.3
local WALKED_SIGN = 0.55
local WALK_REACH = 30
local WALK_SLACK = 12
local EDIT_DOT_COLOR = { 1.00, 1.00, 1.00, 0.95 }
local EDGE_COLOR = { 0.85, 0.85, 0.85, 0.6 } -- the edge of the drawn map while editing on the map turned north up

local MEMBER_COLOR = { 0.45, 0.78, 1.00 } -- rooms of the others in the group
local MEMBER_ALPHA = 0.45
local OWN_COLOR = { 0.40, 0.95, 0.55 }    -- the own marker (since 1.3.2), a colour no other sign on the map has
local LOCK_COLOR = { 1.00, 0.84, 0.36 }   -- the padlock, gold like the "?" and the crosshair
local QUEST_COLOR = { 1.00, 0.82, 0.00 }  -- since 1.6.0 the "!" of the quest goals: the game's quest yellow (their dots: PaintQuestMark)
local QUEST_DOT, QUEST_DOT_SMALL = 11, 8  -- a place of a goal on the map, on a map narrower than QUEST_WIDE the smaller
local QUEST_WIDE = 500

local KIND_STYLE = {
	boss = { ring = { 0.95, 0.76, 0.31 }, text = { 1.00, 0.91, 0.66 } },
	rare = { ring = { 0.89, 0.87, 0.82 }, text = { 0.89, 0.87, 0.82 } },
	optional = { ring = { 0.62, 0.78, 0.95 }, text = { 0.80, 0.89, 1.00 } },
}

local function gradient(t)
	for i = 1, #GRADIENT - 1 do
		local a, b = GRADIENT[i], GRADIENT[i + 1]
		if t <= b[1] then
			local u = (b[1] > a[1]) and (t - a[1]) / (b[1] - a[1]) or 0
			return a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u, a[4] + (b[4] - a[4]) * u
		end
	end
	local last = GRADIENT[#GRADIENT]
	return last[2], last[3], last[4]
end
DR.GradientColor = gradient

-- One colour for the whole route instead of the gradient (setting lineColor, since 1.3.0; a wish on CurseForge: the
-- route should stand out more). Main path and side paths take it, the side paths stay dashed. Colours that neither
-- the map art (brown and beige parchment, grey and green minimap pictures, orange lava, blue water) nor the addon's
-- own signs use (gold bosses and rooms, blue floor boxes and group, whitish grey rares), bright on the dark minimap
-- pictures and set off on the light parchment by the dark edge every line has.
local LINE_COLORS = {
	white = { 1.00, 1.00, 1.00 },
	magenta = { 1.00, 0.30, 0.85 },
	cyan = { 0.30, 0.90, 1.00 },
}

-- The fixed colour the player chose for the route line, or nil for the gradient (also for a value it does not know).
function DR.LineColor()
	local key = DR.db and DR.db.lineColor
	return key and LINE_COLORS[key] or nil
end

function DR.LineColorKey()
	return DR.LineColor() and DR.db.lineColor or "gradient"
end

-- How strongly the map pictures and the ground behind them show (setting mapAlpha, since 1.3.9, a wish on CurseForge:
-- the route over the own minimap), 0 to 1; a value it does not know counts as fully shown, not as clear.
function DR.MapAlpha()
	local a = DR.db and tonumber(DR.db.mapAlpha)
	if not a or a ~= a then return 1 end
	return math.max(0, math.min(1, a))
end

local View = {}
DR.MapView = View

-- Pins ------------------------------------------------------------------------------------

local function editing(pin)
	return DR.Editor:IsEditing(View.key, View.route) and pin.route == View.route
end

local function pinMouseDown(pin, button)
	pin.dragged = nil
	if button == "LeftButton" and editing(pin) and not IsShiftKeyDown() then
		DR.Editor:StartDrag(pin)
	end
end

local function pinMouseUp(pin)
	if pin.dragging then
		DR.Editor:StopDrag(pin)
	end
end

-- The tooltip of a sign (show), but not of one that only passes under a resting mouse, while the map glides along with the
-- player (KeepPlayer, since 1.8.2): the own position rests while a tooltip is shown (Locator.lua), so the map would stop at
-- the first boss it brings to the mouse. Such a sign waits until the mouse moves (WatchMouse).
local function onEnter(pin, show)
	pin:SetScript("OnEnter", function(sign)
		local x, y = GetCursorPosition()
		if View.keep and x == View.mouseX and y == View.mouseY and GetTime() - View.mouseAt > MOUSE_RESTS then
			View.passing = sign
		else
			show(sign)
		end
	end)
end

local function stopOnEnter(pin)
	local stop = pin.stop
	GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
	local kindText = stop.kind == "rare" and L["Rare"] or stop.kind == "optional" and L["Optional"] or L["Boss"]
	local name = DR.LocText(stop, "name") or ""
	GameTooltip:SetText(name ~= "" and name or kindText, 1, 0.82, 0)
	if name ~= "" then
		GameTooltip:AddLine(kindText, 0.7, 0.7, 0.7)
	end
	local note = DR.LocText(stop, "note")
	if note and note ~= "" then
		GameTooltip:AddLine(note, 1, 1, 1, true)
	end
	-- since 1.6.0 the quests of the log this boss is a goal of (Quests.lua), also while editing
	if pin.questGoals then
		DR.QuestGoals:AddLines(GameTooltip, pin.questGoals)
	end
	if editing(pin) then
		GameTooltip:AddLine(L["Drag: move\nClick: options\nRight-click: delete"], 0.4, 0.8, 1, true)
	else
		GameTooltip:AddLine(not pin.guide and L["Click: mark as done\nAlt-click: show to the group"]
			or DR.db.bossClick == "done" and L["Click: mark as done\nRight-click: open the boss guide\nAlt-click: show to the group"]
			or L["Click: open the boss guide\nRight-click: mark as done\nAlt-click: show to the group"], 0.4, 0.8, 1, true)
		if stop.encounters and DR.db.autoCheck then
			GameTooltip:AddLine(L["Ticks itself off when the boss dies."], 0.6, 0.6, 0.6, true)
		end
	end
	GameTooltip:Show()
	pin.Play:SetShown(pin.guide and pin.picture and DR.db.bossClick ~= "done" and not editing(pin))
	pin.PlayShade:SetShown(pin.Play:IsShown())
	DR:Fire("STOP_HOVER", pin.index)
end

local function stopOnLeave(pin)
	pin.Play:Hide()
	pin.PlayShade:Hide()
	GameTooltip:Hide()
	DR:Fire("STOP_HOVER", nil)
end

local function stopOnClick(pin, button)
	if pin.dragged then
		pin.dragged = nil
		return
	end
	if editing(pin) then
		DR.Editor:OnStopClicked(pin, button)
	elseif button == "LeftButton" and IsAltKeyDown() then
		DR.Group:ShowStop(View.key, pin.route, pin.index)
	elseif pin.guide and DR.GuidePage then
		-- since 1.8.0 a click plays the boss's guide (GuidePage.lua) and the right button ticks off, or, by the setting
		-- bossClick, the other way round
		if (button == "LeftButton") ~= (DR.db.bossClick == "done") then
			DR.GuidePage:Open(View.key, pin.route, pin.index)
		else
			DR:ToggleStopDone(View.key, pin.route, pin.index)
		end
	elseif button == "LeftButton" then
		DR:ToggleStopDone(View.key, pin.route, pin.index)
	end
end

-- Boss pictures (since 1.5.0; the idea from the dungeon map of OneForAll by Smoergi, written anew): the boss of a stop as
-- a round picture inside its ring, the number of the route in a small sign at its upper left. The picture is the game's
-- own: its dungeon journal names the creatures of each boss fight with their models (C_EncounterJournal
-- .GetInstanceForGameMap, EJ_GetEncounterInfoByIndex, EJ_GetCreatureInfo), and the game draws the round picture of a
-- model (SetPortraitTextureFromCreatureDisplayID). The journal's fights of a dungeon are read once per game session,
-- without selecting anything in it; until the journal names the dungeon it is only asked for that, at each drawing of
-- the stops. Since 1.5.4: WoW Forever has no dungeon journal, so for a fight the journal does not know the addon brings
-- the model along (Data/BossPictures.lua). Where neither knows the fight (a rare without a fight, a model the Forever
-- client lacks) the stop keeps its number in the ring.
local journal = {} -- [instanceID] = { [dungeonEncounterID] = { { name, display }, ... } }

local function journalOf(instanceID)
	local known = journal[instanceID]
	if known then return known end
	local forMap = C_EncounterJournal and C_EncounterJournal.GetInstanceForGameMap
	if type(forMap) ~= "function" or type(EJ_GetEncounterInfoByIndex) ~= "function"
		or type(EJ_GetCreatureInfo) ~= "function" then return nil end
	local ok, journalInstance = pcall(forMap, instanceID)
	if not ok or type(journalInstance) ~= "number" or journalInstance <= 0 then return nil end
	known = {}
	for i = 1, 60 do
		local okE, name, _, encounter, _, _, _, dungeonEncounter = pcall(EJ_GetEncounterInfoByIndex, i, journalInstance)
		if not okE or not name then break end
		if type(encounter) == "number" and type(dungeonEncounter) == "number" then
			local creatures = {}
			for k = 1, 8 do
				local okC, id, creature, _, display = pcall(EJ_GetCreatureInfo, k, encounter)
				if not okC or not id then break end
				if type(display) == "number" and display > 0 then
					creatures[#creatures + 1] = { name = creature, display = display }
				end
			end
			if #creatures > 0 then known[dungeonEncounter] = creatures end
		end
	end
	journal[instanceID] = known
	return known
end
DR.ForgetJournal = function() journal = {} end -- for the checks in tools/szenario.lua

-- The model of the boss of a stop: of the creatures the journal names for its fight the one of the boss's name, else
-- the first; without a journal entry the model the addon brings along; nil without one or with the setting off.
local function bossDisplay(instanceID, stop)
	if DR.db.bossPictures == false or type(stop.encounters) ~= "table" then return nil end
	local known = instanceID and journalOf(instanceID)
	for _, id in ipairs(stop.encounters) do
		local creatures = known and known[id]
		if creatures then
			local name = DR.LocText(stop, "name")
			for _, c in ipairs(creatures) do
				if c.name == name or c.name == stop.name then return c.display end
			end
			return creatures[1].display
		end
	end
	for _, id in ipairs(stop.encounters) do
		local display = DR.BossPictures and DR.BossPictures[id]
		if display then return display end
	end
	return nil
end
DR.BossDisplay = bossDisplay -- for the checks in tools/szenario.lua

-- The game draws a creature's face from its model. It may have to load that first and says when it has (PORTRAITS_UPDATED):
-- then every face is set once more. False where the client has no such model. (Here since 1.9.0, before in GuideStage.lua.)
do
	local faces, soon = {}, false -- [texture] = display
	function DR.SetFace(texture, display)
		local ok = display and display > 0 and type(SetPortraitTextureFromCreatureDisplayID) == "function"
			and pcall(SetPortraitTextureFromCreatureDisplayID, texture, display) or false
		faces[texture] = ok and display or nil
		return ok
	end
	local loaded = CreateFrame("Frame")
	loaded:RegisterEvent("PORTRAITS_UPDATED")
	loaded:SetScript("OnEvent", function() -- they come one after the other: one round for all of a moment
		if soon then return end
		soon = true
		C_Timer.After(0.1, function()
			soon = false
			for texture, display in pairs(faces) do pcall(SetPortraitTextureFromCreatureDisplayID, texture, display) end
		end)
	end)
end

-- Set at every drawing of the stops, not only when the boss changes.
local function showBossPicture(pin, display)
	local shown = DR.SetFace(pin.Portrait, display)
	pin.display = shown and display or nil
	return shown
end

-- The mark of quest goals, a dot on the map or the small one at a stop, in the color of its quest (since 1.8.1,
-- QuestGoals:Colors in Quests.lua); without goals it hides. Where several quests need the same place or boss, the second
-- takes the right half of the mark, with a third the two share it. These quarters come only where they are needed and hang
-- on the mark, so they have its size. sub: the sublevel to draw them on, above the mark's own.
function DR.PaintQuestMark(mark, goals, sub)
	local frame = mark:GetParent()
	local first, second, third
	if goals then
		first, second, third = DR.QuestGoals:Colors(goals)
		mark:SetVertexColor(first[1], first[2], first[3], 1)
	end
	mark:SetShown(goals ~= nil)
	if second and not frame.questUpper then
		for name, quarter in pairs({ questUpper = { 0, 0.5, "TOP", "RIGHT" }, questLower = { 0.5, 1, "CENTER", "BOTTOMRIGHT" } }) do
			local part = frame:CreateTexture(nil, "OVERLAY", nil, sub)
			part:SetTexture(MEDIA .. "circle")
			part:SetTexCoord(0.5, 1, quarter[1], quarter[2])
			part:SetPoint("TOPLEFT", mark, quarter[3])
			part:SetPoint("BOTTOMRIGHT", mark, quarter[4])
			frame[name] = part
		end
	end
	if frame.questUpper then
		frame.questUpper:SetShown(second ~= nil)
		frame.questLower:SetShown(second ~= nil)
	end
	if second then
		third = third or second
		frame.questUpper:SetVertexColor(second[1], second[2], second[3], 1)
		frame.questLower:SetVertexColor(third[1], third[2], third[3], 1)
	end
end

-- A stop with the picture of its boss is larger, its number in the small sign at the upper left; without, as before.
local function layoutStopPin(pin, picture)
	if pin.picture == picture then return end
	pin.picture = picture
	local size = picture and BOSS_PICTURE or 24
	pin:SetSize(size, size)
	pin.Portrait:SetShown(picture)
	pin.Badge:SetShown(picture)
	pin.BadgeRing:SetShown(picture)
	pin.Label:ClearAllPoints()
	if picture then
		DR.Letters(pin.Label, "GameFontNormalSmall")
		pin.Label:SetPoint("CENTER", pin, "TOPLEFT", 4, -4)
	else
		DR.Letters(pin.Label, "GameFontNormal")
		pin.Label:SetPoint("CENTER", 0, 0)
	end
	local off = picture and 10 or 8
	pin.Check:ClearAllPoints()
	pin.Check:SetPoint("CENTER", off, -off)
	pin.Quest:ClearAllPoints()
	pin.Quest:SetPoint("CENTER", off, off)
end

local function createStopPin(view)
	local pin = CreateFrame("Button", nil, view.canvas)
	pin:SetSize(24, 24)
	pin:SetFrameLevel(view.canvas:GetFrameLevel() + 12)
	pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	pin.Glow = pin:CreateTexture(nil, "BACKGROUND")
	pin.Glow:SetTexture(MEDIA .. "glow")
	pin.Glow:SetBlendMode("ADD")
	pin.Glow:SetSize(46, 46)
	pin.Glow:SetPoint("CENTER")
	pin.Fill = pin:CreateTexture(nil, "ARTWORK")
	pin.Fill:SetTexture(MEDIA .. "circle")
	pin.Fill:SetAllPoints()
	pin.Portrait = pin:CreateTexture(nil, "ARTWORK", nil, 1) -- since 1.5.0 the picture of the boss (above)
	pin.Portrait:SetPoint("TOPLEFT", 2, -2)
	pin.Portrait:SetPoint("BOTTOMRIGHT", -2, 2)
	pin.Portrait:Hide()
	-- since 1.8.0 a play sign on the picture under the mouse, where a click plays the boss's guide
	pin.PlayShade = pin:CreateTexture(nil, "ARTWORK", nil, 2)
	pin.PlayShade:SetTexture(MEDIA .. "circle")
	pin.PlayShade:SetAllPoints(pin.Portrait)
	pin.PlayShade:SetVertexColor(0.03, 0.02, 0.01, 0.6)
	pin.PlayShade:Hide()
	pin.Play = pin:CreateTexture(nil, "ARTWORK", nil, 3)
	pin.Play:SetTexture(MEDIA .. "play")
	pin.Play:SetSize(15, 15)
	pin.Play:SetPoint("CENTER", 0.5, 0)
	pin.Play:SetVertexColor(1, 0.9, 0.62)
	pin.Play:Hide()
	pin.Ring = pin:CreateTexture(nil, "OVERLAY", nil, 1)
	pin.Ring:SetTexture(MEDIA .. "ring")
	pin.Ring:SetAllPoints()
	pin.Badge = pin:CreateTexture(nil, "OVERLAY", nil, 2) -- the sign with the number beside a picture
	pin.Badge:SetTexture(MEDIA .. "circle")
	pin.Badge:SetSize(15, 15)
	pin.Badge:SetPoint("CENTER", pin, "TOPLEFT", 4, -4)
	pin.Badge:SetVertexColor(0.06, 0.05, 0.04, 0.95)
	pin.Badge:Hide()
	pin.BadgeRing = pin:CreateTexture(nil, "OVERLAY", nil, 3)
	pin.BadgeRing:SetTexture(MEDIA .. "ring")
	pin.BadgeRing:SetSize(15, 15)
	pin.BadgeRing:SetPoint("CENTER", pin.Badge)
	pin.BadgeRing:Hide()
	pin.Label = DR.NewText(pin, "GameFontNormal")
	pin.Label:SetDrawLayer("OVERLAY", 4)
	pin.Label:SetPoint("CENTER", 0, 0)
	pin.Check = pin:CreateTexture(nil, "OVERLAY", nil, 5)
	pin.Check:SetTexture(MEDIA .. "check")
	pin.Check:SetSize(18, 18)
	pin.Check:SetPoint("CENTER", 8, -8)
	-- since 1.6.0 a quest of the player's log needs this boss (Quests.lua): a dot at the upper right, as the places of the
	-- other goals on the map (its color, and on sublevel 7 those of more quests: PaintQuestMark)
	pin.QuestEdge = pin:CreateTexture(nil, "OVERLAY", nil, 5)
	pin.QuestEdge:SetTexture(MEDIA .. "circle")
	pin.QuestEdge:SetSize(12, 12)
	pin.QuestEdge:SetVertexColor(0.05, 0.04, 0.02, 0.95)
	pin.Quest = pin:CreateTexture(nil, "OVERLAY", nil, 6)
	pin.Quest:SetTexture(MEDIA .. "circle")
	pin.Quest:SetSize(8, 8)
	pin.Quest:SetPoint("CENTER", 8, 8)
	pin.QuestEdge:SetPoint("CENTER", pin.Quest)
	pin.Quest:Hide()
	pin.QuestEdge:Hide()
	pin.picture = false
	onEnter(pin, stopOnEnter)
	pin:SetScript("OnLeave", stopOnLeave)
	pin:SetScript("OnMouseDown", pinMouseDown)
	pin:SetScript("OnMouseUp", pinMouseUp)
	pin:SetScript("OnClick", stopOnClick)
	return pin
end

local function noteOnEnter(pin)
	GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
	GameTooltip:SetText(L["Note"], 1, 0.82, 0)
	GameTooltip:AddLine(DR.LocText(pin.note, "text") or "", 1, 1, 1, true)
	if editing(pin) then
		GameTooltip:AddLine(L["Drag: move\nClick: edit text\nRight-click: delete"], 0.4, 0.8, 1, true)
	end
	GameTooltip:Show()
end

local function noteOnClick(pin, button)
	if pin.dragged then
		pin.dragged = nil
		return
	end
	if editing(pin) then
		DR.Editor:OnNoteClicked(pin, button)
	end
end

local function createNotePin(view)
	local pin = CreateFrame("Button", nil, view.canvas)
	pin:SetSize(20, 20)
	pin:SetFrameLevel(view.canvas:GetFrameLevel() + 10)
	pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	pin.Fill = pin:CreateTexture(nil, "ARTWORK")
	pin.Fill:SetTexture(MEDIA .. "diamond")
	pin.Fill:SetAllPoints()
	pin.Fill:SetVertexColor(0.55, 0.16, 0.14, 0.95)
	pin.Edge = pin:CreateTexture(nil, "OVERLAY")
	pin.Edge:SetTexture(MEDIA .. "diamondring")
	pin.Edge:SetAllPoints()
	pin.Edge:SetVertexColor(1, 0.78, 0.7, 1)
	pin.Label = DR.NewText(pin, "GameFontHighlightSmall")
	pin.Label:SetPoint("CENTER", 0, 0)
	pin.Label:SetText("!")
	onEnter(pin, noteOnEnter)
	pin:SetScript("OnLeave", GameTooltip_Hide)
	pin:SetScript("OnMouseDown", pinMouseDown)
	pin:SetScript("OnMouseUp", pinMouseUp)
	pin:SetScript("OnClick", noteOnClick)
	return pin
end

-- A place of a quest goal (since 1.6.0, Quests.lua): a dot with a dark edge; the mouse on it names the quest and
-- the goal with its progress. A press goes on to the map below (as on the start of the route), so the map can still be
-- dragged over the dots and Shift-click still sets the own marker there.
local function questOnEnter(pin)
	GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
	-- since the quest work of 04.12.2026: the boss a dot stands for (the stop of the default route, which the route shown
	-- lacks) as at the stop, and where the places come from, as at the "!" (narrow maps do not show the "!")
	local boss = pin.boss and DR.LocText(pin.boss, "name")
	if boss and boss ~= "" then
		GameTooltip:AddLine(boss, 1, 0.82, 0)
	end
	DR.QuestGoals:AddLines(GameTooltip, pin.goals)
	GameTooltip:AddLine(L["Places from CMaNGOS (classic) and Forever quest databases; some may differ or be missing."], 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end

local function createQuestPin(view)
	local pin = CreateFrame("Frame", nil, view.canvas)
	pin:SetSize(QUEST_DOT, QUEST_DOT)
	pin:SetFrameLevel(view.canvas:GetFrameLevel() + 1) -- under the route line (self.layer), which stays readable
	pin:SetMouseMotionEnabled(true)
	pin.Edge = pin:CreateTexture(nil, "ARTWORK")
	pin.Edge:SetTexture(MEDIA .. "circle")
	pin.Edge:SetAllPoints()
	pin.Edge:SetVertexColor(0.05, 0.04, 0.02, 0.9)
	pin.Fill = pin:CreateTexture(nil, "OVERLAY")
	pin.Fill:SetTexture(MEDIA .. "circle")
	onEnter(pin, questOnEnter)
	pin:SetScript("OnLeave", GameTooltip_Hide)
	return pin
end

local function linkOnEnter(pin)
	GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
	GameTooltip:SetText(pin.link.forward and L["Route continues on"] or L["Route comes from"], 1, 0.82, 0)
	GameTooltip:AddLine(DR:GetFloorName(pin.link.to), 1, 1, 1)
	GameTooltip:AddLine(L["Click: show this map level"], 0.4, 0.8, 1)
	GameTooltip:Show()
end

local function linkOnClick(pin, button)
	if button == "LeftButton" then
		DR.Window:SelectFloor(pin.link.to, true)
	end
end

local function createLinkPin(view)
	local pin = CreateFrame("Button", nil, view.canvas)
	pin:SetSize(20, 20)
	pin:SetFrameLevel(view.canvas:GetFrameLevel() + 10)
	pin:RegisterForClicks("LeftButtonUp")
	pin.Fill = pin:CreateTexture(nil, "ARTWORK")
	pin.Fill:SetTexture(MEDIA .. "square")
	pin.Fill:SetAllPoints()
	pin.Fill:SetVertexColor(0.12, 0.24, 0.36, 0.95)
	pin.Edge = pin:CreateTexture(nil, "OVERLAY")
	pin.Edge:SetTexture(MEDIA .. "squarering")
	pin.Edge:SetAllPoints()
	pin.Edge:SetVertexColor(0.67, 0.82, 1, 1)
	pin.Label = DR.NewText(pin, "GameFontHighlightSmall")
	pin.Label:SetPoint("CENTER", 0, 0)
	onEnter(pin, linkOnEnter)
	pin:SetScript("OnLeave", GameTooltip_Hide)
	pin:SetScript("OnClick", linkOnClick)
	return pin
end

-- The start of the route (since 1.3.8, to show it better): a round sign in
-- the colour of the line where it begins, the arrow inside pointing the way; only shows a tooltip, a click goes through
-- to the map (Shift-click for the own marker, dragging the map).
local function startOnEnter(pin)
	GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
	GameTooltip:SetText(L["Start of the route"], 1, 0.82, 0)
	GameTooltip:AddLine(L["The arrows on the line show the way."], 1, 1, 1, true)
	GameTooltip:Show()
end

local function createStartPin(view)
	local pin = CreateFrame("Frame", nil, view.canvas)
	pin:SetSize(START_SIZE, START_SIZE)
	pin:SetFrameLevel(view.canvas:GetFrameLevel() + 11) -- over notes and floor boxes, under the bosses
	pin:SetMouseMotionEnabled(true)
	pin.Glow = pin:CreateTexture(nil, "BACKGROUND")
	pin.Glow:SetTexture(MEDIA .. "glow")
	pin.Glow:SetBlendMode("ADD")
	pin.Glow:SetSize(START_SIZE * 2, START_SIZE * 2)
	pin.Glow:SetPoint("CENTER")
	pin.Fill = pin:CreateTexture(nil, "ARTWORK")
	pin.Fill:SetTexture(MEDIA .. "circle")
	pin.Fill:SetAllPoints()
	pin.Ring = pin:CreateTexture(nil, "OVERLAY", nil, 1)
	pin.Ring:SetTexture(MEDIA .. "ring")
	pin.Ring:SetAllPoints()
	pin.Ring:SetVertexColor(ARROW_COLOR[1], ARROW_COLOR[2], ARROW_COLOR[3], 1)
	-- the arrow inside: a chevron like the arrows on the line, two strokes View:PlaceStart turns the way the route
	-- leaves the start (no picture file, so it is also there after an update without a restart)
	pin.Arms = {}
	for i = 1, 2 do
		local arm = pin:CreateLine(nil, "OVERLAY", nil, 2)
		arm:SetThickness(3)
		arm:SetColorTexture(ARROW_COLOR[1], ARROW_COLOR[2], ARROW_COLOR[3], 1)
		pin.Arms[i] = arm
	end
	onEnter(pin, startOnEnter)
	pin:SetScript("OnLeave", GameTooltip_Hide)
	pin:Hide()
	return pin
end

-- The key to the signs on the map (the "?" beside the crosshair, since 1.3.0); the line as it is drawn: the gradient,
-- or the one colour the player chose (setting lineColor).
local function legendOnEnter(button)
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	GameTooltip:SetText(L["Signs on the map"], 1, 1, 1)
	for _, text in ipairs({
		L["Circle with an arrow: start of the route"],
		L["1 2 3: bosses in route order"],
		L["R: rare   +: optional   !: note"],
		L["Blue box: another map level (same letters belong together, click to switch)"],
		DR.LineColor() and L["Solid line: the route, dashed: side path"]
			or L["Line from turquoise (start) to orange (end), dashed: side path"],
	}) do
		GameTooltip:AddLine(text, 0.9, 0.9, 0.9, true)
	end
	if View.questOpen and DR.db.showQuests ~= false then -- since 1.6.0 (Quests.lua)
		GameTooltip:AddLine(L["Colored dot: what a quest in your log needs, each quest in its own color; on a stop: that boss"], 0.9, 0.9, 0.9, true)
	end
	GameTooltip:AddLine(L["Hover over a stop for its tips"], 0.4, 0.8, 1, true)
	-- since 1.8.2, as the map can be close up from the start (setting centerMe)
	GameTooltip:AddLine(L["Mouse wheel on the map: zoom in and out (right-click shows the whole map)"], 0.4, 0.8, 1, true)
	-- since 1.5.5 the key to the own marker stands here only: the band at the top of the map that told it from 1.3.2
	-- until the first marker is gone (the map less full)
	GameTooltip:AddLine(L["Shift-click on the map: your own marker (drag it along, right-click removes it)"], 0.4, 0.8, 1, true)
	GameTooltip:Show()
end

-- The "!" left of the padlock (since 1.6.0): the quest goals on the map on or off. Its tooltip names the quests of the
-- log that need something here, each open goal with its progress and, where it shows only on other levels of the map,
-- which; with none of them it says so, but only where the game tells what the log holds (unknown is not none).
local function questToggleOnEnter(button)
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	if DR.db.showQuests == false then
		GameTooltip:SetText(L["Quest goals hidden"], 1, 1, 1)
		GameTooltip:AddLine(L["Click to show where in this dungeon to find what the quests in your log need."], 0.9, 0.9, 0.9, true)
	else
		GameTooltip:SetText(L["Quest goals shown"], 1, 1, 1)
		GameTooltip:AddLine(L["Dots: where in this dungeon to find what the quests in your log need, each quest in its own color. Click to hide them."],
			0.9, 0.9, 0.9, true)
	end
	local goals = DR.QuestGoals and View.key and DR.QuestGoals:Open(View.key) or {}
	if #goals > 0 then
		DR.QuestGoals:AddLines(GameTooltip, goals, View.floor, View.route)
	elseif DR.QuestGoals and DR.QuestGoals:LogAnswers(View.key) then
		GameTooltip:AddLine(L["None of your quests needs anything here right now."], 0.9, 0.9, 0.9, true)
	end
	GameTooltip:AddLine(L["Places from CMaNGOS (classic) and Forever quest databases; some may differ or be missing."], 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end

-- The crosshair: what a click shows, and since 1.8.2 what a right click does (setting centerMe). While the map shows no
-- arrow (no place found yet, another level or dungeon) a click does what it did before.
local function locateOnEnter(button)
	local on = DR:CentersMe()
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	GameTooltip:SetText(L["Show where you are"], 1, 1, 1)
	GameTooltip:AddLine(on and View.player:IsShown()
		and L["The map keeps your arrow in the middle. Drag the map away and it waits 30 seconds, longer while you stand still; a click here brings you back at once."]
		or L["The room you are in, else the next open boss. The map follows you again."], 0.7, 0.7, 0.7, true)
	if DR.Locator then
		GameTooltip:AddLine(on and L["Right-click: stop keeping your arrow in the middle of the map"]
			or L["Right-click: keep your arrow in the middle of the map"], 0.4, 0.8, 1, true)
	end
	GameTooltip:Show()
end

local function ownOnEnter(button)
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip:SetText(L["Your marker"], 1, 1, 1)
	GameTooltip:AddLine(L["Drag it along as you go; right-click removes it."], 0.9, 0.9, 0.9, true)
	GameTooltip:Show()
end

local function lockOnEnter(button)
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	if DR.db.lockWindow then
		GameTooltip:SetText(L["Window locked"], 1, 1, 1)
		GameTooltip:AddLine(L["Click to move and resize them again; Escape then closes the window again."], 0.9, 0.9, 0.9, true)
	else
		GameTooltip:SetText(L["Lock the window"], 1, 1, 1)
		GameTooltip:AddLine(L["The window and the small map stay where they are and keep their size, and Escape no longer closes the window."], 0.9, 0.9, 0.9, true)
	end
	GameTooltip:Show()
end

-- The switch between the game's minimap pictures and the drawn map (since 1.3.4 a small round button beside the
-- padlock: a button on the map rather than the box behind the gear button; since 1.3.7 two words in the upper
-- left corner, on every map and the small map too). The tooltip tells what a click does; on the word of what the map
-- shows already only for the minimap pictures, what they are.
local function switchOnEnter(button)
	local shows = View.artSource == "minimap" -- what the map shows, not only the setting (UpdateArtToggle)
	if button.key == "map" and not shows then
		GameTooltip_Hide()
		return
	end
	GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
	if button.key == "minimap" then
		GameTooltip:SetText(shows and L["Map from the game's minimap"] or L["Show the map from the game's minimap"], 1, 1, 1)
		GameTooltip:AddLine(L["It looks like the minimap in your game, which makes it easier to see where you are."],
			0.9, 0.9, 0.9, true)
	else
		GameTooltip:SetText(L["Click to show the drawn map again."], 1, 1, 1)
	end
	GameTooltip:Show()
end

-- The arrow of the player (since 1.5.0): the game's minimap arrow, the addon's own arrow where the game lacks the file.
local function setPlayerArrow(texture)
	if texture:SetTexture(PLAYER_ARROW) == false then
		texture:SetTexture(MEDIA .. "player")
	end
end
DR.SetPlayerArrow = setPlayerArrow -- for the checks in tools/szenario.lua

local function createMarker(view, size, level)
	local marker = CreateFrame("Frame", nil, view.canvas)
	marker:SetSize(size, size)
	marker:SetFrameLevel(view.canvas:GetFrameLevel() + level)
	marker:EnableMouse(false)
	marker.Dot = marker:CreateTexture(nil, "ARTWORK")
	marker.Dot:SetTexture(MEDIA .. "circle")
	marker.Dot:SetSize(size * 0.6, size * 0.6)
	marker.Dot:SetPoint("CENTER")
	marker.Ring = marker:CreateTexture(nil, "OVERLAY")
	marker.Ring:SetTexture(MEDIA .. "ring")
	marker.Ring:SetVertexColor(0.05, 0.04, 0.03, 1)
	marker.Ring:SetSize(size * 0.6, size * 0.6)
	marker.Ring:SetPoint("CENTER")
	marker:Hide()
	return marker
end

local function createRemoteMember(view)
	local pin = CreateFrame("Button", nil, view.canvas)
	pin:SetSize(24, 24)
	pin:SetFrameLevel(view.canvas:GetFrameLevel() + 19)
	pin.Dot = pin:CreateTexture(nil, "ARTWORK")
	pin.Dot:SetTexture(MEDIA .. "circle")
	pin.Dot:SetSize(13, 13)
	pin.Dot:SetPoint("CENTER")
	pin.Ring = pin:CreateTexture(nil, "OVERLAY")
	pin.Ring:SetTexture(MEDIA .. "ring")
	pin.Ring:SetVertexColor(0.05, 0.04, 0.03, 1)
	pin.Ring:SetSize(13, 13)
	pin.Ring:SetPoint("CENTER")
	pin.Arrow = pin:CreateTexture(nil, "OVERLAY", nil, 1)
	DR.SetPlayerArrow(pin.Arrow)
	pin.Arrow:SetSize(28, 28)
	pin.Arrow:SetPoint("CENTER")
	for _, texture in ipairs({ pin.Dot, pin.Ring, pin.Arrow }) do
		if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
		if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
	end
	onEnter(pin, function(self)
		local m = self.member
		if not m then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(m.name, m.r, m.g, m.b)
		GameTooltip:AddLine(m.alpha < 1 and L["Last known position"] or L["Live position"], 0.8, 0.8, 0.8, true)
		GameTooltip:AddLine(L["Position updated %ds ago"]:format(math.floor(m.age + 0.5)), 0.65, 0.65, 0.65, true)
		GameTooltip:Show()
	end)
	pin:SetScript("OnLeave", GameTooltip_Hide)
	pin:Hide()
	return pin
end

-- Floor changes along the main path get a link pin at both ends, so the next floor is one
-- click away. Explicit links stored in the route are shown as well; where one of them already
-- marks that change (a stair "v", a portal "P"), no second pin goes on top of it, and the one at
-- the end of a piece says "Route continues on" in its tooltip (both since 1.3.0).
local NEAR_LINK = 0.03

local function explicitNear(route, floor, x, y, to)
	for _, link in ipairs(route.links or {}) do
		if link.floor == floor and link.to == to and math.abs(link.x - x) <= NEAR_LINK and math.abs(link.y - y) <= NEAR_LINK then
			return link
		end
	end
end

local function collectLinks(route)
	-- copies, so the flag for the tooltip never ends up in the route itself (saved routes)
	local links, shown = {}, {}
	for _, link in ipairs(route.links or {}) do
		local copy = {}
		for k, v in pairs(link) do
			copy[k] = v
		end
		shown[link] = copy
		table.insert(links, copy)
	end
	local previous
	for _, path in ipairs(route.paths) do
		if path.kind == "main" and #path.pts >= 4 then
			-- a copy of the route for a twin floor restarts the gradient, and a wing (path.wing, wings in any order) starts
			-- anew where they fork, not where the one before ends: neither is a floor change
			local continues = not previous or previous.wing == path.wing
				and (not path.t0 or not previous.t1 or path.t0 >= previous.t1 - 0.01)
			if previous and previous.floor ~= path.floor and continues then
				local pts = previous.pts
				local x, y = pts[#pts - 1], pts[#pts]
				local own = explicitNear(route, previous.floor, x, y, path.floor)
				if own then
					shown[own].forward = true
				else
					table.insert(links, { floor = previous.floor, x = x, y = y, to = path.floor, forward = true })
				end
				if not explicitNear(route, path.floor, path.pts[1], path.pts[2], previous.floor) then
					table.insert(links, { floor = path.floor, x = path.pts[1], y = path.pts[2], to = previous.floor })
				end
			elseif previous and previous.wing and not path.wing then
				-- after the last wing the route goes on from a place of its own: the sign there leads forward
				for link, copy in pairs(shown) do
					if link.to == path.floor then copy.forward = true end
				end
			end
			previous = path
		end
	end
	return links
end
DR.CollectLinks = collectLinks -- for the checks in tools/szenario.lua

-- Setup -------------------------------------------------------------------------------------

function View:Create(parent)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetClipsChildren(true)
	frame:EnableMouse(true)
	frame:EnableMouseWheel(true)
	self.frame = frame
	local background = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
	background:SetAllPoints()
	DR.ThemeFill(background, "mapBg") -- black, in the style "Gilded" a warm dark
	self.background = background

	local canvas = CreateFrame("Frame", nil, frame)
	canvas:SetSize(MAP_W, MAP_H)
	canvas:SetPoint("TOPLEFT")
	self.canvas = canvas
	self.tiles = {}
	for i = 1, 12 do
		local row, col = math.floor((i - 1) / 4), (i - 1) % 4
		local w = math.min(TILE, MAP_W - col * TILE)
		local h = math.min(TILE, MAP_H - row * TILE)
		local tile = canvas:CreateTexture(nil, "BACKGROUND")
		tile:SetSize(w, h)
		tile:SetPoint("TOPLEFT", canvas, "TOPLEFT", col * TILE, -row * TILE)
		tile:SetTexCoord(0, w / TILE, 0, h / TILE)
		self.tiles[i] = tile
	end
	-- a picture of the whole floor where the game has no map art (floor.image)
	self.picture = canvas:CreateTexture(nil, "BACKGROUND")
	self.picture:SetAllPoints(canvas)
	self.picture:Hide()
	-- Santiago Reyes' watermark where the view turned to north cuts it off (since 1.7.4): its piece of his picture, upright
	-- in the lower left corner (DR.MinimapArtNorth, mark)
	self.mark = canvas:CreateTexture(nil, "BACKGROUND", nil, 1)
	self.mark:SetPoint("BOTTOMLEFT", 3, 3)
	self.mark:Hide()
	-- or, where the player chose so, the game's own minimap pictures of the floor (Data/Minimaps.lua)
	self.minimapTiles = {}
	self.otherTiles = {} -- since 1.5.0 the minimap pictures of the other levels (View:UpdateOtherLevels)
	self:UpdateMapAlpha()

	self.layer = CreateFrame("Frame", nil, canvas)
	self.layer:SetAllPoints(canvas)
	self.layer:SetFrameLevel(canvas:GetFrameLevel() + 2) -- over the quest dots (since 1.6.0, createQuestPin)
	self.lines, self.numLines = {}, 0
	self.dots, self.numDots = {}, 0
	self.stopPins, self.notePins, self.linkPins, self.questPins = {}, {}, {}, {}
	self.numStops, self.numNotes, self.numLinks, self.numQuests = 0, 0, 0, 0

	self.player = createMarker(self, 28, 20)
	self.player.Dot:SetVertexColor(1, 0.84, 0.36, 1)
	-- since 1.5.0 the arrow of the game's minimap over a soft glow (the idea from the dungeon map of OneForAll by
	-- Smoergi); the arrow is the game's own file, the addon's own arrow (media/player) stands in where it is missing
	self.player.Glow = self.player:CreateTexture(nil, "BACKGROUND")
	self.player.Glow:SetTexture(MEDIA .. "glow")
	self.player.Glow:SetBlendMode("ADD")
	self.player.Glow:SetSize(54, 54)
	self.player.Glow:SetPoint("CENTER")
	self.player.Glow:SetVertexColor(PLAYER_GLOW[1], PLAYER_GLOW[2], PLAYER_GLOW[3], PLAYER_GLOW[4])
	self.player.Arrow = self.player:CreateTexture(nil, "OVERLAY", nil, 1)
	setPlayerArrow(self.player.Arrow)
	-- the game's arrow fills a little more than half of its picture: drawn larger than the marker
	self.player.Arrow:SetSize(PLAYER_ARROW_SIZE, PLAYER_ARROW_SIZE)
	self.player.Arrow:SetPoint("CENTER")
	-- since 1.5.3 the arrow glides by fractions of a pixel (View:GlidePlayer): not snapped to the pixel grid, so that it
	-- does not wobble by a pixel; only where the client knows these calls
	for _, texture in ipairs({ self.player.Arrow, self.player.Glow, self.player.Dot, self.player.Ring }) do
		if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
		if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
	end
	self.party = {}
	self.remoteParty = {} -- positions shared by group members, even where the game gives none
	-- the own marker (since 1.3.2): Shift-click puts it on the map (OnMouseUp), the mouse drags it (OnUpdate), a
	-- right-click takes it away; green dot with the arrow of the player's own position outside
	local own = CreateFrame("Button", nil, canvas)
	own:SetSize(26, 26)
	own:SetFrameLevel(canvas:GetFrameLevel() + 22)
	own:RegisterForClicks("RightButtonUp")
	own.Dot = own:CreateTexture(nil, "ARTWORK")
	own.Dot:SetTexture(MEDIA .. "circle")
	own.Dot:SetSize(22, 22)
	own.Dot:SetPoint("CENTER")
	own.Dot:SetVertexColor(OWN_COLOR[1], OWN_COLOR[2], OWN_COLOR[3], 1)
	own.Ring = own:CreateTexture(nil, "OVERLAY")
	own.Ring:SetTexture(MEDIA .. "ring")
	own.Ring:SetVertexColor(0.05, 0.04, 0.03, 1)
	own.Ring:SetSize(22, 22)
	own.Ring:SetPoint("CENTER")
	own.Arrow = own:CreateTexture(nil, "OVERLAY", nil, 1)
	own.Arrow:SetTexture(MEDIA .. "player")
	own.Arrow:SetAllPoints()
	own:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" then View.dragOwn = {} end
	end)
	own:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" then View:DropOwnMarker() end
	end)
	own:SetScript("OnClick", function(_, button)
		if button == "RightButton" then DR:ClearMarker(View.key) end
	end)
	onEnter(own, ownOnEnter)
	own:SetScript("OnLeave", GameTooltip_Hide)
	own:Hide()
	self.own = own
	self.startPin = createStartPin(self)

	self.message = DR.NewText(frame, "GameFontNormal")
	self.message:SetPoint("CENTER")
	self.message:SetText(L["The game has no map art for this floor."])
	self.message:Hide()
	-- room name in the lower left corner, above the map
	local overlay = CreateFrame("Frame", nil, frame)
	overlay:SetAllPoints()
	overlay:SetFrameLevel(frame:GetFrameLevel() + 40)
	self.status = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	self.status:SetPoint("BOTTOMLEFT", 14, 13)
	self.status:SetWordWrap(false)
	self.status:SetTextColor(1, 0.86, 0.5)
	self.status:Hide()
	self.statusBack = overlay:CreateTexture(nil, "BACKGROUND")
	self.statusBack:SetPoint("TOPLEFT", self.status, "TOPLEFT", -7, 5)
	self.statusBack:SetPoint("BOTTOMRIGHT", self.status, "BOTTOMRIGHT", 7, -5)
	self.statusBack:SetColorTexture(0.05, 0.05, 0.06, 0.85)
	self.statusBack:Hide()
	-- the legend of the group (since 1.2.4): lower left, above the room name
	self.overlay = overlay
	self.legend = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	self.legend:SetJustifyH("LEFT")
	self.legend:SetTextColor(MEMBER_COLOR[1], MEMBER_COLOR[2], MEMBER_COLOR[3])
	self.legend:Hide()
	self.legendBack = overlay:CreateTexture(nil, "BACKGROUND")
	self.legendBack:SetPoint("TOPLEFT", self.legend, "TOPLEFT", -7, 5)
	self.legendBack:SetPoint("BOTTOMRIGHT", self.legend, "BOTTOMRIGHT", 7, -5)
	self.legendBack:SetColorTexture(0.05, 0.05, 0.06, 0.85)
	self.legendBack:Hide()
	self.roomLines, self.numRoomLines = {}, 0
	-- rooms of the others in the group (their numbers of the legend), and a stop someone shows to the group
	self.memberLines, self.numMemberLines, self.memberLabels = {}, 0, {}
	self.ping = createMarker(self, 44, 21)
	self.ping.Dot:Hide()
	self.ping.Ring:SetVertexColor(MEMBER_COLOR[1], MEMBER_COLOR[2], MEMBER_COLOR[3], 1)
	-- who drew a picture floor, in the upper right corner
	self.credit = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	self.credit:SetPoint("TOPRIGHT", -14, -13)
	self.credit:SetWordWrap(false)
	self.credit:SetTextColor(0.85, 0.85, 0.85)
	self.credit:Hide()
	self.creditBack = overlay:CreateTexture(nil, "BACKGROUND")
	self.creditBack:SetPoint("TOPLEFT", self.credit, "TOPLEFT", -7, 5)
	self.creditBack:SetPoint("BOTTOMRIGHT", self.credit, "BOTTOMRIGHT", 7, -5)
	self.creditBack:SetColorTexture(0.05, 0.05, 0.06, 0.85)
	self.creditBack:Hide()
	-- a map picture of the addon the game does not know yet (since 1.3.0, UpdateArt): a hint across the top of the
	-- map (Layout), wrapped where the map is narrow (the small map)
	self.newMap = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	self.newMap:SetPoint("TOPLEFT", 20, -13)
	self.newMap:SetPoint("TOPRIGHT", -20, -13)
	self.newMap:SetJustifyH("CENTER")
	self.newMap:SetWordWrap(true)
	self.newMap:SetTextColor(1, 0.86, 0.5)
	self.newMap:SetText(L["This map is new: quit and restart the game once (/reload is not enough)."])
	self.newMap:Hide()
	self.newMapBack = overlay:CreateTexture(nil, "BACKGROUND")
	self.newMapBack:SetPoint("TOPLEFT", self.newMap, "TOPLEFT", -7, 5)
	self.newMapBack:SetPoint("BOTTOMRIGHT", self.newMap, "BOTTOMRIGHT", 7, -5)
	self.newMapBack:SetColorTexture(0.05, 0.05, 0.06, 0.85)
	self.newMapBack:Hide()

	local locate = CreateFrame("Button", nil, frame)
	locate:SetSize(26, 26)
	locate:SetPoint("BOTTOMRIGHT", -6, 6)
	locate:SetFrameLevel(frame:GetFrameLevel() + 40)
	locate.Back = locate:CreateTexture(nil, "BACKGROUND")
	locate.Back:SetTexture(MEDIA .. "circle")
	locate.Back:SetAllPoints()
	locate.Back:SetVertexColor(0.05, 0.05, 0.06, 0.85)
	locate.Icon = locate:CreateTexture(nil, "ARTWORK")
	locate.Icon:SetTexture(MEDIA .. "locate")
	locate.Icon:SetSize(18, 18)
	locate.Icon:SetPoint("CENTER")
	locate.Icon:SetVertexColor(1, 0.84, 0.36)
	locate.Highlight = locate:CreateTexture(nil, "HIGHLIGHT")
	locate.Highlight:SetTexture(MEDIA .. "glow")
	locate.Highlight:SetBlendMode("ADD")
	locate.Highlight:SetAllPoints()
	-- finds the dungeon and its wing once more (as on entering) and shows where the player is; a right click (since 1.8.2)
	-- keeps the own arrow in the middle from then on, or no longer. The tooltip goes with the click: while one is shown the
	-- own position rests (Locator.lua), and the map would not move. Switched off it comes back and says so, as the map
	-- itself may look the same (another dungeon, no arrow yet)
	locate:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	locate:SetScript("OnClick", function(button, mouse)
		GameTooltip:Hide()
		if mouse == "RightButton" and DR.Locator then
			DR:SetCenterMe(not DR:CentersMe())
			if not DR:CentersMe() then -- off, or the addon asks for the position first
				if DR.db.locate ~= false and button:IsMouseOver() then locateOnEnter(button) end
				return
			end
		end
		DR:Redetect()
	end)
	locate:SetScript("OnEnter", locateOnEnter)
	locate:SetScript("OnLeave", GameTooltip_Hide)
	locate:Hide()
	self.locate = locate
	-- the signs on the map explained (since 1.3.0): a round "?" beside the crosshair, in its look and in every style,
	-- the mouse on it shows the key (legendOnEnter); in the corner where the crosshair is hidden (PlaceHelp), only
	-- where the map is wide enough for it (Layout: the small map can be narrower)
	local help = CreateFrame("Button", nil, frame)
	help:SetSize(26, 26)
	help:SetPoint("BOTTOMRIGHT", -6, 6)
	help:SetFrameLevel(frame:GetFrameLevel() + 40)
	help.Back = help:CreateTexture(nil, "BACKGROUND")
	help.Back:SetTexture(MEDIA .. "circle")
	help.Back:SetAllPoints()
	help.Back:SetVertexColor(0.05, 0.05, 0.06, 0.85)
	help.Text = help:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	help.Text:SetPoint("CENTER", 0, 0)
	help.Text:SetText("?")
	help.Text:SetTextColor(1, 0.84, 0.36)
	help.Highlight = help:CreateTexture(nil, "HIGHLIGHT")
	help.Highlight:SetTexture(MEDIA .. "glow")
	help.Highlight:SetBlendMode("ADD")
	help.Highlight:SetAllPoints()
	help:SetScript("OnEnter", legendOnEnter)
	help:SetScript("OnLeave", GameTooltip_Hide)
	self.help = help
	-- the padlock (since 1.3.2, a wish on CurseForge): left of the "?" and in its look, it keeps the window and the small
	-- map where they are (Window.lua, applyLock); drawn from the shapes the addon has (no new file, no restart needed):
	-- the upper half of a ring as the shackle on a small square, lifted while open
	local lock = CreateFrame("Button", nil, frame)
	lock:SetSize(26, 26)
	lock:SetPoint("RIGHT", help, "LEFT", -4, 0)
	lock:SetFrameLevel(frame:GetFrameLevel() + 40)
	lock.Back = lock:CreateTexture(nil, "BACKGROUND")
	lock.Back:SetTexture(MEDIA .. "circle")
	lock.Back:SetAllPoints()
	lock.Back:SetVertexColor(0.05, 0.05, 0.06, 0.85)
	lock.Body = lock:CreateTexture(nil, "ARTWORK", nil, 1)
	lock.Body:SetTexture(MEDIA .. "square")
	lock.Body:SetSize(12, 9)
	lock.Body:SetPoint("CENTER", 0, -3)
	lock.Shackle = lock:CreateTexture(nil, "ARTWORK")
	lock.Shackle:SetTexture(MEDIA .. "ring")
	lock.Shackle:SetTexCoord(0, 1, 0, 0.5)
	lock.Shackle:SetSize(10, 6)
	lock.Highlight = lock:CreateTexture(nil, "HIGHLIGHT")
	lock.Highlight:SetTexture(MEDIA .. "glow")
	lock.Highlight:SetBlendMode("ADD")
	lock.Highlight:SetAllPoints()
	lock:SetScript("OnClick", function()
		DR:SetLocked(not DR.db.lockWindow)
		if lock:IsMouseOver() then lockOnEnter(lock) end
	end)
	lock:SetScript("OnEnter", lockOnEnter)
	lock:SetScript("OnLeave", GameTooltip_Hide)
	self.lock = lock
	self:UpdateLock()
	-- the quest goals on or off (since 1.6.0): a "!" in the quest
	-- yellow left of the padlock and in its look, wherever the addon knows quest goals in the dungeon shown, whatever the
	-- log holds (Layout; since the quest review of 04.12.2026); the same setting as the box behind the gear button and
	-- the button at the minimap
	local quest = CreateFrame("Button", nil, frame)
	quest:SetSize(26, 26)
	quest:SetPoint("RIGHT", lock, "LEFT", -4, 0)
	quest:SetFrameLevel(frame:GetFrameLevel() + 40)
	quest.Back = quest:CreateTexture(nil, "BACKGROUND")
	quest.Back:SetTexture(MEDIA .. "circle")
	quest.Back:SetAllPoints()
	quest.Back:SetVertexColor(0.05, 0.05, 0.06, 0.85)
	quest.Text = quest:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	quest.Text:SetPoint("CENTER", 0, 0)
	quest.Text:SetText("!")
	quest.Highlight = quest:CreateTexture(nil, "HIGHLIGHT")
	quest.Highlight:SetTexture(MEDIA .. "glow")
	quest.Highlight:SetBlendMode("ADD")
	quest.Highlight:SetAllPoints()
	quest:SetScript("OnClick", function(button)
		DR:SetShowQuests(DR.db.showQuests == false)
		if button:IsMouseOver() then questToggleOnEnter(button) end
	end)
	quest:SetScript("OnEnter", questToggleOnEnter)
	quest:SetScript("OnLeave", GameTooltip_Hide)
	quest:Hide()
	self.questToggle = quest
	-- The stop list beside the map: the same setting as in the gear menu, as a small chevron beside it.
	local stopToggle = CreateFrame("Button", nil, frame)
	stopToggle:SetSize(26, 26)
	stopToggle:SetPoint("RIGHT", quest, "LEFT", -4, 0)
	stopToggle:SetFrameLevel(frame:GetFrameLevel() + 40)
	stopToggle.Back = stopToggle:CreateTexture(nil, "BACKGROUND")
	stopToggle.Back:SetTexture(MEDIA .. "circle")
	stopToggle.Back:SetAllPoints()
	stopToggle.Back:SetVertexColor(0.05, 0.05, 0.06, 0.85)
	stopToggle.Icon = stopToggle:CreateTexture(nil, "ARTWORK")
	stopToggle.Icon:SetTexture(MEDIA .. "chevron")
	stopToggle.Icon:SetSize(15, 15)
	stopToggle.Icon:SetPoint("CENTER")
	stopToggle.Icon:SetVertexColor(1, 0.84, 0.36)
	stopToggle.Highlight = stopToggle:CreateTexture(nil, "HIGHLIGHT")
	stopToggle.Highlight:SetTexture(MEDIA .. "glow")
	stopToggle.Highlight:SetBlendMode("ADD")
	stopToggle.Highlight:SetAllPoints()
	stopToggle:SetScript("OnClick", function()
		DR.db.showStops = not DR.db.showStops
		DR:Fire("SETTINGS_CHANGED", "showStops")
	end)
	stopToggle:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_LEFT")
		GameTooltip:SetText(L["Stop list beside the map"], 1, 1, 1)
		GameTooltip:Show()
	end)
	stopToggle:SetScript("OnLeave", GameTooltip_Hide)
	self.stopToggle = stopToggle
	-- the switch between the game's minimap pictures and the drawn map (since 1.3.7, switchOnEnter): "Minimap | Map" in
	-- the upper left corner, the word of what the map shows bright on a gold ground; the same setting as the box
	-- behind the gear button
	local switch = CreateFrame("Frame", nil, frame)
	switch:SetPoint("TOPLEFT", 8, -8)
	switch:SetHeight(SWITCH_H)
	switch:SetFrameLevel(frame:GetFrameLevel() + 41)
	switch.Back = switch:CreateTexture(nil, "BACKGROUND")
	switch.Back:SetAllPoints()
	switch.Back:SetColorTexture(0.05, 0.05, 0.06, 0.85)
	switch.segments = {}
	local width = 0
	for i, segment in ipairs({ { key = "minimap", text = L["Minimap"] }, { key = "map", text = L["Map"] } }) do
		local b = CreateFrame("Button", nil, switch)
		b.key = segment.key
		b.Text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.Text:SetPoint("CENTER", 0, 0)
		b.Text:SetText(segment.text)
		-- the width as worked out here (a frame's own GetWidth can still be 0 before the game has laid it out)
		local w = math.floor(math.max(b.Text:GetStringWidth() or 0, 30) + 2 * SWITCH_PAD + 0.5)
		b.wide = w -- for the way back from a style with a layout of its own (Looks.lua)
		b:SetSize(w, SWITCH_H)
		b:SetPoint("TOPLEFT", switch, "TOPLEFT", width, 0)
		width = width + w
		b.On = b:CreateTexture(nil, "BACKGROUND", nil, 1)
		b.On:SetAllPoints()
		b.On:SetColorTexture(0.85, 0.62, 0.22, 0.32)
		b.Highlight = b:CreateTexture(nil, "HIGHLIGHT")
		b.Highlight:SetAllPoints()
		b.Highlight:SetColorTexture(1, 1, 1, 0.08)
		b:SetScript("OnClick", function(button)
			DR:SetGameMinimap(button.key == "minimap")
			if button:IsMouseOver() then switchOnEnter(button) end
		end)
		b:SetScript("OnEnter", switchOnEnter)
		b:SetScript("OnLeave", GameTooltip_Hide)
		switch.segments[i] = b
	end
	switch.wide = width
	switch:SetWidth(width)
	switch:Hide()
	self.artSwitch = switch

	frame:SetScript("OnSizeChanged", function() View:Layout() end)
	frame:SetScript("OnMouseWheel", function(_, delta) View:OnMouseWheel(delta) end)
	frame:SetScript("OnMouseDown", function(_, button) View:OnMouseDown(button) end)
	frame:SetScript("OnMouseUp", function(_, button) View:OnMouseUp(button) end)
	frame:SetScript("OnUpdate", function(_, elapsed) View:OnUpdate(elapsed) end)
	-- closed with the mouse button down, no OnMouseUp comes: neither the map nor the own marker hangs on the mouse any more
	frame:SetScript("OnHide", function() View.press, View.dragOwn = nil, nil end)

	self.zoom, self.ox, self.oy, self.fit, self.scale = 1, 0, 0, 1, 1
	self.elapsed = 0

	DR:On("HIGHLIGHT_STOP", function(index) View:HighlightStop(index) end)
	DR:On("MARKER_CHANGED", function(key) if key == View.key then View:UpdateOwnMarker() end end)
	DR:On("GROUP_ROOMS_CHANGED", function() View:UpdateMembers() end)
	DR:On("GROUP_POSITIONS_CHANGED", function() View:UpdateRemoteMembers() end)
	DR:On("GROUP_STOP_SHOWN", function() View:UpdatePing() end)
	return frame
end

-- Geometry ----------------------------------------------------------------------------------

-- North up (since 1.3.5): on nine levels of the new dungeons Santiago's map is turned against north (Data/Pictures.lua,
-- frame: Alcaz Prison by 89 degrees, the Depths of Forbidden Magic by 167), and so were the minimap pictures laid on it.
-- Where Data/Minimaps.lua has them north up as well (DR.MinimapArtNorth, over a rectangle of the world around the
-- building, the route and the rooms), the view with the minimap pictures shows them so, like the minimap in the game,
-- and turns everything on the map with them. Routes, rooms, markers and the group keep the drawn
-- map's coordinates (saved routes, export strings and group messages stay as they are); only the drawing converts
-- them (View:ToCanvas, View:FromCanvas).
local turns = {} -- [floor] = the turn of northTurn, worked out once
local CANVAS = { 0, 0, MAP_W, MAP_H } -- what the map shows where nothing reaches beyond the canvas (View:UpdateExtent)
local EXTENT_MARGIN = 24 -- canvas pixels kept around a route point or the marker beyond the north-up rectangle

-- The turn of a floor from the drawn map's coordinates to the north-up rectangle: shown u = t[1] u + t[2] v + t[3],
-- shown v = t[4] u + t[5] v + t[6]; back over the world (t.frame, t.world). Nil where the floor has none.
local function northTurn(floor)
	local north = DR.MinimapArtNorth and DR.MinimapArtNorth[floor]
	local info = DR.Floors[floor]
	local f, r = info and info.frame, north and north.world
	if not f or not r then return nil end
	local turn = turns[floor]
	if turn and turn.frame == f and turn.world == r then return turn end
	-- frame: u = a north + b west + c, v = d north + e west + g; the rectangle { north min, west min, north max,
	-- west max }: shown u = (west max - west) / its width, shown v = (north max - north) / its height
	local a, b, c, d, e, g = f[1], f[2], f[3], f[4], f[5], f[6]
	local det = a * e - b * d
	local sn, sw = r[3] - r[1], r[4] - r[2]
	if det == 0 or not (sn > 0) or not (sw > 0) then return nil end
	turn = {
		d / (det * sw), -a / (det * sw), r[4] / sw + (a * g - d * c) / (det * sw),
		-e / (det * sn), b / (det * sn), r[3] / sn + (e * c - b * g) / (det * sn),
		frame = f, world = r,
	}
	turns[floor] = turn
	return turn
end

-- The linear part of a turn in canvas pixels: a direction or length on the drawn map to the one shown.
local function turnPixels(t)
	return t[1], t[2] * MAP_W / MAP_H, t[4] * MAP_H / MAP_W, t[5]
end

-- Where a point in the drawn map's coordinates (u, v, 0..1) lies on the canvas, in its pixels (1002 by 668).
function View:ToCanvas(u, v)
	local t = self.turn
	if t then
		return (t[1] * u + t[2] * v + t[3]) * MAP_W, (t[4] * u + t[5] * v + t[6]) * MAP_H
	end
	return u * MAP_W, v * MAP_H
end

-- The way the player last walked (Locator:Heading, since 1.4.2) as the turn of the arrow at u, v on the shown floor:
-- a point ten yards along that way goes through the floor's own mapping and onto the canvas, so the arrow points the
-- right way on turned picture floors and in the minimap view too; nil without a heading.
function View:HeadingAngle(u, v)
	if not DR.Locator then return nil end
	local hx, hy = DR.Locator:Heading()
	local x, y = DR:GetUnitWorldPosition("player")
	if not hx or not x then return nil end
	local u2, v2 = DR:WorldToFloor(self.floor, x + hx * 10, y + hy * 10)
	if not u2 then return nil end
	local x1, y1 = self:ToCanvas(u, v)
	local x2, y2 = self:ToCanvas(u2, v2)
	local dx, dy = x2 - x1, y2 - y1
	if dx * dx + dy * dy < 1e-12 then return nil end
	return math.atan2(-dx, -dy) -- up is 0, turning against the clock like the game's facing
end

-- And back: the drawn map's coordinates of a point on the canvas.
function View:FromCanvas(x, y)
	local t = self.turn
	if not t then
		return x / MAP_W, y / MAP_H
	end
	local f, r = t.frame, t.world
	local west = r[4] - x / MAP_W * (r[4] - r[2])
	local north = r[3] - y / MAP_H * (r[3] - r[1])
	return f[1] * north + f[2] * west + f[3], f[4] * north + f[5] * west + f[6]
end

-- What the map shows, in canvas pixels { left, top, right, bottom }: the canvas, and on the map turned north up also
-- whatever of the shown route on this floor or of the own marker lies beyond it. The north-up rectangle frames the
-- building, the standard route and the rooms (werkzeug/minikarten_export.py); an own route or a marker set on the
-- drawn map can reach further on Santiago's map and would otherwise be cut off (the review of 1.3.5). Layout fits and
-- ApplyTransform keeps this in view. Returns whether it changed.
function View:UpdateExtent()
	local x0, y0, x1, y1 = 0, 0, MAP_W, MAP_H
	local floor, route = self.floor, self.route
	if self.turn and floor then
		local function add(u, v)
			local x, y = self:ToCanvas(u, v)
			x0, x1 = math.min(x0, x - EXTENT_MARGIN), math.max(x1, x + EXTENT_MARGIN)
			y0, y1 = math.min(y0, y - EXTENT_MARGIN), math.max(y1, y + EXTENT_MARGIN)
		end
		if route then
			for _, path in ipairs(route.paths) do
				if path.floor == floor then
					for i = 1, #path.pts - 1, 2 do add(path.pts[i], path.pts[i + 1]) end
				end
			end
			for _, list in ipairs({ route.stops, route.notes or {}, route.links or {} }) do
				for _, entry in ipairs(list) do
					if DR.OnFloor(entry, floor) then add(entry.x, entry.y) end
				end
			end
		end
		local marker = self.key and DR:GetMarker(self.key)
		if marker and marker.floor == floor then add(marker.x, marker.y) end
		-- not the quest dots (since 1.6.0): no floor turned north has quest places. Goals there (the new dungeons, since
		-- the quest work of 04.12.2026) name stops of the standard route, which the north rectangle frames, so a dot at
		-- such a stop stays inside it (szenario.lua checks it, PR14). Should a turned floor get places, add those of
		-- DR.QuestGoals:Places here, else a dot outside the north rectangle would be cut off
	end
	local e = self.extent
	if e and e[1] == x0 and e[2] == y0 and e[3] == x1 and e[4] == y1 then return false end
	self.extent = (x0 == 0 and y0 == 0 and x1 == MAP_W and y1 == MAP_H) and CANVAS or { x0, y0, x1, y1 }
	return true
end

-- Turns the drawing north up or back (UpdateArt). Zoomed in, the spot of the dungeon in the middle of the map stays in
-- the middle; pins, lines and glowing rooms move to their new places.
function View:SetTurn(turn)
	if turn == self.turn then return end
	local w, h = self.frame:GetWidth(), self.frame:GetHeight()
	local s = self.scale
	local u, v
	if self.zoom > 1 and s and s > 0 and w and w > 0 and h and h > 0 then
		u, v = self:FromCanvas((w / 2 - self.ox) / s, (h / 2 - self.oy) / s)
	end
	self.turn = turn
	self:UpdateExtent()
	self:Layout() -- the fit for what the map shows now; places pins and lines anew
	if u then
		s = self.fit * self.zoom
		local x, y = self:ToCanvas(u, v)
		self.ox, self.oy = w / 2 - x * s, h / 2 - y * s
		self:ApplyTransform(true)
	end
	self:UpdateRoom()
	self:UpdateMembers()
	self:UpdateRemoteMembers()
end

function View:UpdateStopToggle()
	if self.stopToggle then
		self.stopToggle.Icon:SetRotation(DR.db.showStops and math.rad(-90) or math.rad(90))
		self.stopToggle.Icon:SetShown(DR.MediaReady() and DR.Look() == nil)
	end
end

function View:Layout()
	local w, h = self.frame:GetWidth(), self.frame:GetHeight()
	if not w or w <= 0 or not h or h <= 0 then return end
	-- the middle of a closer view stays the middle where the size changes: from the small map to the window and back, and
	-- while either is resized (since 1.7.3)
	local x, y
	if self.width and self.zoom > 1 and (w ~= self.width or h ~= self.height) then
		x, y = (self.width / 2 - self.ox) / self.scale, (self.height / 2 - self.oy) / self.scale
	end
	local e = self.extent or CANVAS -- the canvas, or more where the map is turned north up (UpdateExtent, since 1.3.5)
	local left, top_, right, bottom = self:Insets()
	self.fit = math.min((w - left - right) / (e[3] - e[1]), (h - top_ - bottom) / (e[4] - e[2]))
	if x then
		local s = self.fit * self.zoom
		self.ox, self.oy = w / 2 - x * s, h / 2 - y * s
	end
	-- the "?" where the map has room for it beside the crosshair and the room's name (the window's map is always wide
	-- enough, the small map only at about its first size)
	self.help:SetShown(w >= HELP_MIN_W)
	self.lock:SetShown(w >= HELP_MIN_W) -- the padlock with it (since 1.3.2)
	-- the quest goals on or off beside it (since 1.6.0), wherever the addon knows quest goals in this dungeon
	self.questToggle:SetShown(w >= HELP_MIN_W and self.questData == true)
	self.stopToggle:SetShown(w >= HELP_MIN_W)
	self:UpdateStopToggle()
	self:UpdateQuestToggle()
	self:SizeQuestPins()
	self.width, self.height = w, h
	self:UpdateArtToggle() -- the switch between minimap pictures and drawn map (since 1.3.4, in the corner since 1.3.7)
	-- the hint on a new map at the top, below the route choice where that sits on the map (stop list hidden) and below
	-- the switch in the upper left corner (since 1.3.7)
	local below = (not DR.db.showStops and self.frame:GetParent() == DR.Window:GetFrame()) or self.artSwitch:IsShown()
	local top = below and -36 or -13
	self.newMap:ClearAllPoints()
	self.newMap:SetPoint("TOPLEFT", 20, top)
	self.newMap:SetPoint("TOPRIGHT", -20, top)
	self:PlaceTools()
	self:ApplyTransform(true)
end

-- What the panels of a window style with a layout of its own (Looks.lua) cover at the edges of the map: left, top, right,
-- bottom. The whole map fits between them; seen closer it runs on under them, and its edges can still be pulled free.
function View:Insets()
	local i = self.insets
	if not i then return 0, 0, 0, 0 end
	return i[1], i[2], i[3], i[4]
end

function View:SetInsets(left, top, right, bottom)
	self.insets = left and { left, top, right, bottom } or nil
end

-- Such a style places the map's buttons and signs itself and draws them in its own way.
function View:PlaceTools()
	local look = DR.Look()
	if look and self.artSwitch then DR.TryLook(look, "PlaceTools", self) end
end

-- The "?" beside the crosshair, or in its corner where the crosshair is hidden (outside the dungeons).
function View:PlaceHelp()
	local beside = self.locate:IsShown()
	if DR.Look() then return self:PlaceTools() end
	if self.helpBeside == beside then return end
	self.helpBeside = beside
	self.help:ClearAllPoints()
	if beside then
		self.help:SetPoint("RIGHT", self.locate, "LEFT", -4, 0)
	else
		self.help:SetPoint("BOTTOMRIGHT", -6, 6)
	end
end

-- An offset on whole pixels of the screen. The game rounds every picture and sign to them on its own; a map moving by parts
-- of a pixel (KeepPlayer) would let them tremble against each other.
local function wholePixels(frame, offset)
	return PixelUtil and PixelUtil.GetNearestPixelSize(offset, frame:GetEffectiveScale()) or offset
end

-- Places the canvas for the current zoom and pan; the map stays inside the view where it can. With the own arrow in the
-- middle (free, since 1.8.2) it goes past its edges, as far as any place on it needs to stand in the middle.
function View:ApplyTransform(redraw)
	local w, h = self.frame:GetWidth(), self.frame:GetHeight()
	if not w or w <= 0 or not h or h <= 0 then return end
	local s = self.fit * self.zoom
	if s <= 0 then return end
	-- what the map shows: the canvas, or more on the map turned north up (UpdateExtent, since 1.3.5)
	local e = self.extent or CANVAS
	local cw, ch = (e[3] - e[1]) * s, (e[4] - e[2]) * s
	if self.free and self.zoom > 1 then
		self.ox = DR.Clamp(self.ox, w / 2 - e[3] * s, w / 2 - e[1] * s)
		self.oy = DR.Clamp(self.oy, h / 2 - e[4] * s, h / 2 - e[2] * s)
	else
		local left, top, right, bottom = self:Insets()
		if cw <= w - left - right then
			self.ox = left + (w - left - right - cw) / 2 - e[1] * s
		else
			self.ox = DR.Clamp(self.ox, w - right - e[3] * s, left - e[1] * s)
		end
		if ch <= h - top - bottom then
			self.oy = top + (h - top - bottom - ch) / 2 - e[2] * s
		else
			self.oy = DR.Clamp(self.oy, h - bottom - e[4] * s, top - e[2] * s)
		end
	end
	local rescaled = s ~= self.scale
	self.scale = s
	local px, py = wholePixels(self.frame, self.ox), wholePixels(self.frame, self.oy)
	if px == self.px and py == self.py and not rescaled and not redraw then return end
	self.px, self.py = px, py
	self.canvas:SetScale(s)
	self.canvas:ClearAllPoints()
	self.canvas:SetPoint("TOPLEFT", self.frame, "TOPLEFT", px / s, -py / s)
	if rescaled or redraw then
		self:PlaceAllPins()
		self:RequestRedraw()
	end
end

function View:CursorInFrame()
	local x, y = GetCursorPosition()
	local scale = self.frame:GetEffectiveScale()
	local left, top = self.frame:GetLeft(), self.frame:GetTop()
	if not left or not top or not scale or scale <= 0 then return nil end
	return x / scale - left, top - y / scale
end

-- The point under the mouse in the drawn map's coordinates (also where the map is turned north up).
function View:GetCursorUV()
	local fx, fy = self:CursorInFrame()
	if not fx then return nil end
	local s = self.scale
	return self:FromCanvas((fx - self.ox) / s, (fy - self.oy) / s)
end

-- The same, kept on what the map shows (for the own marker): on the drawn map its area, as before; on the map turned
-- north up the whole north-up rectangle, which can reach beyond the drawn map (since 1.3.5: there the marker stays
-- under the mouse instead of jumping to the drawn map's edge; DR:SetMarker keeps such a point).
function View:CursorOnShownMap()
	local fx, fy = self:CursorInFrame()
	if not fx then return nil end
	local s, e = self.scale, self.extent or CANVAS
	return self:FromCanvas(DR.Clamp((fx - self.ox) / s, e[1], e[3]), DR.Clamp((fy - self.oy) / s, e[2], e[4]))
end

-- Where the own arrow stands within the view, in the coordinates of CursorInFrame; nil while the map shows none.
local function arrowInFrame(view)
	local player = view.player
	if not player:IsShown() or not player.du then return nil end
	local x, y = view:ToCanvas(player.du, player.dv)
	return view.ox + x * view.scale, view.oy + y * view.scale
end

function View:ZoomAt(fx, fy, factor)
	local zoom = DR.Clamp(self.zoom * factor, 1, MAX_ZOOM)
	if zoom == self.zoom then return end
	local s = self.scale
	local px, py = (fx - self.ox) / s, (fy - self.oy) / s
	local s2 = self.fit * zoom
	self.zoom = zoom
	self.ox, self.oy = fx - px * s2, fy - py * s2
	self:ApplyTransform()
end

-- Centers the map on a point, zooming in to at least the given zoom; free: past the edges of the map too (ApplyTransform),
-- and the own arrow stands at its place at once.
function View:CenterOn(u, v, zoom, free)
	local w, h = self.frame:GetWidth(), self.frame:GetHeight()
	if not w or w <= 0 then return end
	self.zoom = DR.Clamp(math.max(self.zoom, zoom or 1), 1, MAX_ZOOM)
	local s = self.fit * self.zoom
	local x, y = self:ToCanvas(u, v)
	self.ox, self.oy = w / 2 - x * s, h / 2 - y * s
	if not free then -- in the middle of what the panels leave free
		local left, top, right, bottom = self:Insets()
		self.ox, self.oy = self.ox + (left - right) / 2, self.oy + (top - bottom) / 2
	end
	self.free, self.keep = free or nil, nil
	self:ApplyTransform()
	local player = self.player
	if free and player.du then
		player.du, player.dv = player.u, player.v
		self:PlacePinAt(player, player.du, player.dv)
	end
end

function View:ResetZoom()
	self.zoom, self.free = 1, nil
	self:ApplyTransform()
end

-- Mouse ---------------------------------------------------------------------------------------

function View:OnMouseWheel(delta)
	local fx, fy = self:CursorInFrame()
	if not fx then return end
	if DR.Window:KeepsPlayer() then
		-- since 1.8.2: around the own arrow, so that it stays where it is; while the map shows none around the middle
		fx, fy = arrowInFrame(self)
		if not fx then fx, fy = self.frame:GetWidth() / 2, self.frame:GetHeight() / 2 end
	end
	self:ZoomAt(fx, fy, delta > 0 and ZOOM_STEP or 1 / ZOOM_STEP)
end

-- As close as zoom, around the own arrow (since 1.8.2): on the screen that stays where it is, and from there the map brings it
-- to its middle (KeepPlayer).
function View:ZoomToPlayer(zoom)
	local fx, fy = arrowInFrame(self)
	if not fx then return end
	self.free = true
	self:ZoomAt(fx, fy, zoom / self.zoom)
end

function View:OnMouseDown(button)
	local fx, fy = self:CursorInFrame()
	if not fx then return end
	-- While editing the left button places points, so only the other buttons pan.
	local canPan = button ~= "LeftButton" or not DR.Editor:IsEditing(self.key, self.route)
	self.press = { button = button, fx = fx, fy = fy, ox = self.ox, oy = self.oy, canPan = canPan }
end

function View:OnMouseUp(button)
	local press = self.press
	self.press = nil
	self.pulled = press ~= nil and press.moved == true -- the map was moved, not only clicked (Window.lua, usedByHand)
	if not press or press.button ~= button or press.moved then return end
	local u, v = self:GetCursorUV()
	if not u then return end
	if DR.Editor:OnMapClick(button, u, v) then return end
	-- Shift-click puts the own marker here (since 1.3.2); while editing the click belongs to the editor (above)
	if button == "LeftButton" and IsShiftKeyDown() and self.key and self.floor then
		DR:SetMarker(self.key, self.floor, self:CursorOnShownMap())
		return
	end
	if button == "RightButton" then
		self:ResetZoom()
	end
end

function View:OnUpdate(elapsed)
	-- the own marker follows the mouse while it is dragged (DropOwnMarker keeps it where it is let go)
	if self.dragOwn then
		local u, v = self:CursorOnShownMap()
		if u then
			self.dragOwn.u, self.dragOwn.v = u, v
			self:PlacePin(self.own, u, v)
		end
	end
	local press = self.press
	if press and press.canPan then
		local fx, fy = self:CursorInFrame()
		if fx then
			local dx, dy = fx - press.fx, fy - press.fy
			if not press.moved and math.abs(dx) + math.abs(dy) >= DRAG_START then
				press.moved = true
			end
			if press.moved then
				self.ox, self.oy = press.ox + dx, press.oy + dy
				self:ApplyTransform()
			end
		end
	end
	self.elapsed = self.elapsed + elapsed
	if self.elapsed >= UPDATE_INTERVAL then
		self.elapsed = 0
		self:UpdateGroup()
		self:UpdateLocate()
	end
	self:GlidePlayer(elapsed)
	self:KeepPlayer(elapsed)
	self:GlideRemoteMembers(elapsed)
	if self.ping:IsShown() then
		self.pingPulse = (self.pingPulse or 0) + elapsed
		local k = 0.5 + 0.5 * math.sin(self.pingPulse * 5)
		self.ping.Ring:SetSize(26 + 16 * k, 26 + 16 * k)
		self.ping.Ring:SetAlpha(0.55 + 0.45 * k)
		if not DR.Group:GetShownStop() then
			self.ping:Hide()
		elseif self.zoom > 1 then
			self:PlacePing() -- the map may move under it
		end
	end
	if self.numRoomLines > 0 and not self.roomStill then
		self.pulse = (self.pulse or 0) + elapsed
		local alpha = ROOM_ALPHA + ROOM_PULSE * (0.5 + 0.5 * math.sin(self.pulse * 3))
		for i = 1, self.numRoomLines do
			local line = self.roomLines[i]
			if line then line:SetAlpha(alpha) end
		end
	end
end

-- The room the player is in --------------------------------------------------------------------
-- The game names the room (Room.lua): its name stands in the lower left corner of the map while the map shows no arrow
-- of the player (since 1.5.3, where the arrow shows the place the name is not needed; the setting showRoomName shows it
-- always; from 1.3.0 always, before only with the glow), and where the player wants it (setting showRoom, off at
-- first) its parts glow softly on the map. The map follows the rooms either way. Since 1.5.5 the same line, where it
-- would be empty, tells during a fight that the own position is paused while the arrow waits (FightPause).

-- A soft glow over one part of a room: a soft rectangle (full inside, rounded corners, fading edge) stretched
-- along a line through the middle of the part (width along the line, height as thickness), a little larger so
-- the part lies in its full inside and the edge fades out around it.
local function placeGlow(view, line, box)
	local cx, cy = view:ToCanvas(box[2], box[3])
	local half = box[4] * ROOM_GLOW / 2
	local thickness = box[5] * ROOM_GLOW
	local dx, dy = math.cos(box[6]) * half, math.sin(box[6]) * half
	local t = view.turn
	if t then
		-- turned north up with the map (since 1.3.5): the line turns and stretches with it, the thickness keeps the
		-- area of the part (a rectangle the turn would skew a little becomes the nearest rectangle)
		local p, q, r, s = turnPixels(t)
		dx, dy = p * dx + q * dy, r * dx + s * dy
		local len = math.sqrt(dx * dx + dy * dy)
		if len > 0 then
			thickness = thickness * math.abs(p * s - q * r) * half / len
		end
	end
	line:SetStartPoint("TOPLEFT", view.canvas, cx - dx, -(cy - dy))
	line:SetEndPoint("TOPLEFT", view.canvas, cx + dx, -(cy + dy))
	line:SetThickness(thickness)
end

local function createGlow(view, color)
	local line = view.canvas:CreateLine(nil, "BORDER")
	line:SetTexture(MEDIA .. "roomglow")
	line:SetVertexColor(color[1], color[2], color[3], 1)
	return line
end

-- Hides everything of a list ever created (pairs: a list of labels may have gaps), so nothing stays behind
-- even when an earlier update stopped halfway.
local function hideAll(list)
	for _, region in pairs(list) do
		region:Hide()
	end
end

-- The soft glow over the parts of a room on the shown floor, from the list of lines (created as needed, stored
-- before use); returns how many lines of the list are in use, whether the room is big (then its glow is
-- faint and does not pulse) and the share of the map its glow covers.
local function glowRoom(view, lines, used, room, color, alpha)
	local area = 0
	for _, box in ipairs(room.boxes or {}) do
		if box[1] == view.floor then area = area + box[4] * box[5] * ROOM_GLOW * ROOM_GLOW end
	end
	if view.turn then
		-- as large as it shows on the map turned north up (since 1.3.5)
		local p, q, r, s = turnPixels(view.turn)
		area = area * math.abs(p * s - q * r)
	end
	local big = area > BIG_ROOM * MAP_W * MAP_H
	if big then alpha = math.min(alpha, BIG_ROOM_ALPHA) end
	for _, box in ipairs(room.boxes or {}) do
		if box[1] == view.floor then
			local line = lines[used + 1]
			if not line then
				line = createGlow(view, color)
				lines[used + 1] = line
			end
			used = used + 1
			placeGlow(view, line, box)
			line:SetAlpha(alpha)
			line:Show()
		end
	end
	return used, big, area / (MAP_W * MAP_H)
end

-- Whether a fight pauses the own position (since 1.5.5): only the fight keeps the locator from running
-- (Locator:PausedForFight). UpdateRoom tells it only beside the player's arrow, and that stands on the map of the
-- player's own dungeon only (UpdateGroup), so the map needs no check of its own here.
function View:FightPause()
	return DR.Locator ~= nil and DR.Locator:PausedForFight() == true
end

function View:UpdateRoom()
	self.numRoomLines, self.roomShare = 0, nil
	hideAll(self.roomLines)
	self.status:Hide()
	self.statusBack:Hide()
	local room = self.key ~= nil and self.key == DR.currentKey and DR.Room:Get()
	self.roomNameArrow = self.player:IsShown() -- the arrow as the name was decided (SyncRoomName)
	self.roomNameFight = self:FightPause()     -- and the fight (since 1.5.5)
	local text
	if room and (DR.db.showRoomName or not self.roomNameArrow) then
		text = L["You are in: %s"]:format(DR.LocText(room, "name"))
	end
	if self.roomNameFight and self.roomNameArrow and not text then
		-- in a fight the locator rests and the arrow stays faint where it was (Locator.lua): the otherwise empty line says
		-- so until the fight is over. A room's name standing here stays, as it goes on during the
		-- fight, and without the arrow there is no place that waits (review of 03.12.2026)
		text = L["Position paused in combat"]
	end
	if text then
		self.status:SetText(text)
		self.status:Show()
		self.statusBack:Show()
		self:FitStatus()
	end
	if room and DR.db.showRoom then
		self.numRoomLines, self.roomStill, self.roomShare = glowRoom(self, self.roomLines, 0, room, ROOM_COLOR,
			ROOM_ALPHA)
	end
	self:PlaceLegend()
end

-- Content -------------------------------------------------------------------------------------

function View:SetFloor(key, floor)
	if key ~= self.key or floor ~= self.floor then
		self.key, self.floor = key, floor
		self.zoom, self.free = 1, nil
		self:UpdateArt()
	end
	self:Refresh()
end

-- A drawn picture of a floor (floor.image) on the canvas: as it is, or turned north up (since 1.3.7) over the rectangle
-- around its corners on the canvas, with the texture coordinates there worked back through the turn (an affine map,
-- exact at the four corners). Beyond the map's edges the texture is clear (CLAMPTOBLACKADDITIVE, and since 1.3.7 the
-- part of the texture below the map in maps\*.blp).
function View:PlacePicture(picture, turn)
	local texture = self.picture
	local right, bottom = picture.right or 1, picture.bottom or 1
	texture:ClearAllPoints()
	if not turn then
		texture:SetAllPoints(self.canvas)
		texture:SetTexCoord(0, right, 0, bottom)
		return
	end
	local x0, y0, x1, y1
	for _, corner in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
		local x, y = self:ToCanvas(corner[1], corner[2])
		x0, x1 = math.min(x0 or x, x), math.max(x1 or x, x)
		y0, y1 = math.min(y0 or y, y), math.max(y1 or y, y)
	end
	texture:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", x0, -y0)
	texture:SetSize(x1 - x0, y1 - y0)
	local function at(x, y)
		local u, v = self:FromCanvas(x, y)
		return u * right, v * bottom
	end
	local ulx, uly = at(x0, y0)
	local llx, lly = at(x0, y1)
	local urx, ury = at(x1, y0)
	local lrx, lry = at(x1, y1)
	texture:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
end

-- The other levels under the one shown (since 1.5.0; the idea from the dungeon map of OneForAll by Smoergi, written
-- anew with the addon's own data): in the view of the game's minimap pictures, the pictures of the dungeon's other
-- levels lie grey and faint under those of the level shown, where they are in the world, so the rooms above and below
-- show around it. Both levels need their pictures over a rectangle of the world, { north min, west min, north max,
-- west max }: the floor's own (Data/Floors.lua) or, on the turned picture floors, the north-up one of Data/Minimaps.lua;
-- the pictures laid on a turned drawn map are left out. A picture of another level at the very place of one of the
-- level shown, or one more time at the same place, is drawn once; pictures far off the canvas not at all.
local OTHER_REACH = 100 -- canvas pixels beyond the canvas where pictures of other levels still count
local function minimapWorld(floor, list)
	if not list then return nil end
	if DR.MinimapArtNorth and list == DR.MinimapArtNorth[floor] then return list.world end
	local info = DR.Floors[floor]
	if info and info.world and not info.frame and DR.MinimapArt and list == DR.MinimapArt[floor] then return info.world end
	return nil
end
local function levelArt(floor)
	local north = northTurn(floor) and DR.MinimapArtNorth[floor]
	local list = north or (DR.MinimapArt and DR.MinimapArt[floor])
	local world = minimapWorld(floor, list)
	if world then return list, world end
	return nil
end
DR.LevelArt = levelArt -- for the checks in tools/szenario.lua

function View:UpdateOtherLevels(floor, shown)
	local to = minimapWorld(floor, shown)
	local dungeon = to and DR:GetDungeonForFloor(floor)
	local count = 0
	if dungeon and #dungeon.floors > 1 and to[3] > to[1] and to[4] > to[2] then
		local seen = {}
		for _, part in ipairs(shown) do
			seen[part[1] .. ":" .. math.floor(part[2] + 0.5) .. ":" .. math.floor(part[3] + 0.5)] = true
		end
		for _, other in ipairs(dungeon.floors) do
			local list, from = nil, nil
			if other ~= floor then list, from = levelArt(other) end
			if list then
				local sw, sn = (from[4] - from[2]) / (to[4] - to[2]), (from[3] - from[1]) / (to[3] - to[1])
				for _, part in ipairs(list) do
					local west = from[4] - part[2] / MAP_W * (from[4] - from[2])
					local north = from[3] - part[3] / MAP_H * (from[3] - from[1])
					local x = (to[4] - west) / (to[4] - to[2]) * MAP_W
					local y = (to[3] - north) / (to[3] - to[1]) * MAP_H
					local w, h = part[4] * sw, part[5] * sn
					local key = part[1] .. ":" .. math.floor(x + 0.5) .. ":" .. math.floor(y + 0.5)
					if not seen[key] and x < MAP_W + OTHER_REACH and y < MAP_H + OTHER_REACH and x + w > -OTHER_REACH
						and y + h > -OTHER_REACH then
						seen[key] = true
						count = count + 1
						local tile = self.otherTiles[count]
						if not tile then
							tile = self.canvas:CreateTexture(nil, "BACKGROUND")
							self.otherTiles[count] = tile
						end
						tile:SetTexture(part[1], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "TRILINEAR")
						tile:SetTexCoord(part[6], part[7], part[8], part[9], part[10], part[11], part[12], part[13])
						tile:SetDrawLayer("BACKGROUND", -7) -- under the level shown (sublevels 0 to 6)
						tile:SetDesaturated(true)
						tile:SetVertexColor(OTHER_LEVELS.grey, OTHER_LEVELS.grey, OTHER_LEVELS.grey, 1)
						tile:SetSize(w, h)
						tile:ClearAllPoints()
						tile:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", x, -y)
						tile:Show()
					end
				end
			end
		end
	end
	for i = count + 1, #self.otherTiles do
		self.otherTiles[i]:Hide()
	end
	self.otherLevels = count
end

-- The art of the shown floor: the map tiles of the classic maps (since 1.3.3 from the addon folder) or a drawn
-- picture (floor.image), or, where the player chose so (since 1.3.7 the default), the game's minimap pictures of the
-- floor instead. A floor without drawn art shows its minimap pictures whatever the setting (since 1.5.2 the first two
-- levels of Upper Blackrock Spire, whose art in the game is the lower part's).
function View:UpdateArt()
	local floor = self.floor
	local info = DR.Floors[floor]
	local hasArt = floor ~= nil and DR.FloorHasArt(floor)
	local minimapArt = floor ~= nil and DR.MinimapArt and DR.MinimapArt[floor]
	local minimap = minimapArt and (DR.db.gameMinimap or not hasArt) and minimapArt or nil
	local picture = hasArt and not minimap and info.image
	local tiles = hasArt and not minimap and not info.image
	-- What the game answers for each file the map draws (since 1.3.3, for the report in the gear menu, after green
	-- maps on Russian clients): true, false or nothing, counted as they come; own = the addon's tiles, game = the
	-- game's files (its tiles where the addon's are not known yet, its minimap pictures).
	local own, game = { yes = 0, no = 0, none = 0 }, { yes = 0, no = 0, none = 0 }
	local function tally(answers, answer)
		if answer == true then
			answers.yes = answers.yes + 1
		elseif answer == false then
			answers.no = answers.no + 1
		else
			answers.none = answers.none + 1
		end
		return answer
	end
	for i, tile in ipairs(self.tiles) do
		if tiles then
			local id = info.tiles[i]
			if tally(own, tile:SetTexture(TILE_PATH .. id, nil, nil, "TRILINEAR")) == false then
				tally(game, tile:SetTexture(id, nil, nil, "TRILINEAR"))
			end
			tile:Show()
		else
			tile:Hide()
		end
	end
	-- the addon's tiles new since the last start of the game: where the game has its own tiles they stand in unnoticed;
	-- on the clients without them (or where the game says so) the hint to restart, as for a new picture below
	local tilesNew = own.no > 0 and (WITHOUT_GAME_TILES[GetLocale()] or game.no > 0) and true or false
	-- A picture in the addon folder that is new since the last start of the game (an update with /reload only) is
	-- unknown to the game until it starts again and shows bright green. SetTexture tells (since 1.3.0, as
	-- DR.MediaReady for the window's pictures): then a hint instead, over the game's minimap pictures of the floor
	-- where there are some.
	local missing = false
	if picture then
		-- clear beyond the map's edges where it is turned (CLAMPTOBLACKADDITIVE; below it the texture is clear itself)
		missing = self.picture:SetTexture(ADDON_PATH .. picture.file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE",
			"TRILINEAR") == false
		if missing then
			picture, minimap = nil, minimapArt
		end
	end
	-- North up (since 1.3.5 the minimap pictures, since 1.3.7 the drawn map too, on every picture floor, so that both
	-- always line up): the same turn for
	-- both, so the switch between them keeps everything in place; the minimap pictures from DR.MinimapArtNorth, the
	-- drawn map turned through its texture coordinates (PlacePicture), the route and everything else with them (SetTurn)
	local turn = (minimap or picture) and northTurn(floor) or nil
	if turn and minimap then
		minimap = DR.MinimapArtNorth[floor]
	end
	self:SetTurn(turn)
	if picture then
		self:PlacePicture(picture, turn)
	end
	self.artMissing = missing
	self.newMap:SetShown(missing or tilesNew)
	self.newMapBack:SetShown(missing or tilesNew)
	self.picture:SetShown(picture and true or false)
	local mark = picture and turn and DR.MinimapArtNorth[floor].mark
	if mark then
		local right, bottom = picture.right or 1, picture.bottom or 1
		self.mark:SetTexture(ADDON_PATH .. picture.file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "TRILINEAR")
		self.mark:SetTexCoord(mark[1] * right, mark[3] * right, mark[2] * bottom, mark[4] * bottom)
		self.mark:SetSize((mark[3] - mark[1]) * MAP_W, (mark[4] - mark[2]) * MAP_H)
	end
	self.mark:SetShown(mark and true or false)
	-- { file, x, y, width, height, 8 texture coordinates, sublevel }: in pixels of the map, turned by the
	-- texture coordinates (a building at an angle leaves the rest of its box clear), higher building
	-- parts drawn over lower ones
	local count = minimap and #minimap or 0
	for i = 1, count do
		local part, tile = minimap[i], self.minimapTiles[i]
		if not tile then
			tile = self.canvas:CreateTexture(nil, "BACKGROUND")
			self.minimapTiles[i] = tile
		end
		tally(game, tile:SetTexture(part[1], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "TRILINEAR"))
		tile:SetTexCoord(part[6], part[7], part[8], part[9], part[10], part[11], part[12], part[13])
		tile:SetDrawLayer("BACKGROUND", part[14])
		tile:SetSize(part[4], part[5])
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", part[2], -part[3])
		tile:Show()
	end
	for i = count + 1, #self.minimapTiles do
		self.minimapTiles[i]:Hide()
	end
	self:UpdateOtherLevels(floor, count > 0 and minimap or nil)
	local credit = hasArt and not minimap and not missing and info.credit
	if credit then
		self.credit:SetText(L["Map: %s"]:format(credit))
	end
	self.credit:SetShown(credit and true or false)
	self.creditBack:SetShown(credit and true or false)
	self.message:SetShown(floor ~= nil and not hasArt and not minimap)
	-- for the report (since 1.3.3): which art the floor shows and the game's answers for its files; "gametiles" where
	-- tiles of the addon were not known yet and the game's stood in. No floor stays unknown (nil), not "none".
	if floor == nil then
		self.artSource = nil
	elseif count > 0 then
		self.artSource = "minimap"
	elseif picture then
		self.artSource = "picture"
	elseif tiles then
		self.artSource = own.no > 0 and "gametiles" or "tiles"
	else
		self.artSource = "none"
	end
	self:UpdateMapAlpha() -- also for minimap pictures new on this floor
	self.artAnswers = (self.artSource == "tiles" and own)
		or ((self.artSource == "gametiles" or self.artSource == "minimap") and game) or nil
	self.ownTilesRefused = tiles and own.no or nil
	self.tilesNew = tilesNew
	self:UpdateArtToggle()
end

function View:Refresh()
	-- the signs are made anew: the one whose tooltip is open shows it again at once, though the mouse rests (onEnter)
	if GameTooltip:IsShown() then self.mouseX = nil end
	self.route = self.key and DR:GetActiveRoute(self.key)
	self.questOpen = self.key ~= nil and DR.QuestGoals ~= nil and DR.QuestGoals:HasOpen(self.key)
	self.questData = self.key ~= nil and DR.QuestGoals ~= nil and DR.QuestGoals:Has(self.key) -- the "!" (Layout)
	self:ReleasePins()
	if self.route and self.floor then
		self:AddPins()
	end
	if self.floor then
		self:AddMapNotes()
	end
	-- since 1.6.0 the places of the quest goals (Quests.lua)
	if self.floor and self.questOpen and DR.db.showQuests ~= false then
		self:AddQuestPins()
	end
	self:UpdateExtent() -- what the map shows, before Layout fits it (since 1.3.5)
	self:Layout()
	self:UpdateRoom()
	self:UpdateMembers()
	self:UpdateGroup()
	self:UpdatePing()
	self:UpdateOwnMarker()
end

-- The own marker on its floor (since 1.3.2), not while it hangs on the mouse.
function View:UpdateOwnMarker()
	if self.dragOwn then return end
	local marker = DR:GetMarker(self.key)
	if marker and marker.floor == self.floor then
		self:PlacePin(self.own, marker.x, marker.y)
		self.own:Show()
	else
		self.own:Hide()
	end
	-- on the map turned north up a marker beyond its rectangle widens what the map shows (since 1.3.5)
	if self.turn and self:UpdateExtent() then
		self:Layout()
	end
end

-- The own marker let go after dragging: it stays where the mouse is (a click without moving keeps it in place).
function View:DropOwnMarker()
	local drag = self.dragOwn
	self.dragOwn = nil
	if drag and drag.u and self.key and self.floor then
		DR:SetMarker(self.key, self.floor, drag.u, drag.v)
	else
		self:UpdateOwnMarker()
	end
end

-- The "!" of the quest goals (since 1.6.0): quest yellow while they show, grey while hidden.
function View:UpdateQuestToggle()
	local toggle = self.questToggle
	if not toggle then return end
	local c = DR.db.showQuests == false and SWITCH_OFF or QUEST_COLOR
	toggle.Text:SetTextColor(c[1], c[2], c[3])
	self:PaintTools()
end

-- The map's buttons in the drawing of a style with a layout of its own (Looks.lua).
function View:PaintTools()
	local look = DR.Look()
	if look and self.artSwitch then DR.TryLook(look, "PaintTools", self) end
end

-- The padlock shut (shackle down, full gold) or open (shackle lifted, faint), since 1.3.2.
function View:UpdateLock()
	local lock = self.lock
	if not lock then return end
	local locked = DR.db.lockWindow == true
	local alpha = locked and 1 or 0.55
	lock.Shackle:ClearAllPoints()
	lock.Shackle:SetPoint("BOTTOM", lock.Body, "TOP", locked and 0 or 2, locked and -1 or 2)
	lock.Shackle:SetVertexColor(LOCK_COLOR[1], LOCK_COLOR[2], LOCK_COLOR[3], alpha)
	lock.Body:SetVertexColor(LOCK_COLOR[1], LOCK_COLOR[2], LOCK_COLOR[3], alpha)
	self:PaintTools()
end

-- The switch between minimap pictures and drawn map (since 1.3.4; since 1.3.7 "Minimap | Map" in the upper left corner
-- on every map size): only where the floor has minimap pictures (Data/Minimaps.lua leaves out the floors where they
-- show too little of the way, since 1.3.7), the word of what the map shows lit. Not while the minimap pictures only
-- stand in for a drawn picture the game does not know yet (artMissing): a click would change nothing before the restart.
-- The map pictures and the dark ground behind them at the strength of the setting (since 1.3.9); route, stops, glowing
-- rooms and signs keep theirs. Since 1.3.10 only on the small map (darylbepayne on CurseForge: the big map stays fully
-- usable outside dungeons; behind it lies the window's own ground anyway): in the window always full. The small map's
-- own ground follows in Window.lua (DR.SetBoxAlpha), which calls this again whenever the map changes windows.
function View:UpdateMapAlpha()
	local inWindow = DR.Window and DR.Window.GetFrame and self.frame:GetParent() == DR.Window:GetFrame()
	local a = inWindow and 1 or DR.MapAlpha()
	self.background:SetAlpha(a)
	self.picture:SetAlpha(a)
	self.mark:SetAlpha(a)
	for _, tile in ipairs(self.tiles) do
		tile:SetAlpha(a)
	end
	for _, tile in ipairs(self.minimapTiles) do
		tile:SetAlpha(a)
	end
	for _, tile in ipairs(self.otherTiles) do -- since 1.5.0 the other levels, fainter (View:UpdateOtherLevels)
		tile:SetAlpha(a * OTHER_LEVELS.alpha)
	end
end

function View:UpdateArtToggle()
	local switch = self.artSwitch
	if not switch then return end
	local floor = self.floor
	-- and only where there is drawn art to switch to (since 1.5.2, see UpdateArt)
	local available = floor ~= nil and DR.MinimapArt ~= nil and DR.MinimapArt[floor] ~= nil and DR.FloorHasArt(floor)
		and not self.artMissing
	switch:SetShown(available)
	local minimap = self.artSource == "minimap"
	for _, b in ipairs(switch.segments) do
		local on = (b.key == "minimap") == minimap
		local c = on and SWITCH_ON or SWITCH_OFF
		b.On:SetShown(on)
		b.Text:SetTextColor(c[1], c[2], c[3])
	end
	self:PaintTools()
end

-- The room's name in the lower left ends before the buttons in the lower right (since 1.3.4: with the switch to the
-- minimap pictures that row grew by one button, and on the small map a long name ran under it). A name that does not
-- fit is cut by the game with "...".
local STATUS_LEFT, STATUS_PAD, BUTTON_GAP, BUTTON_MARGIN = 14, 7, 4, 6

function View:FitStatus()
	local status, frame = self.status, self.frame
	if not status or not frame then return end
	if DR.Look() then return self:PlaceTools() end
	local right = BUTTON_MARGIN
	for _, button in ipairs({ self.locate, self.help, self.lock, self.questToggle, self.stopToggle }) do
		if button and button:IsShown() then
			right = right + button:GetWidth() + BUTTON_GAP
		end
	end
	local room = (frame:GetWidth() or 0) - STATUS_LEFT - STATUS_PAD - right
	status:SetWidth(0)
	if room > 0 and (status:GetStringWidth() or 0) > room then
		status:SetWidth(room)
	end
end

-- The others in the group ----------------------------------------------------------------------
-- Every addon in the group tells the room its player is in (Group.lua). Since 1.2.4 a setting of its own (showGroup,
-- off at first), and nothing over the map but a small number in each room someone is in (as far as the game names
-- rooms there), with a legend in the lower left corner: number, name, room (nothing over the
-- map, rather a legend). Where the rooms glow (showRoom) their rooms glow blue as well.

local LEGEND_LINES = 5              -- players in the legend, the others count as "+n"
local LEGEND_ELSEWHERE = "ff9aa3ad" -- a player on another floor or in a room the game does not name: no number here

local function createLabel(view)
	local label = CreateFrame("Frame", nil, view.canvas)
	label:SetSize(10, 10)
	label:SetFrameLevel(view.canvas:GetFrameLevel() + 18)
	label:EnableMouse(false)
	label.Text = DR.NewText(label, "GameFontHighlightSmall")
	label.Text:SetPoint("CENTER")
	label.Text:SetTextColor(MEMBER_COLOR[1], MEMBER_COLOR[2], MEMBER_COLOR[3])
	label.Back = label:CreateTexture(nil, "BACKGROUND")
	label.Back:SetPoint("TOPLEFT", label.Text, "TOPLEFT", -5, 3)
	label.Back:SetPoint("BOTTOMRIGHT", label.Text, "BOTTOMRIGHT", 5, -3)
	label.Back:SetColorTexture(0.05, 0.05, 0.06, 0.82)
	label:Hide()
	return label
end

-- Places the legend in the lower left corner, above the name of the player's room where that stands.
function View:PlaceLegend()
	local legend = self.legend
	if not legend then return end
	if DR.Look() then return self:PlaceTools() end
	legend:ClearAllPoints()
	if self.status:IsShown() then
		legend:SetPoint("BOTTOMLEFT", self.status, "TOPLEFT", 0, 11)
	else
		-- since 1.5.3 above the row of buttons in the lower right (crosshair, ?, padlock), where the room's name would
		-- stand: without the name (often now) a long line ran under the buttons (review of 02.12.2026)
		legend:SetPoint("BOTTOMLEFT", self.overlay, "BOTTOMLEFT", 14, 36)
	end
end

-- The legend: one line per player of the group in the shown dungeon, numbered as on the map; grey where this floor
-- shows no number for them.
function View:UpdateLegend(list)
	if #list == 0 then
		self.legend:Hide()
		self.legendBack:Hide()
		return
	end
	local lines = {}
	for i, m in ipairs(list) do
		if i > LEGEND_LINES then
			lines[#lines + 1] = "+" .. (#list - LEGEND_LINES)
			break
		end
		local line = L["%d %s: %s"]:format(i, m.name, m.room and DR.LocText(m.room, "name") or L["room unknown"])
		if not (m.room and self.floor and DR.Room:OnFloor(m.room, self.floor)) then
			line = "|c" .. LEGEND_ELSEWHERE .. line .. "|r"
		end
		lines[#lines + 1] = line
	end
	self.legend:SetText(table.concat(lines, "\n"))
	self.legend:Show()
	self.legendBack:Show()
	self:PlaceLegend()
end

function View:UpdateMembers()
	if not self.memberLines then return end
	self.numMemberLines = 0
	hideAll(self.memberLines)
	hideAll(self.memberLabels)
	local list = self.key and DR.db.showGroup and DR.Group:InDungeon(self.key) or {}
	self:UpdateLegend(list)
	if not self.floor then return end
	-- the numbers of the legend by room, on the shown floor
	local rooms, byRoom = {}, {}
	for i, m in ipairs(list) do
		if m.room and DR.Room:OnFloor(m.room, self.floor) then
			local entry = byRoom[m.room]
			if not entry then
				entry = { room = m.room, numbers = {} }
				byRoom[m.room] = entry
				rooms[#rooms + 1] = entry
			end
			table.insert(entry.numbers, i)
		end
	end
	for i, entry in ipairs(rooms) do
		if DR.db.showRoom then
			self.numMemberLines = glowRoom(self, self.memberLines, self.numMemberLines, entry.room, MEMBER_COLOR,
				MEMBER_ALPHA)
		end
		local u, v = DR.Room:Center(entry.room, self.floor)
		if u then
			local label = self.memberLabels[i]
			if not label then
				label = createLabel(self)
				self.memberLabels[i] = label
			end
			label.Text:SetText(table.concat(entry.numbers, ","))
			label:Show()
			self:PlacePin(label, u, v)
		end
	end
end

-- A stop someone showed to the group: a pulsing ring while it lasts.
function View:UpdatePing()
	if not self.ping then return end
	local shownStop = DR.Group:GetShownStop()
	if shownStop and shownStop.key == self.key and shownStop.floor == self.floor then
		self.ping.u, self.ping.v = shownStop.x, shownStop.y
		self.ping:Show()
		self:PlacePing()
	else
		self.ping:Hide()
	end
end

-- Where that stop lies outside the part of the map one sees (since 1.8.2 that may be close around the own arrow), the ring
-- waits at the edge on its side.
function View:PlacePing()
	local ping, s = self.ping, self.scale
	self:PlacePinAt(ping, ping.u, ping.v)
	if self.zoom <= 1 or not self.px then return end
	local x, y = self:ToCanvas(ping.u, ping.v)
	local ex = DR.Clamp(self.px + x * s, PING_EDGE, self.frame:GetWidth() - PING_EDGE)
	local ey = DR.Clamp(self.py + y * s, PING_EDGE, self.frame:GetHeight() - PING_EDGE)
	ping:ClearAllPoints()
	ping:SetPoint("CENTER", self.canvas, "TOPLEFT", ex - self.px, self.py - ey)
end

function View:RequestRedraw()
	if self.redrawPending then return end
	self.redrawPending = true
	C_Timer.After(0, function()
		View.redrawPending = nil
		View:DrawLines()
	end)
end

-- Lines ---------------------------------------------------------------------------------------

function View:ReleaseLines()
	for i = 1, self.numLines do
		self.lines[i]:Hide()
	end
	self.numLines = 0
	for i = 1, self.numDots do
		self.dots[i]:Hide()
	end
	self.numDots = 0
	self.startPin:Hide() -- the sign at the start belongs to the line (View:PlaceStart)
end

function View:Segment(subLevel, x1, y1, x2, y2, thickness, r, g, b, a)
	self.numLines = self.numLines + 1
	local line = self.lines[self.numLines]
	if not line then
		line = self.layer:CreateLine(nil, "ARTWORK")
		self.lines[self.numLines] = line
	end
	line:SetDrawLayer("ARTWORK", subLevel)
	line:SetStartPoint("TOPLEFT", self.layer, x1, -y1)
	line:SetEndPoint("TOPLEFT", self.layer, x2, -y2)
	line:SetThickness(thickness)
	line:SetColorTexture(r, g, b, a or 1)
	line:Show()
	return line
end

function View:Dot(x, y, size, r, g, b, a)
	self.numDots = self.numDots + 1
	local dot = self.dots[self.numDots]
	if not dot then
		dot = self.layer:CreateTexture(nil, "OVERLAY")
		dot:SetTexture(MEDIA .. "circle")
		self.dots[self.numDots] = dot
	end
	dot:ClearAllPoints()
	dot:SetPoint("CENTER", self.layer, "TOPLEFT", x, -y)
	dot:SetSize(size, size)
	dot:SetVertexColor(r, g, b, a or 1)
	dot:Show()
	return dot
end

local function toCanvas(view, pts)
	local xs, ys = {}, {}
	for i = 1, #pts / 2 do
		xs[i], ys[i] = view:ToCanvas(pts[2 * i - 1], pts[2 * i])
	end
	return xs, ys
end

-- The lengths along a main path in pixels of the drawn map (map coordinates times MAP_W and MAP_H): cum[i] up to
-- point i, and the share of the route per pixel (positions along the path run from path.t0 to path.t1).
local function mapLengths(path)
	local pts, cum = path.pts, { 0 }
	local n = #pts / 2
	for i = 2, n do
		local dx, dy = (pts[2 * i - 1] - pts[2 * i - 3]) * MAP_W, (pts[2 * i] - pts[2 * i - 2]) * MAP_H
		cum[i] = cum[i - 1] + math.sqrt(dx * dx + dy * dy)
	end
	return cum, ((path.t1 or 1) - (path.t0 or 0)) / (cum[n] > 0 and cum[n] or 1)
end

-- Where the main line reaches a stop (since 1.3.12): the route position of the first pass near it. Every piece of the
-- main paths on the stop's floor, in route order, with its point closest to the stop; the pieces within WALK_SLACK of
-- the closest one make up the passes, and the first pass counts with its closest point (a corridor walked in and out
-- again counts where the stop was reached, a room crossed twice where the route first came by). nil when the main
-- line stays farther than WALK_REACH from the stop (a stop off the line, or only on other floors).
local function stopReach(route, stop)
	local px, py = stop.x * MAP_W, stop.y * MAP_H
	local passes, closest = {}, nil
	for _, path in ipairs(route.paths) do
		local pts = path.pts
		if path.kind == "main" and path.t0 and path.t1 and #pts >= 4 and DR.OnFloor(stop, path.floor) then
			local cum, span = mapLengths(path)
			for i = 2, #pts / 2 do
				local ax, ay = pts[2 * i - 3] * MAP_W, pts[2 * i - 2] * MAP_H
				local dx, dy = pts[2 * i - 1] * MAP_W - ax, pts[2 * i] * MAP_H - ay
				local len2 = dx * dx + dy * dy
				local f = len2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2)) or 0
				local d = math.sqrt((ax + dx * f - px) ^ 2 + (ay + dy * f - py) ^ 2)
				passes[#passes + 1] = { t = path.t0 + (cum[i - 1] + f * (cum[i] - cum[i - 1])) * span, d = d }
				if not closest or d < closest then closest = d end
			end
		end
	end
	if not closest or closest > WALK_REACH then return nil end
	local best
	for _, pass in ipairs(passes) do
		if pass.d <= closest + WALK_SLACK then
			if not best or pass.d < best.d then best = pass end
		elseif best then
			break -- the first pass is over
		end
	end
	return best.t
end

-- How far the run has come along the main line (since 1.3.12, option "Fade the route up to the last stop ticked off",
-- a wish on CurseForge: "after a boss is marked, make the previous route to him transparent"): the route position of
-- the furthest ticked-off stop that the line reaches (stopReach); nil when there is none. With a wing (path.wing, wings in
-- any order) the stops of other wings do not count: one wing done leaves the others in full.
function DR:GetWalkedT(key, route, wing)
	if not key or not route or not route.paths then return nil end
	local walked
	for i, stop in ipairs(route.stops or {}) do
		if stop.x and stop.y and (not wing or not stop.wing or stop.wing == wing) and self:IsStopDone(key, route, i) then
			local t = stopReach(route, stop)
			if t and (not walked or t > walked) then walked = t end
		end
	end
	return walked
end

-- k is the canvas scale: widths are given in screen units and divided by it, so lines keep their
-- width on screen while zooming. walked (since 1.3.12): the route position up to which the line is drawn faint
-- (DR:GetWalkedT), or nil.
function View:DrawMainPath(path, k, walked)
	local xs, ys = toCanvas(self, path.pts)
	local n = #xs
	if n < 2 then return end
	local width = (DR.db.lineWidth or 3) / k
	local casing = width + 3 / k
	local cum = { 0 }
	for i = 2, n do
		local dx, dy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
		cum[i] = cum[i - 1] + math.sqrt(dx * dx + dy * dy)
	end
	local total = cum[n] > 0 and cum[n] or 1
	local t0, t1 = path.t0 or 0, path.t1 or 1
	-- the walked part: measured along the drawn map like stopReach; a piece that crosses its end is cut there, at the
	-- same share of the piece on the canvas. cut[i] is the share of the piece from point i - 1 to i that is walked.
	local cut
	if walked and walked > t0 then
		cut = {}
		local mcum, span = mapLengths(path)
		for i = 2, n do
			local ta, tb = t0 + mcum[i - 1] * span, t0 + mcum[i] * span
			cut[i] = tb <= walked and 1 or ta >= walked and 0 or (walked - ta) / (tb - ta)
		end
	end
	-- a piece in two parts: the walked one faint at sublevel faintSub (under the rest), then the rest
	local function piece(i, sub, faintSub, thick, r, g, b, a)
		local share = cut and cut[i] or 0
		local x1, y1, x2, y2 = xs[i - 1], ys[i - 1], xs[i], ys[i]
		if share > 0 then
			local mx, my = x1 + (x2 - x1) * share, y1 + (y2 - y1) * share
			self:Segment(faintSub, x1, y1, mx, my, thick, r, g, b, a * WALKED_ALPHA)
			x1, y1 = mx, my
		end
		if share < 1 then
			self:Segment(sub, x1, y1, x2, y2, thick, r, g, b, a)
		end
	end
	for i = 2, n do
		piece(i, -6, -8, casing, unpack(CASING_COLOR))
	end
	local fixed = DR.LineColor()
	for i = 2, n do
		local r, g, b
		if fixed then
			r, g, b = fixed[1], fixed[2], fixed[3]
		else
			r, g, b = gradient(t0 + (t1 - t0) * ((cum[i - 1] + cum[i]) * 0.5 / total))
		end
		piece(i, 0, -7, width, r, g, b, 1)
	end
	-- the arrows (since 1.3.8 bigger and in two tones, so they stand out more
	-- clearly): a light chevron with a dark edge, wider than the line with its edge, so it stands out on every line colour
	-- and map picture. Each arm runs half its width past the tip, so the two arms (nearly at right angles) meet in a point.
	if DR.db.showArrows then
		local w = DR.db.lineWidth or 3
		local spacing, size = 80 / k, (w + 4) / k
		local thick, edge = math.max(2.5, w * 0.7) / k, 1 / k
		local tip = thick / 2
		local s = spacing * 0.6
		local i = 2
		while s < cum[n] - 8 / k do
			while cum[i] < s do
				i = i + 1
			end
			local seg = cum[i] - cum[i - 1]
			local u = seg > 0 and (s - cum[i - 1]) / seg or 0
			local mx = xs[i - 1] + (xs[i] - xs[i - 1]) * u
			local my = ys[i - 1] + (ys[i] - ys[i - 1]) * u
			local angle = math.atan2(ys[i] - ys[i - 1], xs[i] - xs[i - 1])
			-- on the walked part faint and under the line that is still to come (since 1.3.12)
			local faint = cut and u < cut[i]
			local a = faint and WALKED_ALPHA or 1
			for side = -1, 1, 2 do
				-- (cx, cy) runs along the arm towards the tip
				local cx, cy = math.cos(angle + side * 0.75), math.sin(angle + side * 0.75)
				self:Segment(faint and -4 or 3, mx - cx * (size + edge), my - cy * (size + edge), mx + cx * (tip + edge),
					my + cy * (tip + edge), thick + 2 * edge, ARROW_COLOR[1], ARROW_COLOR[2], ARROW_COLOR[3], a)
				self:Segment(faint and -3 or 4, mx - cx * size, my - cy * size, mx + cx * tip, my + cy * tip, thick,
					ARROW_FILL[1], ARROW_FILL[2], ARROW_FILL[3], a)
			end
			s = s + spacing
		end
	end
	return xs, ys
end

-- The main path the route starts with on this floor: its first one, or a copy of it on a twin floor (a main path whose
-- colour starts anew at 0, see collectLinks).
local function routeStart(route, floor)
	local first = true
	for _, path in ipairs(route.paths) do
		if path.kind == "main" and #path.pts >= 4 then
			if path.floor == floor and (first or path.t0 == 0) then
				return path
			end
			first = false
		end
	end
end

-- Where the line (canvas coordinates) first gets as far as r from its start: on the piece that leaves the circle, or
-- its last point when it stays inside.
local function reachOut(xs, ys, r)
	for i = 2, #xs do
		local ox, oy = xs[i] - xs[1], ys[i] - ys[1]
		if ox * ox + oy * oy >= r * r then
			-- |a + t * d| = r on the piece from point i - 1 (inside) to point i (outside)
			local ax, ay = xs[i - 1] - xs[1], ys[i - 1] - ys[1]
			local dx, dy = xs[i] - xs[i - 1], ys[i] - ys[i - 1]
			local a, b, c = dx * dx + dy * dy, ax * dx + ay * dy, ax * ax + ay * ay - r * r
			local t = (math.sqrt(math.max(0, b * b - a * c)) - b) / a
			return xs[i - 1] + dx * t, ys[i - 1] + dy * t
		end
	end
	return xs[#xs], ys[#ys]
end

-- The sign at the start of the route (since 1.3.8): in the colour of the line where it begins, the arrow inside pointing
-- the way the line runs as it leaves the sign: from where it crosses the edge of the sign to where it is a sign's
-- radius further out (in canvas coordinates, so also on the map turned north up). A bend under the sign and the small
-- zigzags of traced lines do not turn it. walked: the start lies on the faint, walked part (since 1.3.12).
function View:PlaceStart(path, xs, ys, k, walked)
	local pin = self.startPin
	pin:SetAlpha(walked and WALKED_SIGN or 1)
	local fixed = DR.LineColor()
	local r, g, b
	if fixed then
		r, g, b = fixed[1], fixed[2], fixed[3]
	else
		r, g, b = gradient(path.t0 or 0)
	end
	pin.Fill:SetVertexColor(r, g, b, 1)
	pin.Glow:SetVertexColor(r, g, b, 0.45)
	local reach = START_SIZE / 2 / k
	local x1, y1 = reachOut(xs, ys, reach)
	local x2, y2 = reachOut(xs, ys, 2 * reach)
	local dx, dy = x2 - x1, y2 - y1
	if dx == 0 and dy == 0 then -- a line that ends under the sign or right at its edge
		dx, dy = xs[#xs] - xs[1], ys[#ys] - ys[1]
	end
	local moves = dx ~= 0 or dy ~= 0
	if moves then
		-- in the pin y runs up, on the canvas down; the tip 3 ahead of the middle, so the chevron sits in the middle.
		-- Each arm runs half its width (1.5) past the tip, as on the line.
		local angle = math.atan2(-dy, dx)
		local tx, ty = math.cos(angle) * 3, math.sin(angle) * 3
		for i, side in ipairs({ -1, 1 }) do
			local cx, cy = math.cos(angle + side * 0.75), math.sin(angle + side * 0.75)
			pin.Arms[i]:SetStartPoint("CENTER", pin, tx - cx * 8, ty - cy * 8)
			pin.Arms[i]:SetEndPoint("CENTER", pin, tx + cx * 1.5, ty + cy * 1.5)
		end
	end
	for _, arm in ipairs(pin.Arms) do
		arm:SetShown(moves)
	end
	pin:Show()
	self:PlacePin(pin, path.pts[1], path.pts[2])
end

function View:DrawSidePath(path, k)
	local xs, ys = toCanvas(self, path.pts)
	local n = #xs
	if n < 2 then return end
	local width = math.max(2, (DR.db.lineWidth or 3) - 1) / k
	local casing = width + 3 / k
	local dash, gap = 7 / k, 5 / k
	-- whitish grey beside the gradient, in the colour of the main path where the player chose one (since 1.3.0)
	local color = DR.LineColor() or SIDE_COLOR
	for i = 2, n do
		self:Segment(-6, xs[i - 1], ys[i - 1], xs[i], ys[i], casing, CASING_COLOR[1], CASING_COLOR[2], CASING_COLOR[3], 0.55)
	end
	local phase, drawing = dash, true
	for i = 2, n do
		local x1, y1, x2, y2 = xs[i - 1], ys[i - 1], xs[i], ys[i]
		local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
		local pos = 0
		while pos < len do
			local step = math.min(phase, len - pos)
			if drawing then
				local a, b = pos / len, (pos + step) / len
				self:Segment(0, x1 + (x2 - x1) * a, y1 + (y2 - y1) * a, x1 + (x2 - x1) * b, y1 + (y2 - y1) * b,
					width, color[1], color[2], color[3], 1)
			end
			pos = pos + step
			phase = phase - step
			if phase <= 0 then
				drawing = not drawing
				phase = drawing and dash or gap
			end
		end
	end
	return xs, ys
end

function View:DrawLines()
	self:ReleaseLines()
	local route, floor = self.route, self.floor
	if not route or not floor then return end
	local k = self.scale
	if not k or k <= 0 then return end
	local editingRoute = DR.Editor:IsEditing(self.key, route)
	-- no sign at the start while the route is edited: it would cover the first point
	local start = not editingRoute and routeStart(route, floor)
	-- the route up to the last stop ticked off faint (since 1.3.12, an option), not while it is edited
	local fade = DR.db.fadeWalked and not editingRoute
	for index, path in ipairs(route.paths) do
		if path.floor == floor then
			local xs, ys
			if path.kind == "main" then
				local walked = fade and DR:GetWalkedT(self.key, route, path.wing) or nil
				xs, ys = self:DrawMainPath(path, k, walked)
				if path == start and xs then
					self:PlaceStart(path, xs, ys, k, walked ~= nil and walked > (path.t0 or 0))
				end
			else
				xs, ys = self:DrawSidePath(path, k)
			end
			if editingRoute and xs then
				local active = DR.Editor:IsActivePath(index)
				for i = 1, #xs do
					local size = (active and i == #xs) and 9 / k or 5 / k
					self:Dot(xs[i], ys[i], size, unpack(EDIT_DOT_COLOR))
				end
			end
		end
	end
	-- editing on the map turned north up (since 1.3.5): a thin line along the edge of the drawn map. Route points go
	-- only inside it (they are kept in the drawn map's coordinates), while the north-up map can show more around it.
	if editingRoute and self.turn then
		local xs, ys = {}, {}
		for i, corner in ipairs({ { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, 1 } }) do
			xs[i], ys[i] = self:ToCanvas(corner[1], corner[2])
		end
		for i = 1, 4 do
			local j = i % 4 + 1
			self:Segment(-2, xs[i], ys[i], xs[j], ys[j], 1.5 / k, unpack(EDGE_COLOR))
		end
	end
end

-- Pins ----------------------------------------------------------------------------------------

-- A pin at a point in the drawn map's coordinates (kept in pin.u, pin.v; drawn turned where the map is north up).
-- A pin at u, v of the shown floor; PlacePin also notes u, v as its place (the own arrow draws itself at a place of
-- its glide, View:GlidePlayer, while its u, v stay the place found).
function View:PlacePinAt(pin, u, v)
	local s = self.scale
	local x, y = self:ToCanvas(u, v)
	pin:SetScale(1 / s)
	pin:ClearAllPoints()
	pin:SetPoint("CENTER", self.canvas, "TOPLEFT", x * s, -y * s)
end

function View:PlacePin(pin, u, v)
	pin.u, pin.v = u, v
	self:PlacePinAt(pin, u, v)
end

local function eachPin(view, fn)
	for i = 1, view.numStops do fn(view.stopPins[i]) end
	for i = 1, view.numNotes do fn(view.notePins[i]) end
	for i = 1, view.numLinks do fn(view.linkPins[i]) end
	for i = 1, view.numQuests do fn(view.questPins[i]) end
end

function View:PlaceAllPins()
	eachPin(self, function(pin) self:PlacePin(pin, pin.u, pin.v) end)
	local player = self.player
	if player:IsShown() and player.u then
		self:PlacePinAt(player, player.du or player.u, player.dv or player.v)
	end
	for _, dot in ipairs(self.party) do
		if dot:IsShown() and dot.u then
			self:PlacePin(dot, dot.u, dot.v)
		end
	end
	for _, dot in ipairs(self.remoteParty or {}) do
		if dot:IsShown() and dot.u then self:PlacePinAt(dot, dot.du or dot.u, dot.dv or dot.v) end
	end
	for _, label in ipairs(self.memberLabels or {}) do
		if label:IsShown() and label.u then
			self:PlacePin(label, label.u, label.v)
		end
	end
	if self.ping and self.ping:IsShown() and self.ping.u then
		self:PlacePing()
	end
	if self.own and self.own:IsShown() and self.own.u then
		self:PlacePin(self.own, self.own.u, self.own.v)
	end
	-- the sign at the start keeps its size while zooming; DrawLines turns it again a moment later
	if self.startPin:IsShown() and self.startPin.u then
		self:PlacePin(self.startPin, self.startPin.u, self.startPin.v)
	end
end

-- Whether a stop or note is being dragged in the editor (Editor:StartDrag), since 1.6.0: the quest log changes without
-- the player, and drawing the pins again would drop it (Window.lua, QUESTS_CHANGED).
function View:IsDragging()
	for _, list in ipairs({ self.stopPins, self.notePins }) do
		for _, pin in ipairs(list) do
			if pin.dragging then return true end
		end
	end
	return false
end

function View:ReleasePins()
	-- "dragged" stays: the click that ends a drag arrives after the pins were drawn again
	eachPin(self, function(pin)
		pin:Hide()
		pin:SetScript("OnUpdate", nil)
		pin.dragging = nil
	end)
	self.numStops, self.numNotes, self.numLinks, self.numQuests = 0, 0, 0, 0
end

local function acquire(view, list, countKey, create)
	view[countKey] = view[countKey] + 1
	local pin = list[view[countKey]]
	if not pin then
		pin = create(view)
		list[view[countKey]] = pin
	end
	pin:Show()
	return pin
end

function View:AddPins()
	local key, route, floor = self.key, self.route, self.floor
	local labels = DR:GetStopLabels(route)
	local nextIndex = DR:GetNextStopIndex(key, route)
	local dungeon = DR:GetDungeon(key)
	local instanceID = dungeon and dungeon.instanceID
	local quests = DR.db.showQuests ~= false and self.questOpen and DR.QuestGoals -- since 1.6.0
	for i, stop in ipairs(route.stops) do
		if DR.OnFloor(stop, floor) then
			local pin = acquire(self, self.stopPins, "numStops", createStopPin)
			pin.route, pin.index, pin.stop = route, i, stop
			pin.guide = DR.GuidePage ~= nil and DR.Guide:KeyOf(stop) ~= nil -- nil: the files of 1.8.0 come with a restart
			local style = KIND_STYLE[stop.kind] or KIND_STYLE.boss
			local done = DR:IsStopDone(key, route, i)
			local picture = showBossPicture(pin, bossDisplay(instanceID, stop))
			layoutStopPin(pin, picture)
			pin.Portrait:SetDesaturated(done)
			pin.Label:SetText(labels[i])
			pin.Label:SetTextColor(style.text[1], style.text[2], style.text[3])
			pin.Ring:SetVertexColor(style.ring[1], style.ring[2], style.ring[3])
			pin.BadgeRing:SetVertexColor(style.ring[1], style.ring[2], style.ring[3])
			pin.Fill:SetVertexColor(0.06, 0.05, 0.04, 0.92)
			pin.Check:SetShown(done)
			pin:SetAlpha(done and 0.55 or 1)
			pin.isNext = i == nextIndex and not done
			pin.Glow:SetVertexColor(1, 0.85, 0.4, 0.55)
			pin.Glow:SetShown(pin.isNext)
			pin.questGoals = quests and quests:AtStop(key, stop) or nil
			DR.PaintQuestMark(pin.Quest, pin.questGoals, 7)
			pin.QuestEdge:SetShown(pin.questGoals ~= nil)
			self:PlacePin(pin, stop.x, stop.y)
		end
	end
	for i, note in ipairs(route.notes) do
		if DR.OnFloor(note, floor) then
			local pin = acquire(self, self.notePins, "numNotes", createNotePin)
			pin.route, pin.index, pin.note = route, i, note
			self:PlacePin(pin, note.x, note.y)
		end
	end
	for _, link in ipairs(collectLinks(route)) do
		if link.floor == floor and DR:GetDungeonForFloor(link.to) == DR:GetDungeon(key) then
			local pin = acquire(self, self.linkPins, "numLinks", createLinkPin)
			pin.link = link
			if link.label and link.label ~= "" then
				pin.Label:SetText(link.label)
			else
				pin.Label:SetText(link.forward and ">" or "<")
			end
			self:PlacePin(pin, link.x, link.y)
		end
	end
end

-- The places of the open quest goals on this floor (since 1.6.0, Quests.lua): a dot each, smaller on a narrow map.
function View:AddQuestPins()
	for _, place in ipairs(DR.QuestGoals:Places(self.key, self.floor, self.route)) do
		local pin = acquire(self, self.questPins, "numQuests", createQuestPin)
		pin.goals, pin.boss = place.goals, place.boss
		DR.PaintQuestMark(pin.Fill, place.goals, 1)
		self:PlacePin(pin, place.u, place.v)
	end
	self.questDot = nil -- the dots just placed get their size
	self:SizeQuestPins()
end

-- The size of the quest dots for the map's width; Layout asks again, as the window can be dragged wider or narrower,
-- and the dots change only when the size changes.
function View:SizeQuestPins()
	local size = (self.frame:GetWidth() or 0) >= QUEST_WIDE and QUEST_DOT or QUEST_DOT_SMALL
	if size == self.questDot then return end
	self.questDot = size
	local inset = size >= QUEST_DOT and 2 or 1.5
	for i = 1, self.numQuests do
		local pin = self.questPins[i]
		pin:SetSize(size, size)
		pin.Fill:ClearAllPoints()
		pin.Fill:SetPoint("TOPLEFT", inset, -inset)
		pin.Fill:SetPoint("BOTTOMRIGHT", -inset, inset)
	end
end

-- Remarks on the drawn map art (DR.MapNotes in Data/DefaultRoutes.lua), the same for every route: a
-- skull of a later version of the dungeon where WoW: Forever has no boss, a part of a cave the art
-- leaves out. The game's minimap pictures have neither, so the remarks stay off there. Not part of a
-- route, so the editor leaves them alone.
function View:AddMapNotes()
	local floor = self.floor
	-- nor where the drawn picture is missing (since 1.3.0, UpdateArt)
	if self.artMissing or (DR.db.gameMinimap and DR.MinimapArt and DR.MinimapArt[floor]) then
		return
	end
	for _, note in ipairs(DR.MapNotes and DR.MapNotes[floor] or {}) do
		local pin = acquire(self, self.notePins, "numNotes", createNotePin)
		pin.route, pin.index, pin.note = nil, nil, note
		self:PlacePin(pin, note.x, note.y)
	end
end

function View:HighlightStop(index)
	for i = 1, self.numStops do
		local pin = self.stopPins[i]
		if pin.index == index then
			pin.Glow:SetVertexColor(1, 1, 1, 0.8)
			pin.Glow:Show()
		else
			pin.Glow:SetVertexColor(1, 0.85, 0.4, 0.55)
			pin.Glow:SetShown(pin.isNext)
		end
	end
end

-- Own position and group ----------------------------------------------------------------------
-- Native positions stay in self.party. Received dungeon positions have their own pin pool: they
-- also work with the own locator off, but only while "Show your group on the map" is on.

function View:UpdateRemoteMembers()
	if not self.remoteParty then return end
	local members = self.remoteMembers or {}
	self.remoteMembers = members
	for i = #members, 1, -1 do members[i] = nil end
	if self.key == DR.currentKey and self.floor and DR.db.showGroup then
		local list = DR.Group:PositionsOnFloor(self.key, self.floor)
		for i, member in ipairs(list) do members[i] = member end
	end
	for i, member in ipairs(members) do
		local dot = self.remoteParty[i]
		if not dot then
			dot = createRemoteMember(self)
			self.remoteParty[i] = dot
		end
		local changed = dot.player ~= member.player or dot.floor ~= self.floor
		local jump = changed or not dot:IsShown() or not dot.du
			or math.abs(member.u - dot.du) + math.abs(member.v - dot.dv) > GLIDE_JUMP
		dot.member, dot.player, dot.floor = member, member.player, self.floor
		dot.u, dot.v = member.u, member.v
		dot:SetAlpha(member.alpha)
		dot.Dot:SetVertexColor(member.r, member.g, member.b, 1)
		local angle
		if member.hu and member.hv then
			local x1, y1 = self:ToCanvas(member.u, member.v)
			local x2, y2 = self:ToCanvas(member.u + member.hu, member.v + member.hv)
			if (x2 - x1) ^ 2 + (y2 - y1) ^ 2 > 1e-12 then
				angle = math.atan2(-(x2 - x1), -(y2 - y1))
			end
		end
		dot.angle = angle
		dot.Arrow:SetShown(angle ~= nil)
		if angle then
			dot.Arrow:SetVertexColor(member.r, member.g, member.b, 1)
			if changed or not dot.da then
				dot.da = angle
				dot.Arrow:SetRotation(angle)
			end
		else
			dot.da = nil
		end
		dot:Show()
		if jump then
			dot.du, dot.dv = member.u, member.v
			self:PlacePinAt(dot, dot.du, dot.dv)
		end
	end
	for i = #members + 1, #self.remoteParty do
		local dot = self.remoteParty[i]
		dot:Hide()
		dot.member, dot.player, dot.du, dot.da = nil, nil, nil, nil
	end
end

function View:HideGroup()
	self.player:Hide()
	self.player.du, self.player.da = nil, nil -- shown again, it starts at its place (no glide from an old one)
	for _, dot in ipairs(self.party) do
		dot:Hide()
	end
	for _, dot in ipairs(self.remoteParty or {}) do
		dot:Hide()
		dot.member, dot.player, dot.du, dot.da = nil, nil, nil, nil
	end
	self:SyncRoomName()
end

-- Since 1.5.3 the room's name stands while the map shows no arrow of the player (UpdateRoom): when the arrow comes or
-- goes, the name follows; since 1.5.5 also when a fight that pauses the own position starts or ends.
function View:SyncRoomName()
	if self.player:IsShown() ~= self.roomNameArrow or self:FightPause() ~= self.roomNameFight then self:UpdateRoom() end
end

function View:UpdateGroup()
	self:UpdateStopToggle()
	local inside = self.key ~= nil and self.key == DR.currentKey
	-- the crosshair inside every dungeon the addon knows, also while the map shows another one: a click finds
	-- the dungeon again (for a player who loaded the addon inside and sees the wrong one)
	self.locate:SetShown(inside or DR:InKnownInstance())
	self:PlaceHelp()
	self:FitStatus() -- the crosshair takes room from the room's name (since 1.3.4)
	if not inside or not DR.db.showPlayer then
		self:HideGroup()
		return
	end
	local _, floor, u, v = DR:LocatePlayer(self.floor)
	if not floor then
		self.player:Hide()
		self.player.du, self.player.da = nil, nil
		self:UpdateRemoteMembers()
		self:SyncRoomName()
		return
	end
	if floor ~= self.floor then
		if DR.Window:IsFollowing() then
			DR.Window:SelectFloor(floor)
			return
		end
		self.player:Hide()
		self.player.du, self.player.da = nil, nil
	else
		local player = self.player
		-- the facing the game gives; inside dungeons it gives none, there the way the player last walked turns the arrow
		-- (since 1.4.2, Locator.lua); without either a dot with a ring
		local angle = DR:GetPlayerFacing() or self:HeadingAngle(u, v)
		local wasArrow = player:IsShown() and player.Arrow:IsShown()
		player.Arrow:SetShown(angle ~= nil)
		player.Dot:SetShown(angle == nil)
		player.Ring:SetShown(angle == nil)
		-- since 1.5.3 this sets where the arrow goes; View:GlidePlayer draws it there frame by frame. Newly shown, on
		-- another floor than drawn or after a jump it stands there at once.
		player.angle = angle
		if angle and (not wasArrow or not player.da) then
			player.da = angle
			player.Arrow:SetRotation(angle)
		end
		-- the place the locator kept from before a fight (since 1.4.0) or from before moving (since 1.4.1) is drawn
		-- faint (Locator.lua)
		player:SetAlpha(DR.Locator and DR.Locator:Held() and HELD_ALPHA or 1)
		local jump = not player:IsShown() or not player.du or player.dfloor ~= self.floor
			or math.abs(u - player.du) + math.abs(v - player.dv) > GLIDE_JUMP
		player.u, player.v = u, v
		player:Show()
		if jump then
			player.du, player.dv, player.dfloor = u, v, self.floor
			self:PlacePinAt(player, u, v)
			self.keep = nil -- the map glides there (KeepPlayer)
		end
	end
	local members = DR:GroupOnFloor(self.floor)
	for i, member in ipairs(members) do
		local dot = self.party[i]
		if not dot then
			dot = createMarker(self, 18, 19)
			self.party[i] = dot
		end
		dot.Dot:SetVertexColor(member.r, member.g, member.b, 1)
		dot:Show()
		self:PlacePin(dot, member.u, member.v)
	end
	for i = #members + 1, #self.party do
		self.party[i]:Hide()
	end
	self:UpdateRemoteMembers()
	self:SyncRoomName()
end

local function wrapAngle(a)
	while a > math.pi do a = a - 2 * math.pi end
	while a < -math.pi do a = a + 2 * math.pi end
	return a
end

-- One step of a damped spring, the way the camera of a game follows its hero (since 1.8.2, for the map under the own arrow):
-- from the place at with the speed towards the goal, neither with a jerk when that moves on nor past it when it stops; time
-- says how far it stays behind. Returns the new place and speed.
local function follow(at, speed, goal, time, elapsed)
	local w = 2 / time
	local fade = math.exp(-w * elapsed)
	local away = at - goal
	local pull = (speed + w * away) * elapsed
	return goal + (away + pull) * fade, (speed - w * pull) * fade
end

-- Since 1.5.3, every frame: the drawn arrow closes part of the way to the place UpdateGroup set (GLIDE, since 1.8.2 as a
-- spring while the map lies under it: KEEP) and of the turn (GLIDE_TURN). The turn follows the view every frame, as the
-- locator reads it every frame (Locator.lua); only the arrow moves, nothing else of the map is drawn anew.
function View:GlidePlayer(elapsed)
	local player = self.player
	if not player.du or not player.u or not player:IsShown() or elapsed <= 0 then return end
	-- a new place of the locator becomes the arrow's goal at once, not only at the next UpdateGroup, as OneForAll sets its
	-- arrow with each new place (OneForAll © Smoergi). Only where the place belongs to the shown floor; for another one
	-- UpdateGroup decides in the next frame (it changes the floor or hides the arrow).
	local fixT = DR.Locator and DR.Locator.FixTime and DR.Locator:FixTime()
	if fixT and fixT ~= player.fixT then
		player.fixT = fixT
		local x, y = DR:GetUnitWorldPosition("player")
		local floor, nu, nv
		if x then floor, nu, nv = DR:PlayerFloor(self.key, x, y, self.floor) end
		if floor == self.floor and nu then
			player.u, player.v = nu, nv
			if math.abs(nu - player.du) + math.abs(nv - player.dv) > GLIDE_JUMP then
				player.du, player.dv = nu, nv
				self:PlacePinAt(player, nu, nv)
				self.keep = nil
			end
		else
			self.elapsed = UPDATE_INTERVAL
		end
	end
	local u, v, keep = player.u, player.v, self.keep
	if player.du == u and player.dv == v then
		player.rests = true
	else
		local du, dv, rests
		if keep then
			-- while the player stands, the place only wavers around the drawn arrow (Rests): then that just comes to a stop
			rests = self:Rests(u, v)
			du, keep.su = follow(player.du, keep.su, rests and player.du or u, KEEP, elapsed)
			dv, keep.sv = follow(player.dv, keep.sv, rests and player.dv or v, KEEP, elapsed)
		else
			local k = 1 - math.exp(-elapsed / GLIDE)
			du, dv = player.du + (u - player.du) * k, player.dv + (v - player.dv) * k
		end
		if not rests and math.abs(u - du) + math.abs(v - dv) < 2e-4 then -- about a fifth of a pixel: there
			du, dv = u, v
			if keep then keep.su, keep.sv = 0, 0 end
		end
		player.du, player.dv = du, dv
		self:PlacePinAt(player, du, dv)
	end
	if not player.Arrow:IsShown() then return end
	local angle = DR:GetPlayerFacing() or self:HeadingAngle(u, v)
	if angle then player.angle = angle end
	local target, drawn = player.angle, player.da
	if not target or not drawn then return end
	local d = wrapAngle(target - drawn)
	if math.abs(d) < 2e-3 then -- about a tenth of a degree: there
		if drawn ~= target then
			player.da = target
			player.Arrow:SetRotation(target)
		end
		return
	end
	player.da = wrapAngle(drawn + d * (1 - math.exp(-elapsed / GLIDE_TURN)))
	player.Arrow:SetRotation(player.da)
end

-- How long a yard is on the canvas of the shown floor, in its pixels.
local function yardOnCanvas(view)
	local x0, y0 = view:ToCanvas(DR:WorldToFloor(view.floor, 0, 0))
	local x1, y1 = view:ToCanvas(DR:WorldToFloor(view.floor, 1, 0))
	return math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
end

-- Whether the place found for a standing player only wavers around the drawn one: once the arrow is there, it and the map
-- under it rest until the place is more than KEEP_STAND away. Where the game does not say that the player stands, every
-- new place counts.
function View:Rests(u, v)
	local player = self.player
	if DR.Safe(IsPlayerMoving()) ~= false then
		player.rests = nil
		return false
	end
	local x0, y0 = self:ToCanvas(player.du, player.dv)
	local x, y = self:ToCanvas(u, v)
	local yards = math.sqrt((x - x0) ^ 2 + (y - y0) ^ 2) / yardOnCanvas(self)
	player.rests = yards <= (player.rests and KEEP_STAND or KEEP_STAND / 5)
	return player.rests
end

-- Since 1.8.2, every frame while the window wants it (Window:KeepsPlayer): the map lies so that the own arrow stands in its
-- middle. An arrow that is not there yet (the map opened on the room, or was pulled away for a while) comes there in a short
-- glide; keep is how far it still stands from the middle, in pixels, with the speeds of both (follow: sx and sy of this way,
-- su and sv of the arrow on the map). The map holds still while a mouse button is down on it or the own marker is dragged,
-- and while the arrow shows an old place (Locator:Held, for example in a fight).
function View:KeepPlayer(elapsed)
	self:WatchMouse()
	if self.zoom <= 1 and not self.press and not self.dragOwn then DR.Window:ComeCloser() end
	local player = self.player
	local w, h, s = self.frame:GetWidth(), self.frame:GetHeight(), self.scale
	if self.zoom <= 1 or self.press or self.dragOwn or not player:IsShown() or not player.du or not w or w <= 0 or not h or h <= 0
		or (DR.Locator and DR.Locator:Held()) or not DR.Window:KeepsPlayer() then
		self.keep = nil
		return
	end
	local x, y = self:ToCanvas(player.du, player.dv)
	x, y = x * s, y * s
	local keep = self.keep
	if not keep then
		keep = { x = self.ox + x - w / 2, y = self.oy + y - h / 2, sx = 0, sy = 0, su = 0, sv = 0 }
		self.keep = keep
		DR.Window:TellCentering()
	end
	keep.x, keep.sx = follow(keep.x, keep.sx, 0, KEEP_PAN, elapsed)
	keep.y, keep.sy = follow(keep.y, keep.sy, 0, KEEP_PAN, elapsed)
	if math.abs(keep.x) + math.abs(keep.y) < 1 then keep.x, keep.y, keep.sx, keep.sy = 0, 0, 0, 0 end
	self.free = true
	self.ox, self.oy = w / 2 + keep.x - x, h / 2 + keep.y - y
	self:ApplyTransform()
	-- the map lies on whole pixels, the arrow makes up for the rest: so it really stands still
	player:ClearAllPoints()
	player:SetPoint("CENTER", self.canvas, "TOPLEFT", self.ox + x - self.px, -(self.oy + y - self.py))
end

-- Where the mouse is, for onEnter; once it moves on a sign that had only passed under it, that shows its tooltip. Only
-- where the mouse is really on the sign: another window may have opened above it in the meantime.
function View:WatchMouse()
	local x, y = GetCursorPosition()
	if x == self.mouseX and y == self.mouseY then return end
	local sign = self.passing
	self.passing, self.mouseX = nil, nil
	if sign and sign:IsVisible() and sign:IsMouseMotionFocus() then sign:GetScript("OnEnter")(sign) end
	self.mouseX, self.mouseY, self.mouseAt = x, y, GetTime()
end

-- The crosshair is lit while the map keeps the own arrow in the middle (since 1.8.2), gold while it does not: switched off,
-- the whole map shown, pulled away by hand, or no arrow there. While the arrow shows an old place (Locator:Held, for example
-- in a fight) it stays lit, also where the map shows another room the player came into meanwhile (moveAlong): with the next
-- place the map goes back to the arrow by itself. KeepsPlayer comes before the arrow: it also ends the pause after a pull,
-- and KeepPlayer does not ask it while there is no arrow or only an old one.
function View:UpdateLocate()
	local on = self.zoom > 1 and DR.Window:KeepsPlayer() and self.player:IsShown()
	if on == self.locateLit then return end
	self.locateLit = on
	local c = on and KEEP_COLOR or LOCK_COLOR
	self.locate.Icon:SetVertexColor(c[1], c[2], c[3])
end

-- Only the already received points move here; no game API queries, conversion or solver work per frame.
function View:GlideRemoteMembers(elapsed)
	if elapsed <= 0 then return end
	for _, dot in ipairs(self.remoteParty or {}) do
		if dot:IsShown() and dot.du then
			local u, v = dot.u, dot.v
			if dot.du ~= u or dot.dv ~= v then
				local k = 1 - math.exp(-elapsed / GLIDE)
				local du, dv = dot.du + (u - dot.du) * k, dot.dv + (v - dot.dv) * k
				if math.abs(u - du) + math.abs(v - dv) < 2e-4 then du, dv = u, v end
				dot.du, dot.dv = du, dv
				self:PlacePinAt(dot, du, dv)
			end
			if dot.angle and dot.da then
				local d = wrapAngle(dot.angle - dot.da)
				if math.abs(d) < 2e-3 then
					dot.da = dot.angle
				else
					dot.da = wrapAngle(dot.da + d * (1 - math.exp(-elapsed / GLIDE_TURN)))
				end
				dot.Arrow:SetRotation(dot.da)
			end
		end
	end
end

-- Where the player stands on the shown floor, if known.
function View:GetPlayerUV()
	if self.player:IsShown() then
		return self.player.u, self.player.v
	end
	return nil
end
