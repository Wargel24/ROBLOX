--[[
	DigUI : le mini-jeu de fouille en 2D (grille, chrono, coups de pelle, box qui sortent du sol).
	Le client ne connaît pas l'emplacement des box : il reçoit seulement le résultat de chaque coup.
]]
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local TextChatService = game:GetService("TextChatService")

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
end

function DigUI.run(C, info)
	local UIKit, Config, Remotes = C.UIKit, C.Config, C.Remotes
	local colors = UIKit.Colors
	local region = Config.Regions[info.region]
	local n = info.size
	local vp = C.gui.AbsoluteSize

	local function layerColor(depth)
		return region.layerColors[math.min(depth + 1, #region.layerColors)]
	end

	local overlay = UIKit.new("Frame", {
		Name = "Dig", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(18, 22, 62),
		BackgroundTransparency = 0.06, ZIndex = 10, Parent = C.gui,
	})
	setChatVisible(false)

	UIKit.text({
		Text = info.tutorial and "⛏️ First dig: dig the glowing tile!" or (region.emoji .. " " .. region.name .. "  ·  " .. region.soil),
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
		Text = "📦 0", Outline = true, Max = 30, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.14), Size = UDim2.fromScale(0.3, 0.045),
		TextColor3 = UIKit.Role.special, Visible = not info.tutorial, Parent = overlay,
	})
	if info.workers and info.workers > 0 then
		foundLabel.Text = ("📦 0   ·   👷 ×%d"):format(info.workers)
	end

	-- Grille
	local side = math.min(vp.Y * 0.72, vp.X * 0.92)
	local grid = UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.585), Size = UDim2.fromOffset(side, side),
		BackgroundColor3 = region.hole, Parent = overlay,
	})
	UIKit.corner(grid, 0.04)
	UIKit.stroke(grid, UIKit.Theme.outline, UIKit.px(5))
	local pad = math.max(3, math.floor(side * 0.012))
	UIKit.new("UIPadding", {
		PaddingTop = UDim.new(0, pad), PaddingBottom = UDim.new(0, pad), PaddingLeft = UDim.new(0, pad), PaddingRight = UDim.new(0, pad), Parent = grid,
	})
	UIKit.new("UIGridLayout", {
		CellSize = UDim2.new(1 / n, -pad, 1 / n, -pad), CellPadding = UDim2.fromOffset(pad, pad),
		SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid,
	})

	local finishBtn = UIKit.button({
		Text = "Finish", BackgroundColor3 = UIKit.Role.go, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.98, 0.03), Size = UDim2.fromScale(0.26, 0.075), SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Visible = not info.tutorial, Parent = overlay,
	})

	local ended = false
	local cells = {}
	local foundCount = 0

	local function hit(i)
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
	end

	for i = 1, n * n do
		local b = UIKit.new("TextButton", {
			Name = "C" .. i, LayoutOrder = i, Text = "", AutoButtonColor = false,
			BackgroundColor3 = layerColor(0), Parent = grid,
		})
		UIKit.corner(b, 0.12)
		local crack = UIKit.new("Frame", {
			Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Parent = b,
		})
		UIKit.corner(crack, 0.12)
		local icon = UIKit.label({ Text = "", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), Parent = b })
		cells[i] = { btn = b, crack = crack, icon = icon, depth = 0, cleared = false }
		b.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				hit(i)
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
		if u.w then
			UIKit.burst(overlay, cell.btn, layerColor(cell.depth), 3)
			UIKit.shake(cell.btn)
		end
		if u.c then
			cell.cleared = true
			UIKit.pulse(cell.btn, false)
			cell.btn.BackgroundColor3 = region.hole
			cell.crack.BackgroundTransparency = 1
			cell.icon.TextTransparency = 0
			cell.icon.Text = ""
			if u.box then
				local rc = Config.Rarity[Config.Boxes[u.box].rarity].color
				cell.btn.BackgroundColor3 = rc:Lerp(Color3.new(0, 0, 0), 0.45)
				cell.icon.Text = "📦"
				cell.icon.TextTransparency = 0.35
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
				UIKit.burst(overlay, cell.btn, layerColor(cell.depth - 1), 8)
			end
			cell.crack.BackgroundTransparency = 1 - (1 - u.hp) * 0.55
		end
		if u.extracted then
			foundCount += 1
			foundLabel.Text = "📦 " .. foundCount .. ((info.workers and info.workers > 0) and ("   ·   👷 ×" .. info.workers) or "")
			local box = Config.Boxes[u.extracted.kind]
			local rar = Config.Rarity[box.rarity]
			for k, ci in u.extracted.cells do
				local c = cells[ci]
				if c then
					c.btn.BackgroundColor3 = rar.color
					c.icon.TextTransparency = 0
					c.icon.Text = k == 1 and "📦" or ""
					UIKit.jump(c.btn)
					UIKit.burst(overlay, c.btn, rar.color, 8)
				end
			end
			UIKit.sound("reward", 0.8 + rar.rank * 0.15, 0.5 + rar.rank * 0.1)
			UIKit.floatText(overlay, box.name .. " !", rar.color)
		end
	end)

	local startClock = os.clock()
	local lastTick = -1
	local hb = RunService.Heartbeat:Connect(function()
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

	-- Cartes des artefacts trouvés seuls
	for _, res in result.artifacts do
		C.BoxUI.showCard(C, res, false)
	end

	-- Écran de résultats
	grid.Visible = false
	timerBack.Visible = false
	finishBtn.Visible = false
	foundLabel.Visible = false
	local compact = UIKit.compact()
	local root, panel, closeBtn = UIKit.panel({
		Title = "⛏️ Dig complete!", Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(math.min(vp.Y * (compact and 1.4 or 1.1), vp.X * 0.94), vp.Y * (compact and 0.78 or 0.62)), Parent = overlay,
	})
	UIKit.popIn(root)

	local counts = {}
	for _, k in result.boxes do
		counts[k] = (counts[k] or 0) + 1
	end
	local row = UIKit.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(0.02, 0.02), Size = UDim2.fromScale(0.96, 0.56), Parent = panel })
	UIKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0.03, 0), Parent = row,
	})
	local total = 0
	for order, kind in Config.BoxOrder do
		local c = counts[kind]
		if c then
			total += c
			local rar = Config.Rarity[Config.Boxes[kind].rarity]
			local f = UIKit.new("Frame", { BackgroundColor3 = rar.color, Size = UDim2.fromScale(1, 1), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = order, Parent = row })
			UIKit.corner(f, 0.2)
			UIKit.stroke(f, UIKit.Theme.outline, UIKit.px(3.5))
			UIKit.label({ Text = "📦", Size = UDim2.fromScale(0.8, 0.55), Position = UDim2.fromScale(0.1, 0.05), Parent = f })
			UIKit.text({ Text = "×" .. c, Outline = true, Max = 34, Size = UDim2.fromScale(0.8, 0.35), Position = UDim2.fromScale(0.1, 0.62), Parent = f })
			UIKit.popIn(f, 0.2)
		end
	end
	if total == 0 then
		local txt = #result.artifacts > 0 and "You found an item! Go place it in your museum." or "No whole box this time... dig them out completely!"
		UIKit.text({ Text = txt, Max = 28, TextWrapped = true, Size = UDim2.fromScale(1, 0.5), Position = UDim2.fromScale(0, 0.25), Parent = row })
	else
		UIKit.sound("reward", 1, 0.6)
	end

	local choice
	if total > 0 then
		local openBtn = UIKit.button({
			Text = ("📦 OPEN (%d)"):format(total), BackgroundColor3 = UIKit.Role.ok, Max = 40,
			Position = UDim2.fromScale(0.04, 0.64), Size = UDim2.fromScale(0.56, 0.32), Parent = panel,
		})
		UIKit.pulse(openBtn, true)
		openBtn.Activated:Connect(function()
			choice = "open"
		end)
		local laterBtn = UIKit.button({
			Text = "Later", BackgroundColor3 = UIKit.Role.off, Position = UDim2.fromScale(0.64, 0.64), Size = UDim2.fromScale(0.32, 0.32), Parent = panel,
		})
		laterBtn.Activated:Connect(function()
			choice = "close"
		end)
	else
		local okBtn = UIKit.button({
			Text = "Continue", BackgroundColor3 = UIKit.Role.go, Max = 40, Position = UDim2.fromScale(0.28, 0.64), Size = UDim2.fromScale(0.44, 0.32), Parent = panel,
		})
		okBtn.Activated:Connect(function()
			choice = "close"
		end)
	end
	closeBtn.Activated:Connect(function()
		choice = "close"
	end)
	while not choice do
		task.wait()
	end
	overlay:Destroy()
	setChatVisible(true)
	if choice == "open" then
		C.BoxUI.openSequence(C, nil)
	end
end

return DigUI
