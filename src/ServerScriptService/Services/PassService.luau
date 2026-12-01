--[[
	PassService : bonus du joueur qui ne sont pas sauvegardés dans sa partie.
	- Gamepasses du Store (Config.Store, gamepassId > 0) : 2x Money, Golden Shovel, VIP Worker. Possession lue
	  à l'arrivée (UserOwnsGamePassAsync) et à l'achat (PromptGamePassPurchaseFinished).
	- Bonus amis (Config.Friends) : nombre d'amis Roblox présents sur le serveur.
	Résultat posé dans Progression.Extra[data] ; Progression.GetEffects en tire passIncome, shovelMult,
	vipWorker, friendBonus.
]]
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local Pass = {}
local S
local owned = {} -- [player] = { [storeId] = true }
local friendCount = {} -- [player] = nombre d'amis sur le serveur
local friendPairs = {} -- ["<petit id>:<grand id>"] = true / false (cache de IsFriendsWith)
local override = {} -- [player] = n : Studio (StudioDebug "friends")

function Pass.Init(services)
	S = services
end

local function pairKey(a, b)
	local x, y = math.min(a.UserId, b.UserId), math.max(a.UserId, b.UserId)
	return x .. ":" .. y
end

-- Met à jour Progression.Extra[data] ; rafraîchit l'état et les étiquettes $/s si quelque chose a changé
local function apply(player)
	local data = S.Data.Get(player)
	if not data then
		return
	end
	local passes = owned[player] or {}
	local friends = override[player] or friendCount[player] or 0
	local old = S.Progression.Extra[data]
	local sig = friends .. "|" .. table.concat((function()
		local ids = {}
		for id in passes do
			table.insert(ids, id)
		end
		table.sort(ids)
		return ids
	end)(), ",")
	if old and old.sig == sig then
		return
	end
	S.Progression.Extra[data] = { passes = table.clone(passes), friends = friends, sig = sig }
	S.Progression.MarkDirty(player)
	if S.Museum.GetPlot(player) then
		S.Museum.Refresh(player) -- les « +$X/s » des trésors changent
	end
end

local function countFriends()
	local list = Players:GetPlayers()
	for _, p in list do
		local n = 0
		for _, q in list do
			if q ~= p and friendPairs[pairKey(p, q)] then
				n += 1
			end
		end
		if friendCount[p] ~= n then
			local before = friendCount[p] or 0
			friendCount[p] = n
			if n > before and S.Data.Get(p) then
				S.Progression.Notify(p, ("👥 Friend bonus +%d%%!"):format(math.min(n, Config.Friends.max) * Config.Friends.perFriend * 100), "big")
			end
		end
		apply(p)
	end
end

-- Un joueur arrive : on demande à Roblox s'il est ami avec chaque joueur présent (une fois par paire)
local function checkFriends(player)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local key = pairKey(player, other)
			if friendPairs[key] == nil then
				local ok, yes = pcall(player.IsFriendsWith, player, other.UserId)
				friendPairs[key] = ok and yes == true
			end
		end
	end
	countFriends()
end

local function checkPasses(player)
	for _, item in Config.Store do
		if (item.gamepassId or 0) > 0 then
			local ok, has = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, item.gamepassId)
			if ok and has then
				owned[player] = owned[player] or {}
				owned[player][item.id] = true
			end
		end
	end
	apply(player)
end

function Pass.Owns(player, id)
	return owned[player] ~= nil and owned[player][id] == true
end

-- État envoyé au client (Store : « Owned »)
function Pass.OwnedList(player)
	local out = {}
	for id in owned[player] or {} do
		out[id] = true
	end
	return out
end

-- Studio uniquement (StudioDebug) : donner / retirer un pass, forcer un nombre d'amis (nil = vrai calcul)
function Pass.SetPass(player, id, on)
	owned[player] = owned[player] or {}
	owned[player][id] = on and true or nil
	apply(player)
end
function Pass.SetFriends(player, n)
	override[player] = n
	apply(player)
end

function Pass.Start()
	local function added(player)
		task.spawn(checkPasses, player)
		task.spawn(checkFriends, player)
	end
	Players.PlayerAdded:Connect(added)
	for _, p in Players:GetPlayers() do
		added(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
		friendCount[player] = nil
		override[player] = nil
		for key in friendPairs do
			local a, b = key:match("^(%-?%d+):(%-?%d+)$")
			if tonumber(a) == player.UserId or tonumber(b) == player.UserId then
				friendPairs[key] = nil
			end
		end
		task.defer(countFriends)
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, bought)
		if not bought then
			return
		end
		for _, item in Config.Store do
			if (item.gamepassId or 0) > 0 and item.gamepassId == id then
				owned[player] = owned[player] or {}
				owned[player][item.id] = true
				S.Progression.Notify(player, ("%s %s ON!"):format(item.emoji, item.name), "big")
				apply(player)
			end
		end
	end)
	-- La partie se charge après l'arrivée (DataStore) : on repose les bonus quand elle est là
	task.spawn(function()
		while true do
			task.wait(2)
			for _, p in Players:GetPlayers() do
				apply(p)
			end
		end
	end)
end

return Pass
