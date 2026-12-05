--[[
	Panels : arbre de recherche (grand cadre noir, se révèle point par point), carte des régions, musée (menu du
	totem : trésors exposés, ouvriers, prestige), infos d'un objet posé, ascenseur (étages).
]]
local TweenService = game:GetService("TweenService")
local UIKit = require(script.Parent:WaitForChild("UIKit")) -- (même module que C.UIKit : sons d'onglet)

local Panels = {}
local current = nil -- { name, dim, content, render, keyFn, key, live }
-- math.clamp plante si le max passe sous le min (petit écran) : le min gagne
local function safeClamp(x, lo, hi)
	return math.clamp(x, lo, math.max(lo, hi))
end

local function clear(frame)
	for _, c in frame:GetChildren() do
		if c:IsA("GuiObject") or c:IsA("UIGridLayout") or c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
end

-- Hauteur de défilement d'une liste : AutomaticCanvasSize ne compte pas les lignes tenues par un
-- UIAspectRatioConstraint (la liste « My Collection » de 6 objets faisait 500 px au lieu de 1 100 :
-- impossible de défiler). On prend la vraie taille du contenu donnée par le layout.
local function fitCanvas(scroll)
	local layout = scroll:FindFirstChildWhichIsA("UIGridStyleLayout")
	if not layout then
		return
	end
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	local pad = scroll:FindFirstChildWhichIsA("UIPadding")
	local function fit()
		local extra = pad and (pad.PaddingTop.Offset + pad.PaddingBottom.Offset) or 0
		scroll.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y + extra)
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
	fit()
end

-- silent == true : pas de son (on rouvre aussitôt un autre menu, ou une fouille commence). Attention :
-- Activated passe un InputObject en 1er argument, d'où la comparaison stricte.
function Panels.close(silent)
	if current then
		current.dim:Destroy()
		current = nil
		if silent ~= true then
			UIKit.sound("tabClose") -- (sons d'onglet choisis par l'auteur 2026-12-02)
		end
	end
end

-- Bouton à toucher dans le menu ouvert, pour le projecteur du tutoriel (nil si rien)
function Panels.guideTarget(C)
	if current and current.guide and current.dim and current.dim.Parent and C.state then
		return current.guide(C.state)
	end
	return nil
end

-- Nom du menu ouvert (nil si aucun)
function Panels.current()
	return current and current.name
end

-- walk = menu d'un stand : pas de voile qui bloque l'écran (on garde le joystick et la caméra pour
-- s'éloigner, ce qui le ferme), posé à droite (le joystick est à gauche)
local function makePanel(C, title, widthRatio, heightRatio, walk)
	local UIKit = C.UIKit
	local vp = C.gui.AbsoluteSize
	local hr, wr = heightRatio or 0.8, widthRatio or 1.45
	local compact = UIKit.compact()
	if compact then
		hr, wr = math.min(0.94, hr * 1.15), wr * 1.15
	end
	local h = vp.Y * hr
	if walk then
		-- Menu de stand étroit (retour de l'auteur 2026-12-01 : « à peine plus de la moitié »)
		wr *= compact and 0.7 or 0.55
	end
	local w = math.min(vp.Y * wr, vp.X * (walk and 0.58 or compact and 0.97 or 0.95))
	local dim
	if walk then
		dim = UIKit.new("Frame", { Name = "PanelDim", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = C.gui })
	else
		dim = UIKit.new("TextButton", {
			Name = "PanelDim", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(10, 12, 40),
			BackgroundTransparency = 0.45, Size = UDim2.fromScale(1, 1), ZIndex = 20, Selectable = false, Parent = C.gui,
		})
		dim.Activated:Connect(Panels.close)
	end
	local card, content, closeBtn = UIKit.panel({
		Title = title, Size = UDim2.fromOffset(w, h), Parent = dim,
		AnchorPoint = walk and Vector2.new(1, 0.5) or nil, Position = walk and UDim2.new(1, -UIKit.px(16), 0.49, 0) or UDim2.fromScale(0.5, 0.53),
	})
	card.Active = true -- un clic sur le panneau ne le ferme pas
	UIKit.popIn(card, 0.85)
	closeBtn.Activated:Connect(Panels.close)
	C.Gamepad.badge(closeBtn, Enum.KeyCode.ButtonB, { size = 0.55 })
	return dim, content, card
end

-- Or des pastilles de niveau (Index et My Collection : même habillage)
local BAR_GOLD = Color3.fromRGB(255, 205, 40)

-- Petit texte (descriptions, stats) : foncé sur fond clair, taille plafonnée
local function smallLabel(C, props)
	props.Max = props.Max or 22
	return C.UIKit.text(props)
end

-- Texte normal des menus : foncé par défaut (les panneaux sont clairs)
local function label(C, props)
	-- Une icône seule (emoji, sans lettre ni chiffre) peut être grande ; un texte est plafonné
	local isIcon = not tostring(props.Text or ""):find("%w")
	props.Max = props.Max or (isIcon and 120 or 40)
	return C.UIKit.text(props)
end

-- ARBRE DE RECHERCHE : un grand cadre noir, l'arbre se révèle au fur et à mesure ---------------------
-- On ne dessine que le Camp, les points achetés et ceux qu'on peut acheter (tous les points requis
-- acquis). Rien n'est écrit : toucher un point ouvre sa fiche (nom, effet, prix, bouton). Glisser =
-- déplacer, molette ou pincer = zoom. Pan, zoom et points déjà vus sont gardés d'une ouverture à l'autre.
local tree = { zoom = 1, pan = nil, seen = nil, moved = false }

local function cellPx(C)
	return math.max(70, math.floor(C.gui.AbsoluteSize.Y * 0.15))
end

-- Points visibles : achetés ou achetables
local function visibleNodes(C, st)
	local list = {}
	for _, n in C.Config.Nodes do
		if C.nodeLevel(st, n.id) > 0 or C.nodeAvailable(st, n) then
			table.insert(list, n)
		end
	end
	return list
end

local function renderResearch(C, frame)
	local UIKit, Config = C.UIKit, C.Config
	local st = C.state
	clear(frame)
	local root = UIKit.new("Frame", { Name = "Tree", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = frame })
	local conns = {}
	root.Destroying:Connect(function()
		for _, c in conns do
			c:Disconnect()
		end
	end)

	local visible = visibleNodes(C, st)
	local CELL = cellPx(C)
	local camp = Config.TreeRoot

	-- Fond cliquable : un toucher dans le vide ferme la fiche
	local bg = UIKit.new("TextButton", { Name = "Background", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1, Selectable = false, Parent = root })
	-- Canevas : son point (0, 0) est le Camp ; pan = décalage du Camp par rapport au centre du cadre
	local minX, maxX, minY, maxY = 0, 0, 0, 0
	for _, n in visible do
		minX, maxX = math.min(minX, n.pos[1]), math.max(maxX, n.pos[1])
		minY, maxY = math.min(minY, n.pos[2]), math.max(maxY, n.pos[2])
	end
	if not tree.pan then
		tree.pan = Vector2.new(-(minX + maxX) / 2 * CELL, -(minY + maxY) / 2 * CELL)
	end
	local canvas = UIKit.new("Frame", { Name = "Canvas", BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0), ZIndex = 2, Parent = root })
	local scale = UIKit.new("UIScale", { Scale = tree.zoom, Parent = canvas })
	local function place()
		local half = frame.AbsoluteSize / 2
		local z = tree.zoom
		-- On garde toujours un bout de l'arbre à l'écran
		local px = safeClamp(tree.pan.X, -maxX * CELL * z - half.X * 0.8, -minX * CELL * z + half.X * 0.8)
		local py = safeClamp(tree.pan.Y, -maxY * CELL * z - half.Y * 0.8, -minY * CELL * z + half.Y * 0.8)
		tree.pan = Vector2.new(px, py)
		canvas.Position = UDim2.new(0.5, px, 0.5, py)
		scale.Scale = z
	end
	place()

	local function at(p)
		return UDim2.fromOffset(p[1] * CELL, p[2] * CELL)
	end
	local GRAY = Color3.fromRGB(70, 70, 82)
	local function link(a, b, color)
		local dx, dy = (b[1] - a[1]) * CELL, (b[2] - a[2]) * CELL
		local f = UIKit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((a[1] + b[1]) / 2 * CELL, (a[2] + b[2]) / 2 * CELL),
			Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), math.max(4, math.floor(CELL * 0.07))), Rotation = math.deg(math.atan2(dy, dx)),
			BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 2, Parent = canvas,
		})
		UIKit.corner(f, 0.5)
	end
	local shown = {}
	for _, n in visible do
		shown[n.id] = true
	end
	-- Traits entre deux points visibles, une seule fois par paire (les suites-ponts se demandent l'une l'autre) ;
	-- en couleur quand les deux bouts sont achetés
	local drawn = {}
	for _, n in visible do
		local owned = C.nodeLevel(st, n.id) > 0
		if #n.requires == 0 then
			link(camp.pos, n.pos, owned and Config.BranchesById[n.branch].color or GRAY)
		end
		for _, r in n.requires do
			local key = n.id < r and (n.id .. "|" .. r) or (r .. "|" .. n.id)
			if shown[r] and not drawn[key] then
				drawn[key] = true
				local both = owned and C.nodeLevel(st, r) > 0
				link(Config.NodesById[r].pos, n.pos, both and Config.BranchesById[n.branch].color or GRAY)
			end
		end
	end

	-- BROUILLARD (retour de l'auteur, 2026-12-01) : le reste de l'arbre est dessiné en silhouettes très
	-- sombres, sous un écran de fumée noire qui ondule (bouffées de différents noirs) : on devine des formes
	-- sans pouvoir les lire, pour donner envie d'avancer.
	local SIL = Color3.fromRGB(34, 34, 44)
	for _, n in Config.Nodes do
		if not shown[n.id] then
			if #n.requires == 0 then
				link(camp.pos, n.pos, Color3.fromRGB(24, 24, 32))
			end
			for _, r in n.requires do
				link(Config.NodesById[r].pos, n.pos, Color3.fromRGB(24, 24, 32))
			end
		end
	end
	local NODE0 = math.floor(CELL * 0.62)
	for _, n in Config.Nodes do
		if not shown[n.id] then
			local sz = n.gate and math.floor(NODE0 * 1.2) or NODE0
			local ghost = UIKit.new("Frame", {
				Name = "Ghost", AnchorPoint = Vector2.new(0.5, 0.5), Position = at(n.pos), Size = UDim2.fromOffset(sz, sz),
				BackgroundColor3 = SIL, BorderSizePixel = 0, ZIndex = 2, Parent = canvas,
			})
			UIKit.corner(ghost, 0.5)
			UIKit.stroke(ghost, Config.BranchesById[n.branch].color:Lerp(Color3.new(0, 0, 0), 0.72), UIKit.px(2))
			UIKit.label({ Text = n.emoji, TextTransparency = 0.9, Size = UDim2.fromScale(0.62, 0.62), Position = UDim2.fromScale(0.19, 0.19), ZIndex = 2, Parent = ghost })
		end
	end
	-- Bouffées de fumée : sur tout l'arbre, plus denses loin de ce qu'on a déjà découvert
	local rng = Random.new(1234)
	local all = { minX = 0, maxX = 0, minY = 0, maxY = 0 }
	for _, n in Config.Nodes do
		all.minX, all.maxX = math.min(all.minX, n.pos[1]), math.max(all.maxX, n.pos[1])
		all.minY, all.maxY = math.min(all.minY, n.pos[2]), math.max(all.maxY, n.pos[2])
	end
	local SHADES = { Color3.fromRGB(0, 0, 0), Color3.fromRGB(10, 10, 14), Color3.fromRGB(20, 18, 28), Color3.fromRGB(6, 6, 6), Color3.fromRGB(16, 14, 22) }
	local TweenService = game:GetService("TweenService")
	for gx = all.minX - 1, all.maxX + 1, 1.5 do
		for gy = all.minY - 1, all.maxY + 1, 1.5 do
			-- Distance au point découvert le plus proche : près de ce qu'on voit, la fumée s'éclaircit
			local near = math.huge
			for _, n in visible do
				near = math.min(near, math.abs(n.pos[1] - gx) + math.abs(n.pos[2] - gy))
			end
			near = math.min(near, math.abs(gx) + math.abs(gy))
			if near > 0.9 then
				local cx, cy = gx + rng:NextNumber(-0.6, 0.6), gy + rng:NextNumber(-0.6, 0.6)
				local sz = CELL * rng:NextNumber(2.2, 3.6)
				local dense = math.clamp((near - 0.9) / 2.5, 0, 1)
				local puff = UIKit.new("ImageLabel", {
					Name = "Smoke", BackgroundTransparency = 1, Image = Config.Textures.smoke, ImageColor3 = SHADES[rng:NextInteger(1, #SHADES)],
					ImageTransparency = 0.58 - dense * 0.5 + rng:NextNumber(-0.08, 0.08), AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(cx * CELL, cy * CELL), Size = UDim2.fromOffset(sz, sz), Rotation = rng:NextNumber(0, 360), ZIndex = 3, Parent = canvas,
				})
				-- Ondulation lente : chaque bouffée dérive, tourne et respire à son rythme
				local drift = Vector2.new(rng:NextNumber(-0.35, 0.35), rng:NextNumber(-0.35, 0.35)) * CELL
				TweenService:Create(puff, TweenInfo.new(rng:NextNumber(5, 9), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
					Position = UDim2.fromOffset(cx * CELL + drift.X, cy * CELL + drift.Y), Rotation = puff.Rotation + rng:NextNumber(-25, 25),
					Size = UDim2.fromOffset(sz * rng:NextNumber(0.85, 1.15), sz * rng:NextNumber(0.85, 1.15)),
					ImageTransparency = math.clamp(puff.ImageTransparency + rng:NextNumber(-0.12, 0.12), 0.05, 0.9),
				}):Play()
			end
		end
	end

	-- Fiche du point choisi (en bas du cadre)
	local card
	local cardBuy, cardCan -- (bouton Buy de la fiche et s'il est payable : projecteur du tutoriel)
	local select
	local function showCard(node)
		if card then
			card:Destroy()
			card = nil
		end
		cardBuy, cardCan = nil, false
		if not node then
			return
		end
		local isCamp = node == camp
		local branch = not isCamp and Config.BranchesById[node.branch]
		local edge = branch and branch.color or UIKit.Theme.gold
		card = UIKit.new("TextButton", {
			Name = "Card", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -UIKit.px(12)),
			Size = UDim2.new(0.62, 0, 0, math.max(84, UIKit.textPx(110))), BackgroundColor3 = Color3.fromRGB(26, 26, 32), ZIndex = 10, Parent = root,
		})
		UIKit.corner(card, 0.18)
		UIKit.stroke(card, edge, UIKit.px(3))
		UIKit.new("UISizeConstraint", { MinSize = Vector2.new(300, 0), Parent = card })
		UIKit.label({ Text = node.emoji, Position = UDim2.fromScale(0.02, 0.14), Size = UDim2.fromScale(0.13, 0.72), SizeConstraint = Enum.SizeConstraint.RelativeXY, ZIndex = 11, Parent = card })
		UIKit.text({
			Text = node.name, Outline = true, Max = 28, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromScale(0.17, 0.1), Size = UDim2.fromScale(0.5, 0.42), ZIndex = 11, Parent = card,
		})
		UIKit.text({
			Text = node.desc, Max = 20, TextColor3 = isCamp and Color3.fromRGB(220, 220, 230) or Color3.fromRGB(120, 240, 110),
			TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.17, 0.54), Size = UDim2.fromScale(0.5, 0.36), ZIndex = 11, Parent = card,
		})
		if isCamp then
			return
		end
		local owned = C.nodeLevel(st, node.id) > 0
		local cost = C.nodeCost(st, node)
		local icon = "🔬"
		local can = not owned and (st[node.currency] or 0) >= cost
		local text, color
		if owned then
			text, color = "Owned ✔", UIKit.Role.off
		else
			text, color = ("Buy  %s %d"):format(icon, cost), can and UIKit.Role.ok or UIKit.Role.off
		end
		local buy = UIKit.button({ Text = text, BackgroundColor3 = color, Position = UDim2.fromScale(0.69, 0.16), Size = UDim2.fromScale(0.29, 0.68), ZIndex = 11, Parent = card })
		cardBuy, cardCan = buy, can
		if can then
			UIKit.pulse(buy, true)
		end
		buy.Activated:Connect(function()
			if owned then
				return
			end
			if not can then
				C.toast("Open crates to get research points 🔬", "error")
				return
			end
			local ok, msg = C.Remotes.BuyNode:InvokeServer(node.id)
			if ok then
				UIKit.sound("levelup", 1, 0.65)
				UIKit.floatText(C.gui, ("%s %s!"):format(node.emoji, node.name), UIKit.Light.green)
			else
				C.toast(msg or "You can't do that", "error")
			end
		end)
		UIKit.popIn(card, 0.85)
	end

	local buttons = {}
	local function nodeButton(node, size, fill, edge, edgePx, alpha)
		local b = UIKit.new("TextButton", {
			Name = node.id or "root", Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = at(node.pos),
			Size = UDim2.fromOffset(size, size), BackgroundColor3 = fill, ZIndex = 4, Parent = canvas,
		})
		UIKit.corner(b, 0.5)
		UIKit.stroke(b, edge, edgePx)
		UIKit.label({ Text = node.emoji, TextTransparency = alpha or 0, Size = UDim2.fromScale(0.62, 0.62), Position = UDim2.fromScale(0.19, 0.19), ZIndex = 5, Parent = b })
		-- Symbole de l'effet (« + », « x2 », « +20% ») : pastille en bas à droite de la bulle
		if node.tag then
			local pill = UIKit.new("Frame", {
				Name = "Tag", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.86, 0.84),
				Size = UDim2.fromScale(#node.tag <= 2 and 0.5 or 0.78, 0.4), BackgroundColor3 = Color3.fromRGB(20, 20, 26), ZIndex = 6, Parent = b,
			})
			UIKit.corner(pill, 0.5)
			UIKit.stroke(pill, edge, math.max(1, math.floor(edgePx * 0.7)))
			local tl = UIKit.new("TextLabel", {
				BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = node.tag, TextScaled = true, TextColor3 = Color3.fromRGB(120, 255, 110),
				TextTransparency = alpha and alpha * 0.5 or 0, Position = UDim2.fromScale(0.08, 0.08), Size = UDim2.fromScale(0.84, 0.84), ZIndex = 7, Parent = pill,
			})
			UIKit.outlineText(tl, UIKit.px(2), UIKit.Theme.outline)
		end
		b.Activated:Connect(function()
			if not tree.moved then
				select(node, b)
			end
		end)
		return b
	end

	function select(node, b)
		tree.selected = node.id or "root"
		for _, other in buttons do
			local s = other:FindFirstChild("Selected")
			if s then
				s:Destroy()
			end
		end
		if b then
			local ring = UIKit.new("Frame", {
				Name = "Selected", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, UIKit.px(14), 1, UIKit.px(14)), ZIndex = 3, Parent = b,
			})
			UIKit.corner(ring, 0.5)
			UIKit.stroke(ring, Color3.new(1, 1, 1), UIKit.px(3))
		end
		showCard(node)
	end

	local NODE = math.floor(CELL * 0.62)
	local campBtn = nodeButton(camp, math.floor(NODE * 1.3), UIKit.Theme.gold, Color3.new(1, 1, 1), UIKit.px(4))
	table.insert(buttons, campBtn)
	local firstView = tree.seen == nil
	tree.seen = tree.seen or {}
	local selectedBtn = tree.selected == "root" and campBtn or nil
	for _, n in visible do
		local branch = Config.BranchesById[n.branch]
		local owned = C.nodeLevel(st, n.id) > 0
		local size = n.gate and math.floor(NODE * 1.2) or NODE
		local b
		if owned then
			b = nodeButton(n, size, branch.color, Color3.new(1, 1, 1), UIKit.px(n.gate and 4 or 3))
		else
			b = nodeButton(n, size, Color3.fromRGB(30, 30, 38), branch.color, UIKit.px(3), 0.35)
			if (st[n.currency] or 0) >= C.nodeCost(st, n) then
				UIKit.pulse(b, true)
			end
		end
		table.insert(buttons, b)
		if tree.selected == n.id then
			selectedBtn = b
		end
		-- Révélation : un point jamais vu apparaît avec un petit saut (et une annonce pour une nouvelle partie)
		if not tree.seen[n.id] then
			tree.seen[n.id] = true
			if not firstView then
				UIKit.popIn(b, 0.2)
				if n.gate then
					C.toast(("%s New research area: %s!"):format(n.emoji, branch.name), "big")
				end
			end
		end
	end
	if selectedBtn then
		local node = tree.selected == "root" and camp or Config.NodesById[tree.selected]
		select(node, selectedBtn)
	end
	-- Tutoriel « Do Research » : d'abord la recherche payable (elle bat), puis le Buy de sa fiche ; une
	-- flèche sur chacun, sans assombrir l'écran (retour de l'auteur 2026-12-01 ; 2e valeur = pas de voile)
	if current then
		current.guide = function(s)
			if s.tutorial ~= 4 then
				return nil
			end
			-- D'abord, 3 s sur les points de recherche (retour de l'auteur 2026-12-01 : montrer où ils sont)
			tree.walletUntil = tree.walletUntil or os.clock() + 3
			local w = root:FindFirstChild("Wallet")
			if w and os.clock() < tree.walletUntil then
				return w, true
			end
			if cardBuy and cardCan and cardBuy.Parent then
				return cardBuy, true
			end
			local n = C.affordableNode(s)
			return n and canvas:FindFirstChild(n.id) or nil, true
		end
	end

	-- Points de recherche (et permis s'il y en a), en haut à gauche ; rien d'autre. Bien visibles (retour de l'auteur
	-- 2026-12-01) : plus gros, dans un cadre sombre à bord cyan qui s'ajuste à son contenu
	local wallet = UIKit.new("Frame", {
		Name = "Wallet", BackgroundColor3 = Color3.fromRGB(20, 40, 55), BackgroundTransparency = 0.05,
		Position = UDim2.fromOffset(UIKit.px(16), UIKit.px(12)), AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 0, math.max(56, UIKit.textPx(76))), ZIndex = 8, Parent = root,
	})
	UIKit.corner(wallet, 0.3)
	UIKit.new("UIStroke", { Color = Color3.fromRGB(80, 230, 255), Thickness = UIKit.px(3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = wallet })
	UIKit.new("UIPadding", { PaddingLeft = UDim.new(0, UIKit.px(14)), PaddingRight = UDim.new(0, UIKit.px(18)), Parent = wallet })
	UIKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, UIKit.px(10)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = wallet,
	})
	local function amount(order, image, emoji, value, color)
		if image then
			UIKit.image({ Image = image, Size = UDim2.fromScale(1, 1), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = order, ZIndex = 8, Parent = wallet })
		else
			UIKit.label({ Text = emoji, Size = UDim2.fromScale(0.8, 0.8), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = order, ZIndex = 8, Parent = wallet })
		end
		local v = UIKit.new("TextLabel", {
			BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = tostring(value), TextColor3 = color, TextSize = UIKit.textPx(52),
			AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), LayoutOrder = order + 1, ZIndex = 8, Parent = wallet,
		})
		UIKit.outlineText(v, UIKit.px(3), UIKit.Theme.outline)
	end
	amount(1, nil, "🧪", st.research, Color3.fromRGB(80, 230, 255))

	-- Fermer (carré rouge, en haut à droite)
	local close = UIKit.chunky({
		Name = "Close", Color = UIKit.Role.danger, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -UIKit.px(12), 0, UIKit.px(12)),
		Size = UDim2.fromOffset(math.max(44, UIKit.textPx(52)), math.max(44, UIKit.textPx(52))), Round = 0.25, StrokePx = 3, Parent = root,
	})
	close.ZIndex = 9
	UIKit.text({ Text = "X", Outline = true, Max = 40, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.7, 0.7), ZIndex = 10, Parent = close })
	close.Activated:Connect(Panels.close)
	C.Gamepad.badge(close, Enum.KeyCode.ButtonB, { size = 0.55 })

	-- Manette : stick droit = déplacer l'arbre, gâchettes = zoom ; le nœud choisi (croix / stick gauche) reste
	-- à l'écran (l'arbre glisse pour le garder dans le cadre)
	local GuiService = game:GetService("GuiService")
	local padStick = Vector2.zero
	table.insert(conns, game:GetService("UserInputService").InputChanged:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			local v = Vector2.new(input.Position.X, -input.Position.Y)
			padStick = v.Magnitude > 0.2 and v or Vector2.zero
		end
	end))
	table.insert(conns, game:GetService("RunService").RenderStepped:Connect(function(dt)
		if not C.Gamepad.active() then
			return
		end
		local zoomIn = game:GetService("UserInputService"):IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR2)
		local zoomOut = game:GetService("UserInputService"):IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL2)
		local moved = false
		if zoomIn ~= zoomOut then
			tree.zoom = math.clamp(tree.zoom * (1 + (zoomIn and 1 or -1) * dt * 1.2), 0.5, 2)
			moved = true
		end
		if padStick.Magnitude > 0 then
			tree.pan -= padStick * dt * 700
			moved = true
		end
		local sel = GuiService.SelectedObject
		if sel and sel:IsDescendantOf(canvas) then
			local fp, fs = frame.AbsolutePosition, frame.AbsoluteSize
			local c = sel.AbsolutePosition + sel.AbsoluteSize / 2
			local margin = fs * 0.2
			local dx = math.min(0, fp.X + fs.X - margin.X - c.X) + math.max(0, fp.X + margin.X - c.X)
			local dy = math.min(0, fp.Y + fs.Y - margin.Y - c.Y) + math.max(0, fp.Y + margin.Y - c.Y)
			if dx ~= 0 or dy ~= 0 then
				tree.pan += Vector2.new(dx, dy) * math.min(1, dt * 8)
				moved = true
			end
		end
		if moved then
			place()
		end
	end))

	bg.Activated:Connect(function()
		if not tree.moved then
			tree.selected = nil
			for _, other in buttons do
				local s = other:FindFirstChild("Selected")
				if s then
					s:Destroy()
				end
			end
			showCard(nil)
		end
	end)

	-- Glisser pour déplacer, molette / pincer pour zoomer
	local UserInputService = game:GetService("UserInputService")
	local function inside(pos)
		local p, s = frame.AbsolutePosition, frame.AbsoluteSize
		return pos.X >= p.X and pos.X <= p.X + s.X and pos.Y >= p.Y and pos.Y <= p.Y + s.Y
	end
	local dragging, start, last, touches = false, nil, nil, 0
	table.insert(conns, UserInputService.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.Touch then
			touches += 1
		end
		if (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) and inside(input.Position) then
			dragging = true
			tree.moved = false
			start = Vector2.new(input.Position.X, input.Position.Y)
			last = start
		end
	end))
	table.insert(conns, UserInputService.InputChanged:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseWheel and inside(input.Position) then
			tree.zoom = math.clamp(tree.zoom * (1 + input.Position.Z * 0.12), 0.5, 2)
			place()
		elseif dragging and touches <= 1 and (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) then
			local pos = Vector2.new(input.Position.X, input.Position.Y)
			if (pos - start).Magnitude > 10 then
				tree.moved = true
			end
			if tree.moved then
				tree.pan += pos - last
				place()
			end
			last = pos
		end
	end))
	table.insert(conns, UserInputService.InputEnded:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.Touch then
			touches = math.max(0, touches - 1)
		end
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging = false
		end
	end))
	local pinchZoom
	table.insert(conns, UserInputService.TouchPinch:Connect(function(_, s, _, state)
		if state == Enum.UserInputState.Begin then
			pinchZoom = tree.zoom
			tree.moved = true
		elseif pinchZoom then
			tree.zoom = math.clamp(pinchZoom * s, 0.5, 2)
			place()
		end
	end))
end

-- Le cadre noir (pas de panneau à titre) : prend presque tout l'écran
local function openResearch(C)
	local UIKit = C.UIKit
	local dim = UIKit.new("TextButton", {
		Name = "PanelDim", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.4, Size = UDim2.fromScale(1, 1), ZIndex = 20, Selectable = false, Parent = C.gui,
	})
	local frame = UIKit.new("Frame", {
		Name = "ResearchFrame", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.96, 0.94),
		BackgroundColor3 = Color3.fromRGB(8, 8, 12), ClipsDescendants = true, Active = true, Parent = dim,
	})
	UIKit.corner(frame, 0.03)
	UIKit.stroke(frame, Color3.fromRGB(60, 60, 72), UIKit.px(2))
	return dim, frame
end

-- CARTE DES RÉGIONS -------------------------------------------------------------
-- (refait 2026-12-03, demande de l'auteur) : une grande carte verticale par monde, image de fond
-- (Config.Textures.worldCard, sinon dégradé des couleurs du monde + emoji), en bande qui défile de gauche à
-- droite (barre en bas, glisser au doigt). La position est gardée quand le menu se redessine ; à l'ouverture,
-- la bande montre le monde actuel.
local mapScroll = { content = nil, x = 0 }

local function renderMap(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	local st = C.state
	local old = content:FindFirstChild("Worlds")
	if old and mapScroll.content == content then
		mapScroll.x = old.CanvasPosition.X
	end
	local reopened = mapScroll.content ~= content
	mapScroll.content = content
	clear(content)
	local scroll = UIKit.new("ScrollingFrame", {
		Name = "Worlds", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.fromScale(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = UIKit.px(12), ScrollBarImageColor3 = UIKit.Theme.outline, ScrollBarImageTransparency = 0.2,
		HorizontalScrollBarInset = Enum.ScrollBarInset.Always, ElasticBehavior = Enum.ElasticBehavior.Always, Parent = content,
	})
	UIKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, UIKit.px(14)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll,
	})
	UIKit.new("UIPadding", {
		PaddingLeft = UDim.new(0, UIKit.px(10)), PaddingRight = UDim.new(0, UIKit.px(10)),
		PaddingTop = UDim.new(0, UIKit.px(6)), PaddingBottom = UDim.new(0, UIKit.px(8)), Parent = scroll,
	})
	local radius = UDim.new(0, UIKit.px(18))
	local function shade(parent, y, h, top, bottom)
		-- bande sombre en dégradé (haut ou bas de la carte) pour que le texte se lise sur n'importe quelle image
		local s = UIKit.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Position = UDim2.fromScale(0, y), Size = UDim2.fromScale(1, h), ZIndex = 2, Parent = parent })
		UIKit.new("UICorner", { CornerRadius = radius, Parent = s })
		UIKit.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(top, bottom), Parent = s })
	end
	local cardImages = Config.Textures.worldCard or {}
	for i, r in Config.Regions do
		local owned = table.find(st.regions, i) ~= nil
		local isNext = not owned and table.find(st.regions, i - 1) ~= nil
		local isCurrent = st.currentRegion == i
		-- Carte verticale : largeur = 0.62 × hauteur
		local f = UIKit.new("Frame", {
			Name = "World" .. i, BackgroundColor3 = r.layerColors[1], Size = UDim2.fromScale(0.62, 1), SizeConstraint = Enum.SizeConstraint.RelativeYY,
			LayoutOrder = i, Parent = scroll,
		})
		UIKit.new("UICorner", { CornerRadius = radius, Parent = f })
		-- Monde sélectionné : gros contour doré (demande de l'auteur 2026-12-05)
		if isCurrent then
			UIKit.doubleStroke(f, UIKit.Role.special, Color3.fromRGB(255, 240, 150), 8, 4)
		else
			UIKit.doubleStroke(f, UIKit.Theme.outline, Color3.fromRGB(255, 255, 255), 3, 2)
		end
		if cardImages[i] then
			local dim = owned and Color3.new(1, 1, 1) or Color3.fromRGB(120, 120, 130) -- monde fermé : image assombrie
			local img = UIKit.image({ Image = cardImages[i], ScaleType = Enum.ScaleType.Crop, ImageColor3 = dim, Size = UDim2.fromScale(1, 1), Parent = f })
			UIKit.new("UICorner", { CornerRadius = radius, Parent = img })
		else
			-- (dégradé sur un cadre à part : sur la carte, il teinterait aussi son contour)
			local bgf = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = f })
			UIKit.new("UICorner", { CornerRadius = radius, Parent = bgf })
			local darken = owned and 0 or 0.45
			UIKit.gradient(bgf, r.layerColors[1]:Lerp(Color3.new(0, 0, 0), darken), r.layerColors[3]:Lerp(Color3.new(0, 0, 0), darken))
			local emo = label(C, { Text = r.emoji, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromScale(0.62, 0.3), Parent = f })
			if not owned then
				emo.TextTransparency = 0.45
			end
		end
		shade(f, 0, 0.3, 0.35, 1)
		shade(f, 0.58, 0.42, 1, 0.25)
		label(C, { Text = r.name, Outline = true, Max = 30, Position = UDim2.fromScale(0.05, 0.04), Size = UDim2.fromScale(0.9, 0.1), TextColor3 = Color3.new(1, 1, 1), ZIndex = 3, Parent = f })
		smallLabel(C, { Text = r.theme, Outline = true, Max = 20, Position = UDim2.fromScale(0.08, 0.14), Size = UDim2.fromScale(0.84, 0.065), TextColor3 = Color3.fromRGB(255, 236, 170), ZIndex = 3, Parent = f })
		-- Badge 🌍 + numéro du monde, comme au Crate Shop et sur les socles (demande de l'auteur 2026-12-05)
		local badge = UIKit.new("Frame", {
			BackgroundColor3 = UIKit.Role.go, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.29),
			Size = UDim2.fromScale(0.44, 0.1), ZIndex = 3, Parent = f,
		})
		UIKit.corner(badge, 0.5)
		UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(2.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = badge })
		label(C, { Text = "🌍" .. tostring(i), Outline = true, OutlinePx = 2, Max = 26, ZIndex = 4, Position = UDim2.fromScale(0.08, 0.08), Size = UDim2.fromScale(0.84, 0.84), Parent = badge })
		local have, total = 0, #Config.ArtifactsByRegion[i].all
		for _, id in Config.ArtifactsByRegion[i].all do
			if st.artifacts[id] then
				have += 1
			end
		end
		local done = total > 0 and have >= total -- (trouvés dans la partie en cours : le bonus se regagne au prestige, 2026-12-03)
		smallLabel(C, {
			Text = (done and "🏆 " or "📖 ") .. ("Collection %d/%d"):format(have, total),
			Outline = true, Max = 22, Position = UDim2.fromScale(0.06, 0.69), Size = UDim2.fromScale(0.88, 0.075), TextColor3 = done and UIKit.Role.special or Color3.new(1, 1, 1), ZIndex = 3, Parent = f,
		})
		-- (plus de rangée d'icônes des objets du monde : retour de l'auteur 2026-12-01, « pas beau »)

		local text, color, action
		if owned then
			text, color, action = "⛏️ Find treasure here!", isCurrent and UIKit.Role.dig or UIKit.Role.ok, "dig" -- (vert vif : le bleu-gris faisait « bouton qui ne marche pas », retour de l'auteur 2026-12-03)
		elseif r.minPrestige and (st.prestige or 0) < r.minPrestige then
			text, color = r.minPrestige == 1 and "🔒 After your first Prestige" or ("🔒 After Prestige %d"):format(r.minPrestige), colors.panel
		elseif isNext then
			text = "🔓 $" .. Config.Format(r.unlockCost)
			color = st.money >= r.unlockCost and colors.green or colors.panel2
			action = "unlock"
		else
			text, color = "🔒 $" .. Config.Format(r.unlockCost), colors.panel
		end
		local b = UIKit.button({ Text = text, BackgroundColor3 = color, Position = UDim2.fromScale(0.06, 0.79), Size = UDim2.fromScale(0.88, 0.15), ZIndex = 3, Parent = f })
		if action == "unlock" and st.money >= r.unlockCost then
			UIKit.pulse(b, true)
		end
		b.Activated:Connect(function()
			if action == "dig" then
				if not isCurrent then
					C.Remotes.SelectRegion:InvokeServer(i)
				end
				Panels.close()
				C.startDig(true)
			elseif action == "unlock" then
				local ok, msg = C.Remotes.UnlockRegion:InvokeServer(i)
				if ok then
					UIKit.confetti(C.gui, 60, 3)
				else
					C.toast(msg or "You can't do that", "error")
				end
			end
		end)
	end
	-- Position de la bande : la même après un redessin ; à l'ouverture, le monde actuel au centre (auteur 2026-12-05)
	task.defer(function()
		if not scroll.Parent then
			return
		end
		local maxX = math.max(0, scroll.AbsoluteCanvasSize.X - scroll.AbsoluteWindowSize.X)
		local x = mapScroll.x
		if reopened then
			local card = scroll:FindFirstChild("World" .. (st.currentRegion or 1))
			x = card and (card.AbsolutePosition.X - scroll.AbsolutePosition.X + scroll.CanvasPosition.X + card.AbsoluteSize.X / 2 - scroll.AbsoluteWindowSize.X / 2) or 0
		end
		scroll.CanvasPosition = Vector2.new(math.clamp(x, 0, maxX), 0)
	end)
end

-- CÉRÉMONIE DE PRESTIGE ---------------------------------------------------------
local function ceremony(C, level)
	local UIKit = C.UIKit
	local colors = UIKit.Colors
	local overlay = UIKit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(16, 18, 60), BackgroundTransparency = 0.1, ZIndex = 40, Parent = C.gui })
	local title = UIKit.text({ Text = "🔄 PRESTIGE!", Outline = true, OutlinePx = 4, Max = 80, TextColor3 = colors.accent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.35), Size = UDim2.fromScale(0.8, 0.14), Parent = overlay })
	UIKit.popIn(title, 0.2)
	UIKit.sound("fanfare", 1, 0.8)
	UIKit.confetti(overlay, 120, 5)
	task.wait(1.6)
	-- (Floor 0 = rez-de-chaussée : le prestige n donne l'étage n)
	local sub = UIKit.text({ Text = ("🏛️ Floor %d unlocked!"):format(level), Outline = true, Max = 50, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromScale(0.7, 0.1), Parent = overlay })
	UIKit.popIn(sub, 0.2)
	task.wait(1.4)
	local sub2 = UIKit.text({ Outline = true, Max = 40,
		Text = ("x%s money  ·  +%d%% visitors  ·  +%d 🔬"):format(C.Config.Format(C.Config.Prestige.incomeMult ^ level),
			math.floor((C.Config.Prestige.visitorMult ^ level - 1) * 100 + 0.5), C.Config.PrestigeResearch(level)),
		TextColor3 = colors.green, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.65), Size = UDim2.fromScale(0.7, 0.07), Parent = overlay,
	})
	UIKit.popIn(sub2, 0.2)
	UIKit.sound("success", 1.1, 0.5)
	UIKit.confetti(overlay, 80, 4)
	task.wait(3)
	TweenService:Create(overlay, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	for _, d in overlay:GetDescendants() do
		if d:IsA("TextLabel") then
			TweenService:Create(d, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		end
	end
	task.wait(0.6)
	overlay:Destroy()
end

-- PRESTIGE (bouton « Prestige » à droite, retour de l'auteur 2026-12-01 : style « Renaissance ») -----------
-- Seulement ce qu'on gagne (bonus définitifs, en tuiles) et le prix (barre d'argent), demande de l'auteur
-- 2026-12-01. Gros bouton vert en bas (deux appuis : le premier prévient que tout repart de zéro).
-- Le serveur revérifie tout.
local function rewardTile(C, parent, i, n, image, emoji, text, color)
	-- (refait 2026-12-03, demande de l'auteur « très laid » : lumières des cartes du Store, icônes du HUD,
	-- l'icône rebondit en vague d'une carte à l'autre)
	local UIKit = C.UIKit
	local gap = 0.025
	local w = (1 - gap * (n + 1)) / n
	local t = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale(gap + (i - 1) * (w + gap), 0.09), Size = UDim2.fromScale(w, 0.82), Parent = parent })
	UIKit.corner(t, 0.12)
	UIKit.gradient(t, color:Lerp(Color3.new(1, 1, 1), 0.25), color:Lerp(Color3.new(0, 0, 0), 0.25))
	local glow = color:Lerp(Color3.new(1, 1, 1), 0.35)
	UIKit.doubleStroke(t, UIKit.Theme.outline, color:Lerp(Color3.new(1, 1, 1), 0.6), 4, 2.5)
	UIKit.cardLights(t, { glow = glow, corner = 0.12, icon = { 0.5, 0.4, 0.8 }, order = i, sparkles = 3 })
	local icon
	if image then
		icon = UIKit.image({ Image = image, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromScale(0.72, 0.56), ZIndex = 3, Parent = t })
	else
		icon = label(C, { Text = emoji, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromScale(0.7, 0.56), ZIndex = 3, Parent = t })
	end
	local sc = UIKit.getScale(icon)
	task.delay(0.15 * i, function()
		if icon.Parent then
			TweenService:Create(sc, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.1 }):Play()
		end
	end)
	label(C, { Text = text, Outline = true, OutlinePx = 3, Max = 30, TextColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale(0.04, 0.74), Size = UDim2.fromScale(0.92, 0.22), ZIndex = 3, Parent = t })
end

-- Barre de condition : fond gris foncé, remplissage vert, texte à contour, ✅ quand c'est fait
local function needBar(C, parent, pos, size, max, night)
	local UIKit = C.UIKit
	local box = UIKit.new("Frame", { BackgroundColor3 = Color3.fromRGB(110, 104, 112), Position = pos, Size = size, Parent = parent })
	UIKit.corner(box, 0.18)
	if night then
		-- (Prestige : même nuit violette et liseré doré que le plateau, 2026-12-03)
		box.BackgroundColor3 = Color3.new(1, 1, 1)
		UIKit.gradient(box, Color3.fromRGB(70, 40, 130), Color3.fromRGB(24, 18, 60))
		UIKit.doubleStroke(box, UIKit.Theme.outline, Color3.fromRGB(255, 215, 90), 3.5, 2)
	else
		UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(3.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = box })
	end
	local fill = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = box })
	UIKit.corner(fill, 0.18)
	UIKit.gradient(fill, Color3.fromRGB(90, 230, 80), Color3.fromRGB(30, 150, 40))
	local txt = label(C, { Text = "", Outline = true, OutlinePx = 3, Max = max or 40, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.94, 0.7), ZIndex = 2, Parent = box })
	return function(ratio, text, done)
		fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
		txt.Text = (done and "✅ " or "") .. text
	end
end

local function renderPrestige(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local st = C.state
	local P = Config.Prestige
	clear(content)

	-- Ce qu'on gagne, pour toujours
	label(C, { Text = "You get forever:", Outline = true, OutlinePx = 3, Max = 36, TextColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 0.09), Parent = content })
	-- Plateau : nuit violette avec rayons qui tournent lentement (plus de gris, demande de l'auteur 2026-12-03)
	local tray = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), ClipsDescendants = true, Position = UDim2.fromScale(0.02, 0.1), Size = UDim2.fromScale(0.96, 0.4), Parent = content })
	UIKit.corner(tray, 0.1)
	UIKit.gradient(tray, Color3.fromRGB(70, 40, 130), Color3.fromRGB(24, 18, 60))
	UIKit.doubleStroke(tray, UIKit.Theme.outline, Color3.fromRGB(255, 215, 90), 3.5, 2)
	local sun = UIKit.new("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.3, 1.3), SizeConstraint = Enum.SizeConstraint.RelativeXX, Parent = tray,
	})
	for k = 0, 7 do
		local ray = UIKit.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(255, 220, 120), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.08, 1), Rotation = k * 22.5, Parent = sun,
		})
		UIKit.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.82), NumberSequenceKeypoint.new(1, 1),
		}), Parent = ray })
	end
	local spin = TweenService:Create(sun, TweenInfo.new(24, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 360 })
	spin:Play()
	sun.Destroying:Connect(function()
		spin:Cancel()
	end)
	-- Icônes du HUD (argent, visiteurs, recherche 🧪, ascenseur des étages)
	local tiles = {
		{ Config.Icons.ui_cash, "💰", "x" .. Config.Format(P.incomeMult) .. " Money", Color3.fromRGB(60, 200, 70) },
		{ Config.Icons.ui_player, "🚶", ("+%d%% Visitors"):format(math.floor((P.visitorMult - 1) * 100 + 0.5)), Color3.fromRGB(240, 90, 170) },
		{ Config.Icons.ui_potion, "🧪", ("+%d Research"):format(Config.PrestigeResearch((st.prestige or 0) + 1)), Color3.fromRGB(150, 80, 240) },
		{ Config.Icons.hud_elevator, "🛗", "+1 Floor", Color3.fromRGB(40, 140, 255) },
	}
	for i, t in tiles do
		rewardTile(C, tray, i, #tiles, t[1], t[2], t[3], t[4])
	end

	-- Le prix : il faut avoir la somme, payée en signant le prestige
	label(C, { Text = "Price:", Outline = true, OutlinePx = 3, Max = 36, TextColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale(0, 0.54), Size = UDim2.fromScale(1, 0.09), Parent = content })
	local moneyBar = needBar(C, content, UDim2.fromScale(0.2, 0.64), UDim2.fromScale(0.6, 0.13), 44, true)

	local btn, btnLabel = UIKit.roleButton({ Role = "off", Text = "Prestige", Max = 40, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(0.4, 0.14), Parent = content })
	local armed = false

	local function update(s)
		local need = s.prestigeNeed or 0
		local earned = s.money or 0
		moneyBar(need > 0 and earned / need or 1, ("$%s / $%s"):format(Config.Format(math.min(earned, need)), Config.Format(need)), earned >= need)
		if not armed then
			UIKit.recolor(btn, s.canPrestige and UIKit.Role.ok or UIKit.Role.off)
			UIKit.pulse(btn, s.canPrestige == true)
		end
	end
	if current then
		current.live = update
		-- Go Prestige (suite du parcours, ClientMain C.prestigeGuide) : projecteur sur le bouton (2 touchers)
		current.guide = function(s)
			return C.prestigeGuide and C.prestigeGuide(s) and btn or nil
		end
	end
	update(st)

	btn.Activated:Connect(function()
		local s = C.state
		if not s.canPrestige then
			UIKit.sound("error", 1, 0.5)
			C.toast(("You need $%s!"):format(Config.Format(s.prestigeNeed or 0)))
			return
		end
		if not armed then
			-- Premier appui : on demande confirmation (tout repart de zéro, arbre compris)
			armed = true
			btnLabel.Text = "Restart all? Tap again!"
			UIKit.recolor(btn, UIKit.Role.special)
			task.delay(4, function()
				if btn.Parent and armed then
					armed = false
					btnLabel.Text = "Prestige"
					update(C.state)
				end
			end)
			return
		end
		armed = false
		local ok, levelOrMsg = C.Remotes.Prestige:InvokeServer()
		Panels.close()
		if ok then
			C.busy = true
			C.hud.Visible = false
			ceremony(C, levelOrMsg)
			C.busy = false
			C.hud.Visible = true
			C.refresh()
		else
			C.toast(levelOrMsg or "You can't do that", "error")
		end
	end)
end

local function keyPrestige(C)
	local st = C.state
	return tostring(st.prestige) .. "," .. tostring(st.canPrestige)
end

-- MA COLLECTION (bouton « My Collection » à droite) : les objets exposés dans le musée, du plus rentable
-- au moins rentable, avec leur revenu ; STORE les range dans la barre d'objets (remote StoreItem, vérifié
-- côté serveur). Revenu affiché = valeur × niveau × multiplicateur × visiteurs par seconde (comme le serveur).
local function itemIncome(C, st, id)
	local def = C.Config.ArtifactsById[id]
	if not def then
		return 0
	end
	local owned = st.artifacts[id]
	local level = owned and owned.level or 1
	return def.value * C.Config.Museum.levelMult ^ (level - 1) * C.Config.Museum.visitorPay * (st.multiplier or 1) * (st.visitorsPerMin or 0) / 60
		* C.Config.WorldBonus(C.Config.RunCollections(st.artifacts), st.worldMaxed, def.region, st.prestige)
end

local function renderCollection(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local st = C.state
	clear(content)
	local list = {}
	local total = 0
	for uid, p in st.placed do
		if Config.ArtifactsById[p.id] then
			local inc = itemIncome(C, st, p.id)
			total += inc
			table.insert(list, { uid = uid, id = p.id, f = p.f or 0, income = inc })
		end
	end
	-- Rangés par étage (demande de l'auteur 2026-12-02), puis du plus rentable au moins rentable
	table.sort(list, function(a, b)
		if a.f ~= b.f then
			return a.f < b.f
		end
		if a.income ~= b.income then
			return a.income > b.income
		end
		return a.uid < b.uid
	end)
	local perFloor = {}
	for _, e in list do
		local pf = perFloor[e.f] or { n = 0, income = 0 }
		pf.n += 1
		pf.income += e.income
		perFloor[e.f] = pf
	end

	label(C, {
		Text = ("On display: %d   ·   $%s/s"):format(#list, Config.Format(total)), Outline = true, OutlinePx = 3, Max = 30,
		TextColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 0.08), Parent = content,
	})
	if #list == 0 then
		label(C, {
			Text = "Nothing on display yet!\nOpen crates and place your treasures in your museum.", TextWrapped = true, Max = 26,
			Position = UDim2.fromScale(0.05, 0.3), Size = UDim2.fromScale(0.9, 0.3), Parent = content,
		})
		return
	end
	local scroll = UIKit.new("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromScale(0, 0.1), Size = UDim2.fromScale(1, 0.82),
		CanvasSize = UDim2.fromScale(1, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = UIKit.px(10), ScrollBarImageColor3 = UIKit.Theme.goldDark, Parent = content,
	})
	UIKit.new("UIPadding", { PaddingTop = UDim.new(0, UIKit.px(6)), PaddingBottom = UDim.new(0, UIKit.px(6)), PaddingLeft = UDim.new(0, UIKit.px(6)), PaddingRight = UDim.new(0, UIKit.px(16)), Parent = scroll })
	UIKit.new("UIListLayout", { Padding = UDim.new(0, UIKit.px(8)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	fitCanvas(scroll)
	local order, lastFloor = 0, nil
	for _, e in list do
		-- En-tête d'étage : « 🛗 FLOOR 1 · 7 · $X/s »
		if e.f ~= lastFloor then
			lastFloor = e.f
			order += 1
			local pf = perFloor[e.f]
			local head = UIKit.new("Frame", { BackgroundColor3 = UIKit.Theme.goldDark or UIKit.Theme.gold, LayoutOrder = order, Size = UDim2.fromScale(1, 0), Parent = scroll })
			UIKit.new("UIAspectRatioConstraint", { AspectRatio = 9, AspectType = Enum.AspectType.ScaleWithParentSize, DominantAxis = Enum.DominantAxis.Width, Parent = head })
			UIKit.corner(head, 0.35)
			UIKit.stroke(head, UIKit.Theme.outline, UIKit.px(2.5))
			label(C, {
				Text = ("🛗 FLOOR %d   ·   %d   ·   $%s/s"):format(e.f + 1, pf.n, Config.Format(pf.income)), Outline = true, OutlinePx = 2.5, Max = 24,
				TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.03, 0.1), Size = UDim2.fromScale(0.94, 0.8), Parent = head,
			})
		end
		order += 1
		local def = Config.ArtifactsById[e.id]
		local rar = Config.Rarity[def.rarity]
		local owned = st.artifacts[e.id]
		-- Ligne sur fond blanc (retour de l'auteur 2026-12-02)
		local row = UIKit.tile({ LayoutOrder = order, Size = UDim2.fromScale(1, 0), Round = 0.12, Color = Color3.new(1, 1, 1), Parent = scroll })
		UIKit.new("UIAspectRatioConstraint", { AspectRatio = 3.6, AspectType = Enum.AspectType.ScaleWithParentSize, DominantAxis = Enum.DominantAxis.Width, Parent = row })
		-- Vignette = petite carte de l'Index (même habillage : fond sombre qui prend la couleur de la rareté, « #003 »,
		-- modèle 3D, pastille de niveau dorée « Lv 2 », « ⭐ Lv 3 » au max ; retour de l'auteur 2026-12-02)
		local lv = owned and owned.level or 1
		local thumb = UIKit.new("Frame", { Position = UDim2.fromScale(0.02, 0.08), Size = UDim2.fromScale(0.84, 0.84), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = row })
		UIKit.corner(thumb, 0.1)
		UIKit.rarityFill(thumb, rar.color) -- (fond sombre de l'Index, 2026-12-03)
		UIKit.stroke(thumb, UIKit.CardStroke, UIKit.px(3))
		smallLabel(C, { Text = ("#%03d"):format(def.number), Max = 14, Outline = true, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.07, 0.03), Size = UDim2.fromScale(0.5, 0.15), Parent = thumb })
		UIKit.image({ Image = UIKit.icon(e.id) or "", Position = UDim2.fromScale(0.12, 0.14), Size = UDim2.fromScale(0.76, 0.62), Parent = thumb })
		local chip = UIKit.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(30, 20, 12), AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.95), Size = UDim2.fromScale(0.5, 0.17), ZIndex = 6, Parent = thumb,
		})
		UIKit.corner(chip, 0.5)
		UIKit.stroke(chip, BAR_GOLD, UIKit.px(2))
		UIKit.text({ Text = lv >= Config.ItemMaxLevel(e.id, st.prestige) and ("⭐ Lv " .. lv) or ("Lv " .. lv), Outline = true, OutlinePx = 2, Max = 12, TextColor3 = BAR_GOLD, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.84, 0.78), ZIndex = 7, Parent = chip })
		-- Nom (blanc à contour, comme dans l'Index), revenu, rareté (à sa couleur, comme dans l'Index)
		label(C, {
			Text = def.name, Outline = true, OutlinePx = 2.5, Max = 28, TextColor3 = Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.28, 0.08), Size = UDim2.fromScale(0.42, 0.34), Parent = row,
		})
		label(C, {
			Text = "$" .. Config.Format(e.income) .. "/s", Outline = true, OutlinePx = 2.5, Max = 26, TextColor3 = UIKit.Theme.money,
			TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.28, 0.42), Size = UDim2.fromScale(0.42, 0.28), Parent = row,
		})
		smallLabel(C, {
			Text = rar.name, Max = 22, Outline = true, OutlinePx = 2, TextColor3 = rar.color,
			TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.28, 0.7), Size = UDim2.fromScale(0.42, 0.22), Parent = row,
		})
		local store = UIKit.roleButton({ Role = "store", Text = "STORE", Max = 26, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.98, 0.5), Size = UDim2.fromScale(0.26, 0.62), Parent = row })
		store.Activated:Connect(function()
			local ok = C.Remotes.StoreItem:InvokeServer(e.uid)
			if ok then
				UIKit.sound("place", 0.9, 0.6)
				C.toast(def.name .. " is back in your bar!")
			else
				C.toast("You can't do that", "error")
			end
		end)
	end
	smallLabel(C, {
		Text = "💡 Stored items go back to your bar: place them again anytime!", Max = 18, TextColor3 = UIKit.Light.muted,
		Position = UDim2.fromScale(0, 0.93), Size = UDim2.fromScale(1, 0.07), Parent = content,
	})
end

local function keyCollection(C)
	local st = C.state
	local parts = { string.format("%.4g", st.multiplier or 1), string.format("%.4g", st.visitorsPerMin or 0) }
	for uid, p in st.placed do
		local owned = st.artifacts[p.id]
		table.insert(parts, uid .. ":" .. tostring(owned and owned.level))
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

-- STAND SELL : « MY INVENTORY » = les objets pas encore posés, chacun vendable ; chaque SELL et « SELL ALL » en deux
-- appuis. Les prix viennent du serveur (st.sellPrices) : affiché = payé.
local function sellItems(C, ids)
	local ok, count, total = C.Remotes.SellItems:InvokeServer(ids)
	if ok then
		C.UIKit.sound("success", 1, 0.65)
		C.toast(("💰 Sold %d item%s: +$%s"):format(count, count == 1 and "" or "s", C.Config.Format(total)), "big")
	else
		C.toast(count or "You can't sell that", "error")
	end
end

local function renderSell(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local st = C.state
	clear(content)
	-- Doublon d'un trésor au max (BoxService.Grant) : vendu au niveau 1 (st.sellPrices) ; le trésor lui-même, s'il
	-- n'est pas posé, au prix de son niveau (st.sellMain : sa ligne vient en dernier pour cet objet)
	local prices, mains = st.sellPrices or {}, st.sellMain or {}
	local list, total, left = {}, 0, {}
	for _, id in st.inventory do
		left[id] = (left[id] or 0) + 1
	end
	for _, id in st.inventory do
		if Config.ArtifactsById[id] then
			left[id] -= 1
			local main = mains[id] ~= nil and left[id] == 0
			local price = (main and mains[id] or prices[id]) or 0
			local owned = st.artifacts[id]
			local spare = mains[id] ~= nil and not main or (C.isSpare and C.isSpare(st, id))
			total += price
			table.insert(list, { id = id, price = price, level = spare and 1 or (owned and owned.level or 1) })
		end
	end
	-- Caisses du sac, vendables sans les ouvrir (st.crateSell : prix du serveur) ; une ligne par caisse
	local crateSell = st.crateSell or {}
	for key, n in st.boxes or {} do
		local kind = Config.ParseBoxKey(key)
		if Config.Boxes[kind] and crateSell[key] then
			for _ = 1, n do
				total += crateSell[key]
				table.insert(list, { id = "b:" .. key, crate = key, price = crateSell[key] })
			end
		end
	end
	table.sort(list, function(a, b)
		if a.price ~= b.price then
			return a.price > b.price
		end
		return a.id < b.id
	end)

	-- Bandeau : MY INVENTORY, valeur totale, SELL ALL
	local top = UIKit.tile({ Size = UDim2.fromScale(1, 0.2), Round = 0.18, Parent = content })
	label(C, {
		Text = "🎒 MY INVENTORY", Outline = true, OutlinePx = 3, Max = 30, TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.04, 0.08), Size = UDim2.fromScale(0.56, 0.44), Parent = top,
	})
	label(C, {
		Text = "Worth $" .. Config.Format(total), Outline = true, OutlinePx = 2.5, Max = 26, TextColor3 = UIKit.Theme.money,
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.04, 0.54), Size = UDim2.fromScale(0.56, 0.36), Parent = top,
	})
	local all, allLabel = UIKit.roleButton({
		Role = #list > 0 and "ok" or "off", Text = "SELL ALL", Max = 30, AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.97, 0.5), Size = UDim2.fromScale(0.34, 0.72), Parent = top,
	})
	local armed = 0
	all.Activated:Connect(function()
		if #list == 0 then
			return
		end
		if os.clock() - armed > 4 then
			armed = os.clock()
			allLabel.Text = "Sure? Tap again!"
			UIKit.recolor(all, UIKit.Role.danger)
			UIKit.sound("ui", 1, 0.4)
			task.delay(4, function()
				if allLabel.Parent and os.clock() - armed >= 4 then
					allLabel.Text = "SELL ALL"
					UIKit.recolor(all, UIKit.Role.ok)
				end
			end)
			return
		end
		armed = 0
		local ids = {}
		for _, e in list do
			table.insert(ids, e.id)
		end
		sellItems(C, ids)
	end)

	if #list == 0 then
		label(C, {
			Text = "No items in your inventory", Max = 30, Position = UDim2.fromScale(0.05, 0.38), Size = UDim2.fromScale(0.9, 0.14), Parent = content,
		})
		smallLabel(C, {
			Text = "Open crates: treasures you don't place show up here.", TextWrapped = true, TextColor3 = UIKit.Light.muted,
			Position = UDim2.fromScale(0.05, 0.54), Size = UDim2.fromScale(0.9, 0.1), Parent = content,
		})
		return
	end
	local scroll = UIKit.new("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromScale(0, 0.22), Size = UDim2.fromScale(1, 0.7),
		CanvasSize = UDim2.fromScale(1, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = UIKit.px(10), ScrollBarImageColor3 = UIKit.Theme.goldDark, Parent = content,
	})
	UIKit.new("UIPadding", { PaddingTop = UDim.new(0, UIKit.px(6)), PaddingBottom = UDim.new(0, UIKit.px(6)), PaddingLeft = UDim.new(0, UIKit.px(6)), PaddingRight = UDim.new(0, UIKit.px(16)), Parent = scroll })
	UIKit.new("UIListLayout", { Padding = UDim.new(0, UIKit.px(8)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	fitCanvas(scroll)
	for i, e in list do
		local kind, region = Config.ParseBoxKey(e.crate or "")
		local box = e.crate and Config.Boxes[kind]
		local def = box and { name = box.name, rarity = box.rarity } or Config.ArtifactsById[e.id]
		local rar = Config.Rarity[def.rarity]
		local owned = not box and st.artifacts[e.id]
		-- Lignes basses (5:1) : plusieurs objets visibles sans défiler
		local row = UIKit.tile({ LayoutOrder = i, Size = UDim2.fromScale(1, 0), Round = 0.14, Parent = scroll })
		UIKit.new("UIAspectRatioConstraint", { AspectRatio = 5.2, AspectType = Enum.AspectType.ScaleWithParentSize, DominantAxis = Enum.DominantAxis.Width, Parent = row })
		local thumb = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale(0.015, 0.1), Size = UDim2.fromScale(0.8, 0.8), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = row })
		UIKit.corner(thumb, 0.14)
		UIKit.gradient(thumb, rar.color:Lerp(Color3.new(1, 1, 1), 0.3), rar.color:Lerp(Color3.new(0, 0, 0), 0.15))
		UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = thumb })
		UIKit.image({ Image = (box and UIKit.icon("box_" .. kind) or UIKit.icon(e.id)) or "", Position = UDim2.fromScale(0.08, 0.08), Size = UDim2.fromScale(0.84, 0.84), Parent = thumb })
		local reg = box and Config.Regions[region]
		if reg then
			label(C, { Text = reg.emoji, Max = 22, AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1.05, 1.05), Size = UDim2.fromScale(0.4, 0.4), Parent = thumb })
		end
		label(C, {
			Text = def.name, Outline = true, OutlinePx = 2.5, Max = 24, TextColor3 = rar.color:Lerp(Color3.new(1, 1, 1), 0.2),
			TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.19, 0.1), Size = UDim2.fromScale(0.52, 0.4), Parent = row,
		})
		label(C, {
			Text = "$" .. Config.Format(e.price), Outline = true, OutlinePx = 2.5, Max = 22, TextColor3 = UIKit.Theme.money,
			TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.19, 0.52), Size = UDim2.fromScale(0.2, 0.38), Parent = row,
		})
		smallLabel(C, {
			Text = box and ("World %d"):format(region) or ("%s  ·  Lv %d"):format(rar.name, e.level or (owned and owned.level) or 1), Max = 15, TextColor3 = UIKit.Light.muted,
			TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.4, 0.56), Size = UDim2.fromScale(0.32, 0.3), Parent = row,
		})
		-- Double validation (retour de l'auteur 2026-12-01) : 1er appui = « Sure? » en rouge, 2e appui
		-- dans les 4 s = vente (comme SELL ALL)
		local sell, sellLabel = UIKit.roleButton({ Role = "ok", Text = "SELL", Max = 24, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.98, 0.5), Size = UDim2.fromScale(0.24, 0.7), Parent = row })
		local rowArmed = 0
		sell.Activated:Connect(function()
			if os.clock() - rowArmed > 4 then
				rowArmed = os.clock()
				sellLabel.Text = "Sure?"
				UIKit.recolor(sell, UIKit.Role.danger)
				UIKit.sound("ui", 1, 0.4)
				task.delay(4, function()
					if sellLabel.Parent and os.clock() - rowArmed >= 4 then
						sellLabel.Text = "SELL"
						UIKit.recolor(sell, UIKit.Role.ok)
					end
				end)
				return
			end
			rowArmed = 0
			sellItems(C, { e.id })
		end)
	end
	smallLabel(C, {
		Text = "💡 Sold items stay in your Index. Find them again in crates!", Max = 18, TextColor3 = UIKit.Light.muted,
		Position = UDim2.fromScale(0, 0.93), Size = UDim2.fromScale(1, 0.07), Parent = content,
	})
end

local function keySell(C)
	local st = C.state
	local parts = {}
	for _, id in st.inventory do
		table.insert(parts, id .. ":" .. tostring((st.sellPrices or {})[id]) .. ":" .. tostring((st.sellMain or {})[id]))
	end
	for key, n in st.boxes or {} do
		table.insert(parts, "b:" .. key .. "x" .. n .. ":" .. tostring((st.crateSell or {})[key]))
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

-- STAND CRATE SHOP : les caisses déjà obtenues (type + monde), avec leurs taux de tirage, achetées avec des
-- tokens seulement (bouton violet, prix fixe Config.Tokens.crate ; solde « 🪙 n +1/3min » en haut ; plus de bouton
-- en dollars, demandes de l'auteur 2026-12-03). Prix et liste viennent du serveur (st.crateShop).
local function crateOrder(C, key)
	local kind, region = C.Config.ParseBoxKey(key)
	return region * 10 + (table.find(C.Config.BoxOrder, kind) or 9)
end

local function renderCrates(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local st = C.state
	clear(content)
	local list = table.clone(st.crateShop or {})
	table.sort(list, function(a, b)
		return crateOrder(C, a.key) < crateOrder(C, b.key)
	end)
	local buttons = {}
	local count -- (solde de tokens en haut du stand)
	if current then
		current.live = function(s)
			if count then
				count.Text = tostring(tonumber(s.tokens) or 0)
			end
			for _, e in buttons do
				UIKit.recolor(e.b, (tonumber(s.tokens) or 0) >= e.tokens and UIKit.Role.token or UIKit.Role.off)
			end
		end
	end
	-- Tokens du joueur en haut du stand
	local bar = UIKit.new("Frame", { Name = "Tokens", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.09), Parent = content })
	UIKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, UIKit.px(8)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = bar,
	})
	UIKit.image({ Image = Config.Icons.ui_token, Size = UDim2.fromScale(1.1, 1.1), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = 1, Parent = bar })
	count = UIKit.new("TextLabel", {
		Name = "Count", BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = tostring(tonumber(st.tokens) or 0), TextColor3 = UIKit.Theme.token,
		TextSize = UIKit.textPx(34), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), LayoutOrder = 2, Parent = bar,
	})
	UIKit.outlineText(count, UIKit.px(3.5), UIKit.Theme.outline)
	local rate = UIKit.new("TextLabel", {
		BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = ("+%d  /%dmin"):format(Config.Tokens.per, Config.Tokens.every // 60), -- (espacé, demande de l'auteur 2026-12-03)
		TextColor3 = Color3.new(1, 1, 1), TextSize = UIKit.textPx(22), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 0.8), LayoutOrder = 3, Parent = bar,
	})
	UIKit.outlineText(rate, UIKit.px(2.5), UIKit.Theme.outline)
	if #list == 0 then
		label(C, {
			Text = "No crates yet!", Max = 30, Position = UDim2.fromScale(0.05, 0.3), Size = UDim2.fromScale(0.9, 0.14), Parent = content,
		})
		smallLabel(C, {
			Text = "Dig up a crate once and you can buy it here.", TextWrapped = true, TextColor3 = UIKit.Light.muted,
			Position = UDim2.fromScale(0.05, 0.46), Size = UDim2.fromScale(0.9, 0.1), Parent = content,
		})
		return
	end
	local scroll = UIKit.new("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromScale(0, 0.1), Size = UDim2.fromScale(1, 0.82),
		CanvasSize = UDim2.fromScale(1, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = UIKit.px(10), ScrollBarImageColor3 = UIKit.Theme.goldDark, Parent = content,
	})
	UIKit.new("UIPadding", { PaddingTop = UDim.new(0, UIKit.px(6)), PaddingBottom = UDim.new(0, UIKit.px(6)), PaddingLeft = UDim.new(0, UIKit.px(6)), PaddingRight = UDim.new(0, UIKit.px(16)), Parent = scroll })
	UIKit.new("UIListLayout", { Padding = UDim.new(0, UIKit.px(8)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	fitCanvas(scroll)
	local grey = Color3.fromRGB(150, 150, 150)
	for i, e in list do
		local kind, region = Config.ParseBoxKey(e.key)
		local box, reg = Config.Boxes[kind], Config.Regions[region]
		if box and reg then
			local rar = Config.Rarity[box.rarity]
			-- Caisse jamais trouvée : grisée + cadenas, taux visibles (ce qu'on peut encore gagner)
			local locked = e.locked == true
			local tint = locked and grey or rar.color
			local row = UIKit.tile({ LayoutOrder = i, Size = UDim2.fromScale(1, 0), Round = 0.14, Parent = scroll })
			UIKit.new("UIAspectRatioConstraint", { AspectRatio = 4.2, AspectType = Enum.AspectType.ScaleWithParentSize, DominantAxis = Enum.DominantAxis.Width, Parent = row })
			local thumb = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale(0.015, 0.1), Size = UDim2.fromScale(0.8, 0.8), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = row })
			UIKit.corner(thumb, 0.14)
			UIKit.gradient(thumb, tint:Lerp(Color3.new(1, 1, 1), 0.3), tint:Lerp(Color3.new(0, 0, 0), 0.15))
			UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = thumb })
			UIKit.image({
				Image = UIKit.icon("box_" .. kind) or "", Position = UDim2.fromScale(0.08, 0.08), Size = UDim2.fromScale(0.84, 0.84),
				ImageColor3 = locked and Color3.fromRGB(90, 90, 90) or Color3.new(1, 1, 1), ImageTransparency = locked and 0.35 or 0, Parent = thumb,
			})
			if locked then
				label(C, { Text = "🔒", Max = 30, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.6, 0.6), Parent = thumb })
			end
			label(C, { Text = reg.emoji, Max = 22, AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1.05, 1.05), Size = UDim2.fromScale(0.4, 0.4), Parent = thumb })
			-- Monde d'origine : 🌍 + numéro dans la bulle en haut à gauche de l'icône (demande de l'auteur 2026-12-03 ;
			-- avant : le numéro seul dans un rond)
			local badge = UIKit.new("Frame", {
				BackgroundColor3 = UIKit.Role.go, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.18, 0.06),
				Size = UDim2.fromScale(0.72, 0.4), ZIndex = 3, Parent = thumb,
			})
			UIKit.corner(badge, 0.5)
			UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(2.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = badge })
			label(C, { Text = "🌍" .. tostring(region), Outline = true, OutlinePx = 2, Max = 20, ZIndex = 4, Position = UDim2.fromScale(0.08, 0.08), Size = UDim2.fromScale(0.84, 0.84), Parent = badge })
			label(C, {
				Text = box.name, Outline = true, OutlinePx = 2.5, Max = 24, TextColor3 = tint:Lerp(Color3.new(1, 1, 1), 0.2),
				TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.23, 0.06), Size = UDim2.fromScale(0.36, 0.3), Parent = row,
			})
			smallLabel(C, {
				Text = ("World %d · %s"):format(region, reg.name), Max = 15, TextColor3 = UIKit.Light.muted,
				TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.23, 0.36), Size = UDim2.fromScale(0.36, 0.22), Parent = row,
			})
			-- Taux de tirage affichés (garde-fou public jeune), chance du joueur comprise : affiché = tiré
			smallLabel(C, {
				Text = Config.BoxOddsText(kind, st.effects and st.effects.luck or 0, region), Max = 13, TextColor3 = UIKit.Light.muted,
				TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.23, 0.62), Size = UDim2.fromScale(0.36, 0.26), Parent = row,
			})
			if locked then
				local b = UIKit.roleButton({
					Role = "off", Text = "🔒 LOCKED", Max = 20,
					AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.98, 0.5), Size = UDim2.fromScale(0.25, 0.66), Parent = row,
				})
				b.Activated:Connect(function()
					C.toast(("Dig up a %s in World %d to unlock it!"):format(box.name, region))
				end)
				continue
			end
			-- Payée en tokens seulement (prix fixe ; bouton en dollars retiré, demande de l'auteur 2026-12-03)
			local tokens = tonumber(e.tokens) or 0
			local b = UIKit.roleButton({
				Name = "TokenBuy", Role = (tonumber(st.tokens) or 0) >= tokens and "token" or "off", Text = "🪙 " .. tokens, Max = 24,
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.98, 0.5), Size = UDim2.fromScale(0.19, 0.66), Parent = row,
			})
			table.insert(buttons, { b = b, tokens = tokens })
			b.Activated:Connect(function()
				if C.busy then
					return -- (une roulette tourne déjà)
				end
				local ok, msg = C.Remotes.BuyCrate:InvokeServer(e.key)
				if ok then
					UIKit.sound("buy", 1, 0.65)
					-- Ouverte tout de suite au comptoir (décision de l'auteur 2026-12-02) : roulette puis carte de l'objet
					if type(msg) == "table" then
						task.spawn(C.showOpened, msg)
					end
				else
					UIKit.shake(b)
					C.toast(msg or "You can't buy that", "error")
				end
			end)
		end
	end
	smallLabel(C, {
		Text = "💡 Dig up a crate once to unlock it.", Max = 16, TextColor3 = UIKit.Light.muted,
		Position = UDim2.fromScale(0, 0.93), Size = UDim2.fromScale(1, 0.07), Parent = content,
	})
end

local function keyCrates(C)
	local parts = {}
	for _, e in C.state.crateShop or {} do
		table.insert(parts, e.key .. ":" .. tostring(e.tokens or "locked"))
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

-- MUSÉE : menu du totem à gauche de l'entrée (demande de l'auteur 2026-12-01 : la gestion du musée a sa
-- place à elle). Trésors exposés (→ My Collection), ouvriers, prestige (→ menu Prestige).
local function renderMuseum(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	local st = C.state
	clear(content)
	local function row(y, emoji, title, sub, btnText, enabled, onClick, pulse)
		local f = UIKit.tile({ Position = UDim2.fromScale(0, y), Size = UDim2.fromScale(1, 0.2), Round = 0.2, Parent = content })
		label(C, { Text = emoji, Position = UDim2.fromScale(0.01, 0.12), Size = UDim2.fromScale(0.1, 0.76), Parent = f })
		label(C, { Text = title, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.12, 0.1), Size = UDim2.fromScale(0.52, 0.45), Parent = f })
		smallLabel(C, { Text = sub, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = colors.muted, Position = UDim2.fromScale(0.12, 0.56), Size = UDim2.fromScale(0.52, 0.34), Parent = f })
		local b = UIKit.button({ Text = btnText, BackgroundColor3 = enabled and colors.green or colors.panel2, Position = UDim2.fromScale(0.66, 0.15), Size = UDim2.fromScale(0.32, 0.7), Parent = f })
		if pulse then
			UIKit.pulse(b, true)
		end
		b.Activated:Connect(onClick)
		return b
	end

	-- Ligne de stats mise à jour en direct (sans redessiner le panneau)
	local stats = smallLabel(C, { Name = "Stats", Size = UDim2.fromScale(1, 0.07), TextColor3 = colors.muted, Parent = content })
	if current then
		current.live = function(s)
			stats.Text = ("💰 $%s   ·   +$%s/s   ·   %sx multiplier   ·   %d floor%s"):format(
				Config.Format(s.money), Config.Format(s.income), string.format("%.2f", s.multiplier), s.prestige + 1, s.prestige == 0 and "" or "s")
		end
		current.live(st)
	end

	-- Trésors exposés : nombre et revenu, « See » ouvre My Collection (on y range les objets)
	local placed, income = 0, 0
	for _, p in st.placed do
		placed += 1
		income += itemIncome(C, st, p.id)
	end
	row(0.1, "🏛️", ("On display: %d"):format(placed), #st.inventory > 0 and ("%d item(s) in your bar to place!"):format(#st.inventory) or ("$%s/s"):format(Config.Format(income)),
		"See", true, function()
			Panels.open(C, "collection")
		end, #st.inventory > 0)

	-- Ouvriers
	if st.effects.workers then
		if st.workers < Config.Workers.max then
			local cost = st.nextWorkerCost
			row(0.33, "👷", ("Worker (%d/%d)"):format(st.workers, Config.Workers.max), "Digs with you on every dig", "$" .. Config.Format(cost), st.money >= cost, function()
				local ok, msg = C.Remotes.BuyWorker:InvokeServer()
				if ok then
					UIKit.sound("buy", 1, 0.65)
				else
					C.toast(msg or "You can't do that", "error")
				end
			end)
		else
			row(0.33, "👷", "Workers (3/3)", "Your team is full!", "✔", false, function() end)
		end
	else
		local world = Config.Regions[Config.Workers.unlockRegion]
		row(0.33, "👷", "Workers", ("Unlock %s %s to hire them"):format(world.emoji, world.name), "🔒", false, function()
			Panels.open(C, "map")
		end)
	end

	-- Prestige
	-- L'objectif est cité : « Goal: Prestige n » (demande de l'auteur 2026-12-03 ; texte validé par l'auteur)
	local need = ("Price: $%s"):format(Config.FormatName(st.prestigeNeed or 0))
	local tutStep = st.tutorial == Config.TutorialMuseum -- dernière étape du tutoriel : toucher cette ligne
	local prestigeBtn = row(0.56, "🔄", ("Goal: Prestige %d"):format((st.prestige or 0) + 1), st.canPrestige and "Ready: build a new floor!" or need,
		st.canPrestige and "Prestige" or "See", st.canPrestige or tutStep, function()
			if C.state and C.state.tutorial == Config.TutorialMuseum then
				local r = C.Remotes:FindFirstChild("TutorialMuseum")
				if r then
					r:FireServer() -- (tutoriel terminé : le serveur vérifie l'étape)
				end
			end
			Panels.open(C, "prestige")
		end, st.canPrestige or tutStep)
	-- Go Prestige (suite du parcours, ClientMain C.prestigeGuide) et dernière étape du tutoriel : projecteur sur ce bouton
	if current then
		current.guide = function(s)
			local show = (C.prestigeGuide and C.prestigeGuide(s)) or s.tutorial == Config.TutorialMuseum
			return show and prestigeBtn or nil
		end
	end

	smallLabel(C, {
		Text = "💡 Tap visitors with a bubble for a 2x bonus!",
		Position = UDim2.fromScale(0, 0.82), Size = UDim2.fromScale(1, 0.08), TextColor3 = colors.muted, Parent = content,
	})
end

-- STAND UPGRADES : améliorations payées en argent, prix qui montent vite (économie « incrémental »)
-- Chaque case montre ce que rapporte le prochain clic (retour de l'auteur 2026-12-02 : « qu'on comprenne bien ce que ça
-- apporte, avec le pourcentage en plus et l'argent en plus à chaque clic ») : bonus total maintenant ▶ après le clic,
-- et « +$X/s » = revenu gagné par ce clic. Les deux améliorations multiplient tout le revenu (argent par visiteur ou
-- nombre de visiteurs) : gain = revenu/s × (facteur − 1), même calcul que le serveur.
local upgradeJustBought -- id acheté au dernier clic : son gain saute au prochain affichage
local function bonusText(Config, total)
	local pct = (total - 1) * 100
	return total >= 10 and ("x" .. Config.Format(total))
		or pct < 10 and ("+%.2f%%"):format(pct)
		or pct < 100 and ("+%.1f%%"):format(pct)
		or ("+%d%%"):format(math.floor(pct + 0.5))
end
local function renderUpgrades(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	local st = C.state
	clear(content)
	local stats = smallLabel(C, { Name = "Stats", Size = UDim2.fromScale(1, 0.1), TextColor3 = colors.muted, Parent = content })
	local buttons, gains = {}, {}
	if current then
		current.live = function(s)
			stats.Text = ("💰 $%s   ·   +$%s/s"):format(Config.Format(s.money), Config.Format(s.income))
			for id, g in gains do
				local u = Config.Upgrades[id]
				g.Text = ("+$%s/s"):format(Config.Format((s.income or 0) * ((u.value or u.visitors) - 1)))
			end
			for id, b in buttons do
				local cost = Config.UpgradeCost(id, (s.upgrades or {})[id] or 0, s.prestige)
				local locked = (s.prestige or 0) < (Config.Upgrades[id].minPrestige or 0)
				UIKit.recolor(b, (s.money >= cost and not locked) and colors.green or colors.panel2)
			end
		end
	end
	for i, id in Config.UpgradeOrder do
		local u = Config.Upgrades[id]
		local level = (st.upgrades or {})[id] or 0
		local cost = Config.UpgradeCost(id, level, st.prestige)
		local total = (u.value or u.visitors) ^ level
		local f = UIKit.tile({ Position = UDim2.fromScale(0, 0.13 + (i - 1) * 0.3), Size = UDim2.fromScale(1, 0.26), Round = 0.2, Parent = content })
		label(C, { Text = u.emoji, Position = UDim2.fromScale(0.01, 0.12), Size = UDim2.fromScale(0.1, 0.76), Parent = f })
		label(C, { Text = ("%s  Lv %d"):format(u.name, level), TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromScale(0.12, 0.1), Size = UDim2.fromScale(0.52, 0.45), Parent = f })
		-- Bonus total maintenant ▶ après ce clic (« +2.50% ▶ +2.75% », puis « +21.3% », « x12 »), et l'argent gagné
		local factor = u.value or u.visitors
		smallLabel(C, { Text = ("%s ▶ %s"):format(bonusText(Config, total), bonusText(Config, total * factor)),
			TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = colors.muted, Position = UDim2.fromScale(0.12, 0.56),
			Size = UDim2.fromScale(0.3, 0.34), Parent = f })
		local gain = smallLabel(C, { Name = "Gain", Text = "", Outline = true, TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Color3.fromRGB(110, 230, 90), Position = UDim2.fromScale(0.43, 0.54), Size = UDim2.fromScale(0.22, 0.38), Parent = f })
		gains[id] = gain
		if upgradeJustBought == id then
			upgradeJustBought = nil
			UIKit.popIn(gain, 0.25)
		end
		-- Amélioration réservée aux joueurs qui ont fait un prestige (Config.Upgrades[id].minPrestige)
		local need = u.minPrestige or 0
		local locked = st.prestige < need
		local b = UIKit.button({ Text = locked and ("🔒 Prestige %d"):format(need) or ("$" .. Config.Format(cost)),
			BackgroundColor3 = (st.money >= cost and not locked) and colors.green or colors.panel2,
			Position = UDim2.fromScale(0.66, 0.15), Size = UDim2.fromScale(0.32, 0.7), Parent = f })
		buttons[id] = b
		b.Activated:Connect(function()
			if locked then
				C.toast(("Unlocked after Prestige %d!"):format(need), "error")
				return
			end
			local ok, msg = C.Remotes.BuyUpgrade:InvokeServer(id)
			if ok then
				upgradeJustBought = id
				UIKit.sound("levelup", 1 + math.min(level, 20) * 0.01, 0.65)
				UIKit.popIn(b, 0.15)
			elseif msg then
				C.toast(msg, "error")
			end
		end)
		-- Pas encore disponible (retour de l'auteur 2026-12-01) : la case entière grisée, avec la condition écrite par-dessus
		if locked then
			local veil = UIKit.new("TextButton", {
				Name = "Locked", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(70, 70, 75),
				BackgroundTransparency = 0.12, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = f,
			})
			UIKit.corner(veil, 0.2)
			UIKit.text({ Text = ("🔒 Available after Prestige %d"):format(need), Outline = true, Max = 30,
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.9, 0.55),
				ZIndex = 6, Parent = veil })
			veil.Activated:Connect(function()
				UIKit.shake(f)
			end)
		end
	end
	smallLabel(C, {
		Text = "💡 Upgrades reset when you Prestige.",
		Position = UDim2.fromScale(0, 0.76), Size = UDim2.fromScale(1, 0.08), TextColor3 = colors.muted, Parent = content,
	})
	if current and current.live then
		current.live(st)
	end
end

local function keyUpgrades(C)
	local u = C.state.upgrades or {}
	return tostring(u.ticket or 0) .. "," .. tostring(u.flow or 0) .. "," .. tostring(C.state.prestige or 0)
end

-- INDEX façon livre / « pokédex » (retour de l'auteur, 2026-11-30) : page de gauche = les mondes
-- (onglets), page de droite = les objets du monde choisi, dans un encadré qu'on fait défiler.
local indexRegion -- monde ouvert dans le livre (garde la page entre deux ouvertures)

-- Barre de progression de l'Index (retour de l'auteur 2026-12-02) : rail foncé en ovale, remplissage brillant,
-- texte dans la bulle. o = { Position, Size, AnchorPoint, ratio (0-1), fill (Color3), text, Max, ZIndex }
local BAR_GREEN = Color3.fromRGB(95, 215, 95)
local function indexBar(C, parent, o)
	local UIKit = C.UIKit
	local z = o.ZIndex or 3
	local track = UIKit.new("Frame", {
		Name = o.Name or "Bar", BackgroundColor3 = Color3.fromRGB(60, 40, 26), BackgroundTransparency = 0.1,
		Position = o.Position, Size = o.Size, AnchorPoint = o.AnchorPoint, ZIndex = z, Parent = parent,
	})
	UIKit.corner(track, 0.5)
	UIKit.stroke(track, UIKit.Theme.outline, UIKit.px(2))
	local r = math.clamp(o.ratio or 0, 0, 1)
	if r > 0 then
		local fill = UIKit.new("Frame", { Name = "Fill", BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(r, 1), ZIndex = z + 1, Parent = track })
		UIKit.corner(fill, 0.5)
		UIKit.gradient(fill, o.fill:Lerp(Color3.new(1, 1, 1), 0.4), o.fill)
	end
	UIKit.text({
		Text = o.text or "", Outline = true, OutlinePx = 2, Max = o.Max or 14, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.9, 0.82), ZIndex = z + 2, Parent = track,
	})
	return track
end

-- Pastille ovale « 💵 +10% /item » (bonus d'argent d'un monde) : dorée si gagnée, grise sinon.
-- Retour de l'auteur 2026-12-03 (« les bonus doivent attirer l'œil ») : gros chiffre (vert argent si gagné), icône à
-- gauche, « /item » en petit à droite ; gagnée = halo doré qui respire + éclat qui la traverse de temps en temps.
-- o = { Position, Size, AnchorPoint, ZIndex, icon (« 💵 » par défaut), suffix (« /item » par défaut, false = aucun),
-- order (rang : les éclats partent en vague), Rotation }
local BONUS_GREEN = Color3.fromRGB(120, 255, 90)
local function bonusPill(C, parent, pct, got, o)
	local UIKit = C.UIKit
	local z = o.ZIndex or 3
	local pill = UIKit.new("Frame", {
		Name = o.Name or "BonusPill", BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = o.AnchorPoint,
		Position = o.Position, Size = o.Size, Rotation = o.Rotation or 0, ZIndex = z, Parent = parent,
	})
	UIKit.corner(pill, 0.5)
	if got then
		UIKit.gradient(pill, Color3.fromRGB(255, 236, 120), Color3.fromRGB(255, 165, 15))
	else
		UIKit.gradient(pill, Color3.fromRGB(215, 210, 200), Color3.fromRGB(165, 160, 150))
	end
	UIKit.stroke(pill, UIKit.Theme.outline, UIKit.px(got and 3 or 2))
	-- Icône, gros chiffre, « /item » : placés en proportion de la pastille (le texte s'ajuste à la place)
	local suffix = o.suffix == nil and "/item" or o.suffix
	local img = UIKit.emojiImage(o.icon or "💵")
	if img then
		UIKit.image({
			Image = img, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.04, 0.5), Size = UDim2.fromScale(0.76, 0.76),
			SizeConstraint = Enum.SizeConstraint.RelativeYY, ImageTransparency = got and 0 or 0.2, ZIndex = z + 1, Parent = pill,
		})
	end
	local numX, numW = 0.3, suffix and 0.44 or 0.64
	UIKit.text({
		Name = "Amount", Text = ("+%d%%"):format(pct), Outline = true, OutlinePx = got and 3 or 2.5, Max = 60,
		TextColor3 = got and BONUS_GREEN or Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(numX, 0.5), Size = UDim2.fromScale(numW, 0.76), ZIndex = z + 1, Parent = pill,
	})
	if suffix then
		UIKit.text({
			Name = "Per", Text = suffix, Outline = true, OutlinePx = 2, Max = 30, TextXAlignment = Enum.TextXAlignment.Left,
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(numX + numW + 0.01, 0.56), Size = UDim2.fromScale(0.94 - numX - numW, 0.5),
			ZIndex = z + 1, Parent = pill,
		})
	end
	if got then
		-- Halo doré autour, qui respire
		local halo = UIKit.new("UIStroke", {
			Name = "Halo", Color = Color3.fromRGB(255, 225, 70), Thickness = UIKit.px(o.halo or 5), Transparency = 0.3,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Round, Parent = pill,
		})
		pcall(function()
			halo.BorderStrokePosition = Enum.BorderStrokePosition.Outer
			halo.ZIndex = -1
		end)
		local breathe = TweenService:Create(halo, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.85 })
		breathe:Play()
		pill.Destroying:Connect(function()
			breathe:Cancel()
		end)
		-- Éclat blanc qui traverse la pastille (dégradé qui glisse : il garde les coins ronds)
		local gleam = UIKit.new("Frame", { Name = "Gleam", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = pill })
		UIKit.corner(gleam, 0.5)
		local band = UIKit.new("UIGradient", {
			Rotation = 20, Offset = Vector2.new(-1, 0), Parent = gleam,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.38, 1), NumberSequenceKeypoint.new(0.5, 0.25),
				NumberSequenceKeypoint.new(0.62, 1), NumberSequenceKeypoint.new(1, 1),
			}),
		})
		task.spawn(function()
			task.wait(0.4 + (o.order or 0) * 0.15)
			while gleam.Parent do
				band.Offset = Vector2.new(-1, 0)
				TweenService:Create(band, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Offset = Vector2.new(1, 0) }):Play()
				task.wait(3)
			end
		end)
	end
	return pill
end

local function renderIndex(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	local st = C.state
	clear(content)
	indexRegion = indexRegion or st.currentRegion or 1
	local PAPER = Color3.fromRGB(255, 248, 228)
	local LEATHER = Color3.fromRGB(150, 82, 48)

	-- Couverture (cuir) et deux pages
	local book = UIKit.new("Frame", { BackgroundColor3 = LEATHER, Size = UDim2.fromScale(1, 1), Parent = content })
	UIKit.corner(book, 0.04)
	UIKit.stroke(book, UIKit.Theme.outline, UIKit.px(3))
	local function page(x, w)
		local p = UIKit.new("Frame", { BackgroundColor3 = PAPER, Position = UDim2.fromScale(x, 0.03), Size = UDim2.fromScale(w, 0.94), Parent = book })
		UIKit.corner(p, 0.03)
		return p
	end
	local left = page(0.015, 0.34)
	local right = page(0.375, 0.61)
	-- Reliure au milieu
	UIKit.new("Frame", { BackgroundColor3 = Color3.fromRGB(105, 55, 32), BorderSizePixel = 0, Position = UDim2.fromScale(0.357, 0), Size = UDim2.fromScale(0.016, 1), Parent = book })

	-- Pastille « ! » ronde, blanche sur fond rouge (objet trouvé pas encore regardé, et son monde)
	local function bang(parent, size)
		local b = UIKit.badge(parent)
		b.Text = "!"
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Size = UDim2.fromScale(size, size)
		b.Position = UDim2.fromScale(0.94, 0.08)
		b.Visible = true
		b.ZIndex = 8
		return b
	end
	local tabBangs = {}
	local function regionUnseen(i)
		for _, id in Config.ArtifactsByRegion[i].all do
			if C.isUnseen(id) then
				return true
			end
		end
		return false
	end

	-- PAGE DE GAUCHE : les mondes (plus de compteur « 3 / 40 » en haut : retour de l'auteur 2026-12-02)
	local n = #Config.Regions
	local tabH = 0.96 / n
	local LOCKED_GREY = Color3.fromRGB(150, 150, 150)
	for i, r in Config.Regions do
		local unlocked = table.find(st.regions, i) ~= nil
		local have = 0
		for _, id in Config.ArtifactsByRegion[i].all do
			if st.artifacts[id] then
				have += 1
			end
		end
		-- « Complete! » = tous trouvés dans la partie en cours (le bonus se regagne à chaque prestige, 2026-12-03)
		local done = have > 0 and have >= #Config.ArtifactsByRegion[i].all
		local chosen = i == indexRegion
		local bonus = math.floor((Config.WorldBonus(Config.RunCollections(st.artifacts), st.worldMaxed, i, st.prestige) - 1) * 100 + 0.5)
		-- Monde pas débloqué : onglet gris (pas seulement le cadenas)
		local tabColor = chosen and r.layerColors[1] or Color3.fromRGB(240, 228, 200)
		if not unlocked then
			tabColor = chosen and r.layerColors[1]:Lerp(LOCKED_GREY, 0.65) or Color3.fromRGB(196, 194, 190)
		end
		local tab = UIKit.new("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = tabColor,
			Position = UDim2.fromScale(0.05, 0.02 + (i - 1) * tabH), Size = UDim2.fromScale(chosen and 0.95 or 0.9, tabH - 0.015), Parent = left,
		})
		UIKit.corner(tab, 0.22)
		UIKit.stroke(tab, chosen and UIKit.Theme.outline or Color3.fromRGB(200, 180, 140), UIKit.px(chosen and 3 or 2))
		label(C, { Text = unlocked and r.emoji or "🔒", Position = UDim2.fromScale(0.03, 0.12), Size = UDim2.fromScale(0.2, 0.76), Parent = tab })
		label(C, {
			Text = r.name, Outline = chosen, Max = 20, TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = chosen and Color3.new(1, 1, 1) or (unlocked and colors.text or colors.muted),
			Position = UDim2.fromScale(0.24, 0.06), Size = UDim2.fromScale(bonus > 0 and 0.37 or 0.6, 0.48), Parent = tab,
		})
		-- Barre de découverte du monde (retour de l'auteur 2026-12-02) : trésors trouvés / total, dorée une fois complet
		local count = #Config.ArtifactsByRegion[i].all
		indexBar(C, tab, {
			Name = "Discovery", Position = UDim2.fromScale(0.24, 0.58), Size = UDim2.fromScale(bonus > 0 and 0.37 or 0.4, 0.32),
			ratio = count > 0 and have / count or 0, fill = done and BAR_GOLD or BAR_GREEN,
			text = done and "🏆 Complete!" or ("%d/%d"):format(have, count), Max = 12,
		})
		-- Bonus gagné : pastille « 💵 +10% /item » à droite de l'onglet, presque de la hauteur de l'onglet (2026-12-03)
		if bonus > 0 then
			bonusPill(C, tab, bonus, true, {
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.98, 0.5), Size = UDim2.fromScale(0.34, 0.74),
				halo = 3, order = i,
			})
		end
		if regionUnseen(i) then
			tabBangs[i] = bang(tab, 0.5)
		end
		tab.Activated:Connect(function()
			if indexRegion ~= i then
				indexRegion = i
				UIKit.sound("tick", 1.1, 0.4)
				renderIndex(C, content)
			end
		end)
	end

	-- PAGE DE DROITE : les objets du monde choisi
	local r = Config.Regions[indexRegion]
	local list = Config.ArtifactsByRegion[indexRegion].all
	local regionOpen = table.find(st.regions, indexRegion) ~= nil
	label(C, { Text = r.emoji .. " " .. r.name, Max = 32, Position = UDim2.fromScale(0.03, 0.02), Size = UDim2.fromScale(0.94, 0.09), Parent = right })
	-- Onglet des bonus du monde (demande de l'auteur 2026-12-02) : deux paliers, tous trouvés (+10 %) puis tous au max
	-- (+35 %), sur l'argent des trésors de ce monde. Gagné = doré ; sinon gris avec l'avancement (5/7, 2/7).
	do
		-- (2026-12-03 : le max monte de 1 par prestige, Config.MaxLevelFor ; la pastille ⭐ (+35 %) reste grise tant que
		-- tous les trésors ne sont pas au max du moment, Config.WorldAtMax)
		local capLevel = Config.MaxLevelFor(indexRegion, st.prestige)
		local maxedCount = 0
		for _, id in list do
			local a = st.artifacts[id]
			if a and (a.level or 1) >= capLevel then
				maxedCount += 1
			end
		end
		local foundCount = 0
		for _, id in list do
			if st.artifacts[id] then
				foundCount += 1
			end
		end
		local key = tostring(indexRegion)
		-- Chaque palier = pastille ovale « 💵 +10% /item » + barre de progression du monde (retour de l'auteur 2026-12-02 :
		-- plus grosses, « /item », cadenas ouvert sur la 1re barre = c'est découvrir les trésors qui donne le bonus)
		local steps = {
			{ icon = "🔓", pct = Config.IndexBonus.found, got = foundCount >= #list and #list > 0, have = foundCount },
			{ icon = "⭐", pct = Config.IndexBonus.maxed, got = Config.WorldAtMax(st.worldMaxed, indexRegion, st.prestige), have = maxedCount, tag = " MAX" },
		}
		for k, sp in steps do
			-- (2026-12-03 : rangée plus haute et pastille plus large, pour que le bonus attire l'œil)
			local row = UIKit.new("Frame", {
				Name = "WorldBonus" .. k, BackgroundTransparency = 1,
				Position = UDim2.fromScale(0.03 + (k - 1) * 0.48, 0.115), Size = UDim2.fromScale(0.46, 0.1), Parent = right,
			})
			bonusPill(C, row, math.floor(sp.pct * 100 + 0.5), sp.got, {
				AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.01, 0.5), Size = UDim2.fromScale(0.5, 0.78), order = k,
			})
			indexBar(C, row, {
				AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.55, 0.5), Size = UDim2.fromScale(0.45, 0.66),
				ratio = #list > 0 and sp.have / #list or 0, fill = sp.got and BAR_GOLD or BAR_GREEN,
				text = ("%s %d/%d%s"):format(sp.icon, sp.have, #list, sp.tag or ""), Max = 16,
			})
		end
	end
	local scroll = UIKit.new("ScrollingFrame", {
		BackgroundColor3 = Color3.fromRGB(246, 236, 210), BorderSizePixel = 0, Position = UDim2.fromScale(0.03, 0.225), Size = UDim2.fromScale(0.94, 0.755),
		CanvasSize = UDim2.fromScale(1, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = UIKit.px(10), ScrollBarImageColor3 = LEATHER, Parent = right,
	})
	UIKit.corner(scroll, 0.03)
	UIKit.stroke(scroll, Color3.fromRGB(200, 180, 140), UIKit.px(2))
	UIKit.new("UIPadding", { PaddingTop = UDim.new(0, UIKit.px(8)), PaddingBottom = UDim.new(0, UIKit.px(8)), PaddingLeft = UDim.new(0, UIKit.px(8)), PaddingRight = UDim.new(0, UIKit.px(14)), Parent = scroll })
	-- 3 cartes par ligne, hautes comme une carte à collectionner (proportions : suit l'animation d'ouverture)
	local grid = UIKit.new("UIGridLayout", {
		CellSize = UDim2.fromScale(0.3, 0), CellPadding = UDim2.new(0.025, 0, 0, UIKit.px(8)),
		SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll,
	})
	UIKit.new("UIAspectRatioConstraint", {
		AspectRatio = 1 / 1.15, AspectType = Enum.AspectType.ScaleWithParentSize, DominantAxis = Enum.DominantAxis.Width, Parent = grid,
	})
	fitCanvas(scroll)
	-- « To Dig » : les Config.IndexTeaser premiers objets pas trouvés de chaque rareté sont montrés
	local teaser, shown = {}, {}
	for _, id in list do
		local rarity = Config.ArtifactsById[id].rarity
		if not st.artifacts[id] and (shown[rarity] or 0) < (Config.IndexTeaser or 0) then
			shown[rarity] = (shown[rarity] or 0) + 1
			teaser[id] = true
		end
	end
	for j, id in list do
		local def = Config.ArtifactsById[id]
		local rar = Config.Rarity[def.rarity]
		local owned = st.artifacts[id]
		local card = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), LayoutOrder = j, Parent = scroll })
		UIKit.corner(card, 0.1)
		if owned then
			-- Carte trouvée = carte de la roulette (fond sombre qui prend la couleur de la rareté, barre ; 2026-12-03)
			UIKit.rarityFill(card, rar.color, true)
		end
		UIKit.stroke(card, owned and UIKit.CardStroke or rar.color, UIKit.px(owned and 3 or 2.5))
		-- Monde pas débloqué : voile gris par-dessus la carte (on voit l'objet, mais on comprend qu'il n'est pas accessible)
		if not regionOpen then
			local veil = UIKit.new("Frame", {
				Name = "LockedVeil", BackgroundColor3 = Color3.fromRGB(70, 70, 78), BackgroundTransparency = 0.4,
				Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = card,
			})
			UIKit.corner(veil, 0.1)
			label(C, { Text = "🔒", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.12), Size = UDim2.fromScale(0.2, 0.17), ZIndex = 10, Parent = veil })
		end
		smallLabel(C, { Text = ("#%03d"):format(def.number), Max = 14, Outline = owned ~= nil, TextColor3 = owned and Color3.new(1, 1, 1) or rar.color, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.06, 0.02), Size = UDim2.fromScale(0.5, 0.1), Parent = card })
		if owned then
			-- Carte (retour de l'auteur 2026-12-02) : modèle 3D, nom, puis barre « Lv 1 [1/2] Lv 2 »
			UIKit.image({ Image = UIKit.icon(id), Position = UDim2.fromScale(0.12, 0.1), Size = UDim2.fromScale(0.76, 0.54), Parent = card })
			label(C, { Text = def.name, Outline = true, Max = 18, TextWrapped = true, TextColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale(0.04, 0.62), Size = UDim2.fromScale(0.92, 0.15), Parent = card })
			local lv = owned.level or 1
			local capLevel = Config.ItemMaxLevel(id, st.prestige)
			local have, need = Config.LevelProgress(lv, owned.copies, capLevel)
			local lvRow = UIKit.new("Frame", { Name = "Level", BackgroundTransparency = 1, Position = UDim2.fromScale(0.04, 0.77), Size = UDim2.fromScale(0.92, 0.13), Parent = card })
			local function lvChip(text, x, w)
				local chip = UIKit.new("Frame", {
					BackgroundColor3 = Color3.fromRGB(30, 20, 12), AnchorPoint = Vector2.new(x, 0.5),
					Position = UDim2.fromScale(x, 0.5), Size = UDim2.fromScale(w or 0.26, 1), ZIndex = 6, Parent = lvRow,
				})
				UIKit.corner(chip, 0.5)
				UIKit.stroke(chip, BAR_GOLD, UIKit.px(2))
				UIKit.text({ Text = text, Outline = true, OutlinePx = 2, Max = 12, TextColor3 = BAR_GOLD, AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.84, 0.78), ZIndex = 7, Parent = chip })
			end
			lvChip("Lv " .. lv, 0)
			if need then
				-- Le niveau suivant est le max : « ⭐ MAX » au bout de la barre (lien avec le 2e bonus du monde)
				local toMax = lv + 1 >= capLevel
				lvChip(toMax and "⭐ MAX" or ("Lv " .. (lv + 1)), 1, toMax and 0.38 or 0.26)
				indexBar(C, lvRow, { Position = UDim2.fromScale(0.2, 0.14), Size = UDim2.fromScale(toMax and 0.48 or 0.6, 0.72), ratio = have / need, fill = BAR_GOLD, text = ("%d/%d"):format(have, need), Max = 12 })
			else
				indexBar(C, lvRow, { Position = UDim2.fromScale(0.2, 0.14), Size = UDim2.fromScale(0.8, 0.72), ratio = 1, fill = BAR_GOLD, text = "⭐ MAX", Max = 12 })
				-- Objet au max : pastille « ⭐ +45% » en haut à droite (les 2 bonus du monde), dorée une fois le monde
				-- entièrement au max, grise avant (même pastille que les bonus du monde : 2026-12-03)
				local worldMax = Config.WorldAtMax(st.worldMaxed, indexRegion, st.prestige)
				bonusPill(C, card, math.floor((Config.IndexBonus.found + Config.IndexBonus.maxed) * 100 + 0.5), worldMax, {
					Name = "MaxStar", icon = "⭐", suffix = false, AnchorPoint = Vector2.new(1, 1),
					Position = UDim2.fromScale(0.97, 0.64), Size = UDim2.fromScale(0.48, 0.145), ZIndex = 6, halo = 3, order = j,
				})
			end
			-- Nouveau : « ! » jusqu'à ce qu'on passe la souris dessus (ou qu'on le touche)
			if C.isUnseen(id) then
				local b = bang(card, 0.22)
				b.SizeConstraint = Enum.SizeConstraint.RelativeXX
				local function seen()
					if not b.Parent then
						return
					end
					b:Destroy()
					C.markSeen(id)
					if tabBangs[indexRegion] and not regionUnseen(indexRegion) then
						tabBangs[indexRegion]:Destroy()
						tabBangs[indexRegion] = nil
					end
				end
				card.MouseEnter:Connect(seen)
				card.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
						seen()
					end
				end)
			end
		elseif teaser[id] then
			-- Objet à aller chercher : image + nom, tampon « TO DIG » penché
			UIKit.image({ Image = UIKit.icon(id), Position = UDim2.fromScale(0.12, 0.1), Size = UDim2.fromScale(0.76, 0.6), Parent = card })
			label(C, { Text = def.name, Max = 18, TextWrapped = true, TextColor3 = rar.color:Lerp(Color3.new(0, 0, 0), 0.25), Position = UDim2.fromScale(0.04, 0.68), Size = UDim2.fromScale(0.92, 0.17), Parent = card })
			smallLabel(C, { Text = rar.name, Max = 14, TextColor3 = rar.color, Position = UDim2.fromScale(0.04, 0.85), Size = UDim2.fromScale(0.92, 0.12), Parent = card })
			local stamp = UIKit.text({
				Text = "⛏️ TO DIG", Outline = true, OutlinePx = 2.5, Max = 22, BackgroundTransparency = 0, BackgroundColor3 = UIKit.Role.special,
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromScale(0.78, 0.15), Rotation = -10, ZIndex = 3, Parent = card,
			})
			UIKit.corner(stamp, 0.4)
			UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(2.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = stamp })
		else
			label(C, { Text = "?", Outline = true, Max = 60, TextColor3 = rar.color, Position = UDim2.fromScale(0.2, 0.14), Size = UDim2.fromScale(0.6, 0.52), Parent = card })
			label(C, { Text = "???", Max = 18, TextColor3 = colors.muted, Position = UDim2.fromScale(0.04, 0.68), Size = UDim2.fromScale(0.92, 0.17), Parent = card })
			smallLabel(C, { Text = rar.name, Max = 14, TextColor3 = rar.color, Position = UDim2.fromScale(0.04, 0.85), Size = UDim2.fromScale(0.92, 0.12), Parent = card })
		end
	end
end

-- BOUTIQUE ------------------------------------------------------------------------
-- 8 cartes sur 2 rangées de 4 (Config.Store) : produits qui se rachètent (fond vert), gamepasses pour
-- toujours (fond or), Open All Crates en dernier (fond violet : le gros achat). Bonus à durée en cours :
-- pastille « ⏱️ 24:10 » en haut de la carte (décomptée ici, le serveur envoie st.boosts). Bouton = prix en Robux, « Owned » pour un pass possédé, « Soon » tant que l'id vaut 0.
-- x5 Luck caché (« Not here ») là où Roblox interdit de payer pour du hasard (PolicyService) ; Open All Crates
-- grisé quand aucune caisse posée n'attend.
local function renderStore(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	clear(content)
	if C.paidRandomRestricted == nil then
		C.paidRandomRestricted = false
		task.spawn(function()
			local ok, info = pcall(function()
				return game:GetService("PolicyService"):GetPolicyInfoForPlayerAsync(C.player)
			end)
			C.paidRandomRestricted = not ok or info.ArePaidRandomItemsRestricted == true
			if C.paidRandomRestricted and content.Parent then
				renderStore(C, content)
			end
		end)
	end
	local st = C.state or {}
	local cols, rows = 4, 2
	local w, h = 1 / cols, 0.88 / rows
	for i, item in Config.Store do
		local col, row = (i - 1) % cols, (i - 1) // cols
		local product = item.kind == "product"
		local card = UIKit.new("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale(col * w + 0.008, row * h + 0.01), Size = UDim2.fromScale(w - 0.016, h - 0.02), Parent = content,
		})
		UIKit.corner(card, 0.1)
		local glow
		if item.id == "openCrates" then
			UIKit.gradient(card, Color3.fromRGB(200, 120, 255), Color3.fromRGB(120, 50, 220))
			glow = Color3.fromRGB(215, 150, 255)
		elseif product then
			UIKit.gradient(card, Color3.fromRGB(110, 235, 130), Color3.fromRGB(20, 170, 110))
			glow = Color3.fromRGB(150, 255, 170)
		else
			UIKit.gradient(card, Color3.fromRGB(255, 215, 40), Color3.fromRGB(255, 145, 0))
			glow = Color3.fromRGB(255, 225, 90)
		end
		-- Lumières (demande de l'auteur 2026-12-02) : halo, liseré clair, rayons, éclat, étincelles (UIKit.cardLights)
		UIKit.doubleStroke(card, UIKit.Theme.outline, glow:Lerp(Color3.new(1, 1, 1), 0.55), 4, 2.5)
		UIKit.cardLights(card, { glow = glow, corner = 0.1, icon = { 0.5, 0.18, 0.72 }, order = i, sparkles = item.id == "openCrates" and 5 or 3 })
		label(C, { Text = item.emoji, Position = UDim2.fromScale(0.25, 0.03), Size = UDim2.fromScale(0.5, 0.3), Parent = card })
		label(C, { Text = item.name, Outline = true, OutlinePx = 3, TextColor3 = Color3.new(1, 1, 1), Max = 30, Position = UDim2.fromScale(0.05, 0.34), Size = UDim2.fromScale(0.9, 0.14), Parent = card })
		smallLabel(C, { Text = item.desc, TextWrapped = true, Outline = true, TextColor3 = Color3.new(1, 1, 1), Max = 18, Position = UDim2.fromScale(0.06, 0.49), Size = UDim2.fromScale(0.88, 0.26), Parent = card })
		local left = item.boost and st.boosts and tonumber(st.boosts[item.boost]) or 0
		if left > 0 then
			local pill = UIKit.text({
				Text = "", Outline = true, OutlinePx = 2.5, Max = 22, BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(255, 200, 30),
				AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(0.97, 0.03), Size = UDim2.fromScale(0.46, 0.12), ZIndex = 3, Parent = card,
			})
			UIKit.corner(pill, 0.5)
			UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(2.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = pill })
			local stop = (C.stateClock or os.clock()) + left
			task.spawn(function()
				while pill.Parent do
					local t = math.max(0, stop - os.clock())
					pill.Text = t >= 3600 and ("⏱️ %d:%02d:%02d"):format(t // 3600, (t % 3600) // 60, math.floor(t % 60))
						or ("⏱️ %d:%02d"):format(t // 60, math.floor(t % 60))
					task.wait(0.5)
				end
			end)
		end
		local id = product and (item.productId or 0) or (item.gamepassId or 0)
		local live = id > 0
		local has = not product and st.passes and st.passes[item.id]
		local blocked
		if item.randomOdds and C.paidRandomRestricted then
			blocked = "Not here"
		elseif item.id == "openCrates" and (st.deposits or 0) - (st.depositsReady or 0) <= 0 then
			blocked = "No crates"
		end
		local text = has and "Owned" or not live and "Soon" or blocked or UIKit.robux(item.price)
		local b = UIKit.roleButton({
			Role = has and "special" or (live and not blocked) and "ok" or "off", Text = text, Max = 26,
			Position = UDim2.fromScale(0.1, 0.78), Size = UDim2.fromScale(0.8, 0.18), Parent = card,
		})
		b.Activated:Connect(function()
			if not live or has or blocked then
				return
			end
			local MarketplaceService = game:GetService("MarketplaceService")
			if product then
				MarketplaceService:PromptProductPurchase(C.player, id)
			else
				MarketplaceService:PromptGamePassPurchase(C.player, id)
			end
		end)
	end
	smallLabel(C, {
		Text = "Crates can only be earned by playing: nothing here gives crates.",
		Position = UDim2.fromScale(0, 0.9), Size = UDim2.fromScale(1, 0.08), TextColor3 = colors.muted, Parent = content,
	})
end

-- AIMANTS (bouton 🧲 du HUD, demande de l'auteur 2026-12-02) : les 5 aimants payés en dollars et l'aimant géant
-- (gamepass du Store), ceux qu'on a, le prochain à acheter, ceux qui attendent un prestige ; on choisit celui avec
-- lequel on joue (remote UseMagnet, data.magnetUse ; Config.MagnetInUse).
local function renderMagnets(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local st = C.state or {}
	clear(content)
	local owned = st.magnet or 0
	local inUse, giantOn = Config.MagnetInUse(owned, st.magnetUse, st.giantMagnet)
	local GIANT = Config.StoreById.giantMagnet
	local list = {}
	for i, m in Config.Collect.magnet do
		table.insert(list, { level = i, m = m })
	end
	table.insert(list, { giant = true })
	local cols, rows = 3, 2
	local w, h = 1 / cols, 1 / rows
	for i, e in list do
		local col, row = (i - 1) % cols, (i - 1) // cols
		local has = e.giant and st.giantMagnet == true or (not e.giant and e.level <= owned)
		local using = e.giant and giantOn or (not e.giant and not giantOn and e.level == inUse)
		local card = UIKit.new("Frame", {
			Name = e.giant and "Giant" or ("Magnet" .. e.level), BackgroundColor3 = Color3.new(1, 1, 1),
			Position = UDim2.fromScale(col * w + 0.01, row * h + 0.015), Size = UDim2.fromScale(w - 0.02, h - 0.03), Parent = content,
		})
		UIKit.corner(card, 0.1)
		if e.giant then
			UIKit.gradient(card, Color3.fromRGB(255, 215, 40), Color3.fromRGB(255, 145, 0))
		elseif has then
			UIKit.gradient(card, Color3.fromRGB(110, 235, 130), Color3.fromRGB(20, 170, 110))
		else
			UIKit.gradient(card, Color3.fromRGB(150, 160, 175), Color3.fromRGB(95, 105, 120))
		end
		UIKit.new("UIStroke", { Color = using and Color3.fromRGB(255, 240, 90) or UIKit.Theme.outline,
			Thickness = UIKit.px(using and 7 or 4), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
		-- Aimant : plus gros à chaque niveau (montrer la portée plutôt que l'écrire)
		local scale = e.giant and 0.5 or (0.26 + 0.04 * e.level)
		label(C, { Text = "🧲", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.27), Size = UDim2.fromScale(scale, scale * 1.1), Parent = card })
		label(C, { Text = e.giant and GIANT.name or ("Lv " .. e.level), Outline = true, OutlinePx = 3, TextColor3 = Color3.new(1, 1, 1), Max = 30,
			Position = UDim2.fromScale(0.05, 0.5), Size = UDim2.fromScale(0.9, 0.15), Parent = card })
		-- (plus de « Range XX », demande de l'auteur 2026-12-02 : la taille de l'aimant le montre ; seuls restent
		-- « Whole floor » / « Whole museum »)
		local range = e.giant and "Whole museum" or (e.m.radius == 0 and "Whole floor" or nil)
		if range then
			smallLabel(C, { Text = range, Outline = true, TextColor3 = Color3.new(1, 1, 1), Max = 20,
				Position = UDim2.fromScale(0.05, 0.64), Size = UDim2.fromScale(0.9, 0.1), Parent = card })
		end
		-- Bouton : choisi / choisir / acheter / attendre un prestige
		local text, role, act
		local live = GIANT.gamepassId > 0
		if using then
			text, role = "✅", "special"
		elseif has then
			text, role, act = "EQUIP", "ok", "use"
		elseif e.giant then
			text, role, act = live and UIKit.robux(GIANT.price) or "Soon", live and "special" or "off", live and "pass" or nil
		elseif e.level == owned + 1 and (st.prestige or 0) >= (e.m.minPrestige or 0) then
			text, role, act = "$" .. Config.Format(e.m.price), (st.money or 0) >= e.m.price and "ok" or "off", "buy"
		elseif (st.prestige or 0) < (e.m.minPrestige or 0) then
			text, role = "🔒 P" .. e.m.minPrestige, "off"
		else
			text, role = "🔒", "off"
		end
		local b = UIKit.roleButton({ Role = role, Text = text, Max = 26, Position = UDim2.fromScale(0.1, 0.77), Size = UDim2.fromScale(0.8, 0.18), Parent = card })
		b.Activated:Connect(function()
			if act == "use" then
				if C.Remotes:WaitForChild("UseMagnet"):InvokeServer(e.giant and Config.Collect.giantChoice or e.level) then
					UIKit.sound("place", 1, 0.6)
				end
			elseif act == "buy" then
				local ok, msg = C.Remotes.BuyMagnet:InvokeServer()
				if ok then
					UIKit.sound("buy", 1, 0.65)
				else
					UIKit.shake(b)
					if msg then
						C.toast(msg, "error")
					end
				end
			elseif act == "pass" then
				game:GetService("MarketplaceService"):PromptGamePassPurchase(C.player, GIANT.gamepassId)
			else
				UIKit.shake(card)
			end
		end)
	end
end

-- Redessiné quand un aimant est acheté ou choisi, ou que l'argent permet (ou plus) d'acheter le suivant
local function keyMagnets(C)
	local st = C.state
	local nxt = C.Config.Collect.magnet[(st.magnet or 0) + 1]
	return table.concat({ st.magnet or 0, tostring(st.magnetUse), tostring(st.giantMagnet), st.prestige or 0,
		tostring(nxt ~= nil and st.money >= nxt.price) }, ",")
end

-- RÉCOMPENSES QUOTIDIENNES (anneau du cadeau géant de la place, Map.Stalls.Daily) : 6 tuiles (jours 1 à 6, deux rangées) + le gros lot du jour 7
-- à droite, caché (« ??? ») tant qu'on n'y est pas ; en bas « Claim today! » ou le temps avant la prochaine.
-- Pas de « tout débloquer » payant (garde-fous public jeune).
-- RÉCOMPENSES QUOTIDIENNES (refaites 2026-12-03, lots choisis par l'auteur) : couleurs et icône de chaque sorte de lot
-- (icônes du HUD : billets, token, trèfle, fiole 🧪 ; caisse à sa rareté ; gros cadeau pour le mystère)
local function dailyStyle(C, r)
	local Config = C.Config
	local I = Config.Icons
	if r.kind == "money" then
		return Color3.fromRGB(90, 230, 110), Color3.fromRGB(20, 150, 70), I.ui_cash
	elseif r.kind == "crate" then
		local c = Config.Rarity[Config.Boxes[r.crate].rarity].color
		return c:Lerp(Color3.new(1, 1, 1), 0.25), c:Lerp(Color3.new(0, 0, 0), 0.25), I["box_" .. r.crate]
	elseif r.kind == "tokens" then
		return Color3.fromRGB(200, 130, 255), Color3.fromRGB(110, 50, 210), I.ui_token
	elseif r.kind == "luck" then
		return Color3.fromRGB(150, 240, 90), Color3.fromRGB(40, 160, 60), I.ui_clover
	elseif r.kind == "boost" then
		return Color3.fromRGB(255, 215, 60), Color3.fromRGB(240, 130, 10), I.ui_cash
	elseif r.kind == "mystery" then
		return Color3.fromRGB(255, 120, 200), Color3.fromRGB(120, 70, 255), I.hud_gift
	end
	return Color3.fromRGB(80, 230, 255), Color3.fromRGB(20, 140, 200), I.ui_potion -- research
end

local function renderDaily(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local st = C.state
	clear(content)
	local d = st.daily or { day = 1, ready = false, left = 0, money = {} }
	local rewards = Config.Daily.rewards
	local function tile(i, pos, size)
		local r = rewards[i]
		local top, bottom, icon = dailyStyle(C, r)
		local claimed = i < d.day or (i == d.day and not d.ready)
		local today = i == d.day and d.ready
		local big = i == #rewards
		local f = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Position = pos, Size = size, Parent = content })
		UIKit.corner(f, 0.12)
		local g = UIKit.gradient(f, top, bottom)
		if big then
			-- Gros lot : fond arc-en-ciel
			g.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 70, 90)), ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 190, 40)),
				ColorSequenceKeypoint.new(0.7, Color3.fromRGB(80, 220, 120)), ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 90, 255)),
			})
			g.Rotation = 45
		end
		local glow = today and Color3.new(1, 1, 1) or top:Lerp(Color3.new(1, 1, 1), 0.35)
		UIKit.doubleStroke(f, UIKit.Theme.outline, top:Lerp(Color3.new(1, 1, 1), 0.6), today and 5 or 4, 2.5)
		if not claimed then
			-- Lumières du Store (halo, rayons, éclat, étincelles) ; plus d'étincelles sur le jour à prendre et le gros lot
			UIKit.cardLights(f, {
				glow = glow, corner = 0.12, icon = { 0.5, big and 0.47 or 0.5, big and 0.5 or 0.8 }, order = i,
				sparkles = (today or big) and 4 or 1,
			})
		end
		local title = r.title
		if r.kind == "money" then
			title = "+$" .. Config.Format((d.money or {})[tostring(i)] or r.min or 0)
		end
		label(C, {
			Text = title, Outline = true, OutlinePx = 3, Max = big and 40 or 26, TextColor3 = Color3.new(1, 1, 1),
			Position = UDim2.fromScale(0.05, 0.03), Size = UDim2.fromScale(0.9, big and 0.1 or 0.18), ZIndex = 3, Parent = f,
		})
		local img = UIKit.image({
			Image = icon or "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, big and 0.47 or 0.5),
			Size = UDim2.fromScale(big and 0.95 or 0.8, big and 0.5 or 0.5), ZIndex = 3, Parent = f,
		})
		local sc = UIKit.getScale(img)
		if r.kind == "boost" then
			-- « x2 » en gros sur les billets
			label(C, {
				Text = "x2", Outline = true, OutlinePx = 4, Max = 60, TextColor3 = Color3.fromRGB(255, 240, 120), Rotation = -12,
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.72, 0.6), Size = UDim2.fromScale(0.5, 0.26), ZIndex = 4, Parent = f,
			})
		end
		if big and not claimed then
			-- Cadeau mystère : gros « ? » et le cadeau qui se trémousse
			label(C, {
				Text = "?", Outline = true, OutlinePx = 5, Max = 90, TextColor3 = Color3.new(1, 1, 1),
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.74, 0.3), Size = UDim2.fromScale(0.35, 0.18), Rotation = 14, ZIndex = 4, Parent = f,
			})
			task.spawn(function()
				while img.Parent do
					for _, a in { -8, 8, -6, 6, 0 } do
						TweenService:Create(img, TweenInfo.new(0.08), { Rotation = a }):Play()
						task.wait(0.08)
					end
					task.wait(1.6)
				end
			end)
		end
		if not claimed then
			TweenService:Create(sc, TweenInfo.new(0.9 + i * 0.05, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.08 }):Play()
		end
		label(C, {
			Text = today and "Claim!" or ("Day %d"):format(i), Outline = true, OutlinePx = 3.5, Max = big and 56 or 34,
			TextColor3 = today and Color3.fromRGB(255, 240, 120) or Color3.new(1, 1, 1),
			Position = UDim2.fromScale(0.05, big and 0.8 or 0.76), Size = UDim2.fromScale(0.9, big and 0.16 or 0.22), ZIndex = 3, Parent = f,
		})
		if claimed then
			-- Déjà pris : couleurs éteintes et grosse coche dorée (plus de voile noir)
			img.ImageTransparency = 0.45
			g.Color = ColorSequence.new(top:Lerp(Color3.fromRGB(120, 110, 100), 0.6), bottom:Lerp(Color3.fromRGB(70, 60, 55), 0.6))
			local badge = UIKit.new("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.42, 0.42), SizeConstraint = Enum.SizeConstraint.RelativeXX, ZIndex = 5, Parent = f,
			})
			UIKit.corner(badge, 0.5)
			UIKit.gradient(badge, Color3.fromRGB(255, 225, 80), Color3.fromRGB(230, 140, 10))
			UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = badge })
			UIKit.image({ Image = Config.Icons.ui_check, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.75, 0.75), ZIndex = 6, Parent = badge })
		elseif today then
			UIKit.pulse(f, true)
		end
	end
	-- Jours 1 à 6 sur deux rangées, jour 7 en grand à droite
	local W, H, GAP = 0.235, 0.39, 0.015
	for i = 1, 6 do
		local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
		tile(i, UDim2.fromScale(col * (W + GAP), row * (H + 0.02)), UDim2.fromScale(W, H))
	end
	tile(7, UDim2.fromScale(3 * (W + GAP), 0), UDim2.fromScale(1 - 3 * (W + GAP), 2 * H + 0.02))

	-- Bouton du bas
	local claim, claimLabel = UIKit.roleButton({
		Role = d.ready and "ok" or "off", Text = d.ready and "Claim today!" or "", AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(0.45, 0.14), Parent = content,
	})
	if current then
		-- Tutoriel « Claim the Gift » : le bouton Claim
		current.guide = function(s)
			return (d.ready and s.tutorial == Config.TutorialGift) and claim or nil
		end
	end
	if d.ready then
		UIKit.pulse(claim, true)
		claim.Activated:Connect(function()
			local ok, msg = C.Remotes.ClaimDaily:InvokeServer()
			if ok then
				UIKit.sound("success", 1, 0.7)
			elseif msg then
				C.toast(msg, "error")
			end
		end)
	else
		-- Compte à rebours jusqu'à la prochaine récompense
		local endAt = os.clock() + (d.left or 0)
		local txt = claimLabel
		task.spawn(function()
			while claim.Parent do
				local left = math.max(0, math.floor(endAt - os.clock()))
				local s = ("Next reward in %dh %02dm"):format(left // 3600, (left % 3600) // 60)
				if left < 3600 then
					s = ("Next reward in %dm %02ds"):format(left // 60, left % 60)
				end
				if txt then
					txt.Text = s
				end
				task.wait(1)
			end
		end)
	end
end

local function keyDaily(C)
	local d = C.state.daily or {}
	return tostring(d.day) .. "," .. tostring(d.ready)
end

local function keyIndex(C)
	local st = C.state
	local parts = {}
	for id, a in st.artifacts do
		table.insert(parts, id .. ":" .. a.level .. ":" .. tostring(a.copies))
	end
	table.sort(parts)
	for k in st.collections do
		table.insert(parts, "c" .. k)
	end
	for k, v in st.worldMaxed or {} do
		table.insert(parts, "m" .. k .. "=" .. tostring(v))
	end
	table.insert(parts, "p" .. tostring(st.prestige))
	table.insert(parts, #st.regions)
	return table.concat(parts, ",")
end

-- Clés : on ne redessine un panneau que si ce qu'il affiche a vraiment changé
-- (sinon les boutons seraient recréés à chaque pièce gagnée)
local function keyResearch(C)
	local st = C.state
	local parts = { st.research }
	for _, n in C.Config.Nodes do
		table.insert(parts, tostring(C.nodeLevel(st, n.id)))
	end
	return table.concat(parts, ",")
end

local function keyMap(C)
	local st = C.state
	local parts = { st.currentRegion, #st.regions }
	for _, r in C.Config.Regions do
		table.insert(parts, st.money >= r.unlockCost and "1" or "0")
	end
	for id in st.artifacts do
		table.insert(parts, id)
	end
	return table.concat(parts, ",")
end

local function keyMuseum(C)
	local st = C.state
	local placed = 0
	for _ in st.placed do
		placed += 1
	end
	return table.concat({
		placed, #st.inventory, st.workers, tostring(st.effects.workers), tostring(st.canPrestige), tostring(st.money >= st.nextWorkerCost),
	}, ",")
end

-- Store : redessiné quand un pass est acheté ou que des caisses se mettent à attendre / sont toutes prêtes
local function keyStore(C)
	local st = C.state
	local ids = {}
	for id in st.passes or {} do
		table.insert(ids, id)
	end
	table.sort(ids)
	local active = {}
	for k, v in st.boosts or {} do
		if k ~= "skips" and (tonumber(v) or 0) > 0 then
			table.insert(active, k)
		end
	end
	table.sort(active)
	return table.concat(ids, ",") .. "|" .. tostring((st.deposits or 0) - (st.depositsReady or 0) > 0) .. "|" .. table.concat(active, ",")

end

-- QUÊTES DE LA SEMAINE (demande de l'auteur 2026-12-03, QuestService) -------------------------------------------
-- 5 lignes (icône, but, barre d'avancement, bouton ⭐ +points) + barre de la semaine en bas : 7 récompenses posées le long
-- de la barre. Réclamer : les étoiles partent du bouton et volent jusqu'à la barre, qui se remplit à leur arrivée ;
-- chaque récompense atteinte saute et brille. La barre dessinée suit `questAnim.shown` (en retard sur le serveur
-- pendant le vol), le reste suit l'état.
local questAnim = { shown = nil, bar = nil }

local function rewardIcon(C, r)
	local Config, UIKit = C.Config, C.UIKit
	if #r.parts > 1 then
		return UIKit.icon("ui_chest") or Config.Icons.hud_gift
	end
	local p = r.parts[1]
	if p.kind == "money" then
		return UIKit.icon("ui_cash") -- (le dollar du compteur d'argent, retour de l'auteur 2026-12-03)
	elseif p.kind == "crate" then
		return Config.Icons["box_" .. p.crate]
	elseif p.kind == "research" then
		return UIKit.icon("ui_potion") -- (la potion du compteur de recherche du HUD, retour de l'auteur 2026-12-03)
	elseif p.boost == "qLuck" then
		return UIKit.icon("ui_clover")
	end
	return UIKit.icon("ui_cash")
end

local function questText(C, q, s)
	local Config = C.Config
	if q.id == "world" then
		-- Complete a Collection → Max a Collection → Max 2 Collections… (QuestService)
		if s.mode == "max" then
			return (s.k or 1) <= 1 and "Max a Collection" or ("Max %d Collections"):format(s.k)
		end
		return s.mode == "complete" and q.text or "Unlock a New World"
	end
	return q.text:format(Config.Format(s.goal))
end

local function fmtLeft(left)
	left = math.max(0, math.floor(left))
	if left >= 86400 then
		return ("%dd %02dh"):format(left // 86400, (left % 86400) // 3600)
	end
	return ("%dh %02dm %02ds"):format(left // 3600, (left % 3600) // 60, left % 60)
end

local function renderQuests(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local st = C.state
	local qs = st.quests or { pts = 0, got = {}, list = {}, left = 0 }
	local track = Config.Quests.track
	local maxPts = track[#track].at
	clear(content)

	-- En haut : compte à rebours de la semaine + bonus de quêtes en cours
	local resetLbl = smallLabel(C, { Text = "", TextXAlignment = Enum.TextXAlignment.Left, Max = 22, Position = UDim2.fromScale(0.01, 0), Size = UDim2.fromScale(0.45, 0.06), Parent = content })
	local boostLbl = smallLabel(C, { Text = "", TextXAlignment = Enum.TextXAlignment.Right, Max = 22, TextColor3 = UIKit.Light.good, Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.49, 0.06), Parent = content })
	local endAt = os.clock() + (qs.left or 0)
	-- (le serveur n'envoie pas l'état à chaque seconde : le minuteur des bonus décompte ici depuis la dernière valeur reçue)
	local seen = {}
	local function left(k)
		local v = tonumber(((C.state and C.state.boosts) or {})[k]) or 0
		if not seen[k] or seen[k].v ~= v then
			seen[k] = { v = v, at = os.clock() }
		end
		return math.max(0, math.floor(v - (os.clock() - seen[k].at)))
	end
	task.spawn(function()
		while resetLbl.Parent do
			resetLbl.Text = "⏳ Resets in " .. fmtLeft(endAt - os.clock())
			local parts = {}
			for _, b in { { "qLuck", "🍀" }, { "qMoney", "💰" } } do
				local l = left(b[1])
				if l > 0 then
					table.insert(parts, ("%s x1.5 %d:%02d"):format(b[2], l // 60, l % 60))
				end
			end
			boostLbl.Text = table.concat(parts, "   ")
			task.wait(1)
		end
	end)

	-- Lignes des quêtes
	local rows = {}
	local nQ = #Config.Quests.list
	local ROW_GAP, TOP = 0.014, 0.07
	local ROW_H = math.min(0.14, (0.68 - TOP - ROW_GAP * (nQ - 1)) / nQ)
	for i, q in Config.Quests.list do
		local s = qs.list[i] or { n = 0, goal = 1, t = 1, pts = 0 }
		local row = UIKit.new("Frame", { BackgroundColor3 = Color3.fromRGB(52, 44, 50), Position = UDim2.fromScale(0, TOP + (i - 1) * (ROW_H + ROW_GAP)), Size = UDim2.fromScale(1, ROW_H), Parent = content })
		UIKit.corner(row, 0.18)
		UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = row })
		local strip = UIKit.new("Frame", { BackgroundColor3 = q.color, BorderSizePixel = 0, Size = UDim2.fromScale(0.018, 1), Parent = row })
		UIKit.corner(strip, 0.5)
		label(C, { Text = q.emoji, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.03, 0.5), Size = UDim2.fromScale(0.07, 0.8), Parent = row })
		label(C, {
			Text = questText(C, q, s), Outline = true, OutlinePx = 2.5, TextColor3 = q.color:Lerp(Color3.new(1, 1, 1), 0.25), TextXAlignment = Enum.TextXAlignment.Left,
			Max = 30, Position = UDim2.fromScale(0.11, 0.08), Size = UDim2.fromScale(0.5, 0.46), Parent = row,
		})
		local setBar = needBar(C, row, UDim2.fromScale(0.11, 0.58), UDim2.fromScale(0.5, 0.32), 20)
		-- Bouton : ⭐ +points (vert et qui bat quand c'est fini). Étoile et chiffre = enfants du bouton (ils battent
		-- avec lui ; l'étoile posée par le texte restait en place pendant le battement, retour de l'auteur 2026-12-03)
		local btn = UIKit.roleButton({
			Role = s.done and "ok" or "off", Text = "", AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(0.985, 0.5), Size = UDim2.fromScale(0.3, 0.78), Parent = row,
		})
		UIKit.image({
			Image = UIKit.icon("ui_star") or "", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.46, 0.5),
			Size = UDim2.fromScale(0.7, 0.7), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = btn.ZIndex + 2, Parent = btn,
		})
		local btnLabel = label(C, {
			Text = "+" .. tostring(s.pts), Outline = true, OutlinePx = 2.5, Max = 30, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left,
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.4, 0.64), ZIndex = btn.ZIndex + 2, Parent = btn,
		})
		if s.done then
			UIKit.pulse(btn, true)
			btn.Activated:Connect(function()
				if questAnim.busy then
					return
				end
				questAnim.busy = true
				C.holdMoneyBegin() -- (argent gagné : n'entre au compteur qu'à l'arrivée de l'icône dollar)
				local ok, res = C.Remotes:WaitForChild("ClaimQuest"):InvokeServer(q.id)
				C.holdMoney(ok and type(res) == "table" and res.money or 0)
				if ok and type(res) == "table" then
					UIKit.sound("success", 1, 0.7)
					Panels.questFly(C, btn, res)
				else
					questAnim.busy = false
					UIKit.sound("error", 1, 0.5)
				end
			end)
		end
		rows[i] = { setBar = setBar, label = btnLabel }
		setBar(s.goal > 0 and s.n / s.goal or 0, ("%s / %s"):format(Config.Format(s.n), Config.Format(s.goal)), s.done)
	end

	-- Barre de la semaine (en bas)
	local band = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale(0, 0.7), Size = UDim2.fromScale(1, 0.3), Parent = content })
	UIKit.corner(band, 0.1)
	UIKit.gradient(band, Color3.fromRGB(255, 200, 60), Color3.fromRGB(245, 120, 20))
	UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(3.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = band })
	-- Compteur ⭐ au début de la barre (BAR_X = début de la barre, BAR_W = sa longueur)
	local BAR_X, BAR_W = 0.15, 0.8
	local starLbl = label(C, {
		Text = "", Outline = true, OutlinePx = 3, Max = 30, TextColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.01, 0.78), Size = UDim2.fromScale(0.13, 0.3), Parent = band,
	})
	local barBox = UIKit.new("Frame", { BackgroundColor3 = Color3.fromRGB(70, 52, 40), Position = UDim2.fromScale(BAR_X, 0.7), Size = UDim2.fromScale(BAR_W, 0.16), Parent = band })
	UIKit.corner(barBox, 0.5)
	UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = barBox })
	local fill = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = barBox })
	UIKit.corner(fill, 0.5)
	UIKit.gradient(fill, Color3.fromRGB(120, 240, 255), Color3.fromRGB(20, 150, 230))
	local icons = {}
	for i, r in track do
		local x = r.at / maxPts
		local big = i == #track
		local holder = UIKit.new("Frame", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(BAR_X + BAR_W * x, 0, 0.7, 0),
			Size = UDim2.fromScale(big and 0.15 or 0.1, big and 0.62 or 0.5), Parent = band,
		})
		if big then
			holder.Position = UDim2.new(BAR_X + BAR_W * x, 0, 0.95, 0)
		end
		local img = UIKit.image({ Image = rewardIcon(C, r) or "", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(1, 0.72), ZIndex = 3, Parent = holder })
		-- (2 lignes pour les bonus : « x1.5 Luck » / « 15 min »)
		local twoLines = r.title:find("\n") ~= nil
		label(C, {
			Text = r.title, Outline = true, OutlinePx = 2, Max = 18, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.fromScale(1.6, twoLines and 0.42 or 0.24), Position = UDim2.fromScale(0.5, 0.3), ZIndex = 4, Parent = holder,
		})
		local check = label(C, { Text = "✅", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.75, 0.75), Size = UDim2.fromScale(0.45, 0.4), ZIndex = 5, Visible = false, Parent = holder })
		local tick = UIKit.new("Frame", { BackgroundColor3 = UIKit.Theme.outline, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(x, 0), Size = UDim2.new(0, UIKit.px(3), 1, 0), ZIndex = 2, Parent = barBox })
		icons[i] = { holder = holder, img = img, check = check, at = r.at, tick = tick }
	end
	local function draw(pts)
		fill.Size = UDim2.fromScale(math.clamp(pts / maxPts, 0, 1), 1)
		starLbl.Text = ("⭐ %d"):format(math.floor(pts))
		for _, ic in icons do
			local got = pts >= ic.at
			ic.check.Visible = got
			ic.img.ImageTransparency = got and 0.35 or 0
		end
	end
	questAnim.bar = { box = barBox, fill = fill, draw = draw, icons = icons, max = maxPts }
	draw(questAnim.shown or qs.pts)

	if current then
		current.live = function(s2)
			local q2 = s2.quests
			if not q2 then
				return
			end
			for i, r in rows do
				local s = q2.list[i]
				if s then
					r.setBar(s.goal > 0 and s.n / s.goal or 0, ("%s / %s"):format(Config.Format(s.n), Config.Format(s.goal)), s.done)
				end
			end
		end
	end
end

-- Récompense débloquée sur la barre de la semaine (retour de l'auteur 2026-12-03) : son icône et son texte (« +5 »,
-- « 15 min »…) grossissent puis s'envolent jusqu'au compteur du HUD qui la reçoit (argent, recherche, chance) ou jusqu'à
-- la caisse de la barre d'objets ; le compteur saute en la recevant. Gros lot : une icône par partie, sans texte.
local function rewardFlights(C, r)
	local Config, UIKit = C.Config, C.UIKit
	local hud = C.hudCounters or {}
	local out = {}
	for _, p in r.parts do
		local f = {}
		if p.kind == "money" then
			f.target, f.icon, f.money = hud.money, UIKit.icon("ui_cash"), true
		elseif p.kind == "research" then
			f.target, f.icon = hud.research, UIKit.icon("ui_potion")
		elseif p.boost == "qLuck" then
			f.target, f.icon = hud.luck, UIKit.icon("ui_clover")
		elseif p.boost == "qMoney" then
			f.target, f.icon = hud.money, UIKit.icon("ui_cash")
		elseif p.kind == "crate" then
			f.icon = Config.Icons["box_" .. tostring(p.crate)]
			f.target = C.Build and (C.Build.slotButton("b") or C.Build.slotFor(""))
		end
		table.insert(out, f)
	end
	if #out == 1 then
		out[1].text = r.title
	end
	return out
end

local function flyReward(C, fromObj, f, delay)
	local UIKit, gui = C.UIKit, C.gui
	local side = math.max(fromObj.AbsoluteSize.X, fromObj.AbsoluteSize.Y * 0.72, UIKit.px(40))
	local from = fromObj.AbsolutePosition + fromObj.AbsoluteSize / 2 - gui.AbsolutePosition
	task.delay(delay, function()
		local holder = UIKit.new("Frame", {
			BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(from.X, from.Y),
			Size = UDim2.fromOffset(side, side), ZIndex = 100, Parent = gui,
		})
		local sc = UIKit.getScale(holder)
		UIKit.image({ Image = f.icon or "", Size = UDim2.fromScale(1, 1), ZIndex = 101, Parent = holder })
		if f.text then
			local twoLines = f.text:find("\n") ~= nil
			UIKit.text({
				Text = f.text, Outline = true, OutlinePx = 2.5, Max = 24, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5, 0.8), Size = UDim2.fromScale(1.9, twoLines and 0.62 or 0.38), ZIndex = 102, Parent = holder,
			})
		end
		-- Elle grossit sur place, puis file vers son compteur en rapetissant
		sc.Scale = 0.6
		local pop = TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.4 })
		pop:Play()
		pop.Completed:Wait()
		task.wait(0.2)
		local target = f.target
		local to
		if target and target.Parent and target.AbsoluteSize.X > 0 then
			-- (vers l'icône du compteur : le carré de gauche de la pastille)
			local s = target.AbsoluteSize
			to = target.AbsolutePosition + Vector2.new(math.min(s.X, s.Y) / 2, s.Y / 2) - gui.AbsolutePosition
		else
			target = nil
			to = Vector2.new(gui.AbsoluteSize.X * 0.08, gui.AbsoluteSize.Y * 0.88)
		end
		local info = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local fly = TweenService:Create(holder, info, { Position = UDim2.fromOffset(to.X, to.Y), Rotation = math.random(-20, 20) })
		fly:Play()
		TweenService:Create(sc, info, { Scale = 0.45 }):Play()
		fly.Completed:Wait()
		holder:Destroy()
		if f.money then
			C.releaseMoney(f.money) -- (le montant entre au compteur maintenant)
		end
		if target then
			UIKit.jump(target)
			UIKit.burst(gui, target, Color3.fromRGB(255, 230, 80), 8)
		end
		UIKit.sound("coin", 1.2, 0.55)
	end)
end

-- Vol des étoiles : du bouton réclamé vers la barre, puis la barre se remplit (res = { before, pts, rewards })
function Panels.questFly(C, fromBtn, res)
	local UIKit = C.UIKit
	questAnim.shown = res.before
	local bar = questAnim.bar
	if bar then
		bar.draw(res.before) -- (l'état du serveur peut arriver avant les étoiles)
	end
	local gui = C.gui
	local from = fromBtn.AbsolutePosition + fromBtn.AbsoluteSize / 2 - gui.AbsolutePosition
	local n = math.clamp(math.floor((res.pts - res.before) / 3), 4, 10)
	local starImg = UIKit.icon("ui_star")
	local arrived = 0
	local function target()
		local b = questAnim.bar
		if not (b and b.box.Parent) then
			return from
		end
		local frac = math.clamp(res.pts / b.max, 0, 1)
		return b.box.AbsolutePosition + Vector2.new(b.box.AbsoluteSize.X * frac, b.box.AbsoluteSize.Y / 2) - gui.AbsolutePosition
	end
	local function finish()
		local b = questAnim.bar
		questAnim.shown = nil
		questAnim.busy = false
		if not (b and b.box.Parent) then
			C.releaseMoney(res.money)
			return
		end
		-- Remplissage de res.before à res.pts ; chaque récompense franchie saute
		local v = Instance.new("NumberValue")
		v.Value = res.before
		v.Changed:Connect(function(x)
			if b.box.Parent then
				b.draw(x)
			end
		end)
		local tw = TweenService:Create(v, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = res.pts })
		tw:Play()
		tw.Completed:Connect(function()
			v:Destroy()
			local wave = 0
			local moneyLeft = tonumber(res.money) or 0
			for _, i in res.rewards or {} do
				local ic = b.icons[i]
				local r = C.Config.Quests.track[i]
				if ic and ic.holder.Parent then
					UIKit.jump(ic.holder)
					UIKit.burst(gui, ic.holder, Color3.fromRGB(255, 230, 80), 12)
					-- (puis la récompense s'envole vers son compteur du HUD, une après l'autre)
					for _, f in r and rewardFlights(C, r) or {} do
						-- (tout l'argent gagné voyage avec la première icône dollar)
						if f.money then
							f.money, moneyLeft = moneyLeft > 0 and moneyLeft or nil, 0
						end
						flyReward(C, ic.img, f, 0.25 + wave * 0.3)
						wave += 1
					end
				end
			end
			if moneyLeft > 0 then
				C.releaseMoney(moneyLeft)
			end
			if #(res.rewards or {}) > 0 then
				UIKit.sound("fanfare", 1, 0.6)
			end
		end)
	end
	for k = 1, n do
		task.delay((k - 1) * 0.07, function()
			local s = UIKit.image({
				Image = starImg or "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(from.X, from.Y),
				Size = UDim2.fromOffset(UIKit.px(44), UIKit.px(44)), ZIndex = 100, Parent = gui,
			})
			if not starImg then
				s:Destroy()
				s = UIKit.text({ Text = "⭐", NoGlyph = true, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(from.X, from.Y), Size = UDim2.fromOffset(UIKit.px(44), UIKit.px(44)), ZIndex = 100, Parent = gui })
			end
			-- Petit saut au hasard, puis courbe vers la barre
			local jump = from + Vector2.new(math.random(-70, 70), math.random(-80, -20)) * UIKit.px(10) / 10
			local t1 = TweenService:Create(s, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(jump.X, jump.Y), Rotation = math.random(-90, 90) })
			t1:Play()
			t1.Completed:Wait()
			local to = target()
			local t2 = TweenService:Create(s, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(to.X, to.Y), Size = UDim2.fromOffset(UIKit.px(26), UIKit.px(26)), Rotation = 360 })
			t2:Play()
			t2.Completed:Wait()
			s:Destroy()
			UIKit.sound("coin", 1 + k * 0.05, 0.5)
			arrived += 1
			if arrived == n then
				finish()
			end
		end)
	end
end

local function keyQuests(C)
	local qs = C.state.quests
	if not qs then
		return ""
	end
	local parts = { tostring(qs.pts) }
	for _, s in qs.list do
		table.insert(parts, s.id .. s.t .. tostring(s.done) .. tostring(s.mode) .. tostring(s.k))
	end
	return table.concat(parts, ",")
end

local RENDER = {
	research = { open = openResearch, render = renderResearch, key = keyResearch },
	map = { title = "🗺️ Where do you dig?", render = renderMap, key = keyMap, w = 1.7, h = 0.8 },
	museum = { title = "🏛️ My Museum", render = renderMuseum, key = keyMuseum, w = 1.4, h = 0.8 },
	upgrades = { title = "⬆️ Upgrades", render = renderUpgrades, key = keyUpgrades, w = 1.2, h = 0.6 },
	sell = { title = "💰 Sell", render = renderSell, key = keySell, w = 1.2, h = 0.72 },
	crates = { title = "📦 Crate Shop", render = renderCrates, key = keyCrates, w = 1.2, h = 0.72 },
	index = { title = "📖 INDEX", render = renderIndex, key = keyIndex, w = 1.6, h = 0.88 },
	store = { title = "⭐ Store", render = renderStore, key = keyStore, w = 1.4, h = 0.85 },
	magnets = { title = "🧲 Magnets", render = renderMagnets, key = keyMagnets, w = 1.2, h = 0.85 },
	daily = { title = "🎁 Daily Rewards", render = renderDaily, key = keyDaily, w = 1.5, h = 0.86 },
	prestige = { title = "🔄 Prestige", render = renderPrestige, key = keyPrestige, w = 1.35, h = 0.86 },
	collection = { title = "🏛️ My Collection", render = renderCollection, key = keyCollection, w = 0.95, h = 0.9 },
	quests = { title = "📜 Quests", render = renderQuests, key = keyQuests, w = 1.45, h = 0.9 },
}

-- walk = ouvert par la zone au sol d'un stand (voir makePanel)
function Panels.open(C, name, walk)
	if not C.state or C.busy then
		return
	end
	Panels.close(true)
	local def = RENDER[name]
	if not def then
		return
	end
	UIKit.sound("tabOpen")
	local dim, content
	if def.open then
		dim, content = def.open(C)
	else
		dim, content = makePanel(C, def.title, def.w, def.h, walk == true)
	end
	current = { name = name, dim = dim, content = content, render = def.render, keyFn = def.key }
	current.key = def.key and def.key(C)
	def.render(C, content)
	-- Manette : la sélection (cadre doré) entre dans le menu, sur la cible du tutoriel s'il y en a une ; B ferme
	C.Gamepad.modal(dim, Panels.close, function()
		return Panels.guideTarget(C)
	end)
end

function Panels.refresh(C)
	if not (current and current.content and current.content.Parent and C.state) then
		return
	end
	if current.live then
		current.live(C.state)
	end
	if current.keyFn then
		local key = current.keyFn(C)
		if key ~= current.key then
			current.key = key
			current.live = nil
			current.render(C, current.content)
		end
	end
end

-- Trésors posés sur l'étage k de SON musée, les plus rares d'abord
local function floorItems(C, k)
	local ids = {}
	for _, p in C.state.placed do
		if p.f == k then
			table.insert(ids, p.id)
		end
	end
	table.sort(ids, function(a, b)
		local ra, rb = C.Config.Rarity[C.Config.ArtifactsById[a].rarity].rank, C.Config.Rarity[C.Config.ArtifactsById[b].rarity].rank
		return ra > rb or (ra == rb and a < b)
	end)
	return ids
end

-- Bande des objets d'un étage (défile de gauche à droite s'il y en a beaucoup) : ascenseur et menu Museum
local function floorStrip(C, parent, ids, pos, size)
	local UIKit = C.UIKit
	local strip = UIKit.new("ScrollingFrame", {
		Name = "Items", BackgroundColor3 = Color3.fromRGB(255, 248, 230), BackgroundTransparency = 0.3, BorderSizePixel = 0,
		Position = pos, Size = size, CanvasSize = UDim2.fromScale(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X, ScrollBarThickness = UIKit.px(6), Parent = parent,
	})
	UIKit.corner(strip, 0.2)
	UIKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, UIKit.px(6)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = strip,
	})
	UIKit.new("UIPadding", { PaddingLeft = UDim.new(0, UIKit.px(6)), PaddingRight = UDim.new(0, UIKit.px(6)), Parent = strip })
	if #ids == 0 then
		smallLabel(C, { Text = "Empty floor", TextColor3 = UIKit.Light.muted, Size = UDim2.fromScale(0.5, 0.6), Parent = strip })
	end
	for j, id in ids do
		local def = C.Config.ArtifactsById[id]
		local rar = C.Config.Rarity[def.rarity]
		local cell = UIKit.new("Frame", {
			BackgroundColor3 = rar.color, Size = UDim2.fromScale(0.82, 0.82), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = j, Parent = strip,
		})
		UIKit.corner(cell, 0.18)
		UIKit.stroke(cell, UIKit.Theme.outline, UIKit.px(2))
		local icon = UIKit.icon(id)
		if icon then
			UIKit.image({ Image = icon, Position = UDim2.fromScale(0.06, 0.06), Size = UDim2.fromScale(0.88, 0.88), Parent = cell })
		else
			label(C, { Text = def.emoji, Position = UDim2.fromScale(0.1, 0.1), Size = UDim2.fromScale(0.8, 0.8), Parent = cell })
		end
	end
	return strip
end

-- MENU MUSEUM de la barre du haut (demande de l'auteur 2026-12-03, sur le modèle d'un menu « Ma base ») : à
-- gauche les étages de SON musée (Floor 0 = rez-de-chaussée, en haut) avec leurs trésors et un bouton Teleport,
-- à droite les zones du musée (Research, Gaming, Drills, Drop Zone). Le serveur vérifie chaque destination.
local MUSEUM_ZONES = {
	{ tp = "lab", text = "Research", icon = "ui_potion", color = Color3.fromRGB(160, 80, 250) }, -- (potion 🧪 du HUD, 2026-12-03)
	{ tp = "practice", text = "Gaming", icon = "r1_vague", color = Color3.fromRGB(30, 140, 255) },
	{ tp = "drill:1", text = "Drills", icon = "ui_drill", color = Color3.fromRGB(255, 150, 20) },
	{ tp = "crates", text = "Drop Zone", icon = "box_Basic", color = Color3.fromRGB(170, 110, 70) },
}
function Panels.teleportMenu(C)
	local UIKit = C.UIKit
	local st = C.state
	if not st or C.busy then
		return
	end
	Panels.close(true)
	UIKit.sound("tabOpen")
	local plot = workspace.Plots:FindFirstChild("Plot" .. tostring(st.plotIndex))
	local built = plot and (plot:GetAttribute("FloorsBuilt") or 0) or 0
	local dim, content = makePanel(C, "🏛️ Museum", 1.5, 0.82)
	current = { name = "teleport", dim = dim, content = content, render = function() end }
	local function go(where)
		Panels.close(true)
		C.teleport(where)
	end
	-- Étages : liste qui défile (Floor 0 en haut)
	local list = UIKit.new("ScrollingFrame", {
		Name = "Floors", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(0.6, 1),
		CanvasSize = UDim2.fromScale(0, 0), ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = UIKit.px(6), Parent = content,
	})
	UIKit.new("UIListLayout", { Padding = UDim.new(0, UIKit.px(8)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	UIKit.new("UIPadding", { PaddingRight = UDim.new(0, UIKit.px(8)), PaddingTop = UDim.new(0, UIKit.px(2)), Parent = list })
	local rowH = math.max(UIKit.px(70), math.floor(content.AbsoluteSize.Y * 0.3))
	for k = 0, built do
		local f = UIKit.tile({ Size = UDim2.new(1, 0, 0, rowH), Round = 0.2, LayoutOrder = k, Parent = list })
		label(C, { Text = ("Floor %d"):format(k), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.03, 0.04), Size = UDim2.fromScale(0.5, 0.36), Parent = f })
		floorStrip(C, f, floorItems(C, k), UDim2.fromScale(0.03, 0.44), UDim2.fromScale(0.6, 0.5))
		local b = UIKit.roleButton({ Role = "go", Text = "Teleport", Position = UDim2.fromScale(0.66, 0.15), Size = UDim2.fromScale(0.31, 0.7), Parent = f })
		UIKit.minTouch(b)
		-- « My Museum » clignotait (trésor à placer) : le Teleport du Floor 0 bat
		if k == 0 and C.museumPulse and C.needMuseumTo == "museum" then
			UIKit.pulse(b, true)
		end
		b.Activated:Connect(function()
			-- Floor 0 = l'entrée du musée (même arrivée qu'avant), les autres = sortie de l'ascenseur
			go(k == 0 and "museum" or ("floor:" .. k))
		end)
	end
	list.CanvasSize = UDim2.fromOffset(0, (built + 1) * (rowH + UIKit.px(8)) + UIKit.px(4))
	-- Zones du musée : colonne de gros boutons à droite
	local col = UIKit.new("Frame", { Name = "Zones", BackgroundTransparency = 1, Position = UDim2.fromScale(0.62, 0), Size = UDim2.fromScale(0.38, 1), Parent = content })
	local n = #MUSEUM_ZONES
	for i, z in MUSEUM_ZONES do
		local h = 1 / n
		-- Zone gaming fermée avant le prestige 1 (2026-12-03) : cadenas sur le bouton (on peut quand même y aller voir le
		-- cadenas « 🔒 Prestige 1 »). Il reste bleu (retour de l'auteur 2026-12-03 : gris, on croit qu'il ne marche pas).
		local closed = z.tp == "practice" and (st.prestige or 0) < (C.Config.Practice.minPrestige or 0)
		local b = UIKit.roleButton({ Name = z.text, Role = "none", Color = z.color, Text = "",
			Position = UDim2.fromScale(0, (i - 1) * h + 0.02), Size = UDim2.fromScale(1, h - 0.05), Parent = col })
		UIKit.minTouch(b)
		local icon = UIKit.icon(z.icon)
		if icon then
			UIKit.image({ Image = icon, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.04, 0.5), Size = UDim2.fromScale(0.85, 0.85),
				SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = b.ZIndex + 2, Parent = b })
		end
		UIKit.text({ Text = z.text, Outline = true, OutlinePx = 2.5, Max = 34, TextXAlignment = Enum.TextXAlignment.Left,
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.36, 0.5), Size = UDim2.fromScale(0.6, 0.5), ZIndex = b.ZIndex + 2, Parent = b })
		if closed then
			UIKit.label({ Text = "🔒", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(0.99, 0.02), Size = UDim2.fromScale(0.42, 0.42),
				SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = b.ZIndex + 3, Parent = b })
		end
		-- « My Museum » clignotait (caisse à poser ou à ouvrir) : le bouton Drop Zone bat
		if C.museumPulse and C.needMuseumTo == z.tp then
			UIKit.pulse(b, true)
		end
		b.Activated:Connect(function()
			go(z.tp)
		end)
	end
end

-- Ascenseur : un bouton par étage ; les étages pas encore construits sont montrés verrouillés
function Panels.floors(C, plotIndex, here)
	local UIKit = C.UIKit
	local colors = UIKit.Light
	local st = C.state
	if not st then
		return
	end
	local plot = workspace.Plots:FindFirstChild("Plot" .. tostring(plotIndex))
	local built = plot and (plot:GetAttribute("FloorsBuilt") or 0) or 0
	Panels.close()
	-- Plus grand qu'avant : chaque étage montre TOUS ses objets côte à côte (retour de l'auteur 2026-12-01)
	local dim, content = makePanel(C, "⬆️ Elevator", 1.5, 0.86)
	current = { name = "floors", dim = dim, content = content, render = function() end }
	local total = built + 2 -- les étages construits + le prochain, verrouillé
	local h = math.min(0.24, 0.98 / total)
	for k = total - 1, 0, -1 do
		local y = (total - 1 - k) * h
		local f = UIKit.tile({ Position = UDim2.fromScale(0, y), Size = UDim2.fromScale(1, h - 0.02), Round = 0.2, Parent = content })
		local locked = k > built
		local ids = {}
		if plotIndex == st.plotIndex then
			for _, p in st.placed do
				if p.f == k then
					table.insert(ids, p.id)
				end
			end
			-- Les plus rares d'abord
			table.sort(ids, function(a, b)
				local ra, rb = C.Config.Rarity[C.Config.ArtifactsById[a].rarity].rank, C.Config.Rarity[C.Config.ArtifactsById[b].rarity].rank
				return ra > rb or (ra == rb and a < b)
			end)
		end
		label(C, { Text = ("Floor %d"):format(k), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = locked and colors.muted or colors.text, Position = UDim2.fromScale(0.02, 0.06), Size = UDim2.fromScale(0.15, 0.5), Parent = f })
		smallLabel(C, {
			Text = locked and "" or (plotIndex == st.plotIndex and ("%d item%s"):format(#ids, #ids == 1 and "" or "s") or ""),
			TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = colors.muted, Position = UDim2.fromScale(0.02, 0.56), Size = UDim2.fromScale(0.15, 0.34), Parent = f,
		})
		-- Bande des objets de l'étage (défile de gauche à droite s'il y en a beaucoup)
		if locked then
			smallLabel(C, {
				Text = "🔒 Prestige to build it", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = colors.muted,
				Position = UDim2.fromScale(0.18, 0.2), Size = UDim2.fromScale(0.6, 0.6), Parent = f,
			})
		elseif plotIndex == st.plotIndex then
			local strip = UIKit.new("ScrollingFrame", {
				Name = "Items", BackgroundColor3 = Color3.fromRGB(255, 248, 230), BackgroundTransparency = 0.3, BorderSizePixel = 0,
				Position = UDim2.fromScale(0.18, 0.08), Size = UDim2.fromScale(0.6, 0.84), CanvasSize = UDim2.fromScale(0, 0),
				AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X, ScrollBarThickness = UIKit.px(6), Parent = f,
			})
			UIKit.corner(strip, 0.2)
			UIKit.new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, UIKit.px(6)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = strip,
			})
			UIKit.new("UIPadding", { PaddingLeft = UDim.new(0, UIKit.px(6)), PaddingRight = UDim.new(0, UIKit.px(6)), Parent = strip })
			if #ids == 0 then
				smallLabel(C, { Text = "Empty floor", TextColor3 = colors.muted, Size = UDim2.fromScale(0.5, 0.6), Parent = strip })
			end
			for j, id in ids do
				local def = C.Config.ArtifactsById[id]
				local rar = C.Config.Rarity[def.rarity]
				local cell = UIKit.new("Frame", {
					BackgroundColor3 = rar.color, Size = UDim2.fromScale(0.82, 0.82), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = j, Parent = strip,
				})
				UIKit.corner(cell, 0.18)
				UIKit.stroke(cell, UIKit.Theme.outline, UIKit.px(2))
				local icon = UIKit.icon(id)
				if icon then
					UIKit.image({ Image = icon, Position = UDim2.fromScale(0.06, 0.06), Size = UDim2.fromScale(0.88, 0.88), Parent = cell })
				else
					label(C, { Text = def.emoji, Position = UDim2.fromScale(0.1, 0.1), Size = UDim2.fromScale(0.8, 0.8), Parent = cell })
				end
			end
		end
		local text, color = "Go", colors.blue
		if k == here then
			text, color = "You're here", colors.panel2
		elseif locked then
			text, color = "🔒", colors.panel2
		end
		local b = UIKit.button({ Text = text, BackgroundColor3 = color, Position = UDim2.fromScale(0.8, 0.16), Size = UDim2.fromScale(0.18, 0.68), Parent = f })
		b.Activated:Connect(function()
			if locked then
				C.toast("Prestige to build a new floor!")
				return
			end
			if k == here then
				return
			end
			local ok, msg = C.Remotes.Elevator:InvokeServer(plotIndex, k)
			Panels.close()
			if ok then
				UIKit.sound("whoosh", 1, 0.6)
			elseif msg then
				C.toast(msg, "error")
			end
		end)
	end
end

return Panels
