--[[
	PracticeService : zone gaming de chaque terrain (partie gauche vue de la place, demande de l'auteur
	2026-12-01, style « poste d'entraînement » de sa vidéo).
	- canapé + télé construits ici, à l'apparence du niveau de l'installation du propriétaire
	  (Config.Practice.tiers) ; entrer dans le cercle en pointillés assoit le propriétaire sur son canapé ;
	- assis, il « joue à la console » : chaque seconde, + gain points d'entraînement (« +20 » + manette qui monte,
	  dessiné par les clients : remote PracticePop) ;
	  ils font monter son niveau d'entraînement (Config.PracticeLevel ; télé : niveau, barre, chance) et
	  chaque niveau ajoute de la chance aux caisses et aux objets (Config.PracticeLuck, ajoutée dans GetEffects) ;
	- la pastille jaune : ProximityPrompt « Upgrade », prix et gain du niveau suivant au-dessus ;
	- tutoriel : étape 6 (Go Practice) → 7 (Collect Money) au premier point gagné.
	Le serveur décide de tout : l'assise est lue sur le Humanoid (SeatPart), jamais envoyée par le client.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local Practice = {}
local S
local plotsFolder = workspace:WaitForChild("Plots")
local leftSeat = {} -- [player] = os.clock() du dernier saut hors du canapé
local lastTick = {} -- [player] = os.clock() du dernier gain

function Practice.Init(services)
	S = services
end

-- Niveau de l'installation (1..setupMaxCap, garde-fou ; plus de plafond par prestige). Anciennes parties (6 décors, `tier` seul) : décor t → niveau
-- (t - 1) × setupPerTier + 1, posé une fois dans data.practice.setup. Parties de l'installation à 100 niveaux
-- (× 1,06 points/s par niveau, avant le 2026-12-02 : pas de `sv`) et à 25 niveaux (× 1,25, `sv` = 2, avant la courbe
-- de Buy an Upgrade du 2026-12-03) : converties une fois à gain égal (`sv` = 3)
local SV = 3
local OLD_SETUP_GAIN = { [0] = 1.06, [2] = 1.25 }
local function levelOf(data)
	local P = Config.Practice
	local pr = data and type(data.practice) == "table" and data.practice
	if not pr then
		return 1
	end
	if type(pr.setup) ~= "number" then
		local t = math.clamp(math.floor(tonumber(pr.tier) or 1), 1, #P.tiers)
		pr.setup = (t - 1) * P.setupPerTier + 1
		pr.sv = SV
	elseif pr.sv ~= SV then
		local old = math.max(1, math.floor(pr.setup))
		local g = OLD_SETUP_GAIN[pr.sv == 2 and 2 or 0]
		pr.setup = 1 + math.floor((old - 1) * math.log(g) / math.log(P.setupGain) + 0.5)
		pr.sv = SV
	end
	pr.setup = math.clamp(math.floor(pr.setup), 1, P.setupMaxCap)
	pr.tier = Config.SetupTier(pr.setup)
	return pr.setup
end

local function tierOf(data)
	return Config.SetupTier(levelOf(data))
end

-- Prix pour passer au niveau suivant (level = 0 : déblocage) : prix fixes de la partie (Config.SetupCost, 2026-12-02)
local function nextCost(data, level)
	return Config.SetupCost(level, data and data.prestige or 0)
end
-- Zone gaming fermée avant le prestige 1 (funnel d'arrivée allégé, décision de l'auteur 2026-12-03) : cadenas
-- « 🔒 Prestige 1 », rien à acheter, on ne peut pas s'asseoir
local function prestigeLocked(data)
	return data ~= nil and (tonumber(data.prestige) or 0) < (Config.Practice.minPrestige or 0)
end
-- Installation verrouillée (après un prestige, 2026-12-02 ; avant le prestige 1, 2026-12-03) : après un prestige,
-- elle se rachète pour presque rien (Config.SetupCost(0))
local function isLocked(data)
	return prestigeLocked(data) or (data ~= nil and type(data.practice) == "table" and data.practice.locked == true)
end

local function ownerOf(plot)
	local id = plot:GetAttribute("OwnerUserId") or 0
	return id ~= 0 and Players:GetPlayerByUserId(id) or nil
end

local function part(props, parent)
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

-- Canapé + télé + console à l'apparence du niveau `t`
local function buildSetup(plot, t)
	local gaming = plot:FindFirstChild("Wing") and plot.Wing:FindFirstChild("Gaming")
	local couchSpot = gaming and gaming:FindFirstChild("CouchSpot")
	local tvSpot = gaming and gaming:FindFirstChild("TvSpot")
	if not couchSpot or not tvSpot then
		return
	end
	local old = gaming:FindFirstChild("Setup")
	if old then
		old:Destroy()
	end
	local tier = Config.Practice.tiers[t]
	local m = Instance.new("Model")
	m.Name = "Setup"

	-- Canapé : regarde la télé (son -Z), dossier derrière (+Z), accoudoirs sur les côtés
	local c = couchSpot.CFrame * CFrame.new(0, -couchSpot.Size.Y / 2, 0) -- au ras du sol
	local W = 7
	part({ Name = "CouchBase", Size = Vector3.new(W, 1.6, 3.4), CFrame = c * CFrame.new(0, 0.8, 0), Color = tier.couch }, m)
	part({ Name = "CouchBack", Size = Vector3.new(W, 3, 1), CFrame = c * CFrame.new(0, 2.3, 1.2), Color = tier.couch }, m)
	for _, x in { -1, 1 } do
		part({ Name = "CouchArm", Size = Vector3.new(0.9, 2.4, 3.4), CFrame = c * CFrame.new(x * (W / 2 + 0.45), 1.2, 0), Color = tier.couch }, m)
	end
	for _, x in { -1.6, 1.6 } do
		part({ Name = "Cushion", Size = Vector3.new(3.1, 0.5, 2.6), CFrame = c * CFrame.new(x, 1.85, -0.3), Color = tier.couch:Lerp(Color3.new(1, 1, 1), 0.18) }, m)
	end
	if t >= 2 then
		part({ Name = "Glow", Size = Vector3.new(W + 1.8, 0.25, 3.6), CFrame = c * CFrame.new(0, 0.12, 0), Color = tier.neon, Material = Enum.Material.Neon, CanCollide = false, CanQuery = false }, m)
	end
	local seat = Instance.new("Seat")
	seat.Name = "PracticeSeat"
	seat.Anchored = true
	seat.Size = Vector3.new(2.6, 0.4, 2.4)
	seat.CFrame = c * CFrame.new(0, 2.15, -0.3)
	seat:SetAttribute("Home", seat.CFrame) -- (remis là s'il est emporté, voir step)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.Parent = m

	-- Télé sur son meuble, écran vers le canapé. Même télé à tous les niveaux (retour de l'auteur 2026-12-03 : en
	-- grandissant avec le décor, elle cachait les visiteurs du musée) : seul le canapé prend les couleurs du décor.
	local tv = tvSpot.CFrame * CFrame.new(0, -tvSpot.Size.Y / 2, 0)
	local sw = Config.Practice.tvScreen
	local sh = sw * 0.6
	part({ Name = "Cabinet", Size = Vector3.new(sw + 1, 2, 2.6), CFrame = tv * CFrame.new(0, 1, 0.6), Color = Color3.fromRGB(70, 50, 40) }, m)
	local deep = 0.5
	part({ Name = "TvBody", Size = Vector3.new(sw + 0.6, sh + 0.6, deep), CFrame = tv * CFrame.new(0, 2 + sh / 2 + 0.4, 0.6 + (deep - 0.5) / 2), Color = Color3.fromRGB(20, 20, 26) }, m)
	local screen = part({ Name = "Screen", Size = Vector3.new(sw, sh, 0.2), CFrame = tv * CFrame.new(0, 2 + sh / 2 + 0.4, 0.3), Color = Color3.fromRGB(20, 30, 60), Material = Enum.Material.Neon, CanCollide = false }, m)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "Screen"
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 40
	sg.Parent = screen
	local bg = Instance.new("Frame")
	bg.Name = "Bg"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(30, 40, 90)
	bg.Parent = sg
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.fromRGB(60, 140, 255), tier.neon)
	grad.Rotation = 90
	grad.Parent = bg
	-- Écran : niveau d'entraînement, barre de progression du niveau, chance gagnée
	local function screenText(name, y, h, color)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.AnchorPoint = Vector2.new(0.5, 0)
		t.Position = UDim2.fromScale(0.5, y)
		t.Size = UDim2.fromScale(0.9, h)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = color
		t.Text = ""
		local st = Instance.new("UIStroke")
		st.Thickness = 4
		st.Color = Color3.fromRGB(10, 20, 40)
		st.Parent = t
		t.Parent = bg
		return t
	end
	screenText("Level", 0.06, 0.3, Color3.fromRGB(255, 225, 80))
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.fromScale(0.5, 0.42)
	bar.Size = UDim2.fromScale(0.86, 0.17)
	bar.BackgroundColor3 = Color3.fromRGB(15, 20, 40)
	bar.Parent = bg
	Instance.new("UICorner", bar).CornerRadius = UDim.new(0.5, 0)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Parent = bar
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.fromRGB(110, 255, 120)
	fill.Parent = bar
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0.5, 0)
	screenText("Luck", 0.64, 0.3, Color3.new(1, 1, 1))
	-- Console sous la télé, voyant à la couleur du niveau
	part({ Name = "Console", Size = Vector3.new(2.4, 0.6, 1.6), CFrame = tv * CFrame.new(0, 2.3, 1.2), Color = Color3.fromRGB(235, 235, 240) }, m)
	part({ Name = "ConsoleLight", Size = Vector3.new(1.6, 0.15, 0.1), CFrame = tv * CFrame.new(0, 2.3, 0.38), Color = tier.neon, Material = Enum.Material.Neon, CanCollide = false, CanQuery = false }, m)
	m.PrimaryPart = seat
	m:SetAttribute("Tier", t)
	m.Parent = gaming
	return m
end

-- Étiquette de la pastille (retour de l'auteur 2026-12-01 : « on ne comprend pas ce qu'elle fait ») :
-- « Upgrade Gaming Setup », niveau actuel → suivant, points d'entraînement par seconde actuels → suivants,
-- (plus de ligne de chance depuis le 2026-12-02 : l'installation ne donne que des points ; verrouillée : « 🔒 »),
-- prix (vert si payable, rouge sinon), ▼
local PAD_ROWS = {
	-- nom, haut, hauteur (fraction de l'étiquette), couleur, épaisseur du contour
	{ "Title", 0, 0.17, Color3.new(1, 1, 1), 3.5 },
	{ "Level", 0.18, 0.14, Color3.fromRGB(255, 220, 60), 3 },
	{ "Gain", 0.33, 0.14, Color3.fromRGB(120, 255, 140), 3 },
	{ "Luck", 0.48, 0.14, Color3.fromRGB(120, 255, 140), 3 },
	{ "Price", 0.63, 0.24, Color3.fromRGB(255, 220, 60), 5 },
	{ "Arrow", 0.88, 0.12, Color3.fromRGB(255, 220, 60), 3 },
}
-- « 12 » ou « 12.5 » (pourcentage)
local function pctText(x)
	local pct = x * 100
	return pct % 1 == 0 and ("%d"):format(pct) or ("%.1f"):format(pct)
end
local function padLabel(plot)
	local gaming = plot.Wing.Gaming
	local pad = gaming:FindFirstChild("UpgradePad")
	if not pad then
		return nil
	end
	local bb = pad:FindFirstChild("PadLabel")
	if bb and not bb:FindFirstChild("Luck") then
		-- étiquette d'avant la ligne de chance (place enregistrée pendant un test) : refaite
		bb:Destroy()
		bb = nil
		local old = pad:FindFirstChild("UpgradePrompt")
		if old then
			old:Destroy()
		end
	end
	if not bb then
		bb = Instance.new("BillboardGui")
		bb.Name = "PadLabel"
		bb.Size = UDim2.new(12, 0, 9.5, 0)
		bb.StudsOffset = Vector3.new(0, 7, 0)
		bb.LightInfluence = 0
		bb.MaxDistance = 120
		for _, r in PAD_ROWS do
			local t = Instance.new("TextLabel")
			t.Name = r[1]
			t.BackgroundTransparency = 1
			t.Position = UDim2.fromScale(0, r[2])
			t.Size = UDim2.fromScale(1, r[3])
			t.Font = Enum.Font.FredokaOne
			t.TextScaled = true
			t.TextColor3 = r[4]
			t.Text = r[1] == "Arrow" and "▼" or ""
			local st = Instance.new("UIStroke")
			st.Thickness = r[5]
			st.Color = Color3.fromRGB(15, 20, 30)
			st.Parent = t
			t.Parent = bb
		end
		bb.Parent = pad
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "UpgradePrompt"
		pr.ActionText = "Upgrade"
		pr.HoldDuration = Config.HoldTime
		pr.MaxActivationDistance = 9
		pr.RequiresLineOfSight = false
		pr.KeyboardKeyCode = Enum.KeyCode.E
		pr.Parent = pad
		pr.Triggered:Connect(function(player)
			Practice.Upgrade(player, plot)
		end)
	end
	return bb
end

-- Met à jour la télé (chance du propriétaire) et la pastille (niveau suivant)
local function updateLabels(plot, data)
	local gaming = plot.Wing.Gaming
	local setup = gaming:FindFirstChild("Setup")
	local luck = setup and setup:FindFirstChild("Screen") and setup.Screen:FindFirstChild("Screen")
	local points = data and data.practice.points or 0
	local lv = levelOf(data)
	if luck then
		local level, into, need = Config.PracticeLevel(points)
		luck.Bg.Level.Text = ("🎮 Lv %d"):format(level)
		luck.Bg.Bar.Fill.Size = UDim2.fromScale(math.clamp(into / need, 0, 1), 1)
		luck.Bg.Luck.Text = ("🍀 +%s%%"):format(pctText(Config.PracticeLuck(points, lv)))
	end
	local bb = padLabel(plot)
	if not bb then
		return
	end
	local P = Config.Practice
	local prompt = gaming.UpgradePad:FindFirstChild("UpgradePrompt")
	if prompt then
		prompt.HoldDuration = Config.HoldTime -- appui long 0,8 s (retour de l'auteur 2026-12-03)
	end
	if prestigeLocked(data) then
		bb.Title.Text = "🔒 Gaming Setup"
		bb.Level.Text = ""
		bb.Gain.Text = ""
		bb.Luck.Text = ""
		bb.Price.Text = "🔒 Prestige 1"
		bb.Price.TextColor3 = Color3.fromRGB(255, 255, 255)
		bb.Arrow.Visible = false
		if prompt then
			prompt.Enabled = false
		end
	elseif isLocked(data) then
		local price = nextCost(data, 0)
		bb.Title.Text = "🔒 Gaming Setup"
		bb.Level.Text = "Lv 1"
		bb.Gain.Text = ("🎮 +%s/s"):format(Config.Format(Config.SetupGain(1)))
		bb.Luck.Text = ""
		bb.Price.Text = "$" .. Config.Format(price)
		bb.Price.TextColor3 = data.money >= price and Color3.fromRGB(120, 255, 120) or Color3.fromRGB(255, 70, 70)
		bb.Arrow.Visible = true
		if prompt then
			prompt.Enabled = true
			prompt.ActionText = "Unlock"
			prompt.ObjectText = "Gaming Setup"
		end
	elseif lv < Config.SetupMax(data and data.prestige or 0) then
		if prompt then
			prompt.ActionText = "Upgrade"
		end
		local price = nextCost(data, lv)
		bb.Title.Text = "Upgrade Gaming Setup"
		bb.Level.Text = ("Lv %d ▶ Lv %d"):format(lv, lv + 1)
		bb.Gain.Text = ("🎮 +%s/s ▶ +%s/s"):format(Config.Format(Config.SetupGain(lv)), Config.Format(Config.SetupGain(lv + 1)))
		bb.Luck.Text = "" -- (l'installation ne donne plus de chance, seulement des points : 2026-12-02)
		bb.Price.Text = "$" .. Config.Format(price)
		bb.Price.TextColor3 = (data and data.money >= price) and Color3.fromRGB(120, 255, 120) or Color3.fromRGB(255, 70, 70)
		bb.Arrow.Visible = true
		if prompt then
			prompt.Enabled = data ~= nil
			prompt.ObjectText = ("Gaming Setup Lv %d"):format(lv + 1)
		end
	else
		bb.Title.Text = "Gaming Setup"
		bb.Level.Text = ("Lv %d"):format(lv)
		bb.Gain.Text = ("🎮 +%s/s"):format(Config.Format(Config.SetupGain(lv)))
		bb.Luck.Text = ""
		bb.Price.Text = "MAX"
		bb.Price.TextColor3 = Color3.fromRGB(255, 220, 60)
		bb.Arrow.Visible = false
		if prompt then
			prompt.Enabled = false
		end
	end
end

-- Achat du niveau suivant (pastille jaune du terrain du joueur uniquement)
function Practice.Upgrade(player, plot)
	local data = S.Data.Get(player)
	if not data or S.Museum.GetPlot(player) ~= plot then
		return false, "This isn't your gaming zone!"
	end
	local lv = levelOf(data)
	if prestigeLocked(data) then
		return false, "Prestige 1 needed!"
	end
	if isLocked(data) then
		-- Déblocage après un prestige : prix du 1er niveau, l'installation repart au niveau 1
		local price = nextCost(data, 0)
		if data.money < price then
			S.Progression.Notify(player, ("Not enough money: $%s needed"):format(Config.Format(price)))
			return false
		end
		S.Progression.Spend(data, price, "gaming")
		data.practice.locked = nil
		data.practice.setup, data.practice.tier = 1, 1
		updateLabels(plot, data)
		S.Progression.Notify(player, "🎮 Gaming Setup unlocked!", "big")
		S.Progression.MarkDirty(player)
		return true
	end
	if lv >= Config.SetupMax(data.prestige) then
		return false, "Already maxed!"
	end
	local price = nextCost(data, lv)
	if data.money < price then
		S.Progression.Notify(player, ("Not enough money: $%s needed"):format(Config.Format(price)))
		return false
	end
	S.Progression.Spend(data, price, "gaming")
	local t = Config.SetupTier(lv)
	data.practice.setup = lv + 1
	data.practice.tier = Config.SetupTier(lv + 1)
	if data.practice.tier ~= t then
		buildSetup(plot, data.practice.tier) -- nouveau décor tous les setupPerTier niveaux
	end
	updateLabels(plot, data)
	S.Progression.Notify(player, ("🎮 Gaming Setup Lv %d! +%s/s"):format(lv + 1, Config.Format(Config.SetupGain(lv + 1))), "big")
	S.Progression.MarkDirty(player)
	return true
end

-- « +20 » + manette au-dessus de la tête (« LEVEL 13! » au passage d'un niveau) : dessiné par chaque client
-- (Gamer.luau, animation fluide et icône r1_vague du jeu ; demande de l'auteur 2026-12-03). Remote PracticePop,
-- serveur → clients seulement : (joueur, gain, nouveau niveau ou nil).
local popRemote
local function popGain(player, amount, newLevel)
	if popRemote then
		popRemote:FireAllClients(player, amount, newLevel)
	end
end

local function step()
	local P = Config.Practice
	for _, plot in plotsFolder:GetChildren() do
		local gaming = plot:FindFirstChild("Wing") and plot.Wing:FindFirstChild("Gaming")
		if not gaming then
			continue
		end
		local player = ownerOf(plot)
		local data = player and S.Data.Get(player)
		if data and type(data.practice) ~= "table" then
			data.practice = { points = 0, tier = 1, setup = 1 }
		end
		local t = tierOf(data)
		local setup = gaming:FindFirstChild("Setup")
		if not setup or setup:GetAttribute("Tier") ~= t then
			setup = buildSetup(plot, t)
		end
		updateLabels(plot, data)
		local seat = setup and setup:FindFirstChild("PracticeSeat")
		-- Siège emporté loin du canapé (personnage déplacé alors qu'il était assis) : on le lève et on
		-- remet le siège à sa place, sinon le cercle rassoit le joueur là où le siège est parti
		local home = seat and seat:GetAttribute("Home")
		if home and (seat.Position - home.Position).Magnitude > 1 then
			for _, w in seat:GetChildren() do
				if w:IsA("JointInstance") then
					w:Destroy()
				end
			end
			local occ = seat.Occupant
			if occ then
				occ.Sit = false
			end
			seat.CFrame = home
		end
		local char = player and player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		-- Installation verrouillée (après un prestige) : on ne peut pas s'asseoir (même en touchant le siège)
		if seat then
			local locked = isLocked(data)
			seat.Disabled = locked
			if locked and seat.Occupant then
				seat.Occupant.Sit = false
			end
		end
		if not (seat and data and hum and hrp and hum.Health > 0) then
			continue
		end
		if hum.SeatPart == seat and not isLocked(data) then
			-- Il joue : un gain par seconde
			local now = os.clock()
			if now - (lastTick[player] or 0) >= P.tick then
				lastTick[player] = now
				local gain = Config.SetupGain(levelOf(data))
				local before = Config.PracticeLevel(data.practice.points)
				data.practice.points = (tonumber(data.practice.points) or 0) + gain
				-- même gain sur le compteur 🎮 des boss (jamais remis à zéro, Config.Bosses ; 2026-12-03)
				if type(data.gaming) == "table" then
					data.gaming.power = (tonumber(data.gaming.power) or 0) + gain
				end
				if data.tour == Config.Tour.practice then
					-- Go Practice fait (parcours après le prestige 1) : étape suivante, toucher les bulles sans se lever
					data.tour = Config.Tour.wish
					data.wishTaps = 0
				end
				local after = Config.PracticeLevel(data.practice.points)
				popGain(player, gain, after > before and after or nil)
				S.Progression.MarkDirty(player)
			end
		else
			-- Dans le cercle (et pas juste sauté du canapé) : on l'assoit
			local ring = gaming:FindFirstChild("SeatRing")
			local disc = ring and ring.PrimaryPart
			if disc and hum.SeatPart == nil and not seat.Occupant and not isLocked(data) and os.clock() - (leftSeat[player] or 0) > P.seatCooldown then
				local d = hrp.Position - disc.Position
				if Vector2.new(d.X, d.Z).Magnitude <= (ring:GetAttribute("Radius") or P.ringRadius) and math.abs(d.Y) < 8 then
					seat:Sit(hum)
				end
			end
		end
	end
end

function Practice.Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	popRemote = remotes:FindFirstChild("PracticePop")
	if not popRemote then
		popRemote = Instance.new("RemoteEvent")
		popRemote.Name = "PracticePop"
		popRemote.Parent = remotes
	end
	-- Sauter du canapé : petit délai avant d'être rassis (sinon le cercle le rassoit aussitôt)
	local function watch(player)
		player.CharacterAdded:Connect(function(char)
			local hum = char:WaitForChild("Humanoid", 10)
			if hum then
				hum:GetPropertyChangedSignal("SeatPart"):Connect(function()
					if hum.SeatPart == nil then
						leftSeat[player] = os.clock()
					end
				end)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
		if p.Character then
			local hum = p.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum:GetPropertyChangedSignal("SeatPart"):Connect(function()
					if hum.SeatPart == nil then
						leftSeat[p] = os.clock()
					end
				end)
			end
		end
	end
	Players.PlayerRemoving:Connect(function(p)
		leftSeat[p] = nil
		lastTick[p] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			local ok, err = pcall(step)
			if not ok then
				warn("[PracticeService] " .. tostring(err))
			end
		end
	end)
end

return Practice
