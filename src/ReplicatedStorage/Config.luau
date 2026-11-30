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
	Basic = { name = "Basic Box", rarity = "Common", w = 1, h = 1, minLayers = 1,
		weights = { Common = 82, Rare = 15, Epic = 3, Legendary = 0 } },
	Rare = { name = "Rare Box", rarity = "Rare", w = 2, h = 1, minLayers = 1,
		weights = { Common = 66, Rare = 27, Epic = 6, Legendary = 1 } }, -- rare ou mieux 1 fois sur 3
	Epic = { name = "Epic Box", rarity = "Epic", w = 2, h = 2, minLayers = 2,
		weights = { Common = 0, Rare = 72, Epic = 24, Legendary = 4 } }, -- rare minimum
	Legendary = { name = "Legendary Box", rarity = "Legendary", w = 3, h = 2, minLayers = 3,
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

-- VILLE (la carte elle-même est dans tools/BuildMap.luau) ----------------------
Config.City = {
	walkwaySpeed = 20, -- studs/s : un tour du tapis ≈ 33 s
	digZoneMargin = 6, -- studs de tolérance autour du bac (décalage réseau)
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
	{ id = "income2", name = "2x Money", emoji = "💰", desc = "Your museum earns twice as much, forever.", gamepassId = 0 },
	{ id = "goldShovel", name = "Golden Shovel", emoji = "⛏️", desc = "Every shovel hit counts double.", gamepassId = 0 },
	{ id = "vipWorker", name = "VIP Worker", emoji = "👷", desc = "One extra worker digs with you.", gamepassId = 0 },
}

-- RÉGIONS ------------------------------------------------------------------
local rgb = Color3.fromRGB
Config.Regions = {
	{ id = 1, name = "Pixel Beach", theme = "Video Games", emoji = "🏖️", soil = "Sand",
		layers = { 1, 1 }, layerHp = 2, unlockCost = 0, valueMult = 1, boxCount = { 2, 3 },
		boxWeights = { Basic = 78, Rare = 20, Epic = 2, Legendary = 0 },
		layerColors = { rgb(244, 224, 160), rgb(224, 198, 128), rgb(198, 168, 102) }, hole = rgb(120, 95, 60) },
	{ id = 2, name = "Melody Forest", theme = "Music", emoji = "🌲", soil = "Dirt",
		layers = { 1, 2 }, layerHp = 3, unlockCost = 400, valueMult = 3, boxCount = { 2, 4 },
		boxWeights = { Basic = 62, Rare = 28, Epic = 9, Legendary = 1 },
		layerColors = { rgb(156, 112, 74), rgb(126, 88, 56), rgb(98, 66, 42) }, hole = rgb(50, 34, 22) },
	{ id = 3, name = "Y2K Quarry", theme = "2000s", emoji = "⛰️", soil = "Gravel",
		layers = { 2, 2 }, layerHp = 4, unlockCost = 4000, valueMult = 10, boxCount = { 3, 4 },
		boxWeights = { Basic = 48, Rare = 33, Epic = 15, Legendary = 4 },
		layerColors = { rgb(170, 170, 165), rgb(135, 135, 132), rgb(105, 105, 104) }, hole = rgb(45, 45, 48) },
	{ id = 4, name = "Toy Town", theme = "Toys", emoji = "🏙️", soil = "Cobblestone",
		layers = { 2, 3 }, layerHp = 5, unlockCost = 40000, valueMult = 35, boxCount = { 3, 5 },
		boxWeights = { Basic = 36, Rare = 35, Epic = 21, Legendary = 8 },
		layerColors = { rgb(190, 110, 90), rgb(160, 88, 72), rgb(120, 66, 56) }, hole = rgb(48, 30, 28) },
	{ id = 5, name = "Legend Volcano", theme = "Legendary Relics", emoji = "🌋", soil = "Rock",
		layers = { 3, 3 }, layerHp = 6, unlockCost = 400000, valueMult = 120, boxCount = { 3, 5 },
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

-- ARBRE DE COMPÉTENCES ----------------------------------------------------
Config.Branches = {
	{ id = "dig", name = "Digging", color = rgb(255, 170, 40) },
	{ id = "museum", name = "Museum", color = rgb(70, 200, 110) },
	{ id = "box", name = "Boxes", color = rgb(60, 150, 255) },
	{ id = "permit", name = "Permits", color = rgb(235, 70, 70) },
}

Config.Nodes = {
	-- Fouille
	{ id = "shovel1", branch = "dig", row = 1, name = "Stronger Shovel", desc = "+1 shovel damage", emoji = "⛏️", cost = 1, requires = {}, effect = { damage = 1 } },
	{ id = "time1", branch = "dig", row = 2, name = "+5s Timer", desc = "+5 seconds per dig", emoji = "⏱️", cost = 2, requires = { "shovel1" }, effect = { time = 5 } },
	{ id = "hint1", branch = "dig", row = 3, name = "Treasure Sense", desc = "Reveals the outline of 1 box", emoji = "👁️", cost = 3, requires = { "time1" }, effect = { hints = 1 } },
	{ id = "shovel2", branch = "dig", row = 4, name = "Steel Shovel", desc = "+1 shovel damage", emoji = "🔨", cost = 5, requires = { "hint1" }, effect = { damage = 1 } },
	{ id = "time2", branch = "dig", row = 5, name = "+5s Timer", desc = "+5 seconds per dig", emoji = "⌛", cost = 8, requires = { "shovel2" }, effect = { time = 5 } },
	{ id = "shovel3", branch = "dig", row = 6, name = "Diamond Shovel", desc = "+2 shovel damage", emoji = "💎", cost = 12, requires = { "time2" }, effect = { damage = 2 } },
	-- Musée
	{ id = "visit1", branch = "museum", row = 1, name = "Posters", desc = "+25% visitors", emoji = "📢", cost = 1, requires = { "shovel1" }, effect = { visitorMult = 0.25 } },
	{ id = "value1", branch = "museum", row = 2, name = "Pro Lighting", desc = "+25% item value", emoji = "💡", cost = 2, requires = { "visit1" }, effect = { valueMult = 0.25 } },
	{ id = "wish1", branch = "museum", row = 3, name = "Friendly Guide", desc = "2x visitor wishes", emoji = "💬", cost = 3, requires = { "value1" }, effect = { wishMult = 1 } },
	{ id = "visit2", branch = "museum", row = 4, name = "Radio Ads", desc = "+50% visitors", emoji = "📻", cost = 6, requires = { "wish1" }, effect = { visitorMult = 0.5 } },
	{ id = "value2", branch = "museum", row = 5, name = "Luxury Displays", desc = "+50% item value", emoji = "✨", cost = 10, requires = { "visit2" }, effect = { valueMult = 0.5 } },
	-- Box
	{ id = "luck1", branch = "box", row = 1, name = "Luck", desc = "Rarer boxes and items", emoji = "🍀", cost = 2, requires = { "shovel1" }, effect = { luck = 0.25 } },
	{ id = "extra1", branch = "box", row = 2, name = "Rich Deposit", desc = "+1 box per dig", emoji = "📦", cost = 4, requires = { "luck1" }, effect = { extraBoxes = 1 } },
	{ id = "pity1", branch = "box", row = 3, name = "Better Pity", desc = "Epic guaranteed every 20 boxes", emoji = "🎯", cost = 5, requires = { "extra1" }, effect = { pityReduce = 10 } },
	{ id = "luck2", branch = "box", row = 4, name = "Super Luck", desc = "Even rarer boxes and items", emoji = "🌈", cost = 9, requires = { "pity1" }, effect = { luck = 0.5 } },
	-- Permis (nœuds rouges : nouvelles mécaniques)
	{ id = "workers", branch = "permit", row = 1, name = "Workers", desc = "Unlocks workers who dig with you", emoji = "👷", cost = 1, currency = "permits", requires = { "shovel2" }, effect = { workers = true } },
	{ id = "keeper", branch = "permit", row = 2, name = "Keeper", desc = "Places new items on free pedestals for you", emoji = "💂", cost = 1, currency = "permits", requires = { "workers" }, effect = { keeper = true } },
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
