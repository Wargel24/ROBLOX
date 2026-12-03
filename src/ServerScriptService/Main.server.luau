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
	City = require(Services:WaitForChild("CityService")),
	Leaderboard = require(Services:WaitForChild("LeaderboardService")),
	Drill = require(Services:WaitForChild("DrillService")),
	Collect = require(Services:WaitForChild("CollectService")),
	Practice = require(Services:WaitForChild("PracticeService")),
	Boss = require(Services:WaitForChild("BossService")), -- boss de la zone gaming (arène de la place)
	Pass = require(Services:WaitForChild("PassService")),
	Stats = require(Services:WaitForChild("StatsService")),
	Quest = require(Services:WaitForChild("QuestService")), -- quêtes de la semaine
	PlayLog = require(Services:WaitForChild("PlaylogService")), -- journal de test (Studio seulement)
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
	if not data then
		-- Lecture impossible (panne Roblox) : surtout ne pas jouer sur une partie neuve qui écraserait la vraie
		player:Kick("Your save couldn't load. Please rejoin in a minute!")
		return
	end
	if not player.Parent then
		S.Data.Release(player)
		return
	end
	local plot = S.Museum.Assign(player)
	if not plot then
		player:Kick("This server is full (6 museums max).")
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
	S.Museum.Refresh(player)
	S.Progression.MarkDirty(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	S.Museum.Release(player)
	S.Stats.Flush(player)
	S.Data.Release(player)
end)

-- Outils de test, uniquement dans Studio (jamais en jeu publié)
if game:GetService("RunService"):IsStudio() then
	require(ServerScriptService:WaitForChild("StudioDebug"))(S)
end
