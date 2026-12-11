-- Server-authoritative multi-chair simulation, drift/boost, items, Bot AI, and material impact/shatter.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ChairTuning = require(ReplicatedStorage.Shared.ChairTuning)
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local MaterialEffects = require(ReplicatedStorage.Shared.MaterialEffects)

local ChairPhysics = {}
ChairPhysics.__index = ChairPhysics

local BOT_PROFILES = {
	Noob = { steerSkill = 0.72, driftChance = 0.15, shortcutChance = 0.0, throttle = 0.88 },
	Normal = { steerSkill = 0.88, driftChance = 0.45, shortcutChance = 0.25, throttle = 0.96 },
	Expert = { steerSkill = 0.98, driftChance = 0.75, shortcutChance = 0.65, throttle = 1.0 },
}

local function flatUnit(v, fallback)
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude > 0.001 then
		return f.Unit
	end
	return fallback or Vector3.xAxis
end

function ChairPhysics.new(remotes, worldRefs)
	local self = setmetatable({}, ChairPhysics)
	self.Remotes = remotes
	self.WorldRefs = worldRefs
	self.Racers = {} -- list of racer state objects
	self.Puddles = {}
	self.PuddleFolder = Instance.new("Folder")
	self.PuddleFolder.Name = "CoffeePuddles"
	self.PuddleFolder.Parent = worldRefs.World

	self._conn = RunService.Heartbeat:Connect(function(dt)
		self:Step(dt)
	end)
	return self
end

function ChairPhysics:RegisterRacer(racer)
	-- racer has: Id, Player (or nil), IsBot, BotTier, Chair (from ChairFactory), SpawnCF, Locked, etc.
	local root = racer.Chair.Root
	racer.Heading = flatUnit(racer.SpawnCF.LookVector, Vector3.xAxis)
	racer.Gas = 0
	racer.Steer = 0
	racer.DriftHeld = false
	racer.WasDriftHeld = false
	racer.LastInput = 0
	racer.LastJump = -math.huge
	racer.LastWallImpact = -math.huge
	racer.Charge = 0
	racer.BoostTime = 0
	racer.BoostMaxSpeed = ChairTuning.BoostSpeed
	racer.SpinoutTime = 0
	racer.ShieldTime = 0
	racer.LockUntil = 0
	racer.Item = nil
	racer.Grounded = false
	racer.WaypointIdx = 1
	racer.UsingShortcut = false
	racer.ShortcutIdx = 1
	racer.BotSpec = if racer.IsBot then (BOT_PROFILES[racer.BotTier] or BOT_PROFILES.Normal) else nil

	racer.GroundRay = RaycastParams.new()
	racer.GroundRay.FilterType = Enum.RaycastFilterType.Exclude
	racer.GroundRay.FilterDescendantsInstances = { racer.Chair.Model, self.PuddleFolder }

	-- Collision handler for DestructibleProps, Walls, and CoffeePuddles
	racer._touchConn = root.Touched:Connect(function(hit)
		if not hit or not hit.Parent then return end
		if hit:IsDescendantOf(racer.Chair.Model) then return end
		if racer.Player and racer.Player.Character and hit:IsDescendantOf(racer.Player.Character) then return end

		local now = os.clock()
		local vel = root.AssemblyLinearVelocity
		local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude

		-- 1. Coffee Puddle hit
		if hit:GetAttribute("IsCoffeePuddle") then
			local ownerId = hit:GetAttribute("OwnerId")
			if ownerId == racer.Id then return end
			local puddleRecord = self.Puddles[hit]
			if not puddleRecord or puddleRecord.HitRacers[racer.Id] then return end
			puddleRecord.HitRacers[racer.Id] = true

			if racer.ShieldTime > 0 then
				racer.ShieldTime = 0
				racer.Chair.Shield.Transparency = 1
				self.Remotes.ImpactEffect:FireAllClients(root.Position, Vector3.new(0, 12, 0), "Liquid", GameConfig.Items.TutupGalon.Color, Vector3.new(2, 2, 2), true)
			else
				racer.SpinoutTime = ChairTuning.SpinoutSeconds
				racer.Charge = 0
				racer.BoostTime = 0
				if racer.Player then
					self.Remotes.ChairControl:FireClient(racer.Player, "Spinout", ChairTuning.SpinoutSeconds)
				else
					root.AssemblyLinearVelocity = vel * 0.35
				end
				self.Remotes.ImpactEffect:FireAllClients(root.Position, Vector3.new(0, 10, 0), "Liquid", GameConfig.Items.KopiTumpah.Color, Vector3.new(2, 1, 2), true)
			end
			return
		end

		-- 2. Destructible Prop hit (Glass, Wood, Metal, Plastic, Paper, Liquid)
		if CollectionService:HasTag(hit, "DestructibleProp") then
			if hit:GetAttribute("Broken") then return end
			local matType = hit:GetAttribute("MaterialType") or "Plastic"
			local spec = MaterialEffects[matType] or MaterialEffects.Plastic
			local canBreak = speed >= spec.BreakSpeed or racer.BoostTime > 0

			if canBreak then
				hit:SetAttribute("Broken", true)
				hit.CanCollide = false
				hit.CanTouch = false
				hit.Transparency = 1

				-- Retain speed based on material toughness (Glass & Paper barely slow you!)
				if racer.Player then
					self.Remotes.ChairControl:FireClient(racer.Player, "RetainSpeed", spec.SpeedRetention)
				else
					local retained = Vector3.new(vel.X * spec.SpeedRetention, vel.Y, vel.Z * spec.SpeedRetention)
					root.AssemblyLinearVelocity = retained
				end

				self.Remotes.ImpactEffect:FireAllClients(hit.Position, vel, matType, hit.Color, hit.Size, true)

				-- Respawn prop cleanly after delay
				task.delay(spec.RespawnSeconds, function()
					if hit and hit.Parent then
						hit.Transparency = hit:GetAttribute("OrigTransparency") or 0
						hit.CanCollide = true
						hit.CanTouch = true
						hit:SetAttribute("Broken", false)
					end
				end)
			elseif now - racer.LastWallImpact > 0.22 and speed > 8 then
				racer.LastWallImpact = now
				self.Remotes.ImpactEffect:FireAllClients(root.Position + racer.Heading * 1.6, vel, matType, hit.Color, Vector3.new(1, 1, 1), false)
			end
			return
		end

		-- 3. Solid Wall / Bump sparks
		local wallMat = hit:GetAttribute("MaterialType")
		if wallMat and hit.CanCollide and now - racer.LastWallImpact > 0.25 and speed > 14 then
			racer.LastWallImpact = now
			self.Remotes.ImpactEffect:FireAllClients(root.Position + racer.Heading * 1.5, vel, wallMat, hit.Color, Vector3.new(1, 1, 1), false)
		end
	end)

	table.insert(self.Racers, racer)
	return racer
end

function ChairPhysics:UnregisterRacer(racer)
	if racer._touchConn then
		racer._touchConn:Disconnect()
		racer._touchConn = nil
	end
	for i, r in ipairs(self.Racers) do
		if r == racer then
			table.remove(self.Racers, i)
			break
		end
	end
end

function ChairPhysics:ResetRacerTo(racer, pos, dir)
	local root = racer.Chair.Root
	local look = flatUnit(dir, Vector3.xAxis)
	local cf = CFrame.lookAt(pos, pos + look)
	racer.Grounded = false
	racer.Gas = 0
	racer.Steer = 0
	racer.DriftHeld = false
	racer.WasDriftHeld = false
	racer.Charge = 0
	racer.BoostTime = 0
	racer.SpinoutTime = 0
	racer.Heading = look
	racer.LockUntil = os.clock() + 0.25

	if racer.Player then
		self.Remotes.ChairControl:FireClient(racer.Player, "ResetTo", pos, look)
	else
		racer.Chair.Motor.Enabled = false
		racer.Chair.Motor.PlaneVelocity = Vector2.zero
		racer.Chair.Align.CFrame = cf.Rotation
		root.CFrame = cf
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
end

function ChairPhysics:ApplyBoost(racer, maxSpeed, duration, kick)
	racer.BoostMaxSpeed = math.max(racer.BoostMaxSpeed, maxSpeed)
	racer.BoostTime = math.max(racer.BoostTime, duration)
	if racer.Player then
		self.Remotes.ChairControl:FireClient(racer.Player, "Boost", maxSpeed, duration, kick or 0)
	elseif kick and kick > 0 then
		local root = racer.Chair.Root
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X + racer.Heading.X * kick, v.Y, v.Z + racer.Heading.Z * kick)
	end
end

function ChairPhysics:JumpRacer(racer)
	local now = os.clock()
	if racer.Locked or not racer.Grounded or now < racer.LockUntil or racer.SpinoutTime > 0 then return end
	if now - racer.LastJump < ChairTuning.JumpCooldown then return end
	racer.LastJump = now
	racer.Grounded = false
	local root = racer.Chair.Root
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, ChairTuning.JumpSpeed, v.Z)
end

function ChairPhysics:UseItem(racer)
	if racer.Locked or not racer.Item then return end
	local itemId = racer.Item
	racer.Item = nil

	if itemId == "Espresso" then
		self:ApplyBoost(racer, ChairTuning.EspressoSpeed, ChairTuning.EspressoSeconds, 14)
	elseif itemId == "TutupGalon" then
		racer.ShieldTime = ChairTuning.ShieldDuration
		racer.Chair.Shield.Transparency = 0.45
	elseif itemId == "KopiTumpah" then
		local root = racer.Chair.Root
		local dropPos = root.Position - racer.Heading * 4.5
		local puddle = Instance.new("Part")
		puddle.Name = "CoffeePuddle"
		puddle.Shape = Enum.PartType.Cylinder
		puddle.Size = Vector3.new(0.14, 5.2, 5.2)
		puddle.CFrame = CFrame.new(dropPos.X, 0.08, dropPos.Z) * CFrame.Angles(0, 0, math.rad(90))
		puddle.Color = GameConfig.Items.KopiTumpah.Color
		puddle.Material = Enum.Material.Glass
		puddle.Transparency = 0.15
		puddle.Anchored = true
		puddle.CanCollide = false
		puddle.CanTouch = true
		puddle:SetAttribute("IsCoffeePuddle", true)
		puddle:SetAttribute("OwnerId", racer.Id)
		puddle.Parent = self.PuddleFolder

		self.Puddles[puddle] = { HitRacers = {} }
		task.delay(14, function()
			self.Puddles[puddle] = nil
			if puddle and puddle.Parent then
				puddle:Destroy()
			end
		end)
	end
end

function ChairPhysics:_updateBotInput(racer)
	local root = racer.Chair.Root
	local spec = racer.BotSpec
	local pos = Vector3.new(root.Position.X, 0, root.Position.Z)

	local target
	if racer.UsingShortcut then
		target = GameConfig.Track.ShortcutWaypoints[racer.ShortcutIdx]
		if (target - pos).Magnitude < 10 then
			racer.ShortcutIdx += 1
			if racer.ShortcutIdx > #GameConfig.Track.ShortcutWaypoints then
				racer.UsingShortcut = false
				racer.WaypointIdx = 10 -- merge at CP3
				target = GameConfig.Track.Waypoints[racer.WaypointIdx]
			else
				target = GameConfig.Track.ShortcutWaypoints[racer.ShortcutIdx]
			end
		end
	else
		target = GameConfig.Track.Waypoints[racer.WaypointIdx]
		if (target - pos).Magnitude < 12 then
			-- Decide shortcut entry after CP2 (waypoint 6)
			if racer.WaypointIdx == 6 and math.random() < spec.shortcutChance then
				racer.UsingShortcut = true
				racer.ShortcutIdx = 1
				target = GameConfig.Track.ShortcutWaypoints[1]
			else
				racer.WaypointIdx = (racer.WaypointIdx % #GameConfig.Track.Waypoints) + 1
				target = GameConfig.Track.Waypoints[racer.WaypointIdx]
			end
		end
	end

	local toTarget = flatUnit(target - pos, racer.Heading)
	local crossY = racer.Heading.X * toTarget.Z - racer.Heading.Z * toTarget.X
	local dot = racer.Heading:Dot(toTarget)

	racer.Gas = spec.throttle
	racer.Steer = math.clamp(crossY * 2.2 * spec.steerSkill, -1, 1)
	racer.DriftHeld = (math.abs(crossY) > 0.42 or dot < 0.72) and (math.random() < spec.driftChance or racer.DriftHeld)
	if math.abs(crossY) < 0.16 and racer.Charge >= 1 then
		racer.DriftHeld = false -- release drift for boost!
	end
	if racer.Item and math.random() < 0.04 then
		self:UseItem(racer)
	end
end

function ChairPhysics:Step(dt)
	local now = os.clock()

	-- Animate item boxes (bob + rotate)
	for _, box in ipairs(self.WorldRefs.ItemBoxes) do
		if box and box.Parent and box:GetAttribute("Active") then
			local baseY = box:GetAttribute("BaseY") or 2.2
			local p = box.Position
			box.CFrame = CFrame.new(p.X, baseY + math.sin(now * 3.2 + p.X) * 0.35, p.Z) * CFrame.Angles(math.rad(25), now * 2.2, 0)
		end
	end

	for _, racer in ipairs(self.Racers) do
		local chair = racer.Chair
		local root = chair.Root
		if not root or not root.Parent then continue end

		-- Shield timer
		if racer.ShieldTime > 0 then
			racer.ShieldTime = math.max(0, racer.ShieldTime - dt)
			if racer.ShieldTime == 0 then
				chair.Shield.Transparency = 1
			end
		end

		-- Item pickup check
		if not racer.Locked and not racer.Item then
			for _, box in ipairs(self.WorldRefs.ItemBoxes) do
				if box:GetAttribute("Active") and (box.Position - root.Position).Magnitude < 4.5 then
					box:SetAttribute("Active", false)
					box.Transparency = 1
					racer.Item = GameConfig.ItemList[math.random(1, #GameConfig.ItemList)]
					task.delay(5, function()
						if box and box.Parent then
							box:SetAttribute("Active", true)
							box.Transparency = 0.15
						end
					end)
					break
				end
			end
		end

		-- Out-of-bounds safety reset
		if root.Position.Y < -12 then
			local cpIdx = math.clamp(racer.LastCheckpoint or 4, 1, 4)
			local cp = GameConfig.Track.Checkpoints[cpIdx]
			local resetPos = cp.resets[((racer.SlotIndex or 1) - 1) % #cp.resets + 1]
			self:ResetRacerTo(racer, resetPos, cp.dir)
			continue
		end

		-- Human-driven chairs are simulated locally on the driver's client for 0ms lag!
		if not racer.IsBot then
			if racer.BoostTime > 0 then
				racer.BoostTime = math.max(0, racer.BoostTime - dt)
			end
			if racer.SpinoutTime > 0 then
				racer.SpinoutTime = math.max(0, racer.SpinoutTime - dt)
			end
			continue
		end

		-- Locked on grid (countdown) for BOTs
		if racer.Locked or now < racer.LockUntil then
			chair.Motor.Enabled = true
			chair.Motor.PlaneVelocity = Vector2.zero
			chair.DriftEmitter.Enabled = false
			continue
		end

		-- Ground check
		local ray = workspace:Raycast(root.Position, Vector3.new(0, -1.65, 0), racer.GroundRay)
		racer.Grounded = ray ~= nil

		-- Input update
		if racer.IsBot then
			self:_updateBotInput(racer)
		elseif now - racer.LastInput > ChairTuning.InputTimeout then
			racer.Gas = 0
			racer.Steer = 0
			racer.DriftHeld = false
		end

		-- Spinout override
		if racer.SpinoutTime > 0 then
			racer.SpinoutTime = math.max(0, racer.SpinoutTime - dt)
			racer.Heading = (CFrame.Angles(0, math.rad(540) * dt, 0) * racer.Heading).Unit
			chair.Align.CFrame = CFrame.lookAt(Vector3.zero, racer.Heading)
			chair.Motor.Enabled = racer.Grounded
			chair.Motor.PlaneVelocity = Vector2.new(root.AssemblyLinearVelocity.X, root.AssemblyLinearVelocity.Z) * math.max(0, 1 - 2.5 * dt)
			chair.DriftEmitter.Enabled = false
			continue
		end

		local vel = root.AssemblyLinearVelocity
		local planar = Vector3.new(vel.X, 0, vel.Z)
		local speed = planar.Magnitude
		local forwardSpeed = planar:Dot(racer.Heading)

		-- Boost decay
		if racer.BoostTime > 0 then
			racer.BoostTime = math.max(0, racer.BoostTime - dt)
			if racer.BoostTime == 0 then
				racer.BoostMaxSpeed = ChairTuning.BoostSpeed
			end
		end

		local isDrifting = racer.Grounded and racer.DriftHeld and speed >= ChairTuning.MinDriftSpeed and math.abs(racer.Steer) > 0.05
		local turnRate = if isDrifting then ChairTuning.DriftTurnRate else ChairTuning.TurnRate
		local steerSign = if forwardSpeed < -1 then -1 else 1
		local yawDelta = -racer.Steer * steerSign * turnRate * dt
		if speed > 0.5 or math.abs(racer.Gas) > 0.05 then
			racer.Heading = flatUnit((CFrame.Angles(0, yawDelta, 0) * racer.Heading), racer.Heading)
		end

		-- Lean chair slightly into turns/drifts for character!
		local leanAngle = -racer.Steer * (if isDrifting then math.rad(12) else math.rad(5)) * math.clamp(speed / ChairTuning.MaxSpeed, 0, 1)
		chair.Align.CFrame = CFrame.lookAt(Vector3.zero, racer.Heading) * CFrame.Angles(0, 0, leanAngle)

		-- Drift charge & release boost
		local right = Vector3.new(-racer.Heading.Z, 0, racer.Heading.X)
		local lateralSpeed = math.abs(planar:Dot(right))

		if isDrifting and lateralSpeed >= ChairTuning.MinSlipSpeed then
			racer.Charge = math.min(1, racer.Charge + dt / ChairTuning.ChargeSeconds)
			chair.DriftEmitter.Enabled = true
		else
			if racer.WasDriftHeld and not racer.DriftHeld and racer.Charge >= 1 then
				self:ApplyBoost(racer, ChairTuning.BoostSpeed, ChairTuning.BoostSeconds, ChairTuning.BoostKick)
			end
			if not racer.DriftHeld then
				racer.Charge = 0
			end
			chair.DriftEmitter.Enabled = racer.BoostTime > 0
		end
		racer.WasDriftHeld = racer.DriftHeld

		-- Planar drive physics
		if racer.Grounded then
			local targetMax = if racer.BoostTime > 0 then racer.BoostMaxSpeed else ChairTuning.MaxSpeed
			local nextFwd = forwardSpeed
			if racer.BoostTime > 0 then
				nextFwd = math.min(targetMax, nextFwd + ChairTuning.Acceleration * 1.8 * dt)
			elseif racer.Gas > 0 then
				nextFwd = math.min(targetMax, nextFwd + ChairTuning.Acceleration * racer.Gas * dt)
			elseif racer.Gas < 0 then
				if nextFwd > 0.5 then
					nextFwd = math.max(0, nextFwd - ChairTuning.Brake * dt)
				else
					nextFwd = math.max(-ChairTuning.ReverseSpeed, nextFwd + ChairTuning.Acceleration * 0.7 * racer.Gas * dt)
				end
			else
				if math.abs(nextFwd) < 0.5 then
					nextFwd = 0
				else
					local sign = if nextFwd > 0 then 1 else -1
					nextFwd -= sign * math.min(math.abs(nextFwd), ChairTuning.Coast * dt)
				end
			end

			local lat = planar:Dot(right)
			local grip = if isDrifting then ChairTuning.DriftGrip else ChairTuning.Grip
			local nextLat = lat * math.max(0, 1 - grip * dt)

			local finalPlanar = racer.Heading * nextFwd + right * nextLat
			chair.Motor.Enabled = true
			chair.Motor.PlaneVelocity = Vector2.new(finalPlanar.X, finalPlanar.Z)
		else
			chair.Motor.Enabled = false
		end
	end
end

return ChairPhysics
