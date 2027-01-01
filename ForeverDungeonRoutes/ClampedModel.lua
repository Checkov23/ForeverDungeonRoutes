local _, DR = ...

local Model = {}
DR.ClampedModel = Model

local EYE = 2

local function clamp(value, low, high)
	if value < low then return low end
	if value > high then return high end
	return value
end

local function angleWrap(value)
	return (value + math.pi) % (2 * math.pi) - math.pi
end

local function behindBlend(x, y, angle, side, g)
	if angle <= g.blendStart then return x, y end
	local strength = angle < g.back and (angle - g.blendStart) / g.blend or 1
	local span = g.w - g.mark
	local half = g.mark / 2
	local across = (1 - (angle - g.blendStart) / g.blendSpan) * side
	local target = half + (across + 1) * span / 2
	return x + (target - x) * strength, y + (half - y) * strength * strength
end

function Model.Project(pose, sample, g)
	if not pose then return nil end
	local yaw, pitch = pose.yaw or pose[4], pose.pitch or pose[5]
	local cy, sy = math.cos(yaw), math.sin(yaw)
	local cp, sp = math.cos(pitch), math.sin(pitch)
	local zoom = sample.zoom or 0
	local px, py, pz = pose.x or pose[1], pose.y or pose[2], pose.z or pose[3]
	if type(px) ~= "number" or type(py) ~= "number" or type(pz) ~= "number" then return nil end
	local wx, wy, wz = sample.xw or sample.x, sample.yw or sample.y, sample.zw or sample.z
	local eye = sample.linear and 1.6 or EYE
	local dx = wx - (px - cp * cy * zoom)
	local dy = wy - (py - cp * sy * zoom)
	local dz = wz - (pz + eye + sp * zoom)
	local forward = cy * dx + sy * dy
	local lateral = sy * dx - cy * dy
	local ahead = cp * forward - sp * dz
	if sample.linear then
		if math.abs(ahead) < 1e-8 then return nil end
		return g.cx + lateral * g.focal / ahead,
			g.cy + (sp * forward + cp * dz) * g.focal / ahead
	end
	local depth = math.max(math.abs(ahead), 1e-6)
	local half = g.mark / 2
	local x = g.cx + lateral * g.focal / depth
	local y = g.cy + (sp * forward + cp * dz) * g.focal / depth
	local bottom, top = g.h - half, half
	if y < top then
		x = x + (g.cx - x) * (top - y) / (g.cy + half - y)
		y = top
	elseif y > bottom then
		x = x + (g.cx - x) * (bottom - y) / (g.cy - half - y)
		y = bottom
	end
	x = clamp(x, half, g.w - half)
	local side = lateral < 0 and -1 or 1
	local angle = math.atan2(lateral * side, ahead)
	if angle > g.front then
		local edgeX = g.cx + side * (g.w / 2 - half)
		if angle >= g.back then
			x, y = edgeX, half
		else
			local offset = angle - g.front
			local rotated = math.cos(offset) * forward + side * math.sin(offset) * lateral
			local topLine = g.h - g.mark
			local depth2 = math.abs(cp * rotated - sp * dz)
			if depth2 > 1e-6 then
				topLine = math.min(topLine, g.cy + (sp * rotated + cp * dz) * g.focal / depth2 + half)
			end
			topLine = math.max(g.mark, topLine)
			topLine = topLine - (topLine - g.mark) * math.min(offset / g.sideSpan, 1)
			local pull = math.min(offset / g.pull, 1)
			x = x + (edgeX - x) * pull
			y = y + (topLine - half - y) * pull
		end
	end
	return behindBlend(x, y, angle, side, g)
end

local function inside(pose, bounds)
	if not bounds then return true end
	local margin = bounds.margin or 100
	return pose.x >= bounds.minX - margin and pose.x <= bounds.maxX + margin
		and pose.y >= bounds.minY - margin and pose.y <= bounds.maxY + margin
		and math.abs(pose.z - (bounds.z or 0)) <= (bounds.tall or 1600)
		and math.abs(pose.pitch) < math.rad(85)
end

function Model.Error(pose, samples, g)
	local total, rawTotal, maximum = 0, 0, 0
	for i = 1, #samples do
		local sample = samples[i]
		local x, y = Model.Project(pose, sample, g)
		local ox, oy = sample.screenX or sample.x, sample.screenY or sample.y
		if not x then return 1e12, 1e6, 1e6 end
		local squared = (x - ox) ^ 2 + (y - oy) ^ 2
		total = total + math.min(squared, 40000)
		rawTotal = rawTotal + squared
		maximum = math.max(maximum, squared)
	end
	return total / #samples, math.sqrt(maximum), math.sqrt(rawTotal / (2 * #samples))
end

local function direction(pitch, round, elevation, side)
	local ahead = math.cos(round) * math.cos(elevation)
	local right = side * math.sin(round) * math.cos(elevation)
	local up = math.sin(elevation)
	return ahead, right, up
end

local function inverseError(pitch, round, elevation, side, sample, g)
	local ahead, right, up = direction(pitch, round, elevation, side)
	local cp, sp = math.cos(pitch), math.sin(pitch)
	local ray = { x = cp * ahead + sp * up, y = -right, z = -sp * ahead + cp * up, zoom = 0 }
	local x, y = Model.Project({ x = 0, y = 0, z = 0, yaw = 0, pitch = pitch }, ray, g)
	return (x - (sample.screenX or sample.x)) ^ 2 + (y - (sample.screenY or sample.y)) ^ 2
end

function Model.Ray(context, sample, pitch)
	context.rays = context.rays or {}
	local key = (sample.id or tostring(sample)) .. ":" .. string.format("%.5f", pitch)
	if context.rays[key] ~= nil then return context.rays[key] end
	local side = (sample.screenX or sample.x) < context.geometry.cx and -1 or 1
	local g = context.geometry
	local span = g.h - 2 * g.mark
	local initial = g.front + (g.h - g.mark - (sample.screenY or sample.y) - g.mark / 2) / span * g.sideSpan
	initial = clamp(initial, g.front + 1e-4, math.pi - 1e-4)
	if initial >= g.back then
		context.rays[key] = false
		return false
	end
	local best, bestCost
	for attempt = 1, 4 do
		local round = attempt == 1 and initial or attempt == 2 and (g.front + g.back) / 2
			or attempt == 3 and g.back + 0.05 or initial + 0.1
		local elevation = attempt == 4 and 0.4 or 0
		for _ = 1, 30 do
			local cost = inverseError(pitch, round, elevation, side, sample, g)
			if not bestCost or cost < bestCost then
				bestCost = cost
				best = { yaw = pitch, round = round, elevation = elevation, side = side }
			end
			if cost < 1e-8 then break end
			local delta = 0.0001
			local dr = (inverseError(pitch, round + delta, elevation, side, sample, g) - cost) / delta
			local du = (inverseError(pitch, round, elevation + delta, side, sample, g) - cost) / delta
			local determinant = dr * dr + du * du
			if determinant < 1e-12 then break end
			local stepR, stepU = dr * cost / determinant, du * cost / determinant
			local improved = false
			for _, factor in ipairs({ 1, 0.5, 0.25, 0.125 }) do
				local nextRound = clamp(round - stepR * factor, 0, math.pi)
				local nextElevation = clamp(elevation - stepU * factor, -math.pi / 2, math.pi / 2)
				local nextCost = inverseError(pitch, nextRound, nextElevation, side, sample, g)
				if nextCost < cost then
					round, elevation, improved = nextRound, nextElevation, true
					break
				end
			end
			if not improved then break end
		end
		if bestCost < 1e-8 then break end
	end
	if best and bestCost < 0.01 then
		local ahead, right, up = direction(pitch, best.round, best.elevation, side)
		context.rays[key] = { ahead = ahead, right = right, up = up }
	else
		context.rays[key] = false
	end
	return context.rays[key]
end

local function residualVector(pose, samples, g, previous)
	local out = {}
	for i = 1, #samples do
		local x, y = Model.Project(pose, samples[i], g)
		local ox, oy = samples[i].screenX or samples[i].x, samples[i].screenY or samples[i].y
		out[#out + 1] = x and x - ox or 1e6
		out[#out + 1] = y and y - oy or 1e6
	end
	if previous and previous.moving then
		out[#out + 1] = (pose.x - previous.x) * 0.05
		out[#out + 1] = (pose.y - previous.y) * 0.05
		out[#out + 1] = (pose.z - previous.z) * 0.01
	end
	return out
end

local function residualCost(residuals)
	local sum = 0
	for i = 1, #residuals do sum = sum + math.min(residuals[i] * residuals[i], 40000) end
	return sum
end

local function solveLinear(matrix, vector)
	local n = #vector
	local augmented = {}
	for i = 1, n do
		augmented[i] = {}
		for j = 1, n do augmented[i][j] = matrix[i][j] end
		augmented[i][n + 1] = vector[i]
	end
	for column = 1, n do
		local pivot = column
		for row = column + 1, n do
			if math.abs(augmented[row][column]) > math.abs(augmented[pivot][column]) then pivot = row end
		end
		if math.abs(augmented[pivot][column]) < 1e-10 then return nil end
		augmented[column], augmented[pivot] = augmented[pivot], augmented[column]
		local divisor = augmented[column][column]
		for j = column, n + 1 do augmented[column][j] = augmented[column][j] / divisor end
		for row = 1, n do
			if row ~= column then
				local factor = augmented[row][column]
				for j = column, n + 1 do augmented[row][j] = augmented[row][j] - factor * augmented[column][j] end
			end
		end
	end
	local result = {}
	for i = 1, n do result[i] = augmented[i][n + 1] end
	return result
end

local function copyPose(pose)
	return { x = pose.x, y = pose.y, z = pose.z, yaw = pose.yaw, pitch = pose.pitch, zoom = pose.zoom }
end

local function fitOnce(context, candidate)
	local samples, bounds, geometry = context.samples, context.bounds, context.geometry
	local pose = copyPose(candidate)
	if not inside(pose, bounds) then return nil end
	local moving = context.previous and context.previous.moving
	local iterations, damping = moving and 12 or 30, moving and 5 or 7
	local factors = moving and { 1 } or { 1, 0.5, 0.25, 0.125, 0.0625 }
	local lambda = 0.01
	for _ = 1, iterations do
		local base = residualVector(pose, samples, geometry, context.previous)
		local baseCost = residualCost(base)
		local columns = {}
		for parameter = 1, 5 do
			local plus = copyPose(pose)
			local delta = parameter <= 3 and 0.5 or 0.0001
			if parameter == 1 then plus.x = plus.x + delta
			elseif parameter == 2 then plus.y = plus.y + delta
			elseif parameter == 3 then plus.z = plus.z + delta
			elseif parameter == 4 then plus.yaw = plus.yaw + delta
			else plus.pitch = plus.pitch + delta end
			local high = residualVector(plus, samples, geometry, context.previous)
			columns[parameter] = {}
			for i = 1, #base do columns[parameter][i] = (high[i] - base[i]) / delta end
			coroutine.yield()
		end
		local normal, gradient = {}, {}
		for i = 1, 5 do
			normal[i], gradient[i] = {}, 0
			for k = 1, #base do gradient[i] = gradient[i] + columns[i][k] * base[k] end
			for j = 1, 5 do
				normal[i][j] = 0
				for k = 1, #base do normal[i][j] = normal[i][j] + columns[i][k] * columns[j][k] end
			end
		end
		local accepted = false
		for _ = 1, damping do
			local damped = {}
			for i = 1, 5 do
				damped[i] = {}
				for j = 1, 5 do damped[i][j] = normal[i][j] end
				damped[i][i] = damped[i][i] + lambda * (normal[i][i] + 1)
			end
			local step = solveLinear(damped, gradient)
			if step then
				for _, factor in ipairs(factors) do
					local trial = copyPose(pose)
					trial.x, trial.y, trial.z = trial.x - step[1] * factor, trial.y - step[2] * factor, trial.z - step[3] * factor
					trial.yaw, trial.pitch = angleWrap(trial.yaw - step[4] * factor), trial.pitch - step[5] * factor
					if inside(trial, bounds) and residualCost(residualVector(trial, samples, geometry, context.previous)) < baseCost then
						pose, accepted = trial, true
						lambda = moving and math.max(lambda * 0.25, 1e-6) or math.max(lambda * 0.25, 1e-8)
						break
					end
				end
			end
			if accepted then break end
			lambda = lambda * (moving and 10 or 8)
			coroutine.yield()
		end
		if not accepted then break end
	end
	local _, _, rms = Model.Error(pose, samples, geometry)
	pose.error, pose.count = rms, #samples
	if rms <= 5 then return pose end
	return nil
end

function Model.Refine(context, candidate, maxAttempts)
	if type(candidate.x) ~= "number" or type(candidate.y) ~= "number" or type(candidate.z) ~= "number"
		or type(candidate.yaw) ~= "number" or type(candidate.pitch) ~= "number" then return nil end
	for attempt = 1, maxAttempts or 6 do
		local trial = copyPose(candidate)
		if attempt > 1 then
			local turn = attempt * 2.399963
			trial.x = trial.x + math.cos(turn) * 24 * attempt
			trial.y = trial.y + math.sin(turn) * 24 * attempt
			trial.z = trial.z + ((attempt % 3) - 1) * 20
			trial.yaw = angleWrap(trial.yaw + math.sin(turn * 1.7) * 0.2)
			trial.pitch = trial.pitch + math.cos(turn * 1.3) * 0.12
		end
		local refined = fitOnce(context, trial)
		if refined then return refined end
	end
	return nil
end
