-- NEEDFORSEAT client bootstrap: unified PC/Mobile controls, chase camera with shake/FOV, VFX, and HUD.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")).Get()
local MaterialVFX = require(script.MaterialVFX)
local HUDController = require(script.HUDController)

local player = Players.LocalPlayer
local hud = HUDController.new(Remotes, MaterialVFX)

local activeChair = nil
local activeSeat = nil
local activeChassis = nil
local seated = false
local bound = false
local touchMode = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local keys = {}
local lastSent = 0
local inputPauseUntil = 0
local shakeStrength = 0
local isBoosting = false
local chaseDir = Vector3.xAxis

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

local function sendInput()
	if not seated then return end
	local now = os.clock()
	local blocked = hud.ModalOpen or now < inputPauseUntil or UserInputService:GetFocusedTextBox() ~= nil
	local gas = if blocked then 0 elseif keys.NFS_Brake then -1 elseif keys.NFS_Forward or touchMode then 1 else 0
	local steer = if blocked then 0 else (if keys.NFS_Right then 1 else 0) - (if keys.NFS_Left then 1 else 0)
	Remotes.ChairControl:FireServer("Input", gas, steer, not blocked and keys.NFS_Drift == true)
	lastSent = now
end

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
			sendInput()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == finger then
			finger = nil
			keys["NFS_" .. side] = nil
			sendInput()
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
			Remotes.ChairControl:FireServer("Jump")
		elseif name == "NFS_Item" then
			Remotes.ChairControl:FireServer("UseItem")
		elseif name == "NFS_Reset" then
			table.clear(keys)
			inputPauseUntil = os.clock() + 0.35
			Remotes.ChairControl:FireServer("Reset")
		else
			keys[name] = true
			sendInput()
		end
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		keys[name] = nil
		sendInput()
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
		if cam then
			cam.CameraType = Enum.CameraType.Custom
			cam.FieldOfView = 70
		end
	end
end

-- Remote listeners
Remotes.ImpactEffect.OnClientEvent:Connect(function(pos, vel, materialType, color, size, shattered)
	MaterialVFX.PlayImpact(pos, vel, materialType, color, size, shattered)
end)

Remotes.ChairState.OnClientEvent:Connect(function(state)
	isBoosting = state.Boosting == true
	hud:UpdateRaceTelemetry(state)
end)

Remotes.LobbyState.OnClientEvent:Connect(function(payload)
	if payload.Type == "Profile" then
		hud:UpdateProfile(payload)
	elseif payload.Type == "RaceStarted" then
		activeChair = payload.ChairModel
		activeSeat = payload.Seat
		activeChassis = activeChair and activeChair:FindFirstChild("Chassis")
		hud:SetInRace(true)
		setSeatedState(true)
	elseif payload.Type == "RaceResults" then
		hud:ShowResults(payload)
	elseif payload.Type == "ReturnedToLobby" then
		activeChair = nil
		activeSeat = nil
		activeChassis = nil
		isBoosting = false
		hud:SetInRace(false)
		setSeatedState(false)
	elseif payload.Type == "RankedWaitPrompt" then
		hud.WaitPrompt.Visible = true
	end
end)

-- Smooth chase camera & input heartbeat
RunService.RenderStepped:Connect(function(dt)
	if not seated or not activeChassis or not activeChassis.Parent then return end

	local now = os.clock()
	if now - lastSent >= 0.10 then
		sendInput()
	end

	local cam = workspace.CurrentCamera
	if not cam then return end

	local look = Vector3.new(activeChassis.CFrame.LookVector.X, 0, activeChassis.CFrame.LookVector.Z)
	if look.Magnitude > 0.01 then
		chaseDir = chaseDir:Lerp(look.Unit, math.clamp(dt * 7.5, 0, 1)).Unit
	end

	local focusPos = activeChassis.Position + Vector3.new(0, 3.2, 0)
	local desiredCamPos = focusPos - chaseDir * 14.5 + Vector3.new(0, 4.4, 0)

	-- Keep camera out of walls
	local ray = workspace:Raycast(focusPos, desiredCamPos - focusPos, cameraRay)
	if ray then
		desiredCamPos = ray.Position + ray.Normal * 0.8
	end

	-- Micro screen shake on material shatter/impact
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
	local targetFov = if isBoosting then 82 else 70
	cam.FieldOfView = cam.FieldOfView + (targetFov - cam.FieldOfView) * math.clamp(dt * 8, 0, 1)
end)

-- Initial profile sync
Remotes.LobbyAction:FireServer("RequestProfile")
