--[[
	QuestService : quêtes de la semaine (demande de l'auteur 2026-12-03, réglages dans Config.Quests).
	4 quêtes (bulles des visiteurs, caisses ouvertes, collection d'un monde, recherches achetées) : chacune
	monte d'un palier quand on la réclame (remote ClaimQuest) et donne des points ⭐ qui remplissent la barre de la
	semaine ; chaque palier de la barre atteint donne sa récompense tout de suite (argent = minutes de revenu, caisse
	dans le sac, recherche, bonus à durée qLuck / qMoney dans data.boosts : le temps ne file qu'en jeu, PassService).
	Tout repart à zéro chaque lundi 00:00 UTC (data.quests.week), sauf data.questWorlds (un monde se réclame une fois).
	Données : data.quests = { week, pts, got = { ["1"] = true }, q = { [id] = { t = palier, n = avancement, goal } } }.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Quest = {}
local S
local Q = Config.Quests
local QById = {}
for _, q in Q.list do
	QById[q.id] = q
end

function Quest.Init(services)
	S = services
	-- Remote créée ici si BuildMap ne l'a pas encore faite (place construite avant les quêtes)
	if not Remotes:FindFirstChild("ClaimQuest") then
		local rf = Instance.new("RemoteFunction")
		rf.Name = "ClaimQuest"
		rf.Parent = Remotes
	end
end

function Quest.WeekOf(t)
	return (t - Q.weekOffset) // (7 * 86400)
end

-- Secondes avant la remise à zéro (lundi 00:00 UTC)
function Quest.ResetLeft()
	local now = os.time()
	return (Quest.WeekOf(now) + 1) * 7 * 86400 + Q.weekOffset - now
end

-- Partie des quêtes, remise à zéro si la semaine a changé
function Quest.Ensure(data)
	local week = Quest.WeekOf(os.time())
	local qd = data.quests
	if type(qd) ~= "table" or qd.week ~= week then
		qd = { week = week, pts = 0, got = {}, q = {} }
		data.quests = qd
	end
	qd.pts = math.max(0, math.floor(tonumber(qd.pts) or 0))
	qd.got = type(qd.got) == "table" and qd.got or {}
	qd.q = type(qd.q) == "table" and qd.q or {}
	for _, q in Q.list do
		local e = qd.q[q.id]
		if type(e) ~= "table" then
			e = { t = 1, n = 0 }
			qd.q[q.id] = e
		end
		e.t = math.max(1, math.floor(tonumber(e.t) or 1))
		e.n = math.max(0, tonumber(e.n) or 0)
	end
	if type(data.questWorlds) ~= "table" then
		data.questWorlds = {}
	end
	if type(data.questMaxed) ~= "table" then
		data.questMaxed = {}
	end
	return qd
end

-- QUÊTE DES COLLECTIONS (retour de l'auteur 2026-12-03) : palier 1 = « Complete a Collection » (le plus petit monde
-- débloqué pas encore réclamé, data.questWorlds), puis « Max a Collection », « Max 2 Collections »… (k mondes au niveau
-- max pas encore réclamés pour ça, data.questMaxed). Ces deux listes ne sont jamais remises à zéro : un monde ne compte
-- qu'une fois pour chaque étape. Plus aucun monde à compléter : on passe directement aux étapes « Max ».
local function worldMaxed(data, r)
	-- (2026-12-03 : au max du moment, qui monte de 1 par prestige : Config.MaxLevelFor)
	if Config.WorldAtMax(data.worldMaxed, r, data.prestige) then
		return true, #Config.ArtifactsByRegion[r].all
	end
	local maxLevel = Config.MaxLevelFor(r, data.prestige)
	local n = 0
	for _, id in Config.ArtifactsByRegion[r].all do
		local a = data.artifacts[id]
		if a and (a.level or 1) >= maxLevel then
			n += 1
		end
	end
	return n >= #Config.ArtifactsByRegion[r].all, n
end

-- → { mode = "complete" | "max", k (mondes à maxer), goal, n, worlds (mondes réclamés si fini) }
local function collectionState(data, e)
	local regions = {}
	for _, r in data.regions or {} do
		if Config.ArtifactsByRegion[r] then
			table.insert(regions, r)
		end
	end
	table.sort(regions)
	if e.t == 1 then
		for _, r in regions do
			if not data.questWorlds[tostring(r)] then
				local all = Config.ArtifactsByRegion[r].all
				local n = 0
				for _, id in all do
					if data.artifacts[id] then
						n += 1
					end
				end
				if data.collections[tostring(r)] then
					n = #all
				end
				return { mode = "complete", goal = #all, n = n, worlds = { r } }
			end
		end
	end
	local k = math.max(1, e.t - 1)
	local done, bestN, bestGoal = {}, -1, 1
	for _, r in regions do
		if not data.questMaxed[tostring(r)] then
			local full, n = worldMaxed(data, r)
			if full then
				table.insert(done, r)
			end
			local total = #Config.ArtifactsByRegion[r].all
			if n / total > bestN / bestGoal then
				bestN, bestGoal = n, total
			end
		end
	end
	local worlds = { table.unpack(done, 1, math.min(k, #done)) }
	if k == 1 then
		-- un seul monde : avancement en trésors au max du monde le plus avancé
		if #done >= 1 then
			return { mode = "max", k = 1, goal = bestGoal, n = bestGoal, worlds = worlds }
		end
		return { mode = "max", k = 1, goal = math.max(bestGoal, 1), n = math.max(bestN, 0), worlds = worlds }
	end
	return { mode = "max", k = k, goal = k, n = #done, worlds = worlds }
end

-- But et avancement du palier en cours
local function goalOf(data, q, e)
	if q.id == "world" then
		local c = collectionState(data, e)
		return c.goal, c
	end
	return Config.QuestGoal(q, e.t)
end

local function progressOf(data, q, e)
	if q.id == "world" then
		return collectionState(data, e).n
	end
	return e.n
end

-- Ajoute à l'avancement d'une quête (appelé par les services : wish, crates, research)
function Quest.Add(data, id, amount)
	if not data then
		return
	end
	local qd = Quest.Ensure(data)
	local e = qd.q[id]
	if e then
		e.n += amount or 1
	end
end

-- État envoyé au client (Progression.BuildState)
function Quest.State(data)
	local qd = Quest.Ensure(data)
	local list = {}
	for i, q in Q.list do
		local e = qd.q[q.id]
		local goal, c = goalOf(data, q, e)
		local n = progressOf(data, q, e)
		list[i] = {
			id = q.id, t = e.t, n = math.min(n, goal), goal = goal, mode = c and c.mode, k = c and c.k,
			done = goal > 0 and n >= goal, pts = Config.QuestPoints(q, e.t),
		}
	end
	return { pts = qd.pts, got = qd.got, list = list, left = Quest.ResetLeft() }
end

-- Donne une récompense de la barre ; renvoie le texte de chaque part (notification)
local function grant(player, data, reward)
	for _, p in reward.parts do
		if p.kind == "money" then
			local inc = S.Progression.IncomePerSecond(data)
			if inc ~= inc or inc == math.huge then
				inc = 0
			end
			S.Progression.Earn(data, math.max(p.min or 0, math.floor(inc * 60 * p.minutes)), "quest")
		elseif p.kind == "crate" then
			local r = p.best and S.Progression.BestRegion(data) or data.currentRegion
			table.insert(data.boxes, { k = p.crate, r = r })
			S.Progression.HotbarAdd(data, "b:" .. Config.BoxKey(p.crate, r))
		elseif p.kind == "research" then
			data.research += p.amount
		elseif p.kind == "boost" then
			data.boosts = type(data.boosts) == "table" and data.boosts or {}
			data.boosts[p.boost] = (tonumber(data.boosts[p.boost]) or 0) + p.minutes * 60
		end
	end
	if S.Museum.GetPlot(player) then
		S.Museum.Refresh(player) -- (bonus d'argent : revenus affichés sur les trésors)
	end
end

-- Réclame une quête finie : palier suivant, points ⭐, récompenses de la barre atteintes
-- → true, { before, pts, rewards = { indices }, money }
function Quest.Claim(player, data, id)
	if data.tutorial < Config.TutorialDone then
		return false
	end
	local q = QById[id]
	if not q then
		return false
	end
	local qd = Quest.Ensure(data)
	local e = qd.q[id]
	local goal, c = goalOf(data, q, e)
	if goal <= 0 or progressOf(data, q, e) < goal then
		return false
	end
	local nextTier = e.t + 1
	if q.id == "world" then
		if #c.worlds < (c.k or 1) then
			return false
		end
		for _, r in c.worlds do
			if c.mode == "complete" then
				data.questWorlds[tostring(r)] = true
			else
				data.questMaxed[tostring(r)] = true
			end
		end
		if c.mode == "max" then
			nextTier = c.k + 2 -- (palier 1 sauté s'il n'y avait plus de monde à compléter)
		end
	end
	local before = qd.pts
	qd.pts += Config.QuestPoints(q, e.t)
	e.t = nextTier
	e.n = 0
	local rewards = {}
	local money0 = data.money
	for i, r in Q.track do
		if qd.pts >= r.at and not qd.got[tostring(i)] then
			qd.got[tostring(i)] = true
			grant(player, data, r)
			table.insert(rewards, i)
		end
	end
	S.Stats.Event(player, "QuestClaimed", e.t - 1, { q.id })
	S.Progression.MarkDirty(player)
	-- money : argent gagné (le client le garde hors du compteur jusqu'à l'arrivée de l'icône dollar)
	return true, { before = before, pts = qd.pts, rewards = rewards, money = data.money - money0 }
end

function Quest.Start()
	local last = {}
	Remotes:WaitForChild("ClaimQuest").OnServerInvoke = function(player, id)
		local now = os.clock()
		if typeof(id) ~= "string" or (last[player] and now - last[player] < 0.25) then
			return false
		end
		last[player] = now
		local data = S.Data.Get(player)
		if not data then
			return false
		end
		return Quest.Claim(player, data, id)
	end
	game:GetService("Players").PlayerRemoving:Connect(function(p)
		last[p] = nil
	end)
end

return Quest
