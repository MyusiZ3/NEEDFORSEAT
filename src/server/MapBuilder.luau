-- Builds the Lobby and Open Office blockout track per docs/OPEN_OFFICE_BLUEPRINT.md
-- with tagged destructible/impactable props (Glass, Wood, Metal, Plastic, Paper, Liquid).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local MaterialEffects = require(ReplicatedStorage.Shared.MaterialEffects)

local MapBuilder = {}

local COLORS = {
	FloorBase = Color3.fromRGB(52, 62, 78),
	LobbyFloor = Color3.fromRGB(44, 52, 66),
	CubicleZone = Color3.fromRGB(72, 82, 98),
	PrinterZone = Color3.fromRGB(64, 74, 88),
	PantryZone = Color3.fromRGB(54, 86, 84),
	WallMain = Color3.fromRGB(88, 102, 124),
	WallTrim = Color3.fromRGB(36, 46, 62),
	GlassPane = Color3.fromRGB(162, 224, 245),
	WoodDesk = Color3.fromRGB(168, 122, 78),
	MetalCabinet = Color3.fromRGB(130, 142, 156),
	PlasticCubicle = Color3.fromRGB(74, 152, 198),
	PaperStack = Color3.fromRGB(244, 246, 250),
	WaterCooler = Color3.fromRGB(92, 198, 248),
	AccentCyan = Color3.fromRGB(72, 222, 232),
	AccentOrange = Color3.fromRGB(255, 174, 66),
	AccentGreen = Color3.fromRGB(78, 226, 146),
	AccentPurple = Color3.fromRGB(168, 114, 255),
	ItemGold = Color3.fromRGB(255, 212, 64),
}

local function makePart(parent, props)
	local p = Instance.new(props.ClassName or "Part")
	p.Name = props.Name or "Block"
	p.Size = props.Size or Vector3.new(4, 4, 4)
	p.CFrame = props.CFrame or CFrame.new(props.Position or Vector3.zero)
	p.Color = props.Color or COLORS.WallMain
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Transparency = props.Transparency or 0
	p.Anchored = if props.Anchored ~= nil then props.Anchored else true
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	p.CanTouch = if props.CanTouch ~= nil then props.CanTouch else true
	p.CanQuery = if props.CanQuery ~= nil then props.CanQuery else true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeSign(parent, name, pos, size, text, accentColor, face)
	local board = makePart(parent, {
		Name = name,
		Size = size,
		CFrame = CFrame.new(pos),
		Color = COLORS.WallTrim,
		CanCollide = false,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 35
	gui.Parent = board

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextScaled = true
	lbl.TextColor3 = accentColor or COLORS.AccentCyan
	lbl.Text = text
	lbl.Parent = gui
	return board
end

local function makeWallSegment(parent, name, a, b, height, thickness, color, materialType)
	local mid = (a + b) * 0.5
	local delta = b - a
	local length = delta.Magnitude
	if length < 0.1 then return nil end
	local cf = CFrame.lookAt(Vector3.new(mid.X, height * 0.5, mid.Z), Vector3.new(b.X, height * 0.5, b.Z))
	local wall = makePart(parent, {
		Name = name,
		Size = Vector3.new(thickness, height, length),
		CFrame = cf,
		Color = color or COLORS.WallMain,
		Material = Enum.Material.Concrete,
	})
	wall:SetAttribute("MaterialType", materialType or "Metal")
	return wall
end

local function makeDestructible(parent, name, cf, size, materialType, color, transparency)
	local spec = MaterialEffects[materialType] or MaterialEffects.Plastic
	local part = makePart(parent, {
		Name = name,
		Size = size,
		CFrame = cf,
		Color = color or spec.ParticleColor,
		Material = spec.ShardMaterial,
		Transparency = transparency or spec.ShardTransparency,
	})
	part:SetAttribute("MaterialType", materialType)
	part:SetAttribute("BreakSpeed", spec.BreakSpeed)
	part:SetAttribute("OrigTransparency", part.Transparency)
	part:SetAttribute("Broken", false)
	CollectionService:AddTag(part, "DestructibleProp")
	return part
end

local function makeArrow(parent, pos, dir, color)
	local cf = CFrame.lookAt(Vector3.new(pos.X, 0.04, pos.Z), Vector3.new(pos.X + dir.X, 0.04, pos.Z + dir.Z))
	local shaft = makePart(parent, {
		Name = "ArrowShaft",
		Size = Vector3.new(1.4, 0.06, 5.5),
		CFrame = cf,
		Color = color or COLORS.AccentCyan,
		Material = Enum.Material.Neon,
		CanCollide = false,
		CanTouch = false,
		CanQuery = false,
	})
	for _, side in ipairs({ -1, 1 }) do
		makePart(parent, {
			Name = "ArrowWing",
			Size = Vector3.new(1.1, 0.06, 3.2),
			CFrame = cf * CFrame.new(side * 1.1, 0, -2.0) * CFrame.Angles(0, math.rad(side * 38), 0),
			Color = color or COLORS.AccentCyan,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanTouch = false,
			CanQuery = false,
		})
	end
	return shaft
end

function MapBuilder.Build()
	-- Clean up old prototype or previous world
	for _, oldName in ipairs({ "OpenOfficePrototype", "OpenOfficeWorld", "Baseplate", "SpawnLocation" }) do
		local old = workspace:FindFirstChild(oldName)
		if old then old:Destroy() end
	end

	local world = Instance.new("Folder")
	world.Name = "OpenOfficeWorld"
	world.Parent = workspace

	local trackFolder = Instance.new("Folder")
	trackFolder.Name = "Track"
	trackFolder.Parent = world

	local lobbyFolder = Instance.new("Folder")
	lobbyFolder.Name = "Lobby"
	lobbyFolder.Parent = world

	local cpFolder = Instance.new("Folder")
	cpFolder.Name = "Checkpoints"
	cpFolder.Parent = world

	local itemFolder = Instance.new("Folder")
	itemFolder.Name = "ItemBoxes"
	itemFolder.Parent = world

	local propFolder = Instance.new("Folder")
	propFolder.Name = "Destructibles"
	propFolder.Parent = world

	----------------------------------------------------------------
	-- 1. LOBBY AREA (X = -110..-16, Z = 40..136)
	----------------------------------------------------------------
	local lo = GameConfig.Track.LobbyOrigin
	makePart(lobbyFolder, {
		Name = "LobbyFloor",
		Size = Vector3.new(96, 2, 100),
		Position = Vector3.new(lo.X, -1, lo.Z),
		Color = COLORS.LobbyFloor,
		Material = Enum.Material.SmoothPlastic,
	})
	-- Lobby perimeter railings
	makeWallSegment(lobbyFolder, "LobbyNorth", Vector3.new(-118, 0, 38), Vector3.new(-22, 0, 38), 5, 2, COLORS.WallTrim, "Metal")
	makeWallSegment(lobbyFolder, "LobbySouth", Vector3.new(-118, 0, 138), Vector3.new(-22, 0, 138), 5, 2, COLORS.WallTrim, "Metal")
	makeWallSegment(lobbyFolder, "LobbyWest", Vector3.new(-118, 0, 38), Vector3.new(-118, 0, 138), 5, 2, COLORS.WallTrim, "Metal")
	makeWallSegment(lobbyFolder, "LobbyEast", Vector3.new(-22, 0, 38), Vector3.new(-22, 0, 138), 5, 2, COLORS.WallTrim, "Metal")

	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "LobbySpawn"
	spawnLoc.Size = Vector3.new(12, 0.5, 12)
	spawnLoc.Position = Vector3.new(lo.X - 18, 0.25, lo.Z)
	spawnLoc.Anchored = true
	spawnLoc.Color = COLORS.WallTrim
	spawnLoc.Material = Enum.Material.SmoothPlastic
	spawnLoc.Neutral = true
	spawnLoc.Parent = lobbyFolder

	local pads = {}
	local padSpecs = {
		{ Id = "SoloRandom", Label = "SOLO RANDOM\n(RANKED / CASUAL)", Z = lo.Z - 26, Color = COLORS.AccentCyan },
		{ Id = "FriendsRace", Label = "FRIENDS RACE\n(2-8 PEMAIN)", Z = lo.Z, Color = COLORS.AccentPurple },
		{ Id = "SoloPractice", Label = "LATIHAN SOLO\n(OPEN OFFICE)", Z = lo.Z + 26, Color = COLORS.AccentGreen },
	}
	for _, spec in ipairs(padSpecs) do
		local pad = makePart(lobbyFolder, {
			Name = "Pad_" .. spec.Id,
			Size = Vector3.new(18, 0.4, 18),
			Position = Vector3.new(lo.X + 18, 0.2, spec.Z),
			Color = spec.Color,
			Material = Enum.Material.Neon,
			Transparency = 0.25,
		})
		pad:SetAttribute("LobbyZone", spec.Id)
		pads[spec.Id] = pad

		local sign = makeSign(
			lobbyFolder,
			"Sign_" .. spec.Id,
			Vector3.new(lo.X + 30, 5.5, spec.Z),
			Vector3.new(0.6, 5, 16),
			spec.Label,
			spec.Color,
			Enum.NormalId.Left
		)
		sign.CanCollide = false
	end

	----------------------------------------------------------------
	-- 2. OPEN OFFICE FLOOR & COLOR-CODED ZONES
	----------------------------------------------------------------
	makePart(trackFolder, {
		Name = "MainFloor",
		Size = GameConfig.Track.FloorSize,
		Position = GameConfig.Track.FloorCenter,
		Color = COLORS.FloorBase,
		Material = Enum.Material.Concrete,
	})

	-- Zone floor overlays (visual readability per zone)
	local zones = {
		{ Name = "Zone_StartStraight", Pos = Vector3.new(110, 0.01, 148), Size = Vector3.new(180, 0.04, 28), Color = Color3.fromRGB(58, 70, 90) },
		{ Name = "Zone_Cubicle", Pos = Vector3.new(188, 0.01, 94), Size = Vector3.new(26, 0.04, 134), Color = COLORS.CubicleZone },
		{ Name = "Zone_Printer", Pos = Vector3.new(110, 0.01, 40), Size = Vector3.new(180, 0.04, 26), Color = COLORS.PrinterZone },
		{ Name = "Zone_Return", Pos = Vector3.new(32, 0.01, 94), Size = Vector3.new(26, 0.04, 134), Color = COLORS.PantryZone },
	}
	for _, z in ipairs(zones) do
		makePart(trackFolder, {
			Name = z.Name,
			Size = z.Size,
			Position = z.Pos,
			Color = z.Color,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanTouch = false,
			CanQuery = false,
		})
	end

	-- Pantry Shortcut floor strip (120,40) -> (70,75) -> (32,108)
	local function makeFloorStrip(name, a, b, width, color)
		local mid = (a + b) * 0.5
		local len = (b - a).Magnitude + 6
		local cf = CFrame.lookAt(Vector3.new(mid.X, 0.015, mid.Z), Vector3.new(b.X, 0.015, b.Z))
		makePart(trackFolder, {
			Name = name,
			Size = Vector3.new(width, 0.04, len),
			CFrame = cf,
			Color = color,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanTouch = false,
			CanQuery = false,
		})
	end
	makeFloorStrip("Shortcut_Leg1", Vector3.new(120, 0, 40), Vector3.new(70, 0, 75), 13, Color3.fromRGB(70, 118, 112))
	makeFloorStrip("Shortcut_Leg2", Vector3.new(70, 0, 75), Vector3.new(32, 0, 108), 13, Color3.fromRGB(70, 118, 112))

	----------------------------------------------------------------
	-- 3. OUTER PERIMETER WALLS + GLASS UPPER TRIM
	----------------------------------------------------------------
	local outerH = 6
	makeWallSegment(trackFolder, "OuterSouth", Vector3.new(16, 0, 164), Vector3.new(204, 0, 164), outerH, 3, COLORS.WallMain, "Metal")
	makeWallSegment(trackFolder, "OuterEast", Vector3.new(204, 0, 164), Vector3.new(204, 0, 24), outerH, 3, COLORS.WallMain, "Metal")
	makeWallSegment(trackFolder, "OuterNorth", Vector3.new(204, 0, 24), Vector3.new(16, 0, 24), outerH, 3, COLORS.WallMain, "Metal")
	makeWallSegment(trackFolder, "OuterWest", Vector3.new(16, 0, 24), Vector3.new(16, 0, 164), outerH, 3, COLORS.WallMain, "Metal")

	----------------------------------------------------------------
	-- 4. INNER BLOCKOUT WALLS (with Cut Cubicle Corner & Pantry Shortcut)
	----------------------------------------------------------------
	-- Island A (East/South-East of Pantry Shortcut): bounded by Start Straight, Cubicle, Printer, and Shortcut right edge
	-- Cut inner corner at Cubicle Bend (166, 134) -> (174, 126) so camera stays clear!
	local innerH = 5.5
	makeWallSegment(trackFolder, "Inner_South", Vector3.new(47, 0, 133), Vector3.new(165, 0, 133), innerH, 3, COLORS.WallTrim, "Metal")
	makeWallSegment(trackFolder, "Inner_CubicleCut", Vector3.new(165, 0, 133), Vector3.new(174, 0, 124), innerH, 3, COLORS.AccentOrange, "Plastic")
	makeWallSegment(trackFolder, "Inner_East", Vector3.new(174, 0, 124), Vector3.new(174, 0, 54), innerH, 3, COLORS.WallTrim, "Metal")
	makeWallSegment(trackFolder, "Inner_NorthEast", Vector3.new(174, 0, 54), Vector3.new(128, 0, 54), innerH, 3, COLORS.WallTrim, "Metal")
	-- Shortcut South-East wall
	makeWallSegment(trackFolder, "Inner_ShortcutSE1", Vector3.new(128, 0, 54), Vector3.new(78, 0, 86), innerH, 2.5, COLORS.PlasticCubicle, "Plastic")
	makeWallSegment(trackFolder, "Inner_ShortcutSE2", Vector3.new(78, 0, 86), Vector3.new(47, 0, 114), innerH, 2.5, COLORS.PlasticCubicle, "Plastic")
	makeWallSegment(trackFolder, "Inner_ReturnSE", Vector3.new(47, 0, 114), Vector3.new(47, 0, 133), innerH, 3, COLORS.WallTrim, "Metal")

	-- Island B (North-West of Pantry Shortcut): separates outer Printer/Return corner from Shortcut
	makeWallSegment(trackFolder, "Inner_NorthWest", Vector3.new(106, 0, 54), Vector3.new(47, 0, 54), innerH, 3, COLORS.WallTrim, "Metal")
	makeWallSegment(trackFolder, "Inner_WestUpper", Vector3.new(47, 0, 54), Vector3.new(47, 0, 96), innerH, 3, COLORS.WallTrim, "Metal")
	-- Shortcut North-West wall
	makeWallSegment(trackFolder, "Inner_ShortcutNW1", Vector3.new(106, 0, 54), Vector3.new(63, 0, 68), innerH, 2.5, COLORS.PlasticCubicle, "Plastic")
	makeWallSegment(trackFolder, "Inner_ShortcutNW2", Vector3.new(63, 0, 68), Vector3.new(47, 0, 96), innerH, 2.5, COLORS.PlasticCubicle, "Plastic")

	----------------------------------------------------------------
	-- 5. PRINTER HALLWAY RAMP + FLAT BYPASS
	-- Ramp x = 172 -> 161, z = 36, width 7, height 2.2, facing -X
	----------------------------------------------------------------
	local ramp = Instance.new("WedgePart")
	ramp.Name = "PrinterRamp"
	ramp.Size = Vector3.new(7, 2.2, 11)
	-- Wedge rises toward -Z locally, so look toward -X makes it rise from x=172 up to x=161
	ramp.CFrame = CFrame.lookAt(Vector3.new(166.5, 1.1, 35.5), Vector3.new(155, 1.1, 35.5))
	ramp.Color = COLORS.AccentOrange
	ramp.Material = Enum.Material.Metal
	ramp.Anchored = true
	ramp.Parent = trackFolder

	-- Ramp lip stripe
	makePart(trackFolder, {
		Name = "RampStripe",
		Size = Vector3.new(0.8, 0.15, 7),
		Position = Vector3.new(161.2, 2.22, 35.5),
		Color = COLORS.AccentCyan,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})

	----------------------------------------------------------------
	-- 6. START / FINISH ARCH ("MESIN ABSEN") & 8 GRID SLOTS
	----------------------------------------------------------------
	for i = 0, 9 do
		makePart(trackFolder, {
			Name = "FinishTile_" .. i,
			Size = Vector3.new(2.2, 0.05, 2.6),
			Position = Vector3.new(72, 0.03, 136 + i * 2.65),
			Color = if i % 2 == 0 then COLORS.AccentCyan else COLORS.WallTrim,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanTouch = false,
			CanQuery = false,
		})
	end
	-- Arch pillars & overhead sign
	makePart(trackFolder, { Name = "ArchPillarL", Size = Vector3.new(2, 11, 2), Position = Vector3.new(72, 5.5, 134), Color = COLORS.WallTrim })
	makePart(trackFolder, { Name = "ArchPillarR", Size = Vector3.new(2, 11, 2), Position = Vector3.new(72, 5.5, 162), Color = COLORS.WallTrim })
	makeSign(trackFolder, "ArchSign", Vector3.new(72, 10.5, 148), Vector3.new(1.5, 3, 28), "MESIN ABSEN  //  START - FINIS", COLORS.AccentCyan, Enum.NormalId.Left)

	for idx, slot in ipairs(GameConfig.Track.GridSlots) do
		makePart(trackFolder, {
			Name = "GridMarker_" .. idx,
			Size = Vector3.new(4.2, 0.04, 3.2),
			Position = Vector3.new(slot.pos.X, 0.025, slot.pos.Z),
			Color = Color3.fromRGB(92, 112, 136),
			CanCollide = false,
			CanTouch = false,
			CanQuery = false,
		})
	end

	----------------------------------------------------------------
	-- 7. CHECKPOINT VOLUMES & DIRECTION ARROWS
	----------------------------------------------------------------
	local checkpoints = {}
	for idx, cp in ipairs(GameConfig.Track.Checkpoints) do
		local gate = makePart(cpFolder, {
			Name = cp.name,
			Size = cp.size,
			Position = cp.pos,
			Color = if idx == 4 then COLORS.AccentCyan else COLORS.AccentOrange,
			Material = Enum.Material.Neon,
			Transparency = 0.88,
			CanCollide = false,
			CanTouch = false,
		})
		gate:SetAttribute("CheckpointIndex", idx)
		checkpoints[idx] = gate

		-- Overhead beam indicator for CP1/2/3
		if idx < 4 then
			makePart(trackFolder, {
				Name = cp.name .. "_Beam",
				Size = Vector3.new(if cp.size.X > cp.size.Z then cp.size.X else 1.2, 1.0, if cp.size.Z > cp.size.X then cp.size.Z else 1.2),
				Position = Vector3.new(cp.pos.X, 9.5, cp.pos.Z),
				Color = COLORS.AccentOrange,
				Material = Enum.Material.Neon,
				CanCollide = false,
			})
		end
	end

	-- Route direction arrows
	makeArrow(trackFolder, Vector3.new(105, 0, 148), Vector3.xAxis, COLORS.AccentCyan)
	makeArrow(trackFolder, Vector3.new(150, 0, 148), Vector3.xAxis, COLORS.AccentCyan)
	makeArrow(trackFolder, Vector3.new(188, 0, 134), -Vector3.zAxis, COLORS.AccentOrange)
	makeArrow(trackFolder, Vector3.new(188, 0, 75), -Vector3.zAxis, COLORS.AccentOrange)
	makeArrow(trackFolder, Vector3.new(150, 0, 40), -Vector3.xAxis, COLORS.AccentCyan)
	makeArrow(trackFolder, Vector3.new(82, 0, 40), -Vector3.xAxis, COLORS.AccentCyan)
	makeArrow(trackFolder, Vector3.new(96, 0, 56), (Vector3.new(70, 0, 75) - Vector3.new(120, 0, 40)).Unit, COLORS.AccentGreen)
	makeArrow(trackFolder, Vector3.new(32, 0, 72), Vector3.zAxis, COLORS.AccentOrange)
	makeArrow(trackFolder, Vector3.new(32, 0, 136), Vector3.xAxis, COLORS.AccentCyan)

	----------------------------------------------------------------
	-- 8. ITEM BOXES (CP1 row + Printer/Pantry row)
	----------------------------------------------------------------
	local itemBoxes = {}
	local itemPositions = {
		Vector3.new(182, 2.2, 104),
		Vector3.new(188, 2.2, 104),
		Vector3.new(194, 2.2, 104),
		Vector3.new(124, 2.2, 34),
		Vector3.new(124, 2.2, 40),
		Vector3.new(124, 2.2, 46),
	}
	for i, pos in ipairs(itemPositions) do
		local box = makePart(itemFolder, {
			Name = "ItemBox_" .. i,
			Size = Vector3.new(2.8, 2.8, 2.8),
			CFrame = CFrame.new(pos) * CFrame.Angles(math.rad(25), math.rad(45), 0),
			Color = COLORS.ItemGold,
			Material = Enum.Material.Neon,
			Transparency = 0.15,
			CanCollide = false,
		})
		box:SetAttribute("Active", true)
		box:SetAttribute("BaseY", pos.Y)
		table.insert(itemBoxes, box)
	end

	----------------------------------------------------------------
	-- 9. DESTRUCTIBLE / IMPACTABLE OFFICE BLOCKOUT PROPS
	-- Glass partitions, Wood desks, Paper stacks, Plastic dividers, Metal cabinets, Water coolers
	----------------------------------------------------------------
	-- Breakable GLASS PANELS across Pantry Shortcut (smash right through!)
	local scDir1 = (Vector3.new(70, 0, 75) - Vector3.new(120, 0, 40)).Unit
	local scAngle1 = math.atan2(scDir1.X, scDir1.Z)
	makeDestructible(propFolder, "ShortcutGlass_Entrance", CFrame.new(104, 3.2, 51) * CFrame.Angles(0, scAngle1, 0), Vector3.new(11, 6.4, 0.55), "Glass", COLORS.GlassPane, 0.42)
	makeDestructible(propFolder, "ShortcutGlass_Mid", CFrame.new(76, 3.2, 71) * CFrame.Angles(0, scAngle1, 0), Vector3.new(10.5, 6.4, 0.55), "Glass", COLORS.GlassPane, 0.42)

	-- Breakable GLASS conference dividers on outer sides of Start & Cubicle zone
	for i = 0, 2 do
		makeDestructible(propFolder, "OfficeGlass_Start_" .. i, CFrame.new(95 + i * 24, 2.6, 159.5), Vector3.new(8, 5.2, 0.5), "Glass", COLORS.GlassPane, 0.42)
	end
	makeDestructible(propFolder, "OfficeGlass_Cubicle", CFrame.new(199.5, 2.6, 86), Vector3.new(0.5, 5.2, 10), "Glass", COLORS.GlassPane, 0.42)

	-- Breakable WOOD office desks along safe sides & pantry edges
	local woodSpots = {
		CFrame.new(130, 1.5, 138),
		CFrame.new(152, 1.5, 159),
		CFrame.new(199, 1.5, 118),
		CFrame.new(199, 1.5, 62),
		CFrame.new(88, 1.5, 29),
		CFrame.new(22, 1.5, 78),
	}
	for i, cf in ipairs(woodSpots) do
		makeDestructible(propFolder, "WoodDesk_" .. i, cf, Vector3.new(5.5, 3.0, 3.2), "Wood", COLORS.WoodDesk, 0)
	end

	-- Breakable PAPER stacks (printer hallway & cubicle bend — scatter paper sheets!)
	local paperSpots = {
		Vector3.new(180, 1.1, 134),
		Vector3.new(182, 1.1, 131),
		Vector3.new(155, 1.1, 47),
		Vector3.new(148, 1.1, 31),
		Vector3.new(112, 1.1, 31),
		Vector3.new(39, 1.1, 112),
	}
	for i, pos in ipairs(paperSpots) do
		makeDestructible(propFolder, "PaperStack_" .. i, CFrame.new(pos), Vector3.new(2.2, 2.2, 2.2), "Paper", COLORS.PaperStack, 0)
	end

	-- Breakable PLASTIC cubicle dividers
	local plasticSpots = {
		CFrame.new(179, 2.2, 90),
		CFrame.new(179, 2.2, 72),
		CFrame.new(64, 2.2, 48),
		CFrame.new(40, 2.2, 66),
	}
	for i, cf in ipairs(plasticSpots) do
		makeDestructible(propFolder, "PlasticDivider_" .. i, cf, Vector3.new(1.0, 4.4, 6.0), "Plastic", COLORS.PlasticCubicle, 0)
	end

	-- Heavy METAL filing cabinets (sparks on normal bump, smashes on boost!)
	local metalSpots = {
		CFrame.new(199, 2.4, 146),
		CFrame.new(172, 2.4, 29),
		CFrame.new(22, 2.4, 42),
		CFrame.new(22, 2.4, 146),
	}
	for i, cf in ipairs(metalSpots) do
		makeDestructible(propFolder, "MetalCabinet_" .. i, cf, Vector3.new(3.2, 4.8, 3.2), "Metal", COLORS.MetalCabinet, 0)
	end

	-- LIQUID water coolers in Pantry & Return lane (splash on impact!)
	local liquidSpots = {
		Vector3.new(54, 2.2, 92),
		Vector3.new(23, 2.2, 110),
		Vector3.new(86, 2.2, 65),
	}
	for i, pos in ipairs(liquidSpots) do
		makeDestructible(propFolder, "WaterCooler_" .. i, CFrame.new(pos), Vector3.new(2.4, 4.4, 2.4), "Liquid", COLORS.WaterCooler, 0.2)
	end

	return {
		World = world,
		Pads = pads,
		Checkpoints = checkpoints,
		ItemBoxes = itemBoxes,
		Destructibles = propFolder,
	}
end

return MapBuilder
