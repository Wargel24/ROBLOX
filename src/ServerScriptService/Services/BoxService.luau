--[[
	BoxService : box posées à l'arrière du musée (minuteur), tirage côté serveur, pity,
	doublons -> niveaux, collections.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Box = {}
local S
local rng = Random.new()

function Box.Init(services)
	S = services
end

function Box.WeightedPick(weights)
	local total = 0
	for _, w in weights do
		total += w
	end
	if total <= 0 then
		return nil
	end
	local r = rng:NextNumber() * total
	local last
	for k, w in weights do
		if w > 0 then
			last = k
			r -= w
			if r <= 0 then
				return k
			end
		end
	end
	return last
end

-- La chance multiplie le poids des résultats rares (marche pour les raretés ET les types de box) :
-- même formule que les taux affichés (Config.ApplyLuck)
Box.ApplyLuck = Config.ApplyLuck

function Box.RollArtifact(data, kind, regionId)
	local e = S.Progression.GetEffects(data)
	local def = Config.Boxes[kind]
	-- (poids du monde de la caisse : mondes 3 et 4 = au moins 1 % de Legendary, Config.BoxWeights)
	local rarity = Box.WeightedPick(Box.ApplyLuck(Config.BoxWeights(kind, regionId), e.luck)) or def.rarity
	local pityMax = Config.Pity - e.pityReduce
	local pityUsed = false
	if Config.Rarity[rarity].rank < 3 and data.pity + 1 >= pityMax then
		rarity = "Epic"
		pityUsed = true
	end
	if Config.Rarity[rarity].rank >= 3 then
		data.pity = 0
	else
		data.pity += 1
	end
	local pool = Config.ArtifactsByRegion[regionId] or Config.ArtifactsByRegion[1]
	-- Rareté absente de ce monde : la plus proche en dessous, sinon au-dessus (ex. monde 4 sans Common) ; même règle
	-- que les taux affichés (Config.RarityIn, déjà appliquée par Config.BoxWeights ; ici pour l'Epic de la pity)
	local r = Config.RarityIn(regionId or 1, rarity)
	local list = #pool[r] > 0 and pool[r] or pool.all
	return list[rng:NextInteger(1, #list)], pityUsed
end

-- Un objet d'une rareté donnée d'un monde, un pas encore trouvé d'abord (nil si ce monde n'en a pas)
function Box.PickOfRarity(data, regionId, rarity)
	local pool = Config.ArtifactsByRegion[regionId]
	local list = pool and pool[rarity]
	if not list or #list == 0 then
		return nil
	end
	local fresh = {}
	for _, id in list do
		if not data.artifacts[id] then
			table.insert(fresh, id)
		end
	end
	local from = #fresh > 0 and fresh or list
	return from[rng:NextInteger(1, #from)]
end

function Box.CheckCollection(player, data, regionId)
	local key = tostring(regionId)
	for _, id in Config.ArtifactsByRegion[regionId].all do
		if not data.artifacts[id] then
			return
		end
	end
	-- (appelé au dernier trésor NOUVEAU du monde : une fois par partie) Monde déjà complété dans une partie d'avant :
	-- le +10 % se regagne (décision de l'auteur 2026-12-03, Config.RunCollections), sans la recherche (donnée une fois)
	if data.collections[key] then
		local region = Config.Regions[regionId]
		S.Progression.Notify(player, ("🏆 %s collection complete! +%d%% money from this world"):format(region.theme, math.floor(Config.IndexBonus.found * 100 + 0.5)), "big")
		return
	end
	data.collections[key] = true
	S.Stats.Event(player, "CollectionComplete", regionId, { "World " .. regionId })
	data.research += Config.Research.perCollection
	local region = Config.Regions[regionId]
	S.Progression.Notify(player, ("🏆 %s collection complete! +%d research and +%d%% money from this world"):format(region.theme, Config.Research.perCollection, math.floor(Config.IndexBonus.found * 100 + 0.5)), "big")
end

-- 2e palier de l'Index : data.worldMaxed["n"] = plus haut niveau atteint par tous les trésors du monde (3 ou plus) ;
-- le bonus ⭐ (Config.IndexBonus.maxed) compte seulement quand ce niveau est le max du moment (Config.WorldAtMax :
-- décision de l'auteur 2026-12-03, rien entre les deux, d'où aucun message pour un niveau sous le max)
function Box.CheckMaxed(player, data, regionId)
	local key = tostring(regionId)
	data.worldMaxed = data.worldMaxed or {}
	local low = Config.WorldMinLevel(data.artifacts, regionId)
	if low < Config.MaxLevel or low <= (Config.WorldMaxedLevel(data.worldMaxed, regionId) or 0) then
		return
	end
	data.worldMaxed[key] = low
	if Config.WorldAtMax(data.worldMaxed, regionId, data.prestige) then
		S.Stats.Event(player, "WorldMaxed", regionId, { "World " .. regionId, "Lv " .. low })
		local pct = math.floor(Config.IndexBonus.maxed * 100 + 0.5)
		S.Progression.Notify(player, ("⭐ World %d maxed! +%d%% money from this world"):format(regionId, pct), "big")
	end
end

-- Donne un artefact : nouveau, doublon (compte vers le niveau suivant) ou, s'il est déjà au max, un doublon dans la
-- barre, à vendre au stand Sell (carte « DUPLICATE! » / « Go sell it at the shop! » ; il ne se pose pas si le trésor
-- est déjà au musée : un seul exemplaire par trésor, décision de l'auteur 2026-12-03)
function Box.Grant(player, data, id)
	local def = Config.ArtifactsById[id]
	local maxLevel = Config.MaxLevelFor(def.region, data.prestige) -- (monte de 1 par prestige : Config.MaxLevelFor)
	local res = { id = id, rarity = def.rarity, maxLevel = maxLevel }
	local owned = data.artifacts[id]
	if not owned then
		data.artifacts[id] = { level = 1, copies = 0, sold = 0 }
		res.isNew = true
		res.level = 1
		local pts = def.rarity == "Epic" and Config.Research.perNewEpic or Config.Research.perNewItem
		data.research += pts
		res.research = pts
		table.insert(data.inventory, id)
		S.Progression.HotbarAdd(data, "i:" .. id)
		if def.rarity == "Legendary" and not data.firstLegendary then
			data.firstLegendary = true
			S.Stats.Event(player, "FirstLegendary", 1, { "Opened " .. tostring(data.stats.opened) })
			data.research += Config.Research.firstLegendary
			res.research += Config.Research.firstLegendary
			S.Progression.Notify(player, ("🌟 First Legendary! +%d research"):format(Config.Research.firstLegendary), "big")
		end
		Box.CheckCollection(player, data, def.region)
	elseif owned.out or owned.level < maxLevel then
		-- Objet vendu au stand Sell : il revient dans la barre (et monte d'un niveau s'il peut)
		if owned.out then
			owned.out = nil
			res.back = true
			table.insert(data.inventory, id)
			S.Progression.HotbarAdd(data, "i:" .. id)
		end
		-- Un double compte vers le niveau suivant (Config.LevelNeed) ; l'objet qui revient n'en est pas un
		if not res.back and owned.level < maxLevel then
			owned.copies = (owned.copies or 0) + 1
			if owned.copies >= Config.LevelNeed(owned.level) then
				owned.level += 1
				owned.copies = owned.level < maxLevel and 0 or nil
				res.levelUp = true
				data.research += Config.Research.perLevelUp
				res.research = Config.Research.perLevelUp
				if owned.level >= maxLevel then
					res.maxed = true
				end
				Box.CheckMaxed(player, data, def.region) -- (palier ⭐ dès que tous sont au niveau 3 ou plus)
			end
		end
		res.level = owned.level
		res.copies = owned.copies
		res.need = owned.level < maxLevel and Config.LevelNeed(owned.level) or nil
	else
		-- Doublon d'un objet déjà au max : plus vendu tout seul (retour de l'auteur 2026-12-03). Il va dans la barre,
		-- à vendre au stand Sell. Un seul exemplaire par trésor au musée (Museum.Place). Idée de l'auteur pour une mise
		-- à jour : plusieurs exemplaires au max débloquent une version en or du trésor.
		table.insert(data.inventory, id)
		S.Progression.HotbarAdd(data, "i:" .. id)
		res.level = 1 -- (il sort au niveau 1, comme un objet neuf, et se vend à ce prix : Progression.SellLevel)
		res.extra = true
	end
	-- Revenu par seconde de l'objet une fois exposé (affiché sur la carte, comme dans My Collection)
	res.income = S.Progression.ArtifactValue(data, id, res.level) / S.Progression.VisitorInterval(data)
	S.Museum.Refresh(player)
	S.Progression.MarkDirty(player)
	return res
end

-- Temps d'ouverture d'une box posée (la toute première du tutoriel s'ouvre presque tout de suite)
function Box.OpenTime(data, kind)
	if data.tutorial <= 2 and data.stats.opened == 0 then
		return Config.Deposit.tutorialTime
	end
	local e = S.Progression.GetEffects(data)
	-- (Fast Crates acheté : e.crateSpeed = 2 pendant 30 min ; amis sur le serveur : +Config.Friends.crates chacun)
	return math.max(1, math.ceil(Config.Boxes[kind].openTime / (1 + e.openSpeed) / e.crateSpeed / (1 + e.friendCrates)))
end

-- Achat « Open All Crates » : toutes les caisses posées sont prêtes ; renvoie combien l'étaient pas encore
function Box.FinishAll(player, data)
	local now, n = os.time(), 0
	for _, d in data.deposits do
		if d.at > now then
			d.at = now
			n += 1
		end
	end
	S.Museum.Refresh(player)
	S.Progression.MarkDirty(player)
	return n
end

-- Gamepass Fast Crates acheté pendant que des caisses attendent : leur temps restant est divisé d'autant
function Box.SpeedUpWaiting(player, data, factor)
	local now = os.time()
	for _, d in data.deposits do
		if d.at > now then
			d.at = now + math.ceil((d.at - now) / factor)
		end
	end
	S.Museum.Refresh(player)
	S.Progression.MarkDirty(player)
end

-- Pose une box du sac sur la zone de dépôt (x, z : repère local de BoxDeposit)
-- key = "type:monde" (Config.BoxKey) : la box posée est celle de ce monde
function Box.Drop(player, key, x, z)
	local data = S.Data.Get(player)
	if not data or typeof(key) ~= "string" then
		return false
	end
	local kind, region = Config.ParseBoxKey(key)
	if not Config.Boxes[kind] then
		return false
	end
	local slot = Config.DepositSlotIndex(x, z)
	if not slot then
		return false, "You can't put a crate here"
	end
	if slot > Config.Deposit.max + S.Progression.GetEffects(data).depositSlots then
		return false, "🔒 Bigger Drop Zone"
	end
	local plot = S.Museum.GetPlot(player)
	local zone = plot and plot:FindFirstChild("Backroom") and plot.Backroom:FindFirstChild("BoxDeposit")
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not zone or not hrp then
		return false
	end
	local d = (hrp.Position - zone.Position) * Vector3.new(1, 0, 1)
	if d.Magnitude > Config.Deposit.range then
		return false, "Go behind your museum to drop crates!"
	end
	local count = 0
	for _, dep in data.deposits do
		count += 1
		if dep.x == x and dep.z == z then
			return false, "There's already a crate here"
		end
	end
	if count >= Config.Deposit.max + S.Progression.GetEffects(data).depositSlots then
		return false, "The drop zone is full: open your crates first!"
	end
	local index
	for i, b in data.boxes do
		if b.k == kind and (b.r or 1) == region then
			index = i
			break
		end
	end
	if not index then
		return false, "You don't have this crate"
	end
	local b = table.remove(data.boxes, index)
	local uid = tostring(data.nextUid)
	data.nextUid += 1
	local at = os.time() + Box.OpenTime(data, b.k)
	-- Open All Crates payé alors qu'aucune caisse n'attendait : la prochaine posée est prête tout de suite
	if type(data.boosts) == "table" and (tonumber(data.boosts.skips) or 0) > 0 then
		data.boosts.skips -= 1
		at = os.time()
	end
	data.deposits[uid] = { k = b.k, r = b.r, x = x, z = z, at = at }
	if data.tutorial == 1 then
		data.tutorial = 2
	end
	S.Museum.Refresh(player)
	S.Progression.MarkDirty(player)
	return true
end

-- Ouvre une box posée dont le minuteur est fini
function Box.OpenDeposit(player, uid)
	local data = S.Data.Get(player)
	if not data or typeof(uid) ~= "string" then
		return nil
	end
	local d = data.deposits[uid]
	if not d then
		return nil, "This crate isn't yours"
	end
	if os.time() < d.at then
		return nil, ("Ready in %ds"):format(d.at - os.time())
	end
	data.deposits[uid] = nil
	return Box.OpenCrate(player, data, d.k, d.r)
end

-- Tire et donne l'objet d'une caisse (type `kind`, monde `region`) : caisse posée prête ou caisse achetée au Crate
-- Shop, ouverte tout de suite au comptoir (2026-12-02). Même tirage, pity, chance, coups de pouce et Double Find.
function Box.OpenCrate(player, data, kind, region)
	local d = { k = kind, r = region }
	local id, pityUsed
	local G = Config.StartGifts
	if data.tutorial == 2 then
		id, pityUsed = "r1_pad", false -- première box du tutoriel : toujours une manette du monde 1 (Patatstion Controller)
	elseif d.k == "Epic" and (d.r or 1) == G.epicRegion and data.stats.epicGift == "found" then
		-- Caisse Epic offerte à la 2e fouille du monde 2 (Config.StartGifts) : l'objet Epic de ce monde
		id = Box.PickOfRarity(data, d.r or 1, "Epic")
		if id then
			data.stats.epicGift = "done"
			data.pity = 0
		else
			id, pityUsed = Box.RollArtifact(data, d.k, d.r)
		end
	else
		id, pityUsed = Box.RollArtifact(data, d.k, d.r)
		-- La 4e caisse ouverte donne au moins un Rare (Config.StartGifts, pour faciliter le début)
		if data.stats.opened + 1 == G.rareOpen and Config.Rarity[Config.ArtifactsById[id].rarity].rank < Config.Rarity.Rare.rank then
			id = Box.PickOfRarity(data, d.r or 1, "Rare") or id
		end
	end
	local res = Box.Grant(player, data, id)
	res.box = d.k
	res.region = d.r
	res.pity = pityUsed
	-- Compétence Double Find : parfois un 2e objet dans la même box
	local e = S.Progression.GetEffects(data)
	if data.tutorial >= 5 and e.doubleFind > 0 and rng:NextNumber() < e.doubleFind then
		local id2 = Box.RollArtifact(data, d.k, d.r)
		res.bonus = Box.Grant(player, data, id2)
		res.bonus.box = d.k
	end
	data.stats.opened += 1
	S.Quest.Add(data, "crates", 1)
	if data.tutorial == 2 then
		data.tutorial = 3
	end
	S.Museum.Refresh(player)
	S.Progression.MarkDirty(player)
	return res
end

function Box.Start()
	local lastDrop = {}
	Remotes.DropBox.OnServerInvoke = function(player, kind, x, z)
		local now = os.clock()
		if lastDrop[player] and now - lastDrop[player] < 0.2 then
			return false
		end
		lastDrop[player] = now
		return Box.Drop(player, kind, x, z)
	end
	Remotes.OpenDeposit.OnServerInvoke = function(player, uid)
		return Box.OpenDeposit(player, uid)
	end
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastDrop[player] = nil
	end)
end

return Box
