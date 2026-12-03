--[[
	BossService : arène des boss sur la place de la ville (demande de l'auteur 2026-12-03,
	docs/retours/2026-12-02-session-de-jeu/17_boss_zone_gaming.md).
	- Map.Arena.Boss1..4 (BuildMap) : écran, boss en briques, tabouret `BossSeat`, anneau `Ring` (attribut Radius) ;
	- compteur 🎮 = data.gaming.power (monte avec l'entraînement, PracticeService ; jamais remis à zéro) ;
	- entrer dans l'anneau d'un boss : compteur ≥ seuil (Config.Bosses[i].need) → le joueur s'assoit et « joue »
	  Config.Boss.fightTime secondes puis bat le boss (pas de hasard, décision de l'auteur) ; 1re victoire = bonus
	  permanent (data.gaming.beaten["i"], lu par Progression.GetEffects) ; sous le seuil → rien, l'écran tremble ;
	- aucun remote du client vers le serveur : l'entrée dans l'anneau est lue côté serveur. Remote BossFight
	  (serveur → client seulement) : { kind = "start" | "win" | "locked" | "cancel", boss = i, first = bool }.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local Boss = {}
local S
local fights = {} -- [player] = { boss = i, ends = os.clock() }
local inside = {} -- [player] = i : anneau où il se trouve (il faut en sortir pour relancer)
local lastEnd = {} -- [player] = os.clock() de la fin du dernier combat
local fightRemote

function Boss.Init(services)
	S = services
end

local function arena()
	local map = workspace:FindFirstChild("Map")
	return map and map:FindFirstChild("Arena")
end

local function bossModel(i)
	local a = arena()
	return a and a:FindFirstChild("Boss" .. i)
end

function Boss.Power(data)
	return type(data) == "table" and type(data.gaming) == "table" and (tonumber(data.gaming.power) or 0) or 0
end

function Boss.IsBeaten(data, i)
	return type(data) == "table" and type(data.gaming) == "table" and type(data.gaming.beaten) == "table"
		and data.gaming.beaten[tostring(i)] == true
end

-- Bat le boss i (combat fini ou outil de test) : bonus permanent à la 1re victoire. Renvoie true si c'est la 1re.
function Boss.Beat(player, data, i)
	local def = Config.Bosses[i]
	if not def or Boss.IsBeaten(data, i) then
		return false
	end
	data.gaming.beaten[tostring(i)] = true
	S.Stats.Event(player, "BossBeaten", i, { def.name, "Prestige " .. (data.prestige or 0) })
	S.Progression.MarkDirty(player)
	return true
end

local function stopFight(player, kind)
	local f = fights[player]
	if not f then
		return
	end
	fights[player] = nil
	lastEnd[player] = os.clock()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local m = bossModel(f.boss)
	local seat = m and m:FindFirstChild("BossSeat")
	if hum and seat and hum.SeatPart == seat then
		hum.Sit = false
		-- relevé devant l'anneau, côté place (sinon il retombe aussitôt dans l'anneau)
		local ring = m:FindFirstChild("Ring")
		local hrp = char:FindFirstChild("HumanoidRootPart")
		if ring and hrp then
			task.delay(0.1, function()
				if hrp.Parent then
					local out = (Vector3.zero - ring.Position) * Vector3.new(1, 0, 1)
					out = out.Magnitude > 0.1 and out.Unit or Vector3.xAxis
					local p = ring.Position + out * ((ring:GetAttribute("Radius") or Config.Boss.ringRadius) + 3) + Vector3.new(0, 3.2, 0)
					hrp.CFrame = CFrame.lookAt(p, p + out)
				end
			end)
		end
	end
	if seat then
		seat.Disabled = true -- (personne ne s'y assoit hors combat)
	end
	if kind == "win" then
		local data = S.Data.Get(player)
		local first = data and Boss.Beat(player, data, f.boss) or false
		fightRemote:FireClient(player, { kind = "win", boss = f.boss, first = first })
	else
		fightRemote:FireClient(player, { kind = kind or "cancel", boss = f.boss })
	end
end

-- Renvoie false si le combat ne peut pas commencer (tabouret pris par un autre joueur, boss pas chargé)
local function startFight(player, data, i, hum)
	local m = bossModel(i)
	local seat = m and m:FindFirstChild("BossSeat")
	if not seat or seat.Occupant then
		return false
	end
	if hum.SeatPart then
		hum.Sit = false
	end
	seat.Disabled = false
	seat:Sit(hum)
	fights[player] = { boss = i, ends = os.clock() + Config.Boss.fightTime }
	fightRemote:FireClient(player, { kind = "start", boss = i, power = Boss.Power(data), need = Config.Bosses[i].need, time = Config.Boss.fightTime })
	return true
end

local function step()
	local a = arena()
	if not a then
		return
	end
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local data = S.Data.Get(player)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local f = fights[player]
		if f then
			local m = bossModel(f.boss)
			local seat = m and m:FindFirstChild("BossSeat")
			if not (hum and hum.Health > 0 and seat and hum.SeatPart == seat) then
				stopFight(player, "cancel") -- sauté du tabouret, mort, parti : pas de victoire, on peut recommencer
			elseif now >= f.ends then
				stopFight(player, "win")
			end
			continue
		end
		if not (data and hum and hrp and hum.Health > 0) then
			inside[player] = nil
			continue
		end
		-- Dans quel anneau est-il ?
		local found
		for i in Config.Bosses do
			local m = a:FindFirstChild("Boss" .. i)
			local ring = m and m:FindFirstChild("Ring")
			if ring then
				local d = hrp.Position - ring.Position
				if Vector2.new(d.X, d.Z).Magnitude <= (ring:GetAttribute("Radius") or Config.Boss.ringRadius) and math.abs(d.Y) < 8 then
					found = i
					break
				end
			end
		end
		if found ~= inside[player] then
			inside[player] = found
			if found and now - (lastEnd[player] or 0) >= Config.Boss.retry then
				-- (arène fermée avant le prestige 1, comme la zone gaming qui remplit le compteur : 2026-12-03)
				local open = (tonumber(data.prestige) or 0) >= (Config.Practice.minPrestige or 0)
				if open and Boss.Power(data) >= Config.Bosses[found].need then
					if not startFight(player, data, found, hum) then
						-- tabouret pris par un autre joueur : on réessaie à chaque passage, le combat démarre dès qu'il
						-- se libère (sans avoir à ressortir de l'anneau)
						inside[player] = nil
					end
				else
					fightRemote:FireClient(player, { kind = "locked", boss = found })
				end
			elseif found then
				inside[player] = nil -- (trop tôt : on réessaie au prochain passage)
			end
		end
	end
end

function Boss.Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	fightRemote = remotes:FindFirstChild("BossFight")
	if not fightRemote then
		fightRemote = Instance.new("RemoteEvent")
		fightRemote.Name = "BossFight"
		fightRemote.Parent = remotes
	end
	Players.PlayerRemoving:Connect(function(p)
		-- Parti en plein combat : le tabouret redevient inutilisable hors combat (sinon le suivant s'y assoit sans
		-- combat et reste bloqué)
		local f = fights[p]
		local m = f and bossModel(f.boss)
		local seat = m and m:FindFirstChild("BossSeat")
		if seat then
			seat.Disabled = true
		end
		fights[p] = nil
		inside[p] = nil
		lastEnd[p] = nil
	end)
	task.spawn(function()
		local a = workspace:WaitForChild("Map"):WaitForChild("Arena", 30)
		for _, m in a and a:GetChildren() or {} do
			local seat = m:FindFirstChild("BossSeat")
			if seat then
				seat.Disabled = true
			end
		end
		while true do
			task.wait(0.2)
			local ok, err = pcall(step)
			if not ok then
				warn("[BossService] " .. tostring(err))
			end
		end
	end)
end

return Boss
