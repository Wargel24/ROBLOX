--[[
	DataService : sauvegarde DataStore, autosave toutes les 60 s et à la déconnexion.
]]
local DataStoreService = game:GetService("DataStoreService")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"))

local Data = {}
local profiles = {}
local store = nil

local STORE_NAME = "FouillesMusee_v2"

local function defaultData()
	return {
		version = 3,
		money = 0,
		research = 0,
		permits = 0,
		prestige = 0,
		artifacts = {}, -- [id] = { level, sold }
		inventory = {}, -- ids des objets possédés pas encore posés
		placed = {}, -- ["<uid>"] = { id, f (étage), x, z, r (quart de tour 0..3) } : objets posés au sol
		hotbar = {}, -- ["1".."5"] = "i:<id>" (objet) ou "b:<type>" (box)
		deposits = {}, -- ["<uid>"] = { k, r (région), x, z, at (heure d'ouverture, os.time) } : box posées à l'arrière
		nextUid = 1,
		nodes = {}, -- [id] = niveau
		regions = { 1 },
		currentRegion = 1,
		boxes = {}, -- { {k = kind, r = region} }
		pity = 0,
		workers = 0,
		upgrades = { ticket = 0, flow = 0 }, -- niveaux du stand Upgrades (remis à zéro au prestige)
		runEarned = 0, -- argent gagné depuis le dernier prestige (seuil du prestige)
		tutorial = 0,
		collections = {}, -- ["1"] = true
		firstLegendary = false,
		daily = { last = 0, streak = 0 },
		lastOnline = os.time(),
		stats = { digs = 0, opened = 0, visitors = 0, earned = 0 }, -- visitors/earned : classements
		likes = 0, -- likes reçus par le musée (classement)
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
			for _, r in Config.NodesById[id].requires do
				if not nodes[r] then
					nodes[r] = 1
					changed = true
				end
			end
		end
	end
	data.nodes = nodes
	data.version = 3
end

-- Anciennes sauvegardes (v1 : socles, nœuds à un seul niveau) -> v2 -> v3
local function migrate(data)
	if (data.version or 1) >= 3 then
		return data
	end
	if data.version == 2 then
		migrateTree(data)
		return data
	end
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
	migrateTree(data)
	return data
end

local function reconcile(data, template)
	for k, v in template do
		if data[k] == nil then
			data[k] = v
		elseif type(v) == "table" and type(data[k]) == "table" and (k == "daily" or k == "stats" or k == "upgrades") then
			reconcile(data[k], v)
		end
	end
	return data
end

function Data.Init(_services)
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(STORE_NAME)
	end)
	if not ok then
		warn("[DataService] DataStore indisponible, la partie ne sera pas sauvegardée : " .. tostring(err))
		store = nil
	end
end

function Data.Load(player)
	local loaded = nil
	if store then
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return store:GetAsync("p_" .. player.UserId)
			end)
			if ok then
				loaded = result
				break
			end
			warn(("[DataService] Lecture échouée (%d/3) : %s"):format(attempt, tostring(result)))
			local msg = tostring(result)
			if msg:find("403") or msg:find("Studio") or msg:find("API") then
				warn("[DataService] Active 'Enable Studio Access to API Services' pour sauvegarder en test.")
				store = nil
				break
			end
			task.wait(1)
		end
	end
	local data
	if type(loaded) == "table" then
		data = reconcile(migrate(loaded), defaultData())
	else
		data = defaultData()
	end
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

function Data.Save(player)
	local data = profiles[player]
	if not data or not store then
		return
	end
	data.lastOnline = os.time()
	local ok, err = pcall(function()
		store:SetAsync("p_" .. player.UserId, data)
	end)
	if not ok then
		warn("[DataService] Échec de sauvegarde : " .. tostring(err))
	end
end

function Data.Release(player)
	Data.Save(player)
	profiles[player] = nil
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
		for player in profiles do
			task.spawn(Data.Save, player)
		end
		task.wait(3)
	end)
end

return Data
