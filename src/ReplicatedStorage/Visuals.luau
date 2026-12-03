--[[
	Visuals : modèles 3D partagés par le serveur (objets posés, box déposées) et le client (fantôme du
	placement), pour que le fantôme ressemble exactement à ce qui sera posé.
	Chaque modèle a son pivot au centre de sa base : model:PivotTo(cframe_du_sol) le pose au sol.
]]
local Config = require(script.Parent:WaitForChild("Config"))

local Visuals = {}

-- Texture à tenons façon briques (checker = damier de tenons, pour les grands sols)
function Visuals.studs(part, faces, checker)
	for _, face in faces do
		local t = Instance.new("Texture")
		t.Name = "Studs"
		-- checker = true : damier ; "tiles" : dalles du sol des musées
		t.Texture = checker == "tiles" and Config.Textures.floorTiles or checker and Config.Textures.studsChecker or Config.Textures.studs
		t.StudsPerTileU = checker and 16 or 8
		t.StudsPerTileV = checker and 16 or 8
		t.Face = face
		t.Parent = part
	end
end

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		p[k] = v
	end
	return p
end

-- Étiquette au-dessus d'un objet posé : « Nom  Lv 3 » sur une ligne (nom à la couleur de sa rareté, à gauche
-- du niveau), dessous « 💰 $X » (argent empilé, un peu plus gros) à gauche de « +$X/s » (retours de l'auteur
-- 2026-12-01) ; sans argent empilé, « +$X/s » seul au centre.
local function tagLabel(name, parent, color)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = color
	t.TextStrokeTransparency = 0
	t.Text = ""
	t.Parent = parent
	return t
end

local function levelTag(parent, level, offset, def)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Level"
	bb.Size = UDim2.new(10, 0, 2.3, 0)
	bb.StudsOffset = Vector3.new(0, offset + 0.6, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 70
	bb.Parent = parent
	local t = tagLabel("Lv", bb, Color3.fromRGB(255, 225, 70))
	t.Size = UDim2.fromScale(1, 0.46)
	t.RichText = true
	local lv = ("Lv %d"):format(level or 1)
	if def then
		local rar = Config.Rarity[def.rarity]
		local c = (rar and rar.color or Color3.new(1, 1, 1)):Lerp(Color3.new(1, 1, 1), 0.35)
		local name = def.name:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
		t.Text = ('<font color="#%s">%s</font>  %s'):format(c:ToHex(), name, lv)
	else
		t.Text = lv
	end
	-- Argent empilé : jaune vif qui brille (dégradé blanc-or → orange) + gros contour noir, pour qu'on le
	-- voie de loin (retour de l'auteur 2026-12-01)
	local bank = tagLabel("Bank", bb, Color3.new(1, 1, 1))
	bank.Position = UDim2.fromScale(0, 0.47)
	bank.Size = UDim2.fromScale(0.5, 0.56)
	bank.TextXAlignment = Enum.TextXAlignment.Right
	bank.Visible = false
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = 3
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = bank
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 190)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 225, 40)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 150, 0)),
	})
	grad.Parent = bank
	local r = tagLabel("Rate", bb, Color3.fromRGB(110, 255, 90))
	r.Position = UDim2.fromScale(0, 0.56)
	r.Size = UDim2.fromScale(1, 0.38)
end

-- Place « +$X/s » : seul au centre, ou à droite de l'argent empilé
local function layoutTag(bb)
	local bank, r = bb:FindFirstChild("Bank"), bb:FindFirstChild("Rate")
	if not (bank and r) then
		return
	end
	if bank.Visible then
		r.Position = UDim2.fromScale(0.54, 0.6)
		r.Size = UDim2.fromScale(0.46, 0.36)
		r.TextXAlignment = Enum.TextXAlignment.Left
	else
		r.Position = UDim2.fromScale(0, 0.56)
		r.Size = UDim2.fromScale(1, 0.38)
		r.TextXAlignment = Enum.TextXAlignment.Center
	end
end

-- « +$X » qui s'envole d'un objet posé (récolte et visiteurs) : taille et trajet (StudsOffset depuis la pièce
-- principale). Retour de l'auteur 2026-12-03 : collé au bord droit du socle (et non 6,5 studs plus loin, où il
-- se mêlait au « +$ » de l'objet voisin) et plus petit. 2e retour du même jour : il montait trop haut et faisait
-- imposant → court trajet de MONEY_POP_RISE studs depuis le milieu du socle (il s'arrête vers le milieu de
-- l'objet, loin sous « Nom  Lv n ») et encore plus petit. Renvoie nil si la pièce n'a pas d'étiquette de niveau.
Visuals.MONEY_POP_SIZE = UDim2.new(3.2, 0, 1, 0)
Visuals.MONEY_POP_RISE = 2.2
function Visuals.moneyPopPath(body)
	local tag = body and body:FindFirstChild("Level")
	if not (tag and tag:IsA("BillboardGui")) then
		return nil
	end
	local model = body.Parent
	local cf, size = body.CFrame, body.Size
	if model and model:IsA("Model") then
		cf, size = model:GetBoundingBox()
	end
	local x = math.max(size.X, size.Z) / 2 + 1.1
	local bottom = cf.Position.Y - size.Y / 2
	local fromY = (bottom - body.Position.Y) * 0.6 -- milieu du socle, sous l'objet
	local lvY = tag.StudsOffset.Y + tag.Size.Y.Scale * 0.27 -- milieu de la ligne du haut de l'étiquette (plafond)
	local toY = math.min(fromY + Visuals.MONEY_POP_RISE, lvY - 1)
	return Vector3.new(x, fromY, 0), Vector3.new(x, toY, 0)
end

-- Met à jour « +$X/s » sous le nom d'un objet posé
function Visuals.setRate(model, perSecond)
	local bb = model.PrimaryPart and model.PrimaryPart:FindFirstChild("Level")
	local r = bb and bb:FindFirstChild("Rate")
	if r then
		local text = "+$" .. Config.Format(perSecond) .. "/s"
		if r.Text ~= text then
			r.Text = text
		end
	end
end

-- « 💰 $X » sous le nom d'un objet posé : argent empilé, à ramasser en s'approchant (caché à 0)
function Visuals.setBank(model, amount)
	local bb = model.PrimaryPart and model.PrimaryPart:FindFirstChild("Level")
	local bank = bb and bb:FindFirstChild("Bank")
	if not bank then
		return
	end
	local text = amount >= 0.01 and ("💰 $" .. Config.Format(amount)) or ""
	if bank.Text ~= text then
		bank.Text = text
	end
	local show = text ~= ""
	if bank.Visible ~= show then
		bank.Visible = show
		layoutTag(bb)
	end
end

-- Badge du monde d'un objet sur les 4 côtés de son socle : la planète des icônes (Config.Icons.ui_planet, la même
-- que « 🌍 » dans l'interface) avec le numéro du monde par-dessus (demande de l'auteur 2026-12-03, comme
-- « 🌍 WORLD n » au-dessus des caisses).
local function worldBadge(cube, region)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		local sg = Instance.new("SurfaceGui")
		sg.Name = "World"
		sg.Face = face
		sg.LightInfluence = 0.2
		sg.PixelsPerStud = 50
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.Parent = cube
		local img = Instance.new("ImageLabel")
		img.Name = "Planet"
		img.BackgroundTransparency = 1
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Size = UDim2.fromScale(0.72, 0.72)
		img.SizeConstraint = Enum.SizeConstraint.RelativeYY
		img.ScaleType = Enum.ScaleType.Fit
		img.Image = Config.Icons.ui_planet or ""
		img.Parent = sg
		local t = Instance.new("TextLabel")
		t.Name = "Number"
		t.BackgroundTransparency = 1
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(0.5, 0.52)
		t.Size = UDim2.fromScale(0.6, 0.6)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Text = tostring(region)
		t.Parent = img
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(0, 0, 0)
		stroke.Thickness = 6
		stroke.LineJoinMode = Enum.LineJoinMode.Round
		stroke.Parent = t
	end
end

-- Socle sous un objet posé : cube à la couleur de la rareté ; dès Config.Pedestal.glowFromRank, un liseré lumineux en haut.
-- Plein (retour de l'auteur 2026-12-01) : personne ne le traverse ; les visiteurs le contournent (MuseumService).
local function pedestal(m, rar, region)
	local P = Config.Pedestal
	local cube = part({
		Name = "Pedestal",
		Size = Vector3.new(P.size, P.height, P.size),
		CFrame = CFrame.new(0, P.height / 2, 0),
		Color = rar.color,
		CanCollide = true,
	})
	Visuals.studs(cube, { Enum.NormalId.Top }, false)
	if region then
		worldBadge(cube, region)
	end
	cube.Parent = m
	if rar.rank >= P.glowFromRank then
		local rim = part({
			Name = "PedestalGlow",
			Size = Vector3.new(P.size + 0.2, 0.25, P.size + 0.2),
			CFrame = CFrame.new(0, P.height - 0.15, 0),
			Color = rar.color:Lerp(Color3.new(1, 1, 1), 0.35),
			Material = Enum.Material.Neon,
		})
		rim.Parent = m
	end
	return cube
end

-- Taille d'affichage (plus grande dimension, en studs) : vraie taille (Config.Artifacts[].size, en mètres)
-- × Config.Display.studsPerMeter, au moins la taille minimale de sa rareté, au plus maxSize.
-- La largeur / profondeur reste bornée au dessus du socle (Config.Pedestal.top) dans Visuals.item.
function Visuals.displaySize(id)
	local def = Config.ArtifactsById[id]
	local D = Config.Display
	local rank = Config.Rarity[def.rarity].rank
	return math.clamp((def.size or D.defaultSize) * D.studsPerMeter, D.minByRank[rank], D.maxSize)
end

-- Objet posé : le modèle 3D (ReplicatedStorage.ItemModels.<id>, importé par tools/ImportItemModels.luau) à
-- l'échelle musée (Visuals.displaySize), sur un socle cube. S'il manque : un bloc à tenons avec l'icône 3D en façade.
-- La face avant de l'objet regarde -Z. opts.noPedestal : sans socle (objet tenu en main).
function Visuals.item(id, level, opts)
	local def = Config.ArtifactsById[id]
	local rar = Config.Rarity[def.rarity]
	local P = Config.Pedestal
	local target = Visuals.displaySize(id) -- plus grande dimension
	local base = (opts and opts.noPedestal) and 0 or P.height
	local m = Instance.new("Model")
	m.Name = "Item"
	local models = script.Parent:FindFirstChild("ItemModels")
	local src = models and models:FindFirstChild(id)
	local body
	if src then
		local obj = src:Clone()
		local _, size = obj:GetBoundingBox()
		local big = math.max(size.X, size.Y, size.Z)
		if big > 0 then
			local k = math.min(target / big, P.top / math.max(size.X, size.Z))
			obj:ScaleTo(obj:GetScale() * k)
		end
		local cf, size2 = obj:GetBoundingBox()
		obj:PivotTo(obj:GetPivot() + (Vector3.new(0, base + size2.Y / 2, 0) - cf.Position))
		for _, p in obj:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanCollide = false
				p.CanTouch = false
				if not body or p.Size.Magnitude > body.Size.Magnitude then
					body = p
				end
				p.Parent = m
			end
		end
		obj:Destroy()
	else
		local s = math.min(target, P.top)
		body = part({ Name = "Body", Size = Vector3.new(s, s, s), CFrame = CFrame.new(0, base + s / 2, 0), Color = rar.color })
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Front
		sg.LightInfluence = 0
		sg.PixelsPerStud = 60
		sg.Parent = body
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.ScaleType = Enum.ScaleType.Fit
		img.Image = (Config.Icons and Config.Icons[id]) or ""
		img.Parent = sg
		body.Parent = m
	end
	if base > 0 then
		pedestal(m, rar, def.region)
	end
	local _, all = m:GetBoundingBox()
	m.PrimaryPart = body
	body.PivotOffset = body.CFrame:Inverse() -- pivot du modèle = centre du bas du socle
	levelTag(body, level, all.Y - body.Position.Y + 1.2, def)
	-- Bloc invisible au-dessus du socle, jusqu'à JUMP_BLOCK_TOP studs du sol : on ne peut plus sauter dessus
	-- (au téléphone, le saut automatique de Roblox faisait grimper sur le socle en s'approchant ; retour de
	-- l'auteur 2026-12-02). Posé après le calcul de l'étiquette pour ne pas la remonter. Objets posés non cliquables.
	if base > 0 then
		local JUMP_BLOCK_TOP = 11 -- (plus haut qu'un saut, ~7 studs ; plus bas qu'un étage, 16)
		local blockH = JUMP_BLOCK_TOP - P.height
		local block = part({
			Name = "JumpBlock", Size = Vector3.new(P.size, blockH, P.size),
			CFrame = CFrame.new(0, P.height + blockH / 2, 0), Transparency = 1, CanCollide = true, CastShadow = false,
		})
		block.Parent = m
	end
	if rar.rank >= P.glowFromRank then
		local light = Instance.new("PointLight")
		light.Color = rar.color
		light.Range = 10
		light.Brightness = 1.5
		light.Parent = body
	end
	return m
end

-- Taille des caisses (retour de l'auteur 2026-12-01) : la même empreinte que dans la fouille (Config.Boxes w × h
-- cases : Rare = 2 × la Basic, Epic 2 × 2, Legendary 3 × 2), une case = BOX_CELL studs ; un peu plus haute à
-- chaque rareté. Les 15 emplacements du dépôt sont espacés de 12 × 8 studs : la Legendary (11,4 × 7,6) y tient.
local BOX_CELL = 3.8
local BOX_TALL = { 1, 1.15, 1.3, 1.45 } -- hauteur (× BOX_CELL) selon le rang de la rareté

-- Étire une pièce dans le repère du modèle (sx, sy, sz) ; exact pour les pièces tournées de quarts de tour
local function stretchPart(p, frame, sx, sy, sz)
	local rel = frame:PointToObjectSpace(p.Position)
	local rot = frame.Rotation:Inverse() * p.CFrame.Rotation
	local function f(axis)
		local a = rot:VectorToWorldSpace(axis)
		return math.abs(a.X) * sx + math.abs(a.Y) * sy + math.abs(a.Z) * sz
	end
	p.Size = Vector3.new(p.Size.X * f(Vector3.xAxis), p.Size.Y * f(Vector3.yAxis), p.Size.Z * f(Vector3.zAxis))
	return Vector3.new(rel.X * sx, rel.Y * sy, rel.Z * sz), rot
end

-- Numéro du monde d'origine en noir sur les 4 côtés et le dessus d'une caisse
local function worldNumber(part, region)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right, Enum.NormalId.Top } do
		local sg = Instance.new("SurfaceGui")
		sg.Name = "World"
		sg.Face = face
		sg.LightInfluence = 0.3
		sg.PixelsPerStud = 60
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.Parent = part
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(0.5, 0.5)
		t.Size = UDim2.fromScale(0.62, 0.62)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = Color3.new(0, 0, 0)
		t.Text = tostring(region)
		t.Parent = sg
	end
end

-- Box déposée à l'arrière du musée : la caisse 3D (ItemModels.box_crate) teintée de la couleur de sa rareté,
-- avec le numéro de son monde d'origine. Sans le modèle : caisse en blocs avec ruban blanc.
-- Visuals.box("Basic", 2) ou Visuals.box("Basic:2") (clé de la barre d'objets).
-- opts.cube : cube d'une case, quelle que soit la rareté (pile devant les foreuses).
-- opts.solid : on ne passe pas au travers (caisses posées dans le monde, retour de l'auteur 2026-12-01 ;
-- le fantôme de pose du client, lui, reste traversable).
-- La collision est un bloc invisible plein aux dimensions de la caisse, pas le modèle 3D : la collision
-- automatique du MeshPart suit sa forme creuse et on tombait dedans en sautant sur la Legendary, assez large
-- pour y loger un personnage (retour de l'auteur 2026-12-03). MuseumService (letOut) le rend traversable
-- tant que quelqu'un est dans son emprise.
local function solidify(m, opts, w, s, d)
	if opts and opts.solid then
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanCollide = false
			end
		end
		part({
			Name = "Hitbox", Size = Vector3.new(w, s, d), CFrame = CFrame.new(0, s / 2, 0),
			Transparency = 1, CanCollide = true, CastShadow = false, Parent = m,
		})
	end
	return m
end

function Visuals.box(kind, region, opts)
	if region == nil then
		kind, region = Config.ParseBoxKey(kind)
	end
	local def = Config.Boxes[kind]
	local rar = Config.Rarity[def.rarity]
	local cube = opts and opts.cube
	local w = BOX_CELL * (cube and 1 or def.w or 1)
	local d = BOX_CELL * (cube and 1 or def.h or 1)
	local s = BOX_CELL * (cube and 1 or BOX_TALL[rar.rank] or 1)
	local m = Instance.new("Model")
	m.Name = "Box"
	local models = script.Parent:FindFirstChild("ItemModels")
	local crate = models and models:FindFirstChild("box_crate")
	if crate then
		local obj = crate:Clone()
		local frame, size = obj:GetBoundingBox()
		local body
		for _, p in obj:GetDescendants() do
			if p:IsA("BasePart") then
				-- étirée à w × s × d, posée au sol, centrée sur l'origine
				local rel, rot = stretchPart(p, frame, w / size.X, s / size.Y, d / size.Z)
				p.CFrame = CFrame.new(0, s / 2, 0) * CFrame.new(rel) * rot
				p.Anchored = true
				p.CanCollide = false
				p.CanTouch = false
				p.Color = rar.color
				p.Material = Enum.Material.SmoothPlastic
				if not body or p.Size.Magnitude > body.Size.Magnitude then
					body = p
				end
				p.Parent = m
			end
		end
		obj:Destroy()
		m.PrimaryPart = body
		body.PivotOffset = body.CFrame:Inverse() -- pivot = centre du bas de la caisse
		worldNumber(body, region)
		m:SetAttribute("Height", s)
		m:SetAttribute("Region", region)
		return solidify(m, opts, w, s, d)
	end
	local body = part({ Name = "Body", Size = Vector3.new(w, s, d), CFrame = CFrame.new(0, s / 2, 0), Color = rar.color })
	Visuals.studs(body, { Enum.NormalId.Top }, false)
	body.Parent = m
	local ribbon = Color3.new(1, 1, 1)
	part({ Name = "RibbonX", Size = Vector3.new(w + 0.1, s + 0.1, BOX_CELL * 0.18), CFrame = CFrame.new(0, s / 2, 0), Color = ribbon, Parent = m })
	part({ Name = "RibbonZ", Size = Vector3.new(BOX_CELL * 0.18, s + 0.1, d + 0.1), CFrame = CFrame.new(0, s / 2, 0), Color = ribbon, Parent = m })
	part({ Name = "Lid", Size = Vector3.new(w + 0.3, s * 0.2, d + 0.3), CFrame = CFrame.new(0, s * 0.9, 0), Color = rar.color:Lerp(Color3.new(0, 0, 0), 0.25), Parent = m })
	worldNumber(body, region)
	m:SetAttribute("Region", region)
	m.PrimaryPart = body
	m.WorldPivot = CFrame.new()
	m:SetAttribute("Height", s)
	return solidify(m, opts, w, s, d)
end

return Visuals
