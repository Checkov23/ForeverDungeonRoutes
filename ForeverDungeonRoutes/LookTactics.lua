local _, DR = ...
local L = DR.L

-- Window style "Tactics": the map takes the window. On its left the next boss, large, under the loading picture of the
-- dungeon; across the foot the route as a chain of faces. Every dungeon has an accent of its own, from its picture.

local floor, max, min = math.floor, math.max, math.min
local MEDIA = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\"
local F = DR.LookFonts

local look = DR.NewLook("tactics", {
	fonts = { text = F.regular, strong = F.medium, bold = F.bold, title = F.bold },
	c = {
		ground = { 0.043, 0.055, 0.071 }, glass = { 0.051, 0.067, 0.086, 0.93 }, strip = { 0.031, 0.041, 0.054 },
		field = { 1, 1, 1, 0.055 }, over = { 1, 1, 1, 0.115 }, down = { 0, 0, 0, 0.35 },
		line = { 1, 1, 1, 0.085 }, edge = { 1, 1, 1, 0.17 }, black = { 0, 0, 0 },
		text = { 0.925, 0.94, 0.955 }, second = { 0.64, 0.69, 0.735 }, soft = { 0.64, 0.69, 0.735 }, faint = { 0.42, 0.47, 0.52 },
		accent = { 0.96, 0.67, 0.33 }, onAccent = { 0.035, 0.045, 0.06 }, good = { 0.42, 0.86, 0.55 },
		rare = { 0.78, 0.86, 1 }, optional = { 0.55, 0.75, 1 }, faceBack = { 0.02, 0.027, 0.035 },
		track = { 1, 1, 1, 0.06 }, thumb = { 1, 1, 1, 0.26 },
		tool = { 0.60, 0.65, 0.70 }, toolOn = { 0.925, 0.94, 0.955 }, toolOver = { 1, 1, 1 }, toolGround = { 1, 1, 1, 0.12 },
		switchOn = { 0.925, 0.94, 0.955 }, switchGround = { 1, 1, 1, 0.13 },
	},
	without = { listScale = true },
})
local kit, c = look.kit, look.c
local function acts() return DR.Window.Actions end

-- Buttons ----------------------------------------------------------------------------------------------------------------------

function look:BuildButton(b)
	local kind = b.opts.kind or "plain"
	if kind == "text" then return end
	b.Ground = kit:Slices(b, "round", 6, "BACKGROUND", 1)
	if kind == "plain" or kind == "chip" then b.Edge = kit:Slices(b, "round-line", 6, "BORDER", 1) end
end

function look:PaintButton(b)
	local kind, on = b.opts.kind or "plain", b:IsEnabled()
	local over, down = b.over and on, b.down and on
	local ink
	if kind == "primary" then
		local a = c.accent
		local k = down and 0.82 or over and 1.12 or 1
		b.Ground:SetColor({ min(1, a[1] * k), min(1, a[2] * k), min(1, a[3] * k), on and 1 or 0.3 })
		ink = c.onAccent
	elseif kind == "plain" then
		b.Ground:SetColor(down and c.down or over and c.over or c.field)
		b.Edge:SetColor(over and { 1, 1, 1, 0.3 } or c.edge)
		ink = not on and c.faint or c.text
	elseif kind == "chip" then
		local a = c.accent
		b.Ground:SetColor(b.on and { a[1], a[2], a[3], 0.17 } or over and { 0.13, 0.155, 0.185, 0.96 } or c.glass)
		b.Edge:SetColor(b.on and { a[1], a[2], a[3], 0.75 } or over and { 1, 1, 1, 0.3 } or c.line)
		ink = b.on and c.text or over and c.text or c.second
	elseif kind == "bare" then
		b.Ground:SetColor(down and c.down or c.over, over and 1 or 0)
		ink = not on and c.faint or over and c.text or b.on and c.accent or c.second
	else -- text alone
		ink = over and c.accent or b.ink and c[b.ink] or c.text
	end
	if b.Label then kit:TextColor(b.Label, ink) end
	if b.Icon then kit:Tint(b.Icon, b.iconInk and not over and c[b.iconInk] or ink) end
	if b.Arrow then kit:Tint(b.Arrow, over and c.accent or c.second) end
end

local function icon(parent, art, tip, onClick, size)
	return kit:Button(parent, { icon = art, iconSize = size or 15, kind = "bare", box = 28, tip = tip, onClick = onClick, anchor = "ANCHOR_BOTTOM" })
end

-- Frames ------------------------------------------------------------------------------------------------------------------------

local ground, hero, strip, top, pill, bar
local stops, chips = {}, {}
local TOP, HEAD = 10, 28 -- where the row over the map begins, its height

local function buildHero(root)
	hero = CreateFrame("Frame", nil, root)
	hero:SetPoint("TOPLEFT", 1, -1)
	look.Hero = hero
	acts().drag(hero, function() return look.frame end, function() acts().saveWindow() end)
	hero.Art = hero:CreateTexture(nil, "BACKGROUND", nil, 1)
	hero.Art:SetPoint("TOPLEFT")
	hero.Shade = kit:Image(hero, "scrim-bottom", "BACKGROUND", 2, "ground")
	hero.Shade:SetPoint("BOTTOMLEFT", hero.Art, "BOTTOMLEFT", 0, -1)
	hero.Shade:SetPoint("BOTTOMRIGHT", hero.Art, "BOTTOMRIGHT", 0, -1)
	hero.Side = kit:Line(hero, "RIGHT", "line", "ARTWORK")

	hero.Level = kit:Button(hero, { text = "", size = 11.5, kind = "text", pad = 0, height = 16, onClick = function() acts().waypoint() end,
		tip = function(b) if b.zone then return L["Click: set a waypoint to the entrance"] end end, anchor = "ANCHOR_RIGHT" })
	hero.Level.ink = "text"
	hero.Title = kit:Button(hero, { text = "", role = "title", size = 25, kind = "text", pad = 0, height = 32, tip = L["Choose a dungeon"],
		onClick = function(b) acts().dungeons(b) end, anchor = "ANCHOR_BOTTOM" })
	hero.Title.Arrow = kit:Image(hero.Title, "i-down", "ARTWORK", 1, "second")
	hero.Title.Arrow:SetSize(15, 15)
	hero.Title.Arrow:SetPoint("LEFT", hero.Title.Label, "RIGHT", 5, -2)

	hero.Route = kit:Button(hero, { icon = "i-route", iconSize = 14, text = "", size = 12, kind = "plain", height = 28,
		tip = L["Choose, copy, share or import routes"], onClick = function(b) acts().routes(b) end, anchor = "ANCHOR_BOTTOM" })
	hero.Route.Arrow = kit:Image(hero.Route, "i-down", "ARTWORK", 1, "second")
	hero.Route.Arrow:SetSize(12, 12)
	hero.Route.Arrow:SetPoint("RIGHT", -8, 0)
	hero.Route.iconInk = "second"
	hero.Edit = kit:Button(hero, { icon = "i-edit", iconSize = 14, kind = "plain", box = 28, tip = L["Edit"], onClick = function() acts().edit() end, anchor = "ANCHOR_BOTTOM" })

	-- the next boss
	local n = CreateFrame("Frame", nil, hero)
	hero.Next = n
	n.Caption = kit:Text(n, "bold", 11, "accent")
	n.Caption:SetPoint("TOPLEFT")
	n.Count = kit:Text(n, "strong", 11, "second", "RIGHT")
	n.Count:SetPoint("TOPRIGHT")
	n.CountHover = CreateFrame("Frame", nil, n)
	n.CountHover:SetPoint("TOPLEFT", n.Count, "TOPLEFT", -4, 4)
	n.CountHover:SetPoint("BOTTOMRIGHT", n.Count, "BOTTOMRIGHT", 4, -4)
	n.CountHover:SetMouseMotionEnabled(true)
	n.CountHover:SetScript("OnEnter", function(x) acts().count(x) end)
	n.CountHover:SetScript("OnLeave", GameTooltip_Hide)
	n.Bar = kit:Fill(n, "line", "BACKGROUND", 1)
	n.Bar:SetPoint("TOPLEFT", 0, -17)
	n.Bar:SetPoint("TOPRIGHT", 0, -17)
	n.Bar:SetHeight(3)
	n.Done = kit:Fill(n, "accent", "BACKGROUND", 2)
	n.Done:SetPoint("TOPLEFT", n.Bar)
	n.Done:SetHeight(3)
	local boss = kit:StopButton(n, "ANCHOR_RIGHT")
	n.Boss = boss
	boss:SetPoint("TOPLEFT", 0, -30)
	boss:SetPoint("TOPRIGHT", 0, -30)
	boss.Halo = kit:Image(boss, "halo", "BACKGROUND", 1, "accent")
	boss.Face = kit:Portrait(boss, 64)
	boss.Face:SetPoint("LEFT", 1, 0)
	boss.Face.Ring = kit:Image(boss.Face, "ring-mid", "OVERLAY", 1, "accent")
	boss.Face.Ring:SetAllPoints()
	boss.Halo:SetPoint("CENTER", boss.Face)
	boss.Name = kit:Text(boss, "bold", 18, "text")
	boss.Name:SetPoint("TOPLEFT") -- a text is measured only once it has a place
	boss.Name:SetMaxLines(2)
	boss.Room = kit:Text(boss, "text", 12, "second")
	boss.Room:SetWordWrap(false)
	boss.Quest = kit:QuestDot(boss.Face, 9)
	boss.Quest.Edge:SetPoint("CENTER", boss.Face, "TOPRIGHT", -9, -9)
	function boss:Paint()
		kit:TextColor(self.Name, self.over and "accent" or "text")
		kit:Tint(self.Halo, "accent", self.over and 0.7 or 0.4)
	end
	n.Note = kit:Text(n, "text", 12.5, { 0.80, 0.83, 0.86 })
	n.Note:SetSpacing(3)
	n.Quest = kit:Text(n, "strong", 12, "text")
	n.Quest:SetSpacing(2)
	n.QuestIcon = kit:Image(n, "i-quest", "ARTWORK", 1, { 1, 0.82, 0 })
	n.QuestIcon:SetSize(13, 13)
	n.QuestIcon:SetPoint("TOPRIGHT", n.Quest, "TOPLEFT", -3, 1)
	n.Tick = kit:Button(n, { icon = "i-check", iconSize = 13, text = L["Done"], size = 12.5, role = "bold", kind = "primary", height = 28,
		tip = L["Mark as done"], onClick = function(b) acts().tick(b.index) end })
	n.Guide = kit:Button(n, { icon = "i-guide", iconSize = 15, text = L["Boss guide"], size = 12.5, kind = "plain", height = 28,
		onClick = function(b) acts().guide(b.index) end })
	n.Find = kit:Button(n, { icon = "i-pin", iconSize = 14, kind = "plain", box = 28, tip = L["Show on the map"], onClick = function(b) acts().focus(b.index) end })

	-- no route yet, or all is done
	hero.Say = kit:Text(hero, "text", 13, "second")
	hero.Say:SetSpacing(3)
	hero.New = kit:Button(hero, { icon = "i-plus", iconSize = 13, text = L["New route"], size = 12.5, role = "bold", kind = "primary", height = 28, onClick = function() acts().newRoute() end })
	hero.Import = kit:Button(hero, { text = L["Import"], size = 12.5, kind = "plain", height = 28, onClick = function() acts().import() end })
	-- the run is done: its time large, the runs before it
	local e = CreateFrame("Frame", nil, hero)
	hero.End = e
	e.Halo = kit:Image(e, "halo", "BACKGROUND", 1, { 0.42, 0.86, 0.55, 0.45 })
	e.Halo:SetSize(96, 96)
	e.Ring = kit:Image(e, "ring-mid", "ARTWORK", 1, "good")
	e.Ring:SetSize(60, 60)
	e.Ring:SetPoint("TOPLEFT", 1, 0)
	e.Halo:SetPoint("CENTER", e.Ring)
	e.Cup = kit:Image(e, "i-cup", "ARTWORK", 2, "good")
	e.Cup:SetSize(30, 30)
	e.Cup:SetPoint("CENTER", e.Ring)
	e.Title = kit:Text(e, "bold", 17, "text")
	e.Title:SetPoint("TOPLEFT")
	e.Time = kit:Text(e, "text", 12.5, "second")
	e.Again = kit:Button(e, { icon = "i-again", iconSize = 13, text = L["New run"], size = 12.5, role = "bold", kind = "primary", height = 28,
		onClick = function() acts().restart() end })
	e.Again:SetPoint("TOPLEFT", 0, -74)
	e.Caption = kit:Text(e, "bold", 11, "second")
	e.Caption:SetPoint("TOPLEFT", 0, -120)
	e.Runs = {}
	hero.Tools = kit:EditBar(hero, { size = 12, hintSize = 12.5 })

	-- the times
	local t = CreateFrame("Frame", nil, hero)
	hero.Times = t
	t:SetHeight(44)
	t.Line = kit:Line(t, "TOP", "line")
	t.Now = kit:Text(t, "strong", 22, "text")
	t.Now:SetPoint("LEFT", 16, 0)
	t.Best = kit:Text(t, "text", 11.5, "second")
	t.Hover = CreateFrame("Frame", nil, t)
	t.Hover:SetPoint("TOPLEFT", 12, -2)
	t.Hover:SetPoint("BOTTOMRIGHT", t, "BOTTOM", 20, 2)
	t.Hover:SetMouseMotionEnabled(true)
	t.Hover:SetScript("OnEnter", function(x) acts().lastRuns(x) end)
	t.Hover:SetScript("OnLeave", GameTooltip_Hide)
	t.Again = kit:Button(t, { icon = "i-again", iconSize = 14, text = L["New run"], size = 12, kind = "bare", height = 28, pad = 9,
		tip = L["New run"], tipText = L["Clears all checkmarks of this dungeon."], onClick = function() acts().restart() end, anchor = "ANCHOR_TOP" })
	t.Again:SetPoint("RIGHT", -8, 0)
end

local function makeStop(i)
	local b = kit:StopButton(strip.Rail, "ANCHOR_TOP")
	b.Way = kit:Fill(b, "line", "BACKGROUND", 1)
	b.Way:SetHeight(2)
	b.Halo = kit:Image(b, "halo", "BACKGROUND", 2, "accent")
	b.Face = kit:Portrait(b, 40)
	b.Face:SetPoint("CENTER", b, "TOP", 0, -30)
	b.Halo:SetPoint("CENTER", b.Face)
	b.Face.Ring = kit:Image(b.Face, "ring-mid", "OVERLAY", 1)
	b.Face.Ring:SetAllPoints()
	b.Kind = kit:Image(b.Face, MEDIA .. "circle", "OVERLAY", 2, "ground")
	b.Kind:SetSize(15, 15)
	b.Kind:SetPoint("CENTER", b.Face, "BOTTOMLEFT", 6, 6)
	b.Sign = kit:Image(b.Face, "i-star", "OVERLAY", 3)
	b.Sign:SetSize(11, 11)
	b.Sign:SetPoint("CENTER", b.Kind)
	b.Tick = b:Part(DR.KitTip, function(x) acts().tick(x.index) end)
	b.Tick:SetSize(18, 18)
	b.Tick:SetPoint("CENTER", b.Face, "BOTTOMRIGHT", -6, 6)
	b.Tick:SetFrameLevel(b:GetFrameLevel() + 4)
	b.Tick.Back = kit:Image(b.Tick, MEDIA .. "circle", "BACKGROUND", 1, "strip")
	b.Tick.Back:SetAllPoints()
	b.Tick.Fill = kit:Image(b.Tick, MEDIA .. "circle", "ARTWORK", 1)
	b.Tick.Fill:SetPoint("TOPLEFT", 2, -2)
	b.Tick.Fill:SetPoint("BOTTOMRIGHT", -2, 2)
	b.Tick.Icon = kit:Image(b.Tick, "i-check", "OVERLAY", 1)
	b.Tick.Icon:SetSize(9, 9)
	b.Tick.Icon:SetPoint("CENTER")
	b.Quest = kit:QuestDot(b.Face, 7)
	b.Quest.Edge:SetPoint("CENTER", b.Face, "TOPRIGHT", -5, -5)
	b.Name = kit:Text(b, "strong", 11, "second", "CENTER")
	b.Name:SetWordWrap(false)
	function b:Paint()
		local s = self.stop
		local over, isNext = self.over or self.marked or look.reading == self.index, s.next and not s.done
		local ring = isNext and c.accent or over and c.text or s.done and c.good or { 1, 1, 1, 0.34 }
		kit:Tint(self.Face.Ring, ring, s.done and not over and 0.55 or nil)
		self.Face.Face:SetDesaturated(s.done)
		self.Face.Face:SetAlpha(s.done and not over and 0.45 or not s.here and not isNext and not over and 0.78 or 1)
		self.Halo:SetShown(isNext or over)
		kit:Tint(self.Halo, isNext and "accent" or "text", isNext and 0.75 or 0.28)
		self.Tick:SetShown(s.done or over)
		self.Tick.Fill:SetVertexColor(unpack(s.done and c.good or self.Tick.over and { 0.30, 0.35, 0.40, 1 } or { 0.17, 0.20, 0.24, 1 }))
		kit:Tint(self.Tick.Icon, s.done and "onAccent" or "text", s.done and 1 or self.Tick.over and 1 or 0.6)
		kit:TextColor(self.Name, isNext and "text" or over and "text" or s.done and "faint" or "second")
	end
	stops[i] = b
	return b
end

local function buildStrip(root)
	strip = CreateFrame("Frame", nil, root)
	strip:SetPoint("BOTTOMLEFT", 1, 1)
	strip:SetPoint("BOTTOMRIGHT", -1, 1)
	strip:EnableMouse(true)
	strip.Back = kit:Fill(strip, "strip", "BACKGROUND", 0)
	strip.Back:SetAllPoints()
	strip.Line = kit:Line(strip, "TOP", "line")
	local view = CreateFrame("Frame", nil, strip)
	view:SetClipsChildren(true)
	view:SetPoint("TOPLEFT", 12, 0)
	strip.View = view
	strip.Rail = CreateFrame("Frame", nil, view)
	strip.Rail:SetHeight(10)
	strip.offset = 0
	strip:EnableMouseWheel(true)
	strip:SetScript("OnMouseWheel", function(_, delta) look:SlideStrip(strip.offset - delta * 90) end)
	-- without the column on the left the count, the time and a new run stand here
	local s = CreateFrame("Frame", nil, strip)
	s:SetPoint("TOPRIGHT", -8, 0)
	s:SetPoint("BOTTOMRIGHT", -8, 0)
	s:SetWidth(112)
	s.Line = kit:Line(s, "LEFT", "line", "BORDER", 12)
	s.Count = kit:Text(s, "bold", 15, "text")
	s.Time = kit:Text(s, "text", 11.5, "second")
	s.Again = icon(s, "i-again", L["New run"], function() acts().restart() end)
	s.Again:SetPoint("RIGHT", -2, 0)
	s.Hover = CreateFrame("Frame", nil, s)
	s.Hover:SetPoint("TOPLEFT", 6, -8)
	s.Hover:SetPoint("BOTTOMRIGHT", -34, 8)
	s.Hover:SetMouseMotionEnabled(true)
	s.Hover:SetScript("OnEnter", function(x) acts().lastRuns(x) end)
	s.Hover:SetScript("OnLeave", GameTooltip_Hide)
	strip.Side = s
end

local function buildTop(root)
	-- over the map: its own signs lie 40 above it
	top = CreateFrame("Frame", nil, root)
	top:SetHeight(TOP + HEAD + 6)
	top:SetFrameLevel(look.frame:GetFrameLevel() + 60)
	acts().drag(top, function() return look.frame end, function() acts().saveWindow() end)
	bar = CreateFrame("Frame", nil, top)
	bar:SetHeight(HEAD + 2)
	kit:Round(bar, 7, "glass", "line")
	bar.Close = icon(bar, "i-close", CLOSE or L["Close"], function() acts().close() end, 13)
	bar.Smaller = icon(bar, "i-mini", L["Small map"], function() acts().smaller() end)
	bar.Options = icon(bar, "i-options", L["Settings"], function(b) acts().options(b) end)
	-- without the column on the left: dungeon, route and editing
	top.Title = kit:Button(top, { text = "", role = "bold", size = 14, kind = "chip", height = HEAD, pad = 11, tip = L["Choose a dungeon"],
		onClick = function(b) acts().dungeons(b) end, anchor = "ANCHOR_BOTTOM" })
	top.Title.Arrow = kit:Image(top.Title, "i-down", "ARTWORK", 1, "second")
	top.Title.Arrow:SetSize(12, 12)
	top.Title.Arrow:SetPoint("RIGHT", -8, 0)
	bar.Edit = icon(bar, "i-edit", L["Edit"], function() acts().edit() end, 14)
	bar.Route = icon(bar, "i-route", L["Choose, copy, share or import routes"], function(b) acts().routes(b) end)
	-- a page over the map: back, its name, the two lists
	top.Back = kit:Button(top, { icon = "i-left", iconSize = 14, text = L["Back to the map"], size = 12.5, kind = "plain", height = HEAD, pad = 10,
		onClick = function() acts().map() end })
	top.Back:SetPoint("LEFT", top, "LEFT", 16, 0)
	top.Name = kit:Text(top, "title", 20, "text")
	top.Name:SetPoint("LEFT", top.Back, "RIGHT", 16, 0)
	top.Lists = {}
	for i, raids in ipairs({ false, true }) do
		local b = kit:Button(top, { text = raids and L["Raids"] or L["Dungeons"], size = 12.5, kind = "chip", height = HEAD, pad = 14, onClick = function()
			look.Gallery:Show_(raids)
			look:PaintLists()
		end })
		b.raids = raids
		top.Lists[i] = b
	end
	pill = CreateFrame("Frame", nil, root)
	pill:SetFrameLevel(look.frame:GetFrameLevel() + 40)
	pill:SetWidth(32)
	pill:EnableMouse(true)
	kit:Round(pill, 7, "glass", "line")
	look.Signs = {}
	for _, name in ipairs({ "status", "legend", "credit", "newMap", "switch" }) do
		local s = CreateFrame("Frame", nil, root)
		s:SetFrameLevel(look.frame:GetFrameLevel() + 40)
		kit:Round(s, 6, "glass", "line")
		look.Signs[name] = s
	end
end

function look:Build(root)
	ground = CreateFrame("Frame", nil, root)
	ground:SetAllPoints()
	ground:SetFrameLevel(self.frame:GetFrameLevel())
	kit:Shadow(ground, 20, 0.62)
	local fill = kit:Fill(ground, "ground", "BACKGROUND", -6)
	fill:SetAllPoints()
	buildHero(root)
	buildStrip(root)
	buildTop(root)
	for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		local line = kit:Line(top, side, "edge", "OVERLAY")
		line:ClearAllPoints()
		if side == "TOP" or side == "BOTTOM" then
			line:SetPoint(side .. "LEFT", root)
			line:SetPoint(side .. "RIGHT", root)
		else
			line:SetPoint("TOP" .. side, root)
			line:SetPoint("BOTTOM" .. side, root)
		end
	end
	self.Page = CreateFrame("Frame", nil, root)
	self.Page:SetPoint("TOPLEFT", 1, -1)
	self.Page:SetPoint("BOTTOMRIGHT", -1, 1)
	self.Page:SetFrameLevel(self.frame:GetFrameLevel() + 4)
	self.Page:EnableMouse(true)
	self.Gallery = DR.LookPages.Gallery(self, self.Page)
	self.Options = DR.LookPages.Options(self, self.Page)
	for _, p in ipairs({ self.Gallery, self.Options }) do
		p:SetPoint("TOPLEFT", 16, -56)
		p:SetPoint("BOTTOMRIGHT", -14, 16)
	end
	self.Options:SetPoint("BOTTOMRIGHT", -14, 58)
	local foot = CreateFrame("Frame", nil, self.Options)
	foot:SetPoint("TOPLEFT", self.Options, "BOTTOMLEFT", 0, -8)
	foot:SetPoint("BOTTOMRIGHT", self.Page, "BOTTOMRIGHT", -26, 10)
	kit:Line(foot, "TOP", "line")
	foot.Report = kit:Button(foot, { text = L["Report a problem or idea"], size = 12, kind = "plain", height = 26, onClick = function() DR:ShowReport() end })
	foot.Report:SetPoint("LEFT", 0, -3)
	foot.Reset = kit:Button(foot, { text = L["Reset window size and position"], size = 12, kind = "plain", height = 26, onClick = function() acts().resetWindow() end })
	foot.Reset:SetPoint("LEFT", foot.Report, "RIGHT", 8, 0)
	local one, two = DR.LookPages.About()
	foot.One = kit:Text(foot, "text", 11, "second", "RIGHT")
	foot.One:SetPoint("BOTTOMRIGHT", foot, "RIGHT", 0, -2)
	foot.One:SetText(one)
	foot.Two = kit:Text(foot, "text", 11, "faint", "RIGHT")
	foot.Two:SetPoint("TOPRIGHT", foot, "RIGHT", 0, -4)
	foot.Two:SetText(two)
	self.Foot = foot
end

-- Placing -------------------------------------------------------------------------------------------------------------------------

function look:Sizes(w, h, place, state)
	local route = state ~= nil and state.route ~= nil
	local editing = state ~= nil and state.editing
	local column = place == nil and (DR.db.showStops ~= false and w >= 700 and h >= 400 or editing or not route)
	-- in a low window the film and the tools for editing need its height
	local chain = (place == nil and not (editing and h < 480) or place == "guide" and h >= 400) and state ~= nil and #state.stops > 0
	return column and floor(DR.Clamp(w * 0.29, 236, 326)) or 0, chain and (h >= 430 and 84 or 66) or 0
end

function look:Layout(w, h, place)
	self.w, self.h, self.place = w, h, place
	local state = self.state
	local column, chain = self:Sizes(w, h, place, state)
	self.column, self.chain = column, chain
	local page = place == "dungeons" or place == "options"
	hero:SetShown(column > 0)
	strip:SetShown(chain > 0)
	strip:SetHeight(max(1, chain))
	strip.Line:SetShown(chain > 0)
	hero:SetSize(max(1, column), h - chain - 2)
	top:ClearAllPoints()
	top:SetPoint("TOPLEFT", 1 + column, -1)
	top:SetPoint("TOPRIGHT", -1, -1)
	local grip = self.frame.Grip
	grip:SetFrameLevel(self.frame:GetFrameLevel() + 70)
	grip:SetSize(14, 14)
	grip:ClearAllPoints()
	grip:SetPoint("BOTTOMRIGHT", -2, 2)
	local map = self.view.frame
	map:SetShown(place == nil)
	map:ClearAllPoints()
	map:SetPoint("TOPLEFT", self.frame, "TOPLEFT", column + 1, -1)
	map:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -1, chain + 1)
	self.view:SetInsets(10, TOP + HEAD + 8, 48, 10)
	self.Page:SetShown(page)
	self.Gallery:SetShown(place == "dungeons")
	self.Options:SetShown(place == "options")
	pill:SetShown(place == nil)
	if place ~= nil then
		for _, s in pairs(self.Signs) do s:Hide() end
	end
	top.Back:SetShown(page)
	top.Name:SetShown(page)
	top.Name:SetText(place == "options" and L["Settings"] or "")
	for _, b in ipairs(top.Lists) do b:SetShown(place == "dungeons") end
	top.Lists[1]:SetPoint("LEFT", top.Back, "RIGHT", 16, 0)
	top.Lists[2]:SetPoint("LEFT", top.Lists[1], "RIGHT", 6, 0)
	if place == "guide" and DR.GuidePage then DR.GuidePage:Place(14, 48, chain + 8, 105, 10) end
	if place == "dungeons" and self.opened ~= "dungeons" then
		self.Gallery:Open()
		self:PaintLists()
	elseif place == "dungeons" then
		self.Gallery:Fill()
	elseif place == "options" then
		self.Options:Fill()
	end
	self.opened = place
	self:LayoutBar()
	if state then self:Arrange(state) end
	self:PlaceTools(self.view)
end

function look:PaintLists()
	for _, b in ipairs(top.Lists) do
		b.on = b.raids == self.Gallery.raids
		b:Paint()
	end
end

-- The buttons at the right of the row over the map.
function look:LayoutBar()
	local bare = self.column == 0 and self.place == nil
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
		x = x - 28
	end
	bar:SetWidth(-x + 1)
	bar:ClearAllPoints()
	bar:SetPoint("TOPRIGHT", -9, -(TOP - 2))
	bar.Options.on = self.place == "options"
	bar.Options:Paint()
end

-- The column on the left for the run as it is.
function look:Arrange(s)
	if self.column > 0 then self:ArrangeHero(s) end
	if self.chain > 0 then self:ArrangeStrip(s) end
	self:ArrangeTop(s)
end

function look:ArrangeHero(s)
	local w, h = self.column, self.h - self.chain - 2
	local pad, inner = 16, self.column - 32
	local n = hero.Next
	-- what stands below the picture decides how high that is
	local noteLines = h >= 480 and 4 or h >= 420 and 3 or h >= 370 and 2 or 1
	local below = 12 + 28 + 16 + 30 + 64 + 10 + noteLines * 17.5 + 12 + 28 + 14 + 44
	local art = floor(DR.Clamp(h - below, 92, max(236, w * 0.85)))
	-- the times: as soon as there is a run, in the dungeon, or once one is on record
	local times = s.route ~= nil and not s.editing and not s.finished and (s.inside or s.begun or s.best ~= nil)
	local foot = times and 44 or 0
	hero.Art:SetSize(w, art)
	hero.Shade:SetHeight(floor(art * 0.86))
	local got = DR.DungeonArt(hero.Art, s.key, w, art, 1, 0.35)
	hero.Art:SetShown(got)
	hero.Shade:SetShown(got)

	hero.Title:ClearAllPoints()
	hero.Title:SetPoint("BOTTOMLEFT", hero, "TOPLEFT", pad, -art - 2)
	hero.Title.Label:SetWordWrap(false)
	kit:FitText(hero.Title.Label, "title", s.name, inner - 20, 25, 23, 21, 19, 17, 15)
	hero.Title.Label:SetWidth(0)
	if hero.Title.Label:GetStringWidth() > inner - 20 then hero.Title.Label:SetWidth(inner - 20) end
	hero.Title.Label:SetJustifyH("LEFT")
	hero.Title:Fit()
	hero.Title.Label:ClearAllPoints()
	hero.Title.Label:SetPoint("LEFT")
	hero.Title:SetWidth(min(inner, hero.Title.need + 20))
	hero.Level:ClearAllPoints()
	hero.Level:SetPoint("BOTTOMLEFT", hero.Title, "TOPLEFT", 0, -4)
	hero.Level.zone = not s.inside and s.zone or nil
	hero.Level:SetEnabled(hero.Level.zone ~= nil)
	local line = s.level and DR.LevelTinted(s, s.level) or ""
	if s.zone then line = line .. (line ~= "" and "  \194\183  " or "") .. s.zone end
	hero.Level:SetLabel(line)
	hero.Level.Label:ClearAllPoints()
	hero.Level.Label:SetPoint("LEFT")

	local y = -art - 12
	hero.Edit:ClearAllPoints()
	hero.Edit:SetPoint("TOPRIGHT", -pad, y)
	hero.Edit:SetShown(s.route ~= nil and not s.editing)
	hero.Route:ClearAllPoints()
	hero.Route:SetPoint("TOPLEFT", pad, y)
	hero.Route:SetWidth(inner - (hero.Edit:IsShown() and 34 or 0))
	hero.Route.Label:SetText(s.routeName)
	hero.Route.Icon:ClearAllPoints()
	hero.Route.Icon:SetPoint("LEFT", 9, 0)
	hero.Route.Label:ClearAllPoints()
	hero.Route.Label:SetPoint("LEFT", 30, 0)
	hero.Route.Label:SetPoint("RIGHT", -24, 0)
	hero.Route.Label:SetJustifyH("LEFT")
	y = y - 28 - 16

	local boss = not s.editing and s.nextStop or nil
	n:SetShown(boss ~= nil)
	n:ClearAllPoints()
	n:SetPoint("TOPLEFT", pad, y)
	n:SetSize(inner, h + y - foot)
	if boss then
		n.Caption:SetText(DR.Caps(L["Next boss"]))
		n.Count:SetText(s.done .. " / " .. s.total)
		n.Done:SetWidth(max(1, inner * s.done / max(1, s.total)))
		n.Done:SetShown(s.done > 0)
		local b = n.Boss
		b:SetStop(boss)
		-- the quests of this boss, then its note; without either the picture is larger
		local quests, count = DR.QuestText(boss)
		local all = (h + y - foot) - 30 - (9 + 10 + 28 + 12)
		local face = boss.note == "" and not quests and DR.Clamp(all, 56, 92) or 64
		local free = all - face
		local text = inner - face - 12
		b:SetHeight(face)
		b.Face:Resize(face)
		b.Face:Set(boss)
		b.Halo:SetSize(face * 1.55, face * 1.55)
		b.Quest:Set(boss.goals)
		kit:FitLines(b.Name, "bold", boss.name, text, 2, 18, 16, 14.5, 13)
		local where = boss.room or (not boss.here and DR:GetFloorName(boss.floor)) or ""
		b.Room:SetText(where)
		b.Room:SetWidth(text)
		local nameHigh = b.Name:GetStringHeight()
		local high = nameHigh + (where ~= "" and 17 or 0)
		b.Name:ClearAllPoints()
		b.Room:ClearAllPoints()
		b.Name:SetPoint("TOPLEFT", face + 12, -(face - high) / 2)
		b.Room:SetPoint("TOPLEFT", face + 12, -(face - high) / 2 - nameHigh - 3)
		b:Paint()
		local by = -30 - face - 10
		n.Quest:SetShown(quests ~= nil and free >= 14)
		n.QuestIcon:SetShown(n.Quest:IsShown())
		if n.Quest:IsShown() then
			n.Quest:SetText(quests)
			n.Quest:SetWidth(inner - 16)
			n.Quest:SetMaxLines(min(count, 2))
			n.Quest:ClearAllPoints()
			n.Quest:SetPoint("TOPLEFT", 16, by)
			local used = n.Quest:GetStringHeight() + 7
			by, free = by - used, free - used
		end
		n.Note:SetWidth(inner)
		n.Note:SetText(boss.note)
		n.Note:SetMaxLines(max(1, floor((free + 3) / 17.5)))
		n.Note:ClearAllPoints()
		n.Note:SetPoint("TOPLEFT", 0, by)
		n.Note:SetShown(boss.note ~= "" and free >= 14)
		if n.Note:IsShown() then by = by - n.Note:GetStringHeight() - 4 end
		by = by - 6
		for _, x in ipairs({ n.Tick, n.Guide, n.Find }) do
			x.index = boss.index
			x:ClearAllPoints()
		end
		n.Tick:SetPoint("TOPLEFT", 0, by)
		n.Tick:Fit()
		n.Guide:SetShown(boss.guide)
		n.Guide:SetPoint("LEFT", n.Tick, "RIGHT", 6, 0)
		n.Guide:Fit()
		n.Find:SetPoint("LEFT", boss.guide and n.Guide or n.Tick, "RIGHT", 6, 0)
		n.Find:SetShown((boss.guide and n.Guide.need + 6 or 0) + n.Tick.need + 34 <= inner)
	end

	-- without a next boss: a word, and what can be done
	local say = not s.route and L["No route for this dungeon yet. Create one or import a route text."] or #s.stops == 0 and L["This route has no stops yet."] or nil
	if s.editing then say = nil end
	self:ArrangeEnd(s, pad, y, inner, h + y - foot)
	hero.Say:SetShown(say ~= nil)
	hero.New:SetShown(not s.route)
	hero.Import:SetShown(not s.route)
	if say then
		hero.Say:SetText(say)
		hero.Say:ClearAllPoints()
		hero.Say:SetPoint("TOPLEFT", pad, y)
		hero.Say:SetWidth(inner)
		hero.New:ClearAllPoints()
		hero.New:SetPoint("TOPLEFT", pad, y - hero.Say:GetStringHeight() - 12)
		hero.Import:ClearAllPoints()
		hero.Import:SetPoint("LEFT", hero.New, "RIGHT", 6, 0)
	end
	hero.Tools:SetShown(s.editing)
	if s.editing then
		hero.Tools:ClearAllPoints()
		hero.Tools:SetPoint("TOPLEFT", pad, y)
		hero.Tools:Place(inner, h + y - 10)
	end
	local t = hero.Times
	t:ClearAllPoints()
	t:SetPoint("BOTTOMLEFT")
	t:SetPoint("BOTTOMRIGHT", -1, 0)
	t:SetShown(times)
	t.Again:SetShown(s.begun)
end

function look:ArrangeEnd(s, x, y, w, room)
	local e = hero.End
	e:SetShown(s.finished and not s.editing)
	if not e:IsShown() then return end
	e:ClearAllPoints()
	e:SetPoint("TOPLEFT", x, y)
	e:SetSize(w, max(1, room))
	e.Title:SetText(s.done < s.total and L["Last boss down"] or L["All bosses down"])
	e.Title:SetWidth(w - 74)
	e.Time:SetText(s.done .. " / " .. s.total .. (s.time and "  \194\183  " .. s.time or ""))
	local high = e.Title:GetStringHeight() + 18
	e.Title:ClearAllPoints()
	e.Title:SetPoint("TOPLEFT", 74, -(62 - high) / 2)
	e.Time:ClearAllPoints()
	e.Time:SetPoint("TOPLEFT", 74, -(62 - high) / 2 - high + 14)
	-- the runs on record, as many as there is room for; the best in the dungeon's colour
	local runs = DR.db.runs[s.key] or {}
	local fits = floor((room - 120 - 20) / 19)
	e.Caption:SetText(DR.Caps(L["Last runs"]))
	e.Caption:SetShown(#runs > 0 and fits > 0)
	for i = 1, max(#runs, #e.Runs) do
		local row, run = e.Runs[i], runs[i]
		if run and i <= fits then
			if not row then
				row = { Day = kit:Text(e, "text", 12, "second"), Time = kit:Text(e, "strong", 12, "text", "RIGHT") }
				row.Day:SetPoint("TOPLEFT", 0, -120 - i * 19)
				row.Day:SetWordWrap(false)
				row.Time:SetPoint("TOPRIGHT", 0, -120 - i * 19)
				e.Runs[i] = row
			end
			row.Day:SetText(date("%Y-%m-%d", run.date) .. "   " .. (run.route or ""))
			row.Day:SetWidth(w - 60)
			row.Time:SetText(DR.FormatDuration(run.time))
			kit:TextColor(row.Time, run.time == DR.db.best[s.key] and "accent" or "text")
		end
		if row then
			row.Day:SetShown(run ~= nil and i <= fits)
			row.Time:SetShown(run ~= nil and i <= fits)
		end
	end
end

function look:SlideStrip(to)
	local room = strip.View:GetWidth()
	strip.offset = DR.Clamp(to, 0, max(0, (strip.long or 0) - room))
	strip.Rail:ClearAllPoints()
	strip.Rail:SetPoint("TOPLEFT", strip.lead - strip.offset, 0)
	for i = 1, strip.count or 0 do -- out of view they hide: what is only cut off may still take a click
		local x = strip.lead - strip.offset + (i - 1) * strip.slot
		stops[i]:SetShown(x + strip.slot > 0 and x < room)
	end
end

function look:ArrangeStrip(s)
	local side = self.column == 0
	self.reading = nil -- the boss whose guide is open
	local open = self.place == "guide" and DR.GuidePage and DR.GuidePage:Guide()
	for i, stop in ipairs(open and s.route.stops or {}) do
		if DR.Guide:KeyOf(stop) == open.key then self.reading = i end
	end
	strip.Side:SetShown(side)
	local room = self.w - 2 - 24 - (side and 116 or 0)
	strip.View:SetSize(room, self.chain)
	local n = #s.stops
	local slot = DR.Clamp(floor(room / n), 42, 138)
	local small = self.chain < 80
	local size = small and 34 or slot >= 60 and 42 or 36
	local names = slot >= 80
	-- where one name is too long for its place, all of them get a second line
	local two = false
	for i, stop in ipairs(s.stops) do
		local b = stops[i] or makeStop(i)
		b.pictured = b.Face:Set(stop) -- without a picture the number stands in its circle
		local number = stop.kind == "boss" and b.pictured and stop.label or ""
		b.Name:SetWidth(0)
		kit:SetFont(b.Name, "strong", 11)
		b.Name:SetText(names and (number ~= "" and number .. "  " or "") .. stop.name or number)
		two = two or names and not small and b.Name:GetStringWidth() > slot - 8
	end
	local middle = names and (small and 23 or two and 27 or 32) or (small and 26 or 34)
	strip.count, strip.slot = n, slot
	strip.long, strip.lead = slot * n, max(0, floor((room - slot * n) / 2))
	strip.Rail:SetSize(max(1, slot * n), self.chain)
	for i, stop in ipairs(s.stops) do
		local b = stops[i]
		b:SetStop(stop)
		local isNext = stop.next and not stop.done
		local d = isNext and size + 6 or stop.kind == "boss" and size or size - 6
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", (i - 1) * slot, 0)
		b:SetSize(slot, self.chain)
		b.Face:ClearAllPoints()
		b.Face:SetPoint("CENTER", b, "TOP", 0, -middle)
		b.Face:Resize(d)
		b.Face:Set(stop)
		b.Halo:SetSize(d * 1.6, d * 1.6)
		b.Quest:Set(stop.goals)
		local sign = stop.kind == "rare" and "i-star" or stop.kind == "optional" and "i-plus" or nil
		b.Kind:SetShown(sign ~= nil and stop.face ~= nil)
		b.Sign:SetShown(sign ~= nil and stop.face ~= nil)
		if sign then
			b.Sign:SetTexture("Interface\\AddOns\\ForeverDungeonRoutes\\media\\look\\" .. sign, "CLAMP", "CLAMP", "TRILINEAR")
			kit:Tint(b.Sign, c[stop.kind])
		end
		b.Name:ClearAllPoints()
		b.Name:SetPoint("TOP", b, "TOP", 0, -middle - floor(size / 2) - (two and 5 or 7))
		b.Name:SetWordWrap(two)
		if two then
			if not kit:FitLines(b.Name, "strong", b.Name:GetText(), slot - 6, 2, 11, 10.5, 10) then b.Name:SetWordWrap(false) end
		elseif names then
			b.Name:SetWidth(slot - 8)
		end
		-- the way on to the next stop, bright as far as the run has come
		local after = s.stops[i + 1]
		b.Way:SetShown(after ~= nil)
		if after then
			local nd = after.next and not after.done and size + 6 or after.kind == "boss" and size or size - 6
			b.Way:ClearAllPoints()
			local apart = slot >= 70 and 5 or 2
			b.Way:SetPoint("LEFT", b, "TOP", d / 2 + apart, -middle)
			b.Way:SetWidth(max(3, slot - d / 2 - nd / 2 - 2 * apart))
			kit:Recolor(b.Way, stop.done and (after.done or after.next) and "accent" or "edge", stop.done and (after.done or after.next) and 0.8 or nil)
		end
		b:Show()
		b:Paint()
	end
	for i = n + 1, #stops do stops[i]:Hide() end
	-- the next boss in view
	local at = self.reading or s.nextIndex or 1
	self:SlideStrip(strip.long > room and (at - 0.5) * slot - room / 2 or 0)
	if side then
		local x = strip.Side
		x.Again:SetShown(s.begun)
		x.Count:SetText(s.done .. "/" .. s.total)
		x.Count:ClearAllPoints()
		local timed = (s.time or s.best) ~= nil
		x.Count:SetPoint(timed and "BOTTOMLEFT" or "LEFT", x, "LEFT", 14, 0)
		x.Time:ClearAllPoints()
		x.Time:SetPoint("TOPLEFT", x, "LEFT", 14, -3)
	end
end

-- The row over the map: the levels (or the dungeon first, without the column), the switch between the maps, the room's name.
function look:ArrangeTop(s)
	local bare = self.column == 0 and self.place == nil
	top.Title:SetShown(bare)
	local x = 10
	if bare then
		top.Title:ClearAllPoints()
		top.Title:SetPoint("TOPLEFT", x, -TOP + 1)
		top.Title.Label:SetWidth(0) -- measured without the width it had before
		top.Title:SetLabel(s.name)
		top.Title.Label:ClearAllPoints()
		top.Title.Label:SetPoint("LEFT", 11, 0)
		local wide = min(top.Title.need + 14, max(110, self.w - 8 * 28 - 110))
		top.Title:SetWidth(wide)
		top.Title.Label:SetWidth(wide - 11 - 24)
		top.Title.Label:SetJustifyH("LEFT")
		x = x + wide + 6
	end
	local several = #s.floors > 1 and self.place == nil
	local room = self.w - self.column - x - bar:GetWidth() - 24
	-- the shown level with its name, the others by number; where even that is too long, the numbers alone
	for try = 1, 2 do
		local at = x
		for i = 1, max(#s.floors, #chips) do
			local b, f = chips[i], s.floors[i]
			if several and f then
				if not b then
					b = kit:Button(top, { text = "", size = 12, kind = "chip", height = HEAD, pad = 10, anchor = "ANCHOR_BOTTOM",
						tip = function(y) return y.name end, onClick = function(y) acts().floor(y.floor) end })
					chips[i] = b
				end
				b.on, b.floor, b.name = f.id == s.floor, f.id, i .. ". " .. f.name
				b:SetLabel(b.on and try == 1 and #s.floors > 1 and i .. "   " .. f.name or tostring(i))
				b:SetWidth(max(HEAD, b.need))
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", at, -TOP + 1)
				b:Show()
				b:Paint()
				at = at + b:GetWidth() + 4
			elseif b then
				b:Hide()
			end
		end
		if not several or at - x <= room or try == 2 then
			self.chipsEnd = several and at + 2 or x
			break
		end
	end
end

-- The map's own signs and buttons -----------------------------------------------------------------------------------------------

local function around(sign, text, padX, padY)
	sign:ClearAllPoints()
	sign:SetPoint("TOPLEFT", text, "TOPLEFT", -padX, padY)
	sign:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", padX, -padY)
	sign:Show()
end

function look:PlaceTools(view)
	if not self.w or not pill then return end
	local mini = not self:HasMap()
	local signs = self.Signs
	for _, name in ipairs({ "status", "legend", "credit", "newMap" }) do
		view[name .. "Back"]:SetColorTexture(0, 0, 0, 0)
		kit:SetFont(view[name], "text", mini and 11 or 12)
		view[name]:SetShadowColor(0, 0, 0, 0)
		kit:TextColor(view[name], name == "newMap" and "accent" or name == "legend" and { 0.55, 0.80, 1 } or "text")
		signs[name]:Hide()
	end
	signs.switch:Hide()
	local parent = mini and self.MiniRoot or self.Root
	if not parent then return end
	for _, s in pairs(signs) do
		if s:GetParent() ~= parent then s:SetParent(parent) end
		s:SetFrameLevel(view.frame:GetFrameLevel() + 39)
	end
	if pill:GetParent() ~= parent then pill:SetParent(parent) end
	pill:SetFrameLevel(view.frame:GetFrameLevel() + 39)
	if not mini and self.place ~= nil then
		pill:Hide()
		return
	end
	local w = view.frame:GetWidth() or 0
	pill:ClearAllPoints()
	if mini then
		-- in the head of the small map, so that they do not lie on it
		local m = self.MiniRoot
		local n = self:EachTool(view, function(b, i)
			b:SetSize(20, 20)
			b:SetPoint("RIGHT", m.Larger, "LEFT", -5 - (i - 1) * 21, 0)
		end, m.Head)
		m.tools = n * 21 + (n > 0 and 8 or 0)
		m.Rule:SetShown(n > 0)
		pill:Hide()
		self:FitMiniTitle()
	else
		local n = self:EachTool(view, function(b, i)
			b:SetSize(28, 28)
			b:SetPoint("TOP", pill, "TOP", 0, -2 - (i - 1) * 29)
		end)
		pill:SetSize(32, max(1, n * 29 + 3))
		pill:SetPoint("BOTTOMRIGHT", view.frame, "BOTTOMRIGHT", -9, 10)
		pill:SetShown(n > 0)
	end
	-- the switch between the maps and the room's name go on in the row of the levels
	local x, y = mini and 6 or self.chipsEnd or 10, mini and -6 or -TOP + 1
	local high = mini and 20 or HEAD
	local right = mini and w - 6 or w - bar:GetWidth() - 20
	local inFoot = mini and self.MiniRoot.Foot:IsShown()
	local wide = 0
	DR.MoveTool(view.artSwitch, inFoot and self.MiniRoot.Foot or view.frame, view.frame:GetFrameLevel() + 41)
	signs.switch:SetFrameLevel(view.frame:GetFrameLevel() + 40)
	if view.artSwitch:IsShown() then
		wide = self:SizeSwitch(view, high - 4, mini and 7 or 10)
		view.artSwitch:ClearAllPoints()
		if inFoot then
			view.artSwitch:SetPoint("RIGHT", self.MiniRoot.Foot, "RIGHT", -22, 0)
			signs.switch:ClearAllPoints()
			signs.switch:SetPoint("CENTER", view.artSwitch)
			signs.switch:SetSize(wide + 4, high)
			signs.switch:Show()
			self.MiniRoot.switch = wide + 12
		end
	end
	if mini then self:FitMiniFoot(inFoot) end
	if view.artSwitch:IsShown() and not inFoot then
		if not mini and x + wide + 4 > right then x, y = 10, -TOP - HEAD - 5 end
		view.artSwitch:SetPoint("TOPLEFT", view.frame, "TOPLEFT", x + 2, y - 2)
		signs.switch:ClearAllPoints()
		signs.switch:SetPoint("TOPLEFT", view.frame, "TOPLEFT", x, y)
		signs.switch:SetSize(wide + 4, high)
		signs.switch:Show()
		x = x + wide + 4 + 6
	end
	local below = y - high - 6
	local credit = view.credit
	credit:ClearAllPoints()
	credit:SetWidth(0)
	local creditWide = credit:IsShown() and credit:GetStringWidth() + 18 or 0
	local status = view.status
	status:ClearAllPoints()
	status:SetWidth(0)
	if mini then
		if credit:IsShown() then
			credit:SetPoint("TOPRIGHT", view.frame, "TOPRIGHT", -13, -11)
			if x + creditWide > w - 6 then credit:SetPoint("TOPRIGHT", view.frame, "TOPRIGHT", -13, below - 5) end
		end
		status:SetPoint("BOTTOMLEFT", view.frame, "BOTTOMLEFT", 13, 12)
		local free = w - 13 - 14
		if free > 20 and status:GetStringWidth() > free then status:SetWidth(free) end
	else
		local free = right - x
		local statusWide = status:IsShown() and status:GetStringWidth() + 18 or 0
		if credit:IsShown() then
			if x + statusWide + 6 + creditWide <= right then
				credit:SetPoint("RIGHT", view.frame, "TOPLEFT", right - 9, y - high / 2)
			else
				credit:SetPoint("TOPRIGHT", view.frame, "TOPRIGHT", -19, -TOP - HEAD - 11)
			end
		end
		if statusWide > free and free < 90 then
			status:SetPoint("TOPLEFT", view.frame, "TOPLEFT", 19, below - 6)
			below = below - high - 4
		else
			status:SetPoint("LEFT", view.frame, "TOPLEFT", x + 9, y - high / 2)
			if statusWide > free then status:SetWidth(free - 18) end
		end
	end
	if status:IsShown() then around(signs.status, status, 9, mini and 5 or 7) end
	if credit:IsShown() then around(signs.credit, credit, 9, mini and 5 or 7) end
	local legend = view.legend
	legend:ClearAllPoints()
	if mini then
		legend:SetPoint("BOTTOMLEFT", view.frame, "BOTTOMLEFT", 13, status:IsShown() and 38 or 13)
	else
		legend:SetPoint("TOPLEFT", view.frame, "TOPLEFT", 19, below - 7)
	end
	if legend:IsShown() then around(signs.legend, legend, 9, 7) end
	view.newMap:ClearAllPoints()
	view.newMap:SetPoint("TOPLEFT", view.frame, "TOPLEFT", 24, below - 8)
	view.newMap:SetPoint("TOPRIGHT", view.frame, "TOPRIGHT", mini and -24 or -64, below - 8)
	if view.newMap:IsShown() then around(signs.newMap, view.newMap, 9, 7) end
end

-- What takes its colour from the dungeon.
function look:Retint()
	if self.tinted == c.accent then return end
	self.tinted = c.accent
	kit:TextColor(hero.Next.Caption, "accent")
	kit:Recolor(hero.Next.Done, "accent")
	kit:Tint(hero.Next.Boss.Face.Ring, "accent")
	for _, b in ipairs({ hero.Next.Tick, hero.New, hero.End.Again, hero.Tools.Done, bar.Options, top.Lists[1], top.Lists[2] }) do b:Paint() end
	for _, head in ipairs(self.Options.heads) do kit:TextColor(head.Label, "accent") end
end

-- Drawing the run -----------------------------------------------------------------------------------------------------------------

function look:Refresh(s)
	local art = DR.LoadingScreens[s.key]
	c.accent = art and art.color or { 0.96, 0.67, 0.33 }
	self:Retint()
	if self:HasMap() then
		local column, chain = self:Sizes(self.w or self.frame:GetWidth(), self.h or self.frame:GetHeight(), s.page, s)
		if column ~= self.column or chain ~= self.chain or s.page ~= self.place then
			return self:Layout(self.frame:GetWidth(), self.frame:GetHeight(), s.page)
		end
	end
	if not self.w then return end
	if self.place == "dungeons" then self.Gallery:Fill() end
	if self.place == "options" then self.Options:Fill() end
	self:Arrange(s)
	self:Time(s)
	if self:HasMap() then self:PlaceTools(self.view) end
end

function look:Time(s)
	local t = hero.Times
	t.Now:SetText(s.time or s.inside and "0:00" or "")
	kit:TextColor(t.Now, s.time and "text" or "faint")
	t.Best:SetText(s.best and L["Best %s"]:format(s.best) or "")
	t.Now:ClearAllPoints()
	t.Best:ClearAllPoints()
	t.Now:SetPoint("LEFT", 16, 0)
	if t.Now:GetText() ~= "" then
		t.Best:SetPoint("LEFT", t.Now, "RIGHT", 10, -2)
	else
		t.Best:SetPoint("LEFT", 16, 0)
	end
	strip.Side.Time:SetText(s.time or s.best and L["Best %s"]:format(s.best) or "")
end

function look:Hover(index)
	for _, b in ipairs(stops) do
		if b:IsShown() and b.marked ~= (b.index == index) then
			b.marked = b.index == index
			b:Paint()
		end
	end
end

-- The cards of the dungeon choice ----------------------------------------------------------------------------------------------------

look.card = {
	width = 222, gap = 12, rightRoom = 12, part = 1, at = 0.4,
	height = function(w) return floor(w * 0.56) end,
	Build = function(card)
		card.Back = kit:Fill(card, { 0.075, 0.092, 0.115 }, "BACKGROUND", 0)
		card.Back:SetAllPoints()
		card.Art:SetAllPoints()
		card.Shade = kit:Image(card, "scrim-bottom", "BACKGROUND", 2, { 0.02, 0.027, 0.038 })
		card.Shade:SetPoint("BOTTOMLEFT")
		card.Shade:SetPoint("BOTTOMRIGHT")
		card.Lines = {}
		for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do card.Lines[i] = kit:Line(card, side, "edge", "ARTWORK", 0, 3) end
		card.Name = kit:Text(card, "bold", 15, "text")
		card.Name:SetWordWrap(false)
		card.Sub = kit:Text(card, "text", 11.5, "second")
		card.Sub:SetWordWrap(false)
		card.Best = kit:Text(card, "text", 11.5, "second", "RIGHT")
		card.Best:SetPoint("BOTTOMRIGHT", -10, 10)
		card.Track = kit:Fill(card, { 1, 1, 1, 0.13 }, "ARTWORK", 1)
		card.Track:SetPoint("BOTTOMLEFT", 1, 1)
		card.Track:SetPoint("BOTTOMRIGHT", -1, 1)
		card.Track:SetHeight(3)
		card.Done = kit:Fill(card, "accent", "ARTWORK", 2)
		card.Done:SetPoint("BOTTOMLEFT", 1, 1)
		card.Done:SetHeight(3)
		card.Here = CreateFrame("Frame", nil, card)
		card.Here:SetHeight(18)
		card.Here:SetPoint("TOPLEFT", 8, -8)
		card.Here.Ground = kit:Slices(card.Here, "round", 5, "BACKGROUND", 1)
		card.Here.Text = kit:Text(card.Here, "bold", 10.5, "onAccent", "CENTER")
		card.Here.Text:SetPoint("CENTER")
		card.Count = CreateFrame("Frame", nil, card)
		card.Count:SetHeight(18)
		card.Count:SetPoint("TOPRIGHT", -8, -8)
		card.Count.Ground = kit:Slices(card.Count, "round", 5, "BACKGROUND", 1, { 0.02, 0.027, 0.038, 0.82 })
		card.Count.Text = kit:Text(card.Count, "bold", 11, "text", "CENTER")
		card.Count.Text:SetPoint("CENTER")
	end,
	Place = function(card, w, h)
		card.artW, card.artH = w, h
		card.Shade:SetHeight(floor(h * 0.78))
		card.Name:ClearAllPoints()
		card.Name:SetPoint("BOTTOMLEFT", 10, 26)
		card.Sub:ClearAllPoints()
		card.Sub:SetPoint("BOTTOMLEFT", 10, 10)
	end,
	Paint = function(card)
		local s, w = card.info, card.w
		local art = DR.LoadingScreens[s.key]
		local a = art and art.color or c.accent
		kit:FitText(card.Name, "bold", s.name, w - 20, 15, 14, 13, 12)
		card.Name:SetWidth(w - 20)
		local line = s.range and (s.levelColor and "|cff" .. s.levelColor .. s.level .. "|r" or s.level) or ""
		if s.zone then line = line .. "  \194\183  " .. s.zone end
		card.Best:SetText(s.best or "")
		card.Sub:SetText(line)
		card.Sub:SetWidth(w - 20 - (s.best and card.Best:GetStringWidth() + 8 or 0))
		local begun = s.done > 0
		card.Track:SetShown(begun)
		card.Done:SetShown(begun)
		card.Done:SetWidth(max(1, (w - 2) * s.done / max(1, s.total)))
		card.Done:SetColorTexture(a[1], a[2], a[3], 1)
		card.Count:SetShown(begun)
		card.Count.Text:SetText(s.done .. "/" .. s.total)
		card.Count:SetWidth(card.Count.Text:GetStringWidth() + 14)
		card.Here:SetShown(s.here)
		if s.here then
			card.Here.Text:SetText(DR.Caps((L["(you are here)"]:gsub("[()]", ""))))
			card.Here:SetWidth(card.Here.Text:GetStringWidth() + 14)
			card.Here.Ground:SetColor(a)
		end
		for _, line_ in ipairs(card.Lines) do
			if card.current then
				line_:SetColorTexture(a[1], a[2], a[3], 1)
			else
				line_:SetColorTexture(1, 1, 1, card.over and 0.6 or 0.12)
			end
		end
		card.Art:SetVertexColor(1, 1, 1, 1)
		local k = card.over and 1 or 0.86
		card.Art:SetVertexColor(k, k, k, 1)
		kit:TextColor(card.Name, "text")
	end,
}

-- The rows of the settings -------------------------------------------------------------------------------------------------------------

look.option = {
	height = 31, toggle = 36, top = 8, size = 12.5, head = 28, gap = 36, groupGap = 18, columnMin = 320, upper = true,
	chipHeight = 21, chipSize = 11.5, chipPad = 9, chipGap = 3, chipTop = 5,
	BuildHead = function(head)
		head.Label = kit:Text(head, "bold", 11.5, "accent")
		head.Label:SetPoint("BOTTOMLEFT", 0, 8)
		kit:Line(head, "BOTTOM", "edge")
	end,
	Build = function(row)
		row.Line = kit:Line(row, "BOTTOM", "line")
		row.Track = CreateFrame("Frame", nil, row)
		row.Track:SetSize(30, 16)
		row.Track:SetPoint("RIGHT", 0, 0)
		row.Track.Ground = kit:Slices(row.Track, "round", 8, "BACKGROUND", 1)
		row.Knob = kit:Image(row.Track, MEDIA .. "circle", "ARTWORK", 1)
		row.Knob:SetSize(12, 12)
	end,
	Paint = function(row)
		local toggle = row.choices == nil
		row.Track:SetShown(toggle)
		row.Line:SetShown(not row.last)
		kit:TextColor(row.Label, (row.over and toggle or row.on) and "text" or toggle and "second" or "text")
		if toggle then
			row.Track.Ground:SetColor(row.on and c.accent or row.over and { 1, 1, 1, 0.24 } or { 1, 1, 1, 0.15 })
			row.Knob:ClearAllPoints()
			row.Knob:SetPoint(row.on and "RIGHT" or "LEFT", row.on and -2 or 2, 0)
			kit:Tint(row.Knob, row.on and "onAccent" or "second")
		end
	end,
	BuildChip = function(chip)
		chip.Ground = kit:Slices(chip, "round", 5, "BACKGROUND", 1)
	end,
	PaintChip = function(chip)
		local a = c.accent
		chip.Ground:SetColor(chip.on and { a[1], a[2], a[3], 1 } or chip.over and c.over or c.field)
		kit:TextColor(chip.Label, chip.on and "onAccent" or chip.over and "text" or "second")
	end,
}

-- The small map ---------------------------------------------------------------------------------------------------------------------------

function look:BuildMini(mini)
	local m = CreateFrame("Frame", nil, mini)
	m:SetAllPoints()
	self.MiniRoot = m
	local head = CreateFrame("Frame", nil, m)
	head:SetPoint("TOPLEFT", 1, -1)
	head:SetPoint("TOPRIGHT", -1, -1)
	head:SetHeight(24)
	head:SetFrameLevel(mini:GetFrameLevel() + 3)
	acts().drag(head, function() return mini end, function() mini.Save() end)
	m.Head = head
	m.Mark = kit:Fill(head, "accent", "ARTWORK", 1)
	m.Mark:SetPoint("TOPLEFT")
	m.Mark:SetPoint("BOTTOMLEFT")
	m.Mark:SetWidth(3)
	m.Title = kit:Text(head, "bold", 12.5, "text")
	m.Title:SetPoint("LEFT", 11, 0)
	m.Title:SetWordWrap(false)
	m.Level = kit:Text(head, "text", 11.5, "second")
	m.Level:SetWordWrap(false)
	local function small(art, tip, onClick)
		return kit:Button(head, { icon = art, iconSize = 12, kind = "bare", box = 20, tip = tip, onClick = onClick, anchor = "ANCHOR_BOTTOM" })
	end
	m.Close = small("i-close", CLOSE or L["Close"], function() acts().closeMini() end)
	m.Close:SetPoint("RIGHT", -3, 0)
	m.Larger = small("i-fit", L["Larger map"], function() acts().larger() end)
	m.Larger:SetPoint("RIGHT", m.Close, "LEFT", -1, 0)
	m.Rule = kit:Fill(head, "edge", "ARTWORK", 1)
	m.Rule:SetHeight(12)
	kit.Thin(m.Rule, true)
	m.Rule:SetPoint("RIGHT", m.Larger, "LEFT", -2, 0)
	m.tools, m.switch = 0, 0
	-- the next boss at the foot
	local foot = kit:StopButton(m, "ANCHOR_LEFT")
	foot:SetPoint("BOTTOMLEFT", 1, 1)
	foot:SetPoint("BOTTOMRIGHT", -1, 1)
	foot:SetHeight(34)
	foot:SetFrameLevel(mini:GetFrameLevel() + 3)
	m.Foot = foot
	foot.Face = kit:Portrait(foot, 26)
	foot.Face:SetPoint("LEFT", 6, 0)
	foot.Face.Ring = kit:Image(foot.Face, "ring-mid", "OVERLAY", 1, "accent")
	foot.Face.Ring:SetAllPoints()
	foot.Name = kit:Text(foot, "bold", 12.5, "text")
	foot.Name:SetWordWrap(false)
	foot.Room = kit:Text(foot, "text", 11, "second")
	foot.Room:SetWordWrap(false)
	foot.Count = kit:Text(foot, "strong", 12, "second", "RIGHT")
	foot.Paint = function(x) kit:TextColor(x.Name, x.over and "accent" or "text") end
	return m
end

function look:LayoutMini(mini, map)
	local m = self.MiniRoot
	if not m then return end
	local foot = self.state ~= nil and self.state.nextStop ~= nil and mini:GetHeight() >= 190
	m.Foot:SetShown(foot)
	map:ClearAllPoints()
	map:SetPoint("TOPLEFT", mini, "TOPLEFT", 1, -25)
	map:SetPoint("BOTTOMRIGHT", mini, "BOTTOMRIGHT", -1, foot and 35 or 1)
	mini.Grip:ClearAllPoints()
	mini.Grip:SetPoint("BOTTOMRIGHT", -1, 1)
end

-- The head of the small map: the dungeon and, where there is room beside the buttons, its level.
function look:FitMiniTitle()
	local m = self.MiniRoot
	if not m or not m.name then return end
	local wide = (m:GetWidth() or 0) - 11 - 48 - m.tools
	m.Title:SetText(m.name)
	m.Title:SetWidth(0)
	local level = m.level
	if m.Title:GetStringWidth() > wide then
		m.Title:SetWidth(max(1, wide))
		level = ""
	end
	m.Level:ClearAllPoints()
	m.Level:SetPoint("LEFT", m.Title, "RIGHT", 9, 0)
	self:FitLevel(m.Level, level, wide - m.Title:GetStringWidth() - 14)
end

-- Its foot: the next boss, the count, the switch between the maps where it is shown.
function look:FitMiniFoot(switch)
	local m = self.MiniRoot
	if not switch then m.switch = 0 end
	local foot = m.Foot
	foot.Count:ClearAllPoints()
	foot.Count:SetPoint("RIGHT", -20 - m.switch, 0)
	local room = (m:GetWidth() or 0) - 40 - 26 - foot.Count:GetStringWidth() - m.switch - 6
	foot.Name:SetWidth(max(1, room))
	foot.Room:SetWidth(max(1, room))
end

function look:RefreshMini(s, m)
	if not m then return end
	kit:Recolor(m.Mark, "accent")
	m.name, m.level = s.name, #s.floors > 1 and s.floorIndex .. "/" .. #s.floors .. "  " .. s.floors[s.floorIndex].name or ""
	self:FitMiniTitle()
	local stop, foot = s.nextStop, m.Foot
	if stop then
		foot:SetStop(stop)
		foot.Face:Set(stop)
		kit:Tint(foot.Face.Ring, "accent")
		foot.Count:SetText(s.done .. "/" .. s.total)
		local where = stop.room or not stop.here and DR:GetFloorName(stop.floor) or ""
		foot.Room:SetText(where)
		foot.Name:SetText(stop.name)
		foot.Name:ClearAllPoints()
		foot.Room:ClearAllPoints()
		foot.Name:SetPoint("LEFT", 40, where ~= "" and 7 or 0)
		foot.Room:SetPoint("LEFT", 40, -7)
		self:FitMiniFoot(m.switch > 0)
		foot:Paint()
	end
	if not self:HasMap() then
		self:LayoutMini(m:GetParent(), self.view.frame)
	end
end

-- The small display ------------------------------------------------------------------------------------------------------------------------

function look:BuildTracker(t)
	local m = CreateFrame("Frame", nil, t)
	m:SetAllPoints()
	m:SetFrameLevel(t:GetFrameLevel())
	kit:Shadow(m, 10, 0.5)
	kit:Round(m, 8, "glass", "line")
	m.Face = kit:Portrait(m, 36)
	m.Face:SetPoint("LEFT", 9, 1)
	m.Face.Ring = kit:Image(m.Face, "ring-mid", "OVERLAY", 1, "accent")
	m.Face.Ring:SetAllPoints()
	m.Name = kit:Text(m, "bold", 13.5, "text")
	m.Name:SetWordWrap(false)
	m.Room = kit:Text(m, "text", 11.5, "second")
	m.Room:SetWordWrap(false)
	m.Count = kit:Text(m, "strong", 12, "second", "RIGHT")
	m.Count:SetPoint("TOPRIGHT", -12, -10)
	m.Time = kit:Text(m, "text", 11.5, "second", "RIGHT")
	m.Time:SetPoint("BOTTOMRIGHT", -12, 12)
	m.Track = kit:Fill(m, "line", "ARTWORK", 1)
	m.Track:SetPoint("BOTTOMLEFT", 8, 1)
	m.Track:SetPoint("BOTTOMRIGHT", -8, 1)
	m.Track:SetHeight(2)
	m.Done = kit:Fill(m, "accent", "ARTWORK", 2)
	m.Done:SetPoint("BOTTOMLEFT", 8, 1)
	m.Done:SetHeight(2)
	return m
end

function look:RefreshTracker(s, m, room)
	local art = DR.LoadingScreens[s.key]
	local accent = art and art.color or c.accent
	local w, h = 250, 52
	m:GetParent():SetSize(w, h)
	kit:Tint(m.Face.Ring, accent)
	kit:Recolor(m.Done, accent)
	m.Done:SetWidth(max(1, (w - 16) * s.done / max(1, s.total)))
	m.Done:SetShown(s.done > 0)
	local stop = s.nextStop
	m.Face:SetShown(stop ~= nil)
	if stop then m.Face:Set(stop) end
	m.Count:SetText(s.total > 0 and s.done .. "/" .. s.total or "")
	m.Name:SetText(stop and stop.name or s.finished and (s.done < s.total and L["Last boss down"] or L["All bosses down"]) or s.name)
	-- where the next boss stands; without one the dungeon, or the room the game names
	m.Room:SetText(stop and (stop.room or s.name) or room and L["Room: %s"]:format(room) or s.name)
	local x = stop and 54 or 13
	m.Name:ClearAllPoints()
	m.Name:SetPoint("TOPLEFT", x, -9)
	m.Name:SetWidth(w - x - 12 - 40)
	m.Room:ClearAllPoints()
	m.Room:SetPoint("BOTTOMLEFT", x, 12)
	m.Room:SetWidth(w - x - 12 - 52)
	self:TrackerTime(s, m)
end

function look:TrackerTime(s, m)
	m.Time:SetText(s.time or "")
end
