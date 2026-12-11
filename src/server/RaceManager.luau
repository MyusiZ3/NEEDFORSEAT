-- Manages Lobby queues (Solo Random Ranked/Casual, Friends Race, Solo Practice),
-- Open Office 2-lap races, Start Boost, sequential checkpoints, rankings, results & rewards.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ChairTuning = require(ReplicatedStorage.Shared.ChairTuning)
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local ChairFactory = require(script.Parent.ChairFactory)
local ProfileService = require(script.Parent.ProfileService)

local RaceManager = {}
RaceManager.__index = RaceManager

local BOT_NAMES = {
	"[BOT] Budi", "[BOT] Siti", "[BOT] Agus", "[BOT] Rina",
	"[BOT] Dedi", "[BOT] Sari", "[BOT] Eko",
}
local BOT_COLORS = {
	Color3.fromRGB(232, 92, 92),
	Color3.fromRGB(98, 212, 134),
	Color3.fromRGB(244, 198, 68),
	Color3.fromRGB(168, 120, 246),
	Color3.fromRGB(246, 142, 74),
	Color3.fromRGB(92, 178, 244),
	Color3.fromRGB(236, 118, 186),
}

function RaceManager.new(remotes, worldRefs, physics)
	local self = setmetatable({}, RaceManager)
	self.Remotes = remotes
	self.WorldRefs = worldRefs
	self.Physics = physics

	self.ChairFolder = Instance.new("Folder")
	self.ChairFolder.Name = "ActiveChairs"
	self.ChairFolder.Parent = worldRefs.World

	self.State = "Idle" -- Idle | Countdown | Racing | Results
	self.Mode = nil     -- Ranked | Casual | Friends | Practice
	self.MatchId = nil
	self.ActiveRacers = {}     -- list of racer objects
	self.PlayerToRacer = {}    -- [Player] = racer
	self.RankedQueue = {}      -- [Player] = joinTime
	self.FriendsRoom = {}      -- [Player] = { Ready = bool }
	self.FriendsStartAt = nil
	self.CountdownEnd = 0
	self.GoTime = 0
	self.FinishDeadline = 0
	self.RoundDeadline = 0
	self.ResultsEnd = 0
	self.FinishOrder = {}
	self._lastSync = 0

	self:_bindRemotes()
	self:_bindLobbyPads()

	RunService.Heartbeat:Connect(function()
		self:_tick()
	end)

	return self
end

function RaceManager:SendProfile(player, extra)
	local p = ProfileService.Get(player)
	local payload = {
		Type = "Profile",
		Coins = p.Coins,
		RP = p.RP,
		OwnedColors = p.OwnedColors,
		OwnedBodies = p.OwnedBodies,
		OwnedEffects = p.OwnedEffects,
		EquippedColor = p.EquippedColor,
		EquippedBody = p.EquippedBody,
		EquippedEffect = p.EquippedEffect,
		QueueMode = if self.RankedQueue[player] then "Ranked" elseif self.FriendsRoom[player] then "Friends" else nil,
		QueueElapsed = if self.RankedQueue[player] then math.floor(os.clock() - self.RankedQueue[player]) else 0,
		RaceState = self.State,
		Extra = extra,
	}
	self.Remotes.LobbyState:FireClient(player, payload)
end

function RaceManager:_bindLobbyPads()
	local debounce = {}
	for zoneId, pad in pairs(self.WorldRefs.Pads) do
		pad.Touched:Connect(function(hit)
			local char = hit and hit.Parent
			local player = char and Players:GetPlayerFromCharacter(char)
			if not player then return end
			if self.PlayerToRacer[player] then return end
			local now = os.clock()
			if debounce[player] and now - debounce[player] < 2.0 then return end
			debounce[player] = now

			if zoneId == "SoloRandom" then
				self:JoinRankedQueue(player)
			elseif zoneId == "FriendsRace" then
				self:JoinFriendsRoom(player)
			elseif zoneId == "SoloPractice" then
				self:StartRace("Practice", { player }, false)
			end
		end)
	end
end

function RaceManager:_bindRemotes()
	self.Remotes.ChairControl.OnServerEvent:Connect(function(player, action, a, b, c)
		local racer = self.PlayerToRacer[player]
		if not racer then return end

		if action == "ClientBoost" then
			-- Client triggered a drift-release boost; track briefly so server allows glass/metal boost smash
			racer.BoostTime = math.max(racer.BoostTime, ChairTuning.BoostSeconds)
		elseif action == "Jump" then
			-- Also allow Space to trigger Start Boost during Countdown!
			if self.State == "Countdown" then
				self:_tryStartBoost(racer)
			else
				self.Physics:JumpRacer(racer)
			end
		elseif action == "StartBoost" then
			self:_tryStartBoost(racer)
		elseif action == "UseItem" then
			self.Physics:UseItem(racer)
		elseif action == "Reset" then
			if self.State == "Racing" then
				local cpIdx = math.clamp(racer.LastCheckpoint or 4, 1, 4)
				local cp = GameConfig.Track.Checkpoints[cpIdx]
				local resetPos = cp.resets[((racer.SlotIndex - 1) % #cp.resets) + 1]
				self.Physics:ResetRacerTo(racer, resetPos, cp.dir)
			end
		end
	end)

	self.Remotes.LobbyAction.OnServerEvent:Connect(function(player, action, arg1, arg2)
		if action == "QueueRanked" then
			self:JoinRankedQueue(player)
		elseif action == "StartCasual" then
			self.RankedQueue[player] = nil
			self:StartRace("Casual", { player }, true)
		elseif action == "JoinFriends" then
			self:JoinFriendsRoom(player)
		elseif action == "FriendsReady" then
			if self.FriendsRoom[player] then
				self.FriendsRoom[player].Ready = true
				self:_checkFriendsStart()
				self:SendProfile(player, "Siap!")
			end
		elseif action == "StartPractice" then
			self.RankedQueue[player] = nil
			self.FriendsRoom[player] = nil
			self:StartRace("Practice", { player }, false)
		elseif action == "CancelQueue" then
			self.RankedQueue[player] = nil
			self.FriendsRoom[player] = nil
			self:SendProfile(player, "Antrean dibatalkan")
		elseif action == "ReturnToLobby" then
			self:ReturnPlayerToLobby(player)
		elseif action == "Rematch" then
			local prevMode = self.Mode or "Casual"
			self:ReturnPlayerToLobby(player)
			if prevMode == "Casual" then
				self:StartRace("Casual", { player }, true)
			elseif prevMode == "Practice" then
				self:StartRace("Practice", { player }, false)
			else
				self:JoinRankedQueue(player)
			end
		elseif action == "BuyCosmetic" then
			local _, msg = ProfileService.BuyCosmetic(player, arg1, arg2)
			self:SendProfile(player, msg)
		elseif action == "EquipCosmetic" then
			ProfileService.EquipCosmetic(player, arg1, arg2)
			self:SendProfile(player, "Kosmetik dipasang")
		elseif action == "RequestProfile" then
			self:SendProfile(player)
		end
	end)
end

function RaceManager:JoinRankedQueue(player)
	if self.PlayerToRacer[player] then return end
	self.FriendsRoom[player] = nil
	self.RankedQueue[player] = os.clock()
	self:SendProfile(player, "Mencari lawan Ranked...")
end

function RaceManager:JoinFriendsRoom(player)
	if self.PlayerToRacer[player] then return end
	self.RankedQueue[player] = nil
	self.FriendsRoom[player] = { Ready = false }
	local count = 0
	for _ in pairs(self.FriendsRoom) do count += 1 end
	if count >= 2 and not self.FriendsStartAt then
		self.FriendsStartAt = os.clock() + GameConfig.Race.FriendsReadyWindowSeconds
	end
	self:SendProfile(player, string.format("Masuk Friends Race (%d pemain)", count))
end

function RaceManager:_checkFriendsStart()
	if self.State ~= "Idle" then return end
	local list = {}
	local allReady = true
	for plr, info in pairs(self.FriendsRoom) do
		if plr.Parent then
			table.insert(list, plr)
			if not info.Ready then allReady = false end
		end
	end
	if #list >= 2 and (allReady or (self.FriendsStartAt and os.clock() >= self.FriendsStartAt)) then
		table.clear(self.FriendsRoom)
		self.FriendsStartAt = nil
		self:StartRace("Friends", list, false)
	end
end

function RaceManager:StartRace(mode, humanPlayers, fillWithBots)
	if self.State ~= "Idle" then
		for _, p in ipairs(humanPlayers) do
			self:SendProfile(p, "Balapan lain sedang berjalan, tunggu sebentar...")
		end
		return
	end

	self:_clearChairs()
	self.Mode = mode
	self.MatchId = HttpService:GenerateGUID(false)
	self.State = "Countdown"
	self.FinishOrder = {}
	self.CountdownEnd = os.clock() + GameConfig.Race.CountdownSeconds
	self.GoTime = self.CountdownEnd
	self.RoundDeadline = self.GoTime + GameConfig.Race.MaxRoundSeconds
	self.FinishDeadline = self.RoundDeadline

	local slotIdx = 1
	for _, player in ipairs(humanPlayers) do
		if slotIdx > GameConfig.Race.MaxRacers then break end
		self.RankedQueue[player] = nil
		self.FriendsRoom[player] = nil
		local slot = GameConfig.Track.GridSlots[slotIdx]
		local cf = CFrame.lookAt(slot.pos, slot.pos + slot.dir)
		local profile = ProfileService.Get(player)

		local chair = ChairFactory.Create(self.ChairFolder, "Chair_" .. player.Name, cf, {
			SeatColor = ProfileService.GetColorValue(profile.EquippedColor),
			BodyStyle = profile.EquippedBody,
			DriftEffect = profile.EquippedEffect,
			DisplayName = player.DisplayName,
			IsBot = false,
			OwnerPlayer = player,
		})

		local racer = self.Physics:RegisterRacer({
			Id = "u_" .. player.UserId,
			DisplayName = player.DisplayName,
			Player = player,
			IsBot = false,
			SlotIndex = slotIdx,
			Chair = chair,
			SpawnCF = cf,
			Locked = true,
			Lap = 1,
			NextCheckpoint = 1,
			LastCheckpoint = 4,
			Finished = false,
			DNF = false,
			FinishTime = nil,
			StartBoostUsed = false,
			StartBoostHit = false,
		})
		table.insert(self.ActiveRacers, racer)
		self.PlayerToRacer[player] = racer

		-- Seat player automatically
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hum and hrp then
			hrp.CFrame = cf * CFrame.new(0, 2.5, 0)
			task.defer(function()
				if hum and hum.Parent and chair.Seat and chair.Seat.Parent then
					chair.Seat:Sit(hum)
				end
			end)
		end

		slotIdx += 1
	end

	-- Fill remaining slots up to 8 with BOTs in Casual mode
	if fillWithBots then
		local tiers = { "Normal", "Normal", "Normal", "Noob", "Noob", "Expert", "Normal" }
		local botIdx = 1
		while slotIdx <= GameConfig.Race.MaxRacers do
			local slot = GameConfig.Track.GridSlots[slotIdx]
			local cf = CFrame.lookAt(slot.pos, slot.pos + slot.dir)
			local botName = BOT_NAMES[((botIdx - 1) % #BOT_NAMES) + 1]
			local botTier = tiers[((botIdx - 1) % #tiers) + 1]
			local chair = ChairFactory.Create(self.ChairFolder, "BotChair_" .. botIdx, cf, {
				SeatColor = BOT_COLORS[((botIdx - 1) % #BOT_COLORS) + 1],
				BodyStyle = if botTier == "Expert" then "GamingWarnet" else "StarterOffice",
				DriftEffect = "DefaultSparks",
				DisplayName = botName,
				IsBot = true,
			})
			local racer = self.Physics:RegisterRacer({
				Id = "bot_" .. botIdx,
				DisplayName = botName,
				Player = nil,
				IsBot = true,
				BotTier = botTier,
				SlotIndex = slotIdx,
				Chair = chair,
				SpawnCF = cf,
				Locked = true,
				Lap = 1,
				NextCheckpoint = 1,
				LastCheckpoint = 4,
				Finished = false,
				DNF = false,
				FinishTime = nil,
			})
			table.insert(self.ActiveRacers, racer)
			slotIdx += 1
			botIdx += 1
		end
	end

	for _, r in ipairs(self.ActiveRacers) do
		if r.Player then
			self.Remotes.LobbyState:FireClient(r.Player, {
				Type = "RaceStarted",
				Mode = mode,
				ChairModel = r.Chair.Model,
				Seat = r.Chair.Seat,
				TotalLaps = GameConfig.Race.TotalLaps,
			})
		end
	end
end

function RaceManager:_tryStartBoost(racer)
	if racer.StartBoostUsed then return end
	racer.StartBoostUsed = true
	local now = os.clock()
	local delta = now - self.GoTime -- negative before GO, positive after GO
	if delta >= -GameConfig.Race.StartBoostWindowStart and delta <= GameConfig.Race.StartBoostWindowEnd then
		racer.StartBoostHit = true
		if self.State == "Racing" then
			self.Physics:ApplyBoost(racer, ChairTuning.StartBoostSpeed, ChairTuning.StartBoostSeconds, 16)
		end
	end
end

function RaceManager:_clearChairs()
	for _, racer in ipairs(self.ActiveRacers) do
		self.Physics:UnregisterRacer(racer)
		if racer.Chair and racer.Chair.Model then
			racer.Chair.Model:Destroy()
		end
	end
	table.clear(self.ActiveRacers)
	table.clear(self.PlayerToRacer)
end

function RaceManager:ReturnPlayerToLobby(player)
	local racer = self.PlayerToRacer[player]
	if racer then
		self.PlayerToRacer[player] = nil
		racer.DNF = true
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hum then hum.Sit = false end
		if hrp then
			local lo = GameConfig.Track.LobbyOrigin
			hrp.CFrame = CFrame.new(lo.X - 18, 4, lo.Z)
		end
	end

	-- If no human players remain in the race, close session cleanly
	local humansLeft = 0
	for _, r in ipairs(self.ActiveRacers) do
		if r.Player and self.PlayerToRacer[r.Player] == r then
			humansLeft += 1
		end
	end
	if humansLeft == 0 and self.State ~= "Idle" then
		self:_clearChairs()
		self.State = "Idle"
		self.Mode = nil
	end

	self.Remotes.LobbyState:FireClient(player, { Type = "ReturnedToLobby" })
	self:SendProfile(player)
end

function RaceManager:OnPlayerRemoving(player)
	self.RankedQueue[player] = nil
	self.FriendsRoom[player] = nil
	if self.PlayerToRacer[player] then
		self:ReturnPlayerToLobby(player)
	end
	ProfileService.Unload(player)
end

function RaceManager:_computeStandings()
	local list = {}
	for _, r in ipairs(self.ActiveRacers) do
		table.insert(list, r)
	end
	table.sort(list, function(a, b)
		if a.Finished ~= b.Finished then return a.Finished end
		if a.Finished and b.Finished then return (a.FinishTime or 9999) < (b.FinishTime or 9999) end
		if a.Lap ~= b.Lap then return a.Lap > b.Lap end
		local aProgress = if a.NextCheckpoint == 4 then 4 else a.NextCheckpoint
		local bProgress = if b.NextCheckpoint == 4 then 4 else b.NextCheckpoint
		if aProgress ~= bProgress then return aProgress > bProgress end
		local cp = GameConfig.Track.Checkpoints[a.NextCheckpoint]
		local aDist = (a.Chair.Root.Position - cp.pos).Magnitude
		local bDist = (b.Chair.Root.Position - cp.pos).Magnitude
		return aDist < bDist
	end)
	for rank, r in ipairs(list) do
		r.Rank = rank
	end
	return list
end

function RaceManager:_finishRace()
	if self.State == "Results" then return end
	self.State = "Results"
	self.ResultsEnd = os.clock() + GameConfig.Race.ResultsSeconds

	local standings = self:_computeStandings()
	local rewardRule = GameConfig.Rewards[self.Mode] or GameConfig.Rewards.Practice
	local resultsPayload = {}

	for rank, r in ipairs(standings) do
		if not r.Finished then
			r.DNF = true
		end
		r.Locked = true
		if r.Player and r.Player.Parent then
			self.Remotes.ChairControl:FireClient(r.Player, "SetLocked", true)
		end

		local coins = 0
		local rpDelta = 0
		if r.Player and not r.IsBot and r.Finished and not r.DNF then
			coins = rewardRule.FinishCoins + (if rank == 1 then rewardRule.WinBonus else 0)
			if rewardRule.UseRP then
				rpDelta = if rank == 1 then 25 elseif rank <= 3 then 12 else 4
			end
			ProfileService.AwardMatch(r.Player, self.MatchId, coins, rpDelta)
		end

		table.insert(resultsPayload, {
			Rank = rank,
			Name = r.DisplayName,
			IsBot = r.IsBot,
			Finished = r.Finished,
			DNF = r.DNF,
			Time = r.FinishTime,
			Coins = coins,
			RPDelta = rpDelta,
		})
	end

	for _, r in ipairs(self.ActiveRacers) do
		if r.Player and r.Player.Parent then
			self.Remotes.LobbyState:FireClient(r.Player, {
				Type = "RaceResults",
				Mode = self.Mode,
				Results = resultsPayload,
			})
			self:SendProfile(r.Player)
		end
	end
end

function RaceManager:_checkCheckpoints(racer)
	if racer.Finished or racer.DNF then return end
	local cpIdx = racer.NextCheckpoint
	local cp = GameConfig.Track.Checkpoints[cpIdx]
	local root = racer.Chair.Root
	local rel = root.Position - cp.pos
	local half = cp.size * 0.5 + Vector3.new(2, 4, 2)

	if math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z then
		-- Verify forward crossing direction (prevents reverse crossing)
		local vel = root.AssemblyLinearVelocity
		local flatDir = if vel.Magnitude > 2 then Vector3.new(vel.X, 0, vel.Z).Unit else racer.Heading
		if flatDir:Dot(cp.dir) < 0.15 then return end

		racer.LastCheckpoint = cpIdx
		if cpIdx == 4 then
			-- Crossed Finish Line after completing CP1 -> CP2 -> CP3
			if racer.Lap >= GameConfig.Race.TotalLaps then
				racer.Finished = true
				racer.FinishTime = os.clock() - self.GoTime
				table.insert(self.FinishOrder, racer)
				if #self.FinishOrder == 1 then
					self.FinishDeadline = math.min(self.RoundDeadline, os.clock() + GameConfig.Race.FinishGraceSeconds)
				end
			else
				racer.Lap += 1
				racer.NextCheckpoint = 1
			end
		else
			racer.NextCheckpoint = cpIdx + 1
		end
	end
end

function RaceManager:_tick()
	local now = os.clock()

	-- 1. Lobby queue checks when Idle
	if self.State == "Idle" then
		local rankedList = {}
		for plr, joinedAt in pairs(self.RankedQueue) do
			if plr.Parent then
				table.insert(rankedList, { player = plr, joinedAt = joinedAt })
			else
				self.RankedQueue[plr] = nil
			end
		end
		if #rankedList >= 2 then
			local humans = {}
			for i = 1, math.min(#rankedList, GameConfig.Race.MaxRacers) do
				table.insert(humans, rankedList[i].player)
			end
			self:StartRace("Ranked", humans, false)
		elseif #rankedList == 1 then
			local entry = rankedList[1]
			if now - entry.joinedAt >= GameConfig.Race.RankedWaitPromptSeconds and not entry.prompted then
				entry.prompted = true
				self.Remotes.LobbyState:FireClient(entry.player, { Type = "RankedWaitPrompt" })
			end
		end
		self:_checkFriendsStart()
		return
	end

	-- 2. Countdown -> Racing
	if self.State == "Countdown" then
		if now >= self.CountdownEnd then
			self.State = "Racing"
			for _, r in ipairs(self.ActiveRacers) do
				r.Locked = false
				if r.Player then
					if r.Chair.Root:CanSetNetworkOwnership() then
						r.Chair.Root:SetNetworkOwner(r.Player)
					end
					self.Remotes.ChairControl:FireClient(r.Player, "SetLocked", false)
				end
				if r.StartBoostHit then
					self.Physics:ApplyBoost(r, ChairTuning.StartBoostSpeed, ChairTuning.StartBoostSeconds, 16)
				end
			end
		end
	end

	-- 3. Racing checkpoint checks & end conditions
	if self.State == "Racing" then
		local allDone = true
		for _, r in ipairs(self.ActiveRacers) do
			self:_checkCheckpoints(r)
			if not r.Finished and not r.DNF then
				allDone = false
			end
		end

		if allDone or now >= self.FinishDeadline or now >= self.RoundDeadline then
			self:_finishRace()
		end
	end

	-- 4. Results auto-return
	if self.State == "Results" and now >= self.ResultsEnd then
		local humans = {}
		for _, r in ipairs(self.ActiveRacers) do
			if r.Player and r.Player.Parent then
				table.insert(humans, r.Player)
			end
		end
		self:_clearChairs()
		self.State = "Idle"
		self.Mode = nil
		for _, p in ipairs(humans) do
			self:ReturnPlayerToLobby(p)
		end
		return
	end

	-- 5. Throttled HUD telemetry sync (15 Hz)
	if now - self._lastSync >= 0.066 then
		self._lastSync = now
		local standings = self:_computeStandings()
		local totalRacers = #standings
		local countdownLeft = math.max(0, math.ceil(self.CountdownEnd - now))
		local raceElapsed = if self.State == "Racing" then math.max(0, now - self.GoTime) else 0

		for _, r in ipairs(self.ActiveRacers) do
			if r.Player and r.Player.Parent then
				local vel = r.Chair.Root.AssemblyLinearVelocity
				local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
				self.Remotes.ChairState:FireClient(r.Player, {
					Phase = self.State,
					Mode = self.Mode,
					Countdown = countdownLeft,
					Elapsed = raceElapsed,
					Speed = math.floor(speed + 0.5),
					Charge = r.Charge,
					Boosting = r.BoostTime > 0,
					Spinout = r.SpinoutTime > 0,
					Shield = r.ShieldTime > 0,
					Item = r.Item,
					StartBoostHit = r.StartBoostHit,
					Lap = r.Lap,
					TotalLaps = GameConfig.Race.TotalLaps,
					NextCP = r.NextCheckpoint,
					Rank = r.Rank or 1,
					TotalRacers = totalRacers,
				})
			end
		end
	end
end

return RaceManager
