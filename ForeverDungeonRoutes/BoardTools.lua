local _, DR = ...
local L = DR.L
local Guide, Stage, Page, Board, Share = DR.Guide, DR.GuideStage, DR.GuidePage, DR.Board, DR.Share

-- Drawing on the plan of a boss guide (since 1.8.0): shows what is on its board (Board.lua) and has the tools for it. They
-- stay behind one button, "Draw", that only those see who may draw. With it open the tools stand over the plan and the eight
-- raid marks beside it; in a group everything shows on the plans of all who look on. A small window tells the others when
-- somebody begins to explain a boss, the chip beside the button says who sees what.

local Tools = {}
DR.BoardTools = Tools

local MEDIA = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\"
local ART = MEDIA .. "guide\\"
local INSIDE = 0.985 -- the shapes fill this much of half their picture, as on the stage
local EDGE = 1.3     -- the dark edge around everything drawn, in pixels
local REVEAL = 0.4   -- so long a stroke of somebody else takes to appear
local POINT_TIME = 1.8
local REACH = 7      -- so close to a line the mouse is on it
local BLACK, WHITE = { 0, 0, 0 }, { 1, 1, 1 }

local floor, ceil, min, max, abs, sqrt, rad, sin, cos = math.floor, math.ceil, math.min, math.max, math.abs, math.sqrt, math.rad, math.sin, math.cos
local clamp = DR.Clamp
local take, paint, stroke = Stage.Take, Stage.Paint, Stage.Stroke

local ink, marks, hand           -- what is drawn, the raid marks over it, and what the hand does right now
local bar, strip, right, writing -- the tools, the marks to take, the buttons on the page's bar, the field for words
local tool, color = "p", 1
local held                       -- the raid mark that hangs at the mouse
local grabbed                    -- a mark of the plan while it is moved: its number and from where
local draft                      -- what is being drawn, places in yards
local wiping = false             -- the eraser is down
local along = false              -- the tools are open to draw on the board of somebody else's talk
local drawn                      -- the board that is on the plan now
local hovered                    -- what the eraser would take
local points = {}                -- "look here"
local dirty = false              -- the board has to be drawn anew
local known = {}                 -- the tools used this session: their hint is no longer needed
local toast, told = nil, {}      -- the small window, and the talks it told of

-- Shapes ---------------------------------------------------------------------------------------------------------------

-- A soft line through the points of a stroke, with just as many pieces as the eye needs; sharp corners stay sharp. In yards,
-- worked out once for each stroke.
local function curveOf(item)
	if item.curve then return item.curve end
	local x, y, n = item.x, item.y, #item.x
	local cx, cy = { x[1] }, { y[1] }
	if n > 2 then
		local d, ux, uy = {}, {}, {} -- length and direction of each piece
		for i = 1, n - 1 do
			d[i] = max(0.001, Guide.Distance(x[i], y[i], x[i + 1], y[i + 1]))
			ux[i], uy[i] = (x[i + 1] - x[i]) / d[i], (y[i + 1] - y[i]) / d[i]
		end
		-- the direction in a point: between its two pieces, at a corner each piece keeps its own
		local function direction(i, piece)
			local a, b = i - 1, i
			if a < 1 or b > n - 1 or ux[a] * ux[b] + uy[a] * uy[b] < 0.26 then return ux[piece], uy[piece] end
			local s = d[a] + d[b]
			return (x[i + 1] - x[i - 1]) / s, (y[i + 1] - y[i - 1]) / s
		end
		for i = 1, n - 1 do
			local ax, ay = direction(i, i)
			local bx, by = direction(i + 1, i)
			-- how far the line leaves the straight way at both ends (radians): from that the pieces, so that none misses the
			-- curve by more than 0.05 yards, a third of a pixel
			local bend = sqrt(max(0, 2 - 2 * (ax * ux[i] + ay * uy[i]))) + sqrt(max(0, 2 - 2 * (bx * ux[i] + by * uy[i])))
			local parts = clamp(ceil(sqrt(d[i] * bend / 0.4)), 1, 8)
			for k = 1, parts do
				local f = k / parts
				local f2, f3 = f * f, f * f * f
				local h1, h2, h3, h4 = 2 * f3 - 3 * f2 + 1, (f3 - 2 * f2 + f) * d[i], 3 * f2 - 2 * f3, (f3 - f2) * d[i]
				cx[#cx + 1] = h1 * x[i] + h2 * ax + h3 * x[i + 1] + h4 * bx
				cy[#cy + 1] = h1 * y[i] + h2 * ay + h3 * y[i + 1] + h4 * by
			end
		end
	else
		cx[2], cy[2] = x[2], y[2]
	end
	item.curve = { cx, cy }
	return item.curve
end

local function lineWidth()
	return clamp(Stage.frame:GetWidth() / 190, 2.4, 4.2)
end

local function dot(set, x, y, width, c, alpha)
	paint(take(set.EdgeDots), ART .. "dot", x, y, (width + 2 * EDGE) / 0.96, BLACK, 0.8 * alpha)
	paint(take(set.Dots), ART .. "dot", x, y, width / 0.96, c, alpha)
end

-- A line with a dark edge and round ends through places in yards; upto: how much of it, 0 to 1.
local function polyline(set, xs, ys, width, c, alpha, upto)
	local last = max(1, ceil(#xs * upto))
	local x0, y0 = Stage:ToPixels(xs[1], ys[1])
	dot(set, x0, y0, width, c, alpha)
	local ux, uy -- the direction of the piece before
	for i = 2, last do
		local x1, y1 = Stage:ToPixels(xs[i], ys[i])
		local d = sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
		if d > 0.05 then
			local vx, vy = (x1 - x0) / d, (y1 - y0) / d
			-- lines have square ends: where the way bends a dot closes the gap
			if ux and ux * vx + uy * vy < 0.96 then dot(set, x0, y0, width, c, alpha) end
			stroke(set.Edges, x0, y0, x1, y1, width + 2 * EDGE, BLACK, 0.8 * alpha)
			stroke(set.Lines, x0, y0, x1, y1, width, c, alpha)
			ux, uy, x0, y0 = vx, vy, x1, y1
		end
	end
	if last > 1 then dot(set, x0, y0, width, c, alpha) end
end

local function arrow(set, item, width, c, alpha, upto)
	local x0, y0 = Stage:ToPixels(item.x[1], item.y[1])
	local x1, y1 = Stage:ToPixels(item.x[2], item.y[2])
	x1, y1 = x0 + (x1 - x0) * upto, y0 + (y1 - y0) * upto
	local d = sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
	if d < 1 then return end
	local vx, vy = (x1 - x0) / d, (y1 - y0) / d
	local head = min(max(15, width * 5.6), max(9, d * 0.95))
	local rest = max(0.1, d - head * 0.62)
	dot(set, x0, y0, width, c, alpha)
	stroke(set.Edges, x0, y0, x0 + vx * rest, y0 + vy * rest, width + 2 * EDGE, BLACK, 0.8 * alpha)
	stroke(set.Lines, x0, y0, x0 + vx * rest, y0 + vy * rest, width, c, alpha)
	paint(take(set.Heads), ART .. "arrowhead", x1 - vx * head * 0.485, y1 - vy * head * 0.485, head, c, alpha, Guide.Angle(x0, y0, x1, y1))
end

local RINGS = { { "ring", 0.075 }, { "ring-thin", 0.032 }, { "ring-fine", 0.014 } } -- how strong each is, as a part of its radius

local function circle(set, item, width, c, alpha, upto)
	local x, y = Stage:ToPixels(item.x[1], item.y[1])
	local r = max(2, Guide.Distance(item.x[1], item.y[1], item.x[2], item.y[2]) * Stage:Scale() * upto)
	local art, off
	for _, ring in ipairs(RINGS) do
		local miss = abs(ring[2] * r - width)
		if not off or miss < off then art, off = ART .. ring[1], miss end
	end
	paint(take(set.Fills), ART .. "disc", x, y, 2 * r / INSIDE, c, 0.13 * alpha)
	paint(take(set.EdgeDots), art, x, y, 2 * (r + EDGE) / INSIDE, BLACK, 0.8 * alpha)
	paint(take(set.EdgeDots), art, x, y, 2 * max(1, r - EDGE) / INSIDE, BLACK, 0.8 * alpha)
	paint(take(set.Dots), art, x, y, 2 * r / INSIDE, c, alpha)
end

local function wordsOf(set, item, c, alpha)
	local x, y = Stage:ToPixels(item.x[1], item.y[1])
	local font = Stage.frame:GetWidth() >= 560 and "GameFontNormalLarge" or "GameFontNormal"
	local fs = take(set.Words)
	if fs.font ~= font then
		fs.font = font
		fs:SetFontObject(_G[font])
		fs.words = nil
	end
	if fs.words ~= item.text then
		fs.words = item.text
		fs:SetText(item.text)
	end
	fs:SetTextColor(c[1], c[2], c[3])
	fs:SetAlpha(alpha)
	fs:SetPoint("CENTER", Stage.canvas, "CENTER", x, y)
	item.wide, item.high = fs:GetStringWidth() + 12, fs:GetStringHeight() + 6
	local plate = take(set.Plates)
	plate:SetSize(item.wide, item.high)
	plate:SetPoint("CENTER", Stage.canvas, "CENTER", x, y)
	plate:SetAlpha(0.72 * alpha)
end

local function drawItem(set, item, alpha, upto)
	local c, width = Board.COLORS[item.color], lineWidth()
	if item.kind == "p" then
		local curve = item.raw and { item.x, item.y } or curveOf(item)
		polyline(set, curve[1], curve[2], width, c, alpha, upto)
	elseif item.kind == "a" then
		arrow(set, item, width, c, alpha, upto)
	elseif item.kind == "c" then
		circle(set, item, width, c, alpha, upto)
	else
		wordsOf(set, item, c, alpha * upto)
	end
end

local function markSize()
	return clamp(3.6 * Stage:Scale(), 20, 34)
end

local function drawMark(set, n, x, y, size, alpha)
	paint(take(set.Shades), MEDIA .. "glow", x, y, size * 1.9, BLACK, 0.75 * alpha)
	local icon = take(set.Icons)
	Stage.RaidIcon(icon, n)
	icon:SetSize(size, size)
	icon:SetPoint("CENTER", Stage.canvas, "CENTER", x, y)
	icon:SetAlpha(alpha)
end

-- What is on the plan ---------------------------------------------------------------------------------------------------------

local fixed, moving -- the pools of the board, and of what changes with every movement of the mouse

local function pools(lines, icons)
	local make = Stage.Pools()
	return {
		Settle = make.Settle,
		Fills = make.Pictures(lines, "BACKGROUND", 0),
		Edges = make.Lines(lines, "BACKGROUND", 1),
		EdgeDots = make.Pictures(lines, "BACKGROUND", 2),
		Lines = make.Lines(lines, "ARTWORK", 1),
		Dots = make.Pictures(lines, "ARTWORK", 2),
		Heads = make.Pictures(lines, "ARTWORK", 3),
		Plates = make.Pool(function()
			local plate = icons:CreateTexture(nil, "BACKGROUND", nil, 1)
			plate:SetColorTexture(0.03, 0.02, 0.01, 1)
			return plate
		end),
		Words = make.Pool(function()
			local fs = icons:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			fs:SetShadowColor(0, 0, 0, 1)
			fs:SetShadowOffset(1, -1)
			return fs
		end),
		Shades = make.Pictures(icons, "BACKGROUND", 2),
		Icons = make.Pictures(icons, "ARTWORK", 1),
	}
end

local function drawBoard()
	dirty = false
	local board = Board:Shown()
	if not board then return end
	drawn = board
	local step, now = Board:Step(), GetTime()
	for _, item in ipairs(board.items) do
		if item.step == step and item.kind ~= "?" then
			local upto = item.born and (now - item.born) / REVEAL or 1
			if upto < 1 then dirty = true else item.born = nil end
			drawItem(fixed, item, item == hovered and 0.3 or 1, clamp(upto, 0.02, 1))
		end
	end
	local size = markSize()
	for n = 1, 8 do
		local m = board.marks[n]
		if m and not (grabbed and grabbed.n == n) then
			local x, y = Stage:ToPixels(m[1], m[2])
			drawMark(fixed, n, x, y, size, 1)
		end
	end
	fixed.Settle()
	Stage.marked = board.marks -- the guide's own mark of the same kind makes way
end

local function inside(px, py)
	return abs(px) <= Stage.frame:GetWidth() / 2 and abs(py) <= Stage.frame:GetHeight() / 2
end

local function drawHand()
	local now = GetTime()
	for i = #points, 1, -1 do
		local p = points[i]
		local age = now - p.at
		if age >= POINT_TIME then
			table.remove(points, i)
		else
			local x, y = Stage:ToPixels(p.x, p.y)
			local c = Board.COLORS[p.color]
			for k = 0, 1 do
				local f = (age - k * 0.4) / 1.3
				if f > 0 and f < 1 then paint(take(moving.Dots), ART .. "ring-thin", x, y, 12 + 78 * f ^ 0.6, c, 1 - f) end
			end
			dot(moving, x, y, 9, c, min(1, (POINT_TIME - age) / 0.4))
		end
	end
	if draft then drawItem(moving, draft, 1, 1) end
	if Board.editing then
		local px, py = Stage:Cursor()
		if grabbed or held then
			if inside(px, py) then drawMark(moving, grabbed and grabbed.n or held, px, py, markSize() * 1.12, 0.95) end
		elseif not draft and inside(px, py) and Stage.mouse:IsMouseMotionFocus() then
			if tool == "eraser" then
				paint(take(moving.Dots), ART .. "ring", px, py, 18, WHITE, 0.9)
			elseif tool ~= "t" then
				dot(moving, px, py, lineWidth() + 2, Board.COLORS[color], 0.9)
			end
		end
	end
	moving.Settle()
end

-- The mouse on the plan ----------------------------------------------------------------------------------------------------------

local function yards(px, py)
	local w, h = Stage.frame:GetWidth() / 2, Stage.frame:GetHeight() / 2
	return Stage:ToYards(clamp(px, -w, w), clamp(py, -h, h))
end

local function markAt(px, py)
	local board = Board:Shown()
	local near, best = markSize() / 2 + 3, nil
	for n, m in pairs(board and board.marks or {}) do
		local x, y = Stage:ToPixels(m[1], m[2])
		local d = sqrt((x - px) ^ 2 + (y - py) ^ 2)
		if d <= near then near, best = d, n end
	end
	return best
end

local function toLine(px, py, x0, y0, x1, y1)
	local dx, dy = x1 - x0, y1 - y0
	local s = dx * dx + dy * dy
	local f = s > 0 and clamp(((px - x0) * dx + (py - y0) * dy) / s, 0, 1) or 0
	return sqrt((x0 + dx * f - px) ^ 2 + (y0 + dy * f - py) ^ 2)
end

local function touches(item, px, py)
	local x, y = Stage:ToPixels(item.x[1], item.y[1])
	if item.kind == "t" then
		return abs(px - x) <= (item.wide or 20) / 2 and abs(py - y) <= (item.high or 14) / 2
	elseif item.kind == "c" then
		local r = Guide.Distance(item.x[1], item.y[1], item.x[2], item.y[2]) * Stage:Scale()
		local d = sqrt((px - x) ^ 2 + (py - y) ^ 2)
		return d <= r + REACH and (r < 18 or d >= r - REACH)
	end
	local curve = item.kind == "p" and curveOf(item) or { item.x, item.y }
	if #curve[1] == 1 then return sqrt((px - x) ^ 2 + (py - y) ^ 2) <= REACH end
	for i = 2, #curve[1] do
		local x1, y1 = Stage:ToPixels(curve[1][i], curve[2][i])
		if toLine(px, py, x, y, x1, y1) <= REACH then return true end
		x, y = x1, y1
	end
	return false
end

local function itemAt(px, py)
	local board = Board:Shown()
	if not board then return nil end
	local step = Board:Step()
	for i = #board.items, 1, -1 do
		local item = board.items[i]
		if item.step == step and item.kind ~= "?" and touches(item, px, py) then return item end
	end
	return nil
end

-- Takes away what is under the mouse: a mark, else the topmost stroke.
local function wipe(px, py)
	local n = markAt(px, py)
	if n then
		Board:SetMark(n)
		return
	end
	local item = itemAt(px, py)
	if item then Board:Remove(item) end
end

-- As few points as a stroke needs: first the tremor of the hand goes, then every point the line does without.
local function simplify(x, y)
	local n = #x
	local sx, sy = x, y
	for _ = 1, 2 do
		local nx, ny = { sx[1] }, { sy[1] }
		for i = 2, n - 1 do
			nx[i], ny[i] = (sx[i - 1] + 2 * sx[i] + sx[i + 1]) / 4, (sy[i - 1] + 2 * sy[i] + sy[i + 1]) / 4
		end
		nx[n], ny[n] = sx[n], sy[n]
		sx, sy = nx, ny
	end
	local loose = 0.9 / Stage:Scale() -- in yards, on the screen less than a pixel
	while true do
		local keep, stack, kept = { [1] = true, [n] = true }, { { 1, n } }, 2
		while stack[1] do
			local from, to = unpack(table.remove(stack))
			local far, at = loose, nil
			for i = from + 1, to - 1 do
				local d = toLine(sx[i], sy[i], sx[from], sy[from], sx[to], sy[to])
				if d > far then far, at = d, i end
			end
			if at then
				keep[at], kept = true, kept + 1
				stack[#stack + 1], stack[#stack + 2] = { from, at }, { at, to }
			end
		end
		if kept <= Board.MOST_POINTS then
			local ox, oy = {}, {}
			for i = 1, n do
				if keep[i] then ox[#ox + 1], oy[#oy + 1] = sx[i], sy[i] end
			end
			return ox, oy
		end
		loose = loose * 1.35
	end
end

local function finishDraft()
	local item = draft
	draft = nil
	if not item then return end
	known[item.kind] = true
	local x0, y0 = item.x[1], item.y[1]
	local far = 0
	for i = 2, #item.x do far = max(far, Guide.Distance(x0, y0, item.x[i], item.y[i])) end
	far = far * Stage:Scale()
	if item.kind == "p" then
		if far < 3 then
			Board:Add("p", item.color, { x0 }, { y0 }, nil, item.step)
		else
			local x, y = simplify(item.x, item.y)
			Board:Add("p", item.color, x, y, nil, item.step)
		end
	elseif far >= 7 then -- shorter is a slip of the hand
		Board:Add(item.kind, item.color, item.x, item.y, nil, item.step)
	end
end

-- Words that are typed right now stay as they are, as with Enter.
local function endWriting()
	if writing and writing:IsShown() then writing:ClearFocus() end
end

-- Words are typed right where they will stand.
local function write(px, py)
	endWriting()
	if not writing then
		writing = CreateFrame("EditBox", nil, Stage.frame, "BackdropTemplate")
		writing:Hide() -- a new frame is shown: OnShow below would miss the first text
		DR.StyleBox(writing, 1, "field") -- it stands on the plan, not on the window
		writing:SetFrameLevel(Stage.canvas:GetFrameLevel() + 70)
		writing:SetFontObject(ChatFontNormal)
		writing:SetTextInsets(7, 7, 0, 0)
		writing:SetSize(180, 24)
		writing:SetAutoFocus(false)
		writing:SetMaxLetters(Board.TEXT_LETTERS)
		local function done(self, keep)
			local at, text = self.at, self:GetText()
			self.at = nil
			self:ClearFocus()
			self:Hide()
			if at and keep and strtrim(text or "") ~= "" then
				known.t = true
				Board:Add("t", at.color, { at.x }, { at.y }, text, at.step, at.board)
				Tools:Paint()
			end
		end
		writing:SetScript("OnEnterPressed", function(self) done(self, true) end)
		writing:SetScript("OnEscapePressed", function(self) done(self, false) end)
		writing:SetScript("OnEditFocusLost", function(self) done(self, true) end)
		-- a click anywhere else ends it: only then the keys are the game's again
		writing:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
		writing:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
		writing:SetScript("OnEvent", function(self)
			if not self:IsMouseOver() then self:ClearFocus() end
		end)
	end
	local x, y = yards(px, py)
	writing.at = { x = x, y = y, color = color, step = Board:Step(), board = Board:Shown() }
	local w, h = Stage.frame:GetWidth() / 2 - 94, Stage.frame:GetHeight() / 2 - 16
	writing:ClearAllPoints()
	writing:SetPoint("CENTER", Stage.canvas, "CENTER", clamp(px, -w, w), clamp(py, -h, h))
	local c = Board.COLORS[color]
	writing:SetTextColor(c[1], c[2], c[3])
	writing:SetText("")
	writing:Show()
	writing:SetFocus()
end

local function down(px, py, button)
	if button ~= "LeftButton" or held then return end
	if tool == "eraser" then
		wiping, known.eraser = true, true
		wipe(px, py)
		return
	end
	local n = markAt(px, py)
	if n then
		grabbed = { n = n, x = px, y = py }
		dirty = true
		return
	end
	local x, y = yards(px, py)
	if tool == "point" then
		known.point = true
		Board:Point(x, y, color)
	elseif tool ~= "t" then
		if not select(3, Board:Talk()) then Page:Pause() end -- in a talk one looks on the film is not one's own
		draft = { kind = tool, color = color, x = { x }, y = { y }, step = Board:Step(), raw = true }
	end
end

local function drop(n, px, py)
	if inside(px, py) then
		local x, y = yards(px, py)
		Board:SetMark(n, x, y)
	end
end

local function up(px, py, button)
	if button == "RightButton" then
		if held then held = nil else wipe(px, py) end
		return
	end
	if button ~= "LeftButton" then return end
	wiping = false
	if held then
		drop(held, px, py)
		held = nil
	elseif grabbed then
		local was = grabbed
		grabbed = nil
		dirty = true
		if not inside(px, py) then
			Board:SetMark(was.n) -- dragged off the plan
		elseif abs(px - was.x) + abs(py - was.y) > 3 then
			drop(was.n, px, py)
		end
	elseif draft then
		finishDraft()
	elseif tool == "t" and not markAt(px, py) then
		write(px, py)
	end
end

local function handler(what, px, py, button)
	if not Board.editing then return false end
	if what == "move" then return true end -- no tooltips while drawing
	if what == "down" then down(px, py, button) else up(px, py, button) end
	Tools:Paint()
	return true
end

-- While the button is down: the stroke follows the mouse.
local function follow()
	local px, py = Stage:Cursor()
	if draft then
		local x, y = yards(px, py)
		local n = #draft.x
		if draft.kind == "p" then
			if Guide.Distance(draft.x[n], draft.y[n], x, y) * Stage:Scale() >= 2 then draft.x[n + 1], draft.y[n + 1] = x, y end
		else
			draft.x[2], draft.y[2] = x, y
		end
	elseif wiping then
		wipe(px, py)
	end
	local over = Board.editing and tool == "eraser" and Stage.mouse:IsMouseMotionFocus() and itemAt(px, py) or nil
	if over ~= hovered then hovered, dirty = over, true end
end

local resting = true -- nothing of the hand is on the plan

local function onUpdate(_, elapsed)
	if ink.coming then
		ink.coming = min(1, ink.coming + elapsed / 0.2)
		ink:SetAlpha(ink.coming)
		if ink.coming == 1 then ink.coming = nil end
	end
	if Board.editing then follow() end
	if dirty then
		local before = Stage.marked
		drawBoard()
		-- a raid mark of the guide itself goes or comes back with the one the leader set
		if Stage.marked ~= before and Page:IsOpen() then Stage:Draw((select(3, Page:State()))) end
	end
	if Board.editing or points[1] then
		resting = false
		drawHand()
	elseif not resting then
		resting = true
		moving.Settle()
	end
end

-- Buttons ---------------------------------------------------------------------------------------------------------------------------------

local function crisp(texture, art)
	texture:SetTexture(MEDIA .. art, "CLAMP", "CLAMP", "TRILINEAR")
end

-- A tool: an icon on a ground that lights up under the mouse and stays lit while it is chosen.
local function toolButton(parent, art, title, text, onClick, anchor)
	local b = CreateFrame("Button", nil, parent)
	b.Ground = b:CreateTexture(nil, "BACKGROUND")
	b.Ground:SetPoint("TOPLEFT", 1, -1)
	b.Ground:SetPoint("BOTTOMRIGHT", -1, 1)
	b.Line = b:CreateTexture(nil, "ARTWORK")
	b.Line:SetPoint("BOTTOMLEFT", 2, 1)
	b.Line:SetPoint("BOTTOMRIGHT", -2, 1)
	b.Line:SetHeight(2)
	b.Icon = b:CreateTexture(nil, "ARTWORK", nil, 1)
	b.Icon:SetPoint("CENTER")
	if art then crisp(b.Icon, art) end
	function b:Paint()
		local t = DR.Theme()
		local on = self:IsEnabled()
		local h, a = t.highlight, t.ornate and t.ornate.nextBar or t.accent
		self.Ground:SetColorTexture(h[1], h[2], h[3], self.chosen and min(1, h[4] * 2.4) or h[4] * 1.4)
		self.Ground:SetShown(on and (self.chosen or self.over) or false)
		self.Line:SetColorTexture(a[1], a[2], a[3], 1)
		self.Line:SetShown(self.chosen == true)
		if art then
			local c = not on and t.muted or self.chosen and t.title or self.over and t.iconHover or t.icon
			self.Icon:SetVertexColor(c[1], c[2], c[3], on and 1 or 0.4)
		end
	end
	Page.Hover(b, function(self) Page.Tooltip(self, title, text, anchor) end, onClick)
	return b
end

local TOOLS = {
	{ "point", "point", L["Show a spot"], L["Click a spot: a ring shows it to everyone for a moment."] },
	{ "p", "pen", L["Pen"], L["Hold the mouse button and draw. Drawings belong to their step and come back with it."] },
	{ "a", "arrow", L["Arrow"], L["Drag from start to tip."] },
	{ "c", "circle-tool", L["Circle"], L["Drag from the center outward."] },
	{ "t", "text", L["Text"], L["Click the plan and type your text."] },
	{ "eraser", "eraser", L["Eraser"], L["Click or drag over what you want to remove. Right-click does the same with every tool."] },
}

-- Another tool (point, p, a, c, t, eraser) or colour (1 to 5) in the hand.
function Tools.Pick(newTool, newColor)
	endWriting()
	tool, color, held = newTool or tool, newColor or color, nil
	Tools:Paint()
end

local function clearMenu(owner)
	DR.OpenMenu(owner, function(_, root)
		root:CreateButton(L["Clear this step"], function() Board:Clear(Board:Step()) end)
		root:CreateButton(L["Clear everything, including marks"], function() Board:Clear() end)
	end)
end

local function buildBar()
	bar = CreateFrame("Frame", nil, Stage.frame, "BackdropTemplate")
	bar:SetFrameLevel(Stage.canvas:GetFrameLevel() + 60)
	bar:EnableMouse(true)
	DR.StyleBox(bar, 1, "field")
	bar.parts = {} -- in their order: buttons, colours, gaps
	bar.Tools, bar.Colors, bar.Gaps = {}, {}, {}
	local function gap()
		local line = bar:CreateTexture(nil, "ARTWORK")
		line:SetWidth(1)
		bar.Gaps[#bar.Gaps + 1] = line
		bar.parts[#bar.parts + 1] = { line, "gap" }
	end
	for _, entry in ipairs(TOOLS) do
		local b = toolButton(bar, entry[2], entry[3], entry[4], function() Tools.Pick(entry[1]) end)
		b.tool = entry[1]
		bar.Tools[#bar.Tools + 1] = b
		bar.parts[#bar.parts + 1] = { b, "tool" }
	end
	gap()
	for i, c in ipairs(Board.COLORS) do
		local b = toolButton(bar, nil, L["Color"], nil, function() Tools.Pick(tool == "eraser" and "p" or nil, i) end)
		b.Rim = b:CreateTexture(nil, "ARTWORK", nil, 0)
		crisp(b.Rim, "guide\\dot")
		b.Rim:SetVertexColor(0, 0, 0, 0.8)
		b.Rim:SetPoint("CENTER")
		crisp(b.Icon, "guide\\dot")
		b.Icon:SetVertexColor(c[1], c[2], c[3])
		bar.Colors[i] = b
		bar.parts[#bar.parts + 1] = { b, "color" }
	end
	gap()
	bar.Undo = toolButton(bar, "undo", L["Undo the last change"], nil, function()
		Board:Undo()
		Tools:Paint()
	end)
	bar.Clear = toolButton(bar, "trash", L["Clear"], L["This step or everything. You can undo it."], clearMenu)
	bar.parts[#bar.parts + 1] = { bar.Undo, "tool" }
	bar.parts[#bar.parts + 1] = { bar.Clear, "tool" }
	gap()
	bar.Chat = toolButton(bar, "chat", L["Post the tactics in chat"], L["Posts the short version for all roles in the group chat, for players without the addon."],
		function() Page:PostShort() end)
	bar.parts[#bar.parts + 1] = { bar.Chat, "tool" }
	-- what to do with the tool in the hand, until it was used once
	local hint = CreateFrame("Frame", nil, bar, "BackdropTemplate")
	DR.StyleBox(hint, 1, "field")
	hint.Text = hint:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	hint.Text:SetPoint("LEFT", 9, 0)
	hint.Text:SetJustifyH("LEFT")
	DR.ThemeText(hint.Text, "text")
	bar.Hint = hint
end

local function paintHint()
	local text = held and L["Click where the mark should go."] or nil
	for _, entry in ipairs(TOOLS) do
		if not text and entry[1] == tool and not known[tool] then text = entry[4] end
	end
	local hint = bar.Hint
	hint:SetShown(text ~= nil)
	if not text then return end
	-- beside the bar, in a small window under it
	local room = Stage.frame:GetWidth() - bar:GetWidth() - 36
	local beside = room >= 170
	if not beside then room = Stage.frame:GetWidth() - strip:GetWidth() - 34 end
	room = min(room, 290)
	hint.Text:SetWidth(0)
	hint.Text:SetText(text)
	if hint.Text:GetStringWidth() > room then hint.Text:SetWidth(room) end
	hint:SetSize(min(room, hint.Text:GetStringWidth()) + 18, max(bar:GetHeight(), hint.Text:GetStringHeight() + 12))
	hint:ClearAllPoints()
	if beside then
		hint:SetPoint("TOPLEFT", bar, "TOPRIGHT", 6, 0)
	else
		hint:SetPoint("TOPLEFT", strip, "TOPRIGHT", 4, 0)
	end
end

local function buildStrip()
	strip = CreateFrame("Frame", nil, Stage.frame, "BackdropTemplate")
	strip:SetFrameLevel(Stage.canvas:GetFrameLevel() + 60)
	strip:EnableMouse(true)
	DR.StyleBox(strip, 1, "field")
	strip.Marks = {}
	for n = 1, 8 do
		local b = toolButton(strip, nil, _G["RAID_TARGET_" .. n] or L["Raid mark"],
			L["Drag it onto the plan. There you can move it; drag it off the plan or right-click it to remove it."], nil, "ANCHOR_LEFT")
		Stage.RaidIcon(b.Icon, n)
		-- pressed: the mark hangs at the mouse; let go over the plan it stands there, let go here the next click sets it
		b:SetScript("OnMouseDown", function(_, button)
			endWriting()
			held = button == "LeftButton" and held ~= n and n or nil
			Tools:Paint()
		end)
		b:SetScript("OnMouseUp", function(_, button)
			local px, py = Stage:Cursor()
			if button == "RightButton" then
				held = nil
				Board:SetMark(n)
			elseif held and inside(px, py) and not strip:IsMouseOver() and not bar:IsMouseOver() then
				drop(held, px, py)
				held = nil
			end
			Tools:Paint()
		end)
		strip.Marks[n] = b
	end
	strip.Gap = strip:CreateTexture(nil, "ARTWORK")
	strip.Gap:SetHeight(1)
	strip.Flag = toolButton(strip, "flag", L["Place them in the game"], L["Opens a small bar with buttons that place these marks on the ground or on your target."],
		function() DR.MarkBar:Toggle() end, "ANCHOR_LEFT")
end

-- Room for the tools at the edge of the plan: smaller where it is small.
local function arrange()
	if not bar then return end
	local w, h = Stage.frame:GetWidth(), Stage.frame:GetHeight()
	local size = w >= 560 and 26 or w >= 430 and 23 or 20
	local x = 4
	for _, part in ipairs(bar.parts) do
		local thing, kind = part[1], part[2]
		thing:ClearAllPoints()
		if kind == "gap" then
			thing:SetPoint("LEFT", x + 4, 0)
			thing:SetHeight(size - 8)
			x = x + 9
		else
			local wide = kind == "color" and floor(size * 0.76) or size
			thing:SetPoint("LEFT", x, 0)
			thing:SetSize(wide, size)
			if kind == "color" then
				thing.Icon:SetSize(size * 0.5, size * 0.5)
				thing.Rim:SetSize(size * 0.5 + 3, size * 0.5 + 3)
			else
				thing.Icon:SetSize(size * 0.62, size * 0.62)
			end
			x = x + wide
		end
	end
	bar:SetSize(x + 4, size + 6)
	bar:SetPoint("TOPLEFT", 6, -6)
	local each = min(size, floor((h - size - 6 - 18 - 15) / 9))
	for n, b in ipairs(strip.Marks) do
		b:SetSize(each + 4, each)
		b:SetPoint("TOP", 0, -3 - (n - 1) * each)
		b.Icon:SetSize(each * 0.74, each * 0.74)
	end
	strip.Gap:SetPoint("TOPLEFT", 6, -3 - 8 * each - 3)
	strip.Gap:SetPoint("TOPRIGHT", -6, -3 - 8 * each - 3)
	strip.Flag:SetSize(each + 4, each)
	strip.Flag:SetPoint("TOP", 0, -3 - 8 * each - 7)
	strip.Flag.Icon:SetSize(each * 0.6, each * 0.6)
	strip:SetSize(each + 10, 9 * each + 13)
	strip:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -4)
	local left, top = strip:GetWidth() + 6, bar:GetHeight() + 6
	if not Board.editing then left, top = 0, 0 end
	-- on a low plan the marks reach down to the texts at its foot
	Stage:SetInset(left, top, h - top - strip:GetHeight() < 58 and left or 0)
end

-- The bar of the page: "Draw", and who sees it ------------------------------------------------------------------------------------------------

local function talkState()
	if Board:IsLive() then return "live" end
	local name, _, joined = Board:Talk()
	if joined then return "joined", name end
	if Board.editing and Share:Channel() then return "alone" end
	if name then return "talk", name end
	local author = Board:Author()
	if author then return "author", author end
	return nil
end

-- For tests: that state as one word, and who it is about.
function Tools.State()
	local state, name = talkState()
	return state and (state .. (name and "|" .. name or ""))
end

local function chipTip()
	local state, name = talkState()
	if state == "live" then
		if Board:IsHeldBack() then
			return L["Live"], L["During a boss fight the game holds back addon messages. It continues after the fight."]
		end
		local n, names = Board:Watchers()
		local who = n == 0 and L["Nobody is watching yet. The others were notified and can join with one click."]
			or (L["Watching (%d):"]:format(n) .. " " .. table.concat(names, ", "))
		return L["Live"], who .. "\n\n" .. L["Click to draw only for yourself."]
	elseif state == "alone" then
		return L["Only for you"], L["Click to go live: your group sees what you show and draw."]
	elseif state == "joined" then
		return L["Live: %s"]:format(name), L["You are following %s. Click to look around on your own."]:format(name)
	elseif state == "talk" then
		return L["%s is explaining a boss"]:format(name), L["Click to watch."]
	elseif state == "author" then
		return L["Drawn by %s"]:format(name), L["Click to put the drawing away."]
	end
end

-- Somebody else explains a boss right now: whether to join in, to be left alone or to take over is the player's choice.
local function askHow(owner, name)
	DR.OpenMenu(owner, function(_, root)
		root:CreateTitle(L["%s is explaining a boss"]:format(name))
		root:CreateButton(L["Watch and draw along"], function()
			if Board:Follow() then Tools:Begin() end
		end)
		if not Board.editing then
			root:CreateButton(L["Draw only for me"], function() Tools:Begin(true) end)
		end
		root:CreateButton(L["Take over the live view"], function()
			if Board.editing then Board:GoLive() else Tools:Begin() end
		end)
	end)
end

local function chipClick(self)
	local state = talkState()
	if state == "live" then
		Board:StopLive()
	elseif state == "alone" then
		local name = Board:Talk()
		if name then askHow(self, name) else Board:GoLive() end
	elseif state == "joined" then
		Board:Unfollow()
	elseif state == "talk" then
		Board:Follow()
	else
		Board:PutAway()
	end
	GameTooltip:Hide()
end

local function buildRight()
	right = CreateFrame("Frame", nil, Page.bar)
	right:SetPoint("RIGHT")
	right:SetSize(10, 24)
	Page.right = right
	local function drawTip(self)
		if Board.editing then
			Page.Tooltip(self, L["Done"], Board:IsLive() and L["Closes the tools and ends your live view. Your drawing stays."] or L["Closes the tools. Your drawing stays."])
			return
		end
		local guide = Page:Guide()
		Page.Tooltip(self, L["Draw"], Share:Channel() and L["Draw on the plan and place raid marks. Your group is notified and sees it live."]
			or guide and guide.replay and L["Draw on the plan and place raid marks. Your drawing is saved until an update brings new replays."]
			or L["Draw on the plan and place raid marks. Your drawing is saved, so you can show it to your raid later."])
	end
	right.Draw = Page.TextButton(right, L["Draw"], function(self)
		local name, _, joined = Board:Talk()
		if Board.editing then
			Tools:Finish()
		elseif name and not joined then
			askHow(self, name)
		else
			Tools:Begin()
		end
		if GameTooltip:IsOwned(self) then drawTip(self) end
	end)
	right.Draw:SetPoint("RIGHT")
	right.Draw.Pen = right.Draw:CreateTexture(nil, "OVERLAY")
	right.Draw.Pen:SetSize(12, 12)
	right.Draw.Pen:SetPoint("LEFT", 9, 0)
	crisp(right.Draw.Pen, "pen")
	right.Draw:HookScript("OnEnter", drawTip)
	right.Draw:HookScript("OnLeave", function() GameTooltip:Hide() end)
	local chip = CreateFrame("Button", nil, right, "BackdropTemplate")
	DR.StyleBox(chip, 1, "field")
	chip:SetHeight(22)
	chip.Icon = chip:CreateTexture(nil, "ARTWORK")
	crisp(chip.Icon, "live")
	chip.Icon:SetSize(14, 14)
	chip.Icon:SetPoint("LEFT", 7, 0)
	chip.Text = chip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	chip.Text:SetPoint("LEFT", chip.Icon, "RIGHT", 5, 0)
	chip.Text:SetJustifyH("LEFT")
	chip.Text:SetWordWrap(false)
	DR.ThemeText(chip.Text)
	chip:SetScript("OnClick", chipClick)
	chip:SetScript("OnEnter", function(self)
		DR.HoverBox(self, true)
		local title, text = chipTip()
		if title then Page.Tooltip(self, title, text) end
	end)
	chip:SetScript("OnLeave", function(self)
		DR.HoverBox(self, false)
		GameTooltip:Hide()
	end)
	right.Chip = chip
end

local LIVE = { 0.36, 0.86, 0.42 } -- the sign while others see what one shows, or one sees what somebody shows

local function paintRight()
	local t = DR.Theme()
	local may = Board:MayDraw()
	local draw, chip = right.Draw, right.Chip
	draw:SetText(Board.editing and L["Done"] or L["Draw"])
	draw:GetFontString():SetPoint("CENTER", Board.editing and 0 or 8, 0)
	draw.Pen:SetShown(not Board.editing)
	local c = t.button and t.button.text or t.key == "parchment" and { 1, 0.82, 0 } or t.title
	draw.Pen:SetVertexColor(c[1], c[2], c[3])
	draw:SetWidth(draw:GetFontString():GetStringWidth() + (Board.editing and 26 or 42))
	draw:SetShown(may)
	DR.ButtonSelected(draw, Board.editing == true)
	local state, name = talkState()
	chip:SetShown(state ~= nil)
	local wide = 0
	if state then
		local lit = state == "live" and not Board:IsHeldBack() or state == "joined"
		local text = state == "live" and L["Live"] .. " \194\183 " .. Board:Watchers() or state == "alone" and L["Only for you"] or name
		chip.Text:SetWidth(0)
		chip.Text:SetText(text)
		local most = Page.bar:GetWidth() < 560 and 64 or 120
		if chip.Text:GetStringWidth() > most then chip.Text:SetWidth(most) end
		local tone = lit and (t.key == "parchment" and { 0.1, 0.42, 0.12 } or LIVE) or state == "talk" and t.title or t.muted
		chip.Icon:SetVertexColor(tone[1], tone[2], tone[3])
		tone = (lit or state == "talk") and t.text or t.muted
		chip.Text:SetTextColor(tone[1], tone[2], tone[3])
		wide = min(most, chip.Text:GetStringWidth()) + 34
		chip:SetWidth(wide)
		chip:ClearAllPoints()
		chip:SetPoint("RIGHT", may and -(draw:GetWidth() + 6) or 0, 0)
	end
	right:SetWidth(max(1, (may and draw:GetWidth() or 0) + (state and wide + 6 or 0)))
	Page.LayoutBar()
end

-- Everything in the colours of the style and as it is now.
function Tools:Paint()
	if not bar then return end
	local t = DR.Theme()
	local editing = Board.editing == true
	bar:SetShown(editing)
	strip:SetShown(editing)
	paintRight()
	if not editing then return end
	for _, b in ipairs(bar.Tools) do
		b.chosen = b.tool == tool and not held
		b:Paint()
	end
	for i, b in ipairs(bar.Colors) do
		b.chosen = i == color
		b:Paint()
	end
	for _, line in ipairs(bar.Gaps) do line:SetColorTexture(t.muted[1], t.muted[2], t.muted[3], 0.45) end
	strip.Gap:SetColorTexture(t.muted[1], t.muted[2], t.muted[3], 0.45)
	paintHint()
	bar.Undo:SetEnabled(Board:CanUndo())
	for _, b in ipairs({ bar.Undo, bar.Clear, bar.Chat, strip.Flag }) do b:Paint() end
	local board = Board:Shown()
	for n, b in ipairs(strip.Marks) do
		b.chosen = held == n
		b.Icon:SetAlpha(board and board.marks[n] and held ~= n and 0.35 or 1) -- it stands on the plan already
		b:Paint()
	end
end

-- Whether the film stands still by itself, and whether the big sign in its middle would be in the way.
local function settle()
	local joined = select(3, Board:Talk()) == true
	Page.still = Board.editing and not joined or false
	Stage.quiet = Board.editing or joined
	Stage:SetState(Stage.state)
end

-- Opens the tools; in a group what is drawn goes live, unless one draws along with somebody else or alone is given.
function Tools:Begin(alone)
	if Board.editing or not Page:IsOpen() or not Board:MayDraw() then return end
	Board.editing = true
	held, grabbed, draft, wiping, hovered = nil, nil, nil, false, nil
	along = select(3, Board:Talk()) == true
	if not along then
		settle()
		Page:Pause()
		if alone or not Board:GoLive() then Board:Adopt() end
	end
	settle()
	dirty = true
	arrange()
	self:Paint()
	DR:Fire("BOARD_EDITING", true)
end

function Tools:Finish()
	if not Board.editing then return end
	endWriting()
	Board.editing, along = false, false
	Board:StopLive()
	held, grabbed, draft, wiping, hovered = nil, nil, nil, false, nil
	settle()
	dirty = true
	arrange()
	self:Paint()
	GameTooltip:Hide()
	DR:Fire("BOARD_EDITING", false)
end

-- Called once, when the page is made (GuidePage.lua).
function Tools:Attach()
	local frame = Stage.board
	ink = CreateFrame("Frame", nil, frame)
	ink:SetAllPoints()
	marks = CreateFrame("Frame", nil, frame)
	marks:SetAllPoints()
	marks:SetFrameLevel(frame:GetFrameLevel() + 2)
	hand = CreateFrame("Frame", nil, frame)
	hand:SetAllPoints()
	hand:SetFrameLevel(frame:GetFrameLevel() + 4)
	fixed, moving = pools(ink, marks), pools(hand, hand)
	buildBar()
	buildStrip()
	buildRight()
	self.bar, self.strip, self.right = bar, strip, right
	frame:SetScript("OnUpdate", onUpdate)
	Stage.handler = handler
	Stage.onCamera = drawBoard
	Stage.onLayout = function()
		arrange()
		drawBoard()
	end
	Page.HasDrawing = function(step) return Board:HasStep(step) end
	self:Paint()
end

-- The small window: somebody explains a boss --------------------------------------------------------------------------------------------------------

local function hideToast()
	if toast then toast:Hide() end
end

local function buildToast()
	toast = CreateFrame("Frame", "ForeverDungeonRoutesTalk", UIParent, "BackdropTemplate")
	toast:SetFrameStrata("DIALOG")
	toast:SetSize(340, 58)
	toast:SetPoint("TOP", 0, -150)
	toast:EnableMouse(true)
	toast:Hide()
	DR.SolidGround(toast)
	DR.StyleBox(toast, 1, "small")
	toast.Face = toast:CreateTexture(nil, "ARTWORK")
	toast.Face:SetSize(38, 38)
	toast.Face:SetPoint("LEFT", 11, 0)
	toast.Icon = toast:CreateTexture(nil, "ARTWORK")
	crisp(toast.Icon, "live")
	toast.Icon:SetSize(28, 28)
	toast.Icon:SetPoint("CENTER", toast, "LEFT", 30, 0)
	toast.Close = Page.IconButton(toast, "close", 10, 18, nil, hideToast)
	toast.Close:SetPoint("TOPRIGHT", -5, -5)
	toast.Join = Page.TextButton(toast, L["Watch"], function()
		hideToast()
		Board:Follow()
	end)
	toast.Join:SetPoint("RIGHT", -28, 0)
	toast.Who = toast:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	toast.Who:SetPoint("TOPLEFT", 58, -13)
	toast.Who:SetPoint("RIGHT", toast.Join, "LEFT", -8, 0)
	toast.Who:SetJustifyH("LEFT")
	toast.Who:SetWordWrap(false)
	DR.ThemeText(toast.Who, "text")
	toast.Boss = toast:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	toast.Boss:SetPoint("TOPLEFT", toast.Who, "BOTTOMLEFT", 0, -4)
	toast.Boss:SetPoint("RIGHT", toast.Join, "LEFT", -8, 0)
	toast.Boss:SetJustifyH("LEFT")
	toast.Boss:SetWordWrap(false)
	DR.ThemeText(toast.Boss, "title")
	toast:SetScript("OnUpdate", function(self, elapsed)
		self.age = self.age + elapsed
		if self:IsMouseOver() then self.age = min(self.age, 24) end
		self:SetAlpha(min(1, self.age / 0.25, max(0, (26 - self.age) / 1.2)))
		if self.age >= 26 then self:Hide() end
	end)
end

local function fighting()
	return (InCombatLockdown and DR.Safe(InCombatLockdown()) == true)
		or (UnitAffectingCombat and DR.Safe(UnitAffectingCombat("player")) == true)
end

-- Once for every talk; in a fight it waits until the fight is over.
local function tellOfTalk()
	local name, key, joined, session = Board:Talk()
	if not name or joined or told[session] or not DR.db.talks or DR.guideError or fighting() then return end
	local guide = Guide:Get(key)
	if not guide then return end
	told[session] = true
	if not toast then buildToast() end
	toast.Who:SetText(L["%s is explaining a boss"]:format(name))
	toast.Boss:SetText(Page:TitleOf(key))
	local face = DR.SetFace(toast.Face, guide.npcs.B and guide.npcs.B[3])
	toast.Face:SetShown(face)
	toast.Icon:SetShown(not face)
	toast.Icon:SetVertexColor(LIVE[1], LIVE[2], LIVE[3])
	toast.Close:Paint()
	toast.age = 0
	toast:SetAlpha(0)
	toast:Show()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", tellOfTalk)

DR:On("BOARD_TALK", function()
	tellOfTalk()
	local name, _, joined = Board:Talk()
	if not name or joined then hideToast() end
	if not bar then return end
	-- the tools go with the right to draw, and with the talk they were opened for
	if Board.editing and (not Board:MayDraw() or along and not joined) then
		Tools:Finish()
		return
	end
	along = Board.editing and joined or false
	settle()
	dirty = true
	Tools:Paint()
end)
DR:On("BOARD_REPLACED", function(name)
	DR:Print(L["%s has taken over the live view."], name)
	Tools:Finish()
end)
DR:On("BOARD_CHANGED", function(board)
	-- also when the board on the plan is another one now: somebody else's that was emptied is no longer shown
	if not bar or (board ~= drawn and board ~= Board:Shown()) then return end
	dirty = true
	Tools:Paint()
	Page:PaintSteps()
end)
DR:On("BOARD_POINT", function(id, x, y, itsColor)
	local board = ink and Board:Shown()
	if board and board.id == id then points[#points + 1] = { x = x, y = y, color = itsColor, at = GetTime() } end
end)
-- another step: its strokes come softly; one that is being drawn stays in the step where it was begun
DR:On("GUIDE_STEP", function()
	if not ink then return end
	hovered, dirty = nil, true
	ink.coming = 0
	ink:SetAlpha(0)
end)
-- another boss, or its replay: what the hand began belongs to the plan before
DR:On("GUIDE_OPENED", function()
	if not ink then return end
	endWriting()
	points, draft, grabbed, wiping, hovered, dirty = {}, nil, nil, false, nil, true
	if Board.editing and not along then Board:Adopt() end
	settle()
	Tools:Paint()
	Page:PaintSteps()
end)
DR:On("GUIDE_CLOSING", function() Tools:Finish() end)
DR:On("SETTINGS_CHANGED", function(key)
	if key == "theme" then
		Tools:Paint()
	elseif key == "talks" and not DR.db.talks then
		hideToast()
	end
end)
