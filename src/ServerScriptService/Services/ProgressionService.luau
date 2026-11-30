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

function Progression.Init(services)
	S = services
end

function Progression.GetEffects(data)
	local e = {
		damage = 0, time = 0, hints = 0, visitorMult = 0, valueMult = 0, wishMult = 0,
		luck = 0, pityReduce = 0, extraBoxes = 0, workers = false, keeper = false,
	}
	for id in data.nodes do
		local node = Config.NodesById[id]
		if node then
			for k, v in node.effect do
				if type(v) == "boolean" then
					e[k] = v
				else
					e[k] = (e[k] or 0) + v
				end
			end
		end
	end
	return e
end

function Progression.HasRegion(data, id)
	return table.find(data.regions, id) ~= nil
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
		* (1 + data.prestige * Config.Prestige.incomeBonus)
		* (1 + Progression.CollectionCount(data) * Config.CollectionBonus)
end

-- Argent rapporté par un visiteur devant cet artefact
function Progression.ArtifactValue(data, id)
	local def = Config.ArtifactsById[id]
	if not def then
		return 0
	end
	local owned = data.artifacts[id]
	local level = owned and owned.level or 1
	return def.value * (1 + (level - 1) * Config.Museum.levelBonus) * Progression.IncomeMultiplier(data)
end

function Progression.VisitorInterval(data)
	local e = Progression.GetEffects(data)
	return Config.Museum.visitorInterval / (1 + e.visitorMult)
end

function Progression.IncomePerSecond(data)
	local total = 0
	for _, id in data.displayed do
		total += Progression.ArtifactValue(data, id)
	end
	return total / Progression.VisitorInterval(data)
end

function Progression.AddMoney(player, data, amount)
	data.money += amount
	Progression.MarkDirty(player)
end

function Progression.Notify(player, text, kind)
	Remotes.Notify:FireClient(player, text, kind or "info")
end

function Progression.MarkDirty(player)
	dirty[player] = true
end

function Progression.BuildState(player, data)
	local boxes = { Basic = 0, Rare = 0, Epic = 0, Legendary = 0 }
	for _, b in data.boxes do
		boxes[b.k] = (boxes[b.k] or 0) + 1
	end
	local e = Progression.GetEffects(data)
	local plot = S.Museum.GetPlot(player)
	return {
		money = data.money,
		research = data.research,
		permits = data.permits,
		prestige = data.prestige,
		pedestals = data.pedestals,
		workers = data.workers,
		tutorial = data.tutorial,
		currentRegion = data.currentRegion,
		regions = data.regions,
		nodes = data.nodes,
		artifacts = data.artifacts,
		inventory = data.inventory,
		displayed = data.displayed,
		boxes = boxes,
		collections = data.collections,
		pity = data.pity,
		pityMax = Config.Pity - e.pityReduce,
		effects = e,
		income = Progression.IncomePerSecond(data) * S.Museum.GetBoost(player),
		boostLeft = S.Museum.GetBoostLeft(player),
		multiplier = Progression.IncomeMultiplier(data),
		plotIndex = plot and plot:GetAttribute("PlotIndex") or 0,
		nextPedestalCost = Config.PedestalCost(data.pedestals),
		nextWorkerCost = Config.WorkerCost(data.workers),
		canPrestige = Progression.HasRegion(data, Config.Prestige.requiredRegion),
	}
end

local function updateLeaderstats(player, data)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		local m = Instance.new("StringValue")
		m.Name = "Argent"
		m.Parent = ls
		local f = Instance.new("IntValue")
		f.Name = "Étages"
		f.Parent = ls
		ls.Parent = player
	end
	ls.Argent.Value = Config.Format(data.money) .. " $"
	ls["Étages"].Value = data.prestige + 1
end

-- Récompense quotidienne : une box gratuite, de plus en plus rare sur 7 jours
function Progression.CheckDaily(player, data)
	if data.tutorial < 5 then
		return
	end
	local now = os.time()
	local since = now - data.daily.last
	if since < 20 * 3600 then
		return
	end
	if since <= 48 * 3600 then
		data.daily.streak += 1
	else
		data.daily.streak = 1
	end
	data.daily.last = now
	local kind = Config.DailyBoxes[((data.daily.streak - 1) % #Config.DailyBoxes) + 1]
	table.insert(data.boxes, { k = kind, r = data.currentRegion })
	Progression.Notify(player, ("🎁 Jour %d : une %s offerte !"):format(data.daily.streak, Config.Boxes[kind].name), "big")
	Progression.MarkDirty(player)
end

function Progression.ApplyOffline(player, data)
	local elapsed = math.min(os.time() - (data.lastOnline or os.time()), Config.Museum.offlineCapHours * 3600)
	if elapsed < 60 then
		return
	end
	local gain = Progression.IncomePerSecond(data) * elapsed * Config.Museum.offlineRate
	if gain >= 1 then
		data.money += gain
		Progression.Notify(player, ("🏛️ Pendant ton absence, ton musée a gagné %s $ !"):format(Config.Format(gain)), "big")
	end
end

local function doPrestige(player, data)
	data.prestige += 1
	data.permits += 1
	data.money = 0
	data.artifacts = {}
	data.inventory = {}
	data.displayed = {}
	data.pedestals = Config.Museum.startPedestals
	data.regions = { 1 }
	data.currentRegion = 1
	data.boxes = {}
	data.workers = 0
	data.pity = 0
	-- conservés : arbre (nodes), recherche, permis, collections, tutoriel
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
		if not node or data.nodes[nodeId] then
			return false, "Déjà débloqué"
		end
		for _, req in node.requires do
			if not data.nodes[req] then
				return false, "Débloque d'abord le nœud précédent"
			end
		end
		local cur = node.currency
		if data[cur] < node.cost then
			return false, cur == "permits" and "Pas assez de permis 📜" or "Pas assez de points de recherche 🔬"
		end
		data[cur] -= node.cost
		data.nodes[nodeId] = true
		if nodeId == "shovel1" and data.tutorial == 2 then
			data.tutorial = 3
		end
		Progression.MarkDirty(player)
		return true
	end

	Remotes.BuyPedestal.OnServerInvoke = function(player)
		local data = S.Data.Get(player)
		if not data then
			return false
		end
		if data.pedestals >= Config.Museum.maxPedestals then
			return false, "Tous les socles sont déjà achetés"
		end
		local cost = Config.PedestalCost(data.pedestals)
		if data.money < cost then
			return false, "Pas assez d'argent"
		end
		data.money -= cost
		data.pedestals += 1
		S.Museum.Refresh(player)
		Progression.MarkDirty(player)
		return true
	end

	Remotes.BuyWorker.OnServerInvoke = function(player)
		local data = S.Data.Get(player)
		if not data then
			return false
		end
		if not Progression.GetEffects(data).workers then
			return false, "Débloque d'abord le nœud rouge Ouvriers"
		end
		if data.workers >= Config.Workers.max then
			return false, "Équipe complète"
		end
		local cost = Config.WorkerCost(data.workers)
		if data.money < cost then
			return false, "Pas assez d'argent"
		end
		data.money -= cost
		data.workers += 1
		Progression.MarkDirty(player)
		return true
	end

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
			return false, "Débloque d'abord la région précédente"
		end
		if data.money < region.unlockCost then
			return false, "Pas assez d'argent"
		end
		data.money -= region.unlockCost
		table.insert(data.regions, regionId)
		data.currentRegion = regionId
		Progression.Notify(player, ("%s Nouvelle région : %s !"):format(region.emoji, region.name), "big")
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

	Remotes.Prestige.OnServerInvoke = function(player)
		local data = S.Data.Get(player)
		if not data then
			return false
		end
		if S.Dig.IsDigging(player) then
			return false, "Termine ta fouille d'abord"
		end
		if not Progression.HasRegion(data, Config.Prestige.requiredRegion) then
			return false, "Débloque la région 3 pour signer le contrat"
		end
		doPrestige(player, data)
		S.Museum.Refresh(player)
		Progression.MarkDirty(player)
		return true, data.prestige
	end
end

return Progression
