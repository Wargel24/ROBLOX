--[[
	BoxUI : roulette animée (le résultat est déjà tiré par le serveur), flash de rareté, carte d'objet.
]]
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BoxUI = {}

local function pickWeighted(weights)
	local total = 0
	for _, w in weights do
		total += w
	end
	local r = math.random() * total
	local last
	for k, w in weights do
		if w > 0 then
			last = k
			r -= w
			if r <= 0 then
				return k
			end
		end
	end
	return last
end

local function overlayFrame(C, z)
	return C.UIKit.new("TextButton", {
		Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(14, 16, 52),
		BackgroundTransparency = 0.25, ZIndex = z or 30, Parent = C.gui,
	})
end

function BoxUI.flash(C, parent, color)
	local f = C.UIKit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BackgroundTransparency = 0.15, ZIndex = 70, Parent = parent })
	TweenService:Create(f, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	game:GetService("Debris"):AddItem(f, 0.7)
end

-- Roulette d'environ 4 secondes (retour de l'auteur 2026-12-02 : plus longue, très rapide au début puis long
-- ralentissement) : beaucoup de cartes + courbe Quint Out, son qui monte, arrêt sur le résultat du serveur
function BoxUI.roulette(C, res)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Colors
	local box = Config.Boxes[res.box]
	local boxRar = Config.Rarity[box.rarity]
	local vp = C.gui.AbsoluteSize
	local overlay = overlayFrame(C, 30)

	UIKit.text({ Text = box.name .. " · World " .. tostring(res.region or 1), Outline = true, OutlinePx = 4, Max = 60, TextColor3 = boxRar.color, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.15), Size = UDim2.fromScale(0.7, 0.1), Parent = overlay })

	local winW = math.min(vp.X * 0.96, vp.Y * 1.9)
	local winH = vp.Y * (UIKit.compact() and 0.36 or 0.3)
	local window = UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromOffset(winW, winH),
		BackgroundColor3 = Color3.fromRGB(35, 40, 60), ClipsDescendants = true, Parent = overlay,
	})
	UIKit.corner(window, 0.1)
	UIKit.stroke(window, UIKit.Theme.outline, UIKit.px(5))

	local slot = winH * 0.8 -- largeur d'une carte (un peu plus haute que large)
	local slotH = winH * 0.86
	local gap = slot * 0.08
	local count = 72
	local winIndex = 66 -- 65 cartes à faire défiler en 4 s : la bande part presque floue
	local strip = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(count * (slot + gap), winH), Parent = window })

	local pool = Config.ArtifactsByRegion[res.region] or Config.ArtifactsByRegion[1]
	local winSlot
	for i = 1, count do
		local id
		if i == winIndex then
			id = res.id
		else
			local r = pickWeighted(Config.BoxWeights(res.box, res.region)) or "Common"
			local list = pool[r]
			if #list == 0 then
				list = pool.all
			end
			id = list[math.random(1, #list)]
		end
		local def = Config.ArtifactsById[id]
		local rar = Config.Rarity[def.rarity]
		-- Revenu par seconde affiché en phase 5 (argent par objet) ; d'ici là : la rareté
		local f = UIKit.itemCard({
			Color = rar.color, Title = def.name, Image = UIKit.icon(def.id), Icon = def.emoji, Subtitle = rar.name,
			Gold = def.rarity == "Legendary", -- (légendaire tout doré : il se repère quand la bande défile, 2026-12-03)
			Position = UDim2.fromOffset((i - 1) * (slot + gap), (winH - slotH) / 2), Size = UDim2.fromOffset(slot, slotH), Parent = strip,
		})
		if i == winIndex then
			winSlot = f
		end
	end

	local needle = UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromOffset(UIKit.px(7), winH * 1.12),
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 5, Parent = overlay,
	})
	UIKit.corner(needle, 1)
	UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(2.5), Parent = needle })
	local skipBtn = UIKit.button({
		Text = "Skip", BackgroundColor3 = UIKit.Role.go, Max = 44, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.48, winH * 0.62), Size = UDim2.fromOffset(math.max(140, winH * 0.75), math.max(48, winH * 0.3)), ZIndex = 6, Parent = overlay,
	})

	local step = slot + gap
	local targetX = -((winIndex - 1) * step + slot / 2) + winW / 2 + (math.random() - 0.5) * slot * 0.6
	local duration = 3.8 + Config.Rarity[res.rarity].rank * 0.1 -- 3,9 s (Common) à 4,2 s (Legendary)
	UIKit.sound("open")
	local tween = TweenService:Create(strip, TweenInfo.new(duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(targetX, 0) })
	tween:Play()
	local lastIdx = -1
	local lastTick = 0
	local t0 = os.clock()
	local conn = RunService.RenderStepped:Connect(function()
		local x = strip.Position.X.Offset
		local idx = math.floor((-x + winW / 2) / step)
		if idx ~= lastIdx then
			lastIdx = idx
			-- Au début les cartes passent plus vite que le son : un tic toutes les 45 ms au plus (crépitement), puis
			-- un tic par carte quand la bande ralentit
			local now = os.clock()
			if now - lastTick >= 0.045 then
				lastTick = now
				local progress = math.clamp((now - t0) / duration, 0, 1)
				UIKit.sound("tick", 1 + progress * 0.35, 0.4)
			end
		end
	end)
	local skipped = false
	local SKIP_END = 0.75 -- durée de la fin de roue rejouée après un Skip
	local skipEndAt = 0
	local function skip()
		-- « Skip » : on saute le défilement mais on garde la fin : la bande repart 3 cartes avant le trésor et ralentit
		-- jusqu'à l'aiguille, puis la révélation (retour de l'auteur 2026-12-03 : voir la barre arriver sur le trésor)
		if not skipped and tween.PlaybackState == Enum.PlaybackState.Playing and os.clock() - t0 > 0.4 then
			skipped = true
			tween:Cancel()
			skipBtn.Visible = false
			local startX = math.min(strip.Position.X.Offset, targetX + step * 3)
			strip.Position = UDim2.fromOffset(startX, 0)
			TweenService:Create(strip, TweenInfo.new(SKIP_END, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(targetX, 0) }):Play()
			skipEndAt = os.clock() + SKIP_END
		end
	end
	-- Manette : le bouton Skip est choisi d'office (A l'appuie)
	C.Gamepad.modal(overlay, nil, function()
		return skipBtn
	end)
	C.Gamepad.badge(skipBtn, Enum.KeyCode.ButtonA, { size = 0.6 })
	skipBtn.Activated:Connect(skip) -- (seul le bouton Skip saute : toucher l'écran ne fait rien, retour de l'auteur 2026-12-01)
	-- (on teste « skipped » et pas la position : UDim2.Offset est arrondi à l'entier, l'égalité avec targetX n'arrivait
	-- jamais et un Skip attendait la fin de la roue, vu en vidéo par l'auteur 2026-12-03)
	while if skipped then os.clock() < skipEndAt else os.clock() - t0 < duration do
		task.wait()
	end
	conn:Disconnect()

	local rar = Config.Rarity[res.rarity]
	BoxUI.flash(C, overlay, rar.color)
	if winSlot then
		UIKit.jump(winSlot)
	end
	UIKit.sound("reveal" .. rar.rank, 1, 0.8)
	-- Après un Skip, la carte du trésor arrive presque tout de suite (retour de l'auteur 2026-12-03 : 0,35 s était trop long)
	task.wait(skipped and 0.08 or 0.35)
	overlay:Destroy()
end

-- Fond « rayons » qui tourne lentement derrière la carte (faisceaux qui s'effacent vers l'extérieur)
local function rays(C, parent, center, radius, color)
	local UIKit = C.UIKit
	local holder = UIKit.new("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(center.X, center.Y),
		Size = UDim2.fromOffset(radius * 2, radius * 2), Parent = parent,
	})
	local tint = color:Lerp(Color3.new(1, 1, 1), 0.55)
	for i = 0, 7 do
		local beam = UIKit.new("Frame", {
			BorderSizePixel = 0, BackgroundColor3 = tint, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 0, 0, radius * 0.22), Rotation = i * 22.5, Parent = holder,
		})
		UIKit.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = beam,
		})
	end
	TweenService:Create(holder, TweenInfo.new(14, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 }):Play()
	return holder
end

-- Fond à la couleur de la rareté, plus clair au centre (même style que les cartes de la roue)
local function rarityFill(C, frame, color)
	C.UIKit.new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color),
			ColorSequenceKeypoint.new(0.5, color:Lerp(Color3.new(1, 1, 1), 0.28)),
			ColorSequenceKeypoint.new(1, color),
		}),
		Rotation = 90, Parent = frame,
	})
end

-- Carte de l'objet obtenu (retour de l'auteur, 2026-12-01) : juste la vignette de l'objet comme dans
-- la roue (nom, image, rareté, revenu par seconde) et, dessous, un encadré du niveau. Pas de bouton :
-- au bout de 2 secondes (2,6 pour un double), la carte s'envole (toucher l'écran ne la ferme pas)
-- vers sa case de la barre d'objets.
-- Renvoie "next" ou "close".
-- Carte verrouillée comme dans l'Index (fond blanc, contour de la rareté, image, tampon « ⛏️ TO DIG ») + cadenas :
-- elle tremble, le cadenas s'ouvre, le tampon tombe, puis elle se retourne sur la vraie carte (1re découverte).
local function lockedCard(C, overlay, def, rar, center, S)
	local UIKit = C.UIKit
	local locked = UIKit.new("Frame", {
		Name = "LockedCard", BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(center.X, center.Y), Size = UDim2.fromOffset(S, S * 0.96), ZIndex = 3, Parent = overlay,
	})
	UIKit.corner(locked, 0.1)
	UIKit.new("UIStroke", { Color = rar.color, Thickness = UIKit.px(6), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = locked })
	UIKit.image({ Image = UIKit.icon(def.id), Position = UDim2.fromScale(0.12, 0.08), Size = UDim2.fromScale(0.76, 0.62), ZIndex = 3, Parent = locked })
	UIKit.text({
		Text = def.name, Max = 40, TextWrapped = true, TextColor3 = rar.color:Lerp(Color3.new(0, 0, 0), 0.25),
		Position = UDim2.fromScale(0.05, 0.7), Size = UDim2.fromScale(0.9, 0.15), ZIndex = 3, Parent = locked,
	})
	UIKit.text({ Text = string.upper(rar.name), Max = 28, TextColor3 = rar.color, Position = UDim2.fromScale(0.05, 0.85), Size = UDim2.fromScale(0.9, 0.11), ZIndex = 3, Parent = locked })
	local stamp = UIKit.text({
		Text = "⛏️ TO DIG", Outline = true, OutlinePx = 3.5, Max = 44, BackgroundTransparency = 0, BackgroundColor3 = UIKit.Role.special,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.fromScale(0.78, 0.15), Rotation = -10, ZIndex = 5, Parent = locked,
	})
	UIKit.corner(stamp, 0.4)
	UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(3.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = stamp })
	local lock = UIKit.text({
		Text = "🔒", Max = 120, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromScale(0.36, 0.3), ZIndex = 6, Parent = locked,
	})
	return locked, stamp, lock
end

function BoxUI.showCard(C, res, sequence)
	local UIKit, Config = C.UIKit, C.Config
	local def = Config.ArtifactsById[res.id]
	local rar = Config.Rarity[def.rarity]
	local vp = C.gui.AbsoluteSize
	local overlay = overlayFrame(C, 32)
	local isNew = res.isNew == true
	if not isNew then
		BoxUI.flash(C, overlay, rar.color)
	end
	local outline = UIKit.Theme.outline

	local S = math.min(vp.Y * 0.5, vp.X * 0.8) -- côté de la carte
	local center = Vector2.new(vp.X / 2, vp.Y * 0.42)
	local beams = rays(C, overlay, center, S * 1.15, rar.color)
	if isNew then
		beams.Visible = false -- (les rayons arrivent quand la carte se déverrouille)
	else
		UIKit.popIn(beams, 0.3)
	end

	local card = UIKit.new("Frame", {
		Name = "ItemCard", BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(center.X, center.Y), Size = UDim2.fromOffset(S, S * 0.96), ZIndex = 2, Visible = not isNew, Parent = overlay,
	})
	UIKit.corner(card, 0.1)
	local gold = def.rarity == "Legendary" -- (même carte toute dorée que dans la roue)
	UIKit.rarityFill(card, rar.color, true, gold) -- (carte sombre + barre de la rareté, choix de l'auteur 2026-12-03)
	UIKit.new("UIStroke", { Color = UIKit.CardStroke, Thickness = UIKit.px(6), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
	if not isNew then
		UIKit.popIn(card, 0.4)
	end

	local img = UIKit.image({ Image = UIKit.icon(def.id), Position = UDim2.fromScale(0.07, 0.15), Size = UDim2.fromScale(0.86, 0.68), ZIndex = 2, Parent = card })
	TweenService:Create(img, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 5 }):Play()
	UIKit.text({
		Text = def.name, Outline = true, OutlinePx = 3.5, Max = 46, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true, Position = UDim2.fromScale(0.07, 0.05), Size = UDim2.fromScale(0.8, 0.26), ZIndex = 3, Parent = card,
	})
	-- Rareté en bas à gauche, revenu en bas à droite
	UIKit.text({
		Text = string.upper(rar.name), Outline = true, OutlinePx = 3, Max = 30, TextColor3 = gold and UIKit.GoldLight or rar.color, TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromScale(0.07, 0.775), Size = UDim2.fromScale(0.42, 0.13), ZIndex = 3, Parent = card,
	})
	local money = "$" .. Config.Format(res.income or 0) .. "/s"
	UIKit.text({
		Text = money, Outline = true, OutlinePx = 3.5, Max = 50, TextColor3 = UIKit.Theme.money, TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromScale(0.45, 0.74), Size = UDim2.fromScale(0.49, 0.18), ZIndex = 3, Parent = card,
	})

	-- Pastille « NEW! », « LEVEL UP! »… penchée sur le coin de la carte (rien pour un simple double)
	-- (doublon d'un objet au max, res.extra : « DUPLICATE! », il va dans la barre pour être vendu au stand Sell,
	-- décision de l'auteur 2026-12-03 : un seul exemplaire par trésor au musée)
	local tag = res.isNew and "NEW!" or res.back and "BACK!" or res.extra and "DUPLICATE!" or res.maxed and "MAX!" or res.levelUp and "LEVEL UP!" or nil
	local sticker
	if tag then
		sticker = UIKit.text({
			Text = tag, Outline = true, OutlinePx = 3, Max = 30, BackgroundTransparency = 0, BackgroundColor3 = UIKit.Role.special,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.92, 0.04), Size = UDim2.fromScale(#tag > 5 and 0.46 or 0.3, 0.13),
			Rotation = 12, ZIndex = 4, Parent = card,
		})
		UIKit.corner(sticker, 0.4)
		UIKit.new("UIStroke", { Color = outline, Thickness = UIKit.px(3.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = sticker })
		UIKit.new("UIPadding", { PaddingTop = UDim.new(0.12, 0), PaddingBottom = UDim.new(0.12, 0), PaddingLeft = UDim.new(0.06, 0), PaddingRight = UDim.new(0.06, 0), Parent = sticker })
		if not isNew then
			UIKit.popIn(sticker, 0.2)
		end
	end

	-- Encadré du niveau, de la même couleur, sous la carte : « Lv 1 » + « 0/3 before Lv 2 ». Seulement à partir
	-- du 2e exemplaire (retour de l'auteur 2026-12-01) : il arrive en rebondissant pour montrer qu'on peut monter de niveau.
	local levelBox
	if not isNew then
		local have, need = Config.LevelProgress(res.level, res.copies, res.maxLevel)
		if res.extra then
			have, need = nil, nil -- (doublon à vendre, niveau 1 : pas de montée de niveau à montrer)
		end
		local boxY = center.Y + S * 0.48 + UIKit.px(14)
		levelBox = UIKit.new("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(center.X, boxY), Size = UDim2.fromOffset(S * 0.82, S * 0.2), ZIndex = 4, Parent = overlay,
		})
		UIKit.corner(levelBox, 0.3)
		UIKit.rarityFill(levelBox, rar.color, false, gold)
		UIKit.new("UIStroke", { Color = UIKit.CardStroke, Thickness = UIKit.px(4.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = levelBox })
		-- « Slam » (retour de l'auteur 2026-12-01) : elle tombe de très grand sur l'écran, s'écrase, puis rebondit
		levelBox.Position = UDim2.fromOffset(center.X, boxY)
		levelBox.Visible = false
		local sc = UIKit.getScale(levelBox)
		task.delay(0.35, function()
			if not levelBox.Parent then
				return
			end
			levelBox.Visible = true
			levelBox.Rotation = -6
			sc.Scale = 2.6
			local slam = TweenService:Create(sc, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.9 })
			TweenService:Create(levelBox, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Rotation = 0 }):Play()
			slam:Play()
			slam.Completed:Wait()
			if not levelBox.Parent then
				return
			end
			UIKit.sound("slam", 0.9, 0.7)
			UIKit.burst(overlay, levelBox, rar.color, 12)
			-- la carte encaisse le choc
			TweenService:Create(card, TweenInfo.new(0.06, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 1, true), { Position = UDim2.fromOffset(center.X, center.Y - UIKit.px(10)) }):Play()
			TweenService:Create(sc, TweenInfo.new(0.7, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end)
		-- Les niveaux ressortent (retour de l'auteur 2026-12-01) : « Lv 1 » jaune dans une pastille foncée, « Lv 2 » jaune
		local gold = Color3.fromRGB(255, 225, 60)
		local chip = UIKit.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(30, 20, 12), BackgroundTransparency = 0.1,
			Position = UDim2.fromScale(0.035, 0.12), Size = UDim2.fromScale(0.3, 0.76), ZIndex = 3, Parent = levelBox,
		})
		UIKit.corner(chip, 0.35)
		UIKit.new("UIStroke", { Color = gold, Thickness = UIKit.px(2.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = chip })
		UIKit.text({
			Text = "Lv " .. tostring(res.level or 1), Outline = true, OutlinePx = 3, Max = 44, TextColor3 = gold,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.8), ZIndex = 4, Parent = chip,
		})
		UIKit.text({
			Text = need and ('%d/%d before <font color="#FFE13C">Lv %d</font>'):format(have, need, res.level + 1)
				or res.extra and 'Go sell it at the <font color="#FFE13C">shop</font>!' or '<font color="#FFE13C">MAX LEVEL</font>',
			RichText = true, Outline = true, OutlinePx = 3, Max = 30, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromScale(0.38, 0.2), Size = UDim2.fromScale(0.58, 0.6), ZIndex = 3, Parent = levelBox,
		})
	end

	-- 1re découverte : encadré violet « 🔬 +1 Research » à droite de la carte (dessous si l'écran est trop étroit),
	-- pour montrer que ce sont les nouveaux trésors qui donnent la recherche (retour de l'auteur 2026-12-01)
	local researchBox
	if isNew and res.research then
		local side = S * 0.42
		local gap = UIKit.px(16)
		local roomRight = center.X + S / 2 + gap + side <= vp.X - UIKit.px(8)
		local purple = Color3.fromRGB(140, 80, 230)
		researchBox = UIKit.new("Frame", {
			Name = "ResearchBox", BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 2, Visible = false, Parent = overlay,
			AnchorPoint = roomRight and Vector2.new(0, 0.5) or Vector2.new(0.5, 0),
			Position = roomRight and UDim2.fromOffset(center.X + S / 2 + gap, center.Y) or UDim2.fromOffset(center.X, center.Y + S * 0.48 + UIKit.px(14)),
			Size = roomRight and UDim2.fromOffset(side, side) or UDim2.fromOffset(S * 0.82, S * 0.2),
		})
		UIKit.corner(researchBox, roomRight and 0.14 or 0.3)
		rarityFill(C, researchBox, purple)
		UIKit.new("UIStroke", { Color = outline, Thickness = UIKit.px(4.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = researchBox })
		local iconImg = Config.Icons and Config.Icons.ui_potion -- (potion 🧪 du HUD, 2026-12-03)
		local iconPos, iconSize = UDim2.fromScale(0.2, 0.06), UDim2.fromScale(0.6, 0.56)
		local textPos, textSize = UDim2.fromScale(0.05, 0.64), UDim2.fromScale(0.9, 0.3)
		if not roomRight then
			iconPos, iconSize = UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.25, 0.8)
			textPos, textSize = UDim2.fromScale(0.3, 0.15), UDim2.fromScale(0.65, 0.7)
		end
		if iconImg and iconImg ~= "" then
			UIKit.image({ Image = iconImg, Position = iconPos, Size = iconSize, ZIndex = 3, Parent = researchBox })
		else
			UIKit.text({ Text = "🔬", Max = 80, Position = iconPos, Size = iconSize, ZIndex = 3, Parent = researchBox })
		end
		UIKit.text({
			Text = ("+%d Research"):format(res.research), Outline = true, OutlinePx = 3, Max = 32,
			Position = textPos, Size = textSize, ZIndex = 3, Parent = researchBox,
		})
	end

	-- 1re découverte : la carte « TO DIG » de l'Index tremble, le cadenas s'ouvre, le tampon tombe, la carte se
	-- retourne sur le trésor (retour de l'auteur 2026-12-01).
	if isNew then
		local locked, stamp, lock = lockedCard(C, overlay, def, rar, center, S)
		UIKit.popIn(locked, 0.5)
		UIKit.sound("open", 0.9, 0.6)
		local skipped = false -- (plus de saut au toucher : seul le bouton Skip de la roue saute, retour de l'auteur 2026-12-01)
		local function pause(t)
			local t1 = os.clock()
			while not skipped and os.clock() - t1 < t do
				task.wait()
			end
			return not skipped
		end
		if pause(0.45) then
			for i = 1, 4 do -- tremble de plus en plus fort
				local a = (i % 2 == 0 and -1 or 1) * (3 + i * 1.5)
				TweenService:Create(locked, TweenInfo.new(0.07, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true), { Rotation = a }):Play()
				UIKit.jump(lock)
				UIKit.sound("tick", 0.95 + i * 0.07, 0.5)
				if not pause(0.16) then
					break
				end
			end
		end
		locked.Rotation = 0
		if not skipped then
			-- Le cadenas s'ouvre et s'envole, le tampon tombe
			lock.Text = "🔓"
			UIKit.sound("unlock", 1, 0.7)
			UIKit.burst(overlay, lock, Color3.fromRGB(255, 220, 60), 10)
			local out = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(lock, out, { Position = UDim2.fromScale(0.5, -0.15), Rotation = 25, TextTransparency = 1 }):Play()
			TweenService:Create(stamp, out, { Position = UDim2.fromScale(0.62, 1.15), Rotation = 50 }):Play()
			TweenService:Create(UIKit.getScale(stamp), out, { Scale = 0.3 }):Play()
			pause(0.35)
		end
		-- Retournement : la carte blanche se referme, la vraie carte s'ouvre
		local full = UDim2.fromOffset(S, S * 0.96)
		if not skipped then
			local close = TweenService:Create(locked, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromOffset(0, S * 0.96) })
			close:Play()
			close.Completed:Wait()
		end
		locked:Destroy()
		card.Visible = true
		card.Size = UDim2.fromOffset(0, S * 0.96)
		TweenService:Create(card, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = full }):Play()
		BoxUI.flash(C, overlay, rar.color)
		beams.Visible = true
		UIKit.popIn(beams, 0.3)
		UIKit.burst(overlay, card, rar.color, 14)
		UIKit.sound("reveal" .. rar.rank, 1, 0.8)
		if sticker then
			UIKit.popIn(sticker, 0.2)
		end
		if researchBox then
			task.delay(0.25, function()
				if researchBox.Parent then
					researchBox.Visible = true
					UIKit.popIn(researchBox, 0.3)
					UIKit.sound("ui")
				end
			end)
		end
	end

	-- Bonus en texte qui monte (point de recherche d'une montée de niveau, pity)
	local extras = {}
	if res.research and not researchBox then
		table.insert(extras, ("+%d 🔬"):format(res.research))
	end
	if res.pity then
		table.insert(extras, "🎯 Pity Epic!")
	end
	if #extras > 0 then
		task.delay(0.35, function()
			if overlay.Parent then
				UIKit.floatText(overlay, table.concat(extras, "   "), UIKit.Light.good, UDim2.fromScale(0.5, (center.Y + S * 0.48 + S * 0.32 + UIKit.px(30)) / vp.Y))
			end
		end)
	end

	-- Départ
	local t0 = os.clock()
	-- (pas de fermeture au toucher : la carte part d'elle-même ; nouveau ou double, même durée : celle d'un
	-- nouveau, retour de l'auteur 2026-12-02 ; avant, un double restait 2,1 s)
	local SHOW_TIME = 1.5
	while os.clock() - t0 < SHOW_TIME do
		task.wait()
	end

	-- La carte file vers sa case de la barre d'objets ; le reste s'efface
	C.hud.Visible = true
	local target = C.Build and C.Build.slotFor("i:" .. res.id)
	local fade = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(overlay, fade, { BackgroundTransparency = 1 }):Play()
	beams:Destroy()
	if levelBox then
		levelBox:Destroy()
	end
	if researchBox then
		researchBox:Destroy()
	end
	if target and target.AbsoluteSize.X > 0 then
		local dest = target.AbsolutePosition + target.AbsoluteSize / 2 - overlay.AbsolutePosition
		local side = math.min(target.AbsoluteSize.X, target.AbsoluteSize.Y)
		local fly = TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
			Position = UDim2.fromOffset(dest.X, dest.Y), Size = UDim2.fromOffset(side, side), Rotation = -8,
		})
		fly:Play()
		fly.Completed:Wait()
		UIKit.jump(target)
		UIKit.burst(C.gui, target, rar.color, 8)
		UIKit.sound("ui")
	else
		local sc = UIKit.getScale(card)
		TweenService:Create(sc, fade, { Scale = 0 }):Play()
		task.wait(0.3)
	end
	overlay:Destroy()
	return (sequence and (res.remaining or 0) > 0) and "next" or "close"
end


return BoxUI
