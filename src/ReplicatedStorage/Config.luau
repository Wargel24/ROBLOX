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

-- PLACEMENT LIBRE au sol (repère local du sol du musée, en studs ; pas de socle)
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
Config.Prestige = { requiredRegion = 3, incomeBonus = 0.5 }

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
	{ id = 1, name = "Pixel Beach", theme = "Video Games", emoji = "🏖️", soil = "Sand",
		layers = { 2, 2 }, layerHp = 2, unlockCost = 0, valueMult = 1, boxCount = { 2, 3 },
		boxWeights = { Basic = 78, Rare = 20, Epic = 2, Legendary = 0 },
		layerColors = { rgb(244, 224, 160), rgb(214, 178, 104), rgb(176, 136, 76) }, hole = rgb(120, 95, 60) },
	{ id = 2, name = "Melody Forest", theme = "Music", emoji = "🌲", soil = "Dirt",
		layers = { 2, 2 }, layerHp = 2.5, unlockCost = 400, valueMult = 3, boxCount = { 2, 4 },
		boxWeights = { Basic = 62, Rare = 28, Epic = 9, Legendary = 1 },
		layerColors = { rgb(166, 120, 80), rgb(122, 84, 52), rgb(86, 58, 36) }, hole = rgb(50, 34, 22) },
	{ id = 3, name = "Y2K Quarry", theme = "2000s", emoji = "⛰️", soil = "Gravel",
		layers = { 2, 3 }, layerHp = 3, unlockCost = 4000, valueMult = 10, boxCount = { 3, 4 },
		boxWeights = { Basic = 48, Rare = 33, Epic = 15, Legendary = 4 },
		layerColors = { rgb(180, 180, 175), rgb(135, 135, 132), rgb(95, 95, 96) }, hole = rgb(45, 45, 48) },
	{ id = 4, name = "Toy Town", theme = "Toys", emoji = "🏙️", soil = "Cobblestone",
		layers = { 3, 3 }, layerHp = 3.5, unlockCost = 40000, valueMult = 35, boxCount = { 3, 5 },
		boxWeights = { Basic = 36, Rare = 35, Epic = 21, Legendary = 8 },
		layerColors = { rgb(190, 110, 90), rgb(160, 88, 72), rgb(120, 66, 56) }, hole = rgb(48, 30, 28) },
	{ id = 5, name = "Legend Volcano", theme = "Legendary Relics", emoji = "🌋", soil = "Rock",
		layers = { 3, 4 }, layerHp = 4, unlockCost = 400000, valueMult = 120, boxCount = { 3, 5 },
		boxWeights = { Basic = 25, Rare = 35, Epic = 27, Legendary = 13 },
		layerColors = { rgb(95, 80, 80), rgb(70, 55, 58), rgb(50, 36, 40) }, hole = rgb(140, 40, 20) },
}

-- ARTEFACTS (designs originaux, sans marque réelle) ----------------------
Config.Artifacts = {
	-- Région 1 : jeu vidéo
	{ id = "r1_manette", region = 1, rarity = "Common", name = "Pixel Controller", emoji = "🎮" },
	{ id = "r1_cartouche", region = 1, rarity = "Common", name = "Golden Cartridge", emoji = "💾" },
	{ id = "r1_joystick", region = 1, rarity = "Rare", name = "Arcade Joystick", emoji = "🕹️" },
	{ id = "r1_poche", region = 1, rarity = "Epic", name = "Pocket Console", emoji = "📟" },
	{ id = "r1_borne", region = 1, rarity = "Legendary", name = "Mini Arcade Cabinet", emoji = "👾" },
	-- Consoles (modèles 3D téléchargés, logos effacés : assets/models, crédits dans assets/models/CREDITS.md)
	{ id = "r1_bois", region = 1, rarity = "Common", name = "Woodgrain Console", emoji = "🕹️" },
	{ id = "r1_grise", region = 1, rarity = "Common", name = "Gray Disc Console", emoji = "💿" },
	{ id = "r1_noire", region = 1, rarity = "Rare", name = "Slim Disc Console", emoji = "📀" },
	{ id = "r1_portable", region = 1, rarity = "Rare", name = "Widescreen Handheld", emoji = "📱" },
	{ id = "r1_blanche", region = 1, rarity = "Epic", name = "Slim White Console", emoji = "🎮" },
	{ id = "r1_tour", region = 1, rarity = "Legendary", name = "Next-Gen Tower", emoji = "🗼" },
	-- Région 2 : musique
	{ id = "r2_cassette", region = 2, rarity = "Common", name = "Mixtape Cassette", emoji = "📼" },
	{ id = "r2_casque", region = 2, rarity = "Common", name = "Retro Headphones", emoji = "🎧" },
	{ id = "r2_vinyle", region = 2, rarity = "Rare", name = "Shiny Vinyl", emoji = "💿" },
	{ id = "r2_radio", region = 2, rarity = "Epic", name = "Giant Boombox", emoji = "📻" },
	{ id = "r2_guitare", region = 2, rarity = "Legendary", name = "Star Guitar", emoji = "🎸" },
	-- Région 3 : années 2000
	{ id = "r3_clapet", region = 3, rarity = "Common", name = "Flip Phone", emoji = "📱" },
	{ id = "r3_oeuf", region = 3, rarity = "Common", name = "Virtual Pet", emoji = "🥚" },
	{ id = "r3_mp3", region = 3, rarity = "Rare", name = "MP3 Player", emoji = "🎵" },
	{ id = "r3_photo", region = 3, rarity = "Epic", name = "Disposable Camera", emoji = "📷" },
	{ id = "r3_ordi", region = 3, rarity = "Legendary", name = "Bubble Computer", emoji = "🖥️" },
	-- Région 4 : figurines
	{ id = "r4_robot", region = 4, rarity = "Common", name = "Robot Figure", emoji = "🤖" },
	{ id = "r4_toupie", region = 4, rarity = "Common", name = "Battle Top", emoji = "🌀" },
	{ id = "r4_dino", region = 4, rarity = "Rare", name = "Action Dino", emoji = "🦖" },
	{ id = "r4_heros", region = 4, rarity = "Epic", name = "Masked Hero", emoji = "🦸" },
	{ id = "r4_fusee", region = 4, rarity = "Legendary", name = "Collector Rocket", emoji = "🚀" },
	-- Région 5 : trésors cultes
	{ id = "r5_disquette", region = 5, rarity = "Common", name = "Ancient Floppy Disk", emoji = "💽" },
	{ id = "r5_vr", region = 5, rarity = "Common", name = "Prototype VR Headset", emoji = "🥽" },
	{ id = "r5_holo", region = 5, rarity = "Rare", name = "Hologram Crystal", emoji = "🔮" },
	{ id = "r5_couronne", region = 5, rarity = "Epic", name = "Champion's Crown", emoji = "👑" },
	{ id = "r5_dragon", region = 5, rarity = "Legendary", name = "Pixel Dragon Egg", emoji = "🐉" },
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
	r1_borne = "rbxassetid://133408376202481",
	r1_cartouche = "rbxassetid://85650880411284",
	r1_grise = "rbxassetid://96632091892131",
	r1_joystick = "rbxassetid://133641562219196",
	r1_manette = "rbxassetid://77628996970955",
	r1_noire = "rbxassetid://133895418704690",
	r1_poche = "rbxassetid://104478718562935",
	r1_portable = "rbxassetid://96790873398382",
	r1_tour = "rbxassetid://121286258960794",
	r2_casque = "rbxassetid://113785178860586",
	r2_cassette = "rbxassetid://83937448897286",
	r2_guitare = "rbxassetid://75561038063945",
	r2_radio = "rbxassetid://97171291936471",
	r2_vinyle = "rbxassetid://87864175038294",
	r3_clapet = "rbxassetid://135510503356894",
	r3_mp3 = "rbxassetid://93375182928109",
	r3_oeuf = "rbxassetid://120296900507823",
	r3_ordi = "rbxassetid://90524530654912",
	r3_photo = "rbxassetid://140034504409047",
	r4_dino = "rbxassetid://80610271288299",
	r4_fusee = "rbxassetid://135218248945384",
	r4_heros = "rbxassetid://111962761997295",
	r4_robot = "rbxassetid://138602780463669",
	r4_toupie = "rbxassetid://138206623280959",
	r5_couronne = "rbxassetid://108521097899010",
	r5_disquette = "rbxassetid://117096510072641",
	r5_dragon = "rbxassetid://107517710249041",
	r5_holo = "rbxassetid://74181304039266",
	r5_vr = "rbxassetid://101561714248441",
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
