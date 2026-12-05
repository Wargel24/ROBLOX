--[[
	Gamer : le canapé de la zone gaming, côté client (retour de l'auteur 2026-12-01).
	  • Bouton « EXIT » en bas au centre tant qu'on est assis sur son canapé (avant, seule la touche Espace
	    faisait sortir) : il lève le joueur et le pose juste hors du cercle, côté caméra (sinon le cercle le
	    rassoit au bout de Config.Practice.seatCooldown secondes).
	  • Gain « +61 » + manette au-dessus de la tête de chaque joueur qui joue (remote PracticePop, popGain).
	  • Animation « il joue » : tout joueur assis sur un canapé de jeu (le sien ou celui d'un autre) tient une
	    manette, bras devant lui, pouces qui s'agitent, tête qui suit le jeu, et change d'humeur (MOODS :
	    penché concentré, rage 😡, victoire 🎉 bras en V en rebondissant). Faite sur chaque client en
	    tournant les articulations juste après l'Animator (Transform, à PreSimulation ; marche avec les
	    Motor6D comme avec les AnimationConstraint des avatars récents) : aucune animation à publier, rien qui
	    passe par le réseau. Dès qu'il se lève, l'Animator reprend la main.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Gamer = {}
local player = Players.LocalPlayer
local C, UIKit

-- Humeurs (retour de l'auteur 2026-12-01 : « trop statique ») : le joueur passe de l'une à l'autre, avec
-- un fondu. normal = il joue ; focus = penché vers la télé, pouces à fond ; rage = secoue la manette, tête
-- qui dit non, 😡 ; celebrate = bras en V, manette dans la main droite, rebondit sur le canapé, 🎉.
-- Angles en degrés (X, Y, Z) ajoutés par-dessus l'animation assise ; s = 1 à droite, -1 à gauche.
-- X positif de l'épaule = bras levé vers l'avant ; X négatif de la taille / du cou = penché en avant.
-- Pose de base (réglée en test) : mains à hauteur du ventre, 1,2 stud devant, à ±0,6 stud du milieu.
local R15_JOINTS = { RightShoulder = true, LeftShoulder = true, RightElbow = true, LeftElbow = true, RightWrist = true, LeftWrist = true, Neck = true, Waist = true, Root = true }
local R6_JOINTS = { ["Right Shoulder"] = true, ["Left Shoulder"] = true }

local MOODS = {
	normal = function(t, n, s)
		local sway = math.sin(t * 1.7) * 4
		if n == "Shoulder" then
			return 15 + sway * 0.5, 20 * s, -30 * s + s * sway * 0.3
		elseif n == "Elbow" then
			return 25, 0, 0
		elseif n == "Wrist" then
			return -10 + s * math.sin(t * 19) * 4, 0, 0
		elseif n == "Neck" then
			return -8 + math.sin(t * 2.3) * 4, math.sin(t * 0.9) * 7, 0
		elseif n == "R6Shoulder" then
			return 0, 0, s * (80 + sway)
		end
		return 0, 0, 0
	end,
	focus = function(t, n, s)
		if n == "Shoulder" then
			return 38, 20 * s, -30 * s
		elseif n == "Elbow" then
			return 50, 0, 0
		elseif n == "Wrist" then
			return -12 + s * math.sin(t * 27) * 6, 0, 0
		elseif n == "Waist" then
			return -24, 0, 0
		elseif n == "Neck" then
			return 14, math.sin(t * 3.1) * 3, 0 -- (tête relevée vers l'écran)
		elseif n == "R6Shoulder" then
			return 0, 0, s * 95
		end
		return 0, 0, 0
	end,
	rage = function(t, n, s)
		local shake = math.sin(t * 15)
		if n == "Shoulder" then
			return 45 + shake * 35, 20 * s, -30 * s
		elseif n == "Elbow" then
			return 50 + shake * 20, 0, 0
		elseif n == "Wrist" then
			return -10 - shake * 10, 0, 0
		elseif n == "Waist" then
			return -10 + shake * 8, math.sin(t * 7) * 12, 0
		elseif n == "Neck" then
			return -14, math.sin(t * 13) * 22, 0
		elseif n == "R6Shoulder" then
			return 0, 0, s * (85 + shake * 25)
		end
		return 0, 0, 0
	end,
	celebrate = function(t, n, s)
		local wave = math.sin(t * 9)
		if n == "Shoulder" then
			return 155 + wave * 10, 0, (35 + wave * 8) * s -- (bras en V)
		elseif n == "Elbow" then
			return 10, 0, 0
		elseif n == "Wrist" then
			return 0, 0, 0
		elseif n == "Waist" then
			return 12, wave * 8, 0
		elseif n == "Neck" then
			return 10, 0, 0
		elseif n == "R6Shoulder" then
			return 0, 0, s * (165 + wave * 10)
		end
		return 0, 0, 0
	end,
}
-- Rebond sur le canapé (stud, articulation Root des R15)
local BOUNCE = { celebrate = function(t) return math.abs(math.sin(t * 9)) * 0.35 end }
local EMOJI = { rage = "😡", celebrate = "🎉" }
-- Enchaînement : durée (s) et humeurs suivantes possibles (poids) ; un « focus » finit souvent en victoire ou en rage
local NEXT = {
	normal = { min = 2.5, max = 4.5, to = { focus = 6, rage = 2, celebrate = 2 } },
	focus = { min = 2.5, max = 4, to = { celebrate = 5, rage = 3.5, normal = 1.5 } },
	rage = { min = 2.2, max = 3, to = { normal = 1 } },
	celebrate = { min = 2.2, max = 3, to = { normal = 1 } },
}

local posed = {} -- [character] = { joints = { [joint] = { kind, side } }, off = { [joint] = CFrame }, base, applied, pad, mood, w }

local function rad(x, y, z)
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function makePad()
	local m = Instance.new("Model")
	m.Name = "GamerPad"
	local function p(name, size, color, cf, mat)
		local x = Instance.new("Part")
		x.Name = name
		x.Size = size
		x.Color = color
		x.Material = mat or Enum.Material.SmoothPlastic
		x.Anchored = true
		x.CanCollide = false
		x.CanQuery = false
		x.CanTouch = false
		x.CastShadow = false
		x:SetAttribute("Offset", cf)
		x.Parent = m
		return x
	end
	local body = p("Body", Vector3.new(1.5, 0.3, 0.6), Color3.fromRGB(40, 42, 55), CFrame.new())
	for _, s in { -1, 1 } do
		p("Grip", Vector3.new(0.45, 0.3, 0.55), Color3.fromRGB(40, 42, 55), CFrame.new(s * 0.65, -0.02, 0.28) * CFrame.Angles(math.rad(-18), 0, 0))
	end
	p("Stick", Vector3.new(0.22, 0.12, 0.22), Color3.fromRGB(20, 20, 25), CFrame.new(-0.38, 0.2, -0.05))
	local cols = { Color3.fromRGB(255, 70, 80), Color3.fromRGB(80, 220, 110), Color3.fromRGB(70, 150, 255), Color3.fromRGB(255, 210, 60) }
	for i, off in { Vector3.new(0.48, 0, -0.1), Vector3.new(0.38, 0, 0), Vector3.new(0.58, 0, 0), Vector3.new(0.48, 0, 0.1) } do
		p("Button", Vector3.new(0.09, 0.1, 0.09), cols[i], CFrame.new(off + Vector3.new(0, 0.18, 0)), Enum.Material.Neon)
	end
	m.PrimaryPart = body
	return m
end

local function isJoint(d)
	return d:IsA("Motor6D") or d:IsA("AnimationConstraint")
end

local function pose(char)
	if posed[char] then
		return posed[char]
	end
	local p = { joints = {}, off = {}, base = {}, applied = {}, mood = "normal", w = { normal = 1 } }
	local hum = char:FindFirstChildOfClass("Humanoid")
	local r6 = hum and hum.RigType == Enum.HumanoidRigType.R6
	for _, d in char:GetDescendants() do
		if isJoint(d) and (r6 and R6_JOINTS or R15_JOINTS)[d.Name] then
			local side = d.Name:find("Right") and 1 or -1
			local kind = r6 and "R6Shoulder" or d.Name:gsub("^Right", ""):gsub("^Left", "")
			p.joints[d] = { kind, side }
		end
	end
	-- (chacun son rythme : graine tirée du nom, les joueurs côte à côte ne bougent pas en même temps)
	local seed = 0
	for i = 1, #char.Name do
		seed = (seed * 31 + char.Name:byte(i)) % 2147483647
	end
	p.rng = Random.new(seed + math.floor(os.clock() * 1000))
	p.untilT = os.clock() + p.rng:NextNumber(1.5, 3)
	p.pad = makePad()
	p.pad.Parent = workspace
	-- Émoji au-dessus de la tête (rage, victoire)
	local head = char:FindFirstChild("Head")
	if head then
		local bb = Instance.new("BillboardGui")
		bb.Name = "Mood"
		bb.Adornee = head
		bb.Size = UDim2.fromScale(2.2, 2.2)
		bb.StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0)
		bb.LightInfluence = 0
		bb.Enabled = false
		local lbl = Instance.new("TextLabel")
		lbl.Name = "Icon"
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.Position = UDim2.fromScale(0.5, 0.5)
		lbl.TextScaled = true
		lbl.Font = Enum.Font.GothamBold
		lbl.Parent = bb
		bb.Parent = p.pad
		p.bubble = bb
	end
	posed[char] = p
	return p
end

-- Humeur suivante, tirée au sort selon NEXT
local function nextMood(p, now)
	local rule = NEXT[p.mood]
	local total = 0
	for _, wt in rule.to do
		total += wt
	end
	local r = p.rng:NextNumber(0, total)
	local pick = "normal"
	for m, wt in rule.to do
		r -= wt
		if r <= 0 then
			pick = m
			break
		end
	end
	p.mood = pick
	local nr = NEXT[pick]
	p.untilT = now + p.rng:NextNumber(nr.min, nr.max)
	if p.bubble then
		local e = EMOJI[pick]
		p.bubble.Enabled = e ~= nil
		if e then
			p.bubble.Icon.Text = e
			p.bubble.Icon.Size = UDim2.fromScale(0.3, 0.3)
			p.bubble.Icon:TweenSize(UDim2.fromScale(1, 1), Enum.EasingDirection.Out, Enum.EasingStyle.Back, 0.25, true)
		end
	end
end

local function unpose(char)
	local p = posed[char]
	if not p then
		return
	end
	posed[char] = nil
	-- (on remet ce que l'Animator avait mis, s'il n'a pas réécrit depuis)
	for j, applied in p.applied do
		if j.Parent and j.Transform == applied then
			j.Transform = p.base[j]
		end
	end
	if p.pad then
		p.pad:Destroy()
	end
end

-- Juste après l'Animator : Transform = notre rotation × ce que l'animation assise a mis. Si l'Animator
-- n'a pas réécrit l'articulation depuis la dernière image, on repart de sa valeur à lui (pas de cumul).
RunService.PreSimulation:Connect(function()
	for _, p in posed do
		for j, off in p.off do
			if j.Parent then
				local cur = j.Transform
				local base = (p.applied[j] ~= nil and cur == p.applied[j]) and p.base[j] or cur
				local new = off * base
				p.base[j], p.applied[j] = base, new
				j.Transform = new
			end
		end
	end
end)

-- Joueurs assis sur un canapé de jeu en ce moment
local function seatedGamers()
	local list = {}
	local plots = workspace:FindFirstChild("Plots")
	for _, plot in plots and plots:GetChildren() or {} do
		local wing = plot:FindFirstChild("Wing")
		local setup = wing and wing:FindFirstChild("Gaming") and wing.Gaming:FindFirstChild("Setup")
		local seat = setup and setup:FindFirstChild("PracticeSeat")
		local hum = seat and seat:IsA("Seat") and seat.Occupant
		if hum and hum.Parent then
			list[hum.Parent] = true
		end
	end
	-- (combat contre un boss de l'arène : même pose « il joue », 2026-12-03)
	local map = workspace:FindFirstChild("Map")
	local arena = map and map:FindFirstChild("Arena")
	for _, m in arena and arena:GetChildren() or {} do
		local seat = m:FindFirstChild("BossSeat")
		local hum = seat and seat:IsA("Seat") and seat.Occupant
		if hum and hum.Parent then
			list[hum.Parent] = true
		end
	end
	return list
end

local function animate(t)
	local now = seatedGamers()
	for char in posed do
		if not now[char] or not char.Parent then
			unpose(char)
		end
	end
	for char in now do
		local p = pose(char)
		if t >= p.untilT then
			nextMood(p, t)
		end
		-- Fondu entre humeurs (poids qui glissent vers 1 pour l'humeur en cours, 0 pour les autres)
		local dt = math.min(t - (p.last or t), 0.1)
		p.last = t
		local a = 1 - math.exp(-dt * 7)
		for m in MOODS do
			local w = p.w[m] or 0
			w += ((m == p.mood and 1 or 0) - w) * a
			p.w[m] = w > 0.002 and w or nil
		end
		for j, info in p.joints do
			local kind, s = info[1], info[2]
			local x, y, z, ty = 0, 0, 0, 0
			for m, w in p.w do
				local mx, my, mz = MOODS[m](t, kind, s)
				x += mx * w
				y += my * w
				z += mz * w
				if kind == "Root" and BOUNCE[m] then
					ty += BOUNCE[m](t) * w
				end
			end
			p.off[j] = CFrame.new(0, ty, 0) * rad(x, y, z)
		end
		-- Manette entre les deux mains (dans la main droite pendant la victoire, bras écartés)
		local lh = char:FindFirstChild("LeftHand") or char:FindFirstChild("Left Arm")
		local rh = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
		local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
		if p.pad and lh and rh and torso then
			local tip = lh.Name == "Left Arm" and Vector3.new(0, -lh.Size.Y / 2, 0) or Vector3.zero
			local base
			if (p.w.celebrate or 0) > 0.5 then
				base = rh.CFrame * CFrame.new(tip + Vector3.new(0, -0.35, 0)) * CFrame.Angles(math.rad(90), 0, 0)
			else
				local mid = ((lh.CFrame * CFrame.new(tip)).Position + (rh.CFrame * CFrame.new(tip)).Position) / 2
				base = CFrame.new(mid) * torso.CFrame.Rotation * CFrame.Angles(math.rad(35), 0, 0)
			end
			for _, part in p.pad:GetChildren() do
				if part:IsA("BasePart") then -- (pas la bulle d'émoji)
					part.CFrame = base * (part:GetAttribute("Offset") or CFrame.new())
				end
			end
		end
	end
end

-- GAIN AU-DESSUS DE LA TÊTE ------------------------------------------------------------------------------
-- « +61 » + manette (icône r1_vague, celle du compteur en bas à droite et de tout le jeu ; avant : texte
-- « +61 🎮 » du serveur, petit et peu lisible) au-dessus de chaque joueur qui joue sur son canapé (demande de
-- l'auteur 2026-12-03 : plus visible). Gros chiffre vert à contour épais, un peu penché, qui jaillit en rebond,
-- monte puis s'efface ; « LEVEL 13! » en or, plus gros et plus long. Le sien passe devant le décor.
-- Remote PracticePop (serveur → clients) : (joueur, gain, nouveau niveau ou nil).
local POP_GREEN, POP_GOLD = Color3.fromRGB(110, 255, 120), Color3.fromRGB(255, 225, 80)

local function popGain(who, amount, newLevel)
	if typeof(who) ~= "Instance" or not who:IsA("Player") or type(amount) ~= "number" then
		return
	end
	local char = who.Character
	local head = char and char:FindFirstChild("Head")
	local cam = workspace.CurrentCamera
	local dist = head and cam and (cam.CFrame.Position - head.Position).Magnitude or math.huge
	if dist > 90 then
		return
	end
	local level = type(newLevel) == "number" and newLevel or nil
	local text = level and ("LEVEL %d!"):format(level) or "+" .. C.Config.Format(amount)
	local H = level and 2.6 or 2.2 -- hauteur en studs (avant : 1,5)
	local textW = H * 0.62 * #text
	local iconW = level and 0 or H * 1.2
	local W = textW + iconW
	local bb = Instance.new("BillboardGui")
	bb.Name = "PracticePop"
	bb.Adornee = head
	bb.Size = UDim2.new(W, 0, H, 0)
	bb.StudsOffset = Vector3.new(math.random(-6, 6) / 10, 2.2, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 90
	bb.AlwaysOnTop = who == player
	bb.ResetOnSpawn = false
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Rotation = math.random(-7, 7)
	holder.Parent = bb
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = holder
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(textW / W, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = level and POP_GOLD or POP_GREEN
	t.TextXAlignment = level and Enum.TextXAlignment.Center or Enum.TextXAlignment.Right
	t.Parent = holder
	-- contour proportionné à la taille à l'écran (épais de près, fin de loin)
	local pxH = H / (2 * dist * math.tan(math.rad(cam.FieldOfView) / 2)) * cam.ViewportSize.Y
	local stroke = Instance.new("UIStroke")
	stroke.Color = UIKit.Theme.outline
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Thickness = math.clamp(pxH * 0.08, 1.5, 6)
	stroke.Parent = t
	local icon
	if not level then
		icon = Instance.new("ImageLabel")
		icon.BackgroundTransparency = 1
		icon.ScaleType = Enum.ScaleType.Fit
		icon.Image = C.Config.Icons.r1_vague
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.fromScale(textW / W, 0.5)
		icon.Size = UDim2.fromScale(iconW / W, 1.15)
		icon.Parent = holder
	end
	bb.Parent = player:FindFirstChildOfClass("PlayerGui")
	local life = level and 2 or 1.3
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(bb, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = bb.StudsOffset + Vector3.new(0, 3, 0) }):Play()
	task.delay(life - 0.45, function()
		local fade = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(t, fade, { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
		TweenService:Create(scale, fade, { Scale = 0.8 }):Play()
		if icon then
			TweenService:Create(icon, fade, { ImageTransparency = 1 }):Play()
		end
	end)
	Debris:AddItem(bb, life + 0.05)
end

-- BOUTON EXIT --------------------------------------------------------------------------------------------
local exitBtn

local function mySeat()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if seat and seat.Name == "PracticeSeat" then
		return hum, seat
	end
	return nil
end

local function leave()
	local hum, seat = mySeat()
	if not hum then
		return
	end
	hum.Sit = false
	hum.Jump = true
	-- Juste hors du cercle, du côté de la caméra (côté dégagé, le canapé reste en vue)
	local gaming = seat:FindFirstAncestor("Gaming")
	local ring = gaming and gaming:FindFirstChild("SeatRing")
	local disc = ring and ring.PrimaryPart
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local cam = workspace.CurrentCamera
	if disc and hrp and cam then
		local r = ring:GetAttribute("Radius") or C.Config.Practice.ringRadius
		local dir = (cam.CFrame.Position - disc.Position) * Vector3.new(1, 0, 1)
		dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.xAxis
		task.delay(0.1, function()
			if hrp.Parent and not mySeat() then
				local p = disc.Position + dir * (r + 3) + Vector3.new(0, 3.2, 0)
				hrp.CFrame = CFrame.lookAt(p, p + dir)
			end
		end)
	end
end

-- CAMÉRA FIXE SUR LE CANAPÉ (demande de l'auteur 2026-12-03) : assis sur son canapé de jeu, la caméra se place
-- derrière le joueur, en hauteur et un peu de biais, et regarde vers l'écran : il n'a rien à régler, voit son
-- personnage jouer (bras, manette, 😡, 🎉), la télé, et le musée derrière la télé, où il touche les bulles des
-- visiteurs. Arrivée en glissé (0,5 s) ; en se levant, la caméra de Roblox reprend la main. Pas pendant la leçon de
-- la bulle (elle a sa propre caméra).
local SEAT_CAM = "PracticeSeatCamera"
local seatCam -- { t0, from } pendant que la caméra est tenue

local function seatCamGoal(seat)
	local setup = seat:FindFirstAncestor("Setup")
	local screen = setup and setup:FindFirstChild("Screen")
	if not screen then
		return nil
	end
	local fwd = (screen.Position - seat.Position) * Vector3.new(1, 0, 1) -- du canapé vers la télé (et le musée)
	if fwd.Magnitude < 1 then
		return nil
	end
	fwd = fwd.Unit
	-- (réglé en test : de biais à 30°, 17 studs en arrière, 13 de haut ; le joueur reste au-dessus de la barre du
	-- niveau et du EXIT, la télé et les visiteurs du musée au milieu de l'écran)
	local back = CFrame.Angles(0, math.rad(30), 0):VectorToWorldSpace(-fwd)
	local eye = seat.Position + back * 17 + Vector3.new(0, 13, 0)
	return CFrame.lookAt(eye, seat.Position + fwd * 9 + Vector3.new(0, -1, 0))
end

local function updateSeatCam(seat)
	local want = seat ~= nil and not C.wishLesson
	local goal = want and seatCamGoal(seat)
	if goal and not seatCam then
		-- L'étiquette « Upgrade Gaming Setup » du pad, juste à côté de la caméra, couvrirait l'écran : cachée pour lui
		local gaming = seat:FindFirstAncestor("Gaming")
		local pad = gaming and gaming:FindFirstChild("UpgradePad")
		local label = pad and pad:FindFirstChild("PadLabel", true)
		seatCam = { t0 = os.clock(), from = workspace.CurrentCamera.CFrame, label = label, wasOn = label and label.Enabled }
		if label then
			label.Enabled = false
		end
		RunService:BindToRenderStep(SEAT_CAM, Enum.RenderPriority.Camera.Value + 10, function()
			local cam = workspace.CurrentCamera
			local _, s2 = mySeat()
			local g = s2 and seatCamGoal(s2)
			if not g or not seatCam then
				return
			end
			local k = math.clamp((os.clock() - seatCam.t0) / 0.5, 0, 1)
			cam.CFrame = seatCam.from:Lerp(g, 1 - (1 - k) ^ 3)
		end)
	elseif not goal and seatCam then
		if seatCam.label and seatCam.label.Parent then
			seatCam.label.Enabled = seatCam.wasOn ~= false
		end
		seatCam = nil
		RunService:UnbindFromRenderStep(SEAT_CAM)
	end
end

function Gamer.seatCamOn()
	return seatCam ~= nil
end

function Gamer.init(ctx)
	C = ctx
	UIKit = C.UIKit
	exitBtn = UIKit.chunky({
		Name = "Exit", Color = UIKit.Role.danger, AnchorPoint = Vector2.new(0.5, 1), Round = 0.35, StrokePx = 4,
		Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromScale(0.5, 0.13), SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Visible = false, Parent = C.hud,
	})
	UIKit.text({ Text = "EXIT", Outline = true, OutlinePx = 4, Max = 60, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.66), Parent = exitBtn })
	UIKit.minTouch(exitBtn)
	exitBtn.Activated:Connect(leave)
	-- Manette : B = EXIT (quand le bouton est là et qu'aucun menu n'est ouvert)
	C.Gamepad.badge(exitBtn, Enum.KeyCode.ButtonB, { size = 0.55 })
	C.Gamepad.bind("PadExitGaming", { Enum.KeyCode.ButtonB }, function()
		if exitBtn.Visible and C.hud.Visible and not (C.Panels and C.Panels.current()) then
			leave()
			return true
		end
		return false
	end, Enum.ContextActionPriority.Medium.Value)

	task.spawn(function()
		local remote = C.Remotes:WaitForChild("PracticePop", 30)
		if remote then
			remote.OnClientEvent:Connect(function(who, amount, level)
				local ok, err = pcall(popGain, who, amount, level)
				if not ok then
					warn("[Gamer] " .. tostring(err))
				end
			end)
		end
	end)

	-- Barre du niveau d'entraînement, au-dessus du EXIT tant qu'on est assis (demande de l'auteur 2026-12-01) :
	-- « 🎮 Lv 12 » à gauche, barre qui se remplit, « 🍀 +6% » à droite
	local lvlBar = UIKit.new("Frame", {
		Name = "PracticeLevel", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromScale(1.15, 0.075), SizeConstraint = Enum.SizeConstraint.RelativeYY, Visible = false, Parent = C.hud,
	})
	local lvlText = UIKit.text({ Text = "", Outline = true, OutlinePx = 3, Max = 40, TextColor3 = Color3.fromRGB(255, 225, 80),
		TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(0.22, 1), Parent = lvlBar })
	local track = UIKit.new("Frame", { BackgroundColor3 = Color3.fromRGB(25, 30, 45), Position = UDim2.fromScale(0.25, 0.15),
		Size = UDim2.fromScale(0.5, 0.7), Parent = lvlBar })
	UIKit.corner(track, 0.5)
	UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = track })
	local fill = UIKit.new("Frame", { BackgroundColor3 = Color3.fromRGB(110, 255, 120), Size = UDim2.fromScale(0, 1), Parent = track })
	UIKit.corner(fill, 0.5)
	local luckText = UIKit.text({ Text = "", Outline = true, OutlinePx = 3, Max = 40, TextColor3 = Color3.fromRGB(120, 255, 110),
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.78, 0), Size = UDim2.fromScale(0.22, 1), Parent = lvlBar })
	local shownLevel, shownRatio, shownSetup
	local function updateLevel()
		local pr = C.state and C.state.practice
		local points = pr and tonumber(pr.points) or 0
		local setup = pr and (tonumber(pr.sv) or 0) >= 2 and tonumber(pr.setup) or 1
		local level, into, need = C.Config.PracticeLevel(points)
		local ratio = math.clamp(into / need, 0, 1)
		if level ~= shownLevel or setup ~= shownSetup then
			if shownLevel and level ~= shownLevel then
				fill.Size = UDim2.fromScale(0, 1) -- niveau passé : la barre repart de zéro
				UIKit.popIn(lvlText, 0.2)
			elseif shownSetup and setup ~= shownSetup then
				UIKit.popIn(luckText, 0.2) -- installation améliorée : la chance de l'entraînement monte aussitôt
			end
			shownLevel, shownSetup = level, setup
			lvlText.Text = ("🎮 Lv %d"):format(level)
			-- (× le multiplicateur de l'installation, Config.SetupLuckMult)
			local pct = C.Config.PracticeLuck(points, setup) * 100
			luckText.Text = ("🍀 +%s%%"):format(pct % 1 == 0 and ("%d"):format(pct) or ("%.1f"):format(pct))
		end
		if ratio ~= shownRatio then
			shownRatio = ratio
			TweenService:Create(fill, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(ratio, 1) }):Play()
		end
	end

	RunService.RenderStepped:Connect(function()
		local ok, err = pcall(animate, os.clock())
		if not ok then
			warn("[Gamer] " .. tostring(err))
		end
		-- (au-dessus de la barre d'objets, comme le DIG)
		local _, seatPart = mySeat()
		updateSeatCam(seatPart)
		local on = seatPart ~= nil and not C.busy
		if on ~= exitBtn.Visible then
			exitBtn.Visible = on
			lvlBar.Visible = on
			if on then
				UIKit.popIn(exitBtn, 0.2)
			end
		end
		if on then
			updateLevel()
			local place = C.rotateBtn
			local tip = C.rotateTip
			if tip and tip.Visible and tip.AbsoluteSize.Y > 0 then
				place = tip -- (au-dessus de « Press [R] to rotate! »)
			end
			if place and place.Visible and place.AbsoluteSize.Y > 0 then
				-- (objet en main : au-dessus du bouton Rotate)
				exitBtn.Position = UDim2.new(0.5, 0, 0, place.AbsolutePosition.Y - C.gui.AbsolutePosition.Y - 12)
			else
				local hotbar = C.hud:FindFirstChild("Hotbar")
				local h = hotbar and hotbar.Visible and hotbar.AbsoluteSize.Y or 0
				exitBtn.Position = UDim2.new(0.5, 0, 1, -(h + 14 + C.gui.AbsoluteSize.Y * 0.05))
			end
			-- barre du niveau juste au-dessus du EXIT
			local p = exitBtn.Position
			lvlBar.Position = UDim2.new(p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset - exitBtn.AbsoluteSize.Y - 8)
		end
	end)
end

return Gamer
