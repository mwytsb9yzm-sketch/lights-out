-- Lights Out — client: flashlight, sprint, dread effects, jumpscare, HUD, shop.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Format = require(ReplicatedStorage.Shared.Format)
local UIKit = require(script.Parent.UIKit)
local ClientState = require(script.Parent.ClientState)
local Cinematic = require(script.Parent.Cinematic)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local status = ReplicatedStorage:WaitForChild("RoundStatus")
local stateValue = status:WaitForChild("State") :: StringValue
local timeValue = status:WaitForChild("TimeLeft") :: IntValue
local gensValue = status:WaitForChild("GeneratorsOn") :: IntValue

UIKit.setTheme({
	Primary = Color3.fromRGB(220, 60, 70),
	Accent = Color3.fromRGB(150, 180, 255),
	Dark = Color3.fromRGB(14, 12, 18),
	Panel = Color3.fromRGB(28, 24, 32),
	Font = Enum.Font.Creepster,
})

-- Flashlight (local, follows the camera) -------------------------------------
local rig = Instance.new("Part")
rig.Name = "FlashlightRig"
rig.Anchored = true
rig.CanCollide = false
rig.CanQuery = false
rig.CanTouch = false
rig.Transparency = 1
rig.Size = Vector3.new(0.2, 0.2, 0.2)
rig.Parent = workspace
local beam = Instance.new("SpotLight")
beam.Face = Enum.NormalId.Front
beam.Shadows = true
beam.Parent = rig
local glow = Instance.new("PointLight") -- tiny spill so your hands aren't pitch black
glow.Range = 6
glow.Brightness = 0.4
glow.Parent = rig

local battery = 100
local lightOn = true

local function flashlightColor(): Color3
	if player:GetAttribute("Pass_VIP") and ClientState.get("EquippedColor") == "Warm White" then
		return Color3.fromRGB(255, 215, 120)
	end
	for _, c in Config.FlashlightColors do
		if c.Name == ClientState.get("EquippedColor") then
			return c.Color
		end
	end
	return Config.FlashlightColors[1].Color
end

local function bright(): boolean
	return player:GetAttribute("Pass_BrightFlashlight") == true
end

RunService.RenderStepped:Connect(function(dt)
	rig.CFrame = camera.CFrame * CFrame.new(0.6, -0.5, -0.5)
	local inRound = player:GetAttribute("InRound") == true
	if inRound and lightOn and battery > 0 then
		battery = math.max(0, battery - dt * (100 / (bright() and 300 or 150)))
	end
	local on = lightOn and battery > 0
	-- below 15% the beam stutters (tension as the battery dies)
	local stutter = battery < 15 and math.random() < 0.08
	beam.Enabled = on and not stutter
	beam.Range = bright() and 62 or 42
	beam.Angle = bright() and 68 or 46
	beam.Brightness = inRound and 3 or 1.2
	beam.Color = flashlightColor()
	glow.Color = beam.Color
end)

Net.event("RefillBattery").OnClientEvent:Connect(function()
	battery = 100
end)
player:GetAttributeChangedSignal("InRound"):Connect(function()
	if player:GetAttribute("InRound") then
		battery = 100
	end
end)

-- Sprint ----------------------------------------------------------------------------
local stamina = 1
local sprinting = false
local function maxStamina(): number
	return Config.StaminaSeconds * (player:GetAttribute("Pass_MarathonLungs") and 2 or 1)
end
RunService.Heartbeat:Connect(function(dt)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local moving = hum.MoveDirection.Magnitude > 0.1
	if sprinting and moving and stamina > 0 then
		stamina = math.max(0, stamina - dt / maxStamina())
		hum.WalkSpeed = Config.SprintSpeed
	else
		stamina = math.min(1, stamina + dt / (maxStamina() * 1.6))
		hum.WalkSpeed = Config.WalkSpeed
	end
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.LeftShift then
		sprinting = true
	elseif input.KeyCode == Enum.KeyCode.F then
		lightOn = not lightOn
		UIKit.sound("click", 0.5, 1.4)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift then
		sprinting = false
	end
end)

-- HUD ----------------------------------------------------------------------------------
local hud = UIKit.screen("HUD", 5)
local stateLabel = UIKit.label(hud, "", { Size = UDim2.fromOffset(420, 40), Position = UDim2.new(0.5, 0, 0, 10), AnchorPoint = Vector2.new(0.5, 0) })
local gensLabel = UIKit.label(hud, "", { Size = UDim2.fromOffset(300, 30), Position = UDim2.new(0.5, 0, 0, 50), AnchorPoint = Vector2.new(0.5, 0), Font = UIKit.Theme.BodyFont, TextColor3 = Color3.fromRGB(120, 255, 150) })
local coinsLabel = UIKit.pill(hud, "$", Color3.fromRGB(255, 205, 70), UDim2.fromOffset(20, 70), 170)

local function bar(position: UDim2, color: Color3, title: string): Frame
	local f = UIKit.frame(hud, { Size = UDim2.fromOffset(200, 16), Position = position, BackgroundColor3 = Color3.fromRGB(20, 20, 25), BackgroundTransparency = 0.2 })
	UIKit.corner(f, 8)
	UIKit.stroke(f, color, 1.5, 0.3)
	local fill = UIKit.frame(f, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color })
	UIKit.corner(fill, 8)
	UIKit.label(f, title, { Size = UDim2.new(0, 80, 1, 4), Position = UDim2.new(0, -86, 0, -2), Font = UIKit.Theme.BodyFont, TextXAlignment = Enum.TextXAlignment.Right })
	return fill
end
local batteryFill = bar(UDim2.new(0, 110, 1, -60), Color3.fromRGB(255, 230, 120), "LIGHT")
local staminaFill = bar(UDim2.new(0, 110, 1, -36), Color3.fromRGB(120, 210, 255), "STAMINA")

local senseFrame = UIKit.frame(hud, { Size = UDim2.fromOffset(26, 160), Position = UDim2.new(1, -46, 0.5, -80), BackgroundColor3 = Color3.fromRGB(20, 10, 12), Visible = false })
UIKit.corner(senseFrame, 8)
UIKit.stroke(senseFrame, Color3.fromRGB(255, 60, 70), 2)
local senseFill = UIKit.frame(senseFrame, { Size = UDim2.fromScale(1, 0), Position = UDim2.fromScale(0, 1), AnchorPoint = Vector2.new(0, 1), BackgroundColor3 = Color3.fromRGB(255, 50, 60) })
UIKit.corner(senseFill, 8)

ClientState.watch("Coins", function(v)
	coinsLabel.Text = Format.short(v or 0)
end)

local function refreshState()
	local s = stateValue.Value
	if s == "Intermission" then
		stateLabel.Text = "Next shift in " .. timeValue.Value
		gensLabel.Text = ""
	elseif s == "Playing" then
		stateLabel.Text = Format.time(timeValue.Value)
		gensLabel.Text = "Generators " .. gensValue.Value .. " / " .. Config.Generators
	else
		stateLabel.Text = "Shift over"
		gensLabel.Text = ""
	end
end
stateValue.Changed:Connect(refreshState)
timeValue.Changed:Connect(refreshState)
gensValue.Changed:Connect(refreshState)
refreshState()

-- mobile buttons
UIKit.button(hud, "SPRINT", "accent", function() end, { Size = UDim2.fromOffset(120, 60), Position = UDim2.new(1, -150, 1, -150) }).MouseButton1Down:Connect(function()
	sprinting = true
end)
UserInputService.TouchEnded:Connect(function()
	sprinting = false
end)
UIKit.button(hud, "LIGHT (F)", Color3.fromRGB(200, 180, 90), function()
	lightOn = not lightOn
end, { Size = UDim2.fromOffset(120, 50), Position = UDim2.new(1, -150, 1, -220) })

-- Dread: red vignette + shake as the monster gets close ---------------------------------
local dread = UIKit.screen("Dread", 20)
local edges = {}
for i, spec in {
	{ UDim2.new(1, 0, 0.35, 0), UDim2.new(0, 0, 0, 0), 90 },
	{ UDim2.new(1, 0, 0.35, 0), UDim2.new(0, 0, 0.65, 0), 270 },
	{ UDim2.new(0.3, 0, 1, 0), UDim2.new(0, 0, 0, 0), 0 },
	{ UDim2.new(0.3, 0, 1, 0), UDim2.new(0.7, 0, 0, 0), 180 },
} do
	local f = UIKit.frame(dread, { Size = spec[1], Position = spec[2], BackgroundColor3 = Color3.fromRGB(150, 0, 0), BackgroundTransparency = 1 })
	local g = Instance.new("UIGradient")
	g.Rotation = spec[3]
	g.Transparency = NumberSequence.new(0, 1)
	g.Parent = f
	edges[i] = f
end

RunService.RenderStepped:Connect(function()
	batteryFill.Size = UDim2.fromScale(battery / 100, 1)
	staminaFill.Size = UDim2.fromScale(stamina, 1)
	local monster = workspace:FindFirstChild("Monster")
	local root = monster and monster:FindFirstChild("HumanoidRootPart") :: BasePart?
	local character = player.Character
	local myRoot = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local closeness = 0
	if root and myRoot and player:GetAttribute("InRound") then
		local d = (root.Position - myRoot.Position).Magnitude
		closeness = math.clamp(1 - (d - 8) / 45, 0, 1)
		if monster:GetAttribute("State") == "Chase" then
			closeness = math.max(closeness, 0.45)
		end
	end
	for _, e in edges do
		e.BackgroundTransparency = 1 - closeness * 0.75
	end
	if closeness > 0.4 then
		local s = (closeness - 0.4) * 0.25
		camera.CFrame *= CFrame.Angles(math.rad(math.random(-10, 10) * s), math.rad(math.random(-10, 10) * s), 0)
	end
	senseFrame.Visible = player:GetAttribute("Pass_MonsterSense") == true and player:GetAttribute("InRound") == true
	senseFill.Size = UDim2.fromScale(1, closeness)
end)

-- Flickering lamps (only ones the server has switched on)
task.spawn(function()
	while true do
		task.wait(0.08)
		for _, fixture in CollectionService:GetTagged("Flicker") do
			local l = fixture:FindFirstChildOfClass("PointLight")
			if l and l.Enabled then
				if math.random() < 0.04 then
					l.Brightness = math.random() * 0.3
				else
					l.Brightness = 0.9 + math.random() * 0.15
				end
			end
		end
	end
end)

-- Hiding overlay
local hideScreen = UIKit.screen("Hide", 25)
local hideOverlay = UIKit.frame(hideScreen, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.05, Visible = false })
for i = 0, 2 do
	local slit = UIKit.frame(hideOverlay, { Size = UDim2.new(0.5, 0, 0.025, 0), Position = UDim2.new(0.25, 0, 0.42 + i * 0.05, 0), BackgroundColor3 = Color3.fromRGB(40, 50, 70), BackgroundTransparency = 0.4 })
	UIKit.corner(slit, 4)
end
UIKit.label(hideOverlay, "Hiding... hold your breath.  (E to leave)", { Size = UDim2.new(0.6, 0, 0.05, 0), Position = UDim2.new(0.2, 0, 0.7, 0), Font = UIKit.Theme.BodyFont })
player:GetAttributeChangedSignal("Hiding"):Connect(function()
	hideOverlay.Visible = player:GetAttribute("Hiding") == true
end)

-- Jumpscare
local scare = UIKit.screen("Scare", 60)
local scareFrame = UIKit.frame(scare, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(20, 5, 5), Visible = false })
local face = UIKit.frame(scareFrame, { Size = UDim2.fromScale(0.6, 0.8), Position = UDim2.fromScale(0.5, 0.55), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(110, 70, 50) })
UIKit.corner(face, 400)
for _, x in { 0.3, 0.7 } do
	local eye = UIKit.frame(face, { Size = UDim2.fromScale(0.16, 0.12), Position = UDim2.fromScale(x, 0.38), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(255, 20, 20) })
	UIKit.corner(eye, 200)
	UIKit.stroke(eye, Color3.fromRGB(255, 120, 120), 6, 0.3)
end
local mouth = UIKit.frame(face, { Size = UDim2.fromScale(0.5, 0.12), Position = UDim2.fromScale(0.5, 0.72), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(15, 5, 5) })
UIKit.corner(mouth, 30)
local faceScale = Instance.new("UIScale")
faceScale.Parent = face
Net.event("Caught").OnClientEvent:Connect(function()
	scareFrame.Visible = true
	faceScale.Scale = 0.3
	TweenService:Create(faceScale, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = 1.25 }):Play()
	UIKit.sound("swoosh", 1, 0.35)
	UIKit.sound("land", 1, 0.5)
	for _ = 1, 20 do
		face.Position = UDim2.fromScale(0.5 + math.random(-10, 10) / 400, 0.55 + math.random(-10, 10) / 400)
		task.wait(0.04)
	end
	task.wait(0.6)
	scareFrame.Visible = false
end)

-- Spectate ------------------------------------------------------------------------------
local spectateIndex = 0
local spectateButton = UIKit.button(hud, "Spectate", "accent", function()
	local alive = {}
	for _, p in Players:GetPlayers() do
		if p ~= player and p:GetAttribute("InRound") and p.Character then
			table.insert(alive, p)
		end
	end
	if #alive == 0 then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			camera.CameraSubject = hum
		end
		UIKit.toast("Nobody to spectate", "bad")
		return
	end
	spectateIndex = spectateIndex % #alive + 1
	local target = alive[spectateIndex]
	local hum = target.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		camera.CameraSubject = hum
		UIKit.toast("Watching " .. target.DisplayName, "accent")
	end
end, { Size = UDim2.fromOffset(140, 50), Position = UDim2.new(0.5, -150, 1, -80), Visible = false })

local reviveButton = UIKit.button(hud, "Revive", "good", function()
	if (ClientState.get("ReviveTokens") or 0) > 0 then
		local ok, msg = Net.func("UseRevive"):InvokeServer()
		UIKit.toast(msg, ok and "good" or "bad")
	else
		UIKit.promptProduct("SecondChance")
	end
end, { Size = UDim2.fromOffset(140, 50), Position = UDim2.new(0.5, 10, 1, -80), Visible = false })

local function refreshDeadButtons()
	local playing = stateValue.Value == "Playing"
	local out = not player:GetAttribute("InRound") and not player:GetAttribute("Escaped")
	spectateButton.Visible = playing and out
	reviveButton.Visible = playing and out
	local tokens = ClientState.get("ReviveTokens") or 0
	reviveButton.Text = tokens > 0 and ("Revive (" .. tokens .. ")") or ("Revive " .. UIKit.robux(Config.ProductInfo.SecondChance.Price))
	if not out or not playing then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and camera.CameraSubject ~= hum then
			camera.CameraSubject = hum
		end
	end
end
stateValue.Changed:Connect(refreshDeadButtons)
player:GetAttributeChangedSignal("InRound"):Connect(refreshDeadButtons)
player:GetAttributeChangedSignal("Escaped"):Connect(refreshDeadButtons)
ClientState.watch("ReviveTokens", refreshDeadButtons)
player.CharacterAdded:Connect(function()
	task.wait(0.2)
	refreshDeadButtons()
end)

-- Menus -------------------------------------------------------------------------------------
local menu = UIKit.screen("Menus", 10)
local function clear(frame: Instance)
	for _, c in frame:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local colors = UIKit.panel(menu, "Flashlight", UDim2.fromOffset(640, 400), Vector2.new(180, 190))
local function rebuildColors()
	clear(colors.Content)
	local owned = ClientState.get("OwnedColors") or {}
	local equipped = ClientState.get("EquippedColor")
	for i, c in Config.FlashlightColors do
		local isOwned = owned[c.Name] == true
		UIKit.card(colors.Content, {
			Title = c.Name,
			Desc = isOwned and "Owned" or "Beam colour",
			Price = equipped == c.Name and "EQUIPPED" or (isOwned and "Equip" or Format.short(c.Cost)),
			Color = c.Color,
			Order = i,
			OnBuy = function()
				local ok, msg = Net.func("BuyColor"):InvokeServer(c.Name)
				UIKit.toast(msg, ok and "good" or "bad")
			end,
		})
	end
end
ClientState.watch("OwnedColors", rebuildColors)
ClientState.watch("EquippedColor", rebuildColors)

local store = UIKit.panel(menu, "Store", UDim2.fromOffset(680, 440), Vector2.new(200, 200))
local function rebuildStore()
	clear(store.Content)
	local order = 0
	local function add(name: string, info, isPass: boolean)
		order += 1
		local owned = isPass and player:GetAttribute("Pass_" .. name)
		UIKit.card(store.Content, {
			Title = info.Title,
			Desc = info.Desc,
			Price = owned and "OWNED" or UIKit.robux(info.Price),
			Color = info.Color,
			Order = order,
			OnBuy = function()
				if isPass then
					UIKit.promptPass(name)
				else
					UIKit.promptProduct(name)
				end
			end,
		})
	end
	for _, name in { "VIP", "BrightFlashlight", "MarathonLungs", "MonsterSense" } do
		add(name, Config.PassInfo[name], true)
	end
	for _, name in { "SecondChance", "Batteries", "CoinsSmall", "CoinsLarge" } do
		add(name, Config.ProductInfo[name], false)
	end
end
rebuildStore()
player.AttributeChanged:Connect(function(attr)
	if attr:sub(1, 5) == "Pass_" then
		rebuildStore()
	end
end)

UIKit.menuButton(menu, "Store", "gold", UDim2.new(0, 20, 0.4, 0), store.toggle)
UIKit.menuButton(menu, "Light", "accent", UDim2.new(0, 20, 0.4, 60), colors.toggle)

-- Intro
task.spawn(function()
	ClientState.waitLoaded()
	if (ClientState.get("Rounds") or 0) == 0 then
		Cinematic.playIntro("LIGHTS OUT", "Night Shift")
	end
end)
