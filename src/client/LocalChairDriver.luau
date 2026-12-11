-- Zero-latency client-side chair physics driver (runs on Heartbeat at 60 FPS).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ChairTuning = require(ReplicatedStorage.Shared.ChairTuning)

local LocalChairDriver = {}
LocalChairDriver.__index = LocalChairDriver

local function flatUnit(v, fallback)
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude > 0.001 then
		return f.Unit
	end
	return fallback or Vector3.xAxis
end

function LocalChairDriver.new(remotes)
	local self = setmetatable({}, LocalChairDriver)
	self.Remotes = remotes
	self.Chair = nil
	self.Root = nil
	self.Align = nil
	self.Motor = nil
	self.DriftEmitter = nil
	self.Locked = true
	self.Heading = Vector3.xAxis
	self.Charge = 0
	self.BoostTime = 0
	self.BoostMaxSpeed = ChairTuning.BoostSpeed
	self.SpinoutTime = 0
	self.WasDriftHeld = false
	self.LastJump = -math.huge
	self.Grounded = false
	self.Speed = 0

	self.GroundRay = RaycastParams.new()
	self.GroundRay.FilterType = Enum.RaycastFilterType.Exclude
	return self
end

function LocalChairDriver:Attach(chairModel)
	self.Chair = chairModel
	self.Root = chairModel and chairModel:WaitForChild("Chassis", 5)
	if not self.Root then return end
	self.Align = self.Root:WaitForChild("HeadingAlign", 5)
	self.Motor = self.Root:WaitForChild("PlanarDrive", 5)
	local att = self.Root:FindFirstChild("DriveAttachment")
	self.DriftEmitter = att and att:FindFirstChild("DriftEmitter")

	self.Heading = flatUnit(self.Root.CFrame.LookVector, Vector3.xAxis)
	self.Locked = true
	self.Charge = 0
	self.BoostTime = 0
	self.BoostMaxSpeed = ChairTuning.BoostSpeed
	self.SpinoutTime = 0
	self.WasDriftHeld = false
	self.Speed = 0

	local char = Players.LocalPlayer.Character
	local filter = { chairModel }
	if char then table.insert(filter, char) end
	local puddles = workspace:FindFirstChild("OpenOfficeWorld") and workspace.OpenOfficeWorld:FindFirstChild("CoffeePuddles")
	if puddles then table.insert(filter, puddles) end
	self.GroundRay.FilterDescendantsInstances = filter
end

function LocalChairDriver:Detach()
	if self.Motor then
		self.Motor.Enabled = false
	end
	self.Chair = nil
	self.Root = nil
	self.Align = nil
	self.Motor = nil
	self.DriftEmitter = nil
	self.Locked = true
	self.Charge = 0
	self.BoostTime = 0
	self.SpinoutTime = 0
	self.Speed = 0
end

function LocalChairDriver:SetLocked(locked)
	self.Locked = locked == true
	if self.Locked and self.Motor then
		self.Motor.Enabled = true
		self.Motor.PlaneVelocity = Vector2.zero
	end
end

function LocalChairDriver:ApplyBoost(maxSpeed, duration, kick)
	if not self.Root then return end
	self.BoostMaxSpeed = math.max(self.BoostMaxSpeed, maxSpeed or ChairTuning.BoostSpeed)
	self.BoostTime = math.max(self.BoostTime, duration or ChairTuning.BoostSeconds)
	if kick and kick > 0 then
		local v = self.Root.AssemblyLinearVelocity
		self.Root.AssemblyLinearVelocity = Vector3.new(v.X + self.Heading.X * kick, v.Y, v.Z + self.Heading.Z * kick)
	end
end

function LocalChairDriver:ApplySpinout(duration)
	if not self.Root then return end
	self.SpinoutTime = math.max(self.SpinoutTime, duration or ChairTuning.SpinoutSeconds)
	self.Charge = 0
	self.BoostTime = 0
	self.Root.AssemblyLinearVelocity = self.Root.AssemblyLinearVelocity * 0.35
end

function LocalChairDriver:RetainSpeed(factor)
	if not self.Root then return end
	local v = self.Root.AssemblyLinearVelocity
	self.Root.AssemblyLinearVelocity = Vector3.new(v.X * factor, v.Y, v.Z * factor)
end

function LocalChairDriver:ResetTo(pos, dir)
	if not self.Root then return end
	local look = flatUnit(dir, Vector3.xAxis)
	local cf = CFrame.lookAt(pos, pos + look)
	self.Heading = look
	self.Charge = 0
	self.BoostTime = 0
	self.SpinoutTime = 0
	self.WasDriftHeld = false
	if self.Motor then
		self.Motor.Enabled = false
		self.Motor.PlaneVelocity = Vector2.zero
	end
	if self.Align then
		self.Align.CFrame = cf.Rotation
	end
	self.Root.CFrame = cf
	self.Root.AssemblyLinearVelocity = Vector3.zero
	self.Root.AssemblyAngularVelocity = Vector3.zero
end

function LocalChairDriver:Jump()
	local now = os.clock()
	if self.Locked or not self.Root or not self.Grounded or self.SpinoutTime > 0 then return end
	if now - self.LastJump < ChairTuning.JumpCooldown then return end
	self.LastJump = now
	self.Grounded = false
	local v = self.Root.AssemblyLinearVelocity
	self.Root.AssemblyLinearVelocity = Vector3.new(v.X, ChairTuning.JumpSpeed, v.Z)
end

function LocalChairDriver:Step(dt, gas, steer, driftHeld)
	local root = self.Root
	if not root or not root.Parent then return end

	if self.Locked then
		if self.Motor then
			self.Motor.Enabled = true
			self.Motor.PlaneVelocity = Vector2.zero
		end
		if self.DriftEmitter then self.DriftEmitter.Enabled = false end
		self.Speed = 0
		return
	end

	-- Ground check
	local ray = workspace:Raycast(root.Position, Vector3.new(0, -1.7, 0), self.GroundRay)
	self.Grounded = ray ~= nil

	-- Spinout state
	if self.SpinoutTime > 0 then
		self.SpinoutTime = math.max(0, self.SpinoutTime - dt)
		self.Heading = flatUnit(CFrame.Angles(0, math.rad(560) * dt, 0) * self.Heading, self.Heading)
		if self.Align then
			self.Align.CFrame = CFrame.lookAt(Vector3.zero, self.Heading)
		end
		if self.Motor then
			self.Motor.Enabled = self.Grounded
			local v = root.AssemblyLinearVelocity
			self.Motor.PlaneVelocity = Vector2.new(v.X, v.Z) * math.max(0, 1 - 2.6 * dt)
		end
		if self.DriftEmitter then self.DriftEmitter.Enabled = false end
		return
	end

	local vel = root.AssemblyLinearVelocity
	local planar = Vector3.new(vel.X, 0, vel.Z)
	local speed = planar.Magnitude
	self.Speed = speed
	local forwardSpeed = planar:Dot(self.Heading)

	-- Boost decay
	if self.BoostTime > 0 then
		self.BoostTime = math.max(0, self.BoostTime - dt)
		if self.BoostTime == 0 then
			self.BoostMaxSpeed = ChairTuning.BoostSpeed
		end
	end

	-- Crisp steering & drift yaw
	local isDrifting = self.Grounded and driftHeld and speed >= ChairTuning.MinDriftSpeed and math.abs(steer) > 0.05
	local turnRate = if isDrifting then ChairTuning.DriftTurnRate else ChairTuning.TurnRate
	local steerSign = if forwardSpeed < -1 then -1 else 1
	if speed > 0.3 or math.abs(gas) > 0.05 or math.abs(steer) > 0.05 then
		local yawDelta = -steer * steerSign * turnRate * dt
		self.Heading = flatUnit(CFrame.Angles(0, yawDelta, 0) * self.Heading, self.Heading)
	end

	-- Chair lean into turns
	local leanAngle = -steer * (if isDrifting then math.rad(13) else math.rad(5)) * math.clamp(speed / ChairTuning.MaxSpeed, 0, 1)
	if self.Align then
		self.Align.CFrame = CFrame.lookAt(Vector3.zero, self.Heading) * CFrame.Angles(0, 0, leanAngle)
	end

	-- Drift charge & instant release boost
	local right = Vector3.new(-self.Heading.Z, 0, self.Heading.X)
	local lateralSpeed = math.abs(planar:Dot(right))

	if isDrifting and lateralSpeed >= ChairTuning.MinSlipSpeed then
		self.Charge = math.min(1, self.Charge + dt / ChairTuning.ChargeSeconds)
		if self.DriftEmitter then self.DriftEmitter.Enabled = true end
	else
		if self.WasDriftHeld and not driftHeld and self.Charge >= 1 then
			self:ApplyBoost(ChairTuning.BoostSpeed, ChairTuning.BoostSeconds, ChairTuning.BoostKick)
			self.Remotes.ChairControl:FireServer("ClientBoost")
		end
		if not driftHeld then
			self.Charge = 0
		end
		if self.DriftEmitter then self.DriftEmitter.Enabled = self.BoostTime > 0 end
	end
	self.WasDriftHeld = driftHeld

	-- Planar velocity control
	if self.Grounded and self.Motor then
		local targetMax = if self.BoostTime > 0 then self.BoostMaxSpeed else ChairTuning.MaxSpeed
		local nextFwd = forwardSpeed
		if self.BoostTime > 0 then
			nextFwd = math.min(targetMax, nextFwd + ChairTuning.Acceleration * 2.0 * dt)
		elseif gas > 0 then
			nextFwd = math.min(targetMax, nextFwd + ChairTuning.Acceleration * gas * dt)
		elseif gas < 0 then
			if nextFwd > 0.5 then
				nextFwd = math.max(0, nextFwd - ChairTuning.Brake * dt)
			else
				nextFwd = math.max(-ChairTuning.ReverseSpeed, nextFwd + ChairTuning.Acceleration * 0.75 * gas * dt)
			end
		else
			if math.abs(nextFwd) < 0.6 then
				nextFwd = 0
			else
				local sign = if nextFwd > 0 then 1 else -1
				nextFwd -= sign * math.min(math.abs(nextFwd), ChairTuning.Coast * dt)
			end
		end

		local lat = planar:Dot(right)
		local grip = if isDrifting then ChairTuning.DriftGrip else ChairTuning.Grip
		local nextLat = lat * math.max(0, 1 - grip * dt)

		local finalPlanar = self.Heading * nextFwd + right * nextLat
		self.Motor.Enabled = true
		self.Motor.PlaneVelocity = Vector2.new(finalPlanar.X, finalPlanar.Z)
	elseif self.Motor then
		self.Motor.Enabled = false
	end
end

return LocalChairDriver
