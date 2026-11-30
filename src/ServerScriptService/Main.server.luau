--[[
	Fouilles & Musée — point d'entrée serveur.
	Règle d'or : le serveur décide de tout ce qui vaut quelque chose (argent, drops, niveaux).
	Le client affiche et envoie des intentions.
]]
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local Services = ServerScriptService:WaitForChild("Services")
local S = {
	Data = require(Services:WaitForChild("DataService")),
	Progression = require(Services:WaitForChild("ProgressionService")),
	Box = require(Services:WaitForChild("BoxService")),
	Dig = require(Services:WaitForChild("DigService")),
	Museum = require(Services:WaitForChild("MuseumService")),
}

for _, service in S do
	if service.Init then
		service.Init(S)
	end
end
for _, service in S do
	if service.Start then
		service.Start()
	end
end

local function onPlayerAdded(player)
	local data = S.Data.Load(player)
	if not player.Parent then
		S.Data.Release(player)
		return
	end
	local plot = S.Museum.Assign(player)
	if not plot then
		player:Kick("Le serveur est complet (6 musées max).")
		return
	end
	player.CharacterAdded:Connect(function(character)
		S.Museum.SpawnCharacter(player, character)
	end)
	if player.Character then
		task.spawn(S.Museum.SpawnCharacter, player, player.Character)
	end
	S.Progression.ApplyOffline(player, data)
	data.lastOnline = os.time()
	S.Progression.CheckDaily(player, data)
	S.Museum.Refresh(player)
	S.Progression.MarkDirty(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	S.Museum.Release(player)
	S.Data.Release(player)
end)

-- Outils de test, uniquement dans Studio (jamais en jeu publié)
if game:GetService("RunService"):IsStudio() then
	local debug = Instance.new("BindableFunction")
	debug.Name = "StudioDebug"
	debug.OnInvoke = function(cmd, value)
		local player = Players:GetPlayers()[1]
		local data = player and S.Data.Get(player)
		if not data then
			return "pas de joueur"
		end
		if cmd == "money" then
			data.money += value or 1000
		elseif cmd == "research" then
			data.research += value or 10
		elseif cmd == "permits" then
			data.permits += value or 1
		elseif cmd == "skipTutorial" then
			data.tutorial = 5
		elseif cmd == "box" then
			table.insert(data.boxes, { k = value or "Basic", r = data.currentRegion })
		elseif cmd == "state" then
			return game:GetService("HttpService"):JSONEncode(data)
		end
		S.Museum.Refresh(player)
		S.Progression.MarkDirty(player)
		return "ok"
	end
	debug.Parent = game:GetService("ServerStorage")
end
