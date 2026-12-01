--[[
	Fouilles & Musée — client : HUD, onboarding, barre d'objets (module Build), clics sur les objets
	posés, les box déposées et les visiteurs, ascenseur, étages traversables d'en dessous, flèches du tapis.
	Le client affiche et envoie des intentions ; le serveur décide.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UIKit = require(script:WaitForChild("UIKit"))
local DigUI = require(script:WaitForChild("DigUI"))
local BoxUI = require(script:WaitForChild("BoxUI"))
local Panels = require(script:WaitForChild("Panels"))
local Build = require(script:WaitForChild("Build"))

-- Les touches 1 à 5 servent à la barre d'objets : on retire le sac à outils de Roblox
pcall(function()
	game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local colors = UIKit.Colors
local C = {
	player = player, Config = Config, Remotes = Remotes, UIKit = UIKit,
	DigUI = DigUI, BoxUI = BoxUI, Panels = Panels, Build = Build,
	state = nil, selected = nil, busy = false,
}

-- IgnoreGuiInset = false : rien ne passe sous la barre Roblox (sinon les boutons du haut ne répondent pas)
local gui = UIKit.new("ScreenGui", {
	Name = "FouillesUI", ResetOnSpawn = false, IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui"),
})
C.gui = gui

local hud = UIKit.new("Frame", { Name = "HUD", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = gui })
C.hud = hud

function C.setHudVisible(v)
	hud.Visible = v and C.state ~= nil
end

-- COLONNE EN BAS À GAUCHE (retour de l'auteur, 2026-11-30 : plus rien en haut à droite) : Store, puis
-- l'argent total, juste dessous l'argent par seconde, puis recherche et tokens. Sur téléphone, un peu
-- plus haut pour rester au-dessus du joystick. Icônes du HUD en emojis (plus lisibles pour les jeunes).
local T, R = UIKit.Theme, UIKit.Role
local stats = UIKit.new("Frame", {
	Name = "Stats", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1),
	Position = UIKit.compact() and UDim2.fromScale(0.015, 0.79) or UDim2.new(0.012, 0, 1, -10),
	Size = UDim2.fromScale(0.55, 0.4), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Left, VerticalAlignment = Enum.VerticalAlignment.Bottom,
	Padding = UDim.new(0.015, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = stats,
})
local LEFT = Enum.HorizontalAlignment.Left
-- Case d'icône commune (largeur du coffre de l'argent) : icônes centrées en colonne, textes alignés
local ICON_SLOT = 0.2 * 1.15
local moneyPill, moneyLabel = UIKit.counter({ Name = "Money", Image = Config.Icons.hud_safe, Text = "$0", Color = T.money, Height = 0.2, Max = 50, OutlinePx = 4, Align = LEFT, Slot = ICON_SLOT, LayoutOrder = 2, Parent = stats })
local incomePill, incomeLabel = UIKit.counter({ Name = "Income", Icon = "💵", Text = "+$0/s", Color = T.money, Height = 0.13, Max = 28, Align = LEFT, Slot = ICON_SLOT, LayoutOrder = 3, Parent = stats })
-- Visiteurs par minute, sur la même ligne que l'argent par seconde
UIKit.new("Frame", { Name = "Gap", BackgroundTransparency = 1, Size = UDim2.fromScale(0.25, 1), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = 3, Parent = incomePill })
UIKit.label({ Name = "VisitorIcon", Text = "🚶", Size = UDim2.fromScale(1, 1), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = 4, Parent = incomePill })
local visitorLabel = UIKit.new("TextLabel", {
	Name = "Visitors", BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = "0/min", TextColor3 = Color3.fromRGB(255, 160, 220),
	TextSize = UIKit.textPx(28), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), LayoutOrder = 5, Parent = incomePill,
})
UIKit.outlineText(visitorLabel, UIKit.px(3), UIKit.Theme.outline)
local researchPill, researchLabel = UIKit.counter({ Name = "Research", Icon = "🧪", Text = "0", Color = Color3.fromRGB(80, 230, 255), Height = 0.13, Max = 28, Align = LEFT, Slot = ICON_SLOT, LayoutOrder = 4, Parent = stats })
local permitPill, permitLabel = UIKit.counter({ Name = "Permits", Icon = "📜", Text = "0", Color = Color3.fromRGB(255, 200, 90), Height = 0.13, Max = 28, Align = LEFT, Slot = ICON_SLOT, LayoutOrder = 5, Parent = stats })

local moneyValue = Instance.new("NumberValue")
moneyValue.Changed:Connect(function(v)
	moneyLabel.Text = "$" .. Config.Format(v)
end)
-- DÉFILEMENT DE L'ARGENT QUI RENTRE (retour de l'auteur, 2026-12-01) : à droite du bloc des monnaies,
-- chaque gain monte en « +$X » et s'efface ; le montant total fait un petit bond.
local feed = UIKit.new("Frame", { Name = "MoneyFeed", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), ClipsDescendants = false, Parent = hud })
local moneyScale = UIKit.new("UIScale", { Parent = moneyLabel })
local feedCount = 0
local function placeFeed()
	-- Juste à droite de la plus large des deux lignes (argent, revenu) ; le bas du défilement = bas du montant total
	local right = moneyLabel.AbsolutePosition.X + moneyLabel.AbsoluteSize.X
	for _, c in incomePill:GetChildren() do
		if c:IsA("GuiObject") and c.Visible then
			right = math.max(right, c.AbsolutePosition.X + c.AbsoluteSize.X)
		end
	end
	local bottom = moneyLabel.AbsolutePosition.Y + moneyLabel.AbsoluteSize.Y
	local h = math.max(moneyLabel.AbsoluteSize.Y * 3, 90)
	feed.Position = UDim2.fromOffset(right + UIKit.px(14), bottom)
	feed.Size = UDim2.fromOffset(math.max(160, moneyLabel.AbsoluteSize.Y * 4), h)
end
local function feedMoney(amount)
	if amount < 0.01 or not moneyPill.Visible then
		return
	end
	placeFeed()
	feedCount += 1
	local h = feed.AbsoluteSize.Y
	local rowH = math.max(22, math.floor(h * 0.22))
	local big = amount >= math.max(10, (C.state and C.state.income or 0) * 5) -- gros gain (vœu, vente…)
	local t = UIKit.new("TextLabel", {
		Name = "Gain", BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = "+$" .. Config.Format(amount),
		TextColor3 = big and UIKit.Theme.gold or T.money, TextSize = big and rowH * 1.25 or rowH, TextXAlignment = Enum.TextXAlignment.Left,
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, -UIKit.px(10), 1, 0), Size = UDim2.new(1, 0, 0, rowH),
		TextTransparency = 1, LayoutOrder = feedCount, Parent = feed,
	})
	UIKit.outlineText(t, UIKit.px(3), UIKit.Theme.outline)
	-- Entre en glissant de la gauche (depuis le coffre), monte, puis s'efface en haut
	TweenService:Create(t, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0, 0, 1, 0), TextTransparency = 0 }):Play()
	TweenService:Create(t, TweenInfo.new(1.8, Enum.EasingStyle.Linear), { Position = UDim2.new(0, 0, 0, rowH) }):Play()
	task.delay(1.2, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
			for _, s in t:GetChildren() do
				if s:IsA("UIStroke") then
					TweenService:Create(s, TweenInfo.new(0.6), { Transparency = 1 }):Play()
				end
			end
		end
	end)
	task.delay(1.85, function()
		t:Destroy()
	end)
	-- Le total fait un petit bond, un tintement discret
	moneyScale.Scale = big and 1.22 or 1.1
	TweenService:Create(moneyScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	UIKit.sound("tick", big and 1.6 or 2.2, big and 0.4 or 0.12)
end

local moneyTween
local function rollMoney(target)
	if math.abs(target - moneyValue.Value) < 0.01 then
		return
	end
	if moneyTween then
		moneyTween:Cancel()
	end
	moneyTween = TweenService:Create(moneyValue, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = target })
	moneyTween:Play()
end

-- BARRE DE TÉLÉPORTATION (collée en haut au centre ; les stands sont sur la place, à côté du bac) --
local topBar = UIKit.new("Frame", { Name = "TeleportBar", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 2), Parent = hud })
UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0.025, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = topBar,
})
local teleportButtons = {}
-- d[5] : icône (clé de Config.Icons, sinon emoji). « GO DIG » + coffre = même image que le bandeau du tutoriel
for order, d in { { "dig", "dig", "GO DIG", 0.5, "hud_box" }, { "museum", "go", "My Museum", 0.48, "🏛️" } } do
	local b, lbl = UIKit.roleButton({ Name = d[1], Role = d[2], Text = d[3], Size = UDim2.fromScale(d[4], 1), LayoutOrder = order, Parent = topBar })
	-- Icône à gauche, dans le bouton et centrée en hauteur ; texte décalé à droite
	local iconProps = { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.04, 0.5), Size = UDim2.fromScale(0.9, 0.9), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = b.ZIndex + 2, Parent = b }
	if UIKit.icon(d[5]) then
		iconProps.Image = UIKit.icon(d[5])
		iconProps.Size = UDim2.fromScale(1.05, 1.05)
		UIKit.image(iconProps)
	else
		iconProps.Text = d[5]
		UIKit.label(iconProps)
	end
	lbl.Position = UDim2.fromScale(0.6, 0.5)
	lbl.Size = UDim2.fromScale(0.7, 0.66)
	UIKit.minTouch(b)
	teleportButtons[d[1]] = b
end

-- BANDEAU D'AIDE : MONTRER PLUTÔT QU'ÉCRIRE (principe de l'auteur, 2026-12-01). Une ligne de
-- pictogrammes (icônes 3D du jeu, flèche, zone de couleur) avec deux mots au plus, et des points
-- d'avancement dessous au lieu de « STEP 3/7 ». Le joueur devine l'action en regardant.
local banner = UIKit.new("Frame", {
	Name = "Banner", BackgroundColor3 = Color3.fromRGB(10, 70, 80), BackgroundTransparency = 0.08, BorderSizePixel = 0,
	AnchorPoint = Vector2.new(0.5, 0), Visible = false, Parent = hud,
})
UIKit.corner(banner, 0.3)
UIKit.gradient(banner, Color3.fromRGB(0, 150, 145), Color3.fromRGB(10, 70, 80))
UIKit.new("UIStroke", { Color = UIKit.Theme.gold, Thickness = UIKit.px(4), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = banner })
local bannerRow = UIKit.new("Frame", {
	Name = "Picto", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.05),
	Size = UDim2.fromScale(1, 0.72), Parent = banner,
})
local bannerRowLayout = UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = bannerRow,
})
local bannerDots = UIKit.new("Frame", {
	Name = "Dots", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.93),
	Size = UDim2.fromScale(1, 0.13), Parent = banner,
})
UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = bannerDots,
})
-- Le bandeau « respire » (gonfle / dégonfle doucement) pour attirer l'œil
local bannerScale = UIKit.new("UIScale", { Parent = banner })
TweenService:Create(bannerScale, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.06 }):Play()
local bannerMaxW, bannerH = 400, 0 -- largeur maxi et hauteur (calculées par layoutTop)
local bannerWords = {} -- mots du bandeau : leur taille suit la hauteur du bandeau

-- Largeur du bandeau ajustée aux pictogrammes (+ marges), plafonnée à bannerMaxW
local function fitBanner()
	local h = bannerH
	if h < 2 then
		return
	end
	for _, w in bannerWords do
		w.TextSize = math.floor(h * 0.72 * 0.62)
	end
	local contentW = bannerRowLayout.AbsoluteContentSize.X
	banner.Size = UDim2.fromOffset(math.clamp(contentW + h * 0.7, h * 2.2, bannerMaxW), h)
end
bannerRowLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitBanner)

-- Pictogrammes : { img = clé de Config.Icons } (icône 3D), { e = "➡️" } (emoji), { t = "GO DIG" }
-- (un ou deux mots), { zone = couleur } (carré de couleur : la zone au sol où aller)
local bannerKey
local function setBanner(picto, step, steps)
	local parts = {}
	for _, p in picto or {} do
		table.insert(parts, p.img or p.e or p.t or (p.zone and "zone") or "?")
	end
	local key = picto and (table.concat(parts, "|") .. "#" .. step) or nil
	banner.Visible = picto ~= nil
	if key == bannerKey then
		return
	end
	bannerKey = key
	for _, c in bannerRow:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for _, c in bannerDots:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	table.clear(bannerWords)
	if not picto then
		return
	end
	for i, p in picto do
		if p.img then
			UIKit.image({ Name = "Icon", Image = UIKit.icon(p.img) or "", Size = UDim2.fromScale(1.15, 1.15), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = i, Parent = bannerRow })
		elseif p.e then
			UIKit.label({ Name = "Emoji", Text = p.e, Size = UDim2.fromScale(0.85, 0.85), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = i, Parent = bannerRow })
		elseif p.zone then
			local z = UIKit.new("Frame", { Name = "Zone", BackgroundColor3 = p.zone, Size = UDim2.fromScale(0.95, 0.6), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = i, Parent = bannerRow })
			UIKit.corner(z, 0.25)
			UIKit.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = UIKit.px(3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = z })
		elseif p.t then
			local w = UIKit.new("TextLabel", {
				Name = "Word", BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = p.t, TextColor3 = p.color or Color3.new(1, 1, 1),
				AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), LayoutOrder = i, Parent = bannerRow,
			})
			UIKit.outlineText(w, UIKit.px(3.5), UIKit.Theme.outline)
			table.insert(bannerWords, w)
		end
	end
	-- Points d'avancement : faits = or, en cours = blanc et plus gros, à venir = sombres
	for i = 1, steps do
		local cur = i == step
		local d = UIKit.new("Frame", {
			Name = "Dot", BorderSizePixel = 0, Size = UDim2.fromScale(cur and 1.25 or 0.85, cur and 1.25 or 0.85), SizeConstraint = Enum.SizeConstraint.RelativeYY,
			BackgroundColor3 = cur and Color3.new(1, 1, 1) or (i < step and UIKit.Theme.gold or Color3.fromRGB(120, 200, 200)),
			BackgroundTransparency = (i > step) and 0.45 or 0, LayoutOrder = i, Parent = bannerDots,
		})
		UIKit.corner(d, 0.5)
		UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(2), Transparency = (i > step) and 0.5 or 0, Parent = d })
	end
	fitBanner()
end

-- Bord droit de la fenêtre de chat Roblox sur grand écran (0 si absente). Sur PC elle occupe le haut
-- gauche et avale les clics des boutons placés dessous ; sur téléphone elle reste repliée.
local TextChatService = game:GetService("TextChatService")
local function chatRightEdge()
	if UIKit.compact() then
		return 0
	end
	local ok, right = pcall(function()
		local cw = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		if not cw or not cw.Enabled then
			return 0
		end
		return cw.AbsolutePosition.X + cw.AbsoluteSize.X
	end)
	return ok and right or 0
end

-- Place la barre et le bandeau entre le chat, les bords et le bloc des monnaies, sur tous les écrans
local function layoutTop()
	local vp = gui.AbsoluteSize
	if vp.X < 10 then
		return
	end
	local compact = UIKit.compact()
	local hudW = vp.Y * 0.42 + vp.X * 0.015
	local barW = math.clamp(vp.X - 2 * hudW - 20, 240, vp.X * (compact and 0.42 or 0.34))
	local bannerW = math.clamp(vp.X - 2 * hudW - 20, 260, vp.X * 0.62)
	local center = vp.X / 2
	local chatRight = chatRightEdge()
	if chatRight > 0 and center - math.max(barW, bannerW) / 2 < chatRight + 12 then
		-- Décale vers la droite, dans l'espace libre entre le chat et les monnaies
		local spaceL, spaceR = chatRight + 12, vp.X - hudW - 12
		barW = math.clamp(spaceR - spaceL, 200, barW)
		bannerW = barW
		center = spaceL + barW / 2
	end
	local barH = vp.Y * (compact and 0.13 or 0.085)
	topBar.Size = UDim2.fromOffset(barW, barH)
	topBar.Position = UDim2.new(0, center, 0, 2)
	-- Bandeau plus bas que la barre (dans le champ de vision, au-dessus du personnage), largeur = son texte
	bannerH = vp.Y * (compact and 0.14 or 0.1)
	bannerMaxW = bannerW
	banner.Size = UDim2.fromOffset(bannerW, bannerH)
	banner.Position = UDim2.new(0, center, 0, 2 + barH + vp.Y * (compact and 0.1 or 0.13))
	fitBanner()
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutTop)
layoutTop()
task.delay(2, layoutTop) -- la fenêtre de chat se met en place après le HUD

-- MENUS DU JEU (grosses icônes à droite, sous les monnaies, au-dessus du bouton Saut mobile) ---
local side = UIKit.new("Frame", {
	Name = "Menus", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(0.985, 0.335),
	Size = UDim2.fromScale(0.42, 0.34), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.new("UIGridLayout", {
	-- 2 par ligne : Research + Index en haut, My Collection + Prestige dessous
	CellSize = UDim2.fromScale(0.31, 0.47), CellPadding = UDim2.fromScale(0.035, 0.06), StartCorner = Enum.StartCorner.TopRight, FillDirectionMaxCells = 2,
	HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Parent = side,
})

-- Tuile de menu « jouet » : carré coloré, icône centrée dans la tuile, libellé à contour dessous
local function iconButton(emoji, text, parent, color, props)
	local b = UIKit.chunky({ Name = text, Color = color, Round = 0.22, StrokePx = 3.5, Size = props.Size, LayoutOrder = props.LayoutOrder, Parent = parent })
	UIKit.label({ Name = "Icon", Text = emoji, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.74, 0.62), ZIndex = 2, Parent = b })
	UIKit.text({ Text = text, Outline = true, OutlinePx = 2.5, Max = 22, Position = UDim2.fromScale(0.04, 0.62), Size = UDim2.fromScale(0.92, 0.34), ZIndex = 2, Parent = b })
	return b
end

local function sideButton(emoji, text, order, color)
	local b = iconButton(emoji, text, side, color, { LayoutOrder = order })
	local badge = UIKit.badge(b)
	badge.Size = UDim2.fromScale(0.36, 0.36)
	badge.Position = UDim2.fromScale(0.92, 0.04)
	return b, badge
end

-- Flanc droit : Research, Index, Prestige et My Collection (la carte s'ouvre au moment de creuser, le
-- panneau du musée depuis l'entrée de son musée)
local researchBtn, researchBadge = sideButton("🔬", "Research", 1, UIKit.Vivid.purple)
local indexBtn, indexBadge = sideButton("📖", "INDEX", 2, UIKit.Vivid.blue)
local collectionBtn = sideButton("🏛️", "My Collection", 3, UIKit.Vivid.green)
local prestigeBtn, prestigeBadge = sideButton("🔄", "Prestige", 4, UIKit.Vivid.orange)

-- BOUTIQUE + DAYPASS (récompenses quotidiennes) : juste au-dessus de l'argent, côte à côte -----------
local shopRow = UIKit.new("Frame", { Name = "ShopRow", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.27), LayoutOrder = 1, Parent = stats })
UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
	Padding = UDim.new(0.02, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = shopRow,
})
local storeBtn = iconButton("🛒", "Store", shopRow, UIKit.Vivid.gold, { LayoutOrder = 1, Size = UDim2.fromScale(0.21, 1) })
local dailyBtn = iconButton("🎁", "DAYPASS", shopRow, UIKit.Vivid.gold, { LayoutOrder = 2, Size = UDim2.fromScale(0.21, 1) })
local dailyBadge = UIKit.badge(dailyBtn)
dailyBadge.Text = "1" -- une récompense à prendre
dailyBadge.TextColor3 = Color3.new(1, 1, 1)
dailyBadge.Size = UDim2.fromScale(0.36, 0.36)
dailyBadge.Position = UDim2.fromScale(0.92, 0.04)

-- BOUTON CREUSER ----------------------------------------------------------
local digBtn = UIKit.chunky({
	Name = "Dig", Color = R.dig, AnchorPoint = Vector2.new(0.5, 1), Round = 0.35, StrokePx = 4,
	Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromScale(0.78, 0.14), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.label({ Text = "⛏️", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.04, 0.5), Size = UDim2.fromScale(0.85, 0.85), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 3, Parent = digBtn })
-- ⛏️ DIG + coffre : on montre ce qu'on va trouver plutôt que de l'écrire
UIKit.text({ Text = "DIG!", Outline = true, OutlinePx = 4, Max = 60, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.72), Parent = digBtn })
UIKit.image({ Image = UIKit.icon("hud_box") or "", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.97, 0.5), Size = UDim2.fromScale(1.05, 1.05), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 3, Parent = digBtn })
-- Petit bouton carte collé à droite du DIG : changer de monde ou en débloquer un (DIG relance le dernier monde)
local mapBtn = UIKit.chunky({
	Name = "DigMap", Color = R.go, AnchorPoint = Vector2.new(0, 0.5), Round = 0.3, StrokePx = 3,
	Position = UDim2.new(1, 10, 0.5, 0), Size = UDim2.fromScale(0.8, 0.8), SizeConstraint = Enum.SizeConstraint.RelativeYY, Visible = false, Parent = digBtn,
})
UIKit.label({ Text = "🗺️", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), ZIndex = 3, Parent = mapBtn })
UIKit.minTouch(mapBtn)

-- Vrai quand le personnage est dans le grand bac de fouille au centre de la place
local function inDigZone()
	local map = workspace:FindFirstChild("Map")
	local site = map and map:FindFirstChild("DigSite")
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not site or not hrp then
		return false
	end
	local d = hrp.Position - site.Position
	return Vector2.new(d.X, d.Z).Magnitude <= (site:GetAttribute("Radius") or 0) and math.abs(d.Y) < 30
end

-- TOASTS ----------------------------------------------------------------------
local toastHolder = UIKit.new("Frame", {
	BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.24),
	Size = UDim2.fromScale(0.62, 0.3), ZIndex = 90, Parent = gui,
})
UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0.02, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = toastHolder,
})
local toastCount = 0
function C.toast(text, kind)
	if type(text) ~= "string" then
		return
	end
	toastCount += 1
	local color = kind == "error" and UIKit.Role.danger or (kind == "big" and UIKit.Role.special or UIKit.Role.go)
	local t = UIKit.text({
		Text = text, Outline = true, Max = 26, Size = UDim2.fromScale(1, 0.19), BackgroundTransparency = 0.2,
		BackgroundColor3 = Color3.fromRGB(10, 60, 70), LayoutOrder = toastCount, Parent = toastHolder,
	})
	UIKit.corner(t, 0.3)
	UIKit.stroke(t, color, UIKit.px(3.5))
	UIKit.new("UIPadding", { PaddingTop = UDim.new(0.14, 0), PaddingBottom = UDim.new(0.14, 0), PaddingLeft = UDim.new(0.03, 0), PaddingRight = UDim.new(0.03, 0), Parent = t })
	UIKit.popIn(t, 0.7)
	if kind == "big" then
		UIKit.sound("reward", 1.5, 0.4)
	end
	local list = {}
	for _, c in toastHolder:GetChildren() do
		if c:IsA("TextLabel") then
			table.insert(list, c)
		end
	end
	if #list > 4 then
		table.sort(list, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		list[1]:Destroy()
	end
	task.delay(kind == "big" and 4 or 2.6, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.3), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
			task.wait(0.3)
			t:Destroy()
		end
	end)
end
Remotes.Notify.OnClientEvent:Connect(C.toast)

-- GROS MESSAGE (fin de fouille…) : apparaît en grand au centre sans bloquer le jeu, puis va se ranger
-- sous la barre de téléportation et s'efface. Pas de fenêtre à fermer (retour de l'auteur, 2026-11-30).
local bigMsg
function C.bigMessage(title, sub, color)
	if bigMsg then
		bigMsg:Destroy()
	end
	local vp = gui.AbsoluteSize
	local w, h = math.min(vp.X * 0.9, vp.Y * 1.5), vp.Y * 0.2
	local g = UIKit.new("CanvasGroup", {
		Name = "BigMessage", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(w, h), ZIndex = 80, Parent = gui,
	})
	bigMsg = g
	UIKit.text({
		Text = title, Outline = true, OutlinePx = 5, Max = 90, TextColor3 = color or UIKit.Theme.gold,
		Size = UDim2.fromScale(1, sub and 0.66 or 1), Parent = g,
	})
	if sub then
		UIKit.text({ Text = sub, Outline = true, OutlinePx = 3.5, Max = 40, Position = UDim2.fromScale(0, 0.66), Size = UDim2.fromScale(1, 0.34), Parent = g })
	end
	UIKit.popIn(g, 0.35)
	UIKit.sound("reward", 1, 0.5)
	task.delay(1.5, function()
		if bigMsg ~= g then
			return
		end
		-- Sous la barre (et sous le bandeau du tutoriel s'il est affiché)
		local below = topBar.AbsolutePosition.Y + topBar.AbsoluteSize.Y
		if banner.Visible then
			below = banner.AbsolutePosition.Y + banner.AbsoluteSize.Y
		end
		local x = topBar.AbsolutePosition.X + topBar.AbsoluteSize.X / 2
		local tw = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		TweenService:Create(g, tw, { Position = UDim2.fromOffset(x, below + 8 + h * 0.25), Size = UDim2.fromOffset(w * 0.5, h * 0.5) }):Play()
		task.wait(5)
		if bigMsg == g then
			TweenService:Create(g, TweenInfo.new(0.6), { GroupTransparency = 1 }):Play()
			task.wait(0.6)
			g:Destroy()
			bigMsg = nil
		end
	end)
end

-- AIDES -------------------------------------------------------------------------
local function myPlot()
	local st = C.state
	if not st or st.plotIndex == 0 then
		return nil
	end
	return workspace.Plots:FindFirstChild("Plot" .. st.plotIndex)
end
C.myPlot = myPlot

function C.nodeLevel(st, id)
	local l = st.nodes[id]
	return type(l) == "number" and l or 0
end

-- Vrai si la compétence peut monter d'un niveau (pas au max, compétences requises acquises)
function C.nodeAvailable(st, n)
	if C.nodeLevel(st, n.id) >= n.max then
		return false
	end
	for _, r in n.requires do
		if C.nodeLevel(st, r) < 1 then
			return false
		end
	end
	return true
end

function C.nodeCost(st, n)
	return Config.NodeCost(n, C.nodeLevel(st, n.id))
end

function C.affordableNode(st)
	for _, n in Config.Nodes do
		if C.nodeAvailable(st, n) and (st[n.currency] or 0) >= C.nodeCost(st, n) then
			return n
		end
	end
	return nil
end

-- Prochain monde qu'on peut débloquer tout de suite (assez d'argent, renaissance faite si besoin), ou nil
function C.unlockableRegion(st)
	for i, r in Config.Regions do
		local owned = table.find(st.regions, i) ~= nil
		if not owned and table.find(st.regions, i - 1) ~= nil then
			local gated = r.minPrestige and (st.prestige or 0) < r.minPrestige
			if not gated and st.money >= (r.unlockCost or math.huge) then
				return i
			end
		end
	end
	return nil
end

-- Objet trouvé mais pas encore regardé dans l'Index (C.seenLocal : regardé, le serveur n'a pas encore répondu)
C.seenLocal = {}
function C.isUnseen(id)
	local st = C.state
	return st ~= nil and st.artifacts[id] ~= nil and not (st.seen and st.seen[id]) and not C.seenLocal[id]
end
function C.markSeen(id)
	if C.seenLocal[id] then
		return
	end
	C.seenLocal[id] = true
	Remotes.MarkSeen:FireServer(id)
	if C.state then
		C.refresh()
	end
end

function C.totalBoxes(st)
	local t = 0
	for _, c in st.boxes do
		t += c
	end
	return t
end

-- Un seul signal fort à la fois
local function nextAction(st)
	local t = st.tutorial
	if t == 0 then
		return "dig"
	elseif t == 1 then
		return "box"
	elseif t == 2 then
		return "deposit"
	elseif t == 3 then
		return "inventory"
	elseif t == 4 then
		return "research"
	elseif t == 5 then
		return "shop"
	elseif t == 6 then
		return "dig"
	end
	if #st.inventory > 0 then
		return "inventory"
	end
	if (st.depositsReady or 0) > 0 then
		return "deposit"
	end
	if C.totalBoxes(st) > 0 and st.deposits < (st.depositMax or Config.Deposit.max) then
		return "box"
	end
	local drill1 = st.drills and st.drills["1"]
	if not drill1 and st.money >= (Config.DrillCost(1, 0) or math.huge) then
		return "drill" -- (le DAYPASS du 1er jour donne juste de quoi la payer)
	end
	if C.affordableNode(st) then
		return "research"
	end
	return "dig" -- (une nouvelle région se débloque dans la carte qui s'ouvre au moment de creuser)
end

-- Flèche lumineuse au sol (onboarding)
-- icon : ce qui attend là-bas, au-dessus de la flèche (même pictogramme que le bandeau) :
-- { img = clé de Config.Icons } ou { e = emoji }
local guide = {}
local function setGuide(target, icon)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local iconKey = icon and (icon.img or icon.e) or nil
	if guide.target == target and guide.hrp == hrp and guide.icon == iconKey and (target == nil or (guide.beam and guide.beam.Parent)) then
		return
	end
	for _, o in { guide.beam, guide.a0, guide.a1, guide.arrow } do
		if o then
			o:Destroy()
		end
	end
	guide = { target = target, hrp = hrp, icon = iconKey }
	if not target or not hrp then
		return
	end
	-- Tracé à mi-corps (retour de l'auteur 2026-12-01 : au ras du sol, il se confondait avec lui), bleu clair
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0, 0)
	a0.Parent = hrp
	local a1 = Instance.new("Attachment")
	a1.Parent = target
	-- Au-dessus du DESSUS de la cible, à hauteur de taille
	local up = target.CFrame:VectorToObjectSpace(Vector3.yAxis)
	local half = (math.abs(up.X) * target.Size.X + math.abs(up.Y) * target.Size.Y + math.abs(up.Z) * target.Size.Z) / 2
	a1.WorldPosition = target.Position + Vector3.new(0, half + 2.6, 0)
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(Color3.fromRGB(70, 195, 255))
	beam.Width0 = 1
	beam.Width1 = 1
	beam.FaceCamera = true
	beam.LightEmission = 0.25 -- (à 1, il tirait sur le blanc au-dessus du sable)
	beam.Transparency = NumberSequence.new(0.15)
	beam.Parent = hrp
	-- Au-dessus de la cible : l'icône de ce qui attend là-bas, puis la flèche qui pointe dessus
	local arrow = Instance.new("BillboardGui")
	arrow.Size = UDim2.new(icon and 5.5 or 4, 0, icon and 9.5 or 4, 0)
	arrow.StudsOffset = Vector3.new(0, icon and 8 or 6, 0)
	arrow.AlwaysOnTop = true
	arrow.LightInfluence = 0
	arrow.Parent = target
	if icon then
		local box = UIKit.new("Frame", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.58), Parent = arrow })
		if icon.img then
			UIKit.image({ Image = UIKit.icon(icon.img) or "", Size = UDim2.fromScale(1, 1), Parent = box })
		else
			UIKit.label({ Text = icon.e, Size = UDim2.fromScale(1, 1), Parent = box })
		end
		UIKit.label({ Text = "⬇️", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(0.75, 0.42), Parent = arrow })
	else
		UIKit.label({ Text = "⬇️", Size = UDim2.fromScale(1, 1), Parent = arrow })
	end
	local base = arrow.StudsOffset
	TweenService:Create(arrow, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { StudsOffset = base + Vector3.new(0, 2, 0) }):Play()
	guide = { target = target, hrp = hrp, icon = iconKey, beam = beam, a0 = a0, a1 = a1, arrow = arrow }
end


-- RAFRAÎCHISSEMENT -------------------------------------------------------------
-- Tutoriel = la boucle du jeu : creuser une box → la poser derrière le musée → l'ouvrir → poser
-- l'objet trouvé → acheter une compétence → retourner au centre, stand Upgrades → re-creuser.
-- (Config.TutorialDone = terminé.)
-- Chaque étape = un texte court + l'icône de ce qu'on manipule (mêmes icônes que dans le monde et
-- sur les boutons : coffre = trésor, caisse de la barre, 🔬 Research, ⬆️ Upgrades).
local CHEST = "hud_box"
-- La caisse que le joueur a vraiment en main (même image que sa barre d'objets)
local function crateIcon(st)
	for key, n in st.boxes do -- clés "type:monde"
		local kind = string.match(tostring(key), "^(%w+)")
		if n > 0 and kind and UIKit.icon("box_" .. kind) then
			return "box_" .. kind
		end
	end
	return "box_Basic"
end
-- Textes des étapes choisis par l'auteur (2026-12-01), chacun suivi de son icône :
-- Go Find Treasure → Open the Crate (la poser puis l'ouvrir) → Place the Treasure → Do Research →
-- Buy an Upgrade → Go Find Treasure
local function tutorialPicto(st)
	local t = st.tutorial
	if t == 0 or t == 6 then
		return { { t = "Go Find Treasure" }, { img = CHEST } }
	elseif t == 1 or t == 2 then
		return { { t = "Open the Crate" }, { img = t == 1 and crateIcon(st) or "box_Basic" } }
	elseif t == 3 then
		local id = st.inventory[1]
		return { { t = "Place the Treasure" }, (id and UIKit.icon(id)) and { img = id } or { img = "hud_museum" } }
	elseif t == 4 then
		return { { t = "Do Research" }, { e = "🔬" } }
	elseif t == 5 then
		return { { t = "Buy an Upgrade" }, { e = "⬆️" } }
	end
	return nil
end
local TUTORIAL_STEPS = Config.TutorialDone

-- NOUVEAU BOUTON (retour de l'auteur 2026-12-01) : il apparaît en grand au milieu de l'écran puis file à sa
-- place, l'un après l'autre s'il y en a plusieurs (fin du tutoriel : DAYPASS, puis Store, puis la carte).
-- Les boutons déjà là au chargement de la partie ne sont pas rejoués.
local revealed = {} -- [bouton] = déjà montré
local revealQueue = {}
local revealRunning = false
local hudReady = false

local function playReveal(btn, hold)
	local sc = UIKit.getScale(btn)
	task.wait() -- (la grille place le bouton)
	-- le vrai bouton attend à 1 % de sa taille ; UIScale garde le point d'ancrage fixe
	local tiny = math.max(sc.Scale, 0.001)
	local size = btn.AbsoluteSize / tiny
	local anchor = btn.AbsolutePosition + btn.AnchorPoint * btn.AbsoluteSize
	local target = anchor + (Vector2.new(0.5, 0.5) - btn.AnchorPoint) * size
	local ghost = btn:Clone()
	ghost:SetAttribute("Revealing", nil)
	local gs = UIKit.getScale(ghost)
	gs.Scale = 0.2
	ghost.AnchorPoint = Vector2.new(0.5, 0.5)
	ghost.Size = UDim2.fromOffset(size.X, size.Y)
	ghost.Position = UDim2.fromScale(0.5, 0.45)
	ghost.ZIndex = 60
	ghost.Parent = gui
	-- le texte grandit avec le bouton (sa taille maximale suit l'échelle)
	local caps = {}
	for _, c in ghost:GetDescendants() do
		if c:IsA("UITextSizeConstraint") then
			caps[c] = c.MaxTextSize
			c.MaxTextSize = math.floor(c.MaxTextSize * 2.3)
		end
	end
	UIKit.sound("reward", 1.15, 0.6)
	TweenService:Create(gs, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 2.3 }):Play()
	task.wait(0.45 + hold)
	local fly = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(ghost, fly, { Position = UDim2.fromOffset(target.X, target.Y) }):Play()
	TweenService:Create(gs, fly, { Scale = 1 }):Play()
	for c, max in caps do
		TweenService:Create(c, fly, { MaxTextSize = max }):Play()
	end
	task.wait(0.55)
	ghost:Destroy()
	btn:SetAttribute("Revealing", nil)
	UIKit.jump(btn)
	task.delay(0.4, C.refresh) -- (s'il a une pastille, il se met à battre)
end

local function runReveals()
	if revealRunning then
		return
	end
	revealRunning = true
	task.spawn(function()
		local waited, shown = false, 0
		while #revealQueue > 0 do
			if hud.Visible and not C.busy then
				if not waited then
					task.wait(0.8) -- laisse passer le message de fin de fouille
					waited = true
				end
				local btn = table.remove(revealQueue, 1)
				if btn.Visible then
					playReveal(btn, shown == 0 and 0.7 or 0.3) -- le premier reste un peu plus, la suite en cascade
					shown += 1
				else
					btn:SetAttribute("Revealing", nil)
					UIKit.getScale(btn).Scale = 1
				end
			else
				waited = false
				task.wait(0.25)
			end
		end
		revealRunning = false
	end)
end

-- Montre / cache un bouton du HUD ; sa toute première apparition passe par l'animation
local function showButton(btn, on)
	btn.Visible = on
	if on and not revealed[btn] then
		revealed[btn] = true
		if hudReady then
			UIKit.pulse(btn, false)
			btn:SetAttribute("Revealing", true) -- (UIKit.pulse ne le fait pas battre pendant ce temps)
			UIKit.getScale(btn).Scale = 0.01
			table.insert(revealQueue, btn)
			runReveals()
		end
	end
end

local boostEnd = 0
local lastIncome = 0

-- « +$12.5/s », orange avec 2x et compte à rebours pendant un boost
local function updateIncome()
	local left = boostEnd - os.clock()
	local boosted = left > 0
	incomeLabel.TextColor3 = boosted and UIKit.Theme.luck or UIKit.Theme.money
	local txt = "+$" .. Config.Format(lastIncome) .. "/s"
	if boosted then
		txt ..= ("  ⚡%dx %ds"):format(Config.Museum.boostMult, math.ceil(left))
	end
	incomeLabel.Text = txt
end

local function refreshHud(st)
	local t = st.tutorial
	rollMoney(st.money)
	local vpm = st.visitorsPerMin or 0
	visitorLabel.Text = (vpm >= 10 and Config.Format(math.floor(vpm)) or ("%.1f"):format(vpm):gsub("%.0$", "")) .. "/min"
	researchLabel.Text = tostring(st.research)
	permitLabel.Text = tostring(st.permits)
	moneyPill.Visible = t >= 3
	researchPill.Visible = t >= 3
	permitPill.Visible = st.permits > 0 or st.effects.workers
	boostEnd = os.clock() + (st.boostLeft or 0)
	incomePill.Visible = t >= 4
	lastIncome = st.income
	updateIncome()

	showButton(researchBtn, t >= 4)
	showButton(indexBtn, t >= 4)
	showButton(collectionBtn, t >= 4)
	showButton(prestigeBtn, t >= 4)
	showButton(dailyBtn, t >= TUTORIAL_STEPS)
	showButton(storeBtn, t >= TUTORIAL_STEPS)
	local dailyReady = st.daily ~= nil and st.daily.ready == true
	dailyBadge.Visible = dailyReady
	topBar.Visible = t >= 1

	researchBadge.Visible = C.affordableNode(st) ~= nil
	researchBadge.Text = "!"
	prestigeBadge.Visible = st.canPrestige == true
	prestigeBadge.Text = "!"
	-- Index : nombre d'objets trouvés pas encore regardés dans l'Index
	local unseen = 0
	for id in st.artifacts do
		if C.isUnseen(id) then
			unseen += 1
		end
	end
	indexBadge.Visible = unseen > 0
	indexBadge.Text = tostring(unseen)

	setBanner(tutorialPicto(st), t + 1, TUTORIAL_STEPS)

	-- Un seul « Dig » à la fois : le gros bouton n'apparaît que dans le bac de fouille ; ailleurs, le
	-- « Dig » de la barre y emmène. Au tout début, on apparaît devant le bac avec le tracé jaune.
	-- Pendant les étapes 1 à 5 du tutoriel, il reste caché : la consigne emmène ailleurs (un seul signal).
	-- Caché aussi quand on tient un objet ou une box : les boutons Place / Cancel prennent sa place.
	local canDig = C.inDig == true and (t == 0 or t >= 6) and not Build.active()
	digBtn.Visible = canDig
	showButton(mapBtn, t >= TUTORIAL_STEPS)
	hudReady = true
	UIKit.recolor(teleportButtons.dig, C.inDig and R.off or R.dig)

	local act = nextAction(st)
	C.nextAction = act
	UIKit.pulse(digBtn, act == "dig" and canDig)
	-- Un bouton qui a quelque chose à prendre ou à faire (pastille) bat (retour de l'auteur 2026-12-01)
	UIKit.pulse(researchBtn, act == "research" or researchBadge.Visible)
	UIKit.pulse(dailyBtn, dailyReady)
	UIKit.pulse(indexBtn, indexBadge.Visible)
	UIKit.pulse(prestigeBtn, prestigeBadge.Visible)

	-- Tracé au sol vers l'endroit où aller ensuite (tutoriel, puis après chaque fouille) : box à
	-- poser → dépôt derrière le musée ; box prête → la box ; objet en main → la salle du musée ;
	-- tutoriel 5 → le stand Upgrades (au centre, à côté du bac) ; 6 → le bac
	local plot = myPlot()
	local back = plot and plot:FindFirstChild("Backroom")
	local map = workspace:FindFirstChild("Map")
	local digSite = map and map:FindFirstChild("DigSite")
	-- Loin du centre pour aller au stand : « Find Treasure » (qui ramène au bac, à côté) clignote
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local farFromCenter = hrp ~= nil and (digSite == nil or (digSite.Position - hrp.Position).Magnitude > 90)
	UIKit.pulse(teleportButtons.dig, (act == "dig" and not canDig) or (act == "shop" and farFromCenter))
	if C.busy then
		setGuide(nil) -- (roue d'une caisse : l'objet n'est pas encore montré, la consigne de le poser attend)
	elseif t == 0 or t == 6 then
		setGuide(not C.inDig and digSite or nil) -- (le panneau du bac montre déjà « ⛏️ DIG » + coffre)
	elseif t == 5 then
		local stall = map and map:FindFirstChild("Stalls") and map.Stalls:FindFirstChild("Upgrades")
		local zone = stall and stall:FindFirstChild("ShopZone")
		setGuide(zone and zone.PrimaryPart or (stall and stall:FindFirstChild("Counter")) or digSite, { e = "⬆️" })
	elseif plot and (act == "box" or (t == 1)) then
		setGuide(back and back:FindFirstChild("BoxDeposit"), { img = crateIcon(st) })
	elseif plot and (act == "deposit" or t == 2) then
		local target, ready
		local deps = back and back:FindFirstChild("Deposits")
		for _, m in deps and deps:GetChildren() or {} do
			if m:IsA("Model") and m.PrimaryPart and (target == nil or m:GetAttribute("Ready")) then
				target = m.PrimaryPart
				ready = m:GetAttribute("Ready") == true
			end
		end
		setGuide(target or (back and back:FindFirstChild("BoxDeposit")), ready and { e = "👆" } or nil)
	elseif plot and (act == "inventory" or t == 3) then
		local id = st.inventory[1]
		setGuide(plot:FindFirstChild("Floor"), (id and UIKit.icon(id)) and { img = id } or { img = "hud_museum" })
	elseif plot and act == "drill" then
		local slots = back and back:FindFirstChild("DrillSlots")
		local d1 = slots and slots:FindFirstChild("D1")
		local rig = d1 and d1:FindFirstChild("Rig")
		setGuide(rig and rig:FindFirstChild("Sign") or d1, { e = "⚙️" })
	else
		setGuide(nil)
	end
	-- Panneau du musée (ouvriers, nouvel étage) : à l'entrée de SON musée, plus de bouton à l'écran
	local like = plot and plot:FindFirstChild("LikePart")
	if like and not like:FindFirstChild("ManagePrompt") and t >= TUTORIAL_STEPS then
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "ManagePrompt"
		pr.ActionText = "Manage museum"
		pr.ObjectText = "🏛️ My Museum"
		pr.HoldDuration = 0
		pr.MaxActivationDistance = 12
		pr.RequiresLineOfSight = false
		pr.KeyboardKeyCode = Enum.KeyCode.E
		pr.UIOffset = Vector2.new(0, 60)
		pr.Parent = like
	end
	-- Loin de son musée avec quelque chose à y faire : le bouton « My Museum » clignote
	C.needMuseum = plot ~= nil and (act == "box" or act == "deposit" or act == "inventory")
end

-- Build prévient quand on prend ou lâche une case (le gros DIG se cache pendant la pose)
function C.onBuildChanged()
	if C.state then
		refreshHud(C.state)
	end
end

function C.refresh()
	local st = C.state
	if not st then
		return
	end
	refreshHud(st)
	Build.refresh()
	Panels.refresh(C)
end

Remotes.State.OnClientEvent:Connect(function(st)
	local first = C.state == nil
	if not first and type(st.money) == "number" and st.money > C.state.money then
		feedMoney(st.money - C.state.money)
	end
	C.state = st
	-- Vu en local : on l'oublie quand le serveur l'a confirmé ou que l'objet n'est plus à nous (prestige)
	for id in C.seenLocal do
		if (st.seen and st.seen[id]) or not st.artifacts[id] then
			C.seenLocal[id] = nil
		end
	end
	if first then
		moneyValue.Value = st.money
		moneyLabel.Text = "$" .. Config.Format(st.money)
		hud.Visible = not C.busy
		if st.tutorial == 0 then
			-- Nouveau joueur posé devant le bac : la caméra se place derrière lui, le bac droit devant
			task.spawn(function()
				local site = workspace:WaitForChild("Map"):WaitForChild("DigSite", 5)
				local hrp
				for _ = 1, 40 do -- attend que le serveur ait posé le personnage devant le bac
					hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
					if hrp and site and (hrp.Position - site.Position).Magnitude < 60 then
						break
					end
					task.wait(0.1)
				end
				task.wait(0.2)
				if hrp then
					local cam = workspace.CurrentCamera
					cam.CFrame = CFrame.lookAt((hrp.CFrame * CFrame.new(0, 7, 16)).Position, hrp.Position + hrp.CFrame.LookVector * 20)
				end
			end)
		end
	end
	C.refresh()
end)

task.spawn(function()
	while true do
		task.wait(0.25)
		updateIncome()
		-- Tracé : caché quand on est déjà tout près ; « My Museum » clignote quand on en est loin
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local plot = myPlot()
		if guide.beam and hrp and guide.target then
			local near = (guide.target.Position - hrp.Position).Magnitude < (guide.target.Name == "Floor" and 40 or 16)
			guide.beam.Enabled = not near
		end
		-- (le musée peut ne pas être chargé : le jeu charge la carte par morceaux)
		local floorPart = plot and plot:FindFirstChild("Floor")
		local far = hrp ~= nil and (floorPart == nil or (floorPart.Position - hrp.Position).Magnitude > 110)
		UIKit.pulse(teleportButtons.museum, C.needMuseum == true and far == true)
		local here = inDigZone()
		-- Panneau « ⛏️ DIG » du bac : inutile (et énorme, vu de près) quand on est déjà dedans
		local map = workspace:FindFirstChild("Map")
		local site = map and map:FindFirstChild("DigSite")
		local sign = site and site:FindFirstChild("DigSign")
		if sign then
			sign.Enabled = not here
		end
		if here ~= C.inDig then
			C.inDig = here
			if C.state then
				refreshHud(C.state)
			end
		end
	end
end)

-- Stands : entrer dans l'anneau au sol ouvre le menu du stand, en sortir le ferme. Fermé à la main
-- (croix), il ne se rouvre qu'en ressortant puis en revenant. Petite marge à la sortie : pas de
-- clignotement au bord. (La carte arrive par morceaux : un stand pas encore chargé est ignoré.)
local shopZone = { stall = nil, panel = nil }
-- Le vendeur salue (animation fournie par Roblox, jouée chez nous seulement)
local WAVE_ANIM = Instance.new("Animation")
WAVE_ANIM.AnimationId = "rbxassetid://507770239"
local waveTracks = setmetatable({}, { __mode = "k" }) -- une piste par vendeur, chargée une fois
local function keeperWave(stall)
	local keeper = stall:FindFirstChild("Keeper")
	local hum = keeper and keeper:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		pcall(function()
			waveTracks[animator] = waveTracks[animator] or animator:LoadAnimation(WAVE_ANIM)
			waveTracks[animator]:Play(0.15)
		end)
	end
end
task.spawn(function()
	while true do
		task.wait(0.1)
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local map = workspace:FindFirstChild("Map")
		local stalls = map and map:FindFirstChild("Stalls")
		local inside
		for _, stall in stalls and hrp and stalls:GetChildren() or {} do
			local zone = stall:FindFirstChild("ShopZone")
			local disc = zone and zone:FindFirstChild("Disc")
			if disc then
				local d = hrp.Position - disc.Position
				local r = (zone:GetAttribute("Radius") or 0) + (shopZone.stall == stall and 1.5 or 0)
				if Vector2.new(d.X, d.Z).Magnitude <= r and math.abs(d.Y) < 10 then
					inside = stall
					break
				end
			end
		end
		if inside ~= shopZone.stall then
			if shopZone.panel and Panels.current() == shopZone.panel then
				Panels.close()
			end
			shopZone.stall, shopZone.panel = inside, nil
			if inside then
				keeperWave(inside)
			end
			if inside and C.state and not C.busy and not Build.active() then
				local panel = inside.ShopZone:GetAttribute("Panel")
				Panels.open(C, panel, true)
				if Panels.current() == panel then
					shopZone.panel = panel
					UIKit.sound("open", 1.1, 0.4)
				end
			end
		end
	end
end)

-- ACTIONS -----------------------------------------------------------------------
-- DIG : après le tutoriel, on choisit d'abord où creuser sur la carte (seul endroit où elle s'ouvre,
-- décision de l'auteur 2026-11-30) ; « Dig here » relance C.startDig(true)
function C.startDig(fromMap)
	fromMap = fromMap == true
	if C.busy or not C.state then
		return
	end
	-- DIG relance le dernier monde ; la carte ne s'ouvre d'elle-même que si un nouveau monde est payable
	-- (c'est là qu'on le débloque). Sinon elle s'ouvre par le petit bouton 🗺️.
	if not fromMap and C.state.tutorial >= TUTORIAL_STEPS and C.unlockableRegion(C.state) then
		Build.deselect()
		Panels.open(C, "map")
		return
	end
	C.busy = true
	Panels.close()
	Build.deselect()
	local info, msg = Remotes.StartDig:InvokeServer()
	if not info then
		C.busy = false
		if msg then
			C.toast(msg, "error")
		end
		return
	end
	hud.Visible = false
	local ok, result = pcall(DigUI.run, C, info)
	if not ok then
		warn("[DigUI] " .. tostring(result))
	end
	DigUI.restoreChat()
	C.busy = false
	hud.Visible = true
	C.refresh()
	if ok and type(result) == "table" then
		local boxes, found = #(result.boxes or {}), result.artifacts or {}
		if boxes > 0 then
			C.bigMessage(boxes == 1 and "📦 +1 CRATE!" or ("📦 +%d CRATES!"):format(boxes), "Follow the arrow: drop it behind your museum!")
		elseif #found > 0 then
			local def = Config.ArtifactsById[found[1].id]
			C.bigMessage(("%s %s!"):format(def and def.emoji or "✨", def and def.name or "New item"), "Follow the arrow: place it in your museum!")
		else
			C.bigMessage("No whole crate...", "Uncover a crate to get it!", Color3.fromRGB(255, 170, 120))
		end
	end
end

-- Box déposée à l'arrière : si le minuteur est fini, le serveur tire l'objet, puis roue + carte
function C.openDeposit(model)
	if C.busy or not model then
		return
	end
	local st = C.state
	if not st or model:GetAttribute("PlotIndex") ~= st.plotIndex then
		C.toast("This crate belongs to another player")
		return
	end
	if Build.active() then
		return
	end
	C.busy = true
	local res, msg = Remotes.OpenDeposit:InvokeServer(model:GetAttribute("Uid"))
	if not res then
		C.busy = false
		C.toast(msg or "You can't open this crate", "error")
		return
	end
	Panels.close()
	hud.Visible = false
	local ok, err = pcall(function()
		BoxUI.roulette(C, res)
		BoxUI.showCard(C, res, false)
	end)
	if not ok then
		warn("[BoxUI] " .. tostring(err))
	end
	C.busy = false
	hud.Visible = true
	C.refresh()
end

function C.onVisitorClicked(model)
	if not model or not model:GetAttribute("Wish") or C.busy then
		return
	end
	local ok, amount = Remotes.ServeVisitor:InvokeServer(model)
	if ok then
		UIKit.sound("reward", 1.3, 0.6)
		C.toast(("😍 Happy visitor! +$%s and 2x money for %ds"):format(Config.Format(amount), Config.Museum.boostTime), "big")
	elseif type(amount) == "string" then
		C.toast(amount)
	end
end

digBtn.Activated:Connect(function()
	C.startDig()
end)
mapBtn.Activated:Connect(function()
	if C.busy then
		return
	end
	Build.deselect()
	Panels.open(C, "map")
end)
researchBtn.Activated:Connect(function()
	Panels.open(C, "research")
end)
indexBtn.Activated:Connect(function()
	Panels.open(C, "index")
end)
prestigeBtn.Activated:Connect(function()
	Panels.open(C, "prestige")
end)
collectionBtn.Activated:Connect(function()
	Panels.open(C, "collection")
end)
storeBtn.Activated:Connect(function()
	Panels.open(C, "store")
end)
dailyBtn.Activated:Connect(function()
	Panels.open(C, "daily")
end)

-- Barre de téléportation : le serveur vérifie et déplace le personnage
function C.teleport(where)
	if C.busy then
		return
	end
	local remote = Remotes:FindFirstChild("Teleport")
	if not remote then
		return
	end
	local ok, msg = remote:InvokeServer(where)
	if ok then
		UIKit.sound("open", 1.2, 0.4)
	elseif msg then
		C.toast(msg, "error")
	end
end
for where, b in teleportButtons do
	b.Activated:Connect(function()
		C.teleport(where)
	end)
end

-- Clics sur les box déposées et les visiteurs (les objets posés ne sont pas cliquables) (ClickDetector = marche aussi au doigt)
local plotsFolder = workspace:WaitForChild("Plots")
local function hookClick(cd)
	if not cd:IsA("ClickDetector") then
		return
	end
	cd.MouseClick:Connect(function()
		local part = cd.Parent
		local model = part:IsA("Model") and part or part.Parent
		if cd.Name == "BoxClick" then
			C.openDeposit(model)
		elseif cd.Name == "VisitorClick" then
			C.onVisitorClicked(part.Parent)
		end
	end)
end
-- Bulle d'envie cliquable (retour de l'auteur 2026-12-01) : une BillboardGui du monde ne reçoit pas les clics ;
-- on en met une copie dans PlayerGui (Adornee = le visiteur) avec un bouton invisible par-dessus.
local function hookWish(bb)
	if bb.Name ~= "WishGui" or not bb:IsA("BillboardGui") then
		return
	end
	local body = bb.Parent
	local visitor = body and body.Parent
	if not visitor then
		return
	end
	local copy = bb:Clone()
	copy.Name = "WishClick"
	copy.Adornee = body
	copy.Active = true
	copy.ResetOnSpawn = false
	local btn = Instance.new("TextButton")
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.Size = UDim2.fromScale(1, 1)
	btn.ZIndex = 5
	btn.Parent = copy
	btn.Activated:Connect(function()
		C.onVisitorClicked(visitor)
	end)
	bb.Enabled = false
	copy.Parent = player:WaitForChild("PlayerGui")
	bb.AncestryChanged:Connect(function()
		if not bb:IsDescendantOf(workspace) then
			copy:Destroy()
		end
	end)
end
for _, d in plotsFolder:GetDescendants() do
	hookClick(d)
	hookWish(d)
end
plotsFolder.DescendantAdded:Connect(function(d)
	hookClick(d)
	hookWish(d)
end)

-- Ascenseur : la plateforme ouvre le menu des étages
game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
	if prompt.Name == "ManagePrompt" and not C.busy then
		Panels.open(C, "shop")
	elseif prompt.Name == "ElevatorPrompt" and not C.busy then
		local pad = prompt.Parent
		Panels.floors(C, pad:GetAttribute("PlotIndex"), pad:GetAttribute("Floor"))
	end
end)

-- Étages : un plancher au-dessus de nous devient non solide (pour nous seulement) ; la caméra de
-- Roblox ignore les pièces non solides, donc elle ne se colle plus au plafond dans le musée.
local slabs = {}
local function trackSlab(d)
	if d:IsA("BasePart") and d:GetAttribute("Slab") then
		slabs[d] = true
		d.Destroying:Connect(function()
			slabs[d] = nil
		end)
	end
end
for _, d in plotsFolder:GetDescendants() do
	trackSlab(d)
end
plotsFolder.DescendantAdded:Connect(trackSlab)

-- Toits : effacés (pour nous seulement) quand on est dessous, pour voir le musée depuis la caméra
local roofs = {}
local function trackRoof(d)
	if d:IsA("Model") and d.Name == "Roof" and d:GetAttribute("RoofSize") then
		roofs[d] = false
		d.Destroying:Connect(function()
			roofs[d] = nil
		end)
	end
end
for _, d in plotsFolder:GetDescendants() do
	trackRoof(d)
end
plotsFolder.DescendantAdded:Connect(trackRoof)
local function updateRoofs(pos)
	for roof, hidden in roofs do
		local size = roof:GetAttribute("RoofSize")
		local p = roof:GetPivot():PointToObjectSpace(pos)
		local under = math.abs(p.X) < size.X / 2 and math.abs(p.Z) < size.Z / 2 and p.Y < 0
		if under ~= hidden then
			roofs[roof] = under
			for _, part in roof:GetDescendants() do
				if part:IsA("BasePart") and (part.Name == "Panel" or part.Name == "Rim") then
					part.LocalTransparencyModifier = under and 0.85 or 0
				end
			end
		end
	end
end

-- Flèches du tapis roulant : elles défilent dans le sens du mouvement. Le jeu charge la carte par
-- morceaux (streaming) : les segments arrivent et repartent, on suit donc leur arrivée.
local arrows = {}
local function trackArrow(d)
	if d:IsA("Texture") and d.Name == "Arrows" then
		arrows[d] = true
		d.Destroying:Connect(function()
			arrows[d] = nil
		end)
	end
end
local walkway = workspace:WaitForChild("Map"):WaitForChild("Walkway", 10)
if walkway then
	for _, d in walkway:GetDescendants() do
		trackArrow(d)
	end
	walkway.DescendantAdded:Connect(trackArrow)
	walkway.DescendantRemoving:Connect(function(d)
		arrows[d] = nil
	end)
end

local RunService = game:GetService("RunService")
RunService.Heartbeat:Connect(function()
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if hrp then
		local feet = hrp.Position.Y - 2.5
		for slab in slabs do
			local below = feet < slab.Position.Y + slab.Size.Y / 2 - 0.6
			if slab.CanCollide == below then
				slab.CanCollide = not below
			end
		end
		updateRoofs(hrp.Position)
	end
	-- Un décalage qui diminue fait avancer la texture dans le sens de la marche (vérifié en jeu)
	local offset = 8 - (os.clock() * Config.City.walkwaySpeed) % 8
	for t in arrows do
		t.OffsetStudsV = offset
	end
end)

player.CharacterAdded:Connect(function()
	task.wait(0.5)
	if C.state then
		refreshHud(C.state)
	end
end)

C.Build = Build
Build.init(C)

-- Icônes 3D : on les charge dès l'arrivée (sinon la roue et les cartes s'affichent d'abord vides)
task.spawn(function()
	local list = {}
	for _, id in Config.Icons or {} do
		table.insert(list, id)
	end
	pcall(function()
		game:GetService("ContentProvider"):PreloadAsync(list)
	end)
end)
-- Le gros bouton DIG se pose juste au-dessus de la barre d'objets
local hotbar = hud:WaitForChild("Hotbar")
local function placeDig()
	digBtn.Position = UDim2.new(0.5, 0, 1, -(hotbar.AbsoluteSize.Y + 14))
end
hotbar:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeDig)
placeDig()

-- Caméra et déplacements : ceux de Roblox par défaut (décision de l'auteur, 2026-11-30), plus un SPRINT
-- (2026-12-01) : Maj gauche maintenue sur PC ; bouton rond 🏃 (bascule) à gauche du bouton Saut sur téléphone.
local UserInputService = game:GetService("UserInputService")
local sprintKey, sprintToggle = false, false
local sprintBtn = UIKit.chunky({
	Name = "Sprint", Color = UIKit.Vivid.blue, AnchorPoint = Vector2.new(1, 1), Round = 0.5, StrokePx = 3,
	Position = UDim2.new(1, -20, 1, -20), Size = UDim2.fromScale(0.13, 0.13), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.label({ Text = "🏃", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.7, 0.7), ZIndex = 3, Parent = sprintBtn })
UIKit.minTouch(sprintBtn)
local function applySprint()
	local on = sprintKey or sprintToggle
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = on and Config.Move.sprintSpeed or Config.Move.walkSpeed
	end
	UIKit.recolor(sprintBtn, on and UIKit.Role.ok or UIKit.Vivid.blue)
end
sprintBtn.Activated:Connect(function()
	sprintToggle = not sprintToggle
	applySprint()
end)
-- (pas de test « processed » : le verrouillage Maj de Roblox marque la touche comme utilisée ; on ignore
-- seulement la frappe dans une zone de texte, comme le chat)
UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift and not UserInputService:GetFocusedTextBox() then
		sprintKey = true
		applySprint()
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift then
		sprintKey = false
		applySprint()
	end
end)
player.CharacterAdded:Connect(function(char)
	char:WaitForChild("Humanoid", 5)
	applySprint()
end)
applySprint()
-- Sur téléphone : juste à gauche du bouton Saut de Roblox (créé après nous, et déplacé quand l'écran tourne)
local function placeSprint()
	local touch = player.PlayerGui:FindFirstChild("TouchGui")
	local jump = touch and touch:FindFirstChild("JumpButton", true)
	if jump and jump.Visible and jump.AbsoluteSize.X > 0 then
		local s = jump.AbsoluteSize.X * 0.8
		sprintBtn.SizeConstraint = Enum.SizeConstraint.RelativeXY
		sprintBtn.Size = UDim2.fromOffset(s, s)
		local inset = gui.AbsolutePosition
		sprintBtn.Position = UDim2.fromOffset(jump.AbsolutePosition.X - inset.X - 10, jump.AbsolutePosition.Y - inset.Y + jump.AbsoluteSize.Y)
	end
end
task.spawn(function()
	while true do
		placeSprint()
		task.wait(2)
	end
end)
