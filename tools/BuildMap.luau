--[[
	Fouilles & Musée — construction de la map et des Remotes.
	À coller dans la barre de commande de Studio (Affichage > Barre de commande), en mode Édition.
	Recrée : Workspace.Map (hub, arbres), Workspace.Plots (6 terrains), ReplicatedStorage.Remotes,
	le dossier ServerScriptService.Services, et règle la vitesse de marche.
	Attention : supprime et remplace Map, Plots et Remotes s'ils existent déjà.
]]
local W = workspace
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

for _, n in { "Map", "Plots" } do
	local o = W:FindFirstChild(n)
	if o then
		o:Destroy()
	end
end
local oldSpawn = W:FindFirstChild("SpawnLocation")
if oldSpawn then
	oldSpawn:Destroy()
end

-- Remotes
local old = RS:FindFirstChild("Remotes")
if old then
	old:Destroy()
end
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
for _, n in { "StartDig", "OpenBox", "PlaceArtifact", "BuyNode", "BuyPedestal", "BuyWorker", "UnlockRegion", "SelectRegion", "Prestige", "ServeVisitor", "Teleport" } do
	local r = Instance.new("RemoteFunction")
	r.Name = n
	r.Parent = remotes
end
for _, n in { "DigHit", "EndDig", "DigUpdate", "DigEnded", "State", "Notify" } do
	local r = Instance.new("RemoteEvent")
	r.Name = n
	r.Parent = remotes
end
remotes.Parent = RS

if not SSS:FindFirstChild("Services") then
	local f = Instance.new("Folder")
	f.Name = "Services"
	f.Parent = SSS
end

-- Baseplate
local base = W:FindFirstChild("Baseplate")
if base then
	base.Color = Color3.fromRGB(130, 215, 60) -- vert vif (même valeur que tools/Lighting.luau)
	base.Material = Enum.Material.SmoothPlastic
	for _, c in base:GetChildren() do
		if c:IsA("Texture") then
			c:Destroy()
		end
	end
end

local function P(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		p[k] = v
	end
	return p
end

-- Hub
local map = Instance.new("Folder")
map.Name = "Map"
P({ Name = "Hub", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 46, 46), CFrame = CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(205, 200, 190), Material = Enum.Material.Slate, Parent = map })
local spawn = Instance.new("SpawnLocation")
spawn.Name = "HubSpawn"
spawn.Anchored = true
spawn.Size = Vector3.new(8, 1, 8)
spawn.CFrame = CFrame.new(0, 1.2, 12)
spawn.Color = Color3.fromRGB(255, 196, 60)
spawn.Material = Enum.Material.Neon
spawn.Neutral = true
spawn.Duration = 0
spawn.TopSurface = Enum.SurfaceType.Smooth
for _, d in spawn:GetChildren() do
	d:Destroy()
end
spawn.Parent = map
local pillar = P({ Name = "TitlePillar", Size = Vector3.new(4, 16, 4), CFrame = CFrame.new(0, 9, 0), Color = Color3.fromRGB(120, 90, 60), Material = Enum.Material.Wood, Parent = map })
local bb = Instance.new("BillboardGui")
bb.Size = UDim2.new(26, 0, 7, 0)
bb.StudsOffset = Vector3.new(0, 12, 0)
bb.LightInfluence = 0
bb.MaxDistance = 400
bb.Parent = pillar
local tl = Instance.new("TextLabel")
tl.Size = UDim2.fromScale(1, 1)
tl.BackgroundTransparency = 1
tl.Text = "DIG IT! TREASURE MUSEUM"
tl.Font = Enum.Font.FredokaOne
tl.TextScaled = true
tl.TextColor3 = Color3.fromRGB(255, 205, 70)
tl.TextStrokeTransparency = 0
tl.Parent = bb

-- Arbres
local rng = Random.new(7)
for i = 1, 16 do
	local a = (i / 16) * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
	local r = rng:NextNumber(128, 150)
	local pos = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	local h = rng:NextNumber(8, 13)
	P({ Name = "Trunk", Size = Vector3.new(1.6, h, 1.6), CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)), Color = Color3.fromRGB(110, 78, 50), Material = Enum.Material.Wood, Parent = map })
	P({ Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.one * rng:NextNumber(7, 10), CFrame = CFrame.new(pos + Vector3.new(0, h + 2, 0)), Color = Color3.fromRGB(70, 150, 70), Material = Enum.Material.Grass, Parent = map })
end
map.Parent = W

-- Plots
local plots = Instance.new("Folder")
plots.Name = "Plots"
local floorColors = {
	Color3.fromRGB(236, 226, 205), Color3.fromRGB(214, 230, 240), Color3.fromRGB(232, 214, 236),
	Color3.fromRGB(214, 236, 214), Color3.fromRGB(242, 222, 206), Color3.fromRGB(226, 226, 240),
}
local wallColor = Color3.fromRGB(250, 246, 238)

for idx = 1, 6 do
	local ang = (idx - 1) * math.pi * 2 / 6
	local center = Vector3.new(math.cos(ang) * 80, 0, math.sin(ang) * 80)
	local cf = CFrame.lookAt(center, Vector3.zero) -- local -Z = vers le hub
	local plot = Instance.new("Model")
	plot.Name = "Plot" .. idx
	plot:SetAttribute("PlotIndex", idx)
	plot:SetAttribute("OwnerUserId", 0)
	local function L(x, y, z)
		return cf * CFrame.new(x, y, z)
	end

	local floor = P({ Name = "Floor", Size = Vector3.new(56, 1, 56), CFrame = L(0, 0.5, 0), Color = floorColors[idx], Material = Enum.Material.Marble, Parent = plot })
	plot.PrimaryPart = floor

	local walls = Instance.new("Folder")
	walls.Name = "Walls"
	walls.Parent = plot
	P({ Name = "Back", Size = Vector3.new(56, 5, 1), CFrame = L(0, 3.5, 27.5), Color = wallColor, Parent = walls })
	P({ Name = "Left", Size = Vector3.new(1, 5, 56), CFrame = L(-27.5, 3.5, 0), Color = wallColor, Parent = walls })
	P({ Name = "Right", Size = Vector3.new(1, 5, 56), CFrame = L(27.5, 3.5, 0), Color = wallColor, Parent = walls })
	P({ Name = "FrontL", Size = Vector3.new(22, 5, 1), CFrame = L(-17, 3.5, -27.5), Color = wallColor, Parent = walls })
	P({ Name = "FrontR", Size = Vector3.new(22, 5, 1), CFrame = L(17, 3.5, -27.5), Color = wallColor, Parent = walls })
	P({ Name = "PostL", Size = Vector3.new(1, 9, 1), CFrame = L(-6.5, 5.5, -27.5), Color = Color3.fromRGB(150, 110, 70), Material = Enum.Material.Wood, Parent = walls })
	P({ Name = "PostR", Size = Vector3.new(1, 9, 1), CFrame = L(6.5, 5.5, -27.5), Color = Color3.fromRGB(150, 110, 70), Material = Enum.Material.Wood, Parent = walls })

	local sign = P({ Name = "Sign", Size = Vector3.new(14, 3.2, 0.6), CFrame = L(0, 8.6, -27.6), Color = Color3.fromRGB(60, 45, 35), Material = Enum.Material.Wood, Parent = plot })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 40
	sg.Parent = sign
	local t1 = Instance.new("TextLabel")
	t1.Name = "Title"
	t1.Size = UDim2.fromScale(1, 0.62)
	t1.BackgroundTransparency = 1
	t1.Font = Enum.Font.FredokaOne
	t1.TextScaled = true
	t1.TextColor3 = Color3.fromRGB(255, 210, 90)
	t1.Text = "Available Museum"
	t1.Parent = sg
	local t2 = Instance.new("TextLabel")
	t2.Name = "Info"
	t2.Position = UDim2.fromScale(0, 0.62)
	t2.Size = UDim2.fromScale(1, 0.38)
	t2.BackgroundTransparency = 1
	t2.Font = Enum.Font.GothamBold
	t2.TextScaled = true
	t2.TextColor3 = Color3.new(1, 1, 1)
	t2.Text = ""
	t2.Parent = sg

	local likePart = P({ Name = "LikePart", Size = Vector3.new(2, 2, 2), CFrame = L(9, 2.5, -30), Transparency = 1, CanCollide = false, Parent = plot })
	local lp = Instance.new("ProximityPrompt")
	lp.Name = "LikePrompt"
	lp.ActionText = "Like this museum ❤️"
	lp.ObjectText = "Museum"
	lp.HoldDuration = 0
	lp.MaxActivationDistance = 12
	lp.RequiresLineOfSight = false
	lp.KeyboardKeyCode = Enum.KeyCode.F
	lp.Parent = likePart

	-- Tapis de la salle d'accueil (tourné pour que le texte soit lisible depuis la caméra)
	local welcome = P({ Name = "Welcome", Size = Vector3.new(9, 0.1, 18), CFrame = L(0, 1.05, -18) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(190, 60, 60), Material = Enum.Material.Fabric, Parent = plot })
	local wg = Instance.new("SurfaceGui")
	wg.Face = Enum.NormalId.Top
	wg.LightInfluence = 0
	wg.PixelsPerStud = 30
	wg.Parent = welcome
	local wt = Instance.new("TextLabel")
	wt.Size = UDim2.fromScale(1, 1)
	wt.BackgroundTransparency = 1
	wt.Font = Enum.Font.FredokaOne
	wt.TextScaled = true
	wt.TextColor3 = Color3.fromRGB(255, 230, 180)
	wt.Text = "WELCOME"
	wt.Parent = wg

	local peds = Instance.new("Folder")
	peds.Name = "Pedestals"
	peds.Parent = plot
	local xs = { -18, -9, 0, 9, 18 }
	for i = 1, 10 do
		local row = i <= 5 and 1 or 2
		local x = xs[(i - 1) % 5 + 1]
		local z = row == 1 and -2 or 10
		local m = Instance.new("Model")
		m.Name = "P" .. i
		local b = P({ Name = "Base", Size = Vector3.new(3.2, 3, 3.2), CFrame = L(x, 2.5, z), Color = Color3.fromRGB(235, 232, 225), Material = Enum.Material.Marble, Parent = m })
		local top = P({ Name = "Top", Size = Vector3.new(4, 0.6, 4), CFrame = L(x, 4.3, z), Color = Color3.fromRGB(90, 70, 110), Parent = m })
		for _, part in { b, top } do
			part:SetAttribute("PedestalIndex", i)
			part:SetAttribute("PlotIndex", idx)
			local cd = Instance.new("ClickDetector")
			cd.Name = "PedClick"
			cd.MaxActivationDistance = 400
			cd.Parent = part
		end
		local lock = Instance.new("BillboardGui")
		lock.Name = "LockGui"
		lock.Size = UDim2.new(3, 0, 3, 0)
		lock.StudsOffset = Vector3.new(0, 2, 0)
		lock.LightInfluence = 0
		lock.Enabled = false
		lock.Parent = top
		local lt = Instance.new("TextLabel")
		lt.Size = UDim2.fromScale(1, 1)
		lt.BackgroundTransparency = 1
		lt.TextScaled = true
		lt.Text = "🔒"
		lt.Parent = lock
		m.PrimaryPart = b
		m.Parent = peds
	end

	local dig = P({ Name = "DigPatch", Size = Vector3.new(16, 1.1, 10), CFrame = L(16, 0.55, -40), Color = Color3.fromRGB(226, 196, 130), Material = Enum.Material.Sand, Parent = plot })
	for _ = 1, 5 do
		P({ Name = "Rock", Shape = Enum.PartType.Ball, Size = Vector3.one * rng:NextNumber(1, 2), CFrame = L(16 + rng:NextNumber(-6, 6), 1.2, -40 + rng:NextNumber(-3.5, 3.5)), Color = Color3.fromRGB(140, 130, 120), Material = Enum.Material.Slate, CanCollide = false, Parent = dig })
	end
	P({ Name = "ShovelSign", Size = Vector3.new(0.4, 5, 0.4), CFrame = L(9, 3, -36) * CFrame.Angles(0, 0, math.rad(12)), Color = Color3.fromRGB(150, 110, 70), Material = Enum.Material.Wood, Parent = dig })
	local dbb = Instance.new("BillboardGui")
	dbb.Size = UDim2.new(8, 0, 2.5, 0)
	dbb.StudsOffset = Vector3.new(0, 4, 0)
	dbb.LightInfluence = 0
	dbb.MaxDistance = 90
	dbb.Parent = dig
	local dtl = Instance.new("TextLabel")
	dtl.Size = UDim2.fromScale(1, 1)
	dtl.BackgroundTransparency = 1
	dtl.Font = Enum.Font.FredokaOne
	dtl.TextScaled = true
	dtl.Text = "⛏️ DIG SITE"
	dtl.TextColor3 = Color3.fromRGB(255, 220, 120)
	dtl.TextStrokeTransparency = 0.2
	dtl.Parent = dbb
	local dp = Instance.new("ProximityPrompt")
	dp.Name = "DigPrompt"
	dp.ActionText = "Dig"
	dp.ObjectText = "Dig site"
	dp.HoldDuration = 0
	dp.MaxActivationDistance = 14
	dp.RequiresLineOfSight = false
	dp.Parent = dig

	P({ Name = "Path", Size = Vector3.new(8, 0.2, 31), CFrame = L(0, 0.1, -43), Color = Color3.fromRGB(190, 180, 165), Material = Enum.Material.Cobblestone, Parent = plot })
	P({ Name = "SpawnPoint", Size = Vector3.new(2, 1, 2), CFrame = L(0, 1, -35) * CFrame.Angles(0, math.pi, 0), Transparency = 1, CanCollide = false, CanQuery = false, Parent = plot })

	local floors = Instance.new("Folder")
	floors.Name = "Floors"
	floors.Parent = plot
	local visitors = Instance.new("Folder")
	visitors.Name = "Visitors"
	visitors.Parent = plot
	plot.Parent = plots
	task.wait()
end
plots.Parent = W

game:GetService("StarterPlayer").CharacterWalkSpeed = 22
game:GetService("Lighting").ClockTime = 14 -- le reste de l'éclairage : tools/Lighting.luau
print("Map Dig It! Treasure Museum construite ✔")
