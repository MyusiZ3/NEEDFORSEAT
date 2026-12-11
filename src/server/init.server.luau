-- NEEDFORSEAT server bootstrap.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes")).Get()
local MapBuilder = require(script.MapBuilder)
local ProfileService = require(script.ProfileService)
local ChairPhysics = require(script.ChairPhysics)
local RaceManager = require(script.RaceManager)

-- Build Lobby + Open Office blockout track & destructible props
local worldRefs = MapBuilder.Build()
local physics = ChairPhysics.new(Remotes, worldRefs)
local raceManager = RaceManager.new(Remotes, worldRefs, physics)

local function onPlayerAdded(player)
	ProfileService.Load(player)
	task.defer(function()
		raceManager:SendProfile(player)
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(function(player)
	raceManager:OnPlayerRemoving(player)
end)

for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end
