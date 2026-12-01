--[[
	DigService : génère la grille côté serveur (le client ne sait jamais où sont les box),
	valide chaque coup de pelle, limite le nombre de coups par seconde, gère les ouvriers.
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

-- Forme de la zone (Config.Regions[i].shape) → largeur, hauteur et liste des cases (index = (y - 1) × w + x,
-- sur le rectangle qui l'entoure ; les vides n'ont pas de case)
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

-- Pose une box sur des cases libres de la forme ; essaie toutes les places possibles (dans un ordre au hasard)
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
		local c = s.cells[idx]
		c.layers = math.max(c.layers, def.minLayers)
	end
	return true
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
			table.insert(data.boxes, { k = b.kind, r = s.region })
			S.Progression.HotbarAdd(data, "b:" .. Config.BoxKey(b.kind, s.region))
			table.insert(result.boxes, b.kind)
		end
	end
	for _, id in s.found do
		table.insert(result.artifacts, S.Box.Grant(player, data, id))
	end
	data.stats.digs += 1
	-- Tutoriel (même boucle que le jeu) : 0 creuser une box → 1 la poser derrière le musée → 2 l'ouvrir
	-- → 3 poser l'objet trouvé → 4 acheter une compétence → 5 une amélioration au stand Upgrades
	-- → 6 re-creuser → 7 terminé (Config.TutorialDone)
	if s.tutorial and data.tutorial == 0 and #result.boxes > 0 then
		data.tutorial = 1
	elseif data.tutorial == 6 then
		data.tutorial = Config.TutorialDone -- 6 re-creuser : dernière étape du tutoriel
	end
	if not s.tutorial and #result.boxes == 0 and #result.artifacts == 0 and data.stats.digs <= 4 then
		S.Progression.Notify(player, "Tip: dig out a WHOLE crate to keep it!")
	end
	S.Progression.MarkDirty(player)
	Remotes.DigEnded:FireClient(player, s.id, result)
end

function Dig.Hit(player, s, idx, byWorker)
	if s.ended then
		return
	end
	local c = s.cells[idx]
	if not c or c.cleared then
		return
	end
	-- Les dégâts « débordent » : un coup peut finir une couche et entamer la suivante.
	-- Coup chanceux (compétence Lucky Strike) : la case entière d'un coup.
	local dmg = s.damage
	if s.crit > 0 and not byWorker and rng:NextNumber() < s.crit then
		dmg = c.layers * s.layerHp
	end
	c.removed = math.min(c.layers * s.layerHp, c.removed + dmg)
	c.depth = math.min(c.layers, math.floor(c.removed / s.layerHp + 1e-6))
	c.cleared = c.removed >= c.layers * s.layerHp - 1e-6
	local frac = c.cleared and 0 or (c.removed - c.depth * s.layerHp) / s.layerHp
	-- d : couches entièrement enlevées ; f : part enlevée de la couche du dessus (0 à 1)
	local upd = { i = idx, d = c.depth, f = frac }
	if c.cleared then
		upd.c = true
	end
	if byWorker then
		upd.w = true
	end
	local finished = false
	if c.cleared then
		local bi = s.occupied[idx]
		if bi then
			local box = s.boxes[bi]
			upd.box = box.kind
			if not box.found then
				local all = true
				for _, ci in box.cells do
					if not s.cells[ci].cleared then
						all = false
						break
					end
				end
				if all then
					box.found = true
					upd.extracted = { kind = box.kind, cells = box.cells }
				end
			end
		elseif s.loose[idx] then
			upd.artifact = s.loose[idx]
			table.insert(s.found, s.loose[idx])
		end
		local done = true
		for _, b in s.boxes do
			if not b.found then
				done = false
				break
			end
		end
		if done then
			for li in s.loose do
				if not s.cells[li].cleared then
					done = false
					break
				end
			end
		end
		finished = done
	end
	Remotes.DigUpdate:FireClient(player, s.id, upd)
	if finished and not s.finishing then
		s.finishing = true
		task.delay(s.tutorial and 0.9 or 1.3, function()
			Dig.End(player, s)
		end)
	end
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
	nextId += 1
	local s = {
		id = nextId, region = region.id, cells = {}, boxes = {}, occupied = {}, loose = {}, found = {},
		damage = Config.Dig.baseDamage + e.damage, layerHp = region.layerHp, crit = math.min(0.5, e.crit),
		ended = false, hitWindowStart = os.clock(), hitCount = 0,
		tutorial = data.tutorial == 0,
	}
	local shape
	if s.tutorial then
		-- Première fouille scriptée : 3×3, sol tendre, pas de chrono, une case brille
		local n = Config.Dig.tutorialSize
		shape = table.create(n, string.rep("#", n))
		s.w, s.h = n, n
		s.layerHp = 1
		for i = 1, n * n do
			s.cells[i] = { layers = 1, depth = 0, removed = 0 }
		end
		-- Sous la case qui brille : une box basique (le joueur découvre tout de suite la vraie boucle)
		s.glow = rng:NextInteger(1, n * n)
		table.insert(s.boxes, { kind = "Basic", cells = { s.glow }, found = false })
		s.occupied[s.glow] = 1
	else
		shape = region.shape
		local list
		s.w, s.h, list = shapeCells(shape)
		for _, i in list do
			s.cells[i] = { layers = rng:NextInteger(region.layers[1], region.layers[2]), depth = 0, removed = 0 }
		end
		local count = rng:NextInteger(region.boxCount[1], region.boxCount[2]) + e.extraBoxes
		local weights = S.Box.ApplyLuck(region.boxWeights, e.luck)
		local kinds = {}
		for _ = 1, count do
			table.insert(kinds, S.Box.WeightedPick(weights) or "Basic")
		end
		-- Les premières fouilles contiennent forcément une box basique facile (1 case), comptée dans le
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
		-- Les plus grosses d'abord (sinon elles risquent de ne plus trouver de place)
		local order = {}
		for i in kinds do
			table.insert(order, i)
		end
		table.sort(order, function(a, b)
			return table.find(Config.BoxOrder, kinds[a]) > table.find(Config.BoxOrder, kinds[b])
		end)
		for _, i in order do
			if placeBox(s, kinds[i]) and i == gift then
				s.boxes[#s.boxes].gift = true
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
	sessions[player] = s

	local duration = (not s.tutorial) and (Config.Dig.baseTime + e.time) or nil

	-- Indices : silhouettes des plus grosses box
	local hints = {}
	if not s.tutorial and e.hints > 0 then
		local order = {}
		for i in s.boxes do
			table.insert(order, i)
		end
		table.sort(order, function(a, b)
			return #s.boxes[a].cells > #s.boxes[b].cells
		end)
		for k = 1, math.min(e.hints, #order) do
			table.insert(hints, s.boxes[order[k]].cells)
		end
	end

	if duration then
		task.delay(duration + 0.3, function()
			Dig.End(player, s)
		end)
	end

	-- Ouvriers : ils creusent à côté du joueur dans la même grille
	local workers = (not s.tutorial and e.workers) and data.workers or 0
	if workers > 0 then
		task.spawn(function()
			task.wait(1)
			while not s.ended do
				local candidates = {}
				for i, c in s.cells do
					if not c.cleared then
						table.insert(candidates, i)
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

	-- Le nombre de couches de chaque case n'est pas envoyé : il trahirait les grosses box (plus profondes)
	return {
		id = s.id, w = s.w, h = s.h, shape = shape, region = region.id, duration = duration, hints = hints,
		glow = s.glow, tutorial = s.tutorial, workers = workers,
	}
end

function Dig.Start()
	Remotes.StartDig.OnServerInvoke = function(player)
		return Dig.Begin(player)
	end

	Remotes.DigHit.OnServerEvent:Connect(function(player, id, idx)
		local s = sessions[player]
		if not s or s.id ~= id or typeof(idx) ~= "number" then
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
		Dig.Hit(player, s, math.floor(idx), false)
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
