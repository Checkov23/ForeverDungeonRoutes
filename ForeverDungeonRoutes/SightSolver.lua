local _, DR = ...

local Solver = {}
DR.SightSolver = Solver

local PI = math.pi
local EYE_HEIGHT = 1.6
local MIN_OBSERVATIONS = 3
local MAX_ERROR = 5
local OUTLIER_ERROR = 9
local MAX_EVALUATIONS = 24

local function finite(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function angle(value)
	return (value + PI) % (2 * PI) - PI
end

local function clamp(value, low, high)
	if value < low then return low end
	if value > high then return high end
	return value
end

local function valid(sample)
	return finite(sample.x) and finite(sample.y) and finite(sample.z)
		and finite(sample.right) and finite(sample.up) and finite(sample.zoom)
		and sample.zoom >= 0
end

local function clampedSample(context, sample)
	return not context.raysOnly and sample.clamped and not sample.linear
end

local function intersection(a, b, c, d, e, f, r, s, t)
	local trace = a + d + f
	local determinant = a * (d * f - e * e) - b * (b * f - c * e) + c * (b * e - c * d)
	if trace <= 1e-9 or math.abs(determinant) <= trace * trace * trace * 1e-8 then return nil end
	local x = (r * (d * f - e * e) + s * (c * e - b * f) + t * (b * e - c * d)) / determinant
	local y = (r * (c * e - b * f) + s * (a * f - c * c) + t * (b * c - a * e)) / determinant
	local z = (r * (b * e - c * d) + s * (b * c - a * e) + t * (a * d - b * b)) / determinant
	if not finite(x) or not finite(y) or not finite(z) then return nil end
	return x, y, z
end

local function evaluate(context, yaw, pitch)
	local cy, sy = math.cos(yaw), math.sin(yaw)
	local cp, sp = math.cos(pitch), math.sin(pitch)
	local fx, fy, fz = cp * cy, cp * sy, -sp
	local ux, uy, uz = sp * cy, sp * sy, cp
	local a, b, c, d, e, f, r, s, t = 0, 0, 0, 0, 0, 0, 0, 0, 0
	local samples = context.samples
	local free = 0
	for i = 1, #samples do if not clampedSample(context, samples[i]) then free = free + 1 end end
	for i = 1, #samples do
		local sample = samples[i]
		local clamped = clampedSample(context, sample)
		if free < 2 or not clamped then
			local right, up = sample.right, sample.up
			local ray = clamped and DR.ClampedModel.Ray(context, sample, pitch) or nil
			if not clamped or ray then
				local dx = ray and fx * ray.ahead + sy * ray.right + ux * ray.up or fx + right * sy + up * ux
				local dy = ray and fy * ray.ahead - right * cy + uy * ray.up or fy - right * cy + up * uy
				local dz = ray and fz * ray.ahead + uz * ray.up or fz + up * uz
				local length = math.sqrt(dx * dx + dy * dy + dz * dz)
				if length < 1e-9 then return nil end
				dx, dy, dz = dx / length, dy / length, dz / length
				local x, y, z = sample.x - context.ox, sample.y - context.oy, sample.z - context.oz
				local dot = dx * x + dy * y + dz * z
				a, b, c = a + 1 - dx * dx, b - dx * dy, c - dx * dz
				d, e, f = d + 1 - dy * dy, e - dy * dz, f + 1 - dz * dz
				r, s, t = r + x - dx * dot, s + y - dy * dot, t + z - dz * dot
			end
		end
	end
	if free >= 2 and not context.raysOnly then
		local targetZ = context.previous and context.previous.z or context.bounds and context.bounds.z or context.oz
		f = f + 1
		t = t + targetZ - context.oz
	end
	local x, y, z = intersection(a, b, c, d, e, f, r, s, t)
	if not x then return nil end
	x, y, z = x + context.ox, y + context.oy, z + context.oz
	local px, py, pz = x + fx * context.zoom, y + fy * context.zoom, z + fz * context.zoom - EYE_HEIGHT
	local bounds = context.bounds
	local penalty = 0
	if bounds then
		local margin = bounds.margin or 120
		local over = math.max((bounds.minX or -math.huge) - margin - px, 0,
			px - (bounds.maxX or math.huge) - margin)
		local away = math.max((bounds.minY or -math.huge) - margin - py, 0,
			py - (bounds.maxY or math.huge) - margin)
		penalty = over * over + away * away
		if bounds.z and bounds.tall then
			local height = math.max(math.abs(pz - bounds.z) - bounds.tall, 0)
			penalty = penalty + height * height
		end
	end
	local previous = context.previous
	if previous then
		penalty = penalty + 0.000002 * ((px - previous.x) ^ 2 + (py - previous.y) ^ 2)
			+ 0.0000005 * (pz - previous.z) ^ 2
	end
	local score
	if free >= 2 then
		local total = 0
		for i = 1, #samples do
			local sample = samples[i]
			if context.raysOnly or not clampedSample(context, sample) then
				local vx, vy, vz = sample.x - x, sample.y - y, sample.z - z
				local right, up = sample.right, sample.up
				local dx, dy, dz = fx + right * sy + up * ux, fy - right * cy + up * uy, fz + up * uz
				local length = math.sqrt(dx * dx + dy * dy + dz * dz)
				local along = (vx * dx + vy * dy + vz * dz) / length
				if context.raysOnly and sample.clamped then along = math.abs(along) end
				local squared = math.max(0, vx * vx + vy * vy + vz * vz - along * along)
				local error = math.abs(math.atan2(math.sqrt(squared), along)) * context.focal
				total = total + math.min(error * error, 6400)
			end
		end
		score = total / free
	else
		score = DR.ClampedModel.Error({ x = px, y = py, z = pz, yaw = yaw, pitch = pitch, zoom = context.zoom },
			samples, context.geometry)
	end
	return score + penalty * 20, px, py, pz
end

local function measured(context, pose)
	local cy, sy = math.cos(pose.yaw), math.sin(pose.yaw)
	local cp, sp = math.cos(pose.pitch), math.sin(pose.pitch)
	local fx, fy, fz = cp * cy, cp * sy, -sp
	local ux, uy, uz = sp * cy, sp * sy, cp
	local x = pose.x - fx * pose.zoom
	local y = pose.y - fy * pose.zoom
	local z = pose.z + EYE_HEIGHT - fz * pose.zoom
	local total, count, outliers = 0, 0, 0
	for i = 1, #context.samples do
		local sample = context.samples[i]
		local vx, vy, vz = sample.x - x, sample.y - y, sample.z - z
		local right, up = sample.right, sample.up
		local dx, dy, dz = fx + right * sy + up * ux, fy - right * cy + up * uy, fz + up * uz
		local length = math.sqrt(dx * dx + dy * dy + dz * dz)
		local along = (vx * dx + vy * dy + vz * dz) / length
		local across = math.sqrt(math.max(0, vx * vx + vy * vy + vz * vz - along * along))
		if sample.clamped then along = math.abs(along) end
		local error = math.abs(math.atan2(across, along)) * context.focal
		if error <= OUTLIER_ERROR then
			total, count = total + error * error, count + 1
		else
			outliers = outliers + 1
		end
	end
	if count < MIN_OBSERVATIONS or count * 5 < #context.samples * 3 then return nil end
	local error = math.sqrt(total / count)
	if error > MAX_ERROR then return nil end
	pose.error, pose.count, pose.outliers = error, count, outliers
	return pose
end

local function estimate(context, sample)
	local source = context.previous or context.hint
	local x, y, z = source.x, source.y, source.z
	local pitch0 = context.previous and context.previous.pitch or math.rad(20)
	local yaw = Solver.YawAt(sample, x, y, z, pitch0) or 0
	local horizontal = math.sqrt((sample.x - x) ^ 2 + (sample.y - y) ^ 2)
	local elevation = math.atan2(sample.z - z - EYE_HEIGHT, math.max(horizontal, 1))
	local pitch = math.atan2(sample.up, math.sqrt(1 + sample.right * sample.right)) - elevation
	return yaw, clamp(pitch, math.rad(-80), math.rad(80))
end

function Solver.YawAt(sample, x, y, z, pitch, nearYaw)
	if not valid(sample) or not finite(x) or not finite(y) then return nil end
	local dx, dy = sample.x - x, sample.y - y
	local bearing = math.atan2(dy, dx)
	if not finite(z) or not finite(pitch) then return angle(bearing + math.atan(sample.right)) end
	local horizontal = math.sqrt(dx * dx + dy * dy)
	if horizontal < 1e-8 then return nil end
	local dz = sample.z - z - EYE_HEIGHT
	local cp, sp = math.cos(pitch), math.sin(pitch)
	local a = sample.right
	local radius = horizontal * math.sqrt(1 + a * a * cp * cp)
	local ratio = clamp(a * (sample.zoom - sp * dz) / radius, -1, 1)
	local phase = math.atan(a * cp)
	local offset = math.asin(ratio)
	local roots = { phase + offset, phase + PI - offset }
	local first, second = angle(bearing + roots[1]), angle(bearing + roots[2])
	if finite(nearYaw) then
		if math.abs(angle(second - nearYaw)) < math.abs(angle(first - nearYaw)) then return second end
		return first
	end
	local firstDepth = cp * horizontal * math.cos(roots[1]) - sp * dz + sample.zoom
	local secondDepth = cp * horizontal * math.cos(roots[2]) - sp * dz + sample.zoom
	if secondDepth > 0 and firstDepth <= 0 then return second end
	return first
end

local function search(context)
	if not context.raysOnly and context.previous and context.previous.moving then
		local previous = context.previous
		local warm = {}
		for _, offset in ipairs({ 0, -15, 15, -30, 30 }) do
			local pitch = previous.pitch + math.rad(offset)
			if math.abs(pitch) < math.rad(85) then
				for part = 0, 23 do
					local candidate = { x = previous.x, y = previous.y, z = previous.z,
						yaw = -PI + part * PI / 12, pitch = pitch, zoom = context.zoom }
					candidate.score = DR.ClampedModel.Error(candidate, context.samples, context.geometry)
					local at = #warm + 1
					for i = 1, #warm do if candidate.score < warm[i].score then at = i break end end
					if at <= 4 then
						table.insert(warm, at, candidate)
						if #warm > 4 then table.remove(warm) end
					end
					if part % 8 == 7 then coroutine.yield() end
				end
			end
		end
		for i = 1, #warm do
			local refined = DR.ClampedModel.Refine(context, warm[i], 1)
			if refined then return refined, "ok", 0 end
		end
	elseif context.previous and not context.previous.moving and context.samples[1].screenX then
		local previous = context.previous
		local refined = DR.ClampedModel.Refine(context, { x = previous.x, y = previous.y, z = previous.z,
			yaw = previous.yaw or 0, pitch = previous.pitch or 0, zoom = context.zoom }, 1)
		if refined then return refined, "ok", 0 end
	end
	local ranked = {}
	local evaluations = 0
	local limit = context.raysOnly and (context.previous and 500 or 1000) or (context.previous and 120 or MAX_EVALUATIONS)
	local function consider(yaw, pitch, step)
		if evaluations >= limit then return nil end
		yaw, pitch = angle(yaw), clamp(pitch, math.rad(-80), math.rad(80))
		local score, x, y, z = evaluate(context, yaw, pitch)
		evaluations = evaluations + 1
		coroutine.yield()
		if not score then return nil end
		local candidate = { yaw = yaw, pitch = pitch, step = step or math.rad(12),
			score = score, x = x, y = y, z = z, zoom = context.zoom }
		local at = #ranked + 1
		for i = 1, #ranked do
			if score < ranked[i].score then at = i break end
		end
		table.insert(ranked, at, candidate)
		if #ranked > 32 then table.remove(ranked) end
		return candidate
	end
	if context.previous then
		consider(context.previous.yaw or 0, context.previous.pitch or 0, math.rad(4))
	end
	for i = 1, #context.samples do
		local yaw, pitch = estimate(context, context.samples[i])
		consider(yaw, pitch)
		consider(yaw, pitch + math.rad(12))
		consider(yaw, pitch - math.rad(12))
	end
	if not ranked[1] or ranked[1].score > 16 then
		for pitch = -10, 70, 20 do
			for part = 0, 15 do
				consider(-PI + part * PI / 8, math.rad(pitch), math.rad(16))
			end
		end
	end
	local best
	local seeds = {}
	local wanted = context.raysOnly and (#context.samples <= 6 and 1 or 6) or (context.previous and 2 or 6)
	for i = 1, #ranked do
		local candidate, distinct = ranked[i], true
		for j = 1, #seeds do
			if math.abs(angle(candidate.yaw - seeds[j].yaw)) < math.rad(15)
				and math.abs(candidate.pitch - seeds[j].pitch) < math.rad(15) then
				distinct = false
				break
			end
		end
		if distinct then seeds[#seeds + 1] = candidate end
		if #seeds >= wanted then break end
	end
	if #seeds == 0 and ranked[1] then seeds[1] = ranked[1] end
	for i = 1, #seeds do
		local current = seeds[i]
		best = not best and current or best.score < current.score and best or current
		local step = current.step
		local attempts = 0
		while step > math.rad(0.005) and attempts < 48 and evaluations < limit do
			local winner = current
			for direction = 0, 7 do
				local turn = direction * PI / 4
				local candidate = consider(current.yaw + math.cos(turn) * step,
					current.pitch + math.sin(turn) * step * 0.75, step)
				if candidate and candidate.score < winner.score then winner = candidate end
			end
			if winner ~= current then
				current = winner
				if not best or current.score < best.score then best = current end
			else
				step = step * 0.5
			end
			attempts = attempts + 1
			if current.score < 1e-6 then break end
		end
		if best and best.score < 1e-6 then break end
	end
	if context.raysOnly then
		if not best then return nil, "no geometric solution", evaluations end
		best.evaluations = evaluations
		return measured(context, best), best and "ok" or "inconsistent observations", evaluations
	end
	if not best and not context.hint then return nil, "no geometric solution", evaluations end
	best = best or { x = context.hint.x, y = context.hint.y, z = context.hint.z or 0, yaw = 0, pitch = 0,
		zoom = context.zoom, score = math.huge }
	best.evaluations = evaluations
	local candidates = { best }
	for i = 1, #seeds do candidates[#candidates + 1] = seeds[i] end
	for i = 1, #candidates do
		local refined = DR.ClampedModel.Refine(context, candidates[i])
		if refined then return refined, "ok", evaluations end
	end
	if context.hint then
		local bounds = context.hint
		local grid = {}
		local nx = math.max(1, math.min(5, math.ceil((bounds.maxX - bounds.minX) / 250)))
		local ny = math.max(1, math.min(5, math.ceil((bounds.maxY - bounds.minY) / 250)))
		for _, z in ipairs({ bounds.z or 0, (bounds.z or 0) - 600, (bounds.z or 0) + 600 }) do
			for ix = 1, nx do
				local x = bounds.minX + (ix - 0.5) * (bounds.maxX - bounds.minX) / nx
				for iy = 1, ny do
					local y = bounds.minY + (iy - 0.5) * (bounds.maxY - bounds.minY) / ny
					for pitch = -10, 65, 25 do
						for part = 0, 11 do
							local candidate = { x = x, y = y, z = z, yaw = -PI + part * PI / 6,
								pitch = math.rad(pitch), zoom = context.zoom }
							candidate.score = DR.ClampedModel.Error(candidate, context.samples, context.geometry)
							grid[#grid + 1] = candidate
							if #grid % 8 == 0 then coroutine.yield() end
						end
					end
				end
			end
		end
		table.sort(grid, function(a, b) return a.score < b.score end)
		local selected, seen, groups = {}, {}, {}
		for i = 1, math.min(32, #grid) do
			selected[#selected + 1] = grid[i]
			seen[grid[i]] = true
		end
		for i = 1, #grid do
			local candidate = grid[i]
			local key = candidate.yaw .. ":" .. candidate.pitch .. ":" .. candidate.z
			if not groups[key] then
				groups[key] = true
				if not seen[candidate] then selected[#selected + 1] = candidate end
			end
		end
		for i = 1, #selected do
			local refined = DR.ClampedModel.Refine(context, selected[i])
			if refined then return refined, "ok", evaluations end
		end
		for i = 1, #context.samples do
			local yaw, pitch = estimate(context, context.samples[i])
			local refined = DR.ClampedModel.Refine(context, { x = context.hint.x, y = context.hint.y,
				z = context.hint.z or 0, yaw = yaw, pitch = pitch, zoom = context.zoom })
			if refined then return refined, "ok", evaluations end
		end
	end
	return nil, "inconsistent observations", evaluations
end

function Solver.Start(samples, geometry, hint, previous)
	local context = { samples = {}, focal = geometry.focal, zoom = geometry.zoom or 0,
		hint = hint, previous = previous, bounds = hint, geometry = geometry,
		raysOnly = geometry.raysOnly or (samples[1] and samples[1].screenX == nil) or false }
	if not finite(context.focal) or context.focal < 20 or #samples < MIN_OBSERVATIONS then return nil end
	local zoomCount = 0
	for i = 1, #samples do
		local sample = samples[i]
		if valid(sample) and math.abs(sample.zoom - context.zoom) <= 0.1 then
			context.samples[#context.samples + 1] = sample
			zoomCount = zoomCount + 1
		end
	end
	if zoomCount < MIN_OBSERVATIONS then return nil end
	context.ox, context.oy, context.oz = hint.x, hint.y, hint.z or 0
	local task = { pulses = 0 }
	task.thread = coroutine.create(function()
		local pose, reason, evaluations = search(context)
		task.result, task.reason, task.evaluations = pose, reason, evaluations
	end)
	return task
end

function Solver.Step(task, budget)
	if not task or task.done then return task and task.result or nil end
	local started = debugprofilestop and debugprofilestop() or nil
	repeat
		local ok, failure = coroutine.resume(task.thread)
		task.pulses = task.pulses + 1
		if not ok then
			task.done, task.error, task.thread = true, tostring(failure), nil
			return nil
		end
		if coroutine.status(task.thread) == "dead" then
			task.done, task.thread = true, nil
			return task.result
		end
	until not started or debugprofilestop() - started >= clamp(budget or 1.25, 0.25, 2)
	return nil
end

Solver.WrapAngle = angle
Solver.EyeHeight = EYE_HEIGHT
