-- Monster: "Mr. Snuggles", a teddy bear with glowing red eyes.
-- Patrols with pathfinding, chases on line of sight, searches where it last saw
-- you, and ignores players hiding in lockers unless it saw them get in.
-- The red eyes carry their own light, so in a dark corridor you see two red
-- dots before you see the shape. That's a classic horror reveal.
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Monster = {}
Monster.__index = Monster

local FUR = Color3.fromRGB(120, 80, 55)
local FUR_LIGHT = Color3.fromRGB(190, 150, 110)

local function build(position: Vector3): (Model, Humanoid, BasePart, BasePart)
	local model = Instance.new("Model")
	model.Name = "Monster"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(3, 3, 2)
	root.Transparency = 1
	root.CFrame = CFrame.new(position)
	root.Parent = model
	model.PrimaryPart = root

	local function piece(name: string, shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): BasePart
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.Color = color
		p.Material = material or Enum.Material.Fabric
		p.CanCollide = false
		p.CanQuery = false
		p.Massless = true
		p.CFrame = root.CFrame * offset
		local w = Instance.new("WeldConstraint")
		w.Part0 = root
		w.Part1 = p
		w.Parent = p
		p.Parent = model
		return p
	end
	local Ball, Block = Enum.PartType.Ball, Enum.PartType.Block
	piece("Torso", Ball, Vector3.new(4.6, 5.4, 3.8), CFrame.new(0, 0.6, 0), FUR)
	piece("Belly", Ball, Vector3.new(3.2, 3.8, 1.2), CFrame.new(0, 0.2, -1.6), FUR_LIGHT)
	local head = piece("Head", Ball, Vector3.new(3.8, 3.6, 3.4), CFrame.new(0, 4.6, -0.2), FUR)
	piece("EarL", Ball, Vector3.new(1.4, 1.4, 0.8), CFrame.new(-1.5, 6.3, 0), FUR)
	piece("EarR", Ball, Vector3.new(1.4, 1.4, 0.8), CFrame.new(1.5, 6.3, 0), FUR)
	piece("Muzzle", Ball, Vector3.new(1.8, 1.3, 1.2), CFrame.new(0, 4.1, -1.7), FUR_LIGHT)
	piece("Stitch", Block, Vector3.new(0.15, 1.2, 0.1), CFrame.new(0, 3.4, -1.95), Color3.fromRGB(20, 10, 10), Enum.Material.SmoothPlastic)
	for _, x in { -0.75, 0.75 } do
		local eye = piece("Eye", Ball, Vector3.new(0.6, 0.6, 0.4), CFrame.new(x, 5, -1.75), Color3.fromRGB(255, 20, 20), Enum.Material.Neon)
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 30, 30)
		l.Range = 9
		l.Brightness = 3
		l.Parent = eye
	end
	piece("ArmL", Ball, Vector3.new(1.6, 3.6, 1.6), CFrame.new(-2.6, 0.8, -0.4) * CFrame.Angles(0, 0, -0.5), FUR)
	piece("ArmR", Ball, Vector3.new(1.6, 3.6, 1.6), CFrame.new(2.6, 0.8, -0.4) * CFrame.Angles(0, 0, 0.5), FUR)
	piece("LegL", Ball, Vector3.new(1.8, 2.4, 2.2), CFrame.new(-1.3, -2.2, -0.3), FUR)
	piece("LegR", Ball, Vector3.new(1.8, 2.4, 2.2), CFrame.new(1.3, -2.2, -0.3), FUR)

	local hum = Instance.new("Humanoid")
	hum.HipHeight = 2.4
	hum.WalkSpeed = Config.MonsterPatrolSpeed
	hum.MaxHealth = math.huge
	hum.Health = math.huge
	hum.BreakJointsOnDeath = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = model
	return model, hum, root, head
end

export type Options = {
	Spawn: Vector3,
	Walkable: { Vector3 },
	IsTarget: (Player) -> boolean,
	OnCatch: (Player) -> (),
}

function Monster.new(opts: Options)
	local self = setmetatable({}, Monster)
	self.Options = opts
	self.Model, self.Humanoid, self.Root, self.Head = build(opts.Spawn)
	self.Model.Parent = workspace
	pcall(function()
		self.Root:SetNetworkOwner(nil)
	end)
	self.Alive = true
	self.Waypoints = {}
	self.WaypointIndex = 1
	self.LastSeen = nil :: Vector3?
	self.LastSeenTime = 0
	self.SawRecently = {} :: { [Player]: number }
	self.Path = PathfindingService:CreatePath({ AgentRadius = 2.5, AgentHeight = 8, AgentCanJump = false })
	self.Model:SetAttribute("State", "Patrol")
	task.spawn(function()
		self:Loop()
	end)
	return self
end

function Monster:CanSee(character: Model): boolean
	local targetRoot = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not targetRoot then
		return false
	end
	local origin = self.Head.Position
	local offset = targetRoot.Position - origin
	local dist = offset.Magnitude
	if dist > 85 then
		return false
	end
	local forward = self.Root.CFrame.LookVector
	if dist > 12 and forward:Dot(offset.Unit) < 0.05 then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { self.Model }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(origin, offset, params)
	return hit == nil
end

function Monster:PathTo(goal: Vector3)
	local ok = pcall(function()
		self.Path:ComputeAsync(self.Root.Position, goal)
	end)
	if ok and self.Path.Status == Enum.PathStatus.Success then
		self.Waypoints = self.Path:GetWaypoints()
		self.WaypointIndex = math.min(2, #self.Waypoints)
	else
		self.Waypoints = {}
	end
end

function Monster:FollowPath(): boolean
	local wp = self.Waypoints[self.WaypointIndex]
	if not wp then
		return false
	end
	if (wp.Position - self.Root.Position) * Vector3.new(1, 0, 1) == Vector3.zero or ((wp.Position - self.Root.Position) * Vector3.new(1, 0, 1)).Magnitude < 3 then
		self.WaypointIndex += 1
		wp = self.Waypoints[self.WaypointIndex]
		if not wp then
			return false
		end
	end
	self.Humanoid:MoveTo(wp.Position)
	return true
end

function Monster:Loop()
	local lastRepath = 0
	while self.Alive and self.Model.Parent do
		task.wait(0.2)
		local opts = self.Options
		local best: Player? = nil
		local bestDist = math.huge
		for _, p in Players:GetPlayers() do
			local character = p.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and opts.IsTarget(p) then
				local dist = (root.Position - self.Root.Position).Magnitude
				local hiding = p:GetAttribute("Hiding") == true
				if hiding then
					-- it saw you climb in: it knows
					local saw = self.SawRecently[p]
					if saw and os.clock() - saw < 1.5 and dist < 14 then
						best, bestDist = p, dist
					end
				elseif self:CanSee(character :: Model) then
					self.SawRecently[p] = os.clock()
					if dist < bestDist then
						best, bestDist = p, dist
					end
				end
			end
		end

		if best then
			local root = (best.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
			self.Model:SetAttribute("State", "Chase")
			self.Humanoid.WalkSpeed = Config.MonsterChaseSpeed
			self.LastSeen = root.Position
			self.LastSeenTime = os.clock()
			self.Waypoints = {}
			self.Humanoid:MoveTo(root.Position)
			if bestDist < 5 then
				opts.OnCatch(best)
				task.wait(2.5)
			end
		elseif self.LastSeen and os.clock() - self.LastSeenTime < 7 then
			self.Model:SetAttribute("State", "Search")
			self.Humanoid.WalkSpeed = Config.MonsterChaseSpeed * 0.8
			if #self.Waypoints == 0 or os.clock() - lastRepath > 2 then
				lastRepath = os.clock()
				self:PathTo(self.LastSeen :: Vector3)
			end
			if not self:FollowPath() then
				self.LastSeen = nil
			end
		else
			self.Model:SetAttribute("State", "Patrol")
			self.Humanoid.WalkSpeed = Config.MonsterPatrolSpeed
			if not self:FollowPath() then
				local goal = opts.Walkable[math.random(1, #opts.Walkable)]
				self:PathTo(goal)
			end
		end
	end
end

function Monster:Destroy()
	self.Alive = false
	if self.Model then
		self.Model:Destroy()
	end
end

return Monster
