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
	-- Le repère regarde le Crate Shop et tombe dans son anneau : on arrive 8 studs en arrière (vers la
	-- place), sinon le menu s'ouvrirait à chaque téléportation
	return point and point.CFrame * CFrame.new(0, 0, 8)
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
		-- (le cadeau des récompenses quotidiennes n'a pas de comptoir : l'anneau se pose devant le cadeau)
		local counter = stall and (stall:FindFirstChild("Counter") or stall:FindFirstChild("Gift"))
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

-- Un vendeur derrière le comptoir de chaque stand : avatar Roblox par défaut (style blocs), haut à la
-- couleur du stand, casquette assortie, animation de repos. Le client le fait saluer quand on entre
-- dans l'anneau. Teintes de peau : Config.City.keeperSkins (dans l'ordre des stands). Sur le cadeau des
-- récompenses quotidiennes (pas de comptoir), il se tient debout sur le couvercle, haut bleu (KeeperColor).
local IDLE_ANIM = "rbxassetid://507766388" -- repos R15 (animation fournie par Roblox)
local function makeKeeper(stall, skin)
	local counter = stall:FindFirstChild("Counter")
	local lid = stall:FindFirstChild("Lid")
	if not (counter or lid) or stall:FindFirstChild("Keeper") then
		return
	end
	local color = stall:GetAttribute("KeeperColor") or (counter or lid).Color
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = skin, skin, skin
	desc.TorsoColor = color
	desc.LeftLegColor, desc.RightLegColor = Color3.fromRGB(45, 55, 85), Color3.fromRGB(45, 55, 85)
	local ok, npc = pcall(function()
		return game:GetService("Players"):CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not npc then
		warn("[CityService] vendeur non créé : " .. tostring(npc))
		return
	end
	npc.Name = "Keeper"
	local hum = npc:FindFirstChildOfClass("Humanoid")
	local root = npc:FindFirstChild("HumanoidRootPart")
	local head = npc:FindFirstChild("Head")
	if not hum or not root then
		npc:Destroy()
		return
	end
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	root.Anchored = true
	-- Casquette à la couleur du stand (calotte + visière)
	if head then
		local function cap(name, size, offset, shape)
			local p = Instance.new("Part")
			p.Name = name
			p.Shape = shape or Enum.PartType.Block
			p.Size = size
			p.Color = color
			p.Material = Enum.Material.SmoothPlastic
			p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
			p.CFrame = head.CFrame * offset
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = head, p
			w.Parent = p
			p.Parent = npc
		end
		local top = head.Size.Y / 2
		cap("Cap", Vector3.new(0.45, head.Size.X * 1.05, head.Size.Z * 1.05), CFrame.new(0, top - 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
		cap("Visor", Vector3.new(head.Size.X * 0.9, 0.12, 0.6), CFrame.new(0, top - 0.2, -head.Size.Z / 2 - 0.2))
	end
	-- Plus grand qu'un joueur : le buste dépasse du comptoir. Debout entre le mur du fond et le comptoir,
	-- face à la place (le comptoir regarde vers -Z)
	npc:ScaleTo(Config.City.keeperScale)
	local height = hum.HipHeight + root.Size.Y / 2
	if counter then
		npc:PivotTo(counter.CFrame * CFrame.new(0, -counter.Size.Y / 2 + height, counter.Size.Z / 2 + 2))
	else
		npc:PivotTo(lid.CFrame * CFrame.new(0, lid.Size.Y / 2 + height, 0))
	end
	npc.Parent = stall
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local anim = Instance.new("Animation")
	anim.AnimationId = IDLE_ANIM
	pcall(function()
		local track = animator:LoadAnimation(anim)
		track.Looped = true
		track:Play()
	end)
end

local function addKeepers()
	local stalls = find("Stalls")
	if not stalls then
		return
	end
	for i, stall in stalls:GetChildren() do
		if stall:IsA("Model") then
			local skins = Config.City.keeperSkins
			task.spawn(makeKeeper, stall, skins[(i - 1) % #skins + 1])
		end
	end
end

function City.Start()
	addShopZones()
	addKeepers()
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
