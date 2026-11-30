--[[
	Fouilles & Musée — Config
	Un seul fichier pour équilibrer tout le jeu sans toucher au code.
]]

local Config = {}

Config.GameName = "Dig It! Treasure Museum"

-- RARETÉS ---------------------------------------------------------------
Config.RarityOrder = { "Common", "Rare", "Epic", "Legendary" }
Config.Rarity = {
	Common = { name = "Common", color = Color3.fromRGB(70, 215, 60), rank = 1, baseValue = 1, sell = 5 },
	Rare = { name = "Rare", color = Color3.fromRGB(20, 160, 255), rank = 2, baseValue = 3, sell = 20 },
	Epic = { name = "Epic", color = Color3.fromRGB(180, 60, 255), rank = 3, baseValue = 8, sell = 80 },
	Legendary = { name = "Legendary", color = Color3.fromRGB(255, 180, 0), rank = 4, baseValue = 20, sell = 300 },
}

-- BOX (taille = rareté) ---------------------------------------------------
Config.BoxOrder = { "Basic", "Rare", "Epic", "Legendary" }
Config.Boxes = {
	Basic = { name = "Basic Box", rarity = "Common", w = 1, h = 1, minLayers = 1, openTime = 10,
		weights = { Common = 82, Rare = 15, Epic = 3, Legendary = 0 } },
	Rare = { name = "Rare Box", rarity = "Rare", w = 2, h = 1, minLayers = 1, openTime = 30,
		weights = { Common = 66, Rare = 27, Epic = 6, Legendary = 1 } }, -- rare ou mieux 1 fois sur 3
	Epic = { name = "Epic Box", rarity = "Epic", w = 2, h = 2, minLayers = 2, openTime = 60,
		weights = { Common = 0, Rare = 72, Epic = 24, Legendary = 4 } }, -- rare minimum
	Legendary = { name = "Legendary Box", rarity = "Legendary", w = 3, h = 2, minLayers = 3, openTime = 120,
		weights = { Common = 0, Rare = 0, Epic = 72, Legendary = 28 } }, -- épique minimum
}

Config.MaxLevel = 5
Config.Pity = 30 -- Épique garantie toutes les 30 box sans Épique
Config.DailyBoxes = { "Basic", "Basic", "Rare", "Rare", "Epic", "Epic", "Legendary" }
Config.CollectionBonus = 0.10 -- +10 % de revenus par collection complète

-- FOUILLE -------------------------------------------------------------------
Config.Dig = {
	gridSize = 6,
	tutorialSize = 3,
	baseTime = 20,
	-- Coups « à couches » : avec 2 couches de 2 PV et 1,25 de dégâts, le 1er coup enlève la moitié de
	-- la 1re couche, le 2e la finit et entame la 2e, il en faut encore 2 pour vider la case (4 coups).
	baseDamage = 1.25,
	maxHitsPerSecond = 14, -- anti-autoclicker
	looseArtifactChance = 0.5, -- artefact enterré seul, sans box
}

-- VILLE (la carte elle-même est dans tools/BuildMap.luau) ----------------------
Config.City = {
	walkwaySpeed = 20, -- studs/s : un tour du tapis ≈ 33 s
	digZoneMargin = 6, -- studs de tolérance autour du bac (décalage réseau)
}

-- MUSÉE --------------------------------------------------------------------
Config.Museum = {
	visitorInterval = 2, -- secondes entre deux visiteurs (avant bonus)
	maxVisibleVisitors = 6, -- par musée (les autres paient sans être affichés)
	visitorSpeed = 7,
	wishInterval = 12,
	wishReward = 25, -- × valeur de l'artefact voulu
	boostMult = 2,
	boostTime = 20,
	levelBonus = 0.5, -- +50 % de valeur par niveau
	offlineCapHours = 4,
	offlineRate = 0.5,
}

-- OBJETS POSÉS : vraie taille × studsPerMeter (un téléphone est petit, un fauteuil grand), sur un socle cube
Config.Display = { studsPerMeter = 4, minSize = 0.4, defaultSize = 0.3 }
Config.Pedestal = { size = 3.6, height = 2.5, top = 3.4, color = Color3.fromRGB(255, 255, 255) } -- top = largeur max d'un objet

-- PLACEMENT LIBRE au sol (repère local du sol du musée, en studs ; un objet par case, sur son socle)
Config.Place = {
	grid = 4, -- pas de la grille
	halfW = 32, -- x de -32 à 32 (sol de 70 de large)
	halfD = 28, -- z de -28 à 28 (sol de 60 de profondeur)
	-- Cases réservées : sous la trappe des visiteurs (centre) et ascenseur (coin arrière gauche)
	reserved = { { x0 = -4, x1 = 4, z0 = -4, z1 = 4 }, { x0 = -36, x1 = -24, z0 = 20, z1 = 32 } },
	cooldown = 0.12, -- secondes entre deux poses
}
Config.Elevator = { x = -30, z = 26, size = 8, useRange = 14 }

-- BARRE D'OBJETS (touches 1 à 5 sur PC)
Config.Hotbar = { slots = 5 }

-- DÉPÔT DES BOX à l'arrière du musée (repère local de la zone BoxDeposit, en studs)
Config.Deposit = {
	grid = 6,
	halfX = 30,
	zRows = { -9, -3, 3, 9 },
	max = 10, -- box posées en même temps
	range = 45, -- il faut être à moins de 45 studs de la zone pour y poser une box
	tutorialTime = 3, -- la toute première box s'ouvre vite
}

-- TEXTURES (images envoyées sur Roblox ; sources et générateur dans assets/textures)
Config.Textures = {
	studsChecker = "rbxassetid://109038063493704", -- damier de tenons (une image = 16 × 16 studs)
	studs = "rbxassetid://91849705962209", -- tenons seuls (une image = 8 × 8 studs)
	chevron = "rbxassetid://75145172583608", -- flèche du tapis roulant (le bas de l'image = sens de la marche)
}

Config.Workers = { max = 3, baseCost = 250, costGrowth = 4, hitInterval = 1 }
-- Prestige à la fin du monde 2 : avoir trouvé `requiredFinds` objets du monde 2. Les mondes avec `minPrestige`
-- ne se débloquent qu'après au moins ce nombre de prestiges.
Config.Prestige = { requiredRegion = 2, requiredFinds = 5, incomeBonus = 0.5 }

-- BOUTIQUE (gamepasses) : gamepassId = 0 → affiché « Bientôt ». Effets à coder côté serveur.
-- Jamais de box payantes (garde-fou public jeune).
Config.Store = {
	{ id = "income2", name = "2x Money", emoji = "💰", desc = "Your museum earns twice as much, forever.", gamepassId = 0 },
	{ id = "goldShovel", name = "Golden Shovel", emoji = "⛏️", desc = "Every shovel hit counts double.", gamepassId = 0 },
	{ id = "vipWorker", name = "VIP Worker", emoji = "👷", desc = "One extra worker digs with you.", gamepassId = 0 },
}

-- RÉGIONS ------------------------------------------------------------------
local rgb = Color3.fromRGB
Config.Regions = {
	{ id = 1, name = "Pixel Beach", theme = "Retro Games", emoji = "🏖️", soil = "Sand",
		layers = { 1, 2 }, layerHp = 1.5, unlockCost = 0, valueMult = 1, boxCount = { 2, 3 },
		boxWeights = { Basic = 78, Rare = 20, Epic = 2, Legendary = 0 },
		layerColors = { rgb(244, 224, 160), rgb(214, 178, 104), rgb(176, 136, 76) }, hole = rgb(120, 95, 60) },
	{ id = 2, name = "Console Forest", theme = "Consoles", emoji = "🌲", soil = "Dirt",
		layers = { 2, 2 }, layerHp = 2.5, unlockCost = 250, valueMult = 3, boxCount = { 2, 4 },
		boxWeights = { Basic = 62, Rare = 28, Epic = 9, Legendary = 1 },
		layerColors = { rgb(166, 120, 80), rgb(122, 84, 52), rgb(86, 58, 36) }, hole = rgb(50, 34, 22) },
	{ id = 3, name = "Tech Quarry", theme = "Phones & Computers", emoji = "⛰️", soil = "Gravel", minPrestige = 1,
		layers = { 2, 3 }, layerHp = 3, unlockCost = 4000, valueMult = 10, boxCount = { 3, 4 },
		boxWeights = { Basic = 48, Rare = 33, Epic = 15, Legendary = 4 },
		layerColors = { rgb(180, 180, 175), rgb(135, 135, 132), rgb(95, 95, 96) }, hole = rgb(45, 45, 48) },
	{ id = 4, name = "Gamer Town", theme = "Gaming Setup", emoji = "🏙️", soil = "Cobblestone", minPrestige = 1,
		layers = { 3, 3 }, layerHp = 3.5, unlockCost = 40000, valueMult = 35, boxCount = { 3, 5 },
		boxWeights = { Basic = 36, Rare = 35, Epic = 21, Legendary = 8 },
		layerColors = { rgb(190, 110, 90), rgb(160, 88, 72), rgb(120, 66, 56) }, hole = rgb(48, 30, 28) },
	{ id = 5, name = "Legend Volcano", theme = "Legendary Tech", emoji = "🌋", soil = "Rock", minPrestige = 1,
		layers = { 3, 4 }, layerHp = 4, unlockCost = 400000, valueMult = 120, boxCount = { 3, 5 },
		boxWeights = { Basic = 0, Rare = 40, Epic = 35, Legendary = 25 }, -- pas de Common dans ce monde
		layerColors = { rgb(95, 80, 80), rgb(70, 55, 58), rgb(50, 36, 40) }, hole = rgb(140, 40, 20) },
}

-- ARTEFACTS ------------------------------------------------------------------
-- size = vraie taille (plus grande dimension, en mètres). Marques parodiques (décision de l'auteur) :
-- Patatstion, TIBOX, INT ENDO, BLOXSUNG, PAPLE ; jamais les vraies marques ni leurs logos.
Config.Artifacts = {
	-- Seulement les modèles 3D fournis par l'auteur. L'id garde son ancien préfixe (r1_, r3_…) : il est sauvegardé ;
	-- c'est `region` qui place l'objet dans un monde.
	-- Monde 1 : rétro (doit aller vite) : 5 Common, 2 Rare, 1 Epic
	{ id = "r1_manette", region = 1, rarity = "Common", name = "INT ENDO Controller", size = 0.15, emoji = "🎮" },
	{ id = "r1_pad", region = 1, rarity = "Common", name = "Patatstion Controller", size = 0.15, emoji = "🎮" },
	{ id = "r1_bois", region = 1, rarity = "Common", name = "Woodgrain Console", size = 0.36, emoji = "🕹️" },
	{ id = "r1_joystick", region = 1, rarity = "Common", name = "Arcade Joystick", size = 0.3, emoji = "🕹️" },
	{ id = "r1_grise", region = 1, rarity = "Common", name = "Patatstion", size = 0.27, emoji = "💿" },
	{ id = "r1_mouvement", region = 1, rarity = "Rare", name = "INT ENDO Motion Console", size = 0.22, emoji = "🎮" },
	{ id = "r1_poche", region = 1, rarity = "Rare", name = "INT ENDO Pocket Console", size = 0.15, emoji = "📟" },
	{ id = "r1_noire", region = 1, rarity = "Epic", name = "Patatstion 2", size = 0.3, emoji = "📀" },
	-- Monde 2 : consoles : 5 Common, 1 Rare, 1 Epic, 1 Legendary (prestige à la fin du monde 2)
	{ id = "r1_croix", region = 2, rarity = "Common", name = "TIBOX 360 Controller", size = 0.16, emoji = "🎮" },
	{ id = "r1_boite", region = 2, rarity = "Common", name = "TIBOX 360", size = 0.31, emoji = "💡" },
	{ id = "r1_portable", region = 2, rarity = "Common", name = "Patatstion Vita", size = 0.18, emoji = "📱" },
	{ id = "r1_media", region = 2, rarity = "Common", name = "TIBOX One", size = 0.33, emoji = "📦" },
	{ id = "r3_brique", region = 2, rarity = "Common", name = "PAPLE Phone 6", size = 0.14, emoji = "📱" },
	{ id = "r1_gros", region = 2, rarity = "Rare", name = "TIBOX", size = 0.32, emoji = "❎" },
	{ id = "r1_blanche", region = 2, rarity = "Epic", name = "Patatstion 4", size = 0.3, emoji = "🎮" },
	{ id = "r1_tour", region = 2, rarity = "Legendary", name = "Patatstion 5", size = 0.39, emoji = "🗼" },
	-- Monde 3 (après le prestige) : téléphones et ordinateurs : 3 Common, 3 Rare, 3 Epic, 1 Legendary — manque 1 Common
	{ id = "r3_portable", region = 3, rarity = "Common", name = "Office Laptop", size = 0.38, emoji = "💻" },
	{ id = "r3_clavier", region = 3, rarity = "Common", name = "Rainbow Keyboard", size = 0.36, emoji = "⌨️" },
	{ id = "r3_notch", region = 3, rarity = "Rare", name = "PAPLE Phone X", size = 0.145, emoji = "📱" },
	{ id = "r3_terminal", region = 3, rarity = "Rare", name = "Vintage Terminal", size = 0.6, emoji = "🖥️" },
	{ id = "r3_ecran", region = 3, rarity = "Rare", name = "Curved Monitor", size = 0.8, emoji = "🖥️" },
	{ id = "r3_ordi", region = 3, rarity = "Epic", name = "PAPLE Bubble Computer", size = 0.4, emoji = "🖥️" },
	{ id = "r3_alu", region = 3, rarity = "Epic", name = "PAPLE Book", size = 0.31, emoji = "💻" },
	{ id = "r3_tablette", region = 3, rarity = "Epic", name = "PAPLE Pad Pro", size = 0.28, emoji = "📲" },
	{ id = "r3_triple", region = 3, rarity = "Legendary", name = "PAPLE Phone 18 Pro", size = 0.165, emoji = "📱" },
	-- Monde 4 : setup de joueur. Prévu : 5 Common, 3 Rare, 2 Epic, 2 Legendary — manquent 4 Common, 1 Rare, 1 Epic, 1 Legendary
	{ id = "r1_pro", region = 4, rarity = "Common", name = "TIBOX Controller", size = 0.155, emoji = "🎮" },
	{ id = "r1_vague", region = 4, rarity = "Rare", name = "Patatstion 5 Controller", size = 0.16, emoji = "🎮" },
	{ id = "r3_fauteuil", region = 4, rarity = "Rare", name = "Gamer Chair", size = 1.3, emoji = "🪑" },
	{ id = "r3_tour", region = 4, rarity = "Epic", name = "Gamer Tower", size = 0.48, emoji = "🖥️" },
	{ id = "r1_monolithe", region = 4, rarity = "Legendary", name = "TIBOX Series X", size = 0.3, emoji = "⬛" },
	-- Monde 5 : légendes. Prévu : 2 Rare, 2 Epic, 4 Legendary — manquent 2 Rare, 2 Epic, 2 Legendary
	{ id = "r3_carte", region = 5, rarity = "Legendary", name = "Monster Graphics Card", size = 0.32, emoji = "🟩" },
	{ id = "r5_vr", region = 5, rarity = "Legendary", name = "BLOXSUNG VR Headset", size = 0.2, emoji = "🥽" },
}

-- ARBRE DE RECHERCHE (refonte 2026-11-30, décision de l'auteur)
-- Chaque point de l'arbre = UN achat (les 5 niveaux d'une amélioration sont 5 points distincts, à la suite).
-- On part du Camp (gratuit) ; on ne voit que les points achetés et ceux qu'on peut acheter : l'arbre se
-- révèle au fur et à mesure. Les parties (Fouille au départ, puis Musée, Chance, Box) ne sont reliées
-- au reste que par un seul point « porte ». `pos` = case de la grille (x vers la droite, y vers le bas).
Config.Branches = {
	{ id = "dig", name = "Digging", color = rgb(255, 150, 20) },
	{ id = "museum", name = "Museum", color = rgb(0, 200, 185) },
	{ id = "luck", name = "Luck", color = rgb(70, 215, 60) },
	{ id = "box", name = "Boxes", color = rgb(170, 80, 255) },
	{ id = "permit", name = "Permits", color = rgb(235, 60, 70) },
}
Config.BranchesById = {}
for _, b in Config.Branches do
	Config.BranchesById[b.id] = b
end

Config.TreeRoot = { id = "root", name = "Dig Camp", emoji = "🏕️", pos = { 0, 0 }, desc = "Your research starts here!" }

-- Gain de points de recherche (BoxService)
Config.Research = { perNewItem = 1, perLevelUp = 1 }

-- Suites d'améliorations : une suite de N niveaux donne N points `<id>_1` .. `<id>_N`, alignés à partir de
-- `start` dans la direction `dir`. Le 1er point dépend de `parent` (nil = le Camp), les suivants du précédent.
-- `costs[i]` = prix du niveau i ; `effect` = effet d'UN point. Une suite à 1 niveau garde son id tel quel.
Config.TreeSeries = {
	-- FOUILLE (visible dès le départ)
	{ id = "shovel", branch = "dig", name = "Stronger Shovel", emoji = "⛏️", desc = "+0.25 shovel damage", effect = { damage = 0.25 },
		costs = { 1, 1, 2, 2, 3 }, start = { 1, 0 }, dir = { 1, 0 } },
	{ id = "time", branch = "dig", name = "Longer Digs", emoji = "⏱️", desc = "+3 seconds per dig", effect = { time = 3 },
		costs = { 1, 2, 2, 3, 3 }, start = { 0, -1 }, dir = { 0, -1 } },
	{ id = "hint", branch = "dig", name = "Treasure Sense", emoji = "👁️", desc = "Shows 1 more box outline", effect = { hints = 1 },
		costs = { 2, 3, 4 }, parent = "shovel_2", start = { 2, 1 }, dir = { 0, 1 } },
	{ id = "power", branch = "dig", name = "Power Dig", emoji = "💪", desc = "+0.5 shovel damage", effect = { damage = 0.5 },
		costs = { 2, 3, 3, 4 }, parent = "time_2", start = { 1, -2 }, dir = { 1, 0 } },
	{ id = "crit", branch = "dig", name = "Lucky Strike", emoji = "⚡", desc = "+8% chance to clear a whole tile in one hit", effect = { crit = 0.08 },
		costs = { 3, 3, 4, 5 }, parent = "shovel_4", start = { 4, 1 }, dir = { 0, 1 } },
	{ id = "golden", branch = "dig", name = "Golden Pickaxe", emoji = "🌟", desc = "+1 shovel damage", effect = { damage = 1 },
		costs = { 5, 6, 8 }, parent = "power_4", start = { 4, -3 }, dir = { 0, -1 } },
	{ id = "workers", branch = "permit", name = "Workers", emoji = "👷", desc = "Unlocks workers who dig with you", effect = { workers = true },
		costs = { 1 }, currency = "permits", parent = "power_2", start = { 2, -3 } },

	-- MUSÉE : la porte se montre après Longer Digs II
	{ id = "museum", branch = "museum", gate = true, name = "Museum Wing", emoji = "🏛️", desc = "Opens museum research. +10% visitors", effect = { visitorMult = 0.1 },
		costs = { 2 }, parent = "time_2", start = { -2, -2 } },
	{ id = "visit", branch = "museum", name = "Posters", emoji = "📢", desc = "+20% visitors", effect = { visitorMult = 0.2 },
		costs = { 1, 2, 2, 3, 3 }, parent = "museum", start = { -3, -2 }, dir = { -1, 0 } },
	{ id = "value", branch = "museum", name = "Pro Lighting", emoji = "💡", desc = "+20% item value", effect = { valueMult = 0.2 },
		costs = { 1, 2, 2, 3, 3 }, parent = "museum", start = { -2, -1 }, dir = { 0, 1 } },
	{ id = "wish", branch = "museum", name = "Friendly Guide", emoji = "💬", desc = "+50% wish rewards", effect = { wishMult = 0.5 },
		costs = { 2, 3, 3, 4 }, parent = "visit_2", start = { -4, -3 }, dir = { 0, -1 } },
	{ id = "benches", branch = "museum", name = "Comfy Benches", emoji = "🪑", desc = "+10% visitors", effect = { visitorMult = 0.1 },
		costs = { 2, 2, 3 }, parent = "value_3", start = { -3, 1 }, dir = { -1, 0 } },
	{ id = "gift", branch = "museum", name = "Gift Shop", emoji = "🛍️", desc = "+10% item value", effect = { valueMult = 0.1 },
		costs = { 2, 3, 3 }, parent = "visit_5", start = { -7, -1 }, dir = { 0, 1 } },
	{ id = "keeper", branch = "permit", name = "Keeper", emoji = "💂", desc = "Places new items in your museum for you", effect = { keeper = true },
		costs = { 1 }, currency = "permits", parent = "value_5", start = { -3, 3 } },

	-- CHANCE : la porte se montre après Treasure Sense III
	{ id = "lucky", branch = "luck", gate = true, name = "Lucky Charm", emoji = "🧿", desc = "Opens luck research. Rarer boxes and items", effect = { luck = 0.05 },
		costs = { 3 }, parent = "hint_3", start = { 2, 5 } },
	{ id = "luck", branch = "luck", name = "Luck", emoji = "🍀", desc = "Rarer boxes and items", effect = { luck = 0.15 },
		costs = { 2, 3, 3, 4, 5 }, parent = "lucky", start = { 1, 5 }, dir = { -1, 0 } },
	{ id = "nose", branch = "luck", name = "Treasure Nose", emoji = "👃", desc = "Rarer boxes in the ground", effect = { luck = 0.1 },
		costs = { 3, 4, 5 }, parent = "lucky", start = { 2, 6 }, dir = { 0, 1 } },
	{ id = "double", branch = "luck", name = "Double Find", emoji = "✌️", desc = "+5% chance to get a 2nd item from a box", effect = { doubleFind = 0.05 },
		costs = { 3, 4, 4, 5 }, parent = "luck_3", start = { -1, 6 }, dir = { 0, 1 } },
	{ id = "pity", branch = "luck", name = "Better Pity", emoji = "🎯", desc = "Epic guaranteed 4 boxes sooner", effect = { pityReduce = 4 },
		costs = { 3, 4, 4, 5 }, parent = "luck_5", start = { -4, 5 }, dir = { -1, 0 } },

	-- BOX : la porte se montre après Stronger Shovel V
	{ id = "boxes", branch = "box", gate = true, name = "Box Workshop", emoji = "🧰", desc = "Opens box research. Boxes open 5% faster", effect = { openSpeed = 0.05 },
		costs = { 3 }, parent = "shovel_5", start = { 7, 0 } },
	{ id = "quick", branch = "box", name = "Quick Unboxing", emoji = "⏩", desc = "Boxes open 15% faster", effect = { openSpeed = 0.15 },
		costs = { 2, 3, 3, 4 }, parent = "boxes", start = { 8, 0 }, dir = { 1, 0 } },
	{ id = "extra", branch = "box", name = "Rich Deposit", emoji = "📦", desc = "+1 box per dig", effect = { extraBoxes = 1 },
		costs = { 4, 5, 6 }, parent = "boxes", start = { 7, 1 }, dir = { 0, 1 } },
	{ id = "slots", branch = "box", name = "Bigger Drop Zone", emoji = "🧱", desc = "+2 box spots behind your museum", effect = { depositSlots = 2 },
		costs = { 2, 3, 4 }, parent = "boxes", start = { 7, -1 }, dir = { 0, -1 } },
}

-- Points de l'arbre, générés à partir des suites (index Config.NodesById en bas du fichier)
local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII" }
Config.Nodes = {}
for _, s in Config.TreeSeries do
	local n = #s.costs
	local dir = s.dir or { 0, 0 }
	for i = 1, n do
		table.insert(Config.Nodes, {
			id = n == 1 and s.id or (s.id .. "_" .. i),
			series = s.id,
			tier = i,
			tiers = n,
			branch = s.branch,
			gate = s.gate,
			name = n == 1 and s.name or (s.name .. " " .. ROMAN[i]),
			emoji = s.emoji,
			desc = s.desc,
			effect = s.effect,
			cost = s.costs[i],
			currency = s.currency,
			requires = i == 1 and (s.parent and { s.parent } or {}) or { s.id .. "_" .. (i - 1) },
			pos = { s.start[1] + dir[1] * (i - 1), s.start[2] + dir[2] * (i - 1) },
		})
	end
end

-- ICÔNES 3D (rendues dans Blender : assets/blender/build_assets.py ; ids aussi dans assets/blender/icon_ids.json)
-- Clés : hud_<menu>, box_<type>, et l'id de chaque objet (Config.Artifacts).
Config.Icons = {
	box_Basic = "rbxassetid://79595891528535",
	box_Epic = "rbxassetid://75645181702078",
	box_Legendary = "rbxassetid://137828091706583",
	box_Rare = "rbxassetid://72593743635869",
	hud_bag = "rbxassetid://77613543976384",
	hud_box = "rbxassetid://87050040174613",
	hud_dig = "rbxassetid://94207674049852",
	hud_elevator = "rbxassetid://105533031471332",
	hud_flask = "rbxassetid://109842412098417",
	hud_friends = "rbxassetid://103737555410937",
	hud_gift = "rbxassetid://73924108450178",
	hud_index = "rbxassetid://86026559523070",
	hud_map = "rbxassetid://107784596642665",
	hud_money = "rbxassetid://138992471984683",
	hud_museum = "rbxassetid://79957032270190",
	hud_permit = "rbxassetid://98297627134734",
	hud_research = "rbxassetid://110956947117246",
	hud_store = "rbxassetid://78670453006118",
	r1_blanche = "rbxassetid://108939483568854",
	r1_bois = "rbxassetid://107306441083977",
	r1_boite = "rbxassetid://98613189093817",
	r1_croix = "rbxassetid://108718499172978",
	r1_grise = "rbxassetid://96632091892131",
	r1_gros = "rbxassetid://87270192189081",
	r1_joystick = "rbxassetid://133641562219196",
	r1_manette = "rbxassetid://77628996970955",
	r1_media = "rbxassetid://70375941778427",
	r1_monolithe = "rbxassetid://134307913676985",
	r1_mouvement = "rbxassetid://98769043066731",
	r1_noire = "rbxassetid://133895418704690",
	r1_pad = "rbxassetid://130470831956124",
	r1_poche = "rbxassetid://104478718562935",
	r1_portable = "rbxassetid://96790873398382",
	r1_pro = "rbxassetid://78156447830993",
	r1_tour = "rbxassetid://121286258960794",
	r1_vague = "rbxassetid://96187930041937",
	r3_alu = "rbxassetid://115164588801705",
	r3_brique = "rbxassetid://75581852001073",
	r3_carte = "rbxassetid://70611880228888",
	r3_clavier = "rbxassetid://121712153395585",
	r3_ecran = "rbxassetid://100335457347766",
	r3_fauteuil = "rbxassetid://97459746116881",
	r3_notch = "rbxassetid://120221523724072",
	r3_ordi = "rbxassetid://132696857571704",
	r3_portable = "rbxassetid://132429745223449",
	r3_tablette = "rbxassetid://89243850805436",
	r3_terminal = "rbxassetid://85992180602203",
	r3_tour = "rbxassetid://103168648833787",
	r3_triple = "rbxassetid://99229680084384",
	r5_vr = "rbxassetid://117841902659696",
}

-- INDEX ---------------------------------------------------------------------
Config.ArtifactsById = {}
Config.ArtifactsByRegion = {}
for _, r in Config.Regions do
	Config.ArtifactsByRegion[r.id] = { Common = {}, Rare = {}, Epic = {}, Legendary = {}, all = {} }
end
for i, a in Config.Artifacts do
	a.number = i -- numéro dans l'index (#001…)
	local region = Config.Regions[a.region]
	a.value = Config.Rarity[a.rarity].baseValue * region.valueMult
	a.sellValue = Config.Rarity[a.rarity].sell * region.valueMult
	Config.ArtifactsById[a.id] = a
	table.insert(Config.ArtifactsByRegion[a.region][a.rarity], a.id)
	table.insert(Config.ArtifactsByRegion[a.region].all, a.id)
end

Config.NodesById = {}
for _, n in Config.Nodes do
	n.currency = n.currency or "research"
	n.max = 1 -- un point = un achat
	assert(not Config.NodesById[n.id], "duplicate tree point: " .. n.id)
	Config.NodesById[n.id] = n
end
for _, n in Config.Nodes do
	for _, r in n.requires do
		assert(Config.NodesById[r], ("%s requires unknown point %s"):format(n.id, r))
	end
end

-- Prix d'un point de l'arbre
function Config.NodeCost(node)
	return node.cost
end

-- Vrai si la case (x, z) du sol est dans les limites, sur la grille et hors des zones réservées
function Config.PlaceCellOk(x, z)
	local P = Config.Place
	if type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then
		return false
	end
	if x % P.grid ~= 0 or z % P.grid ~= 0 or math.abs(x) > P.halfW or math.abs(z) > P.halfD then
		return false
	end
	for _, r in P.reserved do
		if x >= r.x0 and x <= r.x1 and z >= r.z0 and z <= r.z1 then
			return false
		end
	end
	return true
end

-- Vrai si (x, z) est un emplacement de dépôt de box valide (repère local de BoxDeposit)
function Config.DepositCellOk(x, z)
	local D = Config.Deposit
	if type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then
		return false
	end
	return x % D.grid == 0 and math.abs(x) <= D.halfX and table.find(D.zRows, z) ~= nil
end

function Config.WorkerCost(owned)
	return math.floor(Config.Workers.baseCost * Config.Workers.costGrowth ^ owned)
end

-- 1234 -> "1.23K", 1000 -> "1K", 2500000 -> "2.5M"
function Config.Format(n)
	n = n or 0
	local abs = math.abs(n)
	for _, s in { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		if abs >= s[1] then
			local v = n / s[1]
			local fmt = math.abs(v) >= 100 and "%.0f" or (math.abs(v) >= 10 and "%.1f" or "%.2f")
			local str = string.format(fmt, v)
			if str:find("%.") then
				str = str:gsub("0+$", ""):gsub("%.$", "") -- "1.00" -> "1", "2.50" -> "2.5"
			end
			return str .. s[2]
		end
	end
	if abs > 0 and abs < 10 and math.floor(n) ~= n then
		return string.format("%.1f", n)
	end
	return tostring(math.floor(n))
end

return Config
