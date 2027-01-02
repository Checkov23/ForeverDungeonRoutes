local _, DR = ...

local Projection = {}
DR.Projection = Projection

local Solver = DR.SightSolver

local rawMarkers = false

local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local values = { pcall(fn, ...) }
	if not values[1] then return nil end
	return unpack(values, 2)
end

function Projection.Geometry()
	local nav = call(C_Navigation and C_Navigation.GetFrame)
	if not nav or not WorldFrame then return nil end
	local size = DR.Safe(call(nav.GetSize, nav))
	if size == nil and issecretvalue and issecretvalue(call(nav.GetSize, nav)) then return false end
	local width = DR.Safe(call(WorldFrame.GetWidth, WorldFrame))
	local height = DR.Safe(call(WorldFrame.GetHeight, WorldFrame))
	local cx, cy = call(WorldFrame.GetCenter, WorldFrame)
	cx, cy = DR.Safe(cx), DR.Safe(cy)
	if type(width) ~= "number" or type(height) ~= "number" or width <= 0 or height <= 0 then return nil end
	local worldScale = DR.Safe(call(WorldFrame.GetEffectiveScale, WorldFrame)) or 1
	local navScale = DR.Safe(call(nav.GetEffectiveScale, nav)) or 1
	local fov = tonumber(DR.Safe(call(GetCVar, "cameraFov"))) or 90
	local vertical = math.tan(math.rad(fov) * 0.3)
	if vertical <= 0 then return nil end
	local g = { w = width, h = height, cx = cx or width / 2, cy = cy or height / 2,
		mark = (type(size) == "number" and size > 0 and size or 16) * navScale / worldScale,
		markerScale = navScale / worldScale, focal = height / (2 * vertical), vertical = vertical,
		zoom = DR.Safe(call(GetCameraZoom)) or 0 }
	local angle = math.rad(fov)
	g.front = 0.3 * angle * width / height - math.rad(10)
	g.back = math.rad(160) - 0.3 * angle * width / height
	g.blend, g.pull = math.rad(5), math.rad(20)
	g.sideSpan = g.back - g.front
	g.blendStart = g.back - g.blend
	g.blendSpan = math.pi - g.blendStart
	return g
end

function Projection.Kind(sample, geometry)
	local x, y = sample.x * (geometry.markerScale or 1), sample.y * (geometry.markerScale or 1)
	local edge = geometry.mark / 2
	if x < edge or x > geometry.w - edge then return "side" end
	if y < edge then return "low" end
	if y > geometry.h - edge then return "top" end
	return "free"
end

function Projection.Project(pose, sample, geometry)
	local cy, sy = math.cos(pose[4]), math.sin(pose[4])
	local cp, sp = math.cos(pose[5]), math.sin(pose[5])
	local zoom = sample.zoom or 0
	local fx, fy, fz = cp * cy, cp * sy, -sp
	local ux, uy, uz = sp * cy, sp * sy, cp
	local dx = sample.xw - (pose[1] - fx * zoom)
	local dy = sample.yw - (pose[2] - fy * zoom)
	local dz = sample.zw - (pose[3] + Solver.EyeHeight - fz * zoom)
	local depth = dx * fx + dy * fy + dz * fz
	if math.abs(depth) < 1e-8 then return nil end
	local right = dx * sy - dy * cy
	local up = dx * ux + dy * uy + dz * uz
	local scale = geometry.markerScale or 1
	return (geometry.cx + right * geometry.focal / depth) / scale,
		(geometry.cy + up * geometry.focal / depth) / scale
end

local function convert(samples, geometry, previous)
	local out = {}
	local newest, oldest = samples[1] and samples[1].t or 0, samples[1] and samples[1].t or 0
	local reference = 1
	for i = 1, #samples do
		local t = samples[i].t or newest
		if t > newest then newest, reference = t, i end
		oldest = math.min(oldest, t)
		local sample = samples[i]
		local scale = geometry.markerScale or 1
		out[i] = { id = sample.id, x = sample.xw, y = sample.yw, z = sample.zw,
			screenX = sample.x * scale, screenY = sample.y * scale,
			right = (sample.x * scale - geometry.cx) / geometry.focal,
			up = (sample.y * scale - geometry.cy) / geometry.focal,
			zoom = sample.zoom or geometry.zoom or 0, clamped = sample.kind ~= "free",
			linear = geometry.linear or sample.kind == "free" }
	end
	local vx, vy = previous and previous.vx or 0, previous and previous.vy or 0
	local current
	if previous and previous.pitch and newest - oldest > 1e-6 then
		local at = previous.at or newest
		local pitch = previous.pitch
		if previous.moving and not geometry.raysOnly then
			local targetYaw = previous[4] + (previous.rate or 0) * (newest - at)
			current = { x = previous[1] + vx * (newest - at), y = previous[2] + vy * (newest - at),
				z = previous[3], yaw = targetYaw, pitch = pitch, vx = vx, vy = vy, at = newest, moving = true }
		else
			local cp, sp = math.cos(pitch), math.sin(pitch)
			local function yawAt(sample, t)
				if previous.rate then return previous[4] + previous.rate * (t - at) end
				local x = previous[1] + vx * (t - at)
				local y = previous[2] + vy * (t - at)
				return Solver.YawAt(sample, x, y, previous[3], pitch, previous[4])
			end
			local targetYaw = yawAt(out[reference], newest)
			if targetYaw then
				local targetCy, targetSy = math.cos(targetYaw), math.sin(targetYaw)
				for i = 1, #out do
					local sample = out[i]
					local t = samples[i].t or newest
					local sourceYaw = yawAt(sample, t)
					if sourceYaw then
						local sourceCy, sourceSy = math.cos(sourceYaw), math.sin(sourceYaw)
						local a, b = sample.right, sample.up
						local dx = cp * sourceCy + a * sourceSy + b * sp * sourceCy
						local dy = cp * sourceSy - a * sourceCy + b * sp * sourceSy
						local dz = b * cp - sp
						local depth = cp * targetCy * dx + cp * targetSy * dy - sp * dz
						if math.abs(depth) > 1e-8 then
							sample.right = (dx * targetSy - dy * targetCy) / depth
							sample.up = (dx * sp * targetCy + dy * sp * targetSy + dz * cp) / depth
						end
					end
				end
				current = { x = previous[1] + vx * (newest - at), y = previous[2] + vy * (newest - at),
					z = previous[3], yaw = targetYaw, pitch = pitch, vx = vx, vy = vy, at = newest }
			end
		end
	end
	for i = 1, #out do
		local dt = newest - (samples[i].t or newest)
		out[i].x = out[i].x + vx * dt
		out[i].y = out[i].y + vy * dt
	end
	return out, current
end

function Projection.Start(samples, geometry, hint, previous, forceClamped)
	if not geometry or not hint then return nil end
	geometry.zoom = samples[1] and samples[1].zoom or geometry.zoom or 0
	local clampedMarkers = false
	if geometry.mark and geometry.w and geometry.h then
		local half = geometry.mark / 2
		local edge = half - 0.01
		local scale = geometry.markerScale or 1
		for i = 1, #samples do
			local sample = samples[i]
			local x, y = sample.x * scale, sample.y * scale
			if x < edge or x > geometry.w - edge or y < edge or y > geometry.h - edge then
				rawMarkers = true
			end
			if sample.kind ~= "free" and (math.abs(x - half) < 0.01 or math.abs(x - geometry.w + half) < 0.01
				or math.abs(y - half) < 0.01 or math.abs(y - geometry.h + half) < 0.01) then
				clampedMarkers = true
			end
		end
	end
	local clamped = forceClamped or (clampedMarkers and not rawMarkers)
	geometry.linear = not clamped or nil
	geometry.raysOnly = not geometry.mark or not clamped or nil
	local old = previous and { previous[1], previous[2], previous[3], previous[4], previous[5],
		x = previous[1], y = previous[2], z = previous[3], yaw = previous[4], pitch = previous[5],
		vx = previous.vx, vy = previous.vy, at = previous.at, rate = previous.rate, moving = previous.moving } or nil
	local converted, current = convert(samples, geometry, old)


	local inner = Solver.Start(converted, geometry, hint, current or old)
	if not inner then return nil end
	return { inner = inner, count = #samples, pulses = 0, raysOnly = geometry.raysOnly,
		samples = samples, geometry = geometry, hint = hint, previous = previous }
end

function Projection.Step(search, budget)
	if not search or search.done then return nil end
	local inner = search.inner
	local pose = Solver.Step(inner, budget)
	search.pulses = inner.pulses
	if inner.error then search.done, search.error = true, inner.error return nil end
	if not inner.done then return nil end
	if not pose and search.raysOnly and not search.fallback and search.geometry.mark then
		local fallback = Projection.Start(search.samples, search.geometry, search.hint, search.previous, true)
		if fallback then
			search.inner, search.raysOnly, search.fallback = fallback.inner, nil, true
			search.pulses = fallback.pulses
			return nil
		end
	end
	search.done = true
	if not pose then return nil end
	return pose.x, pose.y, pose.z, pose.yaw, pose.pitch, pose.error, pose.count
end

function Projection.Solve(samples, geometry, hint, previous)
	local search = Projection.Start(samples, geometry, hint, previous)
	if not search then return nil end
	local a, b, c, d, e, f, g
	while not search.done and search.pulses < 5000 do
		a, b, c, d, e, f, g = Projection.Step(search, 1000)
	end
	return a, b, c, d, e, f, g
end

Projection.Wrap = Solver.WrapAngle
