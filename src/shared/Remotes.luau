-- Central RemoteEvent registry shared between Server and Client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	"ChairControl",
	"ChairState",
	"ImpactEffect",
	"LobbyAction",
	"LobbyState",
}

local Remotes = {}

function Remotes.Get()
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		if RunService:IsServer() then
			folder = Instance.new("Folder")
			folder.Name = "Remotes"
			folder.Parent = ReplicatedStorage
		else
			folder = ReplicatedStorage:WaitForChild("Remotes", 15)
		end
	end

	local map = {}
	for _, name in ipairs(NAMES) do
		local remote = folder:FindFirstChild(name)
		if not remote then
			if RunService:IsServer() then
				remote = Instance.new("RemoteEvent")
				remote.Name = name
				remote.Parent = folder
			else
				remote = folder:WaitForChild(name, 15)
			end
		end
		map[name] = remote
	end
	return map
end

return Remotes
