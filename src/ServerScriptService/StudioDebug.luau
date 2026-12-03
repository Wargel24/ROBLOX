--[[
	StudioDebug : outils de test, chargés uniquement dans Studio (jamais en jeu publié).
	Usage (execute_luau côté Server) :
		game.ServerStorage.StudioDebug:Invoke(cmd, value)
	Commandes :
		money / research [n]             ajoute de la monnaie
		earn [n]                         gagne n comme en jeu (compte pour le seuil du prestige)
		skipTutorial                     termine le tutoriel
		tutorial n                       saute à l'étape n du tutoriel (0 à Config.TutorialDone)
		tour n                           étape n du parcours après le prestige 1 (0 à Config.Tour.done)
		gaming "n" ou "n:points"         installation de la zone gaming au niveau n (et points d'entraînement) → chance
		gamingBuy                        achète comme la pastille jaune de la zone gaming (Unlock, puis niveau suivant)
		boss (n | "beat:i" | "unbeat:i" | "goto:i")  compteur 🎮 = n, boss i battu / plus battu, devant l'anneau du boss i ; → état
		box "Basic"|"Rare"|"Epic"|"Legendary"
		state                            données du joueur en JSON
		reset                            données neuves (comme un nouveau joueur)
		floors n                         n étages en plus (niveau de renaissance, 0 à 20)
		teleport "<destination>"         déplace le personnage (toute destination de Museum.TeleportTarget : museum, dig,
		                                 shops, floor:n, lab, practice, drill:n, crates, prestige, gift, upgrades, boss:n)
		region n                         débloque les mondes 1 à n et creuse dans le monde n
		drill (n)                        débloque (la 1re) ou monte d'un niveau la foreuse n° n (comme son pupitre)
		drillLevel (n)                   met toutes les foreuses du joueur au niveau n (1 à 10)
		drillOdds ("n" ou "n:i")         tire 20 000 caisses de la foreuse i (1 par défaut) au niveau n (chance du joueur) → % obtenus
		readyDrills                      les foreuses sortent leur caisse tout de suite
		selftest                         vérifie les invariants serveur (fouille comprise), renvoie un rapport
		digTest                          joue des fouilles sans joueur dans chaque monde → PASS/FAIL + coups par fouille
		giftTest                         coups de pouce du début (Config.StartGifts) : 4e caisse ≥ Rare, caisse Epic du
		                                 monde 2 → PASS/FAIL (avec FreshSave : ouvre des caisses dans la partie)
		selftestBroken                   vérifie que selftest détecte des défauts injectés exprès
		saveTest                         rejoue les pannes de sauvegarde sur un faux DataStore (lecture ratée,
		                                 verrou d'un autre serveur, verrou perdu…) → PASS/FAIL
		readyBoxes                       termine le minuteur de toutes les box déposées
		item "<id>"                      donne un objet (comme s'il sortait d'une box)
		magnet (n | false)               aimant payé en dollars au niveau n (1 à 5 ; false = 0)
		giantMagnet (false)              donne (retire) l'aimant géant sans gamepass
		product "<id>"                   donne un produit du Store sans Robux (money1h, luck5, fastCrates, income2, openCrates)
		bank [n]                         ajoute n dollars à ramasser sur chaque trésor posé
		offline [n]                      n secondes « hors ligne » : argent posé sur les trésors + fenêtre Welcome back
		                                 (0 = la ferme)
		offlineX2                        comme un achat du x2 : argent hors ligne ramassé d'un coup et doublé
		receiptX2                        rejoue l'achat du x2 hors ligne par ProcessReceipt, sans Robux
		receiptTest                      achat Robux pendant une panne de sauvegarde (faux DataStore) : pas confirmé,
		                                 donné une fois, confirmé ensuite ; 20 reçus max → PASS/FAIL (avec FreshSave)
		pass "<id>"                      gamepass du Store sans Robux (giantMagnet, goldShovel, vipWorker ; "-id" = retirer)
		friends (n)                      n amis simulés sur le serveur (sans valeur = vrai calcul)
		tokens (n | "tick")              n tokens en plus (10 par défaut) ; "tick" = le prochain token tombe tout de suite
		daily (n)                        récompense quotidienne du jour n prête (1..7) ; sans valeur = jour suivant prêt
		quests (n | "done" | "reset")    n ⭐ en plus ; quêtes à compteur finies ; semaine neuve
		effects                          effets calculés (JSON) + multiplicateur d'argent et revenu par seconde
		stats [n]                        n derniers événements d'analytics (Roblox ne les garde pas dans Studio)
		playlog [n]                      journal de test en cours (PlaylogService) : n dernières photos et événements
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
	for _, field in { "money", "research", "prestige", "workers", "pity", "likes" } do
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
	check(type(data.drills) == "table", "drills absent")
	for key, d in type(data.drills) == "table" and data.drills or {} do
		local i = tonumber(key)
		check(i ~= nil and i >= 1 and i <= Config.Drills.count and i == math.floor(i), "foreuse inconnue : " .. tostring(key))
		check(type(d) == "table" and isNumber(d.level) and d.level >= 1 and d.level <= Config.Drills.maxLevel and d.level == math.floor(d.level),
			"niveau de foreuse invalide : " .. tostring(key))
		check(type(d) == "table" and isNumber(d.at), "minuteur de foreuse invalide : " .. tostring(key))
		local stock = type(d) == "table" and d.crates
		check(stock == nil or (type(stock) == "table" and #stock <= Config.Drills.stock), "pile de foreuse invalide : " .. tostring(key))
		for _, b in type(stock) == "table" and stock or {} do
			check(type(b) == "table" and Config.Boxes[b.k] ~= nil and Config.Regions[b.r] ~= nil, "caisse de foreuse invalide : " .. tostring(key))
		end
	end

	count() -- compteur 🎮 et boss battus (Config.Bosses)
	check(type(data.gaming) == "table" and isNumber(data.gaming.power) and data.gaming.power >= 0, "compteur 🎮 invalide")
	for key, v in type(data.gaming) == "table" and type(data.gaming.beaten) == "table" and data.gaming.beaten or {} do
		check(type(key) == "string" and Config.Bosses[tonumber(key) or 0] ~= nil and v == true, "boss battu invalide : " .. tostring(key))
	end
	do -- bonus des boss = Config.BossBonus des boss battus
		local e = S.Progression.GetEffects(data)
		local bb = Config.BossBonus(type(data.gaming) == "table" and data.gaming.beaten or nil)
		check(e.bossVisitors == bb.visitors and e.bossWorker == bb.worker, "bonus des boss mal appliqués")
		check(math.abs((1 + e.drillLuck) - (1 + e.luck) * bb.drillLuck) < 1e-9, "chance des foreuses mal calculée")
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
		local maxLevel = Config.ItemMaxLevel(id, data.prestige) -- (monte de 1 par prestige, 2026-12-03)
		check(isNumber(owned.level) and owned.level >= 1 and owned.level <= maxLevel, "niveau hors limites pour " .. tostring(id))
		if isNumber(owned.level) and owned.level < maxLevel then
			local c = owned.copies or 0
			check(isNumber(c) and c >= 0 and c < Config.LevelNeed(owned.level), "doubles hors limites pour " .. tostring(id))
		end
	end
	for k, v in data.worldMaxed or {} do
		check(Config.Regions[tonumber(k) or 0] ~= nil and (v == true or (isNumber(v) and v >= Config.MaxLevel)),
			"palier ⭐ de l'Index invalide : " .. tostring(k) .. " = " .. tostring(v))
	end

	count()
	local seen, cells = {}, {}
	-- (plusieurs exemplaires d'un même objet en inventaire : seulement au niveau max, BoxService.Grant 2026-12-03 ;
	-- jamais deux fois au musée, décision de l'auteur 2026-12-03)
	local function maxed(id)
		local a = data.artifacts[id]
		return a ~= nil and (a.level or 1) >= Config.ItemMaxLevel(id, data.prestige)
	end
	for uid, p in data.placed do
		check(type(p) == "table" and data.artifacts[p.id] ~= nil, "objet posé non possédé : " .. tostring(uid))
		if type(p) == "table" then
			check(not seen[p.id], "objet posé deux fois : " .. tostring(p.id))
			seen[p.id] = true
			check(Config.TreasureSlotIndex(p.f, p.x, p.z) ~= nil, "objet posé hors des places fixes : " .. tostring(uid))
			check(isNumber(p.f) and p.f >= 0 and p.f <= data.prestige, "objet posé sur un étage verrouillé : " .. tostring(uid))
			check(p.r == 0 or p.r == 1 or p.r == 2 or p.r == 3, "rotation invalide : " .. tostring(uid))
			local cell = ("%s:%s:%s"):format(tostring(p.f), tostring(p.x), tostring(p.z))
			check(not cells[cell], "deux objets sur la même case : " .. cell)
			cells[cell] = true
			check(tonumber(uid) ~= nil and tonumber(uid) < data.nextUid, "identifiant d'objet posé invalide : " .. tostring(uid))
			check(p.bank == nil or (isNumber(p.bank) and p.bank >= 0), "argent empilé invalide : " .. tostring(uid))
		end
	end
	local inInv = {}
	for _, id in data.inventory do
		check(data.artifacts[id] ~= nil, "objet en inventaire non possédé : " .. tostring(id))
		check(not seen[id] or maxed(id), "objet pas au max à la fois posé et en inventaire : " .. tostring(id))
		-- (au max : le doublon de l'inventaire d'un objet posé se vend, Museum.Place refuse de le poser)
		check(not inInv[id] or maxed(id), "objet pas au max deux fois en inventaire : " .. tostring(id))
		inInv[id] = true
		check(not (data.artifacts[id] and data.artifacts[id].out), "objet vendu encore en inventaire : " .. tostring(id))
	end
	for id, owned in data.artifacts do
		check(not (owned.out and seen[id]), "objet vendu encore posé : " .. tostring(id))
	end
	for key, v in data.crates or {} do
		local k, r = Config.ParseBoxKey(key)
		check(v == true and Config.Boxes[k] ~= nil and Config.Regions[r] ~= nil, "caisse connue invalide : " .. tostring(key))
	end
	for key, n in data.crateBuys or {} do
		check(type(key) == "string" and isNumber(n) and n >= 0 and n % 1 == 0, "achats de caisse invalides : " .. tostring(key))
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
		check((Config.DepositSlotIndex(d.x, d.z) or 99) <= Config.Deposit.max + S.Progression.GetEffects(data).depositSlots,
			"box déposée sur un emplacement fermé : " .. tostring(uid))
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
		if node then
			check(Config.NodeReqsMet(node, function(r)
				return data.nodes[r] ~= nil
			end), ("point acquis sans le point d'avant : %s (manque %s)"):format(id, table.concat(node.requires, " ou ")))
		end
	end

	count()
	check(isNumber(data.tutorial) and data.tutorial >= 0 and data.tutorial <= Config.TutorialDone, "étape de tutoriel invalide : " .. tostring(data.tutorial))
	check(isNumber(data.tour) and data.tour >= 0 and data.tour <= Config.Tour.done and data.tour == math.floor(data.tour), "étape du parcours après prestige invalide : " .. tostring(data.tour))

	count()
	local plot = S.Museum.GetPlot(player)
	check(plot ~= nil, "aucun terrain attribué")
	check(plot == nil or plot:GetAttribute("OwnerUserId") == player.UserId, "le terrain n'appartient pas au joueur")

	return fails, checks
end

-- Faux DataStore pour saveTest : UpdateAsync seulement, pannes à la demande
local function fakeStore()
	local fake = { values = {}, failNext = 0, failMsg = "502: API Services rejected request with error. HTTP 500", writes = 0 }
	local function copy(v)
		return v == nil and nil or HttpService:JSONDecode(HttpService:JSONEncode(v))
	end
	function fake:UpdateAsync(key, fn)
		if self.failNext > 0 then
			self.failNext -= 1
			error(self.failMsg, 0) -- niveau 0 : message brut, comme une vraie erreur Roblox (sans le nom du script)
		end
		local new = fn(copy(self.values[key]))
		if new ~= nil then
			self.values[key] = copy(new)
			self.writes += 1
		end
		return new
	end
	return fake
end

-- Scénarios de panne de la sauvegarde. Ne touche pas aux vrais joueurs (faux joueurs, faux DataStore).
local function saveTest(S)
	local results = {}
	local function check(cond, label)
		table.insert(results, (cond and "✓ " or "✗ ") .. label)
		return cond
	end
	local timing = S.Data.Timing
	local saved = table.clone(timing)
	timing.retryWait, timing.lockWait, timing.lockWaits = 0, 0, 2
	local fake = fakeStore()
	local previous = S.Data.SwapStoreForTest(fake)
	local ok, err = pcall(function()
		local p1 = { UserId = -101, Name = "SaveTest1" }
		-- 1. Aller-retour normal
		local d = S.Data.Load(p1)
		check(d ~= nil and d.money == 0, "nouveau joueur : partie neuve")
		d.money = 123
		S.Data.Save(p1)
		local v = fake.values["p_-101"]
		check(v and v.money == 123, "sauvegarde écrite")
		check(v and type(v._lock) == "table" and v._lock.job == game.JobId, "verrou posé par ce serveur")
		S.Data.Release(p1)
		check(fake.values["p_-101"]._lock == nil, "départ : verrou rendu")
		d = S.Data.Load(p1)
		check(d ~= nil and d.money == 123 and d._lock == nil, "relecture : argent retrouvé, pas de verrou dans la partie")
		S.Data.Release(p1)

		-- 2. Lecture impossible : pas de partie, rien d'écrit
		local writes = fake.writes
		fake.failNext = 99
		d = S.Data.Load(p1)
		fake.failNext = 0
		check(d == nil, "3 lectures ratées : Load renvoie nil (le joueur sera expulsé)")
		check(fake.writes == writes and fake.values["p_-101"].money == 123, "lecture ratée : vraie sauvegarde intacte")
		S.Data.Save(p1)
		check(fake.writes == writes, "lecture ratée : aucune sauvegarde ensuite")
		check(S.Data.SwapStoreForTest(fake) == fake, "panne « API Services » en ligne : DataStore toujours actif")

		-- 3. Panne passagère puis succès
		fake.failNext = 2
		d = S.Data.Load(p1)
		check(d ~= nil and d.money == 123, "2 échecs puis succès : partie chargée")
		S.Data.Release(p1)

		-- 4. Partie encore tenue par un autre serveur (changement de serveur) : on attend puis on la reprend
		local p2 = { UserId = -102, Name = "SaveTest2" }
		fake.values["p_-102"] = { money = 5, version = 3, _lock = { job = "autre-serveur", t = os.time() } }
		d = S.Data.Load(p2)
		check(d ~= nil and d.money == 5, "verrou d'un autre serveur : partie reprise après attente")
		check(fake.values["p_-102"]._lock.job == game.JobId, "verrou repris par ce serveur")

		-- 5. Un autre serveur a pris la partie : on n'écrase plus rien
		fake.values["p_-102"]._lock = { job = "autre-serveur", t = os.time() }
		fake.values["p_-102"].money = 999
		d.money = 1
		S.Data.Save(p2)
		check(fake.values["p_-102"].money == 999, "verrou perdu : la partie de l'autre serveur n'est pas écrasée")
		S.Data.Release(p2)
		check(fake.values["p_-102"].money == 999, "verrou perdu : départ sans écriture")

		-- 6. Verrou périmé (serveur planté) : repris tout de suite
		local p3 = { UserId = -103, Name = "SaveTest3" }
		fake.values["p_-103"] = { money = 7, version = 3, _lock = { job = "planté", t = os.time() - 1000 } }
		writes = fake.writes
		d = S.Data.Load(p3)
		check(d ~= nil and d.money == 7 and fake.writes == writes + 1, "verrou périmé : repris en une écriture")
		S.Data.Release(p3)

		-- 7. Nouveau joueur : verrou posé dès l'arrivée (un 2e serveur ne lance pas sa propre partie neuve)
		local p4 = { UserId = -104, Name = "SaveTest4" }
		d = S.Data.Load(p4)
		local v4 = fake.values["p_-104"]
		check(d ~= nil and d.money == 0 and v4 ~= nil and type(v4._lock) == "table" and v4._lock.job == game.JobId and v4.money == nil,
			"nouveau joueur : verrou posé tout de suite, partie neuve")
		-- 8. Save dit si c'est vraiment écrit (les achats Robux en dépendent)
		fake.failNext = 1
		check(S.Data.Save(p4) == false, "panne d'écriture : Save renvoie false")
		check(S.Data.Save(p4) == true and fake.values["p_-104"].money == 0, "écriture réussie : Save renvoie true")
		fake.values["p_-104"]._lock = { job = "autre-serveur", t = os.time() }
		check(S.Data.Save(p4) == false, "partie reprise par un autre serveur : Save renvoie false")
		S.Data.Release(p4)

		-- 9. Verrou d'arrivée d'un nouveau joueur tenu par un autre serveur : on attend, on le reprend, partie neuve
		local p5 = { UserId = -105, Name = "SaveTest5" }
		fake.values["p_-105"] = { _lock = { job = "autre-serveur", t = os.time() } }
		d = S.Data.Load(p5)
		check(d ~= nil and d.money == 0 and fake.values["p_-105"]._lock.job == game.JobId,
			"verrou d'arrivée d'un autre serveur : repris, partie neuve")
		S.Data.Release(p5)

		-- 10. Niveau max par prestige (2026-12-03) : ancienne partie (⭐ = true) au prestige 1, trésors du monde 1 au
		-- niveau 3 → palier ⭐ 3, ils peuvent monter au niveau 4 (0 double sur 4) ; au prestige 0, un niveau 5 redescend à 3
		local p6 = { UserId = -106, Name = "SaveTest6" }
		local w1 = Config.ArtifactsByRegion[1].all
		local arts = {}
		for _, id in w1 do
			arts[id] = { level = 3, sold = 0 }
		end
		fake.values["p_-106"] = { money = 1, version = 3, prestige = 1, floors = 1, artifacts = arts, collections = { ["1"] = true }, worldMaxed = { ["1"] = true } }
		d = S.Data.Load(p6)
		local a1 = d and d.artifacts[w1[1]]
		check(d ~= nil and d.worldMaxed["1"] == 3 and a1 and a1.level == 3 and a1.copies == 0,
			"ancienne partie au prestige 1 : palier ⭐ 3, trésor niveau 3 → vers le niveau 4 (0 double)")
		-- Bonus de l'Index (règle de l'auteur 2026-12-03) : tous trouvés = +10 % ; tous au max DU MOMENT = +45 % en tout
		local wb = d and Config.WorldBonus(Config.RunCollections(d.artifacts), d.worldMaxed, 1, d.prestige)
		check(wb ~= nil and math.abs(wb - 1.10) < 1e-6, "Index au prestige 1, monde 1 au niveau 3 (max 4) : +10 % seulement")
		-- +10 % à regagner à chaque prestige (2026-12-03) : monde complété avant (collections) mais rien trouvé cette partie
		local partial = { [w1[1]] = { level = 1 } }
		check(Config.RunCollections({})["1"] == nil and Config.RunCollections(partial)["1"] == nil
			and Config.RunCollections(arts)["1"] == true
			and Config.WorldBonus(Config.RunCollections({}), { ["1"] = 4 }, 1, 2) == 1,
			"Index : +10 % seulement si tous les trésors du monde sont trouvés dans la partie en cours")
		check(math.abs(Config.WorldBonus({ ["1"] = true }, { ["1"] = 4 }, 1, 1) - 1.45) < 1e-6
			and math.abs(Config.WorldBonus({ ["1"] = true }, { ["1"] = 4 }, 1, 2) - 1.10) < 1e-6
			and math.abs(Config.WorldBonus({ ["1"] = true }, { ["1"] = 3 }, 1, 0) - 1.45) < 1e-6,
			"Index : +45 % au max du moment (Lv 4 au P1, Lv 3 au P0), +10 % sous le max (Lv 4 au P2)")
		S.Data.Release(p6)
		local p7 = { UserId = -107, Name = "SaveTest7" }
		fake.values["p_-107"] = { money = 1, version = 3, prestige = 0, artifacts = { [w1[1]] = { level = 5, sold = 0 } } }
		d = S.Data.Load(p7)
		a1 = d and d.artifacts[w1[1]]
		check(a1 and a1.level == 3 and a1.copies == nil, "prestige 0 : niveau 5 ramené au max 3")
		S.Data.Release(p7)

		-- 11. Arbre v9 (2026-12-03) : partie v7 avec Treasure Nose II, Better Pity I, Quick Unboxing IV et Double Find III
		-- → retirés et remboursés à leur prix (2 + 2 + 2 + 1 + 2 + 2 + 2 + 2 = 15 🧪) ; les autres points restent
		local p8 = { UserId = -108, Name = "SaveTest8" }
		local base = { shovel_1 = 1, shovel_2 = 1, hint_1 = 1, hint_2 = 1, hint_3 = 1, lucky = 1, luck_1 = 1, luck_2 = 1, luck_3 = 1,
			luck_4 = 1, luck_5 = 1, shovel_3 = 1, shovel_4 = 1, shovel_5 = 1, boxes = 1 }
		local n7 = table.clone(base)
		for _, id in { "nose_1", "nose_2", "pity_1", "quick_1", "quick_2", "quick_3", "quick_4", "double_1", "double_2", "double_3" } do
			n7[id] = 1
		end
		fake.values["p_-108"] = { money = 1, version = 7, research = 5, nodes = n7 }
		d = S.Data.Load(p8)
		check(d ~= nil and d.version == 10 and d.research == 20 and d.nodes.nose_1 == nil and d.nodes.pity_1 == nil
			and d.nodes.quick_4 == nil and d.nodes.double_3 == nil and d.nodes.double_2 == 1 and d.nodes.luck_5 == 1 and d.nodes.boxes == 1,
			"arbre v9 depuis v7 : Nose, Pity, Quick et Double Find III retirés et remboursés (5 + 15 = 20 🧪), " .. tostring(d and d.research))
		S.Data.Release(p8)
		-- 12. Partie v8 : crowd_4 et money_5 retirés (2 + 2) ; crowd2_1 n'est plus relié au Camp (il tenait par
		-- crowd_4) → retiré et remboursé au prix du jour (2) : 5 + 6 = 11 🧪
		local p9 = { UserId = -109, Name = "SaveTest9" }
		local n8 = table.clone(base)
		for _, id in { "crowd_1", "crowd_2", "crowd_3", "crowd_4", "crowd2_1", "money_1", "money_2", "money_3", "money_4", "money_5" } do
			n8[id] = 1
		end
		fake.values["p_-109"] = { money = 1, version = 8, research = 5, nodes = n8 }
		d = S.Data.Load(p9)
		check(d ~= nil and d.version == 10 and d.research == 11 and d.nodes.crowd_4 == nil and d.nodes.money_5 == nil
			and d.nodes.crowd2_1 == nil and d.nodes.crowd_3 == 1 and d.nodes.money_4 == 1,
			"arbre v9 depuis v8 : coins retirés, Big Crowds IV (crowd2_1) détaché remboursé (5 + 6 = 11 🧪), " .. tostring(d and d.research))
		S.Data.Release(p9)
		-- 13. Arbre v10 (2026-12-03) : partie v9 avec Lucky Strike I-III → crit_1 devient « crit », crit_2 et crit_3
		-- retirés et remboursés (2 + 2) : 5 + 4 = 9 🧪
		local p10 = { UserId = -110, Name = "SaveTest10" }
		local n9 = table.clone(base)
		for _, id in { "crit_1", "crit_2", "crit_3" } do
			n9[id] = 1
		end
		fake.values["p_-110"] = { money = 1, version = 9, research = 5, nodes = n9 }
		d = S.Data.Load(p10)
		check(d ~= nil and d.version == 10 and d.research == 9 and d.nodes.crit == 1 and d.nodes.crit_1 == nil
			and d.nodes.crit_2 == nil and d.nodes.crit_3 == nil and d.nodes.shovel_5 == 1,
			"arbre v10 depuis v9 : Lucky Strike réduit à une bulle (crit), II-III remboursés (5 + 4 = 9 🧪), " .. tostring(d and d.research))
		S.Data.Release(p10)
	end)
	S.Data.SwapStoreForTest(previous)
	for k, v in saved do
		timing[k] = v
	end
	if not ok then
		table.insert(results, "✗ erreur : " .. tostring(err))
	end
	local failed = 0
	for _, line in results do
		if line:sub(1, 3) == "✗" then
			failed += 1
		end
	end
	return (failed == 0 and "PASS" or "FAIL") .. (" — %d vérifications, %d échec(s)\n  "):format(#results, failed) .. table.concat(results, "\n  ")
end

-- Fouille « par éclats » : joue des fouilles entières sans joueur (coups au hasard sur des grains pas encore
-- ouverts) dans chaque monde, avec une pioche faible et forte, avec et sans Lucky Strike, et vérifie les
-- invariants : éclat dans la zone, couches cassées ≤ couches, compte des grains ouverts juste, toute caisse
-- finit par sortir et une caisse sortie est entièrement ouverte. Renvoie aussi le nombre moyen de coups.
local function digTest(S)
	local fails, lines = {}, {}
	local function check(cond, label)
		if not cond and #fails < 20 then
			table.insert(fails, label)
		end
	end
	local data = { stats = { digs = 10, crates = 0, rareGift = true } }
	local cases = { { 0, 0, 0 }, { 6, 0, 0 }, { 0, 0.3, 0 }, { 1, 0, 4 } } -- { bonus de dégâts, Lucky Strike, Power Dig }
	for _, region in Config.Regions do
		local senses = 0 -- Treasure Sense III dans ce monde : des caisses doivent briller, et rien d'autre
		for _, case in cases do
			local tutorial = region.id == 1 and case[1] == 0 and case[2] == 0 and case[3] == 0
			local total, runs, tiny = 0, tutorial and 2 or 4, 0
			for run = 1, runs do
				local e = { damage = case[1], crit = case[2], luck = 0, hints = 3, powerDig = case[3] }
				local s = S.Dig.NewSession(data, e, region, tutorial and run == 1)
				s.test = true
				local sensedBox = {} -- caisses déjà signalées par Treasure Sense dans cette fouille
				local where = ("monde %d dégâts +%g crit %g power %d"):format(region.id, case[1], case[2], case[3])
				local hits = 0
				while not s.done and hits < 5000 do
					local cand = {}
					for g, n in s.gn do
						if s.gr[g] < n then
							table.insert(cand, g)
						end
					end
					if #cand == 0 then
						break
					end
					local before = table.clone(s.gr)
					local upd = S.Dig.Hit(nil, s, cand[math.random(1, #cand)], false)
					hits += 1
					check(upd ~= nil, where .. " : coup sur un grain fermé sans effet")
					if upd then
						-- Power Dig (2026-12-03) : coups minuscules comptés ; à Power Dig IV tout grain fermé de l'éclat
						-- perd au moins une couche
						local moved = 0
						for y = upd.y0, upd.y1 do
							for x = upd.x0, upd.x1 do
								local j = (y - 1) * s.W + x
								if s.gn[j] and before[j] < s.gn[j] then
									if s.gr[j] > before[j] then
										moved += 1
									else
										check(case[3] < 4, where .. " : Power Dig IV a laissé un grain de l'éclat intact")
									end
								end
							end
						end
						if moved <= 3 then
							tiny += 1
						end
						check(upd.x0 >= 1 and upd.y0 >= 1 and upd.x1 <= s.W and upd.y1 <= s.H and upd.x0 <= upd.x1 and upd.y0 <= upd.y1, where .. " : éclat hors zone")
						for _, sn in upd.sense or {} do
							senses += 1
							check(not s.tutorial, where .. " : lueur pendant le tutoriel")
							-- (2026-12-02) un seul bloc par caisse, jamais la rareté ni la taille, une fois par caisse
							check(#sn.cells == 1 and sn.kind == nil, where .. " : lueur qui trahit la caisse (plus d'un bloc ou rareté)")
							local k = s.occupied[sn.cells[1]]
							check(k ~= nil and table.find(s.boxes[k].cells, sn.cells[1]) ~= nil, where .. " : lueur hors d'une caisse")
							check(k == nil or not sensedBox[k], where .. " : caisse signalée deux fois")
							if k then
								sensedBox[k] = true
							end
						end
					end
				end
				check(s.done, where .. " : fouille jamais finie (" .. hits .. " coups)")
				local openCount = {}
				for g, n in s.gn do
					check(s.gr[g] >= 0 and s.gr[g] <= n, where .. " : couches cassées hors limites")
					if s.gr[g] == n then
						openCount[s.gb[g]] = (openCount[s.gb[g]] or 0) + 1
					end
				end
				for bi in s.cells do
					check((openCount[bi] or 0) == s.blockOpen[bi], where .. " : compte des grains ouverts faux (bloc " .. bi .. ")")
				end
				for _, b in s.boxes do
					check(b.found, where .. " : caisse " .. b.kind .. " pas sortie")
					for _, bi in b.cells do
						check(s.blockOpen[bi] == s.G * s.G, where .. " : caisse sortie pas entièrement ouverte")
					end
				end
				total += hits
			end
			table.insert(lines, ("monde %d, dégâts +%g, crit %g, Power Dig %d%s : %.0f coups par fouille, %.0f %% de coups de 3 grains ou moins"):format(region.id, case[1], case[2], case[3], tutorial and " (tutoriel inclus)" or "", total / runs, 100 * tiny / math.max(1, total)))
		end
		check(senses > 0, ("monde %d : Treasure Sense n'a fait briller aucune caisse"):format(region.id))
	end
	return fails, lines
end

return function(S)
	local debug = Instance.new("BindableFunction")
	debug.Name = "StudioDebug"
	debug.OnInvoke = function(cmd, value)
		if cmd == "saveTest" then
			return saveTest(S)
		elseif cmd == "digTest" then
			local fails, lines = digTest(S)
			return (#fails == 0 and "PASS" or "FAIL") .. "\n  " .. table.concat(fails, "\n  ") .. "\n  " .. table.concat(lines, "\n  ")
		elseif cmd == "selftest" then
			local lines, total, failed = {}, 0, 0
			local digFails = digTest(S)
			total += 1
			failed += #digFails
			for _, f in digFails do
				table.insert(lines, "  ✗ fouille : " .. f)
			end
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
			broken.nodes = { inconnu = 1, shovel_1 = 99, power_3 = 1 }
			broken.deposits = { ["7"] = { k = "Basic", r = 1, x = 5, z = 0, at = 0 } }
			broken.runEarned = -1
			broken.upgrades = { ticket = 1.5, hack = 3 }
			broken.drills = { ["9"] = { level = 1, at = 0 }, ["2"] = { level = 99, at = 0 } }
			local fails = checkPlayer(S, player, broken)
			-- money, objet non possédé, hors grille, clé numérique, type box, région box, tutoriel, nœud inconnu,
			-- niveau de nœud, point sans le point d'avant, box déposée hors zone, runEarned, niveau d'amélioration,
			-- amélioration inconnue, foreuse inconnue, niveau de foreuse
			local expected = 16
			return (#fails >= expected and "PASS" or "FAIL") .. (" — %d défaut(s) détecté(s) sur %d injectés\n  "):format(#fails, expected) .. table.concat(fails, "\n  ")
		end

		local player = Players:GetPlayers()[1]
		local data = player and S.Data.Get(player)
		if not data then
			return "pas de joueur"
		end
		if cmd == "giftTest" then
			-- Coups de pouce du début (Config.StartGifts) sur la partie du joueur (à lancer avec FreshSave) :
			-- 4e caisse ouverte ≥ Rare, caisse Epic dans la 2e fouille du monde 2, son ouverture = l'Epic du monde 2
			local G = Config.StartGifts
			local fails, lines = {}, {}
			local saved = { opened = data.stats.opened, epic = data.stats.epicGift, digs = data.stats.regionDigs, tutorial = data.tutorial }
			data.tutorial = math.max(data.tutorial, Config.TutorialDone)
			local function openOne(kind, region, opened)
				data.stats.opened = opened
				local uid = "gt" .. data.nextUid
				data.nextUid += 1
				data.deposits[uid] = { k = kind, r = region, x = 0, z = 0, at = 0 }
				return S.Box.OpenDeposit(player, uid)
			end
			local low4, low3 = 0, 0
			for _ = 1, 40 do
				local r4 = openOne("Basic", 1, G.rareOpen - 1)
				if not r4 or Config.Rarity[r4.rarity].rank < Config.Rarity.Rare.rank then
					low4 += 1
				end
				local r3 = openOne("Basic", 1, G.rareOpen - 2)
				if r3 and Config.Rarity[r3.rarity].rank < Config.Rarity.Rare.rank then
					low3 += 1
				end
			end
			table.insert(lines, ("4e caisse : %d/40 sous Rare (attendu 0) ; 3e caisse : %d/40 sous Rare (attendu > 0)"):format(low4, low3))
			if low4 > 0 then
				table.insert(fails, "la 4e caisse a donné moins qu'un Rare")
			end
			if low3 == 0 then
				table.insert(fails, "la 3e caisse donne toujours un Rare : la règle ne vise pas que la 4e")
			end
			-- Caisse Epic offerte : dans la fouille n° epicDig du monde, pas avant, plus après sa sortie
			local region = Config.Regions[G.epicRegion]
			local e = S.Progression.GetEffects(data)
			local counts = {}
			for _, case in { { G.epicDig - 2, nil }, { G.epicDig - 1, nil }, { G.epicDig + 3, nil }, { G.epicDig - 1, "done" } } do
				data.stats.regionDigs = { [tostring(region.id)] = case[1] }
				data.stats.epicGift = case[2]
				local n = 0
				for _ = 1, 30 do
					local s = S.Dig.NewSession(data, e, region, false)
					for _, b in s.boxes do
						if b.epic and b.kind == "Epic" then
							n += 1
							break
						end
					end
				end
				table.insert(counts, n)
			end
			table.insert(lines, ("caisse Epic offerte sur 30 fouilles : 1re fouille %d, 2e %d, 5e (pas encore sortie) %d, déjà sortie %d"):format(counts[1], counts[2], counts[3], counts[4]))
			if counts[1] ~= 0 or counts[2] ~= 30 or counts[3] ~= 30 or counts[4] ~= 0 then
				table.insert(fails, "caisse Epic offerte : attendu 0 / 30 / 30 / 0")
			end
			data.stats.epicGift = "found"
			local res = openOne("Epic", G.epicRegion, 10)
			local epics = Config.ArtifactsByRegion[G.epicRegion].Epic
			table.insert(lines, ("ouverture de la caisse offerte : %s (%s), epicGift = %s"):format(res and res.id or "?", res and res.rarity or "?", tostring(data.stats.epicGift)))
			if not res or not table.find(epics, res.id) or data.stats.epicGift ~= "done" then
				table.insert(fails, "la caisse Epic offerte n'a pas donné l'Epic du monde " .. G.epicRegion)
			end
			data.stats.opened, data.stats.epicGift, data.stats.regionDigs, data.tutorial = saved.opened, saved.epic, saved.digs, saved.tutorial
			S.Progression.MarkDirty(player)
			return (#fails == 0 and "PASS" or "FAIL") .. "\n  " .. table.concat(fails, "\n  ") .. "\n  " .. table.concat(lines, "\n  ")
		elseif cmd == "money" then
			data.money += value or 1000
		elseif cmd == "earn" then
			S.Progression.Earn(data, value or 1000) -- comme un gain en jeu : compte pour le prestige
		elseif cmd == "research" then
			data.research += value or 10
		elseif cmd == "tokens" then
			-- tokens (Config.Tokens) : n en plus ; "tick" = finit l'attente du prochain token
			if value == "tick" then
				data.tokenTime = Config.Tokens.every
			else
				data.tokens = (data.tokens or 0) + (value or 10)
			end
		elseif cmd == "daily" then
			-- récompense quotidienne : le jour n (ou le suivant) devient prêt à réclamer
			local n = #Config.Daily.rewards
			data.daily.last = os.time() - Config.Daily.cooldownHours * 3600 - 1
			if tonumber(value) then
				data.daily.streak = math.clamp(math.floor(tonumber(value)), 1, n) - 1
			end
		elseif cmd == "boss" then
			-- boss de l'arène : n = compteur 🎮 mis à n ; "beat:i" = boss i battu ; "unbeat:i" = plus battu ;
			-- "goto:i" = devant l'anneau du boss i ; sans valeur = état (compteur, battus, bonus)
			local s = tostring(value or "")
			local verb, arg = s:match("^(%a+):(%d+)$")
			local i = tonumber(arg)
			if tonumber(s) then
				data.gaming.power = math.max(0, tonumber(s))
			elseif verb == "beat" and Config.Bosses[i] then
				S.Boss.Beat(player, data, i)
			elseif verb == "unbeat" and Config.Bosses[i] then
				data.gaming.beaten[tostring(i)] = nil
			elseif verb == "goto" and Config.Bosses[i] then
				local ring = workspace.Map.Arena["Boss" .. i].Ring
				local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if hrp then
					local out = (Vector3.zero - ring.Position) * Vector3.new(1, 0, 1)
					local p = ring.Position + out.Unit * (Config.Boss.ringRadius + 4) + Vector3.new(0, 3.2, 0)
					hrp.CFrame = CFrame.lookAt(p, ring.Position + Vector3.new(0, 3.2, 0))
				end
			end
			S.Progression.MarkDirty(player)
			local e = S.Progression.GetEffects(data)
			return HttpService:JSONEncode({ power = data.gaming.power, beaten = data.gaming.beaten, visitors = e.bossVisitors,
				luck = e.bossLuck or 1, drillLuck = (1 + e.drillLuck) / (1 + e.luck), worker = e.bossWorker })
		elseif cmd == "quests" then
			-- quêtes de la semaine : "done" = toutes les quêtes à compteur finies ; "reset" = semaine neuve ; n = ⭐ en plus
			if value == "reset" then
				data.quests = nil
				data.questWorlds = nil
				data.questMaxed = nil
			elseif value == "done" then
				local st = S.Quest.State(data)
				for _, q in st.list do
					if q.id ~= "world" then
						S.Quest.Add(data, q.id, q.goal)
					end
				end
			else
				S.Quest.Ensure(data).pts += tonumber(value) or 0
			end
		elseif cmd == "skipTutorial" then
			data.tutorial = Config.TutorialDone
		elseif cmd == "tutorial" then
			data.tutorial = math.clamp(math.floor(tonumber(value) or 0), 0, Config.TutorialDone) -- saute à une étape
		elseif cmd == "gaming" then
			-- installation de la zone gaming au niveau n (1 à Config.SetupMax(), garde-fou) ; "n:points" fixe aussi les points
			local lv, pts = tostring(value or "1"):match("^(%d+):?(%d*)$")
			data.practice.setup = math.clamp(tonumber(lv) or 1, 1, Config.SetupMax(data.prestige))
			data.practice.tier = Config.SetupTier(data.practice.setup)
			data.practice.sv = 3
			if pts and pts ~= "" then
				data.practice.points = tonumber(pts)
			end
			local e = S.Progression.GetEffects(data)
			S.Progression.MarkDirty(player)
			return ("setup %d, points %d, chance d'entraînement +%.1f %%"):format(data.practice.setup, data.practice.points, e.practiceLuck * 100)
		elseif cmd == "gamingBuy" then
			-- même chemin que l'invite « Unlock » / « Upgrade » de la pastille jaune (les invites ne s'affichent pas
			-- quand Studio n'a pas le focus clavier)
			return tostring(S.Practice.Upgrade(player, S.Museum.GetPlot(player)))
		elseif cmd == "tour" then
			data.tour = math.clamp(math.floor(tonumber(value) or 0), 0, Config.Tour.done) -- étape du parcours après prestige
		elseif cmd == "box" then
			if not BOX_KINDS[value or "Basic"] then
				return "type de box inconnu : " .. tostring(value)
			end
			table.insert(data.boxes, { k = value or "Basic", r = data.currentRegion })
			S.Progression.HotbarAdd(data, "b:" .. Config.BoxKey(value or "Basic", data.currentRegion))
		elseif cmd == "drill" then
			-- débloque / améliore la foreuse n° value (comme le bouton du panneau)
			return tostring(S.Drill.Buy(player, tonumber(value)))
		elseif cmd == "drillOdds" then
			-- value = "niveau" ou "niveau:foreuse" (foreuse 1 par défaut)
			local lv, di = string.match(tostring(value or "1"), "^(%d+):?(%d*)$")
			local level = math.clamp(math.floor(tonumber(lv) or 1), 1, Config.Drills.maxLevel)
			local drillN = math.clamp(tonumber(di) or 1, 1, Config.Drills.count)
			local luck = S.Progression.GetEffects(data).drillLuck
			local w = Config.ApplyLuck(Config.DrillWeights(level, drillN), luck)
			local got, n = {}, 20000
			for _ = 1, n do
				local k = S.Box.WeightedPick(w)
				got[k] = (got[k] or 0) + 1
			end
			local out = {}
			for _, o in Config.DrillOdds(level, luck, drillN) do
				table.insert(out, ("%s %.1f%% (attendu %.1f%%)"):format(o[1], (got[o[1]] or 0) / n * 100, o[2]))
			end
			local ws = Config.DrillWorlds(drillN)
			return ("foreuse %d (mondes %d-%d) LV %d, chance %+.0f%% : "):format(drillN, ws[1], ws[#ws], level, luck * 100) .. table.concat(out, " · ")
		elseif cmd == "drillLevel" then
			-- met toutes les foreuses du joueur au niveau value (1 à Config.Drills.maxLevel)
			S.Drill.Ensure(data)
			for _, d in data.drills do
				d.level = math.clamp(math.floor(tonumber(value) or 1), 1, Config.Drills.maxLevel)
			end
		elseif cmd == "readyDrills" then
			for _, d in data.drills do
				d.at = os.time()
			end
			S.Drill.Tick(player, data)
		elseif cmd == "readyBoxes" then
			for _, d in data.deposits do
				d.at = os.time()
			end
		elseif cmd == "item" then
			if not Config.ArtifactsById[value] then
				return "objet inconnu : " .. tostring(value)
			end
			local res = S.Box.Grant(player, data, value)
			S.Progression.MarkDirty(player)
			return res and HttpService:JSONEncode(res) or nil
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
		elseif cmd == "region" then
			-- Débloque les mondes 1 à n et creuse dans le monde n (pour voir chaque zone de fouille)
			local n = tonumber(value)
			if not n or not Config.Regions[n] then
				return "monde inconnu : " .. tostring(value)
			end
			data.regions = {}
			for i = 1, n do
				table.insert(data.regions, i)
			end
			data.currentRegion = n
		elseif cmd == "magnet" then
			-- niveau 0 à 5 (true = 1, false = 0)
			local lv = value == false and 0 or (tonumber(value) or 1)
			data.magnet = math.clamp(math.floor(lv), 0, #Config.Collect.magnet)
		elseif cmd == "giantMagnet" then
			S.Collect.SetGiant(player, value ~= false)
		elseif cmd == "bank" then
			-- ajoute n dollars à ramasser sur chaque trésor posé
			for _, p in data.placed do
				p.bank = (p.bank or 0) + (tonumber(value) or 100)
			end
		elseif cmd == "offline" then
			-- n secondes « hors ligne » : argent posé sur les trésors + fenêtre « Welcome back! » (0 = la ferme)
			local n = tonumber(value) or 3600
			if n > 0 then
				S.Progression.AddOffline(data, n)
			else
				S.Progression.CloseOffline(data, false)
			end
		elseif cmd == "offlineX2" then
			-- comme un achat du x2 (produit Robux) : argent hors ligne ramassé d'un coup et doublé
			S.Progression.CloseOffline(data, true)
		elseif cmd == "stats" then
			-- derniers événements envoyés à l'AnalyticsService (Roblox ne les garde pas dans Studio)
			local n = tonumber(value) or 30
			local log = S.Stats.Log
			return table.concat(log, string.char(10), math.max(1, #log - n + 1), #log)
		elseif cmd == "playlog" then
			-- journal de test en cours (PlaylogService) : n dernières photos (20 s) et événements
			return S.PlayLog.Dump(player, value)
		elseif cmd == "effects" then
			-- effets calculés (arbre, canapé, gamepasses, amis) + multiplicateur d'argent et revenu par seconde
			local e = S.Progression.GetEffects(data)
			e.incomeMultiplier = S.Progression.IncomeMultiplier(data)
			e.incomePerSecond = S.Progression.IncomePerSecond(data)
			return game:GetService("HttpService"):JSONEncode(e)
		elseif cmd == "pass" then
			-- value = "income2" / "goldShovel" / "vipWorker" (préfixe « - » = retirer)
			local off = type(value) == "string" and value:sub(1, 1) == "-"
			local id = off and value:sub(2) or value
			if not S.Pass or not Config.StoreById[id] then
				return "pass inconnu : " .. tostring(value)
			end
			S.Pass.SetPass(player, id, not off)
		elseif cmd == "product" then
			-- comme un achat Robux d'un produit du Store (money1h / luck5 / fastCrates / income2 / openCrates), sans Robux
			local item = Config.StoreById[value]
			if not item or item.kind ~= "product" then
				return "produit inconnu : " .. tostring(value)
			end
			S.Pass.GrantProduct(player, data, item)
		elseif cmd == "friends" then
			S.Pass.SetFriends(player, tonumber(value)) -- nil = vrai calcul
		elseif cmd == "receiptX2" then
			-- rejoue l'achat du x2 hors ligne (produit fictif n° 1), sans Robux
			local saved = Config.Offline.doubleProductId
			Config.Offline.doubleProductId = 1
			local ok, res = pcall(S.Progression.HandleReceipt, { PlayerId = player.UserId, ProductId = 1, PurchaseId = "test-" .. os.clock() })
			Config.Offline.doubleProductId = saved
			return ok and tostring(res) or ("erreur : " .. tostring(res))
		elseif cmd == "receiptTest" then
			-- Achat Robux (x2 hors ligne, produit fictif n° 1) pendant une panne de sauvegarde (faux DataStore) : pas
			-- confirmé à Roblox, bonus donné une seule fois, confirmé quand la sauvegarde revient ; 20 reçus max, le plus
			-- vieux part. Touche l'argent de la partie : avec FreshSave.
			local fake = fakeStore()
			local previous = S.Data.SwapStoreForTest(fake)
			local savedId = Config.Offline.doubleProductId
			Config.Offline.doubleProductId = 1
			local out = {}
			local function check(cond, label)
				table.insert(out, (cond and "✓ " or "✗ ") .. label)
			end
			local PPD = Enum.ProductPurchaseDecision
			local okT, errT = pcall(function()
				local function buy(pid)
					return S.Progression.HandleReceipt({ PlayerId = player.UserId, ProductId = 1, PurchaseId = pid })
				end
				data.offlineGain = nil
				data.offlineLast = 1000
				local m0 = data.money
				local pid = "receipt-test-" .. os.clock()
				fake.failNext = 99
				check(buy(pid) == PPD.NotProcessedYet, "sauvegarde en panne : achat pas confirmé")
				local m1 = data.money
				check(m1 > m0, ("bonus donné (+%s)"):format(Config.Format(m1 - m0)))
				fake.failNext = 0
				check(buy(pid) == PPD.PurchaseGranted, "sauvegarde revenue : achat confirmé")
				check(data.money == m1, "achat redemandé : bonus pas donné deux fois")
				data.receipts = {}
				for i = 1, 20 do
					data.receipts["old" .. i] = i
				end
				data.receipts.legacy = true -- (ancien reçu sans heure : le plus vieux)
				check(buy("receipt-new-" .. os.clock()) == PPD.PurchaseGranted, "21e achat confirmé")
				local count = 0
				for _ in data.receipts do
					count += 1
				end
				check(count == 20 and data.receipts.legacy == nil and data.receipts.old1 == nil and data.receipts.old20 ~= nil,
					("20 reçus gardés, les plus vieux partis (%d)"):format(count))
			end)
			Config.Offline.doubleProductId = savedId
			S.Data.SwapStoreForTest(previous)
			if not okT then
				table.insert(out, "✗ erreur : " .. tostring(errT))
			end
			local pass = not table.concat(out, "\n"):find("✗")
			return (pass and "PASS\n" or "FAIL\n") .. table.concat(out, "\n")
		elseif cmd == "teleport" then
			local cf = S.Museum.TeleportTarget(player, value)
			local char = player.Character
			if not cf or not char then
				return "destination ou personnage introuvable : " .. tostring(value)
			end
			S.Museum.MoveCharacter(char, cf + Vector3.new(0, 4, 0))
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
