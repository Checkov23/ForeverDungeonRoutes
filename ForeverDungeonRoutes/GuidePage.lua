local _, DR = ...
local L = DR.L
local Guide, Stage, Replay = DR.Guide, DR.GuideStage, DR.Replay

-- The page of a boss guide in the route window (since 1.8.0). A click on a boss opens it and the film runs at once: the
-- plan (GuideStage.lua) stands where the map was, the steps stand where the stops were. Below the plan the player: step
-- back, play, step on and a bar with one piece for each step. The page knows whose tips to show: the viewer's role is
-- chosen by itself and can be changed with one click.
--
-- Where Warcraft Logs has a fight of a fast raid (Replay.lua), "Replay" over the steps plays it on the same plan: the raids
-- to choose from and the boss's spells take the place of the steps, and under the player stands where the fight is from.

local Page = {}
DR.GuidePage = Page

local MEDIA = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\"
local BAR_H = 24        -- back, the boss, the bosses beside it, "Draw"
local PLAYER_H = 34     -- the player under the plan
local SOURCE_H = 17     -- under it in a replay: where the fight is from
local GAP = 12          -- between the plan and the steps
local COLUMN_MIN, COLUMN_MAX = 190, 288
local HANDS_OFF = 6     -- so many seconds after the wheel was used the steps do not scroll by themselves

local floor, min, max, ceil = math.floor, math.min, math.max, math.ceil
local clamp = DR.Clamp

local page, bar, plan, player, column, list, scroll
local window, side, top, bottom = nil, 10, 36, 10 -- the route window and where its content begins (Window.lua)
local barRight, barY, gap -- where the bar ends and stands, and the gap to the steps, given by a style with a layout of its own
local g, role, now, playing = nil, "melee", 0, false
local dungeon, route, stopIndex -- where the boss stands in the route
local key, title                -- its guide and what the route calls it
local bosses = {}               -- the guides of the route: { { key, index }, ... }
local shownStep, shownAll, shownOwn, touched
local wantScroll
local SPEEDS = { 1, 2, 4 }

-- Small parts ---------------------------------------------------------------------------------------------------

local function hex(c)
	return ("%02x%02x%02x"):format(floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5))
end

local function tooltip(owner, title, text, anchor)
	GameTooltip:SetOwner(owner, anchor or "ANCHOR_TOP")
	GameTooltip:SetText(title, 1, 0.82, 0)
	if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
	GameTooltip:Show()
end

local function crisp(texture, art)
	texture:SetTexture(MEDIA .. art, "CLAMP", "CLAMP", "TRILINEAR")
end

-- The mouse on a button with Paint and over: show tells its tooltip, anew after a click, which often changes what the button
-- does next. A button that is switched off under the mouse hears nothing any more, not even that the mouse leaves.
function Page.Hover(b, show, onClick)
	b:SetScript("OnEnter", function(self)
		self.over = true
		self:Paint()
		show(self)
	end)
	b:SetScript("OnLeave", function(self)
		self.over = false
		self:Paint()
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", function(self, ...)
		if onClick then onClick(self, ...) end
		if self.over and self:IsEnabled() and self:IsVisible() and GameTooltip:IsOwned(self) then show(self) end
	end)
	b:SetScript("OnEnable", b.Paint)
	b:SetScript("OnDisable", function(self)
		if self.over then GameTooltip:Hide() end
		self.over = false
		self:Paint()
	end)
end

-- An icon that is a button, in the colours of the style; tip: its tooltip (or a function that tells it).
local function iconButton(parent, art, size, box, tip, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(box, box)
	b.Icon = b:CreateTexture(nil, "ARTWORK")
	crisp(b.Icon, art)
	b.Icon:SetSize(size, size)
	b.Icon:SetPoint("CENTER")
	function b:Paint()
		local t = DR.Theme()
		local c = not self:IsEnabled() and t.muted or self.over and t.iconHover or t.icon
		self.Icon:SetVertexColor(c[1], c[2], c[3], self:IsEnabled() and 1 or 0.4)
	end
	Page.Hover(b, function(self)
		local title, text = tip, nil
		if type(tip) == "function" then title, text = tip() end
		if title then tooltip(self, title, text) end
	end, onClick)
	b:Paint()
	return b
end

local function textButton(parent, text, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetText(text)
	b:GetFontString():SetFontObject(GameFontNormalSmall)
	DR.StyleButton(b, { small = true })
	-- as wide as its text, which another style may write in other letters
	function b:Refit() self:SetWidth(self:GetFontString():GetStringWidth() + 22) end
	b:SetHeight(22)
	b:Refit()
	b:SetScript("OnClick", onClick)
	return b
end
Page.TextButton, Page.IconButton, Page.Tooltip = textButton, iconButton, tooltip -- for Board.lua

-- The player --------------------------------------------------------------------------------------------------------

local segments = {}

local function spellTitle(step)
	return Guide:Title(g, step)
end

local itsSpeed -- the speed of a talk one looks on (Board.lua)

local function speed()
	return g and g.replay and (itsSpeed or DR.db.replaySpeed) or 1
end

function Page:Speed()
	return speed()
end

function Page:SetSpeed(new)
	itsSpeed = new
	self:PaintSpeed()
end

-- The player's own hand on the film, not a talk that moves it.
local function byHand()
	DR:Fire("GUIDE_BY_HAND")
end

-- The moment under a place of the bar, x in pixels from its left.
local function timeAt(x)
	for i = 1, #g.steps do
		local s = segments[i]
		if x < s.x + s.w + 1.5 or i == #g.steps then
			return clamp(s.from + (x - s.x) / s.w * s.dur, s.from, s.from + s.dur - 0.02), i
		end
	end
end

local function mouseX()
	local x = GetCursorPosition()
	return x / player.Line:GetEffectiveScale() - player.Line:GetLeft()
end

-- The way from one piece of the bar to the next: wider where a phase begins, hardly any in a replay with its many pieces.
local function gapBefore(i)
	local phase = g.steps[i].phase ~= g.steps[i - 1].phase
	if g.replay then return phase and 5 or 1 end
	return phase and 8 or 3
end

local function makeSegment(i)
	local s = {}
	s.Track = player.Line:CreateTexture(nil, "BACKGROUND")
	s.Fill = player.Line:CreateTexture(nil, "ARTWORK")
	segments[i] = s
	return s
end

local function paintTimeline()
	if not g or not player.Line.wide then return end
	local t = DR.Theme()
	local over = player.Line.hover
	for i in ipairs(g.steps) do
		local s = segments[i]
		local high = over == i and 7 or 5
		local f = clamp((now - s.from) / s.dur, 0, 1)
		if s.f ~= f or s.high ~= high or s.theme ~= t then -- all others look as they did a moment ago
			s.f, s.high, s.theme = f, high, t
			local c = t.title
			s.Track:SetHeight(high)
			s.Track:SetColorTexture(t.muted[1], t.muted[2], t.muted[3], over == i and 0.6 or 0.38)
			s.Fill:SetHeight(high)
			s.Fill:SetWidth(max(0.5, s.w * f))
			s.Fill:SetShown(f > 0)
			s.Fill:SetColorTexture(c[1], c[2], c[3], 1)
		end
		if now >= s.from and now < s.from + s.dur or i == #g.steps and now >= s.from then
			player.Knob:SetPoint("CENTER", player.Line, "LEFT", s.x + s.w * f, 0)
		end
	end
	local c = t.iconHover
	player.Knob:SetVertexColor(c[1], c[2], c[3])
	if g.replay then
		local text = Replay.Clock(now)
		if player.Clock.text ~= text then
			player.Clock.text = text
			player.Clock:SetText(text)
		end
	end
end

-- One piece for each step, as long as it lasts; a wider gap where a phase begins.
local function layoutTimeline()
	if not g then return end
	local wide = player.Line:GetWidth()
	player.Line.wide = wide > 20 and wide or nil
	if not player.Line.wide then return end
	local gaps, deaths = 0, 0
	for i = 2, #g.steps do gaps = gaps + gapBefore(i) end
	-- a piece is never so narrow that one cannot see it; where all of them are then too long together, they shrink alike
	local function pieceOf(step) return max(2, (wide - gaps) * step[3] / g.dur) end
	local all = gaps
	for _, step in ipairs(g.steps) do all = all + pieceOf(step) end
	local k = min(1, wide / all)
	local x = 0
	for i, step in ipairs(g.steps) do
		local s = segments[i] or makeSegment(i)
		if i > 1 then x = x + gapBefore(i) * k end
		s.x, s.w, s.from, s.dur, s.f = x, pieceOf(step) * k, step[2], step[3], nil
		s.Track:SetPoint("LEFT", player.Line, "LEFT", s.x, 0)
		s.Track:SetWidth(s.w)
		s.Fill:SetPoint("LEFT", player.Line, "LEFT", s.x, 0)
		s.Track:Show()
		if step[1] == "dead" then -- a small skull over the bar where somebody died
			deaths = deaths + 1
			local skull = player.Skulls[deaths]
			if not skull then
				skull = player.Line:CreateTexture(nil, "OVERLAY")
				crisp(skull, "dead")
				skull:SetSize(10, 10)
				player.Skulls[deaths] = skull
			end
			local c = DR.Theme().muted
			skull:SetVertexColor(c[1], c[2], c[3])
			skull:SetPoint("CENTER", player.Line, "LEFT", x, 11)
			skull:Show()
		end
		x = x + s.w
	end
	for i = deaths + 1, #player.Skulls do player.Skulls[i]:Hide() end
	for i = #g.steps + 1, #segments do
		segments[i].Track:Hide()
		segments[i].Fill:Hide()
	end
	paintTimeline()
end

local function paintPlayer()
	crisp(player.Play.Icon, playing and "pause" or (g and now >= g.dur) and "again" or "play")
	player.Play:Paint()
	paintTimeline()
end

local function lineHover(self)
	local _, i = timeAt(mouseX())
	if self.dragging then
		Page:Seek((timeAt(mouseX())))
	end
	if self.hover ~= i then
		self.hover = i
		tooltip(self, spellTitle(g.steps[i]), nil, "ANCHOR_CURSOR")
		paintTimeline()
	end
end

local function buildPlayer()
	player = CreateFrame("Frame", nil, page)
	player:SetHeight(PLAYER_H)
	player.Previous = iconButton(player, "previous", 15, 24, L["Step back"], function() Page:Step(-1) end)
	player.Previous:SetPoint("LEFT", 0, 0)
	player.Play = iconButton(player, "play", 20, 28, function() return playing and L["Pause"] or L["Play"] end,
		function() Page:TogglePlay() end)
	player.Play:SetPoint("LEFT", player.Previous, "RIGHT", 2, 0)
	player.Next = iconButton(player, "next", 15, 24, L["Next step"], function() Page:Step(1) end)
	player.Next:SetPoint("LEFT", player.Play, "RIGHT", 2, 0)
	-- in a replay at the right end the time and how fast it runs
	player.Speed = textButton(player, "4x", function()
		local at = 1
		for i, v in ipairs(SPEEDS) do
			if v == DR.db.replaySpeed then at = i end
		end
		byHand()
		DR.db.replaySpeed = SPEEDS[at % #SPEEDS + 1]
		Page:PaintSpeed()
		DR:Fire("GUIDE_MOVED")
	end)
	player.Speed:SetSize(32, 20)
	player.Speed:SetPoint("RIGHT", 0, 0)
	player.Speed:HookScript("OnEnter", function(self) tooltip(self, L["Speed"], L["Click to change the speed."]) end)
	player.Speed:HookScript("OnLeave", function() GameTooltip:Hide() end)
	player.Clock = DR.NewText(player, "GameFontHighlightSmall")
	player.Clock:SetPoint("RIGHT", player.Speed, "LEFT", -6, 0)
	player.Clock:SetWidth(34)
	player.Clock:SetJustifyH("RIGHT")
	DR.ThemeText(player.Clock, "text")
	player.Skulls = {}
	local line = CreateFrame("Frame", nil, player)
	line:SetHeight(20)
	line:EnableMouse(true)
	line:SetScript("OnEnter", function(self) self:SetScript("OnUpdate", lineHover) end)
	line:SetScript("OnLeave", function(self)
		if self.dragging then return end
		self:SetScript("OnUpdate", nil)
		self.hover = nil
		GameTooltip:Hide()
		paintTimeline()
	end)
	line:SetScript("OnMouseDown", function(self)
		byHand()
		self.dragging, self.resume = true, playing
		Page:Pause()
		Page:Seek((timeAt(mouseX())))
	end)
	line:SetScript("OnMouseUp", function(self)
		self.dragging = false
		if self.resume then Page:Play() end
		if not self:IsMouseOver() then self:GetScript("OnLeave")(self) end
	end)
	line:SetScript("OnHide", function(self) -- closed while the button was down: the game does not tell that it came up
		self.dragging, self.resume, self.hover = false, false, nil
		self:SetScript("OnUpdate", nil)
		GameTooltip:Hide()
	end)
	line:SetScript("OnSizeChanged", layoutTimeline)
	player.Line = line
	player.Knob = line:CreateTexture(nil, "OVERLAY")
	crisp(player.Knob, "circle")
	player.Knob:SetSize(11, 11)
end

function Page:PaintSpeed()
	if player then player.Speed:SetText((itsSpeed or DR.db.replaySpeed or 1) .. "x") end
end

-- Where a replay is from -------------------------------------------------------------------------------------------------

local source -- the line under the player

-- A text that opens a link: the game shows the address to copy. tip: tells a title and a text for its tooltip.
local function linkButton(parent, text, onClick, tip)
	local b = CreateFrame("Button", nil, parent)
	b.Text = DR.NewText(b, "GameFontNormalSmall")
	b.Text:SetPoint("LEFT")
	DR.ThemeText(b.Text)
	b.Text:SetText(text)
	b.Icon = b:CreateTexture(nil, "ARTWORK")
	crisp(b.Icon, "external")
	b.Icon:SetSize(10, 10)
	b.Icon:SetPoint("LEFT", b.Text, "RIGHT", 4, 0)
	b:SetHeight(15)
	function b:Paint()
		local t = DR.Theme()
		self:SetWidth(self.Text:GetStringWidth() + 16)
		local c = self.over and t.linkHover or t.link
		self.Text:SetTextColor(c[1], c[2], c[3])
		self.Icon:SetVertexColor(c[1], c[2], c[3])
	end
	b:SetScript("OnEnter", function(self)
		self.over = true
		self:Paint()
		if tip then tooltip(self, tip()) end
	end)
	b:SetScript("OnLeave", function(self)
		self.over = false
		self:Paint()
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", onClick)
	b:Paint()
	return b
end

-- The addon cannot ask the site itself: its replays are the best of one day, the link shows those of today.
local function rankingTip()
	return L["The fastest raids on Warcraft Logs"],
		L["The replays are from the rankings of %s. Every addon update brings the latest best ones. The link opens today's rankings."]:format(Replay.Day(DR.ReplayDay))
end

local function buildSource()
	source = CreateFrame("Frame", nil, page)
	source:SetHeight(SOURCE_H)
	source.Ranking = linkButton(source, L["Rankings"], function()
		Replay:ShowLink(L["The fastest raids on Warcraft Logs"], Replay:RankingLink(dungeon, key))
	end, rankingTip)
	source.Ranking:SetPoint("RIGHT", 0, 0)
	source.Report = linkButton(source, L["Report"], function()
		Replay:ShowLink(L["This fight on Warcraft Logs"], Replay:ReportLink(g.replay))
	end)
	source.Report:SetPoint("RIGHT", source.Ranking, "LEFT", -10, 0)
	source.Text = DR.NewText(source, "GameFontNormalSmall")
	source.Text:SetPoint("LEFT", 2, 0)
	source.Text:SetJustifyH("LEFT")
	source.Text:SetWordWrap(false)
	DR.ThemeText(source.Text, "muted")
end

-- Whose data it is, which raid, which day. Under a narrow plan the day goes first, then the raid, which the list names too.
local function fillSource()
	source:SetShown(g.replay ~= nil)
	if not g.replay then return end
	source.Ranking:SetShown(Replay:RankingLink(dungeon, key) ~= nil)
	source.Ranking:Paint()
	source.Report:Paint()
	local r, dot = g.replay, "  \194\183  "
	local text = L["Data © Warcraft Logs"]
	local raid = text .. (r.guild ~= "" and dot .. r.guild or "")
	local room = source:GetWidth() - source.Ranking:GetWidth() - source.Report:GetWidth() - 20
	source.Text:SetWidth(0)
	for _, line in ipairs({ raid .. dot .. Replay.Day(r.day), raid, text }) do
		source.Text:SetText(line)
		if source.Text:GetStringWidth() <= room then return end
	end
	source.Text:SetWidth(max(20, room))
end

-- The bar over the plan ------------------------------------------------------------------------------------------------

local function bossTip(offset)
	return function()
		local boss = bosses[Page.boss and Page.boss + offset or 0]
		local stop = boss and route and route.stops[boss.index]
		return offset < 0 and L["Previous boss"] or L["Next boss"], stop and DR:GetStopName(stop)
	end
end

local function buildBar()
	bar = CreateFrame("Frame", nil, page)
	bar:SetHeight(BAR_H)
	bar.Back = textButton(bar, L["Back to the map"], function() Page:Close() end)
	bar.Back:SetPoint("LEFT", 0, 0)
	bar.Face = bar:CreateTexture(nil, "ARTWORK")
	bar.Face:SetSize(20, 20)
	bar.Face:SetPoint("LEFT", bar.Back, "RIGHT", 12, 0)
	bar.Name = DR.NewText(bar, "GameFontNormal")
	bar.Name:SetJustifyH("LEFT")
	bar.Name:SetWordWrap(false)
	DR.ThemeText(bar.Name, "title")
	bar.Previous = iconButton(bar, "previous", 11, 22, bossTip(-1), function() Page:Boss(-1) end)
	bar.Next = iconButton(bar, "next", 11, 22, bossTip(1), function() Page:Boss(1) end)
	bar.Next:SetPoint("LEFT", bar.Previous, "RIGHT", 0, 0)
	Page.bar = bar
end

local function layoutBar()
	-- the name takes what is left between the way back and the button on the right
	local right = Page.right and Page.right:IsShown() and Page.right:GetWidth() + 10 or 0
	local left = bar.Back:GetWidth() + 12
	if bar.Face:IsShown() then left = left + 26 end
	local room = bar:GetWidth() - left - right - 52
	bar.Name:SetWidth(0)
	local wide = bar.Name:GetStringWidth()
	if wide > room then
		wide = max(20, room)
		bar.Name:SetWidth(wide)
	end
	bar.Name:SetPoint("LEFT", bar, "LEFT", left, 0)
	bar.Previous:SetPoint("LEFT", bar, "LEFT", left + wide + 6, 0)
end
Page.LayoutBar = layoutBar

-- The steps ---------------------------------------------------------------------------------------------------------------

local rows, texts, heads = {}, {}, {}
Page.rows = rows

-- Where a step is entered: at its start, or, where the film stands still, as soon as the view has arrived and its first line
-- is on the plan.
local function momentOf(i, still)
	local step = g.steps[i]
	return step[2] + (still and max(0, min(Guide.GLIDE, step[3] - 0.02)) or 0)
end

local function stepClick(row)
	byHand()
	Page:Seek(momentOf(row.index, Page.still))
	if Page.still then Page:Pause() else Page:Play() end -- who draws goes through the steps, the film waits
end

local function spellIcon(parent)
	local b = CreateFrame("Frame", nil, parent)
	b.Edge = b:CreateTexture(nil, "BACKGROUND")
	b.Edge:SetPoint("TOPLEFT", -1, 1)
	b.Edge:SetPoint("BOTTOMRIGHT", 1, -1)
	b.Icon = b:CreateTexture(nil, "ARTWORK")
	b.Icon:SetAllPoints()
	b.Icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b:SetMouseMotionEnabled(true) -- the spell's own tooltip, clicks go on to the row
	b:SetScript("OnEnter", function(self) Stage:SpellTooltip(self, self.spell) end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

local function makeStep(i)
	local row = CreateFrame("Button", nil, list)
	row.Hover = row:CreateTexture(nil, "HIGHLIGHT")
	row.Hover:SetAllPoints()
	row.Base = row:CreateTexture(nil, "BACKGROUND", nil, -2)
	row.Base:SetAllPoints()
	row.Light = row:CreateTexture(nil, "BACKGROUND", nil, -1)
	row.Light:SetTexture(MEDIA .. "fade-left")
	row.Light:SetAllPoints()
	row.Bar = row:CreateTexture(nil, "ARTWORK")
	row.Bar:SetPoint("TOPLEFT")
	row.Bar:SetPoint("BOTTOMLEFT")
	row.Bar:SetWidth(3)
	row.Icons = {}
	row.Badge = row:CreateTexture(nil, "ARTWORK") -- the number of a step without a spell
	crisp(row.Badge, "guide\\ring-thin")
	row.Badge:SetSize(21, 21)
	row.Badge:SetPoint("LEFT", 7, 0)
	row.Number = DR.NewText(row, "GameFontNormalSmall")
	row.Number:SetPoint("CENTER", row.Badge, "CENTER", 0, 0)
	DR.ThemeText(row.Number)
	row.Title = DR.NewText(row, "GameFontHighlight")
	row.Title:SetJustifyH("LEFT")
	row.Title:SetWordWrap(false)
	DR.ThemeText(row.Title)
	row.Drawn = row:CreateTexture(nil, "ARTWORK") -- a small pen where somebody drew something for this step
	crisp(row.Drawn, "pen")
	row.Drawn:SetSize(10, 10)
	row.Time = DR.NewText(row, "GameFontHighlightSmall") -- when it happens, in a replay
	row.Time:SetPoint("RIGHT", -6, 0)
	DR.ThemeText(row.Time)
	row:SetScript("OnClick", stepClick)
	rows[i] = row
	return row
end

-- A line of text with a dot or the role's sign before it.
local function takeText(n)
	local item = texts[n]
	if not item then
		item = CreateFrame("Frame", nil, list)
		item.Dot = item:CreateTexture(nil, "ARTWORK")
		item.Text = DR.NewText(item, "GameFontHighlightSmall")
		item.Text:SetPoint("TOPLEFT", 16, 0)
		item.Text:SetJustifyH("LEFT")
		item.Text:SetSpacing(2)
		DR.ThemeText(item.Text)
		texts[n] = item
	end
	item:Show()
	return item
end

local function putText(n, y, wide, indent, text, own, color, alpha)
	local t = DR.Theme()
	local item = takeText(n)
	item:SetPoint("TOPLEFT", list, "TOPLEFT", indent, y)
	item.Text:SetWidth(wide - indent - 16 - 4)
	item.Text:SetText(text)
	item.Text:SetTextColor(color[1], color[2], color[3])
	item.Dot:ClearAllPoints()
	if own then
		crisp(item.Dot, "role-" .. role)
		item.Dot:SetSize(12, 12)
		item.Dot:SetPoint("TOPLEFT", 0, 0)
		item.Dot:SetVertexColor(color[1], color[2], color[3])
	else
		crisp(item.Dot, "circle")
		item.Dot:SetSize(5, 5)
		item.Dot:SetPoint("TOPLEFT", 4, -4)
		item.Dot:SetVertexColor(t.muted[1], t.muted[2], t.muted[3])
	end
	local high = item.Text:GetStringHeight()
	item:SetSize(wide - indent, high)
	item.y, item.high, item.alpha = y, high, alpha
	return y - high - 5
end

local function putHead(n, y, text)
	local fs = heads[n]
	if not fs then
		fs = DR.NewText(list, "GameFontNormalSmall")
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		DR.ThemeText(fs)
		heads[n] = fs
	end
	local c = DR.Theme().muted
	fs:SetTextColor(c[1], c[2], c[3])
	fs:SetPoint("TOPLEFT", list, "TOPLEFT", 2, y)
	fs:SetPoint("TOPRIGHT", list, "TOPRIGHT", -4, y)
	fs:SetText(text)
	fs:Show()
	fs.y, fs.high = y, 12
	return y - 17
end

local ROW_H = 28

-- The ground of a row, light where it is the chosen one.
local function paintGround(row, on)
	local t = DR.Theme()
	local h, orn = t.highlight, t.ornate
	row.Hover:SetColorTexture(h[1], h[2], h[3], h[4])
	if orn then
		local b, f, e = orn.nextBase, orn.nextFill, orn.nextBar
		row.Base:SetColorTexture(b[1], b[2], b[3], b[4])
		row.Light:SetVertexColor(f[1], f[2], f[3], f[4])
		row.Bar:SetColorTexture(e[1], e[2], e[3], e[4])
	else
		local e = t.accent
		row.Base:SetColorTexture(h[1], h[2], h[3], h[4] * 1.3)
		row.Bar:SetColorTexture(e[1], e[2], e[3], 1)
	end
	row.Base:SetShown(on)
	row.Light:SetShown(on and orn ~= nil)
	row.Bar:SetShown(on)
end

-- One step: its spells, its name, in a replay when it happens.
local function putStep(i, step, y, on, high)
	local t = DR.Theme()
	local row = rows[i] or makeStep(i)
	row.index = i
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", 0, y)
	row:SetPoint("TOPRIGHT", 0, y)
	row:SetHeight(high)
	row.y, row.high = y, high
	paintGround(row, on)
	-- the first spell before the title, more of them at the right end
	local spells = step.spells or {}
	local more = max(0, min(3, #spells) - 1) * 20
	local right = g.replay and 38 or 5
	for k = 1, max(#spells, #row.Icons) do
		local icon = row.Icons[k]
		if spells[k] and k <= 3 then
			if not icon then
				icon = spellIcon(row)
				row.Icons[k] = icon
			end
			icon.spell = spells[k]
			icon.Icon:SetTexture(g.icons and g.icons[spells[k]] or 134400)
			icon.Edge:SetColorTexture(0, 0, 0, 0.8)
			local size = k == 1 and min(20, high - 6) or 16
			icon:SetSize(size, size)
			icon:ClearAllPoints()
			if k == 1 then
				icon:SetPoint("CENTER", row, "LEFT", 18, 0)
			else
				icon:SetPoint("RIGHT", -right - (k - 2) * 20, 0)
			end
			icon.Icon:SetVertexColor(1, 1, 1, on and 1 or 0.75)
			icon:Show()
		elseif icon then
			icon:Hide()
		end
	end
	local c = on and t.title or t.text
	local dead = step[1] == "dead"
	if row.dead ~= dead then
		row.dead = dead
		crisp(row.Badge, dead and "dead" or "guide\\ring-thin")
	end
	local size = dead and 13 or high < ROW_H and 17 or 21
	row.Badge:SetSize(size, size)
	row.Badge:SetPoint("LEFT", 18 - size / 2, 0)
	row.Badge:SetShown(spells[1] == nil)
	row.Badge:SetVertexColor(c[1], c[2], c[3], 0.8)
	row.Number:SetText((spells[1] or dead) and "" or i)
	row.Number:SetTextColor(c[1], c[2], c[3])
	row.Time:SetText(g.replay and Replay.Clock(step[2]) or "")
	row.Time:SetTextColor(t.muted[1], t.muted[2], t.muted[3])
	local drawn = Page.HasDrawing ~= nil and Page.HasDrawing(i)
	row.Drawn:SetShown(drawn)
	if drawn then
		row.Drawn:SetPoint("RIGHT", -right - more - 1, 0)
		row.Drawn:SetVertexColor(t.accent[1], t.accent[2], t.accent[3])
		more = more + 15
	end
	row.Title:ClearAllPoints()
	row.Title:SetPoint("LEFT", 36, 0)
	row.Title:SetPoint("RIGHT", -right - 1 - more, 0)
	row.Title:SetText(spellTitle(step))
	row.Title:SetTextColor(c[1], c[2], c[3])
	row:Show()
	return row
end

-- The raids whose fight can be watched, the fastest first; the one that plays is chosen.
local raids = {}
Page.raids = raids

local function raidTip(row)
	local r = row.replay
	local where = r.server .. (r.region ~= "" and " (" .. r.region .. ")" or "")
	tooltip(row, r.guild ~= "" and r.guild or "?", (r.server ~= "" and where .. "\n" or "") .. L["Killed the boss in %s on %s."]:format(Replay.Clock(r.time), Replay.Day(r.day)))
end

local function putRaid(i, r, y)
	local row = raids[i]
	if not row then
		row = CreateFrame("Button", nil, list)
		row:SetHeight(24)
		row.Hover = row:CreateTexture(nil, "HIGHLIGHT")
		row.Hover:SetAllPoints()
		row.Base = row:CreateTexture(nil, "BACKGROUND", nil, -2)
		row.Base:SetAllPoints()
		row.Light = row:CreateTexture(nil, "BACKGROUND", nil, -1)
		row.Light:SetTexture(MEDIA .. "fade-left")
		row.Light:SetAllPoints()
		row.Bar = row:CreateTexture(nil, "ARTWORK")
		row.Bar:SetPoint("TOPLEFT")
		row.Bar:SetPoint("BOTTOMLEFT")
		row.Bar:SetWidth(3)
		row.Rank = DR.NewText(row, "GameFontNormalSmall")
		row.Rank:SetPoint("CENTER", row, "LEFT", 18, 0)
		row.Time = DR.NewText(row, "GameFontHighlightSmall")
		row.Time:SetPoint("RIGHT", -6, 0)
		row.Name = DR.NewText(row, "GameFontHighlight")
		row.Name:SetPoint("LEFT", 36, 0)
		row.Name:SetPoint("RIGHT", row.Time, "LEFT", -6, 0)
		row.Name:SetJustifyH("LEFT")
		row.Name:SetWordWrap(false)
		for _, fs in ipairs({ row.Rank, row.Time, row.Name }) do DR.ThemeText(fs) end
		row:SetScript("OnClick", function(self)
			byHand()
			Page:SetMode("replay", self.index)
		end)
		row:SetScript("OnEnter", raidTip)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		raids[i] = row
	end
	local t = DR.Theme()
	local on = r == g.replay
	local c = on and t.title or t.text
	row.index, row.replay, row.y, row.high = i, r, y, 24
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", 0, y)
	row:SetPoint("TOPRIGHT", 0, y)
	paintGround(row, on)
	row.Rank:SetText(i .. ".")
	row.Rank:SetTextColor(t.muted[1], t.muted[2], t.muted[3])
	row.Time:SetText(Replay.Clock(r.time))
	row.Time:SetTextColor(c[1], c[2], c[3])
	row.Name:SetText(r.guild ~= "" and r.guild or "?")
	row.Name:SetTextColor(c[1], c[2], c[3])
	row:Show()
	return y - 25
end

local LISTED = { rows, texts, heads, raids }

-- What reaches over the upper or lower edge of the list fades there, the more the less of it is to be seen.
local function softEdges()
	local from = scroll:GetVerticalScroll()
	local to = from + scroll:GetHeight() / list:GetScale()
	for _, kind in ipairs(LISTED) do
		for _, item in ipairs(kind) do
			if item:IsShown() then
				local seen = min(to, item.high - item.y) - max(from, -item.y)
				item:SetAlpha((item.alpha or 1) * clamp(seen / max(1, item.high), 0, 1))
			end
		end
	end
end

local function hideRest(nRows, nTexts, nHeads, nRaids)
	for i = nRows + 1, #rows do rows[i]:Hide() end
	for i = nTexts + 1, #texts do texts[i]:Hide() end
	for i = nHeads + 1, #heads do heads[i]:Hide() end
	for i = nRaids + 1, #raids do raids[i]:Hide() end
	softEdges()
end

-- In a replay: the raids and what happened when. The list stays as it is while the film runs, only the light moves.
local function layoutReplay()
	local y = putHead(1, -2, L["The fastest raids"])
	-- the day of the ranking at the right, where there is room for it
	local day = list.Day
	day:SetText(L["as of %s"]:format(Replay.Day(DR.ReplayDay)))
	day:SetShown(DR.ReplayDay ~= nil and heads[1]:GetStringWidth() + day:GetStringWidth() + 16 < list:GetWidth())
	local c = DR.Theme().muted
	day:SetTextColor(c[1], c[2], c[3])
	local all = Replay:List(key)
	for i, r in ipairs(all) do y = putRaid(i, r, y) end
	y = putHead(2, y - 8, L["What happens in the fight"])
	local current = shownStep or 1
	for i, step in ipairs(g.steps) do
		putStep(i, step, y, i == current, 24)
		y = y - 25
	end
	hideRest(#g.steps, 0, 2, #all)
	list.Link:Hide()
	list:SetHeight(max(10, -y))
	local high = scroll:GetHeight() / list:GetScale()
	if not touched or GetTime() - touched > HANDS_OFF then
		local at = -rows[current].y
		wantScroll = at + 24 <= high * 0.75 and 0 or clamp(at - high * 0.45, 0, max(0, -y - high))
	end
end

-- The steps with the open one spread out: its lines, the one that is on the plan now bright, the others quieter.
local function layoutSteps()
	if not g or not list then return end
	local t = DR.Theme()
	local wide = list:GetWidth()
	if wide < 40 then return end
	if g.replay then return layoutReplay() end
	local spell = hex(t.accent)
	local y, nText, nHead = 0, 0, 0
	-- in short: what everybody and what the own role has to know
	nHead = nHead + 1
	y = putHead(nHead, y - 2, L["In short"])
	for _, from in ipairs({ "all", "dps", role }) do
		local own = from ~= "all"
		if not own or Guide:IsFor(from, role) then
			for _, n in ipairs(g.short[from] or {}) do
				nText = nText + 1
				y = putText(nText, y, wide, 2, Guide:Text(g, n, spell), own, own and t.next or t.text, 1)
			end
		end
	end
	y = y - 6
	local current = shownStep or 1
	for i, step in ipairs(g.steps) do
		if g.phases > 1 and (i == 1 or step.phase ~= g.steps[i - 1].phase) then
			nHead = nHead + 1
			local name = step.phaseName and Guide:Text(g, step.phaseName)
			y = putHead(nHead, y - 4, name and L["Phase %d: %s"]:format(step.phase, name) or L["Phase %d"]:format(step.phase))
		end
		local on = i == current
		local row = putStep(i, step, y, on, ROW_H)
		y = y - ROW_H
		if on then
			y = y - 5
			for n, line in ipairs(step.lines) do
				if Guide:IsFor(line[3], role) then
					local own = line[3] ~= nil
					local bright = n == shownAll or n == shownOwn
					nText = nText + 1
					y = putText(nText, y, wide, 10, Guide:Text(g, line[2], spell), own, own and t.next or t.text, bright and 1 or t.shadow and 0.62 or 0.78)
				end
			end
			row.bottom = y
			y = y - 3
		end
		y = y - 2
	end
	hideRest(#g.steps, nText, nHead, 0)
	list.Day:Hide()
	-- at the very end the way to the best raids of this boss
	local link = Replay:RankingLink(dungeon, key)
	list.Link:SetShown(link ~= nil)
	if link then
		list.Link:SetPoint("TOPLEFT", 8, y - 8)
		list.Link:Paint()
		y = y - 28
	end
	list:SetHeight(max(10, -y))
	-- the open step into sight with as much before it as there is room for, unless the reader is scrolling
	local row = rows[current]
	if not touched or GetTime() - touched > HANDS_OFF then
		local high = scroll:GetHeight() / list:GetScale()
		wantScroll = -row.y
		for i = 0, current - 1 do
			local start = i == 0 and 0 or -rows[i].y
			if -row.bottom - start <= high then
				wantScroll = start
				break
			end
		end
	end
end

local function buildRoles()
	column.RoleText = DR.NewText(column, "GameFontNormalSmall")
	column.RoleText:SetPoint("TOPLEFT", 2, -5)
	column.RoleText:SetJustifyH("LEFT")
	column.RoleText:SetWordWrap(false)
	DR.ThemeText(column.RoleText, "muted")
	column.RoleText:SetText(L["Tips for:"])
	column.Roles = {}
	for i, who in ipairs(Guide.ROLES) do
		local b = CreateFrame("Button", nil, column, "BackdropTemplate")
		b:SetSize(26, 22)
		b:SetPoint("TOPRIGHT", -(#Guide.ROLES - i) * 29, 0)
		DR.StyleBox(b, 1, "field")
		b.Icon = b:CreateTexture(nil, "ARTWORK")
		crisp(b.Icon, "role-" .. who)
		b.Icon:SetSize(14, 14)
		b.Icon:SetPoint("CENTER")
		b.role = who
		b:SetScript("OnClick", function() Guide:SetRole(who) end)
		b:SetScript("OnEnter", function(self)
			DR.HoverBox(self, true)
			tooltip(self, Guide:RoleName(who), L["Shows the tips for this role. Your own figure on the plan has a golden ring."])
		end)
		b:SetScript("OnLeave", function(self)
			DR.HoverBox(self, self.chosen)
			GameTooltip:Hide()
		end)
		column.Roles[i] = b
	end
	column.RoleText:SetPoint("RIGHT", column.Roles[1], "LEFT", -6, 0)
end

local function paintRoles()
	local t = DR.Theme()
	for _, b in ipairs(column.Roles) do
		b.chosen = b.role == role
		local c = b.chosen and t.title or t.muted
		b.Icon:SetVertexColor(c[1], c[2], c[3], b.chosen and 1 or 0.8)
		DR.HoverBox(b, b.chosen)
	end
end

-- "Guide" and "Replay" over the steps, only where there is a replay of the boss.
local function buildModes()
	column.Modes = {}
	for i, mode in ipairs({ "guide", "replay" }) do
		local b = CreateFrame("Button", nil, column, "BackdropTemplate")
		b:SetHeight(22)
		DR.StyleBox(b, 1, "field")
		b.Text = DR.NewText(b, "GameFontNormalSmall")
		b.Text:SetPoint("CENTER")
		b.Text:SetText(mode == "guide" and L["Guide"] or L["Replay"])
		DR.ThemeText(b.Text)
		b.mode = mode
		b:SetPoint(i == 1 and "TOPLEFT" or "TOPRIGHT")
		b:SetPoint(i == 1 and "RIGHT" or "LEFT", column, "TOP", i == 1 and -2 or 2, 0)
		b:SetScript("OnClick", function()
			byHand()
			Page:SetMode(mode)
		end)
		b:SetScript("OnEnter", function(self)
			DR.HoverBox(self, true)
			if mode == "guide" then
				tooltip(self, L["Guide"], L["What the boss does and what you do about it, step by step."])
			else
				tooltip(self, L["Replay"], L["Watch how the fastest raids on Warcraft Logs played this boss."])
			end
		end)
		b:SetScript("OnLeave", function(self)
			DR.HoverBox(self, self.chosen)
			GameTooltip:Hide()
		end)
		column.Modes[i] = b
	end
end

local function paintModes()
	local t = DR.Theme()
	for _, b in ipairs(column.Modes) do
		b.chosen = (b.mode == "replay") == (g ~= nil and g.replay ~= nil)
		local c = b.chosen and t.title or t.muted
		b.Text:SetTextColor(c[1], c[2], c[3])
		DR.HoverBox(b, b.chosen)
	end
end

-- What stands over the steps: the choice of guide or replay, below it (in the guide) whose tips are shown.
local function layoutColumn()
	local y = 0
	local choice = #Replay:List(key) > 0
	for _, b in ipairs(column.Modes) do b:SetShown(choice) end
	if choice then y = y + 28 end
	local tips = not (g and g.replay)
	column.RoleText:SetShown(tips)
	column.RoleText:SetPoint("TOPLEFT", 2, -y - 5)
	for i, b in ipairs(column.Roles) do
		b:SetShown(tips)
		b:SetPoint("TOPRIGHT", -(#Guide.ROLES - i) * 29, -y)
	end
	if tips then y = y + 28 end
	column.Line:SetPoint("TOPLEFT", 0, -y)
	column.Line:SetPoint("TOPRIGHT", 0, -y)
	scroll:SetPoint("TOPLEFT", 0, -y - 6)
end

local function buildColumn()
	column = CreateFrame("Frame", nil, page)
	buildModes()
	buildRoles()
	column.Line = column:CreateTexture(nil, "ARTWORK")
	column.Line:SetTexture(MEDIA .. "rule")
	column.Line:SetHeight(1)
	scroll = CreateFrame("ScrollFrame", nil, column)
	scroll:SetPoint("BOTTOMRIGHT", 0, 0)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		touched = GetTime()
		wantScroll = clamp((wantScroll or self:GetVerticalScroll()) - delta * 46, 0,
			max(0, list:GetHeight() - self:GetHeight() / list:GetScale()))
	end)
	list = CreateFrame("Frame", nil, scroll)
	list:SetSize(200, 10)
	list:SetScale(DR.db.listScale or 1)
	scroll:SetScrollChild(list)
	list.Link = linkButton(list, L["The fastest raids on Warcraft Logs"], function()
		Replay:ShowLink(L["The fastest raids on Warcraft Logs"], Replay:RankingLink(dungeon, key))
	end)
	list.Link:Hide()
	list.Day = DR.NewText(list, "GameFontNormalSmall")
	list.Day:SetPoint("TOPRIGHT", -6, -2)
	DR.ThemeText(list.Day)
	list.Day:Hide()
	scroll:SetScript("OnSizeChanged", function(_, width)
		list:SetWidth(width / list:GetScale())
		layoutSteps()
	end)
	column.Scroll, column.List = scroll, list
	Page.column = column
end

-- The page ------------------------------------------------------------------------------------------------------------------------

-- The safety net: should the page fail on somebody's client, the error goes where the errors of all addons go (and into the
-- text of "/fdr report"), the window shows the map again, and until the next start the addon is what it was before 1.8.0:
-- the other files find no guides, so a click on a boss ticks it off.
local function caught(err)
	DR.guideError = DR.guideError or tostring(err)
	geterrorhandler()(err)
end

local function guarded(f, ...)
	if DR.guideError then return false end
	local ok, result = xpcall(f, caught, ...)
	if ok then return result end
	local failed = page
	page, playing = nil, false
	DR.Guide, DR.GuidePage, DR.BoardTools = nil, nil, nil
	if failed then failed:Hide() end
	GameTooltip:Hide()
	DR.Window:SetGuide(false)
	DR.Window:Refresh()
	DR:Fire("GUIDE_CLOSED")
	DR:Print(L["The boss guides stopped with an error, the map works as before. Please report it with /fdr report."])
	return false
end

local function glide(elapsed)
	if not wantScroll then return end
	local at = scroll:GetVerticalScroll()
	local step = (wantScroll - at) * min(1, elapsed * 9)
	if math.abs(wantScroll - at) < 0.5 then
		scroll:SetVerticalScroll(wantScroll)
		wantScroll = nil
	else
		scroll:SetVerticalScroll(at + step)
	end
	softEdges()
end

local function onUpdate(elapsed)
	glide(elapsed)
	if page.coming then
		page.coming = page.coming + elapsed / 0.18
		page:SetAlpha(min(1, page.coming))
		if page.coming >= 1 then page.coming = nil end
	end
	if not playing or not g then return end
	now = now + min(elapsed, 0.1) * speed()
	if now >= g.dur then
		now = g.dur
		Page:Pause()
	end
	Page:Render()
end

local function build(parent)
	window = parent
	page = CreateFrame("Frame", nil, window)
	page:SetAllPoints()
	page:SetFrameLevel(window:GetFrameLevel() + 6)
	page:Hide()
	Page.frame = page
	buildBar()
	plan = CreateFrame("Frame", nil, page)
	Page.plan = plan
	-- the plan set into the window as the map is: a line in the style's colour, outside it a dark one
	plan.Edge = CreateFrame("Frame", nil, plan, "BackdropTemplate")
	plan.Edge:SetPoint("TOPLEFT", -1, 1)
	plan.Edge:SetPoint("BOTTOMRIGHT", 1, -1)
	plan.Edge:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
	plan.Dark = CreateFrame("Frame", nil, plan, "BackdropTemplate")
	plan.Dark:SetPoint("TOPLEFT", -2, 2)
	plan.Dark:SetPoint("BOTTOMRIGHT", 2, -2)
	plan.Dark:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
	local stage = Stage:Create(plan)
	stage:SetAllPoints()
	Stage.onClick = function() Page:TogglePlay() end
	buildPlayer()
	buildSource()
	Page.player, Page.source = player, source
	buildColumn()
	page:SetScript("OnUpdate", function(_, elapsed) guarded(onUpdate, elapsed) end)
	page:SetScript("OnSizeChanged", function() guarded(Page.Layout, Page) end)
	Page:Paint()
	if DR.BoardTools then DR.BoardTools:Attach() end
end

-- Where the content of the window begins (Window.lua: layout), kept for the next change of size.
-- barRight, barY, gap: where the bar ends and stands, and how far the steps stand from the plan, in a style with a layout of
-- its own.
function Page:Place(newSide, newTop, newBottom, newBarRight, newBarY, newGap)
	side, top, bottom, barRight, barY, gap = newSide, newTop, newBottom, newBarRight, newBarY, newGap
	if page then guarded(self.Layout, self) end
end

-- The middle of the gap between the plan and the steps in a window of this width (the style "Journal" has its fold there).
function Page:Split(width)
	return width - side - clamp(width * 0.275, COLUMN_MIN, COLUMN_MAX) - (gap or GAP) / 2
end

function Page:Layout()
	if not page then return end
	local wide = clamp(window:GetWidth() * 0.275, COLUMN_MIN, COLUMN_MAX)
	bar:ClearAllPoints()
	if DR.Theme().ornate then
		-- in the row of the floor tabs, over the plan and the steps
		bar:SetPoint("BOTTOMLEFT", window, "TOPLEFT", side, -(top - 7))
		bar:SetPoint("BOTTOMRIGHT", window, "TOPRIGHT", -side, -(top - 7))
	else
		-- in the header instead of the dungeon and its floor, left of the window's own buttons
		bar:SetPoint("TOPLEFT", window, "TOPLEFT", side, -(barY or 6))
		bar:SetPoint("TOPRIGHT", window, "TOPRIGHT", -(barRight or side + 86), -(barY or 6))
	end
	plan:ClearAllPoints()
	plan:SetPoint("TOPLEFT", window, "TOPLEFT", side, -top)
	local replay = g ~= nil and g.replay ~= nil
	plan:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -(side + wide + (gap or GAP)), bottom + PLAYER_H + (replay and SOURCE_H - 3 or 0))
	player:ClearAllPoints()
	player:SetPoint("TOPLEFT", plan, "BOTTOMLEFT", 0, 0)
	player:SetPoint("TOPRIGHT", plan, "BOTTOMRIGHT", 0, 0)
	player.Speed:SetShown(replay)
	player.Clock:SetShown(replay)
	player.Line:ClearAllPoints()
	player.Line:SetPoint("LEFT", player.Next, "RIGHT", 12, 0)
	player.Line:SetPoint("RIGHT", replay and -80 or -8, 0)
	source:ClearAllPoints()
	source:SetPoint("TOPLEFT", player, "BOTTOMLEFT", 0, 3)
	source:SetPoint("TOPRIGHT", player, "BOTTOMRIGHT", 0, 3)
	column:ClearAllPoints()
	column:SetPoint("TOPRIGHT", window, "TOPRIGHT", -side, -top)
	column:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -side, bottom + (DR.Theme().ornate and 0 or 10))
	column:SetWidth(wide)
	list:SetWidth(wide / list:GetScale())
	if g then fillSource() end
	layoutColumn()
	layoutBar()
	layoutTimeline()
	layoutSteps()
end

-- The colours of the style.
function Page:Paint()
	if not page then return end
	local t = DR.Theme()
	local trim = t.trim or t.ornate and t.ornate.trim or t.border
	plan.Edge:SetBackdropBorderColor(trim[1], trim[2], trim[3], 1)
	plan.Dark:SetBackdropBorderColor(0, 0, 0, t.shadow and 0.85 or 0.25)
	column.Line:SetVertexColor(trim[1], trim[2], trim[3], 1)
	for _, b in ipairs({ player.Previous, player.Play, player.Next, bar.Previous, bar.Next }) do b:Paint() end
	bar.Back:Refit()
	paintModes()
	paintRoles()
	paintPlayer()
	if g then fillSource() end
	self:PaintSpeed()
	layoutSteps()
end

-- The list of the steps anew: somebody drew (BoardTools.lua).
function Page:PaintSteps()
	if self:IsOpen() then layoutSteps() end
end

-- The name of a guide's boss as its route calls it.
function Page:TitleOf(itsKey)
	for _, entry in ipairs(DR.Dungeons) do
		for _, itsRoute in ipairs(DR:GetRoutes(entry.key)) do
			for _, boss in ipairs(Guide:OfRoute(itsRoute)) do
				if boss.key == itsKey then return DR:GetStopName(itsRoute.stops[boss.index]) end
			end
		end
	end
	return itsKey
end

-- The start of a text that fits into so many bytes, no letter cut in two.
local function fit(text, bytes)
	if #text <= bytes then return text end
	local at = 0
	for letter in text:gmatch("[\1-\127\194-\244][\128-\191]*") do
		if at + #letter > bytes - 3 then break end
		at = at + #letter
	end
	return text:sub(1, at) .. "..."
end

-- The short version of the tactics as chat lines of at most 255 bytes: what everybody has to know, then each role. Spells are
-- the game's links where there is room, so everybody can read them, else their names.
function Page:ShortLines()
	local guide = g and Guide:Get(key)
	if not guide then return {} end
	local function link(id)
		local ok, text = pcall(function() return C_Spell.GetSpellLink(tonumber(id)) end)
		return ok and type(DR.Safe(text)) == "string" and DR.Safe(text) or ("[" .. Guide:SpellName(guide, tonumber(id)) .. "]")
	end
	local heads = { all = title, tank = Guide:RoleName("tank"), healer = Guide:RoleName("healer"), dps = L["Damage dealers"],
		melee = Guide:RoleName("melee"), ranged = Guide:RoleName("ranged") }
	local lines = {}
	for _, who in ipairs({ "all", "tank", "healer", "dps", "melee", "ranged" }) do
		for i, n in ipairs(guide.short[who] or {}) do
			local text = type(n) == "string" and n or guide.text[n] or ""
			local head = (who ~= "all" or i == 1) and heads[who] .. ": " or ""
			local line = head .. text:gsub("{(%d+)}", link)
			lines[#lines + 1] = #line <= 250 and line or fit(head .. Guide:Text(guide, n), 250)
		end
	end
	return lines
end

function Page:PostShort()
	DR.Share:PostLines(self:ShortLines())
end

-- The moment on the plan, and the steps where something changed.
function Page:Render()
	if not g then return end
	Stage:Draw(now)
	paintTimeline()
	local step = Guide:StepAt(g, now)
	local _, _, all, own = Guide:Lines(g, now, role)
	if step ~= shownStep or all ~= shownAll or own ~= shownOwn then
		local other = step ~= shownStep
		shownStep, shownAll, shownOwn = step, all, own
		layoutSteps()
		if other then DR:Fire("GUIDE_STEP", step) end
	end
end

function Page:Seek(t)
	if not g then return end
	now = clamp(t, 0, g.dur)
	if now < g.dur and Stage.state == "ended" then Stage:SetState(playing and "playing" or "paused") end
	self:Render()
	paintPlayer()
	DR:Fire("GUIDE_MOVED")
end

function Page:Play()
	if not g then return end
	if now >= g.dur then now = 0 end
	touched = nil
	playing = true
	Stage:SetState("playing")
	self:Render()
	paintPlayer()
	DR:Fire("GUIDE_MOVED")
end

function Page:Pause()
	if not g then return end
	playing = false
	Stage:SetState(now >= g.dur and "ended" or "paused")
	paintPlayer()
	DR:Fire("GUIDE_MOVED")
end

function Page:TogglePlay()
	byHand()
	if playing then self:Pause() else self:Play() end
end

-- A step on or back; back first goes to the start of the step that runs.
function Page:Step(delta)
	if not g then return end
	byHand()
	local i = Guide:StepAt(g, now)
	if delta < 0 and now - g.steps[i][2] > 1.5 then delta = 0 end
	local to = i + delta
	if to > #g.steps then
		self:Seek(g.dur)
		self:Pause()
		return
	end
	self:Seek(momentOf(max(1, to), not playing))
end

-- The boss before or after this one in the route; who watches replays stays with them.
function Page:Boss(delta)
	local boss = bosses[(self.boss or 0) + delta]
	if not boss then return end
	byHand()
	self:Open(dungeon, route, boss.index, self.still, g and g.replay ~= nil)
end

function Page:IsOpen()
	return page ~= nil and page:IsShown()
end

-- What is open: the guide's key, the step, the moment, whether it runs, and the number of the replay (0: the guide).
function Page:State()
	if not self:IsOpen() then return nil end
	return g.key, Guide:StepAt(g, now), now, playing, g.number or 0
end

function Page:Guide()
	return g
end

function Page:Role()
	return role
end

-- What the plan shows from now on: the guide or a replay, from its start.
local function load(film)
	g = film
	player.Line.wide = nil -- its pieces are laid out anew
	now, shownStep, shownAll, shownOwn, touched = 0, nil, nil, nil, nil
	scroll:SetVerticalScroll(0)
	wantScroll = nil
	Page:Paint()
	Page:Layout()
	Stage:SetRole(role)
	Stage:SetGuide(g, title)
end

-- Lets the film that was just loaded run, or stand where one sees what its first step is about.
local function begin(still)
	if not still then return Page:Play() end
	Page:Pause()
	Page:Seek(momentOf(1, true))
end

-- "guide" or "replay", with the number of the replay (the first where none is given); it runs at once. What is open already
-- stays as it is; the raid that plays runs on when it is clicked.
function Page:SetMode(mode, number)
	if not self:IsOpen() then return end
	local open = g.number or 0
	local wanted = mode == "replay" and (number or open > 0 and open or 1) or 0
	if wanted == open then
		if number and not playing and not self.still then self:Play() end
		return
	end
	load(wanted > 0 and Replay:Get(key, wanted) or Guide:Get(key))
	begin(self.still)
	DR:Fire("GUIDE_OPENED", key)
end

local function open(dungeonKey, itsRoute, index, still, replay)
	local stop = itsRoute and itsRoute.stops[index]
	local itsKey = Guide:KeyOf(stop)
	local guide = itsKey and Guide:Get(itsKey)
	if not guide then return false end
	if not DR.Window:IsShown() or DR.Window:IsMini() or DR.Window:GetShownKey() ~= dungeonKey then
		DR.Window:Open(dungeonKey, stop.floor)
		if DR.guideError then return false end -- the page failed when its window came (guarded)
	end
	if not page then build(DR.Window:GetFrame()) end
	key, title, dungeon, route, stopIndex = itsKey, DR:GetStopName(stop), dungeonKey, itsRoute, index
	bosses, Page.boss = Guide:OfRoute(itsRoute), nil
	for i, boss in ipairs(bosses) do
		if boss.key == key then Page.boss = i end
	end
	role = Guide:Role()
	bar.Name:SetText(title)
	bar.Previous:SetEnabled(bosses[(Page.boss or 0) - 1] ~= nil)
	bar.Next:SetEnabled(bosses[(Page.boss or 0) + 1] ~= nil)
	bar.Previous:SetShown(#bosses > 1)
	bar.Next:SetShown(#bosses > 1)
	bar.Face:SetShown(DR.SetFace(bar.Face, guide.npcs.B and guide.npcs.B[3]))
	local fresh = not page:IsShown()
	page:Show()
	if page then DR.Window:SetGuide(true) end
	if not page then return false end -- it failed when it came, or while the window made room for it
	if fresh then
		page.coming = 0
		page:SetAlpha(0)
	end
	load(replay and Replay:Get(key, 1) or guide)
	begin(still)
	DR:Fire("GUIDE_OPENED", key)
	return true
end

-- Opens the guide of a stop, or its replay where that is wanted and there is one; the film runs at once (unless still is
-- given). False where the stop has no guide.
function Page:Open(...)
	return guarded(open, ...)
end

function Page:Close()
	if not self:IsOpen() then return end
	DR:Fire("GUIDE_CLOSING") -- the plan is still there: words that are just typed go on it
	playing = false
	page:Hide()
	GameTooltip:Hide()
	DR.Window:SetGuide(false)
	DR:Fire("GUIDE_CLOSED")
end

DR:On("GUIDE_ROLE", function(new)
	role = new
	if not page then return end
	paintRoles()
	Stage:SetRole(new)
	shownStep = nil
	Page:Render()
end)
-- The window closes, and the page with it. Where the game only hides its whole interface (a film sequence, Alt+Z), the film waits.
DR:On("WINDOW_HIDDEN", function()
	if not Page:IsOpen() then return end
	if not window:IsShown() then
		Page:Close()
	elseif playing then
		Page:Pause()
	end
end)
DR:On("SHOWN_CHANGED", function(key)
	if Page:IsOpen() and key ~= dungeon then Page:Close() end
end)
-- a fight begins: the film waits
DR:On("ENCOUNTER_STARTED", function()
	if Page:IsOpen() and playing then Page:Pause() end
end)
DR:On("SETTINGS_CHANGED", function(key)
	if not page then return end
	if key == "theme" then
		Page:Paint()
		Page:Layout()
	elseif key == "listScale" then
		list:SetScale(DR.db.listScale or 1)
		list:SetWidth(scroll:GetWidth() / list:GetScale())
		layoutSteps()
	end
end)
