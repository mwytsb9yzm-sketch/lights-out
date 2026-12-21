-- Lights Out: Night Shift — configuration.
local Config = {}

Config.GameName = "Lights Out: Night Shift"
Config.DataStore = "LightsOut_v1"
Config.StudioOwnsAllPasses = false

Config.Intermission = 20
Config.RoundTime = 6 * 60
Config.Generators = 6
Config.GridSize = 9 -- maze is GridSize x GridSize cells
Config.CellSize = 24
Config.MonsterGrace = 12 -- seconds before the monster wakes up

Config.WalkSpeed = 15
Config.SprintSpeed = 22
Config.StaminaSeconds = 5
Config.MonsterPatrolSpeed = 11
Config.MonsterChaseSpeed = 19.5

Config.EscapeCoins = 100
Config.GeneratorCoins = 20

Config.GamePasses = {
	VIP = 0,
	BrightFlashlight = 0,
	MarathonLungs = 0, -- extra stamina
	MonsterSense = 0, -- see how close the monster is
}

Config.PassInfo = {
	VIP = { Title = "VIP", Desc = "2x coins, gold flashlight, VIP tag", Price = 249, Color = Color3.fromRGB(255, 205, 70) },
	BrightFlashlight = { Title = "Bright Flashlight", Desc = "Wider, longer beam. Battery lasts 2x", Price = 149, Color = Color3.fromRGB(255, 240, 180) },
	MarathonLungs = { Title = "Marathon Lungs", Desc = "Sprint twice as long", Price = 99, Color = Color3.fromRGB(120, 220, 255) },
	MonsterSense = { Title = "Monster Sense", Desc = "A meter shows how close it is", Price = 199, Color = Color3.fromRGB(255, 80, 90) },
}

Config.Products = {
	SecondChance = 0, -- revive once in the current round
	Batteries = 0, -- full battery now
	CoinsSmall = 0,
	CoinsLarge = 0,
}

Config.ProductInfo = {
	SecondChance = { Title = "Second Chance", Desc = "Revive and keep playing this round", Price = 25, Color = Color3.fromRGB(120, 230, 140) },
	Batteries = { Title = "Fresh Batteries", Desc = "Refill your flashlight", Price = 10, Color = Color3.fromRGB(255, 230, 120) },
	CoinsSmall = { Title = "400 Coins", Desc = "Unlock flashlight colours", Price = 35, Color = Color3.fromRGB(255, 220, 90) },
	CoinsLarge = { Title = "3,000 Coins", Desc = "Best value", Price = 199, Color = Color3.fromRGB(255, 190, 60) },
}

Config.FlashlightColors = {
	{ Name = "Warm White", Cost = 0, Color = Color3.fromRGB(255, 236, 200) },
	{ Name = "Cool Blue", Cost = 150, Color = Color3.fromRGB(170, 210, 255) },
	{ Name = "Toxic Green", Cost = 350, Color = Color3.fromRGB(170, 255, 150) },
	{ Name = "Blood Moon", Cost = 600, Color = Color3.fromRGB(255, 120, 110) },
	{ Name = "Ghost Violet", Cost = 900, Color = Color3.fromRGB(210, 160, 255) },
}

return Config
