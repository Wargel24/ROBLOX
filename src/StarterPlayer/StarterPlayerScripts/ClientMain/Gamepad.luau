-- MANETTE (console Xbox / PlayStation, ou manette sur PC) : tout le jeu se joue sans souris ni écran tactile.
-- Mapping (provisoire, à valider par l'auteur, 2026-12-05) :
--   stick gauche = marcher (Roblox) ; stick droit = caméra (Roblox) ; A = sauter (Roblox)
--   X tenu = invites de proximité (poser, déposer, ouvrir une caisse, acheter / améliorer un stand, servir un visiteur)
--   LB / RB = case précédente / suivante de la barre d'objets ; Y = tourner l'objet tenu ; B = lâcher l'objet tenu
--   Croix haut = aller dans les boutons du HUD (puis croix / stick pour choisir, A pour appuyer, B pour sortir)
--   Menu ouvert : la sélection y entre toute seule (cadre doré), A appuie, B ferme
--   Fouille : stick gauche ou croix = déplacer la pioche, A ou RT = frapper, Y = Finish
--   Roue des caisses : A = Skip ; notification « GO! » : croix droite ; zone gaming : B = Exit
--   Carte de recherche : stick droit = déplacer, gâchettes = zoom (la sélection centre la carte)
-- Les icônes des boutons (images de Roblox, aux formes Xbox ou PlayStation) n'apparaissent que si la dernière
-- entrée vient d'une manette.
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Gamepad = {}
local player = Players.LocalPlayer
local changed = Instance.new("BindableEvent")
Gamepad.Changed = changed.Event

local function isPadType(t)
	return t and t.Name:sub(1, 7) == "Gamepad"
end

local active = false
local function compute()
	local ok, pref = pcall(function()
		return UserInputService.PreferredInput
	end)
	if ok and pref then
		return pref == Enum.PreferredInput.Gamepad
	end
	return isPadType(UserInputService:GetLastInputType())
end
active = compute()
if not active and UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled then
	active = true -- (console)
end
local function update()
	local now = compute()
	if now ~= active then
		active = now
		changed:Fire(active)
	end
end
UserInputService.LastInputTypeChanged:Connect(update)
pcall(function()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(update)
end)

function Gamepad.active()
	return active
end

-- Image du bouton (formes Xbox ou PlayStation selon la manette branchée)
function Gamepad.image(keyCode)
	local ok, img = pcall(UserInputService.GetImageForKeyCode, UserInputService, keyCode)
	return ok and img or ""
end

-- Petite icône de bouton collée sur un objet d'UI ; visible seulement quand la manette est active.
-- anchor : coin de l'objet où la poser (défaut haut-gauche, débordant un peu).
function Gamepad.badge(parent, keyCode, props)
	props = props or {}
	local size = props.size or 0.42
	local img = Instance.new("ImageLabel")
	img.Name = "PadBadge"
	img.BackgroundTransparency = 1
	img.Image = Gamepad.image(keyCode)
	img.AnchorPoint = props.anchor or Vector2.new(0.35, 0.35)
	img.Position = props.position or UDim2.fromScale(0, 0)
	img.Size = UDim2.fromScale(size, size)
	img.SizeConstraint = Enum.SizeConstraint.RelativeYY
	img.ZIndex = props.zIndex or 50
	img.Active = false
	img.Interactable = false
	img.Visible = active
	img.Parent = parent
	local conn
	conn = changed.Event:Connect(function(on)
		if not img.Parent then
			conn:Disconnect()
			return
		end
		img.Image = Gamepad.image(keyCode)
		img.Visible = on
	end)
	return img
end

-- ACTIONS : bind(name, keys, fn) ; fn(keyCode) reçoit chaque appui (Begin) et renvoie true pour garder l'appui
-- (sinon il passe aux autres actions / à Roblox). Priorité haute : passe avant les contrôles du personnage.
local ContextActionService = game:GetService("ContextActionService")
-- sinkAll : garder aussi les mouvements et relâchements de ces touches (stick gauche pendant la fouille)
function Gamepad.bind(name, keys, fn, priority, sinkAll)
	ContextActionService:BindActionAtPriority(name, function(_, state, input)
		if state ~= Enum.UserInputState.Begin then
			return sinkAll and Enum.ContextActionResult.Sink or Enum.ContextActionResult.Pass
		end
		if fn(input.KeyCode, input) or sinkAll then
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, priority or (Enum.ContextActionPriority.High.Value + 10), table.unpack(keys))
end
function Gamepad.unbind(name)
	ContextActionService:UnbindAction(name)
end

-- SÉLECTION DANS LES MENUS ------------------------------------------------------------------------------
-- Un « écran modal » (menu ouvert, Welcome back!, roue des caisses…) garde la sélection de la manette à
-- l'intérieur : à l'ouverture (ou quand le menu se redessine et que le bouton choisi disparaît), on choisit le
-- bouton le plus proche de l'ancien, sinon la cible du tutoriel, sinon le premier en haut à gauche.
local modals = {} -- pile { root, onBack, prefer }

local function visibleIn(obj, root)
	local o = obj
	while o and o ~= root do
		if o:IsA("GuiObject") and not o.Visible then
			return false
		end
		if o:IsA("LayerCollector") and not o.Enabled then
			return false
		end
		o = o.Parent
	end
	return o == root
end

local function usable(b, root)
	return b:IsA("GuiButton") and b.Selectable and b.AbsoluteSize.X > 4 and visibleIn(b, root)
end

local function pick(root, near, prefer)
	if prefer and prefer.Parent and usable(prefer, root) then
		return prefer
	end
	local best, bestD
	for _, b in root:GetDescendants() do
		if usable(b, root) then
			local p = b.AbsolutePosition + b.AbsoluteSize / 2
			local d = near and (p - near).Magnitude or (p.Y * 4 + p.X)
			if not bestD or d < bestD then
				best, bestD = b, d
			end
		end
	end
	return best
end

local lastPos -- centre du dernier bouton sélectionné (pour retrouver son remplaçant après un redessin)
local function top()
	for i = #modals, 1, -1 do
		local m = modals[i]
		if m.root.Parent then
			return m
		end
		table.remove(modals, i)
	end
	return nil
end

-- root : cadre du menu ; onBack : ce que fait B (fermer) ; prefer() : bouton à choisir en premier (tutoriel)
function Gamepad.modal(root, onBack, prefer)
	table.insert(modals, { root = root, onBack = onBack, prefer = prefer })
	lastPos = nil
	if root:IsA("GuiObject") then
		root.SelectionGroup = true
		root.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
		root.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
		root.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
		root.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	end
end

-- Choisir un bouton à la main (ex. croix haut → HUD)
function Gamepad.select(b)
	GuiService.SelectedObject = b
end

-- Boutons transparents qui couvrent tout (voile d'un menu, zone de fouille) : jamais sélectionnables
function Gamepad.unselectable(b)
	b.Selectable = false
end

local hud -- cadre des boutons du HUD (pour la croix haut), donné par init
local hudFirst
function Gamepad.setHud(root, first)
	hud, hudFirst = root, first
end

local blocked -- fonction : vrai quand la manette sert à autre chose (fouille)
function Gamepad.setBlocked(fn)
	blocked = fn
end

-- Cadre doré visible autour du bouton choisi (au lieu du contour gris par défaut de Roblox)
local function selectionImage()
	local f = Instance.new("Frame")
	f.Name = "PadSelection"
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 12, 1, 12)
	f.Position = UDim2.fromOffset(-6, -6)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.2, 0)
	c.Parent = f
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromRGB(255, 215, 40)
	s.Thickness = 4
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	local s2 = Instance.new("UIStroke") -- (2e trait sombre : visible sur fond clair comme sur fond foncé)
	s2.Color = Color3.fromRGB(30, 25, 10)
	s2.Thickness = 1.5
	s2.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s2.Parent = f
	return f, s
end

function Gamepad.init(C)
	local pg = player:WaitForChild("PlayerGui")
	local img, stroke = selectionImage()
	pcall(function()
		pg.SelectionImageObject = img
	end)
	-- (le cadre « respire » un peu : on voit où l'on est d'un coup d'œil)
	RunService.RenderStepped:Connect(function()
		stroke.Thickness = 3.5 + math.sin(os.clock() * 6) * 1.2
	end)

	-- Garde la sélection dans le menu du dessus
	task.spawn(function()
		while true do
			task.wait(0.15)
			local sel = GuiService.SelectedObject
			local cur = top()
			if sel and sel.Parent and cur and sel:IsDescendantOf(cur.root) then
				lastPos = sel.AbsolutePosition + sel.AbsoluteSize / 2 -- (seulement dans le menu du dessus)
			end
			if not active or (blocked and blocked()) then
				if not active and sel and top() then
					GuiService.SelectedObject = nil
				end
				continue
			end
			local m = top()
			if m then
				if not (sel and sel.Parent and sel:IsDescendantOf(m.root) and usable(sel, m.root)) then
					local b = pick(m.root, lastPos, (not lastPos and m.prefer) and m.prefer() or nil)
					if b then
						GuiService.SelectedObject = b
					end
				end
			elseif sel and not (sel.Parent and sel:IsDescendantOf(pg) and sel.Visible) then
				GuiService.SelectedObject = nil
			end
		end
	end)

	-- B : fermer le menu du dessus, sinon sortir des boutons du HUD
	Gamepad.bind("PadBack", { Enum.KeyCode.ButtonB }, function()
		if blocked and blocked() then
			return false
		end
		local m = top()
		if m and m.onBack then
			m.onBack()
			GuiService.SelectedObject = nil
			return true
		end
		if GuiService.SelectedObject and not m then
			GuiService.SelectedObject = nil
			return true
		end
		return false
	end, Enum.ContextActionPriority.High.Value)

	-- Croix haut : aller dans les boutons du HUD (encore : en sortir)
	Gamepad.bind("PadHud", { Enum.KeyCode.DPadUp }, function()
		if (blocked and blocked()) or top() or not hud then
			return false
		end
		if GuiService.SelectedObject then
			GuiService.SelectedObject = nil
		else
			local b = (hudFirst and hudFirst.Parent and hudFirst.Visible) and hudFirst or pick(hud, nil)
			GuiService.SelectedObject = b
		end
		return true
	end, Enum.ContextActionPriority.Medium.Value)
end

return Gamepad
