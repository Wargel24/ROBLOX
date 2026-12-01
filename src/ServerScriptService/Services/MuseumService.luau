--[[
	MuseumService : un terrain par joueur.
	- objets posés librement au sol (pas de socle), à chaque étage, tournés par quarts de tour ;
	- étages gagnés par la renaissance + ascenseur dans le coin arrière gauche ;
	- box déposées à l'arrière du musée (minuteur affiché au-dessus) ;
	- petits visiteurs qui sortent du bloc central, paient devant chaque objet puis y retournent ;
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
-- Plateforme dans le coin arrière gauche de chaque étage. Le rez-de-chaussée est construit par
-- BuildMap ; les étages par buildFloor (même modèle).
function Museum.BuildElevator(plot, f, parent)
	local E = Config.Elevator
	local h = plot:GetAttribute("StoryHeight") or 16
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
	for _, c in { { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } } do
		newPart({
			Name = "Rail", Size = Vector3.new(0.8, h, 0.8), CFrame = base * CFrame.new(c[1] * (E.size / 2 - 0.4), h / 2, c[2] * (E.size / 2 - 0.4)),
			Color = STEEL, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false,
		}, m)
	end
	newPart({ Name = "Top", Size = Vector3.new(E.size, 0.6, E.size), CFrame = base * CFrame.new(0, h - 0.3, 0), Color = STEEL_DARK, Material = Enum.Material.DiamondPlate, CanCollide = false, CanQuery = false }, m)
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
-- couleur (on passe au travers), garde-corps invisible pour ne pas tomber, ascenseur.
local function buildFloor(plot, k)
	local floor = plot.Floor
	local w, d = floor.Size.X, floor.Size.Z
	local h = plot:GetAttribute("StoryHeight") or 16
	local base = Museum.FloorCFrame(plot, k, 0, 0)
	local folder = Instance.new("Folder")
	folder.Name = "Floor" .. k
	local slab = newPart({ Name = "Slab", Size = Vector3.new(w, 1, d), CFrame = base * CFrame.new(0, -0.5, 0), Color = floor.Color, CastShadow = false }, folder)
	slab:SetAttribute("Slab", k) -- le client le rend traversable (et transparent pour la caméra) quand on est dessous
	Visuals.studs(slab, { Enum.NormalId.Top }, "tiles")
	newPart({ Name = "Edge", Size = Vector3.new(w + 1.2, 1.2, d + 1.2), CFrame = base * CFrame.new(0, -0.6, 0), Color = STEEL_DARK, Material = Enum.Material.DiamondPlate, CanCollide = false, CanQuery = false }, folder)
	for _, x in { -w / 2, w / 2 } do
		for _, z in { -d / 2, 0, d / 2 } do
			newPart({ Name = "Pillar", Size = Vector3.new(1.6, h, 1.6), CFrame = base * CFrame.new(x, h / 2, z), Color = STEEL, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false }, folder)
		end
	end
	-- Garde-corps invisibles (seulement en hauteur : au rez-de-chaussée on passe partout)
	for _, g in { { 0, -d / 2, w, 0.5 }, { 0, d / 2, w, 0.5 }, { -w / 2, 0, 0.5, d }, { w / 2, 0, 0.5, d } } do
		newPart({ Name = "Guard", Size = Vector3.new(g[3], 6, g[4]), CFrame = base * CFrame.new(g[1], 3, g[2]), Transparency = 1, CanQuery = false }, folder)
	end
	-- Poutres d'acier en haut (le prochain étage ou le toit se pose dessus)
	for _, z in { -d / 2 + 1, d / 2 - 1 } do
		newPart({ Name = "RoofBeam", Size = Vector3.new(w + 1, 1, 2), CFrame = base * CFrame.new(0, h + 0.5, z), Color = STEEL_DARK, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false }, folder)
	end
	for _, x in { -w / 2 + 1, w / 2 - 1 } do
		newPart({ Name = "RoofBeam", Size = Vector3.new(2, 1, d - 2), CFrame = base * CFrame.new(x, h + 0.5, 0), Color = STEEL_DARK, Material = Enum.Material.Metal, CanCollide = false, CanQuery = false }, folder)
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
				Name = "Lamp", Size = Vector3.new(8, 0.3, 3), CFrame = base * CFrame.new(x, h - 0.15, z),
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
	part({ Name = "Panel", Size = Vector3.new(w + 3, 0.8, d + 3), CFrame = base * CFrame.new(0, 0.4, 0), Color = ROOF, Material = Enum.Material.DiamondPlate })
	-- Rebord en acier tout autour
	for _, e in { { 0, -(d + 3) / 2, w + 4, 1 }, { 0, (d + 3) / 2, w + 4, 1 }, { -(w + 3) / 2, 0, 1, d + 4 }, { (w + 3) / 2, 0, 1, d + 4 } } do
		part({ Name = "Rim", Size = Vector3.new(e[3], 1.6, e[4]), CFrame = base * CFrame.new(e[1], 1, e[2]), Color = STEEL_DARK })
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
			local m = Visuals.box(d.k, d.r)
			m.Name = uid
			m:SetAttribute("Uid", uid)
			m:SetAttribute("PlotIndex", plot:GetAttribute("PlotIndex"))
			m:SetAttribute("ReadyAt", d.at)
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
			bb.Size = UDim2.new(6, 0, 3.6, 0)
			bb.StudsOffset = Vector3.new(0, m:GetAttribute("Height") / 2 + 2.4, 0)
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
			line("CrateName", 0, 0.3, def.name, rar.color)
			line("Rarity", 0.3, 0.2, string.upper(rar.name), rar.color:Lerp(Color3.new(1, 1, 1), 0.45))
			local t = line("Text", 0.5, 0.5, "", Color3.new(1, 1, 1))
			t.Text, t.TextColor3 = depositText(d)
			m.Parent = folder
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
		sg.Info.Text = ("%d floor%s  ·  ❤️ %d"):format(want + 1, want == 0 and "" or "s", plot:GetAttribute("Likes") or 0)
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

-- Destination de la barre de téléportation ("dig" | "museum" | "shops"), ou nil si inconnue
function Museum.TeleportTarget(player, where)
	if where == "museum" then
		local plot = playerPlot[player]
		local spawn = plot and plot:FindFirstChild("SpawnPoint")
		return spawn and spawn.CFrame
	elseif where == "dig" then
		return S.City.DigTarget()
	elseif where == "shops" then
		return S.City.ShopsTarget()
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
	if not Config.PlaceCellOk(x, z) then
		return false, "You can't place it here"
	end
	local pos = table.find(data.inventory, id)
	if not pos then
		return false, "Item not found"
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

-- Le Gardien (compétence) pose un nouvel objet dans la première case libre
function Museum.AutoPlace(player, data, id)
	local P = Config.Place
	for f = 0, data.prestige do
		for z = -P.halfD, P.halfD, P.grid do
			for x = -P.halfW, P.halfW, P.grid do
				if Config.PlaceCellOk(x, z) and not cellTaken(data, f, x, z) then
					Museum.Place(player, data, id, f, x, z, 0)
					return
				end
			end
		end
	end
end

-- VISITEURS -------------------------------------------------------------------------------
local function popMoney(part, amount)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(5, 0, 1.6, 0)
	bb.StudsOffset = Vector3.new(0, 3, 0)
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
	TweenService:Create(bb, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 6.5, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(bb, 1.3)
end

local function payAt(player, uid)
	local data = S.Data.Get(player)
	local p = data and data.placed[uid]
	if not p then
		return 0
	end
	local amount = S.Progression.ArtifactValue(data, p.id) * Museum.GetBoost(player)
	S.Progression.Earn(data, amount)
	S.Progression.MarkDirty(player)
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

local function tweenTo(body, cf, t, style, dir)
	local tween = TweenService:Create(body, TweenInfo.new(t, style or Enum.EasingStyle.Linear, dir or Enum.EasingDirection.Out), { CFrame = cf })
	tween:Play()
	tween.Completed:Wait()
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
	bubble("Item", UDim2.fromScale(0, 0.22), UDim2.fromScale(0.78, 0.78), Config.ArtifactsById[id].emoji, 1)
	bubble("Ask", UDim2.fromScale(0.58, 0), UDim2.fromScale(0.42, 0.42), "?", 2)
	bb.Parent = visitor.Body
end

-- Un visiteur tombe du plafond (rez-de-chaussée), regarde jusqu'à 4 objets du rez-de-chaussée,
-- revient à son point de chute et remonte d'un bond. Les objets des étages paient aussi, sans visite affichée.
local function spawnVisitor(player, plot)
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
	data.stats.visitors = (data.stats.visitors or 0) + 1
	for _, uid in upper do
		payAt(player, uid)
	end
	if #list >= Config.Museum.maxVisibleVisitors or #ground == 0 then
		-- Visiteur « invisible » : il paie quand même
		for _, uid in ground do
			payAt(player, uid)
		end
		return
	end
	for i = #ground, 2, -1 do
		local j = rng:NextInteger(1, i)
		ground[i], ground[j] = ground[j], ground[i]
	end
	-- Le visiteur tombe de la trappe du plafond, visite, puis revient sous la trappe et y remonte
	local top = Museum.FloorCFrame(plot, 0, 0, 0)
	local ceiling = (plot:GetAttribute("StoryHeight") or 16) - 1.5
	local drop = Museum.FloorCFrame(plot, 0, HATCH_X, HATCH_Z) * CFrame.new(0, BODY_HALF, 0)
	local center = drop.Position
	local v = makeVisitor()
	local facing = rng:NextNumber(0, math.pi * 2)
	v.Body.CFrame = CFrame.new(center + Vector3.new(0, ceiling, 0)) * CFrame.Angles(0, facing, 0)
	v.Head.CFrame = v.Body.CFrame * CFrame.new(0, BODY_HALF + 0.38, 0)
	v.Parent = plot.Visitors
	table.insert(list, v)

	task.spawn(function()
		-- Chute avec rebond
		tweenTo(v.Body, CFrame.new(center) * CFrame.Angles(0, facing, 0), 0.9, Enum.EasingStyle.Bounce)
		local y = top.Position.Y + BODY_HALF
		local speed = Config.Museum.visitorSpeed
		local hatch = Vector2.new(HATCH_X, HATCH_Z)
		local here = hatch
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
					accum[player] -= interval
					spawnVisitor(player, plot)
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
				local folder = plot.Backroom:FindFirstChild("Deposits")
				if data and folder then
					for _, m in folder:GetChildren() do
						local d = data.deposits[m.Name]
						local label = d and m.PrimaryPart and m.PrimaryPart:FindFirstChild("Timer")
						if label then
							label.Text.Text, label.Text.TextColor3 = depositText(d)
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

	-- Bulles d'envie
	task.spawn(function()
		while true do
			task.wait(Config.Museum.wishInterval)
			for player, plot in playerPlot do
				local data = S.Data.Get(player)
				local list = visitorsByPlot[plot]
				if data and list and #list > 0 and data.tutorial >= Config.TutorialDone then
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
					if #ids > 0 and #candidates > 0 then
						setWish(candidates[rng:NextInteger(1, #candidates)], ids[rng:NextInteger(1, #ids)])
					end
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
		local amount = Config.Museum.wishReward * S.Progression.ArtifactValue(data, wish) * (1 + e.wishMult)
		S.Progression.Earn(data, amount)
		boosts[player] = os.clock() + Config.Museum.boostTime
		popMoney(visitor.Body, amount)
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
		char:PivotTo(cf + Vector3.new(0, 4, 0))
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
		char:PivotTo(CFrame.lookAt(from, center))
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
				liked[liker] = liked[liker] or {}
				if liked[liker][ownerId] then
					S.Progression.Notify(liker, "You already liked this museum")
					return
				end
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
						S.Progression.Earn(d, bonus)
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
