--[[
	Boss (client) : compteur 🎮 en bas à droite, écrans de l'arène des boss, animation du combat
	(demande de l'auteur 2026-12-03, Config.Bosses, BossService côté serveur).
	• Compteur : nombre doré + manette (icône 🎮 = r1_vague), en bas à droite ; sur écran tactile, à gauche du bouton
	  Saut de Roblox (jamais caché par lui). À chaque gain : « +61 » vert qui sort au-dessus et chiffre qui défile.
	• Écrans (textes validés par l'auteur 2026-12-03) : difficulté en couleur, nom, « 🎮 20K » (sous le seuil :
	  « 🎮 1.2M / 5M » en rouge), récompense en vert, bandeau ✅ BEATEN / ⚔️ FIGHT! / 🔒 LOCKED. Chaque client dessine
	  SON état (SurfaceGui créée ici, invisible pour les autres joueurs).
	• Combat (remote BossFight, serveur → client) : deux barres sur l'écran (la sienne monte, celle du boss descend),
	  puis le boss tombe à la renverse, confettis ; 1re victoire : la récompense s'affiche en grand.
]]
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Boss = {}
local C, UIKit, Config
local screens = {} -- [i] = { gui, parts… }
local fighting -- index du boss en plein combat (animation en cours)
local fightToken -- jeton du combat en cours : une animation d'un ancien combat s'arrête d'elle-même

local GREEN, RED, GOLD = Color3.fromRGB(120, 255, 110), Color3.fromRGB(255, 90, 90), Color3.fromRGB(255, 215, 50)
local BAND = {
	beaten = { text = "✅ BEATEN", color = Color3.fromRGB(60, 160, 40) },
	fight = { text = "⚔️ FIGHT!", color = Color3.fromRGB(230, 140, 20) },
	locked = { text = "🔒 LOCKED", color = Color3.fromRGB(95, 95, 100) },
	prestige = { text = "🔒 PRESTIGE 1", color = Color3.fromRGB(95, 95, 100) }, -- (arène fermée avant le prestige 1, 2026-12-03)
}
-- Arène et compteur 🎮 fermés avant le prestige 1, comme la zone gaming (funnel d'arrivée allégé, 2026-12-03)
local function closed()
	local st = C and C.state
	return st ~= nil and (st.prestige or 0) < (Config.Practice.minPrestige or 0)
end

local function state()
	local g = C.state and C.state.gaming
	return type(g) == "table" and (tonumber(g.power) or 0) or 0, type(g) == "table" and type(g.beaten) == "table" and g.beaten or {}
end

local function screenText(parent, name, y, h, color, stroke)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.AnchorPoint = Vector2.new(0.5, 0)
	t.Position = UDim2.fromScale(0.5, y)
	t.Size = UDim2.fromScale(0.92, h)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = color
	t.Text = ""
	local st = Instance.new("UIStroke")
	st.Thickness = stroke or 4
	st.Color = Color3.fromRGB(5, 15, 35)
	st.Parent = t
	t.Parent = parent
	return t
end

-- Barre du combat (fond sombre, remplissage coloré)
local function bar(parent, name, y, color)
	local track = Instance.new("Frame")
	track.Name = name
	track.AnchorPoint = Vector2.new(0.5, 0)
	track.Position = UDim2.fromScale(0.5, y)
	track.Size = UDim2.fromScale(0.86, 0.1)
	track.BackgroundColor3 = Color3.fromRGB(10, 15, 30)
	track.Parent = parent
	local corner1 = Instance.new("UICorner")
	corner1.CornerRadius = UDim.new(0.5, 0)
	corner1.Parent = track
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Color = Color3.new(1, 1, 1)
	s.Parent = track
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = color
	fill.Parent = track
	local corner2 = Instance.new("UICorner")
	corner2.CornerRadius = UDim.new(0.5, 0)
	corner2.Parent = fill
	return track, fill
end

local function buildScreen(i, part)
	local def = Config.Bosses[i]
	local sg = Instance.new("SurfaceGui")
	sg.Name = "BossScreen"
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 40
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.Adornee = part
	local bg = Instance.new("Frame")
	bg.Name = "Bg"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(4, 44, 83)
	bg.Parent = sg
	local s = {
		gui = sg, bg = bg,
		dif = screenText(bg, "Difficulty", 0.04, 0.12, def.color, 3),
		name = screenText(bg, "BossName", 0.15, 0.22, Color3.new(1, 1, 1), 5),
		need = screenText(bg, "Need", 0.4, 0.14, Color3.fromRGB(230, 241, 251), 3),
		reward = screenText(bg, "Reward", 0.56, 0.12, Color3.fromRGB(160, 230, 200), 3),
	}
	s.dif.Text = def.difficulty
	s.name.Text = def.name
	s.reward.Text = def.reward.text
	local band = Instance.new("Frame")
	band.Name = "Band"
	band.AnchorPoint = Vector2.new(0.5, 1)
	band.Position = UDim2.fromScale(0.5, 0.96)
	band.Size = UDim2.fromScale(0.9, 0.2)
	band.Parent = bg
	local corner3 = Instance.new("UICorner")
	corner3.CornerRadius = UDim.new(0.25, 0)
	corner3.Parent = band
	s.band = band
	s.status = screenText(band, "Status", 0.1, 0.8, Color3.new(1, 1, 1), 4)
	-- Combat : deux barres à la place du seuil et de la récompense (cachées hors combat)
	s.fight = Instance.new("Frame")
	s.fight.Name = "Fight"
	s.fight.BackgroundTransparency = 1
	s.fight.Size = UDim2.fromScale(1, 1)
	s.fight.Visible = false
	s.fight.Parent = bg
	s.meBar, s.meFill = bar(s.fight, "Me", 0.42, GREEN)
	s.bossBar, s.bossFill = bar(s.fight, "Boss", 0.6, def.color)
	sg.Parent = part -- (sous la pièce du monde : les icônes des emojis s'y branchent seules, ClientMain)
	screens[i] = s
	return s
end

local function refreshScreen(i)
	local s = screens[i]
	if not s or not s.gui.Parent then
		return
	end
	local def = Config.Bosses[i]
	local power, beaten = state()
	local kind = beaten[tostring(i)] and "beaten" or (power >= def.need and "fight" or "locked")
	if closed() and kind ~= "beaten" then
		kind = "prestige"
	end
	if kind == "locked" then
		s.need.Text = ("🎮 %s / %s"):format(Config.Format(math.floor(power)), Config.Format(def.need))
		s.need.TextColor3 = RED
	else
		s.need.Text = "🎮 " .. Config.Format(def.need)
		s.need.TextColor3 = Color3.fromRGB(230, 241, 251)
	end
	if fighting ~= i then
		s.band.BackgroundColor3 = BAND[kind].color
		s.status.Text = BAND[kind].text
	end
end

-- Écrans : l'arène arrive par morceaux (streaming) ; on la cherche tant qu'il manque un écran
local function scanScreens()
	local map = workspace:FindFirstChild("Map")
	local arena = map and map:FindFirstChild("Arena")
	if not arena then
		return
	end
	for i in Config.Bosses do
		local m = arena:FindFirstChild("Boss" .. i)
		local part = m and m:FindFirstChild("Screen")
		local s = screens[i]
		if part and (not s or s.gui.Parent ~= part) then
			if s then
				s.gui:Destroy()
			end
			buildScreen(i, part)
			refreshScreen(i)
		end
	end
end

-- Le boss tombe à la renverse (en local) puis se relève
local function topple(i)
	local map = workspace:FindFirstChild("Map")
	local m = map and map:FindFirstChild("Arena") and map.Arena:FindFirstChild("Boss" .. i)
	local fig = m and m:FindFirstChild("Figure")
	if not fig or not fig.PrimaryPart then
		return
	end
	local parts = {}
	for _, p in fig:GetDescendants() do
		if p:IsA("BasePart") then
			table.insert(parts, { p = p, cf = p.CFrame })
		end
	end
	local torso = fig.PrimaryPart.CFrame
	local pivot = torso * CFrame.new(0, -5.2 + 0.2, 1) -- (pieds, derrière)
	local value = Instance.new("NumberValue")
	value.Changed:Connect(function(a)
		local rot = pivot * CFrame.Angles(math.rad(-a), 0, 0) * pivot:Inverse()
		for _, e in parts do
			if e.p.Parent then
				e.p.CFrame = rot * e.cf
			end
		end
	end)
	TweenService:Create(value, TweenInfo.new(0.6, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), { Value = 80 }):Play()
	task.delay(2.6, function()
		local back = TweenService:Create(value, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 0 })
		back:Play()
		back.Completed:Wait()
		value:Destroy()
	end)
end

-- Récompense de la 1re victoire, en grand au centre (texte de l'écran, validé par l'auteur)
local function showReward(i)
	local def = Config.Bosses[i]
	local holder = UIKit.new("Frame", {
		Name = "BossReward", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(0.9, 0.2), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 40, Parent = C.gui,
	})
	local name = UIKit.text({ Text = def.name, Outline = true, OutlinePx = 5, Max = 70, TextColor3 = def.color, Size = UDim2.fromScale(1, 0.45), ZIndex = 41, Parent = holder })
	local reward = UIKit.text({ Text = "✅ " .. def.reward.text, Outline = true, OutlinePx = 4, Max = 56, TextColor3 = GREEN, Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromScale(1, 0.45), ZIndex = 41, Parent = holder })
	UIKit.popIn(holder, 0.3)
	if UIKit.confetti then
		UIKit.confetti(C.gui, 90, 4)
	end
	UIKit.sound("fanfare", 1, 0.8)
	task.delay(3.2, function()
		for _, t in { name, reward } do
			TweenService:Create(t, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			local st = t:FindFirstChildWhichIsA("UIStroke")
			if st then
				TweenService:Create(st, TweenInfo.new(0.4), { Transparency = 1 }):Play()
			end
		end
		task.wait(0.45)
		holder:Destroy()
	end)
end

local function onFight(msg)
	if type(msg) ~= "table" or type(msg.boss) ~= "number" or not Config.Bosses[msg.boss] then
		return
	end
	local i = msg.boss
	local s = screens[i]
	if msg.kind == "locked" then
		UIKit.sound("error", 1, 0.6)
		if s then
			for _ = 1, 3 do
				UIKit.shake(s.need)
				task.wait(0.1)
			end
		end
	elseif msg.kind == "start" then
		fighting = i
		local token = {}
		fightToken = token
		if s then
			s.need.Visible, s.reward.Visible, s.fight.Visible = false, false, true
			s.band.BackgroundColor3 = BAND.fight.color
			s.status.Text = BAND.fight.text
			s.meFill.Size = UDim2.fromScale(0.05, 1)
			s.bossFill.Size = UDim2.fromScale(1, 1)
			local t = tonumber(msg.time) or Config.Boss.fightTime
			-- (petits à-coups : ça « se bat », mais la barre du joueur gagne toujours)
			task.spawn(function()
				local steps = math.max(4, math.floor(t / 0.5))
				for k = 1, steps do
					if fightToken ~= token then
						return -- combat fini, annulé ou relancé : cette animation s'arrête
					end
					local p = k / steps
					local me = math.clamp(p + (math.random() - 0.5) * 0.12, 0.05, 1)
					local boss = math.clamp(1 - p + (math.random() - 0.5) * 0.12, 0, 1)
					if k == steps then
						me, boss = 1, 0
					end
					TweenService:Create(s.meFill, TweenInfo.new(t / steps, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(me, 1) }):Play()
					TweenService:Create(s.bossFill, TweenInfo.new(t / steps, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(boss, 1) }):Play()
					UIKit.sound("tick", 0.9 + p * 0.5, 0.35)
					task.wait(t / steps)
				end
			end)
		end
	else -- win / cancel
		fighting = nil
		fightToken = nil
		if s then
			s.need.Visible, s.reward.Visible, s.fight.Visible = true, true, false
		end
		if msg.kind == "win" then
			topple(i)
			UIKit.sound("success", 1, 0.8)
			if msg.first then
				showReward(i)
			end
		end
		refreshScreen(i)
	end
end

function Boss.init(ctx)
	C = ctx
	UIKit = C.UIKit
	Config = C.Config

	-- COMPTEUR 🎮 EN BAS À DROITE (comme les compteurs de stats de la référence de l'auteur : chiffre doré + icône)
	-- Téléphone (petit écran) : petit, à droite de la barre d'objets. Tablette (tactile sans clavier) : à gauche du
	-- bouton Saut. Ordinateur, même à écran tactile : dans l'angle (retour de l'auteur 2026-12-03 sur un PC tactile).
	local phone = UIKit.compact()
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled and not phone
	local cam = workspace.CurrentCamera
	local small = cam and math.min(cam.ViewportSize.X, cam.ViewportSize.Y) <= 500
	local row = UIKit.new("Frame", {
		Name = "GamingPower", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1),
		-- tactile : à gauche du bouton Saut de Roblox (petit écran : 70 px à 25 px du bord ; grand : 120 px à 50 px)
		Position = touch and UDim2.new(1, small and -110 or -185, 1, -14) or UDim2.new(0.985, 0, 1, -12),
		Size = UDim2.fromScale(0.5 * UIKit.touchScale(), (phone and 0.05 or 0.075) * UIKit.touchScale()), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = C.hud,
	})
	UIKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, UIKit.px(6)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row,
	})
	local value = UIKit.new("TextLabel", {
		Name = "Value", BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = "0", TextColor3 = GOLD,
		TextSize = UIKit.textPx(phone and 26 or 40), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), LayoutOrder = 1, Parent = row,
	})
	UIKit.outlineText(value, UIKit.px(4), UIKit.Theme.outline)
	UIKit.image({ Name = "Icon", Image = Config.Icons.r1_vague, Size = UDim2.fromScale(1.25, 1.25), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = 2, Parent = row })
	local scale = UIKit.new("UIScale", { Parent = value })
	-- Tactile (retour de l'auteur 2026-12-03 : il chevauchait la barre d'objets et le bouton Saut) : petit, collé à
	-- droite de la barre d'objets, aligné sur son bas
	local function placeRow() end
	if phone then
		placeRow = function()
			local bar = C.hud:FindFirstChild("Hotbar")
			if not bar or bar.AbsoluteSize.X < 1 then
				return
			end
			local hudPos = C.hud.AbsolutePosition
			local x = bar.AbsolutePosition.X + bar.AbsoluteSize.X - hudPos.X + UIKit.px(10)
			local y = bar.AbsolutePosition.Y + bar.AbsoluteSize.Y - hudPos.Y
			row.AnchorPoint = Vector2.new(0, 1)
			row.Position = UDim2.fromOffset(x, y)
			local pops = C.hud:FindFirstChild("GainPops")
			if pops then
				pops.AnchorPoint, pops.Position = row.AnchorPoint, row.Position
			end
			local layout = row:FindFirstChildOfClass("UIListLayout")
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		end
		task.spawn(function()
			local bar = C.hud:WaitForChild("Hotbar", 10)
			if bar then
				bar:GetPropertyChangedSignal("AbsolutePosition"):Connect(placeRow)
				bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeRow)
			end
			task.wait() -- (GainPops est créé juste après)
			placeRow()
		end)
	end

	-- Gain : « +61 » vert qui sort au-dessus du chiffre, monte et s'efface, pendant que le compteur défile de
	-- l'ancienne valeur à la nouvelle (demande de l'auteur 2026-12-03)
	local pops = UIKit.new("Frame", {
		Name = "GainPops", BackgroundTransparency = 1, AnchorPoint = row.AnchorPoint, Position = row.Position,
		Size = row.Size, SizeConstraint = row.SizeConstraint, Parent = C.hud,
	})
	local function gainPop(amount)
		local h = row.AbsoluteSize.Y
		local right = value.AbsolutePosition.X + value.AbsoluteSize.X - pops.AbsolutePosition.X -- (au-dessus du chiffre, pas de l'icône)
		local t = UIKit.new("TextLabel", {
			Name = "Gain", BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = "+" .. Config.Format(amount),
			TextColor3 = GREEN, TextSize = UIKit.textPx(30), TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(0, right, 0, 0), Size = UDim2.new(0, h * 3, 0, h * 0.7), Parent = pops,
		})
		local st = UIKit.outlineText(t, UIKit.px(3.5), UIKit.Theme.outline)
		UIKit.popIn(t, 0.4)
		TweenService:Create(t, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(0, right, 0, -h * 0.55) }):Play() -- (PC : ne monte pas jusqu'au bouton Collection)
		task.delay(0.55, function()
			local fade = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(t, fade, { TextTransparency = 1 }):Play()
			TweenService:Create(st, fade, { Transparency = 1 }):Play()
			task.wait(0.4)
			t:Destroy()
		end)
	end
	local roll = Instance.new("NumberValue")
	roll.Changed:Connect(function(v)
		value.Text = Config.Format(math.floor(v + 0.5))
	end)
	local rollTween
	local shown -- (nil tant que l'état n'est pas arrivé : pas de « +300K » à l'arrivée en jeu)

	local function refresh()
		row.Visible = not closed()
		pops.Visible = row.Visible
		local power = math.floor(state())
		if C.state and type(C.state.gaming) == "table" and power ~= shown then
			if rollTween then
				rollTween:Cancel()
			end
			if shown and power > shown then
				gainPop(power - shown)
				scale.Scale = 1.2
				TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
				rollTween = TweenService:Create(roll, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = power })
				rollTween:Play()
			else
				roll.Value = power
				value.Text = Config.Format(power)
			end
			shown = power
		end
		for i in Config.Bosses do
			refreshScreen(i)
		end
	end
	C.Remotes.State.OnClientEvent:Connect(function()
		task.defer(refresh) -- (après ClientMain, qui range l'état dans C.state)
	end)
	local remote = C.Remotes:WaitForChild("BossFight", 30)
	if remote then
		remote.OnClientEvent:Connect(function(msg)
			task.spawn(onFight, msg)
		end)
	end
	task.spawn(function()
		while true do
			pcall(scanScreens)
			task.wait(1)
		end
	end)
	refresh()
end

return Boss
