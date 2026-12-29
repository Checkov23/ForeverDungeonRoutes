local _, DR = ...

local Filter = {}
DR.PositionFilter = Filter

local MAX_SPEED = 14
local PREDICT_FOR = 0.16
local CONFIRM_WITHIN = 6
local history = {}

local function finite(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function distance(a, b)
	return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

local function record(kind, pose, text, floor)
	history[#history + 1] = { kind = kind, x = pose and pose.x, y = pose and pose.y, z = pose and pose.z,
		detail = text, floor = floor, at = GetTime and GetTime() or 0 }
	if #history > 16 then table.remove(history, 1) end
end

function Filter.Trace()
	return history
end

function Filter.ClearTrace()
	for i = #history, 1, -1 do history[i] = nil end
end

local Model = {}
Model.__index = Model

function Filter:New(instance)
	return setmetatable({ instance = instance, moving = false }, Model)
end

function Model:Prepare()
	return true
end

function Model:Camera(zoom)
	return finite(zoom) and zoom >= 0 and zoom or 0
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

function Model:Speed()
	local speed = DR.Safe(GetUnitSpeed and GetUnitSpeed("player"))
	if finite(speed) and speed >= 0 then self.speed = math.min(speed, MAX_SPEED) end
	return self.speed or (self.moving and 7 or 0)
end

function Model:Velocity()
	local pose = self.pose
	return pose and pose.vx or 0, pose and pose.vy or 0, pose and pose.at or nil
end

function Model:Predict(t)
	local p = self.pose
	if not p then return nil end
	if not self.moving then return p.x, p.y, p.z end
	local dt = math.max(0, math.min((t or p.at) - p.at, PREDICT_FOR))
	return p.x + (p.vx or 0) * dt, p.y + (p.vy or 0) * dt, p.z
end

function Model:FloorAt(x, y)
	local key = DR.currentKey
	local room = DR.Room and DR.Room:Get()
	local dungeon = key and DR:GetDungeon(key)
	if room and dungeon then
		local found
		for _, floor in ipairs(dungeon.floors) do
			if DR.Room:OnFloor(room, floor) then
				local u, v = DR:WorldToFloor(floor, x, y)
				if u and u >= -0.02 and u <= 1.02 and v >= -0.02 and v <= 1.02 then
					if self.floor == floor then return floor end
					if found then found = false else found = floor end
				end
			end
		end
		if found then return found end
	end
	return DR:ChooseFloor(key, x, y, self.floor)
end

function Model:Floor()
	return self.floor
end

function Model:Commit(raw, t, kind)
	local old = self.pose
	local vx, vy = old and old.vx or 0, old and old.vy or 0
	if old and self.moving then
		local dt = t - (old.fixAt or old.at)
		if dt >= 0.04 and dt <= 1 then
			local blend = dt / (dt + 0.18)
			vx = vx * (1 - blend) + (raw.x - old.x) / dt * blend
			vy = vy * (1 - blend) + (raw.y - old.y) / dt * blend
			local speed = math.sqrt(vx * vx + vy * vy)
			local limit = math.max(2, math.min(MAX_SPEED, self:Speed() * 1.3 + 1))
			if speed > limit then vx, vy = vx * limit / speed, vy * limit / speed end
		end
	else
		vx, vy = 0, 0
	end
	self.pending = nil
	self.pose = { x = raw.x, y = raw.y, z = raw.z, yaw = raw.yaw, pitch = raw.pitch, zoom = raw.zoom,
		at = t, fixAt = t, vx = vx, vy = vy, error = raw.error, count = raw.count }
	self.floor = self:FloorAt(raw.x, raw.y)
	self.pose.floor = self.floor
	record(kind or "fix", raw, raw.error and string.format("error %.2f px", raw.error) or nil, self.floor)
	return self.pose
end

function Model:Accept(raw, t)
	raw.error = raw.error or raw.residual
	for _, key in ipairs({ "x", "y", "z", "yaw", "pitch", "zoom", "error", "count" }) do
		if not finite(raw[key]) then return nil, "invalid" end
	end
	if raw.count < 3 or raw.error < 0 or raw.error > 5 or raw.zoom < 0 then return nil, "invalid" end
	local current = self.pose
	if not current then
		return self:Commit(raw, t), true
	end
	local dt = math.max(0, math.min(t - (current.fixAt or current.at), 1.5))
	local px, py, pz = self:Predict(t)
	local flat = math.sqrt((raw.x - px) ^ 2 + (raw.y - py) ^ 2)
	local speed = self:Speed()
	local allowed = 2 + speed * dt + math.min(raw.error * 0.3, 2)
	local vertical = 3 + 5 * dt + math.min(raw.error * 0.4, 2)
	if flat <= allowed and math.abs(raw.z - pz) <= vertical then
		return self:Commit(raw, t), true
	end
	local pending = self.pending
	local tolerance = math.max(2.5, speed * 0.22 + 1)
	if pending and t - pending.at <= CONFIRM_WITHIN and t > pending.seen
		and distance(raw, pending) <= tolerance and math.abs(raw.z - pending.z) <= 5 then
		return self:Commit(raw, t, "confirmed"), true
	end
	if not pending or t - pending.at > CONFIRM_WITHIN or distance(raw, pending) > tolerance then
		self.pending = { x = raw.x, y = raw.y, z = raw.z, at = t, seen = t }
	else
		self.pending.seen = t
	end
	record("pending", raw, "large change needs confirmation", self.floor)
	return nil, "jump"
end

function Model:Status()
	if self.pending then return "waiting for a second consistent position" end
end
