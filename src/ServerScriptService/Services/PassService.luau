--[[
	PassService : bonus du joueur qui ne sont pas sauvegardés dans sa partie.
	- Gamepasses du Store (Config.Store, gamepassId > 0) : 2x Money, Golden Shovel, VIP Worker. Possession lue
	  à l'arrivée (UserOwnsGamePassAsync) et à l'achat (PromptGamePassPurchaseFinished).
	- Bonus amis (Config.Friends) : nombre d'amis Roblox présents sur le serveur.
	Résultat posé dans Progression.Extra[data] ; Progression.GetEffects en tire passIncome, shovelMult,
	vipWorker, crateSpeed, friendBonus (l'aimant géant, pass giantMagnet, est lu par CollectService).
	- Produits du Store (Config.Store kind "product", productId > 0) : GrantProduct, appelé par le ProcessReceipt
	  de ProgressionService (un reçu n'est payé qu'une fois). 1 Hour of Money, bonus à durée x5 Luck / Fast Crates /
	  2x Money (data.boosts.luck / crates / money = secondes restantes, décomptées ici seulement quand le joueur
	  est en jeu), Open All Crates.
	- Tokens (Config.Tokens, 2026-12-03) : `per` token toutes les `every` secondes de jeu (data.tokenTime), compté
	  ici ; ils se dépensent au stand Crate Shop (remote BuyCrate de ProgressionService).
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
				S.Progression.Notify(p, ("👥 Friend bonus +%d%%!"):format(math.round(math.min(n, Config.Friends.max) * Config.Friends.money * 100)), "big")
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
				if ok then
					friendPairs[key] = yes == true
				end -- (erreur de Roblox : rien de gardé, on redemande à la prochaine vérification)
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

-- Produit du Store correspondant à un id de developer product (nil si ce n'en est pas un)
function Pass.ProductById(productId)
	if type(productId) ~= "number" or productId <= 0 then
		return nil
	end
	for _, item in Config.Store do
		if item.kind == "product" and item.productId == productId then
			return item
		end
	end
	return nil
end

-- Donne l'effet d'un produit payé (le reçu est vérifié par l'appelant)
function Pass.GrantProduct(player, data, item)
	data.boosts = type(data.boosts) == "table" and data.boosts or { luck = 0, crates = 0, money = 0, skips = 0 }
	if item.id == "money1h" then
		-- revenu du musée (au moins le meilleur revenu de la partie : ranger ses trésors ne fait pas baisser l'achat)
		local inc = math.max(S.Progression.IncomePerSecond(data), tonumber(data.peakIncome) or 0)
		local amount = math.max(item.min, math.floor(inc * 3600 * item.hours))
		S.Progression.Earn(data, amount, "robux")
		S.Progression.Notify(player, ("💵 +$%s!"):format(Config.Format(amount)), "big")
	elseif item.boost then
		-- bonus à durée (x5 Luck, Fast Crates, 2x Money) : un rachat ajoute du temps
		local was = tonumber(data.boosts[item.boost]) or 0
		data.boosts[item.boost] = was + item.minutes * 60
		S.Progression.Notify(player, ("%s %s!"):format(item.emoji, item.name), "big")
		if item.boost == "crates" and was <= 0 then
			S.Box.SpeedUpWaiting(player, data, item.mult) -- les caisses qui attendent vont aussi plus vite
		end
		if S.Museum.GetPlot(player) then
			S.Museum.Refresh(player) -- « 🍀 +X% » au-dessus des caisses posées, « +$X/s » des trésors
		end
	elseif item.id == "openCrates" then
		local n = S.Box.FinishAll(player, data)
		if n == 0 then
			data.boosts.skips = (tonumber(data.boosts.skips) or 0) + 1 -- rien n'attendait : la prochaine caisse posée
		end
		S.Progression.Notify(player, "⚡ Crates ready!", "big")
	end
	S.Stats.Event(player, "StoreProduct", item.price, { item.id })
	S.Progression.MarkDirty(player)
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
		local beat = 0
		while true do
			task.wait(2)
			beat += 1
			for _, p in Players:GetPlayers() do
				apply(p)
			end
			-- toutes les 30 s : les paires d'amis pas encore connues (vérification ratée) sont redemandées
			if beat % 15 == 0 then
				for _, p in Players:GetPlayers() do
					task.spawn(checkFriends, p)
				end
			end
		end
	end)
	-- Bonus achetés (data.boosts : luck, crates, money) : le temps ne file que quand le joueur est en jeu
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(1)
			local now = os.clock()
			local dt = now - last
			last = now
			for _, p in Players:GetPlayers() do
				local data = S.Data.Get(p)
				-- Tokens : un toutes les Config.Tokens.every secondes de jeu
				if data then
					data.tokenTime = (tonumber(data.tokenTime) or 0) + dt
					local every = Config.Tokens.every
					if data.tokenTime >= every then
						local n = data.tokenTime // every
						data.tokenTime -= n * every
						data.tokens = (tonumber(data.tokens) or 0) + n * Config.Tokens.per
						S.Progression.MarkDirty(p)
					end
				end
				-- Chance du jour (récompense quotidienne, heures réelles) : fin → effets recalculés
				local dly = data and type(data.daily) == "table" and data.daily
				if dly and dly.luckUntil and os.time() >= (tonumber(dly.luckUntil) or 0) then
					dly.luckUntil, dly.luckMult = nil, nil
					S.Progression.MarkDirty(p)
				end
				local b = data and type(data.boosts) == "table" and data.boosts
				for _, k in { "luck", "crates", "money", "qLuck", "qMoney" } do
					local left = b and tonumber(b[k]) or 0
					if left > 0 then
						b[k] = math.max(0, left - dt)
						if b[k] <= 0 then
							S.Progression.MarkDirty(p)
							if S.Museum.GetPlot(p) then
								S.Museum.Refresh(p)
							end
						end
					end
				end
			end
		end
	end)
end

return Pass
