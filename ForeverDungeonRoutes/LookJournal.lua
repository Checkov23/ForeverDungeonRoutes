local _, DR = ...
local L = DR.L

-- Window style "Journal": an open book. On the left page the bosses as entries, those down struck out in ink, the next one on
-- a note with its tip; on the right page the map as a plate, and nothing lies on it. Bookmarks lead to the dungeons, the boss
-- guide and the settings.

local floor, max, min = math.floor, math.max, math.min
local MEDIA = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\"
local LOOK = MEDIA .. "look\\"
local F = DR.LookFonts

-- the game's own letters for quest titles
local function quill() return QuestTitleFont and (QuestTitleFont:GetFont()) or nil end

local look = DR.NewLook("journal", {
	fonts = { text = F.serif, strong = F.serifBold, bold = F.serifBold, italic = F.italic, title = quill },
	larger = 1,
	c = {
		paper = { 0.914, 0.863, 0.753 }, note = { 0.965, 0.932, 0.855 }, leather = { 1, 1, 1 },
		ink = { 0.18, 0.125, 0.078 }, text = { 0.18, 0.125, 0.078 }, second = { 0.40, 0.30, 0.19 }, soft = { 0.40, 0.30, 0.19 },
		faint = { 0.55, 0.455, 0.33 }, red = { 0.575, 0.155, 0.10 }, blue = { 0.16, 0.29, 0.45 }, accent = { 0.575, 0.155, 0.10 },
		line = { 0.40, 0.28, 0.15, 0.35 }, edge = { 0.36, 0.25, 0.14, 0.8 }, over = { 0.45, 0.30, 0.12, 0.13 }, down = { 0.45, 0.30, 0.12, 0.25 },
		faceBack = { 0.79, 0.71, 0.56 }, track = { 0.40, 0.28, 0.15, 0.16 }, thumb = { 0.40, 0.28, 0.15, 0.6 },
		plate = { 0.075, 0.055, 0.038 }, onRed = { 0.98, 0.945, 0.87 },
		tool = { 0.47, 0.365, 0.24 }, toolOn = { 0.18, 0.125, 0.078 }, toolOver = { 0.575, 0.155, 0.10 }, toolGround = { 0.45, 0.30, 0.12, 0.13 },
		switchOn = { 0.575, 0.155, 0.10 }, switchGround = { 0, 0, 0, 0 },
	},
	elsewhere = "ff664d30", -- c.second: who of the group is elsewhere, in the map's list (MapView:UpdateLegend); its grey is for a dark ground
	switchFont = 12, toolIcon = 16,
	without = { listScale = true },
})
local kit, c = look.kit, look.c
local function acts() return DR.Window.Actions end

local B = 9 -- the leather around the pages
local TAB = 24 -- how far the bookmarks stand out

-- The colours of the game for easy and hard levels are made for a dark ground: as ink.
local function inked(hex)
	local r, g, b = hex:match("(%x%x)(%x%x)(%x%x)$")
	if not r then return hex end
	r, g, b = tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
	local k = 0.56 - 0.16 * (g / 255) * (1 - b / 255)
	return ("%02x%02x%02x"):format(floor(r * k), floor(g * k), floor(b * k))
end

local function levelInk(s)
	if not s.level then return "" end
	return s.levelColor and "|cff" .. inked(s.levelColor) .. s.level .. "|r" or s.level
end

-- Buttons ----------------------------------------------------------------------------------------------------------------------

function look:BuildButton(b)
	local kind = b.opts.kind or "plain"
	b.Under = false
	if kind == "primary" or kind == "plain" then
		b.Ground = kit:Slices(b, "round", 4, "BACKGROUND", 1)
		b.Edge = kit:Slices(b, "round-line", 4, "BORDER", 1)
	elseif kind == "bare" then
		b.Ground = kit:Slices(b, "round", 4, "BACKGROUND", 1)
	elseif kind == "word" then -- a word on the page, underlined when chosen or under the mouse
		b.Under = kit:Image(b, "ink-stroke", "ARTWORK", 1)
		b.Under:SetPoint("TOPLEFT", b.Label, "BOTTOMLEFT", -3, 1)
		b.Under:SetPoint("TOPRIGHT", b.Label, "BOTTOMRIGHT", 3, 1)
		b.Under:SetHeight(5)
	end
end

function look:PaintButton(b)
	local kind, on = b.opts.kind or "plain", b:IsEnabled()
	local over, down = b.over and on, b.down and on
	local ink
	if kind == "primary" then
		b.Ground:SetColor(down and { 0.46, 0.11, 0.07 } or over and { 0.68, 0.20, 0.13 } or c.red, on and 1 or 0.35)
		b.Edge:SetColor({ 0.33, 0.07, 0.04, 0.9 })
		ink = c.onRed
	elseif kind == "plain" then
		local chosen = on and b.on -- the tool in the hand
		b.Ground:SetColor(down and { 0.84, 0.77, 0.63 } or over and { 1, 0.975, 0.91 } or chosen and { 0.90, 0.80, 0.66 } or c.note)
		b.Edge:SetColor((over or chosen) and c.red or c.edge)
		ink = not on and c.faint or (over or chosen) and c.red or c.ink
	elseif kind == "bare" then
		b.Ground:SetColor(down and c.down or c.over, over and 1 or 0)
		b.Ground:SetColor(down and c.down or c.over)
		b.Ground:SetShown(over or down or false)
		ink = not on and c.faint or over and c.red or b.on and c.red or c.second
	else
		ink = b.on and c.red or over and c.red or b.ink and c[b.ink] or c.ink
		if b.Under then
			b.Under:SetShown(b.on or over or false)
			kit:Tint(b.Under, "red", b.on and 0.9 or 0.4)
		end
	end
	if b.Label then kit:TextColor(b.Label, ink) end
	if b.Icon then kit:Tint(b.Icon, ink) end
	if b.Arrow then kit:Tint(b.Arrow, over and c.red or c.second) end
end

local function icon(parent, art, tip, onClick, size, box)
	return kit:Button(parent, { icon = art, iconSize = size or 15, kind = "bare", box = box or 24, tip = tip, onClick = onClick, anchor = "ANCHOR_BOTTOM" })
end

-- A small ink mark between two things: a line that thins out to both sides around a diamond.
local function flourish(parent, width)
	local t = kit:Image(parent, "flourish", "ARTWORK", 1, "second")
	t:SetSize(width, width / 8)
	return t
end

-- The book --------------------------------------------------------------------------------------------------------------------------

local book, left, right, plate, below
local entries = {}
local pages = {}

-- the sheet under a map: older paper, darker towards its edges
function look.Sheet(frame, inset)
	local s = frame:CreateTexture(nil, "ARTWORK", nil, 0)
	s:SetTexture(LOOK .. "paper", "CLAMP", "CLAMP", "TRILINEAR")
	s:SetTexCoord(0, 1, 1, 0)
	s:SetVertexColor(0.915, 0.875, 0.79, 1)
	s:SetPoint("TOPLEFT", inset, -inset)
	s:SetPoint("BOTTOMRIGHT", -inset, inset)
	for i, side in ipairs({ "LEFT", "RIGHT", "BOTTOM", "TOP" }) do
		local t = kit:Image(frame, i <= 2 and "scrim-left" or "scrim-bottom", "ARTWORK", 1, { 0.42, 0.26, 0.10, 0.34 })
		if i <= 2 then
			t:SetPoint("TOP" .. side, s)
			t:SetPoint("BOTTOM" .. side, s)
			t:SetWidth(44)
		else
			t:SetPoint(side .. "LEFT", s)
			t:SetPoint(side .. "RIGHT", s)
			t:SetHeight(44)
		end
		if side == "RIGHT" then t:SetTexCoord(1, 0, 0, 1) elseif side == "TOP" then t:SetTexCoord(0, 1, 1, 0) end
	end
	return s
end

-- one side of the open book: paper, darker towards the fold and the edge
local function page(root, onLeft)
	local p = CreateFrame("Frame", nil, root)
	p.Paper = p:CreateTexture(nil, "BACKGROUND", nil, -4)
	p.Paper:SetTexture(LOOK .. "paper", "CLAMP", "CLAMP", "TRILINEAR")
	if onLeft then p.Paper:SetTexCoord(1, 0, 0, 1) end
	p.Paper:SetAllPoints()
	p:SetFrameLevel(look.frame:GetFrameLevel()) -- with the book, under the plate of the map
	p.Fold = kit:Image(p, "scrim-left", "BACKGROUND", -3, { 0.34, 0.20, 0.08, 0.36 })
	p.Fold:SetWidth(58)
	p.Deep = kit:Image(p, "scrim-left", "BACKGROUND", -2, { 0.15, 0.07, 0.02, 0.62 })
	p.Deep:SetWidth(13)
	p.Edge = kit:Image(p, "scrim-left", "BACKGROUND", -3, { 0.45, 0.29, 0.12, 0.26 })
	p.Edge:SetWidth(22)
	local inner, outer = onLeft and "RIGHT" or "LEFT", onLeft and "LEFT" or "RIGHT"
	if onLeft then
		p.Fold:SetTexCoord(1, 0, 0, 1)
		p.Deep:SetTexCoord(1, 0, 0, 1)
	else
		p.Edge:SetTexCoord(1, 0, 0, 1)
	end
	for _, x in ipairs({ { p.Fold, inner }, { p.Deep, inner }, { p.Edge, outer } }) do
		x[1]:SetPoint("TOP" .. x[2])
		x[1]:SetPoint("BOTTOM" .. x[2])
	end
	-- the edges of the pages below
	p.Below = {}
	for i = 1, 3 do
		local line = kit:Fill(p, { 0.44, 0.31, 0.17, 0.55 - i * 0.12 }, "BACKGROUND", -2)
		kit.Thin(line, true)
		line:SetPoint("TOP" .. outer, onLeft and i * 2 - 1 or -(i * 2 - 1), 0)
		line:SetPoint("BOTTOM" .. outer, onLeft and i * 2 - 1 or -(i * 2 - 1), 0)
		p.Below[i] = line
	end
	return p
end

local function buildBook(root)
	book = CreateFrame("Frame", nil, root)
	book:SetAllPoints()
	book:SetFrameLevel(look.frame:GetFrameLevel())
	kit:Shadow(book, 22, 0.66)
	kit:Round(book, 10, { 0.19, 0.105, 0.055 }, nil, -7)
	book.Leather = book:CreateTexture(nil, "BACKGROUND", nil, -6)
	book.Leather:SetTexture(LOOK .. "leather", "REPEAT", "REPEAT", "TRILINEAR")
	book.Leather:SetPoint("TOPLEFT", 3, -3)
	book.Leather:SetPoint("BOTTOMRIGHT", -3, 3)
	kit:Slices(book, "round-line", 9, "BACKGROUND", -5, { 0.62, 0.43, 0.23, 0.55 }, -3)
	left, right = page(book, true), page(book, false)
end

-- Left page ----------------------------------------------------------------------------------------------------------------------------

local function buildLeft(root)
	local p = CreateFrame("Frame", nil, root)
	p:SetPoint("TOPLEFT", left)
	p:SetPoint("BOTTOMRIGHT", left)
	look.Left = p
	acts().drag(p, function() return look.frame end, function() acts().saveWindow() end)
	-- the loading picture as a drawing in brown ink, its edges fading out into the paper
	p.Art = p:CreateTexture(nil, "BACKGROUND", nil, 1)
	p.Art:SetDesaturated(true)
	p.Art:SetVertexColor(0.95, 0.86, 0.70, 1)
	p.Art:SetAlpha(0.8)
	local mask = p:CreateMaskTexture()
	mask:SetTexture(LOOK .. "ink-mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(p.Art)
	p.Art:AddMaskTexture(mask)

	p.Title = kit:Button(p, { text = "", role = "title", size = 27, kind = "word", pad = 0, height = 34, tip = L["Choose a dungeon"],
		onClick = function(b) acts().dungeons(b) end, anchor = "ANCHOR_BOTTOM" })
	p.Title.Under:SetAlpha(0)
	p.Sub = kit:Button(p, { text = "", role = "italic", size = 12.5, kind = "word", pad = 0, height = 17, onClick = function() acts().waypoint() end,
		tip = function(b) if b.zone then return L["Click: set a waypoint to the entrance"] end end, anchor = "ANCHOR_BOTTOM" })
	p.Sub.Under:SetAlpha(0)
	p.Sub.ink = "second"
	p.Flourish = flourish(p, 150)

	p.Route = kit:Button(p, { text = "", role = "italic", size = 12.5, kind = "word", pad = 0, height = 20,
		tip = L["Choose, copy, share or import routes"], onClick = function(b) acts().routes(b) end, anchor = "ANCHOR_BOTTOM" })
	p.Route.Arrow = kit:Image(p.Route, "i-down", "ARTWORK", 1, "second")
	p.Route.Arrow:SetSize(11, 11)
	p.Route.Arrow:SetPoint("LEFT", p.Route.Label, "RIGHT", 4, 0)
	p.Edit = icon(p, "i-edit", L["Edit"], function() acts().edit() end, 14, 22)

	p.List = kit:Scroll(p)
	p.List.step = 60
	-- the note with the next boss
	local n = kit:StopButton(p.List.Child, "ANCHOR_RIGHT")
	n:SetPoint("TOPLEFT")
	n.big = true
	p.Note = n
	kit:Shadow(n, 7, 0.32, -2)
	kit:Round(n, 3, "note", { 0.45, 0.33, 0.19, 0.45 }, 0)
	n.Pin = kit:Image(n, "ribbon", "ARTWORK", 3, { 0.72, 0.17, 0.12 })
	n.Pin:SetSize(17, 34)
	n.Pin:SetPoint("TOPRIGHT", -12, 5)
	n.Face = kit:Portrait(n, 50)
	n.Face:SetPoint("TOPLEFT", 9, -9)
	n.Face.Ring = kit:Image(n.Face, "ink-ring", "OVERLAY", 1, "ink")
	n.Face.Ring:SetPoint("TOPLEFT", -2, 2)
	n.Face.Ring:SetPoint("BOTTOMRIGHT", 2, -2)
	n.Caption = kit:Text(n, "italic", 11.5, "red")
	n.Name = kit:Text(n, "bold", 15, "ink")
	n.Name:SetPoint("TOPLEFT") -- a text is measured only once it has a place
	n.Name:SetMaxLines(2)
	n.Room = kit:Text(n, "italic", 11.5, "second")
	n.Room:SetWordWrap(false)
	n.Quest = kit:Text(n, "bold", 11, "ink")
	n.Quest:SetMaxLines(2)
	n.Text = kit:Text(n, "text", 12, "ink")
	n.Text:SetSpacing(2.5)
	n.Dot = kit:QuestDot(n.Face, 8)
	n.Dot.Edge:SetPoint("CENTER", n.Face, "TOPRIGHT", -6, -6)
	n.Tick = kit:Button(n, { icon = "i-check", iconSize = 12, text = L["Done"], size = 12, role = "bold", kind = "primary", height = 25, tip = L["Mark as done"],
		onClick = function(b) acts().tick(b.index) end })
	n.Guide = kit:Button(n, { icon = "i-guide", iconSize = 14, text = L["Boss guide"], size = 12, kind = "plain", height = 25, onClick = function(b) acts().guide(b.index) end })
	n.Find = kit:Button(n, { icon = "i-pin", iconSize = 13, kind = "plain", box = 25, tip = L["Show on the map"], onClick = function(b) acts().focus(b.index) end })
	function n:Paint() kit:TextColor(self.Name, self.over and "red" or "ink") end

	p.Say = kit:Text(p, "italic", 13, "second", "CENTER")
	p.Say:SetSpacing(3)
	p.New = kit:Button(p, { icon = "i-plus", iconSize = 12, text = L["New route"], size = 12.5, role = "bold", kind = "primary", height = 27, onClick = function() acts().newRoute() end })
	p.Import = kit:Button(p, { text = L["Import"], size = 12.5, kind = "plain", height = 27, onClick = function() acts().import() end })
	p.Tools = kit:EditBar(p, { size = 12, hintSize = 12.5, tool = "plain", height = 26 })
	-- all is done: a seal under the list
	p.Seal = CreateFrame("Frame", nil, p.List.Child)
	p.Seal:SetSize(10, 74)
	p.Seal.Art = kit:Image(p.Seal, "seal", "ARTWORK", 1)
	p.Seal.Art:SetSize(68, 68)
	p.Seal.Art:SetPoint("LEFT", 6, 0)
	p.Seal.Text = kit:Text(p.Seal, "title", 20, "red")
	p.Seal.Text:SetPoint("BOTTOMLEFT", p.Seal.Art, "RIGHT", 10, 1)
	p.Seal.Time = kit:Text(p.Seal, "italic", 12.5, "second")
	p.Seal.Time:SetPoint("TOPLEFT", p.Seal.Art, "RIGHT", 10, -4)

	-- the foot of the page
	p.Number = kit:Text(p, "title", 17, "ink", "CENTER")
	p.Number:SetPoint("BOTTOM", 0, 15)
	p.NumberHover = CreateFrame("Frame", nil, p)
	p.NumberHover:SetPoint("TOPLEFT", p.Number, "TOPLEFT", -10, 4)
	p.NumberHover:SetPoint("BOTTOMRIGHT", p.Number, "BOTTOMRIGHT", 10, -4)
	p.NumberHover:SetMouseMotionEnabled(true)
	p.NumberHover:SetScript("OnEnter", function(x) acts().count(x) end)
	p.NumberHover:SetScript("OnLeave", GameTooltip_Hide)
	p.Time = kit:Text(p, "bold", 13.5, "ink")
	p.Time:SetPoint("BOTTOMLEFT", 24, 17)
	p.Best = kit:Text(p, "italic", 11.5, "second")
	p.TimeHover = CreateFrame("Frame", nil, p)
	p.TimeHover:SetPoint("BOTTOMLEFT", 20, 10)
	p.TimeHover:SetSize(110, 24)
	p.TimeHover:SetMouseMotionEnabled(true)
	p.TimeHover:SetScript("OnEnter", function(x) acts().lastRuns(x) end)
	p.TimeHover:SetScript("OnLeave", GameTooltip_Hide)
	p.Again = kit:Button(p, { icon = "i-again", iconSize = 12, text = L["New run"], role = "italic", size = 12.5, kind = "bare", height = 22, pad = 6,
		tip = L["New run"], tipText = L["Clears all checkmarks of this dungeon."], onClick = function() acts().restart() end })
	p.Again:SetPoint("BOTTOMRIGHT", -18, 12)
end

-- One line of the list: number, face, name; struck out when it is down.
local function makeEntry(i)
	local b = kit:StopButton(look.Left.List.Child, "ANCHOR_RIGHT")
	b.Over = kit:Slices(b, "round", 4, "BACKGROUND", 0, "over")
	b.Number = kit:Text(b, "title", 15, "second", "RIGHT")
	b.Number:SetPoint("RIGHT", b, "LEFT", 19, 0)
	b.Sign = kit:Image(b, "i-star", "ARTWORK", 1, "second")
	b.Sign:SetSize(11, 11)
	b.Sign:SetPoint("CENTER", b, "LEFT", 13, 0)
	b.Face = kit:Portrait(b, 24)
	b.Face:SetPoint("LEFT", 25, 0)
	b.Face.Ring = kit:Image(b.Face, "ink-ring", "OVERLAY", 1, "ink")
	b.Face.Ring:SetPoint("TOPLEFT", -1, 1)
	b.Face.Ring:SetPoint("BOTTOMRIGHT", 1, -1)
	b.Name = kit:Text(b, "text", 13, "ink")
	b.Name:SetPoint("LEFT", 56, 0)
	b.Name:SetWordWrap(false)
	b.Stroke = kit:Image(b, "ink-stroke", "OVERLAY", 2, "ink")
	b.Stroke:SetHeight(9)
	b.Room = kit:Text(b, "italic", 11, "faint", "RIGHT")
	b.Room:SetPoint("RIGHT", -24, 0)
	b.Room:SetWordWrap(false)
	b.Tick = b:Part(DR.KitTip, function(x) acts().tick(x.index) end)
	b.Tick:SetSize(20, 20)
	b.Tick:SetPoint("RIGHT", -1, 0)
	b.Tick.Icon = kit:Image(b.Tick, "ink-check", "ARTWORK", 1, "red")
	b.Tick.Icon:SetSize(20, 20)
	b.Tick.Icon:SetPoint("CENTER", 1, 2)
	b.Quest = kit:QuestDot(b.Face, 6)
	b.Quest.Edge:SetPoint("CENTER", b.Face, "TOPRIGHT", -3, -3)
	function b:Paint()
		local s = self.stop
		local over = self.over or self.marked
		self.Over:SetShown(over or false)
		self.Face.Face:SetDesaturated(not over)
		self.Face.Face:SetVertexColor(1, over and 1 or 0.89, over and 1 or 0.70, 1)
		self.Face:SetAlpha(s.done and not over and 0.5 or 1)
		kit:TextColor(self.Name, over and "red" or s.done and "faint" or s.here and "ink" or "second")
		kit:TextColor(self.Number, s.done and "faint" or "second")
		kit:Tint(self.Stroke, "ink", 0.7)
		self.Stroke:SetShown(s.done)
		self.Tick.Icon:SetShown(s.done or over or false)
		kit:Tint(self.Tick.Icon, "red", s.done and 0.95 or self.Tick.over and 0.8 or 0.28)
	end
	entries[i] = b
	return b
end

-- Right page and bookmarks ---------------------------------------------------------------------------------------------------------------

local function buildRight(root)
	local p = CreateFrame("Frame", nil, root)
	p:SetPoint("TOPLEFT", right)
	p:SetPoint("BOTTOMRIGHT", right)
	look.Right = p
	acts().drag(p, function() return look.frame end, function() acts().saveWindow() end)
	p.Floor = kit:Button(p, { text = "", role = "title", size = 18, kind = "word", pad = 0, height = 24, onClick = function(b) if b.several then acts().floors(b) end end })
	p.Floor.Under:SetAlpha(0)
	p.Back = icon(p, "i-left", L["Map level"], function() acts().step(-1) end, 13)
	p.On = icon(p, "i-right", L["Map level"], function() acts().step(1) end, 13)
	p.Close = icon(p, "i-close", CLOSE or L["Close"], function() acts().close() end, 13)
	p.Close:SetPoint("TOPRIGHT", -14, -12)
	p.Smaller = icon(p, "i-mini", L["Small map"], function() acts().smaller() end)
	p.Smaller:SetPoint("RIGHT", p.Close, "LEFT", -2, 0)
	-- the plate the map is glued on
	plate = CreateFrame("Frame", nil, p)
	plate:SetFrameLevel(look.frame:GetFrameLevel()) -- under the map
	kit:Shadow(plate, 6, 0.4, nil, "BORDER")
	plate.Ground = kit:Fill(plate, "note", "BORDER", 0)
	plate.Ground:SetAllPoints()
	for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		kit:Line(plate, side, { 0.36, 0.25, 0.14, 0.75 }, "ARTWORK")
		local line = kit:Fill(plate, { 0.30, 0.20, 0.11 }, "ARTWORK", 3)
		local far = 5
		if i <= 2 then
			line:SetPoint(side .. "LEFT", far, i == 1 and -far or far)
			line:SetPoint(side .. "RIGHT", -far, i == 1 and -far or far)
			kit.Thin(line)
		else
			line:SetPoint("TOP" .. side, i == 3 and far or -far, -far)
			line:SetPoint("BOTTOM" .. side, i == 3 and far or -far, far)
			kit.Thin(line, true)
		end
	end
	look.Sheet(plate, 6)
	-- the corners it is stuck in, over the map
	plate.Corners = CreateFrame("Frame", nil, p)
	plate.Corners:SetAllPoints(plate)
	plate.Corners:SetFrameLevel(look.frame:GetFrameLevel() + 38)
	for _, corner in ipairs({ { "TOPLEFT", 0, 1, 0, 1, -4, 4 }, { "TOPRIGHT", 1, 0, 0, 1, 4, 4 }, { "BOTTOMLEFT", 0, 1, 1, 0, -4, -4 }, { "BOTTOMRIGHT", 1, 0, 1, 0, 4, -4 } }) do
		local t = kit:Image(plate.Corners, "photo-corner", "ARTWORK", 1)
		t:SetSize(30, 30)
		t:SetPoint(corner[1], corner[6], corner[7])
		t:SetTexCoord(corner[2], corner[3], corner[4], corner[5])
	end
	-- below it: what the map tells, and its tools
	below = CreateFrame("Frame", nil, p)
	below:SetHeight(26)
	below.Text = kit:Text(below, "italic", 12, "second")
	below.Text:SetPoint("LEFT", 2, 0)
	below.Text:SetWordWrap(false)
	below.Credit = kit:Text(below, "italic", 11.5, "second")
	below.Credit:SetWordWrap(false)
	-- without the left page: the next boss
	local n = kit:StopButton(below, "ANCHOR_TOP")
	below.Next = n
	n.Face = kit:Portrait(n, 26)
	n.Face:SetPoint("LEFT", 0, 0)
	n.Face.Ring = kit:Image(n.Face, "ink-ring", "OVERLAY", 1, "ink")
	n.Face.Ring:SetPoint("TOPLEFT", -1, 1)
	n.Face.Ring:SetPoint("BOTTOMRIGHT", 1, -1)
	n.Name = kit:Text(n, "bold", 12.5, "ink")
	n.Name:SetPoint("LEFT", 32, 0)
	n.Name:SetWordWrap(false)
	n.Tick = n:Part(DR.KitTip, function(x) acts().tick(x.index) end)
	n.Tick:SetSize(22, 22)
	n.Tick:SetPoint("LEFT", n.Name, "RIGHT", 4, 0)
	n.Tick.Icon = kit:Image(n.Tick, "ink-check", "ARTWORK", 1, "red")
	n.Tick.Icon:SetSize(20, 20)
	n.Tick.Icon:SetPoint("CENTER", 0, 2)
	function n:Paint()
		kit:TextColor(self.Name, self.over and "red" or "ink")
		kit:Tint(self.Tick.Icon, "red", self.Tick.over and 1 or 0.45)
	end
	look.Words = below
	look.Signs = {}
	for _, name in ipairs({ "legend", "newMap", "switch" }) do
		local s = CreateFrame("Frame", nil, p)
		kit:Shadow(s, 5, 0.4, -2)
		kit:Round(s, 3, "note", { 0.45, 0.33, 0.19, 0.6 })
		look.Signs[name] = s
	end
end

-- The bookmarks at the right edge of the book.
local MARKS = {
	{ key = "map", art = "i-map", text = "Map", color = { 0.62, 0.17, 0.12 }, click = function() acts().map() end },
	{ key = "dungeons", art = "i-dungeons", text = "Choose a dungeon", color = { 0.17, 0.33, 0.44 }, click = function(b) acts().dungeons(b) end },
	{ key = "guide", art = "i-guide", text = "Boss guide", color = { 0.25, 0.38, 0.20 }, click = function()
		if look.place == "guide" then acts().map() else acts().guide(look.guideAt) end -- like the others: the open one closes
	end },
	{ key = "options", art = "i-options", text = "Settings", color = { 0.45, 0.32, 0.15 }, click = function(b) acts().options(b) end },
}

local function buildMarks(root)
	look.Marks = {}
	for i, mark in ipairs(MARKS) do
		local b = CreateFrame("Button", nil, root)
		b:SetSize(TAB + 18, 38)
		b:SetFrameLevel(look.frame:GetFrameLevel() + 1)
		b.Art = kit:Image(b, "tab", "BACKGROUND", 1, mark.color)
		b.Art:SetPoint("TOPLEFT", 0, 0)
		b.Art:SetPoint("BOTTOMRIGHT", 0, 0)
		b.Icon = kit:Image(b, mark.art, "ARTWORK", 1, "onRed")
		b.Icon:SetSize(17, 17)
		b.Icon:SetPoint("RIGHT", -8, 0)
		b.key = mark.key
		function b:Paint()
			local k = self.on and 1.18 or self.over and 1.1 or 0.86
			self.Art:SetVertexColor(min(1, mark.color[1] * k), min(1, mark.color[2] * k), min(1, mark.color[3] * k), 1)
			kit:Tint(self.Icon, "onRed", (self.on or self.over) and 1 or 0.78)
			-- the open one stands out further
			self:ClearAllPoints()
			self:SetPoint("TOPLEFT", root, "TOPRIGHT", -B - 9 + ((self.on or self.over) and 5 or 0), -54 - ((self.at or i) - 1) * 46)
		end
		b:SetScript("OnClick", function(x) mark.click(x) end)
		b:SetScript("OnEnter", function(x)
			x.over = true
			x:Paint()
			kit.Tip(x, L[mark.text], nil, "ANCHOR_RIGHT")
		end)
		b:SetScript("OnLeave", function(x)
			x.over = false
			x:Paint()
			GameTooltip:Hide()
		end)
		look.Marks[i] = b
	end
end

function look:Build(root)
	buildBook(root)
	buildLeft(root)
	buildRight(root)
	buildMarks(root)
	self.Page = CreateFrame("Frame", nil, root)
	self.Page:SetPoint("TOPLEFT", B, -B)
	self.Page:SetPoint("BOTTOMRIGHT", -B, B)
	self.Page:SetFrameLevel(self.frame:GetFrameLevel() + 4)
	self.Gallery = DR.LookPages.Gallery(self, self.Page)
	self.Options = DR.LookPages.Options(self, self.Page)
	self.Heads = {}
	for i, raids in ipairs({ false, true }) do
		local b = kit:Button(self.Page, { text = raids and L["Raids"] or L["Dungeons"], role = "title", size = 24, kind = "word", height = 32, pad = 6, onClick = function()
			look.Gallery:Show_(raids)
			look:PaintHeads()
		end })
		b.raids = raids
		self.Heads[i] = b
	end
	self.Name = kit:Text(self.Page, "title", 25, "ink", "CENTER")
	self.Name:SetText(L["Settings"])
	self.Line = flourish(self.Page, 150)
	local foot = CreateFrame("Frame", nil, self.Page)
	foot:SetPoint("BOTTOMLEFT", 26, 10)
	foot:SetPoint("BOTTOMRIGHT", -26, 10)
	foot:SetHeight(26)
	foot.Report = kit:Button(foot, { text = L["Report a problem or idea"], size = 11.5, kind = "plain", height = 24, onClick = function() DR:ShowReport() end })
	foot.Report:SetPoint("LEFT")
	foot.Reset = kit:Button(foot, { text = L["Reset window size and position"], size = 11.5, kind = "plain", height = 24, onClick = function() acts().resetWindow() end })
	foot.Reset:SetPoint("LEFT", foot.Report, "RIGHT", 8, 0)
	local one, two = DR.LookPages.About()
	foot.One = kit:Text(foot, "italic", 10.5, "second", "RIGHT")
	foot.One:SetPoint("BOTTOMRIGHT", foot, "RIGHT", 0, 0)
	foot.One:SetText(one)
	foot.Two = kit:Text(foot, "italic", 10, "faint", "RIGHT")
	foot.Two:SetPoint("TOPRIGHT", foot, "RIGHT", 0, -2)
	foot.Two:SetText(two)
	self.Foot = foot
	self.PageClose = icon(self.Page, "i-close", CLOSE or L["Close"], function() acts().close() end, 13)
	self.PageClose:SetPoint("TOPRIGHT", -14, -12)
end

function look:Enter(frame, view)
	getmetatable(look).__index.Enter(self, frame, view)
	frame:SetClampRectInsets(0, TAB, 0, 0) -- the bookmarks stay on the screen
end

-- Placing --------------------------------------------------------------------------------------------------------------------------------

function look:Sizes(w, h, place, state)
	local needs = state ~= nil and (state.editing or not state.route)
	if place == nil and not needs and (DR.db.showStops == false or w < 720 or h < 380) then return 0 end
	return floor(DR.Clamp((w - 2 * B) * 0.355, 262, 420))
end

function look:Layout(w, h, place)
	self.w, self.h, self.place = w, h, place
	local s = self.state
	local side = self:Sizes(w, h, place, s)
	self.side = side
	local spread = place == "dungeons" or place == "options"
	local single = place == "options" and w < 762 -- one column of settings: one page, without the fold in its middle
	local fold = spread and floor(w / 2) or B + side
	if place == "guide" and DR.GuidePage then -- the film on the left page, its steps on the right one
		DR.GuidePage:Place(B + 20, B + 46, B + 10, B + 18 + 30, B + 12, 46)
		fold = floor(DR.GuidePage:Split(w))
	end
	book.Leather:SetTexCoord(0, (w - 6) / 256, 0, (h - 6) / 256)
	left:SetShown(not single and (side > 0 or place ~= nil))
	left:ClearAllPoints()
	left:SetPoint("TOPLEFT", B, -B)
	left:SetPoint("BOTTOMRIGHT", book, "BOTTOMLEFT", fold, B)
	right:ClearAllPoints()
	right:SetPoint("TOPLEFT", left:IsShown() and fold or B, -B)
	right:SetPoint("BOTTOMRIGHT", -B, B)
	right.Fold:SetAlpha(left:IsShown() and 1 or 0.35)
	self.Left:SetShown(place == nil and side > 0)
	self.Right:SetShown(place == nil)
	self.Page:SetShown(spread)
	self.Gallery:SetShown(place == "dungeons")
	self.Options:SetShown(place == "options")
	self.Foot:SetShown(place == "options")
	self.Name:SetShown(place == "options")
	for _, b in ipairs(self.Heads) do b:SetShown(place == "dungeons") end
	local map = self.view.frame
	map:SetShown(place == nil)
	plate:ClearAllPoints()
	plate:SetPoint("TOPLEFT", self.Right, "TOPLEFT", side > 0 and 24 or 16, -42)
	plate:SetPoint("BOTTOMRIGHT", self.Right, "BOTTOMRIGHT", -20, 42)
	map:ClearAllPoints()
	map:SetPoint("TOPLEFT", plate, "TOPLEFT", 6, -6)
	map:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", -6, 6)
	self.view:SetInsets()
	below:ClearAllPoints()
	below:SetPoint("TOPLEFT", plate, "BOTTOMLEFT", 0, -6)
	below:SetPoint("TOPRIGHT", plate, "BOTTOMRIGHT", 0, -6)
	local grip = self.frame.Grip
	grip:SetFrameLevel(self.frame:GetFrameLevel() + 70)
	grip:SetSize(14, 14)
	grip:ClearAllPoints()
	grip:SetPoint("BOTTOMRIGHT", -B - 1, B + 1)
	if spread then
		local half = single and w - 2 * B or floor(w / 2) - B -- the fold, in the page
		self.Line:ClearAllPoints()
		self.PageClose:Show()
		local list = place == "options" and self.Options or self.Gallery
		list:ClearAllPoints()
		list:SetPoint("TOPLEFT", 28, -70)
		list:SetPoint("BOTTOMRIGHT", -24, place == "options" and 44 or 14)
		self.Name:ClearAllPoints()
		self.Name:SetPoint("CENTER", self.Page, "TOPLEFT", half / 2, -30)
		self.Line:SetPoint("CENTER", self.Page, "TOPLEFT", half / 2, -54)
		local gap, both = min(30, floor(half / 12)), nil
		for _, size in ipairs({ 24, 21, 18, 16 }) do
			both = gap
			for _, b in ipairs(self.Heads) do
				kit:SetFont(b.Label, "title", size)
				b:Fit()
				b:ClearAllPoints()
				both = both + b.need
			end
			if both <= half - 24 then break end
		end
		self.Heads[1]:SetPoint("LEFT", self.Page, "TOPLEFT", max(6, floor((half - both) / 2)), -30)
		self.Heads[2]:SetPoint("LEFT", self.Heads[1], "RIGHT", gap, 0)
		self:Spread(half)
	end
	if s then self:Arrange(s) else self:LayoutMarks() end
	self:PlaceTools(self.view)
end

-- What stands on both pages leaves the fold free: the columns left and right of it.
function look:Spread(half)
	self.card.fold = 26
	self.option.fold = 10
	self.option.gap = 40
	if self.place == "dungeons" and self.opened ~= "dungeons" then
		self.Gallery:Open()
		self:PaintHeads()
	elseif self.place == "dungeons" then
		self.Gallery:Fill()
	else
		self.Options:Fill()
	end
	self.opened = self.place
end

function look:PaintHeads()
	for _, b in ipairs(self.Heads) do
		b.on = b.raids == self.Gallery.raids
		b:Paint()
	end
end

function look:LayoutMarks()
	local n = 0
	for _, b in ipairs(self.Marks) do
		if b:IsShown() then n = n + 1 end
		b.at, b.on = n, b.key == (self.place or "map")
		b:Paint()
	end
end

function look:Arrange(s)
	-- the guide's bookmark: the next boss with a guide, else the first one with one
	self.guideAt = nil
	for _, stop in ipairs(s.stops) do
		if stop.guide and (not self.guideAt or stop.index == s.nextIndex) then self.guideAt = stop.index end
	end
	self.Marks[3]:SetShown(self.guideAt ~= nil or self.place == "guide")
	self:LayoutMarks()
	if self.place ~= nil then return end
	if self.side > 0 then self:ArrangeLeft(s) end
	self:ArrangeRight(s)
end

local function centered(b, x, y)
	b:Fit()
	b:ClearAllPoints()
	b:SetPoint("CENTER", look.Left, "TOPLEFT", x, y)
end

function look:ArrangeLeft(s)
	local p = self.Left
	local w, h = self.side, self.h - 2 * B
	local mid, pad = floor(w / 2) - 4, 24
	local inner = w - pad - 34
	local say = not s.route and L["No route for this dungeon yet. Create one or import a route text."] or #s.stops == 0 and not s.editing and L["This route has no stops yet."] or nil
	local listed = not s.editing and say == nil
	-- the drawing takes what the list leaves
	local high, at = 0, 0
	if listed then high, at = self:FillList(s, inner + 8) end
	local artH = floor(DR.Clamp(h - 85 - 42 - (listed and high or 240), 62, min(150, h * 0.27)))
	p.Art:ClearAllPoints()
	p.Art:SetPoint("TOPLEFT", 12, -8)
	p.Art:SetSize(w - 34, artH)
	local got = DR.DungeonArt(p.Art, s.key, w - 34, artH, 0.96, 0.35)
	p.Art:SetShown(got)
	local y = got and -artH - 14 or -30
	kit:FitText(p.Title.Label, "title", s.name, inner + 6, 28, 25, 22, 19, 17)
	centered(p.Title, mid, y)
	y = y - 22
	p.Sub.zone = not s.inside and s.zone or nil
	p.Sub:SetEnabled(p.Sub.zone ~= nil)
	p.Sub.Label:SetText(levelInk(s) .. (s.zone and s.level and "  \194\183  " or "") .. (s.zone or ""))
	centered(p.Sub, mid, y)
	y = y - 16
	p.Flourish:ClearAllPoints()
	p.Flourish:SetPoint("CENTER", p, "TOPLEFT", mid, y)
	y = y - 17
	p.Edit:SetShown(s.route ~= nil and not s.editing)
	p.Route.Label:SetText(s.routeName)
	p.Route.Label:SetWidth(0)
	-- as wide as what can be read of the name, so the pencil stays beside it
	local name = min(p.Route.Label:GetStringWidth(), inner - 60)
	p.Route.Label:SetWidth(name + 1)
	p.Route.Label:ClearAllPoints()
	p.Route.Label:SetPoint("CENTER")
	p.Route:SetWidth(name)
	p.Route:ClearAllPoints()
	p.Route:SetPoint("CENTER", p, "TOPLEFT", mid - 6, y)
	p.Edit:ClearAllPoints()
	p.Edit:SetPoint("LEFT", p.Route, "RIGHT", 20, 0)
	y = y - 16

	local list = p.List
	list:ClearAllPoints()
	list:SetPoint("TOPLEFT", pad - 6, y)
	list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -30, 42)
	list:Display(listed)
	if listed then
		list:Content(inner + 8, high)
		-- the note in view, with the entry before it
		local shown = (s.nextIndex or 0) .. ":" .. s.done .. ":" .. s.key
		if shown ~= self.shownAt then
			self.shownAt = shown
			list:To(at - 34)
		end
	end
	p.Say:SetShown(say ~= nil)
	p.New:SetShown(not s.route)
	p.Import:SetShown(not s.route)
	if say then
		p.Say:SetText(say)
		p.Say:SetWidth(inner)
		p.Say:ClearAllPoints()
		p.Say:SetPoint("TOP", p, "TOPLEFT", mid, y - 14)
		local all = p.New.need + 8 + p.Import.need
		p.New:ClearAllPoints()
		p.New:SetPoint("TOPLEFT", mid - all / 2, y - 14 - p.Say:GetStringHeight() - 14)
		p.Import:ClearAllPoints()
		p.Import:SetPoint("LEFT", p.New, "RIGHT", 8, 0)
	end
	p.Tools:SetShown(s.editing)
	if s.editing then
		p.Tools:ClearAllPoints()
		p.Tools:SetPoint("TOPLEFT", pad, y - 8)
		p.Tools:Place(inner, h + y - 8 - 10)
	end
	local counted = s.total > 0 and not s.editing
	p.Number:SetText(counted and "\194\183  " .. s.done .. " / " .. s.total .. "  \194\183" or "")
	p.Again:SetShown(s.begun and not s.editing)
	p.Again:SetLabel(L["New run"])
	-- in the middle, or between the time and the button; that one is only its sign where a language needs more room
	local number, from = p.Number:GetStringWidth(), 24 + 50
	if p.Again:IsShown() and w - 18 - p.Again.need - 6 - from < number then p.Again:SetLabel("") end
	local to = p.Again:IsShown() and w - 18 - p.Again.need - 6 or w
	p.Number:ClearAllPoints()
	p.Number:SetPoint("BOTTOM", p, "BOTTOMLEFT", min(mid, to - number / 2), 16)
	p.NumberHover:SetShown(counted)
end

-- Fills the list; returns its height and where the note stands.
function look:FillList(s, w)
	local p = self.Left
	local y = 2
	p.Note:SetShown(s.nextStop ~= nil)
	local noteTop = 0
	for i, stop in ipairs(s.stops) do
		local b = entries[i] or makeEntry(i) -- also where the note takes its place: the list must have no holes
		if stop.next and not stop.done then
			noteTop = y + 3
			y = noteTop + self:FillNote(stop, w, noteTop) + 6
			b:Hide()
		else
			b:SetStop(stop)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", 0, -y)
			b:SetSize(w, 27)
			local pictured = b.Face:Set(stop) -- without a picture the number stands in its circle
			b.Number:SetText(pictured and stop.kind == "boss" and stop.label or "")
			b.Sign:SetShown(pictured and stop.kind ~= "boss")
			if stop.kind ~= "boss" then
				b.Sign:SetTexture(LOOK .. (stop.kind == "rare" and "i-star" or "i-plus"), "CLAMP", "CLAMP", "TRILINEAR")
			end
			b.Quest:Set(stop.goals)
			b.Name:SetText(stop.name)
			b.Name:SetWidth(0)
			local name = min(b.Name:GetStringWidth(), w - 56 - 26)
			b.Name:SetWidth(name + 1)
			b.Stroke:ClearAllPoints()
			b.Stroke:SetPoint("LEFT", b.Name, "LEFT", -4, 0)
			b.Stroke:SetWidth(name + 9)
			local where = stop.room or not stop.here and DR:GetFloorName(stop.floor) or ""
			b.Room:SetText(where)
			b.Room:SetWidth(0)
			b.Room:SetShown(where ~= "" and 56 + name + 12 + b.Room:GetStringWidth() <= w - 24)
			b:Show()
			b:Paint()
			y = y + 27
		end
	end
	for i = #s.stops + 1, #entries do entries[i]:Hide() end
	p.Seal:SetShown(s.finished)
	if s.finished then
		p.Seal:ClearAllPoints()
		p.Seal:SetPoint("TOPLEFT", 0, -y - 4)
		p.Seal:SetWidth(w)
		p.Seal.Text:SetText(s.done < s.total and L["Last boss down"] or L["All bosses down"])
		p.Seal.Time:SetText(s.time and s.time .. (s.best == s.time and "" or s.best and "   " .. L["Best %s"]:format(s.best) or "") or "")
		noteTop, y = y, y + 80
	end
	return y + 2, noteTop
end

function look:FillNote(stop, w, top)
	local n = self.Left.Note
	n:SetStop(stop)
	n:ClearAllPoints()
	n:SetPoint("TOPLEFT", 2, -top)
	local pictured = n.Face:Set(stop)
	n.Dot:Set(stop.goals)
	n.Caption:SetText(L["Next boss"])
	local text = w - 2 - 70 - 34
	kit:FitLines(n.Name, "bold", (pictured and stop.kind == "boss" and stop.label .. ". " or "") .. stop.name, text, 2, 15, 14, 13, 12, 11)
	local where = stop.room or not stop.here and DR:GetFloorName(stop.floor) or ""
	n.Room:SetText(where)
	n.Room:SetWidth(text + 26)
	local nameHigh = n.Name:GetStringHeight()
	local all = 15 + nameHigh + (where ~= "" and 16 or 0)
	local y = -9 - max(0, (50 - all) / 2)
	n.Caption:ClearAllPoints()
	n.Caption:SetPoint("TOPLEFT", 69, y)
	n.Name:ClearAllPoints()
	n.Name:SetPoint("TOPLEFT", 69, y - 15)
	n.Room:ClearAllPoints()
	n.Room:SetPoint("TOPLEFT", 69, y - 15 - nameHigh - 1)
	y = -9 - max(50, all) - 7
	local quests = DR.QuestText(stop, inked)
	n.Quest:SetShown(quests ~= nil)
	if quests then
		n.Quest:SetText(quests)
		n.Quest:SetWidth(w - 24)
		n.Quest:ClearAllPoints()
		n.Quest:SetPoint("TOPLEFT", 11, y)
		y = y - n.Quest:GetStringHeight() - 5
	end
	n.Text:SetShown(stop.note ~= "")
	if stop.note ~= "" then
		n.Text:SetText(stop.note)
		n.Text:SetWidth(w - 24)
		n.Text:ClearAllPoints()
		n.Text:SetPoint("TOPLEFT", 11, y)
		y = y - n.Text:GetStringHeight() - 8
	end
	for _, b in ipairs({ n.Tick, n.Guide, n.Find }) do b.index = stop.index end
	n.Tick:Fit()
	n.Tick:ClearAllPoints()
	n.Tick:SetPoint("TOPLEFT", 10, y)
	n.Guide:SetShown(stop.guide)
	n.Guide:Fit()
	n.Guide:ClearAllPoints()
	n.Guide:SetPoint("LEFT", n.Tick, "RIGHT", 6, 0)
	n.Find:ClearAllPoints()
	n.Find:SetPoint("LEFT", stop.guide and n.Guide or n.Tick, "RIGHT", 6, 0)
	n.Find:SetShown(10 + n.Tick.need + (stop.guide and n.Guide.need + 6 or 0) + 31 <= w - 8)
	local high = -y + 25 + 9
	n:SetSize(w - 2, high)
	n:Paint()
	return high
end

function look:ArrangeRight(s)
	local p = self.Right
	local several = #s.floors > 1
	local wide = self.w - 2 * B - self.side
	local bare = self.side == 0
	local now = s.floors[s.floorIndex]
	p.Floor.several = several
	p.Floor:SetEnabled(several)
	p.Floor.name = now and now.name or s.name
	if bare then p.Floor.name = several and s.name .. ": " .. p.Floor.name or s.name end
	p.Floor.number = several and s.floorIndex .. " / " .. #s.floors or ""
	self:PlaceTitle()
	p.Back:ClearAllPoints()
	p.Back:SetPoint("RIGHT", p.Floor, "LEFT", -4, 0)
	p.On:ClearAllPoints()
	p.On:SetPoint("LEFT", p.Floor, "RIGHT", 4, 0)
	p.Back:SetEnabled(s.floorIndex > 1)
	p.On:SetEnabled(s.floorIndex < #s.floors)
	local n, stop = below.Next, s.nextStop
	n:SetShown(bare and stop ~= nil and not s.editing)
	if n:IsShown() then
		n:SetStop(stop)
		n:ClearAllPoints()
		n:SetPoint("LEFT")
		n.Face:Set(stop)
		n.Name:SetText(stop.name)
		n.Name:SetWidth(0)
		n:SetSize(32 + n.Name:GetStringWidth() + 28, 26)
		n:Paint()
	end
end

-- The level over the plate: in the middle of the page where there is room between the switch of the maps and the buttons, else
-- between them; on a narrow page only its number.
function look:PlaceTitle()
	local p, view = self.Right, self.view
	local label, several = p.Floor.Label, p.Floor.several
	local wide = self.w - 2 * B - self.side
	local from = (self.side > 0 and 20 or 12) + (view.artSwitch:IsShown() and self:SizeSwitch(view, 22, 7) + 8 or 0)
	local to = wide - 62
	local arrows = several and 24 or 0
	local room = to - from - 2 * arrows
	if room < 90 then arrows, room = 0, to - from end
	kit:FitText(label, "title", room < 90 and p.Floor.number or p.Floor.name, room, 19, 17, 15, 13)
	label:SetWidth(0)
	if label:GetStringWidth() > room then label:SetWidth(max(1, room)) end
	p.Floor:Fit()
	local half = p.Floor:GetWidth() / 2 + arrows
	p.Floor:ClearAllPoints()
	p.Floor:SetPoint("CENTER", p, "TOPLEFT", DR.Clamp(wide / 2, from + half, max(from + half, to - half)), -24)
	p.Back:SetShown(arrows > 0)
	p.On:SetShown(arrows > 0)
end

-- The map's own signs and buttons: the words below the plate, the switch in the line of the level, notes for the rest --------------

-- On the map itself, each on a note: the name of the room at its lower edge (status) and whose map it is at the upper one (credit).
function look:Notes(view, status, credit, switch)
	for name, shown in pairs({ status = status, credit = credit }) do
		view[name]:SetAlpha(shown and 1 or 0)
		view[name .. "Back"]:SetColorTexture(c.note[1], c.note[2], c.note[3], shown and 0.94 or 0)
	end
	return self:MiniWords(view, 12, 9, switch)
end

function look:PlaceTools(view)
	if not self.w or not below then return end
	local mini = not self:HasMap()
	for _, name in ipairs({ "status", "legend", "credit", "newMap" }) do
		view[name .. "Back"]:SetColorTexture(0, 0, 0, 0)
		kit:SetFont(view[name], "italic", 12)
		view[name]:SetShadowColor(0, 0, 0, 0)
		kit:TextColor(view[name], "ink")
	end
	local signs, map = self.Signs, view.frame
	local parent = mini and self.MiniRoot or self.Right
	for _, s in pairs(signs) do
		s:Hide()
		if s:GetParent() ~= parent then s:SetParent(parent) end
		s:SetFrameLevel(map:GetFrameLevel() + 39)
	end
	if not mini and self.place ~= nil then return end
	view.status:SetAlpha(0)
	view.credit:SetAlpha(0)
	local status = view.status:IsShown() and view.status:GetText() or ""
	local credit = view.credit:IsShown() and view.credit:GetText() or ""
	local switch = view.artSwitch
	local x, y = 12, -12
	if mini then
		y = y - (self:PlaceMini(view, status, credit) or 0)
	else
		local n = self:EachTool(view, function(b, i)
			b:SetSize(26, 26)
			b:SetPoint("RIGHT", below, "RIGHT", -(i - 1) * 28, 0)
		end, below)
		-- the way the map names the room, and beside it whose map it is; where the line is too short for both, that stands on the map
		local free = below:GetWidth() - n * 28 - 10
		local from = below.Next:IsShown() and below.Next:GetWidth() + 14 or 2
		below.Text:SetText(status)
		below.Credit:SetText(credit)
		below.Text:SetWidth(0)
		below.Credit:SetWidth(0)
		below.Text:ClearAllPoints()
		below.Text:SetPoint("LEFT", from, 0)
		below.Credit:ClearAllPoints()
		local room, wide = free - from, status ~= "" and below.Text:GetStringWidth() or 0
		below.Credit:SetPoint("LEFT", from + (wide > 0 and wide + 18 or 0), 0)
		local beside = credit == "" or (wide > 0 and wide + 18 or 0) + below.Credit:GetStringWidth() <= room
		below.Credit:SetShown(beside)
		if wide > room then below.Text:SetWidth(max(1, room)) end
		local taken = self:Notes(view, false, not beside)
		if not beside then y = y - taken end
		plate.Corners:SetShown(credit == "") -- nothing over the corners of Santiago's maps
		DR.MoveTool(switch, self.Right, map:GetFrameLevel() + 41)
		self:PlaceTitle()
		switch:ClearAllPoints()
		switch:SetPoint("BOTTOMLEFT", plate, "TOPLEFT", -4, 3)
	end
	for _, name in ipairs({ "legend", "newMap" }) do
		local fs, s = view[name], signs[name]
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", map, "TOPLEFT", x + 10, y - 8)
		if name == "newMap" then fs:SetPoint("TOPRIGHT", map, "TOPRIGHT", -30, y - 8) end
		if fs:IsShown() then
			s:ClearAllPoints()
			s:SetPoint("TOPLEFT", fs, "TOPLEFT", -10, 8)
			s:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", 10, -8)
			s:Show()
			y = y - fs:GetStringHeight() - 24
		end
	end
end

function look:PaintTools(view)
	getmetatable(look).__index.PaintTools(self, view)
	for _, s in ipairs(view.artSwitch.segments) do
		if not s.inkLine then
			s.inkLine = kit:Image(s, "ink-stroke", "OVERLAY", 2, "red")
			s.inkLine:SetPoint("TOPLEFT", s.Text, "BOTTOMLEFT", -3, 1)
			s.inkLine:SetPoint("TOPRIGHT", s.Text, "BOTTOMRIGHT", 3, 1)
			s.inkLine:SetHeight(5)
		end
		s.inkLine:SetShown(s.On:IsShown())
	end
end

function look:Leave()
	for _, s in ipairs(self.view.artSwitch.segments) do
		if s.inkLine then s.inkLine:Hide() end
	end
	self.view.status:SetAlpha(1)
	self.view.credit:SetAlpha(1)
	getmetatable(look).__index.Leave(self)
end

-- Drawing the run --------------------------------------------------------------------------------------------------------------------------

function look:Refresh(s)
	if not self.w then return end
	if self:HasMap() and (self:Sizes(self.w, self.h, s.page, s) ~= self.side or s.page ~= self.place) then
		return self:Layout(self.frame:GetWidth(), self.frame:GetHeight(), s.page)
	end
	if self.place == "dungeons" then self.Gallery:Fill() end
	if self.place == "options" then self.Options:Fill() end
	self:Arrange(s)
	self:Time(s)
	if self:HasMap() then self:PlaceTools(self.view) end
end

function look:Time(s)
	local p = self.Left
	p.Time:SetText(s.time or "")
	p.Best:SetText(s.best and L["Best %s"]:format(s.best) or "")
	p.Best:ClearAllPoints()
	p.Best:SetPoint("LEFT", p.Time, "RIGHT", s.time and 8 or 0, 0)
	-- not where the page's number stands
	local room = self.side / 2 - 4 - 24 - p.Number:GetStringWidth() / 2 - 8
	p.Best:SetShown((s.time and p.Time:GetStringWidth() + 8 or 0) + p.Best:GetStringWidth() <= room)
	p.Time:SetShown(self.state == nil or not self.state.editing)
end

function look:Hover(index)
	for _, b in ipairs(entries) do
		if b:IsShown() and b.marked ~= (b.index == index) then
			b.marked = b.index == index
			b:Paint()
		end
	end
end

-- The dungeons as photographs in the book ------------------------------------------------------------------------------------------------------

look.card = {
	width = 206, gap = 22, rowGap = 20, rightRoom = 12, part = 1, at = 0.4, fold = 26,
	height = function(w) return floor((w - 12) * 0.56) + 52 end,
	Build = function(card)
		kit:Shadow(card, 7, 0.36, -4)
		card.Paper = kit:Fill(card, "note", "BACKGROUND", 0)
		card.Paper:SetAllPoints()
		card.Art:SetPoint("TOPLEFT", 6, -6)
		card.Art:SetPoint("TOPRIGHT", -6, -6)
		card.Tone = kit:Fill(card, { 0.898, 0.834, 0.706, 0.13 }, "BACKGROUND", 2) -- a print, its black faded
		card.Lines = {}
		for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do card.Lines[i] = kit:Line(card, side, { 0.45, 0.33, 0.19, 0.5 }, "BORDER") end
		card.Name = kit:Text(card, "title", 16, "ink", "CENTER")
		card.Name:SetWordWrap(false)
		card.Sub = kit:Text(card, "italic", 11, "second", "CENTER")
		card.Sub:SetWordWrap(false)
		card.Count = kit:Text(card, "bold", 11, "red", "RIGHT")
		card.Ribbon = kit:Image(card, "ribbon", "ARTWORK", 3, { 0.72, 0.17, 0.12 })
		card.Ribbon:SetSize(20, 40)
		card.Ribbon:SetPoint("TOPRIGHT", -14, 1)
		card.Seal = kit:Image(card, "seal", "ARTWORK", 3)
		card.Seal:SetSize(40, 40)
		card.Here = kit:Text(card, "bold", 11, "red")
	end,
	Place = function(card, w)
		card.artW, card.artH = w - 12, floor((w - 12) * 0.56)
		card.Art:SetHeight(card.artH)
		card.Tone:SetPoint("TOPLEFT", card.Art)
		card.Tone:SetPoint("BOTTOMRIGHT", card.Art)
		card.Name:SetPoint("TOP", card, "TOP", 0, -card.artH - 11)
		card.Sub:SetPoint("TOP", card, "TOP", 0, -card.artH - 31)
		card.Sub:SetWidth(w - 12)
		card.Seal:SetPoint("CENTER", card.Art, "BOTTOMRIGHT", -18, 10)
	end,
	Paint = function(card)
		local s, w = card.info, card.w
		kit:FitText(card.Name, "title", s.name, w - 14, 17, 15.5, 14, 12.5)
		card.Name:SetWidth(w - 12)
		local line = s.level and (s.levelColor and "|cff" .. inked(s.levelColor) .. s.level .. "|r" or s.level) or ""
		if s.zone then line = line .. "  \194\183  " .. s.zone end
		if s.done > 0 and s.done < s.total then line = line .. "  \194\183  |cff92271a" .. s.done .. "/" .. s.total .. "|r" end
		if s.best then line = line .. "  \194\183  " .. s.best end
		card.Sub:SetText(line)
		card.Art:SetDesaturated(not card.over and not card.current)
		card.Art:SetVertexColor(1, (card.over or card.current) and 1 or 0.86, (card.over or card.current) and 1 or 0.64, 1)
		card.Tone:SetShown(not card.over and not card.current)
		card.Ribbon:SetShown(card.current)
		card.Seal:SetShown(s.total > 0 and s.done >= s.total)
		kit:TextColor(card.Name, (card.over or card.current) and "red" or "ink")
		for _, line_ in ipairs(card.Lines) do line_:SetColorTexture(0.45, 0.33, 0.19, card.over and 1 or 0.5) end
	end,
}

-- The settings with boxes to tick -----------------------------------------------------------------------------------------------------------------

look.option = {
	height = 27, toggle = 22, top = 6, size = 12.5, head = 34, gap = 40, groupGap = 14, columnMin = 320, fold = 10,
	chipHeight = 21, chipSize = 12, chipPad = 10, chipGap = 1, chipTop = 3, chipRole = "text", aboutRole = "italic",
	BuildHead = function(head)
		head.Label = kit:Text(head, "title", 18, "red")
		head.Label:SetPoint("BOTTOMLEFT", 0, 8)
		local line = kit:Image(head, "ink-line", "ARTWORK", 1, "second")
		line:SetPoint("BOTTOMLEFT", 0, 1)
		line:SetPoint("BOTTOMRIGHT", 0, 1)
		line:SetHeight(5)
	end,
	Build = function(row)
		row.Box = CreateFrame("Frame", nil, row)
		row.Box:SetSize(14, 14)
		row.Box:SetPoint("RIGHT", -3, 0)
		kit:Round(row.Box, 3, "note", "ink")
		row.Tick = kit:Image(row.Box, "ink-check", "OVERLAY", 3, "red")
		row.Tick:SetSize(24, 24)
		row.Tick:SetPoint("CENTER", 3, 4)
		row.Over = kit:Slices(row, "round", 4, "BACKGROUND", 0, "over", 4)
	end,
	Paint = function(row)
		local toggle = row.choices == nil
		row.Box:SetShown(toggle)
		row.Tick:SetShown(toggle and row.on)
		row.Over:SetShown(toggle and row.over or false)
		kit:TextColor(row.Label, toggle and row.over and "red" or "ink")
	end,
	BuildChip = function(chip)
		-- the chosen one is ringed in ink
		chip.Ring = kit:Image(chip, "ink-oval", "BACKGROUND", 2, "red")
		chip.Ring:SetPoint("TOPLEFT", -3, 4)
		chip.Ring:SetPoint("BOTTOMRIGHT", 3, -4)
	end,
	PaintChip = function(chip)
		local narrow = chip:GetWidth() < 40
		chip.Ring:SetTexture(LOOK .. (narrow and "ink-ring" or "ink-oval"), "CLAMP", "CLAMP", "TRILINEAR")
		chip.Ring:SetShown(chip.on or false)
		kit:TextColor(chip.Label, chip.on and "red" or chip.over and "red" or "second")
	end,
}

-- The small map -------------------------------------------------------------------------------------------------------------------------------------

function look:BuildMini(mini)
	local m = CreateFrame("Frame", nil, mini)
	m:SetAllPoints()
	self.MiniRoot = m
	-- the paper above and below the map; the sheet under the map follows the setting "Small map background"
	m.Papers = {}
	for i = 1, 2 do
		local t = m:CreateTexture(nil, "BACKGROUND", nil, 1)
		t:SetTexture(LOOK .. "paper", "CLAMP", "CLAMP", "TRILINEAR")
		t:SetTexCoord(0, 0.7, i == 1 and 0 or 0.5, i == 1 and 0.06 or 0.58)
		m.Papers[i] = t
	end
	m.Papers[1]:SetPoint("TOPLEFT")
	m.Papers[1]:SetPoint("TOPRIGHT")
	m.Papers[1]:SetHeight(28)
	m.Papers[2]:SetPoint("BOTTOMLEFT")
	m.Papers[2]:SetPoint("BOTTOMRIGHT")
	m.Papers[2]:SetHeight(38)
	for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do kit:Line(m, side, { 0.25, 0.15, 0.08 }, "BORDER") end
	kit:Shadow(m, 9, 0.5)
	local head = CreateFrame("Frame", nil, m)
	head:SetPoint("TOPLEFT", 1, -1)
	head:SetPoint("TOPRIGHT", -1, -1)
	head:SetHeight(26)
	head:SetFrameLevel(mini:GetFrameLevel() + 3)
	acts().drag(head, function() return mini end, function() mini.Save() end)
	m.Head = head
	m.Title = kit:Text(head, "title", 16, "ink")
	m.Title:SetPoint("LEFT", 10, 0)
	m.Title:SetWordWrap(false)
	m.Level = kit:Text(head, "italic", 11.5, "second")
	m.Level:SetWordWrap(false)
	local function small(art, tip, onClick)
		return kit:Button(head, { icon = art, iconSize = 12, kind = "bare", box = 20, tip = tip, onClick = onClick, anchor = "ANCHOR_BOTTOM" })
	end
	m.Close = small("i-close", CLOSE or L["Close"], function() acts().closeMini() end)
	m.Close:SetPoint("RIGHT", -4, 0)
	m.Larger = small("i-fit", L["Larger map"], function() acts().larger() end)
	m.Larger:SetPoint("RIGHT", m.Close, "LEFT", -1, 0)
	m.tools = 0
	m.Edge = CreateFrame("Frame", nil, m)
	for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do kit:Line(m.Edge, side, { 0.25, 0.16, 0.09, 0.9 }, "BORDER") end
	m.Sheet = CreateFrame("Frame", nil, m.Edge)
	m.Sheet:SetAllPoints()
	m.Sheet:SetFrameLevel(m.Edge:GetFrameLevel())
	look.Sheet(m.Sheet, 0)
	local foot = kit:StopButton(m, "ANCHOR_LEFT")
	foot:SetPoint("BOTTOMLEFT", 4, 2)
	foot:SetPoint("BOTTOMRIGHT", -4, 2)
	foot:SetHeight(34)
	foot:SetFrameLevel(mini:GetFrameLevel() + 3)
	m.Foot = foot
	foot.Face = kit:Portrait(foot, 26)
	foot.Face:SetPoint("LEFT", 4, 0)
	foot.Face.Ring = kit:Image(foot.Face, "ink-ring", "OVERLAY", 1, "ink")
	foot.Face.Ring:SetPoint("TOPLEFT", -1, 1)
	foot.Face.Ring:SetPoint("BOTTOMRIGHT", 1, -1)
	foot.Name = kit:Text(foot, "bold", 12, "ink")
	foot.Name:SetWordWrap(false)
	foot.Room = kit:Text(foot, "italic", 11, "second")
	foot.Room:SetWordWrap(false)
	foot.Count = kit:Text(foot, "title", 14, "red", "RIGHT")
	foot.Paint = function(x) kit:TextColor(x.Name, x.over and "red" or "ink") end
	return m
end

function look:LayoutMini(mini, map)
	local m = self.MiniRoot
	if not m then return end
	local foot = self.state ~= nil and self.state.nextStop ~= nil and mini:GetHeight() >= 190
	m.Foot:SetShown(foot)
	m.Papers[2]:SetShown(foot)
	map:ClearAllPoints()
	map:SetPoint("TOPLEFT", mini, "TOPLEFT", 1, -28)
	map:SetPoint("BOTTOMRIGHT", mini, "BOTTOMRIGHT", -1, foot and 38 or 1)
	m.Edge:ClearAllPoints()
	m.Edge:SetPoint("TOPLEFT", map, "TOPLEFT", -1, 1)
	m.Edge:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", 1, -1)
	self:MiniGround(DR.MapAlpha())
	mini.Grip:ClearAllPoints()
	mini.Grip:SetPoint("BOTTOMRIGHT", -1, 1)
end

function look:MiniGround(alpha)
	if self.MiniRoot then self.MiniRoot.Sheet:SetAlpha(alpha) end
end

-- Its head: the dungeon, its level where there is room, the map's buttons; its foot: the next boss and the switch of the maps.
function look:PlaceMini(view, status, credit)
	local m = self.MiniRoot
	if not m then return end
	local n = self:EachTool(view, function(b, i)
		b:SetSize(20, 20)
		b:SetPoint("RIGHT", m.Larger, "LEFT", -3 - (i - 1) * 21, 0)
	end, m.Head)
	m.tools = n * 21 + (n > 0 and 5 or 0)
	local switch, foot = view.artSwitch, m.Foot
	local wide = 0
	if switch:IsShown() then
		DR.MoveTool(switch, foot:IsShown() and foot or view.frame, view.frame:GetFrameLevel() + 41)
		wide = self:SizeSwitch(view, 18, 6)
		switch:ClearAllPoints()
		if foot:IsShown() then
			switch:SetPoint("RIGHT", foot, "RIGHT", -16, 1)
		else
			local s = self.Signs.switch
			switch:SetPoint("TOPLEFT", view.frame, "TOPLEFT", 8, -5)
			s:ClearAllPoints()
			s:SetPoint("TOPLEFT", switch, "TOPLEFT", -3, 1)
			s:SetPoint("BOTTOMRIGHT", switch, "BOTTOMRIGHT", 3, -3)
			s:Show()
		end
	end
	m.switch = foot:IsShown() and wide or 0
	self:FitMini()
	return self:Notes(view, status ~= "", credit ~= "", switch:IsShown() and not foot:IsShown() and wide or nil)
end

function look:FitMini()
	local m, s = self.MiniRoot, self.state
	if not m or not s then return end
	local wide = (m:GetWidth() or 0) - 10 - 50 - m.tools
	kit:FitText(m.Title, "title", s.name, wide, 17, 15.5, 14, 12.5)
	m.Title:SetWidth(0)
	if m.Title:GetStringWidth() > wide then m.Title:SetWidth(max(1, wide)) end
	local level = #s.floors > 1 and s.floorIndex .. "/" .. #s.floors .. "  " .. s.floors[s.floorIndex].name or ""
	self:FitLevel(m.Level, level, wide - m.Title:GetStringWidth() - 10)
	m.Level:ClearAllPoints()
	m.Level:SetPoint("LEFT", m.Title, "RIGHT", 8, -1)
	local foot = m.Foot
	foot.Count:ClearAllPoints()
	foot.Count:SetPoint("RIGHT", -16 - (m.switch or 0) - ((m.switch or 0) > 0 and 8 or 4), 0)
	local room = (m:GetWidth() or 0) - 46 - 30 - foot.Count:GetStringWidth() - (m.switch or 0) - 10
	foot.Name:SetWidth(max(1, room))
	foot.Room:SetWidth(max(1, room))
end

function look:RefreshMini(s, m)
	if not m then return end
	local stop, foot = s.nextStop, m.Foot
	if stop then
		foot:SetStop(stop)
		foot.Face:Set(stop)
		foot.Count:SetText(s.done .. " / " .. s.total)
		local where = stop.room or not stop.here and DR:GetFloorName(stop.floor) or ""
		foot.Room:SetText(where)
		foot.Name:SetText(stop.name)
		foot.Name:ClearAllPoints()
		foot.Room:ClearAllPoints()
		foot.Name:SetPoint("LEFT", 38, where ~= "" and 7 or 0)
		foot.Room:SetPoint("LEFT", 38, -8)
		foot:Paint()
	end
	self:FitMini()
	if not self:HasMap() then self:LayoutMini(m:GetParent(), self.view.frame) end
end

-- The small display -----------------------------------------------------------------------------------------------------------------------------------

function look:BuildTracker(t)
	local m = CreateFrame("Frame", nil, t)
	m:SetAllPoints()
	m:SetFrameLevel(t:GetFrameLevel())
	kit:Shadow(m, 9, 0.5)
	m.Paper = m:CreateTexture(nil, "BACKGROUND", nil, 1)
	m.Paper:SetTexture(LOOK .. "paper", "CLAMP", "CLAMP", "TRILINEAR")
	m.Paper:SetAllPoints()
	m.Paper:SetTexCoord(0.1, 0.62, 0.2, 0.31)
	for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do kit:Line(m, side, { 0.25, 0.15, 0.08 }, "BORDER") end
	kit:Slices(m, "round-line", 4, "BORDER", 1, { 0.40, 0.28, 0.15, 0.35 }, -3)
	m.Face = kit:Portrait(m, 38)
	m.Face:SetPoint("LEFT", 9, 0)
	m.Face.Ring = kit:Image(m.Face, "ink-ring", "OVERLAY", 1, "ink")
	m.Face.Ring:SetPoint("TOPLEFT", -1, 1)
	m.Face.Ring:SetPoint("BOTTOMRIGHT", 1, -1)
	m.Name = kit:Text(m, "bold", 13, "ink")
	m.Name:SetWordWrap(false)
	m.Room = kit:Text(m, "italic", 11.5, "second")
	m.Room:SetWordWrap(false)
	m.Count = kit:Text(m, "title", 15, "red", "RIGHT")
	m.Count:SetPoint("TOPRIGHT", -12, -10)
	m.Time = kit:Text(m, "italic", 11.5, "second", "RIGHT")
	m.Time:SetPoint("BOTTOMRIGHT", -12, 10)
	return m
end

function look:RefreshTracker(s, m, room)
	local w, h = 250, 54
	m:GetParent():SetSize(w, h)
	local stop = s.nextStop
	m.Face:SetShown(stop ~= nil)
	if stop then m.Face:Set(stop) end
	m.Count:SetText(s.total > 0 and s.done .. " / " .. s.total or "")
	m.Name:SetText(stop and stop.name or s.finished and (s.done < s.total and L["Last boss down"] or L["All bosses down"]) or s.name)
	m.Room:SetText(stop and (stop.room or s.name) or room and L["Room: %s"]:format(room) or s.name)
	local x = stop and 56 or 14
	m.Name:ClearAllPoints()
	m.Name:SetPoint("TOPLEFT", x, -10)
	m.Name:SetWidth(w - x - 12 - 46)
	m.Room:ClearAllPoints()
	m.Room:SetPoint("BOTTOMLEFT", x, 11)
	m.Room:SetWidth(w - x - 12 - 52)
	self:TrackerTime(s, m)
end

function look:TrackerTime(s, m)
	m.Time:SetText(s.time or "")
end
