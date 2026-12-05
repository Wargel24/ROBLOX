--[[
	DigUI : le mini-jeu de fouille en 2D (grille, chrono, coups de pelle, box qui sortent du sol).
	Le client ne connaît pas l'emplacement des box : il reçoit seulement le résultat de chaque coup.
	Fouille « par éclats » : chaque coup casse un morceau de la couche visible là où l'on tape, on voit la
	couche d'en dessous par le trou ; sous la dernière couche, la caisse se voit à travers les trous.
]]
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

-- La fenêtre de chat Roblox cache le haut de l'écran sur PC : on la masque pendant le mini-jeu
local function setChatVisible(visible)
	pcall(function()
		local cw = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		if cw then
			cw.Enabled = visible
		end
	end)
end

local DigUI = {}

-- Filet de sécurité : rappelé par le client après chaque fouille, même en cas d'erreur
function DigUI.restoreChat()
	setChatVisible(true)
	UserInputService.MouseIconEnabled = true
end

function DigUI.run(C, info)
	local UIKit, Config, Remotes = C.UIKit, C.Config, C.Remotes
	local colors = UIKit.Colors
	local region = Config.Regions[info.region]
	local gw, gh, shape = info.w, info.h, info.shape
	local vp = C.gui.AbsoluteSize

	local function layerColor(depth)
		return region.layerColors[math.min(depth + 1, #region.layerColors)]
	end

	local overlay = UIKit.new("Frame", {
		Name = "Dig", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(18, 22, 62),
		BackgroundTransparency = 0.06, ZIndex = 10, Parent = C.gui,
	})
	setChatVisible(false)

	-- Fond : le sol du monde (Config.Textures.digBg), un voile sombre léger pour que la grille ressorte
	local bgImage = Config.Textures.digBg and Config.Textures.digBg[region.id]
	if bgImage then
		overlay.BackgroundTransparency = 0
		UIKit.new("ImageLabel", {
			Name = "Ground", Image = bgImage, ScaleType = Enum.ScaleType.Crop, Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1, ZIndex = 0, Parent = overlay,
		})
		UIKit.new("Frame", {
			Name = "Shade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.8, ZIndex = 0, Parent = overlay,
		})
	end

	if info.tutorial then
		-- Montrer plutôt qu'écrire : « ⛏️ ✨ ➡️ coffre » (taper ce qui brille, un coffre est dessous)
		local row = UIKit.new("Frame", {
			Name = "Picto", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.015),
			Size = UDim2.fromScale(1, 0.1), Parent = overlay,
		})
		UIKit.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row,
		})
		for i, e in { "⛏️", "✨", "➡️" } do
			UIKit.label({ Text = e, Size = UDim2.fromScale(0.85, 0.85), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = i, Parent = row })
		end
		UIKit.image({ Image = UIKit.icon("hud_box") or "", Size = UDim2.fromScale(1.1, 1.1), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = 4, Parent = row })
	else
		UIKit.text({
			Text = region.emoji .. " " .. region.name .. "  ·  " .. region.soil,
			Outline = true, OutlinePx = 3.5, Max = 44, TextColor3 = Color3.fromRGB(0, 240, 255),
			AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.02), Size = UDim2.fromScale(0.62, 0.065), Parent = overlay,
		})
	end

	-- Chrono
	local timerBack = UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.095), Size = UDim2.fromScale(0.8, 0.035),
		SizeConstraint = Enum.SizeConstraint.RelativeYY, BackgroundColor3 = colors.dark, Visible = info.duration ~= nil, Parent = overlay,
	})
	UIKit.corner(timerBack, 0.5)
	local timerFill = UIKit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = colors.green, Parent = timerBack })
	UIKit.corner(timerFill, 0.5)
	UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = timerBack })
	local timerText = UIKit.text({ Text = "", Outline = true, Max = 26, Size = UDim2.fromScale(1, 1), Parent = timerBack })

	-- Caisses sorties / caisses enterrées dans cette fouille : « 0/3 » (demande de l'auteur 2026-12-02 : avant, un
	-- coffre suivi du nombre trouvé, sans dire combien il y en avait)
	local foundCount = 0
	local totalCrates = tonumber(info.crates)
	local function foundText()
		local t = totalCrates and ("%d/%d"):format(foundCount, totalCrates) or tostring(foundCount)
		if info.workers and info.workers > 0 then
			t ..= "   ·   👷 ×" .. info.workers
		end
		return t
	end
	local foundLabel = UIKit.text({
		Text = foundText(), Outline = true, Max = 34, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.14), Size = UDim2.fromScale(0.3, 0.05),
		TextColor3 = UIKit.Role.special, Visible = not info.tutorial, Parent = overlay,
	})

	-- Zone : la forme du monde (pas forcément carrée), en blocs carrés aussi grands que la place le permet
	-- (téléphone en paysage : la hauteur limite, d'où 6 rangées au plus dans Config.Regions). Chaque bloc
	-- est coupé en G × G grains : un coup casse un éclat de la couche visible (dessin de l'auteur 2026-12-01).
	local G = info.grains or 4
	local W, H = gw * G, gh * G
	local step = math.floor(math.min(vp.Y * 0.72 / gh, vp.X * 0.92 / gw))
	local pad = math.max(3, math.floor(step * 0.07))
	local grid = UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.585), Size = UDim2.fromOffset(step * gw, step * gh),
		BackgroundTransparency = 1, Parent = overlay,
	})
	local function isBlock(x, y)
		local row = shape[y]
		return row ~= nil and string.sub(row, x, x) == "#"
	end
	-- Bord du grain k (0..W) en pixels : les grains se touchent sans trou ni chevauchement
	local function gp(k)
		return math.floor(k * step / G + 0.5)
	end
	-- Rectangle (en pixels, dans `grid`) des blocs d'une liste
	local function blockRect(list)
		local x0, y0, x1, y1 = math.huge, math.huge, 0, 0
		for _, bi in list do
			local x, y = (bi - 1) % gw + 1, (bi - 1) // gw + 1
			x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
		end
		return UDim2.fromOffset((x0 - 1) * step, (y0 - 1) * step), UDim2.fromOffset((x1 - x0 + 1) * step, (y1 - y0 + 1) * step)
	end

	local finishBtn = UIKit.button({
		Text = "Finish", BackgroundColor3 = UIKit.Role.go, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.98, 0.03), Size = UDim2.fromScale(0.26, 0.075), SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Visible = not info.tutorial, Parent = overlay,
	})

	local ended = false

	-- Pioche (Config.Dig.cursorEmoji) : avec une souris, elle remplace le curseur au-dessus de l'écran de
	-- fouille ; au doigt, elle apparaît là où l'on tape, donne son coup puis s'efface
	local mouse = UserInputService.MouseEnabled and not UserInputService.TouchEnabled
	local shovelSize = math.max(40, math.floor(step * 0.85))
	local function newShovel()
		return UIKit.new("TextLabel", {
			Name = "Shovel", Text = Config.Dig.cursorEmoji, TextScaled = true, BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.25, 0.85), Size = UDim2.fromOffset(shovelSize, shovelSize),
			Rotation = -20, ZIndex = 20, Active = false, Interactable = false, Parent = overlay,
		})
	end
	local cursor
	if mouse then
		cursor = newShovel()
		UserInputService.MouseIconEnabled = false
	end
	local function swing(sh)
		sh.Rotation = -55
		TweenService:Create(sh, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Rotation = 15 }):Play()
		task.delay(0.12, function()
			if sh.Parent then
				TweenService:Create(sh, TweenInfo.new(0.1), { Rotation = -20 }):Play()
			end
		end)
	end

	-- Socle sombre sous chaque bloc (un peu plus grand) : ensemble, ils dessinent le contour de la forme ;
	-- c'est aussi le fond qu'on voit quand toutes les couches d'un endroit sont cassées
	for y = 1, gh do
		for x = 1, gw do
			if isBlock(x, y) then
				local base = UIKit.new("Frame", {
					Position = UDim2.fromOffset((x - 1) * step - pad / 2, (y - 1) * step - pad / 2),
					Size = UDim2.fromOffset(step + pad, step + pad), BackgroundColor3 = region.hole, ZIndex = 1, Parent = grid,
				})
				UIKit.corner(base, 0.16)
				-- Carré plein sans coins arrondis : bouche les petits trous là où 4 socles se touchent
				UIKit.new("Frame", {
					BorderSizePixel = 0, Position = UDim2.fromOffset((x - 1) * step, (y - 1) * step),
					Size = UDim2.fromOffset(step, step), BackgroundColor3 = region.hole, ZIndex = 1, Parent = grid,
				})
			end
		end
	end

	-- Couches : un cadre par grain, à la couleur de sa couche visible ; transparent quand il est ouvert.
	-- cr[g] = couches cassées (copie de l'état du serveur, qui applique la même règle), open[g] = ouvert.
	local layer = UIKit.new("Frame", { Name = "Layers", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3, Parent = grid })
	local grains, cr, open = {}, {}, {}
	for by = 1, gh do
		for bx = 1, gw do
			if isBlock(bx, by) then
				for dy = 1, G do
					for dx = 1, G do
						local gx, gy = (bx - 1) * G + dx, (by - 1) * G + dy
						local g = (gy - 1) * W + gx
						grains[g] = UIKit.new("Frame", {
							BorderSizePixel = 0, BackgroundColor3 = layerColor(0),
							Position = UDim2.fromOffset(gp(gx - 1), gp(gy - 1)),
							Size = UDim2.fromOffset(gp(gx) - gp(gx - 1), gp(gy) - gp(gy - 1)), Parent = layer,
						})
						cr[g] = 0
					end
				end
			end
		end
	end

	-- OUVRIERS (demande de l'auteur 2026-12-02 : « un ouvrier qui apparaît et se déplace pour creuser ») : un petit
	-- ouvrier par ouvrier possédé (info.workers : achetés au monde 3 + VIP Worker). Il arrive par le bas de la zone
	-- (petit saut + poussière), puis à chaque coup d'ouvrier du serveur (DigUpdate `w`) l'ouvrier suivant (à tour de
	-- rôle) marche jusqu'à l'éclat que le serveur vient de casser et donne son coup de pioche. Purement visuel : le
	-- serveur décide des coups ; on ne voit que ce qu'il a déjà cassé (rien ne trahit les caisses). Petits, posés au
	-- coin de l'éclat, ils laissent les touches passer (Interactable = false).
	local workers, nextWorker = {}, 1
	do
		local n = math.clamp(tonumber(info.workers) or 0, 0, 6)
		local wsize = math.max(26, math.floor(step * 0.62))
		for k = 1, n do
			local holder = UIKit.new("Frame", {
				Name = "Worker" .. k, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), ZIndex = 7,
				Size = UDim2.fromOffset(wsize, wsize), Position = UDim2.fromOffset(step * gw * k / (n + 1), step * gh + wsize),
				Active = false, Interactable = false, Parent = grid,
			})
			local body = UIKit.new("TextLabel", {
				Name = "Body", Text = "👷", TextScaled = true, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
				ZIndex = 7, Active = false, Interactable = false, Parent = holder,
			})
			local pick = UIKit.new("TextLabel", {
				Name = "Pick", Text = "⛏️", TextScaled = true, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.2, 0.9),
				Position = UDim2.fromScale(0.75, 0.55), Size = UDim2.fromScale(0.6, 0.6), Rotation = -20, ZIndex = 8,
				Active = false, Interactable = false, Parent = holder,
			})
			table.insert(workers, { holder = holder, body = body, pick = pick, busy = false })
			-- Arrivée : il monte dans la zone en sautillant, l'un après l'autre
			task.delay(0.3 + k * 0.25, function()
				if not holder.Parent then
					return
				end
				local spot = UDim2.fromOffset(step * gw * k / (n + 1), step * gh - 2)
				TweenService:Create(holder, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = spot }):Play()
				UIKit.burst(grid, holder, Color3.fromRGB(210, 180, 130), 6)
			end)
		end
	end
	local function workerHit(u)
		local w = workers[nextWorker]
		if not w then
			return
		end
		nextWorker = nextWorker % #workers + 1
		-- coin bas-gauche de l'éclat (en pixels de la grille) : il ne cache pas l'endroit cassé
		local tx = gp(u.x0 - 1)
		local ty = gp(u.y1)
		local from = w.holder.Position
		local dist = math.abs(from.X.Offset - tx) + math.abs(from.Y.Offset - ty)
		local walk = math.clamp(dist / (step * 6), 0.12, 0.35)
		w.body.Rotation = tx < from.X.Offset and -8 or 8 -- penché dans le sens de la marche
		TweenService:Create(w.holder, TweenInfo.new(walk, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Position = UDim2.fromOffset(tx, ty) }):Play()
		task.delay(walk, function()
			if not w.holder.Parent then
				return
			end
			w.body.Rotation = 0
			w.pick.Rotation = -70
			TweenService:Create(w.pick, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Rotation = 25 }):Play()
			task.delay(0.14, function()
				if w.pick.Parent then
					TweenService:Create(w.pick, TweenInfo.new(0.1), { Rotation = -20 }):Play()
				end
			end)
		end)
	end

	-- Caisse découverte : l'icône 3D de la caisse à la couleur de sa rareté (Config.Icons.box_<type>), avec
	-- l'emoji du monde où l'on creuse en coin (retour de l'auteur 2026-12-01 : plus d'emoji 📦)
	local function crateImage(kind, parent, transparency)
		local img = UIKit.new("ImageLabel", {
			Name = "Crate", BackgroundTransparency = 1, Image = Config.Icons["box_" .. kind] or "", ScaleType = Enum.ScaleType.Fit,
			ImageTransparency = transparency or 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.92, 0.92), ZIndex = 4, Parent = parent,
		})
		UIKit.label({ Text = region.emoji, TextTransparency = transparency or 0, AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromScale(0.36, 0.36), ZIndex = 5, Parent = img })
		return img
	end

	-- Au-dessus des couches : indices et bloc qui brille (repérés par le 1er bloc de la caisse)
	local marks = {}
	local function mark(list, color, thickness, text)
		local pos, size = blockRect(list)
		local f = UIKit.new("Frame", { Position = pos, Size = size, BackgroundTransparency = 1, ZIndex = 4, Parent = grid })
		UIKit.corner(f, 0.12)
		local st = UIKit.stroke(f, color, thickness)
		local l = UIKit.label({ Text = text, Size = UDim2.fromScale(0.6, 0.6), Position = UDim2.fromScale(0.2, 0.2), ZIndex = 4, Parent = f })
		marks[list[1]] = f
		return f, st, l
	end
	-- Treasure Sense : lueur qui bat au-dessus des blocs d'une caisse proche (il ne reste qu'une couche) ;
	-- couleur de la rareté au niveau III (kind), sinon doré pâle. Effacée quand la caisse sort.
	local senses = {}
	local function senseGlow(sn)
		local color = Color3.fromRGB(255, 236, 170) -- (toujours la même couleur : la rareté reste une surprise)
		local pos, size = blockRect(sn.cells)
		local f = UIKit.new("Frame", { Name = "Sense", Position = pos, Size = size, BackgroundColor3 = color, BackgroundTransparency = 0.8, ZIndex = 4, Parent = grid })
		UIKit.corner(f, 0.12)
		local st = UIKit.stroke(f, color, UIKit.px(3))
		UIKit.label({
			Text = "✨", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(math.floor(step * 0.5), math.floor(step * 0.5)), ZIndex = 4, Parent = f,
		})
		local pulse = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
		TweenService:Create(f, pulse, { BackgroundTransparency = 0.5 }):Play()
		TweenService:Create(st, pulse, { Transparency = 0.6 }):Play()
		UIKit.popIn(f, 0.3)
		UIKit.sound("tick", 1.3, 0.35)
		for _, bi in sn.cells do
			senses[bi] = f
		end
	end
	if info.glow then
		local _, st = mark({ info.glow }, Color3.fromRGB(255, 240, 90), 4, "✨")
		TweenService:Create(st, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.7 }):Play()
	end

	-- Caisses aperçues : dessinées SOUS les couches, on les voit par les trous (sombres tant qu'elles
	-- ne sont pas sorties)
	local under = {}
	local function showUnder(kind, list)
		if under[list[1]] then
			return under[list[1]]
		end
		local pos, size = blockRect(list)
		local rc = Config.Rarity[Config.Boxes[kind].rarity].color
		local f = UIKit.new("Frame", { Position = pos, Size = size, BackgroundColor3 = rc:Lerp(Color3.new(0, 0, 0), 0.45), ZIndex = 2, Parent = grid })
		UIKit.corner(f, 0.12)
		local img = crateImage(kind, f, 0.3)
		img.SizeConstraint = size.X.Offset > size.Y.Offset and Enum.SizeConstraint.RelativeYY or Enum.SizeConstraint.RelativeXX
		img.Size = UDim2.fromScale(0.92, 0.92)
		under[list[1]] = f
		return f
	end

	-- Point de l'écran d'où partent les éclats (cadre invisible déplacé sous le coup)
	local spot = UIKit.new("Frame", { Size = UDim2.fromOffset(2, 2), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Parent = grid })

	-- Toute la zone attrape les coups ; on retrouve le grain sous le doigt
	local catcher = UIKit.new("TextButton", {
		Name = "Catcher", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 8, Parent = grid,
	})
	catcher.Selectable = false
	-- Un coup en (x, y) écran ; padShovel = pioche de la manette (elle reste, comme celle de la souris)
	local function strike(x, y, padShovel)
		if ended then
			return
		end
		local lx, ly = x - grid.AbsolutePosition.X, y - grid.AbsolutePosition.Y
		local gx, gy = math.floor(lx * G / step) + 1, math.floor(ly * G / step) + 1
		if gx < 1 or gy < 1 or gx > W or gy > H then
			return
		end
		local g = (gy - 1) * W + gx
		if not grains[g] then
			return -- vide de la forme
		end
		Remotes.DigHit:FireServer(info.id, g)
		UIKit.sound("dig", 1, 0.55)
		spot.Position = UDim2.fromOffset(lx, ly)
		UIKit.burst(grid, spot, open[g] and region.hole or layerColor(cr[g]), 5)
		if padShovel then
			swing(padShovel)
		elseif cursor then
			swing(cursor)
		else
			local sh = newShovel()
			sh.Position = UDim2.fromOffset(x - overlay.AbsolutePosition.X, y - overlay.AbsolutePosition.Y)
			swing(sh)
			TweenService:Create(sh, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.2), { TextTransparency = 1 }):Play()
			task.delay(0.5, function()
				sh:Destroy()
			end)
		end
	end
	catcher.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			strike(input.Position.X, input.Position.Y)
		end
	end)

	-- MANETTE : une pioche au milieu de la zone, stick gauche (ou croix) pour la déplacer, A ou RT pour frapper,
	-- Y = Finish. Les touches sont gardées pendant la fouille (le personnage ne bouge pas, pas de saut).
	local Gamepad = C.Gamepad
	local padShovel, padStick, padPos = nil, Vector2.zero, nil
	local function padStart()
		if padShovel or not Gamepad.active() then
			return
		end
		GuiService.SelectedObject = nil
		padShovel = newShovel()
		padPos = padPos or grid.AbsolutePosition + grid.AbsoluteSize / 2
	end
	padStart()
	local padConn = Gamepad.Changed:Connect(function(on)
		if on then
			padStart()
		elseif padShovel then
			padShovel:Destroy()
			padShovel = nil
		end
	end)
	C.padDig = true
	local cellPx = step / G
	Gamepad.bind("PadDig", {
		Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonB, Enum.KeyCode.Thumbstick1,
		Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight,
	}, function(key)
		padStart()
		if not padPos then
			return true
		end
		if key == Enum.KeyCode.ButtonA or key == Enum.KeyCode.ButtonR2 then
			strike(padPos.X, padPos.Y, padShovel)
		elseif key == Enum.KeyCode.ButtonY then
			if finishBtn.Visible then
				Remotes.EndDig:FireServer(info.id)
			end
		elseif key == Enum.KeyCode.DPadUp then
			padPos -= Vector2.new(0, cellPx * 2)
		elseif key == Enum.KeyCode.DPadDown then
			padPos += Vector2.new(0, cellPx * 2)
		elseif key == Enum.KeyCode.DPadLeft then
			padPos -= Vector2.new(cellPx * 2, 0)
		elseif key == Enum.KeyCode.DPadRight then
			padPos += Vector2.new(cellPx * 2, 0)
		end
		return true
	end, Enum.ContextActionPriority.High.Value + 50, true)
	local stickConn = UserInputService.InputChanged:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			local v = Vector2.new(input.Position.X, -input.Position.Y)
			padStick = v.Magnitude > 0.18 and v or Vector2.zero
		end
	end)
	Gamepad.badge(finishBtn, Enum.KeyCode.ButtonY, { size = 0.7 })

	-- Éclat qui saute et tombe : un morceau de la couche cassée, à la place des grains enlevés
	local function flyChunk(x0, y0, x1, y1, color)
		local f = UIKit.new("Frame", {
			BorderSizePixel = 0, BackgroundColor3 = color, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset((gp(x0 - 1) + gp(x1)) / 2, (gp(y0 - 1) + gp(y1)) / 2),
			Size = UDim2.fromOffset(gp(x1) - gp(x0 - 1), gp(y1) - gp(y0 - 1)), ZIndex = 7, Parent = grid,
		})
		UIKit.new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.5, Thickness = UIKit.px(2), Parent = f })
		local p = f.Position
		TweenService:Create(f, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = p + UDim2.fromOffset(math.random(-20, 20), step * 0.7), Rotation = math.random(-35, 35),
			Size = UDim2.fromOffset(f.Size.X.Offset * 0.6, f.Size.Y.Offset * 0.6), BackgroundTransparency = 1,
		}):Play()
		task.delay(0.42, function()
			f:Destroy()
		end)
	end

	local updConn = Remotes.DigUpdate.OnClientEvent:Connect(function(id, u)
		if id ~= info.id then
			return
		end
		-- Même règle que le serveur : les grains de l'éclat qui en étaient à la couche `l` en perdent une
		local bx0, by0, bx1, by1
		for gy = u.y0, u.y1 do
			for gx = u.x0, u.x1 do
				local g = (gy - 1) * W + gx
				if grains[g] and not open[g] and (u.k or cr[g] == u.l) then
					cr[g] += 1
					grains[g].BackgroundColor3 = layerColor(cr[g])
					bx0, by0 = math.min(bx0 or gx, gx), math.min(by0 or gy, gy)
					bx1, by1 = math.max(bx1 or gx, gx), math.max(by1 or gy, gy)
				end
			end
		end
		-- Power Dig : grains d'autres couches que `l` cassés en plus par le serveur (liste `f`)
		for _, g in u.f or {} do
			if grains[g] and not open[g] then
				cr[g] += 1
				grains[g].BackgroundColor3 = layerColor(cr[g])
				local gx, gy = (g - 1) % W + 1, (g - 1) // W + 1
				bx0, by0 = math.min(bx0 or gx, gx), math.min(by0 or gy, gy)
				bx1, by1 = math.max(bx1 or gx, gx), math.max(by1 or gy, gy)
			end
		end
		for _, g in u.o or {} do
			if grains[g] then
				open[g] = true
				grains[g].BackgroundTransparency = 1
			end
		end
		if u.w then
			workerHit(u)
		end
		if bx0 then
			flyChunk(bx0, by0, bx1, by1, layerColor(u.l))
			if u.k then
				UIKit.floatText(overlay, "⚡ Lucky Strike!", Color3.fromRGB(255, 230, 80))
				UIKit.sound("lucky", 1, 0.6)
			end
		end
		for _, b in u.see or {} do
			showUnder(b.kind, b.cells)
			UIKit.sound("tick", 1.15, 0.4)
		end
		for _, sn in u.sense or {} do
			senseGlow(sn)
		end
		if u.artifact and u.ab then
			local def = Config.ArtifactsById[u.artifact]
			local pos, size = blockRect({ u.ab })
			local f = UIKit.new("Frame", { Position = pos, Size = size, BackgroundColor3 = Config.Rarity[def.rarity].color, ZIndex = 2, Parent = grid })
			UIKit.corner(f, 0.12)
			UIKit.label({ Text = def.emoji, Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), ZIndex = 2, Parent = f })
			UIKit.jump(f)
			UIKit.sound("found", 1, 0.75)
			UIKit.floatText(overlay, def.name .. " !", Config.Rarity[def.rarity].color)
		end
		for _, ex in u.extracted or {} do
			foundCount += 1
			foundLabel.Text = foundText()
			UIKit.jump(foundLabel)
			local box = Config.Boxes[ex.kind]
			local rar = Config.Rarity[box.rarity]
			local old = marks[ex.cells[1]]
			if old then
				old:Destroy()
			end
			for _, bi in ex.cells do
				if senses[bi] then
					senses[bi]:Destroy()
					senses[bi] = nil
				end
			end
			local base = showUnder(ex.kind, ex.cells)
			base.BackgroundColor3 = rar.color
			local dim = base:FindFirstChild("Crate")
			if dim then
				dim:Destroy()
			end
			-- Une seule grande caisse posée sur tous ses blocs, au-dessus des couches
			local pos, size = blockRect(ex.cells)
			local holder = UIKit.new("Frame", { Name = "CrateFound", BackgroundTransparency = 1, Position = pos, Size = size, ZIndex = 6, Parent = grid })
			local img = crateImage(ex.kind, holder, 0)
			img.SizeConstraint = size.X.Offset > size.Y.Offset and Enum.SizeConstraint.RelativeYY or Enum.SizeConstraint.RelativeXX
			img.Size = UDim2.fromScale(1, 1)
			UIKit.popIn(img, 0.5)
			UIKit.jump(base)
			UIKit.burst(grid, holder, rar.color, 12)
			UIKit.sound("reveal" .. rar.rank, 1, 0.8)
			UIKit.floatText(overlay, box.name .. " !", rar.color)
		end
	end)

	local startClock = os.clock()
	local lastTick = -1
	local hb = RunService.Heartbeat:Connect(function(dt)
		if padShovel and padPos then
			local gp, gs = grid.AbsolutePosition, grid.AbsoluteSize
			padPos += padStick * math.max(gs.X, gs.Y) * 0.75 * dt
			padPos = Vector2.new(math.clamp(padPos.X, gp.X, gp.X + gs.X - 1), math.clamp(padPos.Y, gp.Y, gp.Y + gs.Y - 1))
			padShovel.Position = UDim2.fromOffset(padPos.X - overlay.AbsolutePosition.X, padPos.Y - overlay.AbsolutePosition.Y)
		end
		if cursor then
			local m = UserInputService:GetMouseLocation() - GuiService:GetGuiInset() - overlay.AbsolutePosition
			cursor.Position = UDim2.fromOffset(m.X, m.Y)
		end
		if not info.duration or ended then
			return
		end
		local left = math.max(0, info.duration - (os.clock() - startClock))
		timerFill.Size = UDim2.fromScale(left / info.duration, 1)
		timerText.Text = ("%d s"):format(math.ceil(left))
		if left <= 5 then
			timerFill.BackgroundColor3 = colors.red
			local s = math.ceil(left)
			if s ~= lastTick and s > 0 then
				lastTick = s
				UIKit.sound("tick", 0.85, 0.5)
			end
		elseif left <= 10 then
			timerFill.BackgroundColor3 = colors.accent
		end
	end)

	local result
	local endConn = Remotes.DigEnded.OnClientEvent:Connect(function(id, r)
		if id == info.id then
			result = r
			ended = true
		end
	end)
	finishBtn.Activated:Connect(function()
		Remotes.EndDig:FireServer(info.id)
	end)

	-- Attente de la fin (sécurité : on abandonne si le serveur ne répond pas)
	local timeout = os.clock() + (info.duration or 600) + 10
	while not result and os.clock() < timeout and overlay.Parent do
		task.wait(0.1)
	end
	ended = true
	updConn:Disconnect()
	endConn:Disconnect()
	hb:Disconnect()
	Gamepad.unbind("PadDig")
	padConn:Disconnect()
	stickConn:Disconnect()
	C.padDig = false
	result = result or { boxes = {}, artifacts = {} }
	task.wait(0.4)

	-- Plus de fenêtre de résultats (retour de l'auteur, 2026-11-30 : elle coupait l'action) : on rend
	-- la main tout de suite, le client affiche un gros message puis le tracé vers la suite.
	overlay:Destroy()
	setChatVisible(true)
	UserInputService.MouseIconEnabled = true
	return result
end

return DigUI
