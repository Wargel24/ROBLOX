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
local Visuals = require(ReplicatedStorage:WaitForChild("Visuals"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UIKit = require(script:WaitForChild("UIKit"))
local DigUI = require(script:WaitForChild("DigUI"))
local BoxUI = require(script:WaitForChild("BoxUI"))
local Panels = require(script:WaitForChild("Panels"))
local Build = require(script:WaitForChild("Build"))
local Guide = require(script:WaitForChild("Guide"))
local Gamer = require(script:WaitForChild("Gamer"))
local Gamepad = require(script:WaitForChild("Gamepad")) -- (manette : console Xbox / PlayStation)

-- Prix Robux affichés = prix Roblox réels du joueur (tarification gérée : prix régional, optimisation), lus une fois au
-- démarrage. Le prix de Config reste affiché tant que la réponse n'est pas arrivée ou si elle échoue. Cette copie de
-- Config est celle du client seulement.
task.spawn(function()
	local MarketplaceService = game:GetService("MarketplaceService")
	local function livePrice(id, infoType)
		if not id or id <= 0 then
			return nil
		end
		local ok, info = pcall(function()
			if MarketplaceService.GetProductInfoAsync then
				return MarketplaceService:GetProductInfoAsync(id, infoType)
			end
			return MarketplaceService:GetProductInfo(id, infoType)
		end)
		local p = ok and type(info) == "table" and info.PriceInRobux
		return type(p) == "number" and p > 0 and p or nil
	end
	for _, item in Config.Store do
		local p = item.kind == "pass" and livePrice(item.gamepassId, Enum.InfoType.GamePass)
			or item.kind == "product" and livePrice(item.productId, Enum.InfoType.Product)
		if p then
			item.price = p
		end
	end
	Config.Offline.doublePrice = livePrice(Config.Offline.doubleProductId, Enum.InfoType.Product) or Config.Offline.doublePrice
end)

-- Les touches 1 à 5 servent à la barre d'objets : on retire le sac à outils de Roblox
pcall(function()
	game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local colors = UIKit.Colors
local C = {
	player = player, Config = Config, Remotes = Remotes, UIKit = UIKit,
	DigUI = DigUI, BoxUI = BoxUI, Panels = Panels, Build = Build, Guide = Guide,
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
C.Gamepad = Gamepad

function C.setHudVisible(v)
	hud.Visible = v and C.state ~= nil
end

-- COLONNE EN BAS À GAUCHE (retour de l'auteur, 2026-11-30 : plus rien en haut à droite) : Store, puis
-- l'argent total, juste dessous l'argent par seconde, puis recherche et tokens. Sur téléphone, un peu
-- plus haut pour rester au-dessus du joystick. Icônes du HUD en emojis (plus lisibles pour les jeunes).
local T, R = UIKit.Theme, UIKit.Role
local stats = UIKit.new("Frame", {
	Name = "Stats", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1),
	-- Écran tactile : tout en bas à gauche (retour de l'auteur 2026-12-02 sur iPhone : au milieu à gauche, c'était
	-- mal placé). Les textes ne prennent pas les touchers : le joystick de Roblox marche encore par-dessus.
	Position = game:GetService("UserInputService").TouchEnabled and UDim2.new(0.02, 0, 1, -12)
		or UIKit.compact() and UDim2.fromScale(0.015, 0.79) or UDim2.new(0.012, 0, 1, -10),
	Size = UDim2.fromScale(0.62 * UIKit.touchScale(), 0.46 * UIKit.touchScale()), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud, -- (agrandi, retour de l'auteur 2026-12-01)
})
-- Téléphone : tout le bloc (boutons et compteurs) 25 % plus petit (retour de l'auteur 2026-12-03)
if UIKit.compact() then
	UIKit.new("UIScale", { Scale = 0.75, Parent = stats })
end
UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Left, VerticalAlignment = Enum.VerticalAlignment.Bottom,
	-- (lignes un peu plus espacées : elles se touchaient sur iPhone, retour de l'auteur 2026-12-02)
	Padding = UDim.new(0.035, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = stats,
})
local LEFT = Enum.HorizontalAlignment.Left
-- Case d'icône commune (largeur du coffre de l'argent) : icônes centrées en colonne, textes alignés
local ICON_SLOT = 0.2 * 1.15
local moneyPill, moneyLabel = UIKit.counter({ Name = "Money", Image = Config.Icons.ui_cash, Text = "$0", Color = T.money, Height = 0.2, Max = 50, OutlinePx = 4, Align = LEFT, Slot = ICON_SLOT, LayoutOrder = 2, Parent = stats })
-- Tokens (demande de l'auteur 2026-12-03) : au-dessus de l'argent, « 🪙 203 » (gagnés en jouant). Le rythme
-- « +1 /3min » n'est plus ici : il est écrit dans le menu du Crate Shop (demande de l'auteur 2026-12-03)
local TOKEN_COLOR = T.token
local tokenPill, tokenLabel = UIKit.counter({ Name = "Tokens", Image = Config.Icons.ui_token, Text = "0", Color = TOKEN_COLOR, Height = 0.15, Max = 30, Align = LEFT, Slot = ICON_SLOT, LayoutOrder = 1, Parent = stats })
local tokenScale = UIKit.new("UIScale", { Parent = tokenLabel })
local lastTokens
local function setTokens(n)
	tokenLabel.Text = tostring(n)
	if lastTokens and n > lastTokens then
		-- (le compteur saute quand un token arrive)
		tokenScale.Scale = 1.35
		TweenService:Create(tokenScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		UIKit.sound("coin", 1.3, 0.5)
	end
	lastTokens = n
end
-- (Plus de ligne « +$/s · 🚶/min » ici : le panneau derrière la file d'attente du musée la montre,
-- demande de l'auteur 2026-12-01)
local researchPill, researchLabel = UIKit.counter({ Name = "Research", Icon = "🧪", IconScale = 1.45, IconOutline = 3, Text = "0", Color = Color3.fromRGB(80, 230, 255), Height = 0.15, Max = 28, Align = LEFT, Slot = ICON_SLOT, LayoutOrder = 4, Parent = stats })
-- Chance (retour de l'auteur 2026-12-01) : à droite des points de recherche, « 🍀 +12% » (arbre + canapé)
UIKit.new("Frame", { Name = "Gap", BackgroundTransparency = 1, Size = UDim2.fromScale(0.35, 1), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = 3, Parent = researchPill })
-- (emojis plus grands, chiffres plus petits : meilleur équilibre, retour de l'auteur 2026-12-02)
-- (bord noir autour des emojis 🧪 et 🍀 pour les faire ressortir, retour de l'auteur 2026-12-02)
local luckIcon = UIKit.label({ Name = "LuckIcon", Text = "🍀", Size = UDim2.fromScale(1.35, 1.35), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = 4, Parent = researchPill })
UIKit.outlineText(luckIcon, UIKit.px(3), UIKit.Theme.outline)
local luckLabel = UIKit.new("TextLabel", {
	Name = "Luck", BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = "+0%", TextColor3 = Color3.fromRGB(120, 255, 110),
	TextSize = UIKit.textPx(28), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), LayoutOrder = 5, Parent = researchPill,
})
UIKit.outlineText(luckLabel, UIKit.px(3), UIKit.Theme.outline)
-- Compteurs du HUD où arrivent les récompenses qui volent (barre des quêtes, Panels.questFly)
C.hudCounters = { money = moneyPill, tokens = tokenPill, research = researchPill, luck = luckIcon }
-- Chance ×5 achetée (produit luck5 du Store) : « 🍀 x5 9:42 » en or à la place du pourcentage, le temps qui reste
-- est décompté ici (le serveur l'envoie dans l'état : st.luckBoostLeft)
local LUCK_GREEN, LUCK_GOLD = luckLabel.TextColor3, Color3.fromRGB(255, 215, 40)
local luckPct, luckBoostEnd = 0, 0
-- Chance du jour (récompense quotidienne « x2 Luck 24h », 2026-12-03) : « 🍀 x2 23:41 » (heures:minutes) en or
local dailyLuckEnd, dailyLuckMult = 0, 2
for _, r in Config.Daily.rewards do
	if r.kind == "luck" then
		dailyLuckMult = r.mult
	end
end
local function updateLuckLabel()
	local left = luckBoostEnd - os.clock()
	local dLeft = dailyLuckEnd - os.clock()
	if left > 0 then
		luckLabel.Text = ("x%d %d:%02d"):format(Config.StoreById.luck5.mult, left // 60, math.floor(left % 60))
		luckLabel.TextColor3 = LUCK_GOLD
	elseif dLeft > 0 then
		luckLabel.Text = ("x%d %d:%02d"):format(dailyLuckMult, dLeft // 3600, math.floor(dLeft % 3600) // 60)
		luckLabel.TextColor3 = LUCK_GOLD
	else
		luckLabel.Text = ("+%d%%"):format(math.floor(luckPct * 100 + 0.5))
		luckLabel.TextColor3 = LUCK_GREEN
	end
end
task.spawn(function()
	while true do
		task.wait(0.5)
		if luckBoostEnd > 0 or dailyLuckEnd > 0 then
			updateLuckLabel()
		end
	end
end)
-- Bonus amis : « 👥 +10% » à droite de la chance, seulement quand un ami est sur le serveur (Config.Friends)
local friendsGap = UIKit.new("Frame", { Name = "FriendsGap", BackgroundTransparency = 1, Visible = false, Size = UDim2.fromScale(0.25, 1), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = 6, Parent = researchPill })
local friendsIcon = UIKit.new("ImageLabel", {
	Name = "FriendsIcon", BackgroundTransparency = 1, Image = Config.Icons.hud_friends or "", ScaleType = Enum.ScaleType.Fit, Visible = false,
	Size = UDim2.fromScale(1.2, 1.2), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = 7, Parent = researchPill,
})
local friendsLabel = UIKit.new("TextLabel", {
	Name = "Friends", BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = "+0%", TextColor3 = Color3.fromRGB(255, 150, 230), Visible = false,
	TextSize = UIKit.textPx(28), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), LayoutOrder = 8, Parent = researchPill,
})
UIKit.outlineText(friendsLabel, UIKit.px(3), UIKit.Theme.outline)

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
	-- Juste à droite de la plus large des lignes (argent, revenu, boutons du dessus qu'il traverse en montant) ;
	-- le bas du défilement = bas du montant total
	local right = moneyLabel.AbsolutePosition.X + moneyLabel.AbsoluteSize.X
	local row = stats:FindFirstChild("ShopRow") -- (Store, DAYPASS, aimants : créée plus bas)
	for _, holder in { row } do
		for _, c in holder:GetChildren() do
			if c:IsA("GuiObject") and c.Visible then
				right = math.max(right, c.AbsolutePosition.X + c.AbsoluteSize.X)
			end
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
	UIKit.sound(big and "coin" or "tick", 1, big and 0.45 or 0.15)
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

-- ARGENT RETENU (retour de l'auteur 2026-12-03 : l'argent d'une récompense de quête arrivait avant la fin du vol des
-- dollars) : un gain qui s'envole vers le compteur n'y entre qu'à l'arrivée de l'icône. holdMoneyBegin() avant de
-- demander au serveur (son état peut arriver avant la réponse : rien n'entre en attendant), holdMoney(montant) avec la
-- réponse, releaseMoney(montant) à l'arrivée. Filet : tout est relâché au bout de 6 s.
local moneyHold, moneyWait, waitFeed, feedSkip, holdToken = 0, false, 0, 0, 0
local function shownMoney()
	return C.state and C.state.money - moneyHold or moneyValue.Value
end
local function releaseAll()
	feedMoney(moneyHold + waitFeed)
	moneyHold, moneyWait, waitFeed = 0, false, 0
	rollMoney(shownMoney())
end
function C.holdMoneyBegin()
	moneyWait, waitFeed = true, 0
	holdToken += 1
	local token = holdToken
	task.delay(6, function()
		if token == holdToken and (moneyWait or moneyHold > 0) then
			releaseAll()
		end
	end)
end
function C.holdMoney(amount)
	amount = math.max(0, tonumber(amount) or 0)
	moneyWait = false
	moneyHold += amount
	-- Gains reçus pendant l'attente : la part de la récompense attend son icône, le reste s'affiche maintenant
	local mine = math.min(waitFeed, amount)
	feedMoney(waitFeed - mine)
	feedSkip += amount - mine -- (part pas encore vue dans un état du serveur : à ne pas afficher à son arrivée)
	waitFeed = 0
	rollMoney(shownMoney())
end
function C.releaseMoney(amount)
	amount = math.min(moneyHold, math.max(0, tonumber(amount) or 0))
	if amount <= 0 then
		return
	end
	moneyHold -= amount
	feedMoney(amount)
	rollMoney(shownMoney())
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
	local iconProps = { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.04, 0.5), Size = UDim2.fromScale(0.85, 0.85), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = b.ZIndex + 2, Parent = b }
	if UIKit.icon(d[5]) then
		iconProps.Image = UIKit.icon(d[5])
		iconProps.Size = UDim2.fromScale(0.95, 0.95)
		UIKit.image(iconProps)
	else
		iconProps.Text = d[5]
		UIKit.label(iconProps)
	end
	-- Texte à droite de l'icône, sans passer dessous (retour de l'auteur 2026-12-03 : « O DIG », « ly Museum »)
	lbl.Position = UDim2.fromScale(0.63, 0.5)
	lbl.Size = UDim2.fromScale(0.62, 0.66)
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
	banner.Size = UDim2.fromOffset(UIKit.clamp(contentW + h * 0.7, h * 2.2, bannerMaxW), h)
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
	local barW = UIKit.clamp(vp.X - 2 * hudW - 20, 220, vp.X * (compact and 0.33 or 0.34)) -- (téléphone : plus petite, retours de l'auteur 2026-12-02 et 2026-12-03)
	local bannerW = UIKit.clamp(vp.X - 2 * hudW - 20, 260, vp.X * 0.62)
	local center = vp.X / 2
	local bannerCenter
	local chatRight = chatRightEdge()
	if chatRight > 0 then
		-- Chat ouvert (retour de l'auteur 2026-12-03 : « les boutons ne sont pas centrés ») : avant, le bandeau (bien
		-- plus large) touchait le chat et la barre partait avec lui à droite du chat, donc à gauche du milieu de
		-- l'écran. Maintenant chacun reste centré (comme DIG! et la barre d'objets) et rétrécit seulement s'il touche
		-- lui-même le chat ; décalé à droite du chat seulement s'il deviendrait trop petit.
		local spaceL, spaceR = chatRight + 12, vp.X - hudW - 12
		local half = center - spaceL -- demi-largeur libre en restant centré
		local function fit(w, minW)
			if w / 2 <= half then
				return w, center
			elseif half * 2 >= minW then
				return half * 2, center
			end
			w = UIKit.clamp(spaceR - spaceL, minW, w)
			return w, spaceL + w / 2
		end
		barW, center = fit(barW, 220)
		bannerW, bannerCenter = fit(bannerW, 260)
	end
	local barH = vp.Y * (compact and 0.095 or 0.085)
	local barY = 2
	-- Téléphone : la barre monte dans la bande de la barre Roblox, à droite de ses boutons (retour de l'auteur
	-- 2026-12-02 sur iPhone : pas assez haut). GuiService.TopbarInset = la partie libre de cette bande.
	if compact then
		local GuiService = game:GetService("GuiService")
		local free = GuiService.TopbarInset
		local insetY = GuiService:GetGuiInset().Y
		if free.Height > 10 and free.Width > barW + 16 then
			barH = math.min(barH, free.Height - 12)
			barY = free.Min.Y + (free.Height - barH) / 2 - insetY
			center = math.max(center, free.Min.X + 8 + barW / 2 - gui.AbsolutePosition.X)
		end
	end
	topBar.Size = UDim2.fromOffset(barW, barH)
	topBar.Position = UDim2.new(0, center, 0, barY)
	-- Bandeau juste sous la barre (retour de l'auteur 2026-12-01 : plus haut, il cachait les icônes du monde), largeur = son texte
	bannerH = vp.Y * (compact and 0.12 or 0.1)
	bannerMaxW = bannerW
	banner.Size = UDim2.fromOffset(bannerW, bannerH)
	banner.Position = UDim2.new(0, bannerCenter or center, 0, barY + barH + vp.Y * 0.015)
	fitBanner()
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutTop)
game:GetService("GuiService"):GetPropertyChangedSignal("TopbarInset"):Connect(layoutTop)
layoutTop()
task.delay(2, layoutTop) -- la fenêtre de chat se met en place après le HUD
-- Chat ouvert / fermé / redimensionné : on replace la barre (avant, seulement au démarrage et au changement d'écran)
task.spawn(function()
	local cw = TextChatService:WaitForChild("ChatWindowConfiguration", 10)
	if cw then
		for _, prop in { "AbsoluteSize", "AbsolutePosition", "Enabled" } do
			pcall(function()
				cw:GetPropertyChangedSignal(prop):Connect(layoutTop)
			end)
		end
	end
end)

-- MENUS DU JEU (grosses icônes à droite, sous les monnaies, au-dessus du bouton Saut mobile) ---
-- Colonne de 3 boutons de même taille (Quests, Index, Collection ; 2026-12-03) : elle commence sous la carte de
-- notification (sinon la carte cache Quests) et s'arrête au-dessus du bouton Saut mobile ; les boutons gardent la
-- taille de l'ancien bouton Collection tant que la place le permet (téléphone : un peu plus petits).
local SIDE_TOP = UIKit.compact() and 0.31 or 0.255
-- (téléphone : 25 % plus grande, retour de l'auteur 2026-12-03 ; placeSide la garde au-dessus du bouton Saut)
-- (× 0,8 : 20 % plus petite sur tous les écrans, demande de l'auteur 2026-12-03)
local SIDE_GROW = (UIKit.compact() and 1.25 or 1) * 0.8
local SIDE_H = math.min(0.34 * UIKit.touchScale() * 1.64, UIKit.compact() and 0.46 or 0.58) * SIDE_GROW
-- Ordinateur (retour de l'auteur 2026-12-03 : boutons collés, trop hauts, trop à droite) : boutons plus espacés,
-- colonne centrée en hauteur (un peu sous le milieu, pour rester sous la carte de notification)
local SIDE_PAD = UIKit.compact() and 0.025 or 0.05
local side = UIKit.new("Frame", {
	Name = "Menus", BackgroundTransparency = 1, AnchorPoint = UIKit.compact() and Vector2.new(1, 0) or Vector2.new(1, 0.5), Position = UIKit.compact() and UDim2.new(1, -4, SIDE_TOP, 0) or UDim2.fromScale(0.975, 0.53), -- (téléphone : collée au bord droit, retour de l'auteur 2026-12-03)
	Size = UDim2.fromScale(0.42 * UIKit.touchScale() * SIDE_GROW, SIDE_H), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
-- Bas de la colonne au-dessus du bouton Saut de Roblox (écran tactile) : elle remonte au besoin
local function placeSide()
	if not UIKit.compact() then
		return -- (ordinateur et tablette : position fixe ; un PC tactile a un bouton Saut caché)
	end
	local top = SIDE_TOP * hud.AbsoluteSize.Y
	local touchGui = player.PlayerGui:FindFirstChild("TouchGui")
	local jump = touchGui and touchGui:FindFirstChild("JumpButton", true)
	if jump and jump:IsA("GuiObject") and jump.AbsoluteSize.Y > 0 then
		local limit = jump.AbsolutePosition.Y - hud.AbsolutePosition.Y - 8
		top = math.max(UIKit.compact() and 6 or 10, math.min(top, limit - side.AbsoluteSize.Y))
	end
	side.Position = UDim2.new(1, -4, 0, top)
end
C.placeSide = placeSide
hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeSide)
task.delay(1, placeSide)
task.delay(4, placeSide) -- (les commandes tactiles de Roblox arrivent après le HUD)
UIKit.new("UIListLayout", {
	-- Une colonne : Index en haut, Collection dessous et plus grande (retours de l'auteur 2026-12-01 / 2026-12-02)
	FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(SIDE_PAD, 0),
	HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Parent = side,
})

-- Tuile de menu « jouet » : carré coloré, icône centrée dans la tuile, libellé à contour dessous
local function iconButton(emoji, text, parent, color, props)
	local b = UIKit.chunky({ Name = text, Color = color, Round = 0.22, StrokePx = props.StrokePx or 3.5, Size = props.Size, LayoutOrder = props.LayoutOrder, Parent = parent })
	UIKit.label({ Name = "Icon", Text = emoji, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.74, 0.62), ZIndex = 2, Parent = b })
	UIKit.text({ Name = "Caption", Text = text, Outline = true, OutlinePx = props.OutlinePx or 2.5, Max = 22, Position = UDim2.fromScale(0.04, 0.62), Size = UDim2.fromScale(0.92, 0.34), ZIndex = 2, Parent = b })
	return b
end

-- (contour plus fin que les autres tuiles : « trop de contour noir », retour de l'auteur 2026-12-02)
local function sideButton(emoji, text, order, color, size, parent)
	local b = iconButton(emoji, text, parent or side, color, { LayoutOrder = order, Size = size, StrokePx = 2.5, OutlinePx = 1.5 })
	local badge = UIKit.badge(b)
	badge.Size = UDim2.fromScale(0.36, 0.36)
	badge.Position = UDim2.fromScale(0.92, 0.04)
	return b, badge
end

-- Flanc droit : Index et My Collection (la carte s'ouvre au moment de creuser, le panneau du musée depuis
-- l'entrée de son musée ; Research = le labo et Prestige = l'icône qui flotte, à gauche du musée)
-- QUÊTES (demande de l'auteur 2026-12-03) : en haut de la colonne ; Quests, Index et Collection de la même taille
-- (retour de l'auteur 2026-12-03) ; pastille = quêtes à réclamer
-- (hauteur = un tiers de la colonne ; largeur = proportions de l'ancien bouton Collection)
local BIG = UDim2.fromScale(1, (1 - 2 * SIDE_PAD) / 3)
local function bigSide(emoji, text, order, color)
	local b, badge = sideButton(emoji, text, order, color, BIG)
	UIKit.new("UIAspectRatioConstraint", { AspectRatio = 0.88, DominantAxis = Enum.DominantAxis.Height, Parent = b })
	return b, badge
end
local questsBtn, questsBadge = bigSide("📜", "Quests", 1, UIKit.Vivid.orange)
local indexBtn, indexBadge = bigSide("📖", "INDEX", 2, UIKit.Vivid.blue)
local collectionBtn = bigSide("🏛️", "Collection", 3, UIKit.Vivid.green)

-- BOUTIQUE : juste au-dessus de l'argent (les récompenses quotidiennes sont au cadeau géant de la place,
-- plus de bouton DAYPASS : écran épuré, retour de l'auteur 2026-12-01) ---------------------------------
-- Carré de 4 (Store, Invite / aimant, aimant géant), un peu plus haut que l'ancienne rangée (retour de l'auteur
-- 2026-12-03 sur téléphone : la rangée de 4 occupait la place du joystick). Cases de la même taille qu'avant ;
-- le haut de la grille laisse un petit espace au-dessus des tokens.
-- Ordinateur et tablette aussi en carré de 4 (demande de l'auteur 2026-12-03 : « je veux que les boutons à gauche
-- soient en carré » ; avant : la rangée de 4 sur ordinateur)
local shopRow = UIKit.new("Frame", { Name = "ShopRow", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.7), LayoutOrder = 0, Parent = stats }) -- (au-dessus des tokens)
UIKit.new("UIGridLayout", {
	CellSize = UDim2.fromScale(0.21, 0.386), CellPadding = UDim2.fromScale(0.04, 0.077), FillDirection = Enum.FillDirection.Horizontal,
	FillDirectionMaxCells = 2, VerticalAlignment = Enum.VerticalAlignment.Top, SortOrder = Enum.SortOrder.LayoutOrder, Parent = shopRow,
})
local storeBtn = iconButton("🛒", "Store", shopRow, UIKit.Vivid.gold, { LayoutOrder = 1, Size = UDim2.fromScale(0.21, 1) })
-- INVITE (demande de l'auteur 2026-12-02) : à côté de Store (la colonne de droite descendrait sur le bouton Saut
-- mobile) ; ouvre la fenêtre d'invitation d'amis de Roblox. Chaque ami sur le serveur donne Config.Friends
-- (argent, visiteurs, caisses) ; étiquette « +15% » au coin = ce que rapporte un ami.
local inviteBtn = iconButton("👥", "Invite", shopRow, UIKit.Vivid.pink, { LayoutOrder = 2, Size = UDim2.fromScale(0.21, 1) })
inviteBtn.Icon:Destroy()
UIKit.image({ Name = "Icon", Image = UIKit.icon("ui_invite") or "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.74, 0.62), ZIndex = 2, Parent = inviteBtn })
local inviteTag = UIKit.text({
	Name = "Bonus", Text = ("+%d%%"):format(math.round(Config.Friends.money * 100)), Outline = true, OutlinePx = 2, Max = 22, Rotation = 12,
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.86, 0.08), Size = UDim2.fromScale(0.62, 0.3), ZIndex = 4, Parent = inviteBtn,
})
inviteTag.TextColor3 = Color3.fromRGB(255, 230, 60)

-- AIMANTS (demande de l'auteur 2026-12-01) : à côté de Store, au-dessus de l'argent.
-- 🧲 payé en dollars du jeu (prix affiché, « ON » une fois acheté) ; 🧲 géant en Robux (gamepass du Store
-- giantMagnet) : une fois acheté, un toucher ramasse l'argent de tout le musée (remote CollectAll).
local magnetBtn = iconButton("🧲", "$" .. Config.Format(Config.Collect.magnet[1].price), shopRow, UIKit.Vivid.green, { LayoutOrder = 3, Size = UDim2.fromScale(0.21, 1) })
local GIANT = Config.StoreById.giantMagnet
local giantBtn = iconButton("🧲", GIANT.gamepassId > 0 and UIKit.robux(GIANT.price) or "Soon", shopRow, UIKit.Vivid.purple, { LayoutOrder = 4, Size = UDim2.fromScale(0.21, 1) })
giantBtn.Icon.Size = UDim2.fromScale(0.95, 0.8) -- (aimant plus gros : il couvre tout l'étage)

-- BOUTON CREUSER ----------------------------------------------------------
local digBtn = UIKit.chunky({
	Name = "Dig", Color = R.dig, AnchorPoint = Vector2.new(0.5, 1), Round = 0.35, StrokePx = 4,
	Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromScale(0.78, 0.14), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.label({ Text = "⛏️", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.04, 0.5), Size = UDim2.fromScale(0.85, 0.85), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 3, Parent = digBtn })
-- ⛏️ DIG + coffre : on montre ce qu'on va trouver plutôt que de l'écrire
UIKit.text({ Text = "DIG!", Outline = true, OutlinePx = 4, Max = 60, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.5, 0.72), Parent = digBtn })
UIKit.image({ Image = UIKit.icon("hud_box") or "", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.97, 0.5), Size = UDim2.fromScale(1.05, 1.05), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 3, Parent = digBtn })
-- (plus de petit bouton 🗺️ à côté du DIG : on choisit le monde après avoir appuyé sur DIG, décision de l'auteur 2026-12-01)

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
-- MESSAGES COURTS : plus de bandeaux de texte à l'écran (« +1 CRATE », « Not enough money »…), décision de l'auteur
-- 2026-12-01 : le jeu montre au lieu d'écrire (boutons qui tremblent, cartes, notifications). C.toast reste appelé
-- partout mais n'affiche plus rien.
function C.toast(_text, _kind) end
Remotes.Notify.OnClientEvent:Connect(C.toast)

-- GROS MESSAGE (fin de fouille…) : apparaît en grand au centre sans bloquer le jeu, puis va se ranger
-- sous la barre de téléportation et s'efface. Pas de fenêtre à fermer (retour de l'auteur, 2026-11-30).
local bigMsg
-- Écran calme : les notifications attendent jusqu'à C.quietUntil (fin de fouille, caisse ouverte, animation)
C.quietUntil = 0
function C.quiet(seconds)
	C.quietUntil = math.max(C.quietUntil, os.clock() + seconds)
end

-- Caisses trouvées en fouille (retour de l'auteur 2026-12-02, remplace le défilé une par une) : UNE carte par type de
-- caisse, toutes ensemble au centre (de la plus commune à la plus rare, la plus rare un peu plus grande), avec un
-- compteur « x1 » qui monte jusqu'au nombre trouvé (rebond + son à chaque +1), puis chaque carte file vers sa case de la
-- barre d'objets. Moins de 2 s en tout. Ne bloque rien (pas de C.busy) : les boutons de téléport restent utilisables,
-- le joueur part et l'animation finit par-dessus (les caisses sont déjà dans le sac, données par le serveur).
function C.flyCrates(kinds, region)
	region = region or 1
	local counts, order = {}, {}
	for _, kind in kinds do
		if Config.Boxes[kind] then
			if not counts[kind] then
				table.insert(order, kind)
			end
			counts[kind] = (counts[kind] or 0) + 1
		end
	end
	table.sort(order, function(x, y)
		return Config.Rarity[Config.Boxes[x].rarity].rank < Config.Rarity[Config.Boxes[y].rarity].rank
	end)
	if #order == 0 then
		return
	end
	C.quiet(4)
	task.spawn(function()
		local vp = gui.AbsoluteSize
		local side = math.min(vp.Y * 0.26, vp.X * 0.8 / (#order + 0.4))
		local gap = side * 0.15
		local width = #order * side + (#order - 1) * gap
		local cards = {}
		for i, kind in order do
			local rar = Config.Rarity[Config.Boxes[kind].rarity]
			local big = i == #order and #order > 1
			local sz = big and side * 1.15 or side
			local holder = UIKit.new("Frame", {
				Name = "FoundCrate", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Active = false,
				Position = UDim2.new(0.5, -width / 2 + (i - 1) * (side + gap) + side / 2, 0.42, 0),
				Size = UDim2.fromOffset(sz, sz), ZIndex = 80, Parent = gui,
			})
			local img = UIKit.image({ Image = UIKit.icon("box_" .. kind) or "", Size = UDim2.fromScale(1, 1), ZIndex = 81, Parent = holder })
			UIKit.text({
				Text = tostring(region), TextColor3 = Color3.new(0, 0, 0), Max = 120, AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.42, 0.58), Size = UDim2.fromScale(0.5, 0.5), ZIndex = 82, Parent = img,
			})
			local count = UIKit.text({
				Text = "x1", Outline = true, OutlinePx = 4, Max = 70, TextColor3 = rar.color:Lerp(Color3.new(1, 1, 1), 0.35),
				AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.92), Size = UDim2.fromScale(0.9, 0.34), ZIndex = 83, Parent = holder,
			})
			UIKit.popIn(holder, 0.2)
			UIKit.burst(gui, holder, rar.color, big and 16 or 10)
			table.insert(cards, { kind = kind, holder = holder, count = count, rar = rar, n = counts[kind] })
		end
		UIKit.sound("found", 1, 0.7)
		task.wait(0.25)
		-- Compteurs : tous en même temps, un +1 toutes les `step` secondes (plus vite s'il y en a beaucoup)
		local most = 1
		for _, c in cards do
			most = math.max(most, c.n)
		end
		local step = math.clamp(0.8 / most, 0.06, 0.16)
		for k = 2, most do
			for _, c in cards do
				if k <= c.n then
					c.count.Text = "x" .. k
					UIKit.jump(c.count)
				end
			end
			UIKit.sound("tick", 1 + k * 0.04, 0.5)
			task.wait(step)
		end
		task.wait(0.35)
		-- Chaque carte file vers sa case de la barre d'objets
		for _, c in cards do
			local target = Build.slotFor("b:" .. Config.BoxKey(c.kind, region))
			if target and target.AbsoluteSize.X > 0 then
				local dest = target.AbsolutePosition + target.AbsoluteSize / 2 - gui.AbsolutePosition
				local sz = math.min(target.AbsoluteSize.X, target.AbsoluteSize.Y)
				TweenService:Create(c.holder, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
					Position = UDim2.fromOffset(dest.X, dest.Y), Size = UDim2.fromOffset(sz, sz),
				}):Play()
				task.delay(0.4, function()
					UIKit.jump(target)
					UIKit.burst(gui, target, c.rar.color, 8)
					c.holder:Destroy()
				end)
			else
				TweenService:Create(c.holder, TweenInfo.new(0.3), { Size = UDim2.fromOffset(0, 0) }):Play()
				task.delay(0.3, function()
					c.holder:Destroy()
				end)
			end
		end
		UIKit.sound("place", 1.15, 0.5)
	end)
end

-- Studio seulement (tests) : player:SetAttribute("TestFlyCrates", "Basic,Basic,Rare") rejoue l'animation de fin de fouille
if game:GetService("RunService"):IsStudio() then
	player:GetAttributeChangedSignal("TestFlyCrates"):Connect(function()
		local v = player:GetAttribute("TestFlyCrates")
		if type(v) == "string" and v ~= "" then
			C.flyCrates(string.split(v, ","), C.state and C.state.currentRegion or 1)
		end
	end)
end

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
	UIKit.sound("success", 1, 0.6)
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
	return Config.NodeReqsMet(n, function(r)
		return C.nodeLevel(st, r) >= 1
	end)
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

-- Prix de l'amélioration du stand Upgrades la moins chère (nil avant le prestige qui les ouvre)
function C.cheapestUpgrade(st)
	local best
	for _, id in Config.UpgradeOrder do
		local level = st.upgrades and st.upgrades[id] or 0
		if (st.prestige or 0) >= (Config.Upgrades[id].minPrestige or 0) and level < Config.UpgradeMaxLevel then
			local cost = Config.UpgradeCost(id, level, st.prestige)
			if not best or cost < best then
				best = cost
			end
		end
	end
	return best
end

-- Suite du parcours après le tutoriel (demande de l'auteur 2026-12-02) : dès que le joueur a de quoi payer le
-- prestige 1 (Config.PrestigeNeed(0) = $25K), tout le guidage mène au prestige (bandeau, flèches au sol vers le
-- totem du musée, projecteur sur le bouton Prestige des menus). Seulement pour le 1er prestige.
function C.prestigeGuide(st)
	return st ~= nil and (st.tutorial or 0) >= Config.TutorialDone and (st.prestige or 0) == 0 and st.canPrestige == true
end

-- Doublon d'un trésor déjà exposé (objet au max ressorti d'une caisse, BoxService.Grant) : un seul exemplaire par
-- trésor au musée (décision de l'auteur 2026-12-03), celui-ci se vend au stand Sell
function C.isSpare(st, id)
	for _, p in (st and st.placed) or {} do
		if p.id == id then
			return true
		end
	end
	return false
end

-- Premier trésor de la barre à poser (nil si aucun). Un doublon d'un objet déjà exposé (C.isSpare) ne réclame rien :
-- pas de signal pour lui.
function C.itemToPlace(st)
	local shown = {}
	for _, p in st.placed or {} do
		shown[p.id] = true
	end
	for _, id in st.inventory or {} do
		if not shown[id] then
			return id
		end
	end
	return nil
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
	elseif t == Config.TutorialWish then
		return "wish"
	elseif t == Config.TutorialGift then
		return "daily"
	elseif t == Config.TutorialDrill then
		return "drill"
	elseif t == Config.TutorialMuseum then
		return "museumMenu"
	elseif t < Config.TutorialDone then
		return "dig"
	end
	if C.prestigeGuide(st) then
		return "prestige"
	end
	if C.itemToPlace(st) then
		return "inventory"
	end
	if (st.depositsReady or 0) > 0 then
		return "deposit"
	end
	if C.totalBoxes(st) > 0 and st.deposits < (st.depositMax or Config.Deposit.max) then
		return "box"
	end
	-- Parcours après le prestige 1 (Config.Tour, refait le 2026-12-03) : pas encore de quoi payer → ramasser l'argent
	-- des trésors
	local T, tour = Config.Tour, st.tour or 0
	if tour == T.research and C.affordableNode(st) then
		return "research"
	elseif tour == T.practice or (tour == T.wish and not (C.practiceSeated and C.practiceSeated())) then
		-- Go Practice : déblocage pour presque rien (Config.SetupCost(0)), puis s'asseoir ; Tap the Visitor se fait
		-- assis, donc levé on y retourne
		local locked = type(st.practice) == "table" and st.practice.locked == true
		if locked and st.money < Config.SetupCost(0, st.prestige or 0) and (st.bank or 0) >= 1 then
			return "collect"
		end
		return "practice"
	elseif tour == T.wish then
		return "wish"
	elseif tour == T.upgrade then
		local cost = C.cheapestUpgrade(st)
		if cost and st.money >= cost then
			return "upgrade"
		elseif (st.bank or 0) >= 1 then
			return "collect"
		end
	elseif tour == T.redig then
		return "dig"
	end
	local drill1 = st.drills and st.drills["1"]
	if not drill1 and st.money >= (Config.DrillCost(1, 0) or math.huge) then
		return "drill"
	end
	-- Fin du tutoriel : le cadeau géant de la place donne (jour 1) juste de quoi payer la 1re foreuse
	if not drill1 and st.daily and st.daily.ready then
		return "daily"
	end
	if C.affordableNode(st) then
		return "research"
	end
	return "dig" -- (une nouvelle région se débloque dans la carte qui s'ouvre au moment de creuser)
end

-- Chemin de flèches au sol jusqu'à la cible (module Guide ; demande de l'auteur 2026-12-01, il remplace le
-- trait bleu à mi-corps) + au-dessus de la cible, l'icône de ce qui attend là-bas et une flèche ⬇️.
-- icon : { img = clé de Config.Icons } ou { e = emoji } (même pictogramme que le bandeau).
-- pathTarget : où le chemin se termine, si ce n'est pas la cible elle-même (ex. à côté du pupitre).
local guide = {}
local function setGuide(target, icon, pathTarget)
	local iconKey = icon and (icon.img or icon.e) or nil
	Guide.setPath(target and (pathTarget or target) or nil)
	if guide.target == target and guide.icon == iconKey and (target == nil or (guide.arrow and guide.arrow.Parent)) then
		return
	end
	if guide.arrow then
		guide.arrow:Destroy()
	end
	guide = { target = target, icon = iconKey }
	if not target then
		return
	end
	-- Au-dessus de la cible : l'icône de ce qui attend là-bas, puis la flèche qui pointe dessus
	local arrow = Instance.new("BillboardGui")
	arrow.Size = UDim2.new(icon and 5.5 or 4, 0, icon and 9.5 or 4, 0)
	arrow.StudsOffset = Vector3.new(0, icon and 8 or 6, 0)
	arrow.AlwaysOnTop = true
	arrow.LightInfluence = 0
	arrow.Parent = target
	if icon then
		local box = UIKit.new("Frame", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.58), Parent = arrow })
		if icon.disc then
			-- Logo rond du lieu (le même que celui qui flotte au-dessus, qui se cache pendant ce temps) avec sa
			-- pastille « ! », posé sur la flèche (retour de l'auteur 2026-12-01 : un seul logo, au-dessus de la flèche)
			local disc = UIKit.new("Frame", {
				Name = "Disc", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.92, 0.92),
				SizeConstraint = Enum.SizeConstraint.RelativeYY, BackgroundColor3 = icon.disc, Parent = box,
			})
			UIKit.corner(disc, 0.5)
			UIKit.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = disc })
			UIKit.label({ Text = icon.e, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.72, 0.72), Parent = disc })
			local badge = UIKit.badge(disc)
			badge.Text = "!"
			badge.TextColor3 = Color3.new(1, 1, 1)
			badge.Size = UDim2.fromScale(0.36, 0.36)
			badge.Position = UDim2.fromScale(0.88, 0.12)
			badge.Visible = true
			UIKit.pulse(disc, true)
		elseif icon.img then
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
	guide = { target = target, icon = iconKey, arrow = arrow }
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
-- Go Find Treasure → Open the Crate (la poser puis l'ouvrir) → Place the Treasure → Do Research → Tap the Visitor →
-- Claim the Gift → Buy a Drill → Go Find Treasure (« Buy an Upgrade » retirée par l'auteur le 2026-12-01 ; « Go Practice »
-- et « Collect Money » retirées le 2026-12-03 : Go Practice revient dans le parcours après le prestige 1)
local function tutorialPicto(st)
	local t = st.tutorial
	if t == 0 or t == Config.TutorialRedig then
		return { { t = "Go Find Treasure" }, { img = CHEST } }
	elseif t == Config.TutorialMuseum then
		-- Dernière étape (demande de l'auteur 2026-12-03) : aller dans la gestion du musée (anneau du totem, flèches au
		-- sol) et citer l'objectif, passer le prestige 1. Texte validé par l'auteur le 2026-12-03.
		return { { t = "My Museum" }, { e = "🏛️" }, { t = "Goal: Prestige 1" } }
	elseif t == 1 or t == 2 then
		return { { t = "Open the Crate" }, { img = t == 1 and crateIcon(st) or "box_Basic" } }
	elseif t == 3 then
		local id = st.inventory[1]
		return { { t = "Place the Treasure" }, (id and UIKit.icon(id)) and { img = id } or { img = "hud_museum" } }
	elseif t == 4 then
		return { { t = "Do Research" }, { e = "🧪" } }
	elseif t == Config.TutorialWish then
		return { { t = "Tap the Visitor" }, { e = "💬" } } -- (texte validé par l'auteur le 2026-12-02)
	elseif t == Config.TutorialGift then
		return { { t = "Claim the Gift" }, { e = "🎁" } } -- (textes de l'auteur 2026-12-01)
	elseif t == Config.TutorialDrill then
		return { { t = "Buy a Drill" }, { e = "⚙️" } }
	end
	-- Suite du parcours : de quoi payer le prestige 1 (texte validé par l'auteur le 2026-12-02)
	if C.prestigeGuide(st) then
		return { { t = "Go Prestige" }, { e = "🔄" } }
	end
	-- Parcours après le prestige 1 (textes de l'auteur 2026-12-01, ordre refait le 2026-12-03) : Do Research →
	-- Go Find Treasure (puis Open the Crate / Place the Treasure tant qu'il y a une caisse ou un trésor en main) →
	-- Go Practice → Tap the Visitor (assis sur le canapé) → Buy an Upgrade → Go Find Treasure
	local T, tour = Config.Tour, st.tour or 0
	if t >= Config.TutorialDone and tour >= T.research and tour < T.done then
		if tour == T.research then
			return { { t = "Do Research" }, { e = "🧪" } }
		elseif tour == T.dig then
			local id = C.itemToPlace(st)
			if id then
				return { { t = "Place the Treasure" }, (id and UIKit.icon(id)) and { img = id } or { img = "hud_museum" } }
			elseif C.totalBoxes(st) > 0 or (st.deposits or 0) > 0 then
				return { { t = "Open the Crate" }, { img = crateIcon(st) } }
			end
			return { { t = "Go Find Treasure" }, { img = CHEST } }
		elseif tour == T.practice then
			return { { t = "Go Practice" }, { e = "🎮" } }
		elseif tour == T.wish then
			return { { t = "Tap the Visitor" }, { e = "💬" } }
		elseif tour == T.upgrade then
			return { { t = "Buy an Upgrade" }, { e = "⬆️" } }
		elseif tour == T.redig then
			return { { t = "Go Find Treasure" }, { img = CHEST } }
		end
	end
	return nil
end
local TUTORIAL_STEPS = Config.TutorialDone

-- NOUVEAU BOUTON (retour de l'auteur 2026-12-01) : il apparaît en grand au milieu de l'écran puis file à sa
-- place, l'un après l'autre s'il y en a plusieurs (fin du tutoriel : Store, puis la carte).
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
	UIKit.sound("unlock", 1, 0.65)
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

-- (les notifications attendent la fin des apparitions de boutons)
function C.revealing()
	return revealRunning == true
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

-- ICÔNES SUR LES PANNEAUX DU MONDE (demande de l'auteur 2026-12-02 : les beaux emojis des packs partout) : tout texte
-- d'un BillboardGui / SurfaceGui du monde (stands, totem, foreuses, télé du gaming, file d'attente…) qui commence par un
-- emoji de UIKit.EMOJI_ICONS le montre en image, même quand le serveur change le texte. Le jeu charge la carte par
-- morceaux : branché aussi sur ce qui arrive ensuite. Panneau CRATE DROP : la caisse du jeu plutôt que le carton.
local WORLD_GLYPH_FORCE = { DropLabel = "box_Basic" }
local function worldGlyph(d)
	if not d:IsA("TextLabel") or d:GetAttribute("Glyphs") then
		return
	end
	if not (d:FindFirstAncestorWhichIsA("BillboardGui") or d:FindFirstAncestorWhichIsA("SurfaceGui")) then
		return
	end
	local force
	for name, key in WORLD_GLYPH_FORCE do
		if d:FindFirstAncestor(name) then
			force = key
		end
	end
	UIKit.glyphs(d, force)
end
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("TextLabel") then
		task.defer(worldGlyph, d) -- (une fois son texte et son parent posés)
	end
end)
task.spawn(function()
	for i, d in workspace:GetDescendants() do
		worldGlyph(d)
		if i % 2000 == 0 then
			task.wait()
		end
	end
end)

local refreshWorldIcons -- (icônes Prestige et labo de la partie gauche du terrain, plus bas)

-- PARTIE GAUCHE DU TERRAIN (demande de l'auteur 2026-12-01 : plus de boutons Research / Prestige à l'écran).
-- Chez soi seulement : 🔄 Prestige qui flotte au-dessus du totem du musée (barre vers le prix, « ! » et
-- pulsation quand il est possible ; le toucher ouvre le menu Prestige) et 🧪 au-dessus du labo (« ! »
-- quand une recherche est payable). Les pastilles d'amélioration des autres terrains sont coupées chez nous.
-- (Le jeu charge la carte par morceaux : les icônes sont recréées si leur support revient.)
local worldIcons = { prestige = nil, lab = nil, clicks = {} }
local function floatingIcon(name, emoji, color, label)
	local bb = UIKit.new("BillboardGui", { Name = name, Size = UDim2.fromScale(5.5, 7), LightInfluence = 0, MaxDistance = 160, Active = false })
	local disc = UIKit.new("Frame", {
		Name = "Disc", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(1, 0.7),
		SizeConstraint = Enum.SizeConstraint.RelativeXX, BackgroundColor3 = color, Parent = bb,
	})
	UIKit.corner(disc, 0.5)
	UIKit.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = disc })
	UIKit.label({ Name = "Icon", Text = emoji, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.72, 0.72), Parent = disc })
	local badge = UIKit.badge(disc)
	badge.Name = "Badge"
	badge.Text = "!"
	badge.TextColor3 = Color3.new(1, 1, 1)
	badge.Size = UDim2.fromScale(0.36, 0.36)
	badge.Position = UDim2.fromScale(0.88, 0.12)
	if label then
		UIKit.text({ Name = "Caption", Text = label, Outline = true, OutlinePx = 3, Max = 40, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.74), Size = UDim2.fromScale(1.2, 0.13), Parent = bb })
	end
	return bb, disc
end

refreshWorldIcons = function(st)
	local plot = myPlot()
	local wing = plot and plot:FindFirstChild("Wing")
	local lab = wing and wing:FindFirstChild("Lab")
	-- 🔄 Prestige (au-dessus du totem du musée, à gauche de l'entrée)
	local totem = plot and plot:FindFirstChild("Totem")
	local spot = totem and totem:FindFirstChild("PrestigeSpot")
	-- (plus d'icône 🔄 flottante au-dessus du totem, retour de l'auteur 2026-12-01 : le totem suffit)
	if spot then
		local click = spot:FindFirstChild("Click")
		if click and not worldIcons.clicks[click] then
			worldIcons.clicks[click] = click.MouseClick:Connect(function()
				if C.state and not C.busy then
					Build.deselect()
					Panels.open(C, "prestige")
				end
			end)
		end
	end
	-- 🧪 Labo
	local labIcon = lab and lab:FindFirstChild("LabIcon")
	if labIcon then
		local w = worldIcons.lab
		if not (w and w.bb.Parent == labIcon) then
			local bb, disc = floatingIcon("LabIconGui", "🧪", UIKit.Vivid.purple, nil)
			bb.Size = UDim2.fromScale(4.5, 4.5)
			disc.Size = UDim2.fromScale(1, 1)
			bb.Parent = labIcon
			TweenService:Create(bb, TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { StudsOffset = Vector3.new(0, 1, 0) }):Play()
			worldIcons.lab = { bb = bb, disc = disc }
		end
		worldIcons.lab.bb.Enabled = guide.icon ~= "🧪" -- (caché quand la flèche du chemin porte déjà le logo)
		local ready = (st.tutorial or 0) >= 4 and C.affordableNode(st) ~= nil
		worldIcons.lab.disc.Badge.Visible = ready
		UIKit.pulse(worldIcons.lab.disc, ready)
	end
	-- Pastilles d'amélioration des autres zones gaming : pas pour nous
	local plots = workspace:FindFirstChild("Plots")
	for _, other in plots and plots:GetChildren() or {} do
		local g = other:FindFirstChild("Wing") and other.Wing:FindFirstChild("Gaming")
		local pad = g and g:FindFirstChild("UpgradePad")
		local pr = pad and pad:FindFirstChild("UpgradePrompt")
		if pr and other ~= plot and pr.Enabled then
			pr.Enabled = false
		end
	end
end

local function refreshHud(st)
	local t = st.tutorial
	if not moneyWait then
		rollMoney(st.money - moneyHold)
	end
	researchLabel.Text = tostring(st.research)
	setTokens(tonumber(st.tokens) or 0)
	luckPct = st.effects and tonumber(st.effects.luck) or 0
	local boostLeft = tonumber(st.luckBoostLeft) or 0
	luckBoostEnd = boostLeft > 0 and os.clock() + boostLeft or 0
	local dailyLeft = tonumber(st.dailyLuckLeft) or 0
	dailyLuckEnd = dailyLeft > 0 and os.clock() + dailyLeft or 0
	updateLuckLabel()
	local friendBonus = st.effects and tonumber(st.effects.friendBonus) or 0
	friendsGap.Visible, friendsIcon.Visible, friendsLabel.Visible = friendBonus > 0, friendBonus > 0, friendBonus > 0
	friendsLabel.Text = ("+%d%%"):format(math.floor(friendBonus * 100 + 0.5))
	moneyPill.Visible = t >= 3
	researchPill.Visible = t >= 3
	tokenPill.Visible = t >= 3

	-- (Research et Prestige ne sont plus des boutons : labo et icône qui flotte, à gauche du musée)
	showButton(indexBtn, t >= 4)
	showButton(collectionBtn, t >= 4)
	showButton(questsBtn, t >= TUTORIAL_STEPS)
	local ready = 0
	for _, q in (st.quests and st.quests.list) or {} do
		if q.done then
			ready += 1
		end
	end
	questsBadge.Text = tostring(ready)
	questsBadge.Visible = ready > 0
	showButton(storeBtn, t >= TUTORIAL_STEPS)
	showButton(inviteBtn, t >= TUTORIAL_STEPS)
	showButton(magnetBtn, t >= TUTORIAL_STEPS)
	-- Aimant géant caché tant que le gamepass n'existe pas (retour de l'auteur 2026-12-01 : pas de bouton « Soon »)
	showButton(giantBtn, t >= TUTORIAL_STEPS and (GIANT.gamepassId > 0 or st.giantMagnet == true))
	-- Aimant à 5 niveaux : prix du niveau suivant, « MAX » au dernier
	-- (niveau qui attend un prestige : « 🔒 P2 », un niveau de plus par prestige)
	local nextMagnet = Config.Collect.magnet[(st.magnet or 0) + 1]
	if nextMagnet and (st.prestige or 0) < (nextMagnet.minPrestige or 0) then
		magnetBtn.Caption.Text = "🔒 P" .. nextMagnet.minPrestige
		nextMagnet = nil
	else
		magnetBtn.Caption.Text = nextMagnet and ("$" .. Config.Format(nextMagnet.price)) or "MAX"
	end
	giantBtn.Caption.Text = st.giantMagnet and "Collect" or (GIANT.gamepassId > 0 and UIKit.robux(GIANT.price) or "Soon")
	-- (l'aimant géant bat quand de l'argent attend sur les trésors)
	UIKit.pulse(giantBtn, st.giantMagnet == true and (st.bank or 0) > 0)
	-- (l'aimant payable bat dès qu'on peut s'offrir le niveau suivant)
	UIKit.pulse(magnetBtn, nextMagnet ~= nil and st.money >= nextMagnet.price)
	topBar.Visible = t >= 1

	refreshWorldIcons(st)
	-- Index : nombre d'objets trouvés pas encore regardés dans l'Index
	local unseen = 0
	for id in st.artifacts do
		if C.isUnseen(id) then
			unseen += 1
		end
	end
	indexBadge.Visible = unseen > 0
	indexBadge.Text = tostring(unseen)

	if t >= TUTORIAL_STEPS then
		if C.prestigeGuide(st) then
			setBanner(tutorialPicto(st), 0, 0) -- (Go Prestige : une seule étape, pas de points)
		else
			setBanner(tutorialPicto(st), st.tour or 0, Config.Tour.done - 1) -- (parcours après le prestige 1)
		end
	else
		setBanner(tutorialPicto(st), t + 1, TUTORIAL_STEPS)
	end

	-- Un seul « Dig » à la fois : le gros bouton n'apparaît que dans le bac de fouille ; ailleurs, le
	-- « Dig » de la barre y emmène. Au tout début, on apparaît devant le bac avec le tracé jaune.
	-- Pendant les étapes 1 à 5 du tutoriel, il reste caché : la consigne emmène ailleurs (un seul signal).
	-- Caché aussi quand on tient un objet ou une box : les boutons Place / Cancel prennent sa place.
	local canDig = C.inDig == true and (t == 0 or t >= Config.TutorialRedig) and not Build.active()
	digBtn.Visible = canDig
	hudReady = true
	UIKit.recolor(teleportButtons.dig, C.inDig and R.off or R.dig)

	local act = nextAction(st)
	C.nextAction = act
	UIKit.pulse(digBtn, act == "dig" and canDig)
	-- Un bouton qui a quelque chose à prendre ou à faire (pastille) bat (retour de l'auteur 2026-12-01)
	UIKit.pulse(indexBtn, indexBadge.Visible)
	UIKit.pulse(questsBtn, questsBadge.Visible and questsBtn.Visible)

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
	UIKit.pulse(teleportButtons.dig, (act == "dig" and not canDig) or ((act == "shop" or act == "daily") and farFromCenter))
	if C.busy then
		setGuide(nil) -- (roue d'une caisse : l'objet n'est pas encore montré, la consigne de le poser attend)
	elseif t == 0 or t == Config.TutorialRedig then
		setGuide(not C.inDig and digSite or nil) -- (le panneau du bac montre déjà « ⛏️ DIG » + coffre)
	elseif plot and act == "museumMenu" then
		-- Gestion du musée (dernière étape du tutoriel) : l'anneau du totem (y entrer ouvre My Museum) ; menu ouvert,
		-- plus de tracé (le projecteur montre la ligne Prestige)
		local totem = plot:FindFirstChild("Totem")
		local zone = totem and totem:FindFirstChild("ShopZone")
		setGuide((Panels.current() ~= "museum") and (zone and zone.PrimaryPart or (totem and totem:FindFirstChild("Pillar"))) or nil, { e = "🏛️", disc = UIKit.Vivid.orange })
	elseif plot and act == "practice" then
		-- Go Practice (parcours après le prestige 1) : la pastille « Unlock » tant que l'installation est verrouillée,
		-- puis le cercle autour du canapé de la zone gaming
		local gaming = plot:FindFirstChild("Wing") and plot.Wing:FindFirstChild("Gaming")
		local locked = type(st.practice) == "table" and st.practice.locked == true
		local pad = gaming and gaming:FindFirstChild("UpgradePad")
		local ring = gaming and gaming:FindFirstChild("SeatRing")
		if locked and pad then
			setGuide(pad, { e = "🎮" })
		else
			setGuide(ring and ring.PrimaryPart, { e = "🎮" })
		end
	elseif plot and act == "wish" then
		-- Tap the Visitor : tant que la leçon n'a pas commencé (loin du musée), le tracé mène dans le musée ;
		-- pendant la leçon, plus de tracé (le projecteur montre la bulle)
		local busyLesson = C.wishLesson or (C.lessonBubble and C.lessonBubble()) or (C.practiceSeated and C.practiceSeated())
		setGuide((not busyLesson) and plot:FindFirstChild("Floor") or nil, { e = "💬" })
	elseif plot and act == "prestige" then
		-- Go Prestige : l'anneau du totem du musée (y entrer ouvre My Museum, dont le bouton Prestige)
		local totem = plot:FindFirstChild("Totem")
		local zone = totem and totem:FindFirstChild("ShopZone")
		setGuide(zone and zone.PrimaryPart or (totem and totem:FindFirstChild("Pillar")), { e = "🔄", disc = UIKit.Vivid.orange })
	elseif plot and act == "research" then
		-- Do Research : l'anneau du labo (y entrer ouvre Research)
		local lab = plot:FindFirstChild("Wing") and plot.Wing:FindFirstChild("Lab")
		local zone = lab and lab:FindFirstChild("ShopZone")
		setGuide(zone and zone.PrimaryPart, { e = "🧪", disc = UIKit.Vivid.purple })
	elseif plot and (act == "collect" or ((st.bank or 0) > 0 and t == Config.TutorialDrill and st.money < (Config.DrillCost(1, 0) or 0))) then
		-- Collect Money (étape 6, retour de l'auteur 2026-12-01), ou pas encore de
		-- quoi payer la foreuse : le trésor qui porte le plus d'argent empilé (ou le premier posé)
		local best, bestBank = nil, -1
		for uid, p in st.placed do
			if (p.bank or 0) > bestBank then
				best, bestBank = uid, p.bank
			end
		end
		local items = plot:FindFirstChild("Items")
		local m = best and items and items:FindFirstChild(best)
		setGuide(m and m.PrimaryPart or plot:FindFirstChild("Floor"), { e = "💰" })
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
		-- (la flèche seule, plus de main 👆 au-dessus de la caisse prête : demande de l'auteur 2026-12-03)
		setGuide(target or (back and back:FindFirstChild("BoxDeposit")), nil)
	elseif plot and (act == "inventory" or t == 3) then
		local id = C.itemToPlace(st) or st.inventory[1]
		setGuide(plot:FindFirstChild("Floor"), (id and UIKit.icon(id)) and { img = id } or { img = "hud_museum" })
	elseif act == "daily" then
		local gift = map and map:FindFirstChild("Stalls") and map.Stalls:FindFirstChild("Daily")
		local zone = gift and gift:FindFirstChild("ShopZone")
		setGuide(zone and zone.PrimaryPart or (gift and gift:FindFirstChild("Gift")), { e = "🎁" })
	elseif plot and act == "drill" then
		local slots = back and back:FindFirstChild("DrillSlots")
		local d1 = slots and slots:FindFirstChild("D1")
		local rig = d1 and d1:FindFirstChild("Rig")
		setGuide(rig and rig:FindFirstChild("Sign") or d1, { e = "⚙️" }, rig and rig:FindFirstChild("PromptSpot"))
	elseif act == "upgrade" then
		-- Buy an Upgrade (parcours après le prestige 1) : la zone devant le stand Upgrades de la place
		local stall = map and map:FindFirstChild("Stalls") and map.Stalls:FindFirstChild("Upgrades")
		local zone = stall and stall:FindFirstChild("ShopZone")
		setGuide(zone and zone.PrimaryPart or (stall and stall:FindFirstChild("Counter")), { e = "⬆️" })
	else
		setGuide(nil)
	end
	-- Quand le chemin mène au labo, son logo 🧪 « ! » est posé sur la flèche : celui qui flotte se cache
	if worldIcons.lab then
		worldIcons.lab.bb.Enabled = guide.icon ~= "🧪"
	end
	-- (gestion du musée : anneau du totem à gauche de l'entrée, plus d'invite « Manage museum »)
	-- Loin de son musée avec quelque chose à y faire : le bouton « My Museum » clignote
	C.needMuseum = plot ~= nil and (act == "box" or act == "deposit" or act == "inventory")
	-- …et le toucher ouvre le menu Museum avec la bonne destination qui bat (pendant le tutoriel : y emmène
	-- directement) : la zone de dépôt pour une caisse, sinon le musée
	C.needMuseumTo = act == "inventory" and "museum" or "crates"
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
		-- (argent retenu : voir holdMoney)
		local delta = st.money - C.state.money
		local skip = math.min(delta, feedSkip)
		feedSkip -= skip
		delta -= skip
		if moneyWait then
			waitFeed += delta
		else
			feedMoney(delta)
		end
	end
	C.state = st
	C.stateClock = os.clock() -- (temps restant des bonus achetés : décompté depuis la réception)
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

-- Cadeau géant de la place (récompenses quotidiennes) : grosse pastille « ! » qui sautille au-dessus de
-- son panneau quand une récompense est à prendre (remplace la pastille de l'ancien bouton DAYPASS).
-- Dans PlayerGui : chacun voit son propre état ; la carte arrive par morceaux, l'ancre peut manquer.
local dailyBubble
local function updateDailyBubble()
	local st = C.state
	local ready = st ~= nil and st.tutorial >= Config.TutorialGift and st.daily ~= nil and st.daily.ready == true
	local map = workspace:FindFirstChild("Map")
	local stall = map and map:FindFirstChild("Stalls") and map.Stalls:FindFirstChild("Daily")
	local anchor = stall and stall:FindFirstChild("SignAnchor")
	if not dailyBubble then
		dailyBubble = Instance.new("BillboardGui")
		dailyBubble.Name = "DailyReady"
		dailyBubble.Size = UDim2.fromScale(4, 4)
		dailyBubble.StudsOffset = Vector3.new(0, 4.2, 0)
		dailyBubble.AlwaysOnTop = true
		dailyBubble.LightInfluence = 0
		dailyBubble.MaxDistance = 400
		local dot = UIKit.text({ Text = "!", Outline = true, OutlinePx = 3, Max = 200, BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(235, 45, 55), Size = UDim2.fromScale(1, 1), Parent = dailyBubble })
		UIKit.corner(dot, 1)
		UIKit.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = dot })
		TweenService:Create(dailyBubble, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { StudsOffset = Vector3.new(0, 5.4, 0) }):Play()
		dailyBubble.Parent = player:WaitForChild("PlayerGui")
	end
	dailyBubble.Adornee = anchor
	dailyBubble.Enabled = ready and anchor ~= nil
end

local autoCrate = false -- caisse du tutoriel déjà mise en main
task.spawn(function()
	while true do
		task.wait(0.25)
		updateDailyBubble()
		-- Tutoriel « Open the Crate » (retour de l'auteur 2026-12-01) : la caisse trouvée arrive directement dans la
		-- main, le tracé mène au dépôt derrière le musée (une seule fois : s'il la range, on ne la lui remet pas)
		if C.state and C.state.tutorial == 1 and not autoCrate and not C.busy and hud.Visible then
			autoCrate = Build.selectKind("b")
		end
		if C.state then
			refreshWorldIcons(C.state) -- (la carte arrive par morceaux : les icônes apparaissent dès que leur support est là)
		end
		-- Tracé : caché quand on est déjà tout près ; « My Museum » clignote quand on en est loin
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local plot = myPlot()
		if hrp and guide.target and guide.target.Parent then
			local near = (guide.target.Position - hrp.Position).Magnitude < (guide.target.Name == "Floor" and 40 or 12)
			Guide.setPathVisible(not near)
		end
		-- (le musée peut ne pas être chargé : le jeu charge la carte par morceaux)
		local floorPart = plot and plot:FindFirstChild("Floor")
		local far = hrp ~= nil and (floorPart == nil or (floorPart.Position - hrp.Position).Magnitude > 110)
		C.museumPulse = C.needMuseum == true and far == true
		UIKit.pulse(teleportButtons.museum, C.museumPulse)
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
		local places = stalls and hrp and stalls:GetChildren() or {}
		-- + le labo de SON terrain (anneau ShopZone, Panel = "research") et le totem de SON musée (Panel =
		-- "museum" : trésors exposés, ouvriers, prestige ; après le tutoriel)
		local plot = hrp and myPlot()
		local lab = plot and plot:FindFirstChild("Wing") and plot.Wing:FindFirstChild("Lab")
		if lab and C.state and C.state.tutorial >= 4 then
			table.insert(places, lab)
		end
		local totem = plot and plot:FindFirstChild("Totem")
		if totem and C.state and C.state.tutorial >= Config.TutorialMuseum then
			table.insert(places, totem)
		end
		for _, stall in places do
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
					shopZone.panel = panel -- (son d'ouverture joué par Panels.open)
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
	-- Après le tutoriel, DIG ouvre toujours la carte : on choisit le monde (ou on en débloque un) avant de
	-- creuser (décision de l'auteur 2026-12-01 : pas de bouton carte à part)
	if not fromMap and C.state.tutorial >= Config.TutorialMuseum then
		Build.deselect()
		Panels.open(C, "map")
		return
	end
	C.busy = true
	Panels.close(true)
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
	UIKit.sound("tabOpen") -- la fouille s'ouvre et se ferme comme un onglet (choix de l'auteur 2026-12-02)
	local ok, result = pcall(DigUI.run, C, info)
	if not ok then
		warn("[DigUI] " .. tostring(result))
	end
	UIKit.sound("tabClose")
	DigUI.restoreChat()
	Gamepad.unbind("PadDig") -- (filet : la fouille a pu s'arrêter sur une erreur)
	C.padDig = false
	C.busy = false
	C.quiet(5) -- (retour de l'auteur 2026-12-01 : une notification sortait dès la fin de la fouille)
	hud.Visible = true
	C.refresh()
	if ok and type(result) == "table" then
		local boxes, found = #(result.boxes or {}), result.artifacts or {}
		-- (pas de phrase dessous : les flèches au sol montrent où aller, retour de l'auteur 2026-12-01)
		if boxes > 0 then
			C.flyCrates(result.boxes, info.region or C.state.currentRegion)
		elseif #found > 0 then
			local def = Config.ArtifactsById[found[1].id]
			C.bigMessage(("%s %s!"):format(def and def.emoji or "✨", def and def.name or "New item"))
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
	C.busy = true
	local res, msg = Remotes.OpenDeposit:InvokeServer(model:GetAttribute("Uid"))
	if not res then
		C.busy = false
		C.toast(msg or "You can't open this crate", "error")
		return
	end
	C.showOpened(res)
end

-- Roulette + carte de l'objet obtenu (caisse posée prête, ou achetée au Crate Shop et ouverte au comptoir).
-- C.busy pendant l'animation ; une caisse (ou un trésor) en main est lâchée, elle reste dans la barre (2026-12-01).
function C.showOpened(res)
	C.busy = true
	if Build.active() then
		Build.deselect()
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
	C.quiet(3) -- (pas de notification dès la fermeture de la carte)
	hud.Visible = true
	C.refresh()
	-- Toujours devant le comptoir du Crate Shop : son menu revient (on peut en racheter une)
	local zone = shopZone.stall and shopZone.stall:FindFirstChild("ShopZone")
	if zone and zone:GetAttribute("Panel") == "crates" and not Panels.current() then
		Panels.open(C, "crates", true)
		if Panels.current() == "crates" then
			shopZone.panel = "crates"
		end
	end
end

function C.onVisitorClicked(model)
	if not model or not model:GetAttribute("Wish") or C.busy then
		return
	end
	local ok, amount = Remotes.ServeVisitor:InvokeServer(model)
	if ok then
		Guide.markActive() -- (bulle servie : le joueur fait quelque chose, pas de rappel d'inactivité)
		UIKit.sound("coin", 1, 0.6)
		C.toast(("😍 Happy visitor! +$%s and 2x money for %ds"):format(Config.Format(amount), Config.Museum.boostTime), "big")
	elseif type(amount) == "string" then
		C.toast(amount)
	end
end

digBtn.Activated:Connect(function()
	C.startDig()
end)
indexBtn.Activated:Connect(function()
	Panels.open(C, "index")
end)
collectionBtn.Activated:Connect(function()
	Panels.open(C, "collection")
end)
questsBtn.Activated:Connect(function()
	Panels.open(C, "quests")
end)
storeBtn.Activated:Connect(function()
	Panels.open(C, "store")
end)
inviteBtn.Activated:Connect(function()
	local SocialService = game:GetService("SocialService")
	local ok, can = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
	if ok and can then
		UIKit.sound("tabOpen", 1, 0.5)
		pcall(SocialService.PromptGameInvite, SocialService, player)
	else
		UIKit.shake(inviteBtn) -- (Studio, ou compte qui ne peut pas inviter)
	end
end)
-- Le bouton 🧲 ouvre le menu des aimants (demande de l'auteur 2026-12-02 : acheter, voir, choisir son aimant)
magnetBtn.Activated:Connect(function()
	if Panels.current() == "magnets" then
		Panels.close()
	else
		Panels.open(C, "magnets")
	end
end)
giantBtn.Activated:Connect(function()
	local id = GIANT.gamepassId
	if C.state and C.state.giantMagnet then
		local ok = Remotes:WaitForChild("CollectAll"):InvokeServer()
		if ok then
			UIKit.jump(giantBtn)
		else
			UIKit.shake(giantBtn)
		end
	elseif id > 0 then
		game:GetService("MarketplaceService"):PromptGamePassPurchase(player, id)
	else
		C.toast("🧲 Coming soon!")
	end
end)

-- RETOUR APRÈS UNE DÉCONNEXION (décisions de l'auteur 2026-12-01) : fenêtre « Welcome back! ». L'argent gagné hors
-- ligne est déjà empilé sur les trésors (state.offline = le total) : GO COLLECT ferme la fenêtre et emmène au musée pour
-- le ramasser à pied ; x2 (produit Robux Config.Offline.doubleProductId) le double et le met tout de suite dans la
-- poche. Fermer (X) = GO COLLECT.
local offlineUI
local function closeOffline()
	if offlineUI then
		offlineUI.root:Destroy()
		offlineUI = nil
	end
end
local function collectOffline()
	if not offlineUI or offlineUI.sending then
		return
	end
	offlineUI.sending = true
	local ok = Remotes:WaitForChild("ClaimOffline"):InvokeServer()
	closeOffline()
	if ok then
		UIKit.sound("success", 1, 0.7)
		Remotes.Teleport:InvokeServer("museum") -- (l'argent attend sur les trésors : on y va)
	end
end
local function showOffline(amount)
	if offlineUI then
		offlineUI.amount.Text = "$" .. Config.Format(amount)
		return
	end
	local root, content, close = UIKit.panel({ Name = "WelcomeBack", Title = "WELCOME BACK!", Size = UIKit.panelSize(0.42, 0.5), Parent = gui })
	root.ZIndex = 30
	UIKit.text({ Text = "💰", Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, 0.26), Max = 64, Parent = content })
	UIKit.text({ Text = "Your museum made", Position = UDim2.fromScale(0, 0.26), Size = UDim2.fromScale(1, 0.12), Max = 26, Parent = content })
	local amountLabel = UIKit.text({ Text = "$" .. Config.Format(amount), Outline = true, TextColor3 = UIKit.Theme.money,
		Position = UDim2.fromScale(0, 0.37), Size = UDim2.fromScale(1, 0.2), Max = 56, Parent = content })
	UIKit.text({ Text = "Go grab it on your treasures!", Position = UDim2.fromScale(0, 0.57), Size = UDim2.fromScale(1, 0.1),
		Max = 22, TextColor3 = UIKit.Theme.inkSoft, Parent = content })
	-- « GO COLLECT » (demande de l'auteur 2026-12-02) : le bouton ne ramasse rien, il emmène aux trésors
	local collectBtn = UIKit.roleButton({ Role = "ok", Text = "GO COLLECT", AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.26, 0.98), Size = UDim2.fromScale(0.46, 0.28), Parent = content })
	UIKit.minTouch(collectBtn)
	collectBtn.Activated:Connect(collectOffline)
	close.Activated:Connect(collectOffline)
	Gamepad.modal(root, collectOffline, function()
		return collectBtn
	end)
	-- x2 payant (demande de l'auteur 2026-12-02) : double l'argent hors ligne et le ramasse tout d'un coup (serveur :
	-- ProcessReceipt → closeOffline(data, true)). Toujours visible ; sans id de produit (0), l'achat ne s'ouvre pas.
	local x2 = UIKit.roleButton({ Role = "special", Text = "x2  " .. UIKit.robux(Config.Offline.doublePrice), AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.74, 0.98), Size = UDim2.fromScale(0.46, 0.28), Parent = content })
	UIKit.minTouch(x2)
	UIKit.pulse(x2, true)
	x2.Activated:Connect(function()
		if Config.Offline.doubleProductId > 0 then
			game:GetService("MarketplaceService"):PromptProductPurchase(player, Config.Offline.doubleProductId)
		end
	end)
	UIKit.popIn(root, 0.3)
	UIKit.sound("notify", 1, 0.6)
	offlineUI = { root = root, amount = amountLabel }
end
-- Ouverte dès que le serveur annonce de l'argent hors ligne (pas pendant une fouille ou une ouverture) ;
-- refermée quand il a été donné (COLLECT ou achat x2)
Remotes.State.OnClientEvent:Connect(function(st)
	local amount = tonumber(st.offline) or 0
	if amount > 0 and not C.busy then
		showOffline(amount)
	elseif amount <= 0 and offlineUI and not offlineUI.sending then
		closeOffline() -- (fermée par l'achat du x2 : l'argent est déjà dans la poche)
		UIKit.sound("coin", 1, 0.8)
	end
end)

-- RÉCOLTE : l'argent ramassé s'envole de chaque trésor vers le joueur (le serveur a déjà payé)
local coinTemplate = UIKit.new("Part", {
	Name = "Coin", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.18, 1.1, 1.1), Color = Color3.fromRGB(255, 200, 30),
	Material = Enum.Material.Neon, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
})
local function flyCoins(from, amount, uid)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	-- « +$X » collé au bord droit du socle, petit saut qui reste sous « Nom  Lv n » (Visuals.moneyPopPath,
	-- même trajet que le « +$ » des visiteurs ; retour de l'auteur 2026-12-03)
	local anchor = UIKit.new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.one * 0.2, CFrame = CFrame.new(from), Parent = workspace })
	local fromOff, toOff = Vector3.new(0, 1.5, 0), Vector3.new(0, 4, 0)
	local plot = uid and myPlot()
	local item = plot and plot:FindFirstChild("Items") and plot.Items:FindFirstChild(uid)
	local body = item and item.PrimaryPart
	local pFrom, pTo = Visuals.moneyPopPath(body)
	if pFrom then
		anchor.CFrame = body.CFrame
		fromOff, toOff = pFrom, pTo
	end
	local bb = UIKit.new("BillboardGui", { Size = Visuals.MONEY_POP_SIZE, StudsOffset = fromOff, AlwaysOnTop = true, LightInfluence = 0, Parent = anchor })
	local t = UIKit.text({ Text = "+$" .. Config.Format(amount), Outline = true, Max = 60, Size = UDim2.fromScale(1, 1), TextColor3 = UIKit.Theme.money, Parent = bb })
	TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = toOff }):Play()
	TweenService:Create(t, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 }):Play()
	game:GetService("Debris"):AddItem(anchor, 1)
	-- Pièces : petit bond hors du trésor puis filent vers le corps du joueur (l'aimant). Retour de l'auteur
	-- 2026-12-03 : elles sautaient de 2-3 studs et cachaient « Nom  Lv n » ; le nom doit rester lisible en toutes
	-- circonstances → bond de 0,3 à 0,7 stud, plutôt sur les côtés, et plafond sous le bas de l'étiquette.
	local capY = math.huge
	local tag = body and body:FindFirstChild("Level")
	if tag and tag:IsA("BillboardGui") then
		capY = body.Position.Y + tag.StudsOffset.Y - tag.Size.Y.Scale / 2 - coinTemplate.Size.Y / 2 - 0.2
	end
	local function under(p)
		return Vector3.new(p.X, math.min(p.Y, capY), p.Z)
	end
	for i = 1, 5 do
		local c = coinTemplate:Clone()
		-- lihfolk-ignore: paid-random-no-policy (hasard purement visuel des pièces ; la règle PolicyService est dans Panels)
		local start = under(from + Vector3.new(math.random() - 0.5, math.random() * 0.3, math.random() - 0.5))
		c.CFrame = CFrame.new(start) * CFrame.Angles(0, 0, math.pi / 2)
		c.Parent = workspace
		task.delay((i - 1) * 0.05, function()
			local up = under(start + Vector3.new(math.random() * 2.4 - 1.2, 0.3 + math.random() * 0.4, math.random() * 2.4 - 1.2))
			local t1 = TweenService:Create(c, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.new(up) * CFrame.Angles(0, 0, math.pi / 2) })
			t1:Play()
			t1.Completed:Wait()
			local target = hrp.Parent and hrp.Position or up
			local t2 = TweenService:Create(c, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(target), Size = c.Size * 0.4 })
			t2:Play()
			t2.Completed:Wait()
			c:Destroy()
		end)
	end
end
Remotes:WaitForChild("Collected").OnClientEvent:Connect(function(list)
	if type(list) ~= "table" then
		return
	end
	for _, e in list do
		if typeof(e.p) == "Vector3" and type(e.a) == "number" then
			flyCoins(e.p, e.a, type(e.u) == "string" and e.u or nil)
		end
	end
	UIKit.sound("coin", 1, 0.45)
end)

-- AIMANT : le corps du joueur devient l'aimant ; un anneau au sol (seulement pour soi) montre sa portée
-- quand on est dans son musée. (L'aimant géant prend tout l'étage : pas d'anneau.)
-- Disque très léger + bord lumineux en 40 segments (un disque seul ne se voyait presque pas sur le sol blanc)
-- (aimant à 5 niveaux : l'anneau est refait à la taille du niveau ; pas d'anneau au dernier, qui prend tout l'étage)
local magnetRing = UIKit.new("Model", { Name = "MagnetRing" })
local magnetRingRad = 0
local function buildMagnetRing(rad)
	magnetRingRad = rad
	magnetRing:ClearAllChildren()
	local ringColor = Color3.fromRGB(80, 200, 255)
	local function ringPart(props)
		props.Anchored, props.CanCollide, props.CanQuery, props.CanTouch, props.CastShadow = true, false, false, false, false
		props.Material, props.Color, props.Parent = Enum.Material.Neon, ringColor, magnetRing
		return UIKit.new("Part", props)
	end
	ringPart({ Name = "Disc", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, rad * 2, rad * 2), Transparency = 0.9, CFrame = CFrame.Angles(0, 0, math.pi / 2) })
	local n = 40
	for i = 1, n do
		local a = i / n * math.pi * 2
		ringPart({ Name = "Edge", Size = Vector3.new(0.35, 0.12, rad * 2 * math.pi / n + 0.1), Transparency = 0.25, CFrame = CFrame.Angles(0, a, 0) * CFrame.new(rad, 0.05, 0) })
	end
	magnetRing.WorldPivot = CFrame.new() -- (pas de PrimaryPart : le pivot est le centre, à plat)
end
game:GetService("RunService").RenderStepped:Connect(function()
	local st = C.state
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local level, giantOn = 0, false
	if st then
		level, giantOn = Config.MagnetInUse(st.magnet, st.magnetUse, st.giantMagnet) -- (aimant choisi dans le menu)
	end
	local lvl = Config.Collect.magnet[level]
	local rad = lvl and lvl.radius or 0
	if rad > 0 and rad ~= magnetRingRad then
		buildMagnetRing(rad)
	end
	local plot = rad > 0 and not giantOn and myPlot()
	local floor = plot and plot:FindFirstChild("Floor")
	local inside = false
	if floor and hrp then
		local lp = floor.CFrame:PointToObjectSpace(hrp.Position)
		inside = math.abs(lp.X) <= floor.Size.X / 2 + 4 and math.abs(lp.Z) <= floor.Size.Z / 2 + 4
	end
	if inside then
		-- au sol, sous les pieds (le centre du personnage est ~3 studs au-dessus)
		magnetRing:PivotTo(CFrame.new(hrp.Position - Vector3.new(0, 2.9, 0)) * CFrame.Angles(0, os.clock() * 0.6, 0))
		magnetRing.Parent = workspace
	elseif magnetRing.Parent then
		magnetRing.Parent = nil
	end
end)

-- (CAISSES DES FOREUSES : le petit sursaut côté client a été retiré le 2026-12-02. Retour de l'auteur : « à force
-- de gigoter, elles montent de plus en plus haut ». Cause : la position de départ était gardée dans une table à clés
-- faibles ; Roblox peut en jeter l'entrée alors que la caisse existe encore, et la caisse repartait de sa hauteur en
-- plein saut. Elles restent maintenant fixes, posées sur une plaque en fer : DrillService.renderPile.)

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
		UIKit.sound("whoosh", 1, 0.55)
	elseif msg then
		C.toast(msg, "error")
	end
end
for where, b in teleportButtons do
	b.Activated:Connect(function()
		-- My Museum (2026-12-03, demande de l'auteur) : ouvre le menu Museum (étages + zones) une fois le
		-- tutoriel fini, OÙ QU'ON SOIT sur la carte (retour de l'auteur 2026-12-03 : loin du musée, le bouton
		-- clignotait et téléportait direct, le menu ne s'ouvrait que dans le musée). Quand il clignote (caisse à
		-- poser ou à ouvrir, trésor à placer), le menu fait battre la bonne destination. Pendant le tutoriel, il
		-- emmène droit au musée (une étape de moins), ou là où il faut aller s'il clignote.
		if where == "museum" and C.state and C.state.tutorial >= TUTORIAL_STEPS then
			if Panels.current() == "teleport" then
				Panels.close()
			else
				Panels.teleportMenu(C)
			end
			return
		end
		if where == "museum" and C.museumPulse then
			C.teleport(C.needMuseumTo or "museum")
			return
		end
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
			-- (rien ici : on ouvre une caisse prête en restant appuyé dessus, doigt ou clic, géré dans Build)
		elseif cd.Name == "VisitorClick" then
			C.onVisitorClicked(part.Parent)
		end
	end)
end
-- Bulle d'envie cliquable (retour de l'auteur 2026-12-01) : une BillboardGui du monde ne reçoit pas les clics ;
-- on en met une copie dans PlayerGui (Adornee = le visiteur) avec un bouton invisible par-dessus.
local WISH_SEATED = 2 -- (1,4 pas assez visible, retour de l'auteur 2026-12-02)
local wishCopies = {} -- copie cliquable → { size, offset } d'origine
local wishSeated = false -- joueur assis sur son canapé de jeu (bulles agrandies)
local function sizeWish(copy, animate)
	local base = wishCopies[copy]
	if not base then
		return
	end
	local k = wishSeated and WISH_SEATED or 1
	local size = UDim2.new(base.size.X.Scale * k, base.size.X.Offset * k, base.size.Y.Scale * k, base.size.Y.Offset * k)
	-- le bas de la bulle reste au même endroit : on remonte le centre de la moitié de ce qu'elle grandit
	local offset = base.offset + Vector3.new(0, base.size.Y.Scale * (k - 1) / 2, 0)
	if animate then
		TweenService:Create(copy, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = size, StudsOffset = offset }):Play()
	else
		copy.Size, copy.StudsOffset = size, offset
	end
end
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
	btn.Selectable = false -- (manette : RT sert la bulle visée, voir plus bas)
	btn.Parent = copy
	btn.Activated:Connect(function()
		C.onVisitorClicked(visitor)
	end)
	bb.Enabled = false
	wishCopies[copy] = { size = copy.Size, offset = copy.StudsOffset, visitor = visitor }
	sizeWish(copy, false)
	copy.Parent = player:WaitForChild("PlayerGui")
	bb.AncestryChanged:Connect(function()
		if not bb:IsDescendantOf(workspace) then
			wishCopies[copy] = nil
			copy:Destroy()
		end
	end)
end
-- Bulles plus grosses quand le joueur est assis sur son canapé de jeu (demande de l'auteur 2026-12-02 : on les voit
-- et on les touche mieux de loin pendant l'entraînement). × WISH_SEATED, transition courte ; seulement pour ce joueur.
local function practiceSeated()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	return seat ~= nil and seat.Name == "PracticeSeat"
end
C.practiceSeated = practiceSeated
game:GetService("RunService").Heartbeat:Connect(function()
	local now = practiceSeated()
	if now ~= wishSeated then
		wishSeated = now
		if C.state then
			refreshHud(C.state) -- (parcours « Tap the Visitor » : assis = toucher les bulles, levé = retourner au canapé)
		end
		for copy in wishCopies do
			sizeWish(copy, true)
		end
	end
end)
-- MANETTE : RT sert le visiteur dont la bulle est la plus près du centre de l'écran (de près comme assis sur le
-- canapé de jeu) ; l'icône RT se pose sur cette bulle-là.
local padWish, padWishBadge = nil, nil
local function bestWish()
	local cam = workspace.CurrentCamera
	if not cam or C.busy or Panels.current() then
		return nil
	end
	local center = cam.ViewportSize / 2
	local best, bestD
	for copy, info in wishCopies do
		local body = copy.Adornee
		if copy.Parent and copy.Enabled and body and body.Parent and info.visitor:GetAttribute("Wish") then
			local p, onScreen = cam:WorldToViewportPoint(body.Position)
			if onScreen then
				local d = (Vector2.new(p.X, p.Y) - center).Magnitude
				if not bestD or d < bestD then
					best, bestD = copy, d
				end
			end
		end
	end
	return best
end
task.spawn(function()
	while true do
		task.wait(0.2)
		local target = Gamepad.active() and bestWish() or nil
		if target ~= padWish then
			padWish = target
			if padWishBadge then
				padWishBadge:Destroy()
				padWishBadge = nil
			end
			if target then
				padWishBadge = Gamepad.badge(target, Enum.KeyCode.ButtonR2, { size = 0.5, anchor = Vector2.new(0.5, 0.5), position = UDim2.fromScale(0.9, 0.1) })
			end
		end
	end
end)
Gamepad.bind("PadServe", { Enum.KeyCode.ButtonR2 }, function()
	local target = bestWish()
	local info = target and wishCopies[target]
	if info then
		C.onVisitorClicked(info.visitor)
		return true
	end
	return false
end, Enum.ContextActionPriority.Medium.Value)
for _, d in plotsFolder:GetDescendants() do
	hookClick(d)
	hookWish(d)
end
plotsFolder.DescendantAdded:Connect(function(d)
	hookClick(d)
	hookWish(d)
end)

-- LEÇON DE LA BULLE (tutoriel « Tap the Visitor », demande de l'auteur 2026-12-02 : le jeu s'arrête et on apprend à
-- toucher l'icône au-dessus des visiteurs, qui rapporte gros). Le serveur fige les visiteurs du musée (Hold) et donne
-- une envie au plus proche du joueur ; ici, le joueur ne peut plus bouger, la caméra glisse jusqu'à ce visiteur et le
-- projecteur du Guide assombrit l'écran sauf la bulle (C.spotTarget). Toucher la bulle (ou le visiteur) la sert :
-- l'étape avance et tout repart. C.wishLesson = { visitor, body } pendant la leçon.
local LESSON_CAM = "WishLessonCamera"
-- Joueur figé : vitesse et saut du Humanoid à 0 (marche au clavier, au joystick et à la manette ; le PlayerModule
-- n'est pas toujours dans PlayerScripts), rendus à la fin de la leçon
local function freezePlayer(on)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if on then
		if hum:GetAttribute("LessonWalk") == nil then
			hum:SetAttribute("LessonWalk", hum.WalkSpeed)
			hum:SetAttribute("LessonJump", hum.UseJumpPower and hum.JumpPower or hum.JumpHeight)
		end
		hum.WalkSpeed = 0
		if hum.UseJumpPower then
			hum.JumpPower = 0
		else
			hum.JumpHeight = 0
		end
		hum:Move(Vector3.zero)
	elseif hum:GetAttribute("LessonWalk") ~= nil then
		hum.WalkSpeed = hum:GetAttribute("LessonWalk")
		if hum.UseJumpPower then
			hum.JumpPower = hum:GetAttribute("LessonJump")
		else
			hum.JumpHeight = hum:GetAttribute("LessonJump")
		end
		hum:SetAttribute("LessonWalk", nil)
		hum:SetAttribute("LessonJump", nil)
	end
end
local function endWishLesson()
	if not C.wishLesson then
		return
	end
	C.wishLesson = nil
	game:GetService("RunService"):UnbindFromRenderStep(LESSON_CAM)
	workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	freezePlayer(false)
	C.refresh()
end
local function startWishLesson(visitor)
	local body = visitor:FindFirstChild("Body")
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not body or not hrp then
		return
	end
	if Panels.current() then
		Panels.close(true)
	end
	Build.deselect()
	freezePlayer(true)
	-- Caméra : du côté du joueur, un peu au-dessus, le visiteur et sa bulle au centre de l'écran
	local cam = workspace.CurrentCamera
	local from = cam.CFrame
	local focus = body.Position + Vector3.new(0, 3.1, 0) -- (la bulle au centre de l'écran : la flèche du projecteur ne cache pas le bandeau)
	local dir = (hrp.Position - body.Position) * Vector3.new(1, 0, 1)
	if dir.Magnitude < 1 then
		dir = -from.LookVector * Vector3.new(1, 0, 1)
	end
	if dir.Magnitude < 0.01 then
		dir = Vector3.new(0, 0, 1)
	end
	-- (tournée de 50° : le joueur, entre la caméra et le visiteur, ne le cache pas)
	dir = CFrame.Angles(0, math.rad(50), 0):VectorToWorldSpace(dir.Unit)
	local goal = CFrame.lookAt(focus + dir * 10 + Vector3.new(0, 3.5, 0), focus)
	local t0 = os.clock()
	C.wishLesson = { visitor = visitor, body = body }
	cam.CameraType = Enum.CameraType.Scriptable
	game:GetService("RunService"):BindToRenderStep(LESSON_CAM, Enum.RenderPriority.Camera.Value + 10, function()
		local a = math.clamp((os.clock() - t0) / 0.8, 0, 1)
		cam.CFrame = from:Lerp(goal, 1 - (1 - a) ^ 3)
	end)
	UIKit.sound("notify", 1, 0.6)
	C.refresh()
end
-- Rectangle du projecteur : la bulle au-dessus du visiteur (BillboardGui WishGui : 3,3 studs, 3,1 studs plus haut)
function C.wishSpot()
	local l = C.wishLesson
	return l and C.bubbleSpot(l.body) or nil
end
-- Leçon en cours sans écran figé (bulles 2 et 3 du tutoriel, étape « Tap the Visitor » du parcours après le
-- prestige 1, 2026-12-03) : le visiteur de son musée qui attend avec une bulle (le serveur le fige, Hold), le plus
-- proche du joueur
function C.lessonBubble()
	local st = C.state
	if not st or C.busy or not hud.Visible then
		return nil
	end
	local tutorialNext = st.tutorial == Config.TutorialWish and (st.wishTaps or 0) > 0
	local tour = st.tutorial >= Config.TutorialDone and (st.tour or 0) == Config.Tour.wish and practiceSeated()
	if not tutorialNext and not tour then
		return nil
	end
	local plot = myPlot()
	local folder = plot and plot:FindFirstChild("Visitors")
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local best, bestD
	for _, v in folder and folder:GetChildren() or {} do
		local body = v:FindFirstChild("Body")
		if body and v:GetAttribute("Wish") and body:GetAttribute("Hold") then
			local d = hrp and (body.Position - hrp.Position).Magnitude or 0
			if not bestD or d < bestD then
				best, bestD = body, d
			end
		end
	end
	return best
end
function C.bubbleSpot(body)
	local cam = workspace.CurrentCamera
	if not body or not body.Parent or not cam then
		return nil
	end
	local center = body.Position + Vector3.new(0, 3.1, 0)
	local a = cam:WorldToViewportPoint(center)
	local b = cam:WorldToViewportPoint(center + cam.CFrame.RightVector * 1.65)
	local r = (Vector2.new(b.X, b.Y) - Vector2.new(a.X, a.Y)).Magnitude
	local side = math.max(60, r * 2.5)
	return { world = center, size = Vector2.new(side, side) }
end
task.spawn(function()
	while true do
		task.wait(0.2)
		local st = C.state
		local active = st ~= nil and st.tutorial == Config.TutorialWish and (st.wishTaps or 0) == 0 -- (1re bulle seulement)
		if C.wishLesson then
			local v = C.wishLesson.visitor
			if not active or not v.Parent or not v:GetAttribute("Wish") then
				endWishLesson()
			end
		elseif active and not C.busy and hud.Visible then
			local plot = myPlot()
			local folder = plot and plot:FindFirstChild("Visitors")
			for _, v in folder and folder:GetChildren() or {} do
				local body = v:FindFirstChild("Body")
				if v:GetAttribute("Wish") and body and body:GetAttribute("Hold") then
					startWishLesson(v)
					break
				end
			end
		end
	end
end)

-- Bulle à toucher hors de l'écran (bulles 2 et 3 du tutoriel, et surtout l'étape « Tap the Visitor » du parcours :
-- assis sur le canapé, la caméra regarde la télé et les visiteurs sont dans le dos ; test du 2026-12-03) : la caméra
-- se tourne en 0,6 s vers la bulle, une fois par bulle, puis le joueur la reprend (caméra de Roblox inchangée).
local TURN_CAM = "WishTurnCamera"
local RunServiceTurn = game:GetService("RunService")
local turnedTo = setmetatable({}, { __mode = "k" }) -- [corps du visiteur] = true : déjà montré
task.spawn(function()
	while true do
		task.wait(0.3)
		-- (pas sur le canapé : la caméra fixe de Gamer montre déjà le musée et ses bulles, 2026-12-03)
		local body = not C.wishLesson and not Panels.current() and not practiceSeated() and C.lessonBubble and C.lessonBubble()
		local cam = workspace.CurrentCamera
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if body and cam and hrp and not turnedTo[body] then
			local target = body.Position + Vector3.new(0, 3.1, 0)
			local pt, onScreen = cam:WorldToViewportPoint(target)
			local vp = cam.ViewportSize
			local inside = onScreen and pt.X > vp.X * 0.1 and pt.X < vp.X * 0.9 and pt.Y > vp.Y * 0.1 and pt.Y < vp.Y * 0.9
			turnedTo[body] = true
			if not inside then
				local dir = (target - hrp.Position) * Vector3.new(1, 0, 1)
				if dir.Magnitude > 1 then
					-- (tournée de 25° et haute de 14 studs : le joueur, assis devant, passe sous la bulle et ne la cache pas)
					dir = CFrame.Angles(0, math.rad(25), 0):VectorToWorldSpace(dir.Unit)
					local from = cam.CFrame
					local goal = CFrame.lookAt(hrp.Position - dir * 14 + Vector3.new(0, 14, 0), target)
					local t0 = os.clock()
					RunServiceTurn:BindToRenderStep(TURN_CAM, Enum.RenderPriority.Camera.Value + 10, function()
						local k = math.clamp((os.clock() - t0) / 0.6, 0, 1)
						cam.CFrame = from:Lerp(goal, 1 - (1 - k) ^ 3)
						if k >= 1 then
							RunServiceTurn:UnbindFromRenderStep(TURN_CAM)
						end
					end)
				end
			end
		end
	end
end)

-- Ascenseur : la plateforme ouvre le menu des étages
game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
	if prompt.Name == "ElevatorPrompt" and not C.busy then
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

-- Toits : effacés (pour nous seulement) quand on est dessous ET que la caméra passe au-dessus du plafond, pour voir
-- le musée de haut. Caméra sous le plafond (dans l'étage) : le toit reste plein (retour de l'auteur, 2026-12-03 :
-- « le toit est visible mais pas depuis l'étage »). Effacé, il emporte les plafonniers du dernier étage, qui sinon
-- flottent dans le ciel.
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
local ROOF_PARTS = { Panel = 0.85, Rim = 0.85, Ceiling = 0.85, Lamp = 1 }
local function updateRoofs(pos, camPos)
	for roof, hidden in roofs do
		local size = roof:GetAttribute("RoofSize")
		local pivot = roof:GetPivot()
		local p = pivot:PointToObjectSpace(pos)
		local under = math.abs(p.X) < size.X / 2 and math.abs(p.Z) < size.Z / 2 and p.Y < 0
		-- (le plafond commence 1,2 sous le repère du toit : voir MuseumService, ÉTAGES)
		local hide = under and pivot:PointToObjectSpace(camPos).Y > -1.2
		if hide ~= hidden then
			roofs[roof] = hide
			for _, part in roof:GetDescendants() do
				local t = part:IsA("BasePart") and ROOF_PARTS[part.Name]
				-- plafonniers : seulement ceux du dernier étage (juste sous le toit)
				if t and (part.Name ~= "Lamp" or pivot:PointToObjectSpace(part.Position).Y > -3) then
					part.LocalTransparencyModifier = hide and t or 0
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
		updateRoofs(hrp.Position, workspace.CurrentCamera.CFrame.Position)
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
C.Panels = Panels
Build.init(C)
C.digBtn, C.topBar, C.teleportButtons = digBtn, topBar, teleportButtons

-- PROJECTEUR DU TUTORIEL (demande de l'auteur 2026-12-01) : à chaque fois qu'il faut toucher quelque chose,
-- l'écran s'assombrit sauf cette chose et une flèche pointe dessus (module Guide). Ce qu'il faut toucher :
-- DIG (0, 9) ou « GO DIG » loin du bac (9) ; la case de la caisse puis l'invite « Drop » (1) ; la caisse
-- prête (2) ; la case de l'objet puis Place (3) ; dans les menus : la recherche puis Buy (4), l'amélioration
-- (5), Claim (7) ; l'invite de la foreuse 1 (8). Rien après le tutoriel.
local function promptSpot(pr)
	local where = pr.Parent
	if where and where:IsA("Attachment") then
		where = where.WorldPosition
	end
	-- Taille de la vraie invite (Roblox la dessine dans PlayerGui.ProximityPrompts, centrée sur son support)
	local size = Vector2.new(150, 75)
	local holder = player.PlayerGui:FindFirstChild("ProximityPrompts")
	for _, bb in holder and holder:GetChildren() or {} do
		if bb:IsA("BillboardGui") and bb.Adornee == pr.Parent and bb.AbsoluteSize.X > 0 then
			size = bb.AbsoluteSize
		end
	end
	return { world = where, size = size + Vector2.new(16, 16), offset = pr.UIOffset }
end
local function within(part, dist)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return part ~= nil and hrp ~= nil and (part.Position - hrp.Position).Magnitude < dist
end
-- Étapes du tutoriel dont le but est loin (retour de l'auteur 2026-12-01 : montrer qu'on peut s'y téléporter
-- avec les boutons du haut) : « My Museum » si le but est sur son terrain et qu'on n'y est pas, « GO DIG » s'il
-- est sur la place (stand Upgrades, cadeau) et qu'on en est loin.
local function teleportHint(t, plot)
	if not topBar.Visible or not plot then
		return nil
	end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local floor = plot:FindFirstChild("Floor")
	if not hrp or not floor then
		return nil
	end
	local museumSteps = { [4] = true, [Config.TutorialWish] = true, [Config.TutorialDrill] = true, [Config.TutorialMuseum] = true }
	if museumSteps[t] then
		-- Sur son terrain : repère du sol, terrain de 126 × 145 autour de (13, 27)
		local v = floor.CFrame:PointToObjectSpace(hrp.Position)
		if math.abs(v.X - 13) > 70 or math.abs(v.Z - 27) > 80 then
			return teleportButtons.museum
		end
	elseif t == Config.TutorialGift then
		local map = workspace:FindFirstChild("Map")
		local site = map and map:FindFirstChild("DigSite")
		if site and (site:GetPivot().Position - hrp.Position).Magnitude > 120 then
			return teleportButtons.dig
		end
	end
	return nil
end

function C.spotTarget()
	local st = C.state
	if not st or C.busy or not hud.Visible then
		return nil
	end
	-- Étape « Claim the Gift » : un 🎁 sur GO DIG (le cadeau géant est sur la place) pour que le lien se voie
	-- (playtest 2026-12-01 : « GO DIG » pour aller chercher un cadeau ne se comprenait pas)
	local digTp = teleportButtons.dig
	if digTp then
		local badge = digTp:FindFirstChild("GiftBadge")
		if not badge then
			badge = UIKit.label({
				Name = "GiftBadge", Text = "🎁", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.99, 0.05),
				Size = UDim2.fromScale(0.85, 0.85), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 20, Parent = digTp,
			})
		end
		badge.Visible = st.tutorial == Config.TutorialGift
	end
	-- Leçon de la bulle : tout l'écran assombri sauf la bulle du visiteur
	if C.wishLesson then
		return C.wishSpot()
	end
	-- Bulles suivantes de la leçon et étape « Tap the Visitor » du parcours : anneau + flèche sur la bulle la plus
	-- proche, sans assombrir l'écran (le jeu continue)
	local bubble = not Panels.current() and C.lessonBubble and C.lessonBubble()
	if bubble then
		return C.bubbleSpot(bubble), true
	end
	-- Go Prestige (suite du parcours) : dans My Museum puis dans Prestige, le bouton à toucher
	if C.prestigeGuide(st) then
		return Panels.current() and Panels.guideTarget(C) or nil
	end
	if st.tutorial < TUTORIAL_STEPS and not Panels.current() then
		local hint = teleportHint(st.tutorial, myPlot())
		if hint then
			return hint
		end
	end
	local t = st.tutorial
	if t >= TUTORIAL_STEPS then
		return nil
	end
	if Panels.current() then
		return Panels.guideTarget(C) -- (le menu sait quel bouton toucher)
	end
	local plot = myPlot()
	local back = plot and plot:FindFirstChild("Backroom")
	if t == 0 or t == Config.TutorialRedig then
		if digBtn.Visible then
			return digBtn
		end
		local map = workspace:FindFirstChild("Map")
		local site = map and map:FindFirstChild("DigSite")
		if t ~= 0 and topBar.Visible and site and not within(site, 90) then
			return teleportButtons.dig
		end
	elseif t == 1 or t == 3 then
		if Build.active() then
			-- Le cube où poser (plus de bouton Place : on touche le cube, retour de l'auteur 2026-12-02) ;
			-- Place the Treasure sans assombrir l'écran (retour de l'auteur 2026-12-01)
			local action = t == 1 and "Drop" or "Place"
			local pr = Guide.shownPrompt(function(p)
				return p.ActionText == action
			end)
			return pr and promptSpot(pr) or nil, t == 3
		end
		-- Pas encore en main : près de l'endroit où la poser, la case de la barre qui la contient
		local zone = t == 1 and back and back:FindFirstChild("BoxDeposit") or (plot and plot:FindFirstChild("Floor"))
		if within(zone, t == 1 and 35 or 60) then
			return Build.slotButton(t == 1 and "b" or "i"), t == 3
		end
	elseif t == 2 then
		local deps = back and back:FindFirstChild("Deposits")
		for _, m in deps and deps:GetChildren() or {} do
			if m:IsA("Model") and m:GetAttribute("Ready") and m.PrimaryPart and within(m.PrimaryPart, 45) then
				return { world = m }
			end
		end
	elseif t == Config.TutorialDrill then
		local pr = Guide.shownPrompt(function(p)
			return p.Name == "BuyPrompt" and p:GetAttribute("DrillIndex") == 1 and plot ~= nil and p:IsDescendantOf(plot)
		end)
		return pr and promptSpot(pr) or nil
	end
	return nil
end
Guide.init(C)
Gamepad.init(C)
Gamepad.setHud(hud, digBtn)
Gamepad.setBlocked(function()
	return C.padDig == true
end)
Gamer.init(C) -- (canapé de la zone gaming : bouton EXIT, animation « il joue »)
require(script:WaitForChild("Boss")).init(C) -- (compteur 🎮 en bas à droite, écrans et combats de l'arène des boss)
require(script:WaitForChild("Favorite")).init(C) -- (demande de favori aux moments forts, après Guide : C.screenBusy)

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
-- Le gros bouton DIG se pose au-dessus de la barre d'objets, un peu rehaussé (retour de l'auteur 2026-12-01)
local hotbar = hud:WaitForChild("Hotbar")
local function placeDig()
	digBtn.Position = UDim2.new(0.5, 0, 1, -(hotbar.AbsoluteSize.Y + 14 + gui.AbsoluteSize.Y * 0.05))
end
hotbar:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeDig)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeDig)
placeDig()

-- Caméra et déplacements : ceux de Roblox par défaut (décision de l'auteur, 2026-11-30). Plus de sprint
-- (bouton 🏃 et Maj retirés, décision de l'auteur 2026-12-03) : une seule vitesse, Config.Move.walkSpeed.
local function applySpeed()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		local speed = Config.Move.walkSpeed
		if hum:GetAttribute("LessonWalk") ~= nil then
			hum:SetAttribute("LessonWalk", speed) -- (joueur figé par la leçon de la bulle : vitesse rendue après)
		else
			hum.WalkSpeed = speed
		end
	end
end
-- Pas de saut automatique au téléphone (retour de l'auteur 2026-12-02) : en s'approchant d'une caisse ou d'un
-- socle, Roblox faisait sauter le personnage dessus. Comme dans Minecraft : on y monte en sautant (bouton
-- Saut), pas en marchant contre.
player.AutoJumpEnabled = false
local function noAutoJump(char)
	local hum = char:WaitForChild("Humanoid", 5)
	if hum then
		hum.AutoJumpEnabled = false
	end
end
if player.Character then
	task.spawn(noAutoJump, player.Character)
end
player.CharacterAdded:Connect(function(char)
	noAutoJump(char)
	applySpeed()
end)
applySpeed()
