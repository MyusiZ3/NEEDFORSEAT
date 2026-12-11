-- Client-side material impact & shatter VFX (Glass, Wood, Metal, Plastic, Paper, Liquid).
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local MaterialEffects = require(ReplicatedStorage.Shared.MaterialEffects)

local MaterialVFX = {}
MaterialVFX.Volume = 0.8
MaterialVFX.ScreenShakeEnabled = true
MaterialVFX.OnShake = nil -- optional callback(intensity)

local vfxFolder = workspace:FindFirstChild("ClientVFX")
if not vfxFolder then
	vfxFolder = Instance.new("Folder")
	vfxFolder.Name = "ClientVFX"
	vfxFolder.Parent = workspace
end

local function randRange(a, b)
	return a + math.random() * (b - a)
end

local function randVec(minV, maxV)
	return Vector3.new(
		randRange(minV.X, maxV.X),
		randRange(minV.Y, maxV.Y),
		randRange(minV.Z, maxV.Z)
	)
end

function MaterialVFX.PlayImpact(pos, impactVel, materialType, color, propSize, shattered)
	local spec = MaterialEffects[materialType] or MaterialEffects.Plastic
	local baseVel = if typeof(impactVel) == "Vector3" then impactVel else Vector3.zero
	local speed = baseVel.Magnitude

	-- 1. Anchor attachment for burst particles & 3D sound
	local anchor = Instance.new("Part")
	anchor.Name = "VFXAnchor_" .. materialType
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.CFrame = CFrame.new(pos)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.Parent = vfxFolder

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color or spec.ParticleColor, spec.ParticleColor)
	emitter.Lifetime = NumberRange.new(0.35, 0.75)
	emitter.Speed = NumberRange.new(10, 26 + speed * 0.35)
	emitter.SpreadAngle = Vector2.new(85, 85)
	emitter.Drag = if materialType == "Paper" then 4 else 1.5
	emitter.Acceleration = Vector3.new(0, -32 * spec.GravityScale, 0)
	if materialType == "Metal" then
		emitter.LightEmission = 1
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(1, 0.04) })
	elseif materialType == "Glass" then
		emitter.LightEmission = 0.65
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.38), NumberSequenceKeypoint.new(1, 0.05) })
	elseif materialType == "Liquid" then
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0.1) })
	else
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0.1) })
	end
	emitter.Enabled = false
	emitter.Parent = anchor
	emitter:Emit(if shattered then spec.ParticleCount else math.floor(spec.ParticleCount * 0.45))

	-- 2. Audio feedback
	if MaterialVFX.Volume > 0.01 then
		local snd = Instance.new("Sound")
		snd.SoundId = spec.SoundId
		snd.Volume = (if shattered then 0.85 else 0.45) * MaterialVFX.Volume
		snd.PlaybackSpeed = randRange(spec.PitchRange[1], spec.PitchRange[2])
		snd.RollOffMaxDistance = 90
		snd.Parent = anchor
		snd:Play()
	end
	Debris:AddItem(anchor, 2.2)

	-- 3. Physical shards / splinters / fluttering paper / droplets
	local count = if shattered then spec.ShardCount else (if materialType == "Glass" then 3 else 0)
	local spreadBox = if typeof(propSize) == "Vector3" then propSize * 0.45 else Vector3.new(1, 1, 1)

	for _ = 1, count do
		local shard
		if materialType == "Glass" then
			shard = Instance.new("WedgePart")
		else
			shard = Instance.new("Part")
			if materialType == "Liquid" then
				shard.Shape = Enum.PartType.Ball
			end
		end

		shard.Name = "Shard_" .. materialType
		shard.Size = randVec(spec.ShardSizeMin, spec.ShardSizeMax)
		shard.Color = color or spec.ParticleColor
		shard.Material = spec.ShardMaterial
		shard.Transparency = spec.ShardTransparency
		shard.CanCollide = false
		shard.CanTouch = false
		shard.CanQuery = false
		shard.TopSurface = Enum.SurfaceType.Smooth
		shard.BottomSurface = Enum.SurfaceType.Smooth

		local offset = Vector3.new(
			randRange(-spreadBox.X, spreadBox.X),
			randRange(-spreadBox.Y, spreadBox.Y),
			randRange(-spreadBox.Z, spreadBox.Z)
		)
		shard.CFrame = CFrame.new(pos + offset) * CFrame.Angles(
			randRange(0, math.pi * 2),
			randRange(0, math.pi * 2),
			randRange(0, math.pi * 2)
		)
		shard.Parent = vfxFolder

		local burstDir = Vector3.new(randRange(-1, 1), randRange(0.35, 1.25), randRange(-1, 1)).Unit
		local launchSpeed = randRange(12, 26)
		shard.AssemblyLinearVelocity = baseVel * 0.65 + burstDir * launchSpeed
		shard.AssemblyAngularVelocity = Vector3.new(randRange(-14, 14), randRange(-14, 14), randRange(-14, 14))

		-- Low-gravity flutter for Paper sheets
		if materialType == "Paper" then
			local att = Instance.new("Attachment")
			att.Parent = shard
			local vf = Instance.new("VectorForce")
			vf.Attachment0 = att
			vf.RelativeTo = Enum.ActuatorRelativeTo.World
			vf.Force = Vector3.new(0, shard:GetMass() * workspace.Gravity * 0.78, 0)
			vf.Parent = shard
		end

		local life = if materialType == "Paper" then 2.2 else 1.4
		task.delay(life * 0.55, function()
			if shard and shard.Parent then
				TweenService:Create(shard, TweenInfo.new(life * 0.45), { Transparency = 1 }):Play()
			end
		end)
		Debris:AddItem(shard, life + 0.1)
	end

	-- 4. Camera shake if close to player
	if MaterialVFX.ScreenShakeEnabled and MaterialVFX.OnShake then
		local cam = workspace.CurrentCamera
		if cam then
			local dist = (cam.CFrame.Position - pos).Magnitude
			if dist < 45 then
				local falloff = 1 - (dist / 45)
				local strength = spec.ShakeIntensity * (if shattered then 1 else 0.5) * falloff
				MaterialVFX.OnShake(strength)
			end
		end
	end
end

return MaterialVFX
