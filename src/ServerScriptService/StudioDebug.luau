--[[
	StudioDebug : outils de test, chargés uniquement dans Studio (jamais en jeu publié).
	Usage (execute_luau côté Server) :
		game.ServerStorage.StudioDebug:Invoke(cmd, value)
	Commandes :
		money / research / permits [n]   ajoute de la monnaie
		earn [n]                         gagne n comme en jeu (compte pour le seuil du prestige)
		skipTutorial                     termine le tutoriel
		box "Basic"|"Rare"|"Epic"|"Legendary"
		state                            données du joueur en JSON
		reset                            données neuves (comme un nouveau joueur)
		floors n                         n étages en plus (niveau de renaissance, 0 à 20)
		teleport "museum"|"dig"|"shops"  déplace le personnage
		selftest                         vérifie les invariants serveur, renvoie un rapport
		selftestBroken                   vérifie que selftest détecte des défauts injectés exprès
		readyBoxes                       termine le minuteur de toutes les box déposées
		item "<id>"                      donne un objet (comme s'il sortait d'une box)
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
	for _, field in { "money", "research", "permits", "prestige", "workers", "pity", "likes" } do
		check(isNumber(data[field]) and data[field] >= 0, field .. " invalide : " .. tostring(data[field]))
	end
	for _, field in { "visitors", "earned" } do
		check(isNumber(data.stats[field]) and data.stats[field] >= 0, "stats." .. field .. " invalide : " .. tostring(data.stats[field]))
	end

	count()
	check(isNumber(data.runEarned) and data.runEarned >= 0, "runEarned invalide : " .. tostring(data.runEarned))
	check(type(data.upgrades) == "table", "upgrades absent")
	for id, level in type(data.upgrades) == "table" and data.upgrades or {} do
		check(Config.Upgrades[id] ~= nil, "amélioration inconnue : " .. tostring(id))
		check(isNumber(level) and level >= 0 and level <= Config.UpgradeMaxLevel and level == math.floor(level),
			"niveau d'amélioration invalide : " .. tostring(id) .. "=" .. tostring(level))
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
	local seen, cells = {}, {}
	for uid, p in data.placed do
		check(type(p) == "table" and data.artifacts[p.id] ~= nil, "objet posé non possédé : " .. tostring(uid))
		if type(p) == "table" then
			check(not seen[p.id], "objet posé deux fois : " .. tostring(p.id))
			seen[p.id] = true
			check(Config.PlaceCellOk(p.x, p.z), "objet posé hors grille / hors limites : " .. tostring(uid))
			check(isNumber(p.f) and p.f >= 0 and p.f <= data.prestige, "objet posé sur un étage verrouillé : " .. tostring(uid))
			check(p.r == 0 or p.r == 1 or p.r == 2 or p.r == 3, "rotation invalide : " .. tostring(uid))
			local cell = ("%s:%s:%s"):format(tostring(p.f), tostring(p.x), tostring(p.z))
			check(not cells[cell], "deux objets sur la même case : " .. cell)
			cells[cell] = true
			check(tonumber(uid) ~= nil and tonumber(uid) < data.nextUid, "identifiant d'objet posé invalide : " .. tostring(uid))
		end
	end
	for _, id in data.inventory do
		check(data.artifacts[id] ~= nil, "objet en inventaire non possédé : " .. tostring(id))
		check(not seen[id], "objet à la fois posé et en inventaire : " .. tostring(id))
	end

	count()
	for slot, ref in data.hotbar do
		local n = tonumber(slot)
		check(n ~= nil and n >= 1 and n <= Config.Hotbar.slots, "case de barre invalide : " .. tostring(slot))
		check(type(ref) == "string" and (ref:sub(1, 2) == "i:" or ref:sub(1, 2) == "b:"), "entrée de barre invalide : " .. tostring(ref))
	end

	count()
	local depCount, depCells = 0, {}
	for uid, d in data.deposits do
		depCount += 1
		check(BOX_KINDS[d.k] == true and Config.Regions[d.r] ~= nil, "box déposée invalide : " .. tostring(uid))
		check(Config.DepositCellOk(d.x, d.z), "box déposée hors zone : " .. tostring(uid))
		check(isNumber(d.at), "minuteur de box invalide : " .. tostring(uid))
		local cell = tostring(d.x) .. ":" .. tostring(d.z)
		check(not depCells[cell], "deux box au même endroit : " .. cell)
		depCells[cell] = true
	end
	check(depCount <= Config.Deposit.max + S.Progression.GetEffects(data).depositSlots, "trop de box déposées : " .. depCount)

	count()
	for i, b in data.boxes do
		check(BOX_KINDS[b.k] == true, "box " .. i .. " de type inconnu : " .. tostring(b.k))
		check(Config.Regions[b.r] ~= nil, "box " .. i .. " de région inconnue : " .. tostring(b.r))
	end

	count()
	check(table.find(data.regions, 1) ~= nil, "région 1 absente")
	check(table.find(data.regions, data.currentRegion) ~= nil, "région courante non débloquée : " .. tostring(data.currentRegion))

	count()
	for id, level in data.nodes do
		local node = Config.NodesById[id]
		check(node ~= nil, "nœud inconnu : " .. tostring(id))
		check(node == nil or (isNumber(level) and level >= 1 and level <= node.max), "niveau de nœud invalide : " .. tostring(id) .. " = " .. tostring(level))
		for _, r in node and node.requires or {} do
			check(data.nodes[r] ~= nil, ("point acquis sans le point d'avant : %s (manque %s)"):format(id, r))
		end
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
			broken.placed = { ["1"] = { id = "objet_fantome", f = 0, x = 3, z = 0, r = 0 } }
			broken.collections = { [2] = true }
			broken.boxes = { { k = "Mega", r = 99 } }
			broken.tutorial = 42
			broken.nodes = { inconnu = 1, shovel_1 = 99, golden_3 = 1 }
			broken.deposits = { ["7"] = { k = "Basic", r = 1, x = 5, z = 0, at = 0 } }
			broken.runEarned = -1
			broken.upgrades = { ticket = 1.5, hack = 3 }
			local fails = checkPlayer(S, player, broken)
			-- money, objet non possédé, hors grille, clé numérique, type box, région box, tutoriel, nœud inconnu,
			-- niveau de nœud, point sans le point d'avant, box déposée hors zone, runEarned, niveau d'amélioration,
			-- amélioration inconnue
			local expected = 14
			return (#fails >= expected and "PASS" or "FAIL") .. (" — %d défaut(s) détecté(s) sur %d injectés\n  "):format(#fails, expected) .. table.concat(fails, "\n  ")
		end

		local player = Players:GetPlayers()[1]
		local data = player and S.Data.Get(player)
		if not data then
			return "pas de joueur"
		end
		if cmd == "money" then
			data.money += value or 1000
		elseif cmd == "earn" then
			S.Progression.Earn(data, value or 1000) -- comme un gain en jeu : compte pour le prestige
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
			S.Progression.HotbarAdd(data, "b:" .. Config.BoxKey(value or "Basic", data.currentRegion))
		elseif cmd == "readyBoxes" then
			for _, d in data.deposits do
				d.at = os.time()
			end
		elseif cmd == "item" then
			if not Config.ArtifactsById[value] then
				return "objet inconnu : " .. tostring(value)
			end
			S.Box.Grant(player, data, value)
		elseif cmd == "state" then
			return HttpService:JSONEncode(data)
		elseif cmd == "reset" then
			S.Data.Reset(player)
		elseif cmd == "floors" then
			-- Nombre d'étages en plus (= niveau de renaissance), pour voir le bâtiment
			local n = tonumber(value)
			if not n or n < 0 or n > 20 or n ~= math.floor(n) then
				return "nombre d'étages invalide (0 à 20) : " .. tostring(value)
			end
			data.prestige = n
		elseif cmd == "teleport" then
			local cf = S.Museum.TeleportTarget(player, value)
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
