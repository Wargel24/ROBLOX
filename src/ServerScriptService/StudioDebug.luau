--[[
	StudioDebug : outils de test, chargés uniquement dans Studio (jamais en jeu publié).
	Usage (execute_luau côté Server) :
		game.ServerStorage.StudioDebug:Invoke(cmd, value)
	Commandes :
		money / research / permits [n]   ajoute de la monnaie
		skipTutorial                     termine le tutoriel
		box "Basic"|"Rare"|"Epic"|"Legendary"
		state                            données du joueur en JSON
		reset                            données neuves (comme un nouveau joueur)
		teleport "museum"|"dig"|"shops"  déplace le personnage
		selftest                         vérifie les invariants serveur, renvoie un rapport
		selftestBroken                   vérifie que selftest détecte des défauts injectés exprès
]]
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local BOX_KINDS = { Basic = true, Rare = true, Epic = true, Legendary = true }

-- Une table est un tableau si ses clés sont exactement 1..n
local function isArray(t)
	local n = 0
	for _ in t do
		n += 1
	end
	for i = 1, n do
		if t[i] == nil then
			return false
		end
	end
	return true
end

-- Toute clé de dictionnaire doit être du texte (règle DataStore du projet)
local function findNonStringKeys(t, path, out)
	if isArray(t) then
		for i, v in t do
			if type(v) == "table" then
				findNonStringKeys(v, path .. "[" .. i .. "]", out)
			end
		end
		return
	end
	for k, v in t do
		if type(k) ~= "string" then
			table.insert(out, path .. " a une clé " .. type(k) .. " : " .. tostring(k))
		end
		if type(v) == "table" then
			findNonStringKeys(v, path .. "." .. tostring(k), out)
		end
	end
end

local function isNumber(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function teleportTarget(S, player, where)
	local plot = S.Museum.GetPlot(player)
	if where == "museum" then
		return plot and plot:FindFirstChild("SpawnPoint") and plot.SpawnPoint.CFrame
	elseif where == "dig" then
		-- v1 : carré de fouille devant le musée (deviendra la zone centrale en phase 3)
		local patch = plot and plot:FindFirstChild("DigPatch")
		return patch and patch.CFrame * CFrame.new(0, 0, -8)
	elseif where == "shops" then
		-- v1 : place centrale (les stands arrivent en phase 3)
		local spawn = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("HubSpawn")
		return spawn and spawn.CFrame
	end
	return nil
end

-- Vérifie les invariants des données d'un joueur. Renvoie la liste des échecs.
-- `override` : données à vérifier à la place des vraies (test du selftest lui-même).
local function checkPlayer(S, player, override)
	local data = override or S.Data.Get(player)
	local fails = {}
	local function check(ok, msg)
		if not ok then
			table.insert(fails, msg)
		end
	end
	if not data then
		return { "aucune donnée chargée" }, 1
	end
	local checks = 0
	local function count()
		checks += 1
	end

	count()
	for _, field in { "money", "research", "permits", "prestige", "workers", "pity" } do
		check(isNumber(data[field]) and data[field] >= 0, field .. " invalide : " .. tostring(data[field]))
	end

	count()
	local keyFails = {}
	findNonStringKeys(data, "data", keyFails)
	for _, f in keyFails do
		check(false, f)
	end

	count()
	check(pcall(HttpService.JSONEncode, HttpService, data), "données non sérialisables en JSON (DataStore refuserait)")

	count()
	for id, owned in data.artifacts do
		check(Config.ArtifactsById[id] ~= nil, "artefact inconnu possédé : " .. tostring(id))
		check(isNumber(owned.level) and owned.level >= 1 and owned.level <= Config.MaxLevel, "niveau hors limites pour " .. tostring(id))
	end

	count()
	local seen = {}
	for key, id in data.displayed do
		local idx = tonumber(key)
		check(idx ~= nil and idx >= 1 and idx <= data.pedestals, "socle exposé hors limites : " .. tostring(key))
		check(data.artifacts[id] ~= nil, "objet exposé non possédé : " .. tostring(id))
		check(not seen[id], "objet exposé deux fois : " .. tostring(id))
		seen[id] = true
	end
	for _, id in data.inventory do
		check(data.artifacts[id] ~= nil, "objet en inventaire non possédé : " .. tostring(id))
		check(not seen[id], "objet à la fois exposé et en inventaire : " .. tostring(id))
	end

	count()
	check(data.pedestals >= Config.Museum.startPedestals and data.pedestals <= Config.Museum.maxPedestals, "nombre de socles hors limites : " .. tostring(data.pedestals))

	count()
	for i, b in data.boxes do
		check(BOX_KINDS[b.k] == true, "box " .. i .. " de type inconnu : " .. tostring(b.k))
		check(Config.Regions[b.r] ~= nil, "box " .. i .. " de région inconnue : " .. tostring(b.r))
	end

	count()
	check(table.find(data.regions, 1) ~= nil, "région 1 absente")
	check(table.find(data.regions, data.currentRegion) ~= nil, "région courante non débloquée : " .. tostring(data.currentRegion))

	count()
	for id in data.nodes do
		check(Config.NodesById[id] ~= nil, "nœud inconnu : " .. tostring(id))
	end

	count()
	check(isNumber(data.tutorial) and data.tutorial >= 0 and data.tutorial <= 5, "étape de tutoriel invalide : " .. tostring(data.tutorial))

	count()
	local plot = S.Museum.GetPlot(player)
	check(plot ~= nil, "aucun terrain attribué")
	check(plot == nil or plot:GetAttribute("OwnerUserId") == player.UserId, "le terrain n'appartient pas au joueur")

	return fails, checks
end

return function(S)
	local debug = Instance.new("BindableFunction")
	debug.Name = "StudioDebug"
	debug.OnInvoke = function(cmd, value)
		if cmd == "selftest" then
			local lines, total, failed = {}, 0, 0
			for _, player in Players:GetPlayers() do
				local fails, checks = checkPlayer(S, player)
				total += checks
				failed += #fails
				for _, f in fails do
					table.insert(lines, "  ✗ " .. player.Name .. " : " .. f)
				end
			end
			local head = (failed == 0 and "PASS" or "FAIL") .. (" — %d groupes de vérifications, %d échec(s), %d joueur(s)"):format(total, failed, #Players:GetPlayers())
			return head .. (#lines > 0 and ("\n" .. table.concat(lines, "\n")) or "")
		elseif cmd == "selftestBroken" then
			-- Copie abîmée exprès : le selftest DOIT trouver chaque défaut (sinon il ne protège rien)
			local player = Players:GetPlayers()[1]
			local real = player and S.Data.Get(player)
			if not real then
				return "pas de joueur"
			end
			local broken = HttpService:JSONDecode(HttpService:JSONEncode(real))
			broken.money = -5
			broken.displayed = { ["1"] = "objet_fantome" }
			broken.collections = { [2] = true }
			broken.boxes = { { k = "Mega", r = 99 } }
			broken.tutorial = 42
			broken.nodes = { inconnu = true }
			local fails = checkPlayer(S, player, broken)
			local expected = 7 -- money, socle non possédé, clé numérique, type box, région box, tutoriel, nœud
			return (#fails >= expected and "PASS" or "FAIL") .. (" — %d défaut(s) détecté(s) sur %d injectés\n  "):format(#fails, expected) .. table.concat(fails, "\n  ")
		end

		local player = Players:GetPlayers()[1]
		local data = player and S.Data.Get(player)
		if not data then
			return "pas de joueur"
		end
		if cmd == "money" then
			data.money += value or 1000
		elseif cmd == "research" then
			data.research += value or 10
		elseif cmd == "permits" then
			data.permits += value or 1
		elseif cmd == "skipTutorial" then
			data.tutorial = 5
		elseif cmd == "box" then
			if not BOX_KINDS[value or "Basic"] then
				return "type de box inconnu : " .. tostring(value)
			end
			table.insert(data.boxes, { k = value or "Basic", r = data.currentRegion })
		elseif cmd == "state" then
			return HttpService:JSONEncode(data)
		elseif cmd == "reset" then
			S.Data.Reset(player)
		elseif cmd == "teleport" then
			local cf = teleportTarget(S, player, value)
			local char = player.Character
			if not cf or not char then
				return "destination ou personnage introuvable : " .. tostring(value)
			end
			char:PivotTo(cf + Vector3.new(0, 4, 0))
			return "ok"
		else
			return "commande inconnue : " .. tostring(cmd)
		end
		S.Museum.Refresh(player)
		S.Progression.MarkDirty(player)
		return "ok"
	end
	debug.Parent = game:GetService("ServerStorage")
end
