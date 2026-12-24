local _, DR = ...
local L = DR.L
local Stage, Page, Board = DR.GuideStage, DR.GuidePage, DR.Board

-- The raid marks of a plan set in the game (since 1.8.0). No addon may set a mark by itself: it takes a click of the player on
-- a button of the game's own kind, and one click sets one mark. These buttons stand on a small bar of their own, apart from the
-- addon's window, which could no longer open and close in a fight with them on it. The upper row sets a mark on the ground (the
-- game then asks for the place), the lower row on the player's target. The marks of the plan are lit. The bar comes and goes only
-- outside of a fight, its buttons work in one too.

local Bar = {}
DR.MarkBar = Bar

local MEDIA = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\"
local GROUND = { 5, 6, 3, 2, 7, 1, 4, 8 } -- the marks on the ground have numbers of their own
local BOX, ICON, LABEL = 28, 21, 58
local max = math.max

local bar
local closing = false -- the X was clicked in a fight

local function fighting()
	return InCombatLockdown ~= nil and DR.Safe(InCombatLockdown()) == true
end

local function hasGround()
	return IsRaidMarkerSystemEnabled == nil or DR.Safe(IsRaidMarkerSystemEnabled()) ~= false
end

-- The marks of the plan that is open: what the leader set, else those of the guide. nil where there are none.
local function wanted()
	local board, guide = Board:Shown(), Page:Guide()
	if board and next(board.marks) then return board.marks end
	local marks
	for _, m in ipairs(Page:IsOpen() and guide and guide.marks or {}) do
		if type(m[4]) == "table" then
			marks = marks or {}
			marks[m[3]] = m[4]
		end
	end
	return marks
end

-- One button of the game's kind: the left mouse button sets, the right one takes away, whatever keys are held.
local function secureButton(row, x, kind, marker, title, text)
	local b = CreateFrame("Button", nil, bar, "SecureActionButtonTemplate")
	b:SetSize(BOX, BOX)
	b:SetPoint("LEFT", row, "LEFT", x, 0)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetAttribute("useOnKeyDown", false)
	b:SetAttribute("type", kind)
	if marker then b:SetAttribute("marker", marker) end
	b.Ground = b:CreateTexture(nil, "BACKGROUND")
	b.Ground:SetAllPoints()
	b.Icon = b:CreateTexture(nil, "ARTWORK")
	b.Icon:SetSize(ICON, ICON)
	b.Icon:SetPoint("CENTER")
	b:SetScript("OnEnter", function(self)
		self.over = true
		Bar:Paint()
		Page.Tooltip(self, title, text)
	end)
	b:SetScript("OnLeave", function(self)
		self.over = false
		Bar:Paint()
		GameTooltip:Hide()
	end)
	return b
end

local function buildRow(y, kind, label)
	local row = CreateFrame("Frame", nil, bar)
	row:SetPoint("TOPLEFT", 10, y)
	row:SetPoint("TOPRIGHT", -10, y)
	row:SetHeight(BOX)
	row.Label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.Label:SetPoint("LEFT", 2, 0)
	row.Label:SetWidth(LABEL - 6)
	row.Label:SetJustifyH("LEFT")
	row.Label:SetWordWrap(false)
	row.Label:SetText(label)
	DR.ThemeText(row.Label, "muted")
	local ground = kind == "worldmarker"
	row.Marks = {}
	for n = 1, 8 do
		local b = secureButton(row, LABEL + (n - 1) * (BOX + 2), kind, ground and GROUND[n] or n, _G["RAID_TARGET_" .. n] or L["Raid mark"],
			ground and L["Click, then click the spot on the ground. Right-click removes it."]
				or L["Click marks your target. Right-click removes the mark."])
		b:SetAttribute("*action1", "set")
		b:SetAttribute("*action2", "clear")
		Stage.RaidIcon(b.Icon, n)
		b.On = b:CreateTexture(nil, "OVERLAY") -- it stands on the ground right now
		b.On:SetTexture(MEDIA .. "circle")
		b.On:SetSize(6, 6)
		b.On:SetPoint("BOTTOMRIGHT", -2, 2)
		b.On:SetVertexColor(0.36, 0.86, 0.42)
		b.On:Hide()
		row.Marks[n] = b
	end
	row.All = secureButton(row, LABEL + 8 * (BOX + 2) + 4, kind, nil, L["Clear all"],
		ground and L["Removes all marks from the ground."] or L["Removes the marks from all targets."])
	row.All:SetAttribute("action", ground and "clear" or "clear-all")
	row.All.Icon:SetTexture(MEDIA .. "trash", "CLAMP", "CLAMP", "TRILINEAR")
	row.All.Icon:SetSize(15, 15)
	return row
end

-- Where the player dragged it, else right under the addon's window, or over its lower edge where there is no room.
local function place()
	local at = DR.db.markBar
	bar:ClearAllPoints()
	if at and at.point then
		bar:SetPoint(at.point, UIParent, at.relativePoint, at.x, at.y)
		return
	end
	local window = DR.Window:GetFrame()
	local x, bottom = window and DR.Safe((window:GetCenter())), window and DR.Safe(window:GetBottom())
	if x and bottom then
		local scale = window:GetEffectiveScale() / UIParent:GetEffectiveScale()
		bar:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x * scale, max(6, bottom * scale - bar.high - 6))
	else
		bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220)
	end
end

-- Which marks lie on the ground, asked while the bar is open; in a boss fight the game keeps that to itself.
local waited = 0
local function onUpdate(_, elapsed)
	waited = waited + elapsed
	if waited < 0.4 then return end
	waited = 0
	for n, b in ipairs(bar.Ground.Marks) do
		b.On:SetShown(IsRaidMarkerActive ~= nil and DR.Safe(IsRaidMarkerActive(GROUND[n])) == true)
	end
end

local function build()
	bar = CreateFrame("Frame", "ForeverDungeonRoutesMarks", UIParent, "BackdropTemplate")
	bar:SetFrameStrata("DIALOG") -- over the window of the addon
	bar:SetClampedToScreen(true)
	bar:EnableMouse(true)
	bar:SetMovable(true)
	bar:RegisterForDrag("LeftButton")
	bar:Hide()
	DR.SolidGround(bar)
	DR.StyleBox(bar, 1, "small")
	bar:SetScript("OnDragStart", function(self)
		if not fighting() then
			self.moving = true
			self:StartMoving()
		end
	end)
	bar.Drop = function()
		if not bar.moving then return end
		bar.moving = false
		bar:StopMovingOrSizing()
		local point, _, relativePoint, x, y = bar:GetPoint()
		DR.db.markBar = { point = point, relativePoint = relativePoint, x = x, y = y }
	end
	bar:SetScript("OnDragStop", bar.Drop)
	bar.Title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	bar.Title:SetPoint("TOPLEFT", 12, -10)
	bar.Title:SetText(L["Place raid marks"])
	DR.ThemeText(bar.Title, "title")
	bar.Close = Page.IconButton(bar, "close", 10, 20, CLOSE or L["Close"], function() Bar:Toggle(false) end)
	bar.Close:SetPoint("TOPRIGHT", -6, -6)
	local ground = hasGround()
	bar.Ground = buildRow(-30, "worldmarker", L["Ground"])
	bar.Target = buildRow(ground and -62 or -30, "raidtarget", TARGET or L["Target"])
	if not ground then -- a client without marks on the ground
		bar.Ground:Hide()
		for _, b in ipairs(bar.Ground.Marks) do b:Hide() end
		bar.Ground.All:Hide()
	end
	bar.high = ground and 100 or 68
	bar:SetSize(LABEL + 9 * (BOX + 2) + 26, bar.high)
	bar:SetScript("OnUpdate", onUpdate)
end

function Bar:Paint()
	if not bar then return end
	local t = DR.Theme()
	local h, a = t.highlight, t.accent
	local marks = wanted()
	for _, row in ipairs({ bar.Ground, bar.Target }) do
		for n, b in ipairs(row.Marks) do
			local lit = marks == nil or marks[n] ~= nil
			b.Icon:SetAlpha((lit or b.over) and 1 or 0.35)
			b.Ground:SetColorTexture(h[1], h[2], h[3], b.over and h[4] * 2.2 or h[4])
			b.Ground:SetShown(b.over or (marks ~= nil and lit))
		end
		local c = row.All.over and t.iconHover or t.icon
		row.All.Icon:SetVertexColor(c[1], c[2], c[3])
		row.All.Ground:SetColorTexture(a[1], a[2], a[3], 0.16)
		row.All.Ground:SetShown(row.All.over == true)
	end
	bar.Close:Paint()
end

function Bar:IsShown()
	return bar ~= nil and bar:IsShown()
end

-- Opens or closes the bar (open: true or false, else the other of both).
function Bar:Toggle(open)
	if open == nil then open = not self:IsShown() end
	if fighting() then
		closing = not open
		DR:Print(open and L["Not possible in combat."] or L["The bar closes after combat."])
		return
	end
	if open and not bar then build() end
	if not bar then return end
	if open and not bar:IsShown() then place() end
	bar:SetShown(open)
	self:Paint()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED") -- comes just before the game locks the bar
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		if bar then bar.Drop() end
	elseif closing then
		closing = false
		Bar:Toggle(false)
	end
end)
DR:On("BOARD_CHANGED", function() Bar:Paint() end)
DR:On("GUIDE_OPENED", function() Bar:Paint() end)
DR:On("GUIDE_CLOSED", function() Bar:Paint() end)
DR:On("SETTINGS_CHANGED", function(key)
	if key == "theme" then Bar:Paint() end
end)
