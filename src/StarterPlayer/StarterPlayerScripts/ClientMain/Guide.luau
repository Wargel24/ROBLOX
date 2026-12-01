--[[
	Guide : les aides qui montrent où aller et quoi toucher (demandes de l'auteur 2026-12-01).
	  • Flèches au sol : un chemin de chevrons qui défilent du joueur jusqu'à la cible (PathfindingService,
	    contourne les obstacles ; ligne droite posée au sol si aucun chemin n'est trouvé). Remplace le trait
	    bleu à mi-corps.
	  • Projecteur : pendant le tutoriel, quand il faut toucher un bouton (ou une invite / une caisse du monde),
	    l'écran s'assombrit sauf ce bouton, entouré d'un anneau doré, et une flèche qui sautille pointe dessus.
	    Le voile ne bloque rien (Active = false) : on peut toujours marcher, tourner la caméra, toucher ailleurs.
	  • Pop-ups : après le tutoriel, une carte cliquable en haut au centre quand une foreuse devient payable
	    (« New Drill! ») ou qu'une caisse est prête (« Crate Ready! ») ; la toucher téléporte sur place. Jamais
	    pendant une fouille ni pendant l'ouverture d'une caisse (C.busy).
]]
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local Guide = {}
local C, UIKit, Config
local player = Players.LocalPlayer

-- CHEMIN AU SOL -------------------------------------------------------------------------------------
local WIDTH = 4.6 -- largeur du chemin (studs)
local TILE = 4.6 -- un chevron tous les 4,6 studs (assez gros pour être vu de loin)
local SPEED = 6 -- défilement des chevrons (studs/s)
local MAX_SEGMENTS = 90

local path = {
	target = nil, -- BasePart visée
	folder = nil, -- dossier des segments (dans workspace)
	segs = {}, -- { part, tex, start = distance depuis le joueur }
	from = nil, -- position du joueur au dernier calcul
	at = 0, -- heure du dernier calcul
	token = 0,
	visible = true,
}

local function hrpOf()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

local function groundBelow(p, depth)
	rayParams.FilterDescendantsInstances = { player.Character, path.folder }
	local hit = workspace:Raycast(p, Vector3.new(0, -(depth or 40), 0), rayParams)
	return hit and hit.Position or nil
end

-- Point d'arrivée : le point de la cible le plus proche du joueur (grande cible comme la salle du musée)
-- ou son centre (petite cible), posé au sol juste sous le dessus de la cible
local function goalFor(target, from)
	local half = target.Size / 2
	local lp = target.CFrame:PointToObjectSpace(from)
	-- On ne se rapproche du joueur que le long des axes couchés de la pièce (le bac est un cylindre
	-- couché : son axe X est vertical) ; 3 studs à l'intérieur du bord
	local cf = target.CFrame
	local axes = { { cf.RightVector, lp.X, half.X }, { cf.UpVector, lp.Y, half.Y }, { cf.LookVector, -lp.Z, half.Z } }
	local p = cf.Position
	for _, a in axes do
		local dir, coord, h = a[1], a[2], a[3]
		if math.abs(dir.Y) < 0.5 and h > 6 then
			local m = h - 3
			p += dir * math.clamp(coord, -m, m)
		end
	end
	local radius = target:GetAttribute("Radius") -- (bac de fouille : rond)
	if type(radius) == "number" then
		local flat = (from - cf.Position) * Vector3.new(1, 0, 1)
		p = cf.Position + (flat.Magnitude > 0 and flat.Unit * math.min(flat.Magnitude, radius - 3) or Vector3.zero)
	end
	local up = target.CFrame:VectorToObjectSpace(Vector3.yAxis)
	local top = (math.abs(up.X) * target.Size.X + math.abs(up.Y) * target.Size.Y + math.abs(up.Z) * target.Size.Z) / 2
	return groundBelow(p + Vector3.new(0, top + 0.5, 0), top + 40) or p
end

local function clearSegments()
	for _, s in path.segs do
		s.part:Destroy()
	end
	table.clear(path.segs)
end

local function segment(a, b, start)
	local dir = b - a
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.2 then
		return
	end
	local len = dir.Magnitude
	local mid = (a + b) / 2 + Vector3.new(0, 0.14, 0)
	local p = Instance.new("Part")
	p.Name = "GuideArrow"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	-- Bande sombre translucide sous les chevrons : ils ressortent sur le sable et le sol clair
	p.Color = Color3.fromRGB(10, 40, 70)
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = 0.75
	p.Size = Vector3.new(WIDTH, 0.05, len + 0.05)
	p.CFrame = CFrame.lookAt(mid, mid + dir)
	local tex = Instance.new("Texture")
	tex.Texture = Config.Textures.guideArrow or Config.Textures.chevron
	tex.Face = Enum.NormalId.Top
	tex.StudsPerTileU = WIDTH
	tex.StudsPerTileV = TILE
	tex.Parent = p
	p.Parent = path.folder
	table.insert(path.segs, { part = p, tex = tex, start = start })
end

-- Points du chemin (au sol) du joueur à l'arrivée
local function straightPoints(a, b)
	local pts = { a }
	local n = math.clamp(math.floor((b - a).Magnitude / 5), 1, 60)
	for i = 1, n - 1 do
		local p = a:Lerp(b, i / n)
		local g = groundBelow(Vector3.new(p.X, math.max(a.Y, b.Y) + 8, p.Z), 40)
		table.insert(pts, g or p)
	end
	table.insert(pts, b)
	return pts
end

local function computePath()
	local hrp = hrpOf()
	local target = path.target
	if not hrp or not target or not target.Parent then
		return
	end
	path.token += 1
	local token = path.token
	path.from = hrp.Position
	path.at = os.clock()
	local start = groundBelow(hrp.Position, 12) or (hrp.Position - Vector3.new(0, 3, 0))
	local goal = goalFor(target, hrp.Position)
	task.spawn(function()
		local pts
		local pf = PathfindingService:CreatePath({ AgentRadius = 1.6, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 5 })
		local ok = pcall(function()
			pf:ComputeAsync(start, goal)
		end)
		if ok and pf.Status == Enum.PathStatus.Success then
			pts = {}
			local len = 0
			for i, w in pf:GetWaypoints() do
				table.insert(pts, w.Position)
				if i > 1 then
					len += (w.Position - pts[i - 1]).Magnitude
				end
			end
			-- Grand détour (obstacle mal lu) : la ligne droite est plus claire
			if len > (goal - start).Magnitude * 1.8 + 20 then
				pts = straightPoints(start, goal)
			end
			-- (le chemin s'arrête parfois un peu avant : on le termine sur l'arrivée)
			if (pts[#pts] - goal).Magnitude > 1 then
				table.insert(pts, goal)
			end
		else
			pts = straightPoints(start, goal)
		end
		if token ~= path.token then
			return -- cible changée entre-temps
		end
		clearSegments()
		-- Fusionne les points alignés (moins de pièces), commence 2,5 studs devant les pieds
		local dist, last = 0, pts[1]
		local skip = 2.5
		for i = 2, #pts do
			local p = pts[i]
			local nextP = pts[i + 1]
			local d = p - last
			local keep = nextP == nil
			if not keep then
				local d2 = nextP - p
				keep = d.Magnitude < 0.01 or d2.Magnitude < 0.01 or d.Unit:Dot(d2.Unit) < 0.995 or math.abs(d.Y) > 0.3 or d.Magnitude > 24
			end
			if keep then
				local a = last
				if dist < skip and d.Magnitude > 0 then
					local cut = math.min(skip - dist, d.Magnitude)
					a = last + d.Unit * cut
				end
				if (p - a).Magnitude > 0.3 and #path.segs < MAX_SEGMENTS then
					segment(a, p, dist + (a - last).Magnitude)
				end
				dist += d.Magnitude
				last = p
			end
		end
	end)
end

-- Cible du chemin (nil = plus de chemin). Recalculé quand la cible change ou que le joueur bouge.
function Guide.setPath(target)
	if target == path.target then
		return
	end
	path.target = target
	path.token += 1
	clearSegments()
	path.from = nil
	if target then
		computePath()
	end
end

-- Caché quand on est déjà tout près de la cible (l'icône au-dessus suffit)
function Guide.setPathVisible(on)
	path.visible = on
end

-- PROJECTEUR (écran assombri sauf ce qu'il faut toucher) -------------------------------------------
local spot = { gui = nil, shades = {}, ring = nil, arrow = nil, target = nil, alpha = 0, key = nil }
local SHADE = 0.42 -- transparence du voile (0 = noir)

-- Un GuiObject est-il vraiment à l'écran (lui et tous ses parents visibles) ?
local function shown(obj)
	local o = obj
	while o and not o:IsA("LayerCollector") do
		if o:IsA("GuiObject") and not o.Visible then
			return false
		end
		o = o.Parent
	end
	return o ~= nil and o.Enabled and o:IsDescendantOf(player.PlayerGui)
end

-- Rectangle à l'écran (coordonnées du voile, qui ignore la barre Roblox) de la cible, ou nil
local function rectOf(t)
	local inset = GuiService:GetGuiInset()
	if typeof(t) == "Instance" and t:IsA("GuiObject") then
		if not t.Parent or not shown(t) or t.AbsoluteSize.X < 2 then
			return nil
		end
		local sg = t:FindFirstAncestorWhichIsA("ScreenGui")
		local off = (sg and not sg.IgnoreGuiInset) and inset or Vector2.zero
		return t.AbsolutePosition + off, t.AbsolutePosition + t.AbsoluteSize + off
	end
	local cam = workspace.CurrentCamera
	if type(t) ~= "table" or not cam then
		return nil
	end
	local w = t.world
	if typeof(w) == "Instance" and not w.Parent then
		return nil
	end
	if typeof(w) == "Instance" and w:IsA("Model") then
		-- Boîte englobante projetée
		local cf, size = w:GetBoundingBox()
		local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local p, on = cam:WorldToScreenPoint((cf * CFrame.new(size.X / 2 * sx, size.Y / 2 * sy, size.Z / 2 * sz)).Position)
					if p.Z <= 0 then
						return nil
					end
					lo = Vector2.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y))
					hi = Vector2.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y))
				end
			end
		end
		-- Caméra collée à l'objet : il remplit l'écran, pas besoin de projecteur
		local span = hi - lo
		if span.X > cam.ViewportSize.X * 0.6 or span.Y > cam.ViewportSize.Y * 0.6 then
			return nil
		end
		return lo + inset, hi + inset
	end
	local pos = typeof(w) == "Vector3" and w or (typeof(w) == "Instance" and w:IsA("BasePart") and w.Position) or nil
	if not pos then
		return nil
	end
	local p = cam:WorldToScreenPoint(pos)
	if p.Z <= 0 then
		return nil
	end
	local c = Vector2.new(p.X, p.Y) + inset + (t.offset or Vector2.zero)
	local half = (t.size or Vector2.new(120, 120)) / 2
	return c - half, c + half
end

local function buildSpot()
	local sg = Instance.new("ScreenGui")
	sg.Name = "GuideSpotlight"
	sg.IgnoreGuiInset = true
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 20
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.Enabled = false
	sg.Parent = player:WaitForChild("PlayerGui")
	spot.gui = sg
	for i = 1, 4 do
		local f = Instance.new("Frame")
		f.Name = "Shade" .. i
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.Active = false
		f.Parent = sg
		spot.shades[i] = f
	end
	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.BackgroundTransparency = 1
	ring.Active = false
	ring.Parent = sg
	UIKit.corner(ring, 0.25)
	local st = Instance.new("UIStroke")
	st.Color = UIKit.Theme.gold
	st.Thickness = UIKit.px(5)
	st.Parent = ring
	TweenService:Create(st, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Thickness = UIKit.px(9), Transparency = 0.25 }):Play()
	spot.ring = ring
	local arrow = Instance.new("TextLabel")
	arrow.Name = "Arrow"
	arrow.BackgroundTransparency = 1
	arrow.Text = "⬇️"
	arrow.TextScaled = true
	arrow.Font = Enum.Font.FredokaOne
	arrow.AnchorPoint = Vector2.new(0.5, 1)
	arrow.Active = false
	arrow.Parent = sg
	spot.arrow = arrow
end

-- target : GuiObject, ou { world = BasePart | Model | Vector3, size = Vector2 (px), offset = Vector2 (px) }, ou nil
function Guide.spotlight(target)
	spot.target = target
end

local function updateSpot(dt)
	local lo, hi
	if spot.target and not C.busy then
		lo, hi = rectOf(spot.target)
	end
	local want = lo ~= nil
	-- Fondu d'entrée / de sortie
	spot.alpha = math.clamp(spot.alpha + (want and dt or -dt) * 4, 0, 1)
	spot.gui.Enabled = spot.alpha > 0
	if not want then
		if spot.alpha <= 0 then
			spot.last = nil
		end
		if not spot.last then
			return
		end
		lo, hi = spot.last[1], spot.last[2]
	else
		spot.last = { lo, hi }
	end
	local vp = spot.gui.AbsoluteSize
	local pad = UIKit.px(10)
	lo -= Vector2.new(pad, pad)
	hi += Vector2.new(pad, pad)
	-- Pixels entiers, bandes bord à bord : pas de fente claire entre elles
	local W, H = math.ceil(vp.X) + 2, math.ceil(vp.Y) + 2
	local x0, y0 = math.clamp(math.floor(lo.X), 0, W), math.clamp(math.floor(lo.Y), 0, H)
	local x1, y1 = math.clamp(math.ceil(hi.X), x0, W), math.clamp(math.ceil(hi.Y), y0, H)
	local s = spot.shades
	s[1].Position, s[1].Size = UDim2.fromOffset(0, 0), UDim2.fromOffset(W, y0)
	s[2].Position, s[2].Size = UDim2.fromOffset(0, y1), UDim2.fromOffset(W, H - y1)
	s[3].Position, s[3].Size = UDim2.fromOffset(0, y0), UDim2.fromOffset(x0, y1 - y0)
	s[4].Position, s[4].Size = UDim2.fromOffset(x1, y0), UDim2.fromOffset(W - x1, y1 - y0)
	local tr = 1 - (1 - SHADE) * spot.alpha
	for _, f in s do
		f.BackgroundTransparency = tr
	end
	spot.ring.Position = UDim2.fromOffset(lo.X, lo.Y)
	spot.ring.Size = UDim2.fromOffset(hi.X - lo.X, hi.Y - lo.Y)
	spot.ring.Visible = spot.alpha > 0.5
	-- Flèche : au-dessus de la cible (pointe vers le bas), en dessous si la cible est tout en haut
	local size = math.max(54, vp.Y * 0.11)
	local bob = math.sin(os.clock() * 7) * size * 0.14
	local cx = math.clamp((lo.X + hi.X) / 2, size / 2, vp.X - size / 2)
	local above = lo.Y > size * 1.4
	spot.arrow.Size = UDim2.fromOffset(size, size)
	spot.arrow.TextTransparency = 1 - spot.alpha
	if above then
		spot.arrow.Text = "⬇️"
		spot.arrow.AnchorPoint = Vector2.new(0.5, 1)
		spot.arrow.Position = UDim2.fromOffset(cx, lo.Y - 4 + bob)
	else
		spot.arrow.Text = "⬆️"
		spot.arrow.AnchorPoint = Vector2.new(0.5, 0)
		spot.arrow.Position = UDim2.fromOffset(cx, hi.Y + 4 - bob)
	end
end

-- Invites (ProximityPrompt) affichées en ce moment : le projecteur peut viser l'invite à toucher
local shownPrompts = {}
function Guide.shownPrompt(filter)
	for prompt in shownPrompts do
		if prompt.Parent and prompt.Enabled and filter(prompt) then
			return prompt
		end
	end
	return nil
end

-- POP-UPS ---------------------------------------------------------------------------------------------
local POPUP_TIME = 8 -- secondes à l'écran
local REMIND = 180 -- rappel si c'est toujours vrai et pas fait
local pop = { card = nil, kind = nil, queue = {}, last = {}, was = {} }

local function popupNear(kind)
	-- Déjà sur place : inutile
	local hrp = hrpOf()
	local plot = C.myPlot and C.myPlot()
	local back = plot and plot:FindFirstChild("Backroom")
	if not hrp or not back then
		return false
	end
	local slots = back:FindFirstChild("DrillSlots")
	local ref = kind == "drill" and slots and slots:FindFirstChild("D1") or back:FindFirstChild("BoxDeposit")
	local p = ref and ref:IsA("BasePart") and ref.Position or nil
	return p ~= nil and (p - hrp.Position).Magnitude < 40
end

local function crateIconKey()
	local plot = C.myPlot and C.myPlot()
	local deps = plot and plot:FindFirstChild("Backroom") and plot.Backroom:FindFirstChild("Deposits")
	for _, m in deps and deps:GetChildren() or {} do
		if m:GetAttribute("Ready") and m:GetAttribute("Kind") and UIKit.icon("box_" .. m:GetAttribute("Kind")) then
			return "box_" .. m:GetAttribute("Kind")
		end
	end
	return "box_Basic"
end

local function closePopup()
	local card = pop.card
	pop.card, pop.kind = nil, nil
	if card then
		local sc = UIKit.getScale(card)
		TweenService:Create(sc, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 }):Play()
		task.delay(0.22, function()
			card:Destroy()
		end)
	end
end

local function showPopup(kind)
	closePopup()
	local vp = C.gui.AbsoluteSize
	local h = math.max(64, vp.Y * (UIKit.compact() and 0.13 or 0.1))
	local card = UIKit.chunky({
		Name = "Popup", Color = kind == "drill" and UIKit.Vivid.orange or UIKit.Vivid.green, Round = 0.3, StrokePx = 4,
		AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(h * 3.6, h), Parent = C.gui,
	})
	card.ZIndex = 70
	-- Sous la barre de téléportation (là où est le bandeau pendant le tutoriel)
	local bar = C.hud:FindFirstChild("TeleportBar")
	local y = bar and (bar.AbsolutePosition.Y + bar.AbsoluteSize.Y + vp.Y * 0.03) or vp.Y * 0.14
	card.Position = UDim2.new(0.5, 0, 0, y)
	if kind == "drill" then
		UIKit.label({ Text = "⚙️", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.04, 0.5), Size = UDim2.fromScale(0.8, 0.8), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 72, Parent = card })
	else
		UIKit.image({ Image = UIKit.icon(crateIconKey()) or "", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.03, 0.5), Size = UDim2.fromScale(1, 1), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 72, Parent = card })
	end
	UIKit.text({
		Text = kind == "drill" and "New Drill!" or "Crate Ready!", Outline = true, OutlinePx = 3.5, Max = 60,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0.3, 0.5), Size = UDim2.fromScale(0.52, 0.62), ZIndex = 72, Parent = card,
	})
	UIKit.label({ Text = "👆", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.97, 0.55), Size = UDim2.fromScale(0.62, 0.62), SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = 72, Parent = card })
	-- Barre du temps restant
	local barBg = UIKit.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.6, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.94), Size = UDim2.fromScale(0.8, 0.07), ZIndex = 72, Parent = card })
	UIKit.corner(barBg, 0.5)
	local fill = UIKit.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 73, Parent = barBg })
	UIKit.corner(fill, 0.5)
	TweenService:Create(fill, TweenInfo.new(POPUP_TIME, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()
	UIKit.popIn(card, 0.2)
	UIKit.sound("reward", 1.3, 0.45)
	pop.card, pop.kind = card, kind
	pop.last[kind] = os.clock()
	card.Activated:Connect(function()
		if C.busy then
			return
		end
		closePopup()
		C.Build.deselect()
		local ok, msg = C.Remotes.Teleport:InvokeServer(kind == "drill" and "drill" or "crates")
		if not ok and msg then
			C.toast(msg, "error")
		elseif ok then
			-- Caméra derrière le joueur, la foreuse / la caisse droit devant (sinon elle reste où elle était)
			task.wait(0.15)
			local hrp = hrpOf()
			local cam = workspace.CurrentCamera
			if hrp and cam then
				cam.CFrame = CFrame.lookAt((hrp.CFrame * CFrame.new(0, 8, 15)).Position, hrp.Position + hrp.CFrame.LookVector * 10)
			end
		end
	end)
	task.delay(POPUP_TIME, function()
		if pop.card == card then
			closePopup()
		end
	end)
end

-- Ce qui mérite une pop-up en ce moment : { drill = bool, crates = bool }
local function popupWants(st)
	local want = {}
	-- Première foreuse pas encore débloquée et payable
	for i = 1, Config.Drills.count do
		if not (st.drills and st.drills[tostring(i)]) then
			local cost = Config.DrillCost(i, 0)
			want.drill = cost ~= nil and st.money >= cost
			break
		end
	end
	want.crates = (st.depositsReady or 0) > 0
	return want
end

local function updatePopups()
	local st = C.state
	if not st or st.tutorial < Config.TutorialDone then
		return
	end
	local want = popupWants(st)
	local now = os.clock()
	for _, kind in { "drill", "crates" } do
		local rising = want[kind] and not pop.was[kind]
		-- Une caisse de plus est prête : nouvelle pop-up même s'il y en avait déjà une
		if kind == "crates" and (st.depositsReady or 0) > (pop.readyCount or 0) then
			rising = true
		end
		local remind = want[kind] and pop.last[kind] and now - pop.last[kind] > REMIND
		if (rising or remind) and not table.find(pop.queue, kind) and pop.kind ~= kind then
			table.insert(pop.queue, kind)
		end
		pop.was[kind] = want[kind]
	end
	pop.readyCount = st.depositsReady or 0
	-- La carte affichée n'a plus lieu d'être (foreuse achetée, caisse ouverte) : on la retire
	if pop.kind and not want[pop.kind] then
		closePopup()
	end
	-- Pas pendant une fouille ni une ouverture de caisse : elles attendent
	if C.busy or not C.hud.Visible or pop.card then
		return
	end
	while #pop.queue > 0 do
		local kind = table.remove(pop.queue, 1)
		if want[kind] then
			if popupNear(kind) then
				pop.last[kind] = now -- déjà sur place : on compte comme vu
			else
				showPopup(kind)
				break
			end
		end
	end
end

-- BOUCLES ---------------------------------------------------------------------------------------------
function Guide.init(ctx)
	C = ctx
	UIKit, Config = C.UIKit, C.Config
	path.folder = Instance.new("Folder")
	path.folder.Name = "GuidePath"
	path.folder.Parent = workspace
	buildSpot()

	local PPS = game:GetService("ProximityPromptService")
	PPS.PromptShown:Connect(function(prompt)
		shownPrompts[prompt] = true
	end)
	PPS.PromptHidden:Connect(function(prompt)
		shownPrompts[prompt] = nil
	end)

	RunService.RenderStepped:Connect(function(dt)
		-- Chevrons qui avancent (un décalage qui diminue fait avancer la texture, comme le tapis roulant),
		-- raccordés d'un segment à l'autre
		local base = (os.clock() * SPEED) % TILE
		for _, s in path.segs do
			s.tex.OffsetStudsV = (s.start - base) % TILE
		end
		local show = path.visible and path.target ~= nil and not C.busy
		path.folder.Parent = show and workspace or nil
		updateSpot(dt)
	end)

	task.spawn(function()
		while true do
			task.wait(0.25)
			-- Recalcule le chemin quand on a bougé (ou toutes les 2 s : portes, objets posés…)
			local hrp = hrpOf()
			if path.target and hrp and path.visible then
				if not path.target.Parent then
					Guide.setPath(nil)
				elseif path.from == nil or (hrp.Position - path.from).Magnitude > 4 or os.clock() - path.at > 2 then
					local ok, err = pcall(computePath)
					if not ok then
						path.at = os.clock() -- (réessaie dans 2 s)
						warn("[Guide] " .. tostring(err))
					end
				end
			end
			local ok, err = pcall(updatePopups)
			if not ok then
				warn("[Guide] " .. tostring(err))
			end
		end
	end)
	-- Ce qu'il faut toucher (C.spotTarget, dans ClientMain) : réévalué 10 fois par seconde (les invites et
	-- les menus apparaissent sans que l'état du joueur change)
	task.spawn(function()
		while true do
			task.wait(0.1)
			local ok, target = pcall(C.spotTarget)
			Guide.spotlight(ok and target or nil)
		end
	end)
end

return Guide
