local _, DR = ...

-- Player position and camera orientation from the game's navigation marker. This is an independent
-- implementation of the projection workaround used after C_Navigation.GetDistance stopped answering.
local Projection = {}
DR.Projection = Projection

local PI = math.pi
local EYE = 2
local MIN_SAMPLES = 6
local MAX_ERROR = 4

local checkpoints = 0
local function checkpoint()
	local thread, main = coroutine.running()
	if not thread or main then return end
	checkpoints = checkpoints + 1
	if checkpoints >= 4 then
		checkpoints = 0
		coroutine.yield()
	end
end

local function wrap(a)
	return (a + PI) % (2 * PI) - PI
end

local function solve(A, b, n)
	local m = {}
	for i = 1, n do
		m[i] = {}
		for j = 1, n do m[i][j] = A[i][j] end
		m[i][n + 1] = b[i]
	end
	for col = 1, n do
		local pivot = col
		for row = col + 1, n do
			if math.abs(m[row][col]) > math.abs(m[pivot][col]) then pivot = row end
		end
		if math.abs(m[pivot][col]) < 1e-10 then return nil end
		m[col], m[pivot] = m[pivot], m[col]
		for row = col + 1, n do
			local f = m[row][col] / m[col][col]
			for k = col, n + 1 do m[row][k] = m[row][k] - f * m[col][k] end
		end
	end
	local out = {}
	for row = n, 1, -1 do
		local v = m[row][n + 1]
		for k = row + 1, n do v = v - m[row][k] * out[k] end
		out[row] = v / m[row][row]
	end
	return out
end

local function safeCall(fn, ...)
	if type(fn) ~= "function" then return nil end
	local result = { pcall(fn, ...) }
	if not result[1] then return nil end
	return unpack(result, 2)
end

function Projection.Geometry()
	local nav = safeCall(C_Navigation and C_Navigation.GetFrame)
	if not nav or not WorldFrame then return nil end
	local size = DR.Safe(safeCall(nav.GetSize, nav))
	if size == nil and issecretvalue and issecretvalue(safeCall(nav.GetSize, nav)) then return false end
	if type(size) ~= "number" then return nil end
	if size <= 0 then size = 16 end
	local w = DR.Safe(safeCall(WorldFrame.GetWidth, WorldFrame))
	local h = DR.Safe(safeCall(WorldFrame.GetHeight, WorldFrame))
	local cx = DR.Safe(safeCall(WorldFrame.GetCenter, WorldFrame))
	local cy = select(2, safeCall(WorldFrame.GetCenter, WorldFrame))
	cx, cy = DR.Safe(cx), DR.Safe(cy)
	local ws = DR.Safe(safeCall(WorldFrame.GetEffectiveScale, WorldFrame))
	local ns = DR.Safe(safeCall(nav.GetEffectiveScale, nav))
	if type(w) ~= "number" or type(h) ~= "number" or w <= 0 or h <= 0 then return nil end
	ws, ns = ws or 1, ns or 1
	local scale = ws / ns
	w, h = w * scale, h * scale
	cx, cy = (cx or w / (2 * scale)) * scale, (cy or h / (2 * scale)) * scale
	local angle = math.rad(tonumber(DR.Safe(safeCall(GetCVar, "cameraFov"))) or 90)
	local vertical = math.tan(0.3 * angle)
	local g = {
		w = w, h = h, cx = cx, cy = cy, mark = size * scale,
		focal = h / 2 / vertical, vertical = vertical,
	}
	g.front = 0.3 * angle * w / h - math.rad(10)
	g.back = math.rad(160) - 0.3 * angle * w / h
	g.blend = math.rad(5)
	g.pull = math.rad(20)
	g.frontEnd = math.min(g.front, g.back - g.blend)
	g.sideSpan = g.back - g.front
	g.blendStart = g.back - g.blend
	g.blendSpan = PI - g.blendStart
	g.slope = (w - g.mark) / 2 / (PI - g.back + g.blend)
	return g
end

function Projection.Kind(s, g)
	local edge = 0.75
	if s.x <= g.mark / 2 + edge or s.x >= g.w - g.mark / 2 - edge then return "side" end
	if s.y >= g.h - g.mark / 2 - edge then return "top" end
	if s.y <= g.mark / 2 + edge then return "low" end
	return "free"
end

function Projection.Project(q, s, g)
	local cy, sy = math.cos(q[4]), math.sin(q[4])
	local cp, sp = math.cos(q[5]), math.sin(q[5])
	local zoom = s.zoom or 0
	local dx = s.xw - (q[1] - cp * cy * zoom)
	local dy = s.yw - (q[2] - cp * sy * zoom)
	local dz = s.zw - (q[3] + EYE + sp * zoom)
	local forwardX, forwardY = cy, sy
	local lateralX, lateralY = sy, -cy
	local level = forwardX * dx + forwardY * dy
	local right = lateralX * dx + lateralY * dy
	local up = level * sp + dz * cp
	local ahead = level * cp - dz * sp
	local depth = math.max(math.abs(ahead), 1e-6)
	local px = g.cx + right * g.focal / depth
	local py = g.cy + up * g.focal / depth
	local half = g.mark / 2
	local rightLine, topLine = g.w - half, g.h - half

	if py < half then
		px = px + (g.cx - px) * (half - py) / (g.cy + half - py)
		py = half
	elseif py > topLine then
		px = px + (g.cx - px) * (topLine - py) / (g.cy - half - py)
		py = topLine
	end
	px = math.max(half, math.min(rightLine, px))

	local side = right < 0 and -1 or 1
	local across = right * side
	local round = math.atan2(across, ahead)
	if round > g.front then
		local edgeX = g.cx + side * (g.w / 2 - half)
		if round < g.back then
			local beyond = round - g.front
			local level2 = math.cos(beyond) * level + side * math.sin(beyond) * right
			local depth2 = math.abs(level2 * cp - dz * sp)
			local top = g.h - g.mark
			if depth2 > 1e-6 then
				top = math.min(top, g.cy + (level2 * sp + dz * cp) * g.focal / depth2 + half)
			end
			top = math.max(g.mark, top)
			top = top - (top - g.mark) * math.min(beyond / g.sideSpan, 1)
			local pull = math.min(beyond / g.pull, 1)
			px = px + (edgeX - px) * pull
			py = py + (top - half - py) * pull
		else
			px, py = edgeX, half
		end
	end
	if round > g.blendStart then
		local target = half + ((1 - (round - g.blendStart) / g.blendSpan) * side + 1) / 2 * (g.w - g.mark)
		local pull = round < g.back and (round - g.blendStart) / g.blend or 1
		px = px + (target - px) * pull
		py = py + (half - py) * pull * pull
	end
	return px, py
end

local function freeCamera(samples, g, yaw, pitch)
	local cy, sy = math.cos(yaw), math.sin(yaw)
	local cp, sp = math.cos(pitch), math.sin(pitch)
	local A = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }
	local b = { 0, 0, 0 }
	local count = 0
	for _, s in ipairs(samples) do
		if s.kind == "free" then
			local hx, hy = (s.x - g.cx) / g.focal, (s.y - g.cy) / g.focal
			local rows = {
				{ sy - hx * cp * cy, -cy - hx * cp * sy, hx * sp },
				{ cy * sp - hy * cp * cy, sy * sp - hy * cp * sy, cp + hy * sp },
			}
			for _, row in ipairs(rows) do
				local v = row[1] * s.xw + row[2] * s.yw + row[3] * s.zw
				for i = 1, 3 do
					b[i] = b[i] + row[i] * v
					for j = 1, 3 do A[i][j] = A[i][j] + row[i] * row[j] end
				end
			end
			count = count + 1
		end
	end
	if count < 3 then return nil end
	local c = solve(A, b, 3)
	if not c then return nil end
	return { c[1] + cp * cy * (samples[1].zoom or 0), c[2] + cp * sy * (samples[1].zoom or 0),
		c[3] - sp * (samples[1].zoom or 0) - EYE, yaw, pitch }
end

local function residuals(q, samples, g, prior, out)
	for i = 1, #samples do
		local s = samples[i]
		local x, y = Projection.Project(q, s, g)
		out[2 * i - 1], out[2 * i] = x - s.x, y - s.y
		checkpoint()
	end
	if prior then
		local n = 2 * #samples
		out[n + 1] = (q[1] - prior[1]) * (prior.flat or 0)
		out[n + 2] = (q[2] - prior[2]) * (prior.flat or 0)
		out[n + 3] = (q[3] - prior[3]) * (prior.tall or 0)
		return n + 3
	end
	return 2 * #samples
end

local function cost(q, samples, g, prior)
	local r = {}
	local n = residuals(q, samples, g, prior, r)
	local sum = 0
	for i = 1, n do sum = sum + math.min(r[i] * r[i], 40000) end
	return sum
end

local function rankCandidates(candidates, samples, g)
	for _, q in ipairs(candidates) do
		q.score = cost(q, samples, g)
		checkpoint()
	end
	table.sort(candidates, function(a, b) return a.score < b.score end)
end

local function refine(q, samples, g, prior)
	local r, trialR = {}, {}
	local lambda = 0.01
	for _ = 1, 12 do
		local n = residuals(q, samples, g, prior, r)
		local columns = {}
		for k = 1, 5 do columns[k] = {} end
		for k = 1, 5 do
			local t = { q[1], q[2], q[3], q[4], q[5] }
			local d = k <= 3 and 0.5 or 0.0001
			t[k] = t[k] + d
			residuals(t, samples, g, prior, trialR)
			for i = 1, n do columns[k][i] = (trialR[i] - r[i]) / d end
			checkpoint()
		end
		local A, b = {}, {}
		for i = 1, 5 do
			A[i], b[i] = {}, 0
			for k = 1, n do b[i] = b[i] + columns[i][k] * r[k] end
			for j = 1, 5 do
				A[i][j] = 0
				for k = 1, n do A[i][j] = A[i][j] + columns[i][k] * columns[j][k] end
			end
		end
		local improved = false
		for _ = 1, 5 do
			local D = {}
			for i = 1, 5 do
				D[i] = {}
				for j = 1, 5 do D[i][j] = A[i][j] end
				D[i][i] = D[i][i] + lambda * (A[i][i] + 1)
			end
			local step = solve(D, b, 5)
			if step then
				local t = {}
				for i = 1, 5 do t[i] = q[i] - step[i] end
				t[4], t[5] = wrap(t[4]), math.max(math.rad(-89), math.min(math.rad(89), t[5]))
				if cost(t, samples, g, prior) < cost(q, samples, g, prior) then
					q, lambda, improved = t, math.max(1e-6, lambda / 4), true
					break
				end
			end
			lambda = lambda * 10
			checkpoint()
		end
		if not improved then break end
		checkpoint()
	end
	local sum = 0
	for _, s in ipairs(samples) do
		local x, y = Projection.Project(q, s, g)
		sum = sum + (x - s.x) ^ 2 + (y - s.y) ^ 2
		checkpoint()
	end
	return q, math.sqrt(sum / (2 * #samples))
end

local function viewAt(x, y, z, pitch, samples, g)
	local cp, sp = math.cos(pitch), math.sin(pitch)
	local assumed, result = 0, nil
	for _ = 1, 2 do
		local estimates = {}
		for _, s in ipairs(samples) do
			local zoom = s.zoom or 0
			local dx = s.xw - (x - cp * math.cos(assumed) * zoom)
			local dy = s.yw - (y - cp * math.sin(assumed) * zoom)
			local bearing = math.atan2(dy, dx)
			if s.kind == "side" then
				local span = g.h - 2 * g.mark
				local round = g.front + (g.h - g.mark - s.y - g.mark / 2) / span * g.sideSpan
				if span > 1 and round > g.front + g.pull and round < g.back - g.blend then
					estimates[#estimates + 1] = bearing + (s.x < g.cx and -1 or 1) * round
				end
			end
		end
		if #estimates == 0 then return nil end
		local best, bestScore, bestCount
		for _, center in ipairs(estimates) do
			local score, count, sx, sy = 0, 0, 0, 0
			for _, yaw in ipairs(estimates) do
				local d = wrap(yaw - center)
				if math.abs(d) < math.rad(15) then
					count, sx, sy = count + 1, sx + math.sin(yaw), sy + math.cos(yaw)
					score = score + d * d
				end
			end
			if not bestCount or count > bestCount or count == bestCount and score < bestScore then
				best, bestScore, bestCount = math.atan2(sx, sy), score, count
			end
		end
		result = best
		if math.abs(wrap(best - assumed)) < 0.005 then break end
		assumed = best
		checkpoint()
	end
	return result
end

local function within(q, hint)
	if q[1] ~= q[1] or q[2] ~= q[2] or q[3] ~= q[3] then return false end
	if math.abs(q[5]) >= math.rad(85) then return false end
	if not hint then return true end
	return (not hint.minX or q[1] >= hint.minX - 100 and q[1] <= hint.maxX + 100)
		and (not hint.minY or q[2] >= hint.minY - 100 and q[2] <= hint.maxY + 100)
		and math.abs(q[3] - (hint.z or 0)) <= (hint.tall or 1600)
end

local function solveNow(samples, g, hint, previous)
	if #samples < MIN_SAMPLES then return nil end
	local candidates = {}
	local function add(q)
		if q and within(q, hint) then candidates[#candidates + 1] = q end
	end
	if previous then
		local prior = { previous[1], previous[2], previous[3], flat = 0.05, tall = 0.01 }
		local warm = {}
		local pitches = { previous[5], previous[5] - math.rad(15), previous[5] + math.rad(15),
			previous[5] - math.rad(30), previous[5] + math.rad(30) }
		for _, pitch in ipairs(pitches) do
			if math.abs(pitch) < math.rad(85) then
				for yaw = -PI, PI - 1e-6, math.rad(15) do
					warm[#warm + 1] = { previous[1], previous[2], previous[3], yaw, pitch }
					checkpoint()
				end
			end
		end
		rankCandidates(warm, samples, g)
		for i = 1, math.min(4, #warm) do
			local q, err = refine(warm[i], samples, g, prior)
			if within(q, hint) and err <= MAX_ERROR then
				return q[1], q[2], q[3], q[4], q[5], err, #samples
			end
			checkpoint()
		end
		local q, err = refine({ previous[1], previous[2], previous[3], previous[4], previous[5] }, samples, g, prior)
		if within(q, hint) and err <= MAX_ERROR then return q[1], q[2], q[3], q[4], q[5], err, #samples end
	end
	local free = 0
	for _, s in ipairs(samples) do if s.kind == "free" then free = free + 1 end end
	if free >= 3 then
		for pitch = math.rad(-10), math.rad(70) + 1e-6, math.rad(10) do
			for yaw = -PI, PI - 1e-6, math.rad(15) do
				add(freeCamera(samples, g, yaw, pitch))
				checkpoint()
			end
		end
	end
	if #candidates == 0 and hint then
		for _, pitch in ipairs({ math.rad(-10), math.rad(10), math.rad(30), math.rad(50), math.rad(70) }) do
			for yaw = -PI, PI - 1e-6, math.rad(30) do
				add({ hint.x, hint.y, hint.z or 0, yaw, pitch })
				checkpoint()
			end
		end
	end
	rankCandidates(candidates, samples, g)
	local best, bestErr
	for i = 1, math.min(8, #candidates) do
		local q, err = refine(candidates[i], samples, g)
		if within(q, hint) and (not bestErr or err < bestErr) then best, bestErr = q, err end
		if bestErr and bestErr <= 0.5 then break end
		checkpoint()
	end
	if (not best or bestErr > MAX_ERROR) and hint then
		candidates = {}
		local nx = math.max(1, math.min(7, math.ceil((hint.maxX - hint.minX) / 200)))
		local ny = math.max(1, math.min(7, math.ceil((hint.maxY - hint.minY) / 200)))
		for _, z in ipairs({ hint.z or 0, (hint.z or 0) - 600, (hint.z or 0) + 600 }) do
			for pitch = math.rad(-15), math.rad(75) + 1e-6, math.rad(15) do
				for i = 1, nx do
					local x = hint.minX + (i - 0.5) * (hint.maxX - hint.minX) / nx
					for j = 1, ny do
						local y = hint.minY + (j - 0.5) * (hint.maxY - hint.minY) / ny
						local yaw = viewAt(x, y, z, pitch, samples, g)
						if yaw then add({ x, y, z, yaw, pitch }) end
						checkpoint()
					end
				end
			end
		end
		rankCandidates(candidates, samples, g)
		for i = 1, math.min(12, #candidates) do
			local q, err = refine(candidates[i], samples, g)
			if within(q, hint) and (not bestErr or err < bestErr) then best, bestErr = q, err end
			if bestErr and bestErr <= 0.5 then break end
			checkpoint()
		end
	end
	if not best or bestErr > MAX_ERROR then return nil end
	return best[1], best[2], best[3], best[4], best[5], bestErr, #samples
end

function Projection.Solve(samples, g, hint, previous)
	return solveNow(samples, g, hint, previous)
end

local function alignSamples(samples, g, previous)
	if not previous or not previous.at or not previous.moving then return samples, previous end
	local newest = 0
	for _, sample in ipairs(samples) do
		if type(sample.t) == "number" then newest = math.max(newest, sample.t) end
	end
	if newest == 0 then return samples, previous end
	local at = previous.at
	local vx, vy = previous.vx or 0, previous.vy or 0
	local aligned = {}
	for _, sample in ipairs(samples) do
		local dt = newest - (sample.t or newest)
		local copy = {}
		for key, value in pairs(sample) do copy[key] = value end
		copy.xw = sample.xw + vx * dt
		copy.yw = sample.yw + vy * dt
		aligned[#aligned + 1] = copy
	end
	local targetX = previous[1] + vx * (newest - at)
	local targetY = previous[2] + vy * (newest - at)
	local targetYaw = previous[4] + (previous.rate or 0) * (newest - at)
	return aligned, { targetX, targetY, previous[3], targetYaw, previous[5] }
end

function Projection.Start(samples, g, hint, previous)
	local aligned, warm = alignSamples(samples, g, previous)
	local search = { count = #aligned, pulses = 0 }
	search.thread = coroutine.create(function()
		search.result = { solveNow(aligned, g, hint, warm) }
	end)
	return search
end

function Projection.Step(search, budget)
	if not search or search.done then return nil end
	local started = debugprofilestop and debugprofilestop() or nil
	while search.thread do
		local ok, err = coroutine.resume(search.thread)
		search.pulses = search.pulses + 1
		if not ok then
			search.done, search.error, search.thread = true, tostring(err), nil
			return nil
		end
		if coroutine.status(search.thread) == "dead" then
			search.done, search.thread = true, nil
			return unpack(search.result)
		end
		if not started or debugprofilestop() - started >= (budget or 2) then return nil end
	end
end

Projection.Wrap = wrap
