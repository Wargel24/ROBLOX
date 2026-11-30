--[[
	Dig It! Treasure Museum — construction de la ville v2 (phase 3) et des Remotes.
	À exécuter en mode Édition (barre de commande de Studio, ou execute_luau).
	Recrée : Workspace.Map (place ronde, bac de fouille, tapis roulant, 3 stands, points d'arrivée),
	Workspace.Plots (6 terrains : musée vitré + arrière-boutique), ReplicatedStorage.Remotes,
	le dossier ServerScriptService.Services, et règle la vitesse de marche.
	Attention : supprime et remplace Map, Plots et Remotes s'ils existent déjà.
	La vitesse du tapis est appliquée au lancement du jeu par CityService (Config.City.walkwaySpeed).
	L'éclairage est dans tools/Lighting.luau.

	Plan vu de dessus (centre = 0,0) : bac de fouille (rayon 28) → 3 stands (rayon 62) → bord de la
	place (rayon 100) → tapis roulant (100 à 112, sens horaire) → trottoir (jusqu'à 128) → 6 terrains
	de 100 × 110 dont l'entrée regarde le centre. Repère local d'un terrain : -Z = vers la place.
]]
local W = workspace
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

local CITY = {
	plazaRadius = 100, -- place de 200 studs de diamètre (décision de l'auteur, 2026-11-30)
	walkwayWidth = 12,
	walkwaySegments = 72,
	sidewalkRadius = 128, -- bord avant des terrains
	digRadius = 28, -- un seul grand bac de fouille au centre
	stallRadius = 62,
	plotW = 100,
	plotD = 110, -- 15 (allée d'entrée) + 60 (musée) + 35 (arrière-boutique)
	yardD = 15,
	hallW = 70,
	hallD = 60,
	hallH = 16,
	backD = 35,
}
local GROUND = 1 -- hauteur du sol où l'on marche (le dessus du Baseplate est à 0)

local COL = {
	plaza = Color3.fromRGB(255, 236, 200),
	sidewalk = Color3.fromRGB(225, 228, 240),
	sand = Color3.fromRGB(245, 205, 115),
	rim = Color3.fromRGB(160, 105, 60),
	walkA = Color3.fromRGB(255, 205, 0),
	walkB = Color3.fromRGB(255, 140, 0),
	glass = Color3.fromRGB(170, 225, 255),
	wall = Color3.fromRGB(245, 245, 250),
	lawn = Color3.fromRGB(110, 205, 70),
	backFloor = Color3.fromRGB(205, 208, 222),
	path = Color3.fromRGB(240, 228, 210),
	sign = Color3.fromRGB(28, 32, 70),
}
-- Une couleur vive par musée (cadres, toit) pour reconnaître le sien de loin
local ACCENTS = {
	Color3.fromRGB(255, 60, 100), Color3.fromRGB(255, 140, 0), Color3.fromRGB(255, 205, 0),
	Color3.fromRGB(50, 200, 60), Color3.fromRGB(0, 170, 255), Color3.fromRGB(170, 70, 255),
}
local FLOOR_COLORS = {
	Color3.fromRGB(255, 235, 240), Color3.fromRGB(255, 240, 220), Color3.fromRGB(255, 250, 215),
	Color3.fromRGB(225, 250, 225), Color3.fromRGB(220, 240, 255), Color3.fromRGB(240, 228, 255),
}
local STALLS = {
	{ id = "BoxShop", text = "📦 BOX SHOP", color = Color3.fromRGB(170, 70, 255), angle = -60 },
	{ id = "Sell", text = "💰 SELL", color = Color3.fromRGB(0, 200, 255), angle = 60 },
	{ id = "Upgrades", text = "⬆️ UPGRADES", color = Color3.fromRGB(50, 200, 60), angle = 180 },
}

-- Anciennes versions -------------------------------------------------------------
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

-- Remotes ------------------------------------------------------------------------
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

-- Outils -------------------------------------------------------------------------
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

-- Cylindre vertical centré sur l'axe de la ville, dessus à la hauteur `top`
local function disc(name, radius, height, top, color, material, parent)
	return P({
		Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(0, top - height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent,
	})
end

local function polar(deg, r, y)
	local a = math.rad(deg)
	return Vector3.new(math.cos(a) * r, y or 0, math.sin(a) * r)
end

local function billboard(parent, text, w, h, offsetY, color, maxDistance)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(w, 0, h, 0)
	bb.StudsOffset = Vector3.new(0, offsetY, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = maxDistance or 250
	bb.Parent = parent
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0
	t.Parent = bb
	return bb
end

local function marker(name, cf, parent)
	return P({ Name = name, Size = Vector3.new(2, 1, 2), CFrame = cf, Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, Parent = parent })
end

-- PLACE CENTRALE -----------------------------------------------------------------
local map = Instance.new("Folder")
map.Name = "Map"
map.Parent = W

disc("Sidewalk", CITY.sidewalkRadius, 1, GROUND - 0.05, COL.sidewalk, nil, map)
disc("Plaza", CITY.plazaRadius, 1, GROUND, COL.plaza, nil, map)
disc("DigRim", CITY.digRadius + 2, 1, GROUND + 0.3, COL.rim, Enum.Material.Wood, map)
local digSite = disc("DigSite", CITY.digRadius, 1, GROUND + 0.4, COL.sand, Enum.Material.Sand, map)
digSite:SetAttribute("Radius", CITY.digRadius)
billboard(digSite, "⛏️ DIG SITE", 16, 4, 8, Color3.fromRGB(255, 220, 90), 300)
local title = marker("Title", CFrame.new(0, 32, 0), map)
billboard(title, "DIG IT! TREASURE MUSEUM", 44, 10, 0, Color3.fromRGB(255, 205, 0), 700)

local spawn = Instance.new("SpawnLocation")
spawn.Name = "HubSpawn"
spawn.Anchored = true
spawn.Size = Vector3.new(8, 0.2, 8)
spawn.CFrame = CFrame.new(polar(120, 45, GROUND + 0.1))
spawn.Color = Color3.fromRGB(255, 196, 60)
spawn.Material = Enum.Material.SmoothPlastic
spawn.Neutral = true
spawn.Duration = 0
spawn.TopSurface = Enum.SurfaceType.Smooth
for _, d in spawn:GetChildren() do
	d:Destroy()
end
spawn.Parent = map

-- Tapis roulant en anneau : chaque segment regarde dans le sens de la marche (-Z = tangente, sens
-- horaire vu de dessus). CityService lui donne sa vitesse au lancement.
local walkway = Instance.new("Folder")
walkway.Name = "Walkway"
local rMid = CITY.plazaRadius + CITY.walkwayWidth / 2
local rOut = CITY.plazaRadius + CITY.walkwayWidth
local n = CITY.walkwaySegments
local len = 2 * math.pi * rOut / n + 0.2
for i = 1, n do
	local a = (i - 0.5) / n * math.pi * 2
	local top = GROUND + 0.1 + (i % 2) * 0.04 -- hauteurs alternées : pas de scintillement aux jointures
	local pos = Vector3.new(math.cos(a) * rMid, top - 0.5, math.sin(a) * rMid)
	local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
	P({
		Name = "Segment" .. i, Size = Vector3.new(CITY.walkwayWidth, 1, len), CFrame = CFrame.lookAt(pos, pos + tangent),
		Color = i % 2 == 0 and COL.walkA or COL.walkB, Parent = walkway,
	})
end
walkway:SetAttribute("Radius", rMid)
walkway:SetAttribute("Width", CITY.walkwayWidth)
walkway.Parent = map

-- Les 3 stands autour du bac (comptoir tourné vers le centre). Leur fonctionnement arrive en phase 8.
local stalls = Instance.new("Folder")
stalls.Name = "Stalls"
for _, s in STALLS do
	local cf = CFrame.lookAt(polar(s.angle, CITY.stallRadius), Vector3.zero)
	local function L(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	local m = Instance.new("Model")
	m.Name = s.id
	m:SetAttribute("Stall", s.id)
	local booth = P({ Name = "Booth", Size = Vector3.new(20, 10, 8), CFrame = L(0, GROUND + 5, 3), Color = COL.wall, Parent = m })
	P({ Name = "Counter", Size = Vector3.new(20, 4, 3), CFrame = L(0, GROUND + 2, -2.5), Color = s.color, Parent = m })
	for _, x in { -9.5, 9.5 } do
		P({ Name = "Post", Size = Vector3.new(1, 10, 1), CFrame = L(x, GROUND + 5, -5.5), Color = COL.wall, Parent = m })
	end
	local awning = P({ Name = "Awning", Size = Vector3.new(22, 1, 12), CFrame = L(0, GROUND + 10.5, -0.5), Color = s.color, Parent = m })
	billboard(awning, s.text, 18, 4.5, 4.5, Color3.new(1, 1, 1), 300)
	m.PrimaryPart = booth
	m.Parent = stalls
end
stalls.Parent = map

-- Points d'arrivée de la barre de téléportation (le « Dig » vise le bac lui-même : Map.DigSite)
local teleports = Instance.new("Folder")
teleports.Name = "Teleports"
local shopAngle = STALLS[1].angle
marker("Shops", CFrame.lookAt(polar(shopAngle, 44, GROUND + 1), polar(shopAngle, CITY.stallRadius, GROUND + 1)), teleports)
teleports.Parent = map
task.wait()

-- TERRAINS -----------------------------------------------------------------------
local plots = Instance.new("Folder")
plots.Name = "Plots"
plots.Parent = W

for idx = 1, 6 do
	local center = polar(-90 + (idx - 1) * 60, CITY.sidewalkRadius + CITY.plotD / 2)
	local cf = CFrame.lookAt(center, Vector3.zero) -- local -Z = vers la place (entrée)
	local function L(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	local accent = ACCENTS[idx]
	local plot = Instance.new("Model")
	plot.Name = "Plot" .. idx
	plot:SetAttribute("PlotIndex", idx)
	plot:SetAttribute("OwnerUserId", 0)
	plot:SetAttribute("Accent", accent)
	plot:SetAttribute("StoryHeight", CITY.hallH)

	local front = -CITY.plotD / 2 -- bord côté place
	local hallFront = front + CITY.yardD -- façade vitrée
	local hallBack = hallFront + CITY.hallD -- mur vers l'arrière-boutique
	local backEnd = hallBack + CITY.backD -- fond du terrain
	local hallZ = (hallFront + hallBack) / 2
	local hw = CITY.hallW / 2
	local H = CITY.hallH
	local wallY = GROUND + H / 2
	local door, doorH = 12, 10
	local side = (CITY.hallW - door) / 2

	P({ Name = "Lawn", Size = Vector3.new(CITY.plotW, 1, CITY.plotD), CFrame = L(0, GROUND - 0.55, 0), Color = COL.lawn, Parent = plot })
	P({ Name = "Path", Size = Vector3.new(door, 1, CITY.yardD), CFrame = L(0, GROUND - 0.5, front + CITY.yardD / 2), Color = COL.path, Parent = plot })
	marker("SpawnPoint", L(0, GROUND, front + 6) * CFrame.Angles(0, math.pi, 0), plot) -- regarde le musée

	-- Salle du musée (rez-de-chaussée)
	local floor = P({ Name = "Floor", Size = Vector3.new(CITY.hallW, 1, CITY.hallD), CFrame = L(0, GROUND - 0.5, hallZ), Color = FLOOR_COLORS[idx], Parent = plot })
	plot.PrimaryPart = floor

	local walls = Instance.new("Folder")
	walls.Name = "Walls"
	walls.Parent = plot
	local function glass(name, size, c)
		return P({ Name = name, Size = size, CFrame = c, Color = COL.glass, Material = Enum.Material.Glass, Transparency = 0.5, Parent = walls })
	end
	-- Façade : deux grandes baies vitrées + imposte au-dessus de la porte ; côtés tout en verre
	glass("FrontL", Vector3.new(side, H, 0.4), L(-(door / 2 + side / 2), wallY, hallFront))
	glass("FrontR", Vector3.new(side, H, 0.4), L(door / 2 + side / 2, wallY, hallFront))
	glass("FrontTop", Vector3.new(door, H - doorH, 0.4), L(0, GROUND + doorH + (H - doorH) / 2, hallFront))
	glass("Left", Vector3.new(0.4, H, CITY.hallD), L(-hw, wallY, hallZ))
	glass("Right", Vector3.new(0.4, H, CITY.hallD), L(hw, wallY, hallZ))
	-- Mur du fond avec la porte de l'arrière-boutique
	for _, s in { -1, 1 } do
		P({ Name = "Back", Size = Vector3.new(side, H, 1), CFrame = L(s * (door / 2 + side / 2), wallY, hallBack), Color = COL.wall, Parent = walls })
	end
	P({ Name = "BackTop", Size = Vector3.new(door, H - doorH, 1), CFrame = L(0, GROUND + doorH + (H - doorH) / 2, hallBack), Color = COL.wall, Parent = walls })
	-- Cadres de couleur
	for _, x in { -hw, hw, -(door / 2 + 0.8), door / 2 + 0.8 } do
		P({ Name = "Pillar", Size = Vector3.new(1.6, H, 1.6), CFrame = L(x, wallY, hallFront), Color = accent, Parent = walls })
	end
	for _, x in { -hw, hw } do
		for _, z in { hallZ, hallBack } do
			P({ Name = "Pillar", Size = Vector3.new(1.6, H, 1.6), CFrame = L(x, wallY, z), Color = accent, Parent = walls })
		end
	end
	-- Toit : cadre de couleur + verrière (la caméra Roblox passe à travers le verre)
	local roofY = GROUND + H + 0.5
	for _, z in { hallFront + 2, hallBack - 2 } do
		P({ Name = "RoofBeam", Size = Vector3.new(CITY.hallW + 2, 1, 4), CFrame = L(0, roofY, z), Color = accent, Parent = walls })
	end
	for _, x in { -hw + 1, hw - 1 } do
		P({ Name = "RoofBeam", Size = Vector3.new(4, 1, CITY.hallD - 8), CFrame = L(x, roofY, hallZ), Color = accent, Parent = walls })
	end
	glass("Skylight", Vector3.new(CITY.hallW - 6, 0.4, CITY.hallD - 8), L(0, roofY, hallZ))

	-- Enseigne au-dessus de la porte
	local sign = P({ Name = "Sign", Size = Vector3.new(26, 4.6, 0.6), CFrame = L(0, GROUND + doorH + 3, hallFront - 0.6), Color = COL.sign, Parent = plot })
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
	t1.TextColor3 = Color3.fromRGB(255, 205, 0)
	t1.Text = "Available Museum"
	t1.Parent = sg
	local t2 = Instance.new("TextLabel")
	t2.Name = "Info"
	t2.Position = UDim2.fromScale(0, 0.62)
	t2.Size = UDim2.fromScale(1, 0.38)
	t2.BackgroundTransparency = 1
	t2.Font = Enum.Font.FredokaOne
	t2.TextScaled = true
	t2.TextColor3 = Color3.new(1, 1, 1)
	t2.Text = ""
	t2.Parent = sg

	local likePart = P({ Name = "LikePart", Size = Vector3.new(2, 2, 2), CFrame = L(10, GROUND + 2, hallFront - 4), Transparency = 1, CanCollide = false, Parent = plot })
	local lp = Instance.new("ProximityPrompt")
	lp.Name = "LikePrompt"
	lp.ActionText = "Like this museum ❤️"
	lp.ObjectText = "Museum"
	lp.HoldDuration = 0
	lp.MaxActivationDistance = 12
	lp.RequiresLineOfSight = false
	lp.KeyboardKeyCode = Enum.KeyCode.F
	lp.Parent = likePart

	-- Tapis d'accueil (tourné pour que le texte se lise en entrant)
	local welcome = P({ Name = "Welcome", Size = Vector3.new(9, 0.1, 18), CFrame = L(0, GROUND + 0.05, hallFront + 6) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(255, 60, 100), Material = Enum.Material.Fabric, Parent = plot })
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
	wt.TextColor3 = Color3.new(1, 1, 1)
	wt.Text = "WELCOME"
	wt.Parent = wg

	-- Socles P1..P10 (remplacés par le placement libre en phase 4)
	local peds = Instance.new("Folder")
	peds.Name = "Pedestals"
	peds.Parent = plot
	local xs = { -24, -12, 0, 12, 24 }
	for i = 1, 10 do
		local x = xs[(i - 1) % 5 + 1]
		local z = i <= 5 and hallFront + 16 or hallFront + 32
		local m = Instance.new("Model")
		m.Name = "P" .. i
		local b = P({ Name = "Base", Size = Vector3.new(3.2, 3, 3.2), CFrame = L(x, GROUND + 1.5, z), Color = Color3.fromRGB(235, 232, 225), Material = Enum.Material.Marble, Parent = m })
		local top = P({ Name = "Top", Size = Vector3.new(4, 0.6, 4), CFrame = L(x, GROUND + 3.3, z), Color = Color3.fromRGB(90, 70, 110), Parent = m })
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

	-- Arrière-boutique : dépôt des box (côté musée) + emplacements de foreuses (au fond)
	local back = Instance.new("Folder")
	back.Name = "Backroom"
	back.Parent = plot
	local backZ = (hallBack + backEnd) / 2
	local bh = 8
	P({ Name = "BackFloor", Size = Vector3.new(CITY.hallW, 1, CITY.backD), CFrame = L(0, GROUND - 0.5, backZ), Color = COL.backFloor, Parent = back })
	for _, s in { -1, 1 } do
		P({ Name = "Wall", Size = Vector3.new(1, bh, CITY.backD), CFrame = L(s * (hw + 0.5), GROUND + bh / 2, backZ), Color = COL.wall, Parent = back })
	end
	P({ Name = "Wall", Size = Vector3.new(CITY.hallW + 2, bh, 1), CFrame = L(0, GROUND + bh / 2, backEnd - 0.5), Color = COL.wall, Parent = back })
	local deposit = P({ Name = "BoxDeposit", Size = Vector3.new(16, 0.2, 10), CFrame = L(-18, GROUND + 0.1, hallBack + 8), Color = Color3.fromRGB(0, 215, 255), Transparency = 0.25, Parent = back })
	billboard(deposit, "📦 BOX DROP", 10, 2.5, 4, Color3.fromRGB(0, 240, 255), 120)
	local drills = Instance.new("Folder")
	drills.Name = "DrillSlots"
	drills.Parent = back
	for i, x in { -24, -8, 8, 24 } do
		local slot = P({ Name = "D" .. i, Size = Vector3.new(10, 0.2, 10), CFrame = L(x, GROUND + 0.1, backEnd - 8), Color = Color3.fromRGB(255, 125, 0), Transparency = 0.3, Parent = drills })
		slot:SetAttribute("DrillIndex", i)
	end
	billboard(marker("DrillsLabel", L(0, GROUND + 7, backEnd - 8), back), "⚙️ DRILLS", 10, 2.5, 0, Color3.fromRGB(255, 165, 0), 120)

	local floors = Instance.new("Folder")
	floors.Name = "Floors"
	floors.Parent = plot
	local visitors = Instance.new("Folder")
	visitors.Name = "Visitors"
	visitors.Parent = plot
	plot.Parent = plots
	task.wait()
end

game:GetService("StarterPlayer").CharacterWalkSpeed = 22
game:GetService("Lighting").ClockTime = 14 -- le reste de l'éclairage : tools/Lighting.luau
print("Ville v2 de Dig It! Treasure Museum construite ✔")

-- Synchronisé par Rojo dans ServerStorage.Tools (ModuleScript) : require(ServerStorage.Tools.BuildMap:Clone()) en Édition.
return true
