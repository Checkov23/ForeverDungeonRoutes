local _, DR = ...
local L = DR.L

-- Since 1.9.0: the three window styles with a layout of their own side by side, each with a picture. The window comes up by
-- itself once after the login, for new players and after the update; later it is opened from the settings, below "Window style".
-- A click on a card sets the style at once, so an open map shows it.

local MEDIA = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\"
local LOOK = MEDIA .. "look\\"
local ASKED = 1 -- counted up when there is something new to choose; DR.db.lookAsked holds what the player has seen
local WAIT = 4 -- seconds after the login, and before it looks again whether nothing is in the way
local PAD, GAP, CARD, SHOT, PLATE = 26, 18, 384, 214, 104 -- a card: its width, the heights of its picture and of the plate below
local HEAD, FOOT = 104, 66
local W, H = 2 * PAD + 3 * CARD + 2 * GAP, HEAD + SHOT + PLATE + FOOT
local max, min = math.max, math.min

local Choice = {}
DR.LookChoice = Choice

local STYLES = {
	{ key = "tactics", text = L["The map takes the whole window. The next boss stands large beside it, the route runs below as a row of faces."] },
	{ key = "journal", text = L["An open book: the bosses with their notes on one page, the map on the other."] },
	{ key = "gildednew", text = L["A gold frame with the painting of the dungeon, and a gem for every boss that lights up when it is down."] },
}

local f, cards

-- The four lines around a card, out: how far outside of it.
local function outline(card, out, thick)
	local lines = {}
	for i, side in ipairs({ "TOP", "LEFT", "RIGHT", "BOTTOM" }) do
		local t = card:CreateTexture(nil, "OVERLAY")
		if side == "TOP" or side == "BOTTOM" then
			local y = side == "TOP" and out or -out
			t:SetPoint(side .. "LEFT", card, side .. "LEFT", -out, y)
			t:SetPoint(side .. "RIGHT", card, side .. "RIGHT", out, y)
			t:SetHeight(thick)
		else
			local x = side == "LEFT" and -out or out
			t:SetPoint("TOP" .. side, card, "TOP" .. side, x, out)
			t:SetPoint("BOTTOM" .. side, card, "BOTTOM" .. side, x, -out)
			t:SetWidth(thick)
		end
		lines[i] = t
	end
	function lines:Set(r, g, b, a)
		for i = 1, 4 do self[i]:SetColorTexture(r, g, b, a) end
	end
	return lines
end

local function bar(plate, kit, color)
	local t = kit:Fill(plate, color, "ARTWORK")
	t:SetPoint("TOPLEFT")
	t:SetPoint("TOPRIGHT")
	t:SetHeight(2)
end

-- The plate below the picture in the material of its style: dark glass, paper, the ground of the gold frame.
local PLATES = {
	tactics = function(plate, kit)
		kit:Fill(plate, { 0.066, 0.082, 0.106 }, "BACKGROUND"):SetAllPoints()
		bar(plate, kit, "accent")
	end,
	journal = function(plate, kit)
		local paper = plate:CreateTexture(nil, "BACKGROUND")
		paper:SetTexture(LOOK .. "paper", "CLAMP", "CLAMP", "TRILINEAR")
		paper:SetTexCoord(0.1, 0.85, 0.3, 0.5)
		paper:SetAllPoints()
		bar(plate, kit, "red")
	end,
	gildednew = function(plate, kit)
		local ground = plate:CreateTexture(nil, "BACKGROUND")
		ground:SetTexture(MEDIA .. "panel", "REPEAT", "REPEAT")
		ground:SetTexCoord(0, CARD / 128, 0, PLATE / 128)
		ground:SetAllPoints()
		bar(plate, kit, "gold")
	end,
}

local function paint(card)
	local a = card.accent
	if card.on then
		card.Edge:Set(a[1], a[2], a[3], 1)
	else
		card.Edge:Set(1, 1, 1, card.over and 0.5 or 0.16)
	end
	card.Dot:SetShown(card.on)
	card.Check:SetShown(card.on)
	card.Ring:SetAlpha(card.on and 0 or card.over and 1 or 0.6)
	card.Dim:SetShown(not card.on and not card.over)
end

local function refresh()
	local now = DR.db.theme
	local own = true
	for _, card in ipairs(cards) do
		card.on = card.key == now
		if card.on then own = false end
		paint(card)
	end
	f.Keep:SetShown(own)
	f.Map:SetShown(not own)
end

local function pick(key)
	DR.db.lookAsked = ASKED
	if DR.db.theme ~= key then DR:SetTheme(key) end
	refresh()
end

local function buildCard(i, style)
	local look = DR.Looks[style.key]
	local kit, c = look.kit, look.c
	local card = CreateFrame("Button", nil, f)
	card.key, card.accent, card.on, card.over = style.key, c.red or c.accent, false, false
	card:SetSize(CARD, SHOT + PLATE)
	card:SetPoint("TOPLEFT", PAD + (i - 1) * (CARD + GAP), -HEAD)
	card.Shot = kit:Image(card, "preview-" .. style.key, "ARTWORK")
	card.Shot:SetPoint("TOPLEFT")
	card.Shot:SetPoint("TOPRIGHT")
	card.Shot:SetHeight(SHOT)
	card.Dim = kit:Fill(card, { 0, 0, 0, 0.16 }, "ARTWORK", 1)
	card.Dim:SetAllPoints(card.Shot)

	local plate = CreateFrame("Frame", nil, card)
	plate:SetPoint("TOPLEFT", card.Shot, "BOTTOMLEFT", 0, 0)
	plate:SetPoint("BOTTOMRIGHT")
	PLATES[style.key](plate, kit)
	card.Name = kit:Text(plate, "title", 20, style.key == "gildednew" and "title" or "text")
	card.Name:SetPoint("TOPLEFT", 16, -13)
	card.Name:SetText(DR.ThemeName(style.key))
	card.Text = kit:Text(plate, "text", style.key == "journal" and 12 or 12.5, "second")
	card.Text:SetPoint("TOPLEFT", 16, -42)
	card.Text:SetWidth(CARD - 32)
	card.Text:SetSpacing(3)
	card.Text:SetText(style.text)
	-- chosen or not
	card.Ring = kit:Image(plate, "ring-mid", "ARTWORK", 1, "second")
	card.Ring:SetSize(22, 22)
	card.Ring:SetPoint("TOPRIGHT", -13, -11)
	card.Dot = kit:Image(plate, MEDIA .. "circle", "ARTWORK", 2, card.accent)
	card.Dot:SetSize(22, 22)
	card.Dot:SetPoint("CENTER", card.Ring, "CENTER", 0, 0)
	card.Check = kit:Image(plate, "i-check", "ARTWORK", 3, c.onRed or c.onAccent or c.onGold)
	card.Check:SetSize(14, 14)
	card.Check:SetPoint("CENTER", card.Ring, "CENTER", 0, 0)

	card.Edge = outline(card, 2, 2)
	card:SetScript("OnClick", function() pick(style.key) end)
	card:SetScript("OnEnter", function(x)
		x.over = true
		paint(x)
	end)
	card:SetScript("OnLeave", function(x)
		x.over = false
		paint(x)
	end)
	return card
end

local function build()
	local kit = DR.Looks.tactics.kit
	f = CreateFrame("Frame", "ForeverDungeonRoutesLooks", UIParent)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetSize(W, H)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:Hide()
	table.insert(UISpecialFrames, "ForeverDungeonRoutesLooks")
	-- closed by the player, not hidden along with the whole screen nor put off by a fight: it does not come by itself again
	f:SetScript("OnHide", function(self)
		if not self.later and not self:IsShown() then DR.db.lookAsked = ASKED end
	end)
	kit:Shadow(f, 26, 0.75)
	kit:Round(f, 10, { 0.043, 0.055, 0.071, 0.985 }, { 1, 1, 1, 0.14 })

	f.Over = kit:Text(f, "strong", 11, "accent", "CENTER")
	f.Over:SetPoint("TOP", 0, -18)
	f.Over:SetText(DR.Caps(L["Forever Dungeon Routes"]))
	f.Title = kit:Text(f, "title", 25, "text", "CENTER")
	f.Title:SetPoint("TOP", 0, -33)
	f.Title:SetText(L["Choose your design"])
	f.Text = kit:Text(f, "text", 13, "second", "CENTER")
	f.Text:SetPoint("TOP", 0, -69)
	f.Text:SetText(L["The route map has three new layouts. A click picks one, and you can change it at any time."])
	f.Close = kit:Button(f, { icon = "i-close", iconSize = 14, kind = "bare", box = 28, tip = L["Close"], onClick = function() f:Hide() end })
	f.Close:SetPoint("TOPRIGHT", -10, -10)

	cards = {}
	for i, style in ipairs(STYLES) do cards[i] = buildCard(i, style) end

	f.Map = kit:Button(f, { text = L["Open the route map"], role = "bold", size = 13, kind = "primary", height = 32, pad = 18, onClick = function()
		f:Hide()
		DR.Window:Open()
	end })
	f.Map:SetPoint("BOTTOMRIGHT", -PAD, 17)
	f.Keep = kit:Button(f, { text = L["Keep my current design"], size = 13, kind = "plain", height = 32, pad = 18, onClick = function() f:Hide() end })
	f.Keep:SetPoint("BOTTOMRIGHT", -PAD, 17)
	f.Hint = kit:Text(f, "text", 12.5, "second")
	f.Hint:SetPoint("LEFT", f, "BOTTOMLEFT", PAD, 33)
	f.Hint:SetWidth(W - 2 * PAD - 280)
	f.Hint:SetText(L["You find this choice again in the settings, below \"Window style\"."])
end

-- byItself: after the login, not opened by the player.
function Choice:Open(byItself)
	if not f then build() end
	f.byItself, f.later = byItself == true, false
	f:SetScale(max(0.4, min(1, (UIParent:GetWidth() - 40) / W, (UIParent:GetHeight() - 40) / H)))
	refresh()
	f:Show()
	f:Raise()
end

function Choice:IsShown()
	return f ~= nil and f:IsShown()
end

DR:On("SETTINGS_CHANGED", function(key)
	if key == "theme" and Choice:IsShown() then refresh() end
end)

-- After the login ---------------------------------------------------------------------------------------------------------------

local function inFight()
	return InCombatLockdown ~= nil and DR.Safe(InCombatLockdown()) == true
end

local waiting = false
local function offer()
	if waiting or not DR.db or DR.db.lookAsked == ASKED then return end
	waiting = true
	C_Timer.After(WAIT, function()
		waiting = false
		-- in a dungeon or a fight not at all, the next loading screen or the end of the fight asks again; the pictures of an
		-- update without a new start of the game are missing until then
		if DR.db.lookAsked == ASKED or Choice:IsShown() or DR.CurrentInstance() ~= false or inFight() or not DR.LooksReady() then return end
		if DR.Dialog.IsShown() or not UIParent:IsVisible() or not DR.FontsReady() then return offer() end
		Choice:Open(true)
	end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
	if event ~= "PLAYER_REGEN_DISABLED" then return offer() end
	if Choice:IsShown() and f.byItself then
		f.later = true
		f:Hide()
	end
end)
