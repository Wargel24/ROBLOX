--[[
	CollectService : l'argent empilé sur les trésors posés (data.placed[uid].bank, rempli par les visiteurs
	de MuseumService et par le hors-ligne) est ramassé quand le joueur passe tout près (Config.Collect.radius),
	sur le même étage de SON musée.
	- Aimant (BuyMagnet, payé en dollars du jeu, data.magnet = niveau 0 à 5, gardé au prestige ; niveau n après le prestige n - 1) :
	  rayon Config.Collect.magnet[niveau].radius (0 = tout l'étage).
	- Aimant géant (gamepass du Store giantMagnet, possession lue par PassService) : pas d'aimant automatique
	  (seulement le ramassage de base en frôlant un trésor) ; un toucher sur le bouton 🧲 « Collect » (remote CollectAll) ramasse tout le musée, d'où qu'on soit.
	Chaque ramassage envoie Remotes.Collected au client (pièces qui volent du trésor vers le joueur).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Visuals = require(ReplicatedStorage:WaitForChild("Visuals"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Collect = {}
local S
local giant = {} -- [player] = true : aimant géant donné par l'outil de test dans Studio
local lastBuy = {}
local lastAll = {}

function Collect.Init(services)
	S = services
end

function Collect.HasGiant(player)
	return giant[player] == true or S.Pass.Owns(player, "giantMagnet")
end

-- Studio uniquement (StudioDebug) : donner / retirer l'aimant géant sans gamepass
function Collect.SetGiant(player, on)
	giant[player] = on or nil
	S.Progression.MarkDirty(player)
end

-- Position du joueur dans le repère du sol de son musée : x, z locaux et étage (nil s'il n'a pas de corps)
local function localSpot(plot, player)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local floor = plot:FindFirstChild("Floor")
	if not hrp or not hum or hum.Health <= 0 or not floor then
		return nil
	end
	local lp = floor.CFrame:PointToObjectSpace(hrp.Position)
	local step = (plot:GetAttribute("StoryHeight") or 16) + 1
	local f = math.floor((lp.Y - floor.Size.Y / 2) / step)
	return lp.X, lp.Z, f, floor.Size
end

local takeBank

-- Ramasse ce qui est à portée ; renvoie la liste { {p = position monde, a = montant} } ramassée
local function collectFor(player, plot, data)
	local x, z, f, size = localSpot(plot, player)
	if not x then
		return nil
	end
	local C = Config.Collect
	local level, giantOn = Config.MagnetInUse(data.magnet, data.magnetUse, Collect.HasGiant(player)) -- (aimant choisi dans le menu)
	-- Aimant géant en service : pas d'aimant automatique, seulement le ramassage de base en frôlant un trésor
	-- (C.radius) ; le reste attend le toucher sur 🧲 « Collect » (CollectAll). Décision de l'auteur 2026-12-03 :
	-- des pièces attirées sans arrêt de tout l'étage, ce n'est pas beau.
	local lvl = not giantOn and C.magnet[level] or nil
	local radius = lvl and lvl.radius > 0 and lvl.radius or C.radius
	-- Dernier niveau de l'aimant : tout l'étage, à condition d'être dans la salle (petite marge au bord)
	local whole = lvl and lvl.radius == 0 and math.abs(x) <= size.X / 2 + 4 and math.abs(z) <= size.Z / 2 + 4
	return takeBank(player, plot, data, function(p)
		return p.f == f and (whole or (Vector2.new(p.x - x, p.z - z).Magnitude <= radius))
	end)
end

-- Ramasse l'argent des trésors choisis par `pick(p)` ; renvoie la liste envoyée au client (nil si rien)
function takeBank(player, plot, data, pick)
	local got, total = nil, 0
	for uid, p in data.placed do
		local bank = p.bank or 0
		if bank > 0 and pick(p) then
			p.bank = 0
			total += bank
			got = got or {}
			table.insert(got, { p = S.Museum.FloorCFrame(plot, p.f, p.x, p.z).Position + Vector3.new(0, Config.Pedestal.height + 1, 0), a = bank, u = uid })
		end
	end
	if got then
		S.Progression.Earn(data, total, "collect")
		S.Progression.MarkDirty(player)
	end
	return got
end

-- « 💰 $X » au-dessus de chaque trésor posé du musée
local function updateLabels(plot, data)
	local items = plot:FindFirstChild("Items")
	if not items then
		return
	end
	for _, m in items:GetChildren() do
		local p = data.placed[m.Name]
		if p then
			Visuals.setBank(m, p.bank or 0)
		end
	end
end

function Collect.Start()
	task.spawn(function()
		local labelClock = 0
		while true do
			local dt = task.wait(Config.Collect.tick)
			labelClock += dt
			local doLabels = labelClock >= 0.5
			if doLabels then
				labelClock = 0
			end
			for _, player in Players:GetPlayers() do
				local plot = S.Museum.GetPlot(player)
				local data = S.Data.Get(player)
				if plot and data and next(data.placed) then
					local got = collectFor(player, plot, data)
					if got then
						Remotes.Collected:FireClient(player, got)
					end
					if doLabels or got then
						updateLabels(plot, data)
					end
				end
			end
		end
	end)

	-- Aimant payé en dollars du jeu : achète le niveau suivant (5 niveaux, un de plus par prestige, gardé au prestige)
	Remotes.BuyMagnet.OnServerInvoke = function(player)
		local now = os.clock()
		if lastBuy[player] and now - lastBuy[player] < 0.3 then
			return false
		end
		lastBuy[player] = now
		local data = S.Data.Get(player)
		if not data then
			return false
		end
		local nextLvl = (data.magnet or 0) + 1
		local lvl = Config.Collect.magnet[nextLvl]
		if not lvl then
			return false, "Magnet is maxed!"
		end
		if (data.prestige or 0) < (lvl.minPrestige or 0) then
			return false, ("Prestige %d first!"):format(lvl.minPrestige)
		end
		if data.money < lvl.price then
			return false, "Not enough money"
		end
		S.Progression.Spend(data, lvl.price, "magnet")
		data.magnet = nextLvl
		data.magnetUse = nil -- (le nouvel aimant sert tout de suite : nil = le meilleur)
		S.Progression.Notify(player, "🧲 Magnet Lv " .. nextLvl .. "!", "big")
		S.Progression.MarkDirty(player)
		return true
	end

	-- Menu des aimants : choisir l'aimant avec lequel on joue (1 à data.magnet, ou Config.Collect.giantChoice si
	-- l'aimant géant est possédé). Remote créée ici si la place est plus ancienne que tools/BuildMap.luau
	if not Remotes:FindFirstChild("UseMagnet") then
		local r = Instance.new("RemoteFunction")
		r.Name = "UseMagnet"
		r.Parent = Remotes
	end
	Remotes.UseMagnet.OnServerInvoke = function(player, choice)
		local data = S.Data.Get(player)
		if not data or type(choice) ~= "number" or choice ~= math.floor(choice) then
			return false
		end
		local ok = (choice >= 1 and choice <= (data.magnet or 0))
			or (choice == Config.Collect.giantChoice and Collect.HasGiant(player))
		if not ok then
			return false
		end
		data.magnetUse = choice
		S.Progression.MarkDirty(player)
		return true
	end

	-- Aimant géant : un toucher sur le bouton 🧲 ramasse l'argent de tous les trésors du musée, tous étages,
	-- d'où qu'on soit (remote créée ici si la place est plus ancienne que tools/BuildMap.luau)
	if not Remotes:FindFirstChild("CollectAll") then
		local r = Instance.new("RemoteFunction")
		r.Name = "CollectAll"
		r.Parent = Remotes
	end
	Remotes.CollectAll.OnServerInvoke = function(player)
		local now = os.clock()
		if lastAll[player] and now - lastAll[player] < Config.Collect.giantCooldown then
			return false
		end
		lastAll[player] = now
		local data = S.Data.Get(player)
		local plot = S.Museum.GetPlot(player)
		if not data or not plot or not Collect.HasGiant(player) then
			return false
		end
		local got = takeBank(player, plot, data, function()
			return true
		end)
		if not got then
			return false, "Nothing to collect yet"
		end
		Remotes.Collected:FireClient(player, got)
		updateLabels(plot, data)
		local total = 0
		for _, g in got do
			total += g.a
		end
		return true, total
	end

	Players.PlayerRemoving:Connect(function(player)
		giant[player] = nil
		lastBuy[player] = nil
		lastAll[player] = nil
	end)
end

return Collect
