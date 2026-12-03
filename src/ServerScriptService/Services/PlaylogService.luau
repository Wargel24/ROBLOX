--[[
	PlaylogService : journal de test, actif seulement dans Studio (jamais en jeu publié).
	Retrace le parcours d'un joueur pour que Claude l'analyse après une partie de test :
	- toutes les 20 s, une photo de la partie : où est le joueur (zone), ce qu'il fait (fouille, assis, immobile,
	  se déplace), argent, revenu/s, argent gagné et dépensé depuis la photo d'avant (par origine), tutoriel,
	  prestige, mondes, trésors trouvés / posés, caisses, recherche, foreuses, aimant, niveau gaming ;
	- entre deux photos, les événements avec leur heure : étapes du funnel, événements de StatsService,
	  changement de zone, et tout ce qui est passé à PlayLog.Event.
	Enregistré dans le DataStore « FouillesMusee_Playtest » (séparé de la sauvegarde, écrit même avec FreshSave),
	clé "<UserId>_<AAAAMMJJ-HHMMSS>", toutes les 60 s et au départ ; liste des parties : clé "index_<UserId>".
	Lecture : en Édition, require(game.ServerStorage.Tools.ReadPlaylog:Clone())() (tools/ReadPlaylog.luau) ;
	pendant la partie : StudioDebug "playlog".
]]
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"))

local PlayLog = {}
PlayLog.SAMPLE = 20 -- secondes entre deux photos
PlayLog.SAVE = 60 -- secondes entre deux enregistrements
PlayLog.STORE = "FouillesMusee_Playtest"

local ACTIVE = RunService:IsStudio()
local S
local store
local logs = {} -- [player] = { key, start, samples, events, earn, spend, lastPos, zone, dirty }

local function round(x, d)
	local m = 10 ^ (d or 0)
	return math.floor((tonumber(x) or 0) * m + 0.5) / m
end

local function count(t)
	local n = 0
	for _ in t or {} do
		n += 1
	end
	return n
end

local function inPart(part, p, ySlack)
	if not (part and part:IsA("BasePart")) then
		return false
	end
	local l = part.CFrame:PointToObjectSpace(p)
	local h = part.Size / 2
	return math.abs(l.X) <= h.X and math.abs(l.Z) <= h.Z and l.Y >= -h.Y - 2 and l.Y <= (ySlack or 200)
end

local function near(inst, p, r)
	if not (inst and inst:IsA("PVInstance")) then
		return false
	end
	local q = inst:GetPivot().Position
	return Vector2.new(q.X - p.X, q.Z - p.Z).Magnitude <= r
end

local function inPlot(plot, p)
	local ok, cf, size = pcall(plot.GetBoundingBox, plot)
	if not ok then
		return false
	end
	local l = cf:PointToObjectSpace(p)
	return math.abs(l.X) <= size.X / 2 and math.abs(l.Z) <= size.Z / 2
end

-- Où est le joueur : zone lisible (museum, backroom, lab, gaming, totem, dig, shop:Sell, visit, city…)
local function zoneOf(player, p)
	local map = workspace:FindFirstChild("Map")
	local plot = S.Museum.GetPlot(player)
	if plot then
		local wing = plot:FindFirstChild("Wing")
		local lab = wing and wing:FindFirstChild("Lab")
		local gaming = wing and wing:FindFirstChild("Gaming")
		local totem = plot:FindFirstChild("Totem")
		local back = plot:FindFirstChild("Backroom")
		if gaming and near(gaming:FindFirstChild("UpgradePad"), p, 6) then
			return "gaming-upgrade"
		elseif gaming and near(gaming:FindFirstChild("SeatRing"), p, 12) then
			return "gaming"
		elseif lab and (inPart(lab:FindFirstChild("LabFloor"), p, 20) or near(lab:FindFirstChild("ShopZone"), p, 8)) then
			return "lab"
		elseif totem and near(totem:FindFirstChild("ShopZone"), p, 6) then
			return "totem"
		elseif back and inPart(back:FindFirstChild("BackFloor"), p, 40) then
			return "backroom"
		elseif inPart(plot:FindFirstChild("Floor"), p, 400) then
			local floorY = plot.Floor.Position.Y
			local h = (plot:GetAttribute("StoryHeight") or 16) + 1 -- comme storyStep de MuseumService
			local f = math.floor((p.Y - floorY) / h + 0.2)
			return f >= 1 and ("museum-f" .. f) or "museum"
		elseif inPlot(plot, p) then
			return "plot-outside" -- son terrain hors de la salle (allée d'entrée, pelouse)
		end
	end
	for _, other in (workspace:FindFirstChild("Plots") or workspace):GetChildren() do
		if other ~= plot and other:IsA("Model") and other.Name:match("^Plot") then
			if inPlot(other, p) then
				return "visit:" .. other.Name
			end
		end
	end
	local stalls = map and map:FindFirstChild("Stalls")
	if stalls then
		for _, st in stalls:GetChildren() do
			if near(st, p, 14) then
				return "shop:" .. st.Name
			end
		end
	end
	local dig = map and map:FindFirstChild("DigSite")
	if dig and near(dig, p, (dig:GetAttribute("Radius") or 28) + 4) then
		return "dig"
	end
	return "city"
end

local function keyTime()
	return os.date("!%Y%m%d-%H%M%S")
end

local function add(log, kind, text, d)
	table.insert(log.events, { t = round(os.clock() - log.start, 1), k = kind, x = text, d = d })
	log.dirty = true
	if #log.events > 3000 then
		table.remove(log.events, 1)
	end
end

-- Événement daté dans le journal du joueur (sans effet hors Studio)
function PlayLog.Event(player, text, kind)
	local log = player and logs[player]
	if log then
		add(log, kind or "event", tostring(text))
	end
end

-- Argent gagné (> 0) ou dépensé (< 0), additionné par origine jusqu'à la photo suivante (appelé par StatsService)
function PlayLog.Money(data, amount, source)
	for _, log in logs do
		if log.data == data then
			local bucket = amount > 0 and log.earn or log.spend
			bucket[source] = (bucket[source] or 0) + math.abs(amount)
			if amount < 0 then
				-- dépense rattachée au prochain changement de la partie (moment clé : prix → gain de revenu)
				table.insert(log.tickSpend, { sink = source, amount = -amount, money = data.money - amount })
			end
			return
		end
	end
end

-- Revenu/s décomposé : rate = base × chaque facteur (valeur par visiteur, puis nombre de visiteurs).
-- Mêmes formules que Progression.IncomeMultiplier / VisitorInterval. `chk` = rate / produit (doit valoir 1).
local function breakdown(data)
	local P = S.Progression
	local e = P.GetEffects(data)
	local up = function(id)
		return P.UpgradeLevel(data, id)
	end
	local f = {
		research = 1 + e.valueMult, -- arbre de recherche (valeur)
		ticket = Config.Upgrades.ticket.value ^ up("ticket"), -- stand Upgrades « Money per Visitor »
		prestige = Config.Prestige.incomeMult ^ data.prestige,
		collections = (function() -- bonus de l'Index par monde, moyenne pondérée par la valeur des trésors posés
			local num, den = 0, 0
			local found = Config.RunCollections(data.artifacts)
			for _, p in data.placed do
				local def = Config.ArtifactsById[p.id]
				if def then
					num += def.value * Config.WorldBonus(found, data.worldMaxed, def.region, data.prestige)
					den += def.value
				end
			end
			return den > 0 and num / den or 1
		end)(),
		store = e.passIncome, -- 2x Money et gamepasses d'argent
		friends = 1 + e.friendBonus,
		visResearch = 1 + e.visitorMult, -- arbre de recherche (visiteurs)
		flow = Config.Upgrades.flow.visitors ^ up("flow"), -- stand Upgrades « More Visitors »
		visPrestige = Config.Prestige.visitorMult ^ data.prestige,
		visFriends = 1 + e.friendVisitors,
		bosses = e.bossVisitors or 1, -- boss battus (Config.Bosses : BOWSBLOX = × visiteurs)
	}
	local base = P.BaseIncomePerSecond(data)
	local rate = P.IncomePerSecond(data)
	local prod = base
	for _, v in f do
		prod *= v
	end
	local luckNoBoost = e.luckBoost and ((1 + e.luck) / e.luckBoost - 1) or e.luck
	return {
		rate = rate,
		base = base,
		f = f,
		chk = prod > 0 and round(rate / prod, 3) or nil,
		luck = round(e.luck, 4),
		luckParts = { research = round(luckNoBoost - e.practiceLuck, 4), practice = round(e.practiceLuck, 4), boost = e.luckBoost },
		crateSpeed = e.crateSpeed,
	}, e
end

-- Prix des prochains achats possibles (argent du jeu) ; l'analyse les compare au revenu/s (secondes de revenu)
local function prices(data, e)
	local P = S.Progression
	local out = {}
	local function try(name, f)
		local ok, v = pcall(f)
		if ok and type(v) == "number" and v == v and v < math.huge then
			out[name] = v
		end
	end
	try("prestige", function()
		return P.PrestigeNeed(data)
	end)
	for _, id in Config.UpgradeOrder do
		if data.prestige >= (Config.Upgrades[id].minPrestige or 0) then
			try("up." .. id, function()
				return Config.UpgradeCost(id, P.UpgradeLevel(data, id), data.prestige)
			end)
		end
	end
	local setup = data.practice and tonumber(data.practice.setup) or 1
	if setup < Config.SetupMax(data.prestige) then
		try("gaming", function()
			return Config.SetupCost(setup, data.prestige) -- (prix fixes, 2026-12-02)
		end)
	end
	for key, d in data.drills or {} do
		try("drill." .. key, function()
			return Config.DrillCost(tonumber(key), d.level or 0, nil, data.prestige)
		end)
	end
	for i = 1, Config.Drills.count do
		if not (data.drills and data.drills[tostring(i)]) and Config.DrillCost(i, 0, nil, data.prestige) then
			try("drill." .. i, function()
				return Config.DrillCost(i, 0, nil, data.prestige)
			end)
		end
	end
	local nextRegion = Config.Regions[#(data.regions or {}) + 1]
	if nextRegion and data.prestige >= (nextRegion.minPrestige or 0) then
		out["region." .. nextRegion.id] = nextRegion.unlockCost
	end
	local mag = Config.Collect.magnet[(data.magnet or 0) + 1]
	if mag and data.prestige >= (mag.minPrestige or 0) then
		out.magnet = mag.price
	end
	if e.workers then
		try("worker", function()
			return Config.WorkerCost(data.workers)
		end)
	end
	try("crate.Basic", function()
		return P.CratePrice(data, Config.BoxKey("Basic", data.currentRegion))
	end)
	return out
end

-- État « qui compte pour le rythme » à plat : tout changement = un moment clé
local function flat(data, e)
	local s = {
		prestige = data.prestige,
		regions = #(data.regions or {}),
		workers = data.workers,
		magnet = data.magnet,
		gaming = data.practice and data.practice.setup,
		practiceLv = Config.PracticeLevel(data.practice and data.practice.points),
		bosses = (function() -- boss battus (Config.Bosses : bonus permanents)
			local n = 0
			for _ in type(data.gaming) == "table" and data.gaming.beaten or {} do
				n += 1
			end
			return n
		end)(),
		["up.ticket"] = S.Progression.UpgradeLevel(data, "ticket"),
		["up.flow"] = S.Progression.UpgradeLevel(data, "flow"),
		collections = S.Progression.CollectionCount(data),
		friends = e.friends,
		store = e.passIncome,
		luckBoost = e.luckBoost or 1,
		crateSpeed = e.crateSpeed,
	}
	for key, d in data.drills or {} do
		s["drill." .. key] = d.level or 0
	end
	for id, level in data.nodes or {} do
		s["node." .. id] = level
	end
	-- trésors exposés : nombre et somme des niveaux (poser, ranger, monter de niveau)
	local n, lv = 0, 0
	for _, p in data.placed or {} do
		n += 1
		local owned = data.artifacts[p.id]
		lv += owned and owned.level or 1
	end
	s.placed, s.placedLevels = n, lv
	return s
end

-- Toutes les secondes : ce qui a changé depuis la dernière fois, revenu avant → après, prix payé, rentabilité
local function checkTouch(player, log)
	local data = S.Data.Get(player)
	if not data then
		return
	end
	log.data = data
	local br, e = breakdown(data)
	local now = flat(data, e)
	local before = log.prevFlat
	local rateBefore = log.prevRate
	log.prevFlat, log.prevRate, log.prevBr = now, br.rate, br
	local spends = log.tickSpend
	log.tickSpend = {}
	if not before then
		return
	end
	local changes = {}
	for k, v in now do
		if before[k] ~= v then
			table.insert(changes, ("%s %s>%s"):format(k, tostring(before[k] or 0), tostring(v)))
		end
	end
	for k, v in before do
		if now[k] == nil then
			table.insert(changes, ("%s %s>0"):format(k, tostring(v)))
		end
	end
	if #changes == 0 and #spends == 0 then
		return
	end
	table.sort(changes)
	local cost, sinks = 0, {}
	for _, sp in spends do
		cost += sp.amount
		sinks[sp.sink] = (sinks[sp.sink] or 0) + sp.amount
	end
	local gain = br.rate - (rateBefore or 0)
	local d = {
		ch = changes,
		r0 = rateBefore,
		r1 = br.rate,
		pct = (rateBefore and rateBefore > 0) and round((br.rate / rateBefore - 1) * 100, 2) or nil,
		cost = cost > 0 and cost or nil,
		sinks = cost > 0 and sinks or nil,
		money = spends[1] and spends[1].money or data.money, -- argent avant l'achat
		payback = (cost > 0 and gain > 0) and round(cost / gain, 1) or nil, -- secondes pour rentabiliser
		wait = (cost > 0 and (rateBefore or 0) > 0) and round(cost / rateBefore, 1) or nil, -- prix en secondes de revenu
		luck = br.luck,
	}
	local text = table.concat(changes, ", ")
	if cost > 0 then
		text ..= (" | paid $%s"):format(tostring(round(cost)))
	end
	if d.pct then
		text ..= (" | rate %+.2f%%"):format(d.pct)
	end
	add(log, "touch", text, d)
end

local function sample(player, log)
	-- (au départ, DataService a pu relâcher la partie avant nous : on garde la dernière vue)
	local data = S.Data.Get(player) or log.data
	if not data then
		return
	end
	log.data = data
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local zone, act, moved = "none", "none", 0
	if root then
		local p = root.Position
		zone = zoneOf(player, p)
		moved = log.lastPos and (p - log.lastPos).Magnitude or 0
		log.lastPos = p
		if S.Dig.IsDigging(player) then
			act = "digging"
		elseif hum and hum.Sit then
			act = "sitting"
		elseif moved < 3 then
			act = "still"
		else
			act = "moving"
		end
	end
	local drills = {}
	for i = 1, 4 do
		local d = data.drills and data.drills[tostring(i)]
		if d then
			table.insert(drills, d.level or 0)
		end
	end
	local ok, rate = pcall(S.Progression.IncomePerSecond, data)
	local bank = 0
	for _, p in data.placed or {} do
		bank += tonumber(p.bank) or 0
	end
	local snap = {
		t = round(os.clock() - log.start, 1),
		zone = zone,
		act = act,
		moved = round(moved),
		money = round(data.money),
		bank = round(bank),
		rate = ok and round(rate, 2) or nil,
		earned = round(data.stats.earned),
		earn = log.earn,
		spend = log.spend,
		tut = data.tutorial,
		prestige = data.prestige,
		regions = #(data.regions or {}),
		region = data.currentRegion,
		found = count(data.artifacts),
		placed = count(data.placed),
		inv = #(data.inventory or {}),
		bag = #(data.boxes or {}),
		deposits = count(data.deposits),
		research = data.research,
		nodes = count(data.nodes),
		digs = data.stats.digs,
		opened = data.stats.opened,
		drills = drills,
		magnet = data.magnet,
		workers = data.workers,
		practice = Config.PracticeLevel(data.practice and data.practice.points),
		setup = data.practice and data.practice.setup,
		power = data.gaming and math.floor(tonumber(data.gaming.power) or 0), -- compteur 🎮 des boss
		visitors = data.stats.visitors,
		peak = round(data.peakIncome, 2),
		boosts = data.boosts and table.clone(data.boosts) or nil, -- secondes restantes des produits du Store
	}
	local okB, br, e = pcall(breakdown, data)
	if okB then
		br.rate = nil -- (déjà dans snap.rate)
		snap.br = br
		snap.prices = prices(data, e)
	end
	-- Musée du moment (trésors posés et leur niveau, trésors possédés, Index) : sert aux projections
	-- d'AnalyzePlaylog (revenu si le monde suivant est trouvé ou au max) ; seule la dernière photo est gardée
	local museum = { prestige = data.prestige, placed = {}, owned = {},
		collections = Config.RunCollections(data.artifacts), worldMaxed = table.clone(data.worldMaxed or {}) }
	for _, p in data.placed do
		museum.placed[p.id] = (data.artifacts[p.id] and data.artifacts[p.id].level) or 1
	end
	for id, a in data.artifacts do
		museum.owned[id] = a.level or 1
	end
	log.museum = museum
	table.insert(log.samples, snap)
	log.earn, log.spend = {}, {}
	log.dirty = true
	if zone ~= log.zone then
		add(log, "zone", (log.zone or "?") .. " -> " .. zone)
		log.zone = zone
	end
	print(("[PLAYLOG] %s %ds %s/%s $%s (+%s/s) tut %s"):format(player.Name, snap.t, zone, act,
		tostring(snap.money), tostring(snap.rate), tostring(snap.tut)))
end

local function save(player, log)
	if not store or not log.dirty then
		return
	end
	log.dirty = false
	local doc = {
		v = 2,
		user = player.UserId,
		name = player.Name,
		startedUtc = log.startedUtc,
		fresh = log.fresh,
		duration = round(os.clock() - log.start),
		sample = PlayLog.SAMPLE,
		samples = log.samples,
		events = log.events,
		museum = log.museum,
	}
	local ok, err = pcall(function()
		-- lihfolk-ignore: datastore-setasync-player (clé propre à une seule partie de test, un seul serveur l'écrit ; pas la sauvegarde du joueur)
		store:SetAsync(log.key, HttpService:JSONEncode(doc))
	end)
	if not ok then
		warn("[PlayLog] enregistrement raté : " .. tostring(err))
		log.dirty = true
		return
	end
	if not log.indexed then
		local ok2 = pcall(function()
			store:UpdateAsync("index_" .. player.UserId, function(list)
				list = type(list) == "table" and list or {}
				table.insert(list, log.key)
				while #list > 100 do
					table.remove(list, 1)
				end
				return list
			end)
		end)
		log.indexed = ok2
	end
end

-- Actions du joueur notées au passage : on enveloppe des fonctions des services (appelées par champ, donc
-- l'enveloppe est vue par les remotes). Seuls les arguments simples (texte, nombre, booléen) sont écrits.
local WATCH = {
	Dig = { "Begin" }, -- (Dig.End, Box.OpenDeposit, Drill.Collect : notés en détail par wrapDrops)
	Box = { "Drop", "Grant" },
	Museum = { "Place", "TeleportTarget" },
	Drill = { "Buy" },
	Practice = { "Upgrade" },
	Progression = { "SellItems", "ClaimDaily", "Notify" },
	Pass = { "GrantProduct" },
}

local function simple(v)
	local t = typeof(v)
	if t == "string" or t == "number" or t == "boolean" then
		return tostring(v)
	elseif t == "table" and (v.id or v.region) then
		return tostring(v.id or ("region " .. tostring(v.region)))
	end
	return nil
end

local function watch(mod, modName, fname)
	local f = mod and mod[fname]
	if type(f) ~= "function" then
		return
	end
	mod[fname] = function(player, ...)
		local res = table.pack(f(player, ...))
		if typeof(player) == "Instance" and logs[player] then
			local args = {}
			for i = 1, select("#", ...) do
				local s = simple((select(i, ...)))
				if s then
					table.insert(args, s)
				end
			end
			local r = simple(res[1])
			pcall(PlayLog.Event, player, ("%s.%s(%s)%s"):format(modName, fname, table.concat(args, ", "),
				r and (" -> " .. r) or ""), "action")
		end
		return table.unpack(res, 1, res.n)
	end
end

-- Caisses (taux de drop) : chaque caisse trouvée (fouille, foreuse) et chaque caisse ouverte, avec la chance du
-- moment ; `forced` = résultat imposé par le jeu (tutoriel, cadeaux du début) : à exclure des taux
local function luckOf(data)
	local ok, e = pcall(S.Progression.GetEffects, data)
	return ok and e.luck or 0
end

local function wrapDrops()
	local Dig, Box, Drill = S.Dig, S.Box, S.Drill
	local digEnd = Dig.End
	Dig.End = function(player, s, ...)
		local done = s and s.ended
		local res = table.pack(digEnd(player, s, ...))
		local log = logs[player]
		local data = log and S.Data.Get(player)
		if data and s and not done then
			local found, missed, gift = {}, {}, nil
			for _, b in s.boxes or {} do
				table.insert(b.found and found or missed, b.kind)
				if b.found and (b.gift or b.epic) then
					gift = b.gift and "rareGift" or "epicGift"
				end
			end
			local forced = s.tutorial and "tutorial" or gift
			add(log, "dig", ("world %s: found %s%s%s"):format(tostring(s.region), table.concat(found, ","),
				#missed > 0 and (" | missed " .. table.concat(missed, ",")) or "", forced and (" [" .. forced .. "]") or ""),
				{ src = "dig", region = s.region, found = found, missed = missed, luck = round(luckOf(data), 4), forced = forced })
		end
		return table.unpack(res, 1, res.n)
	end

	local open = Box.OpenDeposit
	Box.OpenDeposit = function(player, uid, ...)
		local log = logs[player]
		local data = log and S.Data.Get(player)
		local dep = data and typeof(uid) == "string" and data.deposits[uid]
		local ctx
		if dep then
			local G = Config.StartGifts
			ctx = {
				box = dep.k, region = dep.r, luck = round(luckOf(data), 4), pityBefore = data.pity,
				forced = (data.tutorial == 2 and "tutorial")
					or (dep.k == "Epic" and (dep.r or 1) == G.epicRegion and data.stats.epicGift == "found" and "epicGift")
					or (data.stats.opened + 1 == G.rareOpen and "rare4th") or nil,
			}
		end
		local res = table.pack(open(player, uid, ...))
		local r = res[1]
		if ctx and type(r) == "table" then
			ctx.src = "open"
			ctx.id, ctx.rarity, ctx.isNew, ctx.levelUp, ctx.level = r.id, r.rarity, r.isNew, r.levelUp, r.level
			ctx.sold, ctx.income, ctx.pity, ctx.back = r.sold, r.income and round(r.income, 3), r.pity, r.back
			ctx.bonus = r.bonus and r.bonus.rarity or nil
			add(log, "open", ("%s crate (world %s) -> %s %s%s%s"):format(tostring(ctx.box), tostring(ctx.region),
				tostring(r.rarity), tostring(r.id), r.isNew and " NEW" or (r.levelUp and " LEVEL UP" or (r.sold and " sold" or " dup")),
				ctx.forced and (" [" .. ctx.forced .. "]") or ""), ctx)
		end
		return table.unpack(res, 1, res.n)
	end

	local collect = Drill.Collect
	Drill.Collect = function(player, slot, ...)
		local log = logs[player]
		local data = log and S.Data.Get(player)
		local i = typeof(slot) == "Instance" and slot:GetAttribute("DrillIndex")
		local d = data and i and data.drills[tostring(i)]
		local pile = d and d.crates and table.clone(d.crates) or {}
		local level = d and d.level
		local res = table.pack(collect(player, slot, ...))
		local got = tonumber(res[1]) or 0
		if data and got > 0 then
			local kinds = {}
			for k = 1, math.min(got, #pile) do
				table.insert(kinds, ("%s:%s"):format(tostring(pile[k].k), tostring(pile[k].r)))
			end
			add(log, "drill", ("drill %s lv %s: %s"):format(tostring(i), tostring(level), table.concat(kinds, ",")),
				{ src = "drill", drill = i, level = level, crates = kinds, luck = round(luckOf(data), 4) })
		end
		return table.unpack(res, 1, res.n)
	end
end

function PlayLog.Init(services)
	S = services
	if not ACTIVE then
		return
	end
	for modName, names in WATCH do
		for _, fname in names do
			watch(S[modName], modName, fname)
		end
	end
	wrapDrops()
	local ok = pcall(function()
		store = DataStoreService:GetDataStore(PlayLog.STORE)
	end)
	if not ok then
		warn("[PlayLog] DataStore indisponible : journal seulement dans l'Output")
	end
end

local function begin(player)
	if logs[player] then
		return
	end
	local log = {
		key = player.UserId .. "_" .. keyTime(),
		startedUtc = os.date("!%Y-%m-%d %H:%M:%S"),
		fresh = ServerStorage:GetAttribute("FreshSave") == true,
		start = os.clock(),
		samples = {},
		events = {},
		earn = {},
		spend = {},
		tickSpend = {},
	}
	logs[player] = log
	add(log, "start", log.fresh and "fresh save" or "real save")
	task.spawn(function()
		while logs[player] == log and not S.Data.Get(player) do
			task.wait(0.5)
		end
		if logs[player] == log then
			sample(player, log) -- photo de départ (t ≈ 0)
		end
	end)
end

local function finish(player)
	local log = logs[player]
	if not log then
		return
	end
	pcall(sample, player, log)
	add(log, "end", "left")
	save(player, log)
	logs[player] = nil
end

function PlayLog.Start()
	if not ACTIVE then
		return
	end
	Players.PlayerAdded:Connect(begin)
	for _, player in Players:GetPlayers() do
		begin(player)
	end
	Players.PlayerRemoving:Connect(finish)
	task.spawn(function()
		while true do
			task.wait(1)
			for player, log in logs do
				local ok, err = pcall(checkTouch, player, log)
				if not ok and not log.touchErr then
					log.touchErr = true
					warn("[PlayLog] checkTouch : " .. tostring(err))
				end
			end
		end
	end)
	task.spawn(function()
		local sinceSave = 0
		while true do
			task.wait(PlayLog.SAMPLE)
			sinceSave += PlayLog.SAMPLE
			for player, log in logs do
				pcall(sample, player, log)
			end
			if sinceSave >= PlayLog.SAVE then
				sinceSave = 0
				for player, log in logs do
					task.spawn(save, player, log)
				end
			end
		end
	end)
	game:BindToClose(function()
		for player in logs do
			pcall(finish, player)
		end
	end)
end

-- StudioDebug "playlog" : texte du journal en cours (n dernières photos)
function PlayLog.Dump(player, n)
	local log = logs[player]
	if not log then
		return "no log"
	end
	n = tonumber(n) or 10
	local out = { "key " .. log.key }
	for i = math.max(1, #log.samples - n + 1), #log.samples do
		table.insert(out, HttpService:JSONEncode(log.samples[i]))
	end
	for i = math.max(1, #log.events - 3 * n + 1), #log.events do
		local e = log.events[i]
		table.insert(out, ("[%.1f s] %s %s"):format(e.t, e.k, e.x))
	end
	return table.concat(out, "\n")
end

return PlayLog
