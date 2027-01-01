local _, DR = ...
local L = DR.L

-- A small display of the run inside a dungeon, for when the map stays closed: dungeon and bosses
-- down, run time, the next boss and the room the game names. Optional (gear button), movable by
-- dragging; a click opens the map.

local Tracker = {}
DR.Tracker = Tracker

local WIDTH, LINE = 230, 13
local frame
local ticker = 0

local function savePosition()
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	local t = DR.db.tracker
	t.point, t.relativePoint, t.x, t.y = point, relativePoint, x, y
end

local function line(font, y)
	local text = frame:CreateFontString(nil, "OVERLAY", font)
	text:SetPoint("TOPLEFT", 8, y)
	text:SetPoint("TOPRIGHT", -8, y)
	text:SetJustifyH("LEFT")
	text:SetWordWrap(false)
	return text
end

-- The styles with a layout of their own (Looks.lua) draw the display themselves, each in a frame of its own on it.
local function dress(look)
	if frame.look == look then return frame.parts[look and look.key] end
	local before = frame.look and frame.parts[frame.look.key]
	if before then before:Hide() end
	frame.look = look
	for _, text in ipairs({ frame.Title, frame.Count, frame.Next, frame.Room }) do text:SetShown(look == nil) end
	if not look then
		frame:SetWidth(WIDTH)
		return nil
	end
	local part = frame.parts[look.key] or select(2, DR.TryLook(look, "BuildTracker", frame))
	frame.parts[look.key] = part
	if part then part:Show() end
	return part
end

local function build()
	frame = CreateFrame("Button", "ForeverDungeonRoutesTracker", UIParent, "BackdropTemplate")
	DR.StyleBox(frame, 0.85, "small")
	frame:SetSize(WIDTH, 16 + 3 * LINE)
	frame:SetFrameStrata("MEDIUM")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:RegisterForClicks("LeftButtonUp")
	local t = DR.db.tracker
	if t.point then
		frame:SetPoint(t.point, UIParent, t.relativePoint or t.point, t.x or 0, t.y or 0)
	else
		frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -40, -260)
	end
	frame.Title = line("GameFontNormalSmall", -7)
	frame.Count = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	frame.Count:SetPoint("TOPRIGHT", -8, -7)
	frame.Count:SetJustifyH("RIGHT")
	frame.Title:SetPoint("TOPRIGHT", frame.Count, "TOPLEFT", -6, 0)
	frame.Next = line("GameFontHighlightSmall", -7 - LINE)
	frame.Room = line("GameFontHighlightSmall", -7 - 2 * LINE)
	DR.ThemeText(frame.Title, "title")
	DR.ThemeText(frame.Count, "text")
	DR.ThemeText(frame.Next, "text")
	DR.ThemeText(frame.Room, "accent")
	frame.parts = {}

	frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		savePosition()
	end)
	frame:SetScript("OnClick", function() DR.Window:Open(DR.currentKey) end)
	frame:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(L["Forever Dungeon Routes"], 1, 1, 1)
		GameTooltip:AddLine(L["Click: open the map\nDrag: move"], 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", GameTooltip_Hide)
	-- the run time counts up while the display is shown
	frame:SetScript("OnUpdate", function(_, elapsed)
		ticker = ticker + elapsed
		if ticker >= 1 then
			ticker = 0
			Tracker:UpdateTime()
		end
	end)
end

-- Bosses down as in the window (DR:CountBosses, since 1.3.0 the same count there), then the run time; a route
-- without bosses shows the time alone.
function Tracker:UpdateTime()
	if not frame or not frame:IsShown() then return end
	local key = DR.currentKey
	local route = key and DR:GetActiveRoute(key)
	if not route then return end
	if frame.look then return DR.TryLook(frame.look, "TrackerTime", DR.RunTimes({ key = key }), frame.parts[frame.look.key]) end
	local done, total = DR:CountBosses(key, route)
	local parts = {}
	if total > 0 then
		parts[#parts + 1] = done .. "/" .. total
	end
	local started, finished = DR:GetRunTimes(key)
	if started then
		parts[#parts + 1] = DR.FormatDuration((finished or time()) - started)
	end
	frame.Count:SetText(table.concat(parts, "  "))
end

function Tracker:Update()
	local key = DR.currentKey
	local route = key and DR:GetActiveRoute(key)
	if not DR.db.showTracker or not route then
		if frame then frame:Hide() end
		return
	end
	if not frame then build() end
	local look = DR.Look()
	local part = dress(look)
	local room = DR.db.showRoomName and DR.Room:Get() or nil -- since 1.9.0 only with the setting, as on the map
	if look then
		frame:SetBackdrop(nil)
		DR.TryLook(look, "RefreshTracker", DR.RunState(key, DR:GetDungeon(key).floors[1]), part, room and DR.LocText(room, "name") or nil)
		frame:Show()
		return
	end
	frame.Title:SetText(DR:GetKeyName(key))
	local index = DR:GetNextStopIndex(key, route)
	local nextStop = index and route.stops[index]
	local nextRoom = nextStop and nextStop.floor and DR.Room:At(key, nextStop.floor, nextStop.x, nextStop.y)
	if nextRoom then
		frame.Next:SetText(L["Next: %s (%s)"]:format(DR:GetStopName(nextStop), DR.LocText(nextRoom, "name")))
	else
		-- since 1.7.3 a run can end with a boss left out (stop.skip)
		local done, total = DR:CountBosses(key, route)
		frame.Next:SetText(nextStop and L["Next: %s"]:format(DR:GetStopName(nextStop))
			or done < total and L["Last boss down"] or L["All bosses down"])
	end
	frame.Room:SetText(room and L["Room: %s"]:format(DR.LocText(room, "name")) or "")
	frame.Room:SetShown(room ~= nil)
	frame:SetHeight(16 + (room and 3 or 2) * LINE)
	frame:Show()
	self:UpdateTime()
end

local function update() Tracker:Update() end
DR:On("DUNGEON_CHANGED", update)
DR:On("PROGRESS_CHANGED", update)
DR:On("ROUTE_CHANGED", update)
DR:On("ROOM_CHANGED", update)
DR:On("SETTINGS_CHANGED", update)
