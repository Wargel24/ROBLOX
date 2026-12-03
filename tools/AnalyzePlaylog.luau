--[[
	Analyse d'une partie de test (journal PlaylogService v2) : ce qui fait gagner de l'argent, le poids de chaque
	bonus, les prix comparés au revenu, les moments clés (achats, prestige, trésors posés…), les taux de drop
	observés contre les taux attendus, et le rythme (temps morts).
	En Édition (après Stop) : require(game.ServerStorage.Tools.AnalyzePlaylog:Clone())(back, userId)
	- back : 1 = dernière partie (défaut), 2 = l'avant-dernière… ; { 3, 2, 1 } = ces parties bout à bout (même
	  sauvegarde jouée en plusieurs fois) ; userId : défaut = compte connecté à Studio
	Les taux attendus sont recalculés avec le Config actuel (le même que pendant la partie s'il n'a pas changé).
]]
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local StudioService = game:GetService("StudioService")
-- copie : en Édition, un `require` du module garde l'ancienne version en mémoire après une mise à jour par Rojo
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"):Clone())

local function short(x)
	x = tonumber(x)
	if not x then
		return "-"
	end
	local units = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "De" }
	local i = 1
	local a = math.abs(x)
	while a >= 1000 and i < #units do
		a /= 1000
		i += 1
	end
	if i == #units and a >= 1000 then
		return ("%.2e"):format(x)
	end
	local s = i == 1 and (a >= 10 and ("%d"):format(math.floor(a + 0.5)) or ("%.2f"):format(a)) or ("%.1f%s"):format(a, units[i])
	return (x < 0 and "-" or "") .. s
end

local function mmss(t)
	t = math.floor(tonumber(t) or 0)
	if t >= 3600 then
		return ("%dh%02d"):format(t // 3600, (t % 3600) // 60)
	end
	return ("%d:%02d"):format(t // 60, t % 60)
end

local function dur(sec)
	sec = tonumber(sec)
	if not sec then
		return "-"
	end
	if sec < 60 then
		return ("%.0f s"):format(sec)
	elseif sec < 3600 then
		return ("%.1f min"):format(sec / 60)
	elseif sec < 86400 then
		return ("%.1f h"):format(sec / 3600)
	end
	return ("%.1f j"):format(sec / 86400)
end

local function pct(a, b)
	return b > 0 and ("%.0f%%"):format(a / b * 100) or "-"
end

local function median(list)
	if #list == 0 then
		return nil
	end
	table.sort(list)
	local m = (#list + 1) / 2
	return (list[math.floor(m)] + list[math.ceil(m)]) / 2
end

local function normalize(w)
	local sum = 0
	for _, v in w do
		sum += v
	end
	local out = {}
	for k, v in w do
		out[k] = sum > 0 and v / sum or 0
	end
	return out
end

-- famille d'un changement « up.ticket 3>4 » → "up.ticket" ; « node.shovel_2 0>1 » → "research"
local function family(change)
	local key = change:match("^(%S+)")
	if not key then
		return "?"
	end
	if key:match("^node%.") then
		return "research"
	elseif key:match("^drill%.") then
		return "drill"
	elseif key == "placed" or key == "placedLevels" then
		return "treasures"
	end
	return key
end

return function(back, userId)
	local store = DataStoreService:GetDataStore("FouillesMusee_Playtest")
	userId = userId or StudioService:GetUserId()
	local okList, list = pcall(store.GetAsync, store, "index_" .. userId)
	if not okList or type(list) ~= "table" or #list == 0 then
		return "aucune partie enregistrée (" .. tostring(list) .. ")"
	end
	-- back = { 3, 2, 1 } : plusieurs parties de la même sauvegarde mises bout à bout (temps de jeu cumulé,
	-- pauses hors ligne retirées), dans l'ordre donné
	local backs = type(back) == "table" and back or { back }
	local doc, key
	for _, b in backs do
		local k = list[#list - ((tonumber(b) or 1) - 1)]
		local okDoc, json = pcall(store.GetAsync, store, k or "")
		if not okDoc or type(json) ~= "string" then
			return "lecture impossible : " .. tostring(json)
		end
		local part = HttpService:JSONDecode(json)
		if not doc then
			doc, key = part, k
		else
			local offset = doc.duration or (doc.samples[#doc.samples] and doc.samples[#doc.samples].t) or 0
			for _, s in part.samples do
				s.t += offset
				table.insert(doc.samples, s)
			end
			table.insert(doc.events, { t = offset, k = "join", x = "nouvelle partie " .. k .. " (" .. tostring(part.startedUtc) .. " UTC)" })
			for _, e in part.events do
				e.t += offset
				table.insert(doc.events, e)
			end
			doc.duration = offset + (part.duration or 0)
			doc.museum = part.museum or doc.museum -- musée de la dernière partie
			key ..= " + " .. k
		end
	end
	local S, E = doc.samples, doc.events
	local out = {}
	local function line(...)
		table.insert(out, table.concat({ ... }, ""))
	end
	local function title(t)
		line("")
		line("=== ", t, " ===")
	end
	if #S == 0 then
		return "partie vide : " .. key
	end
	local first, last = S[1], S[#S]
	for _, s in S do -- 1re photo avec un personnage chargé
		if s.zone ~= "none" then
			first = s
			break
		end
	end
	-- référence des comparaisons de revenu : 1re photo où le musée rapporte déjà quelque chose
	for _, s in S do
		if (s.rate or 0) > 0 then
			first = s
			break
		end
	end

	---------------------------------------------------------------- 1. résumé
	title("RÉSUMÉ")
	line(("Partie %s (journal v%s) — %s UTC — %s — durée %s"):format(key, tostring(doc.v), doc.startedUtc,
		doc.fresh and "partie neuve (FreshSave)" or "vraie sauvegarde", mmss(doc.duration)))
	line(("Revenu : %s/s → %s/s (×%s)  |  argent gagné : %s  |  argent en poche à la fin : %s"):format(short(first.rate),
		short(last.rate), (first.rate or 0) > 0 and short(last.rate / first.rate) or "-", short((last.earned or 0) - (first.earned or 0)), short(last.money)))
	line(("Tutoriel %s → %s  |  prestige %s → %s  |  mondes %s → %s  |  trésors trouvés %s → %s, posés %s"):format(
		tostring(first.tut), tostring(last.tut), tostring(first.prestige), tostring(last.prestige), tostring(first.regions),
		tostring(last.regions), tostring(first.found), tostring(last.found), tostring(last.placed)))
	line("Jalons :")
	for _, e in E do
		if e.k == "funnel" or (e.k == "stat" and not tostring(e.x):match("^DrillUpgraded")) then
			line("  ", mmss(e.t), "  ", e.x)
		end
	end

	---------------------------------------------------------------- 2. argent
	title("D'OÙ VIENT L'ARGENT")
	local earn, spend, totalE, totalS = {}, {}, 0, 0
	for _, s in S do
		for k, v in s.earn or {} do
			earn[k] = (earn[k] or 0) + v
			totalE += v
		end
		for k, v in s.spend or {} do
			spend[k] = (spend[k] or 0) + v
			totalS += v
		end
	end
	local function ranked(t)
		local l = {}
		for k, v in t do
			table.insert(l, { k, v })
		end
		table.sort(l, function(a, b)
			return a[2] > b[2]
		end)
		return l
	end
	for _, kv in ranked(earn) do
		line(("  + %-10s %10s  %s"):format(kv[1], short(kv[2]), pct(kv[2], totalE)))
	end
	line(("  Dépensé (%s au total) :"):format(short(totalS)))
	for _, kv in ranked(spend) do
		line(("  - %-10s %10s  %s"):format(kv[1], short(kv[2]), pct(kv[2], totalS)))
	end

	---------------------------------------------------------------- 3. courbe
	title("COURBE (toutes les 2 min)")
	line("  temps   revenu/s     argent     à ramasser  zone / activité")
	local lastT = -999
	for _, s in S do
		if s.t - lastT >= 119 or s == last then
			lastT = s.t
			line(("  %6s %10s %10s %10s  %s / %s"):format(mmss(s.t), short(s.rate), short(s.money), short(s.bank), tostring(s.zone), tostring(s.act)))
		end
	end

	---------------------------------------------------------------- 4. moments clés
	local touches = {}
	for _, e in E do
		if e.k == "touch" and e.d then
			table.insert(touches, e)
		end
	end
	title(("MOMENTS CLÉS (%d changements)"):format(#touches))
	-- par famille : nombre, part de la montée du revenu (somme des ln(r1/r0)), prix médian en secondes de revenu,
	-- rentabilité médiane
	local fam, totalLog = {}, 0
	for _, e in touches do
		local d = e.d
		-- famille : le prestige l'emporte (il remet beaucoup de choses à zéro), sinon le 1er changement, sinon la dépense
		local f = #d.ch > 0 and family(d.ch[1]) or (d.sinks and next(d.sinks)) or "?"
		for _, c in d.ch do
			if c:match("^prestige ") then
				f = "prestige"
			end
		end
		local g = fam[f] or { n = 0, log = 0, waits = {}, paybacks = {}, cost = 0 }
		fam[f] = g
		g.n += 1
		g.cost += d.cost or 0
		if (d.r0 or 0) > 0 and (d.r1 or 0) > 0 then
			local l = math.log(d.r1 / d.r0)
			g.log += l
			totalLog += l
		end
		if d.wait then
			table.insert(g.waits, d.wait)
		end
		if d.payback then
			table.insert(g.paybacks, d.payback)
		end
	end
	line("  Qui a fait monter le revenu (part de la croissance ; prix et rentabilité en temps de revenu) :")
	local famList = {}
	for k, g in fam do
		table.insert(famList, { k, g })
	end
	table.sort(famList, function(a, b)
		return a[2].log > b[2].log
	end)
	for _, kv in famList do
		local g = kv[2]
		line(("  %-12s ×%-3d  croissance %6s  ×%-8s payé %-8s prix médian %-9s rentabilisé en %s"):format(kv[1], g.n,
			totalLog ~= 0 and ("%.0f%%"):format(g.log / totalLog * 100) or "-", short(math.exp(g.log)), short(g.cost),
			dur(median(g.waits)), dur(median(g.paybacks))))
	end
	table.sort(touches, function(a, b)
		return (a.d.pct or -1e9) > (b.d.pct or -1e9)
	end)
	line("  Les 12 plus gros gains de revenu :")
	for i = 1, math.min(12, #touches) do
		local e = touches[i]
		if (e.d.pct or 0) <= 0 then
			break
		end
		line(("   %6s  %+8.1f%%  %s%s%s"):format(mmss(e.t), e.d.pct, table.concat(e.d.ch, ", "),
			e.d.cost and ("  | $" .. short(e.d.cost) .. " = " .. dur(e.d.wait) .. " de revenu") or "",
			e.d.payback and (", rentabilisé en " .. dur(e.d.payback)) or ""))
	end
	line("  Achats payés qui n'ont pas fait monter le revenu, ou rentabilisés en plus de 30 min :")
	local nBad = 0
	table.sort(touches, function(a, b)
		return a.t < b.t
	end)
	for _, e in touches do
		local d = e.d
		if d.cost and (not d.payback or d.payback > 1800) and nBad < 15 then
			nBad += 1
			line(("   %6s  $%-8s (%s de revenu)  %s  → %s"):format(mmss(e.t), short(d.cost), dur(d.wait),
				table.concat(d.ch, ", "), d.payback and ("rentabilisé en " .. dur(d.payback)) or "aucun gain de revenu direct"))
		end
	end
	local prest = {}
	for _, e in touches do
		for _, c in e.d.ch do
			if c:match("^prestige ") then
				table.insert(prest, e)
				break
			end
		end
	end
	for _, e in prest do
		line(("  PRESTIGE à %s : revenu %s/s → %s/s (%s), payé $%s"):format(mmss(e.t), short(e.d.r0), short(e.d.r1),
			e.d.pct and ("%+.0f%%"):format(e.d.pct) or "-", short(e.d.cost)))
	end

	---------------------------------------------------------------- 5. bonus
	title("POIDS DE CHAQUE BONUS (revenu/s = base × facteurs)")
	local b0, b1 = first.br, last.br
	if b0 and b1 then
		local growth = (first.rate or 0) > 0 and (last.rate or 0) > 0 and math.log(last.rate / first.rate) or 0
		local function row(name, v0, v1)
			local share = (growth ~= 0 and v0 and v0 > 0 and v1 and v1 > 0) and ("%.0f%%"):format(math.log(v1 / v0) / growth * 100) or "-"
			line(("  %-13s %10s → %-10s  part de la montée %s"):format(name, short(v0), short(v1), share))
		end
		row("base trésors", b0.base, b1.base)
		local names = {}
		for k in b1.f do
			table.insert(names, k)
		end
		table.sort(names)
		for _, k in names do
			row(k, b0.f[k], b1.f[k])
		end
		line(("  (contrôle base × facteurs / revenu : %s ; 1 = la décomposition est complète)"):format(tostring(b1.chk)))
		line(("  Chance : %s → %s  (recherche %s, gaming %s, boost x%s)"):format(tostring(b0.luck), tostring(b1.luck),
			tostring(b1.luckParts and b1.luckParts.research), tostring(b1.luckParts and b1.luckParts.practice),
			tostring(b1.luckParts and b1.luckParts.boost or 1)))
	else
		line("  (journal v1 : pas de décomposition)")
	end

	---------------------------------------------------------------- 5 bis. trésors et projections
	-- Musée de la fin de partie (doc.museum, journal depuis le 2026-12-03) ; sinon la vraie sauvegarde actuelle
	local museum, museumNote = doc.museum, "fin de partie"
	if not museum and not doc.fresh then
		local okSave, save = pcall(function()
			return DataStoreService:GetDataStore("FouillesMusee_v2"):GetAsync("p_" .. userId)
		end)
		if okSave and type(save) == "table" then
			museum = { prestige = save.prestige, placed = {}, owned = {}, collections = Config.RunCollections(save.artifacts),
				worldMaxed = save.worldMaxed or {} }
			for _, p in save.placed or {} do
				museum.placed[p.id] = save.artifacts[p.id] and save.artifacts[p.id].level or 1
			end
			for id, a in save.artifacts or {} do
				museum.owned[id] = a.level or 1
			end
			museumNote = "sauvegarde actuelle (journal sans photo du musée)"
		end
	end
	if museum and (last.rate or 0) > 0 then
		local Mu = Config.Museum
		local function value(id, level, coll, maxed)
			local def = Config.ArtifactsById[id]
			return def and def.value * Mu.levelMult ^ ((level or 1) - 1) * Config.WorldBonus(coll, maxed, def.region, tonumber(museum.prestige) or 0) or 0
		end
		local function sum(placed, coll, maxed)
			local t = 0
			for id, lv in placed do
				t += value(id, lv, coll, maxed)
			end
			return t
		end
		local baseNow = sum(museum.placed, museum.collections, museum.worldMaxed)
		-- multiplicateurs communs à tous les trésors (prestige, recherche, Upgrades, boss…) : par les facteurs
		-- du journal (indépendants du multiplicateur de niveau), `chk` rattrapant un facteur oublié
		local M
		if last.br and last.br.f then
			M = Mu.visitorPay / Mu.visitorInterval * (last.br.chk or 1)
			for k, v in last.br.f do
				if k ~= "collections" then
					M *= v
				end
			end
		else
			M = last.rate / math.max(baseNow, 1e-9)
		end
		title(("REVENU PAR TRÉSOR (%s ; niveaux × %s, Config actuel)"):format(museumNote, tostring(Mu.levelMult)))
		local rows, byWorld = {}, {}
		for id, lv in museum.placed do
			local def = Config.ArtifactsById[id]
			if def then
				local v = value(id, lv, museum.collections, museum.worldMaxed)
				table.insert(rows, { id = id, def = def, lv = lv, v = v })
				byWorld[def.region] = (byWorld[def.region] or 0) + v
			end
		end
		table.sort(rows, function(a, b)
			return a.v > b.v
		end)
		for _, r in rows do
			line(("  monde %d  %-22s %-9s niv %d  %10s/s  %6.2f%%"):format(r.def.region, tostring(r.def.name or r.id):sub(1, 22),
				tostring(r.def.rarity), r.lv, short(r.v * M), baseNow > 0 and r.v / baseNow * 100 or 0))
		end
		local worlds = {}
		for w in byWorld do
			table.insert(worlds, w)
		end
		table.sort(worlds)
		for _, w in worlds do
			line(("  → monde %d : %s/s, %.2f%% du revenu"):format(w, short(byWorld[w] * M), byWorld[w] / baseNow * 100))
		end
		line(("  revenu recalculé %s/s (enregistré : %s/s)"):format(short(baseNow * M), short(last.rate)))

		title("PROJECTIONS (mêmes bonus qu'à la fin ; tout trésor trouvé est posé)")
		local R = tonumber(last.regions) or 1
		local prestige = tonumber(museum.prestige) or 0
		local nextRegion = Config.Regions[R + 1]
		local need = Config.PrestigeNeed(prestige)
		local function scenario(placed, coll, maxed, world, maxLevel)
			placed, coll, maxed = table.clone(placed), table.clone(coll), table.clone(maxed)
			local list = Config.ArtifactsByRegion[world]
			for _, id in list and list.all or {} do
				placed[id] = maxLevel and Config.MaxLevelFor(world, prestige) or math.max(placed[id] or 0, museum.owned[id] or 1)
			end
			coll[tostring(world)] = true
			if maxLevel then
				maxed[tostring(world)] = Config.MaxLevelFor(world, prestige)
			end
			return placed, coll, maxed
		end
		-- monde suivant pas encore débloqué dans le scénario et achetable à ce prestige : on montre son délai
		local beforeNext = nextRegion ~= nil and (nextRegion.minPrestige or 0) <= prestige
		local function row(name, placed, coll, maxed)
			local inc = sum(placed, coll, maxed) * M
			line(("  %-34s %10s/s  ×%-7s %-20s prestige %d dans %s"):format(name, short(inc), short(inc / last.rate),
				(beforeNext and nextRegion) and ("monde " .. (R + 1) .. " dans " .. dur(nextRegion.unlockCost / inc)) or "",
				prestige + 1, dur(need / inc)))
			return placed, coll, maxed
		end
		local p, c, m = row("fin de partie", museum.placed, museum.collections, museum.worldMaxed)
		p, c, m = row(("monde %d complet (manquants niv 1)"):format(R), scenario(p, c, m, R, false))
		p, c, m = row(("monde %d au max"):format(R), scenario(p, c, m, R, true))
		beforeNext = false
		if nextRegion and (nextRegion.minPrestige or 0) <= prestige then
			-- mondes suivants ouverts à ce prestige (2 par prestige) : trouvés puis au max, l'un après l'autre
			local w = R + 1
			while Config.Regions[w] and (Config.Regions[w].minPrestige or 0) <= prestige and w <= R + 2 do
				p, c, m = row(("+ monde %d trouvé (niv 1)"):format(w), scenario(p, c, m, w, false))
				p, c, m = row(("+ monde %d au max"):format(w), scenario(p, c, m, w, true))
				w += 1
			end
		elseif nextRegion then
			line(("  (monde %d : demande le prestige %d)"):format(R + 1, nextRegion.minPrestige))
		end
		line("  (hors ligne en plus : jusqu'à " .. Mu.offlineCapHours .. " h à " .. math.floor(Mu.offlineRate * 100)
			.. " % par pause ; recherche, Upgrades, boss et chance à venir non comptés)")
	end

	---------------------------------------------------------------- 6. prix
	title("PRIX DES PROCHAINS ACHATS (en temps de revenu : prix ÷ revenu/s)")
	local pk = {}
	for _, s in S do
		for k, v in s.prices or {} do
			if (s.rate or 0) > 0 then
				local p = pk[k] or { list = {}, cheap = 0, dear = 0, n = 0 }
				pk[k] = p
				local sec = v / s.rate
				table.insert(p.list, sec)
				p.n += 1
				if sec < 10 then
					p.cheap += 1
				elseif sec > 3600 then
					p.dear += 1
				end
				p.firstT = p.firstT or s.t
				p.first = p.first or sec
				p.last = sec
			end
		end
	end
	line("  achat         début      fin        médiane    temps <10 s (trop bon marché)   >1 h (hors de portée)")
	local pkNames = {}
	for k in pk do
		table.insert(pkNames, k)
	end
	table.sort(pkNames)
	for _, k in pkNames do
		local p = pk[k]
		line(("  %-12s %-10s %-10s %-10s %-31s %s"):format(k, dur(p.first), dur(p.last), dur(median(table.clone(p.list))),
			pct(p.cheap, p.n), pct(p.dear, p.n)))
	end

	---------------------------------------------------------------- 7. drops
	title("TAUX DE DROP (observé contre attendu, chance du moment comprise ; résultats imposés exclus)")
	local order = Config.RarityOrder
	-- a) caisses trouvées en fouille, par monde
	local digs = {}
	for _, e in E do
		if e.k == "dig" and e.d and not e.d.forced then
			local r = e.d.region or 1
			local g = digs[r] or { n = 0, obs = {}, exp = {}, missed = 0, digs = 0 }
			digs[r] = g
			g.digs += 1
			local reg = Config.Regions[r]
			local w = reg and normalize(Config.ApplyLuck(Config.Dig.crateWeights, e.d.luck or 0)) or {}
			for _, k in e.d.found or {} do
				g.n += 1
				g.obs[k] = (g.obs[k] or 0) + 1
				for kk, p in w do
					g.exp[kk] = (g.exp[kk] or 0) + p
				end
			end
			g.missed += #(e.d.missed or {})
		end
	end
	local kinds = { "Basic", "Rare", "Epic", "Legendary" }
	local function distLine(label, n, obs, exp, keys)
		local parts = {}
		for _, k in keys do
			if (obs[k] or 0) > 0 or (exp[k] or 0) > 0.005 then
				table.insert(parts, ("%s %s/%s"):format(k, pct(obs[k] or 0, n), exp[k] and pct(exp[k], n) or "-"))
			end
		end
		line(("  %-28s n=%-4d %s%s"):format(label, n, table.concat(parts, "  "), n < 20 and "   (trop peu pour conclure)" or ""))
	end
	line("  a) Caisses sorties en fouille (observé/attendu) :")
	for r, g in digs do
		distLine(("monde %d (%d fouilles, %d ratées)"):format(r, g.digs, g.missed), g.n, g.obs, g.exp, kinds)
	end
	-- b) foreuses
	local drills = {}
	for _, e in E do
		if e.k == "drill" and e.d then
			local key = ("foreuse %s nv %s"):format(tostring(e.d.drill), tostring(e.d.level))
			local g = drills[key] or { n = 0, obs = {}, exp = {} }
			drills[key] = g
			for _, c in e.d.crates or {} do
				local k = c:match("^(%a+)")
				g.n += 1
				g.obs[k] = (g.obs[k] or 0) + 1
			end
		end
	end
	if next(drills) then
		line("  b) Caisses des foreuses (observé) :")
		for key, g in drills do
			distLine(key, g.n, g.obs, {}, kinds)
		end
	end
	-- c) ouvertures
	local opens, forcedN, pityN, newN, dupN, upN, soldN, totalOpen = {}, 0, 0, 0, 0, 0, 0, 0
	local lastNewT, maxGapNew, newTimes = 0, 0, {}
	for _, e in E do
		if e.k == "open" and e.d then
			local d = e.d
			totalOpen += 1
			if d.isNew then
				newN += 1
				maxGapNew = math.max(maxGapNew, e.t - lastNewT)
				lastNewT = e.t
				table.insert(newTimes, mmss(e.t))
			elseif d.levelUp then
				upN += 1
			elseif d.sold then
				soldN += 1
			else
				dupN += 1
			end
			if d.forced then
				forcedN += 1
			else
				if d.pity then
					pityN += 1
				end
				-- taux de la caisse selon son monde (Config.BoxWeights : Legendary dans toute caisse dès le monde
				-- CrateLegendary.fromRegion, 2026-12-03) : groupes séparés avant / à partir de ce monde
				local CL = Config.CrateLegendary
				local late = CL and (tonumber(d.region) or 1) >= CL.fromRegion
				local gk = d.box .. (late and (" monde " .. CL.fromRegion .. "+") or "")
				local g = opens[gk] or { n = 0, obs = {}, exp = {} }
				opens[gk] = g
				g.n += 1
				g.obs[d.rarity] = (g.obs[d.rarity] or 0) + 1
				local box = Config.Boxes[d.box]
				if box then
					local weights = Config.BoxWeights and Config.BoxWeights(d.box, d.region) or box.weights
					for k, p in normalize(Config.ApplyLuck(weights, d.luck or 0)) do
						g.exp[k] = (g.exp[k] or 0) + p
					end
				end
			end
		end
	end
	line(("  c) Caisses ouvertes : %d (dont %d imposées) — nouveaux %d, doubles %d, niveaux gagnés %d, vendus au max %d, pity %d"):format(
		totalOpen, forcedN, newN, dupN, upN, soldN, pityN))
	for k, g in opens do
		distLine(k .. " crate (rareté de l'objet)", g.n, g.obs, g.exp, order)
	end
	line(("  Nouveaux trésors à : %s  (plus longue attente entre deux : %s)"):format(table.concat(newTimes, ", "), dur(maxGapNew)))

	---------------------------------------------------------------- 8. rythme
	title("RYTHME")
	local zones, acts, n = {}, {}, 0
	for _, s in S do
		if s.zone ~= "none" then
			n += 1
			zones[s.zone] = (zones[s.zone] or 0) + 1
			acts[s.act] = (acts[s.act] or 0) + 1
		end
	end
	local zl = ranked(zones)
	local parts = {}
	for _, kv in zl do
		table.insert(parts, kv[1] .. " " .. pct(kv[2], n))
	end
	line("  Temps par zone : ", table.concat(parts, ", "))
	parts = {}
	for _, kv in ranked(acts) do
		table.insert(parts, kv[1] .. " " .. pct(kv[2], n))
	end
	line("  Activité : ", table.concat(parts, ", "))
	-- temps morts : périodes sans achat, sans trésor posé, sans prestige ni nouveau monde (la chance qui monte au
	-- canapé ne compte pas)
	local marks = {}
	for _, e in touches do
		local meaningful = e.d.cost ~= nil
		for _, c in e.d.ch do
			if not c:match("^practiceLv ") then
				meaningful = true
			end
		end
		if meaningful then
			table.insert(marks, e.t)
		end
	end
	for _, e in E do
		if e.k == "open" and e.d and e.d.isNew then
			table.insert(marks, e.t)
		end
	end
	table.sort(marks)
	local gaps, prev = {}, first.t
	for _, t in marks do
		if t - prev > 0 then
			table.insert(gaps, { prev, t - prev })
		end
		prev = t
	end
	table.insert(gaps, { prev, last.t - prev })
	table.sort(gaps, function(a, b)
		return a[2] > b[2]
	end)
	line("  Plus longs temps morts (aucun achat, aucun trésor nouveau ou posé) :")
	for i = 1, math.min(5, #gaps) do
		if gaps[i][2] >= 60 then
			line(("   à %s : %s"):format(mmss(gaps[i][1]), dur(gaps[i][2])))
		end
	end
	local still, streak, maxStill = 0, 0, 0
	for _, s in S do
		if s.act == "still" then
			streak += doc.sample or 20
			still += doc.sample or 20
			maxStill = math.max(maxStill, streak)
		else
			streak = 0
		end
	end
	line(("  Immobile : %s au total, %s d'affilée au plus"):format(dur(still), dur(maxStill)))
	return table.concat(out, "\n")
end
