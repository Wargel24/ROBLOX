--[[
	Fouilles & Musée — client : HUD, onboarding, caméra du musée, clics sur socles et visiteurs.
	Le client affiche et envoie des intentions ; le serveur décide.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")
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

-- MONNAIES (en haut à droite, gros et lisible) ------------------------------------
local V = UIKit.Vivid
local wallet = UIKit.new("Frame", {
	Name = "Wallet", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(0.985, 0.025),
	Size = UDim2.fromScale(0.42, 0.33), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Right,
	Padding = UDim.new(0.03, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = wallet,
})

-- Carte « or » : pièce qui dépasse à gauche + gros nombre
local moneyPill = UIKit.new("Frame", { Name = "Gold", BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(0.86, 0.34), LayoutOrder = 1, Parent = wallet })
UIKit.corner(moneyPill, 0.35)
UIKit.gradient(moneyPill, Color3.fromRGB(52, 62, 140), V.navy)
UIKit.new("UIStroke", { Color = V.gold, Thickness = UIKit.px(4), Parent = moneyPill })
UIKit.coin({ Size = UDim2.fromScale(1.22, 1.22), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), ZIndex = 2, Parent = moneyPill })
local moneyLabel = UIKit.label({
	Text = "0", TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.2, 0.12), Size = UDim2.fromScale(0.74, 0.76), Parent = moneyPill,
})
UIKit.outlineText(moneyLabel, UIKit.px(3))

-- Or par seconde (vert, orange pendant un boost)
local incomePill = UIKit.new("Frame", { Name = "Income", BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(0.7, 0.17), LayoutOrder = 2, Parent = wallet })
UIKit.corner(incomePill, 0.5)
local incomeGrad = UIKit.gradient(incomePill, V.green:Lerp(Color3.new(1, 1, 1), 0.2), V.green:Lerp(Color3.new(0, 0, 0), 0.2))
UIKit.new("UIStroke", { Color = V.outline, Thickness = UIKit.px(3), Parent = incomePill })
local incomeLabel = UIKit.label({ Text = "+0 / s", Position = UDim2.fromScale(0.05, 0.1), Size = UDim2.fromScale(0.9, 0.8), Parent = incomePill })
UIKit.outlineText(incomeLabel)

-- Petite carte de monnaie secondaire (recherche, permis)
local function smallCard(name, emoji, color, widthScale, order)
	local f = UIKit.new("Frame", { Name = name, BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(widthScale, 0.19), LayoutOrder = order, Parent = wallet })
	UIKit.corner(f, 0.4)
	UIKit.gradient(f, Color3.fromRGB(52, 62, 140), V.navy)
	UIKit.new("UIStroke", { Color = color, Thickness = UIKit.px(3.5), Parent = f })
	local disc = UIKit.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromScale(1.15, 1.15), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 2, Parent = f,
	})
	UIKit.corner(disc, 0.5)
	UIKit.gradient(disc, color:Lerp(Color3.new(1, 1, 1), 0.3), color:Lerp(Color3.new(0, 0, 0), 0.25))
	UIKit.new("UIStroke", { Color = V.outline, Thickness = UIKit.px(3), Parent = disc })
	UIKit.label({ Text = emoji, Size = UDim2.fromScale(0.72, 0.72), Position = UDim2.fromScale(0.14, 0.14), ZIndex = 2, Parent = disc })
	local l = UIKit.label({ Text = "0", TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.25, 0.14), Size = UDim2.fromScale(0.68, 0.72), Parent = f })
	UIKit.outlineText(l)
	return f, l
end
local researchPill, researchLabel = smallCard("Research", "🔬", V.purple, 0.62, 3)
local permitPill, permitLabel = smallCard("Permits", "📜", V.pink, 0.5, 4)

local moneyValue = Instance.new("NumberValue")
moneyValue.Changed:Connect(function(v)
	moneyLabel.Text = Config.Format(v)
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

-- BANDEAU D'AIDE --------------------------------------------------------------
local banner = UIKit.label({
	Text = "", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.135), Size = UDim2.fromScale(0.66, 0.065),
	BackgroundTransparency = 0.15, BackgroundColor3 = colors.dark, Visible = false, Parent = hud,
})
UIKit.corner(banner, 0.3)
UIKit.stroke(banner, colors.accent, 2)
UIKit.new("UIPadding", { PaddingTop = UDim.new(0.15, 0), PaddingBottom = UDim.new(0.15, 0), PaddingLeft = UDim.new(0.02, 0), PaddingRight = UDim.new(0.02, 0), Parent = banner })

-- MENUS DU JEU (icônes carrées à droite, sous les monnaies, au-dessus du bouton saut mobile) ---
local side = UIKit.new("Frame", {
	Name = "Menus", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(0.975, 0.385),
	Size = UDim2.fromScale(0.25, 0.375), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.new("UIGridLayout", {
	CellSize = UDim2.fromScale(0.45, 0.3), CellPadding = UDim2.fromScale(0.1, 0.05), StartCorner = Enum.StartCorner.TopRight,
	HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Parent = side,
})

local function sideButton(emoji, text, color, order)
	local b = UIKit.chunky({ Name = text, Color = color, LayoutOrder = order, Round = 0.3, Parent = side })
	UIKit.label({ Text = emoji, Position = UDim2.fromScale(0.14, 0.06), Size = UDim2.fromScale(0.72, 0.62), Parent = b })
	local l = UIKit.label({ Text = text, Position = UDim2.fromScale(-0.1, 0.66), Size = UDim2.fromScale(1.2, 0.34), Parent = b })
	UIKit.outlineText(l)
	return b, UIKit.badge(b)
end

local researchBtn, researchBadge = sideButton("🔬", "Recherche", V.purple, 1)
local indexBtn, indexBadge = sideButton("📖", "Index", V.green, 2)
local boxBtn, boxBadge = sideButton("📦", "Box", V.orange, 3)
local mapBtn, mapBadge = sideButton("🗺️", "Carte", V.teal, 4)
local shopBtn, shopBadge = sideButton("🏛️", "Musée", V.pink, 5)

-- BOUTIQUE + AMIS (à gauche, au-dessus de la zone du joystick) ---------------------
local social = UIKit.new("Frame", {
	Name = "Social", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromScale(0.015, 0.3),
	Size = UDim2.fromScale(0.36, 0.25), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.new("UIListLayout", { Padding = UDim.new(0.08, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = social })

local function wideButton(emoji, text, color, order)
	local b = UIKit.chunky({ Name = text, Color = color, Size = UDim2.fromScale(1, 0.46), LayoutOrder = order, Round = 0.3, Parent = social })
	UIKit.label({ Text = emoji, Position = UDim2.fromScale(0.05, 0.14), Size = UDim2.fromScale(0.26, 0.72), Parent = b })
	local l = UIKit.label({ Text = text, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.32, 0.18), Size = UDim2.fromScale(0.64, 0.64), Parent = b })
	UIKit.outlineText(l, UIKit.px(3))
	return b
end
local storeBtn = wideButton("⭐", "BOUTIQUE", V.gold, 1)
local friendsBtn = wideButton("👥", "AMIS", V.blue, 2)

-- BOUTON CREUSER ----------------------------------------------------------
local digBtn = UIKit.chunky({
	Name = "Dig", Color = V.orange, AnchorPoint = Vector2.new(0.5, 1), Round = 0.35, StrokePx = 4,
	Position = UDim2.fromScale(0.5, 0.965), Size = UDim2.fromScale(0.56, 0.14), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = hud,
})
UIKit.outlineText(UIKit.label({ Text = "⛏️ CREUSER", Position = UDim2.fromScale(0.06, 0.16), Size = UDim2.fromScale(0.88, 0.68), Parent = digBtn }), UIKit.px(3.5))

-- SALLE D'ACCUEIL (objets à poser) ---------------------------------------------
local inv = UIKit.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.815), Size = UDim2.fromScale(1.05, 0.16),
	SizeConstraint = Enum.SizeConstraint.RelativeYY, BackgroundColor3 = colors.dark, BackgroundTransparency = 0.25, Visible = false, Parent = hud,
})
UIKit.corner(inv, 0.18)
UIKit.label({
	Text = "🏛️ Salle d'accueil · touche un objet puis un socle", Size = UDim2.fromScale(0.96, 0.26),
	Position = UDim2.fromScale(0.02, 0.03), TextColor3 = colors.muted, Parent = inv,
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
	BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.215),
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
	local color = kind == "error" and colors.red or (kind == "big" and colors.accent or colors.panel2)
	local t = UIKit.label({
		Text = text, Size = UDim2.fromScale(1, 0.19), BackgroundTransparency = 0.1, BackgroundColor3 = colors.dark,
		LayoutOrder = toastCount, Font = Enum.Font.GothamBold, Parent = toastHolder,
	})
	UIKit.corner(t, 0.3)
	UIKit.stroke(t, color, 2)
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
	[0] = "⛏️ Touche CREUSER pour ta première fouille !",
	[1] = "🎮 Touche ta manette en bas, puis le socle qui brille dans ton musée.",
	[2] = "💰 Les visiteurs paient pour la voir ! Ouvre la Recherche 🔬",
	[3] = "⛏️ Ta pelle est plus forte : creuse et dégage une box entière !",
	[4] = "📦 Ouvre ta box !",
}

local boostEnd = 0
local lastIncome = 0
local invKey = ""

-- « +12,5 / s », orange avec ×2 et compte à rebours pendant un boost
local function updateIncome()
	local left = boostEnd - os.clock()
	local boosted = left > 0
	local c = boosted and V.orange or V.green
	incomeGrad.Color = ColorSequence.new(c:Lerp(Color3.new(1, 1, 1), 0.2), c:Lerp(Color3.new(0, 0, 0), 0.2))
	local txt = "+" .. Config.Format(lastIncome) .. " / s"
	if boosted then
		txt ..= ("  ⚡×%d %ds"):format(Config.Museum.boostMult, math.ceil(left))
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
			Text = "", AutoButtonColor = true, BackgroundColor3 = selected and colors.panel2 or colors.panel,
			Size = UDim2.fromOffset(px, px), LayoutOrder = i, Parent = invScroll,
		})
		UIKit.corner(slot, 0.2)
		UIKit.stroke(slot, selected and Color3.new(1, 1, 1) or rar.color, selected and 4 or 2)
		UIKit.label({ Text = def.emoji, Size = UDim2.fromScale(0.8, 0.6), Position = UDim2.fromScale(0.1, 0.05), Parent = slot })
		UIKit.label({ Text = "Nv " .. st.artifacts[id].level, Size = UDim2.fromScale(0.9, 0.3), Position = UDim2.fromScale(0.05, 0.66), TextColor3 = rar.color, Parent = slot })
		slot.Activated:Connect(function()
			UIKit.sound("ui", 1.2, 0.4)
			if C.selected == id then
				C.selected = nil
			else
				C.selected = id
				C.toast(def.name .. " : touche un socle de ton musée")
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
	banner.Text = txt or ""

	local act = nextAction(st)
	C.nextAction = act
	UIKit.pulse(digBtn, act == "dig")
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
		moneyLabel.Text = Config.Format(st.money)
		hud.Visible = not C.busy
	end
	C.refresh()
end)

task.spawn(function()
	while true do
		task.wait(0.25)
		updateIncome()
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
	local info = Remotes.StartDig:InvokeServer()
	if not info then
		C.busy = false
		return
	end
	hud.Visible = false
	local ok, err = pcall(DigUI.run, C, info)
	if not ok then
		warn("[DigUI] " .. tostring(err))
	end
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
		C.toast(name ~= "" and ("Musée de " .. name .. " : laisse-lui un like ❤️ à l'entrée !") or "Ce musée est libre")
		return
	end
	if i > st.pedestals then
		Panels.open(C, "shop")
		C.toast("Achète d'autres socles ici !")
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
			C.toast(msg or "Impossible", "error")
		end
		invKey = ""
		refreshHighlights()
	elseif current then
		Panels.pedestalInfo(C, i, current)
	elseif #st.inventory > 0 then
		C.toast("Touche d'abord un objet de ta salle d'accueil (en bas)")
	else
		C.toast("Socle vide : creuse pour trouver des objets !")
	end
end

function C.onVisitorClicked(model)
	if not model or not model:GetAttribute("Wish") or C.busy then
		return
	end
	local ok, amount = Remotes.ServeVisitor:InvokeServer(model)
	if ok then
		UIKit.sound("reward", 1.3, 0.6)
		C.toast(("😍 Visiteur ravi ! +%s $ et revenus ×2 pendant %d s"):format(Config.Format(amount), Config.Museum.boostTime), "big")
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
		C.toast("Les invitations marcheront une fois le jeu publié 👥")
	end
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name == "DigPrompt" then
		C.startDig()
	end
end)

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

-- CAMÉRA DU MUSÉE : vue plongeante fixe, zoom limité -------------------------
local camera = workspace.CurrentCamera
local zoom = 46
local camCF
local pinchStart

UserInputService.InputChanged:Connect(function(input, processed)
	if not processed and input.UserInputType == Enum.UserInputType.MouseWheel then
		zoom = math.clamp(zoom - input.Position.Z * 5, 32, 85)
	end
end)
UserInputService.TouchPinch:Connect(function(_, scale, _, state, processed)
	if processed then
		return
	end
	if state == Enum.UserInputState.Begin then
		pinchStart = zoom
	elseif pinchStart then
		zoom = math.clamp(pinchStart / math.max(scale, 0.1), 32, 85)
	end
end)

RunService:BindToRenderStep("MuseumCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local plot = myPlot()
	local dir = plot and (plot.Floor.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit or Vector3.new(0, 0, 1)
	local offset = (dir * 0.75 + Vector3.new(0, 1, 0)).Unit * zoom
	local focus = hrp.Position + Vector3.new(0, 2, 0)
	local target = CFrame.lookAt(focus + offset, focus)
	camCF = camCF and camCF:Lerp(target, math.clamp(dt * 8, 0, 1)) or target
	camera.CFrame = camCF
end)
