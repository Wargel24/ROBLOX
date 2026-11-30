--[[
	Dig It! Treasure Museum — importe les modèles 3D des objets du musée (faits dans Blender).
	À exécuter en mode Édition (require(ServerStorage.Tools.ImportItemModels:Clone()), ou execute_luau).

	Chaîne complète :
	1. assets/blender/build_assets.py -- fbx   → un FBX par objet (assets/blender/out/fbx/)
	2. Envoi de chaque FBX sur Roblox (Open Cloud, type Model) → ids notés dans IDS ci-dessous
	   (et dans assets/blender/model_ids.json)
	3. Ce script charge chaque modèle, redonne à chaque pièce sa couleur et sa matière à partir de son
	   nom (NN_R_G_B_F : F = P plastique, N néon, M métal, G verre) et le range dans
	   ReplicatedStorage.ItemModels.<id>. Visuals.item s'en sert dès qu'il existe.
	Remplace les modèles déjà importés. Pense à sauvegarder la place ensuite.
]]
local InsertService = game:GetService("InsertService")
local RS = game:GetService("ReplicatedStorage")

local IDS = {
	-- id de l'objet = id de l'asset Roblox (0 = pas encore envoyé)
	r1_manette = 121550135497551, r1_cartouche = 0, r1_joystick = 89590386488710, r1_poche = 127962116516275, r1_borne = 0,
	r1_bois = 71332541538662, r1_grise = 89075446541900, r1_noire = 120471487880900, r1_portable = 135004913697284, r1_blanche = 89012809862534, r1_tour = 109298009863587,
	r2_cassette = 0, r2_casque = 0, r2_vinyle = 0, r2_radio = 0, r2_guitare = 0,
	r3_clapet = 0, r3_oeuf = 0, r3_mp3 = 0, r3_photo = 0, r3_ordi = 0,
	r4_robot = 0, r4_toupie = 0, r4_dino = 0, r4_heros = 0, r4_fusee = 0,
	r5_disquette = 0, r5_vr = 0, r5_holo = 0, r5_couronne = 0, r5_dragon = 0,
}

-- Modèles téléchargés (assets/blender/import_glb.py) : une texture de couleur par objet
-- (ids aussi dans assets/blender/texture_ids.json). r1_tour n'en a pas : pièces nommées NN_R_G_B_F.
local TEXTURES = {
	r1_manette = "rbxassetid://93290426070146",
	r1_joystick = "rbxassetid://127588411406689",
	r1_poche = "rbxassetid://138723576381767",
	r1_bois = "rbxassetid://96777107586137",
	r1_grise = "rbxassetid://107231357968327",
	r1_noire = "rbxassetid://93190848358410",
	r1_portable = "rbxassetid://106551367283801",
	r1_blanche = "rbxassetid://73934952885019",
}

local folder = RS:FindFirstChild("ItemModels")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "ItemModels"
	folder.Parent = RS
end

local function restyle(part)
	local r, g, b, flag = part.Name:match("^%d+_(%d+)_(%d+)_(%d+)_(%a)")
	if not r then
		return
	end
	part.Color = Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b))
	part.Material = Enum.Material.SmoothPlastic
	part.Reflectance = 0
	part.Transparency = 0
	if flag == "N" then
		part.Material = Enum.Material.Neon
	elseif flag == "M" then
		part.Reflectance = 0.18
	elseif flag == "G" then
		part.Material = Enum.Material.Glass
		part.Transparency = 0.4
	end
	if part:IsA("MeshPart") then
		part.TextureID = ""
	end
	for _, c in part:GetChildren() do
		if c:IsA("SurfaceAppearance") or c:IsA("Decal") or c:IsA("Texture") then
			c:Destroy()
		end
	end
	part.Anchored = true
	part.CanCollide = false
	part.CastShadow = true
end

local done, missing, failed = 0, {}, {}
for id, assetId in IDS do
	if assetId == 0 then
		table.insert(missing, id)
		continue
	end
	local ok, container = pcall(InsertService.LoadAsset, InsertService, assetId)
	if not ok then
		table.insert(failed, id .. " (" .. tostring(container) .. ")")
		continue
	end
	local model = Instance.new("Model")
	model.Name = id
	for _, d in container:GetDescendants() do
		if d:IsA("BasePart") then
			if TEXTURES[id] and d:IsA("MeshPart") then
				for _, c in d:GetChildren() do
					if c:IsA("SurfaceAppearance") then
						c:Destroy()
					end
				end
				d.TextureID = TEXTURES[id]
				d.Color = Color3.new(1, 1, 1)
				d.Material = Enum.Material.SmoothPlastic
				d.Anchored = true
				d.CanCollide = false
			else
				restyle(d)
			end
			d.Parent = model
		end
	end
	container:Destroy()
	local old = folder:FindFirstChild(id)
	if old then
		old:Destroy()
	end
	model.Parent = folder
	done += 1
	task.wait()
end
table.sort(missing)
print(("ItemModels : %d importé(s), %d sans id, %d échec(s)"):format(done, #missing, #failed))
for _, f in failed do
	warn("  échec : " .. f)
end
return { done = done, missing = missing, failed = failed }
