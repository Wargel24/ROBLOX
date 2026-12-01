--[[
	CityService : la ville v2 (carte construite par tools/BuildMap.luau).
	- donne sa vitesse au tapis roulant (Config.City.walkwaySpeed) ;
	- dit si un joueur est dans le bac de fouille (le serveur refuse de creuser ailleurs) ;
	- fournit les points d'arrivée « dig » et « shops » de la barre de téléportation ;
	- pose la zone d'action au sol des stands (le client ouvre leur menu quand on entre dedans).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Config"))

local City = {}
local rng = Random.new()

local function find(name)
	local map = workspace:FindFirstChild("Map")
	return map and map:FindFirstChild(name)
end

-- Rayon du bac de fouille (attribut posé par BuildMap)
local function digRadius(site)
	return site:GetAttribute("Radius") or 0
end

-- Vrai si le personnage du joueur est dans le bac de fouille, à `margin` studs près
function City.InDigZone(player, margin)
	local site = find("DigSite")
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not site or not hrp then
		return false
	end
	local d = hrp.Position - site.Position
	return Vector2.new(d.X, d.Z).Magnitude <= digRadius(site) + (margin or 0) and math.abs(d.Y) < 30
end

-- Un point au hasard dans le bac (les joueurs ne s'empilent pas), tourné vers le centre
function City.DigTarget()
	local site = find("DigSite")
	if not site then
		return nil
	end
	local r = digRadius(site) * rng:NextNumber(0.3, 0.6)
	local a = rng:NextNumber(0, math.pi * 2)
	local top = site.Position.Y + site.Size.X / 2 -- cylindre couché sur X puis redressé : X = hauteur
	local pos = Vector3.new(site.Position.X + math.cos(a) * r, top, site.Position.Z + math.sin(a) * r)
	return CFrame.lookAt(pos, Vector3.new(site.Position.X, top, site.Position.Z))
end

function City.ShopsTarget()
	local teleports = find("Teleports")
	local point = teleports and teleports:FindFirstChild("Shops")
	return point and point.CFrame
end

-- Zone d'action au sol devant le comptoir des stands qui ont un menu : disque lumineux + anneau en
-- pointillés à la couleur du stand. Le client ouvre le menu quand on entre dedans et le ferme quand
-- on en sort (attributs Panel et Radius du modèle ShopZone).
local function addShopZones()
	local stalls = find("Stalls")
	if not stalls then
		return
	end
	local r = Config.City.shopZoneRadius
	for id, panel in Config.City.stallPanels do
		local stall = stalls:FindFirstChild(id)
		local counter = stall and stall:FindFirstChild("Counter")
		if counter and not stall:FindFirstChild("ShopZone") then
			local color = counter.Color
			-- Le comptoir regarde vers la place (-Z) ; le bas du comptoir est le sol
			local base = counter.CFrame * CFrame.new(0, -counter.Size.Y / 2, -(counter.Size.Z / 2 + 1.5 + r))
			local zone = Instance.new("Model")
			zone.Name = "ShopZone"
			zone:SetAttribute("Panel", panel)
			zone:SetAttribute("Radius", r)
			local function part(name, size, cf, transparency)
				local p = Instance.new("Part")
				p.Name = name
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
				p.Material = Enum.Material.Neon
				p.Color = color
				p.Transparency = transparency
				p.Size = size
				p.CFrame = cf
				p.Parent = zone
				return p
			end
			local disc = part("Disc", Vector3.new(0.2, r * 2, r * 2), base * CFrame.new(0, 0.07, 0) * CFrame.Angles(0, 0, math.rad(90)), 0.82)
			disc.Shape = Enum.PartType.Cylinder
			local n = 14
			for i = 1, n do
				local a = (i - 0.5) / n * math.pi * 2
				local pos = (base * CFrame.new(math.cos(a) * r, 0.15, math.sin(a) * r)).Position
				local tangent = base:VectorToWorldSpace(Vector3.new(-math.sin(a), 0, math.cos(a)))
				part("Dash", Vector3.new(0.9, 0.3, 2 * math.pi * r / n * 0.55), CFrame.lookAt(pos, pos + tangent), 0)
			end
			zone.PrimaryPart = disc
			zone.Parent = stall
		end
	end
end

function City.Start()
	addShopZones()
	local walkway = find("Walkway")
	if not walkway then
		warn("[CityService] Map.Walkway absent : relancer tools/BuildMap.luau")
		return
	end
	-- Une pièce ancrée avec une vitesse entraîne les personnages posés dessus (tapis roulant)
	for _, seg in walkway:GetChildren() do
		if seg:IsA("BasePart") then
			seg.AssemblyLinearVelocity = seg.CFrame.LookVector * Config.City.walkwaySpeed
		end
	end
end

return City
