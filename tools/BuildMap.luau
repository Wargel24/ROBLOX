--[[
	Dig It! Treasure Museum — construction de la ville v2 (phase 3, style briques) et des Remotes.
	À exécuter en mode Édition (barre de commande de Studio, ou execute_luau).
	Recrée : Workspace.Map (place ronde, bac de fouille, tapis roulant fléché, 3 stands, décor),
	Workspace.Plots (6 terrains : musée ouvert sans vitres + grande arrière-boutique), ReplicatedStorage.Remotes,
	le dossier ServerScriptService.Services, et règle la vitesse de marche.
	Attention : supprime et remplace Map, Plots et Remotes s'ils existent déjà.
	La vitesse du tapis est appliquée au lancement du jeu par CityService (Config.City.walkwaySpeed),
	les flèches du tapis sont animées par le client. L'éclairage est dans tools/Lighting.luau.
	L'ascenseur du rez-de-chaussée et les étages sont construits par MuseumService au lancement.

	Plan vu de dessus (centre = 0,0) : bac de fouille (rayon 28) → 3 stands (rayon 62) et décor → bord de
	la place (rayon 100) → tapis roulant (100 à 112, sens horaire) → trottoir (jusqu'à 128) → 6 terrains
	de 100 × 145 dont l'entrée regarde le centre. Repère local d'un terrain : -Z = vers la place.
]]
local W = workspace
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
-- Copie fraîche : en Édition, require garde l'ancienne version du module en cache
local Config = require(RS:WaitForChild("Config"):Clone())
local TEX = Config.Textures

local CITY = {
	plazaRadius = 100, -- place de 200 studs de diamètre (décision de l'auteur, 2026-11-30)
	walkwayWidth = 12,
	walkwaySegments = 72,
	sidewalkRadius = 128, -- bord avant des terrains
	digRadius = 28, -- un seul grand bac de fouille au centre
	stallRadius = 62,
	plotW = 100,
	plotD = 145, -- 15 (allée d'entrée) + 60 (musée) + 70 (arrière-boutique, doublée)
	yardD = 15,
	hallW = 70,
	hallD = 60,
	hallH = 16,
	backD = 70,
	depositD = 28, -- zone de dépôt des box : toute la largeur de la maison
}
local GROUND = 1 -- hauteur du sol où l'on marche (le dessus du Baseplate est à 0)

local COL = {
	-- Couleurs nuancées (retour de l'auteur, 2026-11-30 : « pas du jaune à perte de vue ») : tons
	-- plus profonds, chaque dalle légèrement différente de sa voisine (voir `tint`)
	plaza = Color3.fromRGB(212, 168, 108), -- sable ocre
	sidewalk = Color3.fromRGB(196, 122, 94), -- terre cuite
	sand = Color3.fromRGB(222, 182, 112),
	rim = Color3.fromRGB(130, 88, 58),
	walkA = Color3.fromRGB(240, 178, 30),
	walkB = Color3.fromRGB(226, 118, 24),
	wall = Color3.fromRGB(236, 232, 224),
	lawn = Color3.fromRGB(98, 168, 62),
	ground = Color3.fromRGB(86, 156, 58), -- herbe de l'île
	grassDark = Color3.fromRGB(76, 144, 54),
	grassLight = Color3.fromRGB(104, 170, 66),
	beach = Color3.fromRGB(226, 204, 150),
	water = Color3.fromRGB(38, 132, 186),
	backFloor = Color3.fromRGB(168, 128, 88), -- sable foncé
	path = Color3.fromRGB(196, 122, 94),
	sign = Color3.fromRGB(28, 32, 70),
	bone = Color3.fromRGB(245, 238, 220),
	stone = Color3.fromRGB(160, 160, 170),
	stoneDark = Color3.fromRGB(120, 120, 135),
	pyramid = Color3.fromRGB(214, 170, 96),
	marble = Color3.fromRGB(232, 230, 228),
	trunk = Color3.fromRGB(120, 80, 62),
	leaves = Color3.fromRGB(92, 170, 56),
	leaves2 = Color3.fromRGB(64, 140, 48),
	crate = Color3.fromRGB(150, 98, 70),
	crateDark = Color3.fromRGB(108, 68, 50),
	-- Structure des musées : acier (retour de l'auteur : plus de piliers roses)
	steel = Color3.fromRGB(128, 138, 152),
	steelDark = Color3.fromRGB(78, 86, 100),
}
-- Une couleur par musée, gardée pour l'attribut Accent (petits rappels seulement)
local ACCENTS = {
	Color3.fromRGB(225, 80, 95), Color3.fromRGB(235, 140, 40), Color3.fromRGB(225, 185, 40),
	Color3.fromRGB(70, 175, 80), Color3.fromRGB(40, 150, 220), Color3.fromRGB(150, 90, 220),
}
-- Sols des musées : lilas grisé à dalles bien marquées (retour de l'auteur 2026-12-01 : « trop blanc,
-- il faut que les tiles ressortent ») ; texture `floorTiles`
local MUSEUM_WHITE = Color3.fromRGB(200, 188, 206)
local FLOOR_COLORS = { MUSEUM_WHITE, MUSEUM_WHITE, MUSEUM_WHITE, MUSEUM_WHITE, MUSEUM_WHITE, MUSEUM_WHITE }
-- Légère variation de teinte d'une dalle à l'autre : le sol n'est plus un aplat uniforme
local tintRng = Random.new(7)
local function tint(c, amount)
	local k = 1 + tintRng:NextNumber(-1, 1) * (amount or 0.06)
	return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
end
local STALLS = {
	{ id = "BoxShop", text = "📦 CRATE SHOP", color = Color3.fromRGB(170, 70, 255), angle = -60 },
	{ id = "Sell", text = "💰 SELL", color = Color3.fromRGB(0, 200, 255), angle = 60 },
	{ id = "Upgrades", text = "⬆️ UPGRADES", color = Color3.fromRGB(50, 200, 60), angle = 180 },
}

local ALL_FACES = { Enum.NormalId.Top, Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }
local TOP = { Enum.NormalId.Top }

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
for _, n in {
	"StartDig", "BuyNode", "BuyWorker", "UnlockRegion", "SelectRegion", "Prestige", "ServeVisitor", "Teleport",
	"PlaceItem", "StoreItem", "SetHotbar", "DropBox", "OpenDeposit", "Elevator", "BuyUpgrade", "ClaimDaily",
	"SellItems", "BuyCrate",
} do
	local r = Instance.new("RemoteFunction")
	r.Name = n
	r.Parent = remotes
end
for _, n in { "DigHit", "EndDig", "DigUpdate", "DigEnded", "State", "Notify", "MarkSeen" } do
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

-- Outils -------------------------------------------------------------------------
local function studs(part, faces, checker)
	for _, face in faces do
		local t = Instance.new("Texture")
		t.Name = "Studs"
		t.Texture = checker == "tiles" and TEX.floorTiles or checker and TEX.studsChecker or TEX.studs
		t.StudsPerTileU = checker and 16 or 8
		t.StudsPerTileV = checker and 16 or 8
		t.Face = face
		t.Parent = part
	end
	return part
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

-- Bloc décoratif à tenons sur toutes ses faces visibles (style briques de la référence)
local function brick(props)
	props.CanCollide = props.CanCollide ~= false
	return studs(P(props), ALL_FACES, false)
end

-- Cylindre vertical centré sur l'axe de la ville, dessus à la hauteur `top`
local function disc(name, radius, height, top, color, material, parent)
	return P({
		Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(0, top - height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent,
	})
end

-- Tenons sur un disque : les cylindres n'affichent pas bien les textures, on pave donc le disque
-- de dalles carrées (fines, non solides : on marche sur le disque lisse juste en dessous)
local function studDisc(name, radius, top, color, parent, innerRadius)
	local folder = Instance.new("Folder")
	folder.Name = name
	local tile = 16
	local n = math.ceil(radius / tile)
	for i = -n, n - 1 do
		for j = -n, n - 1 do
			local cx, cz = (i + 0.5) * tile, (j + 0.5) * tile
			local far = math.sqrt((math.abs(cx) + tile / 2) ^ 2 + (math.abs(cz) + tile / 2) ^ 2)
			local near = math.sqrt(math.max(0, math.abs(cx) - tile / 2) ^ 2 + math.max(0, math.abs(cz) - tile / 2) ^ 2)
			-- Seulement les dalles entièrement dans l'anneau (le bord rond reste lisse)
			if far <= radius and (not innerRadius or near >= innerRadius) then
				studs(P({ Name = "Tile", Size = Vector3.new(tile, 0.2, tile), CFrame = CFrame.new(cx, top - 0.1, cz), Color = tint(color), CanCollide = false, CanQuery = false, Parent = folder }), TOP, true)
			end
		end
	end
	folder.Parent = parent
	return folder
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

-- DÉCOR (classiques de musée + végétation en briques) -------------------------------
local function model(name, parent)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Squelette de dinosaure géant sur son socle (os en blocs)
local function dino(cf, parent)
	local m = model("DinoSkeleton", parent)
	local function L(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	brick({ Name = "Plinth", Size = Vector3.new(30, 1.5, 12), CFrame = L(0, GROUND + 0.75, 0), Color = COL.stoneDark, Parent = m })
	local function bone(name, size, c)
		P({ Name = name, Size = size, CFrame = c, Color = COL.bone, Parent = m })
	end
	-- Pattes
	for _, z in { -2.2, 2.2 } do
		bone("Leg", Vector3.new(1.4, 7, 1.4), L(-2, GROUND + 5, z) * CFrame.Angles(0, 0, math.rad(-12)))
		bone("Shin", Vector3.new(1.2, 6, 1.2), L(-1.2, GROUND + 4.5, z) * CFrame.Angles(0, 0, math.rad(20)))
		bone("Foot", Vector3.new(3, 0.8, 1.6), L(0, GROUND + 1.9, z))
	end
	-- Colonne vertébrale (du cou à la queue) + côtes
	local spine = { { 7, 13.5, 0.9 }, { 5, 12.6, 1.1 }, { 3, 11.6, 1.3 }, { 1, 11, 1.4 }, { -1, 10.8, 1.4 }, { -3, 10.6, 1.3 },
		{ -5, 10, 1.2 }, { -7, 9.2, 1.1 }, { -9, 8.2, 1 }, { -11, 7, 0.9 }, { -13, 5.8, 0.8 }, { -14.5, 4.8, 0.7 } }
	for i, s in spine do
		bone("Vertebra" .. i, Vector3.new(1.8, s[3] + 0.4, s[3] + 0.4), L(s[1], GROUND + s[2], 0))
	end
	for i, x in { 3, 1, -1, -3, -5 } do
		for _, z in { -1, 1 } do
			bone("Rib" .. i, Vector3.new(0.6, 4.2 - i * 0.3, 0.6), L(x, GROUND + 9 - i * 0.1, z * 1.6) * CFrame.Angles(math.rad(-z * 18), 0, 0))
		end
	end
	-- Crâne + mâchoire + dents
	bone("Skull", Vector3.new(5, 3, 3), L(10, GROUND + 15, 0))
	bone("Jaw", Vector3.new(4.4, 1, 2.6), L(10.4, GROUND + 13, 0) * CFrame.Angles(0, 0, math.rad(-12)))
	for i = 0, 3 do
		bone("Tooth", Vector3.new(0.4, 0.7, 0.4), L(9 + i, GROUND + 13.4, 1))
	end
	P({ Name = "Eye", Size = Vector3.new(1.1, 1.1, 3.1), CFrame = L(10.8, GROUND + 15.4, 0), Color = Color3.fromRGB(40, 40, 50), Parent = m })
	-- Petits bras
	for _, z in { -1.6, 1.6 } do
		bone("Arm", Vector3.new(0.5, 2.4, 0.5), L(5.5, GROUND + 10.8, z) * CFrame.Angles(0, 0, math.rad(40)))
	end
	local plate = P({ Name = "Plate", Size = Vector3.new(8, 2, 0.4), CFrame = L(0, GROUND + 1.5, -6.2), Color = COL.sign, Parent = m })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.Parent = plate
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 220, 90)
	t.Text = "T-REX · 66 million years"
	t.Parent = sg
	return m
end

-- Pyramide à degrés en briques
local function pyramid(cf, parent)
	local m = model("Pyramid", parent)
	local y = GROUND
	for i, s in { 24, 19, 14, 9, 4 } do
		brick({ Name = "Step" .. i, Size = Vector3.new(s, 3, s), CFrame = cf * CFrame.new(0, y + 1.5, 0), Color = COL.pyramid:Lerp(Color3.fromRGB(255, 230, 150), i * 0.06), Parent = m })
		y += 3
	end
	brick({ Name = "Gold", Size = Vector3.new(2, 1.5, 2), CFrame = cf * CFrame.new(0, y + 0.75, 0), Color = Color3.fromRGB(255, 205, 0), Parent = m })
	P({ Name = "Door", Size = Vector3.new(3, 3.4, 0.4), CFrame = cf * CFrame.new(0, GROUND + 1.7, -12.1), Color = Color3.fromRGB(70, 50, 30), CanCollide = false, Parent = m })
	return m
end

-- Grande tête de pierre (statue originale, style « île lointaine » en briques)
local function stoneHead(cf, parent)
	local m = model("StoneHead", parent)
	local function L(x, y, z)
		return cf * CFrame.new(x, GROUND + y, z)
	end
	brick({ Name = "Plinth", Size = Vector3.new(10, 1.5, 8), CFrame = L(0, 0.75, 0), Color = COL.stoneDark, Parent = m })
	brick({ Name = "Neck", Size = Vector3.new(6, 3, 5), CFrame = L(0, 3, 0.5), Color = COL.stone, Parent = m })
	brick({ Name = "Head", Size = Vector3.new(7, 11, 6), CFrame = L(0, 10, 0.5), Color = COL.stone, Parent = m })
	brick({ Name = "Brow", Size = Vector3.new(7.4, 1.4, 1.5), CFrame = L(0, 12.5, -2.9), Color = COL.stoneDark, Parent = m })
	brick({ Name = "Nose", Size = Vector3.new(1.8, 5, 2), CFrame = L(0, 9.6, -3.2), Color = COL.stone, Parent = m })
	brick({ Name = "Lips", Size = Vector3.new(3.5, 1, 1), CFrame = L(0, 6.2, -2.8), Color = COL.stoneDark, Parent = m })
	brick({ Name = "Hat", Size = Vector3.new(5.5, 2.4, 5.5), CFrame = L(0, 16.7, 0.5), Color = Color3.fromRGB(190, 90, 70), Parent = m })
	return m
end

-- Ruines : colonnes de marbre (une entière, une cassée, une tombée)
local function ruins(cf, parent)
	local m = model("Ruins", parent)
	local function column(x, z, h)
		brick({ Name = "Base", Size = Vector3.new(3.4, 1, 3.4), CFrame = cf * CFrame.new(x, GROUND + 0.5, z), Color = COL.marble, Parent = m })
		P({ Name = "Shaft", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, 2.4, 2.4), CFrame = cf * CFrame.new(x, GROUND + 1 + h / 2, z) * CFrame.Angles(0, 0, math.rad(90)), Color = COL.marble, Parent = m })
		if h > 8 then
			brick({ Name = "Capital", Size = Vector3.new(3.6, 1, 3.6), CFrame = cf * CFrame.new(x, GROUND + 1.5 + h, z), Color = COL.marble, Parent = m })
		end
	end
	column(-5, 0, 11)
	column(0, 1.5, 5)
	brick({ Name = "Base", Size = Vector3.new(3.4, 1, 3.4), CFrame = cf * CFrame.new(5, GROUND + 0.5, -1), Color = COL.marble, Parent = m })
	P({ Name = "Fallen", Shape = Enum.PartType.Cylinder, Size = Vector3.new(9, 2.4, 2.4), CFrame = cf * CFrame.new(7, GROUND + 1.2, 3) * CFrame.Angles(0, math.rad(30), 0), Color = COL.marble, Parent = m })
	return m
end

-- Arbre en briques (tronc + feuillage en cubes, comme la référence)
local function tree(cf, parent, s)
	s = s or 1
	local m = model("Tree", parent)
	brick({ Name = "Trunk", Size = Vector3.new(2.4, 9, 2.4) * s, CFrame = cf * CFrame.new(0, GROUND + 4.5 * s, 0), Color = COL.trunk, Parent = m })
	brick({ Name = "Leaves", Size = Vector3.new(11, 3, 11) * s, CFrame = cf * CFrame.new(0, GROUND + 10 * s, 0), Color = COL.leaves, CanCollide = false, Parent = m })
	brick({ Name = "Leaves", Size = Vector3.new(7, 3, 7) * s, CFrame = cf * CFrame.new(0, GROUND + 13 * s, 0), Color = COL.leaves2, CanCollide = false, Parent = m })
	brick({ Name = "Leaves", Size = Vector3.new(4, 2, 4) * s, CFrame = cf * CFrame.new(1 * s, GROUND + 15.5 * s, 0.5 * s), Color = COL.leaves, CanCollide = false, Parent = m })
	return m
end

local function bush(cf, parent)
	local m = model("Bush", parent)
	brick({ Name = "Leaf", Size = Vector3.new(1.6, 3.2, 1.6), CFrame = cf * CFrame.new(0, GROUND + 1.6, 0), Color = COL.leaves2, CanCollide = false, Parent = m })
	brick({ Name = "Leaf", Size = Vector3.new(1.6, 2.2, 1.6), CFrame = cf * CFrame.new(1.4, GROUND + 1.1, 0.6), Color = COL.leaves, CanCollide = false, Parent = m })
	return m
end

local function crate(cf, parent, s)
	s = s or 4
	local m = model("Crate", parent)
	brick({ Name = "Crate", Size = Vector3.one * s, CFrame = cf * CFrame.new(0, GROUND + s / 2, 0), Color = COL.crate, Parent = m })
	for _, a in { 45, -45 } do
		P({ Name = "Plank", Size = Vector3.new(s * 1.3, 0.5, s + 0.1), CFrame = cf * CFrame.new(0, GROUND + s / 2, 0) * CFrame.Angles(0, 0, math.rad(a)), Color = COL.crateDark, CanCollide = false, Parent = m })
	end
	return m
end

-- PLACE CENTRALE -----------------------------------------------------------------
local map = Instance.new("Folder")
map.Name = "Map"
map.Parent = W

-- ÎLE : le Baseplate devient la mer (plus basse), la ville est posée sur une île ronde bordée
-- de plage, avec des taches d'herbe plus claires et plus sombres (retour de l'auteur, 2026-11-30)
local base = W:FindFirstChild("Baseplate")
if base then
	base.Color = COL.water
	base.Material = Enum.Material.Glass
	base.Reflectance = 0.12
	base.CFrame = CFrame.new(0, GROUND - 2.5 - base.Size.Y / 2, 0)
	for _, c in base:GetChildren() do
		if c:IsA("Texture") then
			c:Destroy()
		end
	end
end
local ISLAND = 300
disc("Beach", ISLAND + 22, 6, GROUND - 0.7, COL.beach, Enum.Material.Sand, map)
disc("Island", ISLAND, 6, GROUND - 0.15, COL.ground, Enum.Material.Grass, map)
do
	local patches = Instance.new("Folder")
	patches.Name = "GrassPatches"
	local prng = Random.new(11)
	-- Une tache ne doit pas passer sous un terrain (elle transparaîtrait à travers le sol du musée)
	local function underPlot(a, r, size)
		for k = 0, 5 do
			local d = a - math.rad(-90 + k * 60)
			local along, side = r * math.cos(d), math.abs(r * math.sin(d))
			if along > CITY.sidewalkRadius - size and along < CITY.sidewalkRadius + CITY.plotD + size and side < CITY.plotW / 2 + size then
				return true
			end
		end
		return false
	end
	local placed, tries = 0, 0
	while placed < 70 and tries < 2000 do
		tries += 1
		local a = prng:NextNumber(0, math.pi * 2)
		local r = prng:NextNumber(CITY.sidewalkRadius + 8, ISLAND - 18)
		local size = prng:NextNumber(8, 22)
		if underPlot(a, r, size) then
			continue
		end
		placed += 1
		local i = placed
		local c = i % 2 == 0 and COL.grassDark or COL.grassLight
		P({
			Name = "Patch", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, size * 2, size * 2),
			CFrame = CFrame.new(math.cos(a) * r, GROUND - 0.12 + (i % 3) * 0.01, math.sin(a) * r) * CFrame.Angles(0, prng:NextNumber(0, math.pi), math.rad(90)),
			Color = tint(c, 0.08), Material = Enum.Material.Grass, CanCollide = false, CanQuery = false, Parent = patches,
		})
	end
	patches.Parent = map
end
task.wait()

disc("Sidewalk", CITY.sidewalkRadius, 1, GROUND - 0.05, COL.sidewalk, nil, map)
disc("Plaza", CITY.plazaRadius, 1, GROUND, COL.plaza, nil, map)
studDisc("PlazaStuds", CITY.plazaRadius - 1, GROUND + 0.02, COL.plaza, map, CITY.digRadius + 2)
task.wait()
-- Trottoir : anneau de dalles à tenons (comme le tapis), hauteurs alternées contre le scintillement
local sidewalkStuds = Instance.new("Folder")
sidewalkStuds.Name = "SidewalkStuds"
do
	local r0, r1 = CITY.plazaRadius + CITY.walkwayWidth, CITY.sidewalkRadius
	local count = 60
	local segLen = 2 * math.pi * r1 / count + 0.3
	for i = 1, count do
		local a = (i - 0.5) / count * math.pi * 2
		local pos = Vector3.new(math.cos(a) * (r0 + r1) / 2, GROUND - 0.12 + (i % 2) * 0.03, math.sin(a) * (r0 + r1) / 2)
		local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
		studs(P({ Name = "Tile", Size = Vector3.new(r1 - r0, 0.2, segLen), CFrame = CFrame.lookAt(pos, pos + tangent), Color = tint(COL.sidewalk, 0.05), CanCollide = false, CanQuery = false, Parent = sidewalkStuds }), TOP, false)
	end
end
sidewalkStuds.Parent = map
task.wait()
disc("DigRim", CITY.digRadius + 2, 1, GROUND + 0.3, COL.rim, Enum.Material.Wood, map)
local digSite = disc("DigSite", CITY.digRadius, 1, GROUND + 0.4, COL.sand, Enum.Material.Sand, map)
digSite:SetAttribute("Radius", CITY.digRadius)
billboard(digSite, "⛏️ FIND TREASURE", 16, 4, 8, Color3.fromRGB(255, 220, 90), 300)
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
-- horaire vu de dessus). CityService lui donne sa vitesse au lancement ; le client fait défiler les
-- flèches (texture « Arrows ») dans le sens du mouvement.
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
	local seg = P({
		Name = "Segment" .. i, Size = Vector3.new(CITY.walkwayWidth, 1, len), CFrame = CFrame.lookAt(pos, pos + tangent),
		Color = i % 2 == 0 and COL.walkA or COL.walkB, Parent = walkway,
	})
	local arrows = Instance.new("Texture")
	arrows.Name = "Arrows"
	arrows.Texture = TEX.chevron
	arrows.Face = Enum.NormalId.Top
	arrows.StudsPerTileU = CITY.walkwayWidth
	arrows.StudsPerTileV = 8
	arrows.Transparency = 0.15
	arrows.Parent = seg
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
	-- Mur du fond moins profond : le vendeur (CityService) se tient entre le mur et le comptoir
	local booth = brick({ Name = "Booth", Size = Vector3.new(20, 10, 4), CFrame = L(0, GROUND + 5, 5), Color = COL.wall, Parent = m })
	for _, x in { -9.5, 9.5 } do
		brick({ Name = "Side", Size = Vector3.new(1, 10, 4), CFrame = L(x, GROUND + 5, 1), Color = COL.wall, Parent = m })
	end
	brick({ Name = "Counter", Size = Vector3.new(20, 4, 3), CFrame = L(0, GROUND + 2, -2.5), Color = s.color, Parent = m })
	for _, x in { -9.5, 9.5 } do
		P({ Name = "Post", Size = Vector3.new(1, 10, 1), CFrame = L(x, GROUND + 5, -5.5), Color = COL.wall, Parent = m })
	end
	-- Auvent rayé
	for k = 0, 5 do
		P({ Name = "Awning", Size = Vector3.new(22 / 6, 1, 12), CFrame = L(-11 + 22 / 12 + k * 22 / 6, GROUND + 10.5, -0.5), Color = k % 2 == 0 and s.color or Color3.new(1, 1, 1), Parent = m })
	end
	billboard(marker("SignAnchor", L(0, GROUND + 11, -0.5), m), s.text, 18, 4.5, 4, Color3.new(1, 1, 1), 300)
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

-- Décor de la place : classiques de musée en grand, comme repères
local decor = Instance.new("Folder")
decor.Name = "Decor"
decor.Parent = map
local function facingCenter(deg, r)
	return CFrame.lookAt(polar(deg, r), Vector3.zero)
end
dino(facingCenter(0, 70), decor) -- de profil vers le centre, cartel lisible depuis la place
pyramid(facingCenter(-120, 72), decor)
stoneHead(facingCenter(165, 72), decor)
for _, deg in { -60, 60, 180 } do
	ruins(facingCenter(deg, 86), decor)
end
for _, deg in { -25, 25, -95, -145 } do
	tree(facingCenter(deg, 88), decor, 0.8)
	bush(facingCenter(deg + 6, 80), decor)
end
task.wait()


-- CLASSEMENTS : 3 grands panneaux en briques sur la place, face au point d'apparition.
-- LeaderboardService remplit les lignes (Row1..Row10 : Rank, Name, Value).
local boards = Instance.new("Folder")
boards.Name = "Leaderboards"
for i, def in {
	{ id = "visitors", title = "TOP VISITORS", sub = "visitors welcomed - all time", color = Color3.fromRGB(0, 170, 160), deg = 105 },
	{ id = "earned", title = "TOP MONEY", sub = "money earned - all time", color = Color3.fromRGB(60, 170, 60), deg = 120 },
	{ id = "likes", title = "TOP LIKES", sub = "museum likes - all time", color = Color3.fromRGB(220, 60, 90), deg = 135 },
} do
	local cf = facingCenter(def.deg, 92)
	local m = Instance.new("Model")
	m.Name = def.id
	local bw, bh, by = 19, 15, GROUND + 11
	local GOLDB = Color3.fromRGB(255, 190, 20)
	for _, x in { -bw / 2 + 1.5, bw / 2 - 1.5 } do
		brick({ Name = "Leg", Size = Vector3.new(2, by - bh / 2 - GROUND + 1, 2), CFrame = cf * CFrame.new(x, GROUND + (by - bh / 2 - GROUND) / 2, 0.4), Color = Color3.fromRGB(215, 170, 95), Parent = m })
	end
	local board = P({ Name = "Board", Size = Vector3.new(bw, bh, 0.8), CFrame = cf * CFrame.new(0, by, 0), Color = Color3.fromRGB(14, 60, 75), Parent = m })
	for _, f in { { 0, bh / 2, bw + 2, 1.2 }, { 0, -bh / 2, bw + 2, 1.2 }, { -bw / 2, 0, 1.2, bh }, { bw / 2, 0, 1.2, bh } } do
		brick({ Name = "Frame", Size = Vector3.new(f[3], f[4], 1.4), CFrame = cf * CFrame.new(f[1], by + f[2], -0.1), Color = GOLDB, Parent = m })
	end
	for _, c in { { -1, 1 }, { 1, 1 }, { -1, -1 }, { 1, -1 } } do
		brick({ Name = "Corner", Size = Vector3.new(2.2, 2.2, 1.8), CFrame = cf * CFrame.new(c[1] * bw / 2, by + c[2] * bh / 2, -0.15) * CFrame.Angles(0, 0, math.rad(45)), Color = def.color, Parent = m })
	end
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 30
	sg.Parent = board
	local function lbl(parent, name, text, pos, size, color, align, stroke)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Position = pos
		t.Size = size
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.Text = text
		t.TextColor3 = color
		t.TextXAlignment = align or Enum.TextXAlignment.Center
		if stroke then
			local st = Instance.new("UIStroke")
			st.Color = Color3.fromRGB(20, 12, 5)
			st.Thickness = stroke
			st.Parent = t
		end
		t.Parent = parent
		return t
	end
	lbl(sg, "Title", def.title, UDim2.fromScale(0.04, 0.02), UDim2.fromScale(0.92, 0.13), Color3.fromRGB(255, 225, 70), nil, 4)
	lbl(sg, "Sub", def.sub, UDim2.fromScale(0.1, 0.15), UDim2.fromScale(0.8, 0.055), Color3.fromRGB(190, 230, 225))
	local list = Instance.new("Frame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromScale(0.05, 0.23)
	list.Size = UDim2.fromScale(0.9, 0.74)
	list.Parent = sg
	for r = 1, 10 do
		local row = Instance.new("Frame")
		row.Name = "Row" .. r
		row.BackgroundTransparency = r % 2 == 0 and 1 or 0.85
		row.BackgroundColor3 = Color3.new(1, 1, 1)
		row.BorderSizePixel = 0
		row.Position = UDim2.fromScale(0, (r - 1) / 10)
		row.Size = UDim2.fromScale(1, 0.1)
		row.Parent = list
		local rankColor = r == 1 and Color3.fromRGB(255, 205, 40) or (r == 2 and Color3.fromRGB(220, 225, 235) or (r == 3 and Color3.fromRGB(235, 150, 80) or Color3.new(1, 1, 1)))
		lbl(row, "Rank", "#" .. r, UDim2.fromScale(0, 0.1), UDim2.fromScale(0.13, 0.8), rankColor, Enum.TextXAlignment.Left, 2)
		lbl(row, "Name", "", UDim2.fromScale(0.14, 0.1), UDim2.fromScale(0.56, 0.8), Color3.new(1, 1, 1), Enum.TextXAlignment.Left)
		lbl(row, "Value", "", UDim2.fromScale(0.7, 0.1), UDim2.fromScale(0.3, 0.8), Color3.fromRGB(255, 225, 70), Enum.TextXAlignment.Right)
	end
	m.PrimaryPart = board
	m.Parent = boards
end
boards.Parent = map
task.wait()

-- Entre les terrains : arbres, caisses, ruines, buissons (le monde ne doit plus paraître vide)
for k = 0, 5 do
	local deg = -60 + k * 60
	tree(facingCenter(deg, 150), decor, 1.1)
	crate(facingCenter(deg + 4, 172) * CFrame.Angles(0, math.rad(20), 0), decor, 4)
	crate(facingCenter(deg + 6, 176) * CFrame.Angles(0, math.rad(-10), 0), decor, 3)
	bush(facingCenter(deg - 5, 165), decor)
	if k % 2 == 0 then
		ruins(facingCenter(deg, 205), decor)
	else
		tree(facingCenter(deg - 4, 200), decor, 1.3)
	end
	tree(facingCenter(deg + 3, 245), decor, 1.2)
	bush(facingCenter(deg - 3, 228), decor)
	task.wait()
end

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
	local hallFront = front + CITY.yardD -- entrée du musée
	local hallBack = hallFront + CITY.hallD -- passage vers l'arrière-boutique
	local backEnd = hallBack + CITY.backD -- fond du terrain
	local hallZ = (hallFront + hallBack) / 2
	local hw = CITY.hallW / 2
	local H = CITY.hallH
	local wallY = GROUND + H / 2

	studs(P({ Name = "Lawn", Size = Vector3.new(CITY.plotW, 1, CITY.plotD), CFrame = L(0, GROUND - 0.55, 0), Color = tint(COL.lawn, 0.05), Parent = plot }), TOP, true)
	studs(P({ Name = "Path", Size = Vector3.new(12, 1, CITY.yardD), CFrame = L(0, GROUND - 0.5, front + CITY.yardD / 2), Color = COL.path, Parent = plot }), TOP, false)
	marker("SpawnPoint", L(0, GROUND, front + 6) * CFrame.Angles(0, math.pi, 0), plot) -- regarde le musée

	-- Salle du musée : sol à tenons, piliers et toit de couleur. Plus de vitres ni de murs : on passe
	-- partout (décision de l'auteur, 2026-11-30). Rien de la structure ne bloque le joueur ni la caméra.
	local floor = studs(P({ Name = "Floor", Size = Vector3.new(CITY.hallW, 1, CITY.hallD), CFrame = L(0, GROUND - 0.5, hallZ), Color = FLOOR_COLORS[idx], Parent = plot }), TOP, "tiles")
	plot.PrimaryPart = floor
	P({ Name = "FloorEdge", Size = Vector3.new(CITY.hallW + 1.2, 1, CITY.hallD + 1.2), CFrame = L(0, GROUND - 0.55, hallZ), Color = COL.steelDark, Material = Enum.Material.DiamondPlate, CanCollide = false, Parent = plot })

	local frame = Instance.new("Folder")
	frame.Name = "Frame"
	frame.Parent = plot
	local function deco(props)
		props.CanCollide = false
		props.CanQuery = false
		props.Parent = frame
		props.Material = props.Material or Enum.Material.Metal
		return P(props)
	end
	-- Charpente en acier (poteaux + poutres) ; le toit en tôle est posé par MuseumService au-dessus
	-- du dernier étage (il monte avec les étages)
	for _, x in { -hw, hw } do
		for _, z in { hallFront, hallZ, hallBack } do
			deco({ Name = "Pillar", Size = Vector3.new(1.6, H, 1.6), CFrame = L(x, wallY, z), Color = COL.steel })
			deco({ Name = "PillarFoot", Size = Vector3.new(2.6, 1, 2.6), CFrame = L(x, GROUND + 0.5, z), Color = COL.steelDark })
		end
	end
	local roofY = GROUND + H + 0.5
	for _, z in { hallFront + 1, hallBack - 1 } do
		deco({ Name = "RoofBeam", Size = Vector3.new(CITY.hallW + 1, 1, 2), CFrame = L(0, roofY, z), Color = COL.steelDark })
	end
	for _, x in { -hw + 1, hw - 1 } do
		deco({ Name = "RoofBeam", Size = Vector3.new(2, 1, CITY.hallD - 2), CFrame = L(x, roofY, hallZ), Color = COL.steelDark })
	end
	-- Portique d'entrée avec l'enseigne
	for _, x in { -9, 9 } do
		deco({ Name = "GatePost", Size = Vector3.new(1.6, 15, 1.6), CFrame = L(x, GROUND + 7.5, hallFront), Color = COL.steel })
	end
	local signW, signH, signY = 28, 8, GROUND + 15
	local sign = P({ Name = "Sign", Size = Vector3.new(signW, signH, 0.8), CFrame = L(0, signY, hallFront - 0.8), Color = Color3.fromRGB(0, 120, 125), CanCollide = false, CanQuery = false, Parent = plot })
	for _, f in { { 0, signH / 2, signW + 1.6, 0.8 }, { 0, -signH / 2, signW + 1.6, 0.8 }, { -signW / 2, 0, 0.8, signH }, { signW / 2, 0, 0.8, signH } } do
		studs(P({ Name = "SignFrame", Size = Vector3.new(f[3], f[4], 1.4), CFrame = L(f[1], signY + f[2], hallFront - 0.9), Color = Color3.fromRGB(255, 190, 20), CanCollide = false, CanQuery = false, Parent = plot }), ALL_FACES, false)
	end
	local sg = Instance.new("SurfaceGui")
	sg.Name = "SurfaceGui"
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 45
	sg.Parent = sign
	local function signText(name, text, y, h, color, stroke)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.AnchorPoint = Vector2.new(0.5, 0)
		t.Position = UDim2.fromScale(0.5, y)
		t.Size = UDim2.fromScale(0.92, h)
		t.Rotation = -2
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = color
		t.Text = text
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(40, 22, 8)
		st.Thickness = stroke
		st.LineJoinMode = Enum.LineJoinMode.Round
		st.Parent = t
		t.Parent = sg
		return t
	end
	signText("Title", "Available", 0.02, 0.44, Color3.fromRGB(255, 225, 70), 10)
	signText("Sub", "MUSEUM", 0.45, 0.3, Color3.new(1, 1, 1), 9)
	local info = signText("Info", "", 0.77, 0.19, Color3.fromRGB(255, 225, 70), 5)
	info.Rotation = 0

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

	-- Arbres et buissons sur la pelouse, de chaque côté de l'entrée
	for _, x in { -1, 1 } do
		tree(L(x * 42, 0, front + 8), plot, 0.8)
		bush(L(x * 44, 0, hallZ), plot)
		bush(L(x * 44, 0, hallBack + 20), plot)
	end

	-- Arrière-boutique : grande zone ouverte (sans murs), dépôt des box sur toute la largeur de la maison
	-- côté musée, emplacements de foreuses au fond
	local back = Instance.new("Folder")
	back.Name = "Backroom"
	back.Parent = plot
	local backZ = (hallBack + backEnd) / 2
	studs(P({ Name = "BackFloor", Size = Vector3.new(CITY.hallW, 1, CITY.backD), CFrame = L(0, GROUND - 0.5, backZ), Color = COL.backFloor, Parent = back }), TOP, "tiles")
	local depZ = hallBack + 1 + CITY.depositD / 2
	local deposit = studs(P({ Name = "BoxDeposit", Size = Vector3.new(CITY.hallW - 2, 0.2, CITY.depositD), CFrame = L(0, GROUND + 0.1, depZ), Color = Color3.fromRGB(0, 215, 255), Parent = back }), TOP, false)
	billboard(marker("DropLabel", L(0, GROUND + 4, depZ - 10), back), "📦 CRATE DROP", 14, 3.2, 0, Color3.fromRGB(0, 240, 255), 160)
	local deposits = Instance.new("Folder")
	deposits.Name = "Deposits"
	deposits.Parent = back
	deposit:SetAttribute("PlotIndex", idx)
	local drills = Instance.new("Folder")
	drills.Name = "DrillSlots"
	drills.Parent = back
	-- D1 (la moins chère) à GAUCHE vu depuis le musée (on regarde vers +Z : la gauche est +X)
	for i, x in { 24, 8, -8, -24 } do
		local slot = P({ Name = "D" .. i, Size = Vector3.new(12, 0.2, 12), CFrame = L(x, GROUND + 0.1, backEnd - 14), Color = Color3.fromRGB(255, 125, 0), Transparency = 0.2, Parent = drills })
		slot:SetAttribute("DrillIndex", i)
	end
	billboard(marker("DrillsLabel", L(0, GROUND + 8, backEnd - 14), back), "⚙️ DRILLS", 10, 2.5, 0, Color3.fromRGB(255, 165, 0), 120)
	crate(L(-40, 0, backEnd - 6), plot, 4)
	crate(L(40, 0, backEnd - 5) * CFrame.Angles(0, math.rad(25), 0), plot, 3.5)

	local floors = Instance.new("Folder")
	floors.Name = "Floors"
	floors.Parent = plot
	local items = Instance.new("Folder")
	items.Name = "Items"
	items.Parent = plot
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
