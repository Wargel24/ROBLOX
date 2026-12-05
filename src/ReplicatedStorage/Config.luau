--[[
	Fouilles & Musée — Config
	Un seul fichier pour équilibrer tout le jeu sans toucher au code.
]]

local Config = {}

Config.GameName = "Dig It! Treasure Museum"

-- RARETÉS ---------------------------------------------------------------
-- baseValue = argent par visiteur au niveau 1 dans le monde 1 (× valueMult du monde). Économie « incrémental »
-- simulée avec tools/sim (economy_sim_v3.py, milestones.py) : voir JOURNAL_V2. Un Common du monde 1 rapporte $1
-- PAR SECONDE (décision de l'auteur 2026-12-01) : $1 par visiteur et un visiteur par seconde (Museum.visitorInterval).
-- Passage de 2 s à 1 s entre deux visiteurs : tous les prix fixes ont été doublés pour garder le même rythme.
Config.RarityOrder = { "Common", "Rare", "Epic", "Legendary" }
Config.Rarity = {
	Common = { name = "Common", color = Color3.fromRGB(70, 215, 60), rank = 1, baseValue = 1 },
	Rare = { name = "Rare", color = Color3.fromRGB(20, 160, 255), rank = 2, baseValue = 5 },
	Epic = { name = "Epic", color = Color3.fromRGB(180, 60, 255), rank = 3, baseValue = 25 },
	Legendary = { name = "Legendary", color = Color3.fromRGB(255, 180, 0), rank = 4, baseValue = 150 },
}

-- BOX (taille = rareté) ---------------------------------------------------
Config.BoxOrder = { "Basic", "Rare", "Epic", "Legendary" }

-- Une box du sac garde son monde d'origine : clé "Basic:2" (type:monde), entrée de barre "b:Basic:2"
function Config.BoxKey(kind, region)
	return tostring(kind) .. ":" .. tostring(region or 1)
end

-- "Basic:2" → "Basic", 2 (ancienne clé "Basic" sans monde → monde 1)
function Config.ParseBoxKey(key)
	local k, r = string.match(tostring(key), "^(%a+):(%d+)$")
	if not k then
		return key, 1
	end
	return k, tonumber(r)
end
-- Temps d'ouverture des caisses déposées (décision de l'auteur 2026-12-01) : 20 s, 45 s, 2 min, 10 min
-- `weights` = contenu dans les mondes 1 et 2 (décision de l'auteur 2026-12-03 : Legendary 0 / 2 / 5 / 28 %) ; à partir
-- du monde Config.CrateLegendary.fromRegion, la part Legendary est remplacée (Config.BoxWeights)
Config.Boxes = {
	Basic = { name = "Common Crate", rarity = "Common", w = 1, h = 1, openTime = 20,
		weights = { Common = 82, Rare = 15, Epic = 3, Legendary = 0 } },
	Rare = { name = "Rare Crate", rarity = "Rare", w = 2, h = 1, openTime = 45,
		weights = { Common = 65, Rare = 27, Epic = 6, Legendary = 2 } }, -- rare ou mieux 1 fois sur 3
	Epic = { name = "Epic Crate", rarity = "Epic", w = 2, h = 2, openTime = 120,
		weights = { Common = 19, Rare = 56, Epic = 20, Legendary = 5 } }, -- ~20 % de Common (décision de l'auteur 2026-12-01)
	Legendary = { name = "Legendary Crate", rarity = "Legendary", w = 3, h = 2, openTime = 600,
		weights = { Common = 0, Rare = 0, Epic = 72, Legendary = 28 } }, -- épique minimum
}

-- CHANCE : multiplie le poids des résultats rares (raretés des objets ET types de caisses trouvées).
-- Poids × (1 + facteur × chance) ; chance 0,5 = +50 %.
Config.LuckFactor = { Rare = 0.5, Epic = 1, Legendary = 1.5 }
function Config.ApplyLuck(weights, luck)
	local out = {}
	for k, w in weights do
		out[k] = w * (1 + (Config.LuckFactor[k] or 0) * (luck or 0))
	end
	return out
end

-- Part Legendary de chaque caisse à partir du monde `fromRegion` (décision de l'auteur 2026-12-03 : toute caisse peut
-- donner un Legendary, même la Common), en % ; la différence est prise sur les Common, puis les Rare, puis les Epic.
Config.CrateLegendary = { fromRegion = 3, Basic = 3, Rare = 5, Epic = 10, Legendary = 35 }

-- Rareté vraiment donnée dans le monde `region` quand la caisse tire `rarity` : celle-ci si le monde a un trésor de
-- cette rareté, sinon la plus proche en dessous, sinon au-dessus (ex. monde 4 sans Common : « Common » donne un Rare).
-- Même règle pour le tirage (BoxService.RollArtifact) et les taux affichés (Config.BoxWeights).
function Config.RarityIn(region, rarity)
	local pool = Config.ArtifactsByRegion and Config.ArtifactsByRegion[tonumber(region) or 1]
	if not pool or not Config.Rarity[rarity] or #(pool[rarity] or {}) > 0 then
		return rarity
	end
	local rank = Config.Rarity[rarity].rank
	for k = rank - 1, 1, -1 do
		local r = Config.RarityOrder[k]
		if #pool[r] > 0 then
			return r
		end
	end
	for k = rank + 1, #Config.RarityOrder do
		local r = Config.RarityOrder[k]
		if #pool[r] > 0 then
			return r
		end
	end
	return rarity
end

-- Poids d'une caisse de ce type et de ce monde (sans la chance) : ceux de Config.Boxes (mondes 1 et 2), avec la part
-- Legendary de Config.CrateLegendary à partir du monde `fromRegion`. Raretés absentes du monde reportées sur celle
-- que le tirage donne vraiment (Config.RarityIn, 2026-12-03 : le monde 4 n'a pas de Common, ses caisses affichaient
-- 75 % de Common et donnaient des Rare ; garde-fou public jeune « taux affichés = taux tirés »).
function Config.BoxWeights(kind, region)
	local box = Config.Boxes[kind]
	if not box then
		return {}
	end
	local CL = Config.CrateLegendary
	local pct = CL[kind]
	local w = table.clone(box.weights)
	if pct and (tonumber(region) or 1) >= CL.fromRegion then
		local sum = 0
		for _, v in w do
			sum += v
		end
		local need = sum * pct / 100 - (w.Legendary or 0)
		w.Legendary = (w.Legendary or 0) + need
		for _, r in { "Common", "Rare", "Epic" } do
			local take = math.min(w[r] or 0, need)
			w[r] = (w[r] or 0) - take
			need -= take
		end
	end
	if region == nil then
		return w
	end
	local out = {}
	for r, v in w do
		if v > 0 then
			local to = Config.RarityIn(region, r)
			out[to] = (out[to] or 0) + v
		end
	end
	return out
end

-- Taux réels d'une caisse de ce monde pour ce joueur (chance comprise, pity non compris), en % arrondis :
-- liste { {rarity, pct} } dans l'ordre des raretés. Affichés = tirés (garde-fou public jeune).
function Config.BoxOdds(kind, luck, region)
	local box = Config.Boxes[kind]
	if not box then
		return {}
	end
	local w = Config.ApplyLuck(Config.BoxWeights(kind, region), luck)
	local sum = 0
	for _, v in w do
		sum += v
	end
	local out = {}
	for _, r in Config.RarityOrder do
		local v = w[r] or 0
		if v > 0 and sum > 0 then
			local pct = v / sum * 100
			table.insert(out, { r, pct >= 10 and math.floor(pct + 0.5) or math.floor(pct * 10 + 0.5) / 10 })
		end
	end
	return out
end
function Config.BoxOddsText(kind, luck, region)
	local parts = {}
	for _, o in Config.BoxOdds(kind, luck, region) do
		table.insert(parts, ("%s %s%%"):format(Config.Rarity[o[1]].name, tostring(o[2])))
	end
	return table.concat(parts, " · ")
end

-- NIVEAUX DES TRÉSORS (décision de l'auteur 2026-12-02, remplace celle du 2026-12-01 : 3 / 4 / 5 doubles, max 4) :
-- 1 double → niveau 2 (affiché « 2/2 » : 2 exemplaires sur 2), puis 3 nouveaux doubles → niveau 3 (« 0/3 » → « 3/3 »),
-- qui est le maximum. Le niveau monte tout seul quand la copie sort d'une caisse. Au max, un double n'est plus vendu
-- tout seul (2026-12-03) : il va dans la barre, à vendre au stand Sell ou à poser au musée (un exemplaire au max de plus).
-- NIVEAU MAX PAR PRESTIGE (décision de l'auteur 2026-12-03) : chaque prestige fait depuis l'ouverture d'un monde
-- (Config.Regions[r].minPrestige) donne +1 niveau max à ses trésors. Mondes 1-2 : 3 au prestige 0, 4 au P1, 5 au P2… ;
-- mondes 3-4 : 3 au P1, 4 au P2… Doubles pour aller plus haut : 3 → 4 = 4, 4 → 5 = 5… (niveau + 1).
Config.MaxLevel = 3 -- niveau max d'un monde au prestige où il s'ouvre
Config.LevelCopies = { 1, 3 } -- [niveau actuel] = doubles à réunir pour passer au suivant (au-delà : Config.LevelNeed)
function Config.LevelNeed(level)
	level = tonumber(level) or 1
	return Config.LevelCopies[level] or (level + 1)
end
-- Niveau max des trésors du monde `region` pour un joueur qui a fait `prestige` prestiges
function Config.MaxLevelFor(region, prestige)
	local reg = Config.Regions[tonumber(region) or 1]
	local open = reg and reg.minPrestige or 0
	return Config.MaxLevel + math.max(0, math.floor(tonumber(prestige) or 0) - open)
end
-- Niveau max du trésor `id`
function Config.ItemMaxLevel(id, prestige)
	local def = Config.ArtifactsById[id]
	return Config.MaxLevelFor(def and def.region or 1, prestige)
end
-- Avancement vers le niveau suivant tel qu'on l'affiche : au niveau 1 on compte les exemplaires (1/2, 2/2), ensuite
-- les nouveaux doubles (0/3 … 3/3). nil, nil au niveau max (`maxLevel`, Config.MaxLevel par défaut).
function Config.LevelProgress(level, copies, maxLevel)
	level = tonumber(level) or 1
	local need = Config.LevelNeed(level)
	if level >= (tonumber(maxLevel) or Config.MaxLevel) then
		return nil, nil
	end
	local extra = level == 1 and 1 or 0
	return (tonumber(copies) or 0) + extra, need + extra
end
Config.Pity = 30 -- Épique garantie toutes les 30 box sans Épique
-- RÉCOMPENSES QUOTIDIENNES (cadeau géant de la place, Map.Stalls.Daily ; fenêtre des 7 jours) : on réclame une fois par jour (après
-- `cooldownHours`) ; manquer plus de `streakHours` depuis la dernière réclamation remet au jour 1.
-- kind : "money" (`minutes` de revenus du musée, au moins `min`), "crate" (type de caisse, monde actuel),
-- "research" (`amount`), "tokens" (`amount`), "luck" (chance × `mult` pendant `hours` heures RÉELLES, même hors
-- jeu : data.daily.luckUntil), "boost" (bonus du Store `boost` pendant `minutes` de jeu : data.boosts),
-- "mystery" (gros lot caché : caisse `crate` + `tokens` + `minutes` de revenus, au moins `min`).
-- Lots choisis par l'auteur le 2026-12-03 (quantités de tokens et contenu du cadeau mystère : provisoires).
Config.Daily = {
	cooldownHours = 20,
	streakHours = 48,
	rewards = {
		-- jour 1 : tant que la foreuse 1 n'est pas débloquée, juste ce qu'il manque pour la payer (retour de l'auteur
		-- 2026-12-01 : à la fin du tutoriel, le tracé mène au cadeau, qui donne de quoi s'offrir la première foreuse)
		{ kind = "money", minutes = 10, min = 120, drill = 1, title = "Money" },
		{ kind = "tokens", amount = 40, title = "+40 Tokens" }, -- (2026-12-03, auteur)
		{ kind = "luck", mult = 2, hours = 24, title = "x2 Luck 24h" },
		{ kind = "research", amount = 5, title = "+5 Research" }, -- (2026-12-03, auteur)
		{ kind = "boost", boost = "money", minutes = 360, title = "x2 Money 6h" }, -- (2026-12-03, auteur : remplace la caisse Légendaire)
		{ kind = "money", minutes = 720, min = 5000, title = "12h of Money" }, -- (2026-12-03, auteur : 12 h de revenus d'un coup ; min provisoire)
		{ kind = "mystery", crate = "Legendary", tokens = 20, minutes = 120, min = 5000, title = "Mystery Gift!" },
	},
}
-- BONUS DE L'INDEX PAR MONDE (décision de l'auteur 2026-12-02, remplace « +10 % de tout le revenu par collection ») :
-- tous les trésors d'un monde trouvés (data.collections["n"]) = +10 % d'argent sur les trésors DE CE MONDE (gardé pour
-- toujours) ; tous au niveau max DU MOMENT (Config.MaxLevelFor, qui monte au prestige) = +35 % de plus, soit +45 % en
-- tout (décision de l'auteur 2026-12-03, remplace +25 % au niveau 3 puis +20 % par niveau). Rien entre les deux : au
-- prestige 1, des trésors au niveau 3 (max 4) ne donnent que les +10 %, jusqu'à ce qu'ils soient tous au niveau 4.
-- data.worldMaxed["n"] = plus haut niveau atteint par TOUS les trésors du monde (3 ou plus ; `true` des anciennes
-- parties = 3) ; le bonus ⭐ compte seulement s'il atteint le max du moment (Config.WorldAtMax).
-- 2026-12-03 (soir), décision de l'auteur (remplace « gardé pour toujours » ci-dessus) : le +10 % se REGAGNE à chaque
-- prestige, comme le +35 % : il compte seulement si tous les trésors du monde ont été trouvés DANS LA PARTIE EN COURS
-- (data.artifacts, vidé au prestige : Config.RunCollections). data.collections garde « complété au moins une fois »
-- (recherche +3 donnée une seule fois, quêtes, Index) mais ne donne plus de bonus.
Config.IndexBonus = { found = 0.10, maxed = 0.35 }
-- Mondes dont tous les trésors sont trouvés dans la partie en cours : { ["n"] = true } (même forme que data.collections,
-- à donner à Config.WorldBonus)
function Config.RunCollections(artifacts)
	local out = {}
	for region in Config.Regions do
		if Config.WorldMinLevel(artifacts or {}, region) > 0 then
			out[tostring(region)] = true
		end
	end
	return out
end
-- Palier ⭐ gagné pour le monde `region` (niveau, ou nil)
function Config.WorldMaxedLevel(maxed, region)
	local v = maxed and maxed[tostring(region)]
	if v == true then
		return Config.MaxLevel
	end
	return tonumber(v)
end
-- Multiplicateur d'argent des trésors du monde `region` pour un joueur qui a fait `prestige` prestiges
function Config.WorldBonus(collections, maxed, region, prestige)
	local k = tostring(region)
	return 1 + ((collections and collections[k]) and Config.IndexBonus.found or 0)
		+ (Config.WorldAtMax(maxed, region, prestige) and Config.IndexBonus.maxed or 0)
end
-- Plus petit niveau des trésors du monde `region` dans `artifacts` (0 s'il en manque un)
function Config.WorldMinLevel(artifacts, region)
	local list = Config.ArtifactsByRegion and Config.ArtifactsByRegion[region]
	if not list or #list.all == 0 then
		return 0
	end
	local low = math.huge
	for _, id in list.all do
		local a = artifacts[id]
		if not a then
			return 0
		end
		low = math.min(low, tonumber(a.level) or 1)
	end
	return low
end
-- Le monde `region` est-il fini au niveau max du moment (palier ⭐ gagné à ce niveau) ?
function Config.WorldAtMax(maxed, region, prestige)
	return (Config.WorldMaxedLevel(maxed, region) or 0) >= Config.MaxLevelFor(region, prestige)
end
-- INDEX : par monde et par rareté, les N premiers objets pas encore trouvés sont montrés (image + nom +
-- « To Dig ») au lieu d'un « ? », pour donner envie (retour de l'auteur 2026-12-01)
Config.IndexTeaser = 1

-- FOUILLE -------------------------------------------------------------------
Config.Dig = {
	-- Zone de fouille : forme propre à chaque monde (Config.Regions[i].shape) ; tutoriel = carré 3 × 3
	tutorialSize = 3,
	-- Outil à la place du curseur (souris) et sous le doigt à chaque coup (téléphone). La pelle 🪏 (2024)
	-- s'affiche en carré vide dans Roblox (vérifié dans Studio le 2026-12-01) : pioche.
	cursorEmoji = "⛏️",
	baseTime = 15, -- secondes d'une fouille au début (retour de l'auteur 2026-12-01 : plus court)
	-- Coups « par éclats » (dessin de l'auteur 2026-12-01) : chaque bloc est coupé en grains × grains ;
	-- un coup casse un rectangle d'éclat dans la couche visible à l'endroit tapé et montre la couche
	-- d'en dessous. Surface d'un éclat ≈ dégâts ÷ PV de la couche × grains² (même travail qu'avant :
	-- 1,25 de dégâts sur des couches de 2 PV = 10 grains sur les 16 d'un bloc).
	baseDamage = 1.25,
	grains = 4, -- grains par côté de bloc
	maxChunkSide = 10, -- côté maximal d'un éclat, en grains
	critArea = 2.5, -- Lucky Strike : éclat × 2,5 (au moins un bloc et demi) qui descend jusqu'au fond
	-- Power Dig I..IV (demande de l'auteur 2026-12-03 : « parfois elle casse 2 petits carrés, c'est ça qui casse tout ») :
	-- un coup ne cassait que les grains de l'éclat restés à la couche tapée ; sur un sol en escalier il n'en restait que
	-- 2 ou 3. Chaque niveau de Power Dig enlève peu à peu les petits coups :
	-- fill[n] = part des grains encore fermés de l'éclat qui perdent une couche à coup sûr (complétée avec les grains
	-- des autres couches, les plus hauts d'abord : le sol s'aplanit) ; areaMin[n] = taille minimale de l'éclat (× la
	-- taille normale, tirée jusqu'à × 1,25 ; 0,8 sans Power Dig) ; shape[n] = écart des proportions (0,75 à 1,3 sans
	-- Power Dig : un éclat long et fin en devient moins probable). Coups du joueur seulement (pas les ouvriers).
	-- Sim (tools/sim/dig_power_sim.py, 150 coups au hasard) : caisses sorties monde 3 = 92 % → 100 % et monde 4 = 22 %
	-- → 78 % à Power Dig IV ; coups de 3 grains ou moins 7 % → 1 %.
	powerDig = {
		fill = { 0.4, 0.6, 0.8, 1 },
		areaMin = { 0.9, 1, 1.05, 1.1 },
		shape = { { 0.8, 1.2 }, { 0.85, 1.15 }, { 0.9, 1.1 }, { 0.95, 1.05 } },
	},
	revealShare = 0.8, -- une caisse sort quand 80 % de sa surface est dégagée (pas de chasse aux derniers grains)
	maxHitsPerSecond = 14, -- anti-autoclicker
	looseArtifactChance = 0, -- artefact enterré seul, sans caisse : désactivé (on ne trouve un objet qu'en ouvrant une caisse)
	-- La 6e caisse sortie du sable est au moins Rare (demande de l'auteur 2026-12-01) : la fouille qui
	-- peut l'atteindre contient une caisse Rare ; si le joueur la rate, la suivante en contient une aussi.
	guaranteedRareCrate = 6,
	-- Type des caisses enterrées : les mêmes poids dans tous les mondes (décision de l'auteur 2026-12-03) ; c'est le
	-- nombre de caisses par fouille (Config.Regions[i].boxCount) qui monte d'un monde à l'autre
	crateWeights = { Basic = 60, Rare = 27, Epic = 10, Legendary = 3 },
}

-- COUPS DE POUCE DU DÉBUT (demande de l'auteur 2026-12-02 : faciliter le début) : la `rareOpen`-ième caisse ouverte
-- donne au moins un objet Rare (de son monde, un pas encore trouvé d'abord) ; une fois le monde `epicRegion` débloqué,
-- sa `epicDig`-ième fouille contient une caisse Epic (si le joueur la rate, la suivante aussi) et cette caisse, une fois
-- ouverte, donne l'objet Epic de ce monde. Une seule fois par partie (data.stats, gardé au prestige).
Config.StartGifts = { rareOpen = 4, epicRegion = 2, epicDig = 2 }

-- TUTORIEL (la boucle du jeu) : 0 creuser → 1 poser la caisse → 2 l'ouvrir → 3 poser l'objet →
-- 4 acheter une compétence (Research) → 5 toucher les bulles au-dessus des visiteurs (Tap the Visitor : la 1re avec le
-- jeu figé, caméra sur le visiteur et écran assombri sauf la bulle ; puis 2 autres visiteurs proches ont aussitôt une
-- bulle et attendent qu'on les touche ; Config.WishLessonTaps bulles en tout) → 6 prendre le cadeau DAYPASS de la place
-- (Claim the Gift : le jour 1 donne de quoi payer la foreuse) → 7 acheter la 1re foreuse (Buy a Drill) → 8 re-creuser
-- → 9 terminé.
-- Funnel d'arrivée allégé (décision de l'auteur 2026-12-03 : « le début est trop intense, trop d'informations ») :
-- « Go Practice » et « Collect Money » retirées (la zone gaming est verrouillée jusqu'au prestige 1 ; l'argent se
-- ramasse en passant, et le rappel COLLECT MONEY! existe après le tutoriel). Sauvegardes tutorialV 8.
-- 2026-12-03 (demande de l'auteur) : à la fin, « aller dans la gestion du musée » (menu My Museum du totem) en citant
-- l'objectif : passer le prestige 1 (étape 9 = Config.TutorialMuseum, finie en touchant la ligne Prestige du menu,
-- remote TutorialMuseum). Sauvegardes tutorialV 9.
Config.TutorialWish = 5
Config.TutorialGift = 6
Config.TutorialDrill = 7
Config.TutorialRedig = 8
Config.TutorialMuseum = 9
Config.TutorialDone = 10
Config.WishLessonTaps = 3 -- bulles à toucher dans la leçon (tutoriel « Tap the Visitor » et parcours après le prestige 1)

-- PARCOURS APRÈS LE PRESTIGE 1 (demande de l'auteur 2026-12-01, refait le 2026-12-03) : tout a été remis à zéro,
-- on guide le joueur vers ce qui est nouveau ou à refaire. data.tour : 0 = aucun, puis les étapes ci-dessous,
-- `done` = fini. Do Research → Go Find Treasure (puis Open the Crate et Place the Treasure tant qu'une caisse ou un
-- trésor attend : une seule étape côté serveur) → Go Practice (la zone gaming se débloque pour presque rien, puis
-- s'asseoir) → Tap the Visitor (assis sur le canapé : on s'entraîne ET on touche les bulles, qui rapportent) →
-- Buy an Upgrade → Go Find Treasure. Les foreuses et l'étage 1 sont laissés aux notifications (NEW DRILL!,
-- Floor 1 unlocked!) ; le Crate Shop et le reste, le joueur les découvre (décision de l'auteur 2026-12-03).
Config.Tour = { research = 1, dig = 2, practice = 3, wish = 4, upgrade = 5, redig = 6, done = 7 }

-- DÉPLACEMENT : plus de sprint (bouton 🏃 et Maj retirés, décision de l'auteur 2026-12-03) ; une seule
-- vitesse, entre l'ancienne marche (16) et l'ancien sprint (30)
Config.Move = { walkSpeed = 23 }

-- VILLE (la carte elle-même est dans tools/BuildMap.luau) ----------------------
Config.City = {
	walkwaySpeed = 20, -- studs/s : un tour du tapis ≈ 33 s
	digZoneMargin = 6, -- studs de tolérance autour du bac (décalage réseau)
	-- Stands : anneau au sol devant le comptoir ; y entrer ouvre le menu, en sortir le ferme
	shopZoneRadius = 7,
	-- Teintes de peau des vendeurs des stands (CityService)
	keeperSkins = { Color3.fromRGB(245, 205, 48), Color3.fromRGB(160, 110, 75), Color3.fromRGB(255, 210, 175) },
	keeperScale = 1.4, -- le buste dépasse du comptoir (4 studs)
	-- id du stand → menu du client (Daily = le cadeau géant des récompenses quotidiennes, qui remplace le bouton DAYPASS)
	stallPanels = { Upgrades = "upgrades", Sell = "sell", BoxShop = "crates", Daily = "daily" },
}

-- STAND CRATE SHOP : acheter une caisse déjà obtenue au moins une fois (type + monde, mondes débloqués).
-- Depuis le 2026-12-03 (demande de l'auteur), payée en tokens SEULEMENT (Config.Tokens.crate) : le prix en
-- dollars ci-dessous n'est plus encaissé (il sert encore à savoir si la caisse est en vente, et au journal de
-- test). Ancien prix en dollars = valeur moyenne d'un objet tiré × valueMult du monde ×
-- multiplicateur de revenu × priceFactor de la caisse × growth^achats (monde 1, sans bonus, 1er achat :
-- Basic $150, Rare $600, Epic $4K, Legendary $55K).
-- Prix « ronds » des stands (retour de l'auteur 2026-12-01) : 2 chiffres significatifs, le 2e valant 0 ou 5
-- (556 → 550, 1 202 → 1 000, 3 744 → 3 500, 14 400 → 15 000). En dessous de 10 : entier.
function Config.RoundPrice(x, fine)
	if x < 10 then
		return math.max(1, math.floor(x + 0.5))
	end
	-- 5 sur le 2e chiffre ; `fine` : 2 chiffres pleins (le prix qui monte de 15 % se voit à chaque achat)
	local step = 10 ^ math.floor(math.log10(x)) / (fine and 10 or 2)
	return math.max(step, math.floor(x / step + 0.5) * step)
end

Config.CrateShop = {
	-- Secondes de revenu de l'objet moyen tiré : une caisse se rembourse en `priceFactor` secondes d'exposition.
	-- Plus la caisse est rare, plus c'est long (retour de l'auteur 2026-12-01 : la Legendary était bien trop
	-- bon marché, une place du musée vaut plus avec un objet rare) : 1 min, 2 min, 5 min, 15 min.
	priceFactor = { Basic = 60, Rare = 120, Epic = 300, Legendary = 900 },
	-- Prix × growth^n, n = caisses de ce type et de ce monde déjà achetées dans la partie (data.crateBuys,
	-- remis à zéro au prestige) : 10 achats ≈ ×4, 20 achats ≈ ×16.
	growth = 1.15,
	maxBag = 25, -- caisses dans le sac au plus (comme les foreuses)
	minTutorial = Config.TutorialDone,
}

-- STAND SELL : vendre un objet de l'inventaire (pas posé). Il reste « trouvé » dans l'Index ; s'il ressort
-- d'une caisse, il revient dans la barre. Prix = `seconds` secondes de ce qu'il rapporterait exposé.
Config.Sell = {
	seconds = 60, -- exposé, l'objet rapporte autant en 1 min : vendre sert à faire de la place, pas à s'enrichir
	minTutorial = 4, -- pas de vente avant d'avoir posé son premier objet (étape 3 du tutoriel)
	-- Caisses du sac vendues sans les ouvrir (demande de l'auteur 2026-12-03) : prix = valeur moyenne de vente d'un
	-- trésor tiré (niveau 1, mêmes `seconds`) × crateFactor. 1 = autant qu'ouvrir puis vendre (provisoire, à valider)
	crateFactor = 1,
}

-- MUSÉE --------------------------------------------------------------------
Config.Museum = {
	-- Plus de visiteurs qui paient moins chacun (retour de l'auteur 2026-12-01) : 4 visiteurs/s, chacun paie
	-- `visitorPay` (le quart) de la valeur de l'objet. visitorPay / visitorInterval = 1 : un Common rapporte toujours $1/s.
	visitorInterval = 0.25, -- secondes entre deux visiteurs (avant bonus)
	visitorPay = 0.25, -- part de la valeur d'un objet payée par un visiteur
	-- Visiteurs montrés dans le musée (les autres paient sans être affichés) : la foule grandit avec l'affluence
	-- (demande de l'auteur 2026-12-01 : plus de monde dans le musée), voir Config.MuseumCrowd
	crowdMin = 10,
	crowdPerDouble = 6,
	maxVisibleVisitors = 36,
	visitorSpeed = 7,
	-- Visiteurs MONTRÉS : un toutes les `showEvery` s, toujours le même rythme (retour de l'auteur 2026-12-02 : ils
	-- arrivaient par vagues) ; les autres paient sans être affichés (le revenu ne change pas)
	showEvery = 1,
	wishInterval = 12,
	-- Joueur assis au canapé de la zone gaming : une bulle toutes les 4,5 s au lieu de 12 (demande de l'auteur
	-- 2026-12-02 : ça donne envie d'aller s'entraîner ; 6 s → 4,5 s le 2026-12-03)
	wishIntervalPractice = 4.5,
	-- Au canapé, chance que 2 bulles apparaissent d'un coup (auteur 2026-12-03 : « une fois sur 3, une fois sur 4 »)
	wishDoubleChancePractice = 0.3,
	wishReward = 50, -- secondes de revenu de l'artefact voulu (au rythme de base)
	boostMult = 2,
	boostTime = 20,
	-- valeur × 3 par niveau : niveau 2 = × 3, niveau 3 (max) = × 9 (demande de l'auteur 2026-12-03 : « monter un objet
	-- de niveau doit être vraiment important, × 3, × 4 » ; avant : × 1,55, niveau 3 = × 2,4). Rythme gardé tel quel
	-- (prix pas recalés) : Prestige 2 vers 4 h de jeu au lieu de plus de 8 h (tools/sim/economy_sim_v5.py)
	levelMult = 3,
	offlineCapHours = 4,
	offlineRate = 0.5,
}

-- RÉCOLTE (demande de l'auteur 2026-12-01) : l'argent des visiteurs s'empile sur chaque trésor posé (étiquette
-- « 💰 $X » au-dessus, « +$X/s » dessous) ; le joueur le ramasse en passant à moins de `radius` studs du trésor
-- (même étage). Aimant (payé en dollars du jeu, 5 niveaux, remis à zéro au prestige ; demande de l'auteur
-- 2026-12-01) : le corps du joueur attire l'argent de tous les trésors à moins de `magnet[n].radius` studs ;
-- le dernier niveau (radius = 0) prend tout l'étage. Aimant géant (gamepass du Store `giantMagnet`, 2026-12-02) :
-- pas d'aimant automatique, seulement `radius` en frôlant un trésor (décision de l'auteur 2026-12-03 : les pièces
-- attirées sans arrêt, ce n'est pas beau) ; un
-- toucher sur le bouton 🧲 « Collect » ramasse tout le musée, d'où qu'on soit (remote CollectAll, au plus une fois
-- par `giantCooldown` s).
Config.Collect = {
	radius = 7,
	tick = 0.15, -- secondes entre deux vérifications côté serveur
	-- Un niveau de plus par prestige, gardé au prestige (décision de l'auteur 2026-12-02) : `minPrestige` = prestige
	-- qu'il faut avoir fait. Prix conséquents pour l'argent de ce prestige (≈ 0,1 % du prix du prestige suivant ;
	-- au prestige 1 on gagne vite des milliards : 1T)
	magnet = {
		{ price = 1.5e3, radius = 11, minPrestige = 0 },
		{ price = 1e12, radius = 16, minPrestige = 1 },
		{ price = 3e19, radius = 22, minPrestige = 2 },
		{ price = 5e26, radius = 30, minPrestige = 3 },
		{ price = 5e31, radius = 0, minPrestige = 4 }, -- tout l'étage
	},
	giantCooldown = 1,
	giantChoice = 6, -- valeur de data.magnetUse quand le joueur a choisi l'aimant géant
}

-- Aimant en service (menu des aimants, demande de l'auteur 2026-12-02 : on choisit l'aimant avec lequel on joue).
-- `owned` = niveau acheté (data.magnet), `use` = choix du joueur (data.magnetUse : 1 à 5, `giantChoice`, nil = le
-- meilleur), `giant` = aimant géant possédé. Renvoie le niveau en service (0 = aucun) et si l'aimant géant est en service.
function Config.MagnetInUse(owned, use, giant)
	owned = owned or 0
	if giant and (use == nil or use == Config.Collect.giantChoice) then
		return owned, true
	end
	if type(use) == "number" and use >= 1 and use <= owned then
		return use, false
	end
	return owned, false
end

-- RETOUR APRÈS UNE DÉCONNEXION (décisions de l'auteur 2026-12-01) : l'argent gagné hors ligne (Museum.offlineCapHours à
-- offlineRate) est posé sur chaque trésor ; une fenêtre « Welcome back! » annonce le total : COLLECT emmène au musée
-- pour le ramasser à pied, x2 double la part de chaque trésor contre un produit Robux (developer product
-- `doubleProductId`, 0 = bouton caché ; `doublePrice` = prix affiché, à régler aussi sur le Creator Hub).
Config.Offline = { minSeconds = 60, doubleProductId = 3739140792, doublePrice = 25 } -- 25 R$ : décision de l'auteur 2026-12-03

-- DEMANDE DE FAVORI (demande de l'auteur 2026-12-03) : fenêtre Roblox « ajouter aux favoris »
-- (AvatarEditorService:PromptSetFavorite), une seule fois par moment fort, jamais si le jeu est déjà en favori :
-- prestige `prestige` acheté, premier trésor Legendary posé au musée, monde `world` débloqué (1T $).
-- Affichée quand l'écran est calme (pas de fouille, caisse, menu, cérémonie) depuis `delay` s ; abandonnée après `maxWait` s.
Config.Favorite = { prestige = 1, world = 4, delay = 2.5, maxWait = 180 }

-- OBJETS POSÉS « échelle musée » : les proportions réelles sont gardées (un fauteuil reste plus grand qu'un téléphone),
-- mais tout est agrandi (studsPerMeter) et chaque objet a une taille minimale selon sa rareté (index = rang 1..4),
-- pour qu'on le reconnaisse depuis l'entrée du musée. maxSize : plus grande dimension maximale.
Config.Display = { studsPerMeter = 12, minByRank = { 2.6, 2.9, 3.2, 3.4 }, maxSize = 6, defaultSize = 0.3 }
-- Socle cube : couleur de la rareté de l'objet (le blanc disparaissait sur le sol blanc), liseré lumineux dès Epic.
-- top = largeur max d'un objet. Hauteur 2,5 → 3,3 (retour de l'auteur 2026-12-03 : « un peu plus carré »), pour la
-- place du badge 🌍 + numéro du monde sur ses côtés (Visuals.pedestal).
Config.Pedestal = { size = 3.6, height = 3.3, top = 3.4, glowFromRank = 3 }

-- PLACEMENT LIBRE au sol (repère local du sol du musée, en studs ; un objet par case, sur son socle)
Config.Place = {
	grid = 4, -- pas de la grille
	halfW = 32, -- x de -32 à 32 (sol de 70 de large)
	halfD = 28, -- z de -28 à 28 (sol de 60 de profondeur)
	-- Cases réservées : sous la trappe des visiteurs (centre), entrée, ascenseur (coin avant gauche) et ancienne place
	-- de l'ascenseur (coin arrière). `why` : raison montrée au joueur quand il vise une de ces cases
	reserved = {
		{ x0 = -4, x1 = 4, z0 = -4, z1 = 4, why = "Keep the center free for visitors!" },
		-- Entrée : la file d'attente entre par là (Config.Queue.door)
		{ x0 = -4, x1 = 4, z0 = -32, z1 = -24, why = "Keep the door free for visitors!" },
		-- Ascenseur dans le coin avant gauche (vu de la place, côté du totem ; demande de l'auteur 2026-12-03 : sur le
		-- chemin dès l'entrée), à l'ancienne place de l'icône Prestige
		{ x0 = 24, x1 = 32, z0 = -28, z1 = -20, why = "That's the elevator spot!" },
		-- Ancienne place de l'ascenseur (coin arrière) : gardée réservée pour ne pas décaler les places des trésors
		{ x0 = -36, x1 = -24, z0 = 20, z1 = 32, why = "Keep this corner free!" },
	},
	cooldown = 0.12, -- secondes entre deux poses
}
Config.Elevator = { x = 28, z = -24, size = 8, useRange = 14 }

-- FILE D'ATTENTE devant le musée (demande de l'auteur 2026-12-01) : elle montre l'affluence. Les visiteurs
-- entrent par la porte (`door`, case de la grille), visitent, puis repartent par la trappe du toit.
-- Repère local du sol du musée (z < -30 = l'allée devant l'entrée). Serpentin de `lanes` rangées de `perLane`
-- places, à droite de l'allée vu de la place ; la tête est à (headX, z0). Panneau des chiffres juste derrière.
-- Plus de monde (demande de l'auteur 2026-12-01) : 3 rangées de 16, serrées, dans la cour de 15 studs.
Config.Queue = {
	maxPeople = 48,
	perLane = 16,
	spacing = 1.9,
	headX = -10,
	z0 = -33,
	laneGap = 3.4,
	door = { x = 0, z = -28 },
	-- 2026-12-02 (retour de l'auteur : « pas de vagues, c'est constant ; la file se remplit petit à petit ») : une
	-- personne de plus dans la file au plus toutes les `refill` s (deux fois plus vite qu'il n'en sort : `showEvery`)
	refill = 0.5,
	base = 8, -- personnes dans la file sans bonus de visiteurs
	perTenPct = 1, -- + 1 personne par tranche de +10 % de visiteurs
}
-- Longueur de la file : elle MONTRE le % de visiteurs en plus (décision de l'auteur 2026-12-02) : 8 personnes sans
-- bonus, +1 par tranche de +10 % (rythme de base = 60 / Config.Museum.visitorInterval visiteurs/min), 48 au plus
function Config.QueueLength(vpm)
	if not vpm or vpm <= 0 then
		return 0
	end
	local Q = Config.Queue
	local bonusPct = (vpm / (60 / Config.Museum.visitorInterval) - 1) * 100
	return math.clamp(Q.base + math.floor(math.max(0, bonusPct) / 10 * Q.perTenPct + 0.5), 1, Q.maxPeople)
end
-- Nombre de visiteurs montrés en même temps dans le musée : 240/min = 22, +6 à chaque doublement (36 au plus)
function Config.MuseumCrowd(vpm)
	local M = Config.Museum
	if not vpm or vpm <= 0 then
		return 0
	end
	return math.clamp(math.floor(M.crowdMin + M.crowdPerDouble * math.log(vpm / 60, 2)), M.crowdMin, M.maxVisibleVisitors)
end
-- Place n° i de la file (1 = tête) : x, z dans le repère du sol du musée
function Config.QueueSlot(i)
	local Q = Config.Queue
	local lane, k = (i - 1) // Q.perLane, (i - 1) % Q.perLane
	if lane % 2 == 1 then
		k = Q.perLane - 1 - k
	end
	return Q.headX - k * Q.spacing, Q.z0 - lane * Q.laneGap
end

-- ZONE GAMING (à gauche du musée vu de la place, demande de l'auteur 2026-12-01, style « poste
-- d'entraînement » de sa vidéo) : on s'assoit sur le canapé et on joue à la console ; chaque seconde donne des
-- points d'entraînement (« +20 🍀 »). NIVEAUX (décision de l'auteur 2026-12-01 : chance trop forte, il faut
-- s'entraîner longtemps et monter beaucoup en niveau) : 60 points pour passer le niveau 1, puis × levelGrowth à
-- chaque niveau ; chaque niveau = +luckPerLevel de chance. Barre de progression du niveau sur la télé et dans le HUD
-- (assis). Repères (0,5 %/niveau) : Old TV 5 min = Lv 19 (+9,5 %), 2 h = Lv 42 (+21 %) ; Golden Setup 2 h = Lv 82
-- (+41 %) ; l'ancien calcul donnait 2 à 3 fois plus. La pastille jaune à côté améliore l'installation (argent du
-- jeu) : plus de points par seconde. Points et installation sont gardés au prestige.
-- Prix étalés jusqu'au prestige 3 (demande de l'auteur 2026-12-01 ; simulation v4, joueur moyen : au max vers 6 h 20).
-- RÈGLE COMMUNE DES AMÉLIORATIONS (décision de l'auteur 2026-12-02 : « chaque chose qui peut être améliorée doit
-- être calée sur le même taux ») : stand Upgrades, installation de la zone gaming et foreuses suivent la même courbe.
-- Prix en SECONDES DE REVENU (× revenu/s de référence du joueur). Chaque chose a `steps` achats pour aller au bout ;
-- le prix monte de growth = ratio^(1/steps) à chaque achat, si bien que :
--   - tout aller au bout coûte `maxSeconds` de revenu (4 h), quelle que soit la chose ;
--   - 25 % / 50 % / 75 % du chemin coûtent ≈ 10 min / 35 min / 1 h 35 de revenu, partout ;
--   - le dernier achat coûte `ratio` fois le premier.
-- Repères : foreuse (9 achats) 3 min → 80 min ; gaming (24) 69 s → 39 min ; Upgrades (200 = +65 %) 8 s → 4 min.
Config.Leveling = { maxSeconds = 4 * 3600, ratio = 34 }
-- Prix du (k + 1)-ième achat (k = achats déjà faits, à partir de 0) d'une chose qui en compte `steps`, en dollars
-- pour un revenu de référence `ref` $/s. Au-delà de `steps` (Upgrades sans maximum), la courbe continue.
function Config.LevelCost(k, steps, ref)
	local L = Config.Leveling
	local g = L.ratio ^ (1 / steps)
	local first = L.maxSeconds * (g - 1) / (L.ratio - 1)
	return math.max(1, math.floor((tonumber(ref) or 0) * first * g ^ math.max(0, k) + 0.5))
end

Config.Practice = {
	tick = 1,
	levelBase = 60, -- points pour passer du niveau 0 au niveau 1
	levelGrowth = 1.15, -- chaque niveau demande 15 % de points de plus que le précédent
	luckPerLevel = 0.005, -- +0,5 % de chance par niveau
	ringRadius = 7, -- entrer dans le cercle en pointillés assoit le joueur sur son canapé
	seatCooldown = 3, -- secondes après avoir sauté du canapé avant d'y être rassis
	-- INSTALLATION À NIVEAUX (retour de l'auteur 2026-12-01 : l'améliorer 4-5 fois sur une session de 10-30 min) :
	-- niveaux 1 à setupMax ; gain = 20 × setupGain ^ (niveau - 1) points/s ; le décor change tous les setupPerTier
	-- niveaux (tiers ci-dessous). Prix en secondes de revenu, comme le stand Upgrades (Config.SetupCost), calculé sur
	-- le meilleur revenu de toutes les parties (data.peakEver : l'installation est gardée au prestige) ; prix = règle
	-- commune (Config.LevelCost, setupMax - 1 achats), au moins setupMin dollars de référence/s (partie neuve : jamais $0).
	-- 2026-12-02, retour de l'auteur (« j'ai amélioré 4 fois et ça ne faisait pas trop de différence ») : moins de
	-- niveaux mais de plus grosses marches. 25 niveaux au lieu de 100, × 1,25 points/s par niveau au lieu de × 1,06
	-- (4 achats : 20 → 49 points/s au lieu de 20 → 25 ; Lv 25 ≈ 4 200/s), chaque achat plus cher (règle commune sur
	-- 24 achats : 69 s → 39 min de revenu, au lieu de 16 s → 9 min), nouveau décor tous les 4 niveaux, et chaque niveau
	-- multiplie la chance de l'entraînement : × (1 + setupLuck × (niveau - 1)) (4 achats : × 1,4 ; Lv 25 : × 3,4),
	-- visible aussitôt sur la télé. Anciennes parties (100 niveaux) converties à gain égal (`sv` = 2, PracticeService).
	-- 2026-12-02, décision de l'auteur (remplace la ligne ci-dessus sur la chance et le meilleur revenu de toutes les
	-- parties) : l'installation ne donne QUE des points d'entraînement par seconde (la chance ne monte qu'en jouant :
	-- plus de multiplicateur, setupLuck = 0) ; prix FIXES (`price` ci-dessous, Config.SetupCost) ; au prestige elle est
	-- verrouillée (data.practice.locked) et se rachète (déblocage = `base` de la partie), comme une foreuse.
	-- 2026-12-03, décision de l'auteur (remplace la ligne ci-dessus) : l'installation est GARDÉE au prestige (plus de
	-- rachat) et chaque prestige ouvre `setupMax` niveaux de plus (Config.SetupMax : 25 au prestige 1, 50 au 2, 75 au
	-- 3…), même rythme (× setupGain points/s et × 2 de prix par niveau, prix × RunScale : voir Config.SetupCost). Les
	-- points d'entraînement (la chance) repartent toujours à zéro au prestige. Le décor reste le dernier (Golden Setup).
	-- 2026-12-03, décision de l'auteur (remplace le plafond ci-dessus : « je ne veux pas qu'il soit bloqué à 25 ») : PLUS
	-- DE PLAFOND, comme « Buy an Upgrade » : on peut toujours acheter le niveau suivant, c'est le prix (× 2 par niveau,
	-- pour × 1,25 points/s) qui freine. Chaque prestige décale la courbe de `setupPerPrestige` niveaux (Config.SetupCost :
	-- le niveau 26 au prestige 2 coûte le prix du niveau 1 au prestige 1 × RunScale), puisque l'installation est gardée.
	-- Repère (partie de l'auteur, 54 B$/s à la fin du prestige 1) : Lv 25 = 37 s de revenu, Lv 28 = 2 min 30, Lv 30 = 20 min,
	-- Lv 32 = 1 h 20 → environ Lv 28-31 avant le prestige 2 au lieu de 25.
	-- 2026-12-03 (soir), retour de l'auteur après son prestige 2 (remplace « GARDÉE au prestige » ci-dessus) : « la zone
	-- gaming n'a pas reset comme les Buy an Upgrade, la chance non plus » (installation au niveau 53 gardée : 0 → 36
	-- niveaux d'entraînement en 8 s). Au prestige, l'installation repart au NIVEAU 1 (déverrouillée, pas de rachat,
	-- comme Buy an Upgrade) avec les points (donc la chance) ; seuls les boss battus restent. Prix FIXES : même courbe
	-- à chaque partie × RunScale (plus de décalage : setupPerPrestige = 0, gardé pour la simulation).
	-- 2026-12-03 (nuit), décision de l'auteur (« améliorable à la manière des Buy an Upgrade : j'ai monté 90 niveaux sur
	-- Buy an Upgrade, pas du tout pareil avec la zone d'entraînement ») : MÊME COURBE QUE BUY AN UPGRADE à partir du
	-- prestige 1 (price[2] = $20K × 1,12 par niveau, × RunScale) au lieu de × 2 par niveau ; en échange, petites marches :
	-- × 1,05 points/s par niveau au lieu de × 1,25 (Lv 28 = 75/s, Lv 90 ≈ 1 500/s, Lv 120 ≈ 6 600/s) ; nouveau décor
	-- tous les 20 niveaux (Golden Setup au Lv 101) ; achat en appui court (`holdTime` = 0) pour enchaîner les niveaux.
	-- Sauvegardes d'avant (`sv` = 2, × 1,25) converties une fois à gain égal (`sv` = 3, PracticeService).
	setupPerPrestige = 0, -- décalage de la courbe de prix à chaque prestige (0 depuis que l'installation repart au niveau 1)
	setupMaxCap = 1000, -- garde-fou technique seulement (prix inatteignable bien avant)
	setupPerTier = 20,
	setupGain = 1.05,
	setupLuck = 0,
	-- appui sur la pastille « Upgrade » : plus de `holdTime` à part, appui long Config.HoldTime (0,8 s) comme les autres
	-- achats du monde (retour de l'auteur 2026-12-03 : « le bouton d'amélioration de la zone gaming n'a pas le délai de
	-- 0,8 s » ; avant : holdTime = 0, appui court)
	-- PRIX FIXES (2026-12-02, Config.SetupCost) : partie avant le prestige 1 = $70 × 2^niveau ($140, $280, $560, $1.1K…,
	-- 4 ou 5 achats dans la 1re partie) ; à partir du prestige 1 : MÊME COURBE (× 2 par niveau), départ calé sur le revenu
	-- du début de cette partie (retour de l'auteur 2026-12-02 : ≈ $4K/s au début du prestige 1, $1B était inabordable) :
	-- déblocage $60K, puis $120K, $240K, $480K… ($1T au niveau 25).
	-- (2026-12-03, nuit : price[2] = courbe de Buy an Upgrade, voir plus haut ; avant : { base = 60e3, growth = 2 })
	price = { { base = 70, growth = 2 }, { base = 20e3, growth = 1.12 } },
	-- 2026-12-03, décision de l'auteur (funnel d'arrivée allégé) : zone gaming VERROUILLÉE avant le prestige 1 (cadenas
	-- « 🔒 Prestige 1 », boss compris) ; ensuite elle se débloque pour presque rien (`unlock` dollars × RunScale : $1K au
	-- prestige 1, ≈ quelques secondes de revenu ; étape « Go Practice » du parcours), puis les niveaux suivent price[2].
	-- (price[1], la courbe de la partie d'avant le prestige 1, ne sert plus.)
	minPrestige = 1,
	unlock = 1e3,
	-- Télé : la même à tous les niveaux (largeur de l'écran en studs ; retour de l'auteur 2026-12-03 : en grandissant
	-- avec le décor elle cachait les visiteurs) ; seul le canapé prend les couleurs du décor (`couch`, `neon`).
	tvScreen = 5,
	tiers = {
		{ name = "Old TV", gain = 20, price = 0, couch = Color3.fromRGB(150, 96, 70), neon = Color3.fromRGB(255, 200, 120) },
		{ name = "Flat Screen", gain = 60, price = 1e3, couch = Color3.fromRGB(70, 110, 200), neon = Color3.fromRGB(80, 200, 255) },
		{ name = "Gamer Couch", gain = 200, price = 1e7, couch = Color3.fromRGB(120, 60, 200), neon = Color3.fromRGB(200, 90, 255) },
		{ name = "RGB Setup", gain = 600, price = 1e12, couch = Color3.fromRGB(30, 30, 40), neon = Color3.fromRGB(80, 255, 120) },
		{ name = "Mega Screen", gain = 2000, price = 1e17, couch = Color3.fromRGB(200, 40, 70), neon = Color3.fromRGB(255, 70, 110) },
		{ name = "Golden Setup", gain = 6000, price = 3e21, couch = Color3.fromRGB(235, 180, 40), neon = Color3.fromRGB(255, 230, 90) },
	},
}
-- Niveau d'entraînement atteint avec `points` points cumulés, points faits dans le niveau en cours et points
-- demandés pour le finir (barre de progression)
function Config.PracticeLevel(points)
	local P = Config.Practice
	local g, b = P.levelGrowth, P.levelBase
	points = math.max(0, tonumber(points) or 0)
	local level = math.floor(math.log(1 + points * (g - 1) / b) / math.log(g) + 1e-9)
	local start = b * (g ^ level - 1) / (g - 1)
	local need = b * g ^ level
	if points - start >= need then -- (arrondi du logarithme)
		level += 1
		start += need
		need *= g
	end
	return level, math.max(0, points - start), need
end
-- Installation de la zone gaming : décor (1 à #tiers), points par seconde, prix pour passer au niveau `level` + 1
function Config.SetupTier(level)
	local P = Config.Practice
	return math.clamp(1 + math.floor((level - 1) / P.setupPerTier), 1, #P.tiers)
end
function Config.SetupGain(level)
	local P = Config.Practice
	return math.floor(P.tiers[1].gain * P.setupGain ^ (level - 1) + 0.5)
end
-- Prix pour passer du niveau `level` au suivant (level = 0 : déblocage après un prestige), PRIX FIXES (décision de
-- l'auteur 2026-12-02 : « pas indexé sur le revenu, sa propre courbe ») : Config.Practice.price[run] = { base, growth }
-- (run = partie du prestige, Config.PriceRun) × Config.RunScale(prestige) au-delà.
function Config.SetupCost(level, prestige)
	local P = Config.Practice
	if (tonumber(level) or 0) <= 0 then
		return Config.RoundPrice(P.unlock * Config.RunScale(prestige), true) -- déblocage (2026-12-03)
	end
	local c = P.price[Config.PriceRun(prestige)]
	-- niveaux ouverts par CE prestige : même courbe que ceux du prestige 1 (niveau 26 au prestige 2 = prix du niveau 1
	-- au prestige 1 × RunScale) ; un niveau d'avant pas encore acheté coûte moins (exposant négatif)
	local k = (tonumber(level) or 0) - P.setupPerPrestige * math.max(0, (tonumber(prestige) or 0) - 1)
	return Config.RoundPrice(c.base * c.growth ^ k * Config.RunScale(prestige), true)
end
-- Niveau maximal de l'installation : plus de plafond par prestige depuis le 2026-12-03 (le prix freine), seulement
-- le garde-fou technique setupMaxCap. (`prestige` gardé pour les appels existants.)
function Config.SetupMax(_prestige)
	return Config.Practice.setupMaxCap
end
-- Multiplicateur de la chance d'entraînement donné par le niveau de l'installation (1 au niveau 1)
function Config.SetupLuckMult(setup)
	local P = Config.Practice
	local lv = math.clamp(math.floor(tonumber(setup) or 1), 1, P.setupMaxCap)
	return 1 + P.setupLuck * (lv - 1)
end
-- Chance gagnée sur le canapé : niveau d'entraînement × luckPerLevel × multiplicateur de l'installation
function Config.PracticeLuck(points, setup)
	return Config.Practice.luckPerLevel * (Config.PracticeLevel(points)) * Config.SetupLuckMult(setup)
end

-- BOSS DE LA ZONE GAMING (demande de l'auteur 2026-12-03, docs/retours/2026-12-02-session-de-jeu/17_boss_zone_gaming.md) :
-- chaque point gagné sur le canapé s'ajoute AUSSI au compteur 🎮 (data.gaming.power), un nombre à part qui ne se remet
-- jamais à zéro (l'entraînement, lui, repart à zéro au prestige). Arène sur la place de la ville : 4 boss, chacun avec
-- son écran ; compteur ≥ seuil (`need`) = boss battu (pas de hasard, décision de l'auteur). 1re victoire = bonus
-- permanent, gardé au prestige (data.gaming.beaten["i"] = true). Noms parodiques choisis par l'auteur.
-- Seuils calés sur tools/sim/economy_sim_v5.py (joueur moyen 30 min/jour, ~40 s de canapé toutes les 10 min) :
-- 20K ≈ jour 2, 250K ≈ jour 4, 1M ≈ jour 8, 5M ≈ jour 21-29 (vers le prestige 4).
-- 2026-12-03, décision de l'auteur (session de jeu : THARNOS battu dès le prestige 1) : boss n battable PENDANT le
-- prestige n, avec l'installation qui gagne 25 niveaux par prestige (Config.SetupMax) : seuil ≈ 30 min de canapé au
-- milieu de la partie n (installation au niveau 25 × (n − 1) + 12), soit 6 à 7 h de canapé au maximum de la partie
-- d'avant. Les boss ne reviennent pas.
-- (Seuils calés avec l'ancien plafond de 25 niveaux par prestige : sans plafond, quelques niveaux de plus par partie
-- (× 1,25 points/s chacun) peuvent avancer un peu les boss ; décision de l'auteur 2026-12-03 : seuils gardés tels quels.)
-- reward.kind : visitors (× visiteurs), luck (× chance, comme le boost x5 : (1 + chance) × mult − 1), drillLuck (× chance
-- des foreuses seulement : leurs taux de rareté), worker (+ n ouvriers pendant les fouilles, même avant le monde 3)
-- 2026-12-03 (nuit), décision de l'auteur : seuils remis à 25K / 500K / 50M / 500M (avant : 20K / 100M / 30B / 8T).
Config.Bosses = {
	{ name = "BOWSBLOX", difficulty = "EASY", color = Color3.fromRGB(120, 230, 90), need = 25e3,
		reward = { kind = "visitors", mult = 1.25, text = "🚶 Visitors x1.25" } },
	{ name = "THARNOS", difficulty = "MEDIUM", color = Color3.fromRGB(255, 170, 40), need = 500e3,
		reward = { kind = "luck", mult = 1.25, text = "🍀 Luck x1.25" } },
	{ name = "JOKKER", difficulty = "HARD", color = Color3.fromRGB(255, 90, 90), need = 50e6,
		reward = { kind = "drillLuck", mult = 1.25, text = "⚙️ Drill stats x1.25" } },
	{ name = "CUBEMAN", difficulty = "BOSS", color = Color3.fromRGB(180, 140, 255), need = 500e6,
		reward = { kind = "worker", add = 1, text = "👷 +1 Worker" } },
}
Config.Boss = {
	fightTime = 6, -- secondes de combat animé (deux barres) avant le résultat
	ringRadius = 4.5, -- anneau au sol devant le poste du boss : y entrer lance le combat
	retry = 4, -- secondes avant de relancer un combat (même boss)
}
-- Bonus des boss battus : { visitors = ×, luck = ×, drillLuck = ×, worker = + }
function Config.BossBonus(beaten)
	local b = { visitors = 1, luck = 1, drillLuck = 1, worker = 0 }
	for i, boss in Config.Bosses do
		if type(beaten) == "table" and beaten[tostring(i)] then
			local r = boss.reward
			if r.kind == "worker" then
				b.worker += r.add or 1
			else
				b[r.kind] *= r.mult
			end
		end
	end
	return b
end

-- BARRE D'OBJETS (touches 1 à 5 sur PC)
Config.Hotbar = { slots = 5 }

-- DÉPÔT DES BOX à l'arrière du musée (repère local de la zone BoxDeposit, en studs)
-- 15 emplacements fixes (demande de l'auteur 2026-12-01) : 5 colonnes × 3 rangées. Quand le joueur tient
-- une caisse, les emplacements libres s'affichent (cube blanc + invite E) ; la caisse se pose uniquement là.
-- Les `max` premiers sont ouverts, Bigger Drop Zone ouvre les suivants (+2 par niveau, 3 niveaux → 15).
Config.Deposit = {
	cols = { -24, -12, 0, 12, 24 },
	zRows = { -8, 0, 8 },
	max = 9, -- emplacements ouverts au départ (+ effet depositSlots)
	range = 45, -- il faut être à moins de 45 studs de la zone pour y poser une box
	tutorialTime = 3, -- la toute première box s'ouvre vite
}

-- TEXTURES (images envoyées sur Roblox ; sources et générateur dans assets/textures)
Config.Textures = {
	studsChecker = "rbxassetid://109038063493704", -- damier de tenons (une image = 16 × 16 studs)
	-- Sol des musées : grandes dalles 4 × 4 tenons à joints sombres, tenons contrastés (une image = 16 × 16 studs)
	floorTiles = "rbxassetid://82029956388365",
	studs = "rbxassetid://91849705962209", -- tenons seuls (une image = 8 × 8 studs)
	chevron = "rbxassetid://75145172583608", -- flèche du tapis roulant (le bas de l'image = sens de la marche)
	guideArrow = "rbxassetid://120741704966536", -- chemin de guidage au sol (client, Guide) : gros chevron bleu clair à bord sombre
	-- Fonds d'UI (pack StudUI Lite, hors git : assets/icon_pack/ui_bg/) : tenons répétés sur les panneaux, rayures des bandeaux
	uiStud = "rbxassetid://98336605051045", -- un tenon gris 128 px, fond transparent (ScaleType Tile)
	uiStripes = "rbxassetid://75495064514340", -- rayures diagonales blanches 64 px, fond transparent (ScaleType Tile)
	smoke = "rbxassetid://116763937076232", -- bouffée de fumée blanche floue (brouillard de l'arbre de recherche)
	-- Fond de l'écran de fouille, par monde (id de Config.Regions) : sol des illustrations de l'auteur,
	-- recadré par assets/textures/dig_bg/make_dig_bg.py
	digBg = {
		[1] = "rbxassetid://74226684558268", -- plage : sable + mer
		[2] = "rbxassetid://121474624175093", -- terre au pied du grand arbre
		[3] = "rbxassetid://121599284902444", -- terre battue + herbe en haut de la cascade
		[4] = "rbxassetid://84456863963568", -- chemin de sable dans les bambous
		[5] = "rbxassetid://121051405776613", -- terre noire du volcan
	},
	-- Fond des grandes cartes du menu « Where do you dig? », par monde (id de Config.Regions) : image verticale 2:3
	-- (console devant, le monde derrière), prompts et découpe dans assets/textures/world_cards. Monde sans image :
	-- dégradé de ses couleurs + son emoji.
	worldCard = {},
}

-- FOREUSES de l'arrière-boutique (4 emplacements Backroom.DrillSlots.D1..D4). Refonte (décision de l'auteur 2026-12-02) :
-- une foreuse marche comme la fouille : à chaque tour elle tire une caisse Common / Rare / Epic / Legendary, et la
-- chance du joueur s'y applique (Config.ApplyLuck, comme la fouille). Le monde de la caisse est tiré parmi les
-- mondes de SA foreuse. CHAQUE FOREUSE A SES MONDES (décisions de l'auteur 2026-12-02) : ceux du prestige qui l'a
-- donnée (Config.DrillWorlds : foreuse 1 = mondes 1-2, foreuse 2 = mondes 3-4 (prestige 1), foreuse 3 = 5-6, foreuse 4 =
-- 7-8), même pas encore débloqués. Taux : au niveau 1 ceux de la fouille de son 1er monde, au niveau 10 ceux de son
-- dernier monde, en ligne droite (Config.DrillWeights) : une foreuse ne fait jamais mieux que la fouille de ses mondes.
-- Legendary LV 1 → LV 10 : foreuse 1 0 → 1 %, foreuse 2 4 → 8 %, foreuse 3 25 → 27 %, foreuse 4 30 → 35 %.
-- ACHAT ET PRIX (décision de l'auteur 2026-12-02, remplace « une foreuse offerte par prestige » et la règle commune
-- des améliorations pour les foreuses) : CHAQUE foreuse s'achète pour être débloquée, même après un prestige ; la
-- foreuse n° i devient achetable au prestige i - 1. Le prestige remet tout à zéro (plus aucune foreuse, piles vidées) :
-- on les rachète. Prix FIXES en dollars (Config.Drills.prices), qui ne suivent pas le revenu : juste après le
-- déblocage, un joueur moyen peut faire 1 ou 2 améliorations en 10 min (détail des prix : commentaire de `first`).
-- Cadence : 1 caisse toutes les 2 min jusqu'au niveau 7, 90 s aux niveaux 8 à 10 (décision de l'auteur 2026-12-03 ;
-- avant : 90 s puis 60 s).
-- La foreuse continue quand le joueur est AFK ou hors ligne (pile de `stock` caisses au plus devant elle) ;
-- le joueur ramasse la pile avec l'invite « Collect » (vers son sac, au plus `maxBag` caisses).
Config.Drills = {
	count = 4,
	unlock = 1200, -- prix de la 1re foreuse (tutoriel « Buy a Drill »)
	maxLevel = 10,
	interval = { 120, 120, 120, 120, 120, 120, 120, 90, 90, 90 }, -- secondes entre deux caisses, par niveau
	maxBag = 25,
	stock = 6, -- caisses empilées devant une foreuse au plus (2 × 2 au sol, 2 par-dessus, à gauche du pupitre)
	-- PRIX FIXES (2026-12-02 soir, retour de l'auteur « on peut les améliorer trop vite ») : avant le prestige 1,
	-- foreuse 1 = `first` (déblocage $1.2K puis × 3 par niveau : 1 ou 2 achats dans les 10 min) ; à partir du prestige 1,
	-- la plus récente foreuse de la partie se débloque à `unlockRun` ($1B au prestige 1, × RunScale ensuite), chaque
	-- foreuse plus ancienne `olderDiscount` fois moins cher ; niveau 2 = 5 × son déblocage, puis × `levelGrowth` (1,94)
	-- par niveau : LV 10 ≈ 1 h de jeu après le prestige 1 (simulation v5).
	-- APRÈS LE PRESTIGE 1, retours de l'auteur 2026-12-03 : « la 2e foreuse est à peine trop chère » → unlockRun
	-- $1B → $750M (toute son échelle 25 % moins chère) ; « la 1re foreuse doit être autour de 1 million » → les foreuses
	-- plus anciennes se débloquent `olderDiscount` (750) fois moins cher que la plus récente ($1M au prestige 1), puis
	-- × `olderGrowth` (3,5) par niveau : leur prix monte vite ($3.5M, $12M… LV 10 ≈ $79B au prestige 1). Comme
	-- olderDiscount ≈ RunScaleStep, une foreuse garde à peu près son prix d'une partie à l'autre une fois dépassée.
	-- Retours de l'auteur 2026-12-03 (analyse du journal + simulation : personne n'améliorait la foreuse avant le
	-- prestige 1, son niveau 4 coûtait déjà le prix du prestige, $25K) :
	--   - avant le prestige 1, LV 10 = $10K : on peut s'amuser à la monter et voir le bout avant le prestige ;
	--   - foreuses plus anciennes (foreuse 1 au prestige 1) : LV 10 = $40M → olderGrowth 3,5 → 1,507 (40^(1/9)) ;
	--   - plus récente (foreuse 2 au prestige 1) : LV 2 à 5 inchangés, puis bien plus cher car elle donne des caisses du
	--     monde 4 : LV 6 = l'ancien prix du LV 7 ($100B), puis × ≈ 2,65 par niveau jusqu'au LV 10 = $5T (avant : $752B).
	first = { 1200, 1500, 2000, 2500, 3200, 4000, 5000, 6300, 8000, 10e3 },
	unlockRun = 7.5e8,
	olderDiscount = 750,
	olderGrowth = 1.507,
	-- plus récente foreuse : prix des niveaux 2 à 10 en multiples de son déblocage (× RunScale comme lui)
	newestMult = { 5, 9.7, 18.8, 36.5, 135, 360, 960, 2530, 6670 },
}

-- Prix de la foreuse n° i au niveau `level` (0 = pas encore là : prix du déblocage), nil au niveau maximal ou si elle
-- n'est pas encore achetable (foreuse i au prestige i - 1 ; `prestige` absent = 0). `_ref` ignoré (ancien revenu de
-- référence : prix fixes depuis le 2026-12-02).
function Config.DrillCost(i, level, _ref, prestige)
	level = tonumber(level) or 0
	i = tonumber(i) or 1
	prestige = tonumber(prestige) or 0
	local D = Config.Drills
	if i < 1 or i > D.count or level >= D.maxLevel or i - 1 > prestige then
		return nil
	end
	if prestige <= 0 then
		return D.first[level + 1]
	end
	local newest = math.min(D.count, prestige + 1)
	local gap = newest - i -- 0 = la plus récente foreuse de la partie
	local unlock = D.unlockRun * Config.RunScale(prestige) / D.olderDiscount ^ gap
	if level <= 0 then
		return Config.RoundPrice(unlock)
	end
	if gap > 0 then
		return Config.RoundPrice(unlock * D.olderGrowth ^ level)
	end
	return Config.RoundPrice(unlock * D.newestMult[level])
end

-- Mondes de la foreuse n° i : ceux du prestige i - 1 (Config.Regions[r].minPrestige), dans l'ordre
function Config.DrillWorlds(i)
	local out = {}
	for _, reg in Config.Regions do
		if (reg.minPrestige or 0) == (tonumber(i) or 1) - 1 then
			table.insert(out, reg.id)
		end
	end
	if #out == 0 then
		out = { 1 }
	end
	return out
end

Config.DrillKinds = { "Basic", "Rare", "Epic", "Legendary" }
-- Poids des caisses de la foreuse n° i à ce niveau (sans la chance) : du 1er monde de la foreuse (niveau 1) à son
-- dernier monde (niveau maximal), en ligne droite
function Config.DrillWeights(level, i)
	local D = Config.Drills
	local t = (math.clamp(tonumber(level) or 1, 1, D.maxLevel) - 1) / (D.maxLevel - 1)
	local worlds = Config.DrillWorlds(i)
	local from = Config.Regions[worlds[1]].drillWeights
	local to = Config.Regions[worlds[#worlds]].drillWeights
	local w = {}
	for _, k in Config.DrillKinds do
		w[k] = (from[k] or 0) + ((to[k] or 0) - (from[k] or 0)) * t
	end
	return w
end

-- Taux réels d'une foreuse de ce niveau pour ce joueur (chance comprise), en % : { {kind, pct} } dans
-- l'ordre Basic, Rare, Epic, Legendary (affichés = tirés, garde-fou public jeune)
function Config.DrillOdds(level, luck, i)
	local w = Config.ApplyLuck(Config.DrillWeights(level, i), luck)
	local sum = 0
	for _, v in w do
		sum += v
	end
	local out = {}
	for _, k in Config.DrillKinds do
		local v = w[k] or 0
		table.insert(out, { k, sum > 0 and v / sum * 100 or 0 })
	end
	return out
end

-- OUVRIERS (décision de l'auteur 2026-12-01) : ils se débloquent avec le monde `unlockRegion` (plus de point dans
-- l'arbre de recherche), le 1er arrive au début du monde 3. `costs[n]` = prix du n-ième ouvrier (fixe ; remis à zéro au prestige).
-- Prix (2026-12-02, 9 mondes) : le 1er au cinquième du prix du monde 3, le 2e au prix du monde 5, le 3e au prix du monde 7.
Config.Workers = { max = 3, unlockRegion = 3, costs = { 7e6, 1e18, 7e24 }, hitInterval = 1 }
-- Prestige (v2, décision de l'auteur 2026-12-01) : seul le prix compte : avoir GAGNÉ `need[n]` dans la partie en
-- cours (au-delà de la liste : × `needStep` à chaque fois). Il remet TOUT à zéro, arbre de compétences, recherche
-- et foreuses compris, et donne des bonus définitifs (cumulés à chaque prestige) : argent par visiteur
-- × `incomeMult`, visiteurs × `visitorMult`, un étage de plus et `research` points de recherche tout de suite
-- (plus de permis : supprimés le 2026-12-02, décision de l'auteur). Les mondes avec `minPrestige` ne se débloquent
-- qu'après au moins ce nombre de prestiges. visitorMult = 1,3 : même rythme qu'avant la remise à zéro de l'arbre
-- (tools/sim/milestones.py --visitor1 --p2=1.3).
Config.Prestige = {
	-- 9 mondes et 4 prestiges, environ 30 h de jeu (décisions de l'auteur 2026-12-02 ; le jeu rapporte surtout hors ligne).
	-- Prix des mondes et des prestiges calés par tools/sim/tune_v5.py (simulation v5) : joueur moyen qui joue des séances
	-- de 30 min séparées de 6 h hors ligne (4 h à 50 % empilées, foreuses, cadeau du jour). Temps de jeu ACTIF :
	-- monde 2 ($2K, choix de l'auteur) 14 min, P1 ($25K) 26 min, monde 3 40 min, monde 4 2 h, P2 3 h 45, monde 5 6 h 20,
	-- monde 6 8 h 45, P3 12 h 40, monde 7 16 h, monde 8 18 h 15, P4 21 h 45, monde 9 25 h 20 ; puis P5 30 h 30, P6 34 h,
	-- P7 36 h 30, P8 41 h, P9 44 h 30, P10 51 h (un prestige toutes les 3 à 6 h, écarts qui grandissent).
	-- 2026-12-03, décision de l'auteur (« de plus en plus dur, sans exploser ») : en JEU CONTINU, joueur moyen
	-- (tools/sim/tune_v6.py), P2 3 h, P3 10 h, P4 20 h, P5 35 h, P6 60 h (écarts 3, 7, 10, 15, 25 h) ; P1 à P4 gardent
	-- leurs prix, P5 et P6 recalés (avant : P5 en 21 h 40, puis environ 1 h par prestige). Au-delà de P6 : × needStep.
	-- 2026-12-05, demande de l'auteur (« vers 30 h, arriver à $8,7Dc gagnés ») : le revenu plafonnait une fois les trésors
	-- au max (P2 8 h 30, P3 31 h, $412Sx à 30 h). tools/sim/tune_v7.py, jeu continu, joueur moyen : P2 2 h 45, P3 9 h 15,
	-- monde 8 12 h 45, P4 25 h 50, monde 9 29 h 30, $8,7Dc gagnés à 30 h, P5 40 h, P6 62 h 30 (avant : 9.5e14, 3e22,
	-- 5.5e29, 2e35, 1.2e39 ; monde 8 8.5e27, monde 9 2.5e33).
	need = { 2.5e4, 3e14, 1e20, 3e29, 4e34, 2e38 },
	needStep = 5e3, -- au-delà de P6 (provisoire : à recaler par la simulation)
	incomeMult = 600,
	visitorMult = 1.3, -- +30 % de visiteurs par prestige
	-- Recherche donnée au prestige n : research + researchStep × (n − 1) (2026-12-03, demande de l'auteur : « la
	-- recherche du passage de prestige augmente avec les prestiges » ; valeurs provisoires : 5, 10, 15, 20…)
	research = 5,
	researchStep = 5,
}
-- Points de recherche donnés en passant le prestige n (1, 2, 3…)
function Config.PrestigeResearch(n)
	local P = Config.Prestige
	return P.research + P.researchStep * math.max(0, (tonumber(n) or 1) - 1)
end

-- STAND UPGRADES (payé en argent) : effet multiplié à chaque niveau, prix = base × growth ^ niveau.
-- Remis à zéro au prestige. `value` multiplie la valeur des objets, `visitors` le nombre de visiteurs.
Config.UpgradeOrder = { "ticket", "flow" }
Config.Upgrades = {
	-- +0,5 % par niveau, mais beaucoup plus de niveaux (décision de l'auteur 2026-12-01 : on achète souvent, ça
	-- monte tout le temps). Même rythme que l'ancien réglage de la simulation v4 (+10 %, prix × 5,5 et × 7 par
	-- niveau) : 19,1 niveaux à +0,5 % = +10 %, donc growth = 5,5^(1/19,1) et 7^(1/19,1), base calée pour que le coût
	-- cumulé de +100 %, x10, x100 reste celui d'avant (à 20 % près). « ticket » = id gardé (sauvegardes). `minPrestige` : l'amélioration
	-- n'apparaît qu'après ce nombre de prestiges (les deux : après le 1er, décision de l'auteur 2026-12-01)
	-- PRIX (retour de l'auteur 2026-12-01 : « Lv 34 à $18, ça ne coûte rien ») : +0,25 % par niveau, prix en
	-- SECONDES DE REVENU (Config.UpgradeCost) × meilleur revenu/s de la partie (data.peakIncome, ne baisse jamais :
	-- ranger ses trésors ne fait pas baisser les prix). Les 2 montent au même rythme. Repères (règle commune) :
	-- Lv 0 = 8 s de revenu, Lv 100 = 47 s, Lv 200 = 4 min ; Lv 0 → 50 = 10 min, → 100 = 35 min, → 200 = 4 h.
	-- 2026-12-02 : prix = règle commune (Config.LevelCost), `steps` = niveaux comptés comme « le bout » (200 = +65 %) ;
	-- la courbe continue au-delà (pas de maximum).
	-- 2026-12-02 (soir), décision de l'auteur : « Buy an Upgrade n'est pas censé monter avec le revenu, il a sa propre
	-- courbe » : prix FIXES (Config.UpgradeCost) = base × growth ^ niveau. Départ abordable au début du prestige 1
	-- (revenu ≈ $4K/s, retour de l'auteur) : $20K, puis × 1,12 par niveau (Lv 10 $62K, Lv 50 $5.8M, Lv 100 $1.7B,
	-- Lv 200 $140T). (L'auteur veut repenser ce stand et sa place dans le parcours : réglage provisoire.)
	ticket = { name = "Money per Visitor", emoji = "💵", desc = "+0.25% money per visitor", value = 1.0025, steps = 200, minPrestige = 1, base = 20e3, growth = 1.12 },
	flow = { name = "More Visitors", emoji = "🚶", desc = "+0.25% visitors", visitors = 1.0025, steps = 200, minPrestige = 1, base = 20e3, growth = 1.12 },
}
Config.UpgradeMaxLevel = 5000 -- garde-fou (le prix est astronomique bien avant)
Config.UpgradeMinRef = 10 -- revenu/s de référence au plus bas (rien d'exposé encore : prix jamais à $0)

-- BOUTIQUE (décisions de l'auteur 2026-12-02). Deux sortes :
-- - kind "pass" (gamepass, pour toujours) : gamepassId = 0 → « Soon ». Effets codés côté serveur (PassService →
--   Progression.GetEffects) : `effect` = ce que le pass ajoute (vipWorker s'additionne, le reste se multiplie).
-- - kind "product" (developer product, se rachète) : productId = 0 → « Soon ». Effet donné par
--   PassService.GrantProduct à la réception du paiement (ProcessReceipt, un reçu n'est payé qu'une fois).
-- `price` = prix affiché en Robux (le vrai prix se règle sur le Creator Hub : garder les deux égaux).
-- Repères : 80 R$ ≈ 0,99 € (plus petit paquet) ; le créateur touche ≈ 0,27 centime par Robux.
-- Jamais de box payantes (garde-fou public jeune) : on paie du temps ou de la chance, pas des caisses.
Config.Store = { -- (Open All Crates retiré : décision de l'auteur 2026-12-03)
	-- Bonus qui se rachètent (produits). `boost` = clé de data.boosts (secondes restantes, ne filent qu'en jeu ;
	-- un rachat ajoute `minutes`) ; le temps restant est écrit sur la carte et dans le HUD pour la chance.
	{ id = "money1h", kind = "product", name = "1 Hour of Money", emoji = "💵", desc = "Get 1 hour of museum income now!", productId = 3739140067, price = 25,
		hours = 1, min = 1000 }, -- revenu/s (au moins le meilleur de la partie) × 3600, au moins $min
	{ id = "luck5", kind = "product", name = "x5 Luck", emoji = "🍀", desc = "x5 luck for 10 minutes. Buy again to add time!", productId = 3739140227, price = 25,
		boost = "luck", minutes = 10, mult = 5, randomOdds = true }, -- chance : (1 + chance) × mult − 1
	{ id = "fastCrates", kind = "product", name = "Fast Crates", emoji = "⏱️", desc = "Crates open 2x faster for 30 minutes!", productId = 3739140357, price = 99,
		boost = "crates", minutes = 30, mult = 2 }, -- minuteur des caisses posées ÷ mult (et celles qui attendent à l'achat)
	{ id = "income2", kind = "product", name = "2x Money", emoji = "💰", desc = "Your museum earns 2x money for 6 hours!", productId = 3739140655, price = 59,
		boost = "money", minutes = 360, mult = 2 }, -- revenus × mult (59 R$, décision de l'auteur 2026-12-03)
	-- Pour toujours (gamepasses)
	{ id = "giantMagnet", kind = "pass", name = "Giant Magnet", emoji = "🧲", desc = "Tap the magnet: collect money from your whole museum!", gamepassId = 2108802097, price = 399,
		effect = {} }, -- (CollectService : tout l'étage en passant + bouton CollectAll = tout le musée) ; 399 R$, décision de l'auteur 2026-12-03
	{ id = "goldShovel", kind = "pass", name = "Golden Shovel", emoji = "⛏️", desc = "Every shovel hit counts double.", gamepassId = 0,
		effect = { shovelMult = 2 } }, -- éclats 2 fois plus grands (coups du joueur, pas des ouvriers) ; « Soon » (décision de l'auteur)
	{ id = "vipWorker", kind = "pass", name = "VIP Worker", emoji = "👷", desc = "One extra worker digs with you.", gamepassId = 0,
		effect = { vipWorker = 1 } }, -- un ouvrier de plus pendant les fouilles, même avant le monde 3
}

-- TOKENS (demande de l'auteur 2026-12-03) : monnaie gagnée seulement en jouant (`per` token toutes les `every`
-- secondes passées en jeu, data.tokenTime), jamais vendue. Elle achète les caisses du stand Crate Shop (seule monnaie
-- du stand depuis le 2026-12-03), ouvertes tout de suite au comptoir : `crate` = prix fixe en tokens par type de caisse (tous mondes ;
-- proposé, à régler par l'auteur ; 20 tokens par heure de jeu). Le Store (Robux) n'accepte pas les tokens.
Config.Tokens = { every = 60, per = 1, crate = { Basic = 1, Rare = 3, Epic = 8, Legendary = 20 } }

Config.StoreById = {}
for _, item in Config.Store do
	Config.StoreById[item.id] = item
end

-- BONUS AMIS (demande de l'auteur 2026-12-02) : par ami Roblox sur le même serveur (au plus `max` amis),
-- +money d'argent par visiteur, +visitors de visiteurs (les deux se multiplient : ×1,3225 de revenu par ami)
-- et caisses posées +crates plus rapides. Bouton INVITE = fenêtre d'invitation de Roblox (SocialService).
Config.Friends = { money = 0.15, visitors = 0.15, crates = 0.25, max = 3 }

-- RÉGIONS ------------------------------------------------------------------
local rgb = Color3.fromRGB
-- Zones de fouille (décision de l'auteur 2026-12-01) : pas forcément carrées, 6 rangées au plus (téléphone en
-- paysage : on grandit en largeur), 14 / 26 / 40 / 50 / 60 blocs (mondes 1 et 2 réduits le 2026-12-01 : trop durs). `shape` : une ligne par rangée, « # » = bloc,
-- « . » = vide. Sol plus dur (PV). `layers` = nombre de couches, le même à chaque fouille du monde (retour de l'auteur
-- 2026-12-01 : toutes les fouilles suivent la même règle ; avant, tiré au hasard et creusé plus bas par les grosses caisses). Prix des mondes : voir Config.Prestige (même simulation).
Config.Regions = {
	{ id = 1, name = "Pixel Beach", theme = "Retro Games", emoji = "🏖️", soil = "Sand",
		layers = 2, layerHp = 2, unlockCost = 0, valueMult = 1, boxCount = { 2, 2 },
		shape = { ".##.", "####", "####", "####" }, -- crique, 14 blocs
		drillWeights = { Basic = 78, Rare = 20, Epic = 2, Legendary = 0 },
		layerColors = { rgb(244, 224, 160), rgb(214, 178, 104), rgb(176, 136, 76) }, hole = rgb(120, 95, 60) },
	{ id = 2, name = "Console Forest", theme = "Consoles", emoji = "🌲", soil = "Dirt",
		layers = 2, layerHp = 3, unlockCost = 2e3, valueMult = 2, boxCount = { 2, 3 },
		shape = { ".####.", "######", "######", "######", "##..##" }, -- manette, 26 blocs
		drillWeights = { Basic = 62, Rare = 28, Epic = 9, Legendary = 1 },
		layerColors = { rgb(166, 120, 80), rgb(122, 84, 52), rgb(86, 58, 36) }, hole = rgb(50, 34, 22) },
	{ id = 3, name = "Tech Quarry", theme = "Phones & Computers", emoji = "⛰️", soil = "Gravel", minPrestige = 1,
		layers = 3, layerHp = 3.5, unlockCost = 3.5e7, valueMult = 2e2, boxCount = { 3, 4 },
		shape = { ".######.", "########", "########", "########", ".######.", "..####.." }, -- carrière, 40 blocs
		drillWeights = { Basic = 48, Rare = 33, Epic = 15, Legendary = 4 },
		layerColors = { rgb(180, 180, 175), rgb(135, 135, 132), rgb(95, 95, 96) }, hole = rgb(45, 45, 48) },
	{ id = 4, name = "Gamer Town", theme = "Gaming Setup", emoji = "🏙️", soil = "Cobblestone", minPrestige = 1,
		layers = 4, layerHp = 4, unlockCost = 1e12, valueMult = 2e4, boxCount = { 3, 5 },
		shape = { "...####...", "##########", "##########", "##########", "##########", "..######.." }, -- croix, 50 blocs
		drillWeights = { Basic = 36, Rare = 35, Epic = 21, Legendary = 8 },
		layerColors = { rgb(190, 110, 90), rgb(160, 88, 72), rgb(120, 66, 56) }, hole = rgb(48, 30, 28) },
	{ id = 5, name = "Legend Volcano", theme = "Legendary Tech", emoji = "🌋", soil = "Rock", minPrestige = 2,
		layers = 4, layerHp = 4.5, unlockCost = 1e18, valueMult = 2e6, boxCount = { 4, 5 },
		shape = { "...######...", "..########..", ".##########.", "############", "############", "############" }, -- volcan, 60 blocs
		drillWeights = { Basic = 0, Rare = 40, Epic = 35, Legendary = 25 }, -- pas de Common dans ce monde
		layerColors = { rgb(95, 80, 80), rgb(70, 55, 58), rgb(50, 36, 40) }, hole = rgb(140, 40, 20) },
	-- Mondes 6 à 9 (2026-12-02, 9 mondes et 4 prestiges : mondes 1-2 au départ, 3-4 après P1, 5-6 après P2, 7-8 après P3,
	-- 9 après P4). NOMS, THÈMES ET EMOJIS PROVISOIRES : à remplacer par ceux de l'auteur. Pas encore de fond de fouille
	-- (Config.Textures.digBg) : la fouille s'affiche sur un fond uni.
	{ id = 6, name = "Frozen Peaks", theme = "Console Legends", emoji = "❄️", soil = "Ice", minPrestige = 2,
		layers = 4, layerHp = 4.5, unlockCost = 1.5e20, valueMult = 2e8, boxCount = { 4, 5 },
		shape = { "..########..", ".##########.", "############", "############", ".##########.", "..########.." }, -- cristal de glace, 60 blocs
		drillWeights = { Basic = 0, Rare = 35, Epic = 38, Legendary = 27 },
		layerColors = { rgb(225, 240, 250), rgb(170, 205, 230), rgb(115, 160, 200) }, hole = rgb(40, 70, 110) },
	{ id = 7, name = "Crystal Caves", theme = "Mobile & Gear", emoji = "💎", soil = "Crystal", minPrestige = 3,
		layers = 4, layerHp = 5, unlockCost = 7e24, valueMult = 2e10, boxCount = { 4, 6 },
		shape = { ".##########.", "############", "############", "############", "############", ".##########." }, -- grotte, 68 blocs
		drillWeights = { Basic = 0, Rare = 30, Epic = 40, Legendary = 30 },
		layerColors = { rgb(190, 150, 235), rgb(145, 105, 200), rgb(100, 70, 150) }, hole = rgb(40, 25, 70) },
	{ id = 8, name = "Sky Islands", theme = "Retro Relics", emoji = "☁️", soil = "Cloud", minPrestige = 3,
		layers = 4, layerHp = 5, unlockCost = 3.5e27, valueMult = 2e12, boxCount = { 5, 6 },
		shape = { "#####..#####", "############", "############", "############", "############", "#####..#####" }, -- deux îles, 68 blocs
		drillWeights = { Basic = 0, Rare = 25, Epic = 40, Legendary = 35 },
		layerColors = { rgb(240, 245, 255), rgb(200, 215, 240), rgb(150, 170, 210) }, hole = rgb(60, 80, 130) },
	{ id = 9, name = "Golden Temple", theme = "Ultimate Tech", emoji = "🏛️", soil = "Gold", minPrestige = 4,
		layers = 4, layerHp = 5.5, unlockCost = 1e33, valueMult = 2e14, boxCount = { 5, 6 },
		shape = { "############", "############", "############", "############", "############", "############" }, -- temple, 72 blocs
		drillWeights = { Basic = 0, Rare = 15, Epic = 40, Legendary = 45 }, -- ce monde n'a que des Legendary : toute caisse en donne un
		layerColors = { rgb(250, 220, 120), rgb(220, 180, 70), rgb(170, 130, 40) }, hole = rgb(80, 55, 15) },
}

-- ARTEFACTS ------------------------------------------------------------------
-- size = vraie taille (plus grande dimension, en mètres). Marques parodiques (décision de l'auteur) :
-- Patatstion, TIBOX, INT ENDO, BLOXSUNG, PAPLE ; jamais les vraies marques ni leurs logos.
Config.Artifacts = {
	-- Seulement les modèles 3D fournis par l'auteur. L'id garde son ancien préfixe (r1_, r3_…) : il est sauvegardé ;
	-- c'est `region` qui place l'objet dans un monde. Répartition et raretés choisies par l'auteur le 2026-12-02
	-- (docs/REPARTITION_9_MONDES.md) : 40 objets sur 9 mondes ; Office Laptop, Rainbow Keyboard et Vintage Terminal retirés.
	-- Monde 1 : 2 Common, 1 Rare
	{ id = "r1_joystick", region = 1, rarity = "Common", name = "Arcade Joystick", size = 0.3, emoji = "🕹️" },
	{ id = "r1_pad", region = 1, rarity = "Common", name = "Patatstion Controller", size = 0.15, emoji = "🎮" },
	{ id = "r3_notch", region = 1, rarity = "Rare", name = "PAPLE Phone X", size = 0.145, emoji = "📱" },
	-- Monde 2 : 2 Common, 1 Rare, 1 Epic
	{ id = "r1_manette", region = 2, rarity = "Common", name = "INT ENDO Controller", size = 0.15, emoji = "🎮" },
	{ id = "r3_brique", region = 2, rarity = "Common", name = "PAPLE Phone 6", size = 0.14, emoji = "📱" },
	{ id = "r1_grise", region = 2, rarity = "Rare", name = "Patatstion", size = 0.27, emoji = "💿" },
	{ id = "r1_boite", region = 2, rarity = "Epic", name = "TIBOX 360", size = 0.31, emoji = "💡" },
	-- Monde 3 : 3 Common, 1 Rare, 1 Epic, 1 Legendary (Curved Monitor Epic → Legendary le 2026-12-03, décision de
	-- l'auteur : un Legendary dès le monde 3)
	{ id = "r4_casque", region = 3, rarity = "Common", name = "Gamer Headset", size = 0.2, emoji = "🎧" },
	{ id = "r4_souris", region = 3, rarity = "Common", name = "Gamer Mouse", size = 0.13, emoji = "🖱️" },
	{ id = "r1_portable", region = 3, rarity = "Common", name = "Patatstion Vita", size = 0.18, emoji = "📱" },
	{ id = "r1_mouvement", region = 3, rarity = "Rare", name = "INT ENDO Motion Console", size = 0.22, emoji = "🎮" },
	{ id = "r3_ecran", region = 3, rarity = "Legendary", name = "Curved Monitor", size = 0.8, emoji = "🖥️" },
	{ id = "r1_blanche", region = 3, rarity = "Epic", name = "Patatstion 4", size = 0.3, emoji = "🎮" },
	-- Monde 4 : 1 Rare, 2 Epic, 1 Legendary
	{ id = "r1_poche", region = 4, rarity = "Rare", name = "INT ENDO Pocket Console", size = 0.15, emoji = "📟" },
	{ id = "r4_tele", region = 4, rarity = "Epic", name = "Flat TV", size = 1.2, emoji = "📺" },
	{ id = "r3_alu", region = 4, rarity = "Epic", name = "PAPLE Book", size = 0.31, emoji = "💻" },
	{ id = "r1_tour", region = 4, rarity = "Legendary", name = "Patatstion 5", size = 0.39, emoji = "🗼" },
	-- Monde 5 : 1 Common, 1 Rare, 1 Epic, 2 Legendary
	{ id = "r1_croix", region = 5, rarity = "Common", name = "TIBOX 360 Controller", size = 0.16, emoji = "🎮" },
	{ id = "r5_tablette", region = 5, rarity = "Rare", name = "Touch Tablet", size = 0.25, emoji = "📲" },
	{ id = "r3_tour", region = 5, rarity = "Epic", name = "Gamer Tower", size = 0.45, emoji = "🖥️" },
	{ id = "r3_triple", region = 5, rarity = "Legendary", name = "PAPLE Phone 18 Pro", size = 0.165, emoji = "📱" },
	{ id = "r4_canette", region = 5, rarity = "Legendary", name = "Volt Energy Can", size = 0.17, emoji = "🥤" },
	-- Monde 6 : 1 Rare, 2 Epic, 1 Legendary
	{ id = "r4_micro", region = 6, rarity = "Rare", name = "Retro Studio Mic", size = 0.3, emoji = "🎙️" },
	{ id = "r1_noire", region = 6, rarity = "Epic", name = "Patatstion 2", size = 0.3, emoji = "📀" },
	{ id = "r1_monolithe", region = 6, rarity = "Epic", name = "TIBOX Series X", size = 0.3, emoji = "⬛" },
	{ id = "r1_media", region = 6, rarity = "Legendary", name = "TIBOX One S", size = 0.27, emoji = "📦" },
	-- Monde 7 : 1 Common, 1 Rare, 2 Epic, 2 Legendary
	{ id = "r3_clapet", region = 7, rarity = "Common", name = "Flip Phone", size = 0.1, emoji = "📞" },
	{ id = "r1_vague", region = 7, rarity = "Rare", name = "Patatstion 5 Controller", size = 0.16, emoji = "🎮" },
	{ id = "r5_galaxy", region = 7, rarity = "Epic", name = "BLOXSUNG Galaxy Ultra", size = 0.165, emoji = "📱" },
	{ id = "r3_tablette", region = 7, rarity = "Epic", name = "PAPLE Pad Pro", size = 0.28, emoji = "📲" },
	{ id = "r3_fauteuil", region = 7, rarity = "Legendary", name = "Gamer Chair", size = 1.3, emoji = "🪑" },
	{ id = "r5_drone", region = 7, rarity = "Legendary", name = "Sky Drone", size = 0.35, emoji = "🚁" },
	-- Monde 8 : 1 Common, 1 Rare, 1 Epic, 2 Legendary
	{ id = "r4_disque", region = 8, rarity = "Common", name = "Hard Drive", size = 0.15, emoji = "💾" },
	{ id = "r1_pro", region = 8, rarity = "Rare", name = "TIBOX Controller", size = 0.155, emoji = "🎮" },
	{ id = "r3_ordi", region = 8, rarity = "Epic", name = "PAPLE Bubble Computer", size = 0.4, emoji = "🖥️" },
	{ id = "r1_bois", region = 8, rarity = "Legendary", name = "TATARI 2026", size = 0.36, emoji = "🕹️" },
	{ id = "r1_gros", region = 8, rarity = "Legendary", name = "TIBOX", size = 0.32, emoji = "❎" },
	-- Monde 9 : 3 Legendary
	{ id = "r5_robot", region = 9, rarity = "Legendary", name = "AI Robot", size = 1.2, emoji = "🤖" },
	{ id = "r5_vr", region = 9, rarity = "Legendary", name = "BLOXSUNG VR Headset", size = 0.2, emoji = "🥽" },
	{ id = "r3_carte", region = 9, rarity = "Legendary", name = "Monster Graphics Card", size = 0.32, emoji = "🟩" },
}

-- ARBRE DE RECHERCHE (refonte 2026-11-30, décision de l'auteur)
-- Chaque point de l'arbre = UN achat (les 5 niveaux d'une amélioration sont 5 points distincts, à la suite).
-- On part du Camp (gratuit) ; on ne voit que les points achetés et ceux qu'on peut acheter : l'arbre se
-- révèle au fur et à mesure. Les parties (Fouille au départ, puis Musée, Chance, Box) ne sont reliées
-- au reste que par un seul point « porte ». `pos` = case de la grille (x vers la droite, y vers le bas).
Config.Branches = {
	{ id = "dig", name = "Digging", color = rgb(255, 150, 20) },
	{ id = "museum", name = "Museum", color = rgb(0, 200, 185) },
	{ id = "luck", name = "Luck", color = rgb(70, 215, 60) },
	{ id = "box", name = "Crates", color = rgb(170, 80, 255) },
}
Config.BranchesById = {}
for _, b in Config.Branches do
	Config.BranchesById[b.id] = b
end

Config.TreeRoot = { id = "root", name = "Dig Camp", emoji = "🏕️", pos = { 0, 0 }, desc = "Your research starts here!" }

-- Gain de points de recherche (BoxService)
-- Permis supprimés (décision de l'auteur 2026-12-02 : plus aucun point de l'arbre ne les utilisait) : ce qui donnait
-- un permis donne `perCollection` / `firstLegendary` points de recherche ; les permis des sauvegardes deviennent
-- `perOldPermit` points chacun (DataService, sauvegardes v6).
-- perNewEpic (2026-12-02, décision de l'auteur) : un objet Epic trouvé pour la 1re fois donne 2 points au lieu de 1
Config.Research = { perNewItem = 1, perNewEpic = 2, perLevelUp = 1, perCollection = 3, firstLegendary = 3, perOldPermit = 3 }

-- Suites d'améliorations : une suite de N niveaux donne N points `<id>_1` .. `<id>_N`, alignés à partir de
-- `start` dans la direction `dir`. Le 1er point dépend de `parent` (nil = le Camp), les suivants du précédent.
-- `costs[i]` = prix du niveau i ; `effect` = effet d'UN point. Une suite à 1 niveau garde son id tel quel.
-- `tag` = petit symbole dans la bulle de l'arbre (« + », « x2 », « +20% »…) ; pas de tag = déblocage.
Config.TreeSeries = {
	-- FOUILLE (visible dès le départ)
	-- (arbre v4, décisions de l'auteur 2026-12-01 : départ vers le haut = musée ; Stronger Shovel à 2, Longer
	-- Digs à 1 ; Golden Pickaxe, Rich Deposit et Keeper retirés ; Workers retiré le 2026-12-01 : débloqués par le monde 3, Config.Workers)
	{ id = "shovel", tag = "+", branch = "dig", name = "Stronger Shovel", emoji = "⛏️", desc = "+0.25 shovel damage", effect = { damage = 0.25 },
		costs = { 2, 2, 2, 2, 2 }, start = { 1, 0 }, dir = { 1, 0 } },
	{ id = "time", tag = "+2s", branch = "dig", name = "Longer Digs", emoji = "⏱️", desc = "+2 seconds per dig", effect = { time = 2 },
		costs = { 1, 1, 1, 2, 2 }, start = { 0, -1 }, dir = { 0, -1 } },
	-- Treasure Sense (2026-12-02) : UN carré par caisse, jamais sa taille ni sa rareté (DigService) ; I = 1 couche
	-- au-dessus, II = aussi en creusant juste à côté, III = dès 2 couches au-dessus
	{ id = "hint", branch = "dig", name = "Treasure Sense", emoji = "👁️", desc = "Crates glow when you're close", effect = { hints = 1 },
		costs = { 1, 2, 2 }, parent = "shovel_2", start = { 2, 1 }, dir = { 0, 1 } },
	{ id = "power", tag = "++", branch = "dig", name = "Power Dig", emoji = "💪", desc = "+0.25 shovel damage", effect = { damage = 0.25, powerDig = 1 },
		costs = { 1, 1, 2, 2 }, parent = "time_2", start = { 1, -2 }, dir = { 1, 0 } },
	{ id = "crit", tag = "%", branch = "dig", name = "Lucky Strike", emoji = "⚡", desc = "+8% chance of a mega hit that digs to the bottom", effect = { crit = 0.08 },
		-- (une seule bulle depuis le 2026-12-03, décision de l'auteur : 3 × +8 %, « c'est trop fort » ; id « crit »)
		costs = { 2 }, parent = "shovel_4", start = { 4, 1 }, dir = { 0, 1 } },

	-- MUSÉE : la porte se montre après Longer Digs II
	{ id = "museum", tag = "+10%", branch = "museum", gate = true, name = "Museum Wing", emoji = "🏛️", desc = "Opens museum research. +10% visitors", effect = { visitorMult = 0.1 },
		costs = { 1 }, parent = "time_2", start = { -2, -2 } },
	{ id = "visit", tag = "+20%", branch = "museum", name = "Posters", emoji = "📢", desc = "+20% visitors", effect = { visitorMult = 0.2 },
		costs = { 1, 1, 2, 2, 2 }, parent = "museum", start = { -3, -2 }, dir = { -1, 0 } },
	{ id = "value", tag = "+20%", branch = "museum", name = "Pro Lighting", emoji = "💡", desc = "+20% item value", effect = { valueMult = 0.2 },
		costs = { 1, 1, 2, 2, 2 }, parent = "museum", start = { -2, -1 }, dir = { 0, 1 } },
	{ id = "wish", tag = "+50%", branch = "museum", name = "Friendly Guide", emoji = "💬", desc = "+50% wish rewards", effect = { wishMult = 0.5 },
		costs = { 1, 2, 2, 2 }, parent = "visit_2", start = { -4, -3 }, dir = { 0, -1 } },
	{ id = "benches", tag = "+10%", branch = "museum", name = "Comfy Benches", emoji = "🪑", desc = "+10% visitors", effect = { visitorMult = 0.1 },
		costs = { 1, 2, 2 }, parent = "value_3", start = { -3, 1 }, dir = { -1, 0 } },
	{ id = "gift", tag = "+10%", branch = "museum", name = "Gift Shop", emoji = "🛍️", desc = "+10% item value", effect = { valueMult = 0.1 },
		costs = { 1, 2, 2 }, parent = "visit_5", start = { -7, -1 }, dir = { 0, 1 } },

	-- CHANCE : la porte se montre après Treasure Sense III
	{ id = "lucky", tag = "+5%", branch = "luck", gate = true, name = "Lucky Charm", emoji = "🧿", desc = "Opens luck research. Rarer crates and items", effect = { luck = 0.05 },
		costs = { 2 }, parent = "hint_3", start = { 2, 5 } },
	{ id = "luck", tag = "+15%", branch = "luck", name = "Luck", emoji = "🍀", desc = "Rarer crates and items", effect = { luck = 0.15 },
		costs = { 1, 2, 2, 2, 2 }, parent = "lucky", start = { 1, 5 }, dir = { -1, 0 } },
	{ id = "double", tag = "x2", branch = "luck", name = "Double Find", emoji = "✌️", desc = "+5% chance to get a 2nd item from a crate", effect = { doubleFind = 0.05 },
		costs = { 2, 2 }, parent = "luck_3", start = { -1, 6 }, dir = { 0, 1 } }, -- 4 → 2 niveaux (v9, décision de l'auteur)
	-- Arbre v8 (2026-12-03, décisions de l'auteur) : Treasure Nose, Better Pity et Quick Unboxing retirés (remboursés,
	-- DataService v8). À leur place : Power Dig V-VIII (à droite de Lucky Charm), plus de visiteurs (vers la gauche puis
	-- vers le haut jusqu'à Gift Shop) et plus d'argent par visiteur (sous Crate Workshop, jusqu'aux Power Dig V-VIII).
	-- `first` = numéro du 1er niveau (V) ; `bridge` = suite-pont : elle relie deux bouts de l'arbre et s'achète
	-- depuis l'un OU l'autre (chaque point demande son voisin d'un côté ou de l'autre, `anyOf`).
	-- v9 (décision de l'auteur) : les deux coins de la boucle (crew1, crew2) sont UN boost des ouvriers chacun :
	-- leurs éclats sont plus grands (`workerArea`, DigService). Ce sont des suites-ponts d'un seul point.
	-- Noms Big Crowds, Big Spenders, Strong Workers et le +50 % des ouvriers : validés par l'auteur (2026-12-03).
	{ id = "power2", tag = "++", branch = "dig", name = "Power Dig", first = 5, emoji = "💪", desc = "+0.25 shovel damage", effect = { damage = 0.25 },
		costs = { 1, 2, 2, 2 }, parent = "lucky", start = { 3, 5 }, dir = { 1, 0 } },
	{ id = "crowd", tag = "+10%", branch = "museum", name = "Big Crowds", emoji = "👥", desc = "+10% visitors", effect = { visitorMult = 0.1 },
		costs = { 1, 2, 2 }, parent = "luck_5", bridge = "crew1", start = { -4, 5 }, dir = { -1, 0 } },
	{ id = "crew1", tag = "+50%", branch = "dig", name = "Strong Workers", emoji = "👷", desc = "Workers dig 50% bigger chunks", effect = { workerArea = 0.5 },
		costs = { 2 }, parent = "crowd_3", bridge = "crowd2_1", start = { -7, 5 } },
	{ id = "crowd2", tag = "+10%", branch = "museum", name = "Big Crowds", first = 4, emoji = "👥", desc = "+10% visitors", effect = { visitorMult = 0.1 },
		costs = { 2, 2, 2 }, parent = "crew1", bridge = "gift_3", start = { -7, 4 }, dir = { 0, -1 } },

	-- BOX : la porte se montre après Stronger Shovel V
	-- (v8 : la porte donnait « Crates open 5% faster », inutile puisqu'on peut passer l'attente : +5 % d'argent par visiteur)
	{ id = "boxes", tag = "+5%", branch = "box", gate = true, name = "Crate Workshop", emoji = "🧰", desc = "Opens crate research. +5% money per visitor", effect = { valueMult = 0.05 },
		costs = { 2 }, parent = "shovel_5", start = { 7, 0 } },
	{ id = "slots", tag = "+2", branch = "box", name = "Bigger Drop Zone", emoji = "🧱", desc = "+2 crate spots behind your museum (15 max)", effect = { depositSlots = 2 },
		costs = { 1, 2, 2 }, parent = "boxes", start = { 7, -1 }, dir = { 0, -1 } },
	{ id = "money", tag = "+10%", branch = "box", name = "Big Spenders", emoji = "💰", desc = "+10% money per visitor", effect = { valueMult = 0.1 },
		costs = { 1, 2, 2, 2 }, parent = "boxes", bridge = "crew2", start = { 7, 1 }, dir = { 0, 1 } },
	{ id = "crew2", tag = "+50%", branch = "dig", name = "Strong Workers", emoji = "👷", desc = "Workers dig 50% bigger chunks", effect = { workerArea = 0.5 },
		costs = { 2 }, parent = "money_4", bridge = "power2_4", start = { 7, 5 } },
}

-- Points de l'arbre, générés à partir des suites (index Config.NodesById en bas du fichier)
local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII" }
Config.Nodes = {}
for _, s in Config.TreeSeries do
	local n = #s.costs
	local dir = s.dir or { 0, 0 }
	local first = s.first or 1
	for i = 1, n do
		local id = n == 1 and s.id or (s.id .. "_" .. i)
		local requires = i == 1 and (s.parent and { s.parent } or {}) or { s.id .. "_" .. (i - 1) }
		if s.bridge then
			-- suite-pont : le voisin de l'autre côté (le point suivant, ou `bridge` pour le dernier) suffit aussi
			table.insert(requires, i == n and s.bridge or (s.id .. "_" .. (i + 1)))
		end
		table.insert(Config.Nodes, {
			id = id,
			series = s.id,
			tier = i,
			tiers = n,
			branch = s.branch,
			gate = s.gate,
			name = n == 1 and s.name or (s.name .. " " .. ROMAN[first + i - 1]),
			emoji = s.emoji,
			tag = s.tag,
			desc = s.desc,
			effect = s.effect,
			cost = s.costs[i],
			currency = s.currency,
			requires = requires,
			anyOf = s.bridge ~= nil, -- vrai : UN des points de `requires` suffit (suite-pont) ; sinon il les faut tous
			pos = { s.start[1] + dir[1] * (i - 1), s.start[2] + dir[2] * (i - 1) },
		})
	end
end

-- Les prérequis d'un point sont-ils remplis ? `has(id)` dit si le joueur possède le point `id`.
-- Point ordinaire : tous ses `requires` ; point d'une suite-pont (`anyOf`) : un seul suffit.
function Config.NodeReqsMet(node, has)
	if node.anyOf then
		for _, r in node.requires do
			if has(r) then
				return true
			end
		end
		return #node.requires == 0
	end
	for _, r in node.requires do
		if not has(r) then
			return false
		end
	end
	return true
end

-- ICÔNES 3D (rendues dans Blender : assets/blender/build_assets.py ; ids aussi dans assets/blender/icon_ids.json)
-- Clés : hud_<menu>, box_<type>, et l'id de chaque objet (Config.Artifacts).
Config.Icons = {
	box_Basic = "rbxassetid://93896421809828",
	box_Epic = "rbxassetid://82089413606698",
	box_Legendary = "rbxassetid://87915518218389",
	box_Rare = "rbxassetid://89501165410011",
	hud_bag = "rbxassetid://77613543976384",
	hud_box = "rbxassetid://87050040174613",
	hud_dig = "rbxassetid://94207674049852",
	hud_elevator = "rbxassetid://105533031471332",
	hud_flask = "rbxassetid://109842412098417",
	hud_friends = "rbxassetid://103737555410937",
	hud_gift = "rbxassetid://73924108450178",
	hud_index = "rbxassetid://86026559523070",
	hud_map = "rbxassetid://107784596642665",
	hud_money = "rbxassetid://138992471984683",
	hud_museum = "rbxassetid://79957032270190",
	hud_safe = "rbxassetid://111272865716639",
	hud_research = "rbxassetid://110956947117246",
	hud_store = "rbxassetid://78670453006118",
	-- Foreuse « design » (modèle 3D de la foreuse, penchée, cailloux, étincelles) : assets/blender/drill_icon.py
	-- puis finish_drill_icon.py. Bouton Drills du menu My Museum (retour de l'auteur 2026-12-03 : pas un engrenage)
	ui_drill = "rbxassetid://80559077751401",
	-- Icônes d'interface du « Free Icon Pack v3.1 » (@gvesster, licence : usage en jeu, pas de redistribution ;
	-- fichiers dans assets/icon_pack/ui, hors git). Remplacent les emojis : table UIKit.EMOJI_ICONS.
	ui_backpack = "rbxassetid://102170549517848",
	ui_arrow = "rbxassetid://81327326510530", -- (« Downgrade 1st Outline » : flèche des indicateurs ⬇, choix de l'auteur 2026-12-02)
	ui_heart = "rbxassetid://78321757012548",
	ui_planet = "rbxassetid://81300851155784",
	ui_player = "rbxassetid://92002322556949",
	ui_bolt = "rbxassetid://88929261235031",
	ui_book = "rbxassetid://82896939628298",
	ui_box = "rbxassetid://134453365102890",
	ui_cart = "rbxassetid://90529539348441",
	ui_cash = "rbxassetid://115191393949606",
	ui_check = "rbxassetid://120792206018748",
	ui_chest = "rbxassetid://93046426652299",
	ui_close = "rbxassetid://118083853237681",
	ui_clover = "rbxassetid://87979045720531",
	ui_friend = "rbxassetid://98503954761204",
	ui_invite = "rbxassetid://123002667188153", -- (« Add Player 1st Outline », Free Icon Pack v3.1 : bouton INVITE)
	ui_gear = "rbxassetid://110672172523634",
	ui_gift = "rbxassetid://108378033534170",
	ui_lock = "rbxassetid://109769513515894",
	ui_magnet = "rbxassetid://132583201446164",
	ui_pin = "rbxassetid://133836857453835",
	ui_potion = "rbxassetid://110338817139290",
	ui_rebirth = "rbxassetid://109051281081065",
	ui_scroll = "rbxassetid://94991253246067",
	ui_shovel = "rbxassetid://120123659205587",
	ui_star = "rbxassetid://139679466065378",
	ui_target = "rbxassetid://111639341902976",
	ui_trophy = "rbxassetid://108390996739706",
	ui_token = "rbxassetid://76531608302903", -- (« Purple Coin 1st Outline », Free Icon Pack v3.1 : monnaie Tokens, 2026-12-03)
	ui_unlock = "rbxassetid://86179570261216",
	ui_upgrade = "rbxassetid://72590746085148",
	r1_blanche = "rbxassetid://108939483568854",
	r1_bois = "rbxassetid://93004543138708",
	r1_boite = "rbxassetid://98613189093817",
	r1_croix = "rbxassetid://108718499172978",
	r1_grise = "rbxassetid://96632091892131",
	r1_gros = "rbxassetid://87270192189081",
	r1_joystick = "rbxassetid://133641562219196",
	r1_manette = "rbxassetid://77628996970955",
	r1_media = "rbxassetid://93016082553182",
	r1_monolithe = "rbxassetid://80128186878588",
	r1_mouvement = "rbxassetid://98769043066731",
	r1_noire = "rbxassetid://133895418704690",
	r1_pad = "rbxassetid://130470831956124",
	r1_poche = "rbxassetid://104478718562935",
	r1_portable = "rbxassetid://96790873398382",
	r1_pro = "rbxassetid://78156447830993",
	r1_tour = "rbxassetid://121286258960794",
	r1_vague = "rbxassetid://96187930041937",
	r3_alu = "rbxassetid://115164588801705",
	r3_brique = "rbxassetid://75581852001073",
	r3_carte = "rbxassetid://70611880228888",
	r3_clavier = "rbxassetid://121712153395585",
	r3_ecran = "rbxassetid://100335457347766",
	r3_fauteuil = "rbxassetid://97459746116881",
	r3_notch = "rbxassetid://109089592474500",
	r3_ordi = "rbxassetid://132696857571704",
	r3_portable = "rbxassetid://132429745223449",
	r3_tablette = "rbxassetid://89243850805436",
	r3_terminal = "rbxassetid://85992180602203",
	r3_tour = "rbxassetid://118349196820304",
	r3_triple = "rbxassetid://99229680084384",
	r5_vr = "rbxassetid://117841902659696",
	r3_clapet = "rbxassetid://110963128257347",
	r4_souris = "rbxassetid://80064810324394",
	r4_casque = "rbxassetid://71527381378597",
	r4_canette = "rbxassetid://87542856278970",
	r4_disque = "rbxassetid://102142269956728",
	r4_micro = "rbxassetid://80600964258052",
	r4_tele = "rbxassetid://126650996623012",
	r5_tablette = "rbxassetid://135356672107254",
	r5_galaxy = "rbxassetid://77181707283618",
	r5_drone = "rbxassetid://101022027193329",
	r5_robot = "rbxassetid://80736871401023",
}

-- INDEX ---------------------------------------------------------------------
Config.ArtifactsById = {}
Config.ArtifactsByRegion = {}
for _, r in Config.Regions do
	Config.ArtifactsByRegion[r.id] = { Common = {}, Rare = {}, Epic = {}, Legendary = {}, all = {} }
end
-- Ordre de l'index : par monde, puis par rareté (le Legendary en dernier, retour de l'auteur 2026-12-03), puis dans
-- l'ordre de Config.Artifacts ; le numéro (#001…) suit cet ordre. Config.Artifacts lui-même n'est pas réordonné.
local indexOrder = {}
for i, a in Config.Artifacts do
	a._i = i
	table.insert(indexOrder, a)
end
table.sort(indexOrder, function(a, b)
	if a.region ~= b.region then
		return a.region < b.region
	end
	local ra, rb = Config.Rarity[a.rarity].rank, Config.Rarity[b.rarity].rank
	if ra ~= rb then
		return ra < rb
	end
	return a._i < b._i
end)
for i, a in indexOrder do
	a.number = i -- numéro dans l'index (#001…)
	a._i = nil
	local region = Config.Regions[a.region]
	a.value = Config.Rarity[a.rarity].baseValue * region.valueMult
	Config.ArtifactsById[a.id] = a
	table.insert(Config.ArtifactsByRegion[a.region][a.rarity], a.id)
	table.insert(Config.ArtifactsByRegion[a.region].all, a.id)
end

Config.NodesById = {}
for _, n in Config.Nodes do
	n.currency = n.currency or "research"
	n.max = 1 -- un point = un achat
	assert(not Config.NodesById[n.id], "duplicate tree point: " .. n.id)
	Config.NodesById[n.id] = n
end
for _, n in Config.Nodes do
	for _, r in n.requires do
		assert(Config.NodesById[r], ("%s requires unknown point %s"):format(n.id, r))
	end
end

-- Prix d'un point de l'arbre
function Config.NodeCost(node)
	return node.cost
end

-- Raison pour laquelle la case (x, z) du sol est interdite (texte pour le joueur), ou nil si elle est permise
function Config.PlaceCellWhy(x, z)
	local P = Config.Place
	if type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then
		return "Put it on your museum floor!"
	end
	if x % P.grid ~= 0 or z % P.grid ~= 0 or math.abs(x) > P.halfW or math.abs(z) > P.halfD then
		return "Put it on your museum floor!"
	end
	for _, r in P.reserved do
		if x >= r.x0 and x <= r.x1 and z >= r.z0 and z <= r.z1 then
			return r.why
		end
	end
	return nil
end

-- Vrai si la case (x, z) du sol est dans les limites, sur la grille et hors des zones réservées
function Config.PlaceCellOk(x, z)
	return Config.PlaceCellWhy(x, z) == nil
end

-- EMPLACEMENTS DES TRÉSORS (décision de l'auteur 2026-12-01 : comme les caisses, des places fixes marquées
-- d'un cube blanc quand on tient un trésor). Chaque étage a autant de places qu'il y a d'objets dans ses
-- mondes : rez-de-chaussée = mondes 1 et 2, étage 1 = mondes 3 et 4, étage 2 = monde 5 (paires de mondes,
-- choix de l'auteur) ; un étage au-delà n'a pas de place. Un trésor va dans n'importe quelle place libre.
-- 2026-12-02 (9 mondes, 4 prestiges) : un étage par prestige.
-- 2026-12-02, décision de l'auteur : le rez-de-chaussée garde les mondes 1 à 3 (le monde 3, ouvert au prestige 1, y
-- trouve de la place) ; on monte à l'étage pour le monde 4 : le joueur prend l'habitude d'aller en haut (parcours
-- « Go to Floor 1 » après le prestige 1) avant d'y poser ses objets. La suite est décalée d'un monde.
Config.FloorWorlds = { { 1, 2, 3 }, { 4, 5 }, { 6, 7 }, { 8, 9 } }
-- Répartition (retour de l'auteur 2026-12-02 : pas aux extrémités) : deux lignes de l'avant au fond, au 1/4 et
-- aux 3/4 de la largeur du sol (x = -x et +x), rangées centrées sur le milieu de la salle, écart `step` entre
-- deux rangées (au plus `maxStep`, resserré pour tenir entre -zMax et zMax).
-- Plus de `wide` objets sur un étage (rez-de-chaussée : mondes 1 à 3) : trois lignes (x = -x3, 0, +x3) au lieu de deux.
Config.TreasureSlotGrid = { x = 16, zMax = 20, maxStep = 16, wide = 10, x3 = 24 }
-- Places en plus, au-delà d'une par objet (demande de l'auteur 2026-12-03 : « il y a de la place pour 2 » au
-- rez-de-chaussée) : [étage + 1] = nombre. Elles s'ajoutent APRÈS les places de la grille, qui ne bougent pas : d'abord
-- les cases libres de la grille (coin de la dernière rangée), puis `spare` (rangée du fond, centre d'abord).
Config.FloorExtraSlots = { 2, 0, 0, 0 }
Config.TreasureSlotSpare = { { x = 0, z = 24 }, { x = 24, z = 24 }, { x = -16, z = 24 }, { x = 16, z = 24 } }

-- Nombre de places de l'étage f (0 = rez-de-chaussée)
function Config.FloorCapacity(f)
	local worlds = Config.FloorWorlds[(f or 0) + 1]
	if not worlds then
		return 0
	end
	local n = 0
	for _, a in Config.Artifacts do
		if table.find(worlds, a.region) then
			n += 1
		end
	end
	return n
end

-- Places de l'étage f, dans l'ordre où elles se remplissent : de l'avant (entrée) vers le fond, du milieu
-- vers les côtés. Liste de { x, z } (repère du sol du musée, cases de la grille, hors cases réservées).
local slotCache = {}
local function snap(v)
	local g = Config.Place.grid
	return math.floor(v / g + 0.5) * g
end
function Config.TreasureSlots(f)
	f = f or 0
	if not slotCache[f] then
		local G = Config.TreasureSlotGrid
		local n = Config.FloorCapacity(f)
		local list = {}
		if n > 0 then
			-- Deux lignes (x = -G.x et +G.x), rangées centrées ; l'écart reste sur la grille (multiple de 2 pas
			-- quand le nombre de rangées est pair, pour que les rangées tombent sur des cases)
			local g = Config.Place.grid
			local cols = n > (G.wide or math.huge) and 3 or 2
			local rows = math.ceil(n / cols)
			local unit = rows % 2 == 0 and 2 * g or g
			local step = rows > 1 and math.min(G.maxStep, 2 * G.zMax / (rows - 1)) or 0
			step = math.max(unit, math.floor(step / unit) * unit)
			local zs = {}
			for i = 1, rows do
				zs[i] = snap((i - (rows + 1) / 2) * step)
			end
			local best = { xs = cols == 3 and { -snap(G.x3), 0, snap(G.x3) } or { -snap(G.x), snap(G.x) }, zs = zs }
			-- Cellules ; une case réservée (ascenseur, Prestige…) se décale d'un cran vers le centre
			local all, used = {}, {}
			for _, z in best.zs do
				for _, x in best.xs do
					local tries = {
						{ x, z }, { x - math.sign(x) * 4, z }, { x - math.sign(x) * 8, z }, { x + 4, z }, { x - 4, z },
						{ x, z - math.sign(z) * 4 }, { x, z - math.sign(z) * 8 },
					}
					for _, t in tries do
						local key = t[1] .. "," .. t[2]
						if Config.PlaceCellOk(t[1], t[2]) and not used[key] then
							used[key] = true
							table.insert(all, { x = t[1], z = t[2] })
							break
						end
					end
				end
			end
			-- Ordre de remplissage : de l'avant (entrée) vers le fond, du milieu vers les côtés
			table.sort(all, function(a, b)
				if a.z ~= b.z then
					return a.z < b.z
				end
				if math.abs(a.x) ~= math.abs(b.x) then
					return math.abs(a.x) < math.abs(b.x)
				end
				return a.x < b.x
			end)
			for i = 1, math.min(n, #all) do
				list[i] = all[i]
			end
			-- Places en plus (Config.FloorExtraSlots) : cases de la grille restées libres, puis Config.TreasureSlotSpare
			local more = Config.FloorExtraSlots[f + 1] or 0
			local taken = {}
			for _, c in list do
				taken[c.x .. "," .. c.z] = true
			end
			local extra = {}
			for i = n + 1, #all do
				table.insert(extra, all[i])
			end
			for _, c in Config.TreasureSlotSpare do
				table.insert(extra, c)
			end
			for _, c in extra do
				if more <= 0 then
					break
				end
				local key = c.x .. "," .. c.z
				if not taken[key] and Config.PlaceCellOk(c.x, c.z) then
					taken[key] = true
					table.insert(list, { x = c.x, z = c.z })
					more -= 1
				end
			end
		end
		slotCache[f] = list
	end
	return slotCache[f]
end

-- Numéro de la place (x, z) de l'étage f, ou nil si ce n'est pas une place
function Config.TreasureSlotIndex(f, x, z)
	if type(f) ~= "number" or type(x) ~= "number" or type(z) ~= "number" then
		return nil
	end
	for i, s in Config.TreasureSlots(f) do
		if s.x == x and s.z == z then
			return i
		end
	end
	return nil
end

-- Emplacements de dépôt des box, dans l'ordre où ils s'ouvrent : rangée du milieu d'abord, du centre
-- vers les bords (repère local de BoxDeposit). Liste de { x, z }.
function Config.DepositSlots()
	local D = Config.Deposit
	if not D._slots then
		local list = {}
		for _, z in D.zRows do
			for _, x in D.cols do
				table.insert(list, { x = x, z = z })
			end
		end
		table.sort(list, function(a, b)
			local ra, rb = math.abs(a.z), math.abs(b.z)
			if ra ~= rb then
				return ra < rb
			end
			if math.abs(a.x) ~= math.abs(b.x) then
				return math.abs(a.x) < math.abs(b.x)
			end
			if a.z ~= b.z then
				return a.z < b.z
			end
			return a.x > b.x
		end)
		D._slots = list
	end
	return D._slots
end

-- Numéro (1..15) de l'emplacement (x, z), sinon nil
function Config.DepositSlotIndex(x, z)
	if type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then
		return nil
	end
	for i, s in Config.DepositSlots() do
		if s.x == x and s.z == z then
			return i
		end
	end
	return nil
end

-- Vrai si (x, z) est un emplacement de dépôt de box (ouvert ou non)
function Config.DepositCellOk(x, z)
	return Config.DepositSlotIndex(x, z) ~= nil
end

-- Prix du prochain ouvrier (`owned` ouvriers déjà achetés) ; nil = équipe complète
function Config.WorkerCost(owned)
	return Config.Workers.costs[(owned or 0) + 1]
end

-- PRIX FIXES PAR PARTIE (décision de l'auteur 2026-12-02 : Buy an Upgrade, gaming et foreuses ont chacun leur
-- propre courbe, jamais liée au revenu ni à l'argent du joueur). Le revenu fait un bond énorme à chaque prestige
-- (× 600 sur la valeur des objets, nouveaux mondes) : chaque courbe a ses prix pour la partie d'avant le prestige 1
-- et pour la partie du prestige 1 (Config.PriceRun = 1 ou 2), puis × RunScale (× 1 000 par prestige au-delà du 1er,
-- estimé : la simulation ne va pas encore jusqu'au prestige 2).
Config.RunScaleStep = 1000
function Config.PriceRun(prestige)
	return math.clamp((tonumber(prestige) or 0) + 1, 1, 2)
end
function Config.RunScale(prestige)
	return Config.RunScaleStep ^ math.max(0, (tonumber(prestige) or 0) - 1)
end

-- Prix du prochain niveau d'une amélioration du stand Upgrades (prix fixe : Config.Upgrades[id].base × growth ^ niveau,
-- × RunScale ; les améliorations n'existent qu'à partir du prestige 1)
function Config.UpgradeCost(id, level, prestige)
	local u = Config.Upgrades[id]
	if not u then
		return math.huge
	end
	return Config.RoundPrice(u.base * u.growth ^ math.max(0, tonumber(level) or 0) * Config.RunScale(prestige), true)
end

-- Prix du prestige n° (prestiges + 1) : le joueur doit avoir cette somme et la paie (décision de l'auteur 2026-12-01)
function Config.PrestigeNeed(prestiges)
	local P = Config.Prestige
	local n = #P.need
	if prestiges < n then
		return P.need[prestiges + 1]
	end
	return P.need[n] * P.needStep ^ (prestiges - n + 1)
end

-- GRANDS NOMBRES ------------------------------------------------------------------
-- Suffixes courts par paquet de 3 zéros : K, M, B, T, Qa, Qi, Sx, Sp, Oc, No, Dc (1e33), puis U/D/T… + Dc, Vg (1e63),
-- Tg (1e93)… jusqu'à Ce (1e303, centillion). Les nombres Luau vont jusqu'à ~1,8e308.
local SHORT = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No" }
do
	local units = { "", "U", "D", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No" }
	for _, tens in { "Dc", "Vg", "Tg", "Qd", "Qq", "Sg", "St", "Og", "Nn" } do
		for _, u in units do
			table.insert(SHORT, u .. tens)
		end
	end
	table.insert(SHORT, "Ce")
end
-- Noms longs (annonces, prix des mondes et du prestige) : « 1 Quadrillion »
local LONG = { "", "Thousand", "Million", "Billion", "Trillion", "Quadrillion", "Quintillion", "Sextillion", "Septillion",
	"Octillion", "Nonillion", "Decillion", "Undecillion", "Duodecillion", "Tredecillion", "Quattuordecillion",
	"Quindecillion", "Sexdecillion", "Septendecillion", "Octodecillion", "Novemdecillion", "Vigintillion" }
Config.NumberSuffixes = SHORT

-- Découpe n en (mantisse arrondie, rang du suffixe) ; 999 950 → (1, 3) et pas (1000, 2)
local function split(n)
	local abs = math.abs(n)
	if abs < 1000 then
		return n, 1
	end
	local k = math.floor(math.log10(abs) / 3 + 1e-9)
	local v = n / 10 ^ (3 * k)
	if math.floor(math.abs(v) + 0.5) >= 1000 then
		k += 1
		v = n / 10 ^ (3 * k)
	end
	return v, k + 1
end

local function trim(str)
	if str:find("%.") then
		str = str:gsub("0+$", ""):gsub("%.$", "") -- "1.00" -> "1", "2.50" -> "2.5"
	end
	return str
end

-- 1234 -> "1.23K", 1000 -> "1K", 2.5e6 -> "2.5M", 3e45 -> "3TDc", 1e303 -> "1Ce"
function Config.Format(n)
	n = tonumber(n) or 0
	if n ~= n then
		return "0"
	end
	local abs = math.abs(n)
	if abs == math.huge then
		return n > 0 and "∞" or "-∞"
	end
	if abs < 1000 then
		if abs > 0 and abs < 10 and math.floor(n) ~= n then
			return string.format("%.1f", n)
		end
		return tostring(math.floor(n))
	end
	local v, i = split(n)
	local va = math.abs(v)
	local fmt = va >= 100 and "%.0f" or (va >= 10 and "%.1f" or "%.2f")
	if i > #SHORT then
		return trim(string.format("%.2f", n / 10 ^ math.floor(math.log10(abs)))) .. "e" .. math.floor(math.log10(abs))
	end
	return trim(string.format(fmt, v)) .. SHORT[i]
end

-- 1e15 -> "1 Quadrillion", 2.5e9 -> "2.5 Billion" (au-delà des noms longs : comme Config.Format)
function Config.FormatName(n)
	n = tonumber(n) or 0
	if math.abs(n) < 1e6 or n ~= n or math.abs(n) == math.huge then
		return Config.Format(n)
	end
	local v, i = split(n)
	if i > #LONG then
		return Config.Format(n)
	end
	local va = math.abs(v)
	return trim(string.format(va >= 100 and "%.0f" or (va >= 10 and "%.1f" or "%.2f"), v)) .. " " .. LONG[i]
end

-- Appui long (s) pour poser une caisse ou un trésor, ouvrir une caisse prête, ramasser les caisses d'une foreuse,
-- débloquer / améliorer une foreuse et la zone gaming : invite E tenue, clic gauche tenu ou doigt posé
-- (téléphone depuis le 2026-12-02 ; ordinateur aussi, retour de l'auteur 2026-12-02 : tout partait au 1er clic)
Config.HoldTime = 0.8

-- QUÊTES DE LA SEMAINE (demande de l'auteur 2026-12-03, QuestService) : 4 quêtes (retours de l'auteur 2026-12-03 :
-- 50 bulles, 20 caisses, « Earn » retiré (les prestiges font tout monter), Complete a Collection, Unlock 5 Research), chacune monte d'un palier quand on
-- la réclame (but suivant plus grand) ; chaque réclamation donne des points ⭐ qui remplissent la barre de la semaine
-- (récompenses à paliers, données d'elles-mêmes quand la barre les atteint). Tout repart à zéro chaque lundi 00:00 UTC,
-- sauf les mondes déjà réclamés (`data.questWorlds` : un monde complet ne se réclame qu'une fois). Textes à valider
-- par l'auteur (`text` : %s = le but).
Config.Quests = {
	weekOffset = 4 * 86400, -- (os.time() 0 = un jeudi : + 4 jours = semaines du lundi au lundi)
	-- points ⭐ d'une réclamation selon le palier (le dernier se répète)
	points = { 10, 15, 20, 25, 30 },
	list = {
		{ id = "wish", emoji = "💬", color = Color3.fromRGB(255, 95, 140), text = "Tap %s Visitor Bubbles", goals = { 50, 100, 200, 400, 800 } },
		{ id = "crates", emoji = "📦", color = Color3.fromRGB(220, 130, 30), text = "Open %s Crates", goals = { 20, 40, 80, 150, 300 } },
		-- collection : le premier monde débloqué pas encore réclamé ; finie quand sa collection est complète (data.collections)
		{ id = "world", emoji = "🌍", color = Color3.fromRGB(150, 90, 255), text = "Complete a Collection", points = 30 },
		{ id = "research", emoji = "🔬", color = Color3.fromRGB(40, 170, 255), text = "Unlock %s Research Bubbles", goals = { 5, 10, 15, 25, 40 } }, -- (« bulles de recherche » : mot de l'auteur 2026-12-03, une bulle = un point de l'arbre acheté)
	},
	-- Barre de la semaine : `at` = points ⭐ ; `parts` = ce qu'on reçoit ; boost = data.boosts[clé] (secondes de jeu)
	track = {
		-- (ordre de l'auteur 2026-12-03 : 15 min de production, Epic du plus haut monde débloqué, recherche, 15 min de
		-- production, x1.5 chance 15 min, x1.5 argent 15 min, gros lot ; `best` = caisse du plus haut monde débloqué)
		{ at = 20, title = "15 min", parts = { { kind = "money", minutes = 15, min = 300 } } },
		{ at = 50, title = "Epic", parts = { { kind = "crate", crate = "Epic", best = true } } },
		{ at = 90, title = "+5", parts = { { kind = "research", amount = 5 } } },
		{ at = 140, title = "15 min", parts = { { kind = "money", minutes = 15, min = 300 } } },
		{ at = 200, title = "x1.5 Luck\n15 min", parts = { { kind = "boost", boost = "qLuck", minutes = 15 } } },
		{ at = 270, title = "x1.5 Money\n15 min", parts = { { kind = "boost", boost = "qMoney", minutes = 15 } } },
		{ at = 350, title = "x1.5 Both\n30 min", parts = { { kind = "boost", boost = "qLuck", minutes = 30 }, { kind = "boost", boost = "qMoney", minutes = 30 }, { kind = "money", minutes = 60, min = 1200 } } },
	},
	boosts = { qLuck = 1.5, qMoney = 1.5 }, -- chance = (1 + chance) × 1,5 − 1 ; argent × 1,5 (s'ajoutent aux bonus du Store)
}
function Config.QuestGoal(q, tier)
	local goals = q.goals
	if not goals then
		return 1
	end
	local n = #goals
	return goals[math.min(tier, n)] * 2 ^ math.max(0, tier - n)
end
function Config.QuestPoints(q, tier)
	return q.points or Config.Quests.points[math.min(tier, #Config.Quests.points)]
end

return Config
