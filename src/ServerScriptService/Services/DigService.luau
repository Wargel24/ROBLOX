--[[
	DigService : génère la grille côté serveur (le client ne sait jamais où sont les box),
	valide chaque coup de pioche, limite le nombre de coups par seconde, gère les ouvriers.

	Fouille « par éclats » (dessin de l'auteur 2026-12-01) : la zone est faite de blocs (la forme du monde,
	les caisses sont posées sur des blocs) et chaque bloc est coupé en grains (Config.Dig.grains par côté).
	Un coup casse un rectangle d'éclat dans la couche visible à l'endroit tapé : seuls les grains de cette
	couche-là perdent une couche, on voit donc la couche d'en dessous par le trou. Un grain dont toutes les
	couches sont cassées est « ouvert » : on voit ce qu'il y a dessous (caisse ou fond). Une caisse sort
	quand Config.Dig.revealShare de sa surface est ouverte.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Dig = {}
local S
local sessions = {}
local nextId = 0
local rng = Random.new()

function Dig.Init(services)
	S = services
end

function Dig.IsDigging(player)
	return sessions[player] ~= nil
end

-- Forme de la zone (Config.Regions[i].shape) → largeur, hauteur et liste des blocs (index = (y - 1) × w + x,
-- sur le rectangle qui l'entoure ; les vides n'ont pas de bloc)
local function shapeCells(shape)
	local h, w = #shape, 0
	for _, row in shape do
		w = math.max(w, #row)
	end
	local list = {}
	for y, row in shape do
		for x = 1, #row do
			if string.sub(row, x, x) == "#" then
				table.insert(list, (y - 1) * w + x)
			end
		end
	end
	return w, h, list
end

-- Pose une box sur des blocs libres de la forme ; essaie toutes les places possibles (dans un ordre au hasard)
local function placeBox(s, kind)
	local def = Config.Boxes[kind]
	local w, h = def.w, def.h
	if rng:NextNumber() < 0.5 then
		w, h = h, w
	end
	local spots = {}
	for y = 1, s.h - h + 1 do
		for x = 1, s.w - w + 1 do
			local list, ok = {}, true
			for dy = 0, h - 1 do
				for dx = 0, w - 1 do
					local idx = (y + dy - 1) * s.w + (x + dx)
					if not s.cells[idx] or s.occupied[idx] then
						ok = false
						break
					end
					table.insert(list, idx)
				end
				if not ok then
					break
				end
			end
			if ok then
				table.insert(spots, list)
			end
		end
	end
	if #spots == 0 then
		return false
	end
	local list = spots[rng:NextInteger(1, #spots)]
	table.insert(s.boxes, { kind = kind, cells = list, found = false })
	for _, idx in list do
		s.occupied[idx] = #s.boxes
	end
	return true
end

-- Coupe chaque bloc en grains. gn[g] = couches du grain (nil = pas de grain), gr[g] = couches cassées,
-- gb[g] = bloc du grain ; blockOpen[b] = grains ouverts du bloc.
local function buildGrains(s)
	local G = Config.Dig.grains
	s.G, s.W, s.H = G, s.w * G, s.h * G
	s.gn, s.gr, s.gb, s.blockOpen = {}, {}, {}, {}
	for bi, c in s.cells do
		local bx, by = (bi - 1) % s.w, (bi - 1) // s.w
		for dy = 1, G do
			for dx = 1, G do
				local g = (by * G + dy - 1) * s.W + bx * G + dx
				s.gn[g], s.gr[g], s.gb[g] = c.layers, 0, bi
			end
		end
		s.blockOpen[bi] = 0
	end
	-- Surface d'un éclat (en grains) : même quantité de travail que l'ancien coup « à PV »
	s.chunkArea = s.damage / s.layerHp * G * G
end

-- Ouvre tout un bloc (caisse dégagée, objet trouvé) ; ajoute les grains ouverts à `out`
local function openBlock(s, bi, out)
	local G = s.G
	local bx, by = (bi - 1) % s.w, (bi - 1) // s.w
	for dy = 1, G do
		for dx = 1, G do
			local g = (by * G + dy - 1) * s.W + bx * G + dx
			if s.gr[g] < s.gn[g] then
				s.gr[g] = s.gn[g]
				s.blockOpen[bi] += 1
				table.insert(out, g)
			end
		end
	end
end

local function boxOpenShare(s, box)
	local n = 0
	for _, bi in box.cells do
		n += s.blockOpen[bi]
	end
	return n / (#box.cells * s.G * s.G)
end

function Dig.End(player, s)
	if s.ended then
		return
	end
	s.ended = true
	if sessions[player] == s then
		sessions[player] = nil
	end
	local data = S.Data.Get(player)
	if not data or not player.Parent then
		return
	end
	local result = { boxes = {}, artifacts = {} }
	for _, b in s.boxes do
		if b.found then
			data.stats.crates += 1
			if b.gift then
				data.stats.rareGift = true -- la caisse Rare garantie est sortie
			end
			if b.epic and not data.stats.epicGift then
				data.stats.epicGift = "found" -- la caisse Epic offerte du monde 2 est sortie : elle donnera son objet Epic
			end
			table.insert(data.boxes, { k = b.kind, r = s.region })
			S.Progression.HotbarAdd(data, "b:" .. Config.BoxKey(b.kind, s.region))
			table.insert(result.boxes, b.kind)
		end
	end
	for _, id in s.found do
		table.insert(result.artifacts, S.Box.Grant(player, data, id))
	end
	data.stats.digs += 1
	if not s.tutorial then
		if type(data.stats.regionDigs) ~= "table" then
			data.stats.regionDigs = {}
		end
		local key = tostring(s.region)
		data.stats.regionDigs[key] = (tonumber(data.stats.regionDigs[key]) or 0) + 1
	end
	-- Tutoriel (même boucle que le jeu, Config.TutorialDone) : 0 creuser une box → 1 la poser derrière le musée →
	-- 2 l'ouvrir → 3 poser l'objet trouvé → 4 Research → 5 bulles des visiteurs → 6 cadeau DAYPASS → 7 1re foreuse
	-- → 8 re-creuser → 9 menu My Museum du totem, objectif Prestige 1 (remote TutorialMuseum) → 10 terminé
	if s.tutorial and data.tutorial == 0 and #result.boxes > 0 then
		data.tutorial = 1
	elseif data.tutorial == Config.TutorialRedig then
		data.tutorial = Config.TutorialMuseum -- 8 re-creuser → 9 gestion du musée (dernière étape)
	end
	if data.tour == Config.Tour.redig then
		data.tour = Config.Tour.done -- parcours après le prestige 1 : re-creuser, dernière étape
	end
	if not s.tutorial and #result.boxes == 0 and #result.artifacts == 0 and data.stats.digs <= 4 then
		S.Progression.Notify(player, "Tip: uncover a crate to keep it!")
	end
	S.Progression.MarkDirty(player)
	Remotes.DigEnded:FireClient(player, s.id, result)
end

-- Un coup de pioche sur le grain g. Renvoie la mise à jour envoyée au client (nil si rien n'a cassé) :
-- x0..x1, y0..y1 = rectangle de l'éclat (grains), l = couche cassée (les grains du rectangle qui en étaient
-- à cette couche en perdent une), k = coup chanceux (tout le rectangle s'ouvre), o = grains ouverts,
-- see = caisses aperçues pour la 1re fois, extracted = caisses sorties, artifact = objet trouvé,
-- sense = caisses qui se mettent à briller (Treasure Sense : { cells = { UN bloc } }, jamais la taille ni la rareté).
function Dig.Hit(player, s, g, byWorker)
	if s.ended then
		return nil
	end
	local W, H = s.W, s.H
	if g ~= g or g < 1 or g > W * H then
		return nil
	end
	local gx, gy = (g - 1) % W + 1, (g - 1) // W + 1

	-- Taille de l'éclat : un peu au hasard, plus ou moins large (rectangles du dessin de l'auteur)
	local crit = s.crit > 0 and not byWorker and rng:NextNumber() < s.crit
	-- Power Dig (Config.Dig.powerDig) : éclats moins petits et moins étirés, coups du joueur seulement
	local pd = Config.Dig.powerDig
	local power = byWorker and 0 or s.power
	local areaMin = power > 0 and pd.areaMin[power] or 0.8
	local area = s.chunkArea * (areaMin + (1.25 - areaMin) * rng:NextNumber())
	if byWorker then
		area /= s.shovelMult or 1 -- la pelle dorée ne compte que pour les coups du joueur
		area *= s.workerMult or 1 -- Strong Workers (arbre) : éclats des ouvriers plus grands
	end
	if crit then
		area = math.max(area * Config.Dig.critArea, s.G * s.G * 1.5)
	end
	local maxSide = Config.Dig.maxChunkSide
	local shape = power > 0 and pd.shape[power] or { 0.75, 1.3 }
	local cw = math.clamp(math.floor(math.sqrt(area) * (shape[1] + (shape[2] - shape[1]) * rng:NextNumber()) + 0.5), 1, maxSide)
	local ch = math.clamp(math.floor(area / cw + 0.5), 1, maxSide)
	local x0 = gx - cw // 2 + ((cw % 2 == 0) and rng:NextInteger(0, 1) or 0)
	local y0 = gy - ch // 2 + ((ch % 2 == 0) and rng:NextInteger(0, 1) or 0)
	local x1, y1 = math.min(W, x0 + cw - 1), math.min(H, y0 + ch - 1)
	x0, y0 = math.max(1, x0), math.max(1, y0)

	-- Couche visible à l'endroit tapé ; sur un trou déjà ouvert : la plus haute couche restante de l'éclat
	local L
	if s.gn[g] and s.gr[g] < s.gn[g] then
		L = s.gr[g]
	else
		for y = y0, y1 do
			for x = x0, x1 do
				local j = (y - 1) * W + x
				local nj = s.gn[j]
				if nj and s.gr[j] < nj and (not L or s.gr[j] < L) then
					L = s.gr[j]
				end
			end
		end
	end
	if not L then
		return nil
	end

	local opened, changed = {}, false
	local closed, others = 0, {} -- grains encore fermés de l'éclat ; ceux d'une autre couche que L
	local function breakOne(j, nj)
		s.gr[j] = crit and nj or s.gr[j] + 1
		changed = true
		if s.gr[j] >= nj then
			table.insert(opened, j)
			s.blockOpen[s.gb[j]] += 1
		end
	end
	local broken = 0
	for y = y0, y1 do
		for x = x0, x1 do
			local j = (y - 1) * W + x
			local nj = s.gn[j]
			if nj and s.gr[j] < nj then
				closed += 1
				if crit or s.gr[j] == L then
					breakOne(j, nj)
					broken += 1
				else
					table.insert(others, j)
				end
			end
		end
	end
	-- Power Dig : l'éclat casse au moins fill × ses grains fermés, en prenant aussi les grains des autres couches
	-- (les plus hauts d'abord). `f` = ces grains en plus, envoyés au client (il ne peut pas les deviner)
	local extra
	local need = power > 0 and math.ceil(pd.fill[power] * closed - 1e-9) or 0
	if broken < need and #others > 0 then
		table.sort(others, function(a, b)
			return s.gr[a] < s.gr[b]
		end)
		extra = {}
		for i = 1, math.min(need - broken, #others) do
			local j = others[i]
			breakOne(j, s.gn[j])
			table.insert(extra, j)
		end
	end
	if not changed then
		return nil
	end
	local upd = { x0 = x0, y0 = y0, x1 = x1, y1 = y1, l = L, o = opened, f = extra }
	if crit then
		upd.k = true
	end
	if byWorker then
		upd.w = true
	end

	-- Caisse aperçue à travers un trou : le client la dessine sous les couches (elle se voit par les trous)
	for _, j in opened do
		local bi = s.occupied[s.gb[j]]
		local box = bi and s.boxes[bi]
		if box and not box.seen then
			box.seen = true
			upd.see = upd.see or {}
			table.insert(upd.see, { kind = box.kind, cells = box.cells })
		end
	end
	-- Treasure Sense (refait le 2026-12-02, demande de l'auteur : « 1 seul carré par crate, qu'importe la taille, pour ne
	-- pas dire si c'est une Legendary ou une normale ») : une caisse se signale par UN seul carré (le 1er de ses blocs
	-- repéré), une seule fois, toujours de la même couleur. Le message n'envoie que ce bloc : rien ne trahit la taille
	-- ni la rareté. Niveaux : I = quand le coup laisse 1 couche au-dessus d'un bloc de la caisse ; II = aussi quand on
	-- creuse juste à côté (un bloc autour) ; III = dès 2 couches au-dessus (1 couche plus tôt, choix de l'auteur).
	-- Une caisse déjà aperçue par un trou ne se signale plus.
	if s.sense > 0 then
		local left = s.sense >= 3 and 2 or 1 -- couches restantes au-dessus qui suffisent
		local pad = s.sense >= 2 and s.G or 0 -- II : un bloc autour de l'éclat
		local near = {}
		for y = math.max(1, y0 - pad), math.min(H, y1 + pad) do
			for x = math.max(1, x0 - pad), math.min(W, x1 + pad) do
				local j = (y - 1) * W + x
				local nj = s.gn[j]
				if nj and s.gr[j] < nj and nj - s.gr[j] <= left then
					local bi = s.gb[j]
					if not near[bi] then
						near[bi] = true
						local k = s.occupied[bi]
						local box = k and s.boxes[k]
						if box and not box.found and not box.seen and not box.sensed then
							box.sensed = true
							upd.sense = upd.sense or {}
							table.insert(upd.sense, { cells = { bi } })
						end
					end
				end
			end
		end
	end
	-- Caisse assez dégagée : elle sort (le reste de sa surface s'ouvre)
	for _, box in s.boxes do
		if box.seen and not box.found and boxOpenShare(s, box) >= Config.Dig.revealShare - 1e-6 then
			box.found = true
			for _, bi in box.cells do
				openBlock(s, bi, opened)
			end
			upd.extracted = upd.extracted or {}
			table.insert(upd.extracted, { kind = box.kind, cells = box.cells })
		end
	end
	-- Objet enterré seul (Config.Dig.looseArtifactChance)
	for bi, id in s.loose do
		if not s.looseFound[bi] and s.blockOpen[bi] >= Config.Dig.revealShare * s.G * s.G - 1e-6 then
			s.looseFound[bi] = true
			openBlock(s, bi, opened)
			table.insert(s.found, id)
			upd.artifact, upd.ab = id, bi
		end
	end

	local done = true
	for _, b in s.boxes do
		if not b.found then
			done = false
			break
		end
	end
	for bi in s.loose do
		if not s.looseFound[bi] then
			done = false
		end
	end
	if s.test then
		s.done = done
		return upd
	end
	Remotes.DigUpdate:FireClient(player, s.id, upd)
	if done and not s.finishing then
		s.finishing = true
		task.delay(s.tutorial and 0.9 or 1.3, function()
			Dig.End(player, s)
		end)
	end
	return upd
end

-- Prépare une fouille (sans joueur : sert aussi au test `digTest` de StudioDebug)
function Dig.NewSession(data, e, region, tutorial)
	nextId += 1
	local s = {
		id = nextId, region = region.id, cells = {}, boxes = {}, occupied = {}, loose = {}, looseFound = {}, found = {},
		damage = (Config.Dig.baseDamage + e.damage) * (e.shovelMult or 1), shovelMult = e.shovelMult or 1,
		workerMult = 1 + (e.workerArea or 0), -- Strong Workers : × taille des éclats des ouvriers
		layerHp = region.layerHp, crit = math.min(0.5, e.crit),
		power = math.clamp(math.floor(e.powerDig or 0), 0, #Config.Dig.powerDig.fill), -- niveaux de Power Dig (Config.Dig.powerDig)
		ended = false, hitWindowStart = os.clock(), hitCount = 0,
		tutorial = tutorial,
		sense = (not tutorial) and math.clamp(e.hints or 0, 0, 3) or 0, -- Treasure Sense
	}
	if s.tutorial then
		-- Première fouille scriptée : 3×3, sol tendre, pas de chrono, un bloc brille
		local n = Config.Dig.tutorialSize
		s.shape = table.create(n, string.rep("#", n))
		s.w, s.h = n, n
		s.layerHp = 1
		for i = 1, n * n do
			s.cells[i] = { layers = 1 }
		end
		-- Sous le bloc qui brille : une box basique (le joueur découvre tout de suite la vraie boucle)
		s.glow = rng:NextInteger(1, n * n)
		table.insert(s.boxes, { kind = "Basic", cells = { s.glow }, found = false })
		s.occupied[s.glow] = 1
	else
		s.shape = region.shape
		local list
		s.w, s.h, list = shapeCells(s.shape)
		-- Même nombre de couches partout (dessin de l'auteur : une couche entière par-dessus la suivante ;
		-- une profondeur par bloc dessinait des carrés et trahissait les caisses, plus profondes) et à chaque
		-- fouille du monde : Config.Regions[i].layers, ni tirage ni caisse qui creuse plus bas (retour 2026-12-01)
		local depth = region.layers
		for _, i in list do
			s.cells[i] = { layers = depth }
		end
		local count = rng:NextInteger(region.boxCount[1], region.boxCount[2])
		local weights = S.Box.ApplyLuck(Config.Dig.crateWeights, e.luck)
		local kinds = {}
		for _ = 1, count do
			table.insert(kinds, S.Box.WeightedPick(weights) or "Basic")
		end
		-- Les premières fouilles contiennent forcément une box basique facile (1 bloc), comptée dans le
		-- nombre de box (peu de box par fouille : on creuse plus souvent, retour de l'auteur 2026-12-01)
		if data.stats.digs <= 2 and #kinds > 0 then
			kinds[1] = "Basic"
		end
		-- Caisse Rare garantie : la fouille qui peut donner la 6e caisse en contient une (Config.Dig)
		local gift
		if #kinds > 0 and not data.stats.rareGift and data.stats.crates + count >= Config.Dig.guaranteedRareCrate then
			gift = #kinds
			for i, k in kinds do
				if k ~= "Basic" then
					gift = i
					break
				end
			end
			if kinds[gift] == "Basic" then
				kinds[gift] = "Rare"
			end
		end
		-- Caisse Epic offerte (Config.StartGifts) : à partir de la 2e fouille du monde 2, tant qu'elle n'est pas sortie
		local G, epicGift = Config.StartGifts, nil
		local regionDigs = type(data.stats.regionDigs) == "table" and tonumber(data.stats.regionDigs[tostring(region.id)]) or 0
		if region.id == G.epicRegion and #kinds > 0 and not data.stats.epicGift and regionDigs >= G.epicDig - 1 then
			epicGift = table.find(kinds, "Epic")
			if not epicGift then
				-- à la place d'une caisse qui n'est pas la Rare garantie (sinon de celle-là : une Epic vaut mieux)
				epicGift = #kinds
				for i = #kinds, 1, -1 do
					if i ~= gift then
						epicGift = i
						break
					end
				end
				kinds[epicGift] = "Epic"
			end
		end
		-- Les plus grosses d'abord (sinon elles risquent de ne plus trouver de place)
		local order = {}
		for i in kinds do
			table.insert(order, i)
		end
		table.sort(order, function(a, b)
			return table.find(Config.BoxOrder, kinds[a]) > table.find(Config.BoxOrder, kinds[b])
		end)
		for _, i in order do
			if placeBox(s, kinds[i]) then
				if i == gift then
					s.boxes[#s.boxes].gift = true
				end
				if i == epicGift then
					s.boxes[#s.boxes].epic = true
				end
			end
		end
		-- Dernière étape du tutoriel (Go Find Treasure, re-creuser) : la caisse basique garantie brille (✨, comme
		-- à la 1re fouille), pour que le tutoriel ne finisse pas sur « No whole crate... » (playtest 2026-12-01)
		if data.tutorial == Config.TutorialRedig then
			for _, b in s.boxes do
				if b.kind == "Basic" and b.cells[1] then
					s.glow = b.cells[1]
					break
				end
			end
		end
		if rng:NextNumber() < Config.Dig.looseArtifactChance then
			local free = {}
			for i in s.cells do
				if not s.occupied[i] then
					table.insert(free, i)
				end
			end
			local byRarity = Config.ArtifactsByRegion[region.id]
			local pool = #byRarity.Common > 0 and byRarity.Common or byRarity.Rare
			if #free > 0 and #pool > 0 then
				s.loose[free[rng:NextInteger(1, #free)]] = pool[rng:NextInteger(1, #pool)]
			end
		end
	end
	buildGrains(s)
	return s
end

function Dig.Begin(player)
	local data = S.Data.Get(player)
	if not data or sessions[player] then
		return nil
	end
	-- On creuse dans le bac au centre de la place (tutoriel compris : on y est guidé)
	if not S.City.InDigZone(player, Config.City.digZoneMargin) then
		return nil, "Go to the dig site first!"
	end
	local e = S.Progression.GetEffects(data)
	local region = Config.Regions[data.currentRegion] or Config.Regions[1]
	local s = Dig.NewSession(data, e, region, data.tutorial == 0)
	sessions[player] = s

	local duration = (not s.tutorial) and (Config.Dig.baseTime + e.time) or nil

	if duration then
		task.delay(duration + 0.3, function()
			Dig.End(player, s)
		end)
	end

	-- Ouvriers : ils creusent à côté du joueur dans la même zone (un éclat sur un grain pas encore ouvert)
	-- (+ l'ouvrier VIP du gamepass, même avant le monde 3)
	local workers = (not s.tutorial) and (((e.workers and data.workers) or 0) + (e.vipWorker or 0) + (e.bossWorker or 0)) or 0
	if workers > 0 then
		task.spawn(function()
			task.wait(1)
			while not s.ended do
				local candidates = {}
				for g, n in s.gn do
					if s.gr[g] < n then
						table.insert(candidates, g)
					end
				end
				if #candidates == 0 then
					break
				end
				Dig.Hit(player, s, candidates[rng:NextInteger(1, #candidates)], true)
				task.wait(Config.Workers.hitInterval / workers)
			end
		end)
	end

	-- Le nombre de couches de chaque bloc n'est pas envoyé : il trahirait les grosses box (plus profondes)
	return {
		id = s.id, w = s.w, h = s.h, grains = s.G, shape = s.shape, region = region.id, duration = duration,
		glow = s.glow, tutorial = s.tutorial, workers = workers,
		crates = #s.boxes, -- caisses enterrées dans cette fouille (compteur « 0/3 » du client)
	}
end

function Dig.Start()
	Remotes.StartDig.OnServerInvoke = function(player)
		return Dig.Begin(player)
	end

	Remotes.DigHit.OnServerEvent:Connect(function(player, id, g)
		local s = sessions[player]
		if not s or s.id ~= id or typeof(g) ~= "number" then
			return
		end
		local now = os.clock()
		if now - s.hitWindowStart >= 1 then
			s.hitWindowStart = now
			s.hitCount = 0
		end
		s.hitCount += 1
		if s.hitCount > Config.Dig.maxHitsPerSecond then
			return
		end
		Dig.Hit(player, s, math.floor(g), false)
	end)

	Remotes.EndDig.OnServerEvent:Connect(function(player, id)
		local s = sessions[player]
		if s and s.id == id and not s.tutorial then
			Dig.End(player, s)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local s = sessions[player]
		if s then
			s.ended = true
			sessions[player] = nil
		end
	end)
end

return Dig
