--[[
	CityService : la ville v2 (carte construite par tools/BuildMap.luau).
	- donne sa vitesse au tapis roulant (Config.City.walkwaySpeed) ;
	- dit si un joueur est dans le bac de fouille (le serveur refuse de creuser ailleurs) ;
	- fournit les points d'arrivée « dig » et « shops » de la barre de téléportation ;
	- pose le bouton « Upgrades » sur le stand du même nom (le client ouvre le menu des améliorations).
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

-- Bouton du stand Upgrades (ProximityPrompt : marche au pouce, au clavier et à la manette)
local function addStallPrompt()
	local stalls = find("Stalls")
	local stall = stalls and stalls:FindFirstChild("Upgrades")
	local counter = stall and stall:FindFirstChild("Counter")
	if not counter or counter:FindFirstChild("UpgradesPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UpgradesPrompt"
	prompt.ActionText = "Upgrades"
	prompt.ObjectText = "Make more money"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter
end

function City.Start()
	addStallPrompt()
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
