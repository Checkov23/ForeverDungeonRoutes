local _, DR = ...
local L = DR.L

-- Window styles with a layout of their own ("Tactics", "Journal", "Gilded" anew): where a style of Theme.lua names a look,
-- that look builds the window around the map itself instead of the header and the sidebar of Window.lua. All looks show the
-- same things and call the same functions (DR.Window.Actions); what they share is here: texts, pictures, buttons, portraits,
-- the run as one table to draw from. A look is a table with
--   Build(frame, view)      its frames, once
--   Layout(w, h, page)      places them and the map (page: "guide", "dungeons", "options" or nil for the map)
--   Refresh(state)          draws the run anew (DR.RunState), Time(state) its times only
--   Hover(index)            the mouse on a stop of the map
--   BuildMini, LayoutMini, RefreshMini                 the small map
--   BuildTracker, RefreshTracker, TrackerTime          the small display (Tracker.lua)

local LOOK = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\look\\"
local MEDIA = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\"
local FONTS = "Interface\\AddOns\\ForeverDungeonRoutes\\fonts\\"
local floor, max, min = math.floor, math.max, math.min

DR.Looks = {}
DR.LookFonts = {
	regular = FONTS .. "RobotoSemiCondensed-Regular.ttf", medium = FONTS .. "RobotoSemiCondensed-Medium.ttf",
	bold = FONTS .. "RobotoSemiCondensed-Bold.ttf", serif = FONTS .. "NotoSerif-Regular.ttf",
	italic = FONTS .. "NotoSerif-Italic.ttf", serifBold = FONTS .. "NotoSerif-Bold.ttf",
}

-- The look of the chosen style, or nil for the styles that only change frames and colours.
function DR.Look()
	return DR.Looks[DR.Theme().look or ""]
end

-- A look draws the whole window. Where one fails, the game gets the error as always, and the window goes on in the style "Gilded
-- (old)" until the next start instead of staying empty. Returns whether it went well, and what the look returned.
function DR.TryLook(look, name, ...)
	if look.failed and name ~= "Leave" then return false end
	local ok, result = pcall(look[name], look, ...)
	if ok then return true, result end
	if not look.failed then
		look.failed = true
		DR.lookError = look.key .. ", " .. name .. ": " .. tostring(result) -- for /fdr report
		DR:Print(L["The window style %s does not work here, so the window shows in the style %s. Please report it with /fdr report."],
			DR.ThemeName(look.key), DR.ThemeName("gilded"))
		C_Timer.After(0, function() DR:SetTheme(DR.db.theme) end) -- not in the middle of what failed
		geterrorhandler()(result)
	end
	return false
end

-- Korean and Chinese letters are not in the fonts the addon brings along: there the game's own font of the client.
local GAME_LETTERS = ({ koKR = true, zhCN = true, zhTW = true })[GetLocale()]

-- The game reads the fonts of an addon in the background and refuses one it does not have yet (SetFont returns false): a text
-- would stay in the game's font for good. So they are asked for here, while the game still loads, and until it has them all a
-- style with a look shows as "Gilded (old)" (DR.Theme), for a moment at most. For one that has not come after half a minute the
-- game's font stands in (Kit:SetFont).
local probes, missing, fontsOk, asked, tries = {}, {}, GAME_LETTERS or false, nil, 0
DR.fontsMissing = missing -- for /fdr report
local function has(file)
	local fs = probes[file] or UIParent:CreateFontString(nil, "BACKGROUND")
	probes[file] = fs
	if fs:SetFont(file, 12, "") == false then return false end
	fs:SetText("Ag")
	return fs:GetStringWidth() > 0 or tries > 3 -- should it say yes too early: without letters there is no width
end

function DR.FontsReady()
	if not fontsOk and asked ~= GetTime() then
		asked = GetTime()
		for _, file in pairs(DR.LookFonts) do
			local ok, yes = pcall(has, file)
			missing[file] = not (ok and yes) or nil
		end
		fontsOk = next(missing) == nil
	end
	return fontsOk
end

local function await()
	tries = tries + 1
	fontsOk = fontsOk or tries > 60
	if not DR.FontsReady() then return C_Timer.After(0.5, await) end
	if DR.db and DR.Look() then DR:SetTheme(DR.db.theme) end
end
if not DR.FontsReady() then C_Timer.After(0.5, await) end

local Kit = {}
Kit.__index = Kit
function DR.NewKit(look)
	return setmetatable({ look = look }, Kit)
end

local function rgb(kit, c)
	if type(c) == "string" then c = kit.look.c[c] end
	return c[1], c[2], c[3], c[4] or 1
end

-- Texts -----------------------------------------------------------------------------------------------------------------

function Kit:SetFont(fs, role, size)
	local file = self.look.fonts[role] or self.look.fonts.text
	if type(file) == "function" then file = file() end
	if GAME_LETTERS or not file or missing[file] then file = STANDARD_TEXT_FONT end
	if fs:SetFont(file, size, "") == false then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
end

function Kit:Text(parent, role, size, color, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	self:SetFont(fs, role, size)
	fs:SetJustifyH(justify or "LEFT")
	fs:SetTextColor(rgb(self, color or "text"))
	fs:SetShadowColor(0, 0, 0, self.look.textShadow or 0)
	return fs
end

function Kit:TextColor(fs, color)
	fs:SetTextColor(rgb(self, color))
end

-- A text in the largest of these sizes that fits the width.
function Kit:FitText(fs, role, text, width, ...)
	fs:SetWidth(0) -- measured without the width it had before
	fs:SetText(text)
	for _, size in ipairs({ ... }) do
		self:SetFont(fs, role, size)
		if fs:GetStringWidth() <= width then return size end
	end
end

-- The largest of the sizes at which a text of this width needs no more than so many lines; the last one if none does. Returns
-- whether every word fits the width.
function Kit:FitLines(fs, role, text, width, lines, ...)
	local one, longest
	fs:SetText(text)
	fs:SetMaxLines(0)
	for _, size in ipairs({ ... }) do
		self:SetFont(fs, role, size)
		fs:SetWidth(0)
		one, longest = fs:GetStringHeight(), 0
		-- a word wider than the line would be broken in the middle
		for word in text:gmatch("%S+") do
			fs:SetText(word)
			longest = max(longest, fs:GetStringWidth())
		end
		fs:SetText(text)
		fs:SetWidth(width)
		if longest <= width and fs:GetStringHeight() < one * (lines + 0.5) then break end
	end
	fs:SetMaxLines(lines)
	return longest <= width
end

-- Surfaces --------------------------------------------------------------------------------------------------------------

function Kit:Fill(parent, color, layer, sub)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
	t:SetColorTexture(rgb(self, color))
	return t
end

function Kit:Recolor(texture, color, alpha)
	local r, g, b, a = rgb(self, color)
	texture:SetColorTexture(r, g, b, alpha or a)
end

function Kit:Image(parent, name, layer, sub, color)
	local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
	t:SetTexture(name:find("\\", 1, true) and name or LOOK .. name, "CLAMP", "CLAMP", "TRILINEAR")
	if color then t:SetVertexColor(rgb(self, color)) end
	return t
end

function Kit:Tint(texture, color, alpha)
	local r, g, b, a = rgb(self, color)
	texture:SetVertexColor(r, g, b, alpha or a)
end

-- A shape cut in nine parts, so that its corners keep their size. out: how far it reaches beyond its frame.
local Slices = {}
Slices.__index = Slices
function Slices:SetColor(color, alpha)
	local r, g, b, a = rgb(self.kit, color)
	for _, t in ipairs(self) do t:SetVertexColor(r, g, b, alpha or a) end
end
function Slices:SetShown(on)
	for _, t in ipairs(self) do t:SetShown(on) end
end

function Kit:Slices(parent, name, corner, layer, sub, color, out, cut)
	out, cut = out or 0, cut or 0.25
	local s, u = setmetatable({ kit = self }, Slices), { 0, cut, 1 - cut, 1 }
	for row = 1, 3 do
		for col = 1, 3 do
			local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
			t:SetTexture(LOOK .. name, "CLAMP", "CLAMP", "TRILINEAR")
			t:SetTexCoord(u[col], u[col + 1], u[row], u[row + 1])
			local left, right = col == 1 and -out or col == 2 and corner - out or nil, col == 3 and out or col == 2 and -(corner - out) or nil
			local top, bottom = row == 1 and out or row == 2 and -(corner - out) or nil, row == 3 and -out or row == 2 and corner - out or nil
			if col == 2 and row == 2 then
				t:SetPoint("TOPLEFT", left, top)
				t:SetPoint("BOTTOMRIGHT", right, bottom)
			elseif col == 2 then
				local side = row == 1 and "TOP" or "BOTTOM"
				t:SetPoint(side .. "LEFT", left, top or bottom)
				t:SetPoint(side .. "RIGHT", right, top or bottom)
				t:SetHeight(corner)
			elseif row == 2 then
				local side = col == 1 and "LEFT" or "RIGHT"
				t:SetPoint("TOP" .. side, left or right, top)
				t:SetPoint("BOTTOM" .. side, left or right, bottom)
				t:SetWidth(corner)
			else
				t:SetPoint((row == 1 and "TOP" or "BOTTOM") .. (col == 1 and "LEFT" or "RIGHT"), left or right, top or bottom)
				t:SetSize(corner, corner)
			end
			s[#s + 1] = t
		end
	end
	if color then s:SetColor(color) end
	return s
end

-- A panel with round corners: its fill and, where given, its edge.
function Kit:Round(parent, radius, fill, line, sub)
	parent.Ground = self:Slices(parent, "round", radius, "BACKGROUND", sub or 0, fill)
	if line then parent.Edge = self:Slices(parent, "round-line", radius, "BORDER", sub or 0, line) end
	return parent
end

function Kit:Shadow(parent, size, alpha, sub, layer)
	local s = self:Slices(parent, "round-shadow", size * 1.6, layer or "BACKGROUND", sub or -8, { 0, 0, 0, alpha or 0.6 }, size, 0.45)
	s[5]:Hide() -- only around it: a ground may be see-through
	return s
end

-- One unit thick, but never less than a point of the screen: with the interface drawn small, the game leaves out thinner lines.
-- Measured again when the player changes the scale of the interface or the size of the screen.
local thin = {} -- [line] = upright
function Kit.Thin(t, upright)
	thin[t] = upright or false
	local one = PixelUtil.GetNearestPixelSize(1, t:GetParent():GetEffectiveScale(), 1)
	if upright then t:SetWidth(one) else t:SetHeight(one) end
end
local scaled = CreateFrame("Frame")
scaled:RegisterEvent("UI_SCALE_CHANGED")
scaled:RegisterEvent("DISPLAY_SIZE_CHANGED")
scaled:SetScript("OnEvent", function()
	for t, upright in pairs(thin) do Kit.Thin(t, upright) end
end)

-- A line along one side of a frame.
function Kit:Line(parent, side, color, layer, inset, sub)
	local t = self:Fill(parent, color, layer or "BORDER", sub)
	inset = inset or 0
	if side == "TOP" or side == "BOTTOM" then
		t:SetPoint(side .. "LEFT", inset, 0)
		t:SetPoint(side .. "RIGHT", -inset, 0)
		self.Thin(t)
	else
		t:SetPoint("TOP" .. side, 0, -inset)
		t:SetPoint("BOTTOM" .. side, 0, inset)
		self.Thin(t, true)
	end
	return t
end

-- Mouse -------------------------------------------------------------------------------------------------------------------

function Kit.Tip(owner, title, text, anchor)
	GameTooltip:SetOwner(owner, anchor or "ANCHOR_TOP")
	GameTooltip:SetText(title, 1, 0.82, 0)
	if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
	GameTooltip:Show()
end

-- A button that knows whether the mouse is on it and whether it is pressed; look.PaintButton (or its own Paint) draws it.
-- opts: text, icon, kind ("primary", "plain", "bare"), size, height, onClick, tip (text or function), tipText, anchor.
function Kit:Button(parent, opts)
	local b = CreateFrame("Button", nil, parent)
	b.opts, b.kit = opts, self
	b.Icon, b.Label, b.Arrow, b.Ground, b.Edge = false, false, false, false, false -- what this one has comes below
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local size = opts.size or 12
	if opts.icon then
		b.Icon = self:Image(b, opts.icon, "ARTWORK")
		b.iconSize = opts.iconSize or size + 2
		b.Icon:SetSize(b.iconSize, b.iconSize)
	end
	if opts.text then
		b.Label = self:Text(b, opts.role or "strong", size, "text", "CENTER")
		b.Label:SetWordWrap(false)
	end
	if self.look.BuildButton then self.look:BuildButton(b) end
	b.Paint = opts.paint or function(x) self.look:PaintButton(x) end
	local function set(field, value)
		return function(x, ...)
			x[field] = value
			x:Paint()
			if field ~= "over" then return end
			if value and opts.tip then
				local title, text = opts.tip, opts.tipText
				if type(title) == "function" then title, text = title(x) end
				if title then Kit.Tip(x, title, text, opts.anchor) end
			elseif not value then
				GameTooltip:Hide()
			end
			if opts.onHover then opts.onHover(x, value) end
		end
	end
	local leave = set("over", false)
	b:SetScript("OnEnter", set("over", true))
	b:SetScript("OnLeave", leave)
	b:SetScript("OnMouseDown", set("down", true))
	b:SetScript("OnMouseUp", set("down", false))
	b:SetScript("OnEnable", b.Paint)
	b:SetScript("OnDisable", function(x) -- off under the mouse: from here on the game does not say that it leaves
		x.down = false
		if x.over then leave(x) else x:Paint() end
	end)
	b:SetScript("OnClick", function(x, mouse)
		if opts.onClick then opts.onClick(x, mouse) end
		if x:IsVisible() then x:Paint() end
	end)
	function b:SetLabel(text)
		if self.Label then self.Label:SetText(text) end
		self:Fit()
	end
	-- the width its text and icon need
	function b:Fit(least)
		local icon = self.Icon and self.Icon:IsShown() and self.iconSize or 0
		local text = self.Label and (self.Label:GetText() or "") ~= "" and self.Label:GetStringWidth() or 0
		local gap = icon > 0 and text > 0 and 6 or 0
		local pad = opts.pad or 12
		self.need = floor(icon + gap + text + 2 * pad + 0.5)
		self:SetWidth(max(least or opts.least or 0, self.need))
		if self.Label then
			self.Label:ClearAllPoints()
			self.Label:SetPoint("CENTER", (icon + gap) / 2, 0)
		end
		if self.Icon then
			self.Icon:ClearAllPoints()
			if text > 0 then
				self.Icon:SetPoint("RIGHT", self.Label, "LEFT", -gap, 0)
			else
				self.Icon:SetPoint("CENTER")
			end
		end
	end
	b:SetHeight(opts.height or 26)
	if opts.text and opts.text ~= true then b.Label:SetText(opts.text) end
	b:Fit()
	if opts.box then b:SetSize(opts.box, opts.box) end
	b:Paint()
	return b
end

-- A picture of a boss --------------------------------------------------------------------------------------------------------

-- A round place for a face: the boss as the game draws it, for a stop without one its number or a sign.
function Kit:Portrait(parent, size)
	local p = CreateFrame("Frame", nil, parent)
	p:SetSize(size, size)
	p.Back = self:Image(p, MEDIA .. "circle", "BACKGROUND", 1, "faceBack")
	p.Back:SetPoint("CENTER")
	p.Face = p:CreateTexture(nil, "ARTWORK", nil, 1)
	p.Face:SetPoint("CENTER")
	p.Sign = self:Image(p, "i-skull", "ARTWORK", 2, "soft")
	p.Sign:SetPoint("CENTER")
	p.Label = self:Text(p, "bold", 12, "soft", "CENTER")
	p.Label:SetPoint("CENTER", 0, 0)
	p.part = 0.9 -- of its size the face takes
	function p:SetPart(part) self.part = part self:Resize(self:GetWidth()) end
	function p:Resize(to)
		self:SetSize(to, to)
		self.Back:SetSize(to * self.part, to * self.part)
		self.Face:SetSize(to * self.part, to * self.part)
		self.Sign:SetSize(to * 0.5, to * 0.5)
	end
	local kit = self
	function p:Set(stop, plainSigns)
		local shown = DR.SetFace(self.Face, stop.face) -- set once more when the game has loaded it (MapView.lua)
		self.Face:SetShown(shown)
		local sign = not shown and stop.kind ~= "boss" and (stop.kind == "rare" and "i-star" or "i-plus") or nil
		if sign then self.Sign:SetTexture(LOOK .. sign, "CLAMP", "CLAMP", "TRILINEAR") end
		self.Sign:SetShown(sign ~= nil and not plainSigns)
		self.Label:SetText(not shown and not sign and stop.label or "")
		kit:SetFont(self.Label, "bold", max(9, floor(self:GetWidth() * 0.36)))
		return shown
	end
	p:Resize(size)
	return p
end

-- A list that scrolls, with a thin bar where it does not fit --------------------------------------------------------------------

function Kit:Scroll(parent)
	local s = CreateFrame("ScrollFrame", nil, parent)
	s:SetPoint("TOPLEFT") -- what is on it is measured before it is placed
	local child = CreateFrame("Frame", nil, s)
	child:SetSize(10, 10)
	s:SetScrollChild(child)
	s.Child = child
	-- the bar stands beside the list, outside what the scroll frame cuts off
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetPoint("TOPLEFT", s, "TOPRIGHT", 4, 0)
	bar:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", 4, 0)
	bar:SetWidth(3)
	bar.Track = self:Fill(bar, "track", "BACKGROUND")
	bar.Track:SetAllPoints()
	bar.Thumb = self:Fill(bar, "thumb", "ARTWORK")
	bar.Thumb:SetWidth(3)
	s.Bar = bar
	s.contentHeight = 10
	function s:Range() return max(0, self.contentHeight - self:GetHeight()) end
	function s:To(v)
		v = DR.Clamp(v, 0, self:Range())
		self:SetVerticalScroll(v)
		local h, range = self:GetHeight(), self:Range()
		bar:SetShown(range > 1)
		if range > 1 and h > 0 then
			local part = max(18, h * h / self.contentHeight)
			bar.Thumb:SetHeight(part)
			bar.Thumb:ClearAllPoints()
			bar.Thumb:SetPoint("TOP", 0, -(h - part) * v / range)
		end
	end
	function s:Content(width, height)
		self.contentHeight = max(1, height)
		child:SetSize(width, max(1, height))
		self:To(self:GetVerticalScroll())
	end
	-- brings a part of the content into view
	function s:Reveal(top, height, margin)
		margin = margin or 0
		local at, h = self:GetVerticalScroll(), self:GetHeight()
		if top - margin < at then
			self:To(top - margin)
		elseif top + height + margin > at + h then
			self:To(top + height + margin - h)
		end
	end
	-- shows or hides the list with its bar
	function s:Display(on)
		self:SetShown(on)
		bar:SetShown(on and self:Range() > 1)
	end
	s:EnableMouseWheel(true)
	s:SetScript("OnMouseWheel", function(x, delta) x:To(x:GetVerticalScroll() - delta * (x.step or 44)) end)
	return s
end

-- The run to draw --------------------------------------------------------------------------------------------------------------

function DR.RunState(key, floorID)
	local dungeon = DR:GetDungeon(key)
	if not dungeon then return nil end
	local route = DR:GetActiveRoute(key)
	local level = DR.PlayerLevel()
	local s = {
		key = key, dungeon = dungeon, name = DR:GetKeyName(key), raid = dungeon.raid == true, floor = floorID, floors = {}, route = route,
		range = DR:GetLevelRange(key), level = DR:GetLevelText(key), levelColor = DR:GetLevelColor(key, level), zone = DR:GetEntranceZone(key),
		inside = key == DR.currentKey, routeName = route and DR:GetRouteName(route) or L["No route yet"], stops = {},
		editing = route ~= nil and DR.Editor:IsEditing(key, route), builtIn = route ~= nil and DR:IsBuiltIn(route), done = 0, total = 0, optional = 0, rare = 0,
	}
	for i, id in ipairs(dungeon.floors) do
		s.floors[i] = { id = id, name = DR:GetFloorName(id), index = i }
		if id == floorID then s.floorIndex = i end
	end
	s.floorIndex = s.floorIndex or 1
	if route then
		local labels = DR:GetStopLabels(route)
		s.nextIndex = DR:GetNextStopIndex(key, route)
		s.done, s.total, s.optional, s.rare = DR:CountBosses(key, route)
		for i, stop in ipairs(route.stops) do
			local room = stop.floor and DR.Room:At(key, stop.floor, stop.x, stop.y)
			s.stops[i] = {
				index = i, label = labels[i], name = DR:GetStopName(stop), note = DR.LocText(stop, "note") or "", kind = stop.kind or "boss", floor = stop.floor,
				done = DR:IsStopDone(key, route, i) and true or false, next = i == s.nextIndex, here = DR.OnFloor(stop, floorID),
				room = room and DR.LocText(room, "name") or nil, face = DR.BossDisplay and DR.BossDisplay(dungeon.instanceID, stop) or nil,
				guide = DR.GuidePage ~= nil and DR.Guide ~= nil and DR.Guide:KeyOf(stop) ~= nil, auto = stop.encounters ~= nil,
				goals = DR.db.showQuests ~= false and DR.QuestGoals and DR.QuestGoals:AtStop(key, stop) or nil,
			}
		end
		s.nextStop = s.nextIndex and s.stops[s.nextIndex] or nil
	end
	s.finished = s.total > 0 and s.nextStop == nil
	DR.RunTimes(s)
	s.begun = route ~= nil and (s.time ~= nil or s.done + s.optional + s.rare > 0) -- there is something a new run clears
	return s
end

-- Its times: started and how long, finished, best.
function DR.RunTimes(s)
	local started, finished, best = DR:GetRunTimes(s.key)
	s.running = started ~= nil and finished == nil
	s.time = started and DR.FormatDuration((finished or time()) - started) or nil
	s.best = best and DR.FormatDuration(best) or nil
	return s
end

-- A heading in capitals, for the letters of all the addon's languages that have them (string.upper knows A to Z only).
function DR.Caps(text)
	return (text:upper():gsub("\195([\160-\182\184-\190])", function(x) return "\195" .. string.char(x:byte() - 32) end)
		:gsub("\208([\176-\191])", function(x) return "\208" .. string.char(x:byte() - 32) end)
		:gsub("\209([\128-\143])", function(x) return "\208" .. string.char(x:byte() + 32) end):gsub("\209\145", "\208\129"))
end

-- The level range in the colour of its difficulty for this character.
function DR.LevelTinted(s, text)
	return s.levelColor and ("|cff" .. s.levelColor .. text .. "|r") or text
end

-- The quests of the log a stop is for, as one text in the colours of their marks on the map; nil without one.
-- shade: turns a colour (hex) into another, for a light ground.
function DR.QuestText(stop, shade)
	if not stop.goals then return nil end
	local lines, seen = {}, {}
	for _, goal in ipairs(stop.goals) do
		local quest = goal.quest
		if not seen[quest.id] then
			seen[quest.id] = true
			local color = DR.QuestGoals:Colors({ goal })
			local hex = ("%02x%02x%02x"):format(floor(color[1] * 255), floor(color[2] * 255), floor(color[3] * 255))
			lines[#lines + 1] = "|cff" .. (shade and shade(hex) or hex) .. (quest.title or L["Quest"]) .. "|r"
		end
	end
	return table.concat(lines, "\n"), #lines
end

-- What a dungeon's card tells: how far its run is and the best time.
function DR.CardState(dungeon)
	local key = dungeon.key
	local route = DR:GetActiveRoute(key)
	local done, total = 0, 0
	if route then done, total = DR:CountBosses(key, route) end
	local best = DR.db.best[key]
	return { key = key, name = DR:GetKeyName(key), raid = dungeon.raid == true, range = DR:GetLevelRange(key), levelColor = DR:GetLevelColor(key, DR.PlayerLevel()),
		zone = DR:GetEntranceZone(key), done = done, total = total, best = best and DR.FormatDuration(best) or nil, here = key == DR.currentKey,
		level = DR:GetLevelText(key) }
end

-- A stop as a button: what a click and the mouse do on it is the same in every look and in the list of the other styles.
function Kit:StopButton(parent, anchor)
	local b = CreateFrame("Button", nil, parent)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", function(x, mouse) DR.Window.Actions.click(x.index, x.guided, mouse) end)
	b:SetScript("OnEnter", function(x)
		x.over = true
		x:Paint()
		DR:Fire("HIGHLIGHT_STOP", x.index)
		if not x.quiet then DR.Window.Actions.tip(x, x, anchor) end
	end)
	b:SetScript("OnLeave", function(x)
		x.over = false
		x:Paint()
		DR:Fire("HIGHLIGHT_STOP", nil)
		GameTooltip:Hide()
	end)
	-- a small button on it that also counts as the mouse on the stop (the tick, the guide)
	function b:Part(tip, onClick)
		local p = CreateFrame("Button", nil, b)
		p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		p:SetScript("OnClick", function(_, mouse)
			if mouse == "RightButton" or IsAltKeyDown() or IsShiftKeyDown() then
				DR.Window.Actions.click(b.index, b.guided, mouse)
			else
				onClick(b)
			end
		end)
		p:SetScript("OnEnter", function(x)
			x.over, b.over = true, true
			b:Paint()
			DR:Fire("HIGHLIGHT_STOP", b.index)
			Kit.Tip(x, tip(b))
		end)
		p:SetScript("OnLeave", function(x)
			x.over, b.over = false, false
			b:Paint()
			DR:Fire("HIGHLIGHT_STOP", nil)
			GameTooltip:Hide()
		end)
		return p
	end
	-- takes over a stop of the run
	function b:SetStop(stop)
		self.stop, self.index = stop, stop.index
		self.stopName, self.note, self.floor, self.otherFloor = stop.name, stop.note, stop.floor, not stop.here
		self.questGoals, self.auto, self.guided = stop.goals, stop.auto, stop.guide and DR.db.bossClick ~= "done"
	end
	return b
end

function DR.KitTip(b)
	return b.stop.done and L["Remove the checkmark"] or L["Mark as done"]
end

-- The dot of quest goals at a stop (Quests.lua), with a dark edge.
function Kit:QuestDot(parent, size)
	local dot = {}
	dot.Edge = self:Image(parent, MEDIA .. "circle", "OVERLAY", 5, { 0.03, 0.03, 0.03, 0.95 })
	dot.Edge:SetSize(size + 3, size + 3)
	dot.Mark = self:Image(parent, MEDIA .. "circle", "OVERLAY", 6)
	dot.Mark:SetSize(size, size)
	dot.Mark:SetPoint("CENTER", dot.Edge)
	function dot:Set(goals)
		DR.PaintQuestMark(self.Mark, goals, 7)
		self.Edge:SetShown(goals ~= nil)
	end
	return dot
end

-- The toolbar for editing a route in the drawing of a look: the four tools, what a click does with the chosen one, and undo,
-- delete, done. kinds: the kinds of button for a tool and for the row below. bar:Place(width, room): in a low window what a click
-- does stands in the tooltip of the tool instead.
local EDIT_ART = { main = "i-route", side = "i-branch", stop = "i-pin", note = "i-edit" }
function Kit:EditBar(parent, opts)
	local bar = CreateFrame("Frame", nil, parent)
	bar.Tools, bar.kit = {}, self
	for i, tool in ipairs(DR.Editor.tools) do
		bar.Tools[i] = self:Button(bar, { icon = opts.icons ~= false and (opts.art or EDIT_ART)[tool] or nil, iconSize = 14, text = L[DR.Editor.toolLabels[tool]],
			size = opts.size, role = opts.role, kind = opts.tool or "chip", height = opts.height or 28, pad = 8,
			onClick = function() DR.Editor:SetTool(tool) end,
			tip = function() if not bar.Hint:IsShown() then return L[DR.Editor.toolLabels[tool]], L[DR.Editor.toolHints[tool]] end end })
		bar.Tools[i].tool = tool
	end
	bar.Hint = self:Text(bar, "text", opts.hintSize or 12, "second")
	bar.Hint:SetSpacing(3)
	bar.Undo = self:Button(bar, { text = L["Undo"], size = opts.size, role = opts.role, kind = opts.act or "plain", height = opts.height or 28, onClick = function() DR.Editor:Undo() end })
	bar.Delete = self:Button(bar, { text = L["Delete piece"], size = opts.size, role = opts.role, kind = opts.act or "plain", height = opts.height or 28,
		onClick = function() DR.Editor:DeleteActivePath() end })
	bar.Done = self:Button(bar, { icon = "i-check", iconSize = 13, text = L["Done"], size = opts.size, role = opts.doneRole or "bold", kind = "primary", height = opts.height or 28,
		onClick = function() DR.Editor:Stop() end })
	function bar:Place(width, room)
		local now = DR.Editor:ToolState()
		if not now then return end
		local high, gap = opts.height or 28, 6
		local half = floor((width - gap) / 2)
		for i, b in ipairs(self.Tools) do
			b.on = b.tool == now.tool
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", (i - 1) % 2 * (half + gap), -floor((i - 1) / 2) * (high + gap))
			if b.Icon then -- a long word takes the place of the sign
				b.Icon:Show()
				b:Fit()
				b.Icon:SetShown(b.need <= half)
			end
			b:Fit()
			b:SetWidth(half)
			b:Paint()
		end
		local y = -2 * (high + gap) - 6
		self.Hint:SetText(now.hint)
		self.Hint:ClearAllPoints()
		self.Hint:SetPoint("TOPLEFT", 0, y)
		self.Hint:SetWidth(width)
		self.Undo:SetEnabled(DR.Editor:CanUndo())
		self.Delete:SetEnabled(now.piece)
		-- in one row where they fit, "Done" below them where not
		local below, x = high, 0
		for _, b in ipairs({ self.Undo, self.Delete, self.Done }) do
			b:Fit()
			if x > 0 and x + b.need > width then below, x = below + high + gap, 0 end
			x = x + b.need + gap
		end
		local hint = self.Hint:GetStringHeight() + 12
		self.Hint:SetShown(-y + hint + below <= room)
		if self.Hint:IsShown() then y = y - hint end
		x = 0
		for _, b in ipairs({ self.Undo, self.Delete, self.Done }) do
			if x > 0 and x + b.need > width then x, y = 0, y - high - gap end
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", x, y)
			b:Paint()
			x = x + b.need + gap
		end
		self:SetSize(width, -y + high)
	end
	return bar
end

-- The signs and buttons of the map in the drawing of a look --------------------------------------------------------------------

local TOOLS = { "stopToggle", "questToggle", "lock", "help", "locate" }
local TOOL_ART = { stopToggle = "i-list", questToggle = "i-quest", lock = "i-lock", help = "i-help", locate = "i-target" }
local TOOL_OLD = { stopToggle = { "Back", "Icon" }, questToggle = { "Back", "Text" }, lock = { "Back", "Body", "Shackle" },
	help = { "Back", "Text" }, locate = { "Back", "Icon" } }

local function dress(view)
	for _, name in ipairs(TOOLS) do
		local b = view[name]
		if not b.lookIcon then
			b.lookGround = b:CreateTexture(nil, "BACKGROUND", nil, 2)
			b.lookGround:SetAllPoints()
			b.lookIcon = b:CreateTexture(nil, "ARTWORK", nil, 4)
			b.lookIcon:SetTexture(LOOK .. TOOL_ART[name], "CLAMP", "CLAMP", "TRILINEAR")
			b.lookIcon:SetPoint("CENTER")
			b:HookScript("OnEnter", function() b.over = true view:PaintTools() end)
			b:HookScript("OnLeave", function() b.over = false view:PaintTools() end)
		end
	end
	local switch = view.artSwitch
	if not switch.dressed then
		switch.dressed = true
		for _, s in ipairs(switch.segments) do
			s:HookScript("OnEnter", function() s.over = true view:PaintTools() end)
			s:HookScript("OnLeave", function() s.over = false view:PaintTools() end)
		end
	end
end

-- The map's frame cuts off what lies outside it: where its buttons stand beside the map they need another parent.
local function moveTo(b, parent, level)
	if b:GetParent() ~= parent then b:SetParent(parent) end
	b:SetFrameLevel(level)
end
DR.MoveTool = moveTo

-- Takes the map's buttons over for a look, or gives them back.
function DR.DressTools(view, look)
	dress(view)
	for _, name in ipairs(TOOLS) do
		local b = view[name]
		b.lookIcon:SetShown(look ~= nil)
		b.lookGround:SetShown(look ~= nil)
		b.Highlight:SetAlpha(look and 0 or 1)
		for _, part in ipairs(TOOL_OLD[name]) do b[part]:SetShown(look == nil) end
		b:SetSize(26, 26)
		if not look then moveTo(b, view.frame, view.frame:GetFrameLevel() + 40) end
	end
	local switch = view.artSwitch
	if not look then moveTo(switch, view.frame, view.frame:GetFrameLevel() + 40) end
	switch.Back:SetShown(look == nil)
	for _, s in ipairs(switch.segments) do s.Highlight:SetAlpha(look and 0 or 1) end
	if look then return view:PaintTools() end
	for name, at in pairs({ locate = { "BOTTOMRIGHT", -6, 6 }, lock = { "RIGHT", view.help, "LEFT", -4, 0 },
		questToggle = { "RIGHT", view.lock, "LEFT", -4, 0 }, stopToggle = { "RIGHT", view.questToggle, "LEFT", -4, 0 } }) do
		view[name]:ClearAllPoints()
		view[name]:SetPoint(unpack(at))
	end
	switch:ClearAllPoints()
	switch:SetPoint("TOPLEFT", 8, -8)
	switch:SetSize(switch.wide, 20)
	local x = 0
	for _, s in ipairs(switch.segments) do
		s.Text:SetFontObject(GameFontHighlightSmall)
		s.Text:SetShadowColor(0, 0, 0, 1)
		s.On:SetColorTexture(0.85, 0.62, 0.22, 0.32)
		s:SetSize(s.wide, 20)
		s:ClearAllPoints()
		s:SetPoint("TOPLEFT", switch, "TOPLEFT", x, 0)
		x = x + s.wide
	end
	for _, name in ipairs({ "status", "legend", "credit", "newMap" }) do
		local fs = view[name]
		fs:SetFontObject(GameFontHighlightSmall)
		fs:SetShadowColor(0, 0, 0, 1)
		fs:ClearAllPoints()
		fs:SetWidth(0)
		view[name .. "Back"]:SetColorTexture(0.05, 0.05, 0.06, 0.85)
	end
	view.status:SetTextColor(1, 0.86, 0.5)
	view.status:SetPoint("BOTTOMLEFT", 14, 13)
	view.credit:SetTextColor(0.85, 0.85, 0.85)
	view.credit:SetPoint("TOPRIGHT", -14, -13)
	view.newMap:SetTextColor(1, 0.86, 0.5)
	view.legend:SetTextColor(0.45, 0.78, 1)
end

-- What every look does the same -------------------------------------------------------------------------------------------------

local Base = {}
Base.__index = Base

function DR.NewLook(key, look)
	DR.Looks[key] = setmetatable(look, Base)
	look.key = key
	look.kit = DR.NewKit(look)
	return look
end

function Base:Enter(frame, view)
	self.frame, self.view = frame, view
	if not self.Root then
		self.Root = CreateFrame("Frame", nil, frame)
		self.Root:SetAllPoints()
		self.Root:SetFrameLevel(frame:GetFrameLevel() + 2)
		self:Build(self.Root, view)
	end
	self.Root:Show()
	frame:SetBackdrop(nil)
	frame:SetClampRectInsets(0, 0, 0, 0)
end

function Base:Leave()
	self.Root:Hide()
	self.frame.Grip:SetFrameLevel(self.frame:GetFrameLevel() + 50)
	DR.SetBoxAlpha(self.frame, 0.96) -- its ground comes back
end

-- Whether the map stands in the window, not in the small map.
function Base:HasMap()
	return self.view.frame:GetParent() == self.frame
end

function Base:Hover() end

-- Places the map's buttons in a row or a column, from its first corner: place(button, i) for those shown. parent: where they
-- stand when not on the map.
function Base:EachTool(view, place, parent)
	local n = 0
	for _, name in ipairs(TOOLS) do
		local b = view[name]
		moveTo(b, parent or view.frame, view.frame:GetFrameLevel() + 41)
		if b:IsShown() then
			n = n + 1
			b:ClearAllPoints()
			place(b, n)
		end
	end
	return n
end

-- The words on the small map: the room's name at its lower edge, whose map it is at the upper one, below the switch of the maps (switch:
-- its width) where that stands on the map and leaves no room beside it. x, y: their distance from the edges. Returns how much is taken
-- at the upper edge.
function Base:MiniWords(view, x, y, switch)
	local map, status, credit = view.frame, view.status, view.credit
	local room = max(1, (map:GetWidth() or 0) - 2 * x)
	for _, fs in ipairs({ status, credit }) do
		fs:ClearAllPoints()
		fs:SetWidth(0)
		if fs:GetStringWidth() > room then fs:SetWidth(room) end
	end
	status:SetPoint("BOTTOMLEFT", map, "BOTTOMLEFT", x, y)
	local taken = switch and 24 or 0
	if not credit:IsShown() then return taken end
	if switch and switch + 20 + credit:GetStringWidth() <= room then taken = 0 end
	credit:SetPoint("TOPRIGHT", map, "TOPRIGHT", -x, -y - taken)
	return taken + 24
end

-- The colours of the map's buttons: on, off and under the mouse.
function Base:PaintTools(view)
	local kit, db = self.kit, DR.db
	local on = { stopToggle = db.showStops ~= false, questToggle = db.showQuests ~= false, lock = db.lockWindow == true,
		locate = DR:CentersMe() and true or false }
	view.lock.lookIcon:SetTexture(LOOK .. (on.lock and "i-lock" or "i-unlock"), "CLAMP", "CLAMP", "TRILINEAR")
	for _, name in ipairs(TOOLS) do
		local b = view[name]
		if not b.lookIcon then return end
		for _, part in ipairs(TOOL_OLD[name]) do b[part]:Hide() end
		b.lookIcon:SetSize(self.toolIcon or 15, self.toolIcon or 15)
		kit:Tint(b.lookIcon, b.over and "toolOver" or on[name] and "toolOn" or "tool")
		kit:Recolor(b.lookGround, "toolGround", b.over and 1 or 0)
	end
	for _, s in ipairs(view.artSwitch.segments) do
		kit:SetFont(s.Text, "strong", self.switchFont or 11)
		s.Text:SetShadowColor(0, 0, 0, 0)
		kit:TextColor(s.Text, s.On:IsShown() and "switchOn" or s.over and "toolOver" or "tool")
		kit:Recolor(s.On, "switchGround")
	end
end

-- The level beside the dungeon's name in the head of the small map: its name only where most of it can be read, else its number
-- alone, and nothing where that has no room either.
function Base:FitLevel(fs, level, room)
	fs:SetWidth(0) -- measured without the width it had before
	fs:SetText(level)
	if fs:GetStringWidth() * 0.75 > room then fs:SetText(level:match("^%d+/%d+") or "") end
	local wide = fs:GetStringWidth()
	fs:SetShown(room > wide * 0.75)
	if wide > room then fs:SetWidth(max(1, room)) end
end

-- The widths of the switch between the two maps for the look's font; height as given.
function Base:SizeSwitch(view, height, pad)
	local x = 0
	for _, s in ipairs(view.artSwitch.segments) do
		self.kit:SetFont(s.Text, "strong", self.switchFont or 11)
		local w = floor(s.Text:GetStringWidth() + 2 * pad + 0.5)
		s:SetSize(w, height)
		s:ClearAllPoints()
		s:SetPoint("TOPLEFT", view.artSwitch, "TOPLEFT", x, 0)
		x = x + w
	end
	view.artSwitch:SetSize(x, height)
	return x
end
