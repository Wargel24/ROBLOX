--[[
	DrillService : les 4 foreuses de l'arrière-boutique (Backroom.DrillSlots.D1..D4).
	Une foreuse se débloque avec de l'argent ; sa rareté est fixe (la n° i a la rareté n° i : Common, Rare,
	Epic, Legendary ; plus d'amélioration, décision de l'auteur 2026-12-01). Elle sort régulièrement une caisse de sa rareté et l'empile devant elle (au plus
	Config.Drills.stock) : elle tourne même quand le joueur est AFK ou hors ligne (rattrapage à l'arrivée).
	Chaque caisse vient d'un monde débloqué tiré au hasard. Le joueur ramasse la pile en appuyant sur
	l'invite « Collect » posée dessus (vers son sac, au plus Config.Drills.maxBag).
	Rendu : un portique, la foreuse (modèle ReplicatedStorage.ItemModels.drill) pointée dans un trou et
	tournée par un moteur (HingeConstraint, rien à animer côté client), de la terre qui gicle, et un panneau
	devant (rareté, production, prix) avec un ProximityPrompt sur le côté pour débloquer, et un
	minuteur 3D (BillboardGui) devant la foreuse : temps avant la prochaine caisse.
	Données : data.drills["1".."4"] = { rank, at, crates = { {k, r}… } } (Config.Drills), remises à zéro au prestige.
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
local DRILL_HEIGHT = 11 -- studs, de la pointe au haut du manche
local HOUSING_Y = 13 -- bas du carter du moteur, au-dessus du sol de l'emplacement
local TIP_DEPTH = 1.2 -- la pointe s'enfonce dans le trou
-- Pile de caisses à gauche du pupitre vu depuis le musée (= +X du terrain ; retour de l'auteur 2026-12-01) :
-- 2 × 2 au sol, 2 par-dessus. PILE_X, PILE_Z = centre de la pile (repère de l'emplacement).
local PILE_X, PILE_Z = 6.6, -8.5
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
	-- portique : deux poteaux, une poutre, le carter du moteur
	for _, x in { -5, 5 } do
		part({ Name = "Post", Size = Vector3.new(1, HOUSING_Y + 2, 1), CFrame = top * CFrame.new(x, (HOUSING_Y + 2) / 2, 0), Color = FRAME_COLOR, Material = Enum.Material.DiamondPlate, Parent = rig })
	end
	part({ Name = "Beam", Size = Vector3.new(11.5, 1.4, 2), CFrame = top * CFrame.new(0, HOUSING_Y + 2, 0), Color = FRAME_COLOR, Material = Enum.Material.DiamondPlate, Parent = rig })
	local housing = part({ Name = "Housing", Size = Vector3.new(3, 1.6, 3), CFrame = top * CFrame.new(0, HOUSING_Y + 0.8, 0), Color = Color3.fromRGB(45, 47, 55), Parent = rig })
	local lamp = part({ Name = "Lamp", Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1), CFrame = top * CFrame.new(0, HOUSING_Y + 2.9, 0), Material = Enum.Material.Neon, Color = LOCKED_COLOR, Parent = rig })
	-- trou de terre où creuse la foreuse
	local hole = part({ Name = "Hole", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 6, 6), CFrame = top * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = DIRT_COLOR, Material = Enum.Material.Ground, CanCollide = false, Parent = rig })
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
	spinner.CFrame = top * CFrame.new(0, HOUSING_Y - 0.5, 0)
	spinner.Parent = model
	-- arbre qui relie le haut du manche au carter (il tourne avec la foreuse)
	local shaftBottom = -TIP_DEPTH + sz.Y - 0.5
	local shaftLen = HOUSING_Y - shaftBottom
	part({ Name = "Shaft", Shape = Enum.PartType.Cylinder, Size = Vector3.new(shaftLen, 1.2, 1.2), Color = FRAME_COLOR, Material = Enum.Material.Metal,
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
	a0.CFrame = CFrame.new(0, -0.8, 0) * up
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
	local signCf = top * CFrame.new(0, 0, -8.5)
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
	label("Title", 0.03, 0.17, Color3.fromRGB(255, 200, 60))
	label("Rarity", 0.2, 0.24, Color3.new(1, 1, 1))
	label("Info", 0.45, 0.15, Color3.fromRGB(220, 225, 235))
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
		CFrame = top * CFrame.new(0, 8, -4.5), Parent = rig })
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
	prompt.HoldDuration = 0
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
	pickup.HoldDuration = 0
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

-- Caisses empilées devant la foreuse : 3 au sol, 3 par-dessus (rendu refait seulement si la pile change)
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
	for n, b in crates do
		if n > Config.Drills.stock then
			break
		end
		local spot = PILE_SPOTS[(n - 1) % #PILE_SPOTS + 1]
		local box = Visuals.box(b.k, b.r, { cube = true, solid = true })
		local h = box:GetAttribute("Height") or 3
		box:ScaleTo(box:GetScale() * PILE_CRATE / math.max(h, 0.01))
		box:PivotTo(top * CFrame.new(PILE_X + spot[1] * 1.15, spot[3] * PILE_CRATE, PILE_Z + spot[2] * 1.15)
			* CFrame.Angles(0, math.rad((n * 37) % 16 - 8), 0))
		box.Parent = pile
	end
	pile.Parent = rig
end

-- Met une foreuse dans l'état voulu (rang 0 = verrouillée) et remplit le panneau
local function renderSlot(slot, data)
	local i = slot:GetAttribute("DrillIndex")
	if not i then
		return
	end
	local rig = slot:FindFirstChild("Rig") or buildRig(slot)
	local d = data and data.drills[tostring(i)]
	local rank = d and d.rank or 0
	local rarity = rank > 0 and Config.Rarity[Config.RarityOrder[rank]]
	local color = rarity and rarity.color or LOCKED_COLOR
	if rig:GetAttribute("Rank") ~= rank then
		rig:SetAttribute("Rank", rank)
		for _, p in rig.Drill:GetDescendants() do
			if p:IsA("BasePart") and p.Name ~= "Spinner" then
				if p:GetAttribute("Bit") then
					p.Color = color
					p.Material = rank > 0 and Enum.Material.Metal or Enum.Material.SmoothPlastic
					p.Reflectance = rank >= 3 and 0.2 or 0
				else
					p.Color = rank > 0 and p:GetAttribute("BaseColor") or LOCKED_COLOR
				end
				p.Transparency = rank > 0 and 0 or 0.45
			end
		end
		rig.Housing.Motor.AngularVelocity = rank > 0 and (5 + rank * 2) or 0
		rig.Hole.Dirt.Rate = rank > 0 and (10 + rank * 6) or 0
		rig.Lamp.Color = color
	end
	local sg = rig.Sign.SurfaceGui
	local prompt = rig.PromptSpot.BuyPrompt
	local timer = rig.TimerSpot.Timer
	sg.Title.Text = "⚙️ DRILL " .. i
	-- rareté de l'emplacement, affichée même verrouillée (le joueur voit ce qu'il va débloquer)
	local slotRarity = Config.Rarity[Config.RarityOrder[i]]
	sg.Rarity.Text = rarity and string.upper(rarity.name) or ("🔒 " .. string.upper(slotRarity and slotRarity.name or "LOCKED"))
	sg.Rarity.TextColor3 = rarity and color or (slotRarity and slotRarity.color or color)
	if not data then
		if rig:FindFirstChild("PileSpot") then
			rig.PileSpot.PickupPrompt.Enabled = false
		end
		timer.Enabled = false
		sg.Info.Text = ""
		sg.Button.Visible = false
		prompt.Enabled = false
		return
	end
	local crate = rarity and Config.Boxes[Config.Drills.crate[rarity.name]]
	local stored = d and d.crates or {}
	local full = #stored >= Config.Drills.stock
	renderPile(slot, rig, stored)
	local pickup = rig:FindFirstChild("PileSpot") and rig.PileSpot:FindFirstChild("PickupPrompt")
	if pickup then
		pickup.Enabled = #stored > 0
		pickup.ObjectText = ("📦 %d"):format(#stored)
	end
	timer.Enabled = crate ~= nil and crate ~= false -- (verrouillée : rarity = false, pas de minuteur)
	if crate then
		-- pile pleine : « FULL » + caisse ➡️ (le joueur vient la ramasser)
		timer.Time.Text = full and "FULL" or fmtTime(d.at - os.time())
		timer.Time.TextColor3 = full and Color3.fromRGB(255, 90, 80) or color:Lerp(Color3.new(1, 1, 1), 0.35)
		timer.Crate.Text = full and ("📦 %d/%d"):format(#stored, Config.Drills.stock) or crate.name
	end
	if not crate then
		local first = slotRarity and Config.Boxes[Config.Drills.crate[slotRarity.name]]
		sg.Info.Text = first and ("Finds a %s every %s"):format(first.name, fmtTime(Config.Drills.interval[i])) or ""
	elseif full then
		sg.Info.Text = ("📦 %d/%d FULL"):format(#stored, Config.Drills.stock)
	else
		sg.Info.Text = ("%s in %s"):format(crate.name, fmtTime(d.at - os.time()))
	end
	local cost = Config.DrillCost(i, rank)
	sg.Button.Visible = cost ~= nil -- débloquée : plus de bouton (pas d'amélioration)
	if cost then
		local can = data.money >= cost
		sg.Button.BackgroundColor3 = can and Color3.fromRGB(60, 200, 60) or Color3.fromRGB(200, 60, 60)
		sg.Button.Price.Text = ("UNLOCK $%s"):format(Config.Format(cost))
		prompt.Enabled = true
		-- Texte court : l'invite tient entre deux pupitres (le prix est écrit sur le panneau)
		prompt.ActionText = "Unlock"
	else
		prompt.Enabled = false
	end
end

function Drill.Render(plot, data)
	for _, slot in slotsOf(plot) do
		renderSlot(slot, data)
	end
end

-- Débloque la foreuse n° i du joueur, directement à sa rareté (rang i)
function Drill.Buy(player, i, slot)
	local data = S.Data.Get(player)
	if not data or typeof(i) ~= "number" or not Config.Drills.unlock[i] then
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
	local rank = d and d.rank or 0
	local cost = Config.DrillCost(i, rank)
	if not cost then
		return false
	end
	if data.money < cost then
		S.Progression.Notify(player, ("Not enough money: $%s needed"):format(Config.Format(cost)))
		return false
	end
	S.Progression.Spend(data, cost, "drill")
	rank = i
	S.Stats.Event(player, "DrillUnlocked", i, { "Drill " .. i, "Prestige " .. data.prestige })
	data.drills[key] = { rank = rank, at = os.time() + Config.Drills.interval[rank], crates = d and d.crates or {} }
	if i == 1 and data.tutorial == Config.TutorialDrill then
		data.tutorial = Config.TutorialDrill + 1 -- étape suivante : re-creuser (dernière du tutoriel)
	end
	local name = Config.RarityOrder[rank]
	S.Progression.Notify(player, ("⚙️ %s Drill unlocked! It will find crates for you"):format(name), "big")
	Drill.Render(plot, data)
	S.Progression.MarkDirty(player)
	return true
end

-- Empile les caisses des foreuses dont le minuteur est fini. Rattrape le temps passé hors ligne
-- (plusieurs caisses d'un coup) ; pile pleine : la foreuse attend et repart d'un minuteur entier.
function Drill.Tick(player, data)
	local now = os.time()
	local found = 0
	for key, d in data.drills do
		d.crates = d.crates or {}
		-- anciennes sauvegardes (foreuses améliorables) : rareté ramenée à celle de l'emplacement
		local slotRank = tonumber(key)
		if slotRank and Config.RarityOrder[slotRank] and d.rank ~= slotRank then
			d.rank = slotRank
		end
		local kind = Config.Drills.crate[Config.RarityOrder[d.rank]]
		local interval = Config.Drills.interval[d.rank]
		while kind and now >= d.at and #d.crates < Config.Drills.stock do
			-- Monde tiré au hasard parmi ceux débloqués (décision de l'auteur 2026-12-01)
			local regions = data.regions or { 1 }
			table.insert(d.crates, { k = kind, r = regions[rng:NextInteger(1, #regions)] or 1 })
			d.at += interval
			found += 1
		end
		if now >= d.at then -- pile pleine
			d.at = now + interval
		end
	end
	if found > 0 then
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
