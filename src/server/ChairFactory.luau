-- Constructs office chair models with cosmetic styles, shield bubble, and drift emitter.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local ChairFactory = {}

local DARK_METAL = Color3.fromRGB(26, 34, 48)
local GOLD_METAL = Color3.fromRGB(224, 182, 68)

local function makePart(parent, name, size, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.Massless = true
	p.Parent = parent
	return p
end

local function weldTo(root, part, offset)
	part.CFrame = root.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = root
	w.Part1 = part
	w.Parent = part
	part.Anchored = false
end

function ChairFactory.Create(parent, name, spawnCF, options)
	options = options or {}
	local seatColor = options.SeatColor or Color3.fromRGB(69, 199, 209)
	local bodyStyle = options.BodyStyle or "StarterOffice"
	local driftEffect = options.DriftEffect or "DefaultSparks"
	local displayName = options.DisplayName or name
	local isBot = options.IsBot == true

	local chair = Instance.new("Model")
	chair.Name = name
	chair.Parent = parent

	-- Physics chassis root
	local root = Instance.new("Part")
	root.Name = "Chassis"
	root.Size = Vector3.new(3.3, 1.4, 3.4)
	root.CFrame = spawnCF
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	root.RootPriority = 100
	root.CustomPhysicalProperties = PhysicalProperties.new(1.8, 0, 0, 100, 1)
	root.Parent = chair
	chair.PrimaryPart = root

	local seat = Instance.new("Seat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(2.6, 0.5, 2.6)
	seat.Color = seatColor
	seat.Material = if bodyStyle == "BossLeather" then Enum.Material.Leather else Enum.Material.SmoothPlastic
	seat.CanCollide = false
	seat.Anchored = true
	seat.Disabled = isBot
	seat.Parent = chair
	weldTo(root, seat, CFrame.new(0, 1.15, 0))

	local trimColor = if bodyStyle == "BossLeather" then GOLD_METAL else DARK_METAL

	local function trim(partName, size, offset, color, mat)
		local p = makePart(chair, partName, size, color or trimColor, mat)
		weldTo(root, p, offset)
		return p
	end

	-- Backrest variations
	if bodyStyle == "GamingWarnet" then
		trim("Backrest", Vector3.new(2.5, 2.7, 0.42), CFrame.new(0, 2.6, 1.16) * CFrame.Angles(math.rad(-10), 0, 0), seatColor)
		trim("WingL", Vector3.new(0.35, 2.3, 0.7), CFrame.new(-1.35, 2.5, 0.92) * CFrame.Angles(0, math.rad(18), 0), DARK_METAL)
		trim("WingR", Vector3.new(0.35, 2.3, 0.7), CFrame.new(1.35, 2.5, 0.92) * CFrame.Angles(0, math.rad(-18), 0), DARK_METAL)
		trim("NeonStrip", Vector3.new(2.1, 0.16, 0.14), CFrame.new(0, 3.65, 1.28), seatColor, Enum.Material.Neon)
	elseif bodyStyle == "BossLeather" then
		trim("Backrest", Vector3.new(3.0, 2.5, 0.58), CFrame.new(0, 2.5, 1.18) * CFrame.Angles(math.rad(-7), 0, 0), seatColor, Enum.Material.Leather)
		trim("Headrest", Vector3.new(2.2, 0.65, 0.55), CFrame.new(0, 3.85, 1.15), seatColor, Enum.Material.Leather)
	else
		trim("Backrest", Vector3.new(2.7, 2.1, 0.4), CFrame.new(0, 2.35, 1.14) * CFrame.Angles(math.rad(-8), 0, 0), seatColor)
	end

	-- Pneumatic lift, armrests, 5-star caster base
	trim("Lift", Vector3.new(0.45, 1.0, 0.45), CFrame.new(0, 0.48, 0), trimColor, Enum.Material.Metal)
	for _, x in ipairs({ -1.42, 1.42 }) do
		trim("Armrest", Vector3.new(0.32, 0.25, 1.65), CFrame.new(x, 1.78, -0.08), trimColor)
	end
	for i = 0, 4 do
		local angle = i * (math.pi * 2 / 5)
		local arm = CFrame.Angles(0, angle, 0)
		trim("CasterArm_" .. i, Vector3.new(0.26, 0.2, 1.25), arm * CFrame.new(0, -0.35, 0.65), trimColor, Enum.Material.Metal)
		local wheel = trim("Wheel_" .. i, Vector3.new(0.3, 0.46, 0.46), arm * CFrame.new(0, -0.5, 1.25), DARK_METAL)
		wheel.Shape = Enum.PartType.Cylinder
	end

	-- Bot dummy rider silhouette so bots are unmistakably visible
	if isBot then
		trim("BotTorso", Vector3.new(1.5, 1.7, 0.9), CFrame.new(0, 2.25, 0.2), Color3.fromRGB(230, 236, 244))
		local head = trim("BotHead", Vector3.new(1.1, 1.1, 1.1), CFrame.new(0, 3.55, 0.2), seatColor)
		head.Shape = Enum.PartType.Ball
	end

	-- Tutup Galon Shield bubble (toggled on/off)
	local shield = makePart(chair, "ShieldBubble", Vector3.new(5.2, 5.2, 5.2), GameConfig.Items.TutupGalon.Color, Enum.Material.ForceField)
	shield.Shape = Enum.PartType.Ball
	shield.Transparency = 1
	weldTo(root, shield, CFrame.new(0, 1.6, 0))

	-- Overhead nametag (always shown for BOTs, subtle for players)
	local tag = Instance.new("BillboardGui")
	tag.Name = "RacerTag"
	tag.Size = UDim2.fromOffset(140, 28)
	tag.StudsOffset = Vector3.new(0, 4.9, 0)
	tag.AlwaysOnTop = false
	tag.MaxDistance = 90
	tag.Parent = root

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 0.4
	lbl.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
	lbl.TextColor3 = if isBot then Color3.fromRGB(255, 206, 92) else Color3.fromRGB(235, 246, 255)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextScaled = true
	lbl.Text = displayName
	lbl.Parent = tag
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = lbl

	-- Physics constraints
	local att = Instance.new("Attachment")
	att.Name = "DriveAttachment"
	att.Parent = root

	local align = Instance.new("AlignOrientation")
	align.Name = "HeadingAlign"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = att
	align.Responsiveness = 120
	align.MaxTorque = 2000000
	align.MaxAngularVelocity = 24
	align.CFrame = spawnCF.Rotation
	align.Parent = root

	local motor = Instance.new("LinearVelocity")
	motor.Name = "PlanarDrive"
	motor.Attachment0 = att
	motor.RelativeTo = Enum.ActuatorRelativeTo.World
	motor.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	motor.PrimaryTangentAxis = Vector3.xAxis
	motor.SecondaryTangentAxis = Vector3.zAxis
	motor.ForceLimitsEnabled = true
	motor.MaxForce = 65000
	motor.PlaneVelocity = Vector2.zero
	motor.Enabled = false
	motor.Parent = root

	-- Drift ParticleEmitter (DefaultSparks vs PaperScatter)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "DriftEmitter"
	emitter.Enabled = false
	emitter.EmissionDirection = Enum.NormalId.Back
	if driftEffect == "PaperScatter" then
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0.35) })
		emitter.Lifetime = NumberRange.new(0.55, 1.0)
		emitter.Rate = 28
		emitter.Speed = NumberRange.new(6, 14)
		emitter.SpreadAngle = Vector2.new(38, 30)
		emitter.RotSpeed = NumberRange.new(-180, 180)
		emitter.Acceleration = Vector3.new(0, -8, 0)
	else
		emitter.Color = ColorSequence.new(Color3.fromRGB(255, 198, 72), Color3.fromRGB(72, 222, 232))
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.05) })
		emitter.Lifetime = NumberRange.new(0.2, 0.45)
		emitter.Rate = 40
		emitter.Speed = NumberRange.new(8, 18)
		emitter.SpreadAngle = Vector2.new(25, 20)
		emitter.LightEmission = 0.8
	end
	emitter.Parent = att

	root.Anchored = false
	if root:CanSetNetworkOwnership() then
		if options.OwnerPlayer then
			root:SetNetworkOwner(options.OwnerPlayer)
		else
			root:SetNetworkOwner(nil)
		end
	end

	return {
		Model = chair,
		Root = root,
		Seat = seat,
		Align = align,
		Motor = motor,
		Shield = shield,
		DriftEmitter = emitter,
	}
end

return ChairFactory
