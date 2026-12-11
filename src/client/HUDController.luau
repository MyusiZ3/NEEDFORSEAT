-- Unified Lobby, Garage, Settings, Race HUD, and Results UI (PC + Mobile Landscape friendly).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local HUDController = {}
HUDController.__index = HUDController

local DARK_BG = Color3.fromRGB(18, 25, 38)
local PANEL_BG = Color3.fromRGB(28, 38, 56)
local CYAN = Color3.fromRGB(72, 222, 232)
local ORANGE = Color3.fromRGB(255, 178, 68)
local GREEN = Color3.fromRGB(78, 226, 146)
local PURPLE = Color3.fromRGB(168, 114, 255)
local TEXT_LIGHT = Color3.fromRGB(238, 246, 255)

local function corner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = parent
	return c
end

local function makeButton(parent, text, size, pos, bgColor, onClick)
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bgColor or PANEL_BG
	btn.TextColor3 = TEXT_LIGHT
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 14
	btn.TextWrapped = true
	btn.Text = text
	btn.BorderSizePixel = 0
	btn.Parent = parent
	corner(btn, 8)
	if onClick then
		btn.MouseButton1Click:Connect(onClick)
	end
	return btn
end

function HUDController.new(remotes, materialVFX)
	local self = setmetatable({}, HUDController)
	self.Remotes = remotes
	self.MaterialVFX = materialVFX
	self.ModalOpen = false
	self.Profile = { Coins = 0, RP = 1000, OwnedColors = {}, OwnedBodies = {}, OwnedEffects = {} }

	local gui = Instance.new("ScreenGui")
	gui.Name = "NEEDFORSEAT_HUD"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self.Gui = gui

	self:_buildLobbyBar()
	self:_buildRaceHUD()
	self:_buildGarageModal()
	self:_buildSettingsModal()
	self:_buildResultsModal()
	self:_buildToast()

	return self
end

function HUDController:_buildToast()
	local toast = Instance.new("TextLabel")
	toast.Name = "Toast"
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 96)
	toast.Size = UDim2.fromOffset(360, 32)
	toast.BackgroundColor3 = DARK_BG
	toast.BackgroundTransparency = 0.15
	toast.TextColor3 = CYAN
	toast.Font = Enum.Font.GothamBold
	toast.TextSize = 14
	toast.Visible = false
	toast.Parent = self.Gui
	corner(toast, 8)
	self.Toast = toast
end

function HUDController:ShowToast(msg)
	if not msg or msg == "" then return end
	self.Toast.Text = msg
	self.Toast.Visible = true
	self._toastNonce = (self._toastNonce or 0) + 1
	local nonce = self._toastNonce
	task.delay(3.0, function()
		if self._toastNonce == nonce then
			self.Toast.Visible = false
		end
	end)
end

function HUDController:_buildLobbyBar()
	local bar = Instance.new("Frame")
	bar.Name = "LobbyBar"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 12)
	bar.Size = UDim2.fromOffset(660, 74)
	bar.BackgroundColor3 = DARK_BG
	bar.BackgroundTransparency = 0.1
	bar.BorderSizePixel = 0
	bar.Parent = self.Gui
	corner(bar, 12)
	self.LobbyBar = bar

	local stats = Instance.new("TextLabel")
	stats.Size = UDim2.new(1, -20, 0, 22)
	stats.Position = UDim2.fromOffset(10, 4)
	stats.BackgroundTransparency = 1
	stats.TextColor3 = ORANGE
	stats.Font = Enum.Font.GothamBold
	stats.TextSize = 14
	stats.TextXAlignment = Enum.TextXAlignment.Left
	stats.Text = "Koin: 0   |   RP: 1000   |   Status: Lobby"
	stats.Parent = bar
	self.StatsLabel = stats

	makeButton(bar, "Solo Ranked", UDim2.fromOffset(104, 34), UDim2.fromOffset(10, 32), Color3.fromRGB(38, 124, 148), function()
		self.Remotes.LobbyAction:FireServer("QueueRanked")
	end)
	makeButton(bar, "Casual (Bot)", UDim2.fromOffset(104, 34), UDim2.fromOffset(120, 32), Color3.fromRGB(48, 140, 96), function()
		self.Remotes.LobbyAction:FireServer("StartCasual")
	end)
	makeButton(bar, "Friends Race", UDim2.fromOffset(104, 34), UDim2.fromOffset(230, 32), Color3.fromRGB(108, 72, 168), function()
		self.Remotes.LobbyAction:FireServer("JoinFriends")
	end)
	makeButton(bar, "Latihan Solo", UDim2.fromOffset(104, 34), UDim2.fromOffset(340, 32), PANEL_BG, function()
		self.Remotes.LobbyAction:FireServer("StartPractice")
	end)
	makeButton(bar, "Garasi", UDim2.fromOffset(88, 34), UDim2.fromOffset(450, 32), Color3.fromRGB(184, 122, 42), function()
		self:ToggleGarage(true)
	end)
	makeButton(bar, "Setelan", UDim2.fromOffset(88, 34), UDim2.fromOffset(544, 32), PANEL_BG, function()
		self:ToggleSettings(true)
	end)

	-- Ranked 45s prompt banner
	local waitPrompt = Instance.new("Frame")
	waitPrompt.Name = "WaitPrompt"
	waitPrompt.AnchorPoint = Vector2.new(0.5, 0)
	waitPrompt.Position = UDim2.new(0.5, 0, 0, 96)
	waitPrompt.Size = UDim2.fromOffset(420, 88)
	waitPrompt.BackgroundColor3 = DARK_BG
	waitPrompt.Visible = false
	waitPrompt.Parent = self.Gui
	corner(waitPrompt, 10)
	self.WaitPrompt = waitPrompt

	local wLbl = Instance.new("TextLabel")
	wLbl.Size = UDim2.new(1, -16, 0, 32)
	wLbl.Position = UDim2.fromOffset(8, 6)
	wLbl.BackgroundTransparency = 1
	wLbl.TextColor3 = TEXT_LIGHT
	wLbl.Font = Enum.Font.GothamBold
	wLbl.TextSize = 13
	wLbl.Text = "Belum ada lawan Ranked (45d). Pilih:"
	wLbl.Parent = waitPrompt

	makeButton(waitPrompt, "Tetap Ranked", UDim2.fromOffset(124, 36), UDim2.fromOffset(12, 42), Color3.fromRGB(38, 124, 148), function()
		waitPrompt.Visible = false
	end)
	makeButton(waitPrompt, "Pindah Casual", UDim2.fromOffset(124, 36), UDim2.fromOffset(148, 42), Color3.fromRGB(48, 140, 96), function()
		waitPrompt.Visible = false
		self.Remotes.LobbyAction:FireServer("StartCasual")
	end)
	makeButton(waitPrompt, "Batal", UDim2.fromOffset(124, 36), UDim2.fromOffset(284, 42), Color3.fromRGB(154, 54, 54), function()
		waitPrompt.Visible = false
		self.Remotes.LobbyAction:FireServer("CancelQueue")
	end)
end

function HUDController:_buildRaceHUD()
	local panel = Instance.new("Frame")
	panel.Name = "RaceHUD"
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.new(0.5, 0, 0, 12)
	panel.Size = UDim2.fromOffset(370, 82)
	panel.BackgroundColor3 = DARK_BG
	panel.BackgroundTransparency = 0.12
	panel.Visible = false
	panel.Parent = self.Gui
	corner(panel, 12)
	self.RaceHUD = panel

	local top = Instance.new("TextLabel")
	top.Size = UDim2.new(1, -16, 0, 24)
	top.Position = UDim2.fromOffset(8, 4)
	top.BackgroundTransparency = 1
	top.TextColor3 = TEXT_LIGHT
	top.Font = Enum.Font.GothamBlack
	top.TextSize = 16
	top.Text = "POS 1/8  |  LAP 1/2  |  00:00"
	top.Parent = panel
	self.RaceTop = top

	local meterBg = Instance.new("Frame")
	meterBg.Position = UDim2.fromOffset(14, 34)
	meterBg.Size = UDim2.new(1, -28, 0, 12)
	meterBg.BackgroundColor3 = Color3.fromRGB(54, 68, 88)
	meterBg.BorderSizePixel = 0
	meterBg.ClipsDescendants = true
	meterBg.Parent = panel
	corner(meterBg, 6)

	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(0, 1)
	bar.BackgroundColor3 = CYAN
	bar.BorderSizePixel = 0
	bar.Parent = meterBg
	self.DriftBar = bar

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(1, -16, 0, 24)
	sub.Position = UDim2.fromOffset(8, 52)
	sub.BackgroundTransparency = 1
	sub.TextColor3 = Color3.fromRGB(190, 210, 232)
	sub.Font = Enum.Font.GothamMedium
	sub.TextSize = 12
	sub.Text = "0 st/s  |  W/S Gas  A/D Belok  Shift Drift  E Item  R Reset"
	sub.Parent = panel
	self.RaceSub = sub

	-- Item Slot box (top-right)
	local itemBox = Instance.new("Frame")
	itemBox.Name = "ItemSlot"
	itemBox.AnchorPoint = Vector2.new(1, 0)
	itemBox.Position = UDim2.new(1, -18, 0, 12)
	itemBox.Size = UDim2.fromOffset(136, 72)
	itemBox.BackgroundColor3 = DARK_BG
	itemBox.BackgroundTransparency = 0.12
	itemBox.Visible = false
	itemBox.Parent = self.Gui
	corner(itemBox, 12)
	self.ItemSlot = itemBox

	local itemLbl = Instance.new("TextLabel")
	itemLbl.Size = UDim2.new(1, -10, 1, -10)
	itemLbl.Position = UDim2.fromOffset(5, 5)
	itemLbl.BackgroundTransparency = 1
	itemLbl.TextColor3 = ORANGE
	itemLbl.Font = Enum.Font.GothamBold
	itemLbl.TextSize = 13
	itemLbl.TextWrapped = true
	itemLbl.Text = "ITEM [E]\nKosong"
	itemLbl.Parent = itemBox
	self.ItemLabel = itemLbl

	-- Exit to Lobby button while in Practice/Race
	makeButton(panel, "Lobby", UDim2.fromOffset(56, 22), UDim2.new(1, -64, 0, 5), Color3.fromRGB(130, 52, 52), function()
		self.Remotes.LobbyAction:FireServer("ReturnToLobby")
	end)

	-- Center Countdown / Start Boost banner
	local banner = Instance.new("TextLabel")
	banner.Name = "CountdownBanner"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.new(0.5, 0, 0.34, 0)
	banner.Size = UDim2.fromOffset(420, 96)
	banner.BackgroundTransparency = 1
	banner.TextColor3 = ORANGE
	banner.TextStrokeTransparency = 0.25
	banner.Font = Enum.Font.GothamBlack
	banner.TextScaled = true
	banner.Visible = false
	banner.Parent = self.Gui
	self.CountdownBanner = banner
end

function HUDController:_buildGarageModal()
	local modal = Instance.new("Frame")
	modal.Name = "GarageModal"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.new(0.5, 0, 0.5, 0)
	modal.Size = UDim2.fromOffset(500, 360)
	modal.BackgroundColor3 = DARK_BG
	modal.Visible = false
	modal.Parent = self.Gui
	corner(modal, 14)
	self.GarageModal = modal

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -90, 0, 36)
	title.Position = UDim2.fromOffset(14, 8)
	title.BackgroundTransparency = 1
	title.TextColor3 = CYAN
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 18
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "GARASI KURSI"
	title.Parent = modal

	makeButton(modal, "Tutup", UDim2.fromOffset(72, 30), UDim2.new(1, -84, 0, 10), Color3.fromRGB(154, 54, 54), function()
		self:ToggleGarage(false)
	end)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Position = UDim2.fromOffset(14, 52)
	scroll.Size = UDim2.new(1, -28, 1, -66)
	scroll.BackgroundTransparency = 1
	scroll.CanvasSize = UDim2.fromOffset(0, 420)
	scroll.ScrollBarThickness = 6
	scroll.Parent = modal
	self.GarageList = scroll

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.Parent = scroll
end

function HUDController:_refreshGarageList()
	for _, child in ipairs(self.GarageList:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end

	local function addCategory(catKey, header, items, ownedMap, equippedId)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 76)
		row.BackgroundColor3 = PANEL_BG
		row.Parent = self.GarageList
		corner(row, 8)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -12, 0, 22)
		lbl.Position = UDim2.fromOffset(8, 4)
		lbl.BackgroundTransparency = 1
		lbl.TextColor3 = ORANGE
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 13
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = header
		lbl.Parent = row

		for idx, item in ipairs(items) do
			local owned = ownedMap and ownedMap[item.Id] == true
			local equipped = equippedId == item.Id
			local labelText = if equipped then item.Name .. "\n[DIPAKAI]" elseif owned then item.Name .. "\n[PASANG]" else string.format("%s\n%d Koin", item.Name, item.Price)
			local bg = if equipped then Color3.fromRGB(46, 152, 108) elseif owned then Color3.fromRGB(46, 86, 128) else Color3.fromRGB(64, 72, 92)
			makeButton(row, labelText, UDim2.fromOffset(106, 42), UDim2.fromOffset(8 + (idx - 1) * 112, 28), bg, function()
				if owned then
					self.Remotes.LobbyAction:FireServer("EquipCosmetic", catKey, item.Id)
				else
					self.Remotes.LobbyAction:FireServer("BuyCosmetic", catKey, item.Id)
				end
			end)
		end
	end

	addCategory("Colors", "Warna Jok (40 Koin)", GameConfig.Catalog.Colors, self.Profile.OwnedColors, self.Profile.EquippedColor)
	addCategory("Bodies", "Bodi Kursi (120 Koin)", GameConfig.Catalog.Bodies, self.Profile.OwnedBodies, self.Profile.EquippedBody)
	addCategory("Effects", "Efek Drift (200 Koin)", GameConfig.Catalog.Effects, self.Profile.OwnedEffects, self.Profile.EquippedEffect)
end

function HUDController:ToggleGarage(open)
	self.GarageModal.Visible = open
	self.ModalOpen = open or self.SettingsModal.Visible or self.ResultsModal.Visible
	if open then
		self:_refreshGarageList()
	end
end

function HUDController:_buildSettingsModal()
	local modal = Instance.new("Frame")
	modal.Name = "SettingsModal"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.new(0.5, 0, 0.5, 0)
	modal.Size = UDim2.fromOffset(320, 190)
	modal.BackgroundColor3 = DARK_BG
	modal.Visible = false
	modal.Parent = self.Gui
	corner(modal, 14)
	self.SettingsModal = modal

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -20, 0, 32)
	title.Position = UDim2.fromOffset(12, 8)
	title.BackgroundTransparency = 1
	title.TextColor3 = CYAN
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 16
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "PENGATURAN"
	title.Parent = modal

	local volBtn
	volBtn = makeButton(modal, "Volume Efek: 80%", UDim2.new(1, -24, 0, 38), UDim2.fromOffset(12, 48), PANEL_BG, function()
		local nextVol = if self.MaterialVFX.Volume >= 0.8 then 0.4 elseif self.MaterialVFX.Volume >= 0.4 then 0 else 0.8
		self.MaterialVFX.Volume = nextVol
		volBtn.Text = string.format("Volume Efek: %d%%", math.floor(nextVol * 100))
	end)

	local shakeBtn
	shakeBtn = makeButton(modal, "Getaran Layar: ON", UDim2.new(1, -24, 0, 38), UDim2.fromOffset(12, 94), PANEL_BG, function()
		self.MaterialVFX.ScreenShakeEnabled = not self.MaterialVFX.ScreenShakeEnabled
		shakeBtn.Text = "Getaran Layar: " .. (if self.MaterialVFX.ScreenShakeEnabled then "ON" else "OFF")
	end)

	makeButton(modal, "Tutup", UDim2.new(1, -24, 0, 34), UDim2.fromOffset(12, 142), Color3.fromRGB(154, 54, 54), function()
		self:ToggleSettings(false)
	end)
end

function HUDController:ToggleSettings(open)
	self.SettingsModal.Visible = open
	self.ModalOpen = open or self.GarageModal.Visible or self.ResultsModal.Visible
end

function HUDController:_buildResultsModal()
	local modal = Instance.new("Frame")
	modal.Name = "ResultsModal"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.new(0.5, 0, 0.5, 0)
	modal.Size = UDim2.fromOffset(460, 340)
	modal.BackgroundColor3 = DARK_BG
	modal.Visible = false
	modal.Parent = self.Gui
	corner(modal, 14)
	self.ResultsModal = modal

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -20, 0, 34)
	title.Position = UDim2.fromOffset(10, 8)
	title.BackgroundTransparency = 1
	title.TextColor3 = ORANGE
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 20
	title.Text = "HASIL BALAPAN"
	title.Parent = modal
	self.ResultsTitle = title

	local body = Instance.new("TextLabel")
	body.Size = UDim2.new(1, -24, 1, -108)
	body.Position = UDim2.fromOffset(12, 46)
	body.BackgroundColor3 = PANEL_BG
	body.TextColor3 = TEXT_LIGHT
	body.Font = Enum.Font.Code
	body.TextSize = 14
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.TextWrapped = true
	body.Parent = modal
	corner(body, 8)
	self.ResultsBody = body

	makeButton(modal, "Balap Lagi", UDim2.fromOffset(206, 40), UDim2.new(0, 16, 1, -52), Color3.fromRGB(48, 148, 96), function()
		modal.Visible = false
		self.ModalOpen = false
		self.Remotes.LobbyAction:FireServer("Rematch")
	end)
	makeButton(modal, "Kembali ke Lobby", UDim2.fromOffset(206, 40), UDim2.new(1, -222, 1, -52), Color3.fromRGB(54, 92, 142), function()
		modal.Visible = false
		self.ModalOpen = false
		self.Remotes.LobbyAction:FireServer("ReturnToLobby")
	end)
end

function HUDController:UpdateProfile(payload)
	self.Profile = payload
	local qStatus = if payload.QueueMode then ("Antre " .. payload.QueueMode) else "Lobby"
	self.StatsLabel.Text = string.format("Koin: %d   |   RP: %d   |   Status: %s", payload.Coins or 0, payload.RP or 1000, qStatus)
	if payload.Extra then
		self:ShowToast(payload.Extra)
	end
	if self.GarageModal.Visible then
		self:_refreshGarageList()
	end
end

function HUDController:SetInRace(inRace)
	self.LobbyBar.Visible = not inRace
	self.RaceHUD.Visible = inRace
	self.ItemSlot.Visible = inRace
	if inRace then
		self.GarageModal.Visible = false
		self.SettingsModal.Visible = false
		self.ResultsModal.Visible = false
		self.WaitPrompt.Visible = false
		self.ModalOpen = false
	else
		self.CountdownBanner.Visible = false
	end
end

function HUDController:UpdateRaceTelemetry(s)
	local mins = math.floor((s.Elapsed or 0) / 60)
	local secs = math.floor((s.Elapsed or 0) % 60)
	self.RaceTop.Text = string.format("POS %d/%d  |  LAP %d/%d  |  %02d:%02d", s.Rank or 1, s.TotalRacers or 1, s.Lap or 1, s.TotalLaps or 2, mins, secs)

	local charge = math.clamp(s.Charge or 0, 0, 1)
	self.DriftBar.Size = UDim2.fromScale(if s.Boosting then 1 else charge, 1)
	if s.Boosting then
		self.DriftBar.BackgroundColor3 = ORANGE
	elseif charge >= 1 then
		self.DriftBar.BackgroundColor3 = GREEN
	else
		self.DriftBar.BackgroundColor3 = CYAN
	end

	local status = if s.Spinout then "SELIP!" elseif s.Boosting then "BOOST!" elseif charge >= 1 then "LEPAS DRIFT!" elseif s.Shield then "PERISAI AKTIF" else "SIAP"
	self.RaceSub.Text = string.format("%d st/s  |  %s  |  W/S A/D Shift E R", s.Speed or 0, status)

	if s.Item then
		local itemDef = GameConfig.Items[s.Item]
		self.ItemLabel.Text = "ITEM [E]\n" .. (if itemDef then itemDef.Name else s.Item)
		self.ItemLabel.TextColor3 = if itemDef then itemDef.Color else ORANGE
	else
		self.ItemLabel.Text = "ITEM [E]\nKosong"
		self.ItemLabel.TextColor3 = Color3.fromRGB(140, 158, 178)
	end

	if s.Phase == "Countdown" then
		self.CountdownBanner.Visible = true
		if s.Countdown > 0 then
			self.CountdownBanner.Text = tostring(s.Countdown) .. "\nSIAP START BOOST (SPACE)"
			self.CountdownBanner.TextColor3 = ORANGE
		else
			self.CountdownBanner.Text = "GO!!"
			self.CountdownBanner.TextColor3 = GREEN
		end
	elseif s.Phase == "Racing" and (s.Elapsed or 0) < 1.2 then
		self.CountdownBanner.Visible = true
		self.CountdownBanner.Text = if s.StartBoostHit then "PERFECT START BOOST!!" else "GO!!"
		self.CountdownBanner.TextColor3 = if s.StartBoostHit then CYAN else GREEN
	else
		self.CountdownBanner.Visible = false
	end
end

function HUDController:ShowResults(payload)
	self.ResultsTitle.Text = "HASIL BALAPAN (" .. tostring(payload.Mode or "Race") .. ")"
	local lines = {}
	for _, r in ipairs(payload.Results or {}) do
		local timeStr = if r.DNF then "DNF" else string.format("%.2fs", r.Time or 0)
		local rewardStr = if (r.Coins or 0) > 0 then string.format(" +%d Koin", r.Coins) else ""
		local rpStr = if (r.RPDelta or 0) ~= 0 then string.format(" +%d RP", r.RPDelta) else ""
		table.insert(lines, string.format("#%d  %-18s  %s%s%s", r.Rank, r.Name, timeStr, rewardStr, rpStr))
	end
	self.ResultsBody.Text = table.concat(lines, "\n")
	self.ResultsModal.Visible = true
	self.ModalOpen = true
end

return HUDController
