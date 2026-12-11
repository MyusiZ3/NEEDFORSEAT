-- NEEDFORSEAT client bootstrap: zero-latency local driving, PC/Mobile controls, chase camera, VFX, and HUD.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")).Get()
local MaterialVFX = require(script.MaterialVFX)
local HUDController = require(script.HUDController)
local LocalChairDriver = require(script.LocalChairDriver)

local player = Players.LocalPlayer
local hud = HUDController.new(Remotes, MaterialVFX)
local driver = LocalChairDriver.new(Remotes)

local activeChair = nil
local activeChassis = nil
local seated = false
local bound = false
local touchMode = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local keys = {}
local inputPauseUntil = 0
local shakeStrength = 0
local chaseDir = Vector3.xAxis
local lastServerState = {}

local cameraRay = RaycastParams.new()
cameraRay.FilterType = Enum.RaycastFilterType.Exclude
cameraRay.RespectCanCollide = true

MaterialVFX.OnShake = function(strength)
	shakeStrength = math.max(shakeStrength, strength)
end

-- Dedicated mobile landscape left-thumb steering pad
local leftPad = Instance.new("Frame")
leftPad.Name = "TouchSteer"
leftPad.BackgroundTransparency = 1
leftPad.Size = UDim2.fromOffset(156, 66)
leftPad.AnchorPoint = Vector2.new(0, 1)
leftPad.Position = UDim2.new(0, 18, 1, -24)
leftPad.Visible = false
leftPad.Parent = hud.Gui

for i, side in ipairs({ "Left", "Right" }) do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(68, 62)
	btn.Position = UDim2.fromOffset((i - 1) * 78, 0)
	btn.BackgroundColor3 = Color3.fromRGB(24, 34, 52)
	btn.TextColor3 = Color3.fromRGB(238, 246, 255)
	btn.TextSize = 24
	btn.Font = Enum.Font.GothamBlack
	btn.Text = if i == 1 then "<" else ">"
	btn.Parent = leftPad
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = btn

	local finger = nil
	btn.InputBegan:Connect(function(input)
		if seated and not hud.ModalOpen and input.UserInputType == Enum.UserInputType.Touch then
			finger = input
			touchMode = true
			keys["NFS_" .. side] = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == finger then
			finger = nil
			keys["NFS_" .. side] = nil
		end
	end)
end

local ACTIONS = { "NFS_Forward", "NFS_Brake", "NFS_Left", "NFS_Right", "NFS_Drift", "NFS_Item", "NFS_Jump", "NFS_Reset" }

local function handleAction(name, state, input)
	if not seated or hud.ModalOpen then
		return Enum.ContextActionResult.Pass
	end
	if input and input.UserInputType == Enum.UserInputType.Touch then
		touchMode = true
	end
	if UserInputService:GetFocusedTextBox() then
		table.clear(keys)
		return Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.Begin then
		if name == "NFS_Jump" then
			if driver.Locked then
				Remotes.ChairControl:FireServer("Jump") -- Start Boost tap during countdown
			else
				driver:Jump()
			end
		elseif name == "NFS_Item" then
			Remotes.ChairControl:FireServer("UseItem")
		elseif name == "NFS_Reset" then
			table.clear(keys)
			inputPauseUntil = os.clock() + 0.30
			Remotes.ChairControl:FireServer("Reset")
		else
			keys[name] = true
		end
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		keys[name] = nil
	end
	return Enum.ContextActionResult.Sink
end

local function bindDriving()
	if bound then return end
	bound = true
	local p = Enum.ContextActionPriority.High.Value + 10
	ContextActionService:BindActionAtPriority("NFS_Forward", handleAction, false, p, Enum.KeyCode.W, Enum.KeyCode.Up)
	ContextActionService:BindActionAtPriority("NFS_Brake", handleAction, true, p, Enum.KeyCode.S, Enum.KeyCode.Down)
	ContextActionService:BindActionAtPriority("NFS_Left", handleAction, false, p, Enum.KeyCode.A, Enum.KeyCode.Left)
	ContextActionService:BindActionAtPriority("NFS_Right", handleAction, false, p, Enum.KeyCode.D, Enum.KeyCode.Right)
	ContextActionService:BindActionAtPriority("NFS_Drift", handleAction, true, p, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift)
	ContextActionService:BindActionAtPriority("NFS_Item", handleAction, true, p, Enum.KeyCode.E)
	ContextActionService:BindActionAtPriority("NFS_Jump", handleAction, true, p, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
	ContextActionService:BindActionAtPriority("NFS_Reset", handleAction, true, p, Enum.KeyCode.R)

	for _, spec in ipairs({
		{ "NFS_Brake", "BRAKE", UDim2.new(0, 2, 0, 22) },
		{ "NFS_Drift", "DRIFT", UDim2.new(0, 72, 0, -40) },
		{ "NFS_Item", "ITEM", UDim2.new(0, 2, 0, -48) },
		{ "NFS_Jump", "JUMP", UDim2.new(0, 72, 0, 26) },
		{ "NFS_Reset", "RESET", UDim2.new(0, -64, 0, -48) },
	}) do
		ContextActionService:SetTitle(spec[1], spec[2])
		ContextActionService:SetPosition(spec[1], spec[3])
	end
end

local function unbindDriving()
	if not bound then return end
	bound = false
	table.clear(keys)
	for _, name in ipairs(ACTIONS) do
		ContextActionService:UnbindAction(name)
	end
end

local function setSeatedState(isNowSeated)
	seated = isNowSeated
	leftPad.Visible = seated and UserInputService.TouchEnabled
	local cam = workspace.CurrentCamera
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	if seated then
		if hum then
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		end
		bindDriving()
		if cam then
			cam.CameraType = Enum.CameraType.Scriptable
		end
		if activeChair then
			cameraRay.FilterDescendantsInstances = { activeChair, char }
		end
	else
		if hum then
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
		unbindDriving()
		driver:Detach()
		if cam then
			cam.CameraType = Enum.CameraType.Custom
			cam.FieldOfView = 70
		end
	end
end

-- Server -> Client direct physics commands (instant StartBoost, Espresso, Spinout, Reset, Lock)
Remotes.ChairControl.OnClientEvent:Connect(function(cmd, a, b, c)
	if cmd == "SetLocked" then
		driver:SetLocked(a)
	elseif cmd == "Boost" then
		driver:ApplyBoost(a, b, c)
	elseif cmd == "Spinout" then
		driver:ApplySpinout(a)
	elseif cmd == "RetainSpeed" then
		driver:RetainSpeed(a)
	elseif cmd == "ResetTo" then
		driver:ResetTo(a, b)
	end
end)

Remotes.ImpactEffect.OnClientEvent:Connect(function(pos, vel, materialType, color, size, shattered)
	MaterialVFX.PlayImpact(pos, vel, materialType, color, size, shattered)
end)

Remotes.ChairState.OnClientEvent:Connect(function(state)
	lastServerState = state
end)

Remotes.LobbyState.OnClientEvent:Connect(function(payload)
	if payload.Type == "Profile" then
		hud:UpdateProfile(payload)
	elseif payload.Type == "RaceStarted" then
		activeChair = payload.ChairModel
		activeChassis = activeChair and activeChair:WaitForChild("Chassis", 5)
		driver:Attach(activeChair)
		chaseDir = driver.Heading
		hud:SetInRace(true)
		setSeatedState(true)
	elseif payload.Type == "RaceResults" then
		driver:SetLocked(true)
		hud:ShowResults(payload)
	elseif payload.Type == "ReturnedToLobby" then
		activeChair = nil
		activeChassis = nil
		hud:SetInRace(false)
		setSeatedState(false)
	elseif payload.Type == "RankedWaitPrompt" then
		hud.WaitPrompt.Visible = true
	end
end)

-- 60 FPS zero-latency local driving physics
RunService.Heartbeat:Connect(function(dt)
	if not seated or not activeChassis or not activeChassis.Parent then return end
	local blocked = hud.ModalOpen or os.clock() < inputPauseUntil or UserInputService:GetFocusedTextBox() ~= nil
	local gas = if blocked then 0 elseif keys.NFS_Brake then -1 elseif keys.NFS_Forward or touchMode then 1 else 0
	local steer = if blocked then 0 else (if keys.NFS_Right then 1 else 0) - (if keys.NFS_Left then 1 else 0)
	local drift = not blocked and keys.NFS_Drift == true
	driver:Step(dt, gas, steer, drift)
end)

-- Smooth 60 FPS chase camera & instant HUD telemetry
RunService.RenderStepped:Connect(function(dt)
	if not seated or not activeChassis or not activeChassis.Parent then return end

	-- Merge local 60 FPS speed/charge/boost with server race state (lap, rank, item, timer)
	hud:UpdateRaceTelemetry({
		Phase = lastServerState.Phase,
		Mode = lastServerState.Mode,
		Countdown = lastServerState.Countdown,
		Elapsed = lastServerState.Elapsed,
		Speed = math.floor(driver.Speed + 0.5),
		Charge = driver.Charge,
		Boosting = driver.BoostTime > 0,
		Spinout = driver.SpinoutTime > 0,
		Shield = lastServerState.Shield,
		Item = lastServerState.Item,
		StartBoostHit = lastServerState.StartBoostHit,
		Lap = lastServerState.Lap,
		TotalLaps = lastServerState.TotalLaps,
		Rank = lastServerState.Rank,
		TotalRacers = lastServerState.TotalRacers,
	})

	local cam = workspace.CurrentCamera
	if not cam then return end

	chaseDir = chaseDir:Lerp(driver.Heading, math.clamp(dt * 9.5, 0, 1)).Unit

	local focusPos = activeChassis.Position + Vector3.new(0, 3.2, 0)
	local desiredCamPos = focusPos - chaseDir * 14.5 + Vector3.new(0, 4.4, 0)

	local ray = workspace:Raycast(focusPos, desiredCamPos - focusPos, cameraRay)
	if ray then
		desiredCamPos = ray.Position + ray.Normal * 0.8
	end

	local shakeOffset = Vector3.zero
	if shakeStrength > 0.01 then
		shakeOffset = Vector3.new(
			(math.random() - 0.5) * 2 * shakeStrength,
			(math.random() - 0.5) * 2 * shakeStrength,
			(math.random() - 0.5) * 2 * shakeStrength
		)
		shakeStrength = math.max(0, shakeStrength - dt * 2.2)
	end

	cam.CFrame = CFrame.lookAt(desiredCamPos + shakeOffset, focusPos + chaseDir * 5)
	local targetFov = if driver.BoostTime > 0 then 82 else 70
	cam.FieldOfView = cam.FieldOfView + (targetFov - cam.FieldOfView) * math.clamp(dt * 9, 0, 1)
end)

Remotes.LobbyAction:FireServer("RequestProfile")
