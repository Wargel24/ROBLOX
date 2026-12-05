--[[
	Build : barre d'objets en bas de l'écran (5 cases, pas de sac : elle se remplit toute seule) et mode « pose ».
	- PC : touches 1 à 5 pour prendre une case, clic pour poser, R pour tourner (90° à chaque appui).
	- Téléphone : toucher une case, le fantôme se place devant le personnage (ou là où on touche le sol),
	  boutons Rotate / Place / Cancel au-dessus de la barre. Pas de glisser-déposer.
	- Une case « objet » se pose sur une place libre du musée (places fixes, cube bleu + invite E, comme les
	  caisses ; Config.TreasureSlots, nombre de places par étage = objets de ses mondes) ;
	  une case « box » se pose sur la zone de dépôt derrière le musée.
	Le serveur revérifie tout (case libre, objet possédé, zone, distance).
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Visuals = require(ReplicatedStorage:WaitForChild("Visuals"))

local Build = {}
local C, UIKit, Config
local player = Players.LocalPlayer

local selected = nil -- numéro de la case tenue
local rot = 0
local ghost, ghostRef
local ghostParts, ghostOk = {}, nil -- pièces du fantôme, teintées vert / rouge (le surlignage seul ne se voyait pas)
local highlight
local target = nil -- { kind, ok, f, x, z } ou nil
local lastTap = nil -- point touché au sol (téléphone)
local bar, slots, actions, hintLabel, waitLabel = nil, {}, nil, nil, nil
local barKey = ""

-- RÉFÉRENCES « i:<id> » / « b:<type> » ----------------------------------------------------
local function parse(ref)
	if type(ref) ~= "string" then
		return nil
	end
	return ref:sub(1, 1), ref:sub(3)
end

local function refAt(slot)
	local st = C.state
	return st and st.hotbar[tostring(slot)]
end

-- Bouton de la première case qui contient un objet (kind "i") ou une caisse ("b") (projecteur du tutoriel)
function Build.slotButton(kind)
	for i = 1, Config.Hotbar.slots do
		if parse(refAt(i)) == kind and slots[i] and slots[i].btn.Visible then
			return slots[i].btn
		end
	end
	return nil
end

function Build.active()
	return selected ~= nil
end

function Build.selectedRef()
	return selected and refAt(selected)
end

-- Case de la barre qui tient cette référence (« i:<id> »), sinon la barre elle-même si elle est visible
-- (carte d'objet qui s'envole vers la barre à l'ouverture d'une box)
function Build.slotFor(ref)
	for i, s in slots do
		if refAt(i) == ref then
			return s.btn
		end
	end
	return bar and bar.Visible and bar or nil
end

-- FANTÔME ---------------------------------------------------------------------------------
-- Objet tenu à la main : une petite copie soudée à la main droite tant que la case est choisie
local held
local function clearHeld()
	if held then
		held:Destroy()
		held = nil
	end
end

local function makeHeld(kind, value)
	clearHeld()
	local char = player.Character
	local hand = char and (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm"))
	if not hand then
		return
	end
	local m
	if kind == "i" then
		local owned = C.state.artifacts[value]
		m = Visuals.item(value, owned and owned.level or 1, { noPedestal = true })
	else
		m = Visuals.box(value)
	end
	local _, size = m:GetBoundingBox()
	local big = math.max(size.X, size.Y, size.Z)
	if big > 0 then
		m:ScaleTo(m:GetScale() * 1.8 / big)
	end
	m.Name = "HeldItem"
	-- Sous la main, un peu devant : comme si le personnage le portait
	local _, size2 = m:GetBoundingBox()
	m:PivotTo(hand.CFrame * CFrame.new(0, -hand.Size.Y / 2 - size2.Y / 2 + 0.2, -0.4))
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = hand
			w.Part1 = d
			w.Parent = d
		elseif d:IsA("ClickDetector") or d:IsA("BillboardGui") then
			d:Destroy()
		end
	end
	m.Parent = char
	held = m
end

local function clearGhost()
	if ghost then
		ghost:Destroy()
	end
	clearHeld()
	ghost, ghostRef, highlight, target = nil, nil, nil, nil
end

local function makeGhost(ref)
	clearGhost()
	local kind, value = parse(ref)
	local m
	if kind == "i" then
		local owned = C.state.artifacts[value]
		m = Visuals.item(value, owned and owned.level or 1)
	elseif kind == "b" then
		m = Visuals.box(value)
	else
		return
	end
	ghostParts, ghostOk = {}, nil
	for _, d in m:GetDescendants() do
		if d.Name == "JumpBlock" then
			d:Destroy() -- (bloc invisible anti-saut des objets posés : rien à montrer dans le fantôme)
		elseif d:IsA("BasePart") then
			d.Transparency = math.max(d.Transparency, 0.35)
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			table.insert(ghostParts, d)
		end
	end
	highlight = Instance.new("Highlight")
	highlight.FillTransparency = 0.3 -- bien vert / bien rouge, même sur le sol blanc du musée
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = m
	m.Name = "PlacementGhost"
	m.Parent = workspace
	ghost, ghostRef = m, ref
	makeHeld(kind, value)
end

-- CIBLAGE ---------------------------------------------------------------------------------
local function myPlot()
	return C.myPlot and C.myPlot()
end

local function storyStep(plot)
	return (plot:GetAttribute("StoryHeight") or 16) + 1
end

-- Surfaces où poser : sols du musée (rez-de-chaussée + étages) ou zone de dépôt des box
local function surfaces(kind)
	local plot = myPlot()
	if not plot then
		return {}
	end
	if kind == "b" then
		local back = plot:FindFirstChild("Backroom")
		return { back and back:FindFirstChild("BoxDeposit") } -- les box ne se posent QUE dans la zone de dépôt
	end
	local list = { plot:FindFirstChild("Floor") }
	local floorsFolder = plot:FindFirstChild("Floors")
	for _, d in floorsFolder and floorsFolder:GetDescendants() or {} do
		if d:IsA("BasePart") and d:GetAttribute("Slab") then
			table.insert(list, d)
		end
	end
	return list
end

local function castRay(origin, dir, kind)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = surfaces(kind)
	params.RespectCanCollide = kind ~= "b" -- les étages au-dessus de nous sont rendus non solides : ignorés
	return workspace:Raycast(origin, dir, params)
end

-- Point visé : souris (PC) ; au téléphone, dernier point touché, sinon devant le personnage
local function aimHit(kind)
	local cam = workspace.CurrentCamera
	if UserInputService.MouseEnabled and not UserInputService.TouchEnabled then
		local m = UserInputService:GetMouseLocation()
		local ray = cam:ViewportPointToRay(m.X, m.Y)
		return castRay(ray.Origin, ray.Direction * 500, kind)
	end
	if lastTap then
		local ray = cam:ScreenPointToRay(lastTap.X, lastTap.Y)
		return castRay(ray.Origin, ray.Direction * 500, kind)
	end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return nil
	end
	local origin = hrp.Position + hrp.CFrame.LookVector * 6 + Vector3.new(0, 2, 0)
	return castRay(origin, Vector3.new(0, -12, 0), kind)
end

-- EMPLACEMENTS DES CAISSES ----------------------------------------------------------------
-- free[i] = true si l'emplacement i est ouvert et vide ; locked[i] = true s'il n'est pas encore ouvert
function Build.depositFree()
	local plot = myPlot()
	local zone = plot and plot:FindFirstChild("Backroom") and plot.Backroom:FindFirstChild("BoxDeposit")
	local free, locked = {}, {}
	if not zone then
		return free, locked
	end
	local open = C.state and C.state.depositMax or Config.Deposit.max
	local taken = {}
	local folder = plot.Backroom:FindFirstChild("Deposits")
	for _, m in folder and folder:GetChildren() or {} do
		local p = zone.CFrame:PointToObjectSpace(m:GetPivot().Position)
		for i, s in Config.DepositSlots() do
			if math.abs(p.X - s.x) < 1 and math.abs(p.Z - s.z) < 1 then
				taken[i] = true
			end
		end
	end
	for i in Config.DepositSlots() do
		if i > open then
			locked[i] = true
		elseif not taken[i] then
			free[i] = true
		end
	end
	return free, locked
end

-- Caisse en main : un cube blanc sur chaque emplacement libre (invite E / bouton au téléphone pour y poser
-- la caisse), cube gris + 🔒 sur ceux pas encore ouverts. Rien sur les emplacements déjà pris.
local markers, markersKey = nil, ""
local dropAt -- défini plus bas
-- Toucher / cliquer un cube pose l'objet (plus de boutons Place et Cancel, retour de l'auteur 2026-12-02) :
-- spotActions[cube] = ce qui pose l'objet tenu sur ce cube. Au téléphone, l'invite de Roblox n'est plus
-- dessinée (style Custom : elle cachait l'endroit) ; elle reste pour la touche E sur PC.
local clickAt -- défini plus bas
local spotActions = {} -- (pas de table faible : Roblox y efface les Instances encore vivantes)
local TOUCH = UserInputService.TouchEnabled
-- Invite de Roblox dessinée (touche E / bouton X) sauf au doigt sans manette
local function promptHidden()
	return TOUCH and not (C and C.Gamepad and C.Gamepad.active())
end
local function clearMarkers()
	if markers then
		for _, c in markers:GetChildren() do
			spotActions[c] = nil
		end
		markers:Destroy()
	end
	markers, markersKey = nil, ""
end

local function updateMarkers()
	local plot = myPlot()
	local zone = plot and plot:FindFirstChild("Backroom") and plot.Backroom:FindFirstChild("BoxDeposit")
	if not zone then
		clearMarkers()
		return
	end
	local free, locked = Build.depositFree()
	local parts = {}
	for i in Config.DepositSlots() do
		table.insert(parts, free[i] and "f" or (locked[i] and "l" or "x"))
	end
	local key = table.concat(parts)
	if markers and key == markersKey then
		return
	end
	clearMarkers()
	markersKey = key
	markers = Instance.new("Folder")
	markers.Name = "CrateSpots"
	local SIZE = 4.6
	for i, s in Config.DepositSlots() do
		if free[i] or locked[i] then
			local p = Instance.new("Part")
			p.Name = "Spot" .. i
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Transparency = 1
			p.Size = Vector3.new(SIZE, SIZE, SIZE)
			p.CFrame = zone.CFrame * CFrame.new(s.x, zone.Size.Y / 2 + SIZE / 2, s.z)
			local box = Instance.new("SelectionBox")
			box.Adornee = p
			box.LineThickness = 0.1
			box.Color3 = free[i] and Color3.new(1, 1, 1) or Color3.fromRGB(120, 120, 130)
			box.SurfaceTransparency = 1
			box.Parent = p
			if free[i] then
				local prompt = Instance.new("ProximityPrompt")
				prompt.ActionText = "Drop"
				prompt.ObjectText = ""
				prompt.KeyboardKeyCode = Enum.KeyCode.E
				prompt.HoldDuration = Config.HoldTime
				prompt.MaxActivationDistance = 9
				prompt.RequiresLineOfSight = false
				if promptHidden() then
					prompt.Style = Enum.ProximityPromptStyle.Custom
				end
				prompt.Parent = p
				prompt.Triggered:Connect(function()
					dropAt(s.x, s.z)
				end)
				spotActions[p] = function()
					dropAt(s.x, s.z)
				end
			else
				local bb = Instance.new("BillboardGui")
				bb.Size = UDim2.fromScale(2.4, 2.4)
				bb.LightInfluence = 0
				bb.MaxDistance = 80
				bb.Parent = p
				local t = Instance.new("TextLabel")
				t.BackgroundTransparency = 1
				t.Size = UDim2.fromScale(1, 1)
				t.TextScaled = true
				t.Text = "🔒"
				t.Parent = bb
			end
			p.Parent = markers
		end
	end
	markers.Parent = workspace
end

-- PLACES DES TRÉSORS ------------------------------------------------------------------------
-- Étage où se trouve le personnage (0 = rez-de-chaussée), d'après sa hauteur dans son musée
local function playerFloor(plot)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local floor = plot and plot:FindFirstChild("Floor")
	if not hrp or not floor then
		return 0
	end
	local lp = floor.CFrame:PointToObjectSpace(hrp.Position)
	return math.max(0, math.floor((lp.Y - floor.Size.Y / 2) / storyStep(plot)))
end

-- free[i] = true si la place i de l'étage f est libre
local function treasureFree(f)
	local free = {}
	local st = C.state
	for i, sl in Config.TreasureSlots(f) do
		free[i] = true
		for _, p in st and st.placed or {} do
			if p.f == f and p.x == sl.x and p.z == sl.z then
				free[i] = nil
			end
		end
	end
	return free
end

-- Trésor en main : un cube bleu sur chaque place libre de l'étage où l'on est (invite E / bouton au
-- téléphone pour l'y poser). Rien sur les places prises.
local tMarkers, tMarkersKey = nil, ""
local placeAt -- défini plus bas
local function clearTreasureMarkers()
	if tMarkers then
		for _, c in tMarkers:GetChildren() do
			spotActions[c] = nil
		end
		tMarkers:Destroy()
	end
	tMarkers, tMarkersKey = nil, ""
end

local function updateTreasureMarkers()
	local plot = myPlot()
	local floor = plot and plot:FindFirstChild("Floor")
	if not floor or not C.state then
		clearTreasureMarkers()
		return
	end
	local f = playerFloor(plot)
	if f > C.state.prestige then
		clearTreasureMarkers()
		return
	end
	local free = treasureFree(f)
	local parts = { tostring(f) }
	for i in Config.TreasureSlots(f) do
		table.insert(parts, free[i] and "f" or "x")
	end
	local key = table.concat(parts)
	if tMarkers and key == tMarkersKey then
		return
	end
	clearTreasureMarkers()
	tMarkersKey = key
	tMarkers = Instance.new("Folder")
	tMarkers.Name = "TreasureSpots"
	local SIZE = Config.Pedestal.size + 0.6
	for i, sl in Config.TreasureSlots(f) do
		if free[i] then
			local p = Instance.new("Part")
			p.Name = "Spot" .. i
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Transparency = 1
			p.Size = Vector3.new(SIZE, SIZE, SIZE)
			p.CFrame = floor.CFrame * CFrame.new(sl.x, floor.Size.Y / 2 + f * storyStep(plot) + SIZE / 2, sl.z)
			local box = Instance.new("SelectionBox")
			box.Adornee = p
			box.LineThickness = 0.14
			box.Color3 = Color3.fromRGB(40, 160, 255) -- (bleu : un cube blanc disparaissait sur le sol blanc du musée)
			box.SurfaceTransparency = 0.85
			box.SurfaceColor3 = Color3.fromRGB(40, 160, 255)
			box.Parent = p
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Place"
			prompt.ObjectText = ""
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.HoldDuration = Config.HoldTime
			prompt.MaxActivationDistance = 9
			prompt.RequiresLineOfSight = false
			if promptHidden() then
				prompt.Style = Enum.ProximityPromptStyle.Custom
			end
			prompt.Parent = p
			prompt.Triggered:Connect(function()
				placeAt(f, sl.x, sl.z)
			end)
			spotActions[p] = function()
				placeAt(f, sl.x, sl.z)
			end
			p.Parent = tMarkers
		end
	end
	tMarkers.Parent = workspace
end

-- Place libre la plus proche du personnage, sur son étage (ou au rez-de-chaussée s'il est verrouillé / plein) :
-- { kind = "i", ok, f, x, z } ou nil s'il n'y a plus aucune place libre
function Build.fallbackTreasureTarget()
	local plot = myPlot()
	local floor = plot and plot:FindFirstChild("Floor")
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not floor or not hrp or not C.state then
		return nil
	end
	local loc = floor.CFrame:PointToObjectSpace(hrp.Position)
	local here = playerFloor(plot)
	local floors = { here <= C.state.prestige and here or 0 }
	for f = 0, C.state.prestige do
		if f ~= floors[1] then
			table.insert(floors, f)
		end
	end
	for _, f in floors do
		local free = treasureFree(f)
		local x, z, best = nil, nil, math.huge
		for i, sl in Config.TreasureSlots(f) do
			local d = math.abs(sl.x - loc.X) + math.abs(sl.z - loc.Z)
			if free[i] and d < best then
				x, z, best = sl.x, sl.z, d
			end
		end
		if x then
			return { kind = "i", ok = true, f = f, x = x, z = z }
		end
	end
	return nil
end

local function snap(v, step)
	return math.floor(v / step + 0.5) * step
end

local function computeTarget(kind)
	local hit = aimHit(kind)
	local plot = myPlot()
	if not hit or not plot or not plot:FindFirstChild("Floor") or not plot:FindFirstChild("Backroom") then
		return nil
	end
	local st = C.state
	if kind == "i" then
		local f = hit.Instance:GetAttribute("Slab") or 0
		local loc = plot.Floor.CFrame:PointToObjectSpace(hit.Position)
		-- Le trésor va sur la place libre la plus proche du point visé (places fixes, comme les caisses)
		local free = treasureFree(f)
		local x, z, best = nil, nil, math.huge
		for i, sl in Config.TreasureSlots(f) do
			local d = math.abs(sl.x - loc.X) + math.abs(sl.z - loc.Z)
			if free[i] and d < best then
				x, z, best = sl.x, sl.z, d
			end
		end
		local why = nil
		if f > st.prestige then
			why = "This floor is locked!"
		elseif not x then
			why = #Config.TreasureSlots(f) == 0 and "No spot on this floor!" or "This floor is full: Store or Sell a treasure!"
		end
		if not x then
			x, z = snap(loc.X, 4), snap(loc.Z, 4)
		end
		local cf = plot.Floor.CFrame * CFrame.new(x, plot.Floor.Size.Y / 2 + f * storyStep(plot), z)
		return { kind = "i", ok = why == nil, why = why, f = f, x = x, z = z, cf = cf }
	else
		local zone = plot.Backroom:FindFirstChild("BoxDeposit")
		if not zone then
			return nil
		end
		-- La caisse va sur l'emplacement libre (et ouvert) le plus proche du point visé
		local loc = zone.CFrame:PointToObjectSpace(hit.Position)
		local free = Build.depositFree()
		local x, z, best = nil, nil, math.huge
		for i, s in Config.DepositSlots() do
			local d = math.abs(s.x - loc.X) + math.abs(s.z - loc.Z)
			if free[i] and d < best then
				x, z, best = s.x, s.z, d
			end
		end
		local why = nil
		if math.abs(loc.Z) > zone.Size.Z / 2 or math.abs(loc.X) > zone.Size.X / 2 then
			why = "Put it on the blue CRATE DROP zone!"
		elseif not x then
			why = "Your drop zone is full: open a crate first!"
		end
		if not x then
			x, z = 0, 0
		end
		return { kind = "b", ok = why == nil, why = why, x = x, z = z, cf = zone.CFrame * CFrame.new(x, zone.Size.Y / 2, z) }
	end
end

-- ACTIONS ---------------------------------------------------------------------------------
local baseHint = "" -- consigne normale ; remplacée par la raison du refus quand le fantôme est rouge
local BAD = Color3.fromRGB(255, 120, 110)
local function hint(text)
	baseHint = text
	if hintLabel then
		hintLabel.Text = text
		hintLabel.TextColor3 = Color3.new(1, 1, 1)
	end
end

-- Zone où l'on pose ce type de case : dépôt des box, ou salle du musée (même emprise à chaque étage)
local function zoneFor(kind)
	local plot = myPlot()
	if not plot then
		return nil
	end
	if kind == "b" then
		local back = plot:FindFirstChild("Backroom")
		return back and back:FindFirstChild("BoxDeposit")
	end
	return plot:FindFirstChild("Floor")
end

local function insideZone(part, margin)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not part or not hrp then
		return false
	end
	local p = part.CFrame:PointToObjectSpace(hrp.Position)
	return math.abs(p.X) <= part.Size.X / 2 + margin and math.abs(p.Z) <= part.Size.Z / 2 + margin
end

local autoZone = nil -- zone qui a mis la case en main toute seule (on la lâche en sortant de cette zone)

function Build.deselect()
	selected = nil
	lastTap = nil
	autoZone = nil
	clearGhost()
	Build.refresh()
	if C.onBuildChanged then
		C.onBuildChanged()
	end
end

-- Annulé par le joueur (bouton Cancel, Échap) : pas de reprise automatique tant qu'il reste dans la zone
local dismissedZone = nil
local function cancelByPlayer()
	if selected then
		dismissedZone = zoneFor(parse(refAt(selected)))
	end
	Build.deselect()
end

function Build.select(slot)
	if C.busy or not C.state then
		return
	end
	if selected == slot then
		Build.deselect()
		return
	end
	local ref = refAt(slot)
	if not ref then
		selected = nil
		clearGhost()
		Build.refresh()
		return
	end
	-- Doublon d'un trésor déjà exposé : un seul exemplaire par trésor (2026-12-03), il se vend au stand Sell
	local kind, value = parse(ref)
	if kind == "i" and C.isSpare and C.isSpare(C.state, value) then
		UIKit.sound("ui")
		if C.bigMessage then
			C.bigMessage("Go sell it at the shop!")
		end
		return
	end
	selected = slot
	rot = 0
	lastTap = nil
	autoZone = nil
	UIKit.sound("ui")
	makeGhost(ref)
	Build.refresh()
	if C.onBuildChanged then
		C.onBuildChanged()
	end
end

-- Prend en main la 1re case de la barre qui tient ce genre d'objet ("b" = caisse, "i" = trésor). Vrai si c'est fait.
function Build.selectKind(kind)
	for i = 1, Config.Hotbar.slots do
		if parse(refAt(i)) == kind then
			if selected ~= i then
				Build.select(i)
			end
			return selected == i
		end
	end
	return false
end

function Build.rotate()
	if not selected or parse(refAt(selected)) ~= "i" then
		return -- une box ne se tourne pas
	end
	rot = (rot + 1) % 4
	UIKit.sound("tick", 1, 0.45)
end

function Build.confirm()
	if not selected or C.busy then
		return
	end
	local ref = refAt(selected)
	local kind, value = parse(ref)
	if not kind then
		return
	end
	local t = target
	if not t and kind == "i" then
		-- Rien de visé (ex. dans l'arrière-boutique juste après l'ouverture de la caisse, où le tutoriel montre
		-- le bouton Place) : le trésor va sur la place libre la plus proche de l'étage où l'on est (sinon du
		-- rez-de-chaussée). Plus de bouton Place qui ne fait rien (les bandeaux d'erreur n'affichent plus rien).
		-- (variable locale : `target` sert aussi au fantôme, qui a besoin de sa position `cf`)
		t = Build.fallbackTreasureTarget()
	end
	if not t then
		C.toast(kind == "b" and "Put it on the blue CRATE DROP zone!" or "Put it on your museum floor!", "error")
		return
	end
	if not t.ok then
		C.toast(t.why or (kind == "b" and "You can't drop a crate here" or "You can't place it here"), "error")
		return
	end
	if kind == "b" then
		dropAt(t.x, t.z)
		return
	end
	local ok, msg = C.Remotes.PlaceItem:InvokeServer(value, t.f, t.x, t.z, rot)
	if ok then
		UIKit.sound("place", 1, 0.75)
		if kind == "i" then
			Build.deselect() -- l'objet est posé : la case se vide
		end
	elseif msg then
		C.toast(msg, "error")
	end
end

-- Pose la caisse tenue sur l'emplacement (x, z) (cube blanc, invite E ou bouton Place)
local dropping = false
function dropAt(x, z)
	if not selected or C.busy or dropping then
		return
	end
	local kind, value = parse(refAt(selected))
	if kind ~= "b" then
		return
	end
	dropping = true
	local ok, msg = C.Remotes.DropBox:InvokeServer(value, x, z)
	dropping = false
	if ok then
		UIKit.sound("place", 1, 0.75)
		markersKey = "" -- l'emplacement est pris : les cubes se redessinent
	elseif msg then
		C.toast(msg, "error")
	end
end

-- Pose le trésor tenu sur la place (f, x, z) (cube bleu, invite E)
local placing = false
function placeAt(f, x, z)
	if not selected or C.busy or placing then
		return
	end
	local kind, value = parse(refAt(selected))
	if kind ~= "i" then
		return
	end
	placing = true
	local ok, msg = C.Remotes.PlaceItem:InvokeServer(value, f, x, z, rot)
	placing = false
	if ok then
		UIKit.sound("place", 1, 0.75)
		tMarkersKey = ""
		Build.deselect()
	elseif msg then
		C.toast(msg, "error")
	end
end

-- BARRE -----------------------------------------------------------------------------------
-- Exemplaires de l'objet `id` dans l'inventaire (plus d'un : objet au max, BoxService.Grant)
local function copiesOf(st, id)
	local n = 0
	for _, v in st.inventory or {} do
		if v == id then
			n += 1
		end
	end
	return n
end

local function slotVisual(i)
	local s = slots[i]
	local st = C.state
	local ref = refAt(i)
	local kind, value = parse(ref)
	for _, c in s.content:GetChildren() do
		c:Destroy()
	end
	local color -- (rareté de ce que contient la case ; nil = case vide)
	if kind == "i" and Config.ArtifactsById[value] then
		local def = Config.ArtifactsById[value]
		color = Config.Rarity[def.rarity].color
		UIKit.image({ Image = UIKit.icon(value), Position = UDim2.fromScale(0.08, 0.02), Size = UDim2.fromScale(0.84, 0.72), Parent = s.content })
		local lv = st.artifacts[value] and st.artifacts[value].level or 1
		-- Doublon d'un trésor déjà exposé (C.isSpare) : « SELL » en or au lieu du niveau (il se vend au stand Sell)
		local spare = C.isSpare and C.isSpare(st, value)
		UIKit.text({
			Text = spare and "SELL" or ("Lv " .. lv), Outline = true, Max = 18, TextColor3 = spare and Color3.fromRGB(255, 225, 60) or nil,
			Position = UDim2.fromScale(0.05, 0.62), Size = UDim2.fromScale(0.9, 0.27), Parent = s.content,
		})
		local n = copiesOf(st, value)
		if n > 1 then
			-- (le trésor et son doublon au max dans la barre : « ×2 » en haut à droite, comme le nombre de caisses)
			UIKit.text({ Text = "×" .. n, Outline = true, Max = 18, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.3, 0), Size = UDim2.fromScale(0.65, 0.3), Parent = s.content })
		end
	elseif kind == "b" and Config.Boxes[(Config.ParseBoxKey(value))] then
		local boxKind, region = Config.ParseBoxKey(value)
		color = Config.Rarity[Config.Boxes[boxKind].rarity].color
		local img = UIKit.image({ Image = UIKit.icon("box_" .. boxKind), Position = UDim2.fromScale(0.08, 0.02), Size = UDim2.fromScale(0.84, 0.72), Parent = s.content })
		-- Numéro du monde d'origine, en noir sur la caisse (comme la caisse 3D)
		UIKit.text({ Text = tostring(region), TextColor3 = Color3.new(0, 0, 0), Max = 40, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.42, 0.58), Size = UDim2.fromScale(0.5, 0.5), Parent = img })
		UIKit.text({ Text = "×" .. (st.boxes[value] or 0), Outline = true, Max = 20, Position = UDim2.fromScale(0.05, 0.6), Size = UDim2.fromScale(0.9, 0.29), Parent = s.content })
	end
	-- Case = carte sombre qui prend la couleur de la rareté vers le bas + barre de la rareté (comme la roulette,
	-- choix de l'auteur 2026-12-03)
	UIKit.fade(s.btn, ref and 0 or 0.35)
	UIKit.rarityButton(s.btn, color)
	s.stroke.Color = selected == i and Color3.new(1, 1, 1) or UIKit.Theme.outline
	s.stroke.Thickness = UIKit.px(selected == i and 5 or 3)
	UIKit.getScale(s.btn).Scale = selected == i and 1.1 or 1
end

function Build.refresh()
	if not bar or not C.state then
		return
	end
	local st = C.state
	-- La case tenue a changé : une caisse posée qui était la dernière de son type passe la main à la caisse suivante de
	-- la barre, même d'un autre monde (retour de l'auteur 2026-12-03 : seule une caisse du même monde était reprise) ;
	-- sinon une case vidée (objet posé ailleurs, plus aucune caisse) est lâchée
	if selected and ghostRef ~= refAt(selected) then
		local heldBox = parse(ghostRef) == "b"
		local nextBox
		if heldBox then
			for i = 0, Config.Hotbar.slots do
				local slot = i == 0 and selected or i -- (la même case d'abord, si une caisse l'a déjà reprise)
				if parse(refAt(slot)) == "b" then
					nextBox = slot
					break
				end
			end
		end
		if nextBox then
			selected = nextBox
			makeGhost(refAt(nextBox))
		elseif heldBox or not refAt(selected) then
			selected = nil
			clearGhost()
		else
			makeGhost(refAt(selected))
		end
	end
	bar.Visible = st.tutorial >= 1
	-- Pas de sac : ce qui ne tient pas dans les 5 cases attend qu'une case se libère
	local shown = {}
	for _, r in st.hotbar do
		shown[r] = true
	end
	local waiting = 0
	for _, id in st.inventory do
		if not shown["i:" .. id] then
			waiting += 1
		end
	end
	for kind, n in st.boxes do
		if n > 0 and not shown["b:" .. kind] then
			waiting += 1
		end
	end
	waitLabel.Visible = waiting > 0 and bar.Visible
	waitLabel.Text = ("+%d waiting"):format(waiting)
	local parts = { tostring(selected), tostring(C.nextAction) }
	for i = 1, Config.Hotbar.slots do
		local ref = refAt(i)
		local kind, value = parse(ref)
		local extra = kind == "b" and (st.boxes[value] or 0) or (kind == "i" and st.artifacts[value] and (st.artifacts[value].level .. "x" .. copiesOf(st, value)) or "")
		table.insert(parts, tostring(ref) .. ":" .. tostring(extra))
	end
	local key = table.concat(parts, "|")
	if key ~= barKey then
		barKey = key
		for i = 1, Config.Hotbar.slots do
			slotVisual(i)
		end
	end
	-- Un seul signal : la case utile pulse (objet à poser ou box à déposer)
	local pulseSlot
	if not selected then
		for i = 1, Config.Hotbar.slots do
			local kind = parse(refAt(i))
			if (C.nextAction == "inventory" and kind == "i") or (C.nextAction == "box" and kind == "b") then
				pulseSlot = i
				break
			end
		end
	end
	for i = 1, Config.Hotbar.slots do
		UIKit.pulse(slots[i].btn, i == pulseSlot)
	end
	actions.Visible = selected ~= nil
	if C.rotateBtn then
		-- Box : pas de Rotate (seul bouton qui reste : on pose en touchant le cube, on annule en touchant à côté)
		-- Ordinateur : seul « Press [R] to rotate! » reste (ni bouton Rotate ni consigne ✨ ➡️ ⬜ [E] ;
		-- demande de l'auteur 2026-12-03) ; téléphone : le bouton, pas de touche R
		local holdingItem = selected ~= nil and parse(refAt(selected)) == "i"
		local pcOnly = (UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled) or C.Gamepad.active()
		C.rotateBtn.Visible = holdingItem and not pcOnly
		local tip = C.rotateTip
		if tip then
			-- (à la place du bouton quand il est caché, sinon au-dessus de la consigne)
			tip.Position = pcOnly and UDim2.fromScale(0.5, 1) or UDim2.new(0.5, 0, -0.55, -14)
		end
		if tip and tip.Visible ~= holdingItem then
			tip.Visible = holdingItem
			if tip.Visible then
				UIKit.popIn(tip, 0.2)
			end
		end
	end
	if selected then
		local kind = parse(refAt(selected))
		local pad = C.Gamepad.active() -- (manette : l'invite de Roblox montre déjà le bouton X)
		local pc = pad or (UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled)
		if kind == "b" then
			-- Taux de drop toujours affichés quand on tient une box (garde-fou public jeune ; le sac qui
			-- les montrait a été retiré)
			local _, value = parse(refAt(selected))
			local st = C.state
			local luck = st and st.effects and st.effects.luck or 0
			local boxKind, region = Config.ParseBoxKey(value)
			hint("📦 ➡️ ⬜" .. (pad and "" or pc and "  [E]" or "  ✋") .. "\n" .. Config.BoxOddsText(boxKind, luck, region))
		elseif pc then
			hint("") -- (ordinateur : « Press [R] to rotate! » suffit)
		else
			hint("✨ ➡️ ⬜  ✋")
		end
	end
end

-- Cube (place libre) sous le rayon : le plus proche de la caméra parmi ceux que le rayon frôle
local function spotAt(ray)
	local dir = ray.Direction.Unit
	local best, bestT = nil, math.huge
	for _, folder in { markers, tMarkers } do
		for _, p in folder and folder:GetChildren() or {} do
			if spotActions[p] then
				local v = p.Position - ray.Origin
				local t = v:Dot(dir)
				if t > 0 and t < bestT and (v - dir * t).Magnitude < p.Size.X * 0.8 then
					best, bestT = p, t
				end
			end
		end
	end
	return best
end

-- Toucher (téléphone) dans le monde, objet en main : sur un cube, c'est l'appui long qui pose ; à côté = lâcher
function clickAt(ray)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500)
	local m = hit and hit.Instance:FindFirstAncestorWhichIsA("Model")
	if m and m:FindFirstChild("BoxClick") then
		return -- (toucher une caisse déposée : c'est pour l'ouvrir)
	end
	if not spotAt(ray) then
		cancelByPlayer()
	end
end

-- APPUI LONG (demande de l'auteur 2026-12-02 ; d'abord au téléphone, puis aussi à l'ordinateur) : rester appuyé
-- Config.HoldTime s (doigt ou clic gauche) sur le cube pour y poser le trésor ou la caisse, ou sur une caisse prête
-- du dépôt pour l'ouvrir ; une barre se remplit au-dessus. Lâcher ou glisser le doigt annule.
-- (1,5 s jugé trop long : 0,8 s, retour de l'auteur 2026-12-02)
local hold = nil -- { input, spot, t0, start, bb, fill, action, needSelected }
local function endHold()
	if hold and hold.bb then
		hold.bb:Destroy()
	end
	hold = nil
end
local function startHold(input, spot, action, needSelected)
	endHold()
	local bb = Instance.new("BillboardGui")
	bb.Name = "HoldBar"
	bb.Adornee = spot
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(110, 22)
	local top = spot:IsA("Model") and (spot:GetAttribute("Height") or spot:GetExtentsSize().Y) or spot.Size.Y
	bb.StudsOffsetWorldSpace = Vector3.new(0, top / 2 + 1.5, 0)
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
	back.BorderSizePixel = 0
	back.Parent = bb
	UIKit.corner(back, 0.5)
	UIKit.stroke(back, Color3.new(1, 1, 1), 2)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.fromRGB(60, 230, 90)
	fill.BorderSizePixel = 0
	fill.Parent = back
	UIKit.corner(fill, 0.5)
	bb.Parent = player.PlayerGui
	hold = { input = input, spot = spot, t0 = os.clock(), start = input.Position, bb = bb, fill = fill, action = action, needSelected = needSelected }
	UIKit.sound("tick", 1, 0.3)
end

function Build.init(ctx)
	C = ctx
	UIKit, Config = C.UIKit, C.Config
	local compact = UIKit.compact()
	local n = Config.Hotbar.slots
	-- Collée au bas de l'écran, au centre (le joystick est à gauche, le saut à droite).
	bar = UIKit.new("Frame", {
		Name = "Hotbar", BackgroundColor3 = Color3.fromRGB(35, 40, 60), BackgroundTransparency = 0.2, -- (fond de la roulette)
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -2), SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Visible = false, Parent = C.hud,
	})
	-- Taille recalculée quand l'écran change : au démarrage la caméra donne une taille provisoire (PC), et la barre
	-- restait petite sur iPhone (~38 pt de haut). Téléphone : 19 % de la hauteur (≈ +50 %, retour de l'auteur
	-- 2026-12-02 : cases dures à toucher) ; PC / tablette : comme avant.
	local function sizeBar()
		local h = UIKit.compact() and 0.19 or 0.12 * UIKit.touchScale()
		bar.Size = UDim2.fromScale(h * (n * 0.118 + 0.03) / 0.12, h)
	end
	sizeBar()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(sizeBar)
	end
	UIKit.corner(bar, 0.22)
	UIKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0.012, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = bar,
	})
	for i = 1, n do
		local b, stroke = UIKit.chunky({ Name = "Slot" .. i, Color = Color3.fromRGB(42, 46, 69), Size = UDim2.fromScale(0.86, 0.86), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = i, Round = 0.2, Parent = bar })
		local content = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = b })
		UIKit.text({ Text = tostring(i), Outline = true, Max = 16, Position = UDim2.fromScale(0.04, 0.02), Size = UDim2.fromScale(0.3, 0.3), ZIndex = 3, Parent = b })
		slots[i] = { btn = b, stroke = stroke, content = content }
		b.Activated:Connect(function()
			Build.select(i)
		end)
	end

	-- « +N waiting » à droite de la barre
	waitLabel = UIKit.text({
		Text = "", Outline = true, Max = 22, AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromScale(0.2, 0.06),
		TextXAlignment = Enum.TextXAlignment.Left, Visible = false, Parent = C.hud,
	})
	local function placeWait()
		-- (manette : un peu plus loin, l'icône RB est collée à la barre)
		local pad = C.Gamepad.active() and bar.AbsoluteSize.Y * 0.55 or 0
		waitLabel.Position = UDim2.new(0.5, bar.AbsoluteSize.X / 2 + 8 + pad, 1, -2 - bar.AbsoluteSize.Y / 2)
	end
	C.Gamepad.Changed:Connect(placeWait)
	bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeWait)
	placeWait()

	-- Boutons du mode pose, juste au-dessus de la barre
	actions = UIKit.new("Frame", {
		Name = "PlaceActions", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.fromScale(0.9, compact and 0.12 or 0.09), SizeConstraint = Enum.SizeConstraint.RelativeYY, Visible = false, Parent = C.hud,
	})
	-- (les boutons gardent 44 px au moins et grandissent vers le haut : ils ne couvrent plus la barre,
	-- retour de l'auteur 2026-12-02 sur iPhone)
	local function placeAbove()
		actions.Position = UDim2.new(0.5, 0, 1, -(bar.AbsoluteSize.Y + 2 + 12))
	end
	bar:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeAbove)
	actions:GetPropertyChangedSignal("Visible"):Connect(placeAbove)
	placeAbove()
	local rotateBtn = UIKit.roleButton({ Name = "Rotate", Role = "go", Text = "🔃 Rotate", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(0.3, 1), Parent = actions })
	UIKit.minTouch(rotateBtn)
	rotateBtn.Activated:Connect(Build.rotate)
	C.rotateBtn = rotateBtn
	hintLabel = UIKit.text({
		Text = "", Outline = true, Max = 22, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -6),
		Size = UDim2.new(1.4, 0, 0.55, 0), Parent = actions,
	})
	-- « Press [R] to rotate! » au-dessus de la consigne (clavier seulement ; demande de l'auteur 2026-12-03 :
	-- gros texte blanc à contour, touche R dessinée en carré sombre arrondi au milieu de la phrase)
	-- (manette : même phrase, l'icône du bouton Y à la place de la touche R)
	if UserInputService.KeyboardEnabled or UserInputService.GamepadEnabled then
		local h = UIKit.textPx(54)
		local tip = UIKit.new("Frame", {
			Name = "RotateTip", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, -0.55, -14), Size = UDim2.fromOffset(0, h), AutomaticSize = Enum.AutomaticSize.X,
			Visible = false, Parent = actions,
		})
		UIKit.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, math.floor(h * 0.4)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tip,
		})
		local function word(text, order)
			UIKit.text({
				Text = text, Outline = true, OutlinePx = 4.5, Max = 80, TextScaled = false, TextSize = math.floor(h * 0.85), LayoutOrder = order,
				Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, NoGlyph = true, Parent = tip,
			})
		end
		word("Press", 1)
		local key = UIKit.new("Frame", {
			Name = "KeyR", BackgroundColor3 = Color3.fromRGB(38, 38, 42), Size = UDim2.fromOffset(h, h), LayoutOrder = 2, Parent = tip,
		})
		UIKit.corner(key, 0.22)
		UIKit.stroke(key, Color3.fromRGB(20, 20, 24), UIKit.px(2))
		-- (léger dégradé : haut un peu plus clair, comme une touche)
		UIKit.new("UIGradient", {
			Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(175, 175, 180)), Parent = key,
		})
		local keyR = UIKit.text({
			Text = "R", Max = 80, TextScaled = false, TextSize = math.floor(h * 0.6), TextColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromScale(1, 1), NoGlyph = true, Parent = key,
		})
		local padY = C.Gamepad.badge(key, Enum.KeyCode.ButtonY, { size = 1.15, anchor = Vector2.new(0.5, 0.5), position = UDim2.fromScale(0.5, 0.5) })
		local function keyLook()
			local pad = C.Gamepad.active()
			keyR.Visible = not pad
			key.BackgroundTransparency = pad and 1 or 0
			local st = key:FindFirstChildOfClass("UIStroke")
			if st then
				st.Enabled = not pad
			end
			padY.Visible = pad
		end
		keyLook()
		C.Gamepad.Changed:Connect(function()
			keyLook()
			Build.refresh()
		end)
		word("to rotate!", 3)
		C.rotateTip = tip
	end

	local beginHold -- appui long (doigt ou clic), défini plus bas
	-- Clavier : 1 à 5, R, Échap ; clic gauche pour poser
	local KEYS = { [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5 }
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not C.state or C.busy then
			return
		end
		local slot = KEYS[input.KeyCode]
		if slot and slot <= Config.Hotbar.slots and bar.Visible then
			Build.select(slot)
		elseif input.KeyCode == Enum.KeyCode.R then
			Build.rotate()
		elseif input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Q then
			if selected then
				cancelByPlayer()
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not UserInputService.TouchEnabled and not hold then
			-- Ordinateur : clic gauche tenu sur un cube = poser, sur une caisse prête = l'ouvrir ; clic ailleurs
			-- avec un objet en main = le lâcher
			if not beginHold(input) and selected then
				cancelByPlayer()
			end
		end
	end)
	-- MANETTE : LB / RB = case précédente / suivante (cases pleines seulement), Y = tourner, B = lâcher l'objet
	-- tenu ; poser / ouvrir = X tenu (invites de proximité, comme la touche E)
	local Gamepad = C.Gamepad
	local function cycle(dir)
		local n = Config.Hotbar.slots
		local i = selected or (dir > 0 and 0 or n + 1)
		for _ = 1, n do
			i += dir
			if i < 1 or i > n then
				break
			end
			if refAt(i) and slots[i] and slots[i].btn.Visible then
				Build.select(i)
				return
			end
		end
		if selected then
			Build.deselect() -- (au bout de la barre : mains vides)
		end
	end
	Gamepad.bind("PadHotbar", { Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonB }, function(key)
		if not C.state or C.busy or game:GetService("GuiService").SelectedObject then
			return false
		end
		if key == Enum.KeyCode.ButtonL1 or key == Enum.KeyCode.ButtonR1 then
			if not bar.Visible then
				return false
			end
			cycle(key == Enum.KeyCode.ButtonR1 and 1 or -1)
			return true
		elseif key == Enum.KeyCode.ButtonY then
			if selected and parse(refAt(selected)) == "i" then
				Build.rotate()
				return true
			end
		elseif key == Enum.KeyCode.ButtonB then
			if selected then
				cancelByPlayer()
				return true
			end
		end
		return false
	end, Enum.ContextActionPriority.Medium.Value)
	Gamepad.badge(bar, Enum.KeyCode.ButtonL1, { size = 0.5, anchor = Vector2.new(1, 0.5), position = UDim2.new(0, -4, 0.5, 0) })
	Gamepad.badge(bar, Enum.KeyCode.ButtonR1, { size = 0.5, anchor = Vector2.new(0, 0.5), position = UDim2.new(1, 4, 0.5, 0) })

	-- Téléphone : appui long sur un cube = poser, toucher ailleurs = lâcher
	UserInputService.TouchTapInWorld:Connect(function(pos, processed)
		if not processed and selected and not C.busy then
			clickAt(workspace.CurrentCamera:ScreenPointToRay(pos.X, pos.Y))
		end
	end)
	-- Doigt posé ou clic gauche enfoncé : appui long sur une caisse prête ou sur un cube libre.
	-- Renvoie true si quelque chose a été visé (caisse ou cube).
	function beginHold(input)
		local ray = workspace.CurrentCamera:ScreenPointToRay(input.Position.X, input.Position.Y)
		-- Caisse prête du dépôt : appui long = l'ouvrir (le simple toucher ne l'ouvre plus au téléphone)
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { player.Character }
		params.FilterType = Enum.RaycastFilterType.Exclude
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
		local m = hit and hit.Instance:FindFirstAncestorWhichIsA("Model")
		if m and m:FindFirstChild("BoxClick") then
			if m:GetAttribute("Ready") and C.state and m:GetAttribute("PlotIndex") == C.state.plotIndex then
				startHold(input, m, function()
					C.openDeposit(m)
				end, false)
			end
			return true
		end
		if not selected then
			return false
		end
		local spot = spotAt(ray)
		if spot then
			startHold(input, spot, function()
				local action = spotActions[spot]
				if action then
					action()
				end
			end, true)
			return true
		end
		return false
	end
	UserInputService.TouchStarted:Connect(function(input, processed)
		if processed or C.busy or hold then
			return
		end
		beginHold(input)
	end)
	UserInputService.TouchMoved:Connect(function(input)
		if hold and input == hold.input and (Vector2.new(input.Position.X, input.Position.Y) - Vector2.new(hold.start.X, hold.start.Y)).Magnitude > 30 then
			endHold()
		end
	end)
	UserInputService.TouchEnded:Connect(function(input)
		if hold and input == hold.input then
			endHold()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if hold and input.UserInputType == Enum.UserInputType.MouseButton1 and hold.input.UserInputType == Enum.UserInputType.MouseButton1 then
			endHold()
		end
	end)
	RunService.RenderStepped:Connect(function()
		if not hold then
			return
		end
		if (hold.needSelected and not selected) or C.busy or not hold.spot.Parent then
			endHold()
			return
		end
		local k = (os.clock() - hold.t0) / Config.HoldTime
		hold.fill.Size = UDim2.fromScale(math.min(1, k), 1)
		if k >= 1 then
			local action = hold.action
			endHold()
			action()
		end
	end)
	-- (ramasser la pile de caisses d'une foreuse : son invite « Collect » se tient Config.HoldTime, côté serveur)

	-- Ordinateur : E tenu près d'une caisse prête de son dépôt = l'ouvrir (demande de l'auteur 2026-12-02 ; le
	-- clic gauche tenu marche toujours). Invite « Open » ajoutée côté client, seulement sur ses caisses prêtes.
	-- Au téléphone : rien de plus, l'appui long sur la caisse suffit.
	do -- (au doigt sans manette, l'invite reste éteinte : appui long sur la caisse)
		task.spawn(function()
			while true do
				task.wait(0.3)
				local plot = myPlot()
				local deps = plot and plot:FindFirstChild("Backroom") and plot.Backroom:FindFirstChild("Deposits")
				for _, m in deps and deps:GetChildren() or {} do
					local body = m:IsA("Model") and m.PrimaryPart
					if body then
						local prompt = body:FindFirstChild("OpenPrompt")
						local ready = m:GetAttribute("Ready") == true
						if ready and not prompt then
							prompt = Instance.new("ProximityPrompt")
							prompt.Name = "OpenPrompt"
							prompt.ActionText = "Open"
							prompt.ObjectText = ""
							prompt.KeyboardKeyCode = Enum.KeyCode.E
							prompt.HoldDuration = Config.HoldTime
							prompt.MaxActivationDistance = 10
							prompt.RequiresLineOfSight = false
							prompt.Triggered:Connect(function()
								if not C.busy and m.Parent and m:GetAttribute("Ready") then
									C.openDeposit(m)
								end
							end)
							prompt.Parent = body
						elseif prompt and not ready then
							prompt:Destroy()
						end
						if prompt and prompt.Parent then
							-- (caisse en main : E sert à la poser sur un cube blanc, pas à ouvrir celle d'à côté)
							prompt.Enabled = not selected and not C.busy and not promptHidden()
						end
					end
				end
			end
		end)
	end

	-- PC : la souris sur la barre ou sur Place / Cancel ne déplace pas le fantôme (sinon cliquer « Place »
	-- visait l'endroit caché derrière le bouton)
	local function mouseOverButtons()
		if not (UserInputService.MouseEnabled and not UserInputService.TouchEnabled) then
			return false
		end
		local m = UserInputService:GetMouseLocation() - game:GetService("GuiService"):GetGuiInset()
		for _, f in { actions, bar } do
			local p, s = f.AbsolutePosition, f.AbsoluteSize
			if f.Visible and m.X >= p.X and m.X <= p.X + s.X and m.Y >= p.Y - 40 and m.Y <= p.Y + s.Y then
				return true
			end
		end
		return false
	end

	-- La case utile (box ou objet à poser) passe en main toute seule quand on entre dans sa zone
	local nextAuto = 0
	local function autoSelect()
		if C.busy or not C.state or not bar.Visible or os.clock() < nextAuto then
			return
		end
		nextAuto = os.clock() + 0.25
		if selected then
			-- Prise toute seule : on la lâche quand on quitte la zone (sinon Place / Cancel restent sur le DIG)
			if autoZone and not insideZone(autoZone, 10) then
				Build.deselect()
			end
			return
		end
		local want = C.nextAction == "box" and "b" or (C.nextAction == "inventory" and "i") or nil
		if dismissedZone and not insideZone(dismissedZone, 4) then
			dismissedZone = nil
		end
		local zone = want and zoneFor(want)
		if not zone or zone == dismissedZone or not insideZone(zone, 4) then
			return
		end
		-- (trésor : celui qui attend d'être posé d'abord, pas un exemplaire de plus d'un objet déjà exposé, C.itemToPlace)
		local toPlace = want == "i" and C.itemToPlace and C.itemToPlace(C.state)
		local pick
		for i = 1, Config.Hotbar.slots do
			-- (un trésor : seulement celui à poser, jamais un doublon à vendre)
			if parse(refAt(i)) == want and (want ~= "i" or refAt(i) == "i:" .. tostring(toPlace)) and (not pick or (toPlace and refAt(i) == "i:" .. toPlace)) then
				pick = i
			end
		end
		if pick then
			Build.select(pick)
			autoZone = zone
		end
	end

	-- Le fantôme suit la visée à chaque image
	RunService.RenderStepped:Connect(function()
		autoSelect()
		local kind = selected and parse(refAt(selected))
		if kind == "b" then
			updateMarkers()
		elseif markers then
			clearMarkers()
		end
		if kind == "i" then
			updateTreasureMarkers()
		elseif tMarkers then
			clearTreasureMarkers()
		end
		if not selected or not ghost then
			return
		end
		if not (target and mouseOverButtons()) then
			target = kind and computeTarget(kind)
		end
		if target then
			local cf = target.cf
			if kind == "i" then
				cf *= CFrame.Angles(0, rot * math.pi / 2, 0)
			end
			ghost:PivotTo(cf)
			local color = target.ok and Color3.fromRGB(60, 255, 90) or Color3.fromRGB(255, 60, 60)
			highlight.FillColor = color
			highlight.OutlineColor = color
			highlight.Enabled = true
			if ghostOk ~= target.ok then
				ghostOk = target.ok
				for _, p in ghostParts do
					p.Color = color
					if p:IsA("MeshPart") then
						pcall(function()
							p.TextureID = "" -- sinon la texture du modèle cache la teinte
						end)
					end
					local sa = p:FindFirstChildOfClass("SurfaceAppearance")
					if sa then
						sa:Destroy()
					end
				end
			end
			-- Fantôme rouge : on dit pourquoi, à la place de la consigne
			local text = target.why or baseHint
			if UIKit.textOf(hintLabel) ~= text then -- (l'emoji de tête peut être montré en image)
				hintLabel.Text = text
				hintLabel.TextColor3 = target.why and BAD or Color3.new(1, 1, 1)
			end
			for _, d in ghost:GetDescendants() do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = 0
				end
			end
		else
			-- Pas de surface visée : le fantôme reste caché sous le sol
			ghost:PivotTo(CFrame.new(0, -500, 0))
		end
	end)
end

return Build
