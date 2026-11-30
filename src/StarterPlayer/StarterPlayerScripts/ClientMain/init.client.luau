--[[
	Fouilles & Musée — client : HUD, onboarding, caméra du musée, clics sur socles et visiteurs.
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

local colors = UIKit.Colors
local C = {
	player = player, Config = Config, Remotes = Remotes, UIKit = UIKit,
	DigUI = DigUI, BoxUI = BoxUI, Panels = Panels,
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

-- MONNAIES (en haut à droite, gros chiffres vifs à contour) ---------------------
local T, R = UIKit.Theme, UIKit.Role
local wallet = UIKit.new("Frame", {
	Name = "Wallet", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(0.985, 0.015),
	Size = UDim2.fromScale(0.42, 0.3), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Right,
	Padding = UDim.new(0.02, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = wallet,
})
local moneyPill, moneyLabel = UIKit.counter({ Name = "Money", Icon = "💵", Text = "$0", Color = T.money, Height = 0.4, Max = 58, OutlinePx = 4, LayoutOrder = 1, Parent = wallet })
local incomePill, incomeLabel = UIKit.counter({ Name = "Income", Text = "+$0/s", Color = T.money, Height = 0.17, Max = 26, LayoutOrder = 2, Parent = wallet })
local researchPill, researchLabel = UIKit.counter({ Name = "Research", Icon = "🔬", Text = "0", Color = Color3.fromRGB(80, 210, 255), Height = 0.19, Max = 30, LayoutOrder = 3, Parent = wallet })
local permitPill, permitLabel = UIKit.counter({ Name = "Permits", Icon = "📜", Text = "0", Color = Color3.fromRGB(255, 110, 170), Height = 0.17, Max = 28, LayoutOrder = 4, Parent = wallet })

local moneyValue = Instance.new("NumberValue")
moneyValue.Changed:Connect(function(v)
	moneyLabel.Text = "$" .. Config.Format(v)
end)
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

-- BARRE DE TÉLÉPORTATION (en haut au centre) ------------------------------------
local topBar = UIKit.new("Frame", { Name = "TeleportBar", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.015), Parent = hud })
UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0.025, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = topBar,
})
local teleportButtons = {}
for order, d in { { "dig", "dig", "⛏️ Dig", 0.29 }, { "museum", "go", "🏛️ My Museum", 0.38 }, { "shops", "special", "🛒 Shops", 0.29 } } do
	local b = UIKit.roleButton({ Name = d[1], Role = d[2], Text = d[3], Size = UDim2.fromScale(d[4], 1), LayoutOrder = order, Parent = topBar })
	UIKit.minTouch(b)
	teleportButtons[d[1]] = b
end

-- BANDEAU D'AIDE (sous la barre : gros texte cyan à contour sur bande sombre) ----
local banner = UIKit.new("Frame", {
	Name = "Banner", BackgroundColor3 = Color3.fromRGB(16, 18, 50), BackgroundTransparency = 0.45, BorderSizePixel = 0,
	AnchorPoint = Vector2.new(0.5, 0), Visible = false, Parent = hud,
})
UIKit.corner(banner, 0.25)
local bannerText = UIKit.text({
	Text = "", Outline = true, OutlinePx = 3.5, Max = 40, TextColor3 = Color3.fromRGB(0, 240, 255),
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.94, 0.8), Parent = banner,
})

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
	local barW = math.clamp(vp.X - 2 * hudW - 20, 260, vp.X * 0.52)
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
	topBar.Position = UDim2.new(0, center, 0.015, 0)
	banner.Size = UDim2.fromOffset(bannerW, vp.Y * (compact and 0.11 or 0.075))
	banner.Position = UDim2.new(0, center, 0.015, barH + vp.Y * 0.015)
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
	CellSize = UDim2.fromScale(0.31, 0.47), CellPadding = UDim2.fromScale(0.035, 0.06), StartCorner = Enum.StartCorner.TopRight,
	HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Parent = side,
})

local function sideButton(emoji, text, color, order)
	local b = UIKit.chunky({ Name = text, Color = color, LayoutOrder = order, Round = 0.25, StrokePx = 3, Parent = side })
	UIKit.label({ Text = emoji, Position = UDim2.fromScale(0.15, 0.05), Size = UDim2.fromScale(0.7, 0.6), Parent = b })
	UIKit.text({ Text = text, Outline = true, Max = 20, Position = UDim2.fromScale(-0.08, 0.64), Size = UDim2.fromScale(1.16, 0.33), Parent = b })
	return b, UIKit.badge(b)
end

local researchBtn, researchBadge = sideButton("🔬", "Research", R.go, 1)
local indexBtn, indexBadge = sideButton("📖", "Index", R.ok, 2)
local boxBtn, boxBadge = sideButton("📦", "Boxes", R.dig, 3)
local mapBtn, mapBadge = sideButton("🗺️", "Map", Color3.fromRGB(180, 70, 255), 4)
local shopBtn, shopBadge = sideButton("🏛️", "Museum", Color3.fromRGB(255, 70, 170), 5)

-- BOUTIQUE + AMIS (à gauche, au-dessus de la zone du joystick) ---------------------
local social = UIKit.new("Frame", {
	Name = "Social", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromScale(0.015, 0.3),
	Size = UDim2.fromScale(0.38, 0.27), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.new("UIListLayout", { Padding = UDim.new(0.08, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = social })

local function wideButton(emoji, text, color, order)
	local b = UIKit.chunky({ Name = text, Color = color, Size = UDim2.fromScale(1, 0.46), LayoutOrder = order, Round = 0.3, Parent = social })
	UIKit.label({ Text = emoji, Position = UDim2.fromScale(0.05, 0.14), Size = UDim2.fromScale(0.26, 0.72), Parent = b })
	UIKit.text({ Text = text, Outline = true, OutlinePx = 3, Max = 32, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.32, 0.18), Size = UDim2.fromScale(0.64, 0.64), Parent = b })
	return b
end
local storeBtn = wideButton("⭐", "STORE", R.special, 1)
local friendsBtn = wideButton("👥", "FRIENDS", R.go, 2)

-- BOUTON CREUSER ----------------------------------------------------------
local digBtn = UIKit.chunky({
	Name = "Dig", Color = R.dig, AnchorPoint = Vector2.new(0.5, 1), Round = 0.35, StrokePx = 4,
	Position = UDim2.fromScale(0.5, 0.965), Size = UDim2.fromScale(0.56, 0.14), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.text({ Text = "⛏️ DIG", Outline = true, OutlinePx = 3.5, Max = 54, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.88, 0.7), Parent = digBtn })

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

-- SALLE D'ACCUEIL (objets à poser) ---------------------------------------------
local inv = UIKit.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.815), Size = UDim2.fromScale(1.05, 0.16),
	SizeConstraint = Enum.SizeConstraint.RelativeYY, BackgroundColor3 = Color3.fromRGB(16, 18, 50), BackgroundTransparency = 0.35, Visible = false, Parent = hud,
})
UIKit.corner(inv, 0.18)
UIKit.text({
	Text = "🏛️ Lobby · tap an item, then a pedestal", Outline = true, Max = 22, Size = UDim2.fromScale(0.96, 0.26),
	Position = UDim2.fromScale(0.02, 0.03), Parent = inv,
})
local invScroll = UIKit.new("ScrollingFrame", {
	BackgroundTransparency = 1, Position = UDim2.fromScale(0.02, 0.31), Size = UDim2.fromScale(0.96, 0.66),
	ScrollBarThickness = 4, ScrollingDirection = Enum.ScrollingDirection.X, AutomaticCanvasSize = Enum.AutomaticSize.X,
	CanvasSize = UDim2.new(0, 0, 0, 0), BorderSizePixel = 0, Parent = inv,
})
UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder,
	VerticalAlignment = Enum.VerticalAlignment.Center, Parent = invScroll,
})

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
		BackgroundColor3 = Color3.fromRGB(16, 18, 50), LayoutOrder = toastCount, Parent = toastHolder,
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

-- AIDES -------------------------------------------------------------------------
local function myPlot()
	local st = C.state
	if not st or st.plotIndex == 0 then
		return nil
	end
	return workspace.Plots:FindFirstChild("Plot" .. st.plotIndex)
end
C.myPlot = myPlot

function C.nodeAvailable(st, n)
	if st.nodes[n.id] then
		return false
	end
	for _, r in n.requires do
		if not st.nodes[r] then
			return false
		end
	end
	return true
end

function C.affordableNode(st)
	for _, n in Config.Nodes do
		if C.nodeAvailable(st, n) and (st[n.currency] or 0) >= n.cost then
			return n
		end
	end
	return nil
end

function C.totalBoxes(st)
	local t = 0
	for _, c in st.boxes do
		t += c
	end
	return t
end

local function freePedestal(st)
	for i = 1, st.pedestals do
		if not st.displayed[tostring(i)] then
			return i
		end
	end
	return nil
end

-- Un seul signal fort à la fois
local function nextAction(st)
	local t = st.tutorial
	if t == 0 or t == 3 then
		return "dig"
	elseif t == 1 then
		return "inventory"
	elseif t == 2 then
		return "research"
	elseif t == 4 then
		return "box"
	end
	if #st.inventory > 0 and freePedestal(st) then
		return "inventory"
	end
	if C.totalBoxes(st) > 0 then
		return "box"
	end
	if C.affordableNode(st) then
		return "research"
	end
	if st.pedestals < Config.Museum.maxPedestals and st.money >= st.nextPedestalCost then
		return "shop"
	end
	local nextRegion = Config.Regions[#st.regions + 1]
	if nextRegion and st.money >= nextRegion.unlockCost then
		return "map"
	end
	return "dig"
end

-- Flèche lumineuse au sol (onboarding)
local guide = {}
local function setGuide(target)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if guide.target == target and guide.hrp == hrp and (target == nil or (guide.beam and guide.beam.Parent)) then
		return
	end
	for _, o in { guide.beam, guide.a0, guide.a1, guide.arrow } do
		if o then
			o:Destroy()
		end
	end
	guide = { target = target, hrp = hrp }
	if not target or not hrp then
		return
	end
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, -2.6, 0)
	a0.Parent = hrp
	local a1 = Instance.new("Attachment")
	a1.Parent = target
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(Color3.fromRGB(255, 225, 70))
	beam.Width0 = 1.2
	beam.Width1 = 1.2
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.Transparency = NumberSequence.new(0.2)
	beam.Parent = hrp
	local arrow = Instance.new("BillboardGui")
	arrow.Size = UDim2.new(4, 0, 4, 0)
	arrow.StudsOffset = Vector3.new(0, 6, 0)
	arrow.AlwaysOnTop = true
	arrow.LightInfluence = 0
	arrow.Parent = target
	UIKit.label({ Text = "⬇️", Size = UDim2.fromScale(1, 1), Parent = arrow })
	TweenService:Create(arrow, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { StudsOffset = Vector3.new(0, 8, 0) }):Play()
	guide = { target = target, hrp = hrp, beam = beam, a0 = a0, a1 = a1, arrow = arrow }
end

-- Socles qui brillent quand un objet est sélectionné
local highlights = {}
local highlightKey = ""
local function refreshHighlights()
	local st, plot = C.state, myPlot()
	local key = st and (tostring(C.selected) .. "|" .. st.pedestals .. "|" .. tostring(st.tutorial == 1) .. "|" .. tostring(plot)) or ""
	if key == highlightKey then
		return
	end
	highlightKey = key
	for _, h in highlights do
		h:Destroy()
	end
	table.clear(highlights)
	if not st or not plot then
		return
	end
	for i = 1, st.pedestals do
		if C.selected ~= nil or (st.tutorial == 1 and i == 1) then
			local ped = plot.Pedestals:FindFirstChild("P" .. i)
			if ped then
				local h = Instance.new("Highlight")
				h.FillColor = Color3.fromRGB(255, 230, 90)
				h.OutlineColor = Color3.new(1, 1, 1)
				h.FillTransparency = 0.6
				h.Adornee = ped
				h.Parent = ped
				TweenService:Create(h, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { FillTransparency = 0.2 }):Play()
				table.insert(highlights, h)
			end
		end
	end
end
C.refreshHighlights = refreshHighlights

-- RAFRAÎCHISSEMENT -------------------------------------------------------------
local TUTORIAL_TEXT = {
	[0] = "⛏️ Tap DIG for your first dig!",
	[1] = "🎮 Tap your item, then the glowing pedestal!",
	[2] = "💰 Visitors pay to see it! Open Research 🔬",
	[3] = "⛏️ Your shovel is stronger: dig out a whole box!",
	[4] = "📦 Open your box!",
}

local boostEnd = 0
local lastIncome = 0
local invKey = ""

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

local function refreshInventory(st)
	inv.Visible = #st.inventory > 0 and st.tutorial >= 1
	if C.selected and not table.find(st.inventory, C.selected) then
		C.selected = nil
	end
	local parts = {}
	for _, id in st.inventory do
		table.insert(parts, id .. ":" .. st.artifacts[id].level)
	end
	local key = table.concat(parts, ",") .. "|" .. tostring(C.selected) .. "|" .. tostring(C.nextAction == "inventory") .. "|" .. invScroll.AbsoluteSize.Y
	if key == invKey then
		return
	end
	invKey = key
	for _, c in invScroll:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local px = math.max(30, invScroll.AbsoluteSize.Y - 8)
	for i, id in st.inventory do
		local def = Config.ArtifactsById[id]
		local rar = Config.Rarity[def.rarity]
		local selected = C.selected == id
		local slot = UIKit.new("TextButton", {
			Text = "", AutoButtonColor = true, BackgroundColor3 = rar.color,
			Size = UDim2.fromOffset(px, px), LayoutOrder = i, Parent = invScroll,
		})
		UIKit.corner(slot, 0.2)
		UIKit.stroke(slot, selected and Color3.new(1, 1, 1) or UIKit.Theme.outline, UIKit.px(selected and 4.5 or 3))
		UIKit.label({ Text = def.emoji, Size = UDim2.fromScale(0.8, 0.6), Position = UDim2.fromScale(0.1, 0.05), Parent = slot })
		UIKit.text({ Text = "Lv. " .. st.artifacts[id].level, Outline = true, Max = 20, Size = UDim2.fromScale(0.9, 0.3), Position = UDim2.fromScale(0.05, 0.66), Parent = slot })
		slot.Activated:Connect(function()
			UIKit.sound("ui", 1.2, 0.4)
			if C.selected == id then
				C.selected = nil
			else
				C.selected = id
				C.toast(def.name .. ": tap a pedestal in your museum")
			end
			invKey = ""
			refreshInventory(C.state)
			refreshHighlights()
		end)
		if i == 1 and C.nextAction == "inventory" and not C.selected then
			UIKit.pulse(slot, true)
		end
	end
end

local function refreshHud(st)
	local t = st.tutorial
	rollMoney(st.money)
	researchLabel.Text = tostring(st.research)
	permitLabel.Text = tostring(st.permits)
	moneyPill.Visible = t >= 2
	researchPill.Visible = t >= 2
	permitPill.Visible = st.permits > 0 or st.effects.workers
	boostEnd = os.clock() + (st.boostLeft or 0)
	incomePill.Visible = t >= 2
	lastIncome = st.income
	updateIncome()

	researchBtn.Visible = t >= 2
	indexBtn.Visible = t >= 2
	boxBtn.Visible = t >= 4
	mapBtn.Visible = t >= 5
	shopBtn.Visible = t >= 5
	social.Visible = t >= 2
	topBar.Visible = t >= 2

	local nb = C.totalBoxes(st)
	boxBadge.Visible = nb > 0
	boxBadge.Text = tostring(nb)
	researchBadge.Visible = C.affordableNode(st) ~= nil
	researchBadge.Text = "!"
	shopBadge.Visible = st.pedestals < Config.Museum.maxPedestals and st.money >= st.nextPedestalCost
	shopBadge.Text = "!"
	local nextRegion = Config.Regions[#st.regions + 1]
	mapBadge.Visible = nextRegion ~= nil and st.money >= nextRegion.unlockCost
	mapBadge.Text = "!"
	-- Index : « ! » quand un nouvel objet a été trouvé depuis la dernière visite
	local found = 0
	for _ in st.artifacts do
		found += 1
	end
	if C.indexSeen == nil or found < C.indexSeen then
		C.indexSeen = found
	end
	indexBadge.Visible = found > C.indexSeen
	indexBadge.Text = tostring(found - C.indexSeen)

	local txt = TUTORIAL_TEXT[t]
	banner.Visible = txt ~= nil
	bannerText.Text = txt or ""

	-- Un seul « Dig » à la fois : le gros bouton n'apparaît que dans le bac de fouille (et pour la
	-- toute première fouille du tutoriel) ; ailleurs, le « Dig » de la barre y emmène.
	local canDig = t == 0 or C.inDig == true
	digBtn.Visible = canDig
	UIKit.recolor(teleportButtons.dig, C.inDig and R.off or R.dig)

	local act = nextAction(st)
	C.nextAction = act
	UIKit.pulse(digBtn, act == "dig" and canDig)
	UIKit.pulse(teleportButtons.dig, act == "dig" and not canDig)
	UIKit.pulse(boxBtn, act == "box")
	UIKit.pulse(researchBtn, act == "research")
	UIKit.pulse(shopBtn, act == "shop")
	UIKit.pulse(mapBtn, act == "map")

	if t == 1 then
		local plot = myPlot()
		setGuide(plot and plot.Pedestals.P1.Top)
	else
		setGuide(nil)
	end
end

function C.refresh()
	local st = C.state
	if not st then
		return
	end
	refreshHud(st)
	refreshInventory(st)
	refreshHighlights()
	Panels.refresh(C)
end

Remotes.State.OnClientEvent:Connect(function(st)
	local first = C.state == nil
	C.state = st
	if first then
		moneyValue.Value = st.money
		moneyLabel.Text = "$" .. Config.Format(st.money)
		hud.Visible = not C.busy
	end
	C.refresh()
end)

task.spawn(function()
	while true do
		task.wait(0.25)
		updateIncome()
		local here = inDigZone()
		if here ~= C.inDig then
			C.inDig = here
			if C.state then
				refreshHud(C.state)
			end
		end
	end
end)

-- ACTIONS -----------------------------------------------------------------------
function C.startDig()
	if C.busy or not C.state then
		return
	end
	C.busy = true
	Panels.close()
	C.selected = nil
	local info, msg = Remotes.StartDig:InvokeServer()
	if not info then
		C.busy = false
		if msg then
			C.toast(msg, "error")
		end
		return
	end
	hud.Visible = false
	local ok, err = pcall(DigUI.run, C, info)
	if not ok then
		warn("[DigUI] " .. tostring(err))
	end
	DigUI.restoreChat()
	C.busy = false
	hud.Visible = true
	invKey = ""
	C.refresh()
end

function C.openBoxes(kind)
	if C.busy then
		return
	end
	C.busy = true
	Panels.close()
	hud.Visible = false
	local ok, err = pcall(BoxUI.openSequence, C, kind)
	if not ok then
		warn("[BoxUI] " .. tostring(err))
	end
	C.busy = false
	hud.Visible = true
	invKey = ""
	C.refresh()
end

function C.onPedestalClicked(plotIdx, i)
	local st = C.state
	if not st or C.busy or not plotIdx or not i then
		return
	end
	if plotIdx ~= st.plotIndex then
		local plot = workspace.Plots:FindFirstChild("Plot" .. plotIdx)
		local name = plot and plot:GetAttribute("OwnerName") or ""
		C.toast(name ~= "" and (name .. "'s Museum: leave a like ❤️ at the entrance!") or "Nobody owns this museum yet")
		return
	end
	if i > st.pedestals then
		Panels.open(C, "shop")
		C.toast("Buy more pedestals here!")
		return
	end
	local current = st.displayed[tostring(i)]
	if C.selected then
		local id = C.selected
		C.selected = nil
		local ok, msg = Remotes.PlaceArtifact:InvokeServer(i, id)
		if ok then
			UIKit.sound("place", 1, 0.7)
		else
			C.toast(msg or "You can't do that", "error")
		end
		invKey = ""
		refreshHighlights()
	elseif current then
		Panels.pedestalInfo(C, i, current)
	elseif #st.inventory > 0 then
		C.toast("First tap an item in your lobby (at the bottom)")
	else
		C.toast("Empty pedestal: dig to find items!")
	end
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

digBtn.Activated:Connect(C.startDig)
boxBtn.Activated:Connect(function()
	Panels.open(C, "boxes")
end)
researchBtn.Activated:Connect(function()
	Panels.open(C, "research")
end)
mapBtn.Activated:Connect(function()
	Panels.open(C, "map")
end)
shopBtn.Activated:Connect(function()
	Panels.open(C, "shop")
end)
indexBtn.Activated:Connect(function()
	Panels.open(C, "index")
	C.indexSeen = nil -- recalculé au prochain rafraîchissement
	C.refresh()
end)
storeBtn.Activated:Connect(function()
	Panels.open(C, "store")
end)
friendsBtn.Activated:Connect(function()
	local SocialService = game:GetService("SocialService")
	local ok, can = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
	if ok and can then
		pcall(SocialService.PromptGameInvite, SocialService, player)
	else
		C.toast("Invites will work once the game is published 👥")
	end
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

-- Clics sur socles et visiteurs (ClickDetector = marche aussi au doigt sur mobile)
local plotsFolder = workspace:WaitForChild("Plots")
local function hookClick(cd)
	if not cd:IsA("ClickDetector") then
		return
	end
	cd.MouseClick:Connect(function()
		local part = cd.Parent
		if cd.Name == "PedClick" then
			C.onPedestalClicked(part:GetAttribute("PlotIndex"), part:GetAttribute("PedestalIndex"))
		elseif cd.Name == "VisitorClick" then
			C.onVisitorClicked(part.Parent)
		end
	end)
end
for _, d in plotsFolder:GetDescendants() do
	hookClick(d)
end
plotsFolder.DescendantAdded:Connect(hookClick)

player.CharacterAdded:Connect(function()
	task.wait(0.5)
	if C.state then
		refreshHud(C.state)
	end
end)

-- Caméra et déplacements : ceux de Roblox par défaut (décision de l'auteur, 2026-11-30)
