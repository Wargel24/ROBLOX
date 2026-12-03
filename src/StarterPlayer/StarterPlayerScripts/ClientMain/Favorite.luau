--[[
	Demande de favori (demande de l'auteur 2026-12-03, réglages : Config.Favorite).

	Le serveur pose l'attribut AskFavorite sur le joueur (ProgressionService.AskFavorite) aux moments forts :
	prestige 1 acheté, premier trésor Legendary posé, monde 4 débloqué ; une seule fois chacun (sauvegarde favAsks).
	Ici : on attend un écran calme (C.screenBusy faux pendant Config.Favorite.delay s : pas de fouille, de caisse,
	de menu, de cérémonie ni de gros message), puis la fenêtre Roblox standard « ajouter aux favoris »
	(AvatarEditorService:PromptSetFavorite). Abandon après maxWait s.
	« Déjà en favori ? » : GetFavoriteAsync exige que le joueur ait accordé l'accès à son inventaire
	(PromptAllowInventoryReadAccess), sinon il échoue : dans ce cas on montre la fenêtre quand même (testé 2026-12-03).
	Une demande qui arrive pendant qu'une autre attend est ignorée (une fenêtre à la fois).
]]

local AvatarEditorService = game:GetService("AvatarEditorService")
local Players = game:GetService("Players")

local Favorite = {}

local player = Players.LocalPlayer
local pending = false

local function alreadyFavorite()
	local ok, fav = pcall(function()
		return AvatarEditorService:GetFavoriteAsync(game.PlaceId, Enum.AvatarItemType.Asset)
	end)
	return ok and fav == true
end

local function ask(C)
	if pending or game.PlaceId == 0 then
		return
	end
	pending = true
	task.spawn(function()
		local F = C.Config.Favorite
		local start, calmSince = os.clock(), nil
		while os.clock() - start < F.maxWait do
			if C.screenBusy and C.screenBusy() then
				calmSince = nil
			else
				calmSince = calmSince or os.clock()
				if os.clock() - calmSince >= F.delay then
					if not alreadyFavorite() then
						pcall(function()
							AvatarEditorService:PromptSetFavorite(game.PlaceId, Enum.AvatarItemType.Asset, true)
						end)
					end
					break
				end
			end
			task.wait(0.25)
		end
		pending = false
	end)
end

function Favorite.init(C)
	player:GetAttributeChangedSignal("AskFavorite"):Connect(function()
		if player:GetAttribute("AskFavorite") then
			ask(C)
		end
	end)
	if player:GetAttribute("AskFavorite") then
		ask(C)
	end
end

return Favorite
