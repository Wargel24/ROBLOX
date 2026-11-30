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
		t.Texture = checker and Config.Textures.studsChecker or Config.Textures.studs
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

-- Taille des objets posés : leur vraie taille (Config.Artifacts[].size, en mètres) × Config.Display.studsPerMeter,
-- sans dépasser le dessus du socle (Config.Pedestal.top) en largeur / profondeur
local function levelTag(parent, level, offset)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Level"
	bb.Size = UDim2.new(3.4, 0, 1.9, 0)
	bb.StudsOffset = Vector3.new(0, offset + 0.45, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 70
	bb.Parent = parent
	local t = Instance.new("TextLabel")
	t.Name = "Lv"
	t.Size = UDim2.fromScale(1, 0.54)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 225, 70)
	t.TextStrokeTransparency = 0
	t.Text = ("Lv %d"):format(level or 1)
	t.Parent = bb
	local r = Instance.new("TextLabel")
	r.Name = "Rate"
	r.Position = UDim2.fromScale(0, 0.56)
	r.Size = UDim2.fromScale(1, 0.44)
	r.BackgroundTransparency = 1
	r.Font = Enum.Font.FredokaOne
	r.TextScaled = true
	r.TextColor3 = Color3.fromRGB(110, 255, 90)
	r.TextStrokeTransparency = 0
	r.Text = ""
	r.Parent = bb
end

-- Met à jour « +$X/s » sous le niveau d'un objet posé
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

-- Socle sous un objet posé : cube coloré (blanc pour l'instant ; les paliers de couleur viendront plus tard)
local function pedestal(m)
	local P = Config.Pedestal
	local cube = part({
		Name = "Pedestal",
		Size = Vector3.new(P.size, P.height, P.size),
		CFrame = CFrame.new(0, P.height / 2, 0),
		Color = P.color,
	})
	Visuals.studs(cube, { Enum.NormalId.Top }, false)
	cube.Parent = m
	return cube
end

-- Objet posé : le modèle 3D (ReplicatedStorage.ItemModels.<id>, importé par tools/ImportItemModels.luau) à sa
-- taille réelle, sur un socle cube. S'il manque : un bloc à tenons de cette taille avec l'icône 3D en façade.
-- La face avant de l'objet regarde -Z. opts.noPedestal : sans socle (objet tenu en main).
function Visuals.item(id, level, opts)
	local def = Config.ArtifactsById[id]
	local rar = Config.Rarity[def.rarity]
	local D, P = Config.Display, Config.Pedestal
	local target = math.max(D.minSize, (def.size or D.defaultSize) * D.studsPerMeter) -- plus grande dimension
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
		pedestal(m)
	end
	local _, all = m:GetBoundingBox()
	m.PrimaryPart = body
	body.PivotOffset = body.CFrame:Inverse() -- pivot du modèle = centre du bas du socle
	levelTag(body, level, all.Y - body.Position.Y + 1.2)
	if rar.rank >= 4 then
		local light = Instance.new("PointLight")
		light.Color = rar.color
		light.Range = 10
		light.Brightness = 1.5
		light.Parent = body
	end
	return m
end

local BOX_SIZE = { Basic = 3, Rare = 3.4, Epic = 3.8, Legendary = 4.3 }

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
function Visuals.box(kind, region)
	if region == nil then
		kind, region = Config.ParseBoxKey(kind)
	end
	local def = Config.Boxes[kind]
	local rar = Config.Rarity[def.rarity]
	local s = BOX_SIZE[kind] or 3
	local m = Instance.new("Model")
	m.Name = "Box"
	local models = script.Parent:FindFirstChild("ItemModels")
	local crate = models and models:FindFirstChild("box_crate")
	if crate then
		local obj = crate:Clone()
		local _, size = obj:GetBoundingBox()
		obj:ScaleTo(obj:GetScale() * s / math.max(size.X, size.Y, size.Z))
		local cf, size2 = obj:GetBoundingBox()
		obj:PivotTo(obj:GetPivot() + (Vector3.new(0, size2.Y / 2, 0) - cf.Position))
		local body
		for _, p in obj:GetDescendants() do
			if p:IsA("BasePart") then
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
		m:SetAttribute("Height", size2.Y)
		m:SetAttribute("Region", region)
		return m
	end
	local body = part({ Name = "Body", Size = Vector3.new(s, s, s), CFrame = CFrame.new(0, s / 2, 0), Color = rar.color })
	Visuals.studs(body, { Enum.NormalId.Top }, false)
	body.Parent = m
	local ribbon = Color3.new(1, 1, 1)
	part({ Name = "RibbonX", Size = Vector3.new(s + 0.1, s + 0.1, s * 0.18), CFrame = CFrame.new(0, s / 2, 0), Color = ribbon, Parent = m })
	part({ Name = "RibbonZ", Size = Vector3.new(s * 0.18, s + 0.1, s + 0.1), CFrame = CFrame.new(0, s / 2, 0), Color = ribbon, Parent = m })
	part({ Name = "Lid", Size = Vector3.new(s + 0.3, s * 0.2, s + 0.3), CFrame = CFrame.new(0, s * 0.9, 0), Color = rar.color:Lerp(Color3.new(0, 0, 0), 0.25), Parent = m })
	m.PrimaryPart = body
	m.WorldPivot = CFrame.new()
	m:SetAttribute("Height", s)
	return m
end

return Visuals
