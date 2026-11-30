--[[
	Dig It! Treasure Museum — éclairage « plein soleil » (refonte v2, phase 2).
	À exécuter en Édition (barre de commande ou execute_luau). Peut être relancé sans risque.
	But : un monde très lumineux et saturé, comme les simulateurs Roblox à succès.
]]
local Lighting = game:GetService("Lighting")

Lighting.ClockTime = 14
Lighting.Brightness = 3.2
Lighting.ExposureCompensation = 0.05
Lighting.Ambient = Color3.fromRGB(128, 128, 140) -- ombres douces mais présentes (relief, nuances)
Lighting.OutdoorAmbient = Color3.fromRGB(160, 162, 178)
Lighting.EnvironmentDiffuseScale = 1
Lighting.EnvironmentSpecularScale = 0.5
Lighting.ShadowSoftness = 0.3

local function get(class, name)
	local o = Lighting:FindFirstChild(name)
	if not o then
		o = Instance.new(class)
		o.Name = name
		o.Parent = Lighting
	end
	return o
end

-- Ciel bleu net, sans voile gris
local atmo = get("Atmosphere", "Atmosphere")
atmo.Density = 0.18
atmo.Offset = 0
atmo.Color = Color3.fromRGB(205, 235, 255)
atmo.Decay = Color3.fromRGB(120, 175, 255)
atmo.Glare = 0
atmo.Haze = 0

-- Couleurs vives sans être criardes (retour de l'auteur, 2026-11-30 : plus de nuances)
local cc = get("ColorCorrectionEffect", "Vivid")
cc.Saturation = 0.12
cc.Contrast = 0.08
cc.Brightness = 0.02
cc.TintColor = Color3.new(1, 1, 1)

-- Léger éclat sur ce qui brille (néon, objets rares)
local bloom = get("BloomEffect", "Bloom")
bloom.Intensity = 0.5
bloom.Size = 24
bloom.Threshold = 2.2

local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
if dof then
	dof.Enabled = false -- pas de flou : tout doit rester net et lisible
end

-- Le sol (île, mer) est réglé par tools/BuildMap.luau

print("Éclairage plein soleil appliqué ✔")

-- Synchronisé par Rojo dans ServerStorage.Tools (ModuleScript) : require(ServerStorage.Tools.Lighting:Clone()) en Édition.
return true
