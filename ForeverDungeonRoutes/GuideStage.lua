local _, DR = ...
local L = DR.L
local Guide = DR.Guide

-- The stage of a boss guide (since 1.8.0): the fight seen from above at one moment of the film. Guide.lua knows what
-- stands where, this file turns it into pictures and lines. Nothing is made anew while it plays: pictures and lines wait
-- in pools and are only moved, coloured, shown and hidden.
--
-- Red is dangerous, blue wants somebody in it, green is safe: the same three colours for every boss. A shape fills up
-- from its middle until it hits.

local Stage = {}
DR.GuideStage = Stage

local MEDIA = "Interface\\AddOns\\ForeverDungeonRoutes\\media\\"
local ART = MEDIA .. "guide\\"
local ARENAS = "Interface\\AddOns\\ForeverDungeonRoutes\\arenas\\"
local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local INSIDE = 0.985 -- the shapes fill this much of half their picture (werkzeug/guide_texturen.py)
local DISC = 0.8     -- the discs of the figures, the rest is their shadow

local floor, ceil, min, max, abs, sin, cos, pi, rad = math.floor, math.ceil, math.min, math.max, math.abs, math.sin, math.cos, math.pi, math.rad

local TONE = { d = { 1, 0.25, 0.13 }, s = { 0.27, 0.66, 1 }, h = { 0.32, 0.92, 0.45 }, n = { 1, 0.82, 0.42 } }
local SCHOOL = {
	{ 1, 0.88, 0.66 }, { 1, 0.93, 0.55 }, { 1, 0.5, 0.15 }, { 0.5, 0.95, 0.35 }, { 0.5, 0.86, 1 }, { 0.72, 0.46, 1 },
	{ 1, 0.52, 0.95 }, -- physical, holy, fire, nature, frost, shadow, arcane
}
local ACT = {
	hurt = { 1, 0.2, 0.12 }, heal = { 0.4, 1, 0.5 }, kick = { 1, 0.9, 0.35 }, dispel = { 0.6, 0.85, 1 },
	taunt = { 1, 0.6, 0.2 }, kill = { 1, 0.85, 0.6 }, morph = { 1, 1, 1 },
}
local ACT_TIME = 0.6
local WHITE, GOLD, BLACK = { 1, 1, 1 }, { 1, 0.82, 0.35 }, { 0, 0, 0 }
local ROOT = { 0.55, 0.95, 0.4 }
local FIGURE = { T = ART .. "token-tank", H = ART .. "token-healer", M = ART .. "token-melee", R = ART .. "token-ranged" }
-- what is no player: an enemy, an object in the room ("o"), somebody friendly ("f"); "-" is not drawn, it only carries areas
local TOKEN = { [""] = ART .. "token-enemy", o = ART .. "token-object", f = ART .. "token-friend" }
local FRAME = { [""] = ART .. "token-frame", o = ART .. "token-frame-object", f = ART .. "token-frame-friend" }
local NONE = {}

local g, role, now, bossName = nil, "melee", 0, nil
local me -- the figure of the raid that stands for the viewer; nobody in a replay
local frame, canvas, arena, board, mouse, overlay
local W, H, scale, middleX, middleY, lift = 0, 0, 1, 0, 0, 0
local X, Y = {}, {}      -- where every figure is on the stage, in pixels from its middle
local walks = {}         -- [figure] = true while it moves
local states = {}        -- [figure] = "hold" or "dead"
local figureSize = 18    -- the disc of a player, in pixels

-- Pools -------------------------------------------------------------------------------------------------------

local function take(p)
	p.used = p.used + 1
	local item = p[p.used]
	if not item then
		item = p.make()
		p[p.used] = item
		if p.used > p.shown then item:Show() end
	elseif p.used > p.shown then
		item:Show()
	end
	return item
end

-- Off the pixel grid, so that what moves glides.
local function gliding(texture)
	if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
	if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
	return texture
end

-- The game draws a creature's face from its model. It may have to load that first and says when it has (PORTRAITS_UPDATED):
-- then every face is set once more. False where the client has no such model.
local faces = {} -- [texture] = display

function DR.SetFace(texture, display)
	local ok = display and display > 0 and type(SetPortraitTextureFromCreatureDisplayID) == "function"
		and pcall(SetPortraitTextureFromCreatureDisplayID, texture, display) or false
	faces[texture] = ok and display or nil
	return ok
end

local loaded = CreateFrame("Frame")
loaded:RegisterEvent("PORTRAITS_UPDATED")
loaded:SetScript("OnEvent", function()
	for texture, display in pairs(faces) do pcall(SetPortraitTextureFromCreatureDisplayID, texture, display) end
end)

-- A set of pools: everything taken since the last Settle stays on the stage, the rest hides. The film has one, what is drawn
-- on it (BoardTools.lua) another.
function Stage.Pools()
	local pools = {}
	local set = {}
	function set.Pool(make)
		local p = { make = make, used = 0, shown = 0 }
		pools[#pools + 1] = p
		return p
	end
	function set.Settle()
		for _, p in ipairs(pools) do
			for i = p.used + 1, p.shown do p[i]:Hide() end
			p.shown, p.used = p.used, 0
		end
	end
	function set.Pictures(parent, layer, sub, blend)
		return set.Pool(function()
			local texture = gliding(parent:CreateTexture(nil, layer, nil, sub))
			if blend then texture:SetBlendMode(blend) end
			return texture
		end)
	end
	function set.Lines(parent, layer, sub)
		return set.Pool(function()
			local line = gliding(parent:CreateLine(nil, layer, nil, sub))
			line:SetColorTexture(1, 1, 1, 1)
			return line
		end)
	end
	return set
end

local film = Stage.Pools()
local pool, settle, pictures, lines = film.Pool, film.Settle, film.Pictures, film.Lines

local function paint(texture, art, x, y, size, c, alpha, angle)
	if texture.art ~= art then
		texture.art = art
		texture:SetTexture(art, "CLAMP", "CLAMP", "TRILINEAR")
	end
	texture:SetSize(size, size)
	texture:SetPoint("CENTER", canvas, "CENTER", x, y)
	texture:SetVertexColor(c[1], c[2], c[3], alpha)
	angle = angle or 0
	if texture.angle ~= angle then
		texture.angle = angle
		texture:SetRotation(-rad(angle)) -- compass angles turn clockwise, the game's the other way
	end
	return texture
end

local function stroke(p, x0, y0, x1, y1, width, c, alpha)
	local line = take(p)
	line:SetStartPoint("CENTER", canvas, x0, y0)
	line:SetEndPoint("CENTER", canvas, x1, y1)
	line:SetThickness(width)
	line:SetVertexColor(c[1], c[2], c[3], alpha)
end
Stage.Take, Stage.Paint, Stage.Stroke = take, paint, stroke -- for BoardTools.lua

-- Yards and pixels ------------------------------------------------------------------------------------------------

-- A place of the guide in pixels from the middle of the stage, and back.
function Stage:ToPixels(x, y)
	return (x - middleX) * scale, (y - middleY) * scale + lift
end

function Stage:ToYards(px, py)
	return px / scale + middleX, (py - lift) / scale + middleY
end

function Stage:Scale()
	return scale
end

-- The mouse in pixels from the middle of the stage.
function Stage:Cursor()
	local x, y = GetCursorPosition()
	local s = frame:GetEffectiveScale()
	local cx, cy = frame:GetCenter()
	return x / s - cx, y / s - cy
end

local function at(where)
	if type(where) == "table" then return Stage:ToPixels(where[1], where[2]) end
	return X[where], Y[where]
end

-- Areas ------------------------------------------------------------------------------------------------------------------

local fills, grows, edges, strokes, shots, glows, foePool, labels, labelShades, figures, youRing, youFigure, youLabel, youShade, flashes, badgeBacks, badges
local trails
local numbers, raidIcons, floorIcons, plates, signs

local function ringArt(size)
	return ART .. (size < 60 and "ring" or size < 170 and "ring-thin" or "ring-fine")
end

local function shape(art, edge, x, y, r, c, fill, grow, f, line, angle)
	local size = 2 * r / INSIDE
	if fill > 0 then paint(take(fills), art, x, y, size, c, fill, angle) end
	if grow > 0 and f > 0.02 then paint(take(grows), art, x, y, size * f, c, grow, angle) end
	if line > 0 then paint(take(edges), edge, x, y, size, c, line, angle) end
end

local function beam(x, y, angle, length, width, c, fill, grow, f, line)
	local s, k = sin(rad(angle)), cos(rad(angle))
	local ex, ey = x + s * length, y + k * length
	if fill > 0 then stroke(strokes, x, y, ex, ey, width, c, fill) end
	if grow > 0 and f > 0.02 then stroke(strokes, x, y, x + s * length * f, y + k * length * f, width, c, grow) end
	if line > 0 then
		local qx, qy = k * width / 2, -s * width / 2
		stroke(strokes, x + qx, y + qy, ex + qx, ey + qy, 1.6, c, line)
		stroke(strokes, x - qx, y - qy, ex - qx, ey - qy, 1.6, c, line)
		stroke(strokes, x + qx, y + qy, x - qx, y - qy, 1.6, c, line)
		stroke(strokes, ex + qx, ey + qy, ex - qx, ey - qy, 1.6, c, line)
	end
end

local function directionOf(a, x, y)
	if type(a.dir) ~= "string" then return a.dir or 0 end
	local tx, ty = at(a.dir)
	return tx and Guide.Angle(x, y, tx, ty) or 0
end

-- 1 where it is, 0 where it is gone or not there yet.
local function presence(where, t)
	return type(where) == "string" and Guide:Presence(g, where, t) or 1
end

local function drawArea(a, t)
	local x, y = at(a.at)
	if not x then return end
	local c, kind = TONE[a.m] or TONE.d, a.k
	local fade = min(1, (t - a.t) / 0.15)
	local f = a.hit > a.t and min(1, (t - a.t) / (a.hit - a.t)) or 1
	local after = t > a.hit and min(1, (t - a.hit) / max(0.05, a.e - a.hit)) or nil
	if kind == "link" then
		local tx, ty = at(a.to)
		if not tx then return end
		c = SCHOOL[a.s] or c
		local alpha = fade * (1 - (after or 0)) * presence(a.at, t) * presence(a.to, t) -- it goes with the one who holds it
		if alpha <= 0 then return end
		stroke(strokes, x, y, tx, ty, max(6, (a.w or 1) * scale), c, 0.24 * alpha)
		stroke(strokes, x, y, tx, ty, 2.2, c, 0.95 * alpha)
		for k = 0, 2 do -- lights run along it
			local way = (t * 0.8 + k / 3) % 1
			paint(take(glows), MEDIA .. "glow", x + (tx - x) * way, y + (ty - y) * way, 13, c, alpha * sin(pi * way))
		end
	elseif kind == "shot" then
		local tx, ty = at(a.to)
		if not tx then return end
		c = SCHOOL[a.s] or c
		if after then
			paint(take(glows), MEDIA .. "glow", tx, ty, 34 + 14 * after, c, 0.9 * (1 - after))
			return
		end
		local px, py, back = x + (tx - x) * f, y + (ty - y) * f, max(0, f - 0.16)
		stroke(shots, x + (tx - x) * back, y + (ty - y) * back, px, py, 3, c, 0.55)
		paint(take(glows), MEDIA .. "glow", px, py, 24, c, 1)
	elseif kind == "wave" then
		local r = (a.r0 + (a.r - a.r0) * f) * scale
		local alpha = fade * (f > 0.85 and (1 - f) / 0.15 or 1)
		if r > 2 and alpha > 0 then
			local size = 2 * r / INSIDE
			paint(take(fills), ART .. "disc", x, y, size, c, 0.13 * alpha)
			paint(take(edges), ringArt(size), x, y, size, c, 0.95 * alpha)
			paint(take(edges), ringArt(size * 0.9), x, y, size * 0.93, c, 0.4 * alpha)
		end
	elseif kind == "zone" then
		local r = (a.r + ((a.r1 or a.r) - a.r) * f) * scale
		local alpha = fade * (1 - (after or 0))
		local pulse = 0.5 + 0.5 * sin(t * 2.6)
		shape(ART .. "disc", ringArt(2 * r), x, y, r, c, (0.3 + 0.07 * pulse) * alpha, 0.1 * alpha, 0.55 + 0.35 * pulse, 0.9 * alpha)
	else
		local fill, grow, line, r = 0.2 * fade, 0.3 * fade, 0.95 * fade, a.r * scale
		if after then -- it has hit: a flash that goes out and grows a little
			fill, grow, line, r = 0.8 * (1 - after) ^ 1.6, 0, 1 - after, r * (1 + 0.05 * after)
		end
		if kind == "circle" then
			shape(ART .. "disc", ringArt(2 * r), x, y, r, c, fill, grow, f, line)
		elseif kind == "cone" then
			local art = ART .. "cone" .. floor(a.a + 0.5)
			shape(art, art .. "-edge", x, y, r, c, fill, grow, f, line, directionOf(a, x, y))
		elseif kind == "rect" then
			beam(x, y, directionOf(a, x, y), r, a.w * scale, c, fill, grow, f, line)
		end
	end
end

-- Enemies --------------------------------------------------------------------------------------------------------------------

local function makeFoe()
	local f = CreateFrame("Frame", nil, canvas)
	f.Glow = f:CreateTexture(nil, "BACKGROUND")
	f.Glow:SetTexture(MEDIA .. "glow")
	f.Glow:SetBlendMode("ADD")
	f.Glow:SetVertexColor(1, 0.15, 0.08, 0.9)
	f.Shade = gliding(f:CreateTexture(nil, "BACKGROUND", nil, 1)) -- under what flies
	f.Shade:SetTexture(MEDIA .. "glow")
	f.Shade:SetVertexColor(0, 0, 0, 0.85)
	f.Back = gliding(f:CreateTexture(nil, "BORDER"))
	f.Back:SetAllPoints()
	f.Portrait = gliding(f:CreateTexture(nil, "ARTWORK"))
	f.Ring = gliding(f:CreateTexture(nil, "OVERLAY"))
	f.Ring:SetAllPoints()
	f.Facing = gliding(f:CreateTexture(nil, "OVERLAY", nil, 2))
	f.Facing:SetTexture(ART .. "facing", "CLAMP", "CLAMP", "TRILINEAR")
	f.Facing:SetPoint("CENTER")
	return f
end

-- Without a face (a creature of the guide the client has no model for) the skull stays.
local function portrait(f, display)
	if f.display == display then return end
	f.display = display
	f.pictured = DR.SetFace(f.Portrait, display)
	f.Portrait:SetShown(f.pictured)
	f.Ring:SetShown(f.pictured)
end

-- Names stand under the bosses only (B, B2, ...), every other enemy tells its own under the mouse.
local function isBoss(name)
	return name:sub(1, 1) == "B"
end

local function foeName(name, t)
	local kind = Guide:Kind(g, name, t)
	if kind and kind.name then return Guide:CreatureName(g, kind) end
	return bossName or ""
end

local function foeSize(name, t)
	local kind = Guide:Kind(g, name, t)
	local size = 2 * (kind and kind[2] or 2) * scale
	if isBoss(name) then return min(130, max(34, size)) end
	return min(70, max(17, size))
end

-- Whether a figure is in one of the spans { from, to, name } of a list now.
local function within(list, name, t)
	for _, span in ipairs(list or NONE) do
		if span[3] == name and t >= span[1] and t < span[2] then return true end
	end
	return false
end

-- How far a figure is off the ground, 0 to 1.
local function height(name, t)
	for _, span in ipairs(g.air or NONE) do
		if span[3] == name and t >= span[1] and t < span[2] + 0.6 then
			return min(1, (t - span[1]) / 0.6, t >= span[2] and 1 - (t - span[2]) / 0.6 or 1)
		end
	end
	return 0
end

-- Where several bosses fight, each has its name on the plan: { name, text, x, y, side, alpha, wide, at }, collected while the
-- enemies are drawn. at: the height of the name, nil without one.
local named, names = {}, 0

local function drawFoes(t)
	local level = canvas:GetFrameLevel() + 2
	names = 0
	for i, name in ipairs(g.foes) do
		local there = Guide:Presence(g, name, t)
		local kind = there > 0 and Guide:Kind(g, name, t)
		local look = kind and kind.look or ""
		if there > 0 and look ~= "-" then
			local f = take(foePool)
			local d = foeSize(name, t)
			local up = height(name, t)
			local side = d / DISC * (0.75 + 0.25 * there) * (1 + 0.14 * up)
			f:SetFrameLevel(level + (isBoss(name) and 0 or 2) + i % 2 + (up > 0 and 4 or 0)) -- a small one stands on the boss, who flies over all
			f:SetSize(side, side)
			f:SetPoint("CENTER", canvas, "CENTER", X[name], Y[name] + up * d * 0.22)
			f:SetAlpha(there)
			f.Shade:SetShown(up > 0)
			if up > 0 then
				f.Shade:SetSize(side * 1.2, side * 0.75)
				f.Shade:SetPoint("CENTER", 0, -side * (0.2 + 0.42 * up))
			end
			if f.look ~= look then
				f.look, f.raging = look, nil
				f.Back:SetTexture(TOKEN[look], "CLAMP", "CLAMP", "TRILINEAR")
				f.Facing:SetShown(look == "")
			end
			portrait(f, kind and kind[3])
			if f.pictured then
				f.Portrait:SetSize(side * 0.7, side * 0.7)
				f.Portrait:SetPoint("CENTER")
			end
			local rage = within(g.rage, name, t)
			if f.raging ~= rage then
				f.raging = rage
				f.Ring:SetTexture(rage and ART .. "token-rage" or FRAME[look], "CLAMP", "CLAMP", "TRILINEAR")
			end
			f.Glow:SetShown(rage)
			if rage then
				local size = side * (1.7 + 0.12 * sin(t * 5))
				f.Glow:SetSize(size, size)
				f.Glow:SetPoint("CENTER")
			end
			if states[name] == "hold" then -- stunned or rooted
				paint(take(flashes), ART .. "ring", X[name], Y[name] + up * d * 0.22, side * 1.12 * (1 + 0.03 * sin(t * 7)), ROOT, 0.95)
			end
			f.Facing:SetSize(side * 1.05, side * 1.05)
			f.Facing:SetRotation(-rad(Guide:Facing(g, name, t)))
			-- a boss alone has its name above the plan already
			if isBoss(name) and g.bosses > 1 then
				names = names + 1
				local o = named[names] or {}
				named[names] = o
				o.name, o.text, o.x, o.y, o.side, o.alpha = name, foeName(name, t), X[name], Y[name] + up * d * 0.22, side, there
			end
		end
	end
end

-- The raid -------------------------------------------------------------------------------------------------------------------

-- What a player who stands and fights does, so that nobody looks frozen: melee and tanks strike at their target now and
-- then, ranged send their spells, healers heal the tank. Only for the eye; what matters is in the guide.
local function strike(i, name, x, y, t)
	local target = Guide:Target(g, name, t)
	local tx, ty = target and X[target], target and Y[target]
	if not tx or t < g.pull or Guide:Presence(g, target, t) < 1 then return x, y end
	local dx, dy = tx - x, ty - y
	local far = (dx * dx + dy * dy) ^ 0.5
	local kind = Guide:Kind(g, target, t)
	local size = kind and kind[2] or 2 -- the bigger a boss, the farther away it can be hit
	if far < 1 or far > (size + max(6, 2 * size)) * scale then return x, y end
	local phase = (t + i * 0.61) % 1.7
	if phase > 0.3 then return x, y end
	local step = sin(pi * phase / 0.3) * min(5, 0.8 * scale)
	return x + dx / far * step, y + dy / far * step
end

local function volley(i, name, x, y, t, healer)
	if t < g.pull then return end
	local target
	if healer then
		target = Guide:Target(g, name, t) or Guide:Watched(g, "B", t) or "T1"
	else
		target = Guide:Target(g, name, t)
		if not target or Guide:Presence(g, target, t) < 1 then return end
	end
	local tx, ty = target and X[target], target and Y[target]
	if not tx then return end
	-- nobody casts across the whole room; a big enemy can be hit from farther away (measured in the fights of the replays)
	local kind = not healer and Guide:Kind(g, target, t)
	local reach = (42 + 2 * (kind and kind[2] or 0)) * scale
	if (tx - x) * (tx - x) + (ty - y) * (ty - y) > reach * reach then return end
	local period, flight = healer and 3.1 or 2.3, 0.45
	local phase = (t + i * 0.83) % period
	if phase >= flight then return end
	local f = phase / flight
	local c = healer and SCHOOL[4] or SCHOOL[3 + (i * 3) % 5]
	paint(take(glows), MEDIA .. "glow", x + (tx - x) * f, y + (ty - y) * f, max(8, figureSize * 0.55), c, 0.8 * sin(pi * min(1, f + 0.15)))
end

-- A player of a replay: the sign of the role in the colour of the class, and behind who runs the way just run.
local GREY = { 0.5, 0.5, 0.5 }
local TINT = {} -- [colour of a class] = the same as a list
local TRAIL, PIECES = 1.5, 3 -- so many seconds of the way, in so many pieces

local function drawClass(name, x, y, side, dead, t)
	local _, class = Guide:ClassName(g, name)
	if class and not TINT[class] then TINT[class] = { class.r, class.g, class.b } end
	local c = dead and GREY or TINT[class or NONE] or WHITE
	if not dead then
		local ax, ay = X[name], Y[name]
		for k = 1, PIECES do
			local bx, by = Stage:ToPixels(Guide:Place(g, name, max(0, t - TRAIL * k / PIECES)))
			if abs(ax - bx) + abs(ay - by) > 0.5 then stroke(trails, ax, ay, bx, by, 2.4, c, 0.62 * (1 - (k - 1) / PIECES)) end
			ax, ay = bx, by
		end
	end
	paint(take(figures), ART .. "token-class-" .. (dead and "dead" or Guide.RoleOf(name)), x, y, side, c, dead and 0.75 or 1)
end

local function drawRaid(t)
	local side = figureSize / DISC
	for i, name in ipairs(g.raid) do
		local x, y = X[name], Y[name]
		local state = states[name]
		local letter = name:sub(1, 1)
		if not state and not walks[name] then
			if letter == "M" or letter == "T" then
				x, y = strike(i, name, x, y, t)
			else
				volley(i, name, x, y, t, letter == "H")
			end
		end
		local mine = name == me
		local size = mine and side * 1.35 or side
		local dead = state == "dead"
		if g.replay then
			drawClass(name, x, y, side, dead, t)
		else
			local figure = mine and youFigure or take(figures)
			paint(figure, FIGURE[letter], x, y, size, WHITE, dead and 0.5 or 1)
			if figure.dead ~= dead then
				figure.dead = dead
				figure:SetDesaturated(dead)
			end
		end
		if mine then
			paint(youRing, ART .. "token-you", x, y, size * 1.17 * (1 + 0.035 * sin(t * 4)), WHITE, 1)
			youLabel:SetPoint("TOP", canvas, "CENTER", x, y - size * 0.5)
			youShade:SetPoint("CENTER", youLabel)
		end
		if state == "hold" then
			local ring = side * (mine and 1.75 or 1.3)
			paint(take(flashes), ART .. "ring", x, y, ring * (1 + 0.04 * sin(t * 7)), ROOT, 0.95)
		end
	end
end

-- Spells on the figures ------------------------------------------------------------------------------------------------------

local perFigure, perSpell, perSide, perMark = {}, {}, {}, {}

-- What belongs to a figure stands over it, or on its right, its left or under it when over it somebody else would be hidden.
local SIDES = { { 0, 1, 1 }, { 1, 0, 1 }, { -1, 0, -1 }, { 0, -1, 1 } } -- right, up, and to which side the next one goes
local spells, marks = {}, {}            -- [figure] = the side its spells and its raid mark have now
local taken = { {}, {}, {}, {} }        -- [side][figure] = the pixels there that are in use already

-- How much of the figures that stand still a square on one side of a figure would hide: 1 is a whole one. Over the edge of the
-- stage counts the same. r, half: the figure and the square from their middles.
local function hides(side, name, r, half, t)
	local d = r + half + 2 + (taken[side][name] or 0)
	local x, y = X[name] + SIDES[side][1] * d, Y[name] + SIDES[side][2] * d
	local sum = (abs(x) + half > W / 2 or abs(y) + half > H / 2) and 1 or 0
	for other, ox in pairs(X) do
		if other ~= name and not walks[other] and states[other] ~= "dead" and abs(ox - x) < half + 60 then
			local foe = g.kinds[other]
			local r = foe and foeSize(other, t) / 2 or figureSize * (other == me and 0.68 or 0.5)
			local across, along = half + r - abs(ox - x), half + r - abs(Y[other] - y)
			if across > 0 and along > 0 and (not foe or Guide:Presence(g, other, t) > 0.5 and Guide:Kind(g, other, t).look ~= "-") then
				sum = sum + min(1, across / (2 * r)) * min(1, along / (2 * r))
			end
		end
	end
	return sum
end

-- The side for a square of this size on a figure. It stays where it is until it hides somebody and another side is much
-- better, and while the figure walks, so that nothing jumps to and fro.
local function sideFor(list, name, r, half, t)
	local side = list[name] or 1
	local least = walks[name] and 0 or hides(side, name, r, half, t)
	if least > 0.4 then
		least = least * 0.5
		for i = 1, 4 do
			-- under the viewer stands "You", under one of several bosses its name
			if i ~= side and not (i == 4 and (name == me or isBoss(name) and g.bosses > 1)) then
				local h = hides(i, name, r, half, t)
				if h < least then side, least = i, h end
			end
		end
	end
	list[name] = side
	return side
end

-- The spells that lie on somebody now: icons over the figure with the seconds left. Lies one on half the raid, only the
-- viewer's figure shows it.
local function drawAuras(t)
	for name in pairs(spells) do
		if not perFigure[name] then spells[name] = nil end -- the last picture had none on it
	end
	for name in pairs(perFigure) do perFigure[name] = nil end
	for spell in pairs(perSpell) do perSpell[spell] = nil end
	for i = 1, 4 do
		for name in pairs(taken[i]) do taken[i][name] = nil end
	end
	for _, a in ipairs(g.auras or NONE) do
		if t >= a[1] and t < a[2] then perSpell[a[4]] = (perSpell[a[4]] or 0) + 1 end
	end
	for _, a in ipairs(g.auras or NONE) do
		if t >= a[1] and t < a[2] and X[a[3]] and (perSpell[a[4]] <= 6 or a[3] == me)
			and (not g.kinds[a[3]] or Guide:Presence(g, a[3], t) > 0.5) then
			local name = a[3]
			local mine = name == me
			local size = min(24, max(12, figureSize * 0.8)) * (mine and 1.3 or 1)
			local n = perFigure[name] or 0
			perFigure[name] = n + 1
			local r = g.kinds[name] and foeSize(name, t) / 2 or figureSize * (mine and 0.72 or 0.5)
			local side = n > 0 and spells[name] or sideFor(spells, name, r, (size + 3) / 2, t)
			local way = SIDES[side]
			local counts = not a.quiet and (mine or perSpell[a[4]] <= 3)
			local d = r + size / 2 + 3
			local x, y = X[name] + way[1] * d + way[3] * n * (size + 3), Y[name] + way[2] * d
			local c = TONE[a.m] or TONE.n
			local alpha = min(1, (t - a[1]) / 0.12)
			local back = take(badgeBacks)
			back:SetSize(size + 3, size + 3)
			back:SetPoint("CENTER", canvas, "CENTER", x, y)
			back:SetVertexColor(c[1], c[2], c[3], alpha)
			local badge = take(badges)
			local icon = g.icons and g.icons[a[4]] or 134400 -- the game's question mark
			if badge.icon ~= icon then
				badge.icon = icon
				badge:SetTexture(icon)
			end
			badge:SetSize(size, size)
			badge:SetPoint("CENTER", canvas, "CENTER", x, y)
			badge:SetAlpha(alpha)
			if counts then
				local number = take(numbers)
				local left = ceil((a.full or a[2]) - t) -- full: how long it would have lain there without a dispel
				if number.left ~= left then
					number.left = left
					number:SetText(left)
				end
				number:SetPoint("CENTER", canvas, "CENTER", x, side == 4 and y - size / 2 - 6 or y + size / 2 + 6)
			end
			perSide[name] = max(perSide[name] or 0, way[2] == 0 and (n + 1) * (size + 3) + 1 or size + (counts and 14 or 4))
		end
	end
	for name, room in pairs(perSide) do -- a raid mark there goes behind them
		taken[spells[name]][name], perSide[name] = room, nil
	end
end

-- Short things that happen: a hit, a heal, an interrupt ...
local function drawActs(t)
	for _, a in ipairs(g.acts or NONE) do
		local since = t - a[1]
		if since >= 0 and since < ACT_TIME and X[a[2]] then
			local f, c = since / ACT_TIME, ACT[a[3]] or WHITE
			local x, y = X[a[2]], Y[a[2]]
			local size = (g.kinds[a[2]] and foeSize(a[2], t) or figureSize) / DISC
			if a[4] then
				local tx, ty = at(a[4])
				if tx then
					stroke(shots, x, y, tx, ty, 2.6, c, 0.9 * (1 - f))
					local there = type(a[4]) == "string" and g.kinds[a[4]] and foeSize(a[4], t) or figureSize
					paint(take(flashes), ART .. "ring", tx, ty, there / DISC * (1.1 + 0.8 * f), c, 1 - f)
				end
			elseif a[3] == "heal" then
				paint(take(flashes), MEDIA .. "role-healer", x, y + size * (0.35 + 0.55 * f), max(10, size * 0.55), c, 1 - f * f)
			else
				paint(take(flashes), ART .. "ring", x, y, size * (1.05 + 0.9 * f), c, 1 - f)
				if a[3] == "hurt" then paint(take(glows), MEDIA .. "glow", x, y, size * 1.5, c, 0.8 * (1 - f)) end
			end
		end
	end
end

-- One of the eight raid marks, from the game's sheet of them.
function Stage.RaidIcon(texture, n)
	if texture.mark == n then return end
	texture.mark = n
	texture:SetTexture(RAID_ICONS)
	local left, top = ((n - 1) % 4) * 0.25, floor((n - 1) / 4) * 0.25
	texture:SetTexCoord(left, left + 0.25, top, top + 0.25)
end

local function drawMarks(t)
	for name in pairs(marks) do
		if not perMark[name] then marks[name] = nil end
	end
	for name in pairs(perMark) do perMark[name] = nil end
	for _, m in ipairs(g.marks or NONE) do
		if t >= m[1] and t < m[2] then
			local x, y = at(m[4])
			local name = type(m[4]) == "string" and m[4]
			local size = min(26, max(14, figureSize))
			local there
			if name then
				there = x and (not g.lives[name] or Guide:Presence(g, name, t) > 0.5)
			else -- one on the floor that the camera would cut in half stays away, and one the leader set elsewhere
				there = abs(x) < (W - size) / 2 and abs(y) < (H - size) / 2 and not (Stage.marked and Stage.marked[m[3]])
			end
			if there then
				if name then
					local r = g.kinds[name] and foeSize(name, t) / 2 or figureSize / 2
					local side = sideFor(marks, name, r, size / 2, t)
					local d = r + size / 2 + 2 + (taken[side][name] or 0)
					x, y = x + SIDES[side][1] * d, y + SIDES[side][2] * d
					taken[side][name] = (taken[side][name] or 0) + size + 2
					perMark[name] = true
				end
				local icon = take(name and raidIcons or floorIcons)
				Stage.RaidIcon(icon, m[3])
				icon:SetSize(size, size)
				icon:SetPoint("CENTER", canvas, "CENTER", x, y)
			end
		end
	end
end

-- The names of the bosses, over the players, who would cover them.
local spots = {} -- [boss] = "below", "above" or "none": where its name stood last

-- Whether a name with its middle at this height would lie on one that already has its place, the word "You" before all.
local function covered(n, y, room)
	local o = named[n]
	local function on(x, at, wide)
		return abs(x - o.x) < (wide + o.wide) / 2 + room and abs(at - y) < 11 + room
	end
	if me and on(X[me], Y[me] - figureSize / DISC * 0.68 - 6, youLabel:GetStringWidth()) then return true end
	for k = 1, n - 1 do
		if named[k].at and on(named[k].x, named[k].at, named[k].wide) then return true end
	end
	return false
end

-- Bosses that stand close together: the first has its name below, the next over the head, and where that is taken too the name
-- stays away. It comes back only when there is a little more room, else it would jump to and fro.
local function drawNames()
	for n = 1, names do
		local o, label = named[n], take(labels)
		if label.text ~= o.text then
			label.text = o.text
			label:SetText(o.text)
			label.wide = label:GetStringWidth()
		end
		o.wide = label.wide
		local below, above = o.y - o.side / 2 - 5, o.y + o.side / 2 + 6 + (taken[1][o.name] or 0) -- over the spells and the raid mark
		local spot = not covered(n, below, spots[o.name] == "below" and 0 or 5) and "below" or not covered(n, above, 0) and "above" or "none"
		spots[o.name] = spot
		o.at = spot == "below" and below or spot == "above" and above or nil
		label:SetShown(o.at ~= nil)
		if o.at then
			label:SetPoint("CENTER", canvas, "CENTER", o.x, o.at)
			label:SetAlpha(o.alpha)
			local shade = take(labelShades)
			shade:SetSize(o.wide * 1.5 + 12, 24)
			shade:SetPoint("CENTER", canvas, "CENTER", o.x, o.at)
			shade:SetVertexColor(0, 0, 0, 0.75 * o.alpha)
		end
	end
end

-- Short signs on the plan: "1", "2" where the groups stand.
local function drawLabels(t)
	local size = min(27, max(18, figureSize * 1.4)) -- in a small window they would cover each other
	local font = size < 23 and "GameFontNormalSmall" or "GameFontNormal"
	for _, l in ipairs(g.labels or NONE) do
		if t >= l[1] and t < l[2] then
			local x, y = at(l[4])
			if x then
				local alpha = min(1, (t - l[1]) / 0.2, (l[2] - t) / 0.2)
				paint(take(plates), ART .. "disc", x, y, size, BLACK, 0.9 * alpha)
				paint(take(plates), ART .. "ring", x, y, size, GOLD, 0.95 * alpha)
				local fs = take(signs)
				if fs.font ~= font then
					fs.font = font
					fs:SetFontObject(font)
					fs:SetTextColor(1, 0.9, 0.6)
				end
				if fs.text ~= l[3] then
					fs.text = l[3]
					fs:SetText(l[3])
				end
				fs:SetAlpha(alpha)
				fs:SetPoint("CENTER", canvas, "CENTER", x, y)
			end
		end
	end
end

-- Texts over the plan ----------------------------------------------------------------------------------------------------------

local captions, chip, big
local bars = {}
local insetLeft, insetTop, insetFoot = 0, 0, 0 -- where the tools for drawing stand, the texts make room

local FONTS = { { 0, "GameFontHighlightSmall" }, { 430, "GameFontHighlight" }, { 900, "GameFontNormalLarge" } }
local ONE_LINE = 270 -- so high the plan is at least where both lines of text show

local function caption(fs, n, color, since, r, gr, b)
	if fs.n ~= n then
		fs.n = n
		local most = W - insetFoot - (W < 430 and 26 or 70)
		fs:SetWidth(0)
		fs:SetText(n and Guide:Text(g, n, color) or "")
		fs:SetTextColor(r, gr, b)
		if fs:GetStringWidth() > most then fs:SetWidth(most) end
		captions.changed = true
	end
	fs:SetAlpha(min(1, max(0, since / 0.25)))
end

-- What happens in white, above it in gold what the viewer's own role does.
local function drawCaptions(t)
	local step = g.steps[Guide:StepAt(g, t)]
	local all, own, allIndex, ownIndex = Guide:Lines(g, t, role)
	if all and own and H < ONE_LINE then -- a small plan has room for the newest line only; the steps beside it show both
		if step.lines[ownIndex][1] >= step.lines[allIndex][1] then all = nil else own = nil end
	end
	caption(captions.All, all, "ffdf94", all and t - step[2] - step.lines[allIndex][1] or 0, 0.98, 0.96, 0.92)
	caption(captions.Own, own, "fff3cf", own and t - step[2] - step.lines[ownIndex][1] or 0, 1, 0.82, 0.32)
	if captions.changed then
		captions.changed = false
		captions.RoleIcon:SetShown(own ~= nil)
		local high = (all and captions.All:GetStringHeight() or 0) + (own and captions.Own:GetStringHeight() + 7 or 0)
		captions.Shade:SetShown(high > 0)
		captions.Shade:SetHeight(high + 40)
	end
	if own then captions.RoleIcon:SetAlpha(captions.Own:GetAlpha()) end
end

local function castBar(i)
	local b = bars[i]
	if b then return b end
	b = CreateFrame("Frame", nil, overlay)
	b:SetSize(220, 20)
	b:Hide()
	b.Edge = b:CreateTexture(nil, "BACKGROUND")
	b.Edge:SetAllPoints()
	b.Back = b:CreateTexture(nil, "BORDER")
	b.Back:SetColorTexture(0.05, 0.04, 0.03, 1)
	b.Back:SetPoint("TOPLEFT", 1, -1)
	b.Back:SetPoint("BOTTOMRIGHT", -1, 1)
	b.Icon = b:CreateTexture(nil, "ARTWORK")
	b.Icon:SetPoint("LEFT", 1, 0)
	b.Icon:SetSize(18, 18)
	b.Icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.Fill = b:CreateTexture(nil, "ARTWORK")
	b.Fill:SetTexture(ART .. "bar")
	b.Fill:SetPoint("LEFT", 20, 0)
	b.Fill:SetHeight(18)
	b.Spark = b:CreateTexture(nil, "ARTWORK", nil, 2)
	b.Spark:SetColorTexture(1, 0.95, 0.75, 0.9)
	b.Spark:SetSize(1.5, 18)
	b.Spark:SetPoint("LEFT", b.Fill, "RIGHT", -1, 0)
	b.Name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.Name:SetPoint("LEFT", 25, 0)
	b.Name:SetPoint("RIGHT", -30, 0)
	b.Name:SetJustifyH("LEFT")
	b.Name:SetWordWrap(false)
	b.Name:SetShadowColor(0, 0, 0, 1)
	b.Name:SetShadowOffset(1, -1)
	b.Time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.Time:SetPoint("RIGHT", -5, 0)
	b.Time:SetShadowColor(0, 0, 0, 1)
	b.Time:SetShadowOffset(1, -1)
	b:SetMouseMotionEnabled(true)
	b:SetScript("OnEnter", function(self) Stage:SpellTooltip(self, self.spell) end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	bars[i] = b
	return b
end

local CUT_TIME, DONE_TIME = 1, 0.25

-- How long the bar of a spell stays after its end: an interrupted one says so, the others just fade.
local function fading(c)
	return c.cut and not c.fell and CUT_TIME or DONE_TIME
end

-- The spell a bar shows at a time (Guide.Ready gave every spell its bar): the last that began and still runs or fades.
local function castIn(row, t)
	local found
	for _, c in ipairs(g.casts or NONE) do
		if c[1] > t then break end
		if c.row == row and t >= c.from and t < (c.cut or c[2]) + fading(c) then found = c end
	end
	return found
end

local function drawCasts(t)
	-- in the middle; on a narrow plan at the right edge, clear of the boss's phase and health
	local wide, x = min(250, max(150, W * 0.36)), 0
	local least = 8 + insetLeft + (chip:IsShown() and chip:GetWidth() + 8 or 0)
	if (W - wide) / 2 < least then
		wide = min(wide, W - least - 8)
		x = W / 2 - 8 - wide / 2
	end
	for row = 1, 2 do
		local c = castIn(row, t)
		local b = castBar(row)
		if not c then
			b:Hide()
		else
			local stop = c.cut or c[2]
			if b.wide ~= wide or b.x ~= x or b.top ~= insetTop then
				b.wide, b.x, b.top = wide, x, insetTop
				b:SetWidth(wide)
				b:SetPoint("TOP", overlay, "TOP", x, -8 - insetTop - (row - 1) * 24)
			end
			if b.spell ~= c[4] or b.who ~= c[3] then
				b.spell, b.who = c[4], c[3]
				b.Icon:SetTexture(g.icons and g.icons[c[4]] or 134400)
				local name = Guide:SpellName(g, c[4])
				local kind = Guide:Kind(g, c[3], t)
				b.name = kind and kind.name and (Guide:CreatureName(g, kind) .. ": " .. name) or name
				b.state = nil
			end
			local f = min(1, (min(t, stop) - c[1]) / max(0.01, c[2] - c[1]))
			if c.channel then f = 1 - f end
			local state = t < stop and "on" or c.fell and "fell" or c.cut and "cut" or "done"
			if b.state ~= state then
				b.state = state
				b.Name:SetText(state == "cut" and L["Interrupted"] or b.name)
				if state == "cut" then
					b.Fill:SetVertexColor(0.75, 0.13, 0.1)
					b.Edge:SetColorTexture(0.85, 0.25, 0.18, 1)
				else
					local k = state == "done" and 1.25 or 1
					b.Fill:SetVertexColor(min(1, 0.86 * k), 0.52 * k, 0.12 * k)
					b.Edge:SetColorTexture(0.72, 0.56, 0.26, 1)
				end
			end
			if state == "cut" or (state == "done" and not c.channel) then f = 1 end
			b.Fill:SetWidth(max(0.5, (wide - 21) * f))
			b.Spark:SetShown(state == "on" and f > 0.01 and f < 0.995)
			local left = state == "on" and ("%.1f"):format(max(0, c[2] - t)) or ""
			if b.left ~= left then
				b.left = left
				b.Time:SetText(left)
			end
			b:SetAlpha(state == "on" and min(1, (t - c[1]) / 0.1) or max(0, 1 - (t - stop) / fading(c)))
			b:Show()
		end
	end
end

local function drawChip(t)
	local index = Guide:StepAt(g, t)
	local step = g.steps[index]
	local health = Guide:Health(g, t)
	local text = g.phases > 1 and L["Phase %d"]:format(step.phase or 1) or ""
	if health then
		local percent = floor(health + 0.5) .. " %"
		text = text == "" and percent or (text .. "  ·  " .. percent)
	end
	if chip.text ~= text then
		chip.text = text
		chip.Text:SetText(text)
		chip:SetShown(text ~= "")
		chip:SetWidth(chip.Text:GetStringWidth() + 16)
	end
	chip.Bar:SetShown(health ~= nil)
	if health then chip.Bar:SetWidth(max(0.5, (chip:GetWidth() - 2) * health / 100)) end
end

-- Room at the left and at the top for the tools of BoardTools.lua.
function Stage:SetInset(left, top, foot)
	if left == insetLeft and top == insetTop and foot == insetFoot then return end
	insetLeft, insetTop = left, top
	chip:SetPoint("TOPLEFT", 8 + left, -8 - top)
	if foot ~= insetFoot then
		insetFoot = foot
		captions.All:SetPoint("BOTTOM", overlay, "BOTTOM", foot / 2, 9)
		captions.All.n, captions.Own.n = false, false
	end
	if g then self:Draw(now) end
end

-- The big sign in the middle while the film stands still: play, or again at the end. Not while somebody draws or looks on
-- (Stage.quiet).
function Stage:SetState(state)
	self.state = state
	if not big then return end
	local on = not self.quiet and (state == "paused" or state == "ended")
	if on then big.Icon:SetTexture(MEDIA .. (state == "ended" and "again" or "play")) end
	big.want = on and 1 or 0
	big:Show()
	big:SetScript("OnUpdate", function(self, elapsed)
		local a = self:GetAlpha()
		a = self.want > a and min(1, a + elapsed / 0.15) or max(0, a - elapsed / 0.25)
		self:SetAlpha(a)
		if a == self.want then
			self:SetScript("OnUpdate", nil)
			if a == 0 then self:Hide() end
		end
	end)
end

-- Drawing a moment ---------------------------------------------------------------------------------------------------------------

local seen = {} -- the cut-out the camera shows now, and the size it was worked out for

-- The cut-out of the arena for a time: all of it on the stage, between the cast bar and the lines of text, and the picture
-- of the arena always up to the edges.
local function camera(t)
	local x0, y0, x1, y1 = Guide:View(g, t)
	if seen[1] == x0 and seen[2] == y0 and seen[3] == x1 and seen[4] == y1 and seen[5] == W and seen[6] == H and seen[7] == g then return end
	seen[1], seen[2], seen[3], seen[4], seen[5], seen[6], seen[7] = x0, y0, x1, y1, W, H, g
	local top, bottom = min(30, H * 0.08), min(58, H * 0.17)
	local wide, high = 2 * g.half * 16 / 9, 2 * g.half -- the picture of the arena, in yards
	scale = max(min(W / (x1 - x0), (H - top - bottom) / (y1 - y0)), W / wide, H / high)
	lift = (bottom - top) / 2
	local function within(middle, least, most)
		if least > most then return (least + most) / 2 end
		return max(least, min(most, middle))
	end
	local side = wide / 2 - W / 2 / scale
	middleX = within((x0 + x1) / 2, -side, side)
	middleY = within((y0 + y1) / 2, (H / 2 + lift) / scale - high / 2, high / 2 - (H / 2 - lift) / scale)
	figureSize = min(26, max(11, 2.9 * scale))
	arena:SetSize(wide * scale, high * scale)
	local x, y = Stage:ToPixels(0, 0)
	arena:SetPoint("CENTER", canvas, "CENTER", x, y)
	if Stage.onCamera then Stage.onCamera() end
end

function Stage:Draw(t)
	if not g or not frame or W < 1 then return end
	now = t
	camera(t)
	for name in pairs(states) do states[name] = nil end
	for _, h in ipairs(g.held or NONE) do
		if t >= h[1] and t < h[2] then states[h[3]] = h[4] end
	end
	for name in pairs(g.paths) do
		local x, y, moving = Guide:Place(g, name, t)
		X[name], Y[name] = self:ToPixels(x, y)
		walks[name] = moving
	end
	for _, a in ipairs(g.areas or NONE) do
		if t < a.t then break end
		if t < a.e then drawArea(a, t) end
	end
	drawFoes(t)
	drawRaid(t)
	drawAuras(t)
	drawActs(t)
	drawMarks(t)
	drawNames()
	drawLabels(t)
	settle()
	drawCaptions(t)
	drawChip(t)
	drawCasts(t) -- after the phase and the health, which it stays clear of
	if self.onDraw then self.onDraw(t) end
end

-- Everything again for the size the stage has now.
function Stage:Layout()
	if not frame then return end
	W, H = frame:GetWidth(), frame:GetHeight()
	if not g or W < 1 or H < 1 then return end
	local font
	for _, f in ipairs(FONTS) do
		if W >= f[1] then font = f[2] end
	end
	for _, fs in ipairs({ captions.All, captions.Own }) do
		fs:SetFontObject(_G[font])
		fs.n = false
	end
	local size = min(74, max(40, H * 0.2))
	big:SetSize(size, size)
	big:SetPoint("CENTER", overlay, "CENTER", 0, 8)
	big.Icon:SetSize(size * 0.42, size * 0.42)
	self:Draw(now)
	if self.onLayout then self.onLayout() end
end

local ahead = {} -- pictures nobody sees: they make the game load the faces of who comes later

-- A new guide on the stage; name: the boss as its route calls it.
function Stage:SetGuide(guide, name)
	g, bossName, now = guide, name, 0
	me = not guide.replay and Guide.VIEWER[role] or nil
	youRing:SetShown(me ~= nil)
	youFigure:SetShown(me ~= nil)
	youLabel:SetShown(me ~= nil)
	youShade:SetShown(me ~= nil)
	for k in pairs(X) do X[k], Y[k] = nil, nil end
	for _, f in ipairs(foePool) do f.display = false end
	for name in pairs(spots) do spots[name] = nil end
	for name in pairs(spells) do spells[name] = nil end
	for name in pairs(marks) do marks[name] = nil end
	for _, b in ipairs(bars) do b.spell = nil end
	chip.text = nil
	arena.known = arena:SetTexture(ARENAS .. guide.key, "CLAMP", "CLAMP", "TRILINEAR") ~= false
	arena:SetShown(arena.known)
	local n = 0
	for _, npc in pairs(guide.npcs) do
		if (npc[3] or 0) > 0 then
			n = n + 1
			if not ahead[n] then
				ahead[n] = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
				ahead[n]:SetSize(1, 1)
				ahead[n]:SetPoint("TOPLEFT")
				ahead[n]:SetAlpha(0)
			end
			DR.SetFace(ahead[n], npc[3])
		end
	end
	self:Layout()
	-- a face the game had not loaded yet comes when it is set again
	for _, wait in ipairs({ 0.4, 1.2, 3 }) do
		C_Timer.After(wait, function()
			if g ~= guide or not frame:IsVisible() then return end
			for _, f in ipairs(foePool) do f.display = false end
			self:Draw(now)
		end)
	end
end

function Stage:SetRole(new)
	role = new
	me = g and not g.replay and Guide.VIEWER[new] or nil
	if not captions then return end
	captions.RoleIcon:SetTexture(MEDIA .. "role-" .. new)
	captions.All.n, captions.Own.n = false, false
	self:Draw(now)
end

-- What the mouse is over -------------------------------------------------------------------------------------------------------------

-- A spell as the game describes it, else its name.
function Stage:SpellTooltip(owner, spell, more)
	if not spell or not g then return end
	GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
	if not (GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, spell)) then
		GameTooltip:SetText(Guide:SpellName(g, spell))
	end
	if more then GameTooltip:AddLine(more, 1, 0.82, 0.35, true) end
	GameTooltip:Show()
end

local TONE_TEXT = {
	d = L["Red: get out before it fills up."],
	s = L["Blue: somebody has to stand in here."],
	h = L["Green: safe, stand here."],
}

-- The figure under a place of the stage (pixels), else the area: what, name or area.
function Stage:Under(px, py)
	local best, nearest = nil, 1e9
	for name in pairs(g.paths) do
		local kind = Guide:Kind(g, name, now)
		local there = not kind or (Guide:Presence(g, name, now) > 0.5 and kind.look ~= "-")
		if there and X[name] then
			local r = g.kinds[name] and foeSize(name, now) / 2 or figureSize * 0.62
			local d = ((X[name] - px) ^ 2 + (Y[name] - py) ^ 2) ^ 0.5
			if d <= r and d / r < nearest then best, nearest = name, d / r end
		end
	end
	if best then return "figure", best end
	for i = #(g.areas or NONE), 1, -1 do
		local a = g.areas[i]
		if now >= a.t and now < a.e and (a.k == "circle" or a.k == "zone" or a.k == "cone" or a.k == "rect") then
			local x, y = at(a.at)
			if x then
				local d = ((x - px) ^ 2 + (y - py) ^ 2) ^ 0.5
				local r = max(a.r, a.r1 or 0) * scale
				local inside = d <= r
				if inside and a.k ~= "circle" and a.k ~= "zone" then
					local off = (Guide.Angle(x, y, px, py) - directionOf(a, x, y) + 180) % 360 - 180
					if a.k == "cone" then
						inside = abs(off) <= a.a / 2
					else
						inside = abs(off) < 90 and abs(sin(rad(off))) * d <= a.w * scale / 2
					end
				end
				if inside then return "area", a end
			end
		end
	end
	return nil
end

local function describe(what, thing)
	if what == "area" then
		local text = TONE_TEXT[thing.m]
		if thing.spell then
			Stage:SpellTooltip(mouse, thing.spell, text)
		elseif text then
			GameTooltip:SetOwner(mouse, "ANCHOR_CURSOR")
			GameTooltip:SetText(text, 1, 0.82, 0.35, 1, true)
			GameTooltip:Show()
		end
		return
	end
	local title, spell
	if g.kinds[thing] then
		title = foeName(thing, now)
	else
		title = Guide:RoleName(Guide.RoleOf(thing))
		if g.replay then title = ("%s (%s)"):format(Guide:ClassName(g, thing), title) end
		if thing == me then title = L["You (%s)"]:format(title) end
	end
	for _, a in ipairs(g.auras or NONE) do
		if a[3] == thing and now >= a[1] and now < a[2] then spell = a[4] end
	end
	if spell then
		Stage:SpellTooltip(mouse, spell, title)
	else
		GameTooltip:SetOwner(mouse, "ANCHOR_CURSOR")
		GameTooltip:SetText(title)
		GameTooltip:Show()
	end
end

local wait = 0
local function hover(_, elapsed)
	wait = wait - elapsed
	if wait > 0 or not g then return end
	wait = 0.08
	if Stage.handler and Stage.handler("move", Stage:Cursor()) then return end
	local what, thing = Stage:Under(Stage:Cursor())
	if mouse.thing == thing and mouse.what == what then return end
	mouse.what, mouse.thing = what, thing
	GameTooltip:Hide()
	if thing then describe(what, thing) end
end

-- Making it -------------------------------------------------------------------------------------------------------------------------------

local function makeOverlay()
	overlay = CreateFrame("Frame", nil, frame)
	overlay:SetAllPoints()
	overlay:SetFrameLevel(canvas:GetFrameLevel() + 40) -- before its children, which build on it

	captions = {}
	captions.Shade = overlay:CreateTexture(nil, "BACKGROUND")
	captions.Shade:SetTexture(MEDIA .. "fade-bottom")
	captions.Shade:SetVertexColor(0, 0, 0, 0.95)
	captions.Shade:SetPoint("BOTTOMLEFT")
	captions.Shade:SetPoint("BOTTOMRIGHT")
	captions.Shade:SetHeight(60)
	for _, part in ipairs({ "All", "Own" }) do
		local fs = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		fs:SetJustifyH("CENTER")
		fs:SetSpacing(2)
		fs:SetShadowColor(0, 0, 0, 1)
		fs:SetShadowOffset(1, -1)
		captions[part] = fs
	end
	captions.All:SetPoint("BOTTOM", overlay, "BOTTOM", 0, 9)
	captions.Own:SetPoint("BOTTOM", captions.All, "TOP", 9, 7)
	captions.RoleIcon = overlay:CreateTexture(nil, "OVERLAY")
	captions.RoleIcon:SetSize(14, 14)
	captions.RoleIcon:SetPoint("RIGHT", captions.Own, "LEFT", -5, 0)
	captions.RoleIcon:SetVertexColor(1, 0.82, 0.32)

	chip = CreateFrame("Frame", nil, overlay)
	chip:SetSize(60, 18)
	chip:SetPoint("TOPLEFT", 8, -8)
	chip.Back = chip:CreateTexture(nil, "BACKGROUND")
	chip.Back:SetAllPoints()
	chip.Back:SetColorTexture(0.04, 0.03, 0.02, 0.78)
	chip.Bar = chip:CreateTexture(nil, "ARTWORK")
	chip.Bar:SetColorTexture(0.85, 0.2, 0.14, 1)
	chip.Bar:SetPoint("BOTTOMLEFT", 1, 1)
	chip.Bar:SetHeight(2)
	chip.Text = chip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	chip.Text:SetPoint("CENTER", 0, 1)
	chip.Text:SetTextColor(0.96, 0.92, 0.84)
	chip.Text:SetShadowColor(0, 0, 0, 1)
	chip.Text:SetShadowOffset(1, -1)

	big = CreateFrame("Frame", nil, overlay)
	big:SetAlpha(0)
	big:Hide()
	big.Back = big:CreateTexture(nil, "BACKGROUND")
	big.Back:SetTexture(ART .. "disc", "CLAMP", "CLAMP", "TRILINEAR")
	big.Back:SetVertexColor(0.03, 0.02, 0.01, 0.85)
	big.Back:SetAllPoints()
	big.Shade = big:CreateTexture(nil, "BACKGROUND", nil, -1)
	big.Shade:SetTexture(MEDIA .. "circle")
	big.Shade:SetVertexColor(0.03, 0.02, 0.01, 0.55)
	big.Shade:SetPoint("TOPLEFT", 2, -2)
	big.Shade:SetPoint("BOTTOMRIGHT", -2, 2)
	big.Edge = big:CreateTexture(nil, "ARTWORK")
	big.Edge:SetTexture(ART .. "ring-thin", "CLAMP", "CLAMP", "TRILINEAR")
	big.Edge:SetVertexColor(1, 0.86, 0.5, 0.9)
	big.Edge:SetAllPoints()
	big.Icon = big:CreateTexture(nil, "OVERLAY")
	big.Icon:SetPoint("CENTER", 0, 0)
	big.Icon:SetVertexColor(1, 0.95, 0.82)
end

-- The stage in a frame of the window; it fills it. Only one is ever made.
function Stage:Create(parent)
	if frame then return frame end
	frame = CreateFrame("Frame", nil, parent)
	frame:SetClipsChildren(true)
	self.frame = frame
	local back = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
	back:SetAllPoints()
	back:SetColorTexture(0.045, 0.038, 0.032, 1)

	canvas = CreateFrame("Frame", nil, frame)
	canvas:SetAllPoints()
	arena = gliding(canvas:CreateTexture(nil, "BACKGROUND", nil, -7))
	fills = pictures(canvas, "BORDER", 1)
	grows = pictures(canvas, "BORDER", 2)
	edges = pictures(canvas, "BORDER", 3)
	strokes = lines(canvas, "ARTWORK", 1)
	floorIcons = pictures(canvas, "ARTWORK", 2) -- raid marks on the floor lie under who stands there
	foePool = pool(makeFoe)

	local people = CreateFrame("Frame", nil, canvas)
	people:SetAllPoints()
	people:SetFrameLevel(canvas:GetFrameLevel() + 12)
	local vignette = people:CreateTexture(nil, "BACKGROUND")
	vignette:SetAllPoints()
	vignette:SetTexture(MEDIA .. "vignette")
	vignette:SetVertexColor(0, 0, 0, 0.42)
	trails = lines(people, "ARTWORK", 0)
	figures = pictures(people, "ARTWORK", 1)
	youRing = gliding(people:CreateTexture(nil, "ARTWORK", nil, 5))
	youFigure = gliding(people:CreateTexture(nil, "ARTWORK", nil, 6))
	flashes = pictures(people, "OVERLAY", 1)
	shots = lines(people, "OVERLAY", 2)
	glows = pictures(people, "OVERLAY", 3, "ADD")
	badgeBacks = pool(function()
		local texture = gliding(people:CreateTexture(nil, "OVERLAY", nil, 4))
		texture:SetColorTexture(1, 1, 1, 1)
		return texture
	end)
	badges = pool(function()
		local texture = gliding(people:CreateTexture(nil, "OVERLAY", nil, 5))
		texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		return texture
	end)
	raidIcons = pictures(people, "OVERLAY", 6)
	numbers = pool(function()
		local fs = people:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetDrawLayer("OVERLAY", 7)
		fs:SetShadowColor(0, 0, 0, 1)
		fs:SetShadowOffset(1, -1)
		return fs
	end)
	plates = pictures(people, "OVERLAY", 6)
	signs = pool(function()
		local fs = people:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		fs:SetDrawLayer("OVERLAY", 7)
		return fs
	end)
	labelShades = pool(function()
		local texture = gliding(people:CreateTexture(nil, "OVERLAY", nil, 3))
		texture:SetTexture(MEDIA .. "glow")
		return texture
	end)
	labels = pool(function()
		local fs = people:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		fs:SetDrawLayer("OVERLAY", 7)
		fs:SetTextColor(1, 0.9, 0.62)
		fs:SetShadowColor(0, 0, 0, 1)
		fs:SetShadowOffset(1, -1)
		return fs
	end)
	youShade = people:CreateTexture(nil, "OVERLAY", nil, 3)
	youShade:SetTexture(MEDIA .. "glow")
	youShade:SetVertexColor(0, 0, 0, 0.9)
	youLabel = people:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	youLabel:SetDrawLayer("OVERLAY", 7)
	youLabel:SetText(L["You"])
	youShade:SetSize(youLabel:GetStringWidth() * 2.1, 26)
	youLabel:SetTextColor(1, 0.86, 0.42)
	youLabel:SetShadowColor(0, 0, 0, 1)
	youLabel:SetShadowOffset(1, -1)

	-- what the raid leader draws (Board.lua)
	board = CreateFrame("Frame", nil, frame)
	board:SetAllPoints()
	board:SetFrameLevel(canvas:GetFrameLevel() + 20)
	self.board, self.canvas = board, canvas

	mouse = CreateFrame("Frame", nil, frame)
	mouse:SetAllPoints()
	mouse:SetFrameLevel(canvas:GetFrameLevel() + 30)
	mouse:EnableMouse(true)
	mouse:SetScript("OnEnter", function(m) m:SetScript("OnUpdate", hover) end)
	mouse:SetScript("OnLeave", function(m)
		m:SetScript("OnUpdate", nil)
		m.what, m.thing = nil, nil
		GameTooltip:Hide()
	end)
	mouse:SetScript("OnMouseDown", function(_, button)
		local x, y = Stage:Cursor()
		if Stage.handler then Stage.handler("down", x, y, button) end
	end)
	mouse:SetScript("OnMouseUp", function(_, button)
		local x, y = Stage:Cursor()
		if Stage.handler and Stage.handler("up", x, y, button) then return end
		if button == "LeftButton" and Stage.onClick then Stage.onClick() end
	end)
	self.mouse = mouse

	makeOverlay()
	self.overlay = overlay
	frame:SetScript("OnSizeChanged", function() Stage:Layout() end)
	return frame
end
