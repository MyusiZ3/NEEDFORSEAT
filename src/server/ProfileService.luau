-- Player profile persistence (Coins, RP, Cosmetics, PaidMatches dedup)
-- with graceful Studio fallback when DataStore API is unavailable.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local ProfileService = {}
local profiles = {}
local store = nil

do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore("NEEDFORSEAT_Profile_v1")
	end)
	if ok then
		store = result
	end
end

local function defaultProfile()
	return {
		Version = 1,
		Coins = 0,
		RP = 1000,
		OwnedColors = { OfficeCyan = true },
		OwnedBodies = { StarterOffice = true },
		OwnedEffects = { DefaultSparks = true },
		EquippedColor = "OfficeCyan",
		EquippedBody = "StarterOffice",
		EquippedEffect = "DefaultSparks",
		PaidMatches = {},
	}
end

function ProfileService.Load(player)
	local data = defaultProfile()
	if store then
		local ok, saved = pcall(function()
			return store:GetAsync("u_" .. player.UserId)
		end)
		if ok and type(saved) == "table" then
			for k, v in pairs(saved) do
				data[k] = v
			end
		end
	end
	profiles[player.UserId] = data
	return data
end

function ProfileService.Get(player)
	return profiles[player.UserId] or ProfileService.Load(player)
end

function ProfileService.Save(player)
	local data = profiles[player.UserId]
	if not data or not store then return end
	pcall(function()
		store:SetAsync("u_" .. player.UserId, data)
	end)
end

function ProfileService.Unload(player)
	ProfileService.Save(player)
	profiles[player.UserId] = nil
end

function ProfileService.AwardMatch(player, matchId, coins, rpDelta)
	local data = ProfileService.Get(player)
	if data.PaidMatches[matchId] then
		return false
	end
	data.PaidMatches[matchId] = true
	data.Coins += math.max(0, coins or 0)
	if rpDelta and rpDelta ~= 0 then
		data.RP = math.max(0, data.RP + rpDelta)
	end
	ProfileService.Save(player)
	return true
end

local function findItem(list, id)
	for _, entry in ipairs(list) do
		if entry.Id == id then return entry end
	end
	return nil
end

function ProfileService.BuyCosmetic(player, category, id)
	local data = ProfileService.Get(player)
	local catalog, ownedKey, equipKey
	if category == "Colors" then
		catalog, ownedKey, equipKey = GameConfig.Catalog.Colors, "OwnedColors", "EquippedColor"
	elseif category == "Bodies" then
		catalog, ownedKey, equipKey = GameConfig.Catalog.Bodies, "OwnedBodies", "EquippedBody"
	elseif category == "Effects" then
		catalog, ownedKey, equipKey = GameConfig.Catalog.Effects, "OwnedEffects", "EquippedEffect"
	else
		return false, "Kategori tidak valid"
	end

	local item = findItem(catalog, id)
	if not item then return false, "Item tidak ditemukan" end
	if data[ownedKey][id] then
		data[equipKey] = id
		return true, "Sudah dimiliki, dipasang"
	end
	if data.Coins < item.Price then
		return false, "Koin tidak cukup"
	end

	data.Coins -= item.Price
	data[ownedKey][id] = true
	data[equipKey] = id
	ProfileService.Save(player)
	return true, "Berhasil dibeli"
end

function ProfileService.EquipCosmetic(player, category, id)
	local data = ProfileService.Get(player)
	local ownedKey, equipKey
	if category == "Colors" then
		ownedKey, equipKey = "OwnedColors", "EquippedColor"
	elseif category == "Bodies" then
		ownedKey, equipKey = "OwnedBodies", "EquippedBody"
	elseif category == "Effects" then
		ownedKey, equipKey = "OwnedEffects", "EquippedEffect"
	else
		return false
	end
	if not data[ownedKey][id] then return false end
	data[equipKey] = id
	ProfileService.Save(player)
	return true
end

function ProfileService.GetColorValue(colorId)
	local entry = findItem(GameConfig.Catalog.Colors, colorId)
	return if entry then entry.Color else Color3.fromRGB(69, 199, 209)
end

return ProfileService
