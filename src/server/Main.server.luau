-- Lights Out: Night Shift — server. Round-based horror escape.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")

local Server = ServerScriptService.Server
local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local DataService = require(Server.DataService)
local Monetization = require(Server.MonetizationService)
local Rewards = require(Server.RewardsService)
local Launch = require(Server.LaunchService)
local MapKit = require(Server.MapKit)
local LightingKit = require(Server.LightingKit)
local Facility = require(Server.Facility)
local Monster = require(Server.Monster)

-- Night. Very low, cool ambient (never pure black, so shapes still read),
-- thick haze that swallows the flashlight beam, strong bloom on practical lights.
LightingKit.apply({
	ClockTime = 0,
	Brightness = 0.6,
	-- dark but readable: players should always see wall shapes, never pure black
	Ambient = Color3.fromRGB(24, 26, 38),
	OutdoorAmbient = Color3.fromRGB(34, 38, 58),
	EnvironmentDiffuseScale = 0.2,
	EnvironmentSpecularScale = 0.6,
	ExposureCompensation = 0.4,
	ShadowSoftness = 0.1,
	Atmosphere = { Density = 0.42, Offset = 0, Color = Color3.fromRGB(40, 46, 60), Decay = Color3.fromRGB(10, 10, 18), Glare = 0, Haze = 2.6 },
	Bloom = { Intensity = 1.2, Size = 30, Threshold = 1.2 },
	Grade = { Brightness = 0, Contrast = 0.25, Saturation = -0.25, TintColor = Color3.fromRGB(220, 230, 255) },
	Sky = { StarCount = 1500, MoonAngularSize = 14 },
	-- Indoor map: sun/moon shadows are invisible under a roof but still cost a lot.
	GlobalShadows = false,
})

-- Lobby: the one warm, safe-feeling room (contrast makes the facility colder).
local function buildLobby()
	local lobby = MapKit.folder("Lobby", MapKit.root())
	MapKit.part({ Size = Vector3.new(60, 1, 60), Position = Vector3.new(0, -0.5, 0), Color = Color3.fromRGB(120, 80, 60), Material = Enum.Material.WoodPlanks, Parent = lobby })
	MapKit.part({ Size = Vector3.new(60, 1, 60), Position = Vector3.new(0, 16.5, 0), Color = Color3.fromRGB(60, 45, 40), Material = Enum.Material.Wood, Parent = lobby })
	for _, w in { { Vector3.new(0, 8, 30), Vector3.new(60, 16, 1) }, { Vector3.new(0, 8, -30), Vector3.new(60, 16, 1) }, { Vector3.new(30, 8, 0), Vector3.new(1, 16, 60) }, { Vector3.new(-30, 8, 0), Vector3.new(1, 16, 60) } } do
		MapKit.part({ Size = w[2], Position = w[1], Color = Color3.fromRGB(150, 110, 80), Material = Enum.Material.Plaster, Parent = lobby })
	end
	for x = -1, 1 do
		for z = -1, 1 do
			local lamp = MapKit.neon({ Size = Vector3.new(4, 0.5, 4), Position = Vector3.new(x * 18, 16, z * 18), Color = Color3.fromRGB(255, 190, 120), CanCollide = false, Parent = lobby }, 1.4, 30)
			lamp.CastShadow = false
		end
	end
	-- couches
	for i = -1, 1, 2 do
		MapKit.part({ Size = Vector3.new(14, 2.5, 5), Position = Vector3.new(i * 16, 1.25, 18), Color = Color3.fromRGB(140, 40, 50), Material = Enum.Material.Fabric, Parent = lobby })
		MapKit.part({ Size = Vector3.new(14, 4, 1.5), Position = Vector3.new(i * 16, 3.5, 20.5), Color = Color3.fromRGB(120, 30, 40), Material = Enum.Material.Fabric, Parent = lobby })
	end
	local board = MapKit.part({ Size = Vector3.new(24, 9, 1), Position = Vector3.new(0, 8, -29), Color = Color3.fromRGB(20, 20, 25), Parent = lobby })
	local boardLabel = MapKit.sign(board, "Waiting for players...", Color3.fromRGB(255, 210, 150), Enum.NormalId.Back, Enum.Font.Creepster)
	local spawn = MapKit.part({ ClassName = "SpawnLocation", Size = Vector3.new(10, 1, 10), Position = Vector3.new(0, 0.5, 8), Color = Color3.fromRGB(150, 110, 80), Material = Enum.Material.WoodPlanks, Parent = lobby }) :: SpawnLocation
	spawn.Duration = 0
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
	return boardLabel
end
local boardLabel = buildLobby()

-- Status values the client reads
local status = Instance.new("Folder")
status.Name = "RoundStatus"
status.Parent = ReplicatedStorage
local function value(className: string, name: string, initial: any)
	local v = Instance.new(className)
	v.Name = name
	;(v :: any).Value = initial
	v.Parent = status
	return v
end
local stateValue = value("StringValue", "State", "Intermission")
local timeValue = value("IntValue", "TimeLeft", Config.Intermission)
local gensValue = value("IntValue", "GeneratorsOn", 0)

local template = Launch.ExtendTemplate(Rewards.ExtendTemplate(Monetization.ExtendTemplate({
	Coins = 0,
	Escapes = 0,
	Rounds = 0,
	OwnedColors = { ["Warm White"] = true },
	EquippedColor = "Warm White",
	ReviveTokens = 0,
})))
DataService.Init(Config.DataStore, template, { "Coins", "Escapes" })

local toastAll = function(text: string, color: string)
	Net.event("Toast"):FireAllClients(text, color)
end
local caughtRemote = Net.event("Caught")
local batteryRemote = Net.event("RefillBattery")

local function coinMult(player: Player): number
	return Monetization.HasPass(player, "VIP") and 2 or 1
end

local function award(player: Player, amount: number, reason: string)
	local total = amount * coinMult(player)
	DataService.Increment(player, "Coins", total)
	Net.event("Toast"):FireClient(player, reason .. "  +" .. total .. " coins", "gold")
end

-- Round state -----------------------------------------------------------------
local facility = Facility.build(os.time())
local monster: any = nil
local roundActive = false
local participants: { [Player]: boolean } = {}
local lockerOwner: { [Instance]: Player } = {}
local playerLocker: { [Player]: BasePart } = {}

local function setInRound(player: Player, inRound: boolean)
	player:SetAttribute("InRound", inRound)
	if inRound then
		Launch.funnel(player, 3, "Played a round")
	end
end

local function leaveLocker(player: Player)
	local locker = playerLocker[player]
	if not locker then
		return
	end
	playerLocker[player] = nil
	lockerOwner[locker] = nil
	player:SetAttribute("Hiding", false)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = false
		player.Character:PivotTo(locker.CFrame * CFrame.new(0, 0, -3.5))
	end
end

local function hookFacility()
	for _, locker in facility.Lockers do
		local prompt = locker:FindFirstChildOfClass("ProximityPrompt")
		prompt.Triggered:Connect(function(player)
			if playerLocker[player] == locker then
				leaveLocker(player)
				return
			end
			if lockerOwner[locker] or not player:GetAttribute("InRound") or playerLocker[player] then
				return
			end
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root then
				return
			end
			lockerOwner[locker] = player
			playerLocker[player] = locker
			player.Character:PivotTo(locker.CFrame * CFrame.new(0, -0.5, 0))
			root.Anchored = true
			player:SetAttribute("Hiding", true)
		end)
	end

	for _, gen in facility.Generators do
		local body = gen:FindFirstChild("Body") :: BasePart
		local prompt = body:FindFirstChildOfClass("ProximityPrompt")
		prompt.Triggered:Connect(function(player)
			if not roundActive or gen:GetAttribute("On") or not player:GetAttribute("InRound") then
				return
			end
			gen:SetAttribute("On", true)
			prompt.Enabled = false
			local indicator = gen:FindFirstChild("Indicator") :: BasePart
			indicator.Color = Color3.fromRGB(80, 255, 120)
			local l = indicator:FindFirstChildOfClass("PointLight")
			if l then
				l.Color = indicator.Color
				l.Range = 18
			end
			-- the corridor around this generator wakes up
			for _, lamp in facility.Lights do
				local fixture = lamp.Parent :: BasePart
				if (fixture.Position - body.Position).Magnitude < Config.CellSize * 2.3 then
					lamp.Enabled = true
					fixture.Color = lamp.Color
				end
			end
			gensValue.Value += 1
			award(player, Config.GeneratorCoins, "Generator repaired")
			Launch.badge(player, "Generator")
			Launch.funnel(player, 4, "Repaired a generator")
			toastAll("Generator " .. gensValue.Value .. "/" .. #facility.Generators .. " is running", "good")
			if gensValue.Value >= #facility.Generators then
				TweenService:Create(facility.ExitDoor, TweenInfo.new(2.5), { CFrame = facility.ExitDoor.CFrame + Vector3.new(0, 11, 0) }):Play()
				facility.ExitSign.Color = Color3.fromRGB(60, 255, 120)
				local sl = facility.ExitSign:FindFirstChildOfClass("PointLight")
				if sl then
					sl.Color = facility.ExitSign.Color
				end
				toastAll("THE EXIT IS OPEN! RUN!", "gold")
			end
		end)
	end

	facility.EscapeSensor.Touched:Connect(function(hit)
		local player = MapKit.playerFromHit(hit)
		if player and roundActive and player:GetAttribute("InRound") and gensValue.Value >= #facility.Generators then
			setInRound(player, false)
			player:SetAttribute("Escaped", true)
			DataService.Increment(player, "Escapes", 1)
			Launch.badge(player, "Escaped")
			Launch.funnel(player, 5, "Escaped")
			award(player, Config.EscapeCoins, "You escaped!")
		end
	end)
end

local function catch(player: Player)
	if not player:GetAttribute("InRound") then
		return
	end
	leaveLocker(player)
	setInRound(player, false)
	caughtRemote:FireClient(player)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	task.delay(1.2, function()
		if hum then
			hum.Health = 0
		end
	end)
	toastAll(player.DisplayName .. " was caught by Mr. Snuggles", "bad")
end

local function revive(player: Player): boolean
	if not roundActive or not participants[player] or player:GetAttribute("InRound") or player:GetAttribute("Escaped") then
		return false
	end
	setInRound(player, true)
	local character = player.Character
	if not character or not character:FindFirstChildOfClass("Humanoid") or (character:FindFirstChildOfClass("Humanoid") :: Humanoid).Health <= 0 then
		player:LoadCharacter()
		character = player.Character
	end
	if character then
		character:PivotTo(CFrame.new(facility.StartPosition))
	end
	Net.event("Toast"):FireClient(player, "Second chance! Get back out there.", "good")
	return true
end

-- Players ------------------------------------------------------------------------
local function setupPlayer(player: Player)
	player:SetAttribute("InRound", false)
	player:SetAttribute("Hiding", false)
	player.CharacterAdded:Connect(function(character)
		local hum = character:WaitForChild("Humanoid") :: Humanoid
		hum.WalkSpeed = Config.WalkSpeed
		hum.Died:Connect(function()
			leaveLocker(player)
			setInRound(player, false)
		end)
		if Monetization.HasPass(player, "VIP") then
			local head = character:WaitForChild("Head", 5) :: BasePart?
			if head then
				MapKit.billboard(head, "VIP", Color3.fromRGB(255, 205, 70), Vector2.new(3, 1), 2.4)
			end
		end
	end)
end
Players.PlayerAdded:Connect(setupPlayer)
for _, p in Players:GetPlayers() do
	setupPlayer(p)
end
Players.PlayerRemoving:Connect(function(player)
	leaveLocker(player)
	participants[player] = nil
end)

-- Round loop ----------------------------------------------------------------------
local function anyoneLeft(): boolean
	for p in participants do
		if p.Parent and p:GetAttribute("InRound") then
			return true
		end
	end
	return false
end

task.spawn(function()
	hookFacility()
	while true do
		-- Intermission
		stateValue.Value = "Intermission"
		for t = Config.Intermission, 1, -1 do
			timeValue.Value = t
			local count = #Players:GetPlayers()
			boardLabel.Text = count == 0 and "Waiting for players..." or ("Night shift starts in " .. t)
			task.wait(1)
			while #Players:GetPlayers() == 0 do
				task.wait(1)
			end
		end

		-- New facility every round = new maze every time
		if monster then
			monster:Destroy()
		end
		facility = Facility.build(os.time())
		lockerOwner, playerLocker = {}, {}
		hookFacility()
		gensValue.Value = 0
		participants = {}
		roundActive = true
		stateValue.Value = "Playing"
		boardLabel.Text = "Night shift in progress..."
		for _, p in Players:GetPlayers() do
			local character = p.Character
			local hum = character and character:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				participants[p] = true
				p:SetAttribute("Escaped", false)
				setInRound(p, true)
				character:PivotTo(CFrame.new(facility.StartPosition + Vector3.new(math.random(-4, 4), 0, math.random(-4, 4))))
				DataService.Increment(p, "Rounds", 1)
			end
		end
		toastAll("Repair " .. #facility.Generators .. " generators to open the exit. Stay quiet...", "accent")

		local spawned = false
		for t = Config.RoundTime, 1, -1 do
			timeValue.Value = t
			if not spawned and Config.RoundTime - t >= Config.MonsterGrace then
				spawned = true
				monster = Monster.new({
					Spawn = facility.FarPosition,
					Walkable = facility.Walkable,
					IsTarget = function(p)
						return p:GetAttribute("InRound") == true
					end,
					OnCatch = catch,
				})
				toastAll("Something woke up...", "bad")
			end
			if not anyoneLeft() then
				break
			end
			task.wait(1)
		end

		-- Results
		roundActive = false
		stateValue.Value = "Results"
		local escaped = 0
		for p in participants do
			if p.Parent and p:GetAttribute("Escaped") then
				escaped += 1
			end
			leaveLocker(p)
			setInRound(p, false)
		end
		toastAll(escaped > 0 and (escaped .. " player(s) escaped!") or "Nobody escaped tonight...", escaped > 0 and "gold" or "bad")
		if monster then
			monster:Destroy()
			monster = nil
		end
		task.wait(3)
		for p in participants do
			if p.Parent then
				p:LoadCharacter()
			end
		end
		timeValue.Value = 0
		task.wait(2)
	end
end)

-- Shop remotes ---------------------------------------------------------------------
Net.func("BuyColor").OnServerInvoke = function(player, name: string)
	local data = DataService.Get(player)
	if not data then
		return false, "Not ready"
	end
	for _, c in Config.FlashlightColors do
		if c.Name == name then
			if not data.OwnedColors[name] then
				if data.Coins < c.Cost then
					return false, "Not enough coins"
				end
				DataService.Increment(player, "Coins", -c.Cost)
				data.OwnedColors[name] = true
				DataService.Touch(player, "OwnedColors")
			end
			DataService.Set(player, "EquippedColor", name)
			return true, "Equipped " .. name
		end
	end
	return false, "Unknown"
end

Net.func("UseRevive").OnServerInvoke = function(player)
	local data = DataService.Get(player)
	if not data or data.ReviveTokens <= 0 then
		return false, "No revives left"
	end
	if revive(player) then
		DataService.Increment(player, "ReviveTokens", -1)
		return true, "Revived!"
	end
	return false, "You can only revive during a round you were in"
end

Monetization.ProductHandlers.SecondChance = function(player)
	if not revive(player) then
		DataService.Increment(player, "ReviveTokens", 1)
		Net.event("Toast"):FireClient(player, "Revive saved for later", "good")
	end
end
Monetization.ProductHandlers.Batteries = function(player)
	batteryRemote:FireClient(player)
end
Monetization.ProductHandlers.CoinsSmall = function(player)
	DataService.Increment(player, "Coins", 400)
end
Monetization.ProductHandlers.CoinsLarge = function(player)
	DataService.Increment(player, "Coins", 3000)
end

-- Establishing shots: warm lobby, then down a dark corridor toward red eyes' spawn.
local mid = Facility.cellPos(3, 2)
MapKit.cameraShot(1, CFrame.lookAt(Vector3.new(20, 12, 24), Vector3.new(0, 6, -20)), CFrame.lookAt(Vector3.new(10, 8, 18), Vector3.new(0, 8, -28)), 4, "Your shift starts at midnight.")
MapKit.cameraShot(2, CFrame.lookAt(mid + Vector3.new(-10, 7, -10), mid + Vector3.new(20, 5, 30)), CFrame.lookAt(mid + Vector3.new(-2, 6, 2), mid + Vector3.new(20, 5, 40)), 4.5, "Fix the generators. Find the exit.")
MapKit.cameraShot(3, CFrame.lookAt(facility.FarPosition + Vector3.new(0, 6, -20), facility.FarPosition + Vector3.new(0, 4, 0)), CFrame.lookAt(facility.FarPosition + Vector3.new(0, 5, -9), facility.FarPosition + Vector3.new(0, 4, 0)), 3.5, "And whatever you do... don't let it see you.")

Monetization.Init(Config)
Rewards.Init(Config)
Launch.Init(Config)
print("[LightsOut] Server ready")
