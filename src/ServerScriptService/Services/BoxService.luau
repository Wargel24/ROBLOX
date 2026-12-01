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

local LUCK_FACTOR = { Rare = 0.5, Epic = 1, Legendary = 1.5 }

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

-- La chance multiplie le poids des résultats rares (marche pour les raretés ET les types de box)
function Box.ApplyLuck(weights, luck)
	local out = {}
	for k, w in weights do
		out[k] = w * (1 + (LUCK_FACTOR[k] or 0) * (luck or 0))
	end
	return out
end

local function lowerRarity(r)
	local rank = Config.Rarity[r].rank
	return Config.RarityOrder[math.max(1, rank - 1)]
end

function Box.RollArtifact(data, kind, regionId)
	local e = S.Progression.GetEffects(data)
	local def = Config.Boxes[kind]
	local rarity = Box.WeightedPick(Box.ApplyLuck(def.weights, e.luck)) or def.rarity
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
	-- Rareté absente de ce monde : la plus proche en dessous, sinon au-dessus (ex. monde 5 sans Common)
	local r = rarity
	while #pool[r] == 0 and Config.Rarity[r].rank > 1 do
		r = lowerRarity(r)
	end
	local rank = Config.Rarity[rarity].rank
	while #pool[r] == 0 and rank < #Config.RarityOrder do
		rank += 1
		r = Config.RarityOrder[rank]
	end
	local list = #pool[r] > 0 and pool[r] or pool.all
	return list[rng:NextInteger(1, #list)], pityUsed
end

function Box.CheckCollection(player, data, regionId)
	local key = tostring(regionId)
	if data.collections[key] then
		return
	end
	for _, id in Config.ArtifactsByRegion[regionId].all do
		if not data.artifacts[id] then
			return
		end
	end
	data.collections[key] = true
	data.permits += 1
	local region = Config.Regions[regionId]
	S.Progression.Notify(player, ("🏆 %s collection complete! +1 permit and +10%% money forever"):format(region.theme), "big")
end

-- Donne un artefact : nouveau, doublon (compte vers le niveau suivant) ou vendu s'il est déjà au max
function Box.Grant(player, data, id)
	local def = Config.ArtifactsById[id]
	local res = { id = id, rarity = def.rarity }
	local owned = data.artifacts[id]
	if not owned then
		data.artifacts[id] = { level = 1, copies = 0, sold = 0 }
		res.isNew = true
		res.level = 1
		data.research += Config.Research.perNewItem
		res.research = Config.Research.perNewItem
		table.insert(data.inventory, id)
		S.Progression.HotbarAdd(data, "i:" .. id)
		if def.rarity == "Legendary" and not data.firstLegendary then
			data.firstLegendary = true
			data.permits += 1
			res.permit = true
			S.Progression.Notify(player, "📜 First Legendary! +1 permit", "big")
		end
		Box.CheckCollection(player, data, def.region)
		if S.Progression.GetEffects(data).keeper then
			S.Museum.AutoPlace(player, data, id)
		end
	elseif owned.out or owned.level < Config.MaxLevel then
		-- Objet vendu au stand Sell : il revient dans la barre (et monte d'un niveau s'il peut)
		if owned.out then
			owned.out = nil
			res.back = true
			table.insert(data.inventory, id)
			S.Progression.HotbarAdd(data, "i:" .. id)
			if S.Progression.GetEffects(data).keeper then
				S.Museum.AutoPlace(player, data, id)
			end
		end
		-- Un double compte vers le niveau suivant (Config.LevelCopies) ; l'objet qui revient n'en est pas un
		if not res.back and owned.level < Config.MaxLevel then
			owned.copies = (owned.copies or 0) + 1
			if owned.copies >= Config.LevelCopies[owned.level] then
				owned.level += 1
				owned.copies = owned.level < Config.MaxLevel and 0 or nil
				res.levelUp = true
				data.research += Config.Research.perLevelUp
				res.research = Config.Research.perLevelUp
				if owned.level >= Config.MaxLevel then
					res.maxed = true
				end
			end
		end
		res.level = owned.level
		res.copies = owned.copies
		res.need = Config.LevelCopies[owned.level]
	else
		-- Doublon d'un objet au max : vendu `sellSeconds` secondes de ce que l'objet rapporte
		local perSecond = S.Progression.ArtifactValue(data, id) / S.Progression.VisitorInterval(data)
		local value = math.max(1, math.floor(perSecond * Config.Museum.sellSeconds))
		owned.sold += 1
		S.Progression.Earn(data, value)
		res.level = owned.level
		res.sold = value
	end
	if not res.sold then
		-- Revenu par seconde de l'objet une fois exposé (affiché sur la carte, comme dans My Collection)
		res.income = S.Progression.ArtifactValue(data, id) / S.Progression.VisitorInterval(data)
	end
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
	return math.max(1, math.ceil(Config.Boxes[kind].openTime / (1 + e.openSpeed)))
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
	data.deposits[uid] = { k = b.k, r = b.r, x = x, z = z, at = os.time() + Box.OpenTime(data, b.k) }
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
	local id, pityUsed
	if data.tutorial == 2 then
		id, pityUsed = "r1_manette", false -- première box du tutoriel : toujours la manette
	else
		id, pityUsed = Box.RollArtifact(data, d.k, d.r)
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
