--[[
	Dig It! Treasure Museum — importe les modèles 3D des objets du musée (faits dans Blender).
	À exécuter en mode Édition (require(ServerStorage.Tools.ImportItemModels:Clone()), ou execute_luau).

	Chaîne complète :
	1. assets/blender/import_glb.py            → un FBX par objet (assets/blender/out/fbx/)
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
	-- id de l'objet = id de l'asset Roblox (modèles fournis par l'auteur)
	box_crate = 96394454193133, -- caisse des box (teintée par Visuals.box)
	drill = 127425138128033, -- foreuse de l'arrière-boutique (mèche teintée par DrillService)
	r1_manette = 121550135497551,
	r1_joystick = 89590386488710,
	r1_poche = 127962116516275,
	r1_bois = 125724128756446,
	r1_grise = 89075446541900,
	r1_noire = 120471487880900,
	r1_portable = 135004913697284,
	r1_blanche = 89012809862534,
	r1_tour = 109298009863587,
	r3_ordi = 133960443488621,
	r1_vague = 106354027650310,
	r1_pad = 83262117502877,
	r1_croix = 107979353372360,
	r1_pro = 70751096478002,
	r1_boite = 74648779748830,
	r1_media = 138566045837498,
	r1_monolithe = 119333452356986,
	r3_brique = 86510370871218,
	r3_notch = 105952182273097,
	r3_triple = 94103345848379,
	r3_portable = 123034477457519,
	r3_alu = 73177699173993,
	r3_terminal = 78194785144287,
	r3_clavier = 132765593186533,
	r3_tour = 105765448300251,
	r3_carte = 94714537142338,
	r3_fauteuil = 73567898483102,
	r1_mouvement = 106254322608744,
	r1_gros = 72049292958502,
	r3_tablette = 135042450993339,
	r3_ecran = 124176740190979,
	r5_vr = 126227063526677,
	r3_clapet = 92848440523513,
	r4_souris = 112861258573231,
	r4_casque = 72770298230978,
	r4_canette = 134677553027627,
	r4_disque = 86803187732774,
	r4_micro = 77772635313365,
	r4_tele = 104344253936156,
	r5_tablette = 92435781303926,
	r5_galaxy = 74413591323171,
	r5_drone = 118684575331012,
	r5_robot = 114631448959853,
}

-- Modèles téléchargés (assets/blender/import_glb.py) : une texture de couleur par objet
-- (ids aussi dans assets/blender/texture_ids.json). les objets absents de cette liste ont des pièces nommées NN_R_G_B_F.
local TEXTURES = {
	r1_manette = "rbxassetid://93290426070146",
	r1_joystick = "rbxassetid://127588411406689",
	r1_poche = "rbxassetid://138723576381767",
	r1_bois = "rbxassetid://127933901849525",
	r1_grise = "rbxassetid://107231357968327",
	r1_noire = "rbxassetid://93190848358410",
	r1_portable = "rbxassetid://106551367283801",
	r1_blanche = "rbxassetid://73934952885019",
	r1_mouvement = "rbxassetid://128784861801362",
	r1_pro = "rbxassetid://119850701475723",
	r1_pad = "rbxassetid://138807889348005",
	r3_brique = "rbxassetid://71338938412688",
	r1_vague = "rbxassetid://118724185736307",
	r1_croix = "rbxassetid://118165564792548",
	r3_clavier = "rbxassetid://85215616061414",
	r3_fauteuil = "rbxassetid://123288893151226",
	r3_terminal = "rbxassetid://95909163115774",
	r3_portable = "rbxassetid://80213369834971",
	r3_alu = "rbxassetid://136332243653812",
	r3_tour = "rbxassetid://121744384317531",
	r1_media = "rbxassetid://93002596493421",
	r3_notch = "rbxassetid://74042837123271",
	r3_clapet = "rbxassetid://88564862636455",
	r4_canette = "rbxassetid://134627572787428",
	r4_micro = "rbxassetid://85573359595414",
	r5_tablette = "rbxassetid://84224227663246",
	r5_galaxy = "rbxassetid://94314345722355",
	r5_drone = "rbxassetid://108473539975217",
	r5_robot = "rbxassetid://99391108062841",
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
