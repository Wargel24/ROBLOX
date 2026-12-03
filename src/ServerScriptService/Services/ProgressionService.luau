--[[
	ProgressionService : monnaies, arbre de compétences, régions, prestige, récompense quotidienne,
	et envoi de l'état au client.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Progression = {}
local S
local dirty = {}
-- Bonus du joueur non sauvegardés : Extra[data] = { passes = { [storeId] = true }, friends = n } (PassService)
Progression.Extra = setmetatable({}, { __mode = "k" })

function Progression.Init(services)
	S = services
end

function Progression.GetEffects(data)
	local e = {
		damage = 0, time = 0, hints = 0, visitorMult = 0, valueMult = 0, wishMult = 0,
		luck = 0, pityReduce = 0, openSpeed = 0, crit = 0, doubleFind = 0, depositSlots = 0, workerArea = 0,
		workers = false,
	}
	for id, level in data.nodes do
		local node = Config.NodesById[id]
		if node and type(level) == "number" and level > 0 then
			level = math.min(level, node.max)
			for k, v in node.effect do
				if type(v) == "boolean" then
					e[k] = v
				else
					e[k] = (e[k] or 0) + v * level
				end
			end
		end
	end
	-- Chance gagnée en jouant sur le canapé de la zone gaming (PracticeService)
	local pr = type(data.practice) == "table" and data.practice or nil
	-- (× le multiplicateur du niveau de l'installation ; niveau pas encore converti par PracticeService : 1)
	e.practiceLuck = pr and Config.PracticeLuck(tonumber(pr.points) or 0, (tonumber(pr.sv) or 0) >= 2 and pr.setup or 1) or 0
	e.luck += e.practiceLuck
	-- Ouvriers : débloqués par un monde (Config.Workers.unlockRegion), plus par l'arbre
	e.workers = type(data.regions) == "table" and table.find(data.regions, Config.Workers.unlockRegion) ~= nil
	-- Bonus liés au joueur et non sauvegardés (gamepasses du Store, amis sur le serveur) : posés par
	-- PassService dans Progression.Extra[data]
	local extra = Progression.Extra[data]
	e.passIncome, e.shovelMult, e.vipWorker, e.friendBonus, e.crateSpeed = 1, 1, 0, 0, 1
	e.friends, e.friendVisitors, e.friendCrates = 0, 0, 0
	-- Bonus achetés au Store (produits à durée, data.boosts[clé] = secondes restantes, ne filent qu'en jeu) :
	-- chance ×5 = (1 + chance) × mult − 1, donc ×mult sur le poids des Epic (Config.LuckFactor) ;
	-- Fast Crates = minuteur des caisses ÷ mult ; 2x Money = revenus × mult
	local boosts = type(data.boosts) == "table" and data.boosts or nil
	if boosts and (tonumber(boosts.luck) or 0) > 0 then
		local mult = Config.StoreById.luck5.mult
		e.luckBoost = mult
		e.luck = (1 + e.luck) * mult - 1
	end
	if boosts and (tonumber(boosts.crates) or 0) > 0 then
		e.crateSpeed *= Config.StoreById.fastCrates.mult
	end
	if boosts and (tonumber(boosts.money) or 0) > 0 then
		e.passIncome *= Config.StoreById.income2.mult
	end
	-- Bonus des récompenses de quêtes (Config.Quests.boosts : x1.5 chance, x1.5 argent ; s'ajoutent au Store)
	if boosts and (tonumber(boosts.qLuck) or 0) > 0 then
		e.questLuck = Config.Quests.boosts.qLuck
		e.luck = (1 + e.luck) * Config.Quests.boosts.qLuck - 1
	end
	if boosts and (tonumber(boosts.qMoney) or 0) > 0 then
		e.questMoney = Config.Quests.boosts.qMoney
		e.passIncome *= Config.Quests.boosts.qMoney
	end
	-- Chance du jour 3 des récompenses quotidiennes (Config.Daily, kind « luck ») : heures réelles, data.daily.luckUntil
	local dl = Progression.DailyLuck(data)
	if dl then
		e.dailyLuck = dl.mult
		e.luck = (1 + e.luck) * dl.mult - 1
	end
	-- Bonus permanents des boss battus (Config.Bosses, gardés au prestige) : × visiteurs (VisitorInterval), × chance,
	-- × chance des foreuses seulement (e.drillLuck, lue par DrillService), + ouvriers pendant les fouilles (DigService)
	local bb = Config.BossBonus(type(data.gaming) == "table" and data.gaming.beaten or nil)
	e.bossVisitors, e.bossWorker = bb.visitors, bb.worker
	if bb.luck ~= 1 then
		e.bossLuck = bb.luck
		e.luck = (1 + e.luck) * bb.luck - 1
	end
	e.drillLuck = (1 + e.luck) * bb.drillLuck - 1
	if extra then
		for id in extra.passes or {} do
			local item = Config.StoreById[id]
			for k, v in item and item.effect or {} do
				if k == "vipWorker" then
					e[k] += v
				else
					e[k] *= v
				end
			end
		end
		local F = Config.Friends
		e.friends = math.min(extra.friends or 0, F.max)
		e.friendBonus = e.friends * F.money
		e.friendVisitors = e.friends * F.visitors
		e.friendCrates = e.friends * F.crates
	end
	return e
end

function Progression.NodeLevel(data, id)
	local l = data.nodes[id]
	return type(l) == "number" and l or 0
end

-- BARRE D'OBJETS ------------------------------------------------------------------
-- Une entrée est valide si l'objet est encore dans l'inventaire (pas posé) ou s'il reste une box de ce type
function Progression.HotbarValid(data, ref)
	if type(ref) ~= "string" then
		return false
	end
	local kind, value = ref:sub(1, 1), ref:sub(3)
	if ref:sub(2, 2) ~= ":" then
		return false
	end
	if kind == "i" then
		return table.find(data.inventory, value) ~= nil
	elseif kind == "b" then
		local k, r = Config.ParseBoxKey(value)
		if not Config.Boxes[k] then
			return false
		end
		for _, b in data.boxes do
			if b.k == k and (b.r or 1) == r then
				return true
			end
		end
	end
	return false
end

-- Retire les entrées périmées (objet posé, dernière box d'un type déposée), puis remplit les cases
-- libres avec ce qui attend encore (plus de sac : le joueur n'a que ses 5 cases, décision de
-- l'auteur 2026-11-30 ; ce qui dépasse apparaît dès qu'une case se libère)
function Progression.HotbarClean(data)
	local present = {}
	for slot, ref in data.hotbar do
		if not Progression.HotbarValid(data, ref) then
			data.hotbar[slot] = nil
		else
			present[ref] = true
		end
	end
	local waiting = {}
	for _, id in data.inventory do
		local ref = "i:" .. id
		if not present[ref] then
			present[ref] = true
			table.insert(waiting, ref)
		end
	end
	for _, b in data.boxes do
		local ref = "b:" .. Config.BoxKey(b.k, b.r)
		if not present[ref] and Config.Boxes[b.k] then
			present[ref] = true
			table.insert(waiting, ref)
		end
	end
	local n = 1
	for i = 1, Config.Hotbar.slots do
		local key = tostring(i)
		if not data.hotbar[key] and waiting[n] then
			data.hotbar[key] = waiting[n]
			n += 1
		end
	end
end

-- Range une nouvelle entrée dans la première case libre (rien si déjà présente ou barre pleine)
function Progression.HotbarAdd(data, ref)
	Progression.HotbarClean(data)
	for _, r in data.hotbar do
		if r == ref then
			return
		end
	end
	for i = 1, Config.Hotbar.slots do
		local key = tostring(i)
		if not data.hotbar[key] then
			data.hotbar[key] = ref
			return
		end
	end
end

function Progression.HasRegion(data, id)
	return table.find(data.regions, id) ~= nil
end

-- Meilleur monde débloqué (prix des ouvriers)
function Progression.BestRegion(data)
	local best = 1
	for _, id in data.regions do
		best = math.max(best, id)
	end
	return best
end

function Progression.UpgradeLevel(data, id)
	local l = data.upgrades and data.upgrades[id]
	return type(l) == "number" and l or 0
end

-- Prix du prochain prestige
function Progression.PrestigeNeed(data)
	return Config.PrestigeNeed(data.prestige)
end

-- Prestige : seul le prix compte, et il se paie (décisions de l'auteur 2026-12-01) : il faut avoir la somme
function Progression.CanPrestige(data)
	return (data.money or 0) >= Progression.PrestigeNeed(data)
end

function Progression.CollectionCount(data)
	local n = 0
	for _ in data.collections do
		n += 1
	end
	return n
end

function Progression.IncomeMultiplier(data)
	local e = Progression.GetEffects(data)
	return (1 + e.valueMult)
		* Config.Upgrades.ticket.value ^ Progression.UpgradeLevel(data, "ticket")
		* Config.Prestige.incomeMult ^ data.prestige
		* e.passIncome * (1 + e.friendBonus)
end

-- Argent rapporté par un visiteur devant cet artefact
-- `level` : niveau à prendre (doublon vendu au niveau 1, Progression.SellLevel) ; sans lui, celui de l'objet
function Progression.ArtifactValue(data, id, level)
	local def = Config.ArtifactsById[id]
	if not def then
		return 0
	end
	local owned = data.artifacts[id]
	level = level or (owned and owned.level or 1)
	return def.value * Config.Museum.levelMult ^ (level - 1) * Config.Museum.visitorPay * Progression.IncomeMultiplier(data)
		* Config.WorldBonus(Config.RunCollections(data.artifacts), data.worldMaxed, def.region, data.prestige) -- bonus de l'Index de son monde
end

-- Ce que les trésors posés rapportent par seconde sans aucune amélioration (niveaux compris, rythme de
-- visiteurs de base, aucun bonus) : 1re ligne du panneau de la file
function Progression.BaseIncomePerSecond(data)
	local total = 0
	for _, p in data.placed do
		local def = Config.ArtifactsById[p.id]
		local owned = data.artifacts[p.id]
		if def then
			total += def.value * Config.Museum.levelMult ^ ((owned and owned.level or 1) - 1)
		end
	end
	return total * Config.Museum.visitorPay / Config.Museum.visitorInterval
end

function Progression.VisitorInterval(data)
	local e = Progression.GetEffects(data)
	local flow = Config.Upgrades.flow.visitors ^ Progression.UpgradeLevel(data, "flow")
	local prestige = Config.Prestige.visitorMult ^ data.prestige -- bonus définitif de chaque prestige
	-- (× bonus du boss BOWSBLOX une fois battu, Config.Bosses)
	return Config.Museum.visitorInterval / ((1 + e.visitorMult) * flow * prestige * (1 + e.friendVisitors) * (e.bossVisitors or 1))
end

-- Exemplaires de l'objet `id` dans le sac
function Progression.BagCount(data, id)
	local n = 0
	for _, v in data.inventory do
		if v == id then
			n += 1
		end
	end
	return n
end

-- Le trésor `id` est-il posé au musée ?
function Progression.IsPlaced(data, id)
	for _, p in data.placed do
		if p.id == id then
			return true
		end
	end
	return false
end

-- Niveau du prochain exemplaire vendu au stand Sell : un doublon d'un trésor au max (trésor déjà posé, ou plusieurs
-- exemplaires dans le sac) se vend au niveau 1, comme il sort de la caisse (retour de l'auteur 2026-12-03 : vendu au
-- niveau max, il rapportait plus que de collectionner) ; le dernier exemplaire du sac garde son niveau
function Progression.SellLevel(data, id)
	local owned = data.artifacts[id]
	if not owned then
		return 1
	end
	if Progression.IsPlaced(data, id) or Progression.BagCount(data, id) > 1 then
		return 1
	end
	return owned.level or 1
end

-- Prix de vente d'un objet de l'inventaire au stand Sell (Config.Sell) : le prochain exemplaire vendu
-- (Progression.SellLevel) ; `level` impose le niveau
function Progression.SellPrice(data, id, level)
	level = level or Progression.SellLevel(data, id)
	return Config.RoundPrice(Progression.ArtifactValue(data, id, level) / Progression.VisitorInterval(data) * Config.Sell.seconds)
end

-- Prix de vente d'une caisse du sac (stand Sell, sans l'ouvrir) : valeur moyenne de vente au niveau 1 d'un trésor
-- tiré de cette caisse (raretés de Config.BoxWeights, bonus de l'Index du monde compris) × Config.Sell.crateFactor
function Progression.CrateSellPrice(data, kind, region)
	local reg = Config.Regions[tonumber(region) or 0]
	if not Config.Boxes[kind] or not reg then
		return 0
	end
	local total, ev = 0, 0
	for rarity, w in Config.BoxWeights(kind, region) do
		total += w
		ev += w * Config.Rarity[rarity].baseValue
	end
	ev = total > 0 and ev / total or 0
	local perVisitor = ev * reg.valueMult * Config.Museum.visitorPay * Progression.IncomeMultiplier(data)
		* Config.WorldBonus(Config.RunCollections(data.artifacts), data.worldMaxed, region, data.prestige)
	return Config.RoundPrice(perVisitor / Progression.VisitorInterval(data) * Config.Sell.seconds * (Config.Sell.crateFactor or 1))
end

-- Le joueur a-t-il encore un exemplaire de l'objet `id`, posé ou dans l'inventaire ?
function Progression.OwnsCopy(data, id)
	if table.find(data.inventory, id) then
		return true
	end
	for _, p in data.placed do
		if p.id == id then
			return true
		end
	end
	return false
end

-- Vend des objets de l'inventaire (un id absent est ignoré ; un id donné deux fois vend deux exemplaires s'il y en a
-- deux, objet au max). Renvoie le nombre vendu et le total.
function Progression.SellItems(player, data, ids)
	local count, total = 0, 0
	for _, id in ids do
		-- Caisse du sac : "b:Type:monde" (même référence que la barre), vendue sans être ouverte
		if type(id) == "string" and id:sub(1, 2) == "b:" then
			local kind, region = Config.ParseBoxKey(id:sub(3))
			for n, b in data.boxes do
				if b.k == kind and (b.r or 1) == region then
					local price = Progression.CrateSellPrice(data, kind, region)
					table.remove(data.boxes, n)
					Progression.Earn(data, price, "sell")
					count += 1
					total += price
					break
				end
			end
			continue
		end
		local pos = type(id) == "string" and table.find(data.inventory, id)
		local owned = pos and data.artifacts[id]
		if owned then
			local price = Progression.SellPrice(data, id)
			table.remove(data.inventory, pos)
			-- Vendu : reste trouvé (Index, collections), revient s'il ressort d'une caisse. Seulement s'il n'en reste aucun
			-- exemplaire (un objet au max peut en avoir plusieurs, posés ou dans la barre : BoxService.Grant)
			if not Progression.OwnsCopy(data, id) then
				owned.out = true
			end
			Progression.Earn(data, price, "sell")
			count += 1
			total += price
		end
	end
	if count > 0 then
		Progression.HotbarClean(data)
		Progression.MarkDirty(player)
	end
	return count, total
end

-- STAND CRATE SHOP : on n'achète (avec des tokens seulement depuis le 2026-12-03, jamais de dollars ni de Robux)
-- que les caisses déjà obtenues au moins une fois. Toutes les sources (fouille, foreuses, DAYPASS…) passent par data.boxes puis
-- data.deposits : on les note ici, à chaque construction de l'état.
function Progression.NoteCrates(data)
	local lists = { data.boxes, data.deposits }
	for _, d in data.drills do
		table.insert(lists, d.crates or {})
	end
	for _, list in lists do
		for _, b in list do
			if Config.Boxes[b.k] then
				data.crates[Config.BoxKey(b.k, b.r)] = true
			end
		end
	end
end

-- Prix d'une caisse "type:monde" : valeur moyenne d'un objet tiré × multiplicateur de revenu × facteur.
-- nil si la caisse n'est pas en vente pour ce joueur (jamais obtenue, monde pas débloqué).
function Progression.CratePrice(data, key)
	if type(key) ~= "string" or not data.crates[key] then
		return nil
	end
	local kind, region = Config.ParseBoxKey(key)
	local box, reg = Config.Boxes[kind], Config.Regions[region]
	if not box or not reg or not Progression.HasRegion(data, region) then
		return nil
	end
	local total, ev = 0, 0
	for rarity, w in Config.BoxWeights(kind, region) do
		total += w
		ev += w * Config.Rarity[rarity].baseValue
	end
	ev = total > 0 and ev / total or 0
	local CS = Config.CrateShop
	local bought = data.crateBuys and tonumber(data.crateBuys[key]) or 0
	-- (arrondi fin, 2 chiffres : avec l'arrondi des autres prix, +15 % ne se voyait pas sur les premiers achats,
	-- retour de l'auteur 2026-12-02 « je n'ai pas vu le prix monter »)
	return Config.RoundPrice(ev * reg.valueMult * Progression.IncomeMultiplier(data) * (CS.priceFactor[kind] or 60) * CS.growth ^ bought, true)
end

function Progression.IncomePerSecond(data)
	local total = 0
	for _, p in data.placed do
		total += Progression.ArtifactValue(data, p.id)
	end
	return total / Progression.VisitorInterval(data)
end

-- Meilleur revenu/s de la partie (data.peakIncome) et de toutes les parties (data.peakEver) : référence des prix
-- du stand Upgrades et de l'installation gaming. Ne baisse jamais (ranger ses trésors ne rend rien moins cher).
function Progression.NotePeak(data)
	-- (sans le bonus amis : il ne dure que le temps de la visite, il ne doit pas rendre les achats plus chers)
	local e = Progression.GetEffects(data)
	local inc = Progression.IncomePerSecond(data) / ((1 + e.friendBonus) * (1 + e.friendVisitors))
	if inc ~= inc or inc == math.huge then
		return
	end
	data.peakIncome = math.max(tonumber(data.peakIncome) or 0, inc)
	data.peakEver = math.max(tonumber(data.peakEver) or 0, data.peakIncome)
end

function Progression.AddMoney(player, data, amount)
	Progression.Earn(data, amount)
	Progression.MarkDirty(player)
end

-- Argent gagné en jouant : compte aussi pour le classement « Top Money »
-- `source` : d'où vient l'argent (statistiques d'économie, StatsService ; nil = "other")
function Progression.Earn(data, amount, source)
	data.money += amount
	data.runEarned = (data.runEarned or 0) + amount -- partie en cours (seuil du prestige)
	data.stats.earned = (data.stats.earned or 0) + amount
	if S and S.Stats then
		S.Stats.Money(data, amount, source or "other")
	end
end

-- Dépense d'argent (le prix est déjà vérifié par l'appelant) ; `sink` = à quoi il sert (statistiques)
function Progression.Spend(data, amount, sink)
	data.money -= amount
	if S and S.Stats then
		S.Stats.Money(data, -amount, sink or "other")
	end
end

function Progression.Notify(player, text, kind)
	Remotes.Notify:FireClient(player, text, kind or "info")
end

function Progression.MarkDirty(player)
	dirty[player] = true
end

-- Demande de favori (Config.Favorite) : une seule fois par moment (`key`), retenue dans la sauvegarde. L'attribut
-- AskFavorite du joueur prévient le client (Favorite.luau), qui attend un écran calme pour ouvrir la fenêtre Roblox.
function Progression.AskFavorite(player, data, key)
	if type(data.favAsks) ~= "table" then
		data.favAsks = {}
	end
	if data.favAsks[key] then
		return
	end
	data.favAsks[key] = true
	player:SetAttribute("AskFavorite", key)
end

-- Tutoriel : saute « Collect Money » s'il n'y a aucun trésor posé, « Claim the Gift » si le cadeau n'est
-- pas prêt (déjà pris) et « Buy a Drill » si la foreuse 1 est déjà là (le joueur ne reste jamais bloqué
-- sur une étape impossible)
function Progression.CheckTutorial(data)
	-- (Tap the Visitor : sans trésor posé, aucun visiteur n'entre)
	if data.tutorial == Config.TutorialWish and next(data.placed) == nil then
		data.tutorial = Config.TutorialGift
	end
	if data.tutorial == Config.TutorialGift then
		local _, ready = Progression.DailyStatus(data)
		if not ready then
			data.tutorial = Config.TutorialDrill
		end
	end
	if data.tutorial == Config.TutorialDrill and data.drills["1"] then
		data.tutorial = Config.TutorialDrill + 1
	end
	-- Parcours après le prestige 1 (refait le 2026-12-03) : Research → Dig (jusqu'au 1er trésor posé) → Practice
	-- (assis sur le canapé : PracticeService) → Tap the Visitor (bulles touchées : MuseumService) → Upgrade →
	-- re-creuser (DigService)
	local T = Config.Tour
	if data.tour == T.research and next(data.nodes) ~= nil then
		data.tour = T.dig
	end
	if data.tour == T.dig and next(data.placed) ~= nil then
		data.tour = T.practice
	end
	if data.tour == T.upgrade and ((data.upgrades.ticket or 0) + (data.upgrades.flow or 0)) > 0 then
		data.tour = T.redig
	end
end

function Progression.BuildState(player, data)
	Progression.CheckTutorial(data)
	Progression.NotePeak(data)
	local boxes = {} -- nombre de box du sac par clé "type:monde"
	local crateSell = {} -- prix de vente au stand Sell par clé "type:monde" (affiché = payé)
	for _, b in data.boxes do
		local key = Config.BoxKey(b.k, b.r)
		boxes[key] = (boxes[key] or 0) + 1
		crateSell[key] = crateSell[key] or Progression.CrateSellPrice(data, b.k, b.r or 1)
	end
	local e = Progression.GetEffects(data)
	local plot = S.Museum.GetPlot(player)
	Progression.HotbarClean(data)
	-- Prix de vente des objets de l'inventaire (stand Sell : affiché = payé) : sellPrices[id] = prochain exemplaire vendu
	-- (doublon : niveau 1) ; sellMain[id] = trésor au max pas posé ET son doublon dans le sac : prix du trésor lui-même
	-- (vendu en dernier)
	local sellPrices, sellMain = {}, {}
	for _, id in data.inventory do
		if not sellPrices[id] then
			sellPrices[id] = Progression.SellPrice(data, id)
			local owned = data.artifacts[id]
			if owned and not Progression.IsPlaced(data, id) and Progression.BagCount(data, id) > 1 then
				sellMain[id] = Progression.SellPrice(data, id, owned.level or 1)
			end
		end
	end
	Progression.NoteCrates(data)
	-- Stand Crate Shop : toutes les caisses des mondes débloqués ; celles déjà obtenues ont un prix en tokens
	-- (seule monnaie du stand depuis le 2026-12-03), les autres sont affichées verrouillées (locked) pour montrer
	-- ce qu'on peut encore trouver. 2026-12-03 (demande de l'auteur) : toutes les caisses des mondes du prestige où en
	-- est le joueur (`minPrestige` ≤ prestige), même pas encore débloqués : grisées + cadenas tant qu'on ne les a pas
	-- trouvées en creusant.
	local crateShop = {}
	for r, reg in Config.Regions do
		if Progression.HasRegion(data, r) or (reg.minPrestige or 0) <= (data.prestige or 0) then
			for _, kind in Config.BoxOrder do
				local key = Config.BoxKey(kind, r)
				local cost = Config.Tokens.crate[kind]
				local forSale = cost and Progression.CratePrice(data, key)
				table.insert(crateShop, forSale and { key = key, tokens = cost } or { key = key, locked = true })
			end
		end
	end
	local bank = 0 -- argent empilé sur les trésors, pas encore ramassé
	for _, p in data.placed do
		bank += p.bank or 0
	end
	local depositCount, depositReady = 0, 0
	local now = os.time()
	for _, d in data.deposits do
		depositCount += 1
		if now >= d.at then
			depositReady += 1
		end
	end
	return {
		money = data.money,
		research = data.research,
		prestige = data.prestige,
		workers = data.workers,
		tutorial = data.tutorial,
		tour = data.tour,
		wishTaps = tonumber(data.wishTaps) or 0, -- bulles touchées dans la leçon en cours (Config.WishLessonTaps)
		currentRegion = data.currentRegion,
		regions = data.regions,
		nodes = data.nodes,
		artifacts = data.artifacts,
		seen = data.seen,
		inventory = data.inventory,
		placed = data.placed,
		hotbar = data.hotbar,
		deposits = depositCount,
		depositsReady = depositReady,
		depositMax = Config.Deposit.max + e.depositSlots,
		boxes = boxes,
		collections = data.collections,
		worldMaxed = data.worldMaxed,
		pity = data.pity,
		pityMax = Config.Pity - e.pityReduce,
		effects = e,
		income = Progression.IncomePerSecond(data) * S.Museum.GetBoost(player),
		boostLeft = S.Museum.GetBoostLeft(player),
		bank = bank,
		magnet = data.magnet or 0,
		magnetUse = data.magnetUse, -- aimant choisi dans le menu des aimants (nil = le meilleur)
		giantMagnet = S.Collect.HasGiant(player),
		passes = S.Pass.OwnedList(player), -- gamepasses du Store possédés (« Owned »)
		tokens = data.tokens or 0, -- monnaie gagnée en jouant (Config.Tokens) : caisses du Crate Shop
		tokenLeft = math.max(0, Config.Tokens.every - (tonumber(data.tokenTime) or 0)), -- secondes avant le prochain token
		luckBoostLeft = type(data.boosts) == "table" and tonumber(data.boosts.luck) or 0, -- secondes de chance ×5 restantes
		dailyLuckLeft = (function()
			local dl = Progression.DailyLuck(data)
			return dl and dl.left or 0
		end)(), -- secondes réelles de chance du jour (récompense quotidienne « luck ») restantes
		boosts = type(data.boosts) == "table" and data.boosts or {}, -- secondes restantes de chaque bonus acheté (cartes du Store)
		daily =(function()
			local day, ready, left = Progression.DailyStatus(data)
			local money = {}
			for i, r in Config.Daily.rewards do
				if r.kind == "money" then
					local got = type(data.daily.got) == "table" and data.daily.got[tostring(i)]
					local claimed = i < day or (i == day and not ready) -- (case déjà réclamée dans ce cycle)
					money[tostring(i)] = (got and claimed) and got or Progression.DailyMoney(data, r)
				end
			end
			return { day = day, ready = ready and data.tutorial >= Config.TutorialGift, left = left, money = money }
		end)(),
		-- Visiteurs par minute (il n'en vient que s'il y a des objets exposés)
		visitorsPerMin = next(data.placed) ~= nil and 60 / Progression.VisitorInterval(data) or 0,
		multiplier = Progression.IncomeMultiplier(data),
		plotIndex = plot and plot:GetAttribute("PlotIndex") or 0,
		nextWorkerCost = Config.WorkerCost(data.workers) or 0,
		offline = data.offlineGain or 0, -- argent gagné hors ligne, en attente dans la fenêtre « Welcome back! »
		upgrades = data.upgrades,
		drills = data.drills, -- ["1".."4"] = { level, at, crates } (le tracé mène à la 1re foreuse quand on peut la payer)
		sellPrices = sellPrices,
		sellMain = sellMain,
		crateSell = crateSell,
		crateShop = crateShop,
		runEarned = data.runEarned or 0,
		prestigeNeed = Progression.PrestigeNeed(data),
		canPrestige = Progression.CanPrestige(data),
		practice = data.practice, -- { points, tier } (zone gaming)
		gaming = data.gaming, -- { power = compteur 🎮, beaten = { ["i"] = true } } (boss, BossService)
		quests = S.Quest.State(data), -- quêtes de la semaine (QuestService)
	}
end

local function updateLeaderstats(player, data)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		local m = Instance.new("StringValue")
		m.Name = "Money"
		m.Parent = ls
		local f = Instance.new("IntValue")
		f.Name = "Floors"
		f.Parent = ls
		ls.Parent = player
	end
	ls.Money.Value = "$" .. Config.Format(data.money)
	ls.Floors.Value = data.prestige + 1
end

-- RÉCOMPENSES QUOTIDIENNES (fenêtre DAYPASS) : on réclame soi-même (bouton « Claim today! »), une fois
-- toutes les Config.Daily.cooldownHours ; au-delà de streakHours sans réclamer, on repart du jour 1.
-- Renvoie le jour (1..7) à réclamer ou le dernier réclamé, si c'est prêt, et les secondes restantes.
function Progression.DailyStatus(data)
	local D = Config.Daily
	local now = os.time()
	local since = now - (data.daily.last or 0)
	local n = #D.rewards
	local streak = data.daily.streak or 0
	if since >= D.cooldownHours * 3600 then
		local nextStreak = (since <= D.streakHours * 3600) and streak + 1 or 1
		return ((nextStreak - 1) % n) + 1, true, 0, nextStreak
	end
	return ((math.max(streak, 1) - 1) % n) + 1, false, D.cooldownHours * 3600 - since, streak
end

-- Argent d'une récompense « money » : `minutes` de revenus du musée (sans le boost), au moins `min`
-- (`drill` = n : tant que la foreuse n n'est pas débloquée, juste ce qu'il manque pour la payer)
function Progression.DailyMoney(data, reward)
	if reward.drill and not data.drills[tostring(reward.drill)] then
		return math.max(reward.min or 0, math.ceil(Config.DrillCost(reward.drill, 0) - data.money))
	end
	return math.max(reward.min or 0, math.floor(Progression.IncomePerSecond(data) * 60 * (reward.minutes or 0)))
end

-- Chance du jour (kind « luck ») encore active ? → { mult, left = secondes réelles } ou nil
function Progression.DailyLuck(data)
	local d = type(data.daily) == "table" and data.daily or nil
	local left = d and (tonumber(d.luckUntil) or 0) - os.time() or 0
	if left <= 0 then
		return nil
	end
	return { mult = math.clamp(tonumber(d.luckMult) or 1, 1, 10), left = left }
end

function Progression.ClaimDaily(player, data)
	if data.tutorial < Config.TutorialGift then
		return false, "Finish the tutorial first!"
	end
	local day, ready, _, nextStreak = Progression.DailyStatus(data)
	if not ready then
		return false, "Come back tomorrow for your next reward!"
	end
	local r = Config.Daily.rewards[day]
	data.daily.streak = nextStreak
	data.daily.last = os.time()
	local text
	if r.kind == "money" then
		local amount = Progression.DailyMoney(data, r)
		Progression.Earn(data, amount, "daily")
		if type(data.daily.got) ~= "table" or day == 1 then
			data.daily.got = {} -- nouveau cycle de 7 jours
		end
		data.daily.got[tostring(day)] = amount -- la case réclamée garde le montant reçu (pas recalculé)
		text = "+$" .. Config.Format(amount)
	elseif r.kind == "crate" then
		table.insert(data.boxes, { k = r.crate, r = data.currentRegion })
		Progression.HotbarAdd(data, "b:" .. Config.BoxKey(r.crate, data.currentRegion))
		text = "a free " .. Config.Boxes[r.crate].name
	elseif r.kind == "research" then
		data.research += r.amount
		text = ("+%d research 🧪"):format(r.amount)
	elseif r.kind == "tokens" then
		data.tokens = (tonumber(data.tokens) or 0) + r.amount
		text = ("+%d tokens"):format(r.amount)
	elseif r.kind == "luck" then
		-- (heures réelles : la chance dure la journée, même hors jeu ; réclamer à nouveau repart de maintenant)
		data.daily.luckUntil = os.time() + r.hours * 3600
		data.daily.luckMult = r.mult
		text = ("x%d luck for %dh"):format(r.mult, r.hours)
	elseif r.kind == "boost" then
		data.boosts = type(data.boosts) == "table" and data.boosts or {}
		data.boosts[r.boost] = (tonumber(data.boosts[r.boost]) or 0) + r.minutes * 60
		text = r.title
	elseif r.kind == "mystery" then
		local amount = Progression.DailyMoney(data, r)
		Progression.Earn(data, amount, "daily")
		data.tokens = (tonumber(data.tokens) or 0) + r.tokens
		table.insert(data.boxes, { k = r.crate, r = data.currentRegion })
		Progression.HotbarAdd(data, "b:" .. Config.BoxKey(r.crate, data.currentRegion))
		text = ("%s + %d tokens + $%s"):format(Config.Boxes[r.crate].name, r.tokens, Config.Format(amount))
	end
	if S.Museum.GetPlot(player) then
		S.Museum.Refresh(player) -- (x2 Money : revenus affichés sur les trésors)
	end
	Progression.Notify(player, ("🎁 Day %d: %s!"):format(day, text), "big")
	S.Stats.Event(player, "DailyClaimed", day, { "Day " .. day })
	if data.tutorial == Config.TutorialGift then
		data.tutorial = Config.TutorialDrill -- étape suivante : acheter la 1re foreuse (le cadeau du jour 1 la paie)
	end
	Progression.MarkDirty(player)
	return true, day
end

-- Hors ligne (décisions de l'auteur 2026-12-01) : l'argent gagné s'empile sur chaque trésor (sa part : p.offline,
-- en plus de p.bank) ; le joueur va le ramasser à pied. La fenêtre « Welcome back! » annonce le total
-- (data.offlineGain) ; le x2 (produit Robux, ProcessReceipt) ramasse tout d'un coup et le double (closeOffline).
function Progression.AddOffline(data, seconds)
	local interval = Progression.VisitorInterval(data)
	local total = 0
	for _, p in data.placed do
		local add = Progression.ArtifactValue(data, p.id) / interval * seconds * Config.Museum.offlineRate
		p.bank = (p.bank or 0) + add
		p.offline = (p.offline or 0) + add
		total += add
	end
	if total >= 1 and data.tutorial >= Config.TutorialDone then
		data.offlineGain = (data.offlineGain or 0) + math.floor(total)
	end
	return total
end

function Progression.ApplyOffline(player, data)
	local elapsed = math.min(os.time() - (data.lastOnline or os.time()), Config.Museum.offlineCapHours * 3600)
	if elapsed < Config.Offline.minSeconds then
		return
	end
	local total = Progression.AddOffline(data, elapsed)
	if total >= 1 and data.tutorial < Config.TutorialDone then
		Progression.Notify(player, ("🏛️ While you were away, your treasures made $%s! Go grab it!"):format(Config.Format(total)), "big")
	end
end

-- Ferme la fenêtre « Welcome back! » ; `double` = achat du x2 (demande de l'auteur 2026-12-02) : tout l'argent
-- hors ligne est ramassé d'un coup et doublé : la part encore posée sur chaque trésor va dans la poche, plus une
-- fois le total (ce que le joueur a déjà ramassé à pied lui reste : il touche bien 2 × le total). Renvoie le
-- montant ajouté (2 × le total, déjà ramassé compris).
local function closeOffline(data, double)
	local amount = data.offlineGain or 0
	if amount <= 0 then
		return 0
	end
	local taken = 0
	for _, p in data.placed do
		if double and (p.offline or 0) > 0 then
			local take = math.min(p.bank or 0, p.offline)
			p.bank = (p.bank or 0) - take
			taken += take
		end
		p.offline = nil
	end
	if double then
		Progression.Earn(data, taken + amount, "offline")
	end
	data.offlineGain = nil
	-- Fenêtre fermée sans x2 : on garde le montant, au cas où un achat du x2 arrive juste après (COLLECT touché
	-- pendant que l'achat se termine) : le joueur ne paie jamais pour rien
	data.offlineLast = (not double) and amount or nil
	return double and amount * 2 or 0
end
Progression.CloseOffline = closeOffline

-- Achat du x2 quand la fenêtre est déjà fermée : le montant de la dernière fenêtre va dans la poche
-- (à défaut, 10 min de revenu). Renvoie le montant donné.
local function lateDouble(data)
	local amount = tonumber(data.offlineLast) or 0
	if amount <= 0 then
		amount = math.max(1, math.floor(Progression.IncomePerSecond(data) * 600))
	end
	data.offlineLast = nil
	Progression.Earn(data, amount, "offline")
	return amount
end

-- Prestige v2 (décision de l'auteur 2026-12-01) : tout repart de zéro, arbre de compétences, recherche et
-- foreuses compris (2026-12-02 : on garde une foreuse de plus par prestige, toutes remises au niveau 1). Bonus définitifs (Config.Prestige) : argent par visiteur × incomeMult, visiteurs
-- × visitorMult, un étage de plus et `research` points de recherche tout de suite.
local function doPrestige(player, data)
	local P = Config.Prestige
	data.prestige += 1
	data.nodes = {}
	data.research = Config.PrestigeResearch(data.prestige) -- (monte à chaque prestige, 2026-12-03)
	data.drills = {} -- tout repart à zéro (niveaux, piles) ; Drill.Ensure redonne 1 + prestiges foreuses au niveau 1
	S.Drill.Ensure(data)
	-- (aimant gardé : un niveau de plus s'achète à chaque prestige, Config.Collect.magnet[n].minPrestige)
	-- Zone gaming : points d'entraînement (donc sa chance) et installation remis au niveau 1 (retour de l'auteur
	-- 2026-12-02 : ils restaient après le prestige) ; l'installation est verrouillée et se rachète (2026-12-02, comme
	-- une foreuse) ; le décor se refait tout seul (PracticeService, step)
	-- 2026-12-03, décision de l'auteur (remplace les lignes ci-dessus pour l'installation) : à partir du prestige 2,
	-- l'installation est GARDÉE (niveau, décor, déverrouillée) et le prestige ouvre 25 niveaux de plus
	-- (Config.SetupMax) ; seuls les points d'entraînement repartent à zéro. Au prestige 1, la zone (fermée avant) se
	-- débloque pour presque rien (étape « Go Practice »).
	-- 2026-12-03 (soir), retour de l'auteur (remplace « GARDÉE » ci-dessus) : à partir du prestige 2, l'installation
	-- repart au niveau 1, déverrouillée, comme Buy an Upgrade ; points (chance) à zéro. Boss battus gardés (data.gaming).
	local old = type(data.practice) == "table" and data.practice or {}
	if data.prestige >= 2 and old.locked ~= true then
		data.practice = { points = 0, tier = 1, setup = 1, sv = 3 }
	else
		data.practice = { points = 0, tier = 1, setup = 1, sv = 3, locked = true }
	end
	data.crateBuys = {}
	data.money = 0
	data.artifacts = {}
	data.seen = {}
	data.inventory = {}
	data.placed = {}
	data.hotbar = {}
	data.deposits = {}
	data.regions = { 1 }
	data.currentRegion = 1
	data.boxes = {}
	data.workers = 0
	data.pity = 0
	data.upgrades = { ticket = 0, flow = 0 }
	data.runEarned = 0
	data.peakIncome = 0 -- (peakEver est gardé)
	if data.prestige == 1 then
		data.tour = Config.Tour.research -- 1er prestige : parcours guidé vers ce qui est nouveau ou à refaire
		data.wishTaps = 0
	end
	-- conservés : collections, caisses connues du Crate Shop, tutoriel, DAYPASS ; un étage de plus
end

function Progression.Start()
	-- Envoi groupé de l'état (max 5 fois par seconde)
	task.spawn(function()
		while true do
			task.wait(0.2)
			for player in dirty do
				dirty[player] = nil
				local data = S.Data.Get(player)
				if data and player.Parent then
					Remotes.State:FireClient(player, Progression.BuildState(player, data))
					S.Stats.Check(player, data) -- étapes du tutoriel franchies → funnel d'onboarding
					updateLeaderstats(player, data)
				end
			end
		end
	end)

	Remotes.BuyNode.OnServerInvoke = function(player, nodeId)
		local data = S.Data.Get(player)
		if not data or typeof(nodeId) ~= "string" then
			return false
		end
		local node = Config.NodesById[nodeId]
		if not node then
			return false
		end
		local level = Progression.NodeLevel(data, nodeId)
		if level >= node.max then
			return false, "Already bought"
		end
		if not Config.NodeReqsMet(node, function(req)
			return Progression.NodeLevel(data, req) >= 1
		end) then
			return false, "Buy the point before it first"
		end
		local cur = node.currency
		local cost = Config.NodeCost(node)
		if data[cur] < cost then
			return false, "Not enough research points 🔬"
		end
		data[cur] -= cost
		data.nodes[nodeId] = 1
		S.Quest.Add(data, "research", 1)
		if data.tutorial == 4 then
			data.tutorial = Config.TutorialWish -- étape suivante : toucher les bulles des visiteurs (Tap the Visitor)
			data.wishTaps = 0
		end
		Progression.MarkDirty(player)
		return true
	end

	-- Barre d'objets : le joueur range un objet ou une box dans une case (nil = vider la case)
	Remotes.SetHotbar.OnServerInvoke = function(player, slot, ref)
		local data = S.Data.Get(player)
		if not data or typeof(slot) ~= "number" or slot ~= math.floor(slot) or slot < 1 or slot > Config.Hotbar.slots then
			return false
		end
		if ref ~= nil and not Progression.HotbarValid(data, ref) then
			return false
		end
		local key = tostring(slot)
		if ref ~= nil then
			for k, r in data.hotbar do
				if r == ref then
					data.hotbar[k] = nil -- déplacé d'une case à l'autre
				end
			end
		end
		data.hotbar[key] = ref
		Progression.MarkDirty(player)
		return true
	end

	Remotes.BuyWorker.OnServerInvoke = function(player)
		local data = S.Data.Get(player)
		if not data then
			return false
		end
		if not Progression.GetEffects(data).workers then
			return false, ("Unlock %s first"):format(Config.Regions[Config.Workers.unlockRegion].name)
		end
		if data.workers >= Config.Workers.max then
			return false, "Your team is full"
		end
		local cost = Config.WorkerCost(data.workers)
		if not cost or data.money < cost then
			return false, "Not enough money"
		end
		Progression.Spend(data, cost, "worker")
		data.workers += 1
		Progression.MarkDirty(player)
		return true
	end

	-- Stand Upgrades : un niveau d'amélioration payé en argent
	local lastUpgrade = {}
	Remotes.BuyUpgrade.OnServerInvoke = function(player, id)
		local data = S.Data.Get(player)
		if not data or typeof(id) ~= "string" or not Config.Upgrades[id] then
			return false
		end
		local now = os.clock()
		if lastUpgrade[player] and now - lastUpgrade[player] < 0.1 then
			return false
		end
		lastUpgrade[player] = now
		if data.prestige < (Config.Upgrades[id].minPrestige or 0) then
			return false, "Prestige first to unlock this!"
		end
		local level = Progression.UpgradeLevel(data, id)
		if level >= Config.UpgradeMaxLevel then
			return false, "Max level!"
		end
		Progression.NotePeak(data)
		local cost = Config.UpgradeCost(id, level, data.prestige)
		if data.money < cost then
			return false, "Not enough money"
		end
		Progression.Spend(data, cost, "upgrade")
		data.upgrades[id] = level + 1
		S.Museum.Refresh(player) -- les étiquettes « +$X/s » des objets changent
		Progression.MarkDirty(player)
		return true, level + 1
	end
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastUpgrade[player] = nil
	end)

	Remotes.UnlockRegion.OnServerInvoke = function(player, regionId)
		local data = S.Data.Get(player)
		if not data or typeof(regionId) ~= "number" then
			return false
		end
		local region = Config.Regions[regionId]
		if not region or Progression.HasRegion(data, regionId) then
			return false
		end
		if not Progression.HasRegion(data, regionId - 1) then
			return false, "Unlock the previous region first"
		end
		if region.minPrestige and data.prestige < region.minPrestige then
			return false, "Prestige first to unlock this"
		end
		if data.money < region.unlockCost then
			return false, "Not enough money"
		end
		Progression.Spend(data, region.unlockCost, "region")
		table.insert(data.regions, regionId)
		data.currentRegion = regionId
		Progression.Notify(player, ("%s New region: %s!"):format(region.emoji, region.name), "big")
		S.Stats.Event(player, "RegionUnlocked", regionId, { "World " .. regionId, "Prestige " .. data.prestige })
		if regionId == Config.Favorite.world then
			Progression.AskFavorite(player, data, "world" .. regionId)
		end
		Progression.MarkDirty(player)
		return true
	end

	Remotes.SelectRegion.OnServerInvoke = function(player, regionId)
		local data = S.Data.Get(player)
		if not data or typeof(regionId) ~= "number" or not Progression.HasRegion(data, regionId) then
			return false
		end
		data.currentRegion = regionId
		Progression.MarkDirty(player)
		return true
	end

	Remotes.ClaimDaily.OnServerInvoke = function(player)
		local data = S.Data.Get(player)
		if not data then
			return false
		end
		return Progression.ClaimDaily(player, data)
	end

	-- Stand Crate Shop : key = "type:monde" d'une caisse déjà obtenue ; elle s'ouvre tout de suite au comptoir (décision de
	-- l'auteur 2026-12-02 : plus de passage par le sac ni de minuteur) → renvoie le résultat du tirage (roulette côté client).
	-- Payée en tokens seulement (Config.Tokens.crate, prix fixe ; demande de l'auteur 2026-12-03 : plus de paiement
	-- en dollars, CratePrice ne sert plus qu'à savoir si la caisse est en vente).
	local lastCrate = {}
	Remotes.BuyCrate.OnServerInvoke = function(player, key)
		local now = os.clock()
		if lastCrate[player] and now - lastCrate[player] < 0.2 then
			return false
		end
		lastCrate[player] = now
		local data = S.Data.Get(player)
		if not data or type(key) ~= "string" then
			return false
		end
		if data.tutorial < Config.CrateShop.minTutorial then
			return false, "Finish the tutorial first!"
		end
		if not Progression.CratePrice(data, key) then
			return false, "Find this crate by digging first!"
		end
		local kind, region = Config.ParseBoxKey(key)
		local cost = Config.Tokens.crate[kind]
		if not cost or (tonumber(data.tokens) or 0) < cost then
			return false, "Not enough tokens"
		end
		data.tokens -= cost
		S.Stats.Event(player, "CrateTokens", cost, { key })
		local res = S.Box.OpenCrate(player, data, kind, region)
		Progression.MarkDirty(player)
		return true, res
	end
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastCrate[player] = nil
	end)

	-- Stand Sell : ids = liste d'objets de l'inventaire (au plus la taille de l'inventaire)
	Remotes.SellItems.OnServerInvoke = function(player, ids)
		local data = S.Data.Get(player)
		if not data or type(ids) ~= "table" or #ids == 0 or #ids > #data.inventory + #data.boxes then
			return false
		end
		if data.tutorial < Config.Sell.minTutorial then
			return false, "Place your first treasure in your museum first!"
		end
		if S.Dig.IsDigging(player) then
			return false, "Finish your dig first"
		end
		local count, total = Progression.SellItems(player, data, ids)
		if count == 0 then
			return false, "Nothing to sell"
		end
		return true, count, total
	end

	-- Index : l'objet a été regardé (survol / toucher) : sa pastille « ! » disparaît
	Remotes.MarkSeen.OnServerEvent:Connect(function(player, id)
		local data = S.Data.Get(player)
		if not data or type(id) ~= "string" or not data.artifacts[id] or data.seen[id] then
			return
		end
		data.seen[id] = true
		Progression.MarkDirty(player)
	end)

	-- Dernière étape du tutoriel (2026-12-03, demande de l'auteur) : dans le menu My Museum du totem, le joueur a
	-- touché la ligne Prestige (objectif : Prestige 1) → tutoriel terminé. Rien à valider de plus : l'étape ne donne rien.
	if not Remotes:FindFirstChild("TutorialMuseum") then
		local r = Instance.new("RemoteEvent")
		r.Name = "TutorialMuseum"
		r.Parent = Remotes
	end
	Remotes.TutorialMuseum.OnServerEvent:Connect(function(player)
		local data = S.Data.Get(player)
		if not data or data.tutorial ~= Config.TutorialMuseum then
			return
		end
		data.tutorial = Config.TutorialDone
		Progression.MarkDirty(player)
	end)

	-- Fenêtre « Welcome back! » : COLLECT = la fermer (l'argent est déjà sur les trésors) (remote créée par
	-- tools/BuildMap.luau ; recréée ici si la place est plus ancienne)
	if not Remotes:FindFirstChild("ClaimOffline") then
		local r = Instance.new("RemoteFunction")
		r.Name = "ClaimOffline"
		r.Parent = Remotes
	end
	Remotes.ClaimOffline.OnServerInvoke = function(player)
		local data = S.Data.Get(player)
		if not data then
			return false
		end
		local amount = data.offlineGain or 0
		if amount <= 0 then
			return false
		end
		closeOffline(data, false)
		Progression.MarkDirty(player)
		return true, amount
	end

	-- Achats Robux (developer products). La récompense n'est donnée qu'une fois par achat (data.receipts = reçu →
	-- heure) et l'achat n'est confirmé à Roblox (PurchaseGranted) qu'une fois la partie bien écrite : sinon
	-- NotProcessedYet, Roblox redemande plus tard, et le reçu déjà noté empêche de donner deux fois. (Le nom exact est
	-- NotProcessedYet : l'ancien « NotYetProcessed » n'existe pas et faisait planter le gestionnaire.)
	local MarketplaceService = game:GetService("MarketplaceService")
	local MAX_RECEIPTS = 20
	local function confirmed(player)
		if S.Data.Save(player) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local function handleReceipt(info)
		local player = game:GetService("Players"):GetPlayerByUserId(info.PlayerId)
		local data = player and S.Data.Get(player)
		if not data then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		data.receipts = type(data.receipts) == "table" and data.receipts or {}
		if data.receipts[info.PurchaseId] then
			return confirmed(player) -- déjà donné : on attend seulement que la partie soit écrite
		end
		local storeItem = S.Pass.ProductById(info.ProductId)
		if storeItem then
			S.Pass.GrantProduct(player, data, storeItem)
		elseif info.ProductId == Config.Offline.doubleProductId and Config.Offline.doubleProductId > 0 then
			S.Stats.Event(player, "OfflineX2", 1)
			local amount = closeOffline(data, true)
			if amount > 0 then
				Progression.Notify(player, ("💰 x2! +$%s"):format(Config.Format(amount)), "big")
			else
				amount = lateDouble(data) -- fenêtre déjà fermée : l'argent va dans la poche
				Progression.Notify(player, ("💰 x2! +$%s"):format(Config.Format(amount)), "big")
			end
		else
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		-- garde les MAX_RECEIPTS derniers reçus : les plus vieux partent (anciens reçus notés `true` = les plus vieux)
		local count = 0
		for _ in data.receipts do
			count += 1
		end
		while count >= MAX_RECEIPTS do
			local oldest, oldestT = nil, math.huge
			for id, t in data.receipts do
				local at = tonumber(t) or 0
				if at < oldestT then
					oldest, oldestT = id, at
				end
			end
			data.receipts[oldest] = nil
			count -= 1
		end
		data.receipts[info.PurchaseId] = os.time()
		Progression.MarkDirty(player)
		return confirmed(player)
	end
	Progression.HandleReceipt = handleReceipt -- (StudioDebug : rejoue un achat sans Robux)
	MarketplaceService.ProcessReceipt = handleReceipt

	Remotes.Prestige.OnServerInvoke = function(player)
		local data = S.Data.Get(player)
		if not data then
			return false
		end
		if S.Dig.IsDigging(player) then
			return false, "Finish your dig first"
		end
		if not Progression.CanPrestige(data) then
			return false, ("You need $%s"):format(Config.FormatName(Progression.PrestigeNeed(data)))
		end
		Progression.Spend(data, Progression.PrestigeNeed(data), "prestige") -- on paie le prix (le reste repart aussi à zéro)
		doPrestige(player, data)
		S.Stats.Event(player, "Prestige", data.prestige, { "Prestige " .. data.prestige })
		if data.prestige == Config.Favorite.prestige then
			Progression.AskFavorite(player, data, "prestige" .. data.prestige)
		end
		S.Museum.Refresh(player)
		Progression.MarkDirty(player)
		return true, data.prestige
	end
end

return Progression
