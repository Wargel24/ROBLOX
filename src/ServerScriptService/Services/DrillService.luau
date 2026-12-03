--[[
	DrillService : les 4 foreuses de l'arrière-boutique (Backroom.DrillSlots.D1..D4).
	Refonte 2026-12-02 (décision de l'auteur) : une foreuse marche comme la fouille. À chaque tour elle tire une
	caisse Common / Rare / Epic / Legendary d'un de SES mondes déjà débloqués (Config.DrillWorlds : foreuse 1 = mondes 1-2,
	2 = 3-4, 3 = 5-6, 4 = 7-8), selon son niveau (Config.DrillWeights : niveau 1 = fouille de son 1er monde,
	niveau 10 = fouille de son dernier monde),
	chance du joueur comprise, d'un monde débloqué tiré au hasard, et l'empile devant elle (au plus
	Config.Drills.stock) : elle tourne même quand le joueur est AFK ou hors ligne (rattrapage à l'arrivée).
	Chaque foreuse s'achète (la 1re au tutoriel, la n° i à partir du prestige i - 1, rachetée après chaque prestige) ; on améliore chaque
	foreuse au pupitre (prix fixes, Config.DrillCost / Config.Drills.prices). Le prestige retire toutes les foreuses.
	Le joueur ramasse la pile en appuyant sur l'invite « Collect » posée dessus (vers son sac, au plus maxBag).
	Rendu : un portique, la foreuse (modèle ReplicatedStorage.ItemModels.drill) pointée dans un trou et
	tournée par un moteur (HingeConstraint, rien à animer côté client), de la terre qui gicle, un pupitre
	devant (niveau, taux, prix) avec un ProximityPrompt sur le côté (débloquer / améliorer), et un minuteur 3D.
	Données : data.drills["1".."4"] = { level, at, crates = { {k, r}… } }.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Visuals = require(ReplicatedStorage:WaitForChild("Visuals"))

local Drill = {}
local S
local lastBuy = {}
local lastFullNote = {}
local lastCollect = {}
local rng = Random.new()

local LOCKED_COLOR = Color3.fromRGB(150, 150, 155)
local FRAME_COLOR = Color3.fromRGB(70, 74, 84)
local DIRT_COLOR = Color3.fromRGB(110, 78, 48)
-- Grosse machine (demande de l'auteur 2026-12-02 : tête bien plus imposante, emplacements élargis à 20 × 20)
local DRILL_HEIGHT = 16.5 -- studs, de la pointe au haut du manche
local HOUSING_Y = 19 -- bas du carter du moteur (la tête), au-dessus du sol de l'emplacement
local HEAD = Vector3.new(8, 6, 8) -- carter du moteur
local POST_X = 9 -- poteaux du portique
local HOLE = 9 -- diamètre du trou
local TIP_DEPTH = 1.2 -- la pointe s'enfonce dans le trou
-- Pile de caisses à gauche du pupitre vu depuis le musée (= +X du terrain ; retour de l'auteur 2026-12-01) :
-- 2 × 2 au sol, 2 par-dessus. PILE_X, PILE_Z = centre de la pile (repère de l'emplacement).
local PILE_X, PILE_Z = 7.5, -10.5 -- (devant la machine, à côté du pupitre : reste sur le sol même pour les foreuses du bord)
local PILE_CRATE = 2.1 -- taille d'une caisse de la pile (studs)
local PILE_SPOTS = { { -1, -1, 0 }, { 1, -1, 0 }, { -1, 1, 0 }, { 1, 1, 0 }, { -1, -1, 1 }, { 1, -1, 1 } } -- x, z, étage

function Drill.Init(services)
	S = services
end

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		p[k] = v
	end
	return p
end

local function fmtTime(s)
	s = math.max(0, math.ceil(s))
	return ("%d:%02d"):format(s // 60, s % 60)
end

-- Modèle de la foreuse : pièces de ItemModels.drill (sinon un cône de secours), pointe en bas
local function drillModel()
	local src = ReplicatedStorage:FindFirstChild("ItemModels") and ReplicatedStorage.ItemModels:FindFirstChild("drill")
	local m
	if src then
		m = src:Clone()
	else
		m = Instance.new("Model")
		part({ Name = "01_255_115_5_M", Shape = Enum.PartType.Cylinder, Size = Vector3.new(7, 3, 3), CFrame = CFrame.Angles(0, 0, math.rad(90)), Parent = m })
		part({ Name = "02_40_40_45_P", Size = Vector3.new(1, 3, 1), CFrame = CFrame.new(0, 5, 0), Parent = m })
	end
	local _, size = m:GetBoundingBox()
	m:ScaleTo(m:GetScale() * DRILL_HEIGHT / math.max(size.Y, 0.01))
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			-- la mèche = la pièce claire (le manche est presque noir)
			local c = p.Color
			p:SetAttribute("Bit", c.R + c.G + c.B > 0.6)
			p:SetAttribute("BaseColor", c)
		end
	end
	return m
end

-- Construit le décor d'un emplacement (une seule fois) ; renvoie le dossier « Rig »
local function buildRig(slot)
	local rig = Instance.new("Model")
	rig.Name = "Rig"
	local top = slot.CFrame * CFrame.new(0, slot.Size.Y / 2, 0) -- dessus de l'emplacement, repère du terrain
	-- portique : deux gros poteaux sur socles, une poutre épaisse, et la tête (carter du moteur) qui y est pendue
	local beamY = HOUSING_Y + HEAD.Y - 1
	local HEAD_COLOR = Color3.fromRGB(45, 47, 55)
	local STRIPE = Color3.fromRGB(255, 190, 30)
	local ROT = CFrame.Angles(0, 0, math.rad(90)) -- cylindre debout
	for _, x in { -POST_X, POST_X } do
		part({ Name = "Post", Size = Vector3.new(1.8, beamY + 1.2, 1.8), CFrame = top * CFrame.new(x, (beamY + 1.2) / 2, 0), Color = FRAME_COLOR, Material = Enum.Material.DiamondPlate, Parent = rig })
		part({ Name = "Foot", Size = Vector3.new(3.4, 0.8, 3.4), CFrame = top * CFrame.new(x, 0.4, 0), Color = FRAME_COLOR, Material = Enum.Material.DiamondPlate, Parent = rig })
		part({ Name = "Brace", Size = Vector3.new(0.6, 5.5, 0.6), CFrame = top * CFrame.new(x * 0.78, beamY - 2.2, 0) * CFrame.Angles(0, 0, math.rad(x > 0 and 40 or -40)), Color = FRAME_COLOR, Parent = rig })
	end
	part({ Name = "Beam", Size = Vector3.new(POST_X * 2 + 2.2, 2.2, 3), CFrame = top * CFrame.new(0, beamY + 0.6, 0), Color = FRAME_COLOR, Material = Enum.Material.DiamondPlate, Parent = rig })
	local housing = part({ Name = "Housing", Size = HEAD, CFrame = top * CFrame.new(0, HOUSING_Y + HEAD.Y / 2, 0), Color = HEAD_COLOR, Material = Enum.Material.Metal, Parent = rig })
	-- habillage de la tête : bande jaune, grilles d'aération, moteur rond sur le dessus, pots d'échappement, collier
	part({ Name = "Stripe", Size = HEAD + Vector3.new(0.3, -HEAD.Y + 1.1, 0.3), CFrame = housing.CFrame * CFrame.new(0, -HEAD.Y / 2 + 1.3, 0), Color = STRIPE, Parent = rig })
	part({ Name = "Rim", Size = HEAD + Vector3.new(0.4, -HEAD.Y + 0.6, 0.4), CFrame = housing.CFrame * CFrame.new(0, HEAD.Y / 2 - 0.3, 0), Color = FRAME_COLOR, Material = Enum.Material.DiamondPlate, Parent = rig })
	for _, sx in { -1, 1 } do
		for k = -1, 1 do
			part({ Name = "Vent", Size = Vector3.new(0.3, 0.45, HEAD.Z * 0.6), CFrame = housing.CFrame * CFrame.new(sx * (HEAD.X / 2 + 0.1), 0.6 + k * 0.9, 0), Color = Color3.fromRGB(25, 26, 30), Parent = rig })
			part({ Name = "Vent", Size = Vector3.new(HEAD.X * 0.6, 0.45, 0.3), CFrame = housing.CFrame * CFrame.new(0, 0.6 + k * 0.9, sx * (HEAD.Z / 2 + 0.1)), Color = Color3.fromRGB(25, 26, 30), Parent = rig })
		end
	end
	local motorTop = HOUSING_Y + HEAD.Y
	part({ Name = "MotorDrum", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.4, 5.4, 5.4), CFrame = top * CFrame.new(0, motorTop + 1.2, 0) * ROT, Color = Color3.fromRGB(70, 74, 84), Material = Enum.Material.Metal, Parent = rig })
	part({ Name = "MotorCap", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 4, 4), CFrame = top * CFrame.new(0, motorTop + 2.7, 0) * ROT, Color = STRIPE, Parent = rig })
	for _, sx in { -1, 1 } do
		part({ Name = "Exhaust", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4, 0.9, 0.9), CFrame = top * CFrame.new(sx * (HEAD.X / 2 - 0.9), motorTop + 2, -HEAD.Z / 2 + 0.9) * ROT, Color = Color3.fromRGB(120, 120, 128), Material = Enum.Material.Metal, Parent = rig })
	end
	part({ Name = "Collar", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 4.2, 4.2), CFrame = top * CFrame.new(0, HOUSING_Y - 0.6, 0) * ROT, Color = Color3.fromRGB(70, 74, 84), Material = Enum.Material.Metal, Parent = rig })
	local lamp = part({ Name = "Lamp", Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 1.6, 1.6), CFrame = top * CFrame.new(0, motorTop + 3.6, 0), Material = Enum.Material.Neon, Color = LOCKED_COLOR, Parent = rig })
	-- trou de terre où creuse la foreuse
	local hole = part({ Name = "Hole", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, HOLE, HOLE), CFrame = top * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = DIRT_COLOR, Material = Enum.Material.Ground, CanCollide = false, Parent = rig })
	local dirt = Instance.new("ParticleEmitter")
	dirt.Name = "Dirt"
	dirt.Color = ColorSequence.new(DIRT_COLOR, Color3.fromRGB(150, 110, 70))
	dirt.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0.2) })
	dirt.Lifetime = NumberRange.new(0.5, 0.9)
	dirt.Speed = NumberRange.new(10, 16)
	dirt.SpreadAngle = Vector2.new(35, 35)
	dirt.Acceleration = Vector3.new(0, -45, 0)
	dirt.EmissionDirection = Enum.NormalId.Right -- axe X du cylindre = vers le haut
	dirt.Rate = 0
	dirt.Parent = hole
	for _, p in rig:GetChildren() do
		p.CanCollide = p.Name == "Post" or p.Name == "Leg" or p.Name == "Sign"
	end

	-- la foreuse : pièces soudées à un pivot non ancré, entraîné par un moteur accroché au carter
	local model = drillModel()
	model.Name = "Drill"
	local spinner = part({ Name = "Spinner", Anchored = false, Size = Vector3.new(1, 1, 1), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
	-- centre de la boîte englobante posé pour que la pointe soit TIP_DEPTH sous le sol
	local cf, sz = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() + (top * CFrame.new(0, -TIP_DEPTH + sz.Y / 2, 0)).Position - cf.Position)
	spinner.CFrame = top * CFrame.new(0, HOUSING_Y - 1.4, 0)
	spinner.Parent = model
	-- arbre qui relie le haut du manche au carter (il tourne avec la foreuse)
	local shaftBottom = -TIP_DEPTH + sz.Y - 0.5
	local shaftLen = HOUSING_Y - 1.2 - shaftBottom
	part({ Name = "Shaft", Shape = Enum.PartType.Cylinder, Size = Vector3.new(shaftLen, 2, 2), Color = FRAME_COLOR, Material = Enum.Material.Metal,
		CFrame = top * CFrame.new(0, shaftBottom + shaftLen / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Parent = model }):SetAttribute("BaseColor", FRAME_COLOR)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p ~= spinner then
			p.Anchored = false
			p.CanCollide = false
			p.CanTouch = false
			p.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = spinner
			w.Part1 = p
			w.Parent = p
		end
	end
	model.PrimaryPart = spinner
	local up = CFrame.Angles(0, 0, math.rad(90)) -- axe X de l'attache = vertical
	local a0 = Instance.new("Attachment")
	a0.CFrame = CFrame.new(0, -HEAD.Y / 2 - 0.9, 0) * up
	a0.Parent = housing
	local a1 = Instance.new("Attachment")
	a1.CFrame = CFrame.new(0, 0.5, 0) * up
	a1.Parent = spinner
	local hinge = Instance.new("HingeConstraint")
	hinge.Name = "Motor"
	hinge.ActuatorType = Enum.ActuatorType.Motor
	hinge.MotorMaxTorque = 1e9
	hinge.MotorMaxAcceleration = 40
	hinge.AngularVelocity = 0
	hinge.Attachment0 = a0
	hinge.Attachment1 = a1
	hinge.Parent = housing
	model.Parent = rig

	-- pupitre bas et incliné devant la foreuse (côté musée = -Z) : lisible debout sans cacher la foreuse
	local signCf = top * CFrame.new(0, 0, -10)
	part({ Name = "Leg", Size = Vector3.new(0.8, 2.4, 0.8), CFrame = signCf * CFrame.new(0, 1.2, 0.4), Color = FRAME_COLOR, Parent = rig })
	local sign = part({ Name = "Sign", Size = Vector3.new(8, 4.4, 0.5), CFrame = signCf * CFrame.new(0, 3.3, 0) * CFrame.Angles(math.rad(40), 0, 0), Color = Color3.fromRGB(30, 32, 40), Parent = rig })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0
	sg.MaxDistance = 140
	sg.Parent = sign
	local function label(name, y, h, color)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromScale(0.04, y)
		t.Size = UDim2.fromScale(0.92, h)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = color
		t.TextStrokeTransparency = 0.2
		t.Text = ""
		t.Parent = sg
		return t
	end
	-- 3 lignes bien espacées (demande de l'auteur 2026-12-02 : plus de ligne « 📦 6/6 FULL » / monde + cadence,
	-- la pile et le minuteur au-dessus de la foreuse le montrent déjà)
	label("Title", 0.05, 0.2, Color3.fromRGB(255, 200, 60))
	label("Rarity", 0.34, 0.22, Color3.new(1, 1, 1))
	local btn = Instance.new("Frame")
	btn.Name = "Button"
	btn.Position = UDim2.fromScale(0.08, 0.66)
	btn.Size = UDim2.fromScale(0.84, 0.28)
	btn.BackgroundColor3 = Color3.fromRGB(60, 200, 60)
	btn.Parent = sg
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.25, 0)
	corner.Parent = btn
	local price = Instance.new("TextLabel")
	price.Name = "Price"
	price.BackgroundTransparency = 1
	price.Position = UDim2.fromScale(0.04, 0.1)
	price.Size = UDim2.fromScale(0.92, 0.8)
	price.Font = Enum.Font.FredokaOne
	price.TextScaled = true
	price.TextColor3 = Color3.new(1, 1, 1)
	price.TextStrokeTransparency = 0.3
	price.Parent = btn
	-- Minuteur 3D : devant la foreuse, au-dessus du pupitre, à mi-hauteur (temps avant la prochaine caisse)
	local timerSpot = part({ Name = "TimerSpot", Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false,
		CFrame = top * CFrame.new(0, 10, -6), Parent = rig })
	local bb = Instance.new("BillboardGui")
	bb.Name = "Timer"
	bb.Size = UDim2.fromScale(7, 2.6)
	bb.LightInfluence = 0
	bb.MaxDistance = 90
	bb.Enabled = false
	bb.Parent = timerSpot
	local function bbLabel(name, y, h)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromScale(0, y)
		t.Size = UDim2.fromScale(1, h)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Text = ""
		local s = Instance.new("UIStroke")
		s.Thickness = 3
		s.Color = Color3.fromRGB(30, 20, 12)
		s.Parent = t
		t.Parent = bb
		return t
	end
	bbLabel("Time", 0, 0.68)
	bbLabel("Crate", 0.68, 0.32)

	-- Invite (E / bouton tactile) sur le côté du pupitre, pour ne pas cacher le panneau
	local promptSpot = part({ Name = "PromptSpot", Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false,
		CFrame = signCf * CFrame.new(-6.5, 2.5, 0), Parent = rig }) -- à côté du pupitre (8 de large) ; devant la foreuse, 6,5 studs contre 9,5 pour celle de la voisine
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BuyPrompt"
	prompt.ObjectText = "Drill " .. tostring(slot:GetAttribute("DrillIndex"))
	prompt.HoldDuration = Config.HoldTime
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Enabled = false
	prompt.Parent = promptSpot
	prompt:SetAttribute("DrillIndex", slot:GetAttribute("DrillIndex"))
	prompt.Triggered:Connect(function(player)
		Drill.Buy(player, slot:GetAttribute("DrillIndex"), slot)
	end)

	-- Invite « Collect » sur la pile de caisses : on appuie pour les prendre (retour de l'auteur 2026-12-01 :
	-- passer dessus n'était pas assez clair). Activée seulement quand la pile n'est pas vide.
	local pileSpot = part({ Name = "PileSpot", Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false,
		CFrame = slot.CFrame * CFrame.new(PILE_X, slot.Size.Y / 2 + PILE_CRATE * 1.5, PILE_Z), Parent = rig })
	local pickup = Instance.new("ProximityPrompt")
	pickup.Name = "PickupPrompt"
	pickup.ActionText = "Collect"
	pickup.ObjectText = "📦 Crates"
	pickup.HoldDuration = Config.HoldTime
	pickup.MaxActivationDistance = 10
	pickup.RequiresLineOfSight = false
	pickup.KeyboardKeyCode = Enum.KeyCode.E
	pickup.Enabled = false
	pickup.Parent = pileSpot
	pickup.Triggered:Connect(function(player)
		Drill.Collect(player, slot)
	end)

	slot.Transparency = 1
	rig.Parent = slot
	spinner:SetNetworkOwner(nil) -- le serveur fait tourner la foreuse (pas de saccades d'un client à l'autre)
	return rig
end

local function slotsOf(plot)
	local back = plot and plot:FindFirstChild("Backroom")
	local folder = back and back:FindFirstChild("DrillSlots")
	return folder and folder:GetChildren() or {}
end

-- Caisses empilées devant la foreuse, sur une plaque en fer : 2 × 2 au sol, 2 par-dessus (rendu refait seulement si la
-- pile change ; caisses ancrées, positions calculées depuis la plaque, jamais depuis leur position actuelle)
local function renderPile(slot, rig, crates)
	local sig = {}
	for _, b in crates do
		table.insert(sig, b.k .. ":" .. b.r)
	end
	sig = table.concat(sig, ",")
	if rig:GetAttribute("PileSig") == sig then
		return
	end
	rig:SetAttribute("PileSig", sig)
	local pile = rig:FindFirstChild("Pile")
	if pile then
		pile:Destroy()
	end
	pile = Instance.new("Model")
	pile.Name = "Pile"
	local top = slot.CFrame * CFrame.new(0, slot.Size.Y / 2, 0)
	-- Plaque en fer sous la pile (demande de l'auteur 2026-12-02) : tôle striée + rebord, toujours là même vide
	local PLATE_Y = 0.3
	local plateW = PILE_CRATE * 2 + 1.6
	part({ Name = "Plate", Size = Vector3.new(plateW, PLATE_Y, plateW), CFrame = top * CFrame.new(PILE_X, PLATE_Y / 2, PILE_Z),
		Color = Color3.fromRGB(120, 124, 132), Material = Enum.Material.DiamondPlate, CanCollide = false, CanQuery = false, CanTouch = false, Parent = pile })
	for i, e in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local along = e[1] == 0
		part({ Name = "Rim" .. i, Size = Vector3.new(along and plateW or 0.25, 0.35, along and 0.25 or plateW),
			CFrame = top * CFrame.new(PILE_X + e[1] * (plateW / 2 - 0.125), PLATE_Y + 0.05, PILE_Z + e[2] * (plateW / 2 - 0.125)),
			Color = Color3.fromRGB(80, 84, 92), Material = Enum.Material.Metal, CanCollide = false, CanQuery = false, CanTouch = false, Parent = pile })
	end
	for n, b in crates do
		if n > Config.Drills.stock then
			break
		end
		local spot = PILE_SPOTS[(n - 1) % #PILE_SPOTS + 1]
		local box = Visuals.box(b.k, b.r, { cube = true, solid = true })
		local h = box:GetAttribute("Height") or 3
		box:ScaleTo(box:GetScale() * PILE_CRATE / math.max(h, 0.01))
		-- bien empilées : alignées, posées sur la plaque, sans rotation au hasard
		box:PivotTo(top * CFrame.new(PILE_X + spot[1] * (PILE_CRATE / 2 + 0.05), PLATE_Y + spot[3] * PILE_CRATE, PILE_Z + spot[2] * (PILE_CRATE / 2 + 0.05)))
		for _, p in box:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
			end
		end
		box.Parent = pile
	end
	pile.Parent = rig
end

-- Couleur d'une foreuse selon son niveau : 1-3 Common, 4-6 Rare, 7-9 Epic, 10 Legendary (0 = verrouillée)
local function tierOf(level)
	if level <= 0 then
		return 0
	end
	return math.min(4, math.ceil(level / 3))
end

local function hex(c)
	return ("#%02X%02X%02X"):format(math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

-- Taux du niveau en couleurs (Common Rare Epic Legendary), chance du joueur comprise
-- Mondes de la foreuse n° i que le joueur a débloqués (vide : la foreuse attend). Plus de repli sur le meilleur monde
-- débloqué (retour de l'auteur 2026-12-03 : « la drill 3 donne du monde 4, elle ne doit pas ») : une foreuse ne sort
-- que SES mondes (Config.DrillWorlds).
local function unlockedWorlds(data, i)
	local out = {}
	for _, r in Config.DrillWorlds(i) do
		if table.find(data.regions, r) then
			table.insert(out, r)
		end
	end
	return out
end

-- Premier monde de la foreuse n° i (cadenas du minuteur tant qu'il n'est pas débloqué)
local function firstWorld(i)
	local r = Config.DrillWorlds(i)[1]
	for _, reg in Config.Regions do
		if reg.id == r then
			return reg
		end
	end
	return nil
end

local function oddsText(level, luck, i)
	local parts = {}
	for _, o in Config.DrillOdds(math.max(level, 1), luck, i) do
		local rar = Config.Rarity[Config.Boxes[o[1]].rarity]
		local pct = o[2] >= 10 and tostring(math.floor(o[2] + 0.5)) or tostring(math.floor(o[2] * 10 + 0.5) / 10)
		table.insert(parts, ('<font color="%s">%s%%</font>'):format(hex(rar and rar.color or Color3.new(1, 1, 1)), pct))
	end
	return table.concat(parts, "  ")
end

-- Met une foreuse dans l'état voulu (niveau 0 = verrouillée) et remplit le panneau
local function renderSlot(slot, data, luck)
	local i = slot:GetAttribute("DrillIndex")
	if not i then
		return
	end
	local rig = slot:FindFirstChild("Rig") or buildRig(slot)
	local d = data and data.drills[tostring(i)]
	local level = d and d.level or 0
	local tier = tierOf(level)
	local rarity = tier > 0 and Config.Rarity[Config.RarityOrder[tier]]
	local color = rarity and rarity.color or LOCKED_COLOR
	if rig:GetAttribute("Rank") ~= level then
		rig:SetAttribute("Rank", level)
		for _, p in rig.Drill:GetDescendants() do
			if p:IsA("BasePart") and p.Name ~= "Spinner" then
				if p:GetAttribute("Bit") then
					p.Color = color
					p.Material = level > 0 and Enum.Material.Metal or Enum.Material.SmoothPlastic
					p.Reflectance = tier >= 3 and 0.2 or 0
				else
					p.Color = level > 0 and p:GetAttribute("BaseColor") or LOCKED_COLOR
				end
				p.Transparency = level > 0 and 0 or 0.45
			end
		end
		rig.Housing.Motor.AngularVelocity = level > 0 and (6 + level) or 0
		rig.Hole.Dirt.Rate = level > 0 and (10 + level * 3) or 0
		rig.Lamp.Color = color
	end
	local sg = rig.Sign.SurfaceGui
	local prompt = rig.PromptSpot.BuyPrompt
	local timer = rig.TimerSpot.Timer
	sg.Title.Text = level > 0 and ("⚙️ DRILL %d · LV %d"):format(i, level) or ("⚙️ DRILL " .. i)
	sg.Rarity.RichText = true
	sg.Rarity.TextColor3 = Color3.new(1, 1, 1)
	if not data then
		if rig:FindFirstChild("PileSpot") then
			rig.PileSpot.PickupPrompt.Enabled = false
		end
		sg.Rarity.Text = "🔒"
		timer.Enabled = false
		sg.Button.Visible = false
		prompt.Enabled = false
		return
	end
	-- taux du niveau (ceux du niveau 1 quand elle est encore verrouillée : le joueur voit ce qu'il aura)
	sg.Rarity.Text = oddsText(level, luck, i)
	local stored = d and d.crates or {}
	local full = #stored >= Config.Drills.stock
	renderPile(slot, rig, stored)
	local pickup = rig:FindFirstChild("PileSpot") and rig.PileSpot:FindFirstChild("PickupPrompt")
	if pickup then
		pickup.Enabled = #stored > 0
		pickup.ObjectText = ("📦 %d"):format(#stored)
	end
	timer.Enabled = level > 0
	local waiting = level > 0 and #stored == 0 and #unlockedWorlds(data, i) == 0
	if waiting then
		-- aucun de ses mondes débloqué : la foreuse attend (cadenas + monde à ouvrir ; texte provisoire, à valider)
		local reg = firstWorld(i)
		timer.Time.Text = "🔒"
		timer.Time.TextColor3 = Color3.new(1, 1, 1)
		timer.Crate.Text = reg and ("%s %s"):format(reg.emoji or "🌍", reg.name) or "🔒"
	elseif level > 0 then
		-- pile pleine : « FULL » + nombre de caisses (le joueur vient les ramasser)
		timer.Time.Text = full and "FULL" or fmtTime(d.at - os.time())
		timer.Time.TextColor3 = full and Color3.fromRGB(255, 90, 80) or color:Lerp(Color3.new(1, 1, 1), 0.35)
		timer.Crate.Text = full and ("📦 %d/%d"):format(#stored, Config.Drills.stock) or "📦 Next crate"
	end
	local cost = Config.DrillCost(i, level, nil, data.prestige)
	sg.Button.Visible = true
	if cost then
		local can = data.money >= cost
		sg.Button.BackgroundColor3 = can and Color3.fromRGB(60, 200, 60) or Color3.fromRGB(200, 60, 60)
		sg.Button.Price.Text = level > 0 and ("⬆️ LV %d  $%s"):format(level + 1, Config.Format(cost)) or ("UNLOCK $%s"):format(Config.Format(cost))
		prompt.Enabled = true
		-- Texte court : l'invite tient entre deux pupitres (le prix est écrit sur le panneau)
		prompt.ActionText = level > 0 and "Upgrade" or "Unlock"
	else
		-- niveau maximal, ou foreuse qui arrive avec le prochain prestige
		sg.Button.BackgroundColor3 = level > 0 and Color3.fromRGB(240, 170, 30) or Color3.fromRGB(90, 92, 104)
		sg.Button.Price.Text = level > 0 and "MAX LEVEL" or ("🔒 PRESTIGE %d"):format(i - 1)
		prompt.Enabled = false
	end
end

function Drill.Render(plot, data)
	-- (chance des foreuses : celle du joueur × bonus du boss JOKKER une fois battu, Config.Bosses)
	local luck = data and S.Progression.GetEffects(data).drillLuck or 0
	for _, slot in slotsOf(plot) do
		renderSlot(slot, data, luck)
	end
end

-- Foreuses du joueur à jour : anciennes sauvegardes (rareté fixe `rank`) ramenées au niveau 1. (Plus de foreuse
-- offerte au prestige depuis le 2026-12-02 : chacune s'achète.) Renvoie true si quelque chose a changé.
function Drill.Ensure(data)
	local changed = false
	for _, d in data.drills do
		if type(d.level) ~= "number" then
			d.level = 1
			d.rank = nil
			changed = true
		end
		d.level = math.clamp(math.floor(d.level), 1, Config.Drills.maxLevel)
		d.crates = d.crates or {}
		d.at = tonumber(d.at) or os.time()
	end
	return changed
end

-- Pupitre d'une foreuse : la débloque (achat) ou la monte d'un niveau
function Drill.Buy(player, i, slot)
	local data = S.Data.Get(player)
	if not data or typeof(i) ~= "number" or i ~= math.floor(i) or i < 1 or i > Config.Drills.count then
		return false
	end
	local plot = S.Museum.GetPlot(player)
	if not plot or (slot and not slot:IsDescendantOf(plot)) then
		S.Progression.Notify(player, "This isn't your museum!")
		return false
	end
	local now = os.clock()
	if lastBuy[player] and now - lastBuy[player] < 0.3 then
		return false
	end
	lastBuy[player] = now
	local key = tostring(i)
	local d = data.drills[key]
	local level = d and d.level or 0
	local cost = Config.DrillCost(i, level, nil, data.prestige)
	if not cost then
		return false
	end
	if data.money < cost then
		S.Progression.Notify(player, ("Not enough money: $%s needed"):format(Config.Format(cost)))
		return false
	end
	S.Progression.Spend(data, cost, "drill")
	if level == 0 then
		data.drills[key] = { level = 1, at = os.time() + Config.Drills.interval[1], crates = {} }
		S.Stats.Event(player, "DrillUnlocked", i, { "Drill " .. i, "Prestige " .. data.prestige })
		if i == 1 and data.tutorial == Config.TutorialDrill then
			data.tutorial = Config.TutorialDrill + 1 -- étape suivante : re-creuser (dernière du tutoriel)
		end
		S.Progression.Notify(player, "⚙️ Drill unlocked! It will find crates for you", "big")
	else
		d.level = level + 1
		-- passage à une cadence plus rapide : la caisse en cours n'attend pas plus que le nouveau minuteur
		d.at = math.min(d.at, os.time() + Config.Drills.interval[d.level])
		S.Stats.Event(player, "DrillUpgraded", d.level, { "Drill " .. i, "Prestige " .. data.prestige })
		S.Progression.Notify(player, ("⚙️ Drill %d · LV %d"):format(i, d.level), "big")
	end
	Drill.Render(plot, data)
	S.Progression.MarkDirty(player)
	return true
end

-- Empile les caisses des foreuses dont le minuteur est fini. Rattrape le temps passé hors ligne
-- (plusieurs caisses d'un coup) ; pile pleine : la foreuse attend et repart d'un minuteur entier.
-- Chaque caisse : rareté tirée selon le niveau (chance comprise), monde débloqué tiré au hasard.
function Drill.Tick(player, data)
	local changed = Drill.Ensure(data)
	local now = os.time()
	local found = 0
	local luck
	for key, d in data.drills do
		local interval = Config.Drills.interval[d.level]
		local i = tonumber(key) or 1
		-- Mondes de la foreuse que le joueur a débloqués (retour de l'auteur 2026-12-02 : pas de caisse d'un monde pas
		-- encore ouvert) ; aucun encore : la foreuse attend, sans prendre d'avance (2026-12-03 : plus de repli sur le
		-- meilleur monde débloqué, la foreuse 3 sortait du monde 4)
		local worlds = unlockedWorlds(data, i)
		if #worlds == 0 then
			if now >= d.at then
				d.at = now + interval
			end
			continue
		end
		-- Monde dont la collection est finie au max (data.worldMaxed, tous ses trésors au niveau max) : la foreuse n'en
		-- donne plus de caisses, seulement des autres mondes ; tous ses mondes au max : de nouveau tous (demande de
		-- l'auteur 2026-12-03). Le max monte à chaque prestige (Config.MaxLevelFor) : un monde fini au niveau 3 redevient
		-- ouvert aux foreuses au prestige suivant.
		local open = {}
		for _, r in worlds do
			if not Config.WorldAtMax(data.worldMaxed, r, data.prestige) then
				table.insert(open, r)
			end
		end
		if #open > 0 then
			worlds = open
		end
		while now >= d.at and #d.crates < Config.Drills.stock do
			luck = luck or S.Progression.GetEffects(data).drillLuck
			local weights = Config.DrillWeights(d.level, i)
			local kind = S.Box.WeightedPick(Config.ApplyLuck(weights, luck)) or "Basic"
			-- monde tiré parmi ceux de la foreuse déjà débloqués
			table.insert(d.crates, { k = kind, r = worlds[rng:NextInteger(1, #worlds)] })
			d.at += interval
			found += 1
		end
		if now >= d.at then -- pile pleine
			d.at = now + interval
		end
	end
	if found > 0 or changed then
		S.Progression.MarkDirty(player)
	end
	return found
end

-- Le joueur appuie sur l'invite de la pile d'une foreuse : la pile va dans son sac (au plus maxBag caisses)
function Drill.Collect(player, slot)
	local data = S.Data.Get(player)
	local plot = data and S.Museum.GetPlot(player)
	if not plot or typeof(slot) ~= "Instance" or not slot:IsDescendantOf(plot) then
		S.Progression.Notify(player, "This isn't your museum!")
		return 0
	end
	local now = os.clock()
	if lastCollect[player] and now - lastCollect[player] < 0.3 then
		return 0
	end
	lastCollect[player] = now
	local i = slot:GetAttribute("DrillIndex")
	local d = i and data.drills[tostring(i)]
	if not d or not d.crates or #d.crates == 0 then
		return 0
	end
	local got = 0
	while #d.crates > 0 and #data.boxes < Config.Drills.maxBag do
		local b = table.remove(d.crates, 1)
		table.insert(data.boxes, b)
		S.Progression.HotbarAdd(data, "b:" .. Config.BoxKey(b.k, b.r))
		got += 1
	end
	if #d.crates > 0 and (not lastFullNote[player] or now - lastFullNote[player] > 8) then
		lastFullNote[player] = now
		S.Progression.Notify(player, ("🎒 %d/%d FULL"):format(#data.boxes, Config.Drills.maxBag))
	end
	if got > 0 then
		S.Progression.Notify(player, got == 1 and "📦 +1 CRATE" or ("📦 +%d CRATES"):format(got))
		S.Progression.MarkDirty(player)
	end
	Drill.Render(plot, data)
	return got
end

function Drill.Start()
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local data = S.Data.Get(player)
				local plot = data and S.Museum.GetPlot(player)
				if plot and data.drills then
					Drill.Tick(player, data)
					Drill.Render(plot, data)
				end
			end
		end
	end)
	-- terrains libres : foreuses verrouillées, panneau sans prix
	local plots = workspace:WaitForChild("Plots")
	for _, plot in plots:GetChildren() do
		task.spawn(Drill.Render, plot, nil)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastBuy[player] = nil
		lastFullNote[player] = nil
		lastCollect[player] = nil
	end)
end

return Drill
