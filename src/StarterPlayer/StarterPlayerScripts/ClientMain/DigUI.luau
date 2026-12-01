--[[
	DigUI : le mini-jeu de fouille en 2D (grille, chrono, coups de pelle, box qui sortent du sol).
	Le client ne connaît pas l'emplacement des box : il reçoit seulement le résultat de chaque coup.
	Chaque case a des couches : un coup creuse un trou au milieu de la couche du dessus (qui grandit à
	chaque coup) ; quand la couche est finie, la case prend la couleur de la couche suivante.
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

	UIKit.text({
		Text = info.tutorial and "⛏️ Dig the glowing tile: a crate is hiding there!" or (region.emoji .. " " .. region.name .. "  ·  " .. region.soil),
		Outline = true, OutlinePx = 3.5, Max = 44, TextColor3 = Color3.fromRGB(0, 240, 255),
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.02), Size = UDim2.fromScale(0.62, 0.065), Parent = overlay,
	})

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

	local foundLabel = UIKit.text({
		Text = "🧰 0", Outline = true, Max = 30, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.14), Size = UDim2.fromScale(0.3, 0.045),
		TextColor3 = UIKit.Role.special, Visible = not info.tutorial, Parent = overlay,
	})
	if info.workers and info.workers > 0 then
		foundLabel.Text = ("🧰 0   ·   👷 ×%d"):format(info.workers)
	end

	-- Grille : la forme du monde (pas forcément carrée). Cases carrées, aussi grandes que la place le permet
	-- (téléphone en paysage : la hauteur limite, d'où 6 rangées au plus dans Config.Regions)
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

	local finishBtn = UIKit.button({
		Text = "Finish", BackgroundColor3 = UIKit.Role.go, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.98, 0.03), Size = UDim2.fromScale(0.26, 0.075), SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Visible = not info.tutorial, Parent = overlay,
	})

	local ended = false
	local cells = {}
	local foundCount = 0

	-- Pelle (Config.Dig.cursorEmoji) : avec une souris, elle remplace le curseur au-dessus de l'écran de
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

	local function hit(i, input)
		if ended then
			return
		end
		local cell = cells[i]
		if cell.cleared then
			return
		end
		Remotes.DigHit:FireServer(info.id, i)
		UIKit.sound("dig", 0.85 + math.random() * 0.35, 0.45)
		UIKit.shake(cell.btn)
		UIKit.burst(overlay, cell.btn, layerColor(cell.depth), 6)
		if cursor then
			swing(cursor)
		elseif input then
			local sh = newShovel()
			sh.Position = UDim2.fromOffset(input.Position.X - overlay.AbsolutePosition.X, input.Position.Y - overlay.AbsolutePosition.Y)
			swing(sh)
			TweenService:Create(sh, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.2), { TextTransparency = 1 }):Play()
			task.delay(0.5, function()
				sh:Destroy()
			end)
		end
	end

	-- Socle sombre sous chaque bloc (un peu plus grand) : ensemble, ils dessinent le contour de la forme
	for y = 1, gh do
		for x = 1, gw do
			if isBlock(x, y) then
				local base = UIKit.new("Frame", {
					Position = UDim2.fromOffset((x - 1) * step - pad / 2, (y - 1) * step - pad / 2),
					Size = UDim2.fromOffset(step + pad, step + pad), BackgroundColor3 = region.hole, ZIndex = 1, Parent = grid,
				})
				UIKit.corner(base, 0.16)
			end
		end
	end

	for i = 1, gw * gh do
		local x, y = (i - 1) % gw + 1, (i - 1) // gw + 1
		if not isBlock(x, y) then
			continue
		end
		local b = UIKit.new("TextButton", {
			Name = "C" .. i, Text = "", AutoButtonColor = false, ZIndex = 2,
			Position = UDim2.fromOffset((x - 1) * step + pad / 2, (y - 1) * step + pad / 2), Size = UDim2.fromOffset(step - pad, step - pad),
			BackgroundColor3 = layerColor(0), Parent = grid,
		})
		UIKit.corner(b, 0.12)
		-- Trou qui grandit dans la couche du dessus (montre la couche suivante)
		local hole = UIKit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0, 0),
			BackgroundColor3 = layerColor(1), Visible = false, Parent = b,
		})
		UIKit.corner(hole, 0.22)
		UIKit.new("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.6, Thickness = UIKit.px(2), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = hole })
		local icon = UIKit.label({ Text = "", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), ZIndex = 3, Parent = b })
		cells[i] = { btn = b, hole = hole, icon = icon, depth = 0, cleared = false }
		b.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				hit(i, input)
			end
		end)
	end

	-- Indices : silhouettes de box
	for _, list in info.hints or {} do
		for _, ci in list do
			local c = cells[ci]
			if c then
				UIKit.stroke(c.btn, Color3.new(1, 1, 1), 2).Transparency = 0.35
				c.icon.Text = "?"
				c.icon.TextTransparency = 0.5
			end
		end
	end

	-- Tutoriel : la case qui brille
	if info.glow and cells[info.glow] then
		local c = cells[info.glow]
		local st = UIKit.stroke(c.btn, Color3.fromRGB(255, 240, 90), 4)
		TweenService:Create(st, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.7 }):Play()
		c.icon.Text = "✨"
		UIKit.pulse(c.btn, true)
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

	local updConn = Remotes.DigUpdate.OnClientEvent:Connect(function(id, u)
		if id ~= info.id then
			return
		end
		local cell = cells[u.i]
		if not cell then
			return
		end
		local layerBroke = u.d ~= cell.depth
		cell.depth = u.d
		local frac = u.f or 0
		if u.w then
			UIKit.burst(overlay, cell.btn, layerColor(cell.depth), 3)
			UIKit.shake(cell.btn)
		end
		if u.c then
			cell.cleared = true
			UIKit.pulse(cell.btn, false)
			cell.btn.BackgroundColor3 = region.hole
			cell.hole.Visible = false
			cell.icon.TextTransparency = 0
			cell.icon.Text = ""
			if u.box then
				local rc = Config.Rarity[Config.Boxes[u.box].rarity].color
				cell.btn.BackgroundColor3 = rc:Lerp(Color3.new(0, 0, 0), 0.45)
				if not cell.btn:FindFirstChild("Crate") then
					crateImage(u.box, cell.btn, 0.45)
				end
				UIKit.sound("tick", 1.4, 0.4)
			elseif u.artifact then
				local def = Config.ArtifactsById[u.artifact]
				cell.btn.BackgroundColor3 = Config.Rarity[def.rarity].color
				cell.icon.Text = def.emoji
				UIKit.jump(cell.btn)
				UIKit.sound("reward", 1.2, 0.7)
				UIKit.floatText(overlay, def.name .. " !", Config.Rarity[def.rarity].color)
			end
		else
			if layerBroke then
				cell.btn.BackgroundColor3 = layerColor(cell.depth)
				cell.hole.BackgroundColor3 = layerColor(cell.depth + 1)
				UIKit.burst(overlay, cell.btn, layerColor(cell.depth - 1), 8)
			end
			-- La moitié de la couche enlevée = un trou de la moitié de la case
			cell.hole.Visible = frac > 0
			local size = frac > 0 and (0.3 + 0.62 * frac) or 0
			TweenService:Create(cell.hole, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(size, size) }):Play()
		end
		if u.extracted then
			foundCount += 1
			foundLabel.Text = "🧰 " .. foundCount .. ((info.workers and info.workers > 0) and ("   ·   👷 ×" .. info.workers) or "")
			local box = Config.Boxes[u.extracted.kind]
			local rar = Config.Rarity[box.rarity]
			-- Une seule grande caisse posée sur toutes ses cases
			local lo, hi
			for _, ci in u.extracted.cells do
				local c = cells[ci]
				if c then
					c.btn.BackgroundColor3 = rar.color
					c.icon.Text = ""
					local old = c.btn:FindFirstChild("Crate")
					if old then
						old:Destroy()
					end
					local p0, p1 = c.btn.AbsolutePosition, c.btn.AbsolutePosition + c.btn.AbsoluteSize
					lo = lo and Vector2.new(math.min(lo.X, p0.X), math.min(lo.Y, p0.Y)) or p0
					hi = hi and Vector2.new(math.max(hi.X, p1.X), math.max(hi.Y, p1.Y)) or p1
					UIKit.jump(c.btn)
					UIKit.burst(overlay, c.btn, rar.color, 8)
				end
			end
			if lo then
				local holder = UIKit.new("Frame", {
					Name = "CrateFound", BackgroundTransparency = 1, Position = UDim2.fromOffset(lo.X - overlay.AbsolutePosition.X, lo.Y - overlay.AbsolutePosition.Y),
					Size = UDim2.fromOffset(hi.X - lo.X, hi.Y - lo.Y), ZIndex = 6, Parent = overlay,
				})
				local img = crateImage(u.extracted.kind, holder, 0)
				img.SizeConstraint = (hi.X - lo.X) > (hi.Y - lo.Y) and Enum.SizeConstraint.RelativeYY or Enum.SizeConstraint.RelativeXX
				img.Size = UDim2.fromScale(1, 1)
				UIKit.popIn(img, 0.5)
			end
			UIKit.sound("reward", 0.8 + rar.rank * 0.15, 0.5 + rar.rank * 0.1)
			UIKit.floatText(overlay, box.name .. " !", rar.color)
		end
	end)

	local startClock = os.clock()
	local lastTick = -1
	local hb = RunService.Heartbeat:Connect(function()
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
				UIKit.sound("tick", 0.7, 0.5)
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
