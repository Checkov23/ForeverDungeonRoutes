local ADDON, DR = ...
local L = DR.L

-- Round button at the edge of the minimap: a click shows or hides the map, dragging moves it
-- around the minimap. It can be switched off behind the gear button. Ring, background and
-- highlight are the game's own minimap button art (file IDs, present in the Forever client).
-- With a broker display (Titan Panel, ChocolateBar, ElvUI datatexts and the like) the same
-- clicks work from its bar too (LibDataBroker launcher, since 1.2.6). Since 1.5.0 the button keeps to the edge of a
-- square minimap, and where another addon brought LibDBIcon it is one of that library's buttons (below). Since 1.6.0
-- a Shift-click and a box in the right-click menu show or hide the quest goals on the map.

local ICON = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\icon"
local RING, BACKGROUND, HIGHLIGHT = 136430, 136467, 136477
local OUTSIDE = 5 -- pixels the button center sits outside the minimap edge
local ICON_LIBRARY = "LibDBIcon-1.0" -- since 1.5.0: where another addon brought it, the button is one of its buttons

local button

-- The shape of the minimap as minimap addons tell it (GetMinimapShape, the names LibDBIcon reads too): which quarters
-- are round (tl, tr, bl, br = top left ... bottom right; the others square). Since 1.5.0 the button sits at the edge of
-- a square quarter as at the edge of a square (the square minimap of EllesmereUI and others, Aurelia_Willow on
-- CurseForge), not on a circle through its corners; an unknown shape counts as round, as before.
local ROUND_QUARTERS = {
	ROUND = { tl = true, tr = true, bl = true, br = true },
	SQUARE = {},
	["CORNER-TOPLEFT"] = { tl = true },
	["CORNER-TOPRIGHT"] = { tr = true },
	["CORNER-BOTTOMLEFT"] = { bl = true },
	["CORNER-BOTTOMRIGHT"] = { br = true },
	["SIDE-LEFT"] = { tl = true, bl = true },
	["SIDE-RIGHT"] = { tr = true, br = true },
	["SIDE-TOP"] = { tl = true, tr = true },
	["SIDE-BOTTOM"] = { bl = true, br = true },
	["TRICORNER-TOPLEFT"] = { tl = true, tr = true, bl = true },
	["TRICORNER-TOPRIGHT"] = { tl = true, tr = true, br = true },
	["TRICORNER-BOTTOMLEFT"] = { tl = true, bl = true, br = true },
	["TRICORNER-BOTTOMRIGHT"] = { tr = true, bl = true, br = true },
}

local function roundAt(x, y)
	local shape = "ROUND"
	if type(GetMinimapShape) == "function" then
		local ok, s = pcall(GetMinimapShape)
		if ok and type(s) == "string" and ROUND_QUARTERS[s] then shape = s end
	end
	local quarter = (y > 0 and "t" or "b") .. (x < 0 and "l" or "r")
	return ROUND_QUARTERS[shape][quarter] == true
end

local function place()
	local angle = math.rad(DR.db.minimapAngle)
	local x, y = math.cos(angle), math.sin(angle)
	if not roundAt(x, y) then
		local edge = math.max(math.abs(x), math.abs(y))
		x, y = x / edge, y / edge
	end
	local reach = Minimap:GetWidth() / 2 + OUTSIDE
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", x * reach, y * reach)
end

local function followCursor()
	local mx, my = Minimap:GetCenter()
	local px, py = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	DR.db.minimapAngle = math.deg(math.atan2(py / scale - my, px / scale - mx)) % 360
	place()
end

-- a few switches without opening the map
local function options(_, root)
	root:CreateTitle(L["Forever Dungeon Routes"])
	root:CreateButton(L["Show or hide the route map"], function() DR.Window:Toggle() end)
	-- since 1.6.0 the quest goals on the map on or off here too (asked for on 04.12.2026), the same setting as the "!"
	-- on the map and the box behind the gear button, for the window and the small map alike
	if DR.QuestGoals then -- a file of 1.6.0, which the game only finds after a start
		root:CreateCheckbox(L["Quest goals on the map"], function() return DR.db.showQuests ~= false end, function()
			DR:SetShowQuests(DR.db.showQuests == false)
		end)
	end
	root:CreateCheckbox(L["Small display in dungeons"], function() return DR.db.showTracker end, function()
		DR.db.showTracker = not DR.db.showTracker
		DR:Fire("SETTINGS_CHANGED", "showTracker")
	end)
	if DR.Weekly then -- a file of 1.3.14, which the game only finds after a start
		root:CreateCheckbox(L["Weekly quest on the screen (level 60)"], function() return DR.Weekly:IsWanted() end, function()
			DR.Weekly:SetWanted(not DR.Weekly:IsWanted())
		end)
	end
	root:CreateCheckbox(L["Route list over the server channel"], function() return DR.db.listChannel end, function()
		DR.db.listChannel = not DR.db.listChannel
		DR:Fire("SETTINGS_CHANGED", "listChannel")
		DR.RouteList:SetChannel(DR.db.listChannel)
	end)
end

-- The tooltips of the button and of the broker entry (and of LibDBIcon's button, which shows the broker's): what the
-- clicks do and, since 1.6.0, Shift-click for the quest goals and whether they show.
local function questLines(tooltip)
	if not DR.QuestGoals then return end -- Quests.lua is a file of 1.6.0: without a start of the game, no quest goals
	tooltip:AddLine(L["Shift-click: quest goals on/off"], 0.4, 0.8, 1)
	if DR.db.showQuests == false then
		tooltip:AddLine(L["Quest goals hidden"], 0.62, 0.62, 0.62)
	else
		tooltip:AddLine(L["Quest goals shown"], 1, 0.82, 0)
	end
end

local function buttonOnEnter(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText(L["Forever Dungeon Routes"], 1, 1, 1)
	GameTooltip:AddLine(L["Click: show or hide the map\nRight-click: options\nDrag: move the button"], 0.4, 0.8, 1)
	questLines(GameTooltip)
	GameTooltip:Show()
end

local function brokerTooltip(tooltip)
	tooltip:AddLine(L["Forever Dungeon Routes"], 1, 1, 1)
	tooltip:AddLine(L["Click: show or hide the map\nRight-click: options"], 0.4, 0.8, 1)
	questLines(tooltip)
end

-- After a Shift-click the tooltip still open over what was clicked tells the new state at once (LibDBIcon shows the
-- broker's lines in a tooltip of its own).
local function retell(owner)
	if owner == button then
		if owner:IsMouseOver() then buttonOnEnter(owner) end
		return
	end
	local icons = DR.MinimapIcons
	for _, tooltip in ipairs({ GameTooltip, icons and icons.tooltip or nil }) do
		if tooltip.IsOwned and tooltip:IsShown() and tooltip:IsOwned(owner) then
			tooltip:ClearLines()
			brokerTooltip(tooltip)
			tooltip:Show()
		end
	end
end

-- minimap button and broker entry: a click shows or hides the map, a right-click opens the switches; since 1.6.0 a
-- Shift-click shows or hides the quest goals (the map stays as it is)
local function click(owner, mouse)
	if mouse ~= "RightButton" then
		if DR.QuestGoals and IsShiftKeyDown() then
			DR:SetShowQuests(DR.db.showQuests == false)
			retell(owner)
			return
		end
		DR.Window:Toggle()
		return
	end
	GameTooltip:Hide()
	DR.OpenMenu(owner, options)
end

local function build()
	button = CreateFrame("Button", "ForeverDungeonRoutesMinimapButton", Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture(HIGHLIGHT)
	local back = button:CreateTexture(nil, "BACKGROUND")
	back:SetTexture(BACKGROUND)
	back:SetSize(24, 24)
	back:SetPoint("CENTER")
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER")
	local ring = button:CreateTexture(nil, "OVERLAY")
	ring:SetTexture(RING)
	ring:SetSize(50, 50)
	ring:SetPoint("TOPLEFT")
	button:SetScript("OnClick", click)
	button:SetScript("OnDragStart", function(self)
		GameTooltip:Hide()
		self:SetScript("OnUpdate", followCursor)
	end)
	button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	button:SetScript("OnEnter", buttonOnEnter)
	button:SetScript("OnLeave", GameTooltip_Hide)
	DR.MinimapButton = button
end

-- Shows or hides the button as set; called on PLAYER_LOGIN and when the setting changes. Where the button is one of
-- LibDBIcon's (since 1.5.0, below), the library shows or hides it and the addon's own stays away.
function DR:UpdateMinimapButton()
	if not Minimap then return end
	local icons = DR.MinimapIcons
	if icons then
		if button then button:Hide() end
		DR.db.minimapIcon.hide = not DR.db.minimapButton
		pcall(DR.db.minimapButton and icons.Show or icons.Hide, icons, ADDON)
		return
	end
	if not DR.db.minimapButton then
		if button then button:Hide() end
		return
	end
	if not button then build() end
	place()
	button:Show()
end

DR:On("SETTINGS_CHANGED", function(key)
	if key == "minimapButton" then
		DR:UpdateMinimapButton()
	end
end)

-- Entry for broker displays. They bring LibDataBroker along themselves; the addon does not ship it and
-- only uses it when it is there. PLAYER_LOGIN comes after all addons are loaded, also those listed later.
local function addBroker()
	local ldb = DR.Broker == nil and LibStub and LibStub("LibDataBroker-1.1", true)
	if ldb then
		DR.Broker = ldb:NewDataObject(ADDON, {
			type = "launcher",
			label = L["Forever Dungeon Routes"],
			icon = ICON,
			iconCoords = { 0.1, 0.9, 0.1, 0.9 },
			OnClick = click,
			OnTooltipShow = brokerTooltip,
		})
	end
	-- Since 1.5.0: where another addon brought LibDBIcon (many do), the minimap button is one of its buttons, so that
	-- the collectors of minimap buttons take it (EllesmereUI's grouping, Aurelia_Willow on CurseForge, and others); it
	-- starts where the addon's own button sat, the library keeps its place and "Button at the minimap" still shows or
	-- hides it. The addon does not ship the library.
	local icons = DR.Broker and not DR.MinimapIcons and LibStub and LibStub(ICON_LIBRARY, true)
	if not icons then return end
	local saved = type(DR.db.minimapIcon) == "table" and DR.db.minimapIcon or {}
	DR.db.minimapIcon = saved
	if type(saved.minimapPos) ~= "number" then saved.minimapPos = DR.db.minimapAngle end
	saved.hide = not DR.db.minimapButton
	if pcall(icons.Register, icons, ADDON, DR.Broker, saved) then
		DR.MinimapIcons = icons
		DR:UpdateMinimapButton()
	end
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:RegisterEvent("PLAYER_ENTERING_WORLD")
login:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then addBroker() end
	-- Since 1.7.3 the addon's own button comes only now, when it is known whether LibDBIcon has one: until then it was
	-- made on loading and hidden here, and collectors of minimap buttons that take hidden buttons too (HidingBar) showed
	-- the icon twice (antarek on CurseForge). Since 1.5.0: minimap addons loaded after this one tell their shape (and set
	-- their size) only now; the button takes its place again.
	if DR.db and not DR.MinimapIcons then DR:UpdateMinimapButton() end
end)
