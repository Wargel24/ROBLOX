--[[
	BoxService : roulette côté serveur, pity, doublons -> niveaux, collections.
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
	local r = rarity
	while #pool[r] == 0 and Config.Rarity[r].rank > 1 do
		r = lowerRarity(r)
	end
	local list = pool[r]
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
	S.Progression.Notify(player, ("🏆 Collection « %s » complète ! +1 permis et +10 %% de revenus pour toujours"):format(region.theme), "big")
end

-- Donne un artefact : nouveau, doublon (niveau +1) ou vendu s'il est déjà au max
function Box.Grant(player, data, id)
	local def = Config.ArtifactsById[id]
	local res = { id = id, rarity = def.rarity }
	local owned = data.artifacts[id]
	if not owned then
		data.artifacts[id] = { level = 1, sold = 0 }
		res.isNew = true
		res.level = 1
		data.research += 1
		res.research = 1
		table.insert(data.inventory, id)
		if def.rarity == "Legendary" and not data.firstLegendary then
			data.firstLegendary = true
			data.permits += 1
			res.permit = true
			S.Progression.Notify(player, "📜 Première Légendaire ! +1 permis", "big")
		end
		Box.CheckCollection(player, data, def.region)
		if S.Progression.GetEffects(data).keeper then
			S.Museum.AutoPlace(player, data, id)
		end
	elseif owned.level < Config.MaxLevel then
		owned.level += 1
		res.level = owned.level
		if owned.level >= Config.MaxLevel then
			data.research += 1
			res.research = 1
			res.maxed = true
		end
	else
		local value = math.max(1, math.floor(def.sellValue * (0.85 ^ owned.sold) * S.Progression.IncomeMultiplier(data)))
		owned.sold += 1
		data.money += value
		res.level = owned.level
		res.sold = value
	end
	S.Museum.Refresh(player)
	S.Progression.MarkDirty(player)
	return res
end

function Box.Start()
	Remotes.OpenBox.OnServerInvoke = function(player, kind)
		local data = S.Data.Get(player)
		if not data then
			return nil
		end
		if kind ~= nil and (typeof(kind) ~= "string" or not Config.Boxes[kind]) then
			return nil
		end
		local index
		for i, b in data.boxes do
			if kind == nil or b.k == kind then
				index = i
				break
			end
		end
		if not index then
			return nil
		end
		local b = table.remove(data.boxes, index)
		local id, pityUsed = Box.RollArtifact(data, b.k, b.r)
		local res = Box.Grant(player, data, id)
		res.box = b.k
		res.region = b.r
		res.pity = pityUsed
		res.remaining = #data.boxes
		data.stats.opened += 1
		if data.tutorial == 4 then
			data.tutorial = 5
			S.Progression.CheckDaily(player, data)
		end
		S.Progression.MarkDirty(player)
		return res
	end
end

return Box
