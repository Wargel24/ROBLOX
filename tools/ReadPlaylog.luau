--[[
	Lit le journal d'une partie de test (PlaylogService) et le rend en chronologie lisible.
	En Édition (après Stop) : require(game.ServerStorage.Tools.ReadPlaylog:Clone())(back, userId, raw)
	- back : 1 = dernière partie (défaut), 2 = l'avant-dernière…, ou "list" = liste des parties
	- userId : défaut = UserId du compte connecté à Studio
	- raw : true = JSON brut
	Chaque photo (toutes les 20 s) : temps, zone/activité, argent, $ empilé à ramasser, revenu/s, tutoriel,
	trésors trouvés / posés, caisses (sac / posées), gains et dépenses depuis la photo d'avant.
	Entre les photos : les événements datés (funnel, actions, zones, notifications).
]]
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local StudioService = game:GetService("StudioService")

local function short(x)
	x = tonumber(x) or 0
	local units = { "", "K", "M", "B", "T", "Qa", "Qi" }
	local i = 1
	while math.abs(x) >= 1000 and i < #units do
		x /= 1000
		i += 1
	end
	return (i == 1 and ("%d"):format(math.floor(x + 0.5)) or ("%.1f%s"):format(x, units[i]))
end

local function mmss(t)
	t = math.floor(tonumber(t) or 0)
	return ("%d:%02d"):format(t // 60, t % 60)
end

local function flows(t)
	local parts = {}
	for k, v in t or {} do
		table.insert(parts, k .. " " .. short(v))
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

return function(back, userId, raw)
	local store = DataStoreService:GetDataStore("FouillesMusee_Playtest")
	userId = userId or StudioService:GetUserId()
	local okList, list = pcall(store.GetAsync, store, "index_" .. userId)
	if not okList then
		return "lecture impossible : " .. tostring(list)
	end
	if type(list) ~= "table" or #list == 0 then
		return "aucune partie enregistrée pour " .. tostring(userId)
	end
	if back == "list" then
		return table.concat(list, "\n")
	end
	local key = list[#list - ((tonumber(back) or 1) - 1)]
	if not key then
		return "pas de partie n° " .. tostring(back)
	end
	local okDoc, json = pcall(store.GetAsync, store, key)
	if not okDoc or type(json) ~= "string" then
		return "lecture impossible : " .. tostring(json)
	end
	if raw then
		return json
	end
	local doc = HttpService:JSONDecode(json)
	local out = {
		("Partie %s — %s UTC — %s — durée %s — %d photos, %d événements"):format(key, doc.startedUtc,
			doc.fresh and "partie neuve (FreshSave)" or "vraie sauvegarde", mmss(doc.duration), #doc.samples, #doc.events),
	}
	local ei = 1
	for _, s in doc.samples do
		while doc.events[ei] and doc.events[ei].t <= s.t do
			local e = doc.events[ei]
			table.insert(out, ("    %s  %-6s %s"):format(mmss(e.t), e.k, e.x))
			ei += 1
		end
		local line = ("%s | %-14s %-7s | $%s (+%s/s) à ramasser %s | tuto %s P%s | trésors posés %d / trouvés %d | sac %d, posées %d | recherche %s, gaming nv %s, foreuses [%s]"):format(
			mmss(s.t), tostring(s.zone), tostring(s.act), short(s.money), short(s.rate), short(s.bank),
			tostring(s.tut), tostring(s.prestige), s.placed or 0, s.found or 0, s.bag or 0, s.deposits or 0,
			tostring(s.research), tostring(s.practice), table.concat(s.drills or {}, ","))
		table.insert(out, line)
		local e, d = flows(s.earn), flows(s.spend)
		if e ~= "" or d ~= "" then
			table.insert(out, ("      gagné: %s%s"):format(e ~= "" and e or "-", d ~= "" and ("  | dépensé: " .. d) or ""))
		end
	end
	for i = ei, #doc.events do
		local e = doc.events[i]
		table.insert(out, ("    %s  %-6s %s"):format(mmss(e.t), e.k, e.x))
	end
	return table.concat(out, "\n")
end
