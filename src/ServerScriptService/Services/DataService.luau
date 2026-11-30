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
		version = 1,
		money = 0,
		research = 0,
		permits = 0,
		prestige = 0,
		artifacts = {}, -- [id] = { level, sold }
		inventory = {}, -- ids dans la salle d'accueil
		displayed = {}, -- ["1"] = id (clés texte pour le DataStore)
		pedestals = Config.Museum.startPedestals,
		nodes = {}, -- [id] = true
		regions = { 1 },
		currentRegion = 1,
		boxes = {}, -- { {k = kind, r = region} }
		pity = 0,
		workers = 0,
		tutorial = 0,
		collections = {}, -- ["1"] = true
		firstLegendary = false,
		daily = { last = 0, streak = 0 },
		lastOnline = os.time(),
		stats = { digs = 0, opened = 0 },
	}
end

local function reconcile(data, template)
	for k, v in template do
		if data[k] == nil then
			data[k] = v
		elseif type(v) == "table" and type(data[k]) == "table" and (k == "daily" or k == "stats") then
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
		data = reconcile(loaded, defaultData())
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
