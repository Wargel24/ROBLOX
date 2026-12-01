--[[
	Gamer : le canapé de la zone gaming, côté client (retour de l'auteur 2026-12-01).
	  • Bouton « EXIT » en bas au centre tant qu'on est assis sur son canapé (avant, seule la touche Espace
	    faisait sortir) : il lève le joueur et le pose juste hors du cercle, côté caméra (sinon le cercle le
	    rassoit au bout de Config.Practice.seatCooldown secondes).
	  • Animation « il joue » : tout joueur assis sur un canapé de jeu (le sien ou celui d'un autre) tient une
	    manette, bras devant lui, pouces qui s'agitent, tête qui suit le jeu. Faite sur chaque client en
	    tournant les articulations juste après l'Animator (Transform, à PreSimulation ; marche avec les
	    Motor6D comme avec les AnimationConstraint des avatars récents) : aucune animation à publier, rien qui
	    passe par le réseau. Dès qu'il se lève, l'Animator reprend la main.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Gamer = {}
local player = Players.LocalPlayer
local C, UIKit

-- Pose : angles en degrés (X, Y, Z) ajoutés par-dessus l'animation assise (R15), réglés en test : mains à
-- hauteur du ventre, 1,2 stud devant, à ±0,6 stud du milieu (Z de l'épaule ramène le bras vers le milieu).
local R15 = {
	RightShoulder = { 15, 20, -30 },
	LeftShoulder = { 15, -20, 30 },
	RightElbow = { 25, 0, 0 },
	LeftElbow = { 25, 0, 0 },
	RightWrist = { -10, 0, 0 },
	LeftWrist = { -10, 0, 0 },
	Neck = { -8, 0, 0 },
}
local R6 = { ["Right Shoulder"] = { 0, 0, 80 }, ["Left Shoulder"] = { 0, 0, -80 } }

local posed = {} -- [character] = { joints = { [joint] = angles }, off = { [joint] = CFrame }, base, applied, pad }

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
	local p = { joints = {}, off = {}, base = {}, applied = {} }
	local hum = char:FindFirstChildOfClass("Humanoid")
	local rig = (hum and hum.RigType == Enum.HumanoidRigType.R6) and R6 or R15
	for _, d in char:GetDescendants() do
		if isJoint(d) and rig[d.Name] then
			p.joints[d] = rig[d.Name]
		end
	end
	p.pad = makePad()
	p.pad.Parent = workspace
	posed[char] = p
	return p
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
		-- Pouces qui s'agitent (rapide, petit), bras qui suivent l'action (lent), tête qui hoche
		local mash = math.sin(t * 19) * 4
		local sway = math.sin(t * 1.7) * 4
		for j, v in p.joints do
			local x, y, z = v[1], v[2], v[3]
			local right = j.Name:find("Right") ~= nil
			if j.Name:find("Wrist") then
				x += right and mash or -mash
			elseif j.Name:find("Shoulder") then
				x += sway * 0.5
				z += (right and 1 or -1) * sway * 0.3
			elseif j.Name == "Neck" then
				x += math.sin(t * 2.3) * 4
				y += math.sin(t * 0.9) * 7
			end
			p.off[j] = rad(x, y, z)
		end
		-- Manette entre les deux mains
		local lh = char:FindFirstChild("LeftHand") or char:FindFirstChild("Left Arm")
		local rh = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
		local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
		if p.pad and lh and rh and torso then
			local tip = lh.Name == "Left Arm" and Vector3.new(0, -lh.Size.Y / 2, 0) or Vector3.zero
			local mid = ((lh.CFrame * CFrame.new(tip)).Position + (rh.CFrame * CFrame.new(tip)).Position) / 2
			local base = CFrame.new(mid) * torso.CFrame.Rotation * CFrame.Angles(math.rad(35), 0, 0)
			for _, part in p.pad:GetChildren() do
				part.CFrame = base * (part:GetAttribute("Offset") or CFrame.new())
			end
		end
	end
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

	RunService.RenderStepped:Connect(function()
		local ok, err = pcall(animate, os.clock())
		if not ok then
			warn("[Gamer] " .. tostring(err))
		end
		-- (au-dessus de la barre d'objets, comme le DIG)
		local on = mySeat() ~= nil and not C.busy
		if on ~= exitBtn.Visible then
			exitBtn.Visible = on
			if on then
				UIKit.popIn(exitBtn, 0.2)
			end
		end
		if on then
			local place = C.placeBtn
			if place and place.Visible and place.AbsoluteSize.Y > 0 then
				-- (objet en main : au-dessus de la rangée Rotate / Place / Cancel)
				exitBtn.Position = UDim2.new(0.5, 0, 0, place.AbsolutePosition.Y - C.gui.AbsolutePosition.Y - 12)
			else
				local hotbar = C.hud:FindFirstChild("Hotbar")
				local h = hotbar and hotbar.Visible and hotbar.AbsoluteSize.Y or 0
				exitBtn.Position = UDim2.new(0.5, 0, 1, -(h + 14 + C.gui.AbsoluteSize.Y * 0.05))
			end
		end
	end)
end

return Gamer
