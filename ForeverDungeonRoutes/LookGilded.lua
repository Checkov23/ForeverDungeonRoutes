local _, DR = ...
local L = DR.L

-- Window style "Gilded" anew: the gold frame with its stones, and set into it the loading picture of the dungeon as a painting.
-- The gold bar below the painting holds a stone for every boss, lit when it is down. The faces in the list are set in gold
-- rings, the map has a gold rim, and its tools stand on a plate at its lower edge.

local floor, max, min = math.floor, math.max, math.min
local MEDIA = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\"
local LOOK = MEDIA .. "look\\"

local look = DR.NewLook("gildednew", {
	fonts = {}, -- the game's own letters
	textShadow = 1,
	c = {
		ground = { 0.075, 0.055, 0.035 }, dark = { 0.043, 0.031, 0.02 }, black = { 0, 0, 0 },
		gold = { 0.88, 0.72, 0.38 }, bright = { 1, 0.9, 0.62 }, trim = { 0.6, 0.46, 0.2 },
		title = { 0.99, 0.83, 0.41 }, accent = { 0.99, 0.83, 0.41 }, text = { 0.93, 0.89, 0.8 }, second = { 0.72, 0.65, 0.53 },
		soft = { 0.72, 0.65, 0.53 }, faint = { 0.5, 0.445, 0.36 }, onGold = { 0.13, 0.08, 0.025 }, link = { 0.5, 0.78, 1 },
		rare = { 0.89, 0.87, 0.82 }, optional = { 0.62, 0.78, 0.95 },
		line = { 0.6, 0.46, 0.2, 0.34 }, edge = { 0.6, 0.46, 0.2, 1 }, field = { 0, 0, 0, 0.3 }, over = { 1, 0.82, 0.4, 0.13 }, down = { 0, 0, 0, 0.4 },
		faceBack = { 0.05, 0.036, 0.022 }, track = { 0, 0, 0, 0.4 }, thumb = { 0.62, 0.48, 0.21, 1 },
		tool = { 0.70, 0.58, 0.34 }, toolOn = { 1, 0.87, 0.52 }, toolOver = { 1, 0.96, 0.8 }, toolGround = { 1, 0.82, 0.4, 0.16 },
		switchOn = { 0.99, 0.83, 0.41 }, switchGround = { 1, 0.82, 0.4, 0.17 },
	},
	without = { listScale = true },
})
local kit, c = look.kit, look.c
local function acts() return DR.Window.Actions end

local GOLD = { { 0.90, 0.73, 0.39 }, { 0.64, 0.49, 0.22 }, { 0.64, 0.49, 0.22 }, { 0.36, 0.265, 0.115 } } -- top, left, right, bottom

-- The gold edge of a box, lit from the top. rim:Set(k, alpha): k times as bright.
local function rimmed(parent, layer, sub)
	local rim = {}
	for i, side in ipairs({ "TOP", "LEFT", "RIGHT", "BOTTOM" }) do rim[i] = kit:Line(parent, side, GOLD[i], layer or "BORDER", 0, sub) end
	function rim:Set(k, alpha)
		for i = 1, 4 do
			local g = GOLD[i]
			self[i]:SetColorTexture(min(1, g[1] * k), min(1, g[2] * k), min(1, g[3] * k), alpha or 1)
		end
	end
	function rim:SetShown(on)
		for i = 1, 4 do self[i]:SetShown(on) end
	end
	return rim
end

local function filled(parent, color, layer, sub)
	local t = kit:Fill(parent, color, layer, sub)
	t:SetAllPoints()
	return t
end

-- A face in a gold ring; a rare one in silver, an optional one in steel.
local function ringed(parent, size)
	local p = kit:Portrait(parent, size)
	p.Ring = kit:Image(p, "gold-ring", "OVERLAY", 1)
	p.Ring:SetAllPoints()
	function p:SetKind(kind, k)
		k = k or 1
		self.Ring:SetDesaturated(kind ~= "boss")
		if kind == "optional" then
			self.Ring:SetVertexColor(0.66 * k, 0.84 * k, k, 1)
		else
			self.Ring:SetVertexColor(k, k, k, 1)
		end
	end
	return p
end

-- Buttons ----------------------------------------------------------------------------------------------------------------------

function look:BuildButton(b)
	local kind = b.opts.kind or "plain"
	b.Rim, b.Shine = false, false
	if kind == "text" then return end
	b.Ground = filled(b, "dark", "BACKGROUND", 1)
	if kind == "plain" or kind == "primary" then
		b.Shine = kit:Image(b, MEDIA .. "fade-top", "BACKGROUND", 2)
		b.Shine:SetAllPoints()
		b.Rim = rimmed(b)
		if kind == "primary" and b.Label then b.Label:SetShadowColor(0, 0, 0, 0) end
	elseif kind == "tab" then
		b.Rim = rimmed(b)
		b.Rim[4]:Hide()
	end
end

function look:PaintButton(b)
	local kind, on = b.opts.kind or "plain", b:IsEnabled()
	local over, down = b.over and on, b.down and on
	local ink
	if kind == "primary" then
		local k = not on and 0.42 or down and 0.82 or over and 1.13 or 1
		b.Ground:SetColorTexture(0.76 * k, 0.565 * k, 0.25 * k, 1)
		b.Shine:SetVertexColor(1, 0.95, 0.74, down and 0.1 or 0.42)
		b.Rim:Set(over and 1.3 or 1.12)
		ink = c.onGold
	elseif kind == "plain" then
		local chosen = on and b.on -- the tool in the hand
		b.Ground:SetColorTexture(unpack(down and { 0.03, 0.022, 0.014, 1 } or chosen and { 0.36, 0.26, 0.115, 1 } or on and { 0.1, 0.073, 0.045, 1 }
			or { 0.05, 0.04, 0.03, 0.7 }))
		b.Shine:SetVertexColor(1, 0.86, 0.52, down and 0.03 or (over or chosen) and 0.28 or 0.14)
		b.Rim:Set((over or chosen) and 1.15 or on and 0.92 or 0.5)
		ink = not on and c.faint or (over or chosen) and c.bright or b.ink and c[b.ink] or c.title
	elseif kind == "tab" then
		b.Ground:SetColorTexture(unpack(b.on and { 0.115, 0.084, 0.05, 1 } or over and { 0.09, 0.066, 0.04, 1 } or { 0.03, 0.022, 0.014, 0.75 }))
		b.Rim:Set(b.on and 1 or 0.62, b.on and 1 or over and 1 or 0.7)
		b.Rim[4]:Hide()
		ink = b.on and c.title or over and c.bright or c.second
	elseif kind == "bare" then
		kit:Recolor(b.Ground, down and "down" or "over", (over or down) and (down and 0.4 or 0.16) or 0)
		ink = not on and c.faint or over and c.bright or b.on and c.title or c.gold
	else -- text alone
		ink = over and c.bright or b.ink and c[b.ink] or c.text
	end
	if b.Label then kit:TextColor(b.Label, ink) end
	if b.Icon then kit:Tint(b.Icon, ink) end
	if b.Arrow then kit:Tint(b.Arrow, over and c.bright or c.gold) end
end

local function icon(parent, art, tip, onClick, size, box, kind)
	return kit:Button(parent, { icon = art, iconSize = size or 14, kind = kind or "bare", box = box or 24, tip = tip, onClick = onClick, anchor = "ANCHOR_BOTTOM" })
end

local function chevron(b, size)
	b.Arrow = kit:Image(b, MEDIA .. "chevron", "ARTWORK", 1, "gold")
	b.Arrow:SetSize(size, size)
	return b.Arrow
end

-- Frames ------------------------------------------------------------------------------------------------------------------------

local ground, edge, head, bar, side, rim, plate, below
local rows, tabs, stones = {}, {}, {}
local BAND = 5 -- the gold band of the window
local PAD = 13 -- from the window's edge to what stands in it
local HEAD = 50 -- where the map begins

local function buildGround(root)
	ground = CreateFrame("Frame", nil, root, "BackdropTemplate")
	ground:SetAllPoints()
	ground:SetFrameLevel(look.frame:GetFrameLevel())
	kit:Shadow(ground, 18, 0.62)
	ground:SetBackdrop({ bgFile = MEDIA .. "panel", tile = true, tileSize = 128, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	ground:SetBackdropColor(1, 1, 1, 1)
	-- darker towards the edges, a soft light from the top
	local dim = kit:Image(ground, MEDIA .. "vignette", "BACKGROUND", 1, { 0, 0, 0, 0.5 })
	dim:SetPoint("TOPLEFT", 4, -4)
	dim:SetPoint("BOTTOMRIGHT", -4, 4)
	local light = kit:Image(ground, MEDIA .. "fade-top", "BACKGROUND", 2, { 1, 0.78, 0.4, 0.08 })
	light:SetPoint("TOPLEFT", 4, -4)
	light:SetPoint("TOPRIGHT", -4, -4)
	light:SetHeight(110)
	-- the painting reaches under the gold band and its inner line
	ground.Side = kit:Fill(ground, { 0, 0, 0, 0.3 }, "BACKGROUND", 3)
	ground.Art = ground:CreateTexture(nil, "BACKGROUND", nil, 4)
	ground.Shade = kit:Image(ground, "scrim-bottom", "BACKGROUND", 5, { 0.035, 0.024, 0.013 })
	ground.Dusk = kit:Image(ground, MEDIA .. "fade-top", "BACKGROUND", 5, { 0.035, 0.024, 0.013, 0.7 })
	-- the gold frame itself lies over it
	edge = CreateFrame("Frame", nil, root, "BackdropTemplate")
	edge:SetAllPoints()
	edge:SetFrameLevel(look.frame:GetFrameLevel() + 1)
	edge:SetBackdrop({ edgeFile = MEDIA .. "frame", tileEdge = true, edgeSize = 16 })
	edge:SetBackdropBorderColor(1, 1, 1, 1)
	for i, point in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
		local gem = kit:Image(edge, MEDIA .. "gem", "OVERLAY", 1)
		gem:SetSize(20, 20)
		gem:SetPoint("CENTER", edge, point, i % 2 == 1 and 2 or -2, i <= 2 and -2 or 2)
	end
end

local function buildHead(root)
	head = CreateFrame("Frame", nil, root)
	head:SetHeight(HEAD - 8)
	acts().drag(head, function() return look.frame end, function() acts().saveWindow() end)
	head.Title = kit:Button(head, { text = "", role = "title", size = 22, kind = "text", pad = 0, height = 26, tip = L["Choose a dungeon"],
		onClick = function(b) acts().dungeons(b) end, anchor = "ANCHOR_BOTTOM" })
	head.Title.ink = "title"
	chevron(head.Title, 14):SetPoint("LEFT", head.Title.Label, "RIGHT", 6, -1)
	head.Title:Paint()
	head.Sub = kit:Button(head, { text = "", size = 11, kind = "text", pad = 0, height = 14, onClick = function() acts().waypoint() end,
		tip = function(b) if b.zone then return L["Click: set a waypoint to the entrance"] end end, anchor = "ANCHOR_BOTTOM" })
	-- on a page: back, and what the page shows
	head.Back = kit:Button(head, { icon = "i-left", iconSize = 12, text = L["Back to the map"], size = 11.5, kind = "plain", height = 25, pad = 10,
		onClick = function() acts().map() end })
	head.Name = kit:Text(head, "title", 20, "title")
	head.Name:SetText(L["Settings"])
	head.Lists = {}
	for i, raids in ipairs({ false, true }) do
		local b = kit:Button(head, { text = raids and L["Raids"] or L["Dungeons"], size = 14, kind = "tab", height = 28, pad = 18, onClick = function()
			look.Gallery:Show_(raids)
			look:PaintLists()
		end })
		b.raids = raids
		head.Lists[i] = b
	end
	-- the window's own buttons, over the painting
	bar = CreateFrame("Frame", nil, root)
	bar:SetHeight(26)
	bar:SetFrameLevel(look.frame:GetFrameLevel() + 60)
	bar.Ground = filled(bar, { 0.035, 0.025, 0.015, 0.78 }, "BACKGROUND", 0)
	bar.Rim = rimmed(bar)
	bar.Rim:Set(0.8)
	bar.Close = icon(bar, "i-close", CLOSE or L["Close"], function() acts().close() end, 12)
	bar.Smaller = icon(bar, "i-mini", L["Small map"], function() acts().smaller() end)
	bar.Options = icon(bar, "i-options", L["Settings"], function(b) acts().options(b) end)
	bar.Edit = icon(bar, "i-edit", L["Edit"], function() acts().edit() end, 13)
	bar.Route = icon(bar, "i-route", L["Choose, copy, share or import routes"], function(b) acts().routes(b) end)
end

-- the box to tick at a stop
local function tickBox(b, size)
	local t = b:Part(DR.KitTip, function(x) acts().tick(x.index) end)
	t:SetSize(size, size)
	t.Ground = filled(t, { 0, 0, 0, 0.42 }, "BACKGROUND", 1)
	t.Rim = rimmed(t)
	t.Icon = kit:Image(t, MEDIA .. "check", "ARTWORK", 1)
	t.Icon:SetSize(size + 3, size + 3)
	t.Icon:SetPoint("CENTER", 1, 1)
	function t:Paint(done, near)
		self.Rim:Set(self.over and 1.2 or near and 1 or done and 0.5 or 0.62)
		self.Icon:SetShown(done or self.over or false)
		self.Icon:SetAlpha(done and (near and 1 or 0.8) or 0.45)
	end
	return t
end

local function buildNext(list)
	local n = kit:StopButton(list.Child, "ANCHOR_RIGHT")
	n:SetPoint("TOPLEFT")
	filled(n, { 0.2, 0.15, 0.07, 0.85 }, "BACKGROUND", 0)
	n.Light = kit:Image(n, MEDIA .. "fade-left", "BACKGROUND", 1, { 1, 0.8, 0.36, 0.24 })
	n.Light:SetAllPoints()
	kit:Line(n, "TOP", { 0.88, 0.72, 0.38, 0.75 })
	kit:Line(n, "BOTTOM", { 0.6, 0.46, 0.2, 0.75 })
	n.Bar = kit:Fill(n, { 1, 0.84, 0.42 }, "ARTWORK", 1)
	n.Bar:SetPoint("TOPLEFT")
	n.Bar:SetPoint("BOTTOMLEFT")
	n.Bar:SetWidth(3)
	n.Halo = kit:Image(n, "halo", "BACKGROUND", 2, { 1, 0.78, 0.34, 0.5 })
	n.Face = ringed(n, 48)
	n.Face:SetPoint("TOPLEFT", 11, -10)
	n.Halo:SetPoint("CENTER", n.Face)
	n.Halo:SetSize(76, 76)
	n.Caption = kit:Text(n, "text", 10, "gold")
	n.Name = kit:Text(n, "bold", 14.5, "title")
	n.Name:SetPoint("TOPLEFT") -- a text is measured only once it has a place
	n.Name:SetMaxLines(2)
	n.Room = kit:Text(n, "text", 11, "second")
	n.Room:SetWordWrap(false)
	n.Quest = kit:Text(n, "text", 11, "text")
	n.Quest:SetMaxLines(2)
	n.Text = kit:Text(n, "text", 11.5, "text")
	n.Text:SetSpacing(2.5)
	n.Dot = kit:QuestDot(n.Face, 8)
	n.Dot.Edge:SetPoint("CENTER", n.Face, "TOPRIGHT", -6, -6)
	n.Tick = kit:Button(n, { icon = "i-check", iconSize = 12, text = L["Done"], size = 11.5, kind = "primary", height = 24, pad = 11, tip = L["Mark as done"],
		onClick = function(b) acts().tick(b.index) end })
	n.Guide = kit:Button(n, { icon = "i-guide", iconSize = 14, text = L["Boss guide"], size = 11.5, kind = "plain", height = 24, pad = 11,
		onClick = function(b) acts().guide(b.index) end })
	n.Find = kit:Button(n, { icon = "i-pin", iconSize = 13, kind = "plain", box = 24, tip = L["Show on the map"], onClick = function(b) acts().focus(b.index) end })
	function n:Paint() kit:TextColor(self.Name, self.over and "bright" or "title") end
	return n
end

local function buildSide(root)
	side = CreateFrame("Frame", nil, root)
	side:SetPoint("TOPRIGHT", -BAND, -BAND)
	side:SetPoint("BOTTOMRIGHT", -BAND, BAND)
	look.Side = side
	acts().drag(side, function() return look.frame end, function() acts().saveWindow() end)
	ground.Side:SetAllPoints(side)
	local line = kit:Fill(side, "trim", "BORDER", 1)
	line:SetPoint("TOPLEFT")
	line:SetPoint("BOTTOMLEFT")
	line:SetWidth(1)
	local dark = kit:Fill(side, { 0, 0, 0, 0.8 }, "BORDER", 1)
	dark:SetPoint("TOPRIGHT", side, "TOPLEFT")
	dark:SetPoint("BOTTOMRIGHT", side, "BOTTOMLEFT")
	dark:SetWidth(1)
	-- the gold bar below the painting, on it the stones
	side.Bar = CreateFrame("Frame", nil, side)
	side.Bar:SetHeight(5)
	for i, x in ipairs({ { 0, 0, 0, 0.85 }, { 0.97, 0.81, 0.46, 1 }, { 0.75, 0.57, 0.27, 1 }, { 0.42, 0.31, 0.13, 1 }, { 0, 0, 0, 0.7 } }) do
		local t = kit:Fill(side.Bar, x, "ARTWORK", 0)
		t:SetPoint("TOPLEFT", 0, 1 - i)
		t:SetPoint("TOPRIGHT", 0, 1 - i)
		t:SetHeight(1)
	end
	side.Count = kit:Text(side, "title", 22, "title")
	side.All = kit:Text(side, "text", 13, "text")
	side.CountHover = CreateFrame("Frame", nil, side)
	side.CountHover:SetPoint("TOPLEFT", side.Count, "TOPLEFT", -4, 4)
	side.CountHover:SetPoint("BOTTOMRIGHT", side.All, "BOTTOMRIGHT", 6, -6)
	side.CountHover:SetMouseMotionEnabled(true)
	side.CountHover:SetScript("OnEnter", function(x) acts().count(x) end)
	side.CountHover:SetScript("OnLeave", GameTooltip_Hide)
	side.Time = kit:Text(side, "text", 15, "text", "RIGHT")
	side.TimeHover = CreateFrame("Frame", nil, side)
	side.TimeHover:SetPoint("TOPLEFT", side.Time, "TOPLEFT", -6, 6)
	side.TimeHover:SetPoint("BOTTOMRIGHT", side.Time, "BOTTOMRIGHT", 6, -6)
	side.TimeHover:SetMouseMotionEnabled(true)
	side.TimeHover:SetScript("OnEnter", function(x) acts().lastRuns(x) end)
	side.TimeHover:SetScript("OnLeave", GameTooltip_Hide)

	side.Route = kit:Button(side, { text = "", size = 11.5, kind = "plain", height = 25, tip = L["Choose, copy, share or import routes"],
		onClick = function(b) acts().routes(b) end, anchor = "ANCHOR_BOTTOM" })
	side.Route.ink = "text"
	chevron(side.Route, 12):SetPoint("RIGHT", -8, 0)
	side.Route:Paint()
	side.Edit = icon(side, "i-edit", L["Edit"], function() acts().edit() end, 13, 25, "plain")

	side.List = kit:Scroll(side)
	side.List.step = 60
	side.Next = buildNext(side.List)
	-- all is done: what it took
	local e = CreateFrame("Frame", nil, side.List.Child)
	e:SetPoint("TOPLEFT")
	side.End = e
	filled(e, { 0.2, 0.15, 0.07, 0.85 }, "BACKGROUND", 0)
	local light = kit:Image(e, MEDIA .. "fade-left", "BACKGROUND", 1, { 1, 0.8, 0.36, 0.24 })
	light:SetAllPoints()
	kit:Line(e, "TOP", { 0.88, 0.72, 0.38, 0.75 })
	kit:Line(e, "BOTTOM", { 0.6, 0.46, 0.2, 0.75 })
	e.Halo = kit:Image(e, "halo", "BACKGROUND", 2, { 1, 0.78, 0.34, 0.6 })
	e.Halo:SetSize(84, 84)
	e.Ring = kit:Image(e, "gold-ring", "ARTWORK", 2)
	e.Ring:SetSize(48, 48)
	e.Ring:SetPoint("TOPLEFT", 11, -11)
	e.Halo:SetPoint("CENTER", e.Ring)
	e.Cup = kit:Image(e, "i-cup", "ARTWORK", 1, "title")
	e.Cup:SetSize(24, 24)
	e.Cup:SetPoint("CENTER", e.Ring)
	e.Title = kit:Text(e, "bold", 14.5, "title")
	e.Title:SetPoint("TOPLEFT")
	e.Time = kit:Text(e, "text", 11.5, "text")
	e.Again = kit:Button(e, { icon = "i-again", iconSize = 12, text = L["New run"], size = 11.5, kind = "primary", height = 24, pad = 12, onClick = function() acts().restart() end })

	side.Say = kit:Text(side, "text", 12, "second")
	side.Say:SetSpacing(3)
	side.New = kit:Button(side, { icon = "i-plus", iconSize = 12, text = L["New route"], size = 12, kind = "primary", height = 26, onClick = function() acts().newRoute() end })
	side.Import = kit:Button(side, { text = L["Import"], size = 12, kind = "plain", height = 26, onClick = function() acts().import() end })
	side.Tools = kit:EditBar(side, { size = 11.5, hintSize = 11.5, tool = "plain", height = 26 })

	-- the foot: the best time and a new run
	local f = CreateFrame("Frame", nil, side)
	side.Foot = f
	f:SetPoint("BOTTOMLEFT", 12, 9)
	f:SetPoint("BOTTOMRIGHT", -11, 9)
	f:SetHeight(26)
	local rule = kit:Image(f, MEDIA .. "rule", "ARTWORK", 1, "trim")
	rule:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 6)
	rule:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, 6)
	rule:SetHeight(2)
	f.Best = kit:Text(f, "text", 11, "second")
	f.Best:SetWordWrap(false)
	f.Hover = CreateFrame("Frame", nil, f)
	f.Hover:SetPoint("TOPLEFT", f.Best, "TOPLEFT", -4, 6)
	f.Hover:SetPoint("BOTTOMRIGHT", f.Best, "BOTTOMRIGHT", 4, -6)
	f.Hover:SetMouseMotionEnabled(true)
	f.Hover:SetScript("OnEnter", function(x) acts().lastRuns(x) end)
	f.Hover:SetScript("OnLeave", GameTooltip_Hide)
	f.Again = kit:Button(f, { icon = "i-again", iconSize = 12, text = L["New run"], size = 11.5, kind = "plain", height = 25, pad = 13,
		tip = L["New run"], tipText = L["Clears all checkmarks of this dungeon."], onClick = function() acts().restart() end })
	f.Again:SetPoint("LEFT")
end

-- One line of the list: number, face, name and the tip, the box to tick.
local function makeRow(i)
	local b = kit:StopButton(side.List.Child, "ANCHOR_RIGHT")
	b.Over = kit:Image(b, MEDIA .. "fade-left", "BACKGROUND", 1, { 1, 0.82, 0.4, 0.2 })
	b.Over:SetAllPoints()
	b.Line = kit:Line(b, "BOTTOM", { 0.6, 0.46, 0.2, 0.2 }, "BACKGROUND", 0, 2)
	b.Number = kit:Text(b, "bold", 12, "gold", "CENTER")
	b.Number:SetPoint("CENTER", b, "LEFT", 11, 0)
	b.Sign = kit:Image(b, "i-star", "ARTWORK", 1, "rare")
	b.Sign:SetSize(10, 10)
	b.Sign:SetPoint("CENTER", b, "LEFT", 11, 0)
	b.Face = ringed(b, 28)
	b.Face:SetPoint("CENTER", b, "LEFT", 37, 0)
	b.Name = kit:Text(b, "text", 12, "text")
	b.Name:SetWordWrap(false)
	b.Tip = kit:Text(b, "text", 10, "faint")
	b.Tip:SetWordWrap(false)
	b.Tick = tickBox(b, 15)
	b.Tick:SetPoint("RIGHT", -4, 0)
	b.Quest = kit:QuestDot(b.Face, 6)
	b.Quest.Edge:SetPoint("CENTER", b.Face, "TOPRIGHT", -3, -3)
	function b:Paint()
		local s = self.stop
		local over = self.over or self.marked or false
		self.Over:SetShown(over)
		self.Face.Face:SetDesaturated(s.done and not over)
		self.Face:SetAlpha(s.done and not over and 0.5 or 1)
		self.Face:SetKind(s.kind, over and 1.12 or 1)
		kit:TextColor(self.Name, over and "bright" or s.done and "faint" or s.here and "text" or "second")
		kit:TextColor(self.Number, s.done and not over and "faint" or "gold")
		kit:Tint(self.Sign, s.kind == "optional" and "optional" or "rare", s.done and 0.5 or 1)
		self.Tick:Paint(s.done, over)
	end
	rows[i] = b
	return b
end

local function buildMap(root)
	-- the gold rim of the map, over it, with a soft shadow inwards
	rim = CreateFrame("Frame", nil, root)
	rim.Gold = rimmed(rim)
	rim.Gold:Set(1)
	rim.Out = {}
	for i, at in ipairs({ "TOP", "LEFT", "RIGHT", "BOTTOM" }) do
		local t = kit:Fill(rim, { 0, 0, 0, 0.85 }, "BORDER")
		if at == "TOP" or at == "BOTTOM" then
			t:SetPoint(at == "TOP" and "BOTTOMLEFT" or "TOPLEFT", rim, at .. "LEFT", -1, 0)
			t:SetPoint(at == "TOP" and "BOTTOMRIGHT" or "TOPRIGHT", rim, at .. "RIGHT", 1, 0)
			t:SetHeight(1)
		else
			t:SetPoint(at == "LEFT" and "TOPRIGHT" or "TOPLEFT", rim, "TOP" .. at)
			t:SetPoint(at == "LEFT" and "BOTTOMRIGHT" or "BOTTOMLEFT", rim, "BOTTOM" .. at)
			t:SetWidth(1)
		end
		rim.Out[i] = t
	end
	rim.Shade = {}
	for i, at in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		local t = kit:Image(rim, MEDIA .. "fade-" .. at:lower(), "ARTWORK", 0, { 0, 0, 0, 0.5 })
		if i <= 2 then
			t:SetPoint(at .. "LEFT", 1, i == 1 and -1 or 1)
			t:SetPoint(at .. "RIGHT", -1, i == 1 and -1 or 1)
			t:SetHeight(12)
		else
			t:SetPoint("TOP" .. at, i == 3 and 1 or -1, -1)
			t:SetPoint("BOTTOM" .. at, i == 3 and 1 or -1, 1)
			t:SetWidth(12)
		end
		rim.Shade[i] = t
	end
	-- behind the map
	ground.Map = kit:Fill(ground, { 0.028, 0.02, 0.012, 0.82 }, "BACKGROUND", 6)
	-- the plate on its lower edge
	plate = CreateFrame("Frame", nil, root)
	plate:SetHeight(28)
	plate:EnableMouse(true)
	for name, part in pairs({ Left = { 0, 0.25 }, Middle = { 0.25, 0.75 }, Right = { 0.75, 1 } }) do
		local t = kit:Image(plate, MEDIA .. "plate", "BACKGROUND", 1)
		t:SetTexCoord(part[1], part[2], 0, 1)
		plate[name] = t
	end
	plate.Left:SetPoint("TOPLEFT")
	plate.Left:SetPoint("BOTTOMLEFT")
	plate.Left:SetWidth(28)
	plate.Right:SetPoint("TOPRIGHT")
	plate.Right:SetPoint("BOTTOMRIGHT")
	plate.Right:SetWidth(28)
	plate.Middle:SetPoint("TOPLEFT", plate.Left, "TOPRIGHT")
	plate.Middle:SetPoint("BOTTOMRIGHT", plate.Right, "BOTTOMLEFT")
	plate.Gem = kit:Image(plate, MEDIA .. "gem", "ARTWORK", 1)
	plate.Gem:SetSize(10, 10)
	-- without the side: the next boss below the map
	below = CreateFrame("Frame", nil, root)
	below:SetHeight(32)
	local n = kit:StopButton(below, "ANCHOR_TOP")
	below.Next = n
	n:SetHeight(32)
	n:SetPoint("LEFT")
	n.Face = ringed(n, 30)
	n.Face:SetPoint("LEFT", 1, 0)
	n.Name = kit:Text(n, "bold", 12.5, "title")
	n.Name:SetWordWrap(false)
	n.Room = kit:Text(n, "text", 10, "second")
	n.Room:SetWordWrap(false)
	n.Tick = tickBox(n, 15)
	function n:Paint()
		kit:TextColor(self.Name, self.over and "bright" or "title")
		self.Tick:Paint(false, self.over)
	end
	below.Count = kit:Text(below, "bold", 13, "title", "RIGHT")
	below.Hover = CreateFrame("Frame", nil, below)
	below.Hover:SetPoint("TOPLEFT", below.Count, "TOPLEFT", -6, 6)
	below.Hover:SetPoint("BOTTOMRIGHT", below.Count, "BOTTOMRIGHT", 6, -6)
	below.Hover:SetMouseMotionEnabled(true)
	below.Hover:SetScript("OnEnter", function(x) acts().count(x) end)
	below.Hover:SetScript("OnLeave", GameTooltip_Hide)
	look.Signs = {}
	for _, name in ipairs({ "status", "legend", "credit", "newMap", "switch" }) do
		local s = CreateFrame("Frame", nil, root)
		filled(s, { 0.035, 0.025, 0.015, 0.88 }, "BACKGROUND", 0)
		s.Rim = rimmed(s)
		s.Rim:Set(0.75)
		look.Signs[name] = s
	end
end

function look:Build(root)
	buildGround(root)
	buildHead(root)
	buildSide(root)
	buildMap(root)
	self.Page = CreateFrame("Frame", nil, root)
	self.Page:SetPoint("TOPLEFT", PAD, -HEAD)
	self.Page:SetPoint("BOTTOMRIGHT", -PAD, PAD)
	self.Page:SetFrameLevel(self.frame:GetFrameLevel() + 4)
	self.Gallery = DR.LookPages.Gallery(self, self.Page)
	self.Gallery:SetPoint("TOPLEFT", 4, -14)
	self.Gallery:SetPoint("BOTTOMRIGHT", -2, 2)
	self.Options = DR.LookPages.Options(self, self.Page)
	self.Options:SetPoint("TOPLEFT", 6, -10)
	self.Options:SetPoint("BOTTOMRIGHT", -4, 42)
	local over = kit:Image(self.Page, MEDIA .. "rule", "ARTWORK", 1, "trim")
	over:SetPoint("TOPLEFT", 0, 3)
	over:SetPoint("TOPRIGHT", 0, 3)
	over:SetHeight(2)
	local foot = CreateFrame("Frame", nil, self.Page)
	foot:SetPoint("BOTTOMLEFT", 4, 2)
	foot:SetPoint("BOTTOMRIGHT", -14, 2)
	foot:SetHeight(28)
	foot.Report = kit:Button(foot, { text = L["Report a problem or idea"], size = 11, kind = "plain", height = 24, onClick = function() DR:ShowReport() end })
	foot.Report:SetPoint("LEFT")
	foot.Reset = kit:Button(foot, { text = L["Reset window size and position"], size = 11, kind = "plain", height = 24, onClick = function() acts().resetWindow() end })
	foot.Reset:SetPoint("LEFT", foot.Report, "RIGHT", 8, 0)
	local one, two = DR.LookPages.About()
	foot.One = kit:Text(foot, "text", 10, "second", "RIGHT")
	foot.One:SetPoint("BOTTOMRIGHT", foot, "RIGHT", 0, 1)
	foot.One:SetText(one)
	foot.Two = kit:Text(foot, "text", 9.5, "faint", "RIGHT")
	foot.Two:SetPoint("TOPRIGHT", foot, "RIGHT", 0, -2)
	foot.Two:SetText(two)
	self.Foot = foot
end

-- Placing -------------------------------------------------------------------------------------------------------------------------

function look:Sizes(w, h, place, state)
	if place ~= nil then return 0 end
	local needs = state ~= nil and (state.editing or not state.route)
	if not needs and (DR.db.showStops == false or w < 700 or h < 340) then return 0 end
	return floor(DR.Clamp(w * 0.3, 270, 322))
end

function look:Layout(w, h, place)
	self.w, self.h, self.place = w, h, place
	local s = self.state
	local wide = self:Sizes(w, h, place, s)
	self.wide = wide
	local page = place == "dungeons" or place == "options"
	side:SetShown(wide > 0)
	side:SetWidth(max(1, wide))
	for _, t in ipairs({ ground.Side, ground.Art, ground.Shade, ground.Dusk }) do t:SetShown(wide > 0) end
	local painting = floor(DR.Clamp(h * 0.205, 78, 132))
	self.painting = painting
	ground.Art:ClearAllPoints()
	ground.Art:SetPoint("TOPRIGHT", -4, -4)
	ground.Art:SetSize(max(1, wide), painting)
	ground.Shade:ClearAllPoints()
	ground.Shade:SetPoint("BOTTOMLEFT", ground.Art)
	ground.Shade:SetPoint("BOTTOMRIGHT", ground.Art)
	ground.Shade:SetHeight(floor(painting * 0.72))
	ground.Dusk:ClearAllPoints()
	ground.Dusk:SetPoint("TOPLEFT", ground.Art)
	ground.Dusk:SetPoint("TOPRIGHT", ground.Art)
	ground.Dusk:SetHeight(30)
	side.Bar:ClearAllPoints()
	side.Bar:SetPoint("TOPLEFT", 1, 1 - painting)
	side.Bar:SetPoint("TOPRIGHT", 0, 1 - painting)

	local bare = place == nil and wide == 0
	local map = self.view.frame
	map:SetShown(place == nil)
	map:ClearAllPoints()
	map:SetPoint("TOPLEFT", self.frame, "TOPLEFT", PAD, -HEAD)
	map:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", wide > 0 and -(BAND + wide + 10) or -PAD, bare and 48 or 26)
	self.view:SetInsets(0, 0, 0, bare and 0 or 8)
	ground.Map:SetAllPoints(map)
	ground.Map:SetShown(place == nil)
	rim:ClearAllPoints()
	rim:SetPoint("TOPLEFT", map, "TOPLEFT", -1, 1)
	rim:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", 1, -1)
	rim:SetFrameLevel(map:GetFrameLevel() + 38)
	rim:SetShown(place == nil)
	plate:SetFrameLevel(map:GetFrameLevel() + 40)
	below:ClearAllPoints()
	below:SetPoint("BOTTOMLEFT", self.Root, "BOTTOMLEFT", PAD, 11)
	below:SetPoint("BOTTOMRIGHT", self.Root, "BOTTOMRIGHT", -PAD - 8, 11)
	below:SetShown(bare)

	head:ClearAllPoints()
	head:SetPoint("TOPLEFT", PAD, -8)
	head:SetPoint("TOPRIGHT", wide > 0 and -(BAND + wide + 10) or -PAD, -8)
	head.Title:SetShown(place == nil)
	head.Sub:SetShown(place == nil)
	head.Back:SetShown(page)
	head.Back:SetPoint("LEFT", 2, 0)
	head.Name:SetShown(place == "options")
	head.Name:SetPoint("LEFT", head.Back, "RIGHT", 18, 0)
	for i, b in ipairs(head.Lists) do
		b:SetShown(place == "dungeons")
		b:ClearAllPoints()
		if i == 1 then b:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", head.Back.need + 22, -1) else b:SetPoint("BOTTOMLEFT", head.Lists[1], "BOTTOMRIGHT", 4, 0) end
	end
	local grip = self.frame.Grip
	grip:SetFrameLevel(self.frame:GetFrameLevel() + 70)
	grip:SetSize(14, 14)
	grip:ClearAllPoints()
	grip:SetPoint("BOTTOMRIGHT", -9, 9)
	self.Page:SetShown(page)
	self.Gallery:SetShown(place == "dungeons")
	self.Options:SetShown(place == "options")
	self.Foot:SetShown(place == "options")
	if place == "guide" and DR.GuidePage then DR.GuidePage:Place(PAD + 3, HEAD, PAD + 2, 96, 13) end
	if place == "dungeons" and self.opened ~= "dungeons" then
		self.Gallery:Open()
		self:PaintLists()
	elseif place == "dungeons" then
		self.Gallery:Fill()
	elseif place == "options" then
		self.Options:Fill()
	end
	self.opened = place
	self:LayoutBar(bare)
	if s then self:Arrange(s) end
	self:PlaceTools(self.view)
end

function look:PaintLists()
	for _, b in ipairs(head.Lists) do
		b.on = b.raids == self.Gallery.raids
		b:Paint()
	end
end

function look:LayoutBar(bare)
	local list = { bar.Close, bar.Smaller, bar.Options }
	bar.Edit:SetShown(bare)
	bar.Route:SetShown(bare)
	if bare then
		list[#list + 1] = bar.Edit
		list[#list + 1] = bar.Route
	end
	local x = -1
	for _, b in ipairs(list) do
		b:ClearAllPoints()
		b:SetPoint("RIGHT", x, 0)
		x = x - 25
	end
	bar:SetWidth(-x)
	bar:ClearAllPoints()
	bar:SetPoint("TOPRIGHT", -PAD, -12)
	bar.Options.on = self.place == "options"
	bar.Options:Paint()
end

function look:Arrange(s)
	if self.place ~= nil then
		for _, b in ipairs(tabs) do b:Hide() end
		return
	end
	self:ArrangeHead(s)
	if self.wide > 0 then self:ArrangeSide(s) else self:ArrangeBelow(s) end
end

-- Over the map: the dungeon and its levels as tabs that stand on the map's rim.
function look:ArrangeHead(s)
	local bare = self.wide == 0
	local room = self.w - PAD - (bare and PAD + bar:GetWidth() + 10 or BAND + self.wide + 10)
	-- the tabs: the shown level with its name, where that is too long the numbers alone
	local several = #s.floors > 1
	local least = bare and 150 or 210
	local at = 0
	for try = 1, 3 do
		at = 0
		for i = 1, max(#s.floors, #tabs) do
			local b, f = tabs[i], s.floors[i]
			if several and f then
				if not b then
					b = kit:Button(head, { text = "", size = 11.5, kind = "tab", height = 24, pad = 10, anchor = "ANCHOR_TOP",
						tip = function(y) return y.name end, onClick = function(y) acts().floor(y.floor) end })
					tabs[i] = b
				end
				b.on, b.floor, b.name = f.id == s.floor, f.id, i .. ". " .. f.name
				b:SetLabel((try == 1 or try == 2 and b.on) and b.name or tostring(i))
				b.wide = max(26, b.need)
				b:SetWidth(b.wide)
				at = at + b.wide + 3
			end
		end
		if not several or at <= room - least then break end
	end
	local x = 0
	for i, b in ipairs(tabs) do
		local shown = several and s.floors[i] ~= nil
		b:SetShown(shown)
		if shown then
			b:ClearAllPoints()
			b:SetPoint("BOTTOMLEFT", head, "BOTTOMRIGHT", x - at - (bare and bar:GetWidth() + 8 or 0), 0)
			b:SetFrameLevel(self.view.frame:GetFrameLevel() + 39)
			b:SetHeight(b.on and 25 or 23)
			b:Paint()
			x = x + b.wide + 3
		end
	end
	self.free = room - (several and at + 14 or 0)
	local t = head.Title
	kit:FitText(t.Label, "title", s.name, self.free - 22, 22, 20, 18, 16, 14)
	t.Label:SetWidth(0)
	if t.Label:GetStringWidth() > self.free - 22 then t.Label:SetWidth(max(40, self.free - 22)) end
	t.Label:SetJustifyH("LEFT")
	t:Fit()
	t.Label:ClearAllPoints()
	t.Label:SetPoint("LEFT")
	t:SetWidth(t.need + 22)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", 2, 0)
	self:Tell()
end

-- The line below the dungeon's name: its levels, the way there or the room you are in, whose map it is. Returns whether the last
-- has room there.
function look:Tell()
	local s, sub = self.state, head.Sub
	if not s or self.place ~= nil then return false end
	local status = self.view.status:IsShown() and self.view.status:GetText() or ""
	local line = s.level and DR.LevelTinted(s, s.level) or ""
	sub.zone = status == "" and not s.inside and s.zone or nil
	local more = status ~= "" and status or sub.zone and "|cff80c7ff" .. s.zone .. "|r" or ""
	if more ~= "" then line = line .. (line ~= "" and "   \194\183   " or "") .. more end
	sub:SetEnabled(sub.zone ~= nil)
	sub.Label:SetWidth(0)
	local credit = self.view.credit:IsShown() and self.view.credit:GetText() or nil
	if credit then sub.Label:SetText(line .. "   \194\183   " .. credit) end
	local fits = credit ~= nil and sub.Label:GetStringWidth() <= (self.free or 100)
	if not fits then sub.Label:SetText(line) end
	if sub.Label:GetStringWidth() > (self.free or 100) then sub.Label:SetWidth(max(40, self.free or 100)) end
	sub:Fit()
	sub.Label:ClearAllPoints()
	sub.Label:SetPoint("LEFT")
	sub:ClearAllPoints()
	sub:SetPoint("TOPLEFT", 2, -25)
	return fits
end

function look:ArrangeSide(s)
	local w, h = self.wide, self.h - 2 * BAND
	local pad, inner = 12, self.wide - 23
	local got = DR.DungeonArt(ground.Art, s.key, w, self.painting, 1, 0.36)
	for _, t in ipairs({ ground.Art, ground.Shade, ground.Dusk }) do t:SetShown(got) end
	-- the count and the time stand on the painting, the stones on the bar below it
	local counted = s.total > 0 and not s.editing
	side.Count:SetText(counted and tostring(s.done) or "")
	side.All:SetText(counted and "/ " .. s.total or "")
	side.CountHover:SetShown(counted)
	side.Count:ClearAllPoints()
	side.Count:SetPoint("BOTTOMLEFT", side, "TOPLEFT", pad + 1, -self.painting + 12)
	side.All:ClearAllPoints()
	side.All:SetPoint("BOTTOMLEFT", side.Count, "BOTTOMRIGHT", 5, 2)
	side.Time:ClearAllPoints()
	side.Time:SetPoint("BOTTOMRIGHT", side, "TOPRIGHT", -pad, -self.painting + 13)
	self:SetStones(s, inner)

	local y = -self.painting - 14
	side.Edit:SetShown(s.route ~= nil and not s.editing)
	side.Edit:ClearAllPoints()
	side.Edit:SetPoint("TOPRIGHT", -11, y)
	side.Route:ClearAllPoints()
	side.Route:SetPoint("TOPLEFT", pad, y)
	side.Route:SetWidth(inner - (side.Edit:IsShown() and 30 or 0))
	side.Route.Label:SetText(s.routeName)
	side.Route.Label:ClearAllPoints()
	side.Route.Label:SetPoint("LEFT", 9, 0)
	side.Route.Label:SetPoint("RIGHT", -24, 0)
	side.Route.Label:SetJustifyH("LEFT")
	y = y - 25 - 8

	local say = not s.route and L["No route for this dungeon yet. Create one or import a route text."] or #s.stops == 0 and not s.editing and L["This route has no stops yet."] or nil
	local listed = say == nil and not s.editing
	local foot = listed and not s.finished and (s.done > 0 or s.time ~= nil or s.best ~= nil)
	side.Foot:SetShown(foot)
	local again = side.Foot.Again
	again:SetShown(s.done > 0 or s.time ~= nil)
	side.Foot.Best:ClearAllPoints()
	side.Foot.Best:SetPoint("LEFT", again:IsShown() and again.need + 12 or 1, 0)
	local list = side.List
	list:ClearAllPoints()
	list:SetPoint("TOPLEFT", pad - 4, y)
	list:SetPoint("BOTTOMRIGHT", -13, foot and 46 or 8)
	list:Display(listed)
	if listed then
		local high, at = self:FillList(s, w - pad + 4 - 13, h + y - (foot and 46 or 8))
		list:Content(w - pad + 4 - 13, high)
		-- the next boss in view, with the one before it
		local shown = (s.nextIndex or 0) .. ":" .. s.done .. ":" .. s.key .. ":" .. self.h
		if shown ~= self.shownAt then
			self.shownAt = shown
			list:To(at)
		end
	end
	side.Say:SetShown(say ~= nil)
	side.New:SetShown(not s.route)
	side.Import:SetShown(not s.route)
	if say then
		side.Say:SetText(say)
		side.Say:SetWidth(inner)
		side.Say:ClearAllPoints()
		side.Say:SetPoint("TOPLEFT", pad, y - 6)
		side.New:ClearAllPoints()
		side.New:SetPoint("TOPLEFT", pad, y - 6 - side.Say:GetStringHeight() - 12)
		side.Import:ClearAllPoints()
		side.Import:SetPoint("LEFT", side.New, "RIGHT", 6, 0)
	end
	side.Tools:SetShown(s.editing)
	if s.editing then
		side.Tools:ClearAllPoints()
		side.Tools:SetPoint("TOPLEFT", pad, y - 4)
		side.Tools:Place(inner, h + y - 4 - 8)
	end
end

-- A stone for every boss of the route, lit when it is down, the next one with a glow.
function look:SetStones(s, wide)
	local n = 0
	for _, stop in ipairs(s.stops) do
		if stop.kind == "boss" then n = n + 1 end
	end
	if s.editing then n = 0 end
	local slot = min(42, wide / max(1, n))
	local size = DR.Clamp(floor(slot * 0.95), 8, 19)
	local x = 12 + (wide - slot * n) / 2
	local i = 0
	for _, stop in ipairs(n > 0 and s.stops or {}) do
		if stop.kind == "boss" then
			i = i + 1
			local t = stones[i]
			if not t then
				t = kit:Image(side.Bar, "stone-off", "OVERLAY", 2)
				t.halo = kit:Image(side.Bar, MEDIA .. "glow", "OVERLAY", 1, { 1, 0.66, 0.22, 1 })
				t.halo:SetPoint("CENTER", t)
				stones[i] = t
			end
			t:SetTexture(LOOK .. (stop.done and "stone-on" or "stone-off"), "CLAMP", "CLAMP", "TRILINEAR")
			t:SetSize(size, size)
			t:ClearAllPoints()
			t:SetPoint("CENTER", side.Bar, "LEFT", x + (i - 0.5) * slot - 1, 0)
			t:Show()
			t.halo:SetSize(size * 2.6, size * 2.6)
			t.halo:SetShown(stop.next and not stop.done)
		end
	end
	for k = i + 1, #stones do
		stones[k]:Hide()
		stones[k].halo:Hide()
	end
end

-- Fills the list; returns its height and where the stop before the next boss begins. room: how much of it can be seen.
function look:FillList(s, w, room)
	local n, e = side.Next, side.End
	n:SetShown(s.nextStop ~= nil)
	local block = s.nextStop and self:FillNext(s.nextStop, w, room) or 0
	-- a line of the tip in every row, where the list does not get much longer than the window
	local open = 0
	for _, stop in ipairs(s.stops) do
		if not stop.done and not stop.next then open = open + 1 end
	end
	local ended = 0
	for _, stop in ipairs(s.stops) do
		if stop.done then ended = ended + 1 end
	end
	local tall = block + open * 33 + ended * 25 <= room * 1.5
	local each = tall and DR.Clamp(floor((room - block - 3 - ended * 25) / max(1, open)), 31, 37) or 28
	local y, at, before = 0, 0, 0
	if s.finished then
		e:ClearAllPoints()
		e:SetPoint("TOPLEFT", 0, 0)
		y = self:FillEnd(s, w) + 4
	end
	e:SetShown(s.finished)
	for i, stop in ipairs(s.stops) do
		local b = rows[i] or makeRow(i) -- also where the next boss stands in its place: the list must have no holes
		if stop.next and not stop.done then
			b:Hide()
			at = before
			n:ClearAllPoints()
			n:SetPoint("TOPLEFT", 0, -y - 1)
			y = y + block + 3
		else
			b:SetStop(stop)
			local tip = tall and not stop.done and (stop.note ~= "" and stop.note:gsub("%s*\n%s*", " ") or stop.room) or ""
			local high = stop.done and 25 or each
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", 0, -y)
			b:SetSize(w, high)
			b.Face:Resize(stop.done and 21 or min(30, high - 4))
			local pictured = b.Face:Set(stop) -- without a picture the number stands in its circle
			b.Number:SetText(pictured and stop.kind == "boss" and stop.label or "")
			b.Sign:SetShown(pictured and stop.kind ~= "boss")
			if stop.kind ~= "boss" then
				b.Sign:SetTexture(LOOK .. (stop.kind == "rare" and "i-star" or "i-plus"), "CLAMP", "CLAMP", "TRILINEAR")
			end
			b.Quest:Set(stop.goals)
			b.Name:SetText(stop.name)
			b.Name:SetWidth(w - 58 - 25)
			b.Name:ClearAllPoints()
			b.Name:SetPoint("LEFT", 58, tip ~= "" and 7 or 0)
			b.Tip:SetText(tip)
			b.Tip:SetWidth(w - 58 - 25)
			b.Tip:ClearAllPoints()
			b.Tip:SetPoint("LEFT", 58, -8)
			b.Tip:SetShown(tip ~= "")
			local after = s.stops[i + 1]
			b.Line:SetShown(after ~= nil and not (after.next and not after.done))
			b:Show()
			b:Paint()
			before = y
			y = y + high
		end
	end
	for i = #s.stops + 1, #rows do rows[i]:Hide() end
	return y, at
end

function look:FillNext(stop, w, room)
	local n = side.Next
	n:SetStop(stop)
	local pictured = n.Face:Set(stop)
	n.Face:SetKind(stop.kind)
	n.Dot:Set(stop.goals)
	n.Caption:SetText(DR.Caps(L["Next boss"]))
	local text = w - 70 - 10
	kit:FitLines(n.Name, "bold", (pictured and stop.kind == "boss" and stop.label .. ". " or "") .. stop.name, text, 2, 14.5, 13, 12, 11)
	local where = stop.room or not stop.here and DR:GetFloorName(stop.floor) or ""
	n.Room:SetText(where)
	n.Room:SetWidth(text)
	local nameHigh = n.Name:GetStringHeight()
	local all = 14 + nameHigh + (where ~= "" and 15 or 0)
	local y = -10 - max(0, (48 - all) / 2)
	n.Caption:ClearAllPoints()
	n.Caption:SetPoint("TOPLEFT", 70, y)
	n.Name:ClearAllPoints()
	n.Name:SetPoint("TOPLEFT", 70, y - 14)
	n.Room:ClearAllPoints()
	n.Room:SetPoint("TOPLEFT", 70, y - 14 - nameHigh - 2)
	y = -10 - max(48, all) - 8
	local quests = DR.QuestText(stop)
	n.Quest:SetShown(quests ~= nil)
	if quests then
		n.Quest:SetText(quests)
		n.Quest:SetWidth(w - 24)
		n.Quest:ClearAllPoints()
		n.Quest:SetPoint("TOPLEFT", 13, y)
		y = y - n.Quest:GetStringHeight() - 5
	end
	n.Text:SetShown(stop.note ~= "")
	if stop.note ~= "" then
		n.Text:SetWidth(w - 24)
		n.Text:SetText(stop.note)
		-- in a low window its first lines: all of it is in the tooltip
		n.Text:SetMaxLines(room < 230 and 3 or 12)
		n.Text:ClearAllPoints()
		n.Text:SetPoint("TOPLEFT", 13, y)
		y = y - n.Text:GetStringHeight() - 9
	end
	for _, b in ipairs({ n.Tick, n.Guide, n.Find }) do b.index = stop.index end
	n.Tick:Fit()
	n.Tick:ClearAllPoints()
	n.Tick:SetPoint("TOPLEFT", 12, y)
	n.Guide:SetShown(stop.guide)
	n.Guide:Fit()
	n.Guide:ClearAllPoints()
	n.Guide:SetPoint("LEFT", n.Tick, "RIGHT", 6, 0)
	n.Find:ClearAllPoints()
	n.Find:SetPoint("LEFT", stop.guide and n.Guide or n.Tick, "RIGHT", 6, 0)
	n.Find:SetShown(12 + n.Tick.need + (stop.guide and n.Guide.need + 6 or 0) + 30 <= w - 6)
	local high = -y + 24 + 10
	n:SetSize(w, high)
	n:Paint()
	return high
end

function look:FillEnd(s, w)
	local e = side.End
	e.Title:SetText(s.done < s.total and L["Last boss down"] or L["All bosses down"])
	e.Title:SetWidth(w - 80)
	e.Time:SetText((s.time or s.done .. " / " .. s.total) .. (s.best and s.best ~= s.time and "   \194\183   " .. L["Best %s"]:format(s.best) or ""))
	local high = e.Title:GetStringHeight()
	e.Title:ClearAllPoints()
	e.Title:SetPoint("TOPLEFT", 70, -12)
	e.Time:ClearAllPoints()
	e.Time:SetPoint("TOPLEFT", 70, -12 - high - 4)
	local y = -12 - high - 4 - 14 - 7
	e.Again:Fit()
	e.Again:ClearAllPoints()
	e.Again:SetPoint("TOPLEFT", 70, y)
	e:SetSize(w, -y + 24 + 11)
	return -y + 24 + 11
end

-- Without the side: the next boss and the count below the map.
function look:ArrangeBelow(s)
	local n, stop = below.Next, s.nextStop
	n:SetShown(stop ~= nil and not s.editing)
	below.Count:SetText(s.total > 0 and s.done .. " / " .. s.total or "")
	below.Hover:SetShown(s.total > 0)
	if stop then
		n:SetStop(stop)
		n.Face:Set(stop)
		n.Face:SetKind(stop.kind)
		n.Name:SetText(stop.name)
	end
	self:FitBelow()
end

function look:FitBelow()
	local s = self.state
	local n, stop = below.Next, s and s.nextStop
	if not stop or not below:IsShown() then return end
	local tools = self.tools or 0
	below.Count:ClearAllPoints()
	below.Count:SetPoint("RIGHT", below, "RIGHT", -tools - 8, 0)
	local room = self.w - 2 * PAD - 8 - tools - 8 - below.Count:GetStringWidth() - 12
	local where = stop.room or not stop.here and DR:GetFloorName(stop.floor) or ""
	n.Room:SetText(where)
	n.Name:SetWidth(0)
	n.Room:SetWidth(0)
	local text = min(max(n.Name:GetStringWidth(), n.Room:GetStringWidth()), max(40, room - 38 - 24))
	n.Name:SetWidth(text + 1)
	n.Room:SetWidth(text + 1)
	n.Name:ClearAllPoints()
	n.Name:SetPoint("LEFT", 38, where ~= "" and 6 or 0)
	n.Room:ClearAllPoints()
	n.Room:SetPoint("LEFT", 38, -8)
	n.Room:SetShown(where ~= "")
	n.Tick:ClearAllPoints()
	n.Tick:SetPoint("LEFT", 38 + text + 9, 0)
	n:SetWidth(38 + text + 9 + 17)
	n:Paint()
end

-- The map's own signs and buttons -----------------------------------------------------------------------------------------------

local function around(sign, text, padX, padY)
	sign:ClearAllPoints()
	sign:SetPoint("TOPLEFT", text, "TOPLEFT", -padX, padY)
	sign:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", padX, -padY)
	sign:Show()
end

function look:PlaceTools(view)
	if not self.w or not plate then return end
	local mini = not self:HasMap()
	local signs, map = self.Signs, view.frame
	for _, name in ipairs({ "status", "legend", "credit", "newMap" }) do
		view[name .. "Back"]:SetColorTexture(0, 0, 0, 0)
		kit:SetFont(view[name], "text", name == "newMap" and 12 or 10.5)
		view[name]:SetShadowColor(0, 0, 0, 1)
		kit:TextColor(view[name], name == "newMap" and "title" or name == "legend" and "link" or "text")
	end
	local parent = mini and self.MiniRoot or self.Root
	if not parent then return end
	for _, s in pairs(signs) do
		s:Hide()
		if s:GetParent() ~= parent then s:SetParent(parent) end
		s:SetFrameLevel(map:GetFrameLevel() + 39)
	end
	plate:SetShown(not mini and self.place == nil and self.wide > 0)
	if not mini and self.place ~= nil then return end
	local switch = view.artSwitch
	view.status:SetAlpha(mini and 1 or 0) -- in the window its words stand below the dungeon's name
	if mini then view.credit:SetAlpha(1) end
	local x, y = 9, -9
	if mini then
		self:PlaceMini(view)
	elseif self.wide > 0 then
		-- on the plate: the two maps, a stone, the tools
		local at = 26
		if switch:IsShown() then
			DR.MoveTool(switch, plate, map:GetFrameLevel() + 41)
			local wide = self:SizeSwitch(view, 18, 8)
			switch:ClearAllPoints()
			switch:SetPoint("LEFT", plate, "LEFT", at, 0)
			at = at + wide + 19
			plate.Gem:ClearAllPoints()
			plate.Gem:SetPoint("CENTER", plate, "LEFT", at - 10, 0)
		end
		local n = self:EachTool(view, function(b, i)
			b:SetSize(24, 20)
			b:SetPoint("LEFT", plate, "LEFT", at + (i - 1) * 25, 0)
		end, plate)
		plate.Gem:SetShown(switch:IsShown() and n > 0)
		plate:SetWidth(at + n * 25 + 24)
		plate:SetShown(n > 0 or switch:IsShown())
		plate:ClearAllPoints()
		plate:SetPoint("CENTER", map, "BOTTOM", 0, -2)
	else
		local n = self:EachTool(view, function(b, i)
			b:SetSize(24, 24)
			b:SetPoint("RIGHT", below, "RIGHT", -(i - 1) * 25, 0)
		end, below)
		self.tools = n * 25
		self:FitBelow()
		DR.MoveTool(switch, map, map:GetFrameLevel() + 41)
		if switch:IsShown() then
			local wide = self:SizeSwitch(view, 18, 8)
			switch:ClearAllPoints()
			switch:SetPoint("TOPLEFT", map, "TOPLEFT", x + 1, y - 1)
			signs.switch:ClearAllPoints()
			signs.switch:SetPoint("TOPLEFT", map, "TOPLEFT", x, y)
			signs.switch:SetSize(wide + 2, 20)
			signs.switch:Show()
			signs.switch:SetFrameLevel(map:GetFrameLevel() + 40)
			y = y - 26
		end
	end
	local credit = view.credit
	if not mini then
		-- nothing over Santiago's maps but the line that names them
		for _, t in ipairs(rim.Shade) do t:SetShown(not credit:IsShown()) end
		credit:ClearAllPoints()
		credit:SetWidth(0)
		credit:SetPoint("TOPRIGHT", map, "TOPRIGHT", -18, -15)
		local told = self:Tell()
		credit:SetAlpha(told and 0 or 1)
		if credit:IsShown() and not told then around(signs.credit, credit, 8, 5) end
	end
	for _, name in ipairs({ "legend", "newMap" }) do
		local fs = view[name]
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", map, "TOPLEFT", x + 9, y - 7)
		if name == "newMap" then fs:SetPoint("TOPRIGHT", map, "TOPRIGHT", -20, y - 7) end
		if fs:IsShown() then
			around(signs[name], fs, 9, 7)
			y = y - fs:GetStringHeight() - 20
		end
	end
end

function look:Leave()
	self.view.status:SetAlpha(1)
	self.view.credit:SetAlpha(1)
	getmetatable(look).__index.Leave(self)
end

-- Drawing the run -----------------------------------------------------------------------------------------------------------------

function look:Refresh(s)
	if not self.w then return end
	if self:HasMap() and (self:Sizes(self.w, self.h, s.page, s) ~= self.wide or s.page ~= self.place) then
		return self:Layout(self.frame:GetWidth(), self.frame:GetHeight(), s.page)
	end
	if self.place == "dungeons" then self.Gallery:Fill() end
	if self.place == "options" then self.Options:Fill() end
	self:Arrange(s)
	self:Time(s)
	if self:HasMap() then self:PlaceTools(self.view) end
end

function look:Time(s)
	side.Time:SetText(not s.editing and s.time or "")
	side.TimeHover:SetShown(side.Time:GetText() ~= "")
	side.Foot.Best:SetText(s.best and L["Best %s"]:format(s.best) or "")
end

function look:Hover(index)
	for _, b in ipairs(rows) do
		if b:IsShown() and b.marked ~= (b.index == index) then
			b.marked = b.index == index
			b:Paint()
		end
	end
end

-- The dungeons as paintings in gold frames, the name on the plate below ----------------------------------------------------------------

look.card = {
	width = 214, gap = 18, rowGap = 14, rightRoom = 12, part = 1, at = 0.38,
	height = function(w) return floor(w * 0.5) + 36 end,
	Build = function(card)
		card.Art:SetPoint("TOPLEFT", 3, -3)
		card.Art:SetPoint("TOPRIGHT", -3, -3)
		card.Dark = kit:Fill(card, "dark", "BACKGROUND", 0)
		card.Dark:SetPoint("TOPLEFT", card.Art)
		card.Dark:SetPoint("BOTTOMRIGHT", card.Art)
		card.Shade = kit:Image(card, "scrim-bottom", "BACKGROUND", 2, { 0.03, 0.02, 0.01, 0.9 })
		card.Shade:SetPoint("BOTTOMLEFT", card.Art)
		card.Shade:SetPoint("BOTTOMRIGHT", card.Art)
		card.Shade:SetHeight(34)
		card.Edge = CreateFrame("Frame", nil, card, "BackdropTemplate")
		card.Edge:SetPoint("TOPLEFT", card.Art, "TOPLEFT", -3, 3)
		card.Edge:SetPoint("BOTTOMRIGHT", card.Art, "BOTTOMRIGHT", 3, -3)
		card.Edge:SetBackdrop({ edgeFile = MEDIA .. "frame-small", tileEdge = true, edgeSize = 16 })
		card.Halo = kit:Shadow(card.Edge, 9, 0.5)
		local p = CreateFrame("Frame", nil, card)
		p:SetFrameLevel(card.Edge:GetFrameLevel() + 1)
		p:SetHeight(26)
		card.Plate = p
		for name, part in pairs({ Left = { 0, 0.25 }, Middle = { 0.25, 0.75 }, Right = { 0.75, 1 } }) do
			local t = kit:Image(p, MEDIA .. "plate", "BACKGROUND", 1)
			t:SetTexCoord(part[1], part[2], 0, 1)
			p[name] = t
		end
		p.Left:SetPoint("TOPLEFT")
		p.Left:SetPoint("BOTTOMLEFT")
		p.Left:SetWidth(26)
		p.Right:SetPoint("TOPRIGHT")
		p.Right:SetPoint("BOTTOMRIGHT")
		p.Right:SetWidth(26)
		p.Middle:SetPoint("TOPLEFT", p.Left, "TOPRIGHT")
		p.Middle:SetPoint("BOTTOMRIGHT", p.Right, "BOTTOMLEFT")
		card.Name = kit:Text(p, "bold", 12.5, "title", "CENTER")
		card.Name:SetPoint("CENTER", 0, 0)
		card.Name:SetWordWrap(false)
		card.Sub = kit:Text(card, "text", 10.5, "second", "CENTER")
		card.Sub:SetWordWrap(false)
		card.Stone = kit:Image(p, "stone-on", "ARTWORK", 3)
		card.Stone:SetSize(20, 20)
		card.Stone:SetPoint("CENTER", card.Edge, "TOPRIGHT", -3, -3)
		card.Here = CreateFrame("Frame", nil, card)
		card.Here:SetFrameLevel(card.Edge:GetFrameLevel() + 1)
		card.Here:SetHeight(16)
		card.Here:SetPoint("TOPLEFT", card.Art, "TOPLEFT", 5, -5)
		card.Here.Ground = filled(card.Here, { 0.76, 0.565, 0.25 }, "BACKGROUND", 1)
		card.Here.Text = kit:Text(card.Here, "text", 9.5, "onGold", "CENTER")
		card.Here.Text:SetShadowColor(0, 0, 0, 0)
		card.Here.Text:SetPoint("CENTER")
	end,
	Place = function(card, w)
		card.artW, card.artH = w - 6, floor(w * 0.5) - 3
		card.Art:SetHeight(card.artH)
		card.Plate:ClearAllPoints()
		card.Plate:SetPoint("CENTER", card.Art, "BOTTOM", 0, 0)
		card.Sub:ClearAllPoints()
		card.Sub:SetPoint("TOP", card.Art, "BOTTOM", 0, -17)
		card.Sub:SetWidth(w)
	end,
	Paint = function(card)
		local s, w = card.info, card.w
		local size = kit:FitText(card.Name, "bold", s.name, w - 58, 12.5, 11.5, 10.5, 9.5)
		if not size then kit:SetFont(card.Name, "bold", 9.5) end
		card.Plate:SetWidth(min(w + 6, card.Name:GetStringWidth() + 48))
		local line = s.range and (s.levelColor and "|cff" .. s.levelColor .. s.level .. "|r" or s.level) or ""
		if s.zone then line = line .. (line ~= "" and "  \194\183  " or "") .. s.zone end
		if s.done > 0 and s.done < s.total then line = line .. "  \194\183  |cffffd469" .. s.done .. "/" .. s.total .. "|r" end
		if s.best then line = line .. "  \194\183  " .. s.best end
		card.Sub:SetText(line)
		card.Stone:SetShown(s.total > 0 and s.done >= s.total)
		card.Here:SetShown(s.here)
		if s.here then
			card.Here.Text:SetText(DR.Caps((L["(you are here)"]:gsub("[()]", ""))))
			card.Here:SetWidth(card.Here.Text:GetStringWidth() + 12)
		end
		local lit = card.over or card.current
		card.Halo:SetColor(lit and { 1, 0.74, 0.3 } or { 0, 0, 0 }, card.over and 0.75 or card.current and 0.6 or 0.5)
		local k = card.over and 1 or card.current and 0.96 or 0.84
		card.Art:SetVertexColor(k, k, k, 1)
		card.Edge:SetBackdropBorderColor(lit and 1 or 0.8, lit and 1 or 0.8, lit and 1 or 0.8, 1)
		kit:TextColor(card.Name, card.over and "bright" or "title")
	end,
}

-- The rows of the settings -------------------------------------------------------------------------------------------------------------

look.option = {
	height = 27, toggle = 24, top = 7, size = 12, head = 34, gap = 40, groupGap = 14, columnMin = 330,
	chipHeight = 21, chipSize = 11, chipPad = 9, chipGap = 3, chipTop = 3, chipRole = "text",
	BuildHead = function(head_)
		head_.Gem = kit:Image(head_, MEDIA .. "gem", "ARTWORK", 1)
		head_.Gem:SetSize(12, 12)
		head_.Gem:SetPoint("BOTTOMLEFT", 0, 9)
		head_.Label = kit:Text(head_, "title", 15, "title")
		head_.Label:SetPoint("LEFT", head_.Gem, "RIGHT", 7, 0)
		local line = kit:Image(head_, MEDIA .. "fade-left", "ARTWORK", 1, "trim")
		line:SetPoint("BOTTOMLEFT", 0, 2)
		line:SetPoint("BOTTOMRIGHT", 0, 2)
		line:SetHeight(1)
	end,
	Build = function(row)
		row.Over = kit:Image(row, MEDIA .. "fade-left", "BACKGROUND", 1, { 1, 0.82, 0.4, 0.14 })
		row.Over:SetPoint("TOPLEFT", -6, 0)
		row.Over:SetPoint("BOTTOMRIGHT")
		row.Box = CreateFrame("Frame", nil, row)
		row.Box:SetSize(16, 16)
		row.Box:SetPoint("RIGHT", -3, 0)
		filled(row.Box, { 0, 0, 0, 0.45 }, "BACKGROUND", 1)
		row.Box.Rim = rimmed(row.Box)
		row.Tick = kit:Image(row.Box, MEDIA .. "check", "ARTWORK", 1)
		row.Tick:SetSize(20, 20)
		row.Tick:SetPoint("CENTER", 1, 1)
	end,
	Paint = function(row)
		local toggle = row.choices == nil
		row.Box:SetShown(toggle)
		row.Tick:SetShown(toggle and row.on)
		row.Over:SetShown(toggle and row.over or false)
		row.Box.Rim:Set(row.over and 1.2 or row.on and 1 or 0.72)
		kit:TextColor(row.Label, toggle and row.over and "bright" or toggle and not row.on and "second" or "text")
	end,
	BuildChip = function(chip)
		chip.Ground = filled(chip, "dark", "BACKGROUND", 1)
		chip.Rim = rimmed(chip)
	end,
	PaintChip = function(chip)
		local k = chip.on and 1 or 0
		chip.Ground:SetColorTexture(unpack(chip.on and { 0.24, 0.175, 0.08, 1 } or chip.over and { 0.13, 0.095, 0.05, 1 } or { 0.03, 0.022, 0.014, 0.6 }))
		chip.Rim:Set(k == 1 and 1.05 or 0.6, k == 1 and 1 or chip.over and 0.9 or 0.45)
		kit:TextColor(chip.Label, chip.on and "title" or chip.over and "bright" or "second")
	end,
}

-- The small map: the narrow gold frame is that of the style (Theme.lua) -------------------------------------------------------------------

function look:BuildMini(mini)
	local m = CreateFrame("Frame", nil, mini)
	m:SetAllPoints()
	self.MiniRoot = m
	kit:Shadow(m, 10, 0.5)
	local top = CreateFrame("Frame", nil, m)
	top:SetPoint("TOPLEFT", 4, -4)
	top:SetPoint("TOPRIGHT", -4, -4)
	top:SetHeight(24)
	top:SetFrameLevel(mini:GetFrameLevel() + 3)
	acts().drag(top, function() return mini end, function() mini.Save() end)
	m.Head = top
	m.HeadBack = kit:Image(top, MEDIA .. "panel", "BACKGROUND", 0)
	m.HeadBack:SetTexCoord(0, 1, 0, 0.1)
	m.HeadBack:SetAllPoints()
	local light = kit:Image(top, MEDIA .. "fade-top", "BACKGROUND", 1, { 1, 0.78, 0.4, 0.13 })
	light:SetAllPoints()
	m.Title = kit:Text(top, "title", 13, "title")
	m.Title:SetPoint("LEFT", 7, 0)
	m.Title:SetWordWrap(false)
	m.Level = kit:Text(top, "text", 10.5, "second")
	m.Level:SetWordWrap(false)
	local function small(art, tip, onClick)
		return kit:Button(top, { icon = art, iconSize = 11, kind = "bare", box = 20, tip = tip, onClick = onClick, anchor = "ANCHOR_BOTTOM" })
	end
	m.Close = small("i-close", CLOSE or L["Close"], function() acts().closeMini() end)
	m.Close:SetPoint("RIGHT", -2, 0)
	m.Larger = small("i-fit", L["Larger map"], function() acts().larger() end)
	m.Larger:SetPoint("RIGHT", m.Close, "LEFT", -1, 0)
	m.tools, m.switch = 0, 0
	-- the rim of the map
	m.Rim = CreateFrame("Frame", nil, m)
	local gold = rimmed(m.Rim)
	gold:Set(0.95)
	-- the next boss at the foot
	local foot = kit:StopButton(m, "ANCHOR_LEFT")
	foot:SetPoint("BOTTOMLEFT", 4, 4)
	foot:SetPoint("BOTTOMRIGHT", -4, 4)
	foot:SetHeight(34)
	foot:SetFrameLevel(mini:GetFrameLevel() + 3)
	m.Foot = foot
	local back = kit:Image(foot, MEDIA .. "panel", "BACKGROUND", 0)
	back:SetTexCoord(0, 1, 0.4, 0.54)
	back:SetAllPoints()
	foot.Face = ringed(foot, 29)
	foot.Face:SetPoint("LEFT", 4, 0)
	foot.Name = kit:Text(foot, "bold", 11.5, "title")
	foot.Name:SetWordWrap(false)
	foot.Room = kit:Text(foot, "text", 10, "second")
	foot.Room:SetWordWrap(false)
	foot.Count = kit:Text(foot, "bold", 12, "title", "RIGHT")
	foot.Paint = function(x) kit:TextColor(x.Name, x.over and "bright" or "title") end
	return m
end

function look:LayoutMini(mini, map)
	local m = self.MiniRoot
	if not m then return end
	local foot = self.state ~= nil and self.state.nextStop ~= nil and mini:GetHeight() >= 190
	m.Foot:SetShown(foot)
	map:ClearAllPoints()
	map:SetPoint("TOPLEFT", mini, "TOPLEFT", 5, -29)
	map:SetPoint("BOTTOMRIGHT", mini, "BOTTOMRIGHT", -5, foot and 39 or 5)
	m.Rim:ClearAllPoints()
	m.Rim:SetPoint("TOPLEFT", map, "TOPLEFT", -1, 1)
	m.Rim:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", 1, -1)
	m.Rim:SetFrameLevel(map:GetFrameLevel() + 38)
	mini.Grip:ClearAllPoints()
	mini.Grip:SetPoint("BOTTOMRIGHT", -4, 4)
end

function look:PlaceMini(view)
	local m, map = self.MiniRoot, view.frame
	local n = self:EachTool(view, function(b, i)
		b:SetSize(20, 20)
		b:SetPoint("RIGHT", m.Larger, "LEFT", -3 - (i - 1) * 21, 0)
	end, m.Head)
	m.tools = n * 21 + (n > 0 and 5 or 0)
	local switch, foot = view.artSwitch, m.Foot
	local wide = 0
	if switch:IsShown() then
		DR.MoveTool(switch, foot:IsShown() and foot or map, map:GetFrameLevel() + 41)
		wide = self:SizeSwitch(view, 18, 6)
		switch:ClearAllPoints()
		if foot:IsShown() then
			switch:SetPoint("RIGHT", foot, "RIGHT", -16, 0)
		else
			switch:SetPoint("TOPLEFT", map, "TOPLEFT", 6, -6)
			self.Signs.switch:ClearAllPoints()
			self.Signs.switch:SetPoint("TOPLEFT", map, "TOPLEFT", 5, -5)
			self.Signs.switch:SetSize(wide + 2, 20)
			self.Signs.switch:Show()
		end
	end
	m.switch = foot:IsShown() and wide or 0
	for name, at in pairs({ status = "BOTTOMLEFT", credit = "TOPRIGHT" }) do
		local fs = view[name]
		fs:ClearAllPoints()
		fs:SetWidth(0)
		fs:SetPoint(at, map, at, at == "BOTTOMLEFT" and 13 or -13, at == "BOTTOMLEFT" and 10 or -10)
		if fs:IsShown() then
			if fs:GetStringWidth() > map:GetWidth() - 26 then fs:SetWidth(max(1, map:GetWidth() - 26)) end
			around(self.Signs[name], fs, 7, 4)
		end
	end
	self:FitMini()
end

function look:FitMini()
	local m, s = self.MiniRoot, self.state
	if not m or not s then return end
	local wide = (m:GetWidth() or 0) - 8 - 7 - 46 - m.tools
	kit:FitText(m.Title, "title", s.name, wide, 13.5, 12.5, 11.5, 10.5)
	m.Title:SetWidth(0)
	if m.Title:GetStringWidth() > wide then m.Title:SetWidth(max(1, wide)) end
	local level = #s.floors > 1 and s.floorIndex .. "/" .. #s.floors .. "  " .. s.floors[s.floorIndex].name or ""
	local rest = wide - m.Title:GetStringWidth() - 10
	m.Level:SetText(level)
	if m.Level:GetStringWidth() * 0.75 > rest then m.Level:SetText(level:match("^%d+/%d+") or "") end
	m.Level:SetWidth(0)
	m.Level:SetShown(rest > m.Level:GetStringWidth() * 0.75)
	if m.Level:GetStringWidth() > rest then m.Level:SetWidth(max(1, rest)) end
	m.Level:ClearAllPoints()
	m.Level:SetPoint("LEFT", m.Title, "RIGHT", 8, -1)
	local foot = m.Foot
	foot.Count:ClearAllPoints()
	foot.Count:SetPoint("RIGHT", -16 - m.switch - (m.switch > 0 and 8 or 0), 0)
	local room = (m:GetWidth() or 0) - 8 - 39 - 22 - foot.Count:GetStringWidth() - m.switch - 12
	foot.Name:SetWidth(max(1, room))
	foot.Room:SetWidth(max(1, room))
end

function look:RefreshMini(s, m)
	if not m then return end
	local stop, foot = s.nextStop, m.Foot
	if stop then
		foot:SetStop(stop)
		foot.Face:Set(stop)
		foot.Face:SetKind(stop.kind)
		foot.Count:SetText(s.done .. "/" .. s.total)
		local where = stop.room or not stop.here and DR:GetFloorName(stop.floor) or ""
		foot.Room:SetText(where)
		foot.Name:SetText(stop.name)
		foot.Name:ClearAllPoints()
		foot.Room:ClearAllPoints()
		foot.Name:SetPoint("LEFT", 39, where ~= "" and 7 or 0)
		foot.Room:SetPoint("LEFT", 39, -7)
		foot:Paint()
	end
	self:FitMini()
	if not self:HasMap() then self:LayoutMini(m:GetParent(), self.view.frame) end
end

-- The small display ------------------------------------------------------------------------------------------------------------------------

function look:BuildTracker(t)
	local m = CreateFrame("Frame", nil, t, "BackdropTemplate")
	m:SetAllPoints()
	m:SetFrameLevel(t:GetFrameLevel())
	kit:Shadow(m, 10, 0.5)
	m:SetBackdrop(DR.Theme().small)
	m:SetBackdropColor(1, 1, 1, 1)
	m:SetBackdropBorderColor(1, 1, 1, 1)
	local light = kit:Image(m, MEDIA .. "fade-left", "BACKGROUND", 1, { 1, 0.8, 0.36, 0.13 })
	light:SetPoint("TOPLEFT", 4, -4)
	light:SetPoint("BOTTOMRIGHT", -4, 4)
	m.Halo = kit:Image(m, "halo", "BACKGROUND", 2, { 1, 0.78, 0.34, 0.4 })
	m.Halo:SetSize(60, 60)
	m.Face = ringed(m, 40)
	m.Face:SetPoint("LEFT", 9, 0)
	m.Halo:SetPoint("CENTER", m.Face)
	m.Name = kit:Text(m, "bold", 12.5, "title")
	m.Name:SetWordWrap(false)
	m.Room = kit:Text(m, "text", 10.5, "second")
	m.Room:SetWordWrap(false)
	m.Count = kit:Text(m, "bold", 13, "title", "RIGHT")
	m.Count:SetPoint("TOPRIGHT", -13, -12)
	m.Time = kit:Text(m, "text", 10.5, "text", "RIGHT")
	m.Time:SetPoint("BOTTOMRIGHT", -13, 13)
	return m
end

function look:RefreshTracker(s, m, room)
	local w, h = 254, 58
	m:GetParent():SetSize(w, h)
	local stop = s.nextStop
	m.Face:SetShown(stop ~= nil)
	m.Halo:SetShown(stop ~= nil)
	if stop then
		m.Face:Set(stop)
		m.Face:SetKind(stop.kind)
	end
	m.Count:SetText(s.total > 0 and s.done .. "/" .. s.total or "")
	m.Name:SetText(stop and stop.name or s.finished and (s.done < s.total and L["Last boss down"] or L["All bosses down"]) or s.name)
	m.Room:SetText(stop and (stop.room or s.name) or room and L["Room: %s"]:format(room) or s.name)
	local x = stop and 57 or 15
	m.Name:ClearAllPoints()
	m.Name:SetPoint("TOPLEFT", x, -13)
	m.Name:SetWidth(w - x - 13 - 42)
	m.Room:ClearAllPoints()
	m.Room:SetPoint("BOTTOMLEFT", x, 13)
	m.Room:SetWidth(w - x - 13 - 50)
	self:TrackerTime(s, m)
end

function look:TrackerTime(s, m)
	m.Time:SetText(s.time or "")
end
