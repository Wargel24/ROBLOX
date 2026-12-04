--[[
	UIKit : petites briques d'interface + « juice » (sons, particules, secousses, pulsations).
]]
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local UIKit = {}

-- Prix en Robux : le symbole Robux des polices Roblox (U+E002) devant le nombre, comme dans Christmas Fizz.
-- Tout prix en Robux affiché au joueur passe par ici (jamais « R$ » écrit à la main).
UIKit.ROBUX = utf8.char(0xE002)
function UIKit.robux(price)
	return UIKit.ROBUX .. " " .. tostring(price)
end

-- PALETTE « SABLE + TURQUOISE ÉGYPTIEN + OR » (décision de l'auteur, 2026-11-30).
-- Règle : jamais de couleur pâle ; les fonds sont du sable chaud, les bandeaux turquoise profond, les cadres or.
UIKit.Colors = {
	-- Fonds sombres (écrans plein écran : fouille, roue, toasts) : bleu nuit égyptien
	bg = Color3.fromRGB(20, 40, 58),
	panel = Color3.fromRGB(16, 72, 84),
	panel2 = Color3.fromRGB(150, 125, 95), -- bouton indisponible (sable sombre, pas gris pâle)
	accent = Color3.fromRGB(255, 190, 20), -- or
	green = Color3.fromRGB(60, 210, 60),
	red = Color3.fromRGB(235, 60, 60),
	blue = Color3.fromRGB(0, 195, 190),
	text = Color3.new(1, 1, 1),
	muted = Color3.fromRGB(240, 215, 160),
	dark = Color3.fromRGB(14, 30, 44),
}

-- Palette des menus (panneaux sable) : texte brun foncé, cases sable doré, couleurs vives
UIKit.Light = {
	bg = Color3.fromRGB(236, 196, 128),
	panel = Color3.fromRGB(250, 220, 160),
	panel2 = Color3.fromRGB(150, 125, 95),
	accent = Color3.fromRGB(255, 150, 0),
	green = Color3.fromRGB(60, 210, 60),
	red = Color3.fromRGB(235, 60, 60),
	blue = Color3.fromRGB(0, 180, 175),
	text = Color3.fromRGB(62, 36, 18),
	muted = Color3.fromRGB(120, 78, 40),
	dark = Color3.fromRGB(90, 58, 30),
	good = Color3.fromRGB(25, 130, 35), -- texte vert lisible sur sable
	bad = Color3.fromRGB(190, 30, 40), -- texte rouge lisible sur sable
}

-- Couleurs vives du HUD (style « cartoon » : remplissage en dégradé + contour sombre)
UIKit.Vivid = {
	gold = Color3.fromRGB(255, 190, 20),
	orange = Color3.fromRGB(255, 132, 30),
	green = Color3.fromRGB(70, 210, 60),
	blue = Color3.fromRGB(30, 140, 255),
	purple = Color3.fromRGB(160, 80, 250),
	pink = Color3.fromRGB(255, 80, 150),
	teal = Color3.fromRGB(0, 190, 180),
	red = Color3.fromRGB(240, 60, 60),
	navy = Color3.fromRGB(14, 52, 64),
	outline = Color3.fromRGB(30, 20, 12),
}

UIKit.Theme = {
	body = Color3.fromRGB(236, 196, 128), -- fond des panneaux : sable chaud
	inner = Color3.fromRGB(250, 220, 160), -- cases et lignes dans un panneau (sable doré)
	innerEdge = Color3.fromRGB(190, 130, 50),
	headerTop = Color3.fromRGB(0, 190, 180), -- bandeau titre : turquoise égyptien
	headerBottom = Color3.fromRGB(0, 120, 128),
	gold = Color3.fromRGB(255, 190, 20), -- cadres
	goldDark = Color3.fromRGB(190, 120, 10),
	ink = Color3.fromRGB(62, 36, 18), -- texte brun foncé sur sable
	inkSoft = Color3.fromRGB(120, 78, 40),
	outline = Color3.fromRGB(30, 20, 12), -- contour des textes blancs et des boutons
	money = Color3.fromRGB(90, 255, 60), -- vert fluo
	token = Color3.fromRGB(185, 100, 255), -- tokens (compteur du HUD, haut du Store)
	luck = Color3.fromRGB(255, 165, 0),
}

-- Une couleur par rôle : l'enfant comprend sans lire
UIKit.Role = {
	-- aller, naviguer, se téléporter, Skip, Finish, Rotate : bleu vif. Règle de l'auteur (2026-12-03) : AUCUN bouton qui
	-- marche ne doit paraître grisé (gris = ce qui ne marche pas, réservé à `off`) ; le turquoise faisait grisé.
	go = Color3.fromRGB(30, 140, 255),
	ok = Color3.fromRGB(60, 210, 60), -- valider, récupérer, acheter
	special = Color3.fromRGB(255, 190, 20), -- spécial, récompense (or)
	danger = Color3.fromRGB(235, 55, 55), -- fermer, annuler
	off = Color3.fromRGB(150, 125, 95), -- indisponible (sable sombre)
	dig = Color3.fromRGB(255, 120, 10), -- action principale : creuser
	token = Color3.fromRGB(150, 80, 240), -- payer en tokens (violet de la pièce, 2026-12-03)
	store = Color3.fromRGB(30, 140, 255), -- ranger un trésor dans la barre (bleu vif : le turquoise faisait « bloqué », retour de l'auteur 2026-12-02)
}

-- Icônes 3D (rendues dans Blender, ids dans Config.Icons) : renvoie l'image d'une clé, ou nil
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Config"))
function UIKit.icon(key)
	return Config.Icons and Config.Icons[key]
end

-- Image (icône 3D) qui garde ses proportions
function UIKit.image(props)
	local p = { BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit }
	for k, v in props do
		p[k] = v
	end
	return UIKit.new("ImageLabel", p)
end

-- math.clamp qui ne plante jamais : si le max passe sous le min (petit écran, téléphone encore en portrait
-- au démarrage), le min gagne. math.clamp lève une erreur dans ce cas et arrêtait tout le client
-- (iPhone 2026-12-02 : plus de HUD).
function UIKit.clamp(x, lo, hi)
	if hi < lo then
		hi = lo
	end
	return math.clamp(x, lo, hi)
end

-- Épaisseur de contour proportionnelle à l'écran (fin sur téléphone, épais sur PC)
function UIKit.px(n)
	local cam = workspace.CurrentCamera
	local h = cam and cam.ViewportSize.Y or 0
	if h < 200 then
		h = 720 -- la caméra ne connaît pas encore la taille de l'écran au démarrage
	end
	return math.max(1, math.floor(n * h / 720 + 0.5))
end

function UIKit.gradient(parent, top, bottom)
	return UIKit.new("UIGradient", {
		Color = ColorSequence.new(top, bottom), Rotation = 90, Parent = parent,
	})
end

-- Texte blanc lisible sur n'importe quel fond
function UIKit.outlineText(label, thickness, color)
	local s = UIKit.new("UIStroke", {
		Color = color or UIKit.Vivid.outline, Thickness = thickness or UIKit.px(2.5),
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, LineJoinMode = Enum.LineJoinMode.Round, Parent = label,
	})
	return s
end

-- BOUTONS « JOUET » (retour de l'auteur, 2026-12-01) : une face colorée posée sur une lèvre plus
-- foncée qui dépasse en bas (relief 3D), contour noir épais, reflet blanc en haut. À l'appui, la face
-- descend sur la lèvre. Le fond du TextButton fait la lèvre ; la face est un enfant « Face » (ZIndex 0,
-- donc sous tout ce que les appelants ajoutent) ; un UIPadding « Press » réserve la lèvre en bas, si bien
-- que les textes et icônes des appelants restent centrés sur la face et descendent avec elle.
local LIP = 0.13 -- hauteur de la lèvre (part de la hauteur du bouton)

local function faceColors(color)
	return color:Lerp(Color3.new(1, 1, 1), 0.2), color:Lerp(Color3.new(0, 0, 0), 0.08)
end
local function lipColor(color)
	return color:Lerp(Color3.new(0, 0, 0), 0.42)
end

-- STYLE « CARTOON » (essai 2026-12-02, forme du pack Essential Cartoon UI de Viral Templates, teinte du
-- jeu) : dégradé + reflets diagonaux, moitié basse ombrée, double contour (sombre dehors, clair dedans),
-- coins peu arrondis, texture marbre légère. false = boutons jouets et panneaux d'avant.
-- Images : celles du pack (assets Roblox de Viral Templates, licence = usage en jeu, crédit dans CREDITS.md).
UIKit.CARTOON = true
local CARTOON_IMG = {
	streak = "rbxassetid://95121139594755", -- trait diagonal fin (boutons)
	streakWide = "rbxassetid://115442709250491",
	wedge = "rbxassetid://103668051509088", -- coin clair à gauche des boutons
	glow = "rbxassetid://127979258550460", -- trait flou (bandeaux)
	glow2 = "rbxassetid://95870012216982",
	band = "rbxassetid://124634433807134", -- larges bandes claires (bandeaux)
	band2 = "rbxassetid://118199966814893",
	band3 = "rbxassetid://85786621103294",
	headerMarble = "rbxassetid://71040658569420", -- bande marbrée du bandeau
	bodyMarble = "rbxassetid://85185621444694", -- marbre du corps des panneaux
	topo = "rbxassetid://101816738554654", -- courbes de niveau (bouton fermer)
}
UIKit.CartoonImages = CARTOON_IMG
local CARTOON_OUTLINE = Color3.fromRGB(12, 36, 50) -- bleu nuit (contour extérieur, comme le pack)

-- Double contour du pack : un trait sombre à l'extérieur, un trait clair à l'intérieur du bord
function UIKit.doubleStroke(obj, outer, inner, outerPx, innerPx)
	local o = UIKit.new("UIStroke", {
		Name = "Outer", Color = outer or CARTOON_OUTLINE, Thickness = UIKit.px(outerPx or 3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round, Parent = obj,
	})
	local i = UIKit.new("UIStroke", {
		Name = "Inner", Color = inner or Color3.fromRGB(235, 240, 245), Thickness = UIKit.px(innerPx or 2), ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round, Parent = obj,
	})
	pcall(function()
		i.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		i.ZIndex = 2
	end)
	return o, i
end

-- Ombre sur la moitié basse (le pack assombrit le bas de chaque bouton et bandeau)
local function lowerShade(parent, from, transparency)
	local f = UIKit.new("Frame", {
		Name = "Shade", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = transparency or 0.9, BorderSizePixel = 0,
		Position = UDim2.fromScale(0, from or 0.5), Size = UDim2.fromScale(1, 1 - (from or 0.5)), ZIndex = 0, Parent = parent,
	})
	return f
end

-- Reflets diagonaux : { image, x, largeur } posés dans un cadre qui coupe ce qui dépasse
local BUTTON_STREAKS = {
	{ "wedge", 0.0, 0.18 }, { "streakWide", 0.05, 0.18 },
	{ "streak", 0.34, 0.18 }, { "streak", 0.39, 0.18 },
	{ "streak", 0.7, 0.18 }, { "streak", 0.76, 0.18 }, { "streak", 0.82, 0.18 },
}
local HEADER_STREAKS = {
	{ "glow", 0.05, 0.16, -0.23, 1.42 }, { "glow", 0.21, 0.16, -0.23, 1.42 }, { "glow", 0.4, 0.16, -0.3, 1.42 },
	{ "glow2", 0.54, 0.16, -0.23, 1.42 }, { "glow2", 0.84, 0.16, 0.45, 1.42 },
	{ "band", 0.15, 0.25, -0.04, 1.03 }, { "band2", 0.3, 0.16, -0.03, 0.98 }, { "band3", 0.37, 0.13, -0.03, 0.98 },
	{ "band2", 0.55, 0.16, -0.02, 0.98 }, { "band2", 0.75, 0.16, -0.04, 1.11 },
}
local function streaks(parent, list, transparency)
	local clip = UIKit.new("Frame", {
		Name = "Gloss", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, ZIndex = 0, Parent = parent,
	})
	for _, s in list do
		UIKit.new("ImageLabel", {
			BackgroundTransparency = 1, Image = CARTOON_IMG[s[1]], ImageTransparency = transparency or 0.4, ScaleType = Enum.ScaleType.Stretch,
			Position = UDim2.fromScale(s[2], s[4] or 0.02), Size = UDim2.fromScale(s[3], s[5] or 0.98), ZIndex = 0, Parent = clip,
		})
	end
	return clip
end
UIKit.streaks = function(parent, kind, transparency)
	return streaks(parent, kind == "header" and HEADER_STREAKS or BUTTON_STREAKS, transparency)
end

-- LUMIÈRES DES CARTES DE BOUTIQUE (demande de l'auteur 2026-12-02 : « effets de lumière autour des cases et à
-- l'intérieur ») : halo coloré qui respire autour de la carte ; dedans, sous les textes : lumière en haut, ombre
-- en bas, reflets diagonaux du pack, rayons qui tournent et lueur ronde derrière l'icône, éclat qui traverse la
-- carte de temps en temps (en vague d'une carte à l'autre : opts.order), étincelles autour de l'icône.
-- L'intérieur est un CanvasGroup aux coins de la carte : rien ne dépasse, même tourné.
-- opts : glow (couleur du halo), corner (arrondi de la carte), icon = { x, y, taille } (centre des rayons, taille
-- en hauteur de carte), order (rang de la carte), sparkles (nombre d'étincelles).
local function nsk(t, v)
	return NumberSequenceKeypoint.new(t, v)
end
function UIKit.cardLights(card, opts)
	opts = opts or {}
	local white = Color3.new(1, 1, 1)
	local glow = opts.glow or white
	local tweens = {}
	local function loop(obj, info, goal)
		local t = TweenService:Create(obj, info, goal)
		t:Play()
		table.insert(tweens, t)
	end
	card.Destroying:Connect(function()
		for _, t in tweens do
			t:Cancel()
		end
	end)
	-- Halo autour : deux traits larges et transparents hors du bord, qui respirent
	for i, w in { 7, 15 } do
		local s = UIKit.new("UIStroke", {
			Name = "Glow" .. i, Color = glow, Thickness = UIKit.px(w), Transparency = 0.2 + i * 0.22,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Round, Parent = card,
		})
		pcall(function()
			s.BorderStrokePosition = Enum.BorderStrokePosition.Outer
			s.ZIndex = -1
		end)
		loop(s, TweenInfo.new(1.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = math.min(0.95, s.Transparency + 0.25) })
	end

	local fx = UIKit.new("CanvasGroup", { Name = "Lights", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 0, Parent = card })
	UIKit.corner(fx, opts.corner or 0.1)
	-- Lumière en haut, ombre en bas
	local top = UIKit.new("Frame", { BackgroundColor3 = white, BorderSizePixel = 0, Size = UDim2.fromScale(1, 0.55), ZIndex = 0, Parent = fx })
	UIKit.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ nsk(0, 0.7), nsk(1, 1) }), Parent = top })
	local low = UIKit.new("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Position = UDim2.fromScale(0, 0.62), Size = UDim2.fromScale(1, 0.38), ZIndex = 0, Parent = fx,
	})
	UIKit.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ nsk(0, 1), nsk(1, 0.78) }), Parent = low })
	streaks(fx, BUTTON_STREAKS, 0.8)
	-- Rayons + lueur ronde derrière l'icône
	local icon = opts.icon or { 0.5, 0.18, 0.75 }
	local hub = UIKit.new("Frame", {
		Name = "Rays", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(icon[1], icon[2]),
		Size = UDim2.fromScale(icon[3], icon[3]), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 0, Parent = fx,
	})
	local rayFade = NumberSequence.new({ nsk(0, 1), nsk(0.1, 0.85), nsk(0.5, 0.2), nsk(0.9, 0.85), nsk(1, 1) })
	for k = 0, 5 do
		local ray = UIKit.new("Frame", {
			BackgroundColor3 = white, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.14, 1), Rotation = k * 30, ZIndex = 0, Parent = hub,
		})
		UIKit.new("UIGradient", { Rotation = 90, Transparency = rayFade, Parent = ray })
		-- 6 traits à 30° : après 30° de rotation on retombe sur la même image (boucle sans à-coup)
		loop(ray, TweenInfo.new(5, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = k * 30 + 30 })
	end
	for _, s in { 0.62, 0.44, 0.28 } do
		local c = UIKit.new("Frame", {
			BackgroundColor3 = white, BackgroundTransparency = 0.72, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(s, s), ZIndex = 0, Parent = hub,
		})
		UIKit.corner(c, 0.5)
	end
	loop(UIKit.getScale(hub), TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.12 })
	-- Éclat qui traverse la carte
	local sweep = UIKit.new("Frame", {
		BackgroundColor3 = white, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(-0.4, 0.5),
		Size = UDim2.fromScale(0.28, 1.8), Rotation = 22, ZIndex = 0, Parent = fx,
	})
	UIKit.new("UIGradient", { Transparency = NumberSequence.new({ nsk(0, 1), nsk(0.5, 0.4), nsk(1, 1) }), Parent = sweep })
	task.spawn(function()
		task.wait(0.6 + (opts.order or 0) * 0.12)
		while sweep.Parent do
			sweep.Position = UDim2.fromScale(-0.4, 0.5)
			TweenService:Create(sweep, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Position = UDim2.fromScale(1.4, 0.5) }):Play()
			task.wait(4)
		end
	end)
	-- Étincelles autour de l'icône (au-dessus d'elle, jamais sur les textes)
	for _ = 1, opts.sparkles or 3 do
		local sp = UIKit.new("Frame", {
			Name = "Sparkle", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromScale(0.12, 0.12),
			SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 2, Parent = card,
		})
		for _, size in { UDim2.fromScale(1, 0.2), UDim2.fromScale(0.2, 1) } do
			local bar = UIKit.new("Frame", {
				BackgroundColor3 = Color3.fromRGB(255, 252, 215), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5), Size = size, ZIndex = 2, Parent = sp,
			})
			UIKit.corner(bar, 0.5)
		end
		local sc = UIKit.getScale(sp)
		sc.Scale = 0
		task.spawn(function()
			task.wait(math.random() * 2.5)
			while sp.Parent do
				sp.Position = UDim2.fromScale(0.14 + math.random() * 0.72, 0.05 + math.random() * 0.25)
				sp.Rotation = math.random(0, 1) * 45
				TweenService:Create(sc, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
				task.wait(0.35)
				TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 }):Play()
				task.wait(0.4 + 0.8 + math.random() * 1.8)
			end
		end)
	end
	return fx
end

-- Bouton façon pack : face en dégradé pleine hauteur, ombre en bas, reflets, double contour ; à l'appui il
-- rétrécit un peu. Mêmes noms d'enfants que le bouton jouet (Face) pour recolor / fade.
local function cartoonBody(b, color, round, strokePx)
	local top, bottom = faceColors(color)
	b.BackgroundColor3 = bottom
	b.BackgroundTransparency = 0
	local r = (round or 0.25) * 0.45
	UIKit.corner(b, r)
	local face = UIKit.new("Frame", {
		Name = "Face", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 0, Parent = b,
	})
	UIKit.corner(face, r)
	UIKit.gradient(face, top, bottom)
	local shade = lowerShade(face, 0.5, 0.88)
	UIKit.corner(shade, r)
	streaks(face, BUTTON_STREAKS, 0.55)
	local stroke = UIKit.doubleStroke(b, CARTOON_OUTLINE, Color3.fromRGB(240, 245, 235), (strokePx or 3) * 0.85, 2)
	b.MouseButton1Down:Connect(function()
		UIKit.getScale(b).Scale = 0.94
	end)
	local function release()
		UIKit.getScale(b).Scale = 1
	end
	b.MouseButton1Up:Connect(release)
	b.MouseLeave:Connect(release)
	b.Activated:Connect(function()
		UIKit.sound("ui", 1, 0.45)
	end)
	return stroke, face
end

-- Habille un TextButton en bouton jouet. Renvoie le contour et la face.
local function toyBody(b, color, round, strokePx)
	if UIKit.CARTOON then
		return cartoonBody(b, color, round, strokePx)
	end
	b.BackgroundColor3 = lipColor(color)
	b.BackgroundTransparency = 0
	UIKit.corner(b, round)
	local pad = UIKit.new("UIPadding", { Name = "Press", PaddingBottom = UDim.new(LIP, 0), Parent = b })
	local face = UIKit.new("Frame", {
		Name = "Face", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 0, Parent = b,
	})
	UIKit.corner(face, round)
	UIKit.gradient(face, faceColors(color))
	-- Reflet en haut de la face
	local shine = UIKit.new("Frame", {
		Name = "Shine", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.68, BorderSizePixel = 0,
		Position = UDim2.fromScale(0.07, 0.08), Size = UDim2.fromScale(0.86, 0.3), ZIndex = 0, Parent = face,
	})
	UIKit.corner(shine, 0.5)
	local stroke = UIKit.new("UIStroke", {
		Color = UIKit.Vivid.outline, Thickness = UIKit.px(strokePx or 3.5),
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b,
	})
	b.MouseButton1Down:Connect(function()
		pad.PaddingTop, pad.PaddingBottom = UDim.new(LIP, 0), UDim.new(0, 0)
		UIKit.getScale(b).Scale = 0.97
	end)
	local function release()
		pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 0), UDim.new(LIP, 0)
		UIKit.getScale(b).Scale = 1
	end
	b.MouseButton1Up:Connect(release)
	b.MouseLeave:Connect(release)
	b.Activated:Connect(function()
		UIKit.sound("ui", 1, 0.45)
	end)
	return stroke, face
end

-- Change la couleur d'un bouton déjà créé (chunky, roleButton, button) : face et lèvre
function UIKit.recolor(b, color)
	local face = b:FindFirstChild("Face")
	local g = face and face:FindFirstChildOfClass("UIGradient")
	if g then
		local top, bottom = faceColors(color)
		g.Color = ColorSequence.new(top, bottom)
		b.BackgroundColor3 = UIKit.CARTOON and bottom or lipColor(color)
	end
end

-- Rend un bouton jouet plus ou moins transparent (face + lèvre ; ex. case vide de la barre d'objets)
function UIKit.fade(b, transparency)
	b.BackgroundTransparency = transparency
	local face = b:FindFirstChild("Face")
	if face then
		face.BackgroundTransparency = transparency
		for _, name in { "Gloss", "Shade" } do -- (reflets et ombre du style cartoon : cachés sur une case vide)
			local c = face:FindFirstChild(name)
			if c then
				c.Visible = transparency < 0.5
			end
		end
	end
end

-- Gros bouton coloré : face en dégradé sur lèvre foncée, contour sombre, reflet
function UIKit.chunky(props)
	local color = props.Color or UIKit.Vivid.orange
	local b = UIKit.new("TextButton", {
		Name = props.Name, Text = "", AutoButtonColor = false,
		Size = props.Size, Position = props.Position, AnchorPoint = props.AnchorPoint,
		SizeConstraint = props.SizeConstraint or Enum.SizeConstraint.RelativeXY,
		LayoutOrder = props.LayoutOrder or 0, Visible = props.Visible ~= false, Parent = props.Parent,
	})
	local stroke = toyBody(b, color, props.Round or 0.28, props.StrokePx)
	return b, stroke
end

-- Pastille rouge (compteur ou « ! »)
function UIKit.badge(parent)
	local badge = UIKit.label({
		Text = "", BackgroundColor3 = UIKit.Vivid.red, BackgroundTransparency = 0, AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.4, 0.4), SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Position = UDim2.fromScale(0.9, 0.1), Visible = false, ZIndex = 5, Parent = parent,
	})
	UIKit.corner(badge, 0.5)
	UIKit.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = UIKit.px(2.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = badge })
	UIKit.new("UIPadding", { PaddingTop = UDim.new(0.12, 0), PaddingBottom = UDim.new(0.12, 0), PaddingLeft = UDim.new(0.12, 0), PaddingRight = UDim.new(0.12, 0), Parent = badge })
	return badge
end

-- Pièce dessinée (pas d'emoji : rendu identique partout). props.Kind = "gold" (défaut) ou "token" (violette)
local COIN_STYLES = {
	gold = { Color3.fromRGB(255, 230, 90), Color3.fromRGB(240, 150, 10), Color3.fromRGB(150, 80, 0), Color3.fromRGB(200, 120, 0), Color3.fromRGB(255, 245, 190), "★" },
	token = { Color3.fromRGB(190, 140, 255), Color3.fromRGB(110, 60, 220), Color3.fromRGB(50, 20, 120), Color3.fromRGB(80, 40, 170), Color3.fromRGB(235, 220, 255), "T" },
}
function UIKit.coin(props)
	local s = COIN_STYLES[props.Kind or "gold"]
	local c = UIKit.new("Frame", {
		Name = props.Name, BackgroundColor3 = Color3.new(1, 1, 1), Size = props.Size, Position = props.Position, AnchorPoint = props.AnchorPoint,
		SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = props.ZIndex or 1, LayoutOrder = props.LayoutOrder or 0, Parent = props.Parent,
	})
	UIKit.corner(c, 0.5)
	UIKit.gradient(c, s[1], s[2])
	UIKit.new("UIStroke", { Color = s[3], Thickness = UIKit.px(3), Parent = c })
	local inner = UIKit.new("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62), ZIndex = c.ZIndex, Parent = c,
	})
	UIKit.corner(inner, 0.5)
	UIKit.new("UIStroke", { Color = s[4], Thickness = UIKit.px(2.5), Parent = inner })
	UIKit.label({ Text = s[6], TextColor3 = s[5], Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.08), ZIndex = c.ZIndex, Parent = inner })
	return c
end

-- Compteur du HUD v2 : icône collée à gauche d'un nombre à contour, le tout aligné à droite.
-- props.Icon = emoji, ou props.Coin = "gold" | "token" ; props.Height = hauteur de la ligne (échelle) ; props.Max = taille du texte.
-- Renvoie la ligne et le label du nombre.
function UIKit.counter(props)
	local row = UIKit.new("Frame", { Name = props.Name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, props.Height or 0.2), LayoutOrder = props.LayoutOrder or 0, Parent = props.Parent })
	UIKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = props.Align or Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, UIKit.px(6)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row,
	})
	-- Slot (facultatif) : case d'icône de largeur fixe, exprimée dans l'unité de hauteur du parent (comme
	-- Height), pour que des compteurs de hauteurs différentes aient leurs icônes centrées l'une sous l'autre
	-- et leurs textes alignés au même bord
	local iconParent, iconPos, iconAnchor = row, nil, nil
	if props.Slot and (props.Image or props.Coin or props.Icon) then
		local h = props.Height or 0.2
		iconParent = UIKit.new("Frame", {
			Name = "IconSlot", BackgroundTransparency = 1, Size = UDim2.fromScale(props.Slot / h, 1),
			SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = 1, Parent = row,
		})
		iconPos, iconAnchor = UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5)
	end
	if props.Image then
		UIKit.image({ Image = props.Image, Size = UDim2.fromScale(1.15, 1.15), SizeConstraint = Enum.SizeConstraint.RelativeYY, AnchorPoint = iconAnchor, Position = iconPos, LayoutOrder = 1, Parent = iconParent })
	elseif props.Coin then
		UIKit.coin({ Kind = props.Coin, Size = UDim2.fromScale(0.9, 0.9), AnchorPoint = iconAnchor, Position = iconPos, LayoutOrder = 1, Parent = iconParent })
	elseif props.Icon then
		local icon = UIKit.label({ Text = props.Icon, Size = UDim2.fromScale(props.IconScale or 1.05, props.IconScale or 1.05), SizeConstraint = Enum.SizeConstraint.RelativeYY, AnchorPoint = iconAnchor, Position = iconPos, LayoutOrder = 1, Parent = iconParent })
		if props.IconOutline then -- (bord noir autour de l'emoji : il ressort sur le décor)
			UIKit.outlineText(icon, UIKit.px(props.IconOutline), UIKit.Theme.outline)
		end
	end
	local value = UIKit.new("TextLabel", {
		Name = "Value", BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, Text = props.Text or "0",
		TextColor3 = props.Color or Color3.new(1, 1, 1), TextSize = UIKit.textPx(props.Max or 30), AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1), TextXAlignment = Enum.TextXAlignment.Right, LayoutOrder = 2, Parent = row,
	})
	UIKit.outlineText(value, UIKit.px(props.OutlinePx or 3), UIKit.Theme.outline)
	return row, value
end

-- SONS : un seul fichier audio (« sprite ») fait par assets/audio/make_sounds.py, chaque son y est
-- une plage { début, durée } (SfxIndex, généré par le même script). Après un nouvel envoi du sprite
-- sur Roblox, changer SFX_SPRITE.
UIKit.SFX_SPRITE = "rbxassetid://114794987910749"
local SFX = require(script.Parent:WaitForChild("SfxIndex"))
-- tirés au hasard (pas d'effet mitraillette) ; place = poser ou reprendre une caisse / un trésor (pick_up 1-3
-- du Calm Sounds Pack, choix de l'auteur 2026-12-02)
local SFX_VARIANTS = { place = { "pick1", "pick2", "pick3" } }
local SFX_MIN_GAP = { coin = 0.07, tick = 0.035, dig = 0.045, ui = 0.05, tabOpen = 0.1, tabClose = 0.1 } -- un même son ne s'empile pas
local SFX_JITTER = { coin = 0.06, tick = 0.04, dig = 0.08, ui = 0.03, place = 0.03 } -- petite variation de hauteur
local sfxLast = {}
local sfxGroup = Instance.new("SoundGroup")
sfxGroup.Name = "SFX"
sfxGroup.Volume = 0.8
sfxGroup.Parent = SoundService
local sfxTemplate = Instance.new("Sound")
sfxTemplate.Name = "SfxSprite"
sfxTemplate.SoundId = UIKit.SFX_SPRITE
sfxTemplate.PlaybackRegionsEnabled = true
sfxTemplate.SoundGroup = sfxGroup
sfxTemplate.Parent = sfxGroup
task.spawn(function()
	pcall(function()
		game:GetService("ContentProvider"):PreloadAsync({ sfxTemplate })
	end)
end)

function UIKit.new(class, props, children)
	local o = Instance.new(class)
	local parent
	for k, v in props or {} do
		if k == "Parent" then
			parent = v
		else
			o[k] = v
		end
	end
	for _, c in children or {} do
		c.Parent = o
	end
	if parent then
		o.Parent = parent
	end
	return o
end

function UIKit.corner(parent, scale)
	return UIKit.new("UICorner", { CornerRadius = UDim.new(scale or 0.2, 0), Parent = parent })
end

function UIKit.stroke(parent, color, thickness)
	return UIKit.new("UIStroke", {
		Color = color or Color3.new(0, 0, 0), Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = parent,
	})
end

-- ICÔNES À LA PLACE DES EMOJIS (Free Icon Pack, 2026-12-02) : un emoji n'a pas le même dessin sur
-- téléphone, PC et console, et jure avec le style du jeu. Tout texte fait par UIKit.label / UIKit.text
-- qui est un emoji de cette table (seul, ou suivi d'une espace en début de texte) montre l'image à la
-- place : en entier si le texte n'est que l'emoji, sinon à gauche du reste du texte. Un emoji au milieu
-- d'une phrase reste un emoji (Roblox ne sait pas mettre une image dans un texte).
UIKit.EMOJI_ICONS = {
	["💰"] = "ui_cash", ["🔒"] = "ui_lock", ["🔓"] = "ui_unlock", ["⬆"] = "ui_upgrade", ["🔄"] = "ui_rebirth",
	["🎁"] = "ui_gift", ["🧲"] = "ui_magnet", ["🍀"] = "ui_clover", ["⛏"] = "ui_shovel", ["📖"] = "ui_book",
	["📜"] = "ui_scroll", ["🏆"] = "ui_trophy", ["⭐"] = "ui_star", ["👥"] = "ui_friend", ["⚙"] = "ui_gear",
	["✅"] = "ui_check", ["✔"] = "ui_check", ["🛒"] = "ui_cart", ["📦"] = "ui_box", ["🧰"] = "ui_chest",
	["🧪"] = "ui_potion", ["🎯"] = "ui_target", ["⚡"] = "ui_bolt", ["🎒"] = "ui_backpack", ["🗺"] = "ui_pin",
	-- Panneaux du monde aussi (demande de l'auteur 2026-12-02 : « partout ») : icônes 3D du jeu + Free Icon Pack
	-- (🔬 recherche = potion 🧪 du HUD depuis le 2026-12-03 : l'ancienne icône 3D hud_research n'est plus utilisée)
	["🏛"] = "hud_museum", ["🔬"] = "ui_potion", ["🛗"] = "hud_elevator", ["🎮"] = "r1_vague", ["💵"] = "ui_cash",
	["🪙"] = "ui_token", ["🚶"] = "ui_player", ["❤"] = "ui_heart", ["🌍"] = "ui_planet", ["⬇"] = "ui_arrow",
}

-- Image d'un emoji (nil si aucune) ; accepte l'emoji avec ou sans le sélecteur U+FE0F
function UIKit.emojiImage(e)
	if type(e) ~= "string" then
		return nil
	end
	local key = UIKit.EMOJI_ICONS[(e:gsub("\u{FE0F}", ""))]
	return key and UIKit.icon(key) or nil
end

-- Emoji en tête de texte : renvoie l'image et le reste du texte (ou nil)
local function leadingGlyph(text)
	local first, rest = text:match("^([^%s]+)%s+(.+)$")
	local img = first and UIKit.emojiImage(first)
	if img then
		return img, rest
	end
	return nil
end

-- Texte d'origine d'un label (avec son emoji), même quand l'emoji est montré en image
function UIKit.textOf(label)
	return label:GetAttribute("GlyphSource") or label.Text
end

-- forceKey (clé de Config.Icons) : l'emoji de tête montre cette image-là (ex. panneau CRATE DROP = la caisse du jeu)
local function glyphs(l, forceKey)
	if l:GetAttribute("Glyphs") then
		return -- (déjà branché : une seule image par label)
	end
	l:SetAttribute("Glyphs", true)
	local img, pad, shown, mode
	local own = 0 -- changements de Text faits ici (signaux différés : on les reconnaît à leur valeur)
	local wasLead = false -- (apply) l'icône de tête était déjà la même avant ce changement de texte
	local settle = 0 -- réajustements de la marge encore permis après un changement de taille / de texte
	-- resize = true : on recalcule aussi la marge à gauche (nouveau texte, nouvelle taille du label). Un simple
	-- changement de TextBounds ne fait que replacer l'icône (retour de l'auteur 2026-12-02 : « DIG », « DRILLS » et les
	-- stats frétillaient : la marge change la place du texte, donc TextBounds (TextScaled), donc la marge… à chaque
	-- image, même immobile).
	local function place(resize)
		if mode ~= "lead" or not img then
			return
		end
		local W, H = l.AbsoluteSize.X, l.AbsoluteSize.Y
		local tb = l.TextBounds
		if W < 1 or H < 1 then
			return
		end
		-- Icône de la hauteur d'une ligne de texte (plafonnée à la hauteur du label)
		local c = l:FindFirstChildOfClass("UITextSizeConstraint")
		local lineH = math.min(H, (tb.Y > 1 and tb.Y or H), c and c.MaxTextSize * 1.25 or H)
		local h = math.floor(lineH * 1.2 + 0.5)
		local gap = math.floor(h * 0.18 + 0.5)
		if resize then
			settle = 4
		elseif settle > 0 then
			settle -= 1 -- le texte a changé de taille à cause de la marge : on suit encore un peu, puis on fige
			resize = true
		end
		if resize or pad.PaddingLeft.Offset == 0 then
			local P = h + gap
			if math.abs(pad.PaddingLeft.Offset - P) >= 2 then
				pad.PaddingLeft = UDim.new(0, P)
			end
		else
			-- marge figée : l'icône suit la hauteur du texte (sans dépasser la place réservée), collée au texte
			h = math.min(h, math.floor(pad.PaddingLeft.Offset / 1.18 + 0.5))
			gap = math.floor(h * 0.18 + 0.5)
		end
		local P = pad.PaddingLeft.Offset
		local tw = tb.X
		local xa, ya = l.TextXAlignment, l.TextYAlignment
		local textLeft = xa == Enum.TextXAlignment.Left and P or xa == Enum.TextXAlignment.Right and (W - tw) or (P + (W - P - tw) / 2)
		local textTop = ya == Enum.TextYAlignment.Top and 0 or ya == Enum.TextYAlignment.Bottom and (H - tb.Y) or ((H - tb.Y) / 2)
		img.Size = UDim2.fromOffset(h, h)
		-- (les enfants sont décalés par le UIPadding : position comptée depuis P)
		img.Position = UDim2.fromOffset(math.floor(textLeft - gap - h - P + 0.5), math.floor(textTop + tb.Y / 2 - h / 2 + 0.5))
	end
	local function apply()
		local text = l.Text
		if own > 0 and text == shown then
			own -= 1
			return
		end
		local full = UIKit.emojiImage(text)
		local lead, rest
		if not full then
			lead, rest = leadingGlyph(text)
		end
		if forceKey and UIKit.icon(forceKey) then
			full = full and UIKit.icon(forceKey)
			lead = lead and UIKit.icon(forceKey)
		end
		if not (full or lead) then
			-- Texte sans emoji connu : on remet tout comme avant
			if mode then
				mode = nil
				l:SetAttribute("GlyphSource", nil)
				if img then
					img.Visible = false
				end
				if pad then
					pad.PaddingLeft = UDim.new(0, 0)
				end
			end
			shown = nil
			return
		end
		if not img then
			img = UIKit.new("ImageLabel", {
				Name = "Glyph", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, ZIndex = l.ZIndex, Parent = l,
			})
		end
		l:SetAttribute("GlyphSource", text)
		img.Visible = true
		if full then
			mode = "full"
			img.Image = full
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			img.Position = UDim2.fromScale(0.5, 0.5)
			img.Size = UDim2.fromScale(1, 1)
			if pad then
				pad.PaddingLeft = UDim.new(0, 0)
			end
			shown = " " -- (pas "" : un appelant qui vide ensuite le texte doit déclencher un changement)
		else
			wasLead = mode == "lead" and img.Image == lead
			mode = "lead"
			img.Image = lead
			img.AnchorPoint = Vector2.new(0, 0)
			if not pad then
				pad = UIKit.new("UIPadding", { Name = "GlyphPad", Parent = l })
			end
			shown = rest
		end
		if l.Text ~= shown then
			own += 1
			l.Text = shown
		end
		-- Même icône, texte qui change (argent, $/s qui montent) : la marge reste où elle est, seule l'icône suit le
		-- texte ; sinon les stats du musée se décalaient à chaque mise à jour (retour de l'auteur 2026-12-02)
		place(not wasLead)
		wasLead = false
	end
	l:GetPropertyChangedSignal("Text"):Connect(apply)
	l:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		place(true)
	end)
	l:GetPropertyChangedSignal("TextBounds"):Connect(function()
		place(false)
	end)
	l:GetPropertyChangedSignal("ZIndex"):Connect(function()
		if img then
			img.ZIndex = l.ZIndex
		end
	end)
	-- Le texte transparent (fondu) rend l'icône transparente aussi
	l:GetPropertyChangedSignal("TextTransparency"):Connect(function()
		if img then
			img.ImageTransparency = l.TextTransparency
		end
	end)
	apply()
end

-- Pour les textes qui ne viennent pas de UIKit (panneaux du monde faits par le serveur ou BuildMap)
UIKit.glyphs = glyphs

-- props.NoGlyph = true : garder l'emoji tel quel
local function maybeGlyphs(l, props)
	if props.NoGlyph then
		return
	end
	glyphs(l)
end

function UIKit.label(props)
	local p = {
		BackgroundTransparency = 1, TextColor3 = UIKit.Colors.text, Font = Enum.Font.FredokaOne,
		TextScaled = true, Text = "",
	}
	for k, v in props do
		if k ~= "NoGlyph" then
			p[k] = v
		end
	end
	local l = UIKit.new("TextLabel", p)
	maybeGlyphs(l, props)
	return l
end

-- Bouton standard (style v2) : la couleur vient de props.BackgroundColor3, texte blanc à contour.
-- Même signature qu'avant : tous les anciens appels prennent le nouveau rendu sans changement.
function UIKit.button(props)
	local color = props.BackgroundColor3 or UIKit.Role.ok
	local p = { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1) }
	for k, v in props do
		if k ~= "Text" and k ~= "BackgroundColor3" and k ~= "Max" and k ~= "TextColor3" and k ~= "Font" and k ~= "TextScaled" then
			p[k] = v
		end
	end
	local b = UIKit.new("TextButton", p)
	toyBody(b, color, 0.25, 3)
	UIKit.text({
		Name = "Label", Text = props.Text or "", Outline = true, Max = props.Max or 30, TextColor3 = props.TextColor3 or Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.88, 0.72),
		ZIndex = b.ZIndex + 1, Parent = b,
	})
	return b
end

-- Petit écran (téléphone tenu à l'horizontale, ~375 px de haut) : on agrandit panneaux et boutons
-- pour que tout reste lisible et touchable au pouce (cibles ≥ 44 px).
-- Téléphone tactile (petit écran) : les boutons du HUD sont agrandis de ce facteur pour rester au moins à
-- ~44 px sous le doigt (mesure sur Galaxy A06, 2026-12-01 : cases de la barre à 28 px, Store à 36 px)
function UIKit.touchScale()
	-- (au démarrage la caméra ne connaît pas encore la taille de l'écran : tactile = téléphone, sauf grand écran connu)
	local h = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y or 0
	return (game:GetService("UserInputService").TouchEnabled and h < 520) and 1.35 or 1
end

function UIKit.compact()
	local cam = workspace.CurrentCamera
	local h = cam and cam.ViewportSize.Y or 0
	if h < 200 then
		-- Au démarrage la caméra ne connaît pas encore la taille de l'écran (1 px) : tactile = téléphone, comme
		-- touchScale (sinon la barre d'objets, créée tout de suite, ne s'agrandissait jamais sur iPhone, 2026-12-02)
		return game:GetService("UserInputService").TouchEnabled
	end
	return h < 520
end

-- Taille de texte : comme px(), mais un téléphone garde au moins 72 % de la taille PC
-- (sinon un titre de 22 px tombe à 11 px, illisible pour un enfant)
function UIKit.textPx(n)
	return math.max(UIKit.px(n), math.floor(n * 0.72 + 0.5))
end

-- Taille d'un panneau : (w, h) en proportion de l'écran sur PC, plus grand sur téléphone
function UIKit.panelSize(w, h)
	if UIKit.compact() then
		return UDim2.fromScale(math.min(0.94, w * 1.35), math.min(0.86, h * 1.3))
	end
	return UDim2.fromScale(w, h)
end

-- Garantit une cible tactile d'au moins 44 px de haut
function UIKit.minTouch(obj)
	UIKit.new("UISizeConstraint", { MinSize = Vector2.new(0, 44), Parent = obj })
	return obj
end

-- Texte v2 : taille automatique mais plafonnée (fini les titres géants à côté de lignes minuscules).
-- props.Max = taille maxi « à 720 px de haut » (adaptée à l'écran) ; props.Outline = texte blanc à contour foncé.
function UIKit.text(props)
	local max = props.Max or 28
	local outline = props.Outline
	local p = {
		BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, TextScaled = true, Text = "",
		TextColor3 = outline and Color3.new(1, 1, 1) or UIKit.Theme.ink,
	}
	for k, v in props do
		if k ~= "Max" and k ~= "Outline" and k ~= "OutlinePx" and k ~= "NoGlyph" then
			p[k] = v
		end
	end
	local l = UIKit.new("TextLabel", p)
	UIKit.new("UITextSizeConstraint", { MaxTextSize = UIKit.textPx(max), MinTextSize = 8, Parent = l })
	if outline then
		UIKit.outlineText(l, UIKit.px(props.OutlinePx or 2.5), UIKit.Theme.outline)
	end
	maybeGlyphs(l, props)
	return l
end

-- Bouton v2 : gros, coloré selon son rôle, texte blanc à contour. props.Role = "go" | "ok" | "special" | "danger" | "off" | "dig"
function UIKit.roleButton(props)
	local color = UIKit.Role[props.Role or "ok"] or props.Color
	local b = UIKit.chunky({
		Name = props.Name, Color = color, Size = props.Size, Position = props.Position, AnchorPoint = props.AnchorPoint,
		SizeConstraint = props.SizeConstraint, LayoutOrder = props.LayoutOrder, Round = props.Round or 0.25,
		StrokePx = props.StrokePx or 3, Parent = props.Parent,
	})
	local label = UIKit.text({
		Text = props.Text or "", Outline = true, Max = props.Max or 30, OutlinePx = 2.5,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.66),
		ZIndex = b.ZIndex + 1, Parent = b,
	})
	return b, label
end

-- Habille un cadre en bandeau façon pack (titre des panneaux, des notifications) : dégradé top → bottom,
-- bande marbrée, bas ombré, reflets, double contour, coins peu arrondis
function UIKit.band(frame, top, bottom)
	local z = frame.ZIndex
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.BackgroundTransparency = 0
	UIKit.new("UICorner", { CornerRadius = UDim.new(0, UIKit.px(8)), Parent = frame })
	UIKit.gradient(frame, top, bottom or top:Lerp(Color3.new(0, 0, 0), 0.3))
	UIKit.doubleStroke(frame, CARTOON_OUTLINE, top:Lerp(Color3.new(1, 1, 1), 0.75), 3.5, 2)
	UIKit.new("ImageLabel", {
		Name = "Marble", BackgroundTransparency = 1, Image = CARTOON_IMG.headerMarble, ImageColor3 = top:Lerp(Color3.new(1, 1, 1), 0.3),
		ImageTransparency = 0.35, ScaleType = Enum.ScaleType.Stretch, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = frame,
	})
	local shade = lowerShade(frame, 0.42, 0.88)
	shade.ZIndex = z
	UIKit.new("UICorner", { CornerRadius = UDim.new(0, UIKit.px(8)), Parent = shade })
	streaks(frame, HEADER_STREAKS, 0.25).ZIndex = z
end

-- Bouton fermer façon pack (rouge vif, courbes de niveau, X blanc), carré, à droite d'un bandeau
function UIKit.closeButton(parent, z)
	local close = UIKit.chunky({
		Name = "Close", Color = Color3.fromRGB(255, 20, 70), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -UIKit.px(8), 0.5, 0),
		Size = UDim2.fromScale(0.78, 0.78), SizeConstraint = Enum.SizeConstraint.RelativeYY, Round = 0.25, StrokePx = 3, Parent = parent,
	})
	close.ZIndex = z
	if UIKit.CARTOON then
		UIKit.new("ImageLabel", {
			Name = "Topo", BackgroundTransparency = 1, Image = CARTOON_IMG.topo, ImageTransparency = 0.55, ScaleType = Enum.ScaleType.Stretch,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.3, 1.3), ZIndex = 0, Parent = close.Face.Gloss,
		})
	end
	UIKit.new("UISizeConstraint", { MinSize = Vector2.new(44, 44), Parent = close }) -- cible tactile minimale
	local x = UIKit.text({ Text = "X", Max = 40, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.72, 0.72), ZIndex = z + 1, Parent = close })
	UIKit.outlineText(x, UIKit.px(3), Color3.fromRGB(60, 0, 20))
	return close
end

-- Panneau façon pack : corps sable marbré à double contour, bandeau turquoise posé dessus (bande marbrée,
-- reflets, bas ombré), titre à gauche avec ombre décalée, bouton fermer rouge à courbes de niveau.
local function cartoonPanel(props)
	local T = UIKit.Theme
	local root = UIKit.new("Frame", {
		Name = props.Name or "Panel", BackgroundTransparency = 1, AnchorPoint = props.AnchorPoint or Vector2.new(0.5, 0.5),
		Position = props.Position or UDim2.fromScale(0.5, 0.53), Size = props.Size, SizeConstraint = props.SizeConstraint or Enum.SizeConstraint.RelativeXY,
		ZIndex = props.ZIndex or 1, Parent = props.Parent,
	})
	local headerH = math.max(48, UIKit.textPx(64))
	local half = math.floor(headerH / 2)
	-- Corps : commence sous la moitié du bandeau (le bandeau « déborde » au-dessus, comme dans le pack)
	local body = UIKit.new("Frame", {
		Name = "Body", BackgroundColor3 = T.body, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0, half), Size = UDim2.new(1, 0, 1, -half),
		ZIndex = root.ZIndex, Parent = root,
	})
	UIKit.new("UICorner", { CornerRadius = UDim.new(0, UIKit.px(10)), Parent = body })
	UIKit.doubleStroke(body, CARTOON_OUTLINE, Color3.fromRGB(255, 240, 205), 3.5, 3)
	local marble = UIKit.new("ImageLabel", {
		Name = "Marble", BackgroundTransparency = 1, Image = CARTOON_IMG.bodyMarble, ImageColor3 = T.body:Lerp(Color3.new(0, 0, 0), 0.35),
		ImageTransparency = 0.55, ScaleType = Enum.ScaleType.Crop, Size = UDim2.fromScale(1, 1), ZIndex = root.ZIndex, Parent = body,
	})
	UIKit.new("UICorner", { CornerRadius = UDim.new(0, UIKit.px(10)), Parent = marble })
	-- Bandeau (un peu plus étroit que le corps, centré, comme le pack)
	local header = UIKit.new("Frame", {
		Name = "Header", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(1, -UIKit.px(10), 0, headerH), ZIndex = root.ZIndex + 1, Parent = root,
	})
	UIKit.band(header, T.headerTop:Lerp(Color3.new(1, 1, 1), 0.15), T.headerBottom)
	-- Titre : texte blanc + même texte bleu nuit décalé vers le bas dessous (ombre du pack)
	local titlePos, titleSize = UDim2.fromScale(0.04, 0.12), UDim2.fromScale(0.72, 0.72)
	local shadow = UIKit.text({
		Name = "TitleShadow", Text = props.Title or "", Max = 40, TextColor3 = CARTOON_OUTLINE, TextXAlignment = Enum.TextXAlignment.Left,
		Position = titlePos + UDim2.fromOffset(0, UIKit.px(4)), Size = titleSize, ZIndex = root.ZIndex + 2, Parent = header,
	})
	UIKit.outlineText(shadow, UIKit.px(3), CARTOON_OUTLINE)
	UIKit.text({
		Name = "Title", Text = props.Title or "", Outline = true, Max = 40, OutlinePx = 3, TextXAlignment = Enum.TextXAlignment.Left,
		Position = titlePos, Size = titleSize, ZIndex = root.ZIndex + 3, Parent = header,
	})
	local close = UIKit.closeButton(header, root.ZIndex + 3)
	local pad = UIKit.px(14)
	local content = UIKit.new("Frame", {
		Name = "Content", BackgroundTransparency = 1, Position = UDim2.new(0.03, 0, 0, headerH + pad), Size = UDim2.new(0.94, 0, 1, -(headerH + pad * 2)),
		ZIndex = root.ZIndex, Parent = root,
	})
	return root, content, close
end

-- Panneau v2 : corps clair, bandeau titre cyan, bouton fermer rouge carré (ou style cartoon).
-- Renvoie le cadre, la zone de contenu et le bouton fermer.
function UIKit.panel(props)
	if UIKit.CARTOON then
		return cartoonPanel(props)
	end
	local T = UIKit.Theme
	local root = UIKit.new("Frame", {
		Name = props.Name or "Panel", BackgroundColor3 = T.body, AnchorPoint = props.AnchorPoint or Vector2.new(0.5, 0.5),
		Position = props.Position or UDim2.fromScale(0.5, 0.53), Size = props.Size, SizeConstraint = props.SizeConstraint or Enum.SizeConstraint.RelativeXY,
		ZIndex = props.ZIndex or 1, Parent = props.Parent,
	})
	UIKit.corner(root, 0.05)
	-- Cadre or épais + contour sombre (panneau « précieux » de musée)
	UIKit.new("UIStroke", { Color = T.gold, Thickness = UIKit.px(6), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = root })
	local edge = UIKit.new("Frame", {
		Name = "Edge", BackgroundTransparency = 1, Size = UDim2.new(1, UIKit.px(12), 1, UIKit.px(12)), Position = UDim2.fromOffset(-UIKit.px(6), -UIKit.px(6)),
		ZIndex = root.ZIndex, Parent = root,
	})
	UIKit.corner(edge, 0.05)
	UIKit.new("UIStroke", { Color = T.outline, Thickness = UIKit.px(3), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = edge })
	-- Fond à tenons (pack StudUI) : petits plots en relief répétés sur tout le corps, sous le contenu
	if Config.Textures and Config.Textures.uiStud then
		local studs = UIKit.new("ImageLabel", {
			Name = "Studs", BackgroundTransparency = 1, Image = Config.Textures.uiStud, ImageColor3 = T.body:Lerp(Color3.new(0, 0, 0), 0.25),
			ImageTransparency = 0.55, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(UIKit.px(34), UIKit.px(34)),
			Size = UDim2.fromScale(1, 1), ZIndex = root.ZIndex, Parent = root,
		})
		UIKit.corner(studs, 0.05)
	end
	-- Bandeau titre
	-- Bandeau de hauteur fixe (≥ 48 px) : même rendu sur un grand ou un petit panneau
	local headerH = math.max(48, UIKit.textPx(64))
	local header = UIKit.new("Frame", {
		Name = "Header", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, headerH),
		ZIndex = root.ZIndex, Parent = root,
	})
	UIKit.corner(header, 0.3)
	UIKit.gradient(header, T.headerTop, T.headerBottom)
	-- Frise égyptienne : une rangée de losanges or et turquoise le long du haut du bandeau
	local frieze = UIKit.new("Frame", {
		Name = "Frieze", BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 3), Size = UDim2.new(1, 0, 0, math.floor(headerH * 0.22)),
		ClipsDescendants = true, ZIndex = root.ZIndex + 1, Parent = header,
	})
	UIKit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, math.floor(headerH * 0.12)), Parent = frieze })
	for i = 1, 40 do
		local d = UIKit.new("Frame", {
			BackgroundColor3 = i % 2 == 0 and T.gold or Color3.fromRGB(0, 90, 100), Rotation = 45, BorderSizePixel = 0,
			Size = UDim2.fromScale(0.7, 0.7), SizeConstraint = Enum.SizeConstraint.RelativeYY, LayoutOrder = i, ZIndex = root.ZIndex + 1, Parent = frieze,
		})
		UIKit.new("UIStroke", { Color = T.outline, Thickness = 1, Parent = d })
	end
	-- Masque les coins arrondis du bas du bandeau (le bandeau colle au corps)
	local flat = UIKit.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromScale(1, 0.5),
		ZIndex = root.ZIndex, Parent = header,
	})
	UIKit.gradient(flat, T.headerTop:Lerp(T.headerBottom, 0.5), T.headerBottom)
	-- Rayures diagonales claires sur le bandeau (pack StudUI), sous la frise et le titre
	if Config.Textures and Config.Textures.uiStripes then
		local stripes = UIKit.new("ImageLabel", {
			Name = "Stripes", BackgroundTransparency = 1, Image = Config.Textures.uiStripes, ImageTransparency = 0.82,
			ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(math.floor(headerH * 0.5), math.floor(headerH * 0.5)),
			Size = UDim2.fromScale(1, 1), ZIndex = root.ZIndex, Parent = header,
		})
		UIKit.corner(stripes, 0.3)
	end
	UIKit.text({
		Text = props.Title or "", Outline = true, Max = 40, OutlinePx = 3,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromScale(0.7, 0.72),
		ZIndex = root.ZIndex + 1, Parent = header,
	})
	-- Bouton fermer : carré rouge arrondi en haut à droite
	local close = UIKit.chunky({
		Name = "Close", Color = UIKit.Role.danger, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0.985, 0, 0.5, 0),
		Size = UDim2.fromScale(0.8, 0.8), SizeConstraint = Enum.SizeConstraint.RelativeYY, Round = 0.25, StrokePx = 3, Parent = header,
	})
	close.ZIndex = root.ZIndex + 1
	UIKit.new("UISizeConstraint", { MinSize = Vector2.new(44, 44), Parent = close }) -- cible tactile minimale
	UIKit.text({ Text = "X", Outline = true, Max = 40, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.7, 0.7), ZIndex = root.ZIndex + 2, Parent = close })
	local pad = UIKit.px(14)
	local content = UIKit.new("Frame", {
		Name = "Content", BackgroundTransparency = 1, Position = UDim2.new(0.03, 0, 0, headerH + pad), Size = UDim2.new(0.94, 0, 1, -(headerH + pad * 2)),
		ZIndex = root.ZIndex, Parent = root,
	})
	return root, content, close
end

-- Case claire à bord foncé, pour les lignes et cartes à l'intérieur d'un panneau
function UIKit.tile(props)
	local T = UIKit.Theme
	local f = UIKit.new("Frame", {
		Name = props.Name, BackgroundColor3 = props.Color or T.inner, Position = props.Position, Size = props.Size,
		AnchorPoint = props.AnchorPoint, LayoutOrder = props.LayoutOrder, SizeConstraint = props.SizeConstraint or Enum.SizeConstraint.RelativeXY,
		Parent = props.Parent,
	})
	if UIKit.CARTOON then -- (coins moins ronds, double contour : bord brun dehors, liseré clair dedans)
		UIKit.corner(f, (props.Round or 0.14) * 0.5)
		UIKit.doubleStroke(f, props.Edge or T.innerEdge, Color3.fromRGB(255, 248, 225), props.EdgePx or 2.5, 2)
		return f
	end
	UIKit.corner(f, props.Round or 0.14)
	UIKit.new("UIStroke", { Color = props.Edge or T.innerEdge, Thickness = UIKit.px(props.EdgePx or 2.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = f })
	return f
end

-- Carte d'objet illustrée : fond plein à la couleur de la rareté (plus clair au centre),
-- nom en haut à gauche, grosse icône, revenu en bas à droite (comme la roue de la référence)
-- Fond « carte sombre » des raretés (choix de l'auteur 2026-12-03, maquette B inspirée d'un autre jeu) : ardoise
-- sombre en haut qui prend la couleur de la rareté vers le bas. bar = true : barre vive de la rareté tout en bas.
UIKit.CardStroke = Color3.fromRGB(20, 23, 42)
local CARD_BOTTOM = Color3.fromRGB(42, 46, 69)
-- Légendaire « tout doré » de la roulette (demande de l'auteur 2026-12-03, comme les caisses de CS:GO) : même
-- carte, mais l'or prend toute la carte, de l'or sombre en haut à l'or vif en bas ; barre et mot en or clair
UIKit.GoldLight = Color3.fromRGB(255, 240, 160)
-- color = nil : ardoise unie (case vide de la barre d'objets) ; strong = dégradé doré fort
local function raritySeq(color, strong)
	if strong and color then
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(59, 65, 98):Lerp(color, 0.45)),
			ColorSequenceKeypoint.new(0.4, Color3.fromRGB(54, 59, 88):Lerp(color, 0.7)),
			ColorSequenceKeypoint.new(1, color:Lerp(Color3.fromRGB(255, 225, 90), 0.35)),
		})
	end
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(59, 65, 98)),
		ColorSequenceKeypoint.new(0.35, Color3.fromRGB(54, 59, 88)),
		ColorSequenceKeypoint.new(1, color and CARD_BOTTOM:Lerp(color, 0.42) or CARD_BOTTOM),
	})
end
-- Barre vive de la rareté en bas d'une carte (créée, recolorée ou cachée ; y = haut de la barre, en proportion)
function UIKit.rarityBar(frame, color, y)
	local b = frame:FindFirstChild("RarityBar")
	if not b then
		b = UIKit.new("Frame", {
			Name = "RarityBar", BorderSizePixel = 0, Position = UDim2.fromScale(0.08, y or 0.93),
			Size = UDim2.fromScale(0.84, 0.035), ZIndex = frame.ZIndex + 1, Parent = frame,
		})
		UIKit.corner(b, 0.5)
	end
	b.Visible = color ~= nil
	if color then
		b.BackgroundColor3 = color
	end
	return b
end
function UIKit.rarityFill(frame, color, bar, strong)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	UIKit.new("UIGradient", { Color = raritySeq(color, strong), Rotation = 90, Parent = frame })
	if bar then
		UIKit.rarityBar(frame, strong and UIKit.GoldLight or color)
	end
end
-- Bouton jouet (UIKit.chunky) habillé en carte sombre, sans reflets : case de la barre d'objets.
-- color = rareté de ce qu'elle contient, nil = case vide (ardoise unie, sans barre)
function UIKit.rarityButton(b, color)
	local face = b:FindFirstChild("Face")
	local g = face and face:FindFirstChildOfClass("UIGradient")
	if not g then
		return
	end
	g.Color = raritySeq(color)
	g.Rotation = 90
	b.BackgroundColor3 = color and CARD_BOTTOM:Lerp(color, 0.42) or CARD_BOTTOM
	for _, name in { "Gloss", "Shade" } do
		local c = face:FindFirstChild(name)
		if c then
			c.Visible = false
		end
	end
	UIKit.rarityBar(b, color, 0.9).Size = UDim2.fromScale(0.84, 0.05)
end

-- Carte d'objet de la roulette : image en haut, nom puis rareté (écrite en couleur) centrés, barre de la rareté
function UIKit.itemCard(props)
	local color = props.Color or UIKit.Role.ok
	local card = UIKit.new("Frame", {
		Name = props.Name or "Card", BackgroundColor3 = Color3.new(1, 1, 1), Position = props.Position, Size = props.Size,
		AnchorPoint = props.AnchorPoint, LayoutOrder = props.LayoutOrder, SizeConstraint = props.SizeConstraint or Enum.SizeConstraint.RelativeXY,
		Parent = props.Parent,
	})
	UIKit.corner(card, 0.12)
	UIKit.rarityFill(card, color, true, props.Gold) -- (props.Gold : légendaire tout doré)
	UIKit.new("UIStroke", { Color = UIKit.CardStroke, Thickness = UIKit.px(3.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
	if props.Image then
		UIKit.image({ Image = props.Image, Position = UDim2.fromScale(0.14, 0.06), Size = UDim2.fromScale(0.72, 0.54), Parent = card })
	else
		UIKit.label({ Text = props.Icon or "❔", Position = UDim2.fromScale(0.16, 0.08), Size = UDim2.fromScale(0.68, 0.5), Parent = card })
	end
	UIKit.text({
		Text = props.Title or "", Outline = true, Max = 22, TextWrapped = true,
		Position = UDim2.fromScale(0.05, 0.6), Size = UDim2.fromScale(0.9, 0.2), ZIndex = card.ZIndex + 1, Parent = card,
	})
	if props.Subtitle then
		UIKit.text({
			Text = props.Subtitle, Outline = true, Max = 20, TextColor3 = props.SubtitleColor or (props.Gold and UIKit.GoldLight) or color,
			Position = UDim2.fromScale(0.05, 0.795), Size = UDim2.fromScale(0.9, 0.12), ZIndex = card.ZIndex + 1, Parent = card,
		})
	end
	return card
end

-- Joue un son du sprite. name : clé de SfxIndex (ou "place" = une des variantes) ; pitch 1 = hauteur
-- d'origine (les sons sont déjà accordés : ne s'en servir que pour un effet voulu, ex. roulette qui monte).
function UIKit.sound(name, pitch, volume)
	local now = os.clock()
	if SFX_MIN_GAP[name] and now - (sfxLast[name] or 0) < SFX_MIN_GAP[name] then
		return
	end
	sfxLast[name] = now
	local key = name
	local variants = SFX_VARIANTS[name]
	if variants then
		key = variants[math.random(#variants)]
	end
	local seg = SFX[key]
	if not seg then
		return
	end
	local speed = (pitch or 1) * (1 + (math.random() * 2 - 1) * (SFX_JITTER[name] or 0))
	local s = sfxTemplate:Clone()
	s.PlaybackRegion = NumberRange.new(seg[1], seg[1] + seg[2])
	s.Volume = volume or 0.6
	s.PlaybackSpeed = speed
	s.Parent = sfxGroup
	s:Play()
	Debris:AddItem(s, seg[2] / speed + 0.5)
end

function UIKit.getScale(obj)
	local sc = obj:FindFirstChild("KitScale")
	if not sc then
		sc = Instance.new("UIScale")
		sc.Name = "KitScale"
		sc.Parent = obj
	end
	return sc
end

local pulses = {}
function UIKit.pulse(obj, on)
	if on and obj:GetAttribute("Revealing") then
		on = false -- (bouton en train d'apparaître : il battra une fois à sa place)
	end
	if on and pulses[obj] then
		return
	end
	if not on and not pulses[obj] then
		return
	end
	local sc = UIKit.getScale(obj)
	if pulses[obj] then
		pulses[obj]:Cancel()
		pulses[obj] = nil
		sc.Scale = 1
	end
	if on then
		local t = TweenService:Create(sc, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.12 })
		t:Play()
		pulses[obj] = t
		obj.Destroying:Connect(function()
			pulses[obj] = nil
		end)
	end
end

function UIKit.popIn(obj, from)
	local sc = UIKit.getScale(obj)
	sc.Scale = from or 0.5
	TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

function UIKit.jump(obj)
	local sc = UIKit.getScale(obj)
	sc.Scale = 1
	TweenService:Create(sc, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), { Scale = 1.35 }):Play()
end

function UIKit.shake(obj)
	obj.Rotation = 0
	TweenService:Create(obj, TweenInfo.new(0.05, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, true), { Rotation = math.random(-9, 9) }):Play()
end

-- Petites particules qui jaillissent d'un élément d'interface
function UIKit.burst(parent, from, color, count)
	local center = from.AbsolutePosition + from.AbsoluteSize / 2 - parent.AbsolutePosition
	for _ = 1, count or 6 do
		local size = math.random(5, 11)
		local p = UIKit.new("Frame", {
			BorderSizePixel = 0, BackgroundColor3 = color, Size = UDim2.fromOffset(size, size),
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(center.X, center.Y), ZIndex = 50, Parent = parent,
		})
		local ang = math.random() * math.pi * 2
		local dist = math.random(25, 65)
		TweenService:Create(p, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(center.X + math.cos(ang) * dist, center.Y + math.sin(ang) * dist + 18),
			BackgroundTransparency = 1, Rotation = math.random(-180, 180),
		}):Play()
		Debris:AddItem(p, 0.5)
	end
end

-- Gros texte qui apparaît, monte et disparaît
function UIKit.floatText(parent, text, color, position)
	local l = UIKit.label({
		Text = text, TextColor3 = color or UIKit.Colors.accent, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position or UDim2.fromScale(0.5, 0.45), Size = UDim2.fromScale(0.6, 0.09), ZIndex = 60, Parent = parent,
	})
	UIKit.stroke(l, Color3.new(0, 0, 0), 3).ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	UIKit.popIn(l, 0.3)
	local target = UDim2.new(l.Position.X.Scale, 0, l.Position.Y.Scale - 0.08, 0)
	TweenService:Create(l, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = target }):Play()
	task.delay(0.8, function()
		if l.Parent then
			TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
			local st = l:FindFirstChildOfClass("UIStroke")
			if st then
				TweenService:Create(st, TweenInfo.new(0.5), { Transparency = 1 }):Play()
			end
		end
	end)
	Debris:AddItem(l, 1.4)
end

-- Confettis (cérémonie)
function UIKit.confetti(parent, count, duration)
	local colors = { UIKit.Colors.accent, UIKit.Colors.green, UIKit.Colors.blue, UIKit.Colors.red, Color3.fromRGB(175, 90, 255), Color3.new(1, 1, 1) }
	for _ = 1, count or 80 do
		local f = UIKit.new("Frame", {
			BorderSizePixel = 0, BackgroundColor3 = colors[math.random(1, #colors)],
			Size = UDim2.fromOffset(math.random(6, 12), math.random(10, 18)),
			Position = UDim2.new(math.random(), 0, -0.05 - math.random() * 0.3, 0), Rotation = math.random(0, 360),
			ZIndex = 80, Parent = parent,
		})
		local t = (duration or 4) * (0.6 + math.random() * 0.4)
		TweenService:Create(f, TweenInfo.new(t, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
			Position = UDim2.new(f.Position.X.Scale + (math.random() - 0.5) * 0.3, 0, 1.1, 0),
			Rotation = f.Rotation + math.random(-720, 720),
		}):Play()
		Debris:AddItem(f, t + 0.1)
	end
end

return UIKit
