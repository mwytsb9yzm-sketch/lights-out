-- Facility: builds a fresh school-at-night maze every round.
-- Recursive-backtracker maze plus extra openings (so it has loops for escaping),
-- classrooms, lockers, generators and an exit door.
--
-- Horror lighting, the way film does it:
--  * Darkness is the default. Light is rare and motivated: flickering ceiling
--    lamps, red emergency lights, the green glow of generators you've fixed.
--  * The facility literally lights up as players make progress (each generator
--    turns its corridor lights on), so light becomes the reward.
--  * Silhouettes: some lamps sit at the far end of a corridor so anything
--    walking toward you is a black shape against the light.
local CollectionService = game:GetService("CollectionService")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local MapKit = require(script.Parent.MapKit)

local Facility = {}

local WALL_H = 14
local CELL = Config.CellSize
local N = Config.GridSize
local ORIGIN = Vector3.new(0, 0, 200)

local WALL_COLOR = Color3.fromRGB(120, 125, 110)
local FLOOR_COLOR = Color3.fromRGB(70, 66, 60)

local folder: Folder? = nil

local function cellPos(x: number, z: number): Vector3
	return ORIGIN + Vector3.new((x - 1) * CELL, 0, (z - 1) * CELL)
end
Facility.cellPos = cellPos

local function generateMaze(rng: Random)
	-- walls[x][z] = { N = true, E = true } (south/west covered by neighbours)
	local visited = {}
	local open = {} -- open[key] = true where key "x,z,dir"
	local function key(x, z, d)
		return x .. "," .. z .. "," .. d
	end
	for x = 1, N do
		visited[x] = {}
	end
	local stack = { { 1, 1 } }
	visited[1][1] = true
	local dirs = { { 0, 1, "N" }, { 1, 0, "E" }, { 0, -1, "S" }, { -1, 0, "W" } }
	while #stack > 0 do
		local top = stack[#stack]
		local x, z = top[1], top[2]
		local options = {}
		for _, d in dirs do
			local nx, nz = x + d[1], z + d[2]
			if nx >= 1 and nx <= N and nz >= 1 and nz <= N and not visited[nx][nz] then
				table.insert(options, d)
			end
		end
		if #options == 0 then
			table.remove(stack)
		else
			local d = options[rng:NextInteger(1, #options)]
			local nx, nz = x + d[1], z + d[2]
			open[key(x, z, d[3])] = true
			local opposite = ({ N = "S", S = "N", E = "W", W = "E" })[d[3]]
			open[key(nx, nz, opposite)] = true
			visited[nx][nz] = true
			table.insert(stack, { nx, nz })
		end
	end
	-- knock out extra walls to create loops
	for _ = 1, math.floor(N * N * 0.18) do
		local x, z = rng:NextInteger(1, N - 1), rng:NextInteger(1, N - 1)
		if rng:NextNumber() < 0.5 then
			open[key(x, z, "E")] = true
			open[key(x + 1, z, "W")] = true
		else
			open[key(x, z, "N")] = true
			open[key(x, z + 1, "S")] = true
		end
	end
	return function(x, z, d)
		return open[key(x, z, d)] == true
	end
end

local function lamp(pos: Vector3, color: Color3, brightness: number, flicker: boolean, parent: Instance): PointLight
	local fixture = MapKit.part({ Size = Vector3.new(3, 0.4, 1.2), Position = pos, Color = color, Material = Enum.Material.Neon, CanCollide = false, Parent = parent })
	fixture.CastShadow = false
	-- housing around the tube so the lamp reads as a real ceiling fixture
	MapKit.part({ Size = Vector3.new(3.6, 0.3, 1.8), Position = pos + Vector3.new(0, 0.3, 0), Color = Color3.fromRGB(40, 40, 42), Material = Enum.Material.Metal, CanCollide = false, CastShadow = false, Parent = parent })
	local l = MapKit.light(fixture, "Point", color, brightness, 26) :: PointLight
	if flicker then
		CollectionService:AddTag(fixture, "Flicker")
	end
	return l
end

local function locker(cf: CFrame, parent: Instance)
	local box = MapKit.part({ Name = "Locker", Size = Vector3.new(3.4, 7.5, 3), CFrame = cf * CFrame.new(0, 3.75, 0), Color = Color3.fromRGB(70, 90, 110), Material = Enum.Material.DiamondPlate, Parent = parent })
	for i = 0, 2 do
		local slit = MapKit.part({ Size = Vector3.new(2.4, 0.15, 0.1), CFrame = cf * CFrame.new(0, 5.6 + i * 0.4, -1.55), Color = Color3.fromRGB(20, 20, 25), CanCollide = false, Parent = parent })
		slit.CastShadow = false
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Hide"
	prompt.ObjectText = "Locker"
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = box
	CollectionService:AddTag(box, "Locker")
	return box
end

local function desk(cf: CFrame, parent: Instance)
	MapKit.part({ Size = Vector3.new(4, 0.4, 2.6), CFrame = cf * CFrame.new(0, 2.6, 0), Color = Color3.fromRGB(140, 105, 70), Material = Enum.Material.Wood, Parent = parent })
	for _, o in { Vector3.new(-1.7, 1.2, -1), Vector3.new(1.7, 1.2, -1), Vector3.new(-1.7, 1.2, 1), Vector3.new(1.7, 1.2, 1) } do
		MapKit.part({ Size = Vector3.new(0.3, 2.4, 0.3), CFrame = cf * CFrame.new(o), Color = Color3.fromRGB(50, 50, 55), Material = Enum.Material.Metal, Parent = parent })
	end
end

local function generator(pos: Vector3, parent: Instance, index: number)
	local m = MapKit.model("Generator" .. index, parent)
	local body = MapKit.part({ Name = "Body", Size = Vector3.new(5, 4, 3.5), Position = pos + Vector3.new(0, 2, 0), Color = Color3.fromRGB(90, 85, 70), Material = Enum.Material.CorrodedMetal, Parent = m })
	MapKit.part({ Size = Vector3.new(1, 3, 1), Position = pos + Vector3.new(-1.6, 5.2, 0), Color = Color3.fromRGB(50, 50, 50), Material = Enum.Material.Metal, Parent = m })
	local lightPart = MapKit.part({ Name = "Indicator", Size = Vector3.new(1.4, 1.4, 1.4), Shape = Enum.PartType.Ball, Position = pos + Vector3.new(1.2, 4.6, 0), Color = Color3.fromRGB(255, 50, 50), Material = Enum.Material.Neon, CanCollide = false, Parent = m })
	MapKit.light(lightPart, "Point", Color3.fromRGB(255, 50, 50), 2, 12)
	-- hazard stripes + cables make the objective readable from across a room
	for i = -2, 2 do
		MapKit.part({ Size = Vector3.new(0.6, 0.06, 3.6), CFrame = CFrame.new(pos + Vector3.new(i * 1.1, 0.03, 0)) * CFrame.Angles(0, math.rad(35), 0), Color = i % 2 == 0 and Color3.fromRGB(240, 190, 40) or Color3.fromRGB(25, 25, 25), Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = m })
	end
	MapKit.part({ Size = Vector3.new(0.35, 0.35, 7), Position = pos + Vector3.new(2.2, 0.2, 4.5), Color = Color3.fromRGB(20, 20, 20), Material = Enum.Material.Rubber, CanCollide = false, Parent = m })
	MapKit.highlight(m, Color3.fromRGB(255, 70, 60), 1)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Repair"
	prompt.ObjectText = "Generator"
	prompt.HoldDuration = 3.5
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	m:SetAttribute("On", false)
	return m
end

function Facility.build(seed: number)
	if folder then
		folder:Destroy()
	end
	local f = MapKit.folder("Facility", workspace)
	folder = f
	local rng = Random.new(seed)
	local isOpen = generateMaze(rng)
	local result = { Generators = {}, Walkable = {}, Lockers = {}, Lights = {} }

	-- floor & ceiling
	local size = N * CELL
	local center = ORIGIN + Vector3.new((N - 1) * CELL / 2, 0, (N - 1) * CELL / 2)
	MapKit.part({ Size = Vector3.new(size + 2, 1, size + 2), Position = center - Vector3.new(0, 0.5, 0), Color = FLOOR_COLOR, Material = Enum.Material.Concrete, Parent = f })
	local ceiling = MapKit.part({ Size = Vector3.new(size + 2, 1, size + 2), Position = center + Vector3.new(0, WALL_H + 0.5, 0), Color = Color3.fromRGB(45, 45, 45), Material = Enum.Material.Concrete, Parent = f })
	ceiling.CastShadow = true

	-- walls
	local wallFolder = MapKit.folder("Walls", f)
	local function wall(pos: Vector3, along: string)
		local s = along == "X" and Vector3.new(CELL + 1, WALL_H, 1) or Vector3.new(1, WALL_H, CELL + 1)
		local w = MapKit.part({ Size = s, Position = pos + Vector3.new(0, WALL_H / 2, 0), Color = WALL_COLOR, Material = Enum.Material.Plaster, Parent = wallFolder })
		-- dado rail stripe: the school look
		MapKit.part({ Size = s + Vector3.new(0.1, -WALL_H + 0.5, 0.1), Position = pos + Vector3.new(0, 3.5, 0), Color = Color3.fromRGB(90, 60, 50), Material = Enum.Material.Wood, CanCollide = false, CastShadow = false, Parent = wallFolder })
		-- lower wall paint (two-tone school corridor)
		MapKit.part({ Size = s + Vector3.new(0.06, -WALL_H + 3.2, 0.06), Position = pos + Vector3.new(0, 1.6, 0), Color = Color3.fromRGB(70, 95, 90), Material = Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false, Parent = wallFolder })
		return w
	end
	for x = 1, N do
		for z = 1, N do
			local p = cellPos(x, z)
			table.insert(result.Walkable, p)
			if not isOpen(x, z, "N") and not (x == N and z == N) then
				wall(p + Vector3.new(0, 0, CELL / 2), "X")
			end
			if not isOpen(x, z, "E") then
				wall(p + Vector3.new(CELL / 2, 0, 0), "Z")
			end
			if z == 1 then
				wall(p - Vector3.new(0, 0, CELL / 2), "X")
			end
			if x == 1 then
				wall(p - Vector3.new(CELL / 2, 0, 0), "Z")
			end
		end
	end

	-- lights: every other cell gets a lamp. Most flicker; 1 in 6 are red emergency lights.
	local lampFolder = MapKit.folder("Lamps", f)
	for i, p in result.Walkable do
		if i % 2 == 0 then
			local red = rng:NextNumber() < 0.17
			local l = lamp(p + Vector3.new(0, WALL_H - 0.3, 0), red and Color3.fromRGB(255, 40, 40) or Color3.fromRGB(255, 225, 170), red and 1.6 or 0.9, not red, lampFolder)
			l.Enabled = red
			l.Shadows = red and i % 4 == 0
			if not red then
				(l.Parent :: BasePart).Color = Color3.fromRGB(60, 55, 45)
			end
			table.insert(result.Lights, l)
		end
	end

	-- dressing: desks in some cells, lockers along walls
	local dressing = MapKit.folder("Dressing", f)
	for x = 1, N do
		for z = 1, N do
			local p = cellPos(x, z)
			local r = rng:NextNumber()
			if r < 0.18 and not (x == 1 and z == 1) then
				for dx = -1, 1, 2 do
					for dz = -1, 1, 2 do
						desk(CFrame.new(p + Vector3.new(dx * 4.5, 0, dz * 4)) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), dressing)
					end
				end
			elseif r < 0.42 then
				-- locker against a closed wall
				for _, d in { { "N", Vector3.new(0, 0, CELL / 2 - 2), 0 }, { "E", Vector3.new(CELL / 2 - 2, 0, 0), 90 }, { "S", Vector3.new(0, 0, -CELL / 2 + 2), 180 }, { "W", Vector3.new(-CELL / 2 + 2, 0, 0), 270 } } do
					if not isOpen(x, z, d[1]) then
						table.insert(result.Lockers, locker(CFrame.new(p + d[2]) * CFrame.Angles(0, math.rad(d[3] + 180), 0), dressing))
						break
					end
				end
			end
		end
	end

	-- story props: posters, papers, toppled chairs, a few bins. Small, no shadows.
	local POSTERS = { "STAY QUIET", "NO RUNNING", "LIGHTS OUT 9PM", "MISSING: MR. HALE", "SCIENCE FAIR", "BE KIND", "DON'T LOOK BACK" }
	local POSTER_COLORS = { Color3.fromRGB(200, 60, 50), Color3.fromRGB(60, 120, 190), Color3.fromRGB(230, 190, 70), Color3.fromRGB(80, 160, 90), Color3.fromRGB(210, 200, 180) }
	for _, w in wallFolder:GetChildren() do
		if w:IsA("BasePart") and w.Size.Y >= WALL_H - 0.1 and rng:NextNumber() < 0.16 then
			local alongX = w.Size.X > w.Size.Z
			local side = rng:NextNumber() < 0.5 and -1 or 1
			local offset = alongX and Vector3.new(rng:NextNumber(-6, 6), 1.5, side * 0.56) or Vector3.new(side * 0.56, 1.5, rng:NextNumber(-6, 6))
			local poster = MapKit.part({ Size = alongX and Vector3.new(3.2, 4, 0.08) or Vector3.new(0.08, 4, 3.2), Position = w.Position + offset, Color = POSTER_COLORS[rng:NextInteger(1, #POSTER_COLORS)], Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = dressing })
			poster.CFrame = poster.CFrame * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-4, 4)))
			local face = alongX and (side < 0 and Enum.NormalId.Front or Enum.NormalId.Back) or (side < 0 and Enum.NormalId.Left or Enum.NormalId.Right)
			MapKit.sign(poster, POSTERS[rng:NextInteger(1, #POSTERS)], Color3.fromRGB(20, 20, 20), face, Enum.Font.SpecialElite)
		end
	end
	for _, p in result.Walkable do
		local r = rng:NextNumber()
		if r < 0.3 then
			for _ = 1, rng:NextInteger(2, 4) do
				MapKit.part({ Size = Vector3.new(1, 0.04, 1.3), CFrame = CFrame.new(p + Vector3.new(rng:NextNumber(-8, 8), 0.03, rng:NextNumber(-8, 8))) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), Color = Color3.fromRGB(225, 220, 205), Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = dressing })
			end
		elseif r < 0.4 then
			local cf = CFrame.new(p + Vector3.new(rng:NextNumber(-6, 6), 0.9, rng:NextNumber(-6, 6))) * CFrame.Angles(math.rad(90), rng:NextNumber(0, 6.28), 0)
			MapKit.part({ Size = Vector3.new(2, 0.3, 2), CFrame = cf, Color = Color3.fromRGB(150, 110, 70), Material = Enum.Material.Wood, CanCollide = false, Parent = dressing })
		elseif r < 0.48 then
			MapKit.part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(3, 2.2, 2.2), CFrame = CFrame.new(p + Vector3.new(rng:NextNumber(-7, 7), 1.5, rng:NextNumber(-7, 7))) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(60, 75, 65), Material = Enum.Material.Metal, Parent = dressing })
		end
	end

	-- generators in spread-out cells
	local genFolder = MapKit.folder("Generators", f)
	local used = { ["1,1"] = true }
	local count = 0
	local attempts = 0
	while count < Config.Generators and attempts < 500 do
		attempts += 1
		local x, z = rng:NextInteger(1, N), rng:NextInteger(1, N)
		local k = x .. "," .. z
		local far = true
		for other in used do
			local ox, oz = string.match(other, "(%d+),(%d+)")
			if math.abs(tonumber(ox) :: number - x) + math.abs(tonumber(oz) :: number - z) < 3 then
				far = false
			end
		end
		if far then
			used[k] = true
			count += 1
			local g = generator(cellPos(x, z) + Vector3.new(rng:NextNumber(-5, 5), 0, rng:NextNumber(-5, 5)), genFolder, count)
			table.insert(result.Generators, g)
		end
	end

	-- exit door on the far edge
	local exitCell = cellPos(N, N)
	local exitPos = exitCell + Vector3.new(0, 0, CELL / 2)
	local door = MapKit.part({ Name = "ExitDoor", Size = Vector3.new(10, 11, 1.6), Position = exitPos + Vector3.new(0, 5.5, 0), Color = Color3.fromRGB(110, 30, 30), Material = Enum.Material.Metal, Parent = f })
	for side = -1, 1, 2 do
		MapKit.part({ Size = Vector3.new(7.5, WALL_H, 1), Position = exitPos + Vector3.new(side * 8.75, WALL_H / 2, 0), Color = WALL_COLOR, Material = Enum.Material.Plaster, Parent = f })
	end
	MapKit.part({ Size = Vector3.new(10, WALL_H - 11, 1), Position = exitPos + Vector3.new(0, 11 + (WALL_H - 11) / 2, 0), Color = WALL_COLOR, Material = Enum.Material.Plaster, Parent = f })
	local sign = MapKit.neon({ Size = Vector3.new(6, 1.6, 0.4), Position = exitPos + Vector3.new(0, 12, -1), Color = Color3.fromRGB(255, 40, 40), Parent = f }, 2, 20)
	MapKit.sign(sign, "EXIT", Color3.new(1, 1, 1), Enum.NormalId.Back)
	result.ExitDoor = door
	result.ExitSign = sign
	-- outside: a moonlit yard the escapee runs into (light = freedom)
	local yard = MapKit.part({ Size = Vector3.new(40, 1, 40), Position = exitPos + Vector3.new(0, -0.5, 22), Color = Color3.fromRGB(60, 90, 60), Material = Enum.Material.Grass, Parent = f })
	MapKit.light(yard, "Surface", Color3.fromRGB(150, 180, 255), 2, 40, { Face = Enum.NormalId.Top, Angle = 90 })
	-- moonlight pouring in through the exit: the "light = freedom" shot
	MapKit.beam(exitPos + Vector3.new(0, 11, 10), exitPos + Vector3.new(0, 0.2, -14), Color3.fromRGB(170, 195, 255), 9, 0.82, f)
	MapKit.motes(exitPos + Vector3.new(0, 5, -6), Vector3.new(9, 9, 12), Color3.fromRGB(200, 215, 255), 6, f)
	result.EscapeSensor = MapKit.part({ Size = Vector3.new(30, 10, 20), Position = exitPos + Vector3.new(0, 5, 18), Transparency = 1, CanCollide = false, Parent = f })
	result.StartPosition = cellPos(1, 1) + Vector3.new(0, 3, 0)
	result.FarPosition = cellPos(N, math.max(1, N - 1)) + Vector3.new(0, 3, 0)
	result.Folder = f
	return result
end

return Facility
