--[[
	LeaderboardService : les 3 panneaux de classement de la place (Map.Leaderboards).
	- visitors : visiteurs accueillis depuis toujours (data.stats.visitors)
	- earned   : argent gagné depuis toujours (data.stats.earned)
	- likes    : likes reçus par le musée depuis toujours (data.likes)
	Jeu publié : OrderedDataStore (tous les joueurs du jeu), mis à jour toutes les 60 s.
	Studio / DataStore indisponible : classement des joueurs du serveur seulement.
	Dans tous les cas les joueurs présents sont fusionnés avec leurs valeurs en direct (toutes les 10 s).
]]
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local LB = {}
local S

local KINDS = {
	visitors = function(d)
		return d.stats.visitors or 0
	end,
	earned = function(d)
		return d.stats.earned or 0
	end,
	likes = function(d)
		return d.likes or 0
	end,
}
local FORMAT = {
	visitors = function(v)
		return Config.Format(v)
	end,
	earned = function(v)
		return "$" .. Config.Format(v)
	end,
	likes = function(v)
		return "❤️ " .. Config.Format(v)
	end,
}

-- L'argent dépasse vite la limite d'un OrderedDataStore (entiers < 2^63) : on y range log10 × 1e6
local ENCODE = {
	earned = function(v)
		return math.floor(math.log10(1 + math.max(0, v)) * 1e6)
	end,
}
local DECODE = {
	earned = function(v)
		return 10 ^ (v / 1e6) - 1
	end,
}
local STORE_VERSION = { earned = "v2" } -- v1 = valeurs brutes (ancienne économie)

local stores = {}
local stored = {} -- [kind] = { {userId, value} } dernier top lu dans le DataStore
local names = {}

function LB.Init(services)
	S = services
end

local function nameOf(userId)
	if names[userId] then
		return names[userId]
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		names[userId] = p.DisplayName
		return p.DisplayName
	end
	local ok, n = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	if not ok or type(n) ~= "string" then
		return "Player" -- (pas gardé : on redemandera au prochain affichage)
	end
	names[userId] = n
	return n
end

local function render(kind, entries)
	local map = workspace:FindFirstChild("Map")
	local boards = map and map:FindFirstChild("Leaderboards")
	local board = boards and boards:FindFirstChild(kind)
	local list = board and board:FindFirstChild("Board") and board.Board:FindFirstChildOfClass("SurfaceGui")
	list = list and list:FindFirstChild("List")
	if not list then
		return
	end
	for r = 1, 10 do
		local row = list:FindFirstChild("Row" .. r)
		local e = entries[r]
		if row then
			-- FindFirstChild : « row.Name » désignerait la propriété Name, pas l'étiquette
			row:FindFirstChild("Name").Text = e and nameOf(e.userId) or "---"
			row:FindFirstChild("Value").Text = e and FORMAT[kind](e.value) or ""
		end
	end
end

-- Top 10 : dernier top du DataStore + valeurs en direct des joueurs présents
local function refresh(kind)
	local best = {}
	for _, e in stored[kind] or {} do
		best[e.userId] = e.value
	end
	for _, p in Players:GetPlayers() do
		local d = S.Data.Get(p)
		if d then
			best[p.UserId] = math.max(best[p.UserId] or 0, math.floor(KINDS[kind](d)))
		end
	end
	local entries = {}
	for userId, value in best do
		table.insert(entries, { userId = userId, value = value })
	end
	table.sort(entries, function(a, b)
		return a.value > b.value
	end)
	render(kind, entries)
end

-- Studio n'écrit jamais dans les classements publics (FreshSave ou partie de test : ses scores remplaceraient les
-- vrais) ; il les lit seulement pour l'affichage.
local WRITE_SCORES = not RunService:IsStudio()

local function syncStores()
	for kind, store in stores do
		for _, p in Players:GetPlayers() do
			local d = WRITE_SCORES and S.Data.Get(p)
			if d then
				local v = KINDS[kind](d)
				pcall(store.SetAsync, store, tostring(p.UserId), ENCODE[kind] and ENCODE[kind](v) or math.floor(v))
			end
		end
		local ok, pages = pcall(store.GetSortedAsync, store, false, 10)
		if ok and pages then
			local list = {}
			for _, e in pages:GetCurrentPage() do
				table.insert(list, { userId = tonumber(e.key), value = DECODE[kind] and DECODE[kind](e.value) or e.value })
			end
			stored[kind] = list
		end
	end
end

function LB.Start()
	for kind in KINDS do
		local ok, store = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, "LB_" .. kind .. "_" .. (STORE_VERSION[kind] or "v1"))
		if ok then
			stores[kind] = store
		end
	end
	task.spawn(function()
		local tick = 0
		while true do
			task.wait(10)
			tick += 1
			if tick % 6 == 1 then
				syncStores()
			end
			for kind in KINDS do
				refresh(kind)
			end
		end
	end)
end

return LB
