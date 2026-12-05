--[[
	MuseumService : un terrain par joueur.
	- objets posés librement au sol (pas de socle), à chaque étage, tournés par quarts de tour ;
	- étages gagnés par la renaissance + ascenseur dans le coin avant gauche (vu de la place) ;
	- box déposées à l'arrière du musée (minuteur affiché au-dessus) ;
	- petits visiteurs qui sortent du bloc central, paient devant chaque objet (l'argent s'empile sur
	  l'objet, CollectService le fait ramasser) puis y retournent ;
	- bulles d'envie, likes, barre de téléportation.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Visuals = require(ReplicatedStorage:WaitForChild("Visuals"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Museum = {}
local S
local plotsFolder = workspace:WaitForChild("Plots")
local playerPlot = {}
local boosts = {}
local visitorsByPlot = {}
local queues = {} -- [plot] = { modèles de la file d'attente, [1] = tête }
local queueLast = {} -- [plot] = os.clock() de la dernière arrivée dans la file
local lastShown = {} -- [plot] = os.clock() du dernier visiteur montré (Config.Museum.showEvery)
local clearQueue, updateQueueSign -- (définies avec la file d'attente, plus bas)
local accum = {}
local liked = {}
local lastTeleport = {}
local lastPlace = {}
local rng = Random.new()
local TELEPORT_COOLDOWN = 1.5

-- Visiteurs tout petits (le joueur fait ~5 studs de haut)
local BODY_HALF = 0.5
local VISITOR_COLORS = {
	Color3.fromRGB(255, 70, 90), Color3.fromRGB(40, 150, 255), Color3.fromRGB(60, 210, 80),
	Color3.fromRGB(255, 200, 0), Color3.fromRGB(170, 80, 255), Color3.fromRGB(255, 140, 0),
}
local SKIN = { Color3.fromRGB(255, 220, 185), Color3.fromRGB(225, 180, 140), Color3.fromRGB(160, 110, 75), Color3.fromRGB(110, 75, 50) }

function Museum.Init(services)
	S = services
end

function Museum.GetPlot(player)
	return playerPlot[player]
end

function Museum.GetBoost(player)
	local t = boosts[player]
	if t and t > os.clock() then
		return Config.Museum.boostMult
	end
	return 1
end

function Museum.GetBoostLeft(player)
	local t = boosts[player]
	return t and math.max(0, t - os.clock()) or 0
end

-- Hauteur d'un étage (plancher compris)
local function storyStep(plot)
	return (plot:GetAttribute("StoryHeight") or 16) + 1
end

-- Repère au ras du sol de l'étage `f` (0 = rez-de-chaussée), au point local (x, z) du musée
function Museum.FloorCFrame(plot, f, x, z)
	local floor = plot.Floor
	return floor.CFrame * CFrame.new(x or 0, floor.Size.Y / 2 + f * storyStep(plot), z or 0)
end

-- Charpente des musées en acier (retour de l'auteur, 2026-11-30 : plus de structure rose)
local STEEL = Color3.fromRGB(128, 138, 152)
local STEEL_DARK = Color3.fromRGB(78, 86, 100)
local ROOF = Color3.fromRGB(150, 160, 172)
local HATCH_X, HATCH_Z = 0, 0 -- trappe des visiteurs (centre de la salle)

local function newPart(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		p[k] = v
	end
	p.Parent = parent
	return p
end

-- ASCENSEUR -------------------------------------------------------------------------
-- Plateforme dans le coin avant gauche (vu de la place) de chaque étage. Le rez-de-chaussée est construit au
-- lancement ; les étages par buildFloor (même modèle).
function Museum.BuildElevator(plot, f, parent)
	local E = Config.Elevator
	local base = Museum.FloorCFrame(plot, f, E.x, E.z)
	local m = Instance.new("Model")
	m.Name = "Elevator" .. f
	local pad = newPart({
		Name = "Pad", Size = Vector3.new(E.size, 0.4, E.size), CFrame = base * CFrame.new(0, 0.2, 0),
		Color = Color3.fromRGB(255, 255, 255), CanCollide = true,
	}, m)
	Visuals.studs(pad, { Enum.NormalId.Top }, false)
	pad:SetAttribute("Elevator", true)
	pad:SetAttribute("PlotIndex", plot:GetAttribute("PlotIndex"))
	pad:SetAttribute("Floor", f)
	-- (Plus de barres ni de plaque au plafond : demande de l'auteur 2026-12-03, la plateforme seule)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(9, 0, 2.4, 0)
	bb.StudsOffset = Vector3.new(0, 7, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 90
	bb.Parent = pad
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 230, 80)
	t.TextStrokeTransparency = 0
	t.Text = "⬆️ ELEVATOR"
	t.Parent = bb
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ElevatorPrompt"
	prompt.ActionText = "Change floor"
	prompt.ObjectText = "Elevator"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = pad
	m.PrimaryPart = pad
	m.Parent = parent
	return m
end

-- ÉTAGES ------------------------------------------------------------------------------
-- Étage k (gagné par la renaissance) : plancher à tenons posé sur le toit du dessous, piliers de
-- couleur (on passe au travers), bords ouverts (pas de mur invisible), ascenseur.
-- Entre deux étages, DEUX plaques (idée de l'auteur, 2026-12-03), N = dessus du sol de l'étage du dessus :
--   sol `Slab` [N-0,6 ; N] · plafond `Ceiling` [N-1,2 ; N-0,6] · poutres `RoofBeam` [N-1,9 ; N-1,2] · plafonniers
--   `Lamp` [N-1,5 ; N-1,2]. Aucune face tournée du même côté au même niveau : sinon elles se battent à l'écran
--   (z-fighting, le sol clignotait). Le toit refait le même plafond au-dessus du dernier étage.
local SLAB_T, CEIL_T = 0.6, 0.6 -- épaisseurs du sol et du plafond
local BEAM_H, LAMP_H = 0.7, 0.3
local function buildFloor(plot, k)
	local floor = plot.Floor
	local w, d = floor.Size.X, floor.Size.Z
	local h = plot:GetAttribute("StoryHeight") or 16
	local base = Museum.FloorCFrame(plot, k, 0, 0)
	local folder = Instance.new("Folder")
	folder.Name = "Floor" .. k
	local slab = newPart({ Name = "Slab", Size = Vector3.new(w, SLAB_T, d), CFrame = base * CFrame.new(0, -SLAB_T / 2, 0), Color = floor.Color, CastShadow = false }, folder)
	slab:SetAttribute("Slab", k) -- le client le rend traversable (et transparent pour la caméra) quand on est dessous
	Visuals.studs(slab, { Enum.NormalId.Top }, "tiles")
	-- Plafond de l'étage du dessous : plaque à part, sous la dalle, qui dépasse de 0,6 tout autour
	newPart({ Name = "Ceiling", Size = Vector3.new(w + 1.2, CEIL_T, d + 1.2), CFrame = base * CFrame.new(0, -SLAB_T - CEIL_T / 2, 0), Color = STEEL_DARK, Material = Enum.Material.DiamondPlate, CanCollide = false, CanQuery = false }, folder)
	for _, x in { -w / 2, w / 2 } do
		for _, z in { -d / 2, 0, d / 2 } do
			newPart({ Name = "Pillar", Size = Vector3.new(1.6, h, 1.6), CFrame = base * CFrame.new(x, h / 2, z), Color = STEEL, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false }, folder)
		end
	end
	-- (Plus de garde-corps invisibles : retour de l'auteur 2026-12-02, « pas de vitre à l'étage » ; on peut sauter
	-- d'un étage, on retombe sur la pelouse autour du musée)
	-- Poutres d'acier accrochées sous le plafond du dessus (plafond de l'étage k+1 ou du toit)
	local beamY = h + 1 - SLAB_T - CEIL_T - BEAM_H / 2
	for _, z in { -d / 2 + 1, d / 2 - 1 } do
		newPart({ Name = "RoofBeam", Size = Vector3.new(w + 1, BEAM_H, 2), CFrame = base * CFrame.new(0, beamY, z), Color = STEEL_DARK, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false }, folder)
	end
	for _, x in { -w / 2 + 1, w / 2 - 1 } do
		newPart({ Name = "RoofBeam", Size = Vector3.new(2, BEAM_H, d - 2), CFrame = base * CFrame.new(x, beamY, 0), Color = STEEL_DARK, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false }, folder)
	end
	local label = newPart({ Name = "Label", Size = Vector3.new(14, 3, 0.4), CFrame = base * CFrame.new(0, h - 2.5, -d / 2 - 0.4), Color = Color3.fromRGB(28, 32, 70), CanCollide = false, CanQuery = false }, folder)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 30
	sg.Parent = label
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Text = ("FLOOR %d"):format(k + 1)
	t.Parent = sg
	Museum.BuildElevator(plot, k, folder)
	folder.Parent = plot.Floors
end

-- TOIT --------------------------------------------------------------------------------
-- Toit PLAT en tôle posé sur le dernier étage (les étages s'empilent dessous ; retour de l'auteur,
-- 2026-11-30). Il ne fait pas d'ombre et chaque étage a ses plafonniers : l'intérieur reste éclairé.
-- Au plafond du rez-de-chaussée : la trappe d'où tombent les visiteurs (et où ils remontent).

local function lamps(plot, k, parent)
	local floor = plot.Floor
	local w, d = floor.Size.X, floor.Size.Z
	local h = plot:GetAttribute("StoryHeight") or 16
	local base = Museum.FloorCFrame(plot, k, 0, 0)
	for _, x in { -w / 4, w / 4 } do
		for _, z in { -d / 4, d / 4 } do
			local lamp = newPart({
				Name = "Lamp", Size = Vector3.new(8, LAMP_H, 3), CFrame = base * CFrame.new(x, h + 1 - SLAB_T - CEIL_T - LAMP_H / 2, z),
				Color = Color3.fromRGB(255, 244, 214), Material = Enum.Material.Neon,
				CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
			}, parent)
			local light = Instance.new("SurfaceLight")
			light.Face = Enum.NormalId.Bottom
			light.Angle = 120
			light.Range = 22
			light.Brightness = 1.6
			light.Color = Color3.fromRGB(255, 240, 210)
			light.Shadows = false
			light.Parent = lamp
		end
	end
end

local function buildRoof(plot, top)
	local old = plot:FindFirstChild("Roof")
	if old then
		old:Destroy()
	end
	local floor = plot.Floor
	local w, d = floor.Size.X, floor.Size.Z
	local h = plot:GetAttribute("StoryHeight") or 16
	local base = Museum.FloorCFrame(plot, top, 0, 0) * CFrame.new(0, h + 1, 0)
	local m = Instance.new("Model")
	m.Name = "Roof"
	local function part(props)
		props.CanCollide = false
		props.CanQuery = false
		props.CanTouch = false
		props.CastShadow = false
		props.Material = props.Material or Enum.Material.Metal
		return newPart(props, m)
	end
	-- Plafond du dernier étage (même plaque que `Ceiling` des étages), puis la tôle du toit et son rebord par-dessus
	part({ Name = "Ceiling", Size = Vector3.new(w + 1.2, CEIL_T, d + 1.2), CFrame = base * CFrame.new(0, -SLAB_T - CEIL_T / 2, 0), Color = STEEL_DARK, Material = Enum.Material.DiamondPlate })
	part({ Name = "Panel", Size = Vector3.new(w + 3, 0.8, d + 3), CFrame = base * CFrame.new(0, -SLAB_T + 0.4, 0), Color = ROOF, Material = Enum.Material.DiamondPlate })
	-- Rebord en acier tout autour
	for _, e in { { 0, -(d + 3) / 2, w + 4, 1 }, { 0, (d + 3) / 2, w + 4, 1 }, { -(w + 3) / 2, 0, 1, d + 4 }, { (w + 3) / 2, 0, 1, d + 4 } } do
		part({ Name = "Rim", Size = Vector3.new(e[3], 1.6, e[4]), CFrame = base * CFrame.new(e[1], 0.7, e[2]), Color = STEEL_DARK })
	end
	-- Plafonniers de chaque étage (rez-de-chaussée compris)
	for k = 0, top do
		lamps(plot, k, m)
	end
	-- Trappe des visiteurs au plafond du rez-de-chaussée
	local hb = Museum.FloorCFrame(plot, 0, HATCH_X, HATCH_Z) * CFrame.new(0, h - 0.6, 0)
	part({ Name = "Hatch", Size = Vector3.new(5, 1.2, 5), CFrame = hb, Color = STEEL_DARK })
	part({ Name = "HatchHole", Size = Vector3.new(3.6, 0.2, 3.6), CFrame = hb * CFrame.new(0, -0.62, 0), Color = Color3.fromRGB(20, 22, 28), Material = Enum.Material.SmoothPlastic })
	for _, c in { { 0, -2.6, 5.4, 0.3 }, { 0, 2.6, 5.4, 0.3 }, { -2.6, 0, 0.3, 5.4 }, { 2.6, 0, 0.3, 5.4 } } do
		part({ Name = "HatchTrim", Size = Vector3.new(c[3], 0.4, c[4]), CFrame = hb * CFrame.new(c[1], -0.5, c[2]), Color = Color3.fromRGB(255, 200, 40), Material = Enum.Material.SmoothPlastic })
	end
	m:SetAttribute("RoofSize", Vector3.new(w + 4, 2, d + 4))
	m.WorldPivot = base
	m.Parent = plot
end

-- RENDU -------------------------------------------------------------------------------
local function itemKey(data, p)
	local owned = data.artifacts[p.id]
	return ("%s:%d:%d:%d:%d:%d"):format(p.id, owned and owned.level or 1, p.f, p.x, p.z, p.r)
end

-- « +$X/s » sous le niveau de chaque objet posé (part de l'objet dans le revenu du musée)
local function updateRates(plot, data)
	local folder = plot:FindFirstChild("Items")
	if not folder or not data then
		return
	end
	local interval = S.Progression.VisitorInterval(data)
	for _, m in folder:GetChildren() do
		local p = data.placed[m.Name]
		if p then
			Visuals.setRate(m, S.Progression.ArtifactValue(data, p.id) / interval)
		end
	end
end

local function renderItems(plot, data)
	local folder = plot:FindFirstChild("Items")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Items"
		folder.Parent = plot
	end
	local want = data and data.placed or {}
	for _, m in folder:GetChildren() do
		local p = want[m.Name]
		if not p or m:GetAttribute("Key") ~= itemKey(data, p) then
			m:Destroy()
		end
	end
	local plotIndex = plot:GetAttribute("PlotIndex")
	for uid, p in want do
		if not folder:FindFirstChild(uid) and Config.ArtifactsById[p.id] then
			local owned = data.artifacts[p.id]
			local m = Visuals.item(p.id, owned and owned.level or 1)
			m.Name = uid
			m:SetAttribute("Key", itemKey(data, p))
			m:SetAttribute("Uid", uid)
			m:SetAttribute("PlotIndex", plotIndex)
			m:SetAttribute("Floor", p.f)
			m:PivotTo(Museum.FloorCFrame(plot, p.f, p.x, p.z) * CFrame.Angles(0, p.r * math.pi / 2, 0))
			-- Pas cliquable : les infos (niveau, argent par seconde) sont au-dessus de l'objet
			m.Parent = folder
		end
	end
	updateRates(plot, data)
end

local function depositText(d)
	local left = d.at - os.time()
	if left <= 0 then
		return "OPEN!", Color3.fromRGB(90, 255, 60)
	end
	return ("%d:%02d"):format(left // 60, left % 60), Color3.new(1, 1, 1)
end

-- Ligne du monde d'une caisse déposée, avec la chance du joueur à côté (« 🌍 WORLD 1  🍀 +28% ») :
-- la chance rend ses trésors plus rares à l'ouverture (demande de l'auteur 2026-12-01 : la rendre visible)
local function worldText(data, d)
	local text = "🌍 WORLD " .. tostring(d.r or 1)
	local pct = data and math.floor(S.Progression.GetEffects(data).luck * 100 + 0.5) or 0
	if pct > 0 then
		text ..= ('  <font color="#78FF6E">🍀 +%d%%</font>'):format(pct)
	end
	return text
end

-- Caisse posée sur quelqu'un (retours de l'auteur 2026-12-02 : on restait coincé dedans, elle est solide ;
-- 2026-12-03 : le pousser à côté le faisait tomber dans la caisse voisine) : tant qu'un personnage est dans son
-- emprise, elle est traversable (il en sort en marchant, par où il veut) ; dès que plus personne n'est dedans,
-- elle redevient solide et on ne peut plus y rentrer.
local function anyoneInside(m)
	local cf, size = m:GetBoundingBox()
	local half = size / 2
	local margin = 1.2 -- (demi-largeur du corps)
	for _, pl in Players:GetPlayers() do
		local hrp = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
		if hrp then
			local lp = cf:PointToObjectSpace(hrp.Position)
			if math.abs(lp.X) < half.X + margin and math.abs(lp.Z) < half.Z + margin and lp.Y < half.Y + 3 and lp.Y > -half.Y - 1 then
				return true
			end
		end
	end
	return false
end

local function letOut(m)
	if not anyoneInside(m) then
		return
	end
	local solid = {}
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.CanCollide then
			p.CanCollide = false
			table.insert(solid, p)
		end
	end
	task.spawn(function()
		repeat
			task.wait(0.2)
		until not m.Parent or not anyoneInside(m)
		for _, p in solid do
			p.CanCollide = true
		end
	end)
end

local function renderDeposits(plot, data)
	local zone = plot.Backroom:FindFirstChild("BoxDeposit")
	local folder = plot.Backroom:FindFirstChild("Deposits")
	if not zone or not folder then
		return
	end
	local want = data and data.deposits or {}
	for _, m in folder:GetChildren() do
		if not want[m.Name] then
			m:Destroy()
		end
	end
	for uid, d in want do
		if not folder:FindFirstChild(uid) and Config.Boxes[d.k] then
			local m = Visuals.box(d.k, d.r, { solid = true })
			m.Name = uid
			m:SetAttribute("Uid", uid)
			m:SetAttribute("PlotIndex", plot:GetAttribute("PlotIndex"))
			m:SetAttribute("ReadyAt", d.at)
			m:SetAttribute("Kind", d.k) -- (icône de la caisse dans la pop-up « Crate Ready! » du client)
			m:PivotTo(zone.CFrame * CFrame.new(d.x, zone.Size.Y / 2, d.z))
			local body = m.PrimaryPart
			local cd = Instance.new("ClickDetector")
			cd.Name = "BoxClick"
			cd.MaxActivationDistance = 400
			cd.Parent = m -- couvercle et ruban recouvrent la caisse : le clic vaut pour tout le modèle
			-- Au-dessus : nom de la caisse et rareté (à sa couleur), puis le minuteur
			local def = Config.Boxes[d.k]
			local rar = Config.Rarity[def.rarity]
			local bb = Instance.new("BillboardGui")
			bb.Name = "Timer"
			bb.Size = UDim2.new(6, 0, 3.8, 0)
			bb.StudsOffset = Vector3.new(0, m:GetAttribute("Height") / 2 + 2.5, 0)
			bb.LightInfluence = 0
			bb.MaxDistance = 120
			bb.Parent = body
			local function line(name, y, h, text, color)
				local t = Instance.new("TextLabel")
				t.Name = name
				t.Position = UDim2.fromScale(0, y)
				t.Size = UDim2.fromScale(1, h)
				t.BackgroundTransparency = 1
				t.Font = Enum.Font.FredokaOne
				t.TextScaled = true
				t.TextStrokeTransparency = 0
				t.Text, t.TextColor3 = text, color
				t.Parent = bb
				return t
			end
			-- « Common Crate » (le nom dit déjà la rareté), puis le monde en toutes lettres, en plus du chiffre sur
			-- la caisse : chaque caisse appartient à un monde et donne ses trésors (retours de l'auteur 2026-12-01)
			line("CrateName", 0, 0.3, def.name, rar.color)
			local world = line("World", 0.3, 0.22, worldText(data, d), Color3.fromRGB(255, 225, 90))
			world.RichText = true
			local t = line("Text", 0.52, 0.48, "", Color3.new(1, 1, 1))
			t.Text, t.TextColor3 = depositText(d)
			m.Parent = folder
			letOut(m)
		end
	end
end

function Museum.Render(plot, data)
	renderItems(plot, data)
	renderDeposits(plot, data)
	S.Drill.Render(plot, data) -- foreuses de l'arrière-boutique (verrouillées si le terrain est libre)
	local want = data and data.prestige or 0
	local have = plot:GetAttribute("FloorsBuilt") or 0
	if have ~= want then
		plot.Floors:ClearAllChildren()
		for k = 1, want do
			buildFloor(plot, k)
		end
		plot:SetAttribute("FloorsBuilt", want)
	end
	local roof = plot:FindFirstChild("Roof")
	if not roof or roof:GetAttribute("Top") ~= want then
		buildRoof(plot, want)
		plot.Roof:SetAttribute("Top", want)
	end
	local sg = plot.Sign.SurfaceGui
	if data then
		-- (❤️ en tête : le client le montre en icône, ce qu'il ne sait pas faire au milieu d'un texte)
		sg.Info.Text = ("❤️ %d  ·  %d floor%s"):format(plot:GetAttribute("Likes") or 0, want + 1, want == 0 and "" or "s")
	else
		sg.Title.Text = "Available"
		sg.Info.Text = ""
	end
end

function Museum.Refresh(player)
	local plot = playerPlot[player]
	if plot then
		Museum.Render(plot, S.Data.Get(player))
	end
end

-- PLOTS -------------------------------------------------------------------------------
function Museum.Assign(player)
	local list = plotsFolder:GetChildren()
	table.sort(list, function(a, b)
		return a:GetAttribute("PlotIndex") < b:GetAttribute("PlotIndex")
	end)
	for _, plot in list do
		if (plot:GetAttribute("OwnerUserId") or 0) == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			plot:SetAttribute("OwnerName", player.DisplayName)
			local data = S.Data.Get(player)
			plot:SetAttribute("Likes", data and data.likes or 0)
			plot.Sign.SurfaceGui.Title.Text = player.DisplayName .. "'s"
			playerPlot[player] = plot
			visitorsByPlot[plot] = {}
			queues[plot] = {}
			accum[player] = 0
			return plot
		end
	end
	return nil
end

function Museum.SpawnCharacter(player, character)
	local plot = playerPlot[player]
	if not plot then
		return
	end
	local hrp = character:WaitForChild("HumanoidRootPart", 10)
	if hrp then
		task.wait()
		-- Nouveau joueur : il apparaît sur la place, juste devant le bac de fouille (côté de son musée),
		-- le client trace le chemin jaune jusqu'au sable
		local data = S.Data.Get(player)
		local map = workspace:FindFirstChild("Map")
		local site = map and map:FindFirstChild("DigSite")
		if data and data.tutorial == 0 and site then
			local dir = (plot.Floor.Position - site.Position) * Vector3.new(1, 0, 1)
			dir = dir.Magnitude > 0 and dir.Unit or Vector3.new(0, 0, -1)
			local pos = site.Position + dir * ((site:GetAttribute("Radius") or 28) + 12) + Vector3.new(0, 4, 0)
			character:PivotTo(CFrame.lookAt(pos, Vector3.new(site.Position.X, pos.Y, site.Position.Z)))
		else
			character:PivotTo(plot.SpawnPoint.CFrame + Vector3.new(0, 3, 0))
		end
	end
end

-- Déplace un personnage. S'il est assis, on le lève d'abord (soudure du siège retirée) : un siège
-- soudé au personnage, même ancré, partirait avec lui (bug du canapé de la zone gaming, 2026-12-01).
function Museum.MoveCharacter(char, cf)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if seat then
		for _, w in seat:GetChildren() do
			if w:IsA("JointInstance") or w:IsA("WeldConstraint") then
				if w.Part1 and w.Part1:IsDescendantOf(char) then
					w:Destroy()
				end
			end
		end
		hum.Sit = false
		-- (le temps que le client reprenne la main sur son personnage, sinon il le renvoie au canapé)
		task.wait(0.15)
	end
	char:PivotTo(cf)
end

-- Destination de la barre de téléportation ("dig" | "museum" | "shops"), ou nil si inconnue
function Museum.TeleportTarget(player, where)
	if where == "museum" then
		local plot = playerPlot[player]
		local spawn = plot and plot:FindFirstChild("SpawnPoint")
		return spawn and spawn.CFrame
	elseif string.match(where, "^floor:%d+$") then
		-- Menu Museum de la barre du haut (2026-12-03) : étage n de SON musée (0 = rez-de-chaussée), seulement
		-- s'il est construit ; on arrive à la sortie de l'ascenseur, tourné vers le centre de l'étage
		local plot = playerPlot[player]
		local f = tonumber(string.match(where, "^floor:(%d+)$"))
		if not (plot and plot:FindFirstChild("Floor")) or f > (plot:GetAttribute("FloorsBuilt") or 0) then
			return nil
		end
		local E = Config.Elevator
		local from = Museum.FloorCFrame(plot, f, E.x, E.z).Position
		local center = Museum.FloorCFrame(plot, f, 0, 0).Position
		return CFrame.lookAt(from, Vector3.new(center.X, from.Y, center.Z))
	elseif where == "dig" then
		return S.City.DigTarget()
	elseif where == "shops" then
		return S.City.ShopsTarget()
	elseif where == "upgrades" or where == "lab" or where == "prestige" then
		-- Rappels « Upgrade! » (anneau du stand Upgrades de la place), « Research! » (anneau du labo de SON
		-- musée) et « Prestige Ready! » (anneau du totem de SON musée) : on arrive dans l'anneau, le menu
		-- s'ouvre tout seul
		local holder
		if where == "upgrades" then
			local map = workspace:FindFirstChild("Map")
			holder = map and map:FindFirstChild("Stalls") and map.Stalls:FindFirstChild("Upgrades")
		elseif where == "lab" then
			local plot = playerPlot[player]
			holder = plot and plot:FindFirstChild("Wing") and plot.Wing:FindFirstChild("Lab")
		else
			local plot = playerPlot[player]
			holder = plot and plot:FindFirstChild("Totem")
		end
		local zone = holder and holder:FindFirstChild("ShopZone")
		local part = zone and (zone:IsA("BasePart") and zone or zone:IsA("Model") and zone.PrimaryPart or zone:FindFirstChildWhichIsA("BasePart"))
		if not part then
			return nil
		end
		local bench = holder:FindFirstChild("Bench") or holder:FindFirstChild("Counter") or holder:FindFirstChild("Pillar")
		local lp = bench and bench:IsA("BasePart") and bench.Position or holder:IsA("PVInstance") and holder:GetPivot().Position or part.Position
		if (lp - part.Position).Magnitude < 1 then
			return part.CFrame
		end
		return CFrame.lookAt(part.Position, Vector3.new(lp.X, part.Position.Y, lp.Z))
	elseif where == "practice" then
		-- Rappel « Go Practice! » (joueur inactif) : dans le cercle du canapé de SON terrain (il s'y assoit)
		local plot = playerPlot[player]
		local gaming = plot and plot:FindFirstChild("Wing") and plot.Wing:FindFirstChild("Gaming")
		local ring = gaming and gaming:FindFirstChild("SeatRing")
		local part = ring and ring.PrimaryPart
		return part and part.CFrame
	elseif string.match(where, "^boss:%d$") then
		-- Notification « BOSS READY! » (2026-12-03) : dans l'anneau du boss n de l'arène (le combat se lance, BossService
		-- vérifie le compteur 🎮), face à son écran. Arène fermée avant le prestige 1.
		local data = S.Data.Get(player)
		if not data or (data.prestige or 0) < (Config.Practice.minPrestige or 0) then
			return nil
		end
		local map = workspace:FindFirstChild("Map")
		local m = map and map:FindFirstChild("Arena") and map.Arena:FindFirstChild("Boss" .. string.sub(where, 6))
		local ring = m and m:FindFirstChild("Ring")
		local part = ring and (ring:IsA("BasePart") and ring or ring:IsA("Model") and ring.PrimaryPart or ring:FindFirstChildWhichIsA("BasePart"))
		if not part then
			return nil
		end
		local seat = m:FindFirstChild("BossSeat")
		local look = seat and seat.Position or m:GetPivot().Position
		return CFrame.lookAt(part.Position, Vector3.new(look.X, part.Position.Y, look.Z))
	elseif where == "gift" then
		-- Notification « Gift Ready! » : dans l'anneau du cadeau géant de la place (le menu s'ouvre en arrivant)
		local map = workspace:FindFirstChild("Map")
		local gift = map and map:FindFirstChild("Stalls") and map.Stalls:FindFirstChild("Daily")
		local zone = gift and gift:FindFirstChild("ShopZone")
		local part = zone and zone.PrimaryPart
		local look = gift and gift:FindFirstChild("Gift")
		if not part then
			return nil
		end
		local lp = look and look:IsA("BasePart") and look.Position or (gift:GetPivot().Position)
		return CFrame.lookAt(part.Position, Vector3.new(lp.X, part.Position.Y, lp.Z))
	elseif where == "drill" or where == "crates" or string.match(where, "^drill:%d$") then
		-- Notifications « New Drill! » / « Crate Ready! » (client) : à côté de la foreuse
		-- (« drill:<n> » = la foreuse n, « drill » = la prochaine à débloquer) ou devant la première caisse
		-- prête, à l'arrière de SON musée. Le serveur choisit l'endroit.
		local plot = playerPlot[player]
		local data = S.Data.Get(player)
		local back = plot and plot:FindFirstChild("Backroom")
		local floor = plot and plot:FindFirstChild("Floor")
		if not (back and floor and data) then
			return nil
		end
		local spot, look
		if where ~= "crates" then
			local slots = back:FindFirstChild("DrillSlots")
			local want = tonumber(string.match(where, "^drill:(%d)$"))
			for i = 1, Config.Drills.count do
				if (want and i == want) or (not want and not data.drills[tostring(i)]) then
					local slot = slots and slots:FindFirstChild("D" .. i)
					local rig = slot and slot:FindFirstChild("Rig")
					local ps = rig and rig:FindFirstChild("PromptSpot")
					local sign = rig and rig:FindFirstChild("Sign")
					if ps and sign then
						spot = Vector3.new(ps.Position.X, slot.Position.Y + slot.Size.Y / 2, ps.Position.Z)
						look = sign.Position
					end
					break
				end
			end
		else
			local deps = back:FindFirstChild("Deposits")
			local zone = back:FindFirstChild("BoxDeposit")
			local best
			for _, m in deps and deps:GetChildren() or {} do
				if m:IsA("Model") and (best == nil or (m:GetAttribute("Ready") and not best:GetAttribute("Ready"))) then
					best = m
				end
			end
			if best and zone then
				local p = best:GetPivot().Position
				local dir = (floor.Position - p) * Vector3.new(1, 0, 1)
				dir = dir.Magnitude > 0 and dir.Unit or Vector3.new(0, 0, -1)
				spot = Vector3.new(p.X, zone.Position.Y + zone.Size.Y / 2, p.Z) + dir * 6
				look = p
			elseif zone then
				-- Aucune caisse posée (bouton Drop Zone du menu Museum) : au bord de la zone, côté musée
				local dir = (floor.Position - zone.Position) * Vector3.new(1, 0, 1)
				dir = dir.Magnitude > 0 and dir.Unit or Vector3.new(0, 0, -1)
				local top = zone.Position + Vector3.new(0, zone.Size.Y / 2, 0)
				spot = top + dir * 6
				look = top
			end
		end
		if not spot then
			return nil
		end
		return CFrame.lookAt(spot, Vector3.new(look.X, spot.Y, look.Z))
	end
	return nil
end

function Museum.Release(player)
	local plot = playerPlot[player]
	if plot then
		for _, v in visitorsByPlot[plot] or {} do
			v:Destroy()
		end
		visitorsByPlot[plot] = nil
		plot.Visitors:ClearAllChildren()
		clearQueue(plot)
		updateQueueSign(player, plot, nil)
		plot:SetAttribute("OwnerUserId", 0)
		plot:SetAttribute("OwnerName", "")
		plot:SetAttribute("Likes", 0)
		Museum.Render(plot, nil)
	end
	playerPlot[player] = nil
	boosts[player] = nil
	accum[player] = nil
	liked[player] = nil
	lastTeleport[player] = nil
	lastPlace[player] = nil
end

-- PLACEMENT -----------------------------------------------------------------------------
local function cellTaken(data, f, x, z)
	for _, p in data.placed do
		if p.f == f and p.x == x and p.z == z then
			return true
		end
	end
	return false
end

-- Pose l'objet `id` (pris dans l'inventaire). Renvoie true ou false + message.
function Museum.Place(player, data, id, f, x, z, r)
	if typeof(id) ~= "string" or typeof(f) ~= "number" or typeof(r) ~= "number" then
		return false
	end
	if f ~= math.floor(f) or f < 0 or f > data.prestige then
		return false, "This floor is locked"
	end
	if r ~= math.floor(r) or r < 0 or r > 3 then
		return false
	end
	if not Config.TreasureSlotIndex(f, x, z) then
		return false, "Put it on a free spot!" -- (places fixes, comme les caisses)
	end
	local pos = table.find(data.inventory, id)
	if not pos then
		return false, "Item not found"
	end
	-- Un seul exemplaire de chaque trésor au musée (décision de l'auteur 2026-12-03) : le doublon se vend au stand Sell
	for _, p in data.placed do
		if p.id == id then
			return false, "Go sell it at the shop!"
		end
	end
	if cellTaken(data, f, x, z) then
		return false, "Something is already here"
	end
	table.remove(data.inventory, pos)
	local uid = tostring(data.nextUid)
	data.nextUid += 1
	data.placed[uid] = { id = id, f = f, x = x, z = z, r = r }
	S.Progression.HotbarClean(data)
	if data.tutorial == 3 then
		data.tutorial = 4
	end
	return true, uid
end

-- VISITEURS -------------------------------------------------------------------------------
-- Sur un trésor (étiquette « Level » trouvée) : « +$X » collé au bord droit du socle, monte jusqu'à la ligne
-- « Nom  Lv n » (Visuals.moneyPopPath, même trajet que l'argent récolté ; retour de l'auteur 2026-12-03)
local function popMoney(part, amount)
	local from, to = Visuals.moneyPopPath(part)
	if not from then
		from, to = Vector3.new(0, 3, 0), Vector3.new(0, 6.5, 0)
	end
	local bb = Instance.new("BillboardGui")
	bb.Size = Visuals.MONEY_POP_SIZE
	bb.StudsOffset = from
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 140
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(120, 255, 120)
	t.TextStrokeTransparency = 0
	t.Text = "+$" .. Config.Format(amount)
	t.Parent = bb
	bb.Parent = part
	TweenService:Create(bb, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = to }):Play()
	TweenService:Create(t, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(bb, 1.3)
end

-- Le visiteur paie le trésor : l'argent s'empile dessus (p.bank) jusqu'à ce que le joueur vienne le
-- ramasser (CollectService)
local function payAt(player, uid, times)
	local data = S.Data.Get(player)
	local p = data and data.placed[uid]
	if not p or (times or 1) <= 0 then
		return 0
	end
	-- `times` : plusieurs visiteurs « invisibles » paient d'un coup (rythme plus rapide que les images)
	local amount = S.Progression.ArtifactValue(data, p.id) * Museum.GetBoost(player) * (times or 1)
	-- Toujours empilé sur le trésor, même au début du tutoriel (décision de l'auteur 2026-12-01) : le joueur vient le
	-- ramasser (étape « Collect Money »)
	p.bank = (p.bank or 0) + amount
	S.Progression.MarkDirty(player) -- (total à ramasser dans l'état : tracé du tutoriel)
	return amount
end

local function makeVisitor()
	local m = Instance.new("Model")
	m.Name = "Visitor"
	local color = VISITOR_COLORS[rng:NextInteger(1, #VISITOR_COLORS)]
	local body = newPart({ Name = "Body", Size = Vector3.new(0.9, BODY_HALF * 2, 0.6), Color = color, CanCollide = false, CanQuery = true })
	body.Parent = m
	local head = newPart({
		Name = "Head", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.85, Color = SKIN[rng:NextInteger(1, #SKIN)],
		Anchored = false, CanCollide = false, Massless = true,
	})
	head.CFrame = body.CFrame * CFrame.new(0, BODY_HALF + 0.38, 0)
	local face = Instance.new("Decal")
	face.Texture = "rbxasset://textures/face.png"
	face.Face = Enum.NormalId.Front
	face.Parent = head
	head.Parent = m
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = body
	weld.Part1 = head
	weld.Parent = body
	local cd = Instance.new("ClickDetector")
	cd.Name = "VisitorClick"
	cd.MaxActivationDistance = 400
	cd.Parent = body
	m.PrimaryPart = body
	return m
end

-- Visiteurs figés (attribut Hold sur le corps : leçon « Tap the Visitor » du tutoriel, le jeu s'arrête) :
-- ils ne repartent qu'une fois l'attribut retiré, un déplacement en cours se met en pause
local function tweenTo(body, cf, t, style, dir)
	while body.Parent and body:GetAttribute("Hold") do
		task.wait(0.1)
	end
	local tween = TweenService:Create(body, TweenInfo.new(t, style or Enum.EasingStyle.Linear, dir or Enum.EasingDirection.Out), { CFrame = cf })
	local hold = body:GetAttributeChangedSignal("Hold"):Connect(function()
		if body:GetAttribute("Hold") then
			tween:Pause()
		else
			tween:Play()
		end
	end)
	local gone = body.AncestryChanged:Connect(function()
		if not body:IsDescendantOf(game) then
			tween:Cancel() -- (sinon un déplacement en pause attendrait pour toujours)
		end
	end)
	tween:Play()
	tween.Completed:Wait()
	hold:Disconnect()
	gone:Disconnect()
end

local function walkTo(body, pos, speed)
	local from = body.Position
	local dir = (pos - from) * Vector3.new(1, 0, 1)
	local dist = dir.Magnitude
	if dist < 0.1 then
		return
	end
	body.CFrame = CFrame.lookAt(from, from + dir.Unit)
	tweenTo(body, CFrame.lookAt(pos, pos + dir.Unit), dist / speed)
end

-- CHEMIN DES VISITEURS : les socles sont pleins, les visiteurs ne passent que par les cases libres de la grille
-- de pose (Config.Place.grid, repère local du sol) ; en ligne droite dès qu'aucun socle ne gêne.
local GRID = Config.Place.grid
local CLEAR = Config.Pedestal.size / 2 + 0.5 -- demi-côté d'un socle + demi-largeur d'un visiteur

local function cellKey(x, z)
	return x .. ":" .. z
end

-- Cases bloquées du rez-de-chaussée : les objets posés
local function blockedCells(data)
	local occ = {}
	for _, p in data.placed do
		if p.f == 0 then
			occ[cellKey(p.x, p.z)] = true
		end
	end
	return occ
end

-- Case libre : dans la salle, sans objet, hors de l'ascenseur
local function cellFree(occ, x, z)
	local E = Config.Elevator
	return math.abs(x) <= Config.Place.halfW and math.abs(z) <= Config.Place.halfD and not occ[cellKey(x, z)]
		and not (math.abs(x - E.x) <= E.size / 2 + 1 and math.abs(z - E.z) <= E.size / 2 + 1)
end

-- Vrai si le point (x, z) touche un socle
local function hitsPedestal(occ, x, z)
	local gx, gz = math.floor(x / GRID) * GRID, math.floor(z / GRID) * GRID
	for _, cx in { gx, gx + GRID } do
		for _, cz in { gz, gz + GRID } do
			if occ[cellKey(cx, cz)] and math.abs(x - cx) < CLEAR and math.abs(z - cz) < CLEAR then
				return true
			end
		end
	end
	return false
end

local function lineClear(occ, a, b)
	local steps = math.max(1, math.ceil((b - a).Magnitude / 0.5))
	for i = 1, steps - 1 do
		local p = a:Lerp(b, i / steps)
		if hitsPedestal(occ, p.X, p.Y) then
			return false
		end
	end
	return true
end

-- Chemin (liste de Vector2 x, z) de la case `from` à la case `to`, ou nil
local function findPath(occ, from, to)
	local startKey, goalKey = cellKey(from.X, from.Y), cellKey(to.X, to.Y)
	local prev, queue, head = { [startKey] = false }, { from }, 1
	while head <= #queue do
		local c = queue[head]
		head += 1
		if cellKey(c.X, c.Y) == goalKey then
			break
		end
		for dx = -1, 1 do
			for dz = -1, 1 do
				if dx ~= 0 or dz ~= 0 then
					local n = c + Vector2.new(dx * GRID, dz * GRID)
					local k = cellKey(n.X, n.Y)
					-- en diagonale seulement si les deux cases d'à côté sont libres (sinon on frôle un socle)
					if prev[k] == nil and cellFree(occ, n.X, n.Y)
						and (dx == 0 or dz == 0 or (cellFree(occ, c.X + dx * GRID, c.Y) and cellFree(occ, c.X, c.Y + dz * GRID))) then
						prev[k] = c
						table.insert(queue, n)
					end
				end
			end
		end
	end
	if prev[goalKey] == nil then
		return nil
	end
	local cells, c = {}, to
	while c do
		table.insert(cells, 1, c)
		c = prev[cellKey(c.X, c.Y)]
	end
	-- lissage : on saute les cases intermédiaires tant que la ligne droite est libre
	local path, i = { cells[1] }, 1
	while i < #cells do
		local j = #cells
		while j > i + 1 and not lineClear(occ, cells[i], cells[j]) do
			j -= 1
		end
		table.insert(path, cells[j])
		i = j
	end
	return path
end

local function snap(v)
	return Vector2.new(math.floor(v.X / GRID + 0.5) * GRID, math.floor(v.Y / GRID + 0.5) * GRID)
end

-- Case libre et atteignable d'où regarder l'objet : devant lui d'abord, sinon sur un côté, sinon derrière
local function standCell(occ, from, p)
	local a = (p.r or 0) * math.pi / 2
	local front = Vector2.new(-math.sin(a), -math.cos(a))
	local side = Vector2.new(front.Y, -front.X)
	for _, dir in { front, side, -side, -front } do
		local c = snap(Vector2.new(p.x, p.z) + dir * GRID)
		if cellFree(occ, c.X, c.Y) then
			local path = findPath(occ, from, c)
			if path then
				return c, path
			end
		end
	end
	return nil
end

local function setWish(visitor, id)
	visitor:SetAttribute("Wish", id)
	local old = visitor.Body:FindFirstChild("WishGui")
	if old then
		old:Destroy()
	end
	if not id then
		return
	end
	-- Bulle : l'objet voulu, et une petite bulle « ? » à moitié dessus (il le cherche). Le client la rend
	-- cliquable (une copie dans PlayerGui) : cliquer la bulle ou le visiteur, c'est pareil.
	local bb = Instance.new("BillboardGui")
	bb.Name = "WishGui"
	bb.Size = UDim2.new(3.3, 0, 3.3, 0)
	bb.StudsOffset = Vector3.new(0, 3.1, 0)
	bb.LightInfluence = 0
	bb.AlwaysOnTop = true
	bb.MaxDistance = 160
	local function bubble(name, pos, size, text, z)
		local bg = Instance.new("Frame")
		bg.Name = name
		bg.Position = pos
		bg.Size = size
		bg.BackgroundColor3 = Color3.new(1, 1, 1)
		bg.ZIndex = z
		bg.Parent = bb
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = bg
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(255, 190, 40)
		st.Thickness = 3
		st.Parent = bg
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(0.8, 0.8)
		t.Position = UDim2.fromScale(0.1, 0.1)
		t.BackgroundTransparency = 1
		t.TextScaled = true
		t.Font = Enum.Font.FredokaOne
		t.TextColor3 = Color3.fromRGB(255, 150, 0)
		t.Text = text
		t.ZIndex = z
		t.Parent = bg
		return bg
	end
	local item = bubble("Item", UDim2.fromScale(0, 0.22), UDim2.fromScale(0.78, 0.78), Config.ArtifactsById[id].emoji, 1)
	-- Icône 3D de l'objet à la place de son emoji (demande de l'auteur 2026-12-02), l'emoji reste si elle manque
	local icon = Config.Icons[id]
	if icon then
		local t = item:FindFirstChildOfClass("TextLabel")
		t.Text = ""
		local img = Instance.new("ImageLabel")
		img.Name = "Icon"
		img.BackgroundTransparency = 1
		img.Image = icon
		img.ScaleType = Enum.ScaleType.Fit
		img.Size = t.Size
		img.Position = t.Position
		img.ZIndex = 1
		img.Parent = item
	end
	-- Icône d'argent du HUD à la place du « ? » : toucher la bulle rapporte de l'argent (demande de l'auteur 2026-12-05)
	local ask = bubble("Ask", UDim2.fromScale(0.58, 0), UDim2.fromScale(0.42, 0.42), "💵", 2)
	local cash = Config.Icons.ui_cash
	if cash then
		local t = ask:FindFirstChildOfClass("TextLabel")
		t.Text = ""
		local img = Instance.new("ImageLabel")
		img.Name = "Icon"
		img.BackgroundTransparency = 1
		img.Image = cash
		img.ScaleType = Enum.ScaleType.Fit
		img.Size = t.Size
		img.Position = t.Position
		img.ZIndex = 2
		img.Parent = ask
	end
	bb.Parent = visitor.Body
end

-- FILE D'ATTENTE devant le musée (Config.Queue, demande de l'auteur 2026-12-01) : sa longueur montre
-- l'affluence (Config.QueueLength des visiteurs/min). Les visiteurs affichés sortent de la tête de la file.
local QUEUE_SPEED = 6

local function floorPoint(plot, x, z)
	return Museum.FloorCFrame(plot, 0, x, z).Position + Vector3.new(0, BODY_HALF, 0)
end

-- Place n° i de la file, tournée vers la place de devant (la tête regarde la porte)
local function queueCFrame(plot, i)
	local x, z = Config.QueueSlot(i)
	local here = floorPoint(plot, x, z)
	local ax, az
	if i > 1 then
		ax, az = Config.QueueSlot(i - 1)
	else
		ax, az = Config.Queue.door.x, Config.Queue.door.z
	end
	local ahead = floorPoint(plot, ax, az)
	return CFrame.lookAt(here, Vector3.new(ahead.X, here.Y, ahead.Z))
end

-- Déplacement sans attendre (la file avance pendant que le reste continue)
local function glideTo(body, cf, speed)
	local dist = (cf.Position - body.Position).Magnitude
	if dist < 0.05 then
		body.CFrame = cf
		return
	end
	local dir = (cf.Position - body.Position) * Vector3.new(1, 0, 1)
	if dir.Magnitude > 0.05 then
		body.CFrame = CFrame.lookAt(body.Position, body.Position + dir.Unit)
	end
	TweenService:Create(body, TweenInfo.new(dist / speed, Enum.EasingStyle.Linear), { CFrame = cf }):Play()
end

-- Tout le monde avance d'une place
local function shiftQueue(plot)
	for i, m in queues[plot] or {} do
		if m.Parent then
			glideTo(m.Body, queueCFrame(plot, i), QUEUE_SPEED)
		end
	end
end

-- Ajoute / retire une personne au bout de la file pour coller à l'affluence voulue
local function updateQueue(player, plot, data)
	local q = queues[plot]
	local folder = plot:FindFirstChild("Queue")
	if not q or not folder then
		return
	end
	local vpm = next(data.placed) ~= nil and 60 / S.Progression.VisitorInterval(data) or 0
	local want = Config.QueueLength(vpm)
	local now = os.clock()
	if #q < want and now - (queueLast[plot] or 0) >= Config.Queue.refill * 0.9 then
		queueLast[plot] = now
		-- arrive de la place (bord du terrain), passe devant la file et prend la dernière place
		local i = #q + 1
		local slot = queueCFrame(plot, i)
		local sx = Config.Queue.headX + 3
		local v = makeVisitor()
		local click = v.Body:FindFirstChild("VisitorClick")
		if click then
			click:Destroy() -- (dans la file, il n'a pas encore d'envie)
		end
		local start = floorPoint(plot, sx, -45)
		v.Body.CFrame = CFrame.new(start)
		v.Head.CFrame = v.Body.CFrame * CFrame.new(0, BODY_HALF + 0.38, 0)
		v.Name = "Waiting"
		v.Parent = folder
		table.insert(q, v)
		task.spawn(function()
			local _, z = Config.QueueSlot(i)
			walkTo(v.Body, floorPoint(plot, sx, z), QUEUE_SPEED)
			if v.Parent and v.Parent == folder then
				local pos = table.find(q, v)
				if pos then
					glideTo(v.Body, queueCFrame(plot, pos), QUEUE_SPEED)
				end
			end
		end)
	elseif #q > want then
		-- moins d'affluence : le dernier s'en va vers la place
		local v = table.remove(q)
		v.Name = "Leaving"
		task.spawn(function()
			walkTo(v.Body, floorPoint(plot, Config.Queue.headX + 3, -45), QUEUE_SPEED)
			v:Destroy()
		end)
	end
end

function clearQueue(plot)
	for _, m in queues[plot] or {} do
		m:Destroy()
	end
	queues[plot] = nil
	queueLast[plot] = nil
	local folder = plot:FindFirstChild("Queue")
	for _, m in folder and folder:GetChildren() or {} do
		if m:IsA("Model") then
			m:Destroy()
		end
	end
end

-- Panneau derrière la file, le calcul complet : ce que les trésors rapportent sans amélioration, visiteurs/min,
-- bonus d'argent par visiteur, puis le total par seconde
function updateQueueSign(player, plot, data)
	local board = plot:FindFirstChild("Queue") and plot.Queue:FindFirstChild("QueueSign")
	local rows = board and board:FindFirstChild("SurfaceGui") and board.SurfaceGui:FindFirstChild("Rows")
	if not rows then
		return
	end
	local vpm, bonus, income, base = 0, "x1", 0, 0
	if data then
		base = S.Progression.BaseIncomePerSecond(data)
		vpm = next(data.placed) ~= nil and 60 / S.Progression.VisitorInterval(data) or 0
		local boost = Museum.GetBoost(player)
		income = S.Progression.IncomePerSecond(data) * boost
		-- « 🔄 x600 💵 » : tout ce qui multiplie l'argent d'un visiteur (prestiges, Upgrades, recherche, bonus de
		-- l'Index des mondes, amis, boosts), calculé pour que le panneau tombe juste :
		-- trésors × (visiteurs / rythme de base) × ce multiplicateur = total
		local visitorRatio = Config.Museum.visitorInterval / S.Progression.VisitorInterval(data)
		local mult = base > 0 and income / (base * visitorRatio) or S.Progression.IncomeMultiplier(data) * boost
		bonus = "x" .. (mult < 10 and (("%.2f"):format(mult):gsub("%.?0+$", "")) or Config.Format(mult))
		if boost > 1 then
			bonus ..= " ⚡"
		end
	end
	if rows:FindFirstChild("Treasures") then
		rows.Treasures.Value.Text = "$" .. Config.Format(base) .. "/s"
	end
	rows.Visitors.Value.Text = (vpm >= 10 and Config.Format(math.floor(vpm)) or (("%.1f"):format(vpm):gsub("%.0$", ""))) .. "/min"
	rows.Bonus.Value.Text = bonus
	rows.Income.Value.Text = "$" .. Config.Format(income) .. "/s"
end

-- Un visiteur sort de la tête de la file, entre par la porte, regarde jusqu'à 4 objets du rez-de-chaussée,
-- puis va sous la trappe du plafond et repart par le toit. Les objets des étages paient aussi, sans visite affichée.
-- `count` visiteurs arrivent en même temps (rythme plus rapide que les images) : un seul est montré, les
-- autres paient sans être affichés.
local function spawnVisitor(player, plot, count)
	count = count or 1
	local data = S.Data.Get(player)
	if not data then
		return
	end
	local ground, upper = {}, {}
	for uid, p in data.placed do
		table.insert(p.f == 0 and ground or upper, uid)
	end
	if #ground + #upper == 0 then
		return
	end
	local list = visitorsByPlot[plot]
	if not list then
		return
	end
	data.stats.visitors = (data.stats.visitors or 0) + count
	for _, uid in upper do
		payAt(player, uid, count)
	end
	local now = os.clock()
	if #list >= Config.MuseumCrowd(60 / S.Progression.VisitorInterval(data)) or #ground == 0
		or now - (lastShown[plot] or 0) < Config.Museum.showEvery then
		-- Visiteurs « invisibles » : ils paient quand même
		for _, uid in ground do
			payAt(player, uid, count)
		end
		return
	end
	lastShown[plot] = now
	-- Les autres du lot paient tout de suite ; le visiteur montré paie en passant devant chaque objet
	for _, uid in ground do
		payAt(player, uid, count - 1)
	end
	for i = #ground, 2, -1 do
		local j = rng:NextInteger(1, i)
		ground[i], ground[j] = ground[j], ground[i]
	end
	-- Le visiteur sort de la tête de la file (ou de l'allée si elle est vide), entre par la porte, visite,
	-- puis va sous la trappe et remonte par le toit
	local top = Museum.FloorCFrame(plot, 0, 0, 0)
	local ceiling = (plot:GetAttribute("StoryHeight") or 16) - 1.5
	local center = (Museum.FloorCFrame(plot, 0, HATCH_X, HATCH_Z) * CFrame.new(0, BODY_HALF, 0)).Position
	local q = queues[plot]
	local v
	if q and #q > 0 then
		v = table.remove(q, 1)
		shiftQueue(plot)
		if not v.Body:FindFirstChild("VisitorClick") then
			local cd = Instance.new("ClickDetector")
			cd.Name = "VisitorClick"
			cd.MaxActivationDistance = 400
			cd.Parent = v.Body
		end
	else
		v = makeVisitor()
		v.Body.CFrame = queueCFrame(plot, 1)
		v.Head.CFrame = v.Body.CFrame * CFrame.new(0, BODY_HALF + 0.38, 0)
	end
	v.Name = "Visitor"
	v.Parent = plot.Visitors
	table.insert(list, v)

	task.spawn(function()
		local y = top.Position.Y + BODY_HALF
		local speed = Config.Museum.visitorSpeed
		local door = Config.Queue.door
		-- devant la porte, puis la case de la porte
		walkTo(v.Body, floorPoint(plot, door.x, door.z - 4), speed)
		if v.Parent then
			walkTo(v.Body, floorPoint(plot, door.x, door.z), speed)
		end
		local hatch = Vector2.new(HATCH_X, HATCH_Z)
		local here = Vector2.new(door.x, door.z)
		-- suit un chemin de cases (repère local du sol), un peu au hasard au milieu du trajet
		local function walkPath(path)
			for n = 2, #path do
				if not v.Parent then
					return
				end
				local c = path[n]
				local jitter = n == #path and Vector2.zero or Vector2.new(rng:NextNumber(-0.5, 0.5), rng:NextNumber(-0.5, 0.5))
				local pos = Museum.FloorCFrame(plot, 0, c.X + jitter.X, c.Y + jitter.Y).Position
				walkTo(v.Body, Vector3.new(pos.X, y, pos.Z), speed)
			end
		end
		for k, uid in ground do
			if not v.Parent or playerPlot[player] ~= plot then
				break
			end
			local items = plot:FindFirstChild("Items")
			local item = items and items:FindFirstChild(uid)
			local placed = data.placed[uid]
			local cell, path
			if k <= 4 and item and placed then
				cell, path = standCell(blockedCells(data), here, placed)
			end
			if cell then
				walkPath(path)
				here = cell
				if not v.Parent then
					break
				end
				local stand = v.Body.Position
				local look = item:GetPivot().Position
				v.Body.CFrame = CFrame.lookAt(stand, Vector3.new(look.X, y, look.Z))
				task.wait(0.9)
				local amount = payAt(player, uid)
				if amount > 0 and item.PrimaryPart then
					popMoney(item.PrimaryPart, amount)
				end
				task.wait(0.3)
			else
				payAt(player, uid)
			end
		end
		if v.Parent then
			local back = findPath(blockedCells(data), here, hatch)
			if back then
				walkPath(back)
			else
				walkTo(v.Body, Vector3.new(center.X, y, center.Z), speed)
			end
		end
		if v.Parent then
			-- Il repart en sautant jusqu'au plafond
			tweenTo(v.Body, v.Body.CFrame + Vector3.new(0, ceiling, 0), 0.5, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		end
		local pos = table.find(list, v)
		if pos then
			table.remove(list, pos)
		end
		v:Destroy()
	end)
end

-- START ---------------------------------------------------------------------------------
function Museum.Start()
	-- Ascenseur du rez-de-chaussée de chaque terrain (les étages ont le leur, construit avec l'étage)
	for _, plot in plotsFolder:GetChildren() do
		if not plot:FindFirstChild("Elevator0") then
			Museum.BuildElevator(plot, 0, plot)
		end
		if not plot:FindFirstChild("Roof") then
			buildRoof(plot, 0)
			plot.Roof:SetAttribute("Top", 0)
		end
	end

	-- Revenus : un visiteur toutes les X secondes, il paie devant chaque objet posé
	RunService.Heartbeat:Connect(function(dt)
		for player, plot in playerPlot do
			local data = S.Data.Get(player)
			if data and next(data.placed) then
				accum[player] = (accum[player] or 0) + dt
				local interval = S.Progression.VisitorInterval(data)
				if accum[player] >= interval then
					local n = math.floor(accum[player] / interval)
					accum[player] -= n * interval
					spawnVisitor(player, plot, n)
				end
			end
		end
	end)

	-- File d'attente : elle grandit ou raccourcit avec l'affluence
	task.spawn(function()
		while true do
			task.wait(Config.Queue.refill)
			for player, plot in playerPlot do
				local data = S.Data.Get(player)
				if data then
					local ok, err = pcall(updateQueue, player, plot, data)
					if not ok then
						warn("[MuseumService] file d'attente : " .. tostring(err))
					end
				end
			end
		end
	end)

	-- Minuteurs des box déposées (texte au-dessus de chaque box)
	task.spawn(function()
		while true do
			task.wait(1)
			for player, plot in playerPlot do
				local data = S.Data.Get(player)
				updateRates(plot, data) -- recherche, collections, prestige changent le revenu
				updateQueueSign(player, plot, data)
				local folder = plot.Backroom:FindFirstChild("Deposits")
				if data and folder then
					for _, m in folder:GetChildren() do
						local d = data.deposits[m.Name]
						local label = d and m.PrimaryPart and m.PrimaryPart:FindFirstChild("Timer")
						if label then
							label.Text.Text, label.Text.TextColor3 = depositText(d)
							label.World.Text = worldText(data, d) -- la chance monte (canapé, recherche)
							if os.time() >= d.at and not m:GetAttribute("Ready") then
								m:SetAttribute("Ready", true)
								S.Progression.MarkDirty(player) -- le HUD apprend qu'une box est prête
							end
						end
					end
				end
			end
		end
	end)

	-- Bulles d'envie : une toutes les wishInterval s, plus souvent quand le joueur s'entraîne (assis au canapé)
	-- (pas de 0,5 s : l'intervalle au canapé est de 4,5 s ; au canapé, parfois 2 bulles d'un coup)
	local wishClock = {} -- [player] = secondes depuis la dernière bulle
	Players.PlayerRemoving:Connect(function(player)
		wishClock[player] = nil
	end)
	local WISH_STEP = 0.5
	task.spawn(function()
		while true do
			task.wait(WISH_STEP)
			for player, plot in playerPlot do
				local data = S.Data.Get(player)
				local list = visitorsByPlot[plot]
				local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				local practicing = hum and hum.SeatPart and hum.SeatPart.Name == "PracticeSeat"
				local every = practicing and Config.Museum.wishIntervalPractice or Config.Museum.wishInterval
				wishClock[player] = (wishClock[player] or 0) + WISH_STEP
				local due = wishClock[player] >= every
				if due then
					wishClock[player] = 0
				end
				-- (dès la leçon « Tap the Visitor » du tutoriel faite : le joueur doit en prendre le réflexe)
				if due and data and list and #list > 0 and data.tutorial > Config.TutorialWish then
					local ids = {}
					for _, p in data.placed do
						table.insert(ids, p.id)
					end
					local candidates = {}
					for _, v in list do
						if not v:GetAttribute("Wish") then
							table.insert(candidates, v)
						end
					end
					local n = (practicing and rng:NextNumber() < (Config.Museum.wishDoubleChancePractice or 0)) and 2 or 1
					for _ = 1, n do
						if #ids == 0 or #candidates == 0 then
							break
						end
						local k = rng:NextInteger(1, #candidates)
						setWish(table.remove(candidates, k), ids[rng:NextInteger(1, #ids)])
					end
				end
			end
		end
	end)

	-- LEÇON DE LA BULLE (tutoriel « Tap the Visitor », demande de l'auteur 2026-12-02 : le jeu s'arrête et on apprend
	-- à toucher l'icône au-dessus des visiteurs, qui rapporte gros). Quand le joueur est dans son musée :
	-- 1re bulle : tous les visiteurs montrés se figent (Hold) et le plus proche de lui a tout de suite une envie ; le
	-- client fige le joueur, pose la caméra sur ce visiteur et assombrit l'écran sauf la bulle.
	-- Bulles suivantes (2026-12-03, l'auteur : « les personnages du début en ont plusieurs ») : le jeu repart, et les
	-- 2 visiteurs les plus proches ont aussitôt une bulle et l'attendent sur place (seuls eux restent figés), jusqu'à
	-- Config.WishLessonTaps bulles touchées (data.wishTaps).
	-- Parcours après le prestige 1, étape « Tap the Visitor » (2026-12-03) : même chose que les bulles suivantes, tant
	-- que le joueur est assis sur son canapé (on s'entraîne ET on touche les bulles).
	local LESSON_RANGE = 90 -- studs autour du joueur (le canapé est au bord du rez-de-chaussée)
	task.spawn(function()
		while true do
			task.wait(0.5)
			for player, plot in playerPlot do
				local data = S.Data.Get(player)
				local list = visitorsByPlot[plot]
				if not data or not list then
					continue
				end
				local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				local practicing = hum ~= nil and hum.SeatPart ~= nil and hum.SeatPart.Name == "PracticeSeat"
				local taps = tonumber(data.wishTaps) or 0
				local tutorialLesson = data.tutorial == Config.TutorialWish
				local frozen = tutorialLesson and taps == 0 -- (1re bulle du tutoriel : tout le monde se fige)
				local lesson = tutorialLesson or (data.tour == Config.Tour.wish and practicing)
				local nWishing = 0
				for _, v in list do
					if v.Parent and v.Body then
						local hold = frozen or (lesson and v:GetAttribute("Wish") ~= nil)
						if hold then
							v.Body:SetAttribute("Hold", true)
						elseif v.Body:GetAttribute("Hold") then
							v.Body:SetAttribute("Hold", nil) -- (étape passée ou bulle touchée : il repart)
						end
						if lesson and v:GetAttribute("Wish") then
							nWishing += 1
						end
					end
				end
				if not lesson or next(data.placed) == nil then
					continue
				end
				local want = frozen and 1 or math.min(Config.WishLessonTaps - taps, 2)
				if nWishing >= want then
					continue
				end
				local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if not hrp then
					continue
				end
				-- Les visiteurs les plus proches du joueur, au sol (pas ceux qui repartent par le toit), sans envie
				local floorY = Museum.FloorCFrame(plot, 0, 0, 0).Position.Y + BODY_HALF
				local near = {}
				for _, v in list do
					if v.Parent and v.Body and not v:GetAttribute("Wish") and math.abs(v.Body.Position.Y - floorY) < 1.5 then
						local d = (v.Body.Position - hrp.Position).Magnitude
						if d < LESSON_RANGE then
							table.insert(near, { v = v, d = d })
						end
					end
				end
				table.sort(near, function(a, b)
					return a.d < b.d
				end)
				local ids = {}
				for _, p in data.placed do
					table.insert(ids, p.id)
				end
				for k = 1, math.min(want - nWishing, #near) do
					setWish(near[k].v, ids[rng:NextInteger(1, #ids)])
					near[k].v.Body:SetAttribute("Hold", true)
				end
			end
		end
	end)

	Remotes.ServeVisitor.OnServerInvoke = function(player, visitor)
		local plot = playerPlot[player]
		local data = S.Data.Get(player)
		if not plot or not data or typeof(visitor) ~= "Instance" or visitor.Parent ~= plot.Visitors then
			return false, "This visitor isn't in your museum"
		end
		local wish = visitor:GetAttribute("Wish")
		if not wish or not data.artifacts[wish] then
			return false
		end
		setWish(visitor, nil)
		local e = S.Progression.GetEffects(data)
		-- (ArtifactValue = ce que paie un visiteur ; ÷ visitorPay = revenu par seconde au rythme de base)
		local amount = Config.Museum.wishReward * S.Progression.ArtifactValue(data, wish) / Config.Museum.visitorPay * (1 + e.wishMult)
		S.Progression.Earn(data, amount, "wish")
		S.Quest.Add(data, "wish", 1)
		boosts[player] = os.clock() + Config.Museum.boostTime
		popMoney(visitor.Body, amount)
		if data.tutorial == Config.TutorialWish or data.tour == Config.Tour.wish then
			-- Leçon de la bulle : une bulle de plus ; le jeu repart (visiteurs sans bulle relâchés) ; au bout de
			-- Config.WishLessonTaps bulles, étape suivante (tutoriel : Claim the Gift ; parcours : Buy an Upgrade)
			data.wishTaps = (tonumber(data.wishTaps) or 0) + 1
			if data.wishTaps >= Config.WishLessonTaps then
				data.wishTaps = 0
				if data.tutorial == Config.TutorialWish then
					data.tutorial = Config.TutorialGift
					S.Progression.CheckTutorial(data)
				else
					data.tour = Config.Tour.upgrade
				end
			end
			for _, v in visitorsByPlot[plot] or {} do
				if v.Parent and v.Body and not v:GetAttribute("Wish") then
					v.Body:SetAttribute("Hold", nil)
				end
			end
		end
		S.Progression.MarkDirty(player)
		return true, amount
	end

	-- Barre de téléportation : destination connue, personnage vivant, pas en pleine fouille, 1 fois / 1,5 s
	Remotes.Teleport.OnServerInvoke = function(player, where)
		if typeof(where) ~= "string" then
			return false
		end
		local now = os.clock()
		if lastTeleport[player] and now - lastTeleport[player] < TELEPORT_COOLDOWN then
			return false
		end
		if S.Dig.IsDigging(player) then
			return false, "Finish your dig first"
		end
		local cf = Museum.TeleportTarget(player, where)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not cf or not hum or hum.Health <= 0 then
			return false
		end
		lastTeleport[player] = now
		Museum.MoveCharacter(char, cf + Vector3.new(0, 4, 0))
		return true
	end

	-- Ascenseur : il faut être près d'une plateforme de ce musée ; étages jusqu'à la renaissance du propriétaire
	Remotes.Elevator.OnServerInvoke = function(player, plotIndex, floor)
		if typeof(plotIndex) ~= "number" or typeof(floor) ~= "number" or floor ~= math.floor(floor) then
			return false
		end
		local plot = plotsFolder:FindFirstChild("Plot" .. tostring(plotIndex))
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not plot or not hrp or not hum or hum.Health <= 0 then
			return false
		end
		local owner = Players:GetPlayerByUserId(plot:GetAttribute("OwnerUserId") or 0)
		local ownerData = owner and S.Data.Get(owner)
		local maxFloor = ownerData and ownerData.prestige or 0
		if floor < 0 or floor > maxFloor then
			return false, "This floor is locked: Prestige to build it!"
		end
		local near = false
		for _, d in plot:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("Elevator") and (d.Position - hrp.Position).Magnitude <= Config.Elevator.useRange then
				near = true
				break
			end
		end
		if not near then
			return false, "Walk onto the elevator first"
		end
		local E = Config.Elevator
		-- On sort de l'ascenseur tourné vers le centre de l'étage
		local from = Museum.FloorCFrame(plot, floor, E.x, E.z).Position + Vector3.new(0, 3.5, 0)
		local center = Museum.FloorCFrame(plot, floor, 0, 0).Position + Vector3.new(0, 3.5, 0)
		Museum.MoveCharacter(char, CFrame.lookAt(from, center))
		return true
	end

	-- Placement libre : objet de l'inventaire -> case du sol (étage f, x, z, quart de tour r)
	Remotes.PlaceItem.OnServerInvoke = function(player, id, f, x, z, r)
		local data = S.Data.Get(player)
		if not data then
			return false
		end
		local now = os.clock()
		if lastPlace[player] and now - lastPlace[player] < Config.Place.cooldown then
			return false
		end
		lastPlace[player] = now
		local ok, res = Museum.Place(player, data, id, f, x, z, r)
		if ok then
			local def = Config.ArtifactsById[id]
			if def and def.rarity == "Legendary" then
				S.Progression.AskFavorite(player, data, "legendary") -- (premier Legendary posé : Config.Favorite)
			end
			Museum.Refresh(player)
			S.Progression.MarkDirty(player)
		end
		return ok, res
	end

	-- Reprendre un objet posé (il revient dans l'inventaire et dans la barre)
	Remotes.StoreItem.OnServerInvoke = function(player, uid)
		local data = S.Data.Get(player)
		if not data or typeof(uid) ~= "string" then
			return false
		end
		local p = data.placed[uid]
		if not p then
			return false
		end
		data.placed[uid] = nil
		if (p.bank or 0) > 0 then
			S.Progression.Earn(data, p.bank, "collect") -- l'argent empilé sur le trésor n'est pas perdu
		end
		table.insert(data.inventory, p.id)
		S.Progression.HotbarAdd(data, "i:" .. p.id)
		Museum.Refresh(player)
		S.Progression.MarkDirty(player)
		return true
	end

	-- Likes : petit bonus pour les deux joueurs, une fois par musée et par session
	for _, plot in plotsFolder:GetChildren() do
		local prompt = plot:FindFirstChild("LikePart") and plot.LikePart:FindFirstChild("LikePrompt")
		if prompt then
			prompt.Triggered:Connect(function(liker)
				local ownerId = plot:GetAttribute("OwnerUserId") or 0
				if ownerId == 0 then
					return
				end
				if ownerId == liker.UserId then
					S.Progression.Notify(liker, "This is your museum! Bring friends here to get likes ❤️")
					return
				end
				-- Une fois par musée et par jour, gardé dans la sauvegarde (sinon on rejoint le serveur et on relike :
				-- deux comptes pouvaient se donner de l'argent en boucle)
				local likerData = S.Data.Get(liker)
				if not likerData then
					return
				end
				local today = os.time() // 86400
				if type(likerData.liked) ~= "table" then
					likerData.liked = {}
				end
				for k, day in likerData.liked do
					if day ~= today then
						likerData.liked[k] = nil -- seulement les likes du jour (la table ne grossit pas)
					end
				end
				local key = tostring(ownerId)
				if likerData.liked[key] == today or (liked[liker] and liked[liker][ownerId]) then
					S.Progression.Notify(liker, "You already liked this museum today")
					return
				end
				likerData.liked[key] = today
				liked[liker] = liked[liker] or {}
				liked[liker][ownerId] = true
				local owner = Players:GetPlayerByUserId(ownerId)
				local ownerData = owner and S.Data.Get(owner)
				if ownerData then
					ownerData.likes = (ownerData.likes or 0) + 1 -- gardé dans la sauvegarde (classement)
				end
				plot:SetAttribute("Likes", ownerData and ownerData.likes or (plot:GetAttribute("Likes") or 0) + 1)
				for _, p in { liker, owner } do
					local d = p and S.Data.Get(p)
					if d then
						local bonus = math.max(25, S.Progression.IncomePerSecond(d) * 60)
						S.Progression.Earn(d, bonus, "like")
						S.Progression.MarkDirty(p)
						S.Progression.Notify(p, (p == liker and "❤️ Like sent! +$%s" or ("❤️ " .. liker.DisplayName .. " liked your museum! +$%s")):format(Config.Format(bonus)), "big")
					end
				end
				if owner then
					Museum.Refresh(owner)
				end
			end)
		end
	end
end

return Museum
