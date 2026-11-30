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

-- Hauteur d'un objet posé selon sa rareté (Common → Legendary)
local ITEM_HEIGHT = { 3.4, 3.9, 4.4, 5.0 }
local ITEM_MAX_WIDTH = 1.8

local function levelTag(parent, level, offset)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Level"
	bb.Size = UDim2.new(2.6, 0, 1, 0)
	bb.StudsOffset = Vector3.new(0, offset, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 70
	bb.Parent = parent
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 225, 70)
	t.TextStrokeTransparency = 0
	t.Text = ("Lv %d"):format(level or 1)
	t.Parent = bb
end

-- Objet posé au sol (pas de socle) : le modèle 3D fait dans Blender (ReplicatedStorage.ItemModels.<id>,
-- importé par tools/ImportItemModels.luau). S'il manque : un bloc à tenons avec l'icône 3D en façade.
-- La face avant de l'objet regarde -Z (on voit donc dans quel sens il est tourné).
function Visuals.item(id, level)
	local def = Config.ArtifactsById[id]
	local rar = Config.Rarity[def.rarity]
	local height = ITEM_HEIGHT[rar.rank] or 3.4
	local models = script.Parent:FindFirstChild("ItemModels")
	local src = models and models:FindFirstChild(id)
	if src then
		local m = src:Clone()
		m.Name = "Item"
		local _, size = m:GetBoundingBox()
		if size.Y > 0 then
			-- Hauteur de la rareté, mais un objet plat (console, manette) ne dépasse pas
			-- ITEM_MAX_WIDTH × hauteur en largeur et en profondeur
			local k = math.min(height / size.Y, height * ITEM_MAX_WIDTH / math.max(size.X, size.Z))
			m:ScaleTo(m:GetScale() * k)
		end
		local cf, size2 = m:GetBoundingBox()
		m.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, size2.Y / 2, 0))
		local biggest
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanCollide = false
				p.CanTouch = false
				if not biggest or p.Size.Magnitude > biggest.Size.Magnitude then
					biggest = p
				end
			end
		end
		m.PrimaryPart = biggest
		if biggest then
			levelTag(biggest, level, size2.Y - biggest.Position.Y + cf.Position.Y - size2.Y / 2 + 1.2)
			if rar.rank >= 4 then
				local light = Instance.new("PointLight")
				light.Color = rar.color
				light.Range = 10
				light.Brightness = 1.5
				light.Parent = biggest
			end
		end
		return m
	end
	local m = Instance.new("Model")
	m.Name = "Item"
	local body = part({ Name = "Body", Size = Vector3.new(3, height, 3), CFrame = CFrame.new(0, height / 2, 0), Color = rar.color })
	Visuals.studs(body, { Enum.NormalId.Top }, false)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 40
	sg.Parent = body
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	img.ScaleType = Enum.ScaleType.Fit
	img.Image = (Config.Icons and Config.Icons[id]) or ""
	img.Parent = sg
	part({ Name = "Trim", Size = Vector3.new(3.4, 0.3, 3.4), CFrame = CFrame.new(0, 0.15, 0), Color = rar.color:Lerp(Color3.new(0, 0, 0), 0.35), Parent = m })
	levelTag(body, level, height / 2 + 1)
	body.Parent = m
	m.PrimaryPart = body
	m.WorldPivot = CFrame.new()
	return m
end

local BOX_SIZE = { Basic = 3, Rare = 3.4, Epic = 3.8, Legendary = 4.3 }

-- Box déposée à l'arrière du musée : caisse de la couleur de sa rareté, ruban blanc, tenons sur le dessus
function Visuals.box(kind)
	local def = Config.Boxes[kind]
	local rar = Config.Rarity[def.rarity]
	local s = BOX_SIZE[kind] or 3
	local m = Instance.new("Model")
	m.Name = "Box"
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
