--[[
	Fouilles & Musée — Config
	Un seul fichier pour équilibrer tout le jeu sans toucher au code.
]]

local Config = {}

Config.GameName = "Fouilles & Musée"

-- RARETÉS ---------------------------------------------------------------
Config.RarityOrder = { "Common", "Rare", "Epic", "Legendary" }
Config.Rarity = {
	Common = { name = "Commun", color = Color3.fromRGB(185, 185, 190), rank = 1, baseValue = 1, sell = 5 },
	Rare = { name = "Rare", color = Color3.fromRGB(60, 150, 255), rank = 2, baseValue = 3, sell = 20 },
	Epic = { name = "Épique", color = Color3.fromRGB(175, 90, 255), rank = 3, baseValue = 8, sell = 80 },
	Legendary = { name = "Légendaire", color = Color3.fromRGB(255, 196, 40), rank = 4, baseValue = 20, sell = 300 },
}

-- BOX (taille = rareté) ---------------------------------------------------
Config.BoxOrder = { "Basic", "Rare", "Epic", "Legendary" }
Config.Boxes = {
	Basic = { name = "Box Basique", rarity = "Common", w = 1, h = 1, minLayers = 1,
		weights = { Common = 82, Rare = 15, Epic = 3, Legendary = 0 } },
	Rare = { name = "Box Rare", rarity = "Rare", w = 2, h = 1, minLayers = 1,
		weights = { Common = 66, Rare = 27, Epic = 6, Legendary = 1 } }, -- rare ou mieux 1 fois sur 3
	Epic = { name = "Box Épique", rarity = "Epic", w = 2, h = 2, minLayers = 2,
		weights = { Common = 0, Rare = 72, Epic = 24, Legendary = 4 } }, -- rare minimum
	Legendary = { name = "Box Légendaire", rarity = "Legendary", w = 3, h = 2, minLayers = 3,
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
	baseDamage = 1,
	maxHitsPerSecond = 14, -- anti-autoclicker
	looseArtifactChance = 0.5, -- artefact enterré seul, sans box
}

-- MUSÉE --------------------------------------------------------------------
Config.Museum = {
	startPedestals = 3,
	maxPedestals = 10,
	pedestalBaseCost = 50,
	pedestalCostGrowth = 2.2,
	visitorInterval = 2, -- secondes entre deux visiteurs (avant bonus)
	maxVisibleVisitors = 6, -- par musée (les autres paient sans être affichés)
	wishInterval = 12,
	wishReward = 25, -- × valeur de l'artefact voulu
	boostMult = 2,
	boostTime = 20,
	levelBonus = 0.5, -- +50 % de valeur par niveau
	offlineCapHours = 4,
	offlineRate = 0.5,
}

Config.Workers = { max = 3, baseCost = 250, costGrowth = 4, hitInterval = 1 }
Config.Prestige = { requiredRegion = 3, incomeBonus = 0.5 }

-- BOUTIQUE (gamepasses) : gamepassId = 0 → affiché « Bientôt ». Effets à coder côté serveur.
-- Jamais de box payantes (garde-fou public jeune).
Config.Store = {
	{ id = "income2", name = "Revenus ×2", emoji = "💰", desc = "Ton musée rapporte deux fois plus, pour toujours.", gamepassId = 0 },
	{ id = "goldShovel", name = "Pelle dorée", emoji = "⛏️", desc = "Chaque coup de pelle compte double.", gamepassId = 0 },
	{ id = "vipWorker", name = "Ouvrier VIP", emoji = "👷", desc = "Un ouvrier en plus qui creuse avec toi.", gamepassId = 0 },
}

-- RÉGIONS ------------------------------------------------------------------
local rgb = Color3.fromRGB
Config.Regions = {
	{ id = 1, name = "Plage aux Pixels", theme = "Jeu vidéo", emoji = "🏖️", soil = "Sable",
		layers = { 1, 1 }, layerHp = 2, unlockCost = 0, valueMult = 1, boxCount = { 2, 3 },
		boxWeights = { Basic = 78, Rare = 20, Epic = 2, Legendary = 0 },
		layerColors = { rgb(244, 224, 160), rgb(224, 198, 128), rgb(198, 168, 102) }, hole = rgb(120, 95, 60) },
	{ id = 2, name = "Forêt des Mélodies", theme = "Musique", emoji = "🌲", soil = "Terre",
		layers = { 1, 2 }, layerHp = 3, unlockCost = 400, valueMult = 3, boxCount = { 2, 4 },
		boxWeights = { Basic = 62, Rare = 28, Epic = 9, Legendary = 1 },
		layerColors = { rgb(156, 112, 74), rgb(126, 88, 56), rgb(98, 66, 42) }, hole = rgb(50, 34, 22) },
	{ id = 3, name = "Carrière 2000", theme = "Années 2000", emoji = "⛰️", soil = "Gravier",
		layers = { 2, 2 }, layerHp = 4, unlockCost = 4000, valueMult = 10, boxCount = { 3, 4 },
		boxWeights = { Basic = 48, Rare = 33, Epic = 15, Legendary = 4 },
		layerColors = { rgb(170, 170, 165), rgb(135, 135, 132), rgb(105, 105, 104) }, hole = rgb(45, 45, 48) },
	{ id = 4, name = "Ville des Jouets", theme = "Figurines", emoji = "🏙️", soil = "Pavés",
		layers = { 2, 3 }, layerHp = 5, unlockCost = 40000, valueMult = 35, boxCount = { 3, 5 },
		boxWeights = { Basic = 36, Rare = 35, Epic = 21, Legendary = 8 },
		layerColors = { rgb(190, 110, 90), rgb(160, 88, 72), rgb(120, 66, 56) }, hole = rgb(48, 30, 28) },
	{ id = 5, name = "Volcan des Légendes", theme = "Trésors cultes", emoji = "🌋", soil = "Roche",
		layers = { 3, 3 }, layerHp = 6, unlockCost = 400000, valueMult = 120, boxCount = { 3, 5 },
		boxWeights = { Basic = 25, Rare = 35, Epic = 27, Legendary = 13 },
		layerColors = { rgb(95, 80, 80), rgb(70, 55, 58), rgb(50, 36, 40) }, hole = rgb(140, 40, 20) },
}

-- ARTEFACTS (designs originaux, sans marque réelle) ----------------------
Config.Artifacts = {
	-- Région 1 : jeu vidéo
	{ id = "r1_manette", region = 1, rarity = "Common", name = "Manette Pixel", emoji = "🎮" },
	{ id = "r1_cartouche", region = 1, rarity = "Common", name = "Cartouche Dorée", emoji = "💾" },
	{ id = "r1_joystick", region = 1, rarity = "Rare", name = "Joystick d'Arcade", emoji = "🕹️" },
	{ id = "r1_poche", region = 1, rarity = "Epic", name = "Console de Poche", emoji = "📟" },
	{ id = "r1_borne", region = 1, rarity = "Legendary", name = "Mini Borne d'Arcade", emoji = "👾" },
	-- Région 2 : musique
	{ id = "r2_cassette", region = 2, rarity = "Common", name = "Cassette Mixtape", emoji = "📼" },
	{ id = "r2_casque", region = 2, rarity = "Common", name = "Casque Rétro", emoji = "🎧" },
	{ id = "r2_vinyle", region = 2, rarity = "Rare", name = "Vinyle Brillant", emoji = "💿" },
	{ id = "r2_radio", region = 2, rarity = "Epic", name = "Radio-Cassette Géante", emoji = "📻" },
	{ id = "r2_guitare", region = 2, rarity = "Legendary", name = "Guitare Étoile", emoji = "🎸" },
	-- Région 3 : années 2000
	{ id = "r3_clapet", region = 3, rarity = "Common", name = "Téléphone à Clapet", emoji = "📱" },
	{ id = "r3_oeuf", region = 3, rarity = "Common", name = "Animal Virtuel", emoji = "🥚" },
	{ id = "r3_mp3", region = 3, rarity = "Rare", name = "Lecteur MP3", emoji = "🎵" },
	{ id = "r3_photo", region = 3, rarity = "Epic", name = "Appareil Photo Jetable", emoji = "📷" },
	{ id = "r3_ordi", region = 3, rarity = "Legendary", name = "Ordinateur Bulle", emoji = "🖥️" },
	-- Région 4 : figurines
	{ id = "r4_robot", region = 4, rarity = "Common", name = "Figurine Robot", emoji = "🤖" },
	{ id = "r4_toupie", region = 4, rarity = "Common", name = "Toupie de Combat", emoji = "🌀" },
	{ id = "r4_dino", region = 4, rarity = "Rare", name = "Dino Articulé", emoji = "🦖" },
	{ id = "r4_heros", region = 4, rarity = "Epic", name = "Héros Masqué", emoji = "🦸" },
	{ id = "r4_fusee", region = 4, rarity = "Legendary", name = "Fusée de Collection", emoji = "🚀" },
	-- Région 5 : trésors cultes
	{ id = "r5_disquette", region = 5, rarity = "Common", name = "Disquette Ancienne", emoji = "💽" },
	{ id = "r5_vr", region = 5, rarity = "Common", name = "Casque VR Prototype", emoji = "🥽" },
	{ id = "r5_holo", region = 5, rarity = "Rare", name = "Cristal Hologramme", emoji = "🔮" },
	{ id = "r5_couronne", region = 5, rarity = "Epic", name = "Couronne du Champion", emoji = "👑" },
	{ id = "r5_dragon", region = 5, rarity = "Legendary", name = "Œuf du Dragon Pixel", emoji = "🐉" },
}

-- ARBRE DE COMPÉTENCES ----------------------------------------------------
Config.Branches = {
	{ id = "dig", name = "Fouille", color = rgb(255, 170, 40) },
	{ id = "museum", name = "Musée", color = rgb(70, 200, 110) },
	{ id = "box", name = "Box", color = rgb(60, 150, 255) },
	{ id = "permit", name = "Permis", color = rgb(235, 70, 70) },
}

Config.Nodes = {
	-- Fouille
	{ id = "shovel1", branch = "dig", row = 1, name = "Pelle plus forte", desc = "+1 dégât de pelle", emoji = "⛏️", cost = 1, requires = {}, effect = { damage = 1 } },
	{ id = "time1", branch = "dig", row = 2, name = "Chrono +5 s", desc = "+5 secondes par fouille", emoji = "⏱️", cost = 2, requires = { "shovel1" }, effect = { time = 5 } },
	{ id = "hint1", branch = "dig", row = 3, name = "Flair", desc = "Révèle la silhouette d'1 box", emoji = "👁️", cost = 3, requires = { "time1" }, effect = { hints = 1 } },
	{ id = "shovel2", branch = "dig", row = 4, name = "Pelle en acier", desc = "+1 dégât de pelle", emoji = "🔨", cost = 5, requires = { "hint1" }, effect = { damage = 1 } },
	{ id = "time2", branch = "dig", row = 5, name = "Chrono +5 s", desc = "+5 secondes par fouille", emoji = "⌛", cost = 8, requires = { "shovel2" }, effect = { time = 5 } },
	{ id = "shovel3", branch = "dig", row = 6, name = "Pelle diamant", desc = "+2 dégâts de pelle", emoji = "💎", cost = 12, requires = { "time2" }, effect = { damage = 2 } },
	-- Musée
	{ id = "visit1", branch = "museum", row = 1, name = "Affiches", desc = "+25 % de visiteurs", emoji = "📢", cost = 1, requires = { "shovel1" }, effect = { visitorMult = 0.25 } },
	{ id = "value1", branch = "museum", row = 2, name = "Éclairage pro", desc = "+25 % de valeur des objets", emoji = "💡", cost = 2, requires = { "visit1" }, effect = { valueMult = 0.25 } },
	{ id = "wish1", branch = "museum", row = 3, name = "Guide sympa", desc = "Envies des visiteurs ×2", emoji = "💬", cost = 3, requires = { "value1" }, effect = { wishMult = 1 } },
	{ id = "visit2", branch = "museum", row = 4, name = "Pub à la radio", desc = "+50 % de visiteurs", emoji = "📻", cost = 6, requires = { "wish1" }, effect = { visitorMult = 0.5 } },
	{ id = "value2", branch = "museum", row = 5, name = "Vitrines de luxe", desc = "+50 % de valeur des objets", emoji = "✨", cost = 10, requires = { "visit2" }, effect = { valueMult = 0.5 } },
	-- Box
	{ id = "luck1", branch = "box", row = 1, name = "Chance", desc = "Box et objets plus rares", emoji = "🍀", cost = 2, requires = { "shovel1" }, effect = { luck = 0.25 } },
	{ id = "extra1", branch = "box", row = 2, name = "Gros gisement", desc = "+1 box par fouille", emoji = "📦", cost = 4, requires = { "luck1" }, effect = { extraBoxes = 1 } },
	{ id = "pity1", branch = "box", row = 3, name = "Pity raccourci", desc = "Épique garantie toutes les 20 box", emoji = "🎯", cost = 5, requires = { "extra1" }, effect = { pityReduce = 10 } },
	{ id = "luck2", branch = "box", row = 4, name = "Super chance", desc = "Box et objets encore plus rares", emoji = "🌈", cost = 9, requires = { "pity1" }, effect = { luck = 0.5 } },
	-- Permis (nœuds rouges : nouvelles mécaniques)
	{ id = "workers", branch = "permit", row = 1, name = "Ouvriers", desc = "Débloque les ouvriers qui creusent avec toi", emoji = "👷", cost = 1, currency = "permits", requires = { "shovel2" }, effect = { workers = true } },
	{ id = "keeper", branch = "permit", row = 2, name = "Gardien", desc = "Pose tout seul les nouveaux objets sur les socles libres", emoji = "💂", cost = 1, currency = "permits", requires = { "workers" }, effect = { keeper = true } },
}

-- INDEX ---------------------------------------------------------------------
Config.ArtifactsById = {}
Config.ArtifactsByRegion = {}
for _, r in Config.Regions do
	Config.ArtifactsByRegion[r.id] = { Common = {}, Rare = {}, Epic = {}, Legendary = {}, all = {} }
end
for _, a in Config.Artifacts do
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
	Config.NodesById[n.id] = n
end

function Config.PedestalCost(owned)
	return math.floor(Config.Museum.pedestalBaseCost * Config.Museum.pedestalCostGrowth ^ (owned - Config.Museum.startPedestals))
end

function Config.WorkerCost(owned)
	return math.floor(Config.Workers.baseCost * Config.Workers.costGrowth ^ owned)
end

-- 1234 -> "1,23k"
function Config.Format(n)
	n = n or 0
	local abs = math.abs(n)
	for _, s in { { 1e12, "T" }, { 1e9, "Md" }, { 1e6, "M" }, { 1e3, "k" } } do
		if abs >= s[1] then
			local v = n / s[1]
			local fmt = v >= 100 and "%.0f" or (v >= 10 and "%.1f" or "%.2f")
			local str = string.format(fmt, v):gsub("%.", ",")
			return str .. s[2]
		end
	end
	if abs > 0 and abs < 10 and math.floor(n) ~= n then
		local str = string.format("%.1f", n):gsub("%.", ",")
		return str
	end
	return tostring(math.floor(n))
end

return Config
