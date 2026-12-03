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
	backW = 96, -- arrière-boutique plus large que la maison : place pour les 4 grosses foreuses (2026-12-02)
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
	{ id = "BoxShop", text = "🪙 CRATE SHOP", color = Color3.fromRGB(170, 70, 255), angle = -60 },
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
	"PlaceItem", "StoreItem", "SetHotbar", "DropBox", "OpenDeposit", "Elevator", "BuyUpgrade", "ClaimDaily", "ClaimQuest",
	"SellItems", "BuyCrate", "BuyMagnet", "ClaimOffline", "CollectAll",
} do
	local r = Instance.new("RemoteFunction")
	r.Name = n
	r.Parent = remotes
end
for _, n in { "DigHit", "EndDig", "DigUpdate", "DigEnded", "State", "Notify", "MarkSeen", "Collected" } do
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

-- Cadeau géant (récompenses quotidiennes) : remplace le dinosaure et le bouton DAYPASS (retour de
-- l'auteur 2026-12-01). Rangé dans Map.Stalls comme un stand : CityService pose l'anneau au sol devant
-- (menu « daily ») et le vendeur debout sur le cadeau ; le client montre un « ! » quand c'est prêt.
-- Repère : -Z = vers le centre de la place.
local function giftStand(cf, parent)
	local m = model("Daily", parent)
	m:SetAttribute("Stall", "Daily")
	m:SetAttribute("KeeperColor", Color3.fromRGB(40, 140, 255)) -- haut bleu : ressort sur le rouge et l'or du cadeau
	local RED, GOLD = Color3.fromRGB(225, 45, 60), Color3.fromRGB(255, 200, 30)
	local S, H = 11, 7
	local box = brick({ Name = "Gift", Size = Vector3.new(S, H, S), CFrame = cf * CFrame.new(0, GROUND + H / 2, 0), Color = RED, Parent = m })
	-- Couvercle qui déborde un peu
	brick({ Name = "Lid", Size = Vector3.new(S + 1, 1.4, S + 1), CFrame = cf * CFrame.new(0, GROUND + H + 0.7, 0), Color = RED:Lerp(Color3.new(1, 1, 1), 0.08), Parent = m })
	-- Rubans en croix (sur les 4 faces et le couvercle)
	for _, rot in { 0, 90 } do
		local r = cf * CFrame.Angles(0, math.rad(rot), 0)
		P({ Name = "Ribbon", Size = Vector3.new(2, H + 1.5, S + 1.3), CFrame = r * CFrame.new(0, GROUND + (H + 1.5) / 2, 0), Color = GOLD, CanCollide = false, Parent = m })
	end
	-- Nœud derrière le vendeur : deux boucles penchées + le centre
	for _, side in { -1, 1 } do
		P({ Name = "Bow", Size = Vector3.new(3.2, 2.2, 1), CFrame = cf * CFrame.new(side * 1.7, GROUND + H + 2.4, 3.6) * CFrame.Angles(0, 0, math.rad(side * -25)), Color = GOLD, Parent = m })
	end
	P({ Name = "Knot", Size = Vector3.new(1.4, 1.4, 1.4), CFrame = cf * CFrame.new(0, GROUND + H + 1.9, 3.6), Color = GOLD, Parent = m })
	billboard(marker("SignAnchor", cf * CFrame.new(0, GROUND + H + 13, 0), m), "🎁 DAYPASS", 16, 4, 0, GOLD, 300)
	m.PrimaryPart = box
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

-- Déco des packs importés (ServerStorage.DecorPacks, sauvegardé dans la place ; pack « Luke's Studded Pack V2 »,
-- asset privé 86364425731585) : clone un des modèles `names` (tour à tour), mis à l'échelle s, posé au sol en cf.
-- Renvoie nil si le pack manque (la carte garde alors les arbres en cubes ci-dessous).
local packTurn = {}
local function packModel(label, names, cf, parent, s)
	local packs = game:GetService("ServerStorage"):FindFirstChild("DecorPacks")
	local studded = packs and packs:FindFirstChild("Studded")
	if not studded then
		return nil
	end
	packTurn[label] = (packTurn[label] or 0) % #names + 1
	local src = studded:FindFirstChild(names[packTurn[label]], true)
	if not src then
		return nil
	end
	local m = src:Clone()
	m.Name = label
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CastShadow = true
		end
	end
	if s and s ~= 1 then
		m:ScaleTo(m:GetScale() * s)
	end
	local box, size = m:GetBoundingBox()
	local yaw = CFrame.Angles(0, math.rad((packTurn[label] * 67) % 360), 0)
	m:PivotTo(cf * CFrame.new(0, GROUND + size.Y / 2, 0) * yaw * (box:Inverse() * m:GetPivot()))
	m.Parent = parent
	return m
end
local PACK_TREES = { "Tree 1", "Tree 3", "Tree 6", "Tree 2", "Tree 4", "Tree 7", "Tree 5" }
local PACK_BUSHES = { "Flower 1", "Mushroom", "Rock", "Flower 2", "Mossy Rock", "Flower 3", "Log" }

-- Arbre : modèle du pack à tenons s'il est là, sinon arbre en briques (tronc + feuillage en cubes)
local function tree(cf, parent, s)
	s = s or 1
	local packed = packModel("Tree", PACK_TREES, cf, parent, s)
	if packed then
		return packed
	end
	local m = model("Tree", parent)
	brick({ Name = "Trunk", Size = Vector3.new(2.4, 9, 2.4) * s, CFrame = cf * CFrame.new(0, GROUND + 4.5 * s, 0), Color = COL.trunk, Parent = m })
	brick({ Name = "Leaves", Size = Vector3.new(11, 3, 11) * s, CFrame = cf * CFrame.new(0, GROUND + 10 * s, 0), Color = COL.leaves, CanCollide = false, Parent = m })
	brick({ Name = "Leaves", Size = Vector3.new(7, 3, 7) * s, CFrame = cf * CFrame.new(0, GROUND + 13 * s, 0), Color = COL.leaves2, CanCollide = false, Parent = m })
	brick({ Name = "Leaves", Size = Vector3.new(4, 2, 4) * s, CFrame = cf * CFrame.new(1 * s, GROUND + 15.5 * s, 0.5 * s), Color = COL.leaves, CanCollide = false, Parent = m })
	return m
end

local function bush(cf, parent)
	local packed = packModel("Bush", PACK_BUSHES, cf, parent, 1)
	if packed then
		return packed
	end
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
			-- partie gauche (zone gaming + labo) : côté +X du terrain, jusqu'à plotW / 2 + 26
			local sx = r * math.sin(-d)
			if along > CITY.sidewalkRadius + 8 - size and along < CITY.sidewalkRadius + CITY.yardD + CITY.hallD + 6 + size and sx > 0 and sx < CITY.plotW / 2 + 26 + size then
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

-- MONTAGNES : anneau de plateaux rocheux à strates colorées (style « mesa »), sortis de la mer
-- autour de l'île, pour un sentiment de vallée fermée (demandes de l'auteur, 2026-12-01 : « encore plus
-- imposant », on ne doit pas voir le fond bleu entre les montagnes, cactus et arbres).
-- Les strates dépendent de l'altitude seule : les bandes se suivent d'une montagne à l'autre.
-- 3 rangées : avant (r ≈ 430, en gradins, pied de sable rouge à cactus), arrière (r ≈ 530, haute),
-- et un rempart continu (r ≈ 640, segments qui se chevauchent) qui ferme tout l'horizon.
do
	local mountains = Instance.new("Folder")
	mountains.Name = "Mountains"
	mountains.Parent = map
	local STRATA = {
		Color3.fromRGB(214, 112, 52), -- orange
		Color3.fromRGB(236, 212, 178), -- crème
		Color3.fromRGB(184, 64, 46), -- rouge
		Color3.fromRGB(230, 168, 56), -- ocre jaune
		Color3.fromRGB(204, 138, 106), -- terre cuite claire
		Color3.fromRGB(126, 78, 52), -- brun
		Color3.fromRGB(236, 212, 178), -- crème
		Color3.fromRGB(214, 112, 52), -- orange
		Color3.fromRGB(222, 150, 140), -- rose
		Color3.fromRGB(164, 126, 120), -- gris mauve
	}
	local STRATA_H = { 10, 4, 8, 3, 7, 6, 3, 11, 4, 7 }
	local BASE_Y = GROUND - 5 -- sous la surface de la mer
	-- Bandes [bas, haut, couleur] jusqu'à 400 studs, communes à toutes les montagnes
	local bands = {}
	do
		local y, i = BASE_Y, 0
		while y < 400 do
			local k = i % #STRATA + 1
			bands[#bands + 1] = { y, y + STRATA_H[k], STRATA[k] }
			y += STRATA_H[k]
			i += 1
		end
	end
	local DRY_GRASS = Color3.fromRGB(128, 150, 64)
	local SHRUB = Color3.fromRGB(70, 118, 44)
	local RED_SAND = Color3.fromRGB(198, 108, 62)
	local CACTUS = Color3.fromRGB(78, 150, 62)
	local BARK = Color3.fromRGB(112, 96, 86)
	local CANOPY = Color3.fromRGB(104, 150, 46)
	local rng = Random.new(2026)

	-- Cactus en blocs : tronc + 0 à 2 bras coudés (cf = pied du cactus)
	local function cactus(cf, h, parent)
		local m = Instance.new("Model")
		m.Name = "Cactus"
		local c = tint(CACTUS, 0.08)
		P({ Name = "Trunk", Size = Vector3.new(2.6, h, 2.6), CFrame = cf * CFrame.new(0, h / 2, 0), Color = c, Material = Enum.Material.Grass, Parent = m })
		P({ Name = "Tip", Size = Vector3.new(1.8, 0.8, 1.8), CFrame = cf * CFrame.new(0, h + 0.4, 0), Color = c, Material = Enum.Material.Grass, Parent = m })
		for _, side in { -1, 1 } do
			if rng:NextNumber() < 0.7 then
				local y = rng:NextNumber(h * 0.35, h * 0.6)
				local up = rng:NextNumber(3, h * 0.45)
				P({ Name = "Arm", Size = Vector3.new(3, 1.8, 1.8), CFrame = cf * CFrame.new(side * 2.6, y, 0), Color = c, Material = Enum.Material.Grass, Parent = m })
				P({ Name = "Arm", Size = Vector3.new(1.8, up, 1.8), CFrame = cf * CFrame.new(side * 3.6, y + up / 2 - 0.9, 0), Color = c, Material = Enum.Material.Grass, Parent = m })
			end
		end
		m.Parent = parent
	end

	-- Arbre de savane (acacia) : tronc penché, branche, couronne plate à deux étages
	local function acacia(cf, s, parent)
		local m = Instance.new("Model")
		m.Name = "Acacia"
		local lean = rng:NextNumber(-1, 1) * 2.5 * s
		P({ Name = "Trunk", Size = Vector3.new(1.6 * s, 6 * s, 1.6 * s), CFrame = cf * CFrame.new(lean / 2, 3 * s, 0) * CFrame.Angles(0, 0, math.atan2(-lean, 6 * s)), Color = BARK, Material = Enum.Material.Wood, Parent = m })
		P({ Name = "Trunk", Size = Vector3.new(1.4 * s, 3 * s, 1.4 * s), CFrame = cf * CFrame.new(lean, 7.2 * s, 0), Color = BARK, Material = Enum.Material.Wood, Parent = m })
		local c = tint(CANOPY, 0.08)
		P({ Name = "Canopy", Size = Vector3.new(14 * s, 2 * s, 12 * s), CFrame = cf * CFrame.new(lean, 9.4 * s, 0), Color = c, Material = Enum.Material.Grass, Parent = m })
		P({ Name = "Canopy", Size = Vector3.new(8 * s, 1.6 * s, 7 * s), CFrame = cf * CFrame.new(lean + rng:NextNumber(-2, 2) * s, 11.2 * s, rng:NextNumber(-1.5, 1.5) * s), Color = tint(c, 0.06), Material = Enum.Material.Grass, Parent = m })
		m.Parent = parent
	end

	-- Une butte : bandes empilées, qui rentrent par endroits (gradins décalés d'un côté à l'autre).
	-- `far` : sans ombre (rangées lointaines) ; `trees` : acacias et cactus sur le sommet
	local function butte(cf, w, d, h, stepChance, parent, far, trees)
		local x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
		local top = BASE_Y + h
		for _, b in bands do
			if b[1] >= top then
				break
			end
			local y1 = math.min(b[2], top)
			if b[1] > BASE_Y + 6 and rng:NextNumber() < stepChance then
				x0 += rng:NextNumber(0, 7)
				x1 -= rng:NextNumber(0, 7)
				z0 += rng:NextNumber(0, 7)
				z1 -= rng:NextNumber(0, 7)
				if x1 - x0 < 16 or z1 - z0 < 16 then
					top = b[1] -- trop étroit : le sommet s'arrête là
					break
				end
			end
			P({
				Name = "Strata", Size = Vector3.new(x1 - x0, y1 - b[1], z1 - z0),
				CFrame = cf * CFrame.new((x0 + x1) / 2, (b[1] + y1) / 2, (z0 + z1) / 2),
				Color = tint(b[3], 0.04), Material = Enum.Material.Sandstone, CastShadow = not far, Parent = parent,
			})
		end
		-- Sommet plat d'herbe sèche avec buissons, et acacias / cactus sur les rangées proches
		P({
			Name = "Top", Size = Vector3.new(x1 - x0, 1, z1 - z0), CFrame = cf * CFrame.new((x0 + x1) / 2, top + 0.5, (z0 + z1) / 2),
			Color = tint(DRY_GRASS, 0.06), Material = Enum.Material.Grass, CastShadow = not far, Parent = parent,
		})
		local function spot(margin)
			return cf * CFrame.new(rng:NextNumber(x0 + margin, x1 - margin), top + 1, rng:NextNumber(z0 + margin, z1 - margin)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		end
		for _ = 1, rng:NextInteger(far and 0 or 1, 3) do
			local s = rng:NextNumber(3, 6)
			P({
				Name = "Shrub", Size = Vector3.new(s, s * 0.7, s), CFrame = spot(s) * CFrame.new(0, s * 0.35, 0),
				Color = tint(SHRUB, 0.1), Material = Enum.Material.Grass, CanCollide = false, CastShadow = not far, Parent = parent,
			})
		end
		if trees then
			for _ = 1, rng:NextInteger(1, 3) do
				local s = rng:NextNumber(1.1, 1.6)
				if (x1 - x0) > 16 * s and (z1 - z0) > 14 * s then
					acacia(spot(8 * s), s, parent)
				end
			end
			for _ = 1, rng:NextInteger(0, 2) do
				cactus(spot(4), rng:NextNumber(7, 13), parent)
			end
		end
	end

	-- Massif : plusieurs buttes serrées, face au centre (repère local : -Z = vers l'île)
	local function massif(name, deg, r, hMin, hMax, count, stepChance, opts)
		local m = Instance.new("Model")
		m.Name = name
		m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		m.LevelOfDetail = Enum.ModelLevelOfDetail.StreamingMesh -- silhouette gardée de loin sur mobile
		local cf = CFrame.lookAt(polar(deg, r, 0), Vector3.new(0, 0, 0)) * CFrame.Angles(0, math.rad(rng:NextNumber(-8, 8)), 0)
		for k = 1, count do
			local w, d = rng:NextNumber(60, 105), rng:NextNumber(55, 95)
			local off = CFrame.new(rng:NextNumber(-45, 45), 0, rng:NextNumber(-20, 25)) * CFrame.Angles(0, math.rad(rng:NextNumber(-12, 12)), 0)
			butte(cf * off, w, d, rng:NextNumber(hMin, hMax) * (k == 1 and 1 or 0.8), stepChance, m, opts.far, opts.trees)
		end
		if opts.skirt then
			-- Pied de sable rouge côté île (la montagne ne sort pas de l'eau comme un mur), avec cactus
			P({
				Name = "RedSand", Size = Vector3.new(170, 3, 50), CFrame = cf * CFrame.new(0, BASE_Y + 3.8, -62),
				Color = tint(RED_SAND, 0.05), Material = Enum.Material.Sand, Parent = m,
			})
			for _ = 1, rng:NextInteger(2, 4) do
				cactus(cf * CFrame.new(rng:NextNumber(-75, 75), BASE_Y + 5.3, rng:NextNumber(-85, -77)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), rng:NextNumber(6, 12), m)
			end
			if rng:NextNumber() < 0.5 then
				acacia(cf * CFrame.new(rng:NextNumber(-60, 60), BASE_Y + 5.3, -80), rng:NextNumber(1, 1.4), m)
			end
		end
		m.Parent = mountains
		task.wait()
	end

	local FRONT, BACK, WALL = 22, 20, 36
	for i = 1, FRONT do
		massif("Front" .. i, (i - 1) * 360 / FRONT + rng:NextNumber(-3, 3), rng:NextNumber(425, 445), 55, 130, rng:NextInteger(2, 4), 0.45, { skirt = true, trees = true })
	end
	for i = 1, BACK do
		massif("Back" .. i, (i - 0.5) * 360 / BACK + rng:NextNumber(-4, 4), rng:NextNumber(520, 545), 150, 250, rng:NextInteger(2, 3), 0.3, { far = true })
	end
	-- Rempart : un segment large par pas d'angle, assez large pour chevaucher ses voisins → aucun
	-- trou jusqu'à 200 studs de haut au moins (gradins rares)
	for i = 1, WALL do
		local m = Instance.new("Model")
		m.Name = "Wall" .. i
		m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		m.LevelOfDetail = Enum.ModelLevelOfDetail.StreamingMesh
		local r = 650
		local cf = CFrame.lookAt(polar((i - 1) * 360 / WALL, r, 0), Vector3.new(0, 0, 0))
		local arc = 2 * math.pi * r / WALL
		butte(cf, arc * 1.7, 110, rng:NextNumber(230, 330), 0.12, m, true, false)
		m.Parent = mountains
		task.wait()
	end
end

-- Cactus et acacias sur la plage, entre les terrains (jamais devant un musée)
do
	local beachDeco = Instance.new("Folder")
	beachDeco.Name = "BeachDeco"
	local rng = Random.new(77)
	local CACTUS = Color3.fromRGB(78, 150, 62)
	local function cactus(cf, h)
		local c = tint(CACTUS, 0.08)
		P({ Name = "Cactus", Size = Vector3.new(2.4, h, 2.4), CFrame = cf * CFrame.new(0, h / 2, 0), Color = c, Material = Enum.Material.Grass, Parent = beachDeco })
		for _, side in { -1, 1 } do
			if rng:NextNumber() < 0.7 then
				local y, up = rng:NextNumber(h * 0.35, h * 0.6), rng:NextNumber(2.5, h * 0.4)
				P({ Name = "Arm", Size = Vector3.new(2.8, 1.6, 1.6), CFrame = cf * CFrame.new(side * 2.4, y, 0), Color = c, Material = Enum.Material.Grass, Parent = beachDeco })
				P({ Name = "Arm", Size = Vector3.new(1.6, up, 1.6), CFrame = cf * CFrame.new(side * 3.4, y + up / 2 - 0.8, 0), Color = c, Material = Enum.Material.Grass, Parent = beachDeco })
			end
		end
	end
	for k = 0, 5 do
		local mid = -90 + k * 60 + 30 -- milieu entre deux terrains
		for _ = 1, 4 do
			local deg = mid + rng:NextNumber(-14, 14)
			cactus(CFrame.new(polar(deg, rng:NextNumber(292, 316), GROUND - 0.8)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), rng:NextNumber(5, 10))
		end
	end
	beachDeco.Parent = map
end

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
do -- Panneau du bac : « ⛏️ DIG » + coffre (montrer plutôt qu'écrire, comme le bouton et le bandeau)
	local sign = billboard(digSite, "⛏️ DIG", 13, 4, 8, Color3.fromRGB(255, 220, 90), 300)
	sign.Name = "DigSign"
	sign.TextLabel.Size = UDim2.fromScale(0.68, 1)
	local chest = Instance.new("ImageLabel")
	chest.Name = "Chest"
	chest.BackgroundTransparency = 1
	chest.Image = Config.Icons.hud_box
	chest.ScaleType = Enum.ScaleType.Fit
	chest.AnchorPoint = Vector2.new(1, 0.5)
	chest.Position = UDim2.fromScale(1, 0.5)
	chest.Size = UDim2.fromScale(0.27, 0.85)
	chest.Parent = sign
end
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
giftStand(facingCenter(0, 68), map:FindFirstChild("Stalls")) -- à la place de l'ancien dinosaure
-- (pyramide passée de -120° à 84° et arbres de -95° / -145° retirés : place libre pour l'arène des boss, 2026-12-03)
pyramid(facingCenter(84, 78), decor)
stoneHead(facingCenter(165, 72), decor)
for _, deg in { -60, 60, 180 } do
	ruins(facingCenter(deg, 86), decor)
end
for _, deg in { -25, 25 } do
	tree(facingCenter(deg, 88), decor, 0.8)
	bush(facingCenter(deg + 6, 80), decor)
end
task.wait()

-- ARÈNE DES BOSS (demande de l'auteur 2026-12-03, Config.Bosses, BossService) : entre le stand Upgrades (180°) et le
-- Crate Shop (-60°), 4 postes côte à côte face au centre. Repère local : -Z = vers le centre de la place.
-- Chaque poste : grand écran (le client y dessine SON état : nom, seuil, récompense, 🔒 / ⚔️ / ✅), boss en briques
-- debout devant, table, tabouret `BossSeat` (le joueur s'y assoit pendant le combat), anneau `Ring` au sol (y entrer
-- lance le combat si le compteur 🎮 atteint le seuil).
local BOSS_LOOKS = {
	-- skin, haut, bas, détails (fonction qui ajoute les pièces propres au boss)
	{ skin = Color3.fromRGB(250, 190, 60), top = Color3.fromRGB(255, 235, 170), legs = Color3.fromRGB(250, 190, 60) }, -- BOWSBLOX
	{ skin = Color3.fromRGB(150, 95, 200), top = Color3.fromRGB(255, 200, 40), legs = Color3.fromRGB(40, 70, 160) }, -- THARNOS
	{ skin = Color3.fromRGB(245, 245, 245), top = Color3.fromRGB(120, 50, 170), legs = Color3.fromRGB(120, 50, 170) }, -- JOKKER
	{ skin = Color3.fromRGB(235, 190, 150), top = Color3.fromRGB(120, 125, 135), legs = Color3.fromRGB(40, 40, 50) }, -- CUBEMAN
}
local function bossFigure(cf, i, parent)
	local look = BOSS_LOOKS[i]
	local m = model("Figure", parent)
	local function part(name, size, x, y, z, color, props)
		local p = P({ Name = name, Size = size, CFrame = cf * CFrame.new(x, GROUND + y, z), Color = color, Parent = m })
		for k, v in props or {} do
			p[k] = v
		end
		return p
	end
	-- corps : 1,6 × la taille d'un joueur (≈ 8 studs)
	for _, x in { -1, 1 } do
		part("Leg", Vector3.new(1.6, 3.4, 1.8), x * 0.95, 1.7, 0, look.legs)
		part("Arm", Vector3.new(1.4, 3.4, 1.6), x * 2.75, 5.0, 0, look.skin)
	end
	local torso = part("Torso", Vector3.new(4, 3.6, 2), 0, 5.2, 0, look.top)
	local headSize = i == 4 and 3.4 or 2.6
	local head = part("Head", Vector3.new(headSize, headSize, headSize), 0, 7 + headSize / 2, 0, look.skin)
	for _, x in { -1, 1 } do -- yeux (face -Z = vers le joueur)
		part("Eye", Vector3.new(0.45, 0.6, 0.1), x * headSize * 0.2, 7 + headSize * 0.6, -headSize / 2 - 0.05, Color3.fromRGB(20, 20, 25), { CanCollide = false })
	end
	local hy, top = 7 + headSize / 2, 7 + headSize
	if i == 1 then -- BOWSBLOX : carapace verte à pointes, crinière rouge, cornes, ventre clair
		part("Shell", Vector3.new(4.6, 4.2, 1.8), 0, 5.2, 1.8, Color3.fromRGB(60, 160, 60))
		for _, y in { 4.2, 6.2 } do
			for _, x in { -1.3, 1.3 } do
				part("Spike", Vector3.new(0.8, 0.8, 0.9), x, y, 3.05, Color3.fromRGB(250, 250, 240))
			end
		end
		part("Mane", Vector3.new(3, 1, 2.8), 0, top + 0.3, 0.3, Color3.fromRGB(230, 60, 40))
		for _, x in { -1, 1 } do
			part("Horn", Vector3.new(0.5, 1.2, 0.5), x * 1.1, top + 0.9, -0.6, Color3.fromRGB(250, 250, 240))
		end
		part("Snout", Vector3.new(1.8, 1, 0.8), 0, hy - 0.6, -headSize / 2 - 0.35, Color3.fromRGB(255, 225, 140))
	elseif i == 2 then -- THARNOS : armure dorée, gros gant doré, menton strié
		part("Helmet", Vector3.new(2.8, 0.6, 2.8), 0, top + 0.1, 0, Color3.fromRGB(255, 200, 40))
		part("Gauntlet", Vector3.new(1.9, 1.9, 2), 2.75, 3.1, 0, Color3.fromRGB(255, 205, 50), { Material = Enum.Material.Neon })
		for k = 0, 3 do
			part("Chin", Vector3.new(1.6, 0.15, 0.1), 0, hy - 0.4 - k * 0.25, -headSize / 2 - 0.05, Color3.fromRGB(110, 70, 160), { CanCollide = false })
		end
	elseif i == 3 then -- JOKKER : cheveux verts, grand sourire rouge, nœud orange
		part("Hair", Vector3.new(2.9, 1, 2.9), 0, top + 0.3, 0.1, Color3.fromRGB(60, 200, 80))
		part("Smile", Vector3.new(1.8, 0.35, 0.1), 0, hy - 0.55, -headSize / 2 - 0.05, Color3.fromRGB(220, 30, 40), { CanCollide = false })
		part("Tie", Vector3.new(1.2, 0.6, 0.2), 0, 6.6, -1.1, Color3.fromRGB(255, 140, 30))
	else -- CUBEMAN : grosse tête cube, chapeau noir, barbe
		part("HatBrim", Vector3.new(4.4, 0.3, 4.4), 0, top + 0.15, 0, Color3.fromRGB(25, 25, 30))
		part("Hat", Vector3.new(3, 1.4, 3), 0, top + 1, 0, Color3.fromRGB(25, 25, 30))
		part("Beard", Vector3.new(2.6, 1.1, 0.3), 0, hy - 1.05, -headSize / 2 - 0.1, Color3.fromRGB(110, 70, 40), { CanCollide = false })
	end
	m.PrimaryPart = torso
	return m, head
end

local arenaFolder = Instance.new("Folder")
arenaFolder.Name = "Arena"
for i, def in Config.Bosses do
	local deg = -142.5 + (i - 1) * 15
	local cf = facingCenter(deg, 80)
	local function L(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	local m = Instance.new("Model")
	m.Name = "Boss" .. i
	m:SetAttribute("Boss", i)
	-- Estrade en briques sous le boss et l'écran
	brick({ Name = "Stage", Size = Vector3.new(16, 1, 10), CFrame = L(0, GROUND + 0.5, 3), Color = tint(def.color:Lerp(Color3.new(0.35, 0.3, 0.3), 0.55), 0.03), Parent = m })
	-- Écran : face -Z (vers la place) ; le client y pose sa SurfaceGui. Assez haut pour que le boss (≈ 11 studs) ne
	-- cache pas son bas (bandeau d'état, récompense)
	local SCREEN_Y = 18
	local screen = P({ Name = "Screen", Size = Vector3.new(13, 9, 0.6), CFrame = L(0, GROUND + SCREEN_Y, 7), Color = Color3.fromRGB(6, 30, 60), Material = Enum.Material.SmoothPlastic, Parent = m })
	screen:SetAttribute("Boss", i)
	for _, f in { { 0, 4.9, 14.6, 1 }, { 0, -4.9, 14.6, 1 }, { -6.8, 0, 1, 10.8 }, { 6.8, 0, 1, 10.8 } } do
		brick({ Name = "ScreenFrame", Size = Vector3.new(f[3], f[4], 1.2), CFrame = L(f[1], GROUND + SCREEN_Y + f[2], 7.1), Color = Color3.fromRGB(45, 45, 55), Parent = m })
	end
	for _, x in { -4.5, 4.5 } do
		brick({ Name = "ScreenLeg", Size = Vector3.new(1.2, SCREEN_Y - 4.5, 1.2), CFrame = L(x, GROUND + (SCREEN_Y - 4.5) / 2, 7.2), Color = Color3.fromRGB(45, 45, 55), Parent = m })
	end
	-- Boss debout sur l'estrade, devant l'écran, tourné vers le joueur
	bossFigure(L(0, 1, 3), i, m)
	-- Table orange entre le boss et le joueur
	brick({ Name = "Table", Size = Vector3.new(9, 0.8, 3.4), CFrame = L(0, GROUND + 3.2, -3.2), Color = Color3.fromRGB(235, 100, 40), Parent = m })
	for _, x in { -3.8, 3.8 } do
		for _, z in { -1.3, 1.3 } do
			brick({ Name = "TableLeg", Size = Vector3.new(0.8, 2.8, 0.8), CFrame = L(x, GROUND + 1.4, -3.2 + z), Color = Color3.fromRGB(200, 80, 30), Parent = m })
		end
	end
	-- Tabouret : le joueur assis regarde le boss (+Z)
	brick({ Name = "Stool", Size = Vector3.new(2.6, 2, 2.6), CFrame = L(0, GROUND + 1, -6.4), Color = Color3.fromRGB(70, 60, 80), Parent = m })
	local seat = Instance.new("Seat")
	seat.Name = "BossSeat"
	seat.Anchored = true
	seat.Size = Vector3.new(2.4, 0.4, 2.4)
	seat.CFrame = L(0, GROUND + 2.2, -6.4) * CFrame.Angles(0, math.pi, 0)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.Disabled = true
	seat.Parent = m
	-- Anneau au sol devant le poste (couleur de la difficulté)
	local ring = P({
		Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, Config.Boss.ringRadius * 2, Config.Boss.ringRadius * 2),
		CFrame = L(0, GROUND + 0.12, -11) * CFrame.Angles(0, 0, math.rad(90)), Color = def.color, Material = Enum.Material.Neon,
		Transparency = 0.35, CanCollide = false, CanQuery = false, Parent = m,
	})
	ring:SetAttribute("Radius", Config.Boss.ringRadius)
	m.PrimaryPart = screen
	m.Parent = arenaFolder
end
arenaFolder.Parent = map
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
	-- (décalés vers le terrain suivant : la partie gauche de chaque musée, zone gaming + labo, occupe l'autre côté)
	tree(facingCenter(deg - 6, 150), decor, 1.1)
	crate(facingCenter(deg - 4, 172) * CFrame.Angles(0, math.rad(20), 0), decor, 4)
	crate(facingCenter(deg - 8, 176) * CFrame.Angles(0, math.rad(-10), 0), decor, 3)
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
	-- Poutres (0,7 de haut) accrochées sous le plafond : celui-ci est une plaque à part, posée par MuseumService
	-- (étage 2 ou toit) de N-1,2 à N-0,6, N = GROUND + H + 1 (voir MuseumService, ÉTAGES ; 2026-12-03)
	local roofY = GROUND + H - 0.55
	for _, z in { hallFront + 1, hallBack - 1 } do
		deco({ Name = "RoofBeam", Size = Vector3.new(CITY.hallW + 1, 0.7, 2), CFrame = L(0, roofY, z), Color = COL.steelDark })
	end
	for _, x in { -hw + 1, hw - 1 } do
		deco({ Name = "RoofBeam", Size = Vector3.new(2, 0.7, CITY.hallD - 2), CFrame = L(x, roofY, hallZ), Color = COL.steelDark })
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

	-- Arbres et buissons sur la pelouse (côté +X : la partie gauche, zone gaming + labo, prend la place)
	tree(L(-42, 0, front + 8), plot, 0.8)
	bush(L(-44, 0, hallZ), plot)
	for _, x in { -1, 1 } do
		bush(L(x * (CITY.backW / 2 + 2), 0, hallBack + 20), plot) -- (au bord de l'arrière-boutique élargie)
	end

	-- Anneau au sol (zone d'action) : y entrer ouvre un menu (attributs Panel et Radius, comme les stands).
	-- dashColor : couleur des pointillés (blanc par défaut, sur le tapis violet du canapé) ; sur le sol
	-- blanc du labo, pointillés violets lumineux + disque plus marqué (retour de l'auteur 2026-12-01)
	local function ring(name, cx, cz, r, color, parent, dashColor, discTransparency)
		local m = Instance.new("Model")
		m.Name = name
		local disc0 = P({ Name = "Disc", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, r * 2, r * 2), CFrame = L(cx, GROUND + 0.05, cz) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Material = Enum.Material.Neon, Transparency = discTransparency or 0.85, CanCollide = false, CanQuery = false, CanTouch = false, Parent = m })
		local n = 16
		for i = 1, n do
			local a = (i - 0.5) / n * math.pi * 2
			local pos = L(cx + math.cos(a) * r, GROUND + 0.12, cz + math.sin(a) * r)
			P({ Name = "Dash", Size = Vector3.new(0.9, 0.25, 2 * math.pi * r / n * 0.55), CFrame = pos * CFrame.Angles(0, -a, 0), Color = dashColor or Color3.new(1, 1, 1), Material = dashColor and Enum.Material.Neon or Enum.Material.SmoothPlastic, CanCollide = false, CanQuery = false, CanTouch = false, Parent = m })
		end
		m.PrimaryPart = disc0
		m:SetAttribute("Radius", r)
		m.Parent = parent
		return m
	end

	-- TOTEM DU MUSÉE (demande de l'auteur 2026-12-01) : à gauche de l'entrée vue de la place (côté +X),
	-- dans l'allée devant le musée. Gère le musée : trésors exposés, ouvriers, prestige. Entrer dans son
	-- anneau ouvre le menu « My Museum » (Panel = "museum") ; l'icône 🔄 Prestige flotte au-dessus.
	do
		local totem = Instance.new("Folder")
		totem.Name = "Totem"
		totem.Parent = plot
		local tx, tz = 17, hallFront - 1 -- (anneau : de hallFront - 15 à hallFront - 4, socle juste derrière)
		local TEAL, GOLD = Color3.fromRGB(0, 120, 125), Color3.fromRGB(255, 190, 20)
		brick({ Name = "Base", Size = Vector3.new(6, 1.2, 6), CFrame = L(tx, GROUND + 0.6, tz), Color = COL.steelDark, Parent = totem })
		brick({ Name = "Pillar", Size = Vector3.new(4.4, 11, 4.4), CFrame = L(tx, GROUND + 6.7, tz), Color = TEAL, Parent = totem })
		brick({ Name = "Cap", Size = Vector3.new(6, 1.2, 6), CFrame = L(tx, GROUND + 12.8, tz), Color = GOLD, Parent = totem })
		-- Écran tourné vers la place : 🏛️ + MY MUSEUM (même titre que le menu)
		local screen = P({ Name = "Screen", Size = Vector3.new(5.6, 5.6, 0.5), CFrame = L(tx, GROUND + 8, tz - 2.4), Color = Color3.fromRGB(28, 32, 70), CanCollide = false, CanQuery = false, Parent = totem })
		for _, f in { { 0, 3, 6.4, 0.5 }, { 0, -3, 6.4, 0.5 }, { -3, 0, 0.5, 6.4 }, { 3, 0, 0.5, 6.4 } } do
			P({ Name = "ScreenFrame", Size = Vector3.new(f[3], f[4], 0.7), CFrame = L(tx + f[1], GROUND + 8 + f[2], tz - 2.5), Color = GOLD, CanCollide = false, CanQuery = false, Parent = totem })
		end
		local sg = Instance.new("SurfaceGui")
		sg.Name = "SurfaceGui"
		sg.Face = Enum.NormalId.Front
		sg.LightInfluence = 0
		sg.PixelsPerStud = 40
		sg.Parent = screen
		for _, t in { { "Icon", "🏛️", 0.04, 0.6, Color3.new(1, 1, 1) }, { "Title", "MY MUSEUM", 0.66, 0.28, Color3.fromRGB(255, 225, 70) } } do
			local lbl = Instance.new("TextLabel")
			lbl.Name = t[1]
			lbl.BackgroundTransparency = 1
			lbl.AnchorPoint = Vector2.new(0.5, 0)
			lbl.Position = UDim2.fromScale(0.5, t[3])
			lbl.Size = UDim2.fromScale(0.92, t[4])
			lbl.Font = Enum.Font.FredokaOne
			lbl.TextScaled = true
			lbl.Text = t[2]
			lbl.TextColor3 = t[5]
			local st = Instance.new("UIStroke")
			st.Color = Color3.fromRGB(10, 10, 30)
			st.Thickness = 5
			st.Parent = lbl
			lbl.Parent = sg
		end
		-- Anneau devant le totem (côté place)
		local zone = ring("ShopZone", tx, tz - 8.5, Config.City.shopZoneRadius - 1.5, TEAL, totem, Color3.fromRGB(0, 230, 235), 0.6)
		zone:SetAttribute("Panel", "museum")
		-- Icône Prestige (cliquable, gérée par le client) au-dessus du totem
		local ps = marker("PrestigeSpot", L(tx, GROUND + 18, tz), totem)
		ps.Size = Vector3.new(5, 5, 5)
		ps.CanQuery = true
		local cd = Instance.new("ClickDetector")
		cd.Name = "Click"
		cd.MaxActivationDistance = 80
		cd.Parent = ps
	end

	-- FILE D'ATTENTE devant le musée (Config.Queue, repère du sol du musée : z + hallZ = repère du terrain).
	-- Poteaux et cordons à la taille des petits visiteurs ; MuseumService fait avancer la file.
	do
		local Q = Config.Queue
		local queue = Instance.new("Folder")
		queue.Name = "Queue"
		queue.Parent = plot
		local xHead = Q.headX + 1.6
		local xEnd = Q.headX - (Q.perLane - 1) * Q.spacing - 1.8
		local function post(x, z)
			P({ Name = "Post", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 0.35, 0.35), CFrame = L(x, GROUND + 1, z) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(230, 180, 40), Material = Enum.Material.Metal, CanCollide = false, CanQuery = false, Parent = queue })
			P({ Name = "PostFoot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1.1, 1.1), CFrame = L(x, GROUND + 0.1, z) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(200, 150, 30), Material = Enum.Material.Metal, CanCollide = false, CanQuery = false, Parent = queue })
		end
		local function rope(x0, z0, x1, z1)
			local a, b = L(x0, GROUND + 1.7, z0).Position, L(x1, GROUND + 1.7, z1).Position
			P({ Name = "Rope", Size = Vector3.new(0.18, 0.18, (b - a).Magnitude), CFrame = CFrame.lookAt((a + b) / 2, b), Color = Color3.fromRGB(220, 30, 60), Material = Enum.Material.Neon, CanCollide = false, CanQuery = false, Parent = queue })
			post(x0, z0)
			post(x1, z1)
		end
		local lanes = math.ceil(Q.maxPeople / Q.perLane)
		for lane = 0, lanes do
			local z = Q.z0 - (lane - 0.5) * Q.laneGap + hallZ
			-- cordon avant (côté musée) ouvert à la tête ; entre deux rangées, le virage reste ouvert
			-- (au bout de la rangée pour un virage côté fond, côté tête sinon)
			local open = (lane == 0 and "head") or (lane == lanes and "none") or (lane % 2 == 1 and "end" or "head")
			rope(open == "head" and xHead - 2.4 or xHead, z, open == "end" and xEnd + 3 or xEnd, z)
		end
		rope(xEnd, Q.z0 + Q.laneGap / 2 + hallZ, xEnd, Q.z0 - (lanes - 0.5) * Q.laneGap + hallZ)

		-- Panneau derrière la file, au bord du musée (vu de la place : la file, puis le panneau, puis le musée ;
		-- retour de l'auteur 2026-12-01 : plus petit et derrière la file, il cachait la file) : visiteurs/min,
		-- bonus d'argent par visiteur, argent/s. Les chiffres sont écrits par MuseumService
		-- (QueueSign.SurfaceGui.Rows.<Treasures|Visitors|Bonus|Income>.Value)
		local k = 0.65 -- taille par rapport à l'ancien panneau (13 × 6,4)
		local midX = (xHead + xEnd) / 2
		local sz = hallFront - 0.4
		local H = 8.4 -- hauteur (avant × k) : 4 lignes (retour de l'auteur 2026-12-01 : le calcul complet)
		local sy = GROUND + 7
		for _, dx in { -5.5 * k, 5.5 * k } do
			P({ Name = "SignPost", Size = Vector3.new(0.6, sy, 0.6), CFrame = L(midX + dx, GROUND + sy / 2, sz + 0.2), Color = COL.steel, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false, Parent = queue })
		end
		local board = P({ Name = "QueueSign", Size = Vector3.new(13 * k, H * k, 0.5), CFrame = L(midX, sy, sz), Color = Color3.fromRGB(28, 32, 70), CanCollide = false, CanQuery = false, Parent = queue })
		for _, f in { { 0, H / 2, 13.8, 0.6 }, { 0, -H / 2, 13.8, 0.6 }, { -6.6, 0, 0.6, H + 0.6 }, { 6.6, 0, 0.6, H + 0.6 } } do
			P({ Name = "SignFrame", Size = Vector3.new(f[3] * k, f[4] * k, 0.7), CFrame = L(midX + f[1] * k, sy + f[2] * k, sz - 0.1), Color = Color3.fromRGB(255, 190, 20), CanCollide = false, CanQuery = false, Parent = queue })
		end
		local qg = Instance.new("SurfaceGui")
		qg.Name = "SurfaceGui"
		qg.Face = Enum.NormalId.Front
		qg.LightInfluence = 0
		qg.PixelsPerStud = 40
		qg.Parent = board
		local rows = Instance.new("Frame")
		rows.Name = "Rows"
		rows.BackgroundTransparency = 1
		rows.Position = UDim2.fromScale(0.05, 0.06)
		rows.Size = UDim2.fromScale(0.9, 0.88)
		rows.Parent = qg
		-- Le calcul de haut en bas : ce que les trésors rapportent sans amélioration, visiteurs/min et bonus
		-- (les améliorations), puis le total
		local ROWS = {
			{ "Treasures", "🏛️", "$0/s", Color3.fromRGB(120, 220, 255) }, -- (logo musée : les trésors exposés, retour de l'auteur)
			{ "Visitors", "🚶", "0/min", Color3.fromRGB(255, 160, 220) },
			-- 🔄 x600 💵 : multiplicateur d'argent (retour de l'auteur 2026-12-02 : logo prestige, puis le nombre, puis l'argent)
			{ "Bonus", "🔄", "x1", Color3.fromRGB(120, 255, 120), "💵" },
			{ "Income", "=", "$0/s", Color3.fromRGB(255, 225, 70) },
		}
		local line = Instance.new("Frame")
		line.Name = "Line"
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.fromRGB(255, 190, 20)
		line.Position = UDim2.fromScale(0.02, 0.745)
		line.Size = UDim2.fromScale(0.96, 0.012)
		line.Parent = rows
		for i, r in ROWS do
			local row = Instance.new("Frame")
			row.Name = r[1]
			row.BackgroundTransparency = 1
			row.Position = UDim2.fromScale(0, (i - 1) / #ROWS)
			row.Size = UDim2.fromScale(1, 1 / #ROWS)
			row.Parent = rows
			-- r[5] = icône APRÈS le nombre (ligne Bonus : « x600 💵 ») : la ligne se range de gauche à droite,
			-- le nombre prend sa largeur (taille fixe) et l'icône le suit
			local unit = r[5]
			if unit then
				local lay = Instance.new("UIListLayout")
				lay.FillDirection = Enum.FillDirection.Horizontal
				lay.VerticalAlignment = Enum.VerticalAlignment.Center
				lay.SortOrder = Enum.SortOrder.LayoutOrder
				lay.Padding = UDim.new(0.03, 0)
				lay.Parent = row
			end
			local cells = { { "Icon", r[2], 0, 0.22 }, { "Value", r[3], 0.25, 0.75 } }
			if unit then
				table.insert(cells, { "Unit", unit, 0, 0 })
			end
			for j, t in cells do
				local lbl = Instance.new("TextLabel")
				lbl.Name = t[1]
				lbl.LayoutOrder = j
				lbl.BackgroundTransparency = 1
				lbl.Position = UDim2.fromScale(t[3], 0.05)
				lbl.Size = UDim2.fromScale(t[4], 0.9)
				lbl.Font = Enum.Font.FredokaOne
				lbl.TextScaled = true
				if unit and t[1] == "Value" then
					lbl.TextScaled = false
					lbl.TextSize = 100 -- (même taille que les autres lignes en TextScaled : SurfaceGui de 800 × 600, ligne de 132 px)
					lbl.AutomaticSize = Enum.AutomaticSize.X
					lbl.Size = UDim2.fromScale(0, 0.9)
				elseif t[1] == "Unit" then
					lbl.SizeConstraint = Enum.SizeConstraint.RelativeYY
					lbl.Size = UDim2.fromScale(0.9, 0.9)
				end
				lbl.Text = t[2]
				lbl.TextColor3 = j == 1 and Color3.new(1, 1, 1) or r[4]
				lbl.TextXAlignment = j == 1 and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
				local st = Instance.new("UIStroke")
				st.Color = Color3.fromRGB(10, 10, 30)
				st.Thickness = 4
				st.Parent = lbl
				lbl.Parent = row
			end
		end
	end

	-- PARTIE GAUCHE (vue de la place) : zone gaming (canapé + télé, pastille d'amélioration)
	-- et labo de recherche, en plein air comme les postes d'entraînement de la vidéo de l'auteur.
	-- Le canapé, la télé et les étiquettes sont posés par PracticeService (ils changent avec l'installation).
	do
		local wing = Instance.new("Folder")
		wing.Name = "Wing"
		wing.Parent = plot
		local x0, x1 = hw + 2, CITY.plotW / 2 + 26
		studs(P({ Name = "WingLawn", Size = Vector3.new(x1 - CITY.plotW / 2, 1, CITY.hallD + 8), CFrame = L((CITY.plotW / 2 + x1) / 2, GROUND - 0.55, hallZ - 4), Color = tint(COL.lawn, 0.05), Parent = wing }), TOP, true)

		-- Zone gaming : la télé (x0 + 4) regarde le canapé (+X), le canapé regarde la télé
		local gaming = Instance.new("Folder")
		gaming.Name = "Gaming"
		gaming.Parent = wing
		local gz = hallFront + 16
		studs(P({ Name = "Rug", Size = Vector3.new(22, 0.2, 16), CFrame = L(x0 + 13, GROUND + 0.02, gz), Color = Color3.fromRGB(90, 60, 160), CanCollide = false, CanQuery = false, Parent = gaming }), TOP, false)
		marker("TvSpot", L(x0 + 4, GROUND, gz) * CFrame.Angles(0, -math.pi / 2, 0), gaming)
		marker("CouchSpot", L(x0 + 17, GROUND, gz) * CFrame.Angles(0, math.pi / 2, 0), gaming)
		ring("SeatRing", x0 + 15, gz, Config.Practice.ringRadius, Color3.fromRGB(200, 90, 255), gaming)
		-- Pastille jaune d'amélioration (prix et gain au-dessus, posés par PracticeService)
		local padCf = L(x1 - 6, GROUND, gz - 9)
		P({ Name = "UpgradePad", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 6, 6), CFrame = padCf * CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(255, 205, 70), Parent = gaming })
		P({ Name = "UpgradePadRim", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 6.8, 6.8), CFrame = padCf * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(110, 120, 150), CanCollide = false, CanQuery = false, Parent = gaming })
		-- (l'icône Prestige est maintenant au-dessus du totem du musée, Totem.PrestigeSpot, demande de l'auteur
		-- 2026-12-01 ; avant : à l'avant gauche du sol du musée)

		-- Labo de recherche : paillasse, fioles, microscope, tableau ; entrer dans l'anneau ouvre Research
		local lab = Instance.new("Folder")
		lab.Name = "Lab"
		lab.Parent = wing
		local lz = hallBack - 14
		local lx = x0 + 14
		studs(P({ Name = "LabFloor", Size = Vector3.new(26, 0.2, 20), CFrame = L(lx, GROUND + 0.02, lz), Color = Color3.fromRGB(225, 235, 240), CanCollide = false, CanQuery = false, Parent = lab }), TOP, "tiles")
		brick({ Name = "Bench", Size = Vector3.new(16, 3.4, 4), CFrame = L(lx, GROUND + 1.7, lz + 5), Color = Color3.fromRGB(110, 120, 150), Parent = lab })
		P({ Name = "BenchTop", Size = Vector3.new(16.6, 0.4, 4.6), CFrame = L(lx, GROUND + 3.6, lz + 5), Color = Color3.fromRGB(245, 245, 250), Parent = lab })
		local FLASKS = { Color3.fromRGB(80, 255, 120), Color3.fromRGB(80, 200, 255), Color3.fromRGB(255, 90, 200), Color3.fromRGB(255, 220, 60) }
		for i, c in FLASKS do
			local bx = lx - 7 + i * 2.2
			P({ Name = "Flask", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.4, CFrame = L(bx, GROUND + 4.5, lz + 4.4), Color = c, Material = Enum.Material.Neon, Transparency = 0.15, CanCollide = false, Parent = lab })
			P({ Name = "FlaskNeck", Size = Vector3.new(0.5, 1, 0.5), CFrame = L(bx, GROUND + 5.5, lz + 4.4), Color = Color3.fromRGB(220, 240, 255), Material = Enum.Material.Glass, Transparency = 0.3, CanCollide = false, Parent = lab })
		end
		-- Microscope
		local mx = lx + 5
		P({ Name = "ScopeBase", Size = Vector3.new(1.8, 0.4, 1.4), CFrame = L(mx, GROUND + 4, lz + 5), Color = Color3.fromRGB(40, 44, 60), CanCollide = false, Parent = lab })
		P({ Name = "ScopeArm", Size = Vector3.new(0.5, 2.4, 0.5), CFrame = L(mx, GROUND + 5.2, lz + 5.5), Color = Color3.fromRGB(40, 44, 60), CanCollide = false, Parent = lab })
		P({ Name = "ScopeTube", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 0.7, 0.7), CFrame = L(mx, GROUND + 5.4, lz + 5) * CFrame.Angles(math.rad(-20), 0, math.rad(90)), Color = Color3.fromRGB(240, 240, 245), CanCollide = false, Parent = lab })
		-- Tableau derrière la paillasse (arbre de recherche dessiné en bulles de couleur)
		local boardCf = L(lx, GROUND + 7.5, lz + 8.5)
		P({ Name = "Board", Size = Vector3.new(14, 6, 0.4), CFrame = boardCf, Color = Color3.fromRGB(40, 70, 60), CanCollide = false, Parent = lab })
		local DOTS = { { -4, 1, FLASKS[1] }, { 0, 2, FLASKS[2] }, { 4, 1, FLASKS[3] }, { -2, -1.5, FLASKS[4] }, { 2, -1.5, Color3.fromRGB(200, 90, 255) } }
		for _, o in DOTS do
			P({ Name = "Dot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1.4, 1.4), CFrame = boardCf * CFrame.new(o[1], o[2], -0.25) * CFrame.Angles(0, math.rad(90), 0), Color = o[3], Material = Enum.Material.Neon, CanCollide = false, CanQuery = false, Parent = lab })
		end
		for _, x in { -6, 6 } do
			P({ Name = "BoardLeg", Size = Vector3.new(0.5, 7.5, 0.5), CFrame = L(lx + x, GROUND + 3.75, lz + 8.7), Color = COL.steel, Material = Enum.Material.Metal, CanCollide = false, Parent = lab })
		end
		-- Anneau du labo : y entrer ouvre le menu Research (même règle que les stands : attributs Panel et Radius)
		local zone = ring("ShopZone", lx, lz - 3, Config.City.shopZoneRadius - 1.5, Color3.fromRGB(170, 80, 255), lab, Color3.fromRGB(150, 50, 255), 0.6)
		zone:SetAttribute("Panel", "research")
		-- Icône 🔬 au-dessus de la paillasse (pastille « ! » gérée par le client)
		marker("LabIcon", L(lx, GROUND + 12, lz + 5), lab)
	end

	-- Arrière-boutique : grande zone ouverte (sans murs), dépôt des box sur toute la largeur de la maison
	-- côté musée, emplacements de foreuses au fond
	local back = Instance.new("Folder")
	back.Name = "Backroom"
	back.Parent = plot
	local backZ = (hallBack + backEnd) / 2
	studs(P({ Name = "BackFloor", Size = Vector3.new(CITY.backW, 1, CITY.backD), CFrame = L(0, GROUND - 0.5, backZ), Color = COL.backFloor, Parent = back }), TOP, "tiles")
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
	-- Emplacements de 20 × 20, espacés de 24 (grosses foreuses, demande de l'auteur 2026-12-02)
	for i, x in { 36, 12, -12, -36 } do
		local slot = P({ Name = "D" .. i, Size = Vector3.new(20, 0.2, 20), CFrame = L(x, GROUND + 0.1, backEnd - 14), Color = Color3.fromRGB(255, 125, 0), Transparency = 0.2, Parent = drills })
		slot:SetAttribute("DrillIndex", i)
	end
	billboard(marker("DrillsLabel", L(0, GROUND + 30, backEnd - 14), back), "⚙️ DRILLS", 10, 2.5, 0, Color3.fromRGB(255, 165, 0), 120)
	crate(L(-46, 0, backEnd - 3), plot, 4)
	crate(L(46, 0, backEnd - 3) * CFrame.Angles(0, math.rad(25), 0), plot, 3.5)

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

game:GetService("StarterPlayer").CharacterWalkSpeed = 23 -- = Config.Move.walkSpeed (plus de sprint, 2026-12-03)
-- Téléphone : paysage seulement (tout le HUD est pensé en paysage ; 2026-12-01)
game:GetService("StarterGui").ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
game:GetService("Lighting").ClockTime = 14 -- le reste de l'éclairage : tools/Lighting.luau
print("Ville v2 de Dig It! Treasure Museum construite ✔")

-- Synchronisé par Rojo dans ServerStorage.Tools (ModuleScript) : require(ServerStorage.Tools.BuildMap:Clone()) en Édition.
return true
