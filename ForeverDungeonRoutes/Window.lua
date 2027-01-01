local _, DR = ...
local L = DR.L

-- The route window, in the spirit of MDT: the dungeon map with the route on the left, the stops
-- of the route on the right. Dungeon and floor are chosen in the header. Inside a dungeon the map
-- follows the run until a floor is chosen by hand: the game gives addons no position there, so
-- the map shows the floor of the next boss that is still open.

local HEADER_H = 36
local SIDEBAR_W = 240
local PAD = 10
local ROW_HEIGHT = 18
local MIN_W, MIN_H = 520, 320
local ROUTE_Y, LIST_Y = -30, -60 -- route choice and stop list below the level, time and entrance lines
local DEFAULT_W, DEFAULT_H = 900, 480
local MEDIA = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
-- style "Gilded" (Theme.lua, ornate): a taller header with the title and the floor tabs, a footer,
-- the route choice on top of the sidebar and a head line over the stops
local ORNATE_HEADER_H, FOOTER_H = 92, 26
local ORNATE_ROUTE_Y, ORNATE_LIST_Y = 0, -52
local ORNATE_PAD = 14 -- at the sides: air between the frame's inner line (6 to 7) and the content

local Window = {}
DR.Window = Window

local frame, view, sidebar
local mini             -- the small map (see "Small map" below)
-- Since 1.3.13 (a wish on CurseForge: Escape closes the big map, and the small one was gone with it): the window was
-- opened from the small map, so closing it in the dungeon brings that back; toMini while the small map itself opens.
local backToMini, toMini = false, false
local restoreMiniGeometry, usedByHand, startCentering, moveAlong, centerOnRun, keeping, knowsArrow
local shown = {}       -- key, floor
local following = true
local chosenAt         -- time() when the player last chose a floor by hand (a boss fight then leaves it, since 1.3.0)
local movedAt          -- and when the player last moved or zoomed the map by hand (since 1.7.3, centerOnRun)
local awayIn           -- the instance on whose map that was a look elsewhere (since 1.8.2, movedByHand)
local arrowIn          -- the instance whose map showed the player's arrow last (since 1.8.2, knowsArrow)
local roomAt = 0       -- GetTime() when the game last named another room (since 1.8.2, arrowCounts)
local guideOpen = false -- since 1.8.0 a boss guide (GuidePage.lua) stands where the map and the stops are
local page -- a page of a style with a layout of its own (Looks.lua) over the map: "dungeons" or "options"
local HAND_CHOICE = 30 -- for so many seconds after either the map is the player's, looking at something right now
local rows = {}

-- Small helpers ---------------------------------------------------------------------------

-- A button of the game; in the style "Gilded" a gold-framed box, or with an icon (media file) the
-- icon alone (Theme.lua: StyleButton).
local function makeButton(parent, text, width, icon)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 20)
	b:SetText(text)
	b:GetFontString():SetFontObject(GameFontNormalSmall)
	DR.StyleButton(b, { icon = icon, size = math.floor(width * 0.74 + 0.5), small = true })
	return b
end

local function makeDropButton(parent, width)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	DR.StyleBox(b, 1, "field")
	b:SetSize(width, 22)
	b.Text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.Text:SetPoint("LEFT", 8, 0)
	b.Text:SetPoint("RIGHT", -18, 0)
	b.Text:SetJustifyH("LEFT")
	b.Text:SetWordWrap(false)
	DR.ThemeText(b.Text, "fieldText")
	b.Arrow = b:CreateTexture(nil, "OVERLAY")
	b.Arrow:SetTexture(MEDIA .. "chevron")
	b.Arrow:SetSize(12, 12)
	b.Arrow:SetPoint("RIGHT", -5, 0)
	DR.ThemeIcon(b.Arrow, "arrow")
	b:SetScript("OnEnter", function(self)
		DR.HoverBox(self, true)
		if self.tooltip then
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(self.tooltip, 1, 1, 1, 1, true)
			if self.tooltipExtra then
				GameTooltip:AddLine(self.tooltipExtra, 0.7, 0.7, 0.7, true)
			end
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function(self)
		DR.HoverBox(self, false)
		GameTooltip:Hide()
	end)
	return b
end

local function makeIconButton(parent, texture, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b.Icon = b:CreateTexture(nil, "ARTWORK")
	b.Icon:SetTexture(MEDIA .. texture)
	b.Icon:SetAllPoints()
	DR.ThemeIcon(b.Icon, "icon")
	b:SetScript("OnEnter", function(self)
		local c = DR.Theme().iconHover
		self.Icon:SetVertexColor(c[1], c[2], c[3])
	end)
	b:SetScript("OnLeave", function(self)
		local c = DR.Theme().icon
		self.Icon:SetVertexColor(c[1], c[2], c[3])
	end)
	return b
end

local function indexOf(list, value)
	for i, v in ipairs(list) do
		if v == value then return i end
	end
	return nil
end

-- The decoration of the chosen style (Theme.lua: ornate), or nil.
local function ornate()
	return DR.Theme().ornate
end

local function rowHeight()
	return ornate() and 20 or ROW_HEIGHT
end

local styleOrnate

-- Geometry ----------------------------------------------------------------------------------

local function saveGeometry()
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	local g = DR.db.window
	g.point, g.relativePoint, g.x, g.y = point, relativePoint, x, y
	g.width, g.height = frame:GetWidth(), frame:GetHeight()
end

local function restoreGeometry()
	local g = DR.db.window
	frame:ClearAllPoints()
	if g.point then
		frame:SetPoint(g.point, UIParent, g.relativePoint or g.point, g.x or 0, g.y or 0)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
	end
	frame:SetSize(math.max(MIN_W, g.width or DEFAULT_W), math.max(MIN_H, g.height or DEFAULT_H))
end

-- A style with a layout of its own (Looks.lua) takes over the window and the small map: its frames stand there instead of the
-- header, the sidebar and the bar; without it those come back. Returns it, nil for the other styles.
local function switchLook()
	local look = DR.Look()
	if frame.look ~= look then
		if frame.look then DR.TryLook(frame.look, "Leave") end
		view:SetInsets()
		page = nil
		frame.look = look
		frame.Header:SetShown(look == nil)
		frame.RouteButton:SetShown(look == nil)
		if look then DR.TryLook(look, "Enter", frame, view) end
		DR.DressTools(view, look)
		view:UpdateMembers() -- the group's list has its colours in the text
		if not look then view.helpBeside = nil view:PlaceHelp() view:FitStatus() view:PlaceLegend() end
	end
	if look then frame:SetBackdrop(nil) end -- a change of style gives every box its ground, this one draws its own
	if mini then
		mini.Bar:SetShown(look == nil)
		if look and not mini[look] then mini[look] = select(2, DR.TryLook(look, "BuildMini", mini)) end
		for _, other in pairs(DR.Looks) do
			if mini[other] then mini[other]:SetShown(other == look) end
		end
	end
	return look
end

local function layout()
	local look = switchLook()
	-- while the map sits in the small map, the window is laid out when it gets the map back
	if mini and view.frame:GetParent() == mini then
		styleOrnate()
		return
	end
	if look then
		styleOrnate()
		sidebar:Hide()
		DR.TryLook(look, "Layout", frame:GetWidth(), frame:GetHeight(), page or guideOpen and "guide" or nil)
		return
	end
	local o = ornate()
	local top, bottom = o and ORNATE_HEADER_H or HEADER_H, o and (PAD + FOOTER_H) or PAD
	local side = o and ORNATE_PAD or PAD
	frame.Header:SetHeight(top)
	local map = view.frame
	map:ClearAllPoints()
	map:SetPoint("TOPLEFT", frame, "TOPLEFT", side, -top)
	sidebar:ClearAllPoints()
	sidebar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -side, -top)
	sidebar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -side, o and bottom or (PAD + 10))
	sidebar:SetWidth(SIDEBAR_W - PAD)
	sidebar.Scroll:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 0, o and ORNATE_LIST_Y or LIST_Y)
	frame.RouteButton:ClearAllPoints()
	if DR.db.showStops then
		sidebar:Show()
		map:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(SIDEBAR_W + side), bottom)
		frame.RouteButton:SetParent(sidebar)
		frame.RouteButton:SetFrameLevel(sidebar:GetFrameLevel() + 2)
		local y = o and ORNATE_ROUTE_Y or ROUTE_Y
		frame.RouteButton:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 0, y)
		frame.RouteButton:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", 0, y)
	else
		sidebar:Hide()
		map:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -side, bottom)
		-- without the stop list the route choice sits on the map
		frame.RouteButton:SetParent(map)
		frame.RouteButton:SetFrameLevel(map:GetFrameLevel() + 40)
		frame.RouteButton:SetPoint("TOPRIGHT", map, "TOPRIGHT", -6, -6)
		frame.RouteButton:SetWidth(210)
	end
	map:SetShown(not guideOpen)
	if guideOpen then sidebar:Hide() end
	styleOrnate()
	if DR.GuidePage then DR.GuidePage:Place(side, top, bottom) end
end

-- Menus -------------------------------------------------------------------------------------

local function exportRoute()
	local key = shown.key
	local route = DR:GetActiveRoute(key)
	if not route then return end
	DR.Dialog.ShowText(L["Export route"], L["Copy the text with Ctrl+C and share it. Others can paste it via Import."],
		DR:ExportRoute(key, route))
end

local function importRoute()
	DR.Dialog.AskText(L["Import route"], L["Paste a route text with Ctrl+V."], function(text)
		local key, route = DR:ImportRoute(text)
		if not key then
			return route
		end
		DR:AddImportedRoute(key, route)
		DR:Print(L["Route imported: %s"], DR:GetRouteName(route))
		Window:Open(key, DR:GetRouteStartFloor(route))
	end, L["Import"])
end

local function renameRoute()
	local key = shown.key
	local route = DR:GetActiveRoute(key)
	DR.Dialog.AskLine(L["Rename route"], nil, DR:GetRouteName(route), function(name)
		if name == "" then return L["Please enter a name."] end
		DR:RenameRoute(key, route, name)
	end)
end

local function deleteRoute()
	local key = shown.key
	local route = DR:GetActiveRoute(key)
	DR.Dialog.Confirm(L["Delete route"], L["Delete the route \"%s\"? This cannot be undone."]:format(DR:GetRouteName(route)),
		function()
			if DR.Editor:IsEditing(key, route) then
				DR.Editor:Stop()
			end
			DR:DeleteRoute(key, route)
		end, DELETE or L["Delete"])
end

local function newRoute()
	local key = shown.key
	DR.Dialog.AskLine(L["New route"], L["Name of the new route:"], L["My route"], function(name)
		if name == "" then return L["Please enter a name."] end
		local route = DR:NewRoute(key, name)
		DR.Editor:Start(key, route)
	end)
end

local function openRouteMenu(owner)
	local key = shown.key
	local current = DR:GetActiveRoute(key)
	DR.OpenMenu(owner, function(_, root)
		root:CreateTitle(L["Routes"])
		for _, route in ipairs(DR:GetRoutes(key)) do
			root:CreateRadio(DR:GetRouteName(route), function() return route == DR:GetActiveRoute(key) end,
				function()
					DR:SetActiveRoute(key, route.id)
					-- a route with no stop on the floor shown opens where it starts (since 1.3.1, Stratholme's sides)
					local start = DR:GetRouteStartFloor(route)
					if shown.key == key and start and route.stops[1] and not DR:RouteHasStopOn(route, shown.floor) then
						Window:SelectFloor(start)
					end
				end)
		end
		root:CreateDivider()
		root:CreateButton(L["New route"], newRoute)
		local recorded = root:CreateButton(L["Route from the last run"], function()
			local route = DR.Recorder:Build(key)
			if route then DR.Window:Open(key, DR:GetRouteStartFloor(route)) end
		end)
		recorded:SetEnabled(DR.Recorder:CanBuild(key))
		if current then
			root:CreateButton(L["Copy route"], function()
				local copy = DR:CopyRoute(key, current)
				DR:Print(L["Copied. The copy can be edited: %s"], DR:GetRouteName(copy))
			end)
			if not DR:IsBuiltIn(current) then
				root:CreateButton(L["Rename route"], renameRoute)
				root:CreateButton(L["Delete route"], deleteRoute)
			end
			root:CreateDivider()
			local share = root:CreateButton(L["Share"])
			local send = share:CreateButton(L["Send to group"], function() DR.Share:SendRoute(key, current) end)
			send:SetEnabled(DR.Share:Channel() ~= nil)
			local guild = share:CreateButton(L["Send to guild"], function() DR.Share:SendRoute(key, current, "GUILD") end)
			guild:SetEnabled(DR.Share:InGuild())
			share:CreateButton(L["Post the boss order in the group chat"], function() DR.Share:PostOrder(key, current) end)
			share:CreateButton(L["Export route"], exportRoute)
			if not DR:IsBuiltIn(current) then
				share:CreateCheckbox(L["In the route list"], function() return DR.RouteList:IsPublished(key, current) end,
					function() DR.RouteList:Publish(key, current, not DR.RouteList:IsPublished(key, current)) end)
			end
			if current.listHash then
				-- taken over from the route list: one recommendation for its author
				local liked = DR.db.liked[current.listHash]
				local recommend = root:CreateButton(liked and L["Recommended"] or L["Recommend this route"],
					function() DR.RouteList:Recommend(current) end)
				recommend:SetEnabled(not liked)
			end
		else
			root:CreateDivider()
		end
		root:CreateButton(L["Import route"], importRoute)
		-- routes other players put in the route list, to take over with one click
		local list = root:CreateButton(L["Route list"])
		list:CreateButton(L["Refresh the list"], function() DR.RouteList:Refresh(key) end)
		local entries = DR.RouteList:Entries(key)
		if #entries == 0 then
			local none = list:CreateButton(L["No routes from other players yet."])
			none:SetEnabled(false)
		else
			list:CreateDivider()
			for _, item in ipairs(entries) do
				local e = item.entry
				local label = (e.likes or 0) > 0
					and L["%s by %s, %d stops, recommendations: %d"]:format(e.name, DR.Share.SenderName(e.author), e.stops, e.likes)
					or L["%s by %s, %d stops"]:format(e.name, DR.Share.SenderName(e.author), e.stops)
				list:CreateButton(label, function() DR.RouteList:Fetch(item.hash) end)
			end
		end
	end)
end

local function openDungeonMenu(owner)
	DR.OpenMenu(owner, function(_, root)
		local level = DR.PlayerLevel()
		root:CreateTitle(level and L["Dungeons (level %d)"]:format(level) or L["Dungeons"])
		local raids -- the raids in a submenu at the end, so the list stays short
		for _, dungeon in ipairs(DR.Dungeons) do
			local key = dungeon.key
			local text = DR:GetKeyName(key)
			local color = DR:GetLevelColor(key, level)
			if color then
				text = "|cff" .. color .. text .. "|r"
			end
			if dungeon.levels then
				text = text .. "  |cff8c8c8c" .. DR:GetLevelRange(key) .. "|r"
			end
			if key == DR.currentKey then
				text = text .. "  |cffffd75c" .. L["(you are here)"] .. "|r"
			end
			local parent = root
			if dungeon.raid then
				if not raids then
					root:CreateDivider()
					raids = root:CreateButton(L["Raids"])
				end
				parent = raids
			end
			parent:CreateRadio(text, function() return shown.key == key end, function()
				following = key == DR.currentKey
				Window:ShowDungeon(key)
				if following then startCentering() end
			end)
		end
	end)
end

local function openFloorMenu(owner)
	local dungeon = DR:GetDungeon(shown.key)
	if not dungeon then return end
	DR.OpenMenu(owner, function(_, root)
		root:CreateTitle(L["Map level"])
		for i, floor in ipairs(dungeon.floors) do
			root:CreateRadio(i .. ". " .. DR:GetFloorName(floor), function() return shown.floor == floor end,
				function() Window:SelectFloor(floor, true) end)
		end
	end)
end

local function setting(key, value)
	DR.db[key] = value
	DR:Fire("SETTINGS_CHANGED", key)
end

-- the switch on the map between the drawn map and the game's minimap pictures (since 1.3.4, MapView.lua), the same
-- setting as the box below
function DR:SetGameMinimap(on)
	setting("gameMinimap", on and true or false)
end

-- the "!" on the map that shows or hides the quest goals (since 1.6.0, MapView.lua), the same setting as the box below
function DR:SetShowQuests(on)
	setting("showQuests", on and true or false)
end

-- The own arrow always in the middle of the map (since 1.8.2), by the box below and by a right click on the crosshair of the
-- map. Without the own position there is no arrow: where that is off, both count as off, and the addon asks for the position
-- first (Core.lua), as the group sees it. A yes switches on both, a no leaves both as they are.
function DR:SetCenterMe(on)
	if on and self.db.locate == false then
		self:AskForPosition()
	else
		setting("centerMe", on and true or false)
	end
end

-- The colours of the route line (MapView.lua, DR.LineColor), since 1.3.0: the gradient as before, or one colour
-- that stands out on the drawn maps and on the game's dark minimap pictures alike.
local LINE_COLOR_CHOICES = { { "gradient", L["Turquoise to orange"] }, { "white", L["White"] },
	{ "magenta", L["Magenta"] }, { "cyan", L["Cyan"] } }

-- A choice behind the gear leaves the menu open, as its boxes do (since 1.7.3; antarek on CurseForge): the game closes a
-- menu after a radio button that asks for nothing else. The menus for routes, dungeons and map levels still close.
local function stay(parent, text, isSelected, onSelect)
	local entry = parent:CreateRadio(text, isSelected, onSelect)
	if MenuResponse then entry:SetResponse(MenuResponse.Refresh) end
	return entry
end

-- Every setting behind the gear once, for its menu and for the page under Options > AddOns (since 1.7.3, antarek on
-- CurseForge): { key, text } is a box, with choices = { { value, text }, ... } one of several, with entries = { ... } a
-- group (a submenu of the gear, a heading of the page). get and set where a setting is more than its place in the saved
-- table; absent where the game has not found its file yet (a new file only comes with a start of the game); gear = true
-- for what stands behind the gear only.
local function percent(...)
	local choices = {}
	for i, value in ipairs({ ... }) do
		choices[i] = { value, math.floor(value * 100 + 0.5) .. "%" }
	end
	return choices
end

local function settingsList()
	local themes = {}
	for i, theme in ipairs(DR.THEMES) do
		themes[i] = { theme.key, DR.ThemeName(theme) }
	end
	return {
		{ "showStops", L["Stop list beside the map"] },
		-- since 1.3.0 the first only lets the rooms glow; the name of the room has its own since 1.5.3, and since 1.9.0 it stands on
		-- the map only with it
		{ "showRoom", L["Rooms glow on the map (yours and your group's)"] },
		{ "showRoomName", L["Show the name of your room"] },
		{ "centerMap", L["Center map on your room or next boss"] },
		{ "showGroup", L["Show your group on the map (players with this addon)"] },
		{ "locate", L["My position in dungeons (experimental)"], absent = not DR.Locator, gear = true },
		-- since 1.8.2, behind the gear only like the position it needs
		{ "centerMe", L["Keep your arrow in the middle of the map"], absent = not DR.Locator, gear = true,
			get = function() return DR:CentersMe() end, set = function(on) DR:SetCenterMe(on) end },
		{ "gameMinimap", L["Map from the game's minimap"] },
		{ "bossPictures", L["Boss pictures on the map"] },
		{ "showQuests", L["Quest goals on the map"], absent = not DR.QuestGoals },
		{ "autoCheck", L["Tick off bosses automatically"] },
		-- since 1.8.0; the other of the two is on the right mouse button (MapView.lua)
		{ "bossClick", L["Click on a boss"], absent = not DR.GuidePage,
			choices = { { "guide", L["Opens its guide"] }, { "done", L["Ticks it off"] } } },
		{ "talks", L["Notify me when someone explains a boss to the group"], absent = not DR.BoardTools },
		{ "onEnter", L["On entering a dungeon"], choices = { { "mini", L["Show the small map"] },
			{ "window", L["Open the route map"] }, { "none", L["Show nothing"] } } },
		{ "minimapButton", L["Button at the minimap"] },
		{ "showTracker", L["Small display in dungeons"] },
		{ "showWeekly", L["Weekly quest on the screen (level 60)"], absent = not DR.Weekly,
			get = function() return DR.Weekly:IsWanted() end, set = function(on) DR.Weekly:SetWanted(on) end },
		{ "listChannel", L["Route list over the server channel"], set = function(on)
			setting("listChannel", on)
			DR.RouteList:SetChannel(on)
		end },
		-- the route line in one submenu (since 1.3.0, before "Line width" here and the arrows on top): width, colour
		-- and arrows, so the menu has one entry less on top; since 1.3.12 (a wish on CurseForge) the walked part faint, so
		-- the rest of a winding route stands out
		{ "line", L["Route line"], entries = {
			{ "lineWidth", L["Line width"], choices = { { 3, "3" }, { 4, "4" }, { 5, "5" }, { 6, "6" } } },
			{ "lineColor", L["Color"], choices = LINE_COLOR_CHOICES, get = DR.LineColorKey },
			{ "showArrows", L["Arrows on the route"] },
			{ "fadeWalked", L["Fade the route up to the last stop ticked off"] },
		} },
		{ "listScale", L["Text size of the stop list"], choices = percent(0.9, 1, 1.15, 1.3) },
		{ "theme", L["Window style"], choices = themes, get = function() return DR.Theme().key end,
			set = function(key) DR:SetTheme(key) end },
		-- since 1.9.0 the three styles with a layout of their own with their pictures (LookChoice.lua)
		{ "lookChoice", L["Compare the new designs"], absent = not DR.LookChoice, gear = true, opens = true, choices = { { true, L["Show"] } },
			get = function() end, set = function() DR.LookChoice:Open() end },
		-- since 1.3.9 two strengths: the window as before, and the map's ground (the pictures and the dark behind them;
		-- route, stops and signs stay). A wish on CurseForge: the route over the own minimap, the small map then
		-- see-through; since 1.3.10 for the small map only (another wish: the big map stays fully usable).
		{ "opacity", L["Opacity"], entries = {
			{ "alpha", L["Window"], choices = percent(1, 0.85, 0.7, 0.55) },
			{ "mapAlpha", L["Small map background"], choices = percent(1, 0.75, 0.5, 0.25, 0), get = DR.MapAlpha },
			{ "miniSolid", L["Small map always fully visible"] },
		} },
	}
end

local function accessors(entry)
	local key = entry[1]
	return entry.get or function() return DR.db[key] end, entry.set or function(value) setting(key, value) end
end

-- The list as entries of a menu; in a submenu a choice stands under its title, else it is a submenu of its own.
local function fillMenu(menu, entries, inGroup)
	for i, entry in ipairs(entries) do
		local get, set = accessors(entry)
		if entry.absent then
			-- nothing to switch
		elseif entry.entries then
			fillMenu(menu:CreateButton(entry[2]), entry.entries, true)
		elseif entry.opens then
			menu:CreateButton(entry[2], set)
		elseif entry.choices then
			local list = menu
			if inGroup then
				menu:CreateTitle(entry[2])
			else
				list = menu:CreateButton(entry[2])
			end
			for _, choice in ipairs(entry.choices) do
				stay(list, choice[2], function() return get() == choice[1] end, function() set(choice[1]) end)
			end
			if inGroup and i < #entries then menu:CreateDivider() end
		else
			menu:CreateCheckbox(entry[2], get, function() set(not get()) end)
		end
	end
end

-- The page under Options > AddOns, called once after loading. The game draws it, shows long texts in full under the mouse
-- and sets everything back with its "Defaults".
function DR:AddOptionsPage()
	if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterProxySetting) then return end
	local category, layout = Settings.RegisterVerticalLayoutCategory(L["Forever Dungeon Routes"])
	layout:AddInitializer(CreateSettingsButtonInitializer("", L["Open the route map"], function()
		-- the options close first: closed later they would take every open window along, the map too
		if DR.Safe(InCombatLockdown()) ~= true and not SettingsPanel:HasUnappliedSettings() then HideUIPanel(SettingsPanel) end
		Window:Open()
	end, nil, false))
	local names = {}
	local function add(entries)
		for _, entry in ipairs(entries) do
			local key, text = entry[1], entry[2]
			if entry.entries then
				layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
				add(entry.entries)
			elseif not entry.absent and not entry.gear then
				local default = DR.DB_DEFAULTS[key]
				names[key] = "ForeverDungeonRoutes_" .. key
				local option = Settings.RegisterProxySetting(category, names[key], type(default), text, default, accessors(entry))
				if entry.choices then
					Settings.CreateDropdown(category, option, function()
						local choices = Settings.CreateControlTextContainer()
						for _, choice in ipairs(entry.choices) do
							choices:Add(choice[1], choice[2])
						end
						return choices:GetData()
					end)
				else
					Settings.CreateCheckbox(category, option)
				end
			end
		end
	end
	-- what stands alone first, so that it does not end up under the heading of a group
	local alone, groups = {}, {}
	for _, entry in ipairs(settingsList()) do
		table.insert(entry.entries and groups or alone, entry)
	end
	add(alone)
	add(groups)
	Settings.RegisterAddOnCategory(category)
	-- changed elsewhere (the gear, the switches on the map) while the page is open
	DR:On("SETTINGS_CHANGED", function(key)
		if names[key] then Settings.NotifyUpdate(names[key]) end
	end)
end

local function resetGeometry()
	DR.db.window, DR.db.mini = {}, {}
	restoreGeometry()
	if mini then restoreMiniGeometry() end
end

local function openSettingsMenu(owner)
	DR.OpenMenu(owner, function(_, root)
		root:CreateTitle(L["Settings"])
		fillMenu(root, settingsList())
		root:CreateDivider()
		root:CreateButton(L["Reset window size and position"], resetGeometry)
		root:CreateDivider()
		-- a text to copy for a report on CurseForge or GitHub (since 1.3.3, DR:ShowReport below)
		root:CreateButton(L["Report a problem or idea"], function() DR:ShowReport() end)
		root:CreateTitle(("Forever Dungeon Routes %s, \194\169 2026 Checkov23"):format(DR.version))
		-- since 1.6.0 the addon is under the GNU GPL, which asks an interface to name it and the missing warranty
		root:CreateTitle("Free software (GNU GPL v3 or later), no warranty, see LICENSE.txt")
	end)
end

-- Report a problem or idea (since 1.3.3) ------------------------------------------------------
-- The game cannot open web pages, so the gear menu and "/fdr report" show a text to copy into a comment on CurseForge
-- or an issue on GitHub, with what helps to find a problem: the versions, the language of the client, the map on
-- screen and what the game answered for its art (green maps on Russian clients, CurseForge 18.11.2026), and the
-- settings that change the map. In English whatever the client's language, and nothing about the player (name,
-- realm, guild, other addons): the text ends up in public.
local REPORT_PLACES = "curseforge.com/wow/addons/forever-dungeon-routes\ngithub.com/Checkov23/ForeverDungeonRoutes/issues"
local ART_NAMES = { tiles = "map tiles in the addon", gametiles = "game map tiles", minimap = "game minimap pictures",
	picture = "drawn map in the addon", none = "none, no map art for this floor" }

local function onOff(value)
	return value and "on" or "off"
end

function DR:ReportText()
	local lines = { "Forever Dungeon Routes " .. tostring(DR.version) }
	local version, build
	if GetBuildInfo then
		version, build = GetBuildInfo()
	end
	lines[#lines + 1] = ("Game: %s, client language %s"):format(
		(version and build) and (tostring(version) .. "." .. tostring(build)) or "unknown", GetLocale() or "unknown")
	local inInstance, _, instanceID = DR.CurrentInstance()
	lines[#lines + 1] = "Where: " .. ((inInstance == nil and "unknown")
		or (inInstance and "in instance " .. (instanceID and tostring(instanceID) or "unknown")) or "outside")
	-- the map the addon drew last, in the window or the small map (both show it through DR.MapView)
	local map = DR.MapView
	local floor = map.floor
	if not floor then
		lines[#lines + 1] = "Map: none shown yet"
	else
		local dungeon = DR:GetDungeon(map.key)
		local floors = dungeon and dungeon.floors or {}
		local info = DR.Floors[floor]
		lines[#lines + 1] = ("Map: %s, floor %s of %d, %s (%d)"):format(dungeon and dungeon.name or tostring(map.key),
			tostring(indexOf(floors, floor) or "?"), #floors, info and info.name or "?", floor)
		local art = ART_NAMES[map.artSource] or "unknown"
		if map.turn then
			-- Santiago's map is turned against north on this floor, the view north up (since 1.3.5 the minimap pictures,
			-- since 1.3.7 the drawn map as well)
			art = art .. ", north up"
		end
		if map.artMissing then
			art = "drawn map in the addon, not loaded by the game; shown instead: " .. art
		elseif map.artSource == "gametiles" then
			-- tiles of the addon new since the last start of the game (an update with /reload only)
			art = ("map tiles in the addon, %s of 12 not loaded by the game (restart needed); shown instead: %s"):format(
				tostring(map.ownTilesRefused), art)
		end
		local answers = map.artAnswers
		if answers then
			art = ("%s; the game answered %d true, %d false"):format(art, answers.yes, answers.no)
			if answers.none > 0 then
				art = art .. (", %d nothing"):format(answers.none)
			end
		end
		lines[#lines + 1] = "Map art: " .. art
	end
	lines[#lines + 1] = ("Settings: map from the game's minimap %s, controller mode %s, window style %s, quest goals %s"):format(
		onOff(DR.db.gameMinimap), onOff(DR.ControllerUI()), tostring(DR.db.theme),
		DR.QuestGoals and onOff(DR.db.showQuests ~= false) or "not loaded (restart needed)")
	if DR.lookError then lines[#lines + 1] = "Window style off after an error: " .. DR.lookError end -- since 1.9.0
	if not DR.LookChoice then lines[#lines + 1] = "New window styles: not loaded (restart needed)" end
	for file in pairs(DR.fontsMissing or {}) do lines[#lines + 1] = "Font not read by the game: " .. file:match("[^\\]+$") end
	lines[#lines + 1] = "Boss guides: " .. (DR.guideError and "off after an error: " .. DR.guideError
		or DR.GuidePage and "loaded" or "not loaded (restart needed)") -- since 1.8.0
	lines[#lines + 1] = ("Map follows: arrow in the middle %s, room or boss %s, zoom %.2f, kept %.2f"):format( -- since 1.8.2
		onOff(DR:CentersMe()), onOff(DR.db.centerMap), map.zoom or 1, DR.db.centerZoom)
	if DR.Locator then lines[#lines + 1] = "Locator: " .. DR.Locator:Describe() end
	if DR.Motion then
		local history = DR.Motion.Trace()
		for index = math.max(1, #history - 7), #history do
			local entry = history[index]
			lines[#lines + 1] = ("Position %.2f %s: %.2f %.2f %.2f, floor %s%s"):format(entry.at, entry.kind,
				entry.x or 0, entry.y or 0, entry.z or 0, tostring(entry.floor),
				entry.detail and (", " .. entry.detail) or "")
		end
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "What happened, or what would you like? A screenshot helps."
	return table.concat(lines, "\n")
end

function DR:ShowReport()
	DR.Dialog.ShowText(L["Report a problem or idea"], L["The game cannot open web pages. Copy this text with Ctrl+C (Mac: Cmd+C), paste it into a comment on CurseForge or an issue on GitHub, and add what happened or what you would like."]
		.. "\n" .. REPORT_PLACES, DR:ReportText())
end

-- Stop list -----------------------------------------------------------------------------------

-- The check and the play sign at the end of a row, as bright as the mouse asks for (since 1.8.0).
local function paintRow(row)
	row.Check:SetShown(row.done or row.over)
	row.Check:SetAlpha(row.done and 1 or row.Tick.over and 0.75 or 0.28)
	row.Check:SetDesaturated(not row.done)
	local t = DR.Theme()
	local c = (row.Guide.over or row.over and not row.Tick.over) and t.iconHover or t.icon
	row.Guide.Icon:SetVertexColor(c[1], c[2], c[3], row.over and 1 or 0.55)
end

local function rowButton(row, onClick, tip)
	local b = CreateFrame("Button", nil, row)
	b:SetSize(18, ROW_HEIGHT)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", function(_, button)
		if button == "RightButton" or IsAltKeyDown() or IsShiftKeyDown() then
			row:GetScript("OnClick")(row, button) -- means the stop, as everywhere on its row
		else
			onClick()
		end
	end)
	b:SetScript("OnEnter", function(self)
		self.over, row.over = true, true
		row.Hover:Show()
		paintRow(row)
		DR:Fire("HIGHLIGHT_STOP", row.index)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(tip(), 1, 1, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function(self)
		self.over, row.over = false, false
		row.Hover:Hide()
		paintRow(row)
		DR:Fire("HIGHLIGHT_STOP", nil)
		GameTooltip:Hide()
	end)
	return b
end

-- What the mouse on a stop tells, on a row of the list as on the stops of a style with a layout of its own: s = { stopName,
-- note, otherFloor, floor, questGoals, guided, auto }.
local function stopTip(owner, s, anchor)
	GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
	GameTooltip:SetText(s.stopName, 1, 0.82, 0)
	if s.note and s.note ~= "" then
		GameTooltip:AddLine(s.note, 1, 1, 1, true)
	end
	if s.otherFloor then
		GameTooltip:AddLine(L["On another map level"] .. ": " .. DR:GetFloorName(s.floor), 0.7, 0.7, 0.7)
	end
	if s.questGoals then
		DR.QuestGoals:AddLines(GameTooltip, s.questGoals)
	end
	GameTooltip:AddLine(s.guided and L["Click: open the boss guide\nShift-click: show on map\nAlt-click: show to the group"]
		or L["Click: mark as done\nShift-click: show on map\nAlt-click: show to the group"], 0.4, 0.8, 1, true)
	if s.auto and DR.db.autoCheck then
		GameTooltip:AddLine(L["Ticks itself off when the boss dies."], 0.6, 0.6, 0.6, true)
	end
	GameTooltip:Show()
end

local function clickStop(index, guided, button)
	local route = DR:GetActiveRoute(shown.key)
	if IsAltKeyDown() and button == "LeftButton" then
		DR.Group:ShowStop(shown.key, route, index)
	elseif IsShiftKeyDown() or button == "RightButton" then
		Window:FocusStop(index)
	elseif guided and DR.GuidePage then
		DR.GuidePage:Open(shown.key, route, index)
	else
		DR:ToggleStopDone(shown.key, route, index)
	end
end

local function makeRow(index)
	local row = CreateFrame("Button", nil, sidebar.List)
	row:SetHeight(ROW_HEIGHT)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row.Highlight = row:CreateTexture(nil, "HIGHLIGHT")
	row.Highlight:SetAllPoints()
	row.Hover = row:CreateTexture(nil, "BACKGROUND")
	row.Hover:SetAllPoints()
	row.Hover:Hide()
	-- style "Gilded": every other row darker, the next stop filled with a gold edge on the left
	row.Band = row:CreateTexture(nil, "BACKGROUND", nil, -2)
	row.Band:SetAllPoints()
	row.Band:Hide()
	row.NextFill = row:CreateTexture(nil, "BACKGROUND", nil, -1)
	row.NextFill:SetTexture(MEDIA .. "fade-left")
	row.NextFill:SetAllPoints()
	row.NextFill:Hide()
	row.NextBar = row:CreateTexture(nil, "ARTWORK")
	row.NextBar:SetPoint("TOPLEFT")
	row.NextBar:SetPoint("BOTTOMLEFT")
	row.NextBar:SetWidth(3)
	row.NextBar:Hide()

	row.Badge = row:CreateTexture(nil, "ARTWORK")
	row.Badge:SetTexture(MEDIA .. "ring")
	row.Badge:SetSize(16, 16)
	row.Badge:SetPoint("LEFT", 5, 0)
	row.BadgeFill = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.BadgeFill:SetTexture(MEDIA .. "circle")
	row.BadgeFill:SetAllPoints(row.Badge)
	row.Number = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.Number:SetPoint("CENTER", row.Badge, "CENTER", 0, 0)
	DR.ThemeText(row.Number)

	-- since 1.6.0 a quest of the log needs this boss (Quests.lua): the dot of the map, at the number
	row.QuestEdge = row:CreateTexture(nil, "OVERLAY", nil, 1)
	row.QuestEdge:SetTexture(MEDIA .. "circle")
	row.QuestEdge:SetSize(9, 9)
	row.QuestEdge:SetPoint("CENTER", row.Badge, "TOPRIGHT", -1, -1)
	row.QuestEdge:SetVertexColor(0.05, 0.04, 0.02, 0.95)
	row.QuestEdge:Hide()
	row.Quest = row:CreateTexture(nil, "OVERLAY", nil, 2)
	row.Quest:SetTexture(MEDIA .. "circle")
	row.Quest:SetSize(6, 6)
	row.Quest:SetPoint("CENTER", row.QuestEdge)
	row.Quest:Hide()

	row.Check = row:CreateTexture(nil, "OVERLAY")
	row.Check:SetTexture(MEDIA .. "check")
	row.Check:SetSize(14, 14)
	row.Check:SetPoint("RIGHT", -2, 0)
	-- since 1.8.0 the check is a button of its own (faint under the mouse while the stop is open), as a click on the row
	-- opens the guide of a boss that has one; the small play sign before it says which do
	row.Tick = rowButton(row, function()
		DR:ToggleStopDone(shown.key, DR:GetActiveRoute(shown.key), row.index)
	end, function() return row.done and L["Remove the checkmark"] or L["Mark as done"] end)
	row.Tick:SetPoint("RIGHT", 0, 0)
	row.Guide = rowButton(row, function()
		DR.GuidePage:Open(shown.key, DR:GetActiveRoute(shown.key), row.index)
	end, function() return L["Open the boss guide"] end)
	row.Guide:SetPoint("RIGHT", row.Tick, "LEFT", 0, 0)
	row.Guide.Icon = row.Guide:CreateTexture(nil, "OVERLAY")
	row.Guide.Icon:SetTexture(MEDIA .. "play")
	row.Guide.Icon:SetSize(10, 10)
	row.Guide.Icon:SetPoint("CENTER")

	row.Name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.Name:SetPoint("LEFT", row.Badge, "RIGHT", 6, 0)
	row.Name:SetPoint("RIGHT", row.Tick, "LEFT", -2, 0)
	row.Name:SetJustifyH("LEFT")
	row.Name:SetWordWrap(false)
	DR.ThemeText(row.Name)

	row:SetScript("OnEnter", function(self)
		self.over = true
		paintRow(self)
		DR:Fire("HIGHLIGHT_STOP", self.index)
		stopTip(self, self)
	end)
	row:SetScript("OnLeave", function(self)
		self.over = false
		paintRow(self)
		DR:Fire("HIGHLIGHT_STOP", nil)
		GameTooltip:Hide()
	end)
	row:SetScript("OnClick", function(self, button) clickStop(self.index, self.guided, button) end)
	rows[index] = row
	return row
end

-- The last runs of the shown dungeon in a tooltip (mouse on the run time).
local function showLastRuns(self)
	local runs = shown.key and DR.db.runs[shown.key]
	if not runs or #runs == 0 then return end
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
	GameTooltip:SetText(L["Last runs"], 1, 1, 1)
	for _, run in ipairs(runs) do
		GameTooltip:AddDoubleLine(date("%Y-%m-%d", run.date) .. "  " .. (run.route or ""), DR.FormatDuration(run.time),
			0.8, 0.8, 0.8, 1, 0.82, 0)
	end
	GameTooltip:Show()
end

-- Bosses down, and the optional and rare stops ticked off besides (mouse on the count, since 1.3.0).
local function showCount(self)
	local key = shown.key
	local route = key and DR:GetActiveRoute(key)
	if not route then return end
	local done, total, optional, rare = DR:CountBosses(key, route)
	if total == 0 then return end
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
	GameTooltip:SetText(L["Bosses down: %d/%d"]:format(done, total), 1, 1, 1)
	if optional > 0 or rare > 0 then
		GameTooltip:AddLine(L["+ %d optional, %d rare"]:format(optional, rare), 0.7, 0.7, 0.7)
	end
	GameTooltip:Show()
end

local function entranceEnter(self)
	local c = DR.Theme().linkHover
	self.Text:SetTextColor(c[1], c[2], c[3])
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText(L["Click: set a waypoint to the entrance"], 1, 1, 1, 1, true)
	GameTooltip:Show()
end

local function entranceLeave(self)
	local c = DR.Theme().link
	self.Text:SetTextColor(c[1], c[2], c[3])
	GameTooltip:Hide()
end

local function editRoute()
	local key = shown.key
	local route = DR:GetActiveRoute(key)
	if DR:IsBuiltIn(route) then
		local copy = DR:CopyRoute(key, route)
		DR:Print(L["The standard route stays unchanged. You are editing a copy: %s"], DR:GetRouteName(copy))
		DR.Editor:Start(key, copy)
	else
		DR.Editor:Start(key, route)
	end
end

-- What a style with a layout of its own can do (Looks.lua): the same calls as behind the header, the sidebar and the menus.
Window.Actions = {
	routes = function(owner) openRouteMenu(owner) end,
	floors = function(owner) openFloorMenu(owner) end,
	dungeons = function(owner)
		-- the pages take the mouse; with a controller the menus of the game, which it can steer
		if DR.ControllerUI() then openDungeonMenu(owner) else Window:ShowPage("dungeons") end
	end,
	options = function(owner)
		if DR.ControllerUI() then openSettingsMenu(owner) else Window:ShowPage("options") end
	end,
	map = function() -- from a page or a boss guide
		if guideOpen then DR.GuidePage:Close() else Window:ShowPage(nil) end
	end,
	choose = function(key) -- a dungeon of the page
		page = nil
		following = key == DR.currentKey
		layout()
		Window:ShowDungeon(key)
		Window:Refresh()
		view:Layout()
		if following then startCentering() end
	end,
	floor = function(floor) Window:SelectFloor(floor, true) end,
	step = function(delta) Window:StepFloor(delta) end,
	tick = function(index) DR:ToggleStopDone(shown.key, DR:GetActiveRoute(shown.key), index) end,
	guide = function(index) DR.GuidePage:Open(shown.key, DR:GetActiveRoute(shown.key), index) end,
	focus = function(index) Window:FocusStop(index) end,
	click = clickStop, tip = stopTip, lastRuns = showLastRuns, count = showCount,
	edit = editRoute, newRoute = newRoute, import = importRoute, export = exportRoute,
	restart = function() DR:ResetProgress(shown.key) end,
	waypoint = function() DR:SetEntranceWaypoint(shown.key) end,
	smaller = function() Window:OpenMini(shown.key) end,
	larger = function() Window:Open(shown.key, shown.floor) end,
	close = function() frame:Hide() end,
	closeMini = function() Window:CloseMini() end,
	settings = settingsList, access = accessors, resetWindow = resetGeometry,
	drag = function(handle, target, save) -- a part of the window (or the small map) that moves it
		handle:EnableMouse(true)
		handle:RegisterForDrag("LeftButton")
		handle:SetScript("OnDragStart", function() if not DR.db.lockWindow then target():StartMoving() end end)
		handle:SetScript("OnDragStop", function()
			target():StopMovingOrSizing()
			save()
		end)
	end,
	saveWindow = saveGeometry,
}

local function buildSidebar()
	sidebar = CreateFrame("Frame", nil, frame)
	sidebar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, -HEADER_H)
	sidebar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, PAD + 10)
	sidebar:SetWidth(SIDEBAR_W - PAD)

	sidebar.Level = sidebar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	sidebar.Level:SetPoint("TOPLEFT", 2, 0)
	sidebar.Level:SetJustifyH("LEFT")
	DR.ThemeText(sidebar.Level, "muted")
	-- run time and best time on the level line
	sidebar.Time = sidebar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	sidebar.Time:SetPoint("TOPRIGHT", 0, 0)
	sidebar.Time:SetJustifyH("RIGHT")
	DR.ThemeText(sidebar.Time, "muted")
	sidebar.Level:SetPoint("TOPRIGHT", sidebar.Time, "TOPLEFT", -6, 0)
	-- the last runs of the dungeon when the mouse rests on the times
	local timeHover = CreateFrame("Frame", nil, sidebar)
	timeHover:SetPoint("TOPLEFT", sidebar.Time, "TOPLEFT", -2, 2)
	timeHover:SetPoint("BOTTOMRIGHT", sidebar.Time, "BOTTOMRIGHT", 2, -2)
	timeHover:SetMouseMotionEnabled(true) -- the tooltip only, clicks go through
	timeHover:SetScript("OnEnter", showLastRuns)
	timeHover:SetScript("OnLeave", GameTooltip_Hide)
	sidebar.TimeHover = timeHover
	-- the bosses down beside the level (since 1.3.0, placeCount; in the style "Gilded" on the head line over the
	-- stops), the mouse on it tells the optional and rare stops ticked off besides
	sidebar.Count = sidebar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	sidebar.Count:SetPoint("TOPLEFT", 2, 0)
	sidebar.Count:SetJustifyH("LEFT")
	DR.ThemeText(sidebar.Count, "muted")
	local countHover = CreateFrame("Frame", nil, sidebar)
	countHover:SetPoint("TOPLEFT", sidebar.Count, "TOPLEFT", -2, 2)
	countHover:SetPoint("BOTTOMRIGHT", sidebar.Count, "BOTTOMRIGHT", 2, -2)
	countHover:SetMouseMotionEnabled(true)
	countHover:SetScript("OnEnter", showCount)
	countHover:SetScript("OnLeave", GameTooltip_Hide)
	sidebar.CountHover = countHover
	-- the way to the entrance, outside the dungeon
	local entrance = CreateFrame("Button", nil, sidebar)
	entrance:SetPoint("TOPLEFT", 2, -14)
	entrance:SetHeight(14)
	entrance.Text = entrance:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	entrance.Text:SetPoint("LEFT")
	DR.ThemeText(entrance.Text, "link")
	entrance:SetScript("OnClick", function() DR:SetEntranceWaypoint(shown.key) end)
	entrance:SetScript("OnEnter", entranceEnter)
	entrance:SetScript("OnLeave", entranceLeave)
	sidebar.Entrance = entrance

	-- the stops scroll when the window is too small for all of them
	local scroll = CreateFrame("ScrollFrame", nil, sidebar)
	scroll:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 0, LIST_Y)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local range = self:GetVerticalScrollRange()
		self:SetVerticalScroll(DR.Clamp(self:GetVerticalScroll() - delta * rowHeight() * 2, 0, range))
	end)
	local list = CreateFrame("Frame", nil, scroll)
	list:SetSize(SIDEBAR_W - PAD, 10)
	list:SetScale(DR.db.listScale or 1)
	scroll:SetScrollChild(list)
	scroll:SetScript("OnSizeChanged", function(_, width) list:SetWidth(width / list:GetScale()) end)
	sidebar.Scroll, sidebar.List = scroll, list

	sidebar.Empty = list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	sidebar.Empty:SetPoint("TOPLEFT", 0, -2)
	sidebar.Empty:SetPoint("TOPRIGHT", 0, -2)
	sidebar.Empty:SetJustifyH("LEFT")
	DR.ThemeText(sidebar.Empty, "muted")
	sidebar.Empty:SetSpacing(2)

	-- buttons under the list
	local bottom = CreateFrame("Frame", nil, sidebar)
	bottom:SetPoint("BOTTOMLEFT", 0, 0)
	bottom:SetPoint("BOTTOMRIGHT", 0, 0)
	bottom:SetHeight(24)
	sidebar.Bottom = bottom
	scroll:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT", 0, 6)

	sidebar.EditButton = makeButton(bottom, L["Edit"], 108)
	sidebar.EditButton:SetPoint("BOTTOMLEFT", 0, 0)
	sidebar.EditButton:SetScript("OnClick", editRoute)
	sidebar.ResetButton = makeButton(bottom, L["New run"], 108)
	sidebar.ResetButton:SetPoint("LEFT", sidebar.EditButton, "RIGHT", 6, 0)
	sidebar.ResetButton:SetScript("OnClick", function() DR:ResetProgress(shown.key) end)
	sidebar.ResetButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(L["Clears all checkmarks of this dungeon."], 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	sidebar.ResetButton:SetScript("OnLeave", GameTooltip_Hide)
	sidebar.NewButton = makeButton(bottom, L["New route"], 108)
	sidebar.NewButton:SetPoint("BOTTOMLEFT", 0, 0)
	sidebar.NewButton:SetScript("OnClick", newRoute)
	sidebar.ImportButton = makeButton(bottom, L["Import"], 108)
	sidebar.ImportButton:SetPoint("LEFT", sidebar.NewButton, "RIGHT", 6, 0)
	sidebar.ImportButton:SetScript("OnClick", importRoute)

	sidebar.Toolbar = DR.Editor:BuildToolbar(bottom)
	sidebar.Toolbar:SetPoint("BOTTOMLEFT", 0, 0)
	sidebar.Toolbar:SetPoint("BOTTOMRIGHT", 0, 0)
end

-- Dark, Parchment, Classic (since 1.3.0): the bosses down beside the level. Where the times on that line leave no
-- room for it (longer words in some languages), it stands on the line below at the right, free inside the dungeon.
local function placeCount()
	local count, text = sidebar.Count, sidebar.countText or ""
	count:ClearAllPoints()
	if text == "" then
		count:SetText("")
		return
	end
	local level, times = sidebar.Level:GetText() or "", sidebar.Time:GetText() or ""
	local x = level ~= "" and (2 + sidebar.Level:GetStringWidth() + 8) or 2
	count:SetText(level ~= "" and ("\194\183  " .. text) or text)
	local room = sidebar:GetWidth() - x - (times ~= "" and (sidebar.Time:GetStringWidth() + 6) or 0)
	if count:GetStringWidth() <= room then
		count:SetPoint("TOPLEFT", sidebar, "TOPLEFT", x, 0)
	else
		count:SetText(text)
		count:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", 0, -14)
	end
end

local function refreshSidebar()
	local key = shown.key
	local route = DR:GetActiveRoute(key)
	local editing = DR.Editor:IsEditing(key, route)
	local levelText = DR:GetLevelText(key) or ""
	local color = DR:GetLevelColor(key, DR.PlayerLevel())
	sidebar.Level:SetText(color and ("|cff" .. color .. levelText .. "|r") or levelText)
	local zone = DR:GetEntranceZone(key)
	local inside = key == DR.currentKey
	local orn = ornate()
	sidebar.Entrance.Text:SetText(zone and L["Entrance: %s"]:format(zone) or "")
	sidebar.Entrance:SetWidth(sidebar.Entrance.Text:GetStringWidth() + 4)
	sidebar.Entrance:SetShown(zone ~= nil and not inside and not orn)
	if orn then
		-- style "Gilded": level and entrance under the title
		local o = frame.Ornate
		o.Level:SetText(color and ("|cff" .. color .. levelText .. "|r") or levelText)
		o.Entrance.Text:SetText(zone and ("   \194\183   " .. L["Entrance: %s"]:format(zone)) or "")
		o.Entrance:SetWidth(o.Entrance.Text:GetStringWidth() + 4)
		o.Entrance:SetShown(zone ~= nil and not inside)
	end
	Window:UpdateTime()
	for _, row in ipairs(rows) do
		row:Hide()
	end
	sidebar.Empty:Hide()
	sidebar.EditButton:Hide()
	sidebar.ResetButton:Hide()
	sidebar.NewButton:Hide()
	sidebar.ImportButton:Hide()
	sidebar.Toolbar:Hide()

	local y = 0
	frame.Ornate.StopsCount:SetText("")
	sidebar.countText = nil
	if not route then
		sidebar.Empty:SetText(L["No route for this dungeon yet. Create one or import a route text."])
		sidebar.Empty:Show()
		y = -sidebar.Empty:GetStringHeight() - 4
		sidebar.NewButton:Show()
		sidebar.ImportButton:Show()
		sidebar.Bottom:SetHeight(24)
	else
		local labels = DR:GetStopLabels(route)
		local nextIndex = DR:GetNextStopIndex(key, route)
		local theme = DR.Theme()
		local height = rowHeight()
		for i, stop in ipairs(route.stops) do
			local row = rows[i] or makeRow(i)
			row:SetHeight(height)
			row.Tick:SetHeight(height)
			row.Guide:SetHeight(height)
			row.index = i
			row.floor = stop.floor
			row.stopName = DR:GetStopName(stop)
			row.auto = stop.encounters ~= nil
			row.note = DR.LocText(stop, "note")
			row.otherFloor = not DR.OnFloor(stop, shown.floor)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, y)
			row:SetPoint("TOPRIGHT", 0, y)
			row.Number:SetText(labels[i])
			row.Name:SetText(row.stopName)
			local done = DR:IsStopDone(key, route, i)
			row.done = done
			local guide = DR.Guide and DR.Guide:KeyOf(stop) ~= nil
			row.guided = guide and DR.db.bossClick ~= "done"
			row.Guide:SetShown(guide)
			row.Name:SetPoint("RIGHT", guide and row.Guide or row.Tick, "LEFT", -2, 0)
			row.questGoals = DR.db.showQuests ~= false and DR.QuestGoals and DR.QuestGoals:AtStop(key, stop) or nil
			DR.PaintQuestMark(row.Quest, row.questGoals, 3)
			row.QuestEdge:SetShown(row.questGoals ~= nil)
			if orn then
				-- the next stop on a warm row of its own (nextBase), the others banded
				local b, f, e, c = i == nextIndex and orn.nextBase or orn.band, orn.nextFill, orn.nextBar, orn.check
				row.Band:SetColorTexture(b[1], b[2], b[3], b[4])
				row.NextFill:SetVertexColor(f[1], f[2], f[3], f[4])
				row.NextBar:SetColorTexture(e[1], e[2], e[3], e[4])
				row.Check:SetVertexColor(c[1], c[2], c[3])
			else
				row.Check:SetVertexColor(1, 1, 1)
			end
			paintRow(row)
			row.Band:SetShown(orn ~= nil and (i == nextIndex or i % 2 == 0))
			row.NextFill:SetShown(orn ~= nil and i == nextIndex)
			row.NextBar:SetShown(orn ~= nil and i == nextIndex)
			local k = theme.kinds[stop.kind] or theme.kinds.boss
			row.Badge:SetVertexColor(k[1], k[2], k[3])
			row.Number:SetTextColor(k[1], k[2], k[3])
			local c = done and theme.done or i == nextIndex and theme.next or row.otherFloor and theme.dim or theme.text
			row.Name:SetTextColor(c[1], c[2], c[3])
			local f, h = theme.badgeFill, theme.highlight
			row.BadgeFill:SetVertexColor(f[1], f[2], f[3], f[4])
			row.Highlight:SetColorTexture(h[1], h[2], h[3], h[4])
			row.Hover:SetColorTexture(h[1], h[2], h[3], h[4])
			row:Show()
			y = y - height
		end
		-- bosses down of all bosses, as the small display counts (since 1.3.0; before every stop counted here)
		local doneBosses, bosses = DR:CountBosses(key, route)
		sidebar.countText = bosses > 0 and (doneBosses .. "/" .. bosses) or ""
		frame.Ornate.StopsCount:SetText(sidebar.countText)
		if #route.stops == 0 then
			sidebar.Empty:SetText(L["This route has no stops yet."])
			sidebar.Empty:Show()
			y = -sidebar.Empty:GetStringHeight() - 4
		end
		if editing then
			sidebar.Toolbar:Refresh()
			sidebar.Toolbar:Show()
			sidebar.Bottom:SetHeight(sidebar.Toolbar:GetHeight())
		else
			sidebar.EditButton:Show()
			sidebar.ResetButton:Show()
			sidebar.Bottom:SetHeight(24)
		end
	end
	sidebar.List:SetHeight(math.max(10, -y))
	placeCount()
end

-- Style "Gilded" ----------------------------------------------------------------------------------
-- The gold frame is the window's backdrop (Theme.lua). Here: a soft shadow around the window, light
-- from the top and darker edges, stones on the corners, the title plate on the top edge, the logo with
-- the dungeon as title (click: choose a dungeon) and below its level and entrance, the floors as tabs
-- standing on the map's frame, the map set in, a head line over the stops and a footer with the run
-- time. Hidden in the other styles, where the header holds the dungeon and floor choice and the
-- sidebar the level, the times and the entrance.

-- A divider: a line fading out at both ends (media\rule), coloured by styleOrnate.
local function makeLine(parent)
	local line = parent:CreateTexture(nil, "ARTWORK")
	line:SetTexture(MEDIA .. "rule")
	line:SetHeight(1)
	return line
end

-- The chosen tab: bright text, a gold line at its foot and a soft round light rising from it; the
-- others quieter, under the mouse a little brighter with a faint line.
local function tabColors(tab)
	local t = DR.Theme()
	local orn = t.ornate
	local line, glow = orn.tabLine, orn.tabGlow
	tab.Line:SetColorTexture(line[1], line[2], line[3], line[4])
	tab.Line:SetAlpha(tab.selected and 1 or 0.4)
	tab.Line:SetShown(tab.selected or tab.hover)
	tab.Glow:SetVertexColor(glow[1], glow[2], glow[3], glow[4])
	tab.Glow:SetShown(tab.selected)
	local c = tab.selected and t.title or tab.hover and t.accent or t.dim
	tab.Text:SetTextColor(c[1], c[2], c[3])
end

local function makeTab(index)
	local tab = CreateFrame("Button", nil, frame.Ornate)
	tab:SetHeight(24)
	-- the upper half of the round light (media\glow): brightest in the middle of the tab's foot
	tab.Glow = tab:CreateTexture(nil, "BACKGROUND")
	tab.Glow:SetTexture(MEDIA .. "glow")
	tab.Glow:SetTexCoord(0, 1, 0, 0.5)
	tab.Glow:SetPoint("BOTTOMLEFT", 6, 0)
	tab.Glow:SetPoint("BOTTOMRIGHT", -6, 0)
	tab.Glow:SetHeight(16)
	tab.Line = tab:CreateTexture(nil, "ARTWORK")
	tab.Line:SetPoint("BOTTOMLEFT", 4, 0)
	tab.Line:SetPoint("BOTTOMRIGHT", -4, 0)
	tab.Line:SetHeight(2)
	tab.Text = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	tab.Text:SetPoint("LEFT", 10, 1)
	tab.Text:SetPoint("RIGHT", -10, 1)
	tab.Text:SetWordWrap(false)
	DR.ThemeText(tab.Text)
	tab:SetScript("OnClick", function(self) Window:SelectFloor(self.floor, true) end)
	tab:SetScript("OnEnter", function(self)
		self.hover = true
		tabColors(self)
	end)
	tab:SetScript("OnLeave", function(self)
		self.hover = false
		tabColors(self)
	end)
	frame.Ornate.Tabs[index] = tab
	return tab
end

local function buildOrnate()
	local o = CreateFrame("Frame", nil, frame)
	o:SetAllPoints()
	o:SetFrameLevel(frame:GetFrameLevel() + 3)
	frame.Ornate = o
	-- the gold frame itself is the window's backdrop (Theme.lua); on the window, under everything in
	-- it: darker towards the edges and a soft light from the top
	o.Vignette = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
	o.Vignette:SetTexture(MEDIA .. "vignette")
	o.Vignette:SetPoint("TOPLEFT", 4, -4)
	o.Vignette:SetPoint("BOTTOMRIGHT", -4, 4)
	o.Glow = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
	o.Glow:SetTexture(MEDIA .. "fade-top")
	o.Glow:SetPoint("TOPLEFT", 4, -4)
	o.Glow:SetPoint("TOPRIGHT", -4, -4)
	o.Glow:SetHeight(ORNATE_HEADER_H + 24)
	-- a soft shadow around the window, outside it and 3 lower (light from the top): four corners (one
	-- picture, turned by its texture coordinates) and four sides
	o.Shadow = {}
	local S, DROP = 14, -3
	for _, part in ipairs({
		{ "shadow-corner", "BOTTOMRIGHT", "TOPLEFT", { 0, 0, 0, 1, 1, 0, 1, 1 } },
		{ "shadow-corner", "BOTTOMLEFT", "TOPRIGHT", { 1, 0, 1, 1, 0, 0, 0, 1 } },
		{ "shadow-corner", "TOPRIGHT", "BOTTOMLEFT", { 0, 1, 0, 0, 1, 1, 1, 0 } },
		{ "shadow-corner", "TOPLEFT", "BOTTOMRIGHT", { 1, 1, 1, 0, 0, 1, 0, 0 } },
		{ "fade-bottom", "BOTTOMLEFT", "TOPLEFT", "BOTTOMRIGHT", "TOPRIGHT" },
		{ "fade-top", "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT" },
		{ "fade-right", "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT" },
		{ "fade-left", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" },
	}) do
		local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
		shadow:SetTexture(MEDIA .. part[1])
		shadow:SetPoint(part[2], frame, part[3], 0, DROP)
		if type(part[4]) == "table" then
			shadow:SetSize(S, S)
			shadow:SetTexCoord(unpack(part[4]))
		else
			shadow:SetPoint(part[4], frame, part[5], 0, DROP)
			if part[1] == "fade-bottom" or part[1] == "fade-top" then
				shadow:SetHeight(S)
			else
				shadow:SetWidth(S)
			end
		end
		o.Shadow[#o.Shadow + 1] = shadow
	end
	-- a stone on each corner, set on the middle of the gold band
	o.Gems = {}
	for i, point in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
		local gem = o:CreateTexture(nil, "OVERLAY")
		gem:SetTexture(MEDIA .. "gem")
		gem:SetSize(20, 20)
		gem:SetPoint("CENTER", frame, point, i % 2 == 1 and 2 or -2, i <= 2 and -2 or 2)
		o.Gems[i] = gem
	end
	-- the title plate on the top edge: pointed ends, dark with a gold rim, the addon's name between
	-- two small stones. Its own frame level above the decoration and opaque, so the window's gold
	-- band runs under it and never through the name.
	local plate = CreateFrame("Frame", nil, o)
	plate:SetFrameLevel(o:GetFrameLevel() + 8)
	plate:SetPoint("CENTER", frame, "TOP", 0, -2)
	plate:SetHeight(26)
	for key, part in pairs({ Left = { 0, 0.25 }, Middle = { 0.25, 0.75 }, Right = { 0.75, 1 } }) do
		local tex = plate:CreateTexture(nil, "ARTWORK")
		tex:SetTexture(MEDIA .. "plate")
		tex:SetTexCoord(part[1], part[2], 0, 1)
		plate[key] = tex
	end
	plate.Left:SetPoint("TOPLEFT")
	plate.Left:SetPoint("BOTTOMLEFT")
	plate.Left:SetWidth(26)
	plate.Right:SetPoint("TOPRIGHT")
	plate.Right:SetPoint("BOTTOMRIGHT")
	plate.Right:SetWidth(26)
	plate.Middle:SetPoint("TOPLEFT", plate.Left, "TOPRIGHT")
	plate.Middle:SetPoint("BOTTOMRIGHT", plate.Right, "BOTTOMLEFT")
	plate.Text = plate:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	plate.Text:SetPoint("CENTER", 0, 0)
	plate.Text:SetText(L["Forever Dungeon Routes"]:upper())
	-- quieter than the dungeon's name below it
	DR.ThemeText(plate.Text, "accent")
	plate:SetWidth(plate.Text:GetStringWidth() + 96)
	plate.Gems = {}
	for i, side in ipairs({ "LEFT", "RIGHT" }) do
		local gem = plate:CreateTexture(nil, "OVERLAY")
		gem:SetTexture(MEDIA .. "gem")
		gem:SetSize(10, 10)
		gem:SetPoint("CENTER", plate, side, i == 1 and 30 or -30, 0)
		plate.Gems[i] = gem
	end
	o.Plate = plate
	-- the logo, the dungeon as title and below its level and the way to the entrance
	o.Logo = o:CreateTexture(nil, "ARTWORK")
	o.Logo:SetTexture(MEDIA .. "icon")
	o.Logo:SetSize(34, 34)
	o.Logo:SetPoint("TOPLEFT", frame, "TOPLEFT", ORNATE_PAD + 2, -20)
	local title = CreateFrame("Button", nil, o)
	title:SetPoint("TOPLEFT", o.Logo, "TOPRIGHT", 10, 3)
	title:SetHeight(24)
	title.Text = title:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	title.Text:SetPoint("LEFT")
	title.Text:SetWordWrap(false)
	DR.ThemeText(title.Text, "title")
	title.Arrow = title:CreateTexture(nil, "OVERLAY")
	title.Arrow:SetTexture(MEDIA .. "chevron")
	title.Arrow:SetSize(14, 14)
	title.Arrow:SetPoint("LEFT", title.Text, "RIGHT", 6, -1)
	DR.ThemeIcon(title.Arrow, "arrow")
	title:SetScript("OnClick", openDungeonMenu)
	title:SetScript("OnEnter", function(self)
		local c = DR.Theme().iconHover
		self.Arrow:SetVertexColor(c[1], c[2], c[3])
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L["Choose a dungeon"], 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	title:SetScript("OnLeave", function(self)
		local c = DR.Theme().arrow
		self.Arrow:SetVertexColor(c[1], c[2], c[3])
		GameTooltip:Hide()
	end)
	o.Title = title
	o.Level = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	o.Level:SetPoint("TOPLEFT", o.Logo, "TOPRIGHT", 10, -24)
	DR.ThemeText(o.Level, "text")
	local entrance = CreateFrame("Button", nil, o)
	entrance:SetPoint("LEFT", o.Level, "RIGHT", 0, 0)
	entrance:SetHeight(14)
	entrance.Text = entrance:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	entrance.Text:SetPoint("LEFT")
	DR.ThemeText(entrance.Text, "link")
	entrance:SetScript("OnClick", function() DR:SetEntranceWaypoint(shown.key) end)
	entrance:SetScript("OnEnter", entranceEnter)
	entrance:SetScript("OnLeave", entranceLeave)
	o.Entrance = entrance
	-- the floors as tabs, standing on the map's frame (refreshOrnate)
	o.Tabs = {}
	-- the map set into the window: a gold line and outside it a dark one, inside a soft shadow
	o.MapFrame = CreateFrame("Frame", nil, o, "BackdropTemplate")
	o.MapFrame:SetPoint("TOPLEFT", view.frame, "TOPLEFT", -1, 1)
	o.MapFrame:SetPoint("BOTTOMRIGHT", view.frame, "BOTTOMRIGHT", 1, -1)
	o.MapFrame:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
	o.MapEdge = CreateFrame("Frame", nil, o, "BackdropTemplate")
	o.MapEdge:SetPoint("TOPLEFT", view.frame, "TOPLEFT", -2, 2)
	o.MapEdge:SetPoint("BOTTOMRIGHT", view.frame, "BOTTOMRIGHT", 2, -2)
	o.MapEdge:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
	o.Shade = {}
	for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		local shade = o.MapFrame:CreateTexture(nil, "ARTWORK")
		shade:SetTexture(MEDIA .. "fade-" .. side:lower())
		if i <= 2 then
			shade:SetPoint(side .. "LEFT", view.frame, side .. "LEFT", 0, 0)
			shade:SetPoint(side .. "RIGHT", view.frame, side .. "RIGHT", 0, 0)
			shade:SetHeight(12)
		else
			shade:SetPoint("TOP" .. side, view.frame, "TOP" .. side, 0, 0)
			shade:SetPoint("BOTTOM" .. side, view.frame, "BOTTOM" .. side, 0, 0)
			shade:SetWidth(12)
		end
		o.Shade[i] = shade
	end
	-- the head line over the stops: how many are done
	o.StopsHead = sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	o.StopsHead:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 2, -32)
	o.StopsHead:SetText(L["Stops"]:upper())
	DR.ThemeText(o.StopsHead, "title")
	o.StopsCount = sidebar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	o.StopsCount:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -2, -32)
	DR.ThemeText(o.StopsCount, "muted")
	-- the mouse on the count: the optional and rare stops ticked off besides (since 1.3.0)
	local countHover = CreateFrame("Frame", nil, sidebar)
	countHover:SetPoint("TOPLEFT", o.StopsCount, "TOPLEFT", -2, 2)
	countHover:SetPoint("BOTTOMRIGHT", o.StopsCount, "BOTTOMRIGHT", 2, -2)
	countHover:SetMouseMotionEnabled(true)
	countHover:SetScript("OnEnter", showCount)
	countHover:SetScript("OnLeave", GameTooltip_Hide)
	o.CountHover = countHover
	o.StopsLine = makeLine(sidebar)
	o.StopsLine:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 0, -46)
	o.StopsLine:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", 0, -46)
	-- the footer, above the frame's inner line: the addon, the run time and the best time
	o.FootLine = makeLine(o)
	o.FootLine:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", ORNATE_PAD, FOOTER_H)
	o.FootLine:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -ORNATE_PAD, FOOTER_H)
	o.FootIcon = o:CreateTexture(nil, "ARTWORK")
	o.FootIcon:SetTexture(MEDIA .. "icon")
	o.FootIcon:SetSize(14, 14)
	o.FootIcon:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", ORNATE_PAD + 2, 9)
	o.FootName = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	o.FootName:SetPoint("LEFT", o.FootIcon, "RIGHT", 6, 0)
	o.FootName:SetText(L["Forever Dungeon Routes"])
	DR.ThemeText(o.FootName, "muted")
	o.FootTime = o:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	o.FootTime:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(ORNATE_PAD + 16), 11)
	DR.ThemeText(o.FootTime, "muted")
	local timeHover = CreateFrame("Frame", nil, o)
	timeHover:SetPoint("TOPLEFT", o.FootTime, "TOPLEFT", -2, 2)
	timeHover:SetPoint("BOTTOMRIGHT", o.FootTime, "BOTTOMRIGHT", 2, -2)
	timeHover:SetMouseMotionEnabled(true)
	timeHover:SetScript("OnEnter", showLastRuns)
	timeHover:SetScript("OnLeave", GameTooltip_Hide)
	o.TimeHover = timeHover
end

-- Shows or hides the decoration for the chosen style and colours it.
styleOrnate = function()
	local o, t = frame.Ornate, DR.Theme()
	local orn = t.ornate
	o:SetShown(orn ~= nil)
	for _, region in ipairs({ o.StopsHead, o.StopsCount, o.CountHover, o.StopsLine, o.Vignette, o.Glow }) do
		region:SetShown(orn ~= nil)
	end
	sidebar.Count:SetShown(orn == nil)
	sidebar.CountHover:SetShown(orn == nil)
	for _, shadow in ipairs(o.Shadow) do
		shadow:SetShown(orn ~= nil)
		if orn then
			local c = orn.dropShadow
			shadow:SetVertexColor(c[1], c[2], c[3], c[4])
		end
	end
	frame.DungeonButton:SetShown(orn == nil and not guideOpen)
	o.MapFrame:SetShown(not guideOpen)
	o.MapEdge:SetShown(not guideOpen)
	sidebar.Level:SetShown(orn == nil)
	sidebar.Time:SetShown(orn == nil)
	sidebar.TimeHover:SetShown(orn == nil)
	frame.Close:ClearAllPoints()
	frame.Grip:ClearAllPoints()
	if orn then
		frame.Close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(ORNATE_PAD + 2), -22)
		-- the grip smaller and inside the frame's inner line
		frame.Grip:SetSize(12, 12)
		frame.Grip:SetPoint("BOTTOMRIGHT", -10, 10)
		frame.Grip.Icon:SetAlpha(0.6)
		-- the plate and the corner stones reach beyond the window: keep them on the screen
		frame:SetClampRectInsets(-9, 9, 13, -9)
	else
		frame.Close:SetPoint("RIGHT", frame.Header, "RIGHT", -PAD, -1)
		frame.Grip:SetSize(16, 16)
		frame.Grip:SetPoint("BOTTOMRIGHT", -2, 2)
		frame.Grip.Icon:SetAlpha(1)
		frame:SetClampRectInsets(0, 0, 0, 0)
	end
	if mini then
		mini.Grip:ClearAllPoints()
		mini.Grip:SetPoint("BOTTOMRIGHT", orn and -5 or -1, orn and 5 or 1)
		if view.frame:GetParent() == mini then
			Window:AnchorMiniMap()
		end
	end
	if not orn then return end
	local trim = orn.trim
	o.MapFrame:SetBackdropBorderColor(trim[1], trim[2], trim[3], trim[4])
	o.MapEdge:SetBackdropBorderColor(0, 0, 0, 0.85)
	for _, line in ipairs({ o.FootLine, o.StopsLine }) do
		line:SetVertexColor(trim[1], trim[2], trim[3], trim[4])
	end
	local v, g, s = orn.vignette, orn.glow, orn.shade
	o.Vignette:SetVertexColor(v[1], v[2], v[3], v[4])
	o.Glow:SetVertexColor(g[1], g[2], g[3], g[4])
	for _, shade in ipairs(o.Shade) do shade:SetVertexColor(s[1], s[2], s[3], s[4]) end
	for _, tab in ipairs(o.Tabs) do tabColors(tab) end
end

-- Title and floor tabs of the style "Gilded"; true where the tabs replace the floor choice (several
-- floors whose tabs fit in a row).
local function refreshOrnate(dungeon, index)
	local o = frame.Ornate
	if not ornate() then return false end
	o.Title.Text:SetText(DR:GetKeyName(shown.key))
	o.Title:SetWidth(o.Title.Text:GetStringWidth() + 22)
	local floors = dungeon.floors
	local several = #floors > 1
	local x = ORNATE_PAD
	for i = 1, math.max(#floors, #o.Tabs) do
		local tab = o.Tabs[i]
		if several and i <= #floors and not guideOpen then
			tab = tab or makeTab(i)
			tab.floor = floors[i]
			tab.selected = i == index
			tab:SetWidth(252) -- its text stands between its edges: measured with room for the widest
			tab.Text:SetText(i .. ". " .. DR:GetFloorName(floors[i]))
			local w = math.min(tab.Text:GetStringWidth() + 22, 230)
			tab:SetWidth(w)
			tab:ClearAllPoints()
			-- standing on the map's frame (2 above the map: its dark and its gold line)
			tab:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", x, -(ORNATE_HEADER_H - 2))
			x = x + w + 4
			tabColors(tab)
			tab:Show()
		elseif tab then
			tab:Hide()
		end
	end
	local fits = several and x - 4 <= frame:GetWidth() - ORNATE_PAD
	if several and not fits and not guideOpen then
		for i = 1, #floors do o.Tabs[i]:Hide() end
	end
	return fits
end

-- Locked (since 1.3.2, a wish on CurseForge: "the window can't be moved/resized, and doesn't close when I hit ESC"):
-- the window and the small map stay where they are and keep their size, and Escape no longer closes the window, which
-- for that leaves UISpecialFrames; the padlock on the map switches it (MapView.lua). X, /fdr and the key still close it.
local function applyLock()
	local locked = DR.db.lockWindow == true
	local at
	for i, name in ipairs(UISpecialFrames) do
		if name == "ForeverDungeonRoutesFrame" then at = i end
	end
	if locked and at then
		table.remove(UISpecialFrames, at)
	elseif not locked and not at then
		table.insert(UISpecialFrames, "ForeverDungeonRoutesFrame")
	end
	if frame then frame.Grip:SetShown(not locked) end
	if mini then mini.Grip:SetShown(not locked) end
	if view then view:UpdateLock() end
end

function DR:SetLocked(on)
	self.db.lockWindow = on and true or false
	self:Fire("SETTINGS_CHANGED", "lockWindow")
end

-- Building --------------------------------------------------------------------------------------

local function build()
	frame = CreateFrame("Frame", "ForeverDungeonRoutesFrame", UIParent, "BackdropTemplate")
	DR.StyleBox(frame, 0.96)
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:SetResizable(true)
	frame:SetResizeBounds(MIN_W, MIN_H)
	frame:SetDontSavePosition(true)
	frame:EnableMouse(true)
	frame:Hide()
	-- Escape closes the window unless it is locked (applyLock at the end of build)
	restoreGeometry()
	frame:SetAlpha(DR.db.alpha or 1)
	frame:SetScript("OnSizeChanged", function()
		if frame.look and not (mini and view.frame:GetParent() == mini) then
			layout()
			Window:Refresh()
		end
	end)
	frame:SetScript("OnHide", function()
		DR:Fire("WINDOW_HIDDEN")
		if page then
			page = nil
			layout()
		end
		-- closed by Escape, X, /fdr or the key, not hidden along with the whole screen (the frame then stays shown itself)
		if backToMini and not toMini and not frame:IsShown() then
			backToMini = false
			if DR.currentKey then Window:OpenMini(DR.currentKey, true) end
		end
	end)
	-- the run time goes on while the window is open
	local ticker = 0
	frame:SetScript("OnUpdate", function(_, elapsed)
		ticker = ticker + elapsed
		if ticker >= 1 then
			ticker = 0
			Window:UpdateTime()
		end
	end)

	local header = CreateFrame("Frame", nil, frame)
	header:SetPoint("TOPLEFT", 0, 0)
	header:SetPoint("TOPRIGHT", 0, 0)
	header:SetHeight(HEADER_H)
	header:EnableMouse(true)
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function() if not DR.db.lockWindow then frame:StartMoving() end end)
	header:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		saveGeometry()
	end)
	frame.Header = header

	frame.DungeonButton = makeDropButton(header, 200)
	frame.DungeonButton:SetPoint("LEFT", PAD, -1)
	frame.DungeonButton.tooltip = L["Choose a dungeon"]
	frame.DungeonButton:SetScript("OnClick", openDungeonMenu)

	frame.FloorPrev = makeButton(header, "<", 22)
	frame.FloorPrev:SetHeight(22)
	frame.FloorPrev:SetPoint("LEFT", frame.DungeonButton, "RIGHT", 8, 0)
	frame.FloorPrev:SetScript("OnClick", function() Window:StepFloor(-1) end)
	frame.FloorButton = makeDropButton(header, 180)
	frame.FloorButton:SetPoint("LEFT", frame.FloorPrev, "RIGHT", 2, 0)
	frame.FloorButton.tooltip = L["Choose the map level"]
	frame.FloorButton:SetScript("OnClick", openFloorMenu)
	frame.FloorNext = makeButton(header, ">", 22)
	frame.FloorNext:SetHeight(22)
	frame.FloorNext:SetPoint("LEFT", frame.FloorButton, "RIGHT", 2, 0)
	frame.FloorNext:SetScript("OnClick", function() Window:StepFloor(1) end)

	frame.Close = makeButton(header, "X", 22, "close")
	frame.Close:SetHeight(22)
	frame.Close:SetPoint("RIGHT", -PAD, -1)
	frame.Close:SetScript("OnClick", function() frame:Hide() end)
	frame.Gear = makeIconButton(header, "gear", 20)
	frame.Gear:SetPoint("RIGHT", frame.Close, "LEFT", -8, 0)
	frame.Gear:SetScript("OnClick", openSettingsMenu)
	frame.Smaller = makeButton(header, "-", 22, "minus")
	frame.Smaller:SetHeight(22)
	frame.Smaller:SetPoint("RIGHT", frame.Gear, "LEFT", -8, 0)
	frame.Smaller:SetScript("OnClick", function() Window:OpenMini(shown.key) end)
	frame.Smaller:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L["Small map"], 1, 1, 1)
		GameTooltip:Show()
	end)
	frame.Smaller:SetScript("OnLeave", GameTooltip_Hide)

	view = DR.MapView
	view:Create(frame)
	for _, script in ipairs({ "OnMouseDown", "OnMouseUp", "OnMouseWheel" }) do
		view.frame:HookScript(script, function(_, button) usedByHand(script, button) end) -- made further down
	end
	buildSidebar()
	frame.Sidebar = sidebar

	frame.RouteButton = makeDropButton(sidebar, 210)
	frame.RouteButton.tooltip = L["Choose, copy, share or import routes"]
	frame.RouteButton:SetScript("OnClick", openRouteMenu)

	local grip = CreateFrame("Button", nil, frame)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -2, 2)
	grip:SetFrameLevel(frame:GetFrameLevel() + 50)
	grip.Icon = grip:CreateTexture(nil, "OVERLAY")
	grip.Icon:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip.Icon:SetAllPoints()
	DR.ThemeIcon(grip.Icon, "grip")
	grip.Highlight = grip:CreateTexture(nil, "HIGHLIGHT")
	grip.Highlight:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip.Highlight:SetAllPoints()
	DR.ThemeIcon(grip.Highlight, "gripHover")
	grip:SetScript("OnMouseDown", function() if not DR.db.lockWindow then frame:StartSizing("BOTTOMRIGHT") end end)
	grip:SetScript("OnMouseUp", function()
		frame:StopMovingOrSizing()
		saveGeometry()
	end)
	frame.Grip = grip

	buildOrnate()
	layout()
	applyLock()
end

-- Small map -------------------------------------------------------------------------------------
-- On entering a dungeon (setting onEnter = "mini") the map shows small and slightly transparent at
-- the right edge of the screen, without header and stop list: the map view moves into a frame of
-- its own and follows the run as in the window. "+" takes it back into the window, X and leaving the
-- dungeon close it.

local MINI_W, MINI_H, MINI_BAR = 320, 236, 20
local MINI_MIN_W, MINI_MIN_H = 200, 150
local MINI_ALPHA = 0.75 -- fully visible while the mouse is over it, with the setting miniSolid always (since 1.7.3)
local MINI_GROUND = 0.9 -- the small map's own ground, times its "background" setting (since 1.3.9: at 0 see-through)

-- The small map's own ground at the strength of its background setting (since 1.3.9): whenever it opens and when it
-- changes; DR.SetBoxAlpha keeps it through a change of style.
local function applyMiniGround()
	if not mini then return end
	DR.SetBoxAlpha(mini, MINI_GROUND * DR.MapAlpha())
	local look = DR.Look()
	if look and look.MiniGround then DR.TryLook(look, "MiniGround", DR.MapAlpha()) end
end

local function saveMiniGeometry()
	local point, _, relativePoint, x, y = mini:GetPoint(1)
	local g = DR.db.mini
	g.point, g.relativePoint, g.x, g.y = point, relativePoint, x, y
	g.width, g.height = mini:GetWidth(), mini:GetHeight()
end

restoreMiniGeometry = function()
	local g = DR.db.mini
	mini:ClearAllPoints()
	if g.point then
		mini:SetPoint(g.point, UIParent, g.relativePoint or g.point, g.x or 0, g.y or 0)
	else
		mini:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -240)
	end
	mini:SetSize(math.max(MINI_MIN_W, g.width or MINI_W), math.max(MINI_MIN_H, g.height or MINI_H))
end

local function buildMini()
	mini = CreateFrame("Frame", "ForeverDungeonRoutesMini", UIParent, "BackdropTemplate")
	DR.StyleBox(mini, MINI_GROUND, "small") -- times the background setting in Window:OpenMini
	mini:SetFrameStrata("MEDIUM")
	mini:SetClampedToScreen(true)
	mini:SetMovable(true)
	mini:SetResizable(true)
	mini:SetResizeBounds(MINI_MIN_W, MINI_MIN_H)
	mini:SetDontSavePosition(true)
	mini:EnableMouse(true)
	mini:Hide()
	restoreMiniGeometry()
	-- the map takes the mouse, so the frame asks itself whether the mouse is over it
	local function fade()
		mini:SetAlpha((DR.db.miniSolid or mini:IsMouseOver()) and 1 or MINI_ALPHA)
	end
	fade()
	local ticker = 0
	mini:SetScript("OnUpdate", function(_, elapsed)
		ticker = ticker + elapsed
		if ticker < 0.1 then return end
		ticker = 0
		fade()
	end)

	local bar = CreateFrame("Frame", nil, mini)
	mini.Bar = bar
	bar:SetPoint("TOPLEFT", 0, 0)
	bar:SetPoint("TOPRIGHT", 0, 0)
	bar:SetHeight(MINI_BAR)
	bar:EnableMouse(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function() if not DR.db.lockWindow then mini:StartMoving() end end)
	bar:SetScript("OnDragStop", function()
		mini:StopMovingOrSizing()
		saveMiniGeometry()
	end)
	mini.Close = makeButton(bar, "X", 18, "close")
	mini.Close:SetHeight(16)
	mini.Close:SetPoint("RIGHT", -3, 0)
	mini.Close:SetScript("OnClick", function() Window:CloseMini() end)
	mini.Larger = makeButton(bar, "+", 18, "plus")
	mini.Larger:SetHeight(16)
	mini.Larger:SetPoint("RIGHT", mini.Close, "LEFT", -3, 0)
	mini.Larger:SetScript("OnClick", function() Window:Open(shown.key, shown.floor) end)
	mini.Larger:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L["Larger map"], 1, 1, 1)
		GameTooltip:Show()
	end)
	mini.Larger:SetScript("OnLeave", GameTooltip_Hide)
	mini.Title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	mini.Title:SetPoint("LEFT", 7, 0)
	mini.Title:SetPoint("RIGHT", mini.Larger, "LEFT", -6, 0)
	mini.Title:SetJustifyH("LEFT")
	mini.Title:SetWordWrap(false)
	DR.ThemeText(mini.Title, "title")

	-- the grip in the lower right corner changes the size, above the map and its buttons
	local grip = CreateFrame("Button", nil, mini)
	grip:SetSize(12, 12)
	grip:SetPoint("BOTTOMRIGHT", -1, 1)
	grip:SetFrameLevel(mini:GetFrameLevel() + 100)
	grip.Icon = grip:CreateTexture(nil, "OVERLAY")
	grip.Icon:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip.Icon:SetAllPoints()
	DR.ThemeIcon(grip.Icon, "grip")
	grip.Highlight = grip:CreateTexture(nil, "HIGHLIGHT")
	grip.Highlight:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip.Highlight:SetAllPoints()
	DR.ThemeIcon(grip.Highlight, "gripHover")
	grip:SetScript("OnMouseDown", function() if not DR.db.lockWindow then mini:StartSizing("BOTTOMRIGHT") end end)
	grip:SetScript("OnMouseUp", function()
		mini:StopMovingOrSizing()
		saveMiniGeometry()
	end)
	mini.Grip = grip
	mini.Save = saveMiniGeometry
	applyLock()
	switchLook()
end

-- Puts the map view back into the window, shown or not.
local function mapToWindow()
	view.frame:SetParent(frame)
	view:UpdateMapAlpha() -- the window shows the map in full (since 1.3.10)
	layout()
	frame.RouteButton:SetShown(frame.look == nil)
	view:Layout()
end

-- State -----------------------------------------------------------------------------------------

-- Whether the map is on the screen, in the window or as the small map.
function Window:IsShown()
	return frame ~= nil and (frame:IsShown() or (mini ~= nil and mini:IsShown()))
end

function Window:IsMini()
	return mini ~= nil and mini:IsShown()
end

function Window:GetShown()
	return shown.key, shown.floor
end

function Window:GetShownKey()
	return shown.key
end

function Window:IsFollowing()
	return following
end

function Window:GetFrame()
	return frame
end

-- Since 1.8.0: a boss guide takes the place of the map with its floors and of the stops, and gives it back.
function Window:SetGuide(on)
	if not frame or guideOpen == on then return end
	guideOpen = on
	if on then page = nil end
	layout()
	self:Refresh()
	if on then return end
	view:Layout()
	if keeping() then centerOnRun() end -- the arrow went on meanwhile: the map is there at once (since 1.8.2)
end

-- A page of a style with a layout of its own in the map's place, the same again or nil: the map.
function Window:ShowPage(name)
	if not frame or not frame.look then return end
	name = name ~= page and name or nil
	if name and guideOpen then DR.GuidePage:Close() end
	page = name
	layout()
	self:Refresh()
	if not page then view:Layout() end
end

function Window:GetPage()
	return page
end

function Window:Refresh()
	if not frame or not shown.key then return end
	if frame.look then
		local state = DR.RunState(shown.key, shown.floor)
		state.page = page or guideOpen and "guide" or nil
		frame.look.state = state
		DR.TryLook(frame.look, "Refresh", state)
		if mini then DR.TryLook(frame.look, "RefreshMini", state, mini[frame.look]) end
		view:SetFloor(shown.key, shown.floor)
		return
	end
	local dungeon = DR:GetDungeon(shown.key)
	frame.DungeonButton.Text:SetText(DR:GetKeyName(shown.key))
	local floors = dungeon.floors
	local index = indexOf(floors, shown.floor) or 1
	local several = #floors > 1
	if mini then
		-- the dungeon, with several floors which one (and its name where it is not the dungeon's)
		local name, floorName = DR:GetKeyName(shown.key), DR:GetFloorName(shown.floor)
		local text = name
		if several then
			text = name .. " \194\183 " .. index .. "/" .. #floors
			if floorName ~= name then
				text = text .. " " .. floorName
			end
		end
		mini.Title:SetText(text)
	end
	-- in the style "Gilded" the floors are tabs; where they do not fit, the choice sits in the tab row
	local tabs = refreshOrnate(dungeon, index)
	frame.FloorPrev:ClearAllPoints()
	if ornate() then
		frame.FloorPrev:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", ORNATE_PAD, -(ORNATE_HEADER_H - 6))
	else
		frame.FloorPrev:SetPoint("LEFT", frame.DungeonButton, "RIGHT", 8, 0)
	end
	local choice = several and not tabs and not guideOpen
	frame.FloorPrev:SetShown(choice)
	frame.FloorNext:SetShown(choice)
	frame.FloorButton:SetShown(choice)
	if several then
		frame.FloorButton.Text:SetText(index .. "/" .. #floors .. "  " .. DR:GetFloorName(shown.floor))
		frame.FloorPrev:SetEnabled(index > 1)
		frame.FloorNext:SetEnabled(index < #floors)
	end
	local route = DR:GetActiveRoute(shown.key)
	frame.RouteButton.Text:SetText(route and DR:GetRouteName(route) or L["No route yet"])
	frame.RouteButton.tooltipExtra = route and route.source and (L["Source"] .. ": " .. route.source) or nil
	view:SetFloor(shown.key, shown.floor)
	if DR.db.showStops then
		refreshSidebar()
	end
end

-- Run time while a run is on (or how long it took), and the best time of the shown dungeon.
function Window:UpdateTime()
	if not sidebar or not frame:IsVisible() then return end
	if frame.look then
		if frame.look.state then DR.TryLook(frame.look, "Time", DR.RunTimes(frame.look.state)) end
		return
	end
	local started, finished, best = DR:GetRunTimes(shown.key)
	local parts = {}
	if started then
		parts[#parts + 1] = L["Run %s"]:format(DR.FormatDuration((finished or time()) - started))
	end
	if best then
		parts[#parts + 1] = L["Best %s"]:format(DR.FormatDuration(best))
	end
	sidebar.Time:SetText(table.concat(parts, "  "))
	frame.Ornate.FootTime:SetText(table.concat(parts, "   \194\183   "))
	placeCount()
end

-- The floor of the next boss still open in the route of a dungeon.
local function nextBossFloor(key)
	local route = DR:GetActiveRoute(key)
	local index = DR:GetNextStopIndex(key, route)
	return index and route.stops[index].floor
end

-- The floor of a room the game names as the player's place. A room on one floor is on that floor. A room the game names
-- the same on several floors does not tell the level (Uldaman's Hall of the Crafters runs from the upper level down to
-- Archaedas; Blackrock Depths' Shadowforge City, Gnomeregan's halls and 19 more): there the floor of the route's next
-- open boss where the room reaches it, else the shown floor where it has the room, else the floor with most of it.
-- Since 1.3.6; before, the shown floor won, and going down in Uldaman the map stayed up.
-- Where the open sky tells such floors apart, the game is asked first (IsIndoors; outdoors = true and indoors = true in
-- Data/Pictures.lua): Hyjal Summit's Undergrove is the lake with the shaft and the tunnel below. At the lake the map stays
-- up until the player is down the shaft, in the tunnel it stays down although the next boss stands outdoors. Its Rootspire
-- counts as outdoors above and below, so that lower floor has neither mark and the next boss decides; when that one is
-- elsewhere (back from a wipe in the Undergrove), the floor marked for what the game says comes before one without a mark.
local function floorOfRoom(key, room)
	local indoors = DR.Safe(IsIndoors())
	local function fits(floor)
		local f = floor and DR.Room:OnFloor(room, floor) and DR.Floors[floor]
		return f and not (indoors == true and f.outdoors) and not (indoors == false and f.indoors)
	end
	local nextFloor = nextBossFloor(key)
	if fits(nextFloor) then
		return nextFloor
	end
	if shown.key == key and fits(shown.floor) then
		return shown.floor
	end
	local function marked(floor)
		return fits(floor) and (indoors == false and DR.Floors[floor].outdoors or indoors == true and DR.Floors[floor].indoors)
	end
	return DR.Room:MainFloor(room, marked) or DR.Room:MainFloor(room, fits) or DR.Room:MainFloor(room)
end

-- The floor of the room the game names as the player's place. Where it names none, the dungeon's floor in the open air if
-- the game says outdoors (Room:OpenFloor, Hyjal Summit), else nothing is known.
local function roomFloor(key)
	if key ~= DR.currentKey then return nil end
	local room = DR.Room:Get()
	if room then return floorOfRoom(key, room) end
	return DR.Safe(IsIndoors()) == false and DR.Room:OpenFloor(key) or nil
end

-- Shows a dungeon; without a floor inside the dungeon the player's floor where the game reveals
-- it, else the floor of the room the player is in, else of the next open boss, else where the
-- route starts.
function Window:ShowDungeon(key, floor)
	local dungeon = DR:GetDungeon(key)
	if not dungeon then return end
	local newKey = key ~= shown.key
	if not floor and key == DR.currentKey then
		local located, playerFloor = DR:LocatePlayer(not newKey and shown.floor or nil)
		if located and located ~= key then
			-- the position showed another wing of the instance
			return self:ShowDungeon(located)
		end
		floor = playerFloor or roomFloor(key) or nextBossFloor(key)
	end
	if not floor and not newKey then
		floor = shown.floor
	end
	if not floor or DR:GetDungeonForFloor(floor) ~= dungeon then
		floor = DR:GetRouteStartFloor(DR:GetActiveRoute(key))
		if DR:GetDungeonForFloor(floor) ~= dungeon then
			floor = dungeon.floors[1]
		end
	end
	shown.key, shown.floor = key, floor
	-- since 1.3.1: Stratholme's other side shows its own standard route (Routes.lua)
	DR:MatchRouteToFloor(key, floor)
	if newKey then
		DR:Fire("SHOWN_CHANGED", key)
	end
	self:Refresh()
end

function Window:SelectFloor(floor, byHand)
	local dungeon = DR:GetDungeon(shown.key)
	if not floor or not dungeon or DR:GetDungeonForFloor(floor) ~= dungeon then return end
	if byHand then
		-- since 1.8.2: the level that has the player's own arrow is no look elsewhere, there the map goes along (again), and a
		-- click on the level already shown changes nothing
		local was = following
		following = knowsArrow() and (following and floor == shown.floor or select(2, DR:LocatePlayer(floor)) == floor)
		if following and not was then movedAt = nil end -- what was pulled or zoomed before is not on the map any more
		chosenAt = time()
	end
	if floor == shown.floor then return end
	shown.floor = floor
	DR:MatchRouteToFloor(shown.key, floor)
	self:Refresh()
	if not byHand or following then moveAlong() end -- a level the map goes to by itself, or back to the player's
end

function Window:StepFloor(delta)
	local dungeon = DR:GetDungeon(shown.key)
	if not dungeon then return end
	local index = indexOf(dungeon.floors, shown.floor) or 1
	local floor = dungeon.floors[index + delta]
	if floor then
		self:SelectFloor(floor, true)
	end
end

-- Whether the map shows the player's arrow, and not at an old place, as for example in a fight (Locator:Held).
local function arrowIsFresh()
	return view:GetPlayerUV() ~= nil and not (DR.Locator ~= nil and DR.Locator:Held())
end

-- Whether the arrow tells where the run is: one at an old place too, until the game names another room.
local function arrowCounts()
	return arrowIsFresh() or view:GetPlayerUV() ~= nil and roomAt <= (DR.Locator:FixTime() or 0)
end

-- Where the run is, on the floor shown: the middle of the player's room, else the next open boss. With the setting centerMe
-- (since 1.8.2) before both the player's arrow, as long as it counts.
local function runPlace()
	local me = DR:CentersMe()
	if me and arrowCounts() then return view:GetPlayerUV() end
	local room = DR.Room:Get()
	local u, v
	if room then
		u, v = DR.Room:Center(room, shown.floor)
	end
	if not u and me then u, v = view:GetPlayerUV() end
	if not u then
		local route = DR:GetActiveRoute(shown.key)
		local index = DR:GetNextStopIndex(shown.key, route)
		local stop = index and route.stops[index]
		if stop and DR.OnFloor(stop, shown.floor) then
			u, v = stop.x, stop.y
		end
	end
	return u, v
end

-- With the setting centerMap (since 1.7.3, two wishes on CurseForge) the map opens closer, with the player's room or the
-- next boss in the middle, and moves along from room to room, boss to boss and level to level. Only while it follows the
-- run, not within HAND_CHOICE seconds after the player moved or zoomed it nor while a route is edited, and zoomed out by
-- hand it stays whole. Since 1.8.2 also with the setting centerMe (keeping, below), and then as close as the player had it
-- last (centerZoom: also on the next level, in the next dungeon and after logging in), else at least twice the whole map.
local runZoom = 2

-- Whether the setting centerMe counts here: once this dungeon has shown the player's arrow. It is on from the start, so
-- where the own position finds no place, and until it does, the map stays as it is without the setting.
knowsArrow = function()
	if not DR:CentersMe() or not DR.currentKey then return false end
	if arrowIn ~= DR.currentInstanceID and shown.key == DR.currentKey and view:GetPlayerUV() then
		arrowIn = DR.currentInstanceID
		if awayIn ~= arrowIn then movedAt = nil end -- zoomed before the arrow was found: no reason to keep the map from it
	end
	return arrowIn == DR.currentInstanceID
end

local function goesAlong()
	return DR.db.centerMap or knowsArrow()
end

-- The seconds the map still is the player's after a move or zoom by hand.
local function handLeft()
	return movedAt and movedAt + HAND_CHOICE - time() or 0
end

-- Whether it is the player's: where the map keeps the arrow in its middle also longer, while the player stands and reads it.
local function isByHand()
	return handLeft() > 0 or movedAt ~= nil and knowsArrow() and DR.Safe(IsPlayerMoving()) == false
end

centerOnRun = function()
	if not goesAlong() or not following or shown.key ~= DR.currentKey or runZoom <= 1 then return end
	if isByHand() or DR.Editor:IsActive() then return end
	if view.press or view.dragOwn then
		-- the mouse holds the map or the own marker: once it lets go. To a fresh arrow the map then glides by itself
		C_Timer.After(1, function() if not DR:CentersMe() or not arrowIsFresh() then centerOnRun() end end)
		return
	end
	local u, v = runPlace()
	if u then
		view:CenterOn(u, v, runZoom, knowsArrow())
	end
end

-- The run went on: a room, a boss, another route or level. At once, or as soon as the player's seconds are over, unless the
-- map was opened or called back in the meantime. The player's arrow the map keeps in its middle by itself (View:KeepPlayer),
-- so as long as it counts there is nothing to do here.
moveAlong = function()
	if DR:CentersMe() and view.zoom > 1 and arrowCounts() then return end
	centerOnRun()
	local left = handLeft()
	if left > 0 and goesAlong() and not knowsArrow() then -- else keeping sees to it
		C_Timer.After(left, function()
			if movedAt then moveAlong() end
		end)
	end
end

-- With the setting centerMe (since 1.8.2, a wish on CurseForge) the map keeps the player's arrow in its middle with every
-- step, as close as the player set it: in the player's dungeon, while it follows the run and no route is edited. Pulled away
-- by hand it stays for HAND_CHOICE seconds, and longer while the player stands and reads it; it comes back with the next
-- steps, or at once with the crosshair.
keeping = function()
	if not knowsArrow() or not following or shown.key ~= DR.currentKey or DR.Editor:IsActive() then return false end
	if isByHand() then return false end
	if movedAt then
		movedAt = nil
		if not arrowIsFresh() then centerOnRun() end -- to a fresh arrow it glides
	end
	return true
end

-- View:KeepPlayer asks in every frame.
function Window:KeepsPlayer()
	return keeping()
end

-- And it tells when the map begins to do it. As that is on from the start, the chat says so the first time, once.
function Window:TellCentering()
	if DR.db.centerMeTold then return end
	DR.db.centerMeTold = true
	DR:Print(L["The map now keeps your arrow in the middle. A right-click on the crosshair of the map switches that off."])
end

-- The same while the whole map is shown: once there is an arrow the map comes closer, unless the player zoomed out by hand.
function Window:ComeCloser()
	-- keeping first: it also ends the player's seconds and then may come closer itself
	if runZoom > 1 and keeping() and view.zoom <= 1 and arrowIsFresh() then view:ZoomToPlayer(runZoom) end
end

-- The map opens, or the setting goes on: close up, whatever was done by hand before. From the small map to the window and
-- back (switch) is no opening: there it still counts, if the map was following the run.
startCentering = function(switch)
	if not DR.db.centerMap and not DR:CentersMe() then return end
	if not switch then movedAt, runZoom = nil, math.max(view.zoom, DR:CentersMe() and DR.db.centerZoom or 2) end
	centerOnRun()
	C_Timer.After(0, centerOnRun) -- once more, should the game only now have worked out the size of the map
end

-- away: the player looks elsewhere, pulled the map there or picked a stop in the list. It stays so while the wheel then turns.
local function movedByHand(zoomed, away)
	if away then awayIn = DR.currentInstanceID elseif not movedAt then awayIn = nil end
	movedAt = time()
	if zoomed then runZoom = view.zoom end
end

-- What the mouse did on the map: the wheel zooms, a right click shows the whole map, else it was pressed or let go. Once the map
-- knows the player's arrow (setting centerMe, since 1.8.2) a click alone is no move, and while it keeps that in the middle it is
-- the player's for a while only when it was pulled away: the wheel and the right click then only say how close it is, and with
-- the whole map that is over too.
usedByHand = function(script, button)
	local wheel = script == "OnMouseWheel"
	local zoomed = wheel or button == "RightButton"
	local pulled = script == "OnMouseUp" and view.pulled and view.zoom > 1
	if not zoomed and not pulled and knowsArrow() then return end
	if zoomed and view.zoom <= 1 then movedAt = nil end
	if pulled or not keeping() then
		movedByHand(zoomed, pulled)
	else
		runZoom = view.zoom
		if not arrowIsFresh() then centerOnRun() end -- the room, say, or the old place of a fight stays in the middle
	end
	local zoom = view.zoom
	if wheel and zoom > 1 and knowsArrow() and shown.key == DR.currentKey then
		-- kept once it stood for a moment: on the way to the whole map the wheel passes other values
		C_Timer.After(2, function()
			if view.zoom == zoom then DR.db.centerZoom = zoom end
		end)
	end
end

-- Back to where the player is: the current dungeon on the player's floor where the game reveals
-- it, else the floor of the room the player is in, else of the next open boss; centered on it when zoomed in, with the
-- setting centerMap or once the map knows the player's arrow (knowsArrow) also from the whole map. The map follows again.
function Window:FollowPlayer()
	following = true
	movedAt = nil
	if not DR.currentKey then return end
	self:ShowDungeon(DR.currentKey)
	if view.zoom <= 1 then
		startCentering()
		return
	end
	local u, v
	if not DR:CentersMe() then u, v = view:GetPlayerUV() end
	if not u then
		u, v = runPlace()
	end
	if u then
		view:CenterOn(u, v, nil, knowsArrow())
	end
end

function Window:FocusStop(index)
	local route = DR:GetActiveRoute(shown.key)
	local stop = route and route.stops[index]
	if not stop then return end
	if not DR.OnFloor(stop, shown.floor) then
		self:SelectFloor(stop.floor, true)
	end
	-- as close as the player likes it where the map keeps the own arrow in its middle (since 1.8.2), so that it is the same
	-- when the map goes back to that
	view:CenterOn(stop.x, stop.y, shown.key == DR.currentKey and knowsArrow() and DR.db.centerZoom or 2)
	movedByHand(true, true)
end

function Window:Open(key, floor)
	if not frame then
		build()
	end
	local switch = self:IsShown() and following and shown.key == DR.currentKey
	if self:IsMini() then
		backToMini = true -- closing the window brings the small map back (since 1.3.13)
		mini:Hide()
		mapToWindow()
	end
	key = key or DR.currentKey or shown.key or DR.Dungeons[1].key
	if key == DR.currentKey and not floor then
		following = true
	end
	self:ShowDungeon(key, floor)
	frame:Show()
	frame:Raise()
	view:Layout()
	startCentering(switch)
	-- the sidebar is visible only now, so the run time can be filled in
	self:UpdateTime()
	DR:Fire("MAP_WINDOW_SHOWN")
end

-- Shows the map as the small map, the window closes: on entering a dungeon and with "-" in the window; switch = true
-- where the window has just closed for it (startCentering).
function Window:OpenMini(key, switch)
	if not frame then
		build()
	end
	switch = (switch or self:IsShown()) and following and shown.key == DR.currentKey
	if not mini then
		buildMini()
	end
	applyMiniGround()
	key = key or DR.currentKey or shown.key or DR.Dungeons[1].key
	if key == DR.currentKey then
		following = true
	end
	toMini = true
	frame:Hide()
	toMini, backToMini = false, false
	view.frame:SetParent(mini)
	view:UpdateMapAlpha() -- the small map at the strength of its background (since 1.3.10 only here)
	self:AnchorMiniMap()
	frame.RouteButton:Hide()
	mini:Show()
	self:ShowDungeon(key)
	view:Layout()
	startCentering(switch)
	DR:Fire("MAP_WINDOW_SHOWN")
end

-- The map inside the small map: under its bar, at the sides inside the frame (in the style "Gilded"
-- inside the gold band).
function Window:AnchorMiniMap()
	local inset = ornate() and 5 or 3
	local map = view.frame
	if frame.look then
		view:SetInsets()
		DR.TryLook(frame.look, "LayoutMini", mini, map)
		return
	end
	map:ClearAllPoints()
	map:SetPoint("TOPLEFT", mini, "TOPLEFT", inset, -MINI_BAR)
	map:SetPoint("BOTTOMRIGHT", mini, "BOTTOMRIGHT", -inset, inset)
end

-- Closes the small map; the map view goes back into the closed window.
function Window:CloseMini()
	if not self:IsMini() then return end
	mini:Hide()
	mapToWindow()
	DR:Fire("MAP_WINDOW_SHOWN")
end

-- The key binding of its own (since 1.7.4, GitHub issue 6): the small map opens or closes; an open window shrinks to it,
-- as with "-".
function Window:ToggleMini()
	if self:IsMini() then
		self:CloseMini()
	else
		self:OpenMini(self:IsShown() and shown.key or nil)
	end
end

-- The key binding, /fdr and the minimap button: the small map grows into the window.
function Window:Toggle()
	if frame and frame:IsShown() then
		frame:Hide()
	elseif self:IsMini() then
		self:Open(shown.key, shown.floor)
	else
		self:Open(DR.currentKey or shown.key)
	end
end

local function refreshIfShown(key)
	if Window:IsShown() and (key == nil or key == shown.key) then
		Window:Refresh()
	end
end

DR:On("ROUTE_CHANGED", function(key)
	refreshIfShown(key)
	if Window:IsShown() then moveAlong() end -- another route, perhaps another next boss
end)
DR:On("PROGRESS_CHANGED", refreshIfShown)
-- since 1.6.0 (Quests.lua); not while a stop or note is dragged in the editor (drawing the pins again would drop it):
-- after it is let go. Since the quest work of 04.12.2026 one wait at a time, and none with the map closed (opening it
-- draws anyway).
local questsWaiting = false
local function questsChanged(key)
	if not Window:IsShown() then return end
	if DR.MapView:IsDragging() then
		if not questsWaiting then
			questsWaiting = pcall(C_Timer.After, 0.5, function()
				questsWaiting = false
				questsChanged()
			end)
		end
		return
	end
	refreshIfShown(key)
end
DR:On("QUESTS_CHANGED", questsChanged)
-- A boss was ticked off (by the kill or by hand): while the map follows the run it moves on to
-- the floor of the next open boss, unless the game reveals the player's own floor. A room the game names tells it where
-- the room lies on one floor; one on several floors leaves it to the next open boss (floorOfRoom, since 1.3.6).
DR:On("PROGRESS_CHANGED", function(key)
	if not Window:IsShown() or not following or key ~= DR.currentKey or shown.key ~= key then return end
	local floor = not DR:GetUnitWorldPosition("player") and (roomFloor(key) or nextBossFloor(key))
	if floor then Window:SelectFloor(floor) end
	moveAlong()
end)
DR:On("EDITOR_CHANGED", function() refreshIfShown() end)
DR:On("SETTINGS_CHANGED", function(key)
	if not frame then return end
	if key == "alpha" then
		frame:SetAlpha(DR.db.alpha)
	elseif key == "mapAlpha" then
		view:UpdateMapAlpha()
		applyMiniGround()
	elseif key == "showStops" then
		layout()
	elseif key == "gameMinimap" then
		view:UpdateArt()
	elseif key == "showRoom" or key == "showRoomName" or key == "showGroup" then
		-- at once, whatever else the refresh below does
		view:UpdateRoom()
		view:UpdateMembers()
	elseif key == "centerMap" then
		if DR.db.centerMap then startCentering() end
	elseif key == "centerMe" or key == "locate" then
		if DR:CentersMe() then
			if Window:IsShown() and shown.key == DR.currentKey then
				if select(2, DR:LocatePlayer(shown.floor)) then
					Window:FollowPlayer()
				else -- no place yet: the map waits for the arrow where it is; the whole map then comes as close as the player likes it
					following, movedAt, runZoom = true, nil, view.zoom > 1 and view.zoom or DR.db.centerZoom
				end
			end
		elseif view.free then -- switched off: the whole map again, as without it
			view:ResetZoom()
			if runZoom > 1 then startCentering() end -- zoomed out by hand it stays whole
		end
	elseif key == "lockWindow" then
		applyLock()
	elseif key == "theme" then
		layout()
	elseif key == "listScale" then
		sidebar.List:SetScale(DR.db.listScale)
		sidebar.List:SetWidth(sidebar.Scroll:GetWidth() / DR.db.listScale)
	end
	refreshIfShown()
end)
local lastInstance
DR:On("DUNGEON_CHANGED", function(key)
	-- a map chosen by hand holds for the instance it was chosen in: through a door into the next one (from Blackmaw Hold to
	-- The Barrow Deeps) the map follows again; with the setting centerMe (since 1.8.2) also coming in from outside, where
	-- one looks at the map before the run
	local instance = key and DR:GetDungeon(key).instanceID
	if instance and instance ~= lastInstance and (lastInstance or DR:CentersMe()) then following = true end
	lastInstance = instance
	-- the run is over, the whole map again
	if not key and frame and following and (DR.db.centerMap or view.free) then view:ResetZoom() end
	-- leaving the dungeon closes the small map
	if not key and Window:IsMini() then
		Window:CloseMini()
		return
	end
	if not Window:IsShown() then return end
	if key and following then
		Window:ShowDungeon(key)
		startCentering()
	else
		view:UpdateGroup()
		view:UpdateRoom()
	end
end)
-- The player walked into another named room or out of one: while the map follows, it shows the floor (roomFloor: for a
-- room on several floors the one of the next open boss, since 1.3.6).
DR:On("ROOM_CHANGED", function()
	roomAt = GetTime()
	if not Window:IsShown() then return end
	if following and shown.key == DR.currentKey then
		local floor = roomFloor(shown.key)
		-- since 1.8.2 not where the player's arrow says the level shown: with a room on several levels (floorOfRoom) the map went
		-- to that of the next boss and in the same moment back, and forgot on the way how the player had it
		if floor and floor ~= shown.floor and select(2, DR:LocatePlayer(floor)) ~= shown.floor then
			Window:SelectFloor(floor)
			return
		end
	end
	view:UpdateRoom()
	moveAlong()
end)
-- A boss fight starts (since 1.3.0): the map (window or small map) shows the floor of that boss's stop in the active
-- route, where the game names no room (Blackmaw Hold, Alcaz Prison) the only sign of where the player is. Not within
-- HAND_CHOICE seconds after a floor chosen by hand: that is the player looking at the map right now (a tab, the
-- arrows, a box on the map), and a pull must not take the floor away while they read it; a choice older than that is
-- from an earlier part of the run.
DR:On("ENCOUNTER_STARTED", function(encounterID, encounterName)
	if not Window:IsShown() or not shown.key or shown.key ~= DR.currentKey then return end
	if chosenAt and time() - chosenAt < HAND_CHOICE then return end
	local stop = DR:GetEncounterStop(shown.key, DR:GetActiveRoute(shown.key), encounterID, encounterName)
	if stop and stop.floor and not DR.OnFloor(stop, shown.floor) then
		Window:SelectFloor(stop.floor)
	end
end)
-- the stops of a style with a layout of its own stay beside an open boss guide: they show whose it is
DR:On("GUIDE_OPENED", function()
	if frame and frame.look then Window:Refresh() end
end)
DR:On("STOP_HOVER", function(index)
	if frame and frame.look then return DR.TryLook(frame.look, "Hover", index) end
	for _, row in ipairs(rows) do
		row.Hover:SetShown(row:IsShown() and row.index == index)
	end
end)
