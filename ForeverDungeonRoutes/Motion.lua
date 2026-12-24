local _, DR = ...

local Motion = {}
DR.Motion = Motion

local LEAD = 0.35
local MAX_SPEED = 14
local CONFIRM_FOR = 1.2
local TRACE_SIZE = 16
local trace = {}

local function finite(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function distance(ax, ay, bx, by)
	return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

local function log(kind, x, y, z, detail, floor)
	trace[#trace + 1] = { kind = kind, x = x, y = y, z = z, detail = detail, floor = floor, at = GetTime() }
	if #trace > TRACE_SIZE then table.remove(trace, 1) end
end

function Motion.Trace()
	return trace
end

function Motion.ClearTrace()
	trace = {}
end

local Model = {}
Model.__index = Model

function Motion:New(instance)
	return setmetatable({ instance = instance, moving = false, ground = DR.Ground ~= nil and DR.Ground.Has(instance),
		groundReady = DR.Ground ~= nil and DR.Ground.Ready(instance) }, Model)
end

function Model:Prepare()
	if self.ground and not self.groundReady then
		self.groundReady = DR.Ground.Prepare(self.instance)
	end
	return self.groundReady
end

function Model:Speed()
	local value = DR.Safe(GetUnitSpeed and GetUnitSpeed("player"))
	if finite(value) and value >= 0 then
		self.measuredSpeed = math.min(value, MAX_SPEED)
	end
	return self.measuredSpeed or MAX_SPEED
end

function Model:SetMoving(on, t)
	on = on == true
	if self.moving == on then return end
	if self.pose and not on then
		local x, y, z = self:Predict(t)
		self.pose.x, self.pose.y, self.pose.z, self.pose.at = x, y, z, t
		self.pose.vx, self.pose.vy = 0, 0
	end
	self.moving, self.pending = on, nil
end

function Model:Camera(zoom, t)
	if not finite(zoom) or zoom < 0 then return self.cameraZoom or 0 end
	if not self.cameraZoom then
		self.cameraZoom, self.cameraAt = zoom, t
		return zoom
	end
	local dt = math.max(0, t - (self.cameraAt or t))
	self.cameraAt = t
	if self.cameraClampUntil and t < self.cameraClampUntil then
		self.cameraZoom = math.min(self.cameraZoom, self.cameraClamp)
	else
		local k = 1 - math.exp(-dt / 0.12)
		self.cameraZoom = self.cameraZoom + (zoom - self.cameraZoom) * k
	end
	return self.cameraZoom
end

function Model:Predict(t)
	local p = self.pose
	if not p then return nil end
	if not self.moving then return p.x, p.y, p.z end
	local dt = math.max(0, math.min(t - p.at, LEAD))
	if dt == 0 or (p.vx == 0 and p.vy == 0) then return p.x, p.y, p.z end
	local dx, dy = p.vx * dt, p.vy * dt
	if self.groundReady then
		return DR.Ground.Walk(self.instance, p.x, p.y, p.z, dx, dy, 0)
	end
	return p.x + dx, p.y + dy, p.z
end

local function inside(u, v)
	return u and u >= -0.02 and u <= 1.02 and v >= -0.02 and v <= 1.02
end

function Model:FloorAt(x, y)
	local key = DR.currentKey
	local room = DR.Room:Get()
	if room and key then
		local dungeon = DR:GetDungeon(key)
		local matches = {}
		for _, floor in ipairs(dungeon and dungeon.floors or {}) do
			if DR.Room:OnFloor(room, floor) then
				local u, v = DR:WorldToFloor(floor, x, y)
				if inside(u, v) and DR.Room:At(key, floor, u, v) == room then
					if self.floor == floor then return floor, u, v end
					matches[#matches + 1] = { floor = floor, u = u, v = v }
				end
			end
		end
		if #matches == 1 then
			local match = matches[1]
			return match.floor, match.u, match.v
		end
	end
	return DR:ChooseFloor(key, x, y, self.floor)
end

function Model:Floor()
	return self.floor
end

function Model:Commit(raw, t, reason)
	local old = self.pose
	local vx, vy = 0, 0
	if old and self.moving then
		local dt = t - old.fixAt
		if dt >= 0.05 and dt <= 0.75 then
			local alpha = dt / (dt + 0.2)
			vx = (old.vx or 0) * (1 - alpha) + (raw.x - old.x) / dt * alpha
			vy = (old.vy or 0) * (1 - alpha) + (raw.y - old.y) / dt * alpha
			local speed = math.sqrt(vx * vx + vy * vy)
			local limit = math.max(3, math.min(MAX_SPEED, self:Speed() * 1.25))
			if speed > limit then
				vx, vy = vx * limit / speed, vy * limit / speed
			end
		else
			vx, vy = old.vx or 0, old.vy or 0
		end
	end
	self.pose = { x = raw.x, y = raw.y, z = raw.z, yaw = raw.yaw, pitch = raw.pitch, zoom = raw.zoom,
		at = t, fixAt = t, vx = vx, vy = vy, residual = raw.residual, count = raw.count }
	self.floor = self:FloorAt(raw.x, raw.y)
	self.pose.floor = self.floor
	log(reason or "fix", raw.x, raw.y, raw.z, raw.residual and ("error %.2f px"):format(raw.residual) or nil, self.floor)
	return self.pose
end

function Model:Accept(raw, t)
	for _, key in ipairs({ "x", "y", "z", "yaw", "pitch", "residual", "count", "zoom" }) do
		if not finite(raw[key]) then return nil, "invalid" end
	end
	if raw.count < 6 or raw.residual < 0 or raw.zoom < 0 then return nil, "invalid" end
	local floorDoubt = false
	if self.groundReady then
		local level = DR.Ground.Near(self.instance, raw.x, raw.y, raw.z)
		if level then
			floorDoubt = math.abs(level - raw.z) > 8
			if not floorDoubt then raw.z = level end
		else
			floorDoubt = true
		end
		local zoom, blocked = DR.Ground.CameraZoom(self.instance, raw.x, raw.y, raw.z + 2,
			raw.yaw, raw.pitch, raw.zoom)
		if blocked and zoom < raw.zoom - 0.5 then
			self.cameraZoom, self.cameraAt, self.cameraClamp, self.cameraClampUntil = zoom, t, zoom, t + 0.5
			log("camera", raw.x, raw.y, raw.z, ("zoom %.2f -> %.2f"):format(raw.zoom, zoom), self.floor)
			return nil, "camera", zoom
		end
	end
	local far = floorDoubt
	if self.pose then
		local dt = math.max(0, math.min(t - self.pose.fixAt, 1.5))
		local rx, ry, rz = self:Predict(t)
		local allowed = (self.moving and 2 + self:Speed() * dt or 1.5) + math.min(raw.residual * 0.5, 3)
		local height = (self.moving and 3 + 6 * dt or 2.5) + math.min(raw.residual, 4)
		far = far or distance(raw.x, raw.y, rx, ry) > allowed or math.abs(raw.z - rz) > height
	end
	local pending = self.pending
	if pending and self.pose and t - (pending.last or pending.at) <= CONFIRM_FOR then
		local rx, ry, rz = self:Predict(t)
		local tolerance = math.max(2, self:Speed() * 0.2 + 1.5)
		if distance(raw.x, raw.y, rx, ry) <= tolerance and math.abs(raw.z - rz) <= 5 then
			return nil, "pending"
		end
	end
	if self.pose or floorDoubt then
		if far then
			pending = self.pending
			local tolerance = math.max(2, self:Speed() * 0.2 + 1.5)
			if pending and t > (pending.last or pending.at)
				and distance(raw.x, raw.y, pending.x, pending.y) <= tolerance
				and math.abs(raw.z - pending.z) <= 5 then
				pending.hits, pending.last = pending.hits + 1, t
			else
				pending = { x = raw.x, y = raw.y, z = raw.z, at = t, last = t, hits = 1 }
				self.pending = pending
				log("pending", raw.x, raw.y, raw.z, floorDoubt and "floor needs confirmation" or "large change", self.floor)
			end
			if pending.hits < 2 then return nil, floorDoubt and "floor" or "jump" end
			self.pending = nil
			return self:Commit(raw, t, "confirmed"), true
		end
	end
	self.pending = nil
	return self:Commit(raw, t), true
end

function Model:Status()
	if self.pending then return "waiting for a consistent position" end
	if self.cameraClampUntil and GetTime() < self.cameraClampUntil then return "camera zoom limited by terrain" end
end
