--[[
	StatsService : seul endroit qui parle à l'AnalyticsService de Roblox (phase 10 du script v2).
	- Funnel d'onboarding : « Joined » puis une étape par étape du tutoriel franchie (une fois par joueur,
	  dans l'ordre ; data.statsStep = dernière étape envoyée, sauvegardée). Les parties d'avant ce module ne
	  l'envoient pas (statsStep = 99 au chargement).
	- Économie : chaque gain / dépense d'argent passe par Progression.Earn / Spend avec son origine ; on les
	  additionne par joueur et par origine, et on envoie un événement par origine toutes les 60 s (et au départ)
	  pour rester sous la limite (120 + 20 × joueurs requêtes / min).
	- Événements personnalisés : prestige, monde débloqué, foreuse, cadeau du jour, collection, 1re Legendary, x2.
	Serveur uniquement, jamais d'info personnelle, chaque envoi protégé (une erreur ne gêne jamais le joueur).
	Dans Studio, rien n'est envoyé à Roblox (il les garderait) : les derniers événements restent dans Stats.Log
	(StudioDebug "stats").
]]
local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")

local Stats = {}
local S
local pending = setmetatable({}, { __mode = "k" }) -- [data] = { ["Source:collect"] = montant, ... }
Stats.Log = {} -- 200 derniers événements (texte), pour les tests

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"))

-- Étapes du funnel : [valeur de data.tutorial atteinte] = nom de l'étape franchie (Config.Tutorial*)
-- Étape 1 = Joined ; atteindre la valeur t = étape t + 1. Après le tutoriel (2026-12-02, demande de l'auteur : le
-- funnel continue vers le prestige) : Config.TutorialDone + 1 = de quoi payer le prestige 1, + 2 = prestige 1 fait.
-- (2026-12-03 : tutoriel en 9 étapes, « Practiced » et « Money Collected » retirées ; « Visitors Tapped » = les
-- Config.WishLessonTaps bulles de la leçon)
Stats.Steps = {
	[1] = "Crate Found", [2] = "Crate Dropped", [3] = "Crate Opened", [4] = "Treasure Placed",
	[5] = "Research Bought", [6] = "Visitors Tapped", [7] = "Gift Claimed", [8] = "Drill Bought",
	[9] = "Second Dig", [10] = "Tutorial Done", [11] = "Prestige Ready", [12] = "Prestige 1", -- (2026-12-03 : « Museum » en 10)
}
local CURRENCY = "Money"
local TYPES = { -- origine → type de transaction des graphiques Roblox
	collect = "Gameplay", duplicate = "Gameplay", wish = "Gameplay", like = "Gameplay", offline = "TimedReward",
	daily = "TimedReward", sell = "Shop", magnet = "Shop", drill = "Shop", gaming = "Shop", worker = "Shop",
	upgrade = "Shop", region = "Shop", crate = "Shop", prestige = "Gameplay",
}

function Stats.Init(services)
	S = services
end

local t0 = os.clock()
local function note(text)
	table.insert(Stats.Log, ("[%.1f s] %s"):format(os.clock() - t0, text)) -- (temps depuis le lancement du serveur)
	if #Stats.Log > 200 then
		table.remove(Stats.Log, 1)
	end
end

-- Studio : rien n'est envoyé (Roblox garde les parties de Studio et elles faussaient les stats, 2026-12-03) ;
-- les événements restent dans Stats.Log pour les tests
local IN_STUDIO = game:GetService("RunService"):IsStudio()

local function safe(f, ...)
	if IN_STUDIO then
		return
	end
	local ok, err = pcall(f, AnalyticsService, ...)
	if not ok then
		note("✗ " .. tostring(err))
	end
end

-- Funnel d'onboarding : envoie les étapes pas encore envoyées jusqu'à l'étape du tutoriel actuelle
function Stats.Check(player, data)
	local done = tonumber(data.statsStep) or 0
	if done >= 99 then
		return
	end
	if done < 1 then
		safe(AnalyticsService.LogOnboardingFunnelStepEvent, player, 1, "Joined")
		note("funnel 1 Joined")
		S.PlayLog.Event(player, "Joined", "funnel")
		done = 1
	end
	local last = Config.TutorialDone
	local t = math.min(tonumber(data.tutorial) or 0, last)
	if t >= last then
		-- Suite du funnel : de quoi payer le prestige 1 (retenu une fois), puis le prestige 1 fait
		if (data.prestige or 0) >= 1 then
			t = last + 2
		else
			if (data.money or 0) >= Config.PrestigeNeed(0) then
				data.stats.prestigeReady = true
			end
			if data.stats.prestigeReady then
				t = last + 1
			end
		end
	end
	local reached = t + 1 -- étape correspondant au tutoriel actuel
	for step = done + 1, reached do
		local name = Stats.Steps[step - 1] or ("Step " .. step)
		safe(AnalyticsService.LogOnboardingFunnelStepEvent, player, step, name)
		note(("funnel %d %s"):format(step, name))
		S.PlayLog.Event(player, step .. " " .. name, "funnel")
		done = step
	end
	data.statsStep = done
end

-- Gain (amount > 0) ou dépense (amount < 0) d'argent, additionné jusqu'au prochain envoi
function Stats.Money(data, amount, source)
	if amount ~= amount or amount == 0 or math.abs(amount) == math.huge then
		return
	end
	local p = pending[data]
	if not p then
		p = {}
		pending[data] = p
	end
	local key = (amount > 0 and "Source:" or "Sink:") .. source
	p[key] = (p[key] or 0) + math.abs(amount)
	S.PlayLog.Money(data, amount, source)
end

local function flush(player)
	local data = S.Data.Get(player)
	local p = data and pending[data]
	if not p then
		return
	end
	pending[data] = nil
	for key, amount in p do
		local flow, source = key:match("^(%a+):(.+)$")
		local flowType = flow == "Source" and Enum.AnalyticsEconomyFlowType.Source or Enum.AnalyticsEconomyFlowType.Sink
		local t = TYPES[source] or Enum.AnalyticsEconomyTransactionType.Gameplay.Name
		safe(AnalyticsService.LogEconomyEvent, player, flowType, CURRENCY, amount, math.max(0, data.money), t, source)
		note(("economy %s %s %s"):format(flow, source, tostring(math.floor(amount))))
	end
end

-- Événement personnalisé (nom court, valeur facultative, jusqu'à 3 champs texte)
function Stats.Event(player, name, value, fields)
	local custom
	if fields then
		custom = {}
		for i, v in fields do
			if i <= 3 then
				custom[Enum.AnalyticsCustomFieldKeys["CustomField0" .. i].Name] = tostring(v)
			end
		end
	end
	safe(AnalyticsService.LogCustomEvent, player, name, value or 1, custom)
	note(("event %s %s"):format(name, tostring(value or 1)))
	S.PlayLog.Event(player, name .. " " .. tostring(value or 1) .. (fields and (" " .. table.concat(fields, ",")) or ""), "stat")
end

function Stats.Start()
	task.spawn(function()
		while true do
			task.wait(60)
			for _, player in Players:GetPlayers() do
				flush(player)
			end
		end
	end)
end

-- Départ du joueur : appelé par Main avant DataService.Release (la partie est encore là)
Stats.Flush = flush

return Stats
