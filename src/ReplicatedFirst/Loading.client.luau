-- ÉCRAN DE CHARGEMENT (ReplicatedFirst : premier code lancé chez le joueur, avant la carte et ReplicatedStorage).
-- Remplace l'écran de chargement de Roblox. Pas de texte à lire : le nom du jeu, une barre qui se remplit et une
-- main qui invite à toucher. Chaque toucher (ou clic) fait sortir un trésor à gagner à cet endroit : icône
-- Blender, halo à la couleur de sa rareté, petit son, puis il s'efface. Plus la rareté est haute, plus c'est gros.
-- Config n'est pas encore là quand ce script tourne : ITEMS est recopié de Config.Icons / Config.Artifacts
-- (à refaire après l'ajout d'un objet).

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local GAME_NAME = "Dig It! Treasure Museum" -- = Config.GameName
local SFX_SPRITE = "rbxassetid://114794987910749" -- = UIKit.SFX_SPRITE
local BG_IMAGE = "rbxassetid://130609061149220" -- fond : docs/page/loading_bg.png
local SFX = { -- plages du sprite (SfxIndex)
	ui = { 0.1, 0.34 },
	coin = { 4.681, 0.1773 },
	found = { 19.611, 1.25 },
	lucky = { 17.8845, 1.3266 },
}
local MIN_TIME = 1.5 -- s : l'écran reste au moins ce temps (sinon il clignote)
local MAX_WAIT_CHARACTER = 12 -- s
local MAX_ON_SCREEN = 14

local RARITY = { -- = Config.Rarity (couleurs), poids du tirage, taille, son
	Common = { color = Color3.fromRGB(70, 215, 60), weight = 55, size = 1, sound = "ui" },
	Rare = { color = Color3.fromRGB(20, 160, 255), weight = 27, size = 1.1, sound = "coin" },
	Epic = { color = Color3.fromRGB(180, 60, 255), weight = 13, size = 1.2, sound = "found" },
	Legendary = { color = Color3.fromRGB(255, 180, 0), weight = 5, size = 1.4, sound = "lucky" },
}
local RARITY_ORDER = { "Common", "Rare", "Epic", "Legendary" }

local ITEMS = { -- { icône, rareté } de chaque objet de Config.Artifacts
	{ "rbxassetid://133641562219196", "Common" }, -- r1_joystick
	{ "rbxassetid://130470831956124", "Common" }, -- r1_pad
	{ "rbxassetid://109089592474500", "Rare" }, -- r3_notch
	{ "rbxassetid://77628996970955", "Common" }, -- r1_manette
	{ "rbxassetid://75581852001073", "Common" }, -- r3_brique
	{ "rbxassetid://96632091892131", "Rare" }, -- r1_grise
	{ "rbxassetid://98613189093817", "Epic" }, -- r1_boite
	{ "rbxassetid://71527381378597", "Common" }, -- r4_casque
	{ "rbxassetid://80064810324394", "Common" }, -- r4_souris
	{ "rbxassetid://96790873398382", "Common" }, -- r1_portable
	{ "rbxassetid://98769043066731", "Rare" }, -- r1_mouvement
	{ "rbxassetid://100335457347766", "Legendary" }, -- r3_ecran
	{ "rbxassetid://108939483568854", "Epic" }, -- r1_blanche
	{ "rbxassetid://104478718562935", "Rare" }, -- r1_poche
	{ "rbxassetid://126650996623012", "Epic" }, -- r4_tele
	{ "rbxassetid://115164588801705", "Epic" }, -- r3_alu
	{ "rbxassetid://121286258960794", "Legendary" }, -- r1_tour
	{ "rbxassetid://108718499172978", "Common" }, -- r1_croix
	{ "rbxassetid://135356672107254", "Rare" }, -- r5_tablette
	{ "rbxassetid://118349196820304", "Epic" }, -- r3_tour
	{ "rbxassetid://99229680084384", "Legendary" }, -- r3_triple
	{ "rbxassetid://87542856278970", "Legendary" }, -- r4_canette
	{ "rbxassetid://80600964258052", "Rare" }, -- r4_micro
	{ "rbxassetid://133895418704690", "Epic" }, -- r1_noire
	{ "rbxassetid://80128186878588", "Epic" }, -- r1_monolithe
	{ "rbxassetid://93016082553182", "Legendary" }, -- r1_media
	{ "rbxassetid://110963128257347", "Common" }, -- r3_clapet
	{ "rbxassetid://96187930041937", "Rare" }, -- r1_vague
	{ "rbxassetid://77181707283618", "Epic" }, -- r5_galaxy
	{ "rbxassetid://89243850805436", "Epic" }, -- r3_tablette
	{ "rbxassetid://97459746116881", "Legendary" }, -- r3_fauteuil
	{ "rbxassetid://101022027193329", "Legendary" }, -- r5_drone
	{ "rbxassetid://102142269956728", "Common" }, -- r4_disque
	{ "rbxassetid://78156447830993", "Rare" }, -- r1_pro
	{ "rbxassetid://132696857571704", "Epic" }, -- r3_ordi
	{ "rbxassetid://93004543138708", "Legendary" }, -- r1_bois
	{ "rbxassetid://87270192189081", "Legendary" }, -- r1_gros
	{ "rbxassetid://80736871401023", "Legendary" }, -- r5_robot
	{ "rbxassetid://117841902659696", "Legendary" }, -- r5_vr
	{ "rbxassetid://70611880228888", "Legendary" }, -- r3_carte
}
local byRarity = {}
for _, it in ITEMS do
	byRarity[it[2]] = byRarity[it[2]] or {}
	table.insert(byRarity[it[2]], it[1])
end

local started = os.clock()
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- COULEURS (= UIKit.Theme)
local SAND = Color3.fromRGB(236, 196, 128)
local TURQ = Color3.fromRGB(0, 190, 180)
local TURQ_DARK = Color3.fromRGB(0, 120, 128)
local GOLD = Color3.fromRGB(255, 190, 20)
local OUTLINE = Color3.fromRGB(30, 20, 12)
local GREEN = Color3.fromRGB(90, 255, 60)

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function tween(o, t, props, style, dir)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

-- FOND ------------------------------------------------------------------------
local gui = new("ScreenGui", {
	Name = "LoadingScreen",
	IgnoreGuiInset = true,
	ResetOnSpawn = false,
	DisplayOrder = 1000,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, nil)
local bg = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, gui)
new("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, TURQ),
		ColorSequenceKeypoint.new(0.55, TURQ_DARK),
		ColorSequenceKeypoint.new(1, SAND),
	}),
}, bg)

-- Image du jeu (= miniature « Lvl 1 → Lvl 99 », docs/page/loading_bg.png) qui remplit l'écran, recadrée.
-- Le dégradé du dessus reste visible le temps qu'elle arrive.
local cover = new("ImageLabel", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Image = BG_IMAGE,
	ScaleType = Enum.ScaleType.Crop,
	ImageTransparency = 1,
}, bg)
-- Bande sombre en bas : le titre et la barre restent lisibles sur l'image
new("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new(Color3.new(0, 0, 0)),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.55, 1),
		NumberSequenceKeypoint.new(1, 0.25),
	}),
}, new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 1 }, cover))

-- Les trésors touchés se dessinent dans cette couche (au-dessus du fond, sous le titre et la barre)
local layer = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, gui)

-- TITRE -------------------------------------------------------------------------
local title = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.79),
	Size = UDim2.fromScale(0.8, 0.11),
	BackgroundTransparency = 1,
	Font = Enum.Font.FredokaOne,
	Text = GAME_NAME,
	TextScaled = true,
	TextColor3 = Color3.new(1, 1, 1),
	ZIndex = 3,
}, gui)
new("UIStroke", { Color = OUTLINE, Thickness = 4 }, title)
new("UITextSizeConstraint", { MaxTextSize = 90 }, title)
local titleScale = new("UIScale", {}, title)

-- MAIN QUI INVITE À TOUCHER (disparaît au premier toucher) ------------------------
local hand = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.52),
	Size = UDim2.fromScale(0.16, 0.16),
	BackgroundTransparency = 1,
	Font = Enum.Font.FredokaOne,
	Text = "👆",
	TextScaled = true,
	ZIndex = 3,
}, gui)
new("UIAspectRatioConstraint", {}, hand)
local handScale = new("UIScale", {}, hand)

-- BARRE DE CHARGEMENT ---------------------------------------------------------------
local bar = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.91),
	Size = UDim2.new(0.5, 0, 0, 26),
	BackgroundColor3 = SAND,
	BorderSizePixel = 0,
	ZIndex = 3,
}, gui)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, bar)
new("UIStroke", { Color = GOLD, Thickness = 4 }, bar)
new("UISizeConstraint", { MinSize = Vector2.new(220, 0), MaxSize = Vector2.new(560, 40) }, bar)
local fill = new("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = GREEN,
	BorderSizePixel = 0,
	ZIndex = 4,
}, bar)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)

gui.Parent = playerGui
ReplicatedFirst:RemoveDefaultLoadingScreen()

-- Le fond d'abord (il apparaît en fondu dès qu'il est là), puis icônes et sons
task.spawn(function()
	pcall(function()
		ContentProvider:PreloadAsync({ cover })
	end)
	if gui.Parent then
		tween(cover, 0.3, { ImageTransparency = 0 })
	end
end)
local sprite = new("Sound", { Name = "LoadingSfx", SoundId = SFX_SPRITE, PlaybackRegionsEnabled = true, Volume = 0.5 }, SoundService)
task.spawn(function()
	local list = { sprite }
	for _, it in ITEMS do
		table.insert(list, it[1])
	end
	pcall(function()
		ContentProvider:PreloadAsync(list)
	end)
end)

local lastSound = {}
local function playSound(name)
	local seg = SFX[name]
	local now = os.clock()
	if not seg or not sprite.IsLoaded or now - (lastSound[name] or 0) < 0.06 then
		return
	end
	lastSound[name] = now
	local s = sprite:Clone()
	s.PlaybackRegion = NumberRange.new(seg[1], seg[1] + seg[2])
	s.PlaybackSpeed = 1 + (math.random() * 2 - 1) * 0.04
	s.Parent = SoundService
	s:Play()
	task.delay(seg[2] + 0.5, function()
		s:Destroy()
	end)
end

-- UN TRÉSOR À L'ENDROIT TOUCHÉ ----------------------------------------------------------
local function pickRarity()
	local total = 0
	for _, r in RARITY_ORDER do
		total += RARITY[r].weight
	end
	local roll = math.random() * total
	for _, r in RARITY_ORDER do
		roll -= RARITY[r].weight
		if roll <= 0 then
			return r
		end
	end
	return "Common"
end

local active = {}
local function spawnTreasure(x, y)
	local rarity = pickRarity()
	local info = RARITY[rarity]
	local pool = byRarity[rarity]
	local icon = pool[math.random(#pool)]
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
	local size = math.min(vp.X, vp.Y) * 0.22 * info.size

	local holder = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Rotation = math.random(-12, 12),
		ZIndex = 2,
	}, layer)
	local scale = new("UIScale", { Scale = 0 }, holder)

	-- Rayons tournants pour Epic et Legendary
	local spin
	if rarity == "Epic" or rarity == "Legendary" then
		spin = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.9, 1.9),
			BackgroundTransparency = 1,
			ZIndex = 2,
		}, holder)
		for i = 0, 3 do
			new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1, 0.09),
				Rotation = i * 45,
				BackgroundColor3 = info.color,
				BackgroundTransparency = 0.35,
				BorderSizePixel = 0,
				ZIndex = 2,
			}, spin)
		end
		tween(spin, 1.6, { Rotation = 120 }, Enum.EasingStyle.Linear)
	end

	-- Halo rond à la couleur de la rareté
	local glow = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.05, 1.05),
		BackgroundColor3 = info.color,
		BackgroundTransparency = 0.25,
		ZIndex = 2,
	}, holder)
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, glow)
	local glowStroke = new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 4 }, glow)

	local img = new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.95, 0.95),
		BackgroundTransparency = 1,
		Image = icon,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 2,
	}, holder)

	-- Étincelles qui partent tout autour
	for i = 1, 6 do
		local a = (i / 6) * math.pi * 2 + math.random() * 0.5
		local spark = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(size * 0.1, size * 0.1),
			Rotation = 45,
			BackgroundColor3 = info.color,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, layer)
		new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2 }, spark)
		local d = size * (0.75 + math.random() * 0.3)
		tween(spark, 0.55, {
			Position = UDim2.fromOffset(x + math.cos(a) * d, y + math.sin(a) * d),
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(2, 2),
			Rotation = 225,
		})
		task.delay(0.6, function()
			spark:Destroy()
		end)
	end

	playSound(info.sound)

	table.insert(active, holder)
	if #active > MAX_ON_SCREEN then
		table.remove(active, 1):Destroy()
	end

	-- Sort en rebondissant, monte un peu, puis s'efface
	tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(holder, 1.4, { Position = UDim2.fromOffset(x, y - size * 0.35), Rotation = holder.Rotation * -0.5 })
	task.delay(rarity == "Legendary" and 1.5 or 1.05, function()
		if not holder.Parent then
			return
		end
		tween(scale, 0.35, { Scale = 0.5 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		tween(img, 0.35, { ImageTransparency = 1 })
		tween(glow, 0.35, { BackgroundTransparency = 1 })
		tween(glowStroke, 0.35, { Transparency = 1 })
		if spin then
			for _, r in spin:GetChildren() do
				tween(r, 0.35, { BackgroundTransparency = 1 })
			end
		end
		task.wait(0.4)
		local i = table.find(active, holder)
		if i then
			table.remove(active, i)
		end
		holder:Destroy()
	end)
end

local touched = false
local inputConn = UserInputService.InputBegan:Connect(function(input)
	local t = input.UserInputType
	if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
		return
	end
	-- input.Position ne compte pas la barre Roblox du haut ; l'écran l'ignore (IgnoreGuiInset)
	local inset = GuiService:GetGuiInset()
	spawnTreasure(input.Position.X + inset.X, input.Position.Y + inset.Y)
	if not touched then
		touched = true
		tween(hand, 0.25, { TextTransparency = 1 })
	end
end)

-- ANIMATIONS + BARRE ----------------------------------------------------------------------
local progress = 0
local finishing = false
local renderConn = RunService.RenderStepped:Connect(function(dt)
	local t = os.clock() - started
	titleScale.Scale = 1 + math.sin(t * 2.2) * 0.03
	if not touched then
		handScale.Scale = 1 + math.sin(t * 6) * 0.12
		hand.Rotation = math.sin(t * 3) * 8
	end
	-- La barre avance d'elle-même (sans jamais atteindre le bout) tant que tout n'est pas là
	local target
	if finishing then
		target = 1
	elseif game:IsLoaded() then
		target = 0.92
	else
		target = 0.85 * (1 - math.exp(-t / 4))
	end
	progress += (target - progress) * math.min(1, dt * (finishing and 10 or 3))
	fill.Size = UDim2.fromScale(math.clamp(progress, 0.04, 1), 1)
end)

-- FIN : jeu chargé + personnage apparu (ou trop long) + temps minimum ----------------------
if not game:IsLoaded() then
	game.Loaded:Wait()
end
local waitStart = os.clock()
while not player.Character and os.clock() - waitStart < MAX_WAIT_CHARACTER do
	task.wait(0.1)
end
-- Test dans Studio : attribut HoldLoading (secondes) sur ReplicatedFirst = l'écran reste ce temps-là
local hold = RunService:IsStudio() and ReplicatedFirst:GetAttribute("HoldLoading")
local left = math.max(MIN_TIME, tonumber(hold) or 0) - (os.clock() - started)
if left > 0 then
	task.wait(left)
end
finishing = true
task.wait(0.35)

inputConn:Disconnect()
local fadeTime = 0.45
for _, o in gui:GetDescendants() do
	if o:IsA("TextLabel") then
		tween(o, fadeTime, { TextTransparency = 1 })
	elseif o:IsA("ImageLabel") then
		tween(o, fadeTime, { ImageTransparency = 1 })
	elseif o:IsA("UIStroke") then
		tween(o, fadeTime, { Transparency = 1 })
	end
	if o:IsA("GuiObject") and o.BackgroundTransparency < 1 then
		tween(o, fadeTime, { BackgroundTransparency = 1 })
	end
end
tween(bg, fadeTime, { BackgroundTransparency = 1 })
task.wait(fadeTime + 0.05)
renderConn:Disconnect()
gui:Destroy()
task.delay(3, function()
	sprite:Destroy()
end)
