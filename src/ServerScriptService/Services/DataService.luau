--[[
	DataService : sauvegarde DataStore, autosave toutes les 60 s et à la déconnexion.

	Règles de sûreté :
	- Une partie qui n'a pas pu être LUE n'est jamais sauvegardée (sinon une panne de Roblox écraserait la vraie
	  sauvegarde par une partie neuve) : Load renvoie nil et Main expulse le joueur avec « rejoin ».
	- Verrou de session (`_lock` = serveur + heure, rafraîchi à chaque sauvegarde) : un serveur n'écrit que s'il
	  tient le verrou. Si un autre serveur l'a pris (le joueur a changé de serveur), on n'écrase plus rien.
	- Écritures par UpdateAsync ; sauvegarde de départ réessayée 3 fois.
	- Seul Studio sans accès aux API coupe le DataStore (on joue alors sans sauvegarde).
]]
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"))

local Data = {}
local profiles = {}
local lostLock = {} -- [player] = true : un autre serveur a pris la partie, on n'écrit plus
local store = nil

local STORE_NAME = "FouillesMusee_v2"
-- Délais (en secondes). Modifiables par l'outil de test pour aller vite.
Data.Timing = {
	readRetries = 3, -- lectures ratées avant d'abandonner
	retryWait = 1.5,
	lockWaits = 6, -- attentes quand un autre serveur tient encore la partie, puis on la reprend
	lockWait = 2.5,
	lockTTL = 150, -- un verrou plus vieux est abandonné (serveur planté) ; l'autosave le rafraîchit toutes les 60 s
	saveRetries = 3,
}

local function defaultData()
	return {
		version = 10,
		money = 0,
		research = 0,
		prestige = 0,
		worldMaxed = {}, -- ["n"] = niveau (3 ou plus) atteint par tous les trésors du monde n (bonus de l'Index, gardé au prestige)
		artifacts = {}, -- [id] = { level, copies (doubles vers le niveau suivant), sold, out (vendu au stand Sell : ni posé ni en inventaire) }
		inventory = {}, -- ids des objets possédés pas encore posés
		placed = {}, -- ["<uid>"] = { id, f (étage), x, z, r (quart de tour 0..3), bank (argent empilé à ramasser) } : objets posés au sol
		hotbar = {}, -- ["1".."5"] = "i:<id>" (objet) ou "b:<type>" (box)
		deposits = {}, -- ["<uid>"] = { k, r (région), x, z, at (heure d'ouverture, os.time) } : box posées à l'arrière
		nextUid = 1,
		nodes = {}, -- [id] = niveau
		regions = { 1 },
		currentRegion = 1,
		boxes = {}, -- { {k = kind, r = region} }
		crates = {}, -- ["Basic:1"] = true : caisses déjà obtenues (stand Crate Shop), gardées au prestige
		crateBuys = {}, -- ["Basic:1"] = n : caisses achetées au stand dans la partie (prix × growth^n, remis à zéro au prestige)
		pity = 0,
		workers = 0,
		drills = {}, -- ["1".."4"] = { level = 1..10, at = heure de la prochaine caisse, crates = { {k, r}… } empilées devant } (1 + prestiges foreuses ; niveaux et piles remis à zéro au prestige)
		upgrades = { ticket = 0, flow = 0 }, -- niveaux du stand Upgrades (remis à zéro au prestige)
		runEarned = 0, -- argent gagné depuis le dernier prestige (seuil du prestige)
		peakIncome = 0, -- meilleur revenu/s depuis le dernier prestige (prix du stand Upgrades, ne baisse pas)
		peakEver = 0, -- meilleur revenu/s de toutes les parties (prix de l'installation gaming)
		tutorial = 0,
		tour = 0, -- parcours guidé après le prestige 1 (Config.Tour)
		tourV = 2, -- v2 (2026-12-03) : Research, Dig, Practice, Tap the Visitor, Upgrade, re-creuser (v1 : Research, Dig, Upgrade, Drill, Floor 1)
		wishTaps = 0, -- bulles touchées pendant la leçon en cours (tutoriel « Tap the Visitor » ou parcours), Config.WishLessonTaps
		tutorialV = 9, -- v9 (2026-12-03) : 10 étapes, « gestion du musée » (9) ajoutée avant la fin ; v8 (2026-12-03) : 9 étapes, « Go Practice » et « Collect Money » retirées ; v7 : 11 étapes, « Tap the Visitor » en 7 (v6 : 10 étapes, « Buy an Upgrade » retirée ; v5 : 11 étapes, « Collect Money » en 7 ; v4 : 10 = terminé ; v3 : 8 ; v2 : 7 ; avant : 5)
		practice = { points = 0, tier = 1 }, -- zone gaming : points de chance gagnés sur le canapé, décor de l'installation ; `setup` = niveau de l'installation (1..Config.Practice.setupMaxCap, sans plafond par prestige depuis le 2026-12-03, posé par PracticeService, ancien `tier` t → (t-1) × setupPerTier + 1) (gardés au prestige)
		collections = {}, -- ["1"] = true
		firstLegendary = false,
		daily = { last = 0, streak = 0, got = {} }, -- last = heure de la dernière récompense réclamée (fenêtre DAYPASS) ; got["1".."7"] = argent reçu ce jour-là (cycle en cours)
		seen = {}, -- [id] = true : objets déjà regardés dans l'Index (sinon pastille « ! »)
		lastOnline = os.time(),
		-- visitors/earned : classements ; crates = caisses sorties du sable ; rareGift = caisse Rare garantie reçue ;
		-- regionDigs["n"] = fouilles faites dans le monde n ; epicGift = caisse Epic offerte du monde 2 (Config.StartGifts) :
		-- nil, "found" (sortie du sable, l'objet Epic attend son ouverture) puis "done" ; prestigeReady = a eu de quoi
		-- payer le prestige 1 (funnel d'onboarding)
		stats = { digs = 0, opened = 0, visitors = 0, earned = 0, crates = 0, rareGift = false, regionDigs = {} },
		likes = 0, -- likes reçus par le musée (classement)
		liked = {}, -- ["<UserId du propriétaire>"] = jour (os.time() // 86400) : musées likés aujourd'hui (un like par musée et par jour)
		statsStep = 0, -- dernière étape du funnel d'onboarding envoyée (StatsService ; 99 = partie d'avant les stats)
		magnet = 0, -- niveau de l'aimant de récolte acheté en dollars (0 à 5, gardé au prestige)
		-- achats Robux à effet durable (PassService, gardés au prestige) : luck = secondes de chance ×5 restantes
		-- (ne filent qu'en jeu) ; skips = caisses à ouvrir tout de suite (Open All Crates payé sans caisse posée)
		boosts = { luck = 0, crates = 0, money = 0, skips = 0 }, -- crates = Fast Crates, money = 2x Money (secondes)
		-- Tokens (Config.Tokens, 2026-12-03) : gagnés en jouant, gardés au prestige, achètent les caisses du Crate Shop ;
		-- tokenTime = secondes de jeu vers le prochain
		tokens = 0,
		tokenTime = 0,
		-- Boss de la zone gaming (Config.Bosses, 2026-12-03) : power = compteur 🎮 (points gagnés sur le canapé, jamais
		-- remis à zéro) ; beaten["1".."4"] = true : boss battu, bonus permanent (jamais remis à zéro au prestige)
		gaming = { power = 0, beaten = {} },
		-- Demandes de favori déjà faites (Config.Favorite, 2026-12-03) : ["prestige1"], ["legendary"], ["world4"] = true
		favAsks = {},
	}
end

-- v2 -> v3 : une compétence à niveaux ("shovel" = 3) devient des points distincts (shovel_1..3) ;
-- les points qui mènent à un point acquis sont offerts (sinon il flotterait seul dans l'arbre)
local function migrateTree(data)
	local nodes = {}
	for id, level in data.nodes or {} do
		if type(level) == "number" then
			for i = 1, level do
				local n = Config.NodesById[id .. "_" .. i] or (i == 1 and Config.NodesById[id])
				if n then
					nodes[n.id] = 1
				end
			end
		end
	end
	local changed = true
	while changed do
		changed = false
		for id in nodes do
			local node = Config.NodesById[id]
			local has = function(r)
				return nodes[r] ~= nil
			end
			if not Config.NodeReqsMet(node, has) then
				-- point d'une suite-pont : on offre le premier voisin ; sinon tous les points requis
				for _, r in node.requires do
					if not nodes[r] then
						nodes[r] = 1
						changed = true
						if node.anyOf then
							break
						end
					end
				end
			end
		end
	end
	data.nodes = nodes
	data.version = 3
end

-- Prix de l'arbre jusqu'au 2026-12-02 (v6), pour rembourser la baisse (v7)
local OLD_COSTS_V6 = {
	shovel = { 2, 2, 2, 2, 3 }, time = { 1, 1, 2, 3, 3 }, hint = { 2, 3, 4 }, power = { 1, 2, 3, 4 }, crit = { 3, 4, 5 },
	museum = { 2 }, visit = { 1, 2, 2, 3, 3 }, value = { 1, 2, 2, 3, 3 }, wish = { 2, 3, 3, 4 }, benches = { 2, 2, 3 },
	gift = { 2, 3, 3 }, lucky = { 3 }, luck = { 2, 3, 3, 4, 5 }, nose = { 3, 4, 5 }, double = { 3, 4, 4, 5 },
	pity = { 3, 4, 4, 5 }, boxes = { 3 }, quick = { 2, 3, 3, 4 }, slots = { 2, 3, 4 },
}
-- Points retirés de l'arbre le 2026-12-03 (v8 et v9) et leurs prix (les mêmes en v7 et v8), pour les rembourser :
-- suites entières (nose, pity, quick) ou derniers niveaux (double_3-4, crowd_4, money_5)
local REMOVED_COSTS = {
	nose = { 2, 2, 2 }, pity = { 2, 2, 2, 2 }, quick = { 1, 2, 2, 2 }, double = { 2, 2, 2, 2 },
	crowd = { 1, 2, 2, 2 }, money = { 1, 2, 2, 2, 2 },
	-- (v10 : Lucky Strike réduit à une bulle « crit » ; une sauvegarde d'avant la v9 se fait rembourser crit_1..3)
	crit = { 2, 2, 2 },
}

-- Prix d'un point (« pity_3 » ou « boxes ») dans une de ces tables, 0 s'il n'y est pas
local function costIn(tbl, id)
	local series, i = string.match(id, "^(.-)_(%d+)$")
	local costs = tbl[series or id]
	return costs and (costs[tonumber(i) or 1] or 0) or 0
end
local function oldCostV6(id)
	return costIn(OLD_COSTS_V6, id)
end

-- Points achetés qui ne sont plus reliés au Camp (l'arbre a changé) : retirés ; renvoie leur prix du jour à rembourser.
-- Relié = ses prérequis (Config.NodeReqsMet) sont eux-mêmes reliés, en partant du Camp (les suites-ponts se
-- demandent l'une l'autre : un simple test « prérequis possédés » laisserait une paire isolée)
local function pruneTree(nodes)
	local ok, grew = {}, true
	while grew do
		grew = false
		for id in nodes do
			local node = Config.NodesById[id]
			if node and not ok[id] and Config.NodeReqsMet(node, function(r)
				return ok[r] == true
			end) then
				ok[id] = true
				grew = true
			end
		end
	end
	local refund = 0
	for id in nodes do
		if not ok[id] then
			local node = Config.NodesById[id]
			refund += node and node.cost or 0
			nodes[id] = nil
		end
	end
	return refund
end

-- v3 -> v4 (arbre v4, décisions de l'auteur 2026-12-01) : les points retirés (Golden Pickaxe, Rich Deposit,
-- Keeper, Lucky Strike IV) sont remboursés à leur ancien prix ; un point dont le point d'avant manque
-- (Workers dépend maintenant de Power Dig IV) est retiré et remboursé au prix du jour
local OLD_COSTS = { golden_1 = 5, golden_2 = 6, golden_3 = 8, extra_1 = 4, extra_2 = 5, extra_3 = 6, crit_4 = 5 }
local OLD_PERMITS = { keeper = 1 }
local function migrateTreeV4(data)
	local nodes = type(data.nodes) == "table" and data.nodes or {}
	local research, permits = 0, 0
	for id in nodes do
		if not Config.NodesById[id] then
			research += OLD_COSTS[id] or oldCostV6(id)
			permits += OLD_PERMITS[id] or 0
			nodes[id] = nil
		end
	end
	local changed = true
	while changed do
		changed = false
		for id in nodes do
			local node = Config.NodesById[id]
			if not Config.NodeReqsMet(node, function(r)
				return nodes[r] ~= nil
			end) then
				if node.currency == "permits" then
					permits += node.cost
				else
					research += node.cost
				end
				nodes[id] = nil
				changed = true
			end
		end
	end
	data.nodes = nodes
	data.research = (tonumber(data.research) or 0) + research
	data.permits = (tonumber(data.permits) or 0) + permits
	data.version = 4
end

-- v1 -> v2 : objets exposés remis dans l'inventaire, anciens nœuds renommés
local function migrateV1(data)
	for _, id in data.displayed or {} do
		if not table.find(data.inventory, id) then
			table.insert(data.inventory, id)
		end
	end
	data.displayed = nil
	data.pedestals = nil
	local oldNodes = { shovel1 = "shovel", shovel2 = "power", shovel3 = "power", time1 = "time", time2 = "time", hint1 = "hint",
		visit1 = "visit", visit2 = "visit", value1 = "value", value2 = "value", wish1 = "wish", luck1 = "luck", luck2 = "luck",
		extra1 = "extra", pity1 = "pity", workers = "workers", keeper = "keeper" }
	local nodes = {}
	for id in data.nodes or {} do
		local new = oldNodes[id]
		local node = new and Config.NodesById[new]
		if node then
			nodes[new] = math.min(node.max, (nodes[new] or 0) + 1)
		end
	end
	data.nodes = nodes
end

-- Anciennes sauvegardes (v1 : socles, nœuds à un seul niveau) -> v2 -> v3 -> v4
local function migrate(data)
	local v = data.version or 1
	if v == 2 then
		migrateTree(data)
	elseif v < 2 then
		migrateV1(data)
		migrateTree(data)
	end
	if data.version == 3 then
		migrateTreeV4(data)
	end
	-- v4 -> v5 (2026-12-01) : le point « Workers » de l'arbre est retiré (ouvriers débloqués par le monde 3) : permis rendu
	if data.version == 4 then
		if type(data.nodes) == "table" and data.nodes.workers then
			data.nodes.workers = nil
			data.permits = (tonumber(data.permits) or 0) + 1
		end
		data.version = 5
	end
	-- v5 -> v6 (2026-12-02, décision de l'auteur) : permis supprimés, chacun devient Config.Research.perOldPermit points de recherche
	if data.version == 5 then
		data.research = (tonumber(data.research) or 0) + (tonumber(data.permits) or 0) * Config.Research.perOldPermit
		data.permits = nil
		data.version = 6
	end
	-- v6 -> v7 (2026-12-02, décision de l'auteur : « la recherche devient trop dure ») : plus aucun point de l'arbre
	-- au-dessus de 2 🧪 ; chaque point déjà acheté rend la différence entre son ancien prix et le nouveau
	if data.version == 6 then
		local refund = 0
		for series, costs in OLD_COSTS_V6 do
			for i, old in costs do
				local id = #costs == 1 and series or (series .. "_" .. i)
				local node = Config.NodesById[id]
				-- (point retiré en v8 : son prix v7, remboursé juste après)
				local new = node and node.cost or (costIn(REMOVED_COSTS, id) > 0 and costIn(REMOVED_COSTS, id))
				if type(data.nodes) == "table" and data.nodes[id] and new then
					refund += math.max(0, old - new)
				end
			end
		end
		data.research = (tonumber(data.research) or 0) + refund
		data.version = 7
	end
	-- v7/v8 -> v9 (2026-12-03, décisions de l'auteur) : v8 = Treasure Nose, Better Pity et Quick Unboxing retirés ;
	-- v9 = Double Find III-IV, Big Crowds IV et Big Spenders V retirés (les coins deviennent Strong Workers). Chaque
	-- point retiré est remboursé à son prix, puis tout point qui n'est plus relié au Camp l'est au prix du jour.
	if data.version == 7 or data.version == 8 then
		local refund = 0
		if type(data.nodes) == "table" then
			for id in data.nodes do
				if not Config.NodesById[id] then
					refund += costIn(REMOVED_COSTS, id)
					data.nodes[id] = nil
				end
			end
			refund += pruneTree(data.nodes)
		end
		data.research = (tonumber(data.research) or 0) + refund
		data.version = 9
	end
	-- v9 -> v10 (2026-12-03, décision de l'auteur : « Lucky Strike, c'est trop fort ») : la suite Lucky Strike passe de
	-- 3 bulles (crit_1..3, +8 % chacune) à une seule (id « crit ») : crit_1 devient « crit », crit_2 et crit_3 sont
	-- retirés et remboursés à leur prix (2 🧪 chacun), puis tout point plus relié au Camp l'est au prix du jour
	if data.version == 9 then
		local refund = 0
		local nodes = data.nodes
		if type(nodes) == "table" then
			if nodes.crit_1 then
				nodes.crit_1 = nil
				nodes.crit = 1
			end
			for _, id in { "crit_2", "crit_3" } do
				if nodes[id] then
					refund += 2
					nodes[id] = nil
				end
			end
			refund += pruneTree(nodes)
		end
		data.research = (tonumber(data.research) or 0) + refund
		data.version = 10
	end
	return data
end

-- Box posées sur l'ancienne grille libre (avant les 15 emplacements fixes) : rangées sur les emplacements
-- libres, dans l'ordre ; s'il n'y a plus de place, elles retournent dans le sac
-- Trésors posés hors des places fixes (anciennes parties, pose libre) : rangés sur la première place libre
-- du même étage, sinon d'un autre étage ouvert, sinon remis dans l'inventaire
local function fixPlaced(data)
	if type(data.placed) ~= "table" then
		return
	end
	local used, moved = {}, {}
	local uids = {}
	for uid in data.placed do
		table.insert(uids, uid)
	end
	table.sort(uids, function(a, b)
		return (tonumber(a) or 0) < (tonumber(b) or 0)
	end)
	for _, uid in uids do
		local p = data.placed[uid]
		local i = Config.TreasureSlotIndex(p.f, p.x, p.z)
		local key = i and (p.f .. ":" .. i)
		if key and not used[key] then
			used[key] = true
		else
			table.insert(moved, uid)
		end
	end
	for _, uid in moved do
		local p = data.placed[uid]
		local floors = { p.f }
		for f = 0, math.max(0, tonumber(data.prestige) or 0) do
			if f ~= p.f then
				table.insert(floors, f)
			end
		end
		local done = false
		for _, f in floors do
			for i, s in Config.TreasureSlots(f) do
				if not used[f .. ":" .. i] then
					used[f .. ":" .. i] = true
					p.f, p.x, p.z = f, s.x, s.z
					done = true
					break
				end
			end
			if done then
				break
			end
		end
		if not done then
			data.placed[uid] = nil
			table.insert(data.inventory, p.id)
		end
	end
end

local function fixDeposits(data)
	if type(data.deposits) ~= "table" then
		return
	end
	local used, moved = {}, {}
	for uid, d in data.deposits do
		local i = Config.DepositSlotIndex(d.x, d.z)
		if i and not used[i] then
			used[i] = true
		else
			table.insert(moved, uid)
		end
	end
	table.sort(moved)
	for _, uid in moved do
		local d = data.deposits[uid]
		local free
		for i in Config.DepositSlots() do
			if not used[i] then
				free = i
				break
			end
		end
		if free then
			local s = Config.DepositSlots()[free]
			used[free] = true
			d.x, d.z = s.x, s.z
		else
			data.deposits[uid] = nil
			table.insert(data.boxes, { k = d.k, r = d.r })
		end
	end
end

local function reconcile(data, template)
	for k, v in template do
		if data[k] == nil then
			data[k] = v
		elseif type(v) == "table" and type(data[k]) == "table" and (k == "daily" or k == "stats" or k == "upgrades" or k == "practice") then
			reconcile(data[k], v)
		end
	end
	return data
end

function Data.Init(_services)
	-- Studio : attribut FreshSave = true sur ServerStorage (posé en Édition avant Play) → partie neuve, rien lu
	-- ni écrit. Sert aux tests « de zéro » sans toucher la vraie sauvegarde (la place est enregistrée sur Roblox).
	if RunService:IsStudio() and game:GetService("ServerStorage"):GetAttribute("FreshSave") == true then
		warn("[DataService] FreshSave : partie neuve, aucune sauvegarde lue ni écrite.")
		store = nil
		return
	end
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(STORE_NAME)
	end)
	if not ok then
		warn("[DataService] DataStore indisponible, la partie ne sera pas sauvegardée : " .. tostring(err))
		store = nil
	end
end

local function keyOf(player)
	return "p_" .. player.UserId
end

local function myLock()
	return { job = game.JobId, t = os.time() }
end

-- Seule l'erreur « Studio sans accès aux API » coupe le DataStore (une panne en ligne ne doit jamais le couper)
local function isStudioNoAccess(msg)
	-- (ex. « 403: Cannot write to DataStore from studio if API access is not enabled. »)
	local m = msg:lower()
	return RunService:IsStudio() and (m:find("studio", 1, true) ~= nil or m:find("403", 1, true) ~= nil)
end

-- Lecture + prise du verrou en une seule opération. Renvoie (ok, valeur lue, verrouillée par un autre serveur)
local function readAndLock(player)
	local read, lockedElsewhere = nil, false
	local ok, err = pcall(function()
		store:UpdateAsync(keyOf(player), function(old)
			read, lockedElsewhere = old, false
			if type(old) ~= "table" then
				-- Nouveau joueur : le verrou est posé tout de suite (sinon un 2e serveur qui le charge en même temps
				-- lancerait aussi sa partie neuve, et l'une des deux serait perdue). Load le lit comme une partie neuve.
				return { _lock = myLock() }
			end
			local lock = old._lock
			if type(lock) == "table" and lock.job ~= game.JobId and os.time() - (tonumber(lock.t) or 0) < Data.Timing.lockTTL then
				lockedElsewhere = true
				return nil
			end
			local new = table.clone(old)
			new._lock = myLock()
			return new
		end)
	end)
	return ok, ok and read or err, lockedElsewhere
end

-- Renvoie les données du joueur, ou nil si elles n'ont pas pu être lues (le joueur doit alors être expulsé)
function Data.Load(player)
	if not store then
		local data = defaultData() -- Studio sans accès aux API : partie non sauvegardée
		profiles[player] = data
		return data
	end
	local loaded, readOk = nil, false
	local failures, lockWaits = 0, 0
	while true do
		local ok, value, lockedElsewhere = readAndLock(player)
		if not ok then
			local msg = tostring(value)
			warn(("[DataService] Lecture échouée (%d/%d) : %s"):format(failures + 1, Data.Timing.readRetries, msg))
			if isStudioNoAccess(msg) then
				warn("[DataService] Active 'Enable Studio Access to API Services' pour sauvegarder en test.")
				store = nil
				return Data.Load(player)
			end
			failures += 1
			if failures >= Data.Timing.readRetries then
				break
			end
			task.wait(Data.Timing.retryWait)
		elseif lockedElsewhere and lockWaits < Data.Timing.lockWaits then
			-- L'ancien serveur est en train de sauvegarder (changement de serveur) : on lui laisse le temps
			lockWaits += 1
			task.wait(Data.Timing.lockWait)
		elseif lockedElsewhere then
			-- Il ne relâche pas : on reprend la partie (l'ancien serveur verra qu'il a perdu le verrou)
			local stole, err = pcall(function()
				store:UpdateAsync(keyOf(player), function(old)
					if type(old) ~= "table" then
						return nil
					end
					loaded = old
					local new = table.clone(old)
					new._lock = myLock()
					return new
				end)
			end)
			readOk = stole
			if not stole then
				warn("[DataService] Reprise du verrou échouée : " .. tostring(err))
			end
			break
		else
			loaded, readOk = value, true
			break
		end
	end
	if not readOk then
		return nil
	end
	if type(loaded) == "table" then
		local rest = table.clone(loaded)
		rest._lock = nil
		if next(rest) == nil then
			loaded = nil -- seulement le verrou posé à l'arrivée d'un nouveau joueur : partie neuve
		end
	end
	local data
	if type(loaded) == "table" then
		loaded = table.clone(loaded)
		loaded._lock = nil
		local hadSeen = type(loaded.seen) == "table"
		if loaded.statsStep == nil then
			loaded.statsStep = 99 -- partie d'avant le module de stats : pas de funnel d'onboarding
		end
		-- (les conversions ci-dessous mènent d'abord à la numérotation v7, où 11 = terminé, puis v7 → v8)
		local V7_DONE = 11
		if loaded.tutorialV == nil and type(loaded.tutorial) == "number" and loaded.tutorial >= 5 then
			loaded.tutorial = V7_DONE -- ancien tutoriel en 5 étapes déjà fini
		elseif loaded.tutorialV == 2 and type(loaded.tutorial) == "number" and loaded.tutorial >= 7 then
			loaded.tutorial = V7_DONE -- tutoriel v2 (7 = fini) : l'étape « Go Practice » s'est glissée avant la fin
		elseif loaded.tutorialV == 3 and type(loaded.tutorial) == "number" and loaded.tutorial >= 8 then
			loaded.tutorial = V7_DONE -- tutoriel v3 (8 = fini) : « Claim the Gift » et « Buy a Drill » ajoutées en 7 et 8
		end
		if loaded.tutorialV == 4 and type(loaded.tutorial) == "number" and loaded.tutorial >= 7 then
			loaded.tutorial += 1 -- tutoriel v4 : « Collect Money » s'est glissée en 7 (Gift, Drill, re-creuser, fin décalés)
		end
		if (loaded.tutorialV == 4 or loaded.tutorialV == 5) and type(loaded.tutorial) == "number" and loaded.tutorial > 5 then
			loaded.tutorial -= 1 -- tutoriel v5 : « Buy an Upgrade » (5) retirée, les étapes suivantes reculent d'un cran
		end
		if (loaded.tutorialV == 4 or loaded.tutorialV == 5 or loaded.tutorialV == 6) and type(loaded.tutorial) == "number" and loaded.tutorial >= 7 then
			loaded.tutorial += 1 -- tutoriel v6 : « Tap the Visitor » s'est glissée en 7 (Gift, Drill, re-creuser, fin décalés)
		end
		if (tonumber(loaded.tutorialV) or 0) <= 7 and type(loaded.tutorial) == "number" and loaded.tutorial >= 5 then
			-- tutoriel v7 : « Go Practice » (5) et « Collect Money » (6) retirées (2026-12-03) ; Tap the Visitor 7 → 5,
			-- Gift 8 → 6, Drill 9 → 7, re-creuser 10 → 8, fin 11 → 9
			loaded.tutorial = math.max(Config.TutorialWish, loaded.tutorial - 2)
		end
		if (tonumber(loaded.tutorialV) or 0) <= 8 and type(loaded.tutorial) == "number" and loaded.tutorial >= Config.TutorialMuseum then
			-- tutoriel v8 (9 = fini) : « gestion du musée » ajoutée en 9 (2026-12-03) ; une partie déjà finie le reste
			loaded.tutorial = Config.TutorialDone
		end
		if type(loaded.tutorial) == "number" then
			loaded.tutorial = math.clamp(loaded.tutorial, 0, Config.TutorialDone)
		end
		loaded.tutorialV = 9
		-- Parcours après le prestige 1, v1 → v2 (2026-12-03) : 3 Buy an Upgrade → Buy an Upgrade ; 4 Buy a Drill,
		-- 5 Go to Floor 1, 6 fini → fini (étapes retirées) ; 1 et 2 (Research, Dig) inchangées
		if loaded.tourV == nil and type(loaded.tour) == "number" and loaded.tour >= 3 then
			loaded.tour = loaded.tour == 3 and Config.Tour.upgrade or Config.Tour.done
		end
		loaded.tourV = 2
		-- Compteur 🎮 des boss (2026-12-03) : une partie d'avant les boss part des points d'entraînement qu'elle a déjà
		if type(loaded.gaming) ~= "table" then
			local pr = type(loaded.practice) == "table" and loaded.practice or {}
			loaded.gaming = { power = math.max(0, tonumber(pr.points) or 0), beaten = {} }
		end
		data = reconcile(migrate(loaded), defaultData())
		fixDeposits(data)
		fixPlaced(data)
		-- Un seul exemplaire de chaque trésor au musée (décision de l'auteur 2026-12-03) : un trésor posé deux fois
		-- (permis quelques heures le 2026-12-03) garde sa plus ancienne place, l'autre revient dans le sac (à vendre ;
		-- l'argent empilé dessus est versé)
		do
			local uids, shown = {}, {}
			for uid in data.placed do
				table.insert(uids, uid)
			end
			table.sort(uids, function(a, b)
				return (tonumber(a) or 0) < (tonumber(b) or 0)
			end)
			for _, uid in uids do
				local p = data.placed[uid]
				if shown[p.id] then
					data.placed[uid] = nil
					local bank = (tonumber(p.bank) or 0)
					if bank == bank and bank > 0 and bank < math.huge then
						data.money = (tonumber(data.money) or 0) + bank
					end
					table.insert(data.inventory, p.id)
				else
					shown[p.id] = true
				end
			end
		end
		-- Aimant : ancien achat unique (true) = niveau 1 des 5 niveaux
		if type(data.magnet) ~= "number" then
			data.magnet = data.magnet == true and 1 or 0
		end
		data.magnet = math.clamp(math.floor(data.magnet), 0, #Config.Collect.magnet)
		if type(data.magnetUse) ~= "number" then
			data.magnetUse = nil -- aimant choisi dans le menu (nil = le meilleur)
		end
		if type(data.boosts) ~= "table" then
			data.boosts = { luck = 0, skips = 0 }
		end
		data.tokens = math.max(0, math.floor(tonumber(data.tokens) or 0))
		data.tokenTime = math.max(0, tonumber(data.tokenTime) or 0)
		data.tokenPasses = nil -- (essai du 2026-12-03 : passes du Store en tokens, retiré)
		do -- compteur 🎮 et boss battus : nombre fini ≥ 0, clés texte des boss qui existent
			local g = data.gaming
			local p = tonumber(g.power) or 0
			g.power = (p == p and p < math.huge) and math.max(0, p) or 0
			local beaten = {}
			for i in Config.Bosses do
				if type(g.beaten) == "table" and g.beaten[tostring(i)] == true then
					beaten[tostring(i)] = true
				end
			end
			g.beaten = beaten
		end
		for _, k in { "luck", "crates", "money", "skips", "qLuck", "qMoney" } do
			data.boosts[k] = math.max(0, math.floor(tonumber(data.boosts[k]) or 0))
		end
		if not hadSeen then
			-- Ancienne partie : tout ce qui est déjà trouvé compte comme vu (pas de pluie de « ! »)
			for id in data.artifacts do
				data.seen[id] = true
			end
		end
		-- Niveaux par doubles : niveau ramené au max du moment (2026-12-02 : max 3, les niveaux 4 deviennent 3 ; leur
		-- valeur ne baisse pas, levelMult a été relevé pour que le niveau 3 vaille l'ancien niveau 4). Les doubles déjà
		-- réunis suivent la règle du moment (Config.LevelCopies : 1 puis 3) : ils font monter le niveau tout de suite,
		-- avec les points de recherche du niveau gagné (rien n'est perdu, rien n'est donné deux fois : doubles consommés).
		-- (2026-12-03 : le max dépend du monde et du prestige, Config.ItemMaxLevel ; au max, copies = nil, et un trésor
		-- au max dont le max monte (prestige) repart à 0 double vers le niveau suivant)
		local prestige = tonumber(data.prestige) or 0
		for id, owned in data.artifacts do
			if type(owned) == "table" then
				local maxLevel = Config.ItemMaxLevel(id, prestige)
				owned.level = math.clamp(math.floor(tonumber(owned.level) or 1), 1, maxLevel)
				owned.copies = owned.level < maxLevel and math.max(0, math.floor(tonumber(owned.copies) or 0)) or nil
				while owned.copies and owned.copies >= Config.LevelNeed(owned.level) do
					owned.copies -= Config.LevelNeed(owned.level)
					owned.level += 1
					data.research = (tonumber(data.research) or 0) + Config.Research.perLevelUp
					if owned.level >= maxLevel then
						owned.copies = nil
					end
				end
			end
		end
		-- 2e palier de l'Index (2026-12-02) : plus haut niveau atteint par tous les trésors du monde (`true` des
		-- anciennes parties = niveau 3, Config.WorldMaxedLevel ; 2026-12-03)
		data.worldMaxed = type(data.worldMaxed) == "table" and data.worldMaxed or {}
		for r in Config.Regions do
			local key = tostring(r)
			local best = Config.WorldMaxedLevel(data.worldMaxed, r)
			local low = Config.WorldMinLevel(data.artifacts, r)
			if low >= Config.MaxLevel and low > (best or 0) then
				best = low
			end
			data.worldMaxed[key] = best
		end
	else
		data = defaultData()
	end
	lostLock[player] = nil
	profiles[player] = data
	return data
end

function Data.Get(player)
	return profiles[player]
end

-- Studio uniquement (StudioDebug "reset") : repart de données neuves
function Data.Reset(player)
	if profiles[player] then
		profiles[player] = defaultData()
	end
end

-- Une écriture. `release` = le joueur part : on rend le verrou. Renvoie "ok" (écrit), "refused" (un autre serveur
-- tient la partie : rien à réessayer) ou "error" (panne : à réessayer).
local function writeOnce(player, data, release)
	local refused = false
	local ok, err = pcall(function()
		store:UpdateAsync(keyOf(player), function(old)
			refused = false
			local lock = type(old) == "table" and old._lock
			if type(lock) == "table" and lock.job ~= game.JobId then
				refused = true -- un autre serveur a la partie : ne rien écraser
				return nil
			end
			local new = table.clone(data)
			new._lock = (not release) and myLock() or nil
			return new
		end)
	end)
	if not ok then
		warn("[DataService] Échec de sauvegarde : " .. tostring(err))
		return "error"
	end
	if refused then
		lostLock[player] = true
		warn("[DataService] " .. player.Name .. " : partie reprise par un autre serveur, plus d'écriture ici.")
		return "refused"
	end
	return "ok"
end

-- Renvoie true seulement si la partie est bien écrite (les achats Robux en dépendent : ProgressionService).
-- Sans DataStore : true dans Studio (FreshSave, pas d'accès aux API : rien à écrire), false en ligne.
function Data.Save(player, release)
	local data = profiles[player]
	if not data then
		return false
	end
	if not store then
		return RunService:IsStudio()
	end
	if lostLock[player] then
		return false
	end
	data.lastOnline = os.time()
	local tries = release and Data.Timing.saveRetries or 1
	for attempt = 1, tries do
		local res = writeOnce(player, data, release)
		if res == "ok" then
			return true
		elseif res == "refused" then
			if not release and typeof(player) == "Instance" and player.Parent then
				player:Kick("Your game was opened on another server. Please rejoin!")
			end
			return false
		end
		if attempt < tries then
			task.wait(Data.Timing.retryWait)
		end
	end
	return false
end

function Data.Release(player)
	Data.Save(player, true)
	profiles[player] = nil
	lostLock[player] = nil
end

-- Outil de test (StudioDebug) : remplace le DataStore par un faux, renvoie l'ancien
function Data.SwapStoreForTest(fake)
	local old = store
	store = fake
	return old
end

function Data.Start()
	task.spawn(function()
		while true do
			task.wait(60)
			for player in profiles do
				task.spawn(Data.Save, player)
			end
		end
	end)
	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				Data.Save(player, true)
				pending -= 1
			end)
		end
		local t0 = os.clock()
		while pending > 0 and os.clock() - t0 < 25 do
			task.wait(0.2)
		end
	end)
end

return Data
