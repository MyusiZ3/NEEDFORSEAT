-- Shared game rules, Open Office blueprint coordinates, modes, items, and garage catalog.
local GameConfig = {}

GameConfig.Race = {
	TotalLaps = 2,
	MaxRacers = 8,
	CountdownSeconds = 3,
	StartBoostWindowStart = 0.25, -- seconds before GO
	StartBoostWindowEnd = 0.35,   -- seconds after GO
	FinishGraceSeconds = 30,
	MaxRoundSeconds = 240,
	ResultsSeconds = 10,
	RankedWaitPromptSeconds = 45,
	FriendsReadyWindowSeconds = 30,
}

-- Open Office Blueprint v0.1 (studs, Y = 0 is track floor surface)
GameConfig.Track = {
	FloorCenter = Vector3.new(110, -1, 88),
	FloorSize = Vector3.new(220, 2, 176),
	LobbyOrigin = Vector3.new(-70, 0, 88),

	-- 2 rows x 4 slots facing +X
	GridSlots = {
		{ pos = Vector3.new(63, 1.2, 141), dir = Vector3.xAxis },
		{ pos = Vector3.new(63, 1.2, 146), dir = Vector3.xAxis },
		{ pos = Vector3.new(63, 1.2, 151), dir = Vector3.xAxis },
		{ pos = Vector3.new(63, 1.2, 156), dir = Vector3.xAxis },
		{ pos = Vector3.new(54, 1.2, 141), dir = Vector3.xAxis },
		{ pos = Vector3.new(54, 1.2, 146), dir = Vector3.xAxis },
		{ pos = Vector3.new(54, 1.2, 151), dir = Vector3.xAxis },
		{ pos = Vector3.new(54, 1.2, 156), dir = Vector3.xAxis },
	},

	-- Sequential gates: CP1 -> CP2 -> CP3 -> Finish (index 4)
	Checkpoints = {
		[1] = {
			name = "CP1",
			pos = Vector3.new(188, 4, 120),
			size = Vector3.new(26, 12, 5),
			dir = -Vector3.zAxis,
			resets = {
				Vector3.new(184, 1.2, 114),
				Vector3.new(188, 1.2, 114),
				Vector3.new(192, 1.2, 114),
			},
		},
		[2] = {
			name = "CP2",
			pos = Vector3.new(140, 5, 40),
			size = Vector3.new(5, 14, 26),
			dir = -Vector3.xAxis,
			resets = {
				Vector3.new(134, 1.2, 36),
				Vector3.new(134, 1.2, 40),
				Vector3.new(134, 1.2, 44),
			},
		},
		[3] = {
			name = "CP3",
			pos = Vector3.new(32, 4, 124),
			size = Vector3.new(26, 12, 5),
			dir = Vector3.zAxis,
			resets = {
				Vector3.new(28, 1.2, 130),
				Vector3.new(32, 1.2, 130),
				Vector3.new(36, 1.2, 130),
			},
		},
		[4] = {
			name = "FinishLine",
			pos = Vector3.new(72, 4, 148),
			size = Vector3.new(5, 12, 28),
			dir = Vector3.xAxis,
			resets = {
				Vector3.new(63, 1.2, 144),
				Vector3.new(63, 1.2, 148),
				Vector3.new(63, 1.2, 152),
			},
		},
	},

	-- Waypoints for Bot AI (outer loop & optional shortcut)
	Waypoints = {
		Vector3.new(160, 0, 148),
		Vector3.new(188, 0, 142),
		Vector3.new(188, 0, 110),
		Vector3.new(188, 0, 46),
		Vector3.new(166, 0, 40),
		Vector3.new(136, 0, 40),
		Vector3.new(95, 0, 40),
		Vector3.new(36, 0, 44),
		Vector3.new(32, 0, 95),
		Vector3.new(32, 0, 134),
		Vector3.new(44, 0, 148),
		Vector3.new(80, 0, 148),
	},
	ShortcutWaypoints = {
		Vector3.new(118, 0, 44),
		Vector3.new(70, 0, 75),
		Vector3.new(34, 0, 108),
	},
}

GameConfig.Rewards = {
	Ranked = { FinishCoins = 20, WinBonus = 10, UseRP = true },
	Casual = { FinishCoins = 10, WinBonus = 0, UseRP = false },
	Friends = { FinishCoins = 15, WinBonus = 0, UseRP = false },
	Practice = { FinishCoins = 0, WinBonus = 0, UseRP = false },
}

GameConfig.Items = {
	Espresso = {
		Id = "Espresso",
		Name = "Espresso",
		Description = "Dorongan kecepatan instan",
		Color = Color3.fromRGB(255, 174, 52),
	},
	KopiTumpah = {
		Id = "KopiTumpah",
		Name = "Kopi Tumpah",
		Description = "Tinggalkan genangan licin di belakang",
		Color = Color3.fromRGB(122, 74, 42),
	},
	TutupGalon = {
		Id = "TutupGalon",
		Name = "Tutup Galon",
		Description = "Perisai tahan 1 kali selip",
		Color = Color3.fromRGB(72, 206, 255),
	},
}

GameConfig.ItemList = { "Espresso", "KopiTumpah", "TutupGalon" }

GameConfig.Catalog = {
	Colors = {
		{ Id = "OfficeCyan", Name = "Office Cyan", Price = 0, Color = Color3.fromRGB(69, 199, 209) },
		{ Id = "CrimsonRed", Name = "Merah Lembur", Price = 40, Color = Color3.fromRGB(228, 72, 72) },
		{ Id = "NeonMint", Name = "Mint Pantry", Price = 40, Color = Color3.fromRGB(76, 230, 152) },
		{ Id = "ExecutiveGold", Name = "Emas Bos", Price = 40, Color = Color3.fromRGB(244, 198, 68) },
	},
	Bodies = {
		{ Id = "StarterOffice", Name = "Kursi Staf", Price = 0 },
		{ Id = "GamingWarnet", Name = "Kursi Gaming Warnet", Price = 120 },
		{ Id = "BossLeather", Name = "Kursi Direktur", Price = 120 },
	},
	Effects = {
		{ Id = "DefaultSparks", Name = "Percikan Standar", Price = 0 },
		{ Id = "PaperScatter", Name = "Kertas Berhamburan", Price = 200 },
	},
}

return table.freeze(GameConfig)
