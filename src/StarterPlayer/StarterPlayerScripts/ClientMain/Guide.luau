--[[
	Guide : les aides qui montrent où aller et quoi toucher (demandes de l'auteur 2026-12-01).
	  • Flèches au sol : un chemin de chevrons qui défilent du joueur jusqu'à la cible (PathfindingService,
	    contourne les obstacles ; ligne droite posée au sol si aucun chemin n'est trouvé). Remplace le trait
	    bleu à mi-corps. Seuls les chevrons se voient (pas de bande dessous) ; pièces réutilisées et phase
	    comptée depuis l'arrivée, pour un défilement sans à-coups quand le chemin est recalculé.
	  • Projecteur : pendant le tutoriel, quand il faut toucher un bouton (ou une invite / une caisse du monde),
	    l'écran s'assombrit sauf ce bouton, entouré d'un anneau doré, et une flèche qui sautille pointe dessus
	    (sans assombrir pour Place et dans Research : anneau + flèche seulement).
	    Le voile ne bloque rien (Active = false) : on peut toujours marcher, tourner la caméra, toucher ailleurs.
	  • Notifications : après le tutoriel, une carte en haut au centre quand une caisse est prête, une foreuse
	    peut être débloquée ou améliorée, un prestige est possible ou le cadeau du jour attend ; bouton GO qui
	    téléporte sur place, ✕ pour fermer. Jamais pendant une fouille ni pendant l'ouverture d'une caisse (C.busy).
]]
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
-- math.clamp plante si le max passe sous le min (petit écran) : le min gagne
local function safeClamp(x, lo, hi)
	return math.clamp(x, lo, math.max(lo, hi))
end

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

-- Segment n° i du chemin, de a à b. Les pièces sont réutilisées d'un calcul à l'autre (pas de clignotement)
-- et `start` est compté depuis l'arrivée : quand le chemin est recalculé parce qu'on a bougé, les chevrons
-- restent exactement où ils étaient (avant, ils sautaient tous les 4 studs : « saccadé », retour de l'auteur).
local function segment(i, a, b, start)
	local dir = b - a
	local len = dir.Magnitude
	local mid = (a + b) / 2 + Vector3.new(0, 0.14, 0)
	local s = path.segs[i]
	if not s then
		local p = Instance.new("Part")
		p.Name = "GuideArrow"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		-- Pièce invisible : seuls les chevrons se voient (plus de bande sombre sur les côtés, retour de l'auteur)
		p.Transparency = 1
		local tex = Instance.new("Texture")
		tex.Texture = Config.Textures.guideArrow or Config.Textures.chevron
		tex.Face = Enum.NormalId.Top
		tex.StudsPerTileU = WIDTH
		tex.StudsPerTileV = TILE
		tex.Parent = p
		p.Parent = path.folder
		s = { part = p, tex = tex }
		path.segs[i] = s
	end
	s.part.Size = Vector3.new(WIDTH, 0.05, len + 0.05)
	s.part.CFrame = CFrame.lookAt(mid, mid + dir)
	s.start = start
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
		-- Fusionne les points alignés (moins de pièces), commence 2,5 studs devant les pieds
		local specs = {}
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
				local flat = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
				if (p - a).Magnitude > 0.3 and flat.Magnitude >= 0.2 and #specs < MAX_SEGMENTS then
					table.insert(specs, { a, p, dist + (a - last).Magnitude })
				end
				dist += d.Magnitude
				last = p
			end
		end
		-- Phase comptée depuis l'arrivée (dist - longueur totale) : stable d'un calcul à l'autre
		for i, sp in specs do
			segment(i, sp[1], sp[2], sp[3] - dist)
		end
		for i = #path.segs, #specs + 1, -1 do
			path.segs[i].part:Destroy()
			path.segs[i] = nil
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
-- noShade : pas d'écran assombri, seulement l'anneau et la flèche (Place, Research : retour de l'auteur)
function Guide.spotlight(target, noShade)
	spot.target = target
	spot.noShade = noShade == true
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
	-- (le voile suit en douceur le passage avec / sans assombrissement)
	spot.shade = (spot.shade or 0) + ((spot.noShade and 0 or 1) - (spot.shade or 0)) * math.min(1, dt * 6)
	local tr = 1 - (1 - SHADE) * spot.alpha * spot.shade
	for _, f in s do
		f.BackgroundTransparency = tr
	end
	spot.ring.Position = UDim2.fromOffset(lo.X, lo.Y)
	spot.ring.Size = UDim2.fromOffset(hi.X - lo.X, hi.Y - lo.Y)
	spot.ring.Visible = spot.alpha > 0.5
	-- Flèche : au-dessus de la cible (pointe vers le bas), en dessous si la cible est tout en haut
	local size = math.max(54, vp.Y * 0.11)
	local bob = math.sin(os.clock() * 7) * size * 0.14
	local cx = safeClamp((lo.X + hi.X) / 2, size / 2, vp.X - size / 2)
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

-- NOTIFICATIONS ---------------------------------------------------------------------------------------
-- Demande de l'auteur 2026-12-01 (modèle : carte « nouvel aliment débloqué » d'un autre jeu) : quand une
-- caisse est prête, une foreuse peut être débloquée ou améliorée, un prestige est possible ou le cadeau du
-- jour attend, une carte apparaît en haut : bandeau titre + ✕, icône, ce que ça dit, bouton GO qui téléporte
-- sur place, barre du temps restant. Après le tutoriel ; jamais pendant une fouille ni une ouverture de
-- caisse (C.busy) ; pas si on est déjà sur place ; rappel au bout de REMIND secondes si c'est toujours vrai.
local POPUP_TIME = 9 -- secondes à l'écran
local REMIND = 180
local pop = { card = nil, key = nil, queue = {}, last = {}, was = {} }

local function crateIconKey()
	local plot = C.myPlot and C.myPlot()
	local deps = plot and plot:FindFirstChild("Backroom") and plot.Backroom:FindFirstChild("Deposits")
	-- La plus rare des caisses prêtes (retour de l'auteur 2026-12-02 : une Legendary prête montrait la verte)
	local best, bestRank = "Basic", 0
	for _, m in deps and deps:GetChildren() or {} do
		local kind = m:GetAttribute("Kind")
		local rank = kind and table.find(Config.BoxOrder, kind)
		if m:GetAttribute("Ready") and rank and rank > bestRank and UIKit.icon("box_" .. kind) then
			best, bestRank = kind, rank
		end
	end
	return "box_" .. best, best
end

local function posOf(x)
	if not x then
		return nil
	elseif x:IsA("BasePart") then
		return x.Position
	elseif x:IsA("Model") then
		return x:GetPivot().Position
	end
	local part = x:FindFirstChildWhichIsA("BasePart", true)
	return part and part.Position
end

-- Ce qui mérite une notification en ce moment : liste de { key, title, sub, name, cost, icon = {img|e},
-- color, tp (destination de la remote Teleport), near = Vector3 (déjà sur place à moins de 40 studs) }
local function notices(st)
	local list = {}
	local plot = C.myPlot and C.myPlot()
	local back = plot and plot:FindFirstChild("Backroom")
	-- Caisse prête
	if (st.depositsReady or 0) > 0 then
		local icon, kind = crateIconKey()
		local box = Config.Boxes[kind]
		local zone = back and back:FindFirstChild("BoxDeposit")
		table.insert(list, {
			key = "crates", title = "CRATE READY!", sub = "READY TO OPEN",
			name = (box and box.name or kind) .. ((st.depositsReady or 0) > 1 and (" ×" .. st.depositsReady) or ""),
			icon = { img = icon }, color = UIKit.Vivid.green, tp = "crates", near = zone and zone.Position,
		})
	end
	-- Foreuse à débloquer (la 1re) ou à améliorer : la moins chère payable (niveaux, Config.DrillCost)
	local bestI, bestCost, bestLevel
	for i = 1, Config.Drills.count do
		local d = st.drills and st.drills[tostring(i)]
		local level = d and d.level or 0
		local cost = Config.DrillCost(i, level, nil, st.prestige)
		if cost and st.money >= cost and (not bestCost or cost < bestCost) then
			bestI, bestCost, bestLevel = i, cost, level
		end
	end
	if bestI then
		local slot = back and back:FindFirstChild("DrillSlots") and back.DrillSlots:FindFirstChild("D" .. bestI)
		table.insert(list, {
			key = ("drill:%d:%d"):format(bestI, bestLevel),
			title = bestLevel > 0 and "DRILL UPGRADE!" or "NEW DRILL!",
			sub = bestLevel > 0 and "YOU CAN NOW UPGRADE" or "YOU CAN NOW UNLOCK",
			name = bestLevel > 0 and ("Drill %d · LV %d"):format(bestI, bestLevel + 1) or ("Drill " .. bestI),
			cost = "$" .. Config.Format(bestCost), icon = { e = "⚙️" }, color = UIKit.Vivid.orange,
			tp = "drill:" .. bestI, near = slot and slot.Position,
		})
	end
	-- Rappel : une amélioration du stand Upgrades est payable (la moins chère : « Money per Visitor » ou
	-- « More Visitors ») ; rappel toutes les REMIND secondes tant que c'est vrai (retour de l'auteur 2026-12-01)
	local cheapest, cheapestCost
	for _, id in Config.UpgradeOrder do
		local level = st.upgrades and st.upgrades[id] or 0
		local cost = Config.UpgradeCost(id, level, st.prestige)
		local open = (st.prestige or 0) >= (Config.Upgrades[id].minPrestige or 0)
		if open and level < Config.UpgradeMaxLevel and st.money >= cost and (not cheapestCost or cost < cheapestCost) then
			cheapest, cheapestCost = id, cost
		end
	end
	if cheapest then
		local u = Config.Upgrades[cheapest]
		local level = st.upgrades and st.upgrades[cheapest] or 0
		local map = workspace:FindFirstChild("Map")
		local stall = map and map:FindFirstChild("Stalls") and map.Stalls:FindFirstChild("Upgrades")
		local counter = stall and stall:FindFirstChild("Counter")
		table.insert(list, {
			key = "upgrade", title = "UPGRADE!", sub = "YOU CAN NOW BUY",
			name = ("%s Lv %d"):format(u.name, level + 1), cost = "$" .. Config.Format(cheapestCost),
			icon = { e = u.emoji or "⬆️" }, color = UIKit.Vivid.green, tp = "upgrades", near = counter and counter.Position,
		})
	end
	-- Rappel : une recherche est payable au labo
	local node = (st.tutorial or 0) >= 4 and C.affordableNode and C.affordableNode(st)
	if node then
		local lab = plot and plot:FindFirstChild("Wing") and plot.Wing:FindFirstChild("Lab")
		local bench = lab and lab:FindFirstChild("Bench")
		table.insert(list, {
			key = "research", title = "RESEARCH!", sub = "YOU CAN NOW RESEARCH",
			name = node.name or "Research", icon = { img = "ui_potion" }, color = UIKit.Vivid.purple,
			tp = "lab", near = bench and bench.Position,
		})
	end
	-- Prestige possible
	if st.canPrestige then
		local totem = plot and plot:FindFirstChild("Totem")
		local spot = totem and totem:FindFirstChild("PrestigeSpot")
		table.insert(list, {
			key = "prestige", title = "PRESTIGE READY!", sub = "START OVER WITH BIG BONUSES",
			name = "Prestige " .. ((st.prestige or 0) + 1), icon = { e = "🔄" }, color = UIKit.Vivid.orange,
			tp = "prestige", near = spot and spot.Position,
		})
	end
	-- Boss de l'arène battable (demande de l'auteur 2026-12-03) : le premier boss pas encore battu dont le compteur 🎮
	-- atteint le seuil (Config.Bosses[i].need). Arène fermée avant le prestige 1. GO : dans l'anneau du boss, le combat part.
	local g = type(st.gaming) == "table" and st.gaming or nil
	if g and (st.prestige or 0) >= (Config.Practice.minPrestige or 0) then
		local power = tonumber(g.power) or 0
		local beaten = type(g.beaten) == "table" and g.beaten or {}
		for i, boss in Config.Bosses do
			if not beaten[tostring(i)] then
				if power >= boss.need then
					local map = workspace:FindFirstChild("Map")
					local m = map and map:FindFirstChild("Arena") and map.Arena:FindFirstChild("Boss" .. i)
					local ring = m and m:FindFirstChild("Ring")
					table.insert(list, {
						key = "boss:" .. i, title = "BOSS READY!", sub = "YOU ARE STRONG ENOUGH", name = boss.name,
						cost = boss.reward.text, icon = { img = "r1_vague" }, color = boss.color, tp = "boss:" .. i,
						near = ring and posOf(ring), nearDist = 12,
					})
				end
				break -- (dans l'ordre : on ne propose pas le boss 3 avant le 2)
			end
		end
	end
	-- Quête terminée à réclamer (demande de l'auteur 2026-12-03) : GO ouvre le menu Quests
	for _, q in (type(st.quests) == "table" and st.quests.list) or {} do
		if q.done then
			local def
			for _, d in Config.Quests.list do
				if d.id == q.id then
					def = d
				end
			end
			table.insert(list, {
				key = "quest:" .. tostring(q.id) .. ":" .. tostring(q.t), title = "QUEST DONE!", sub = "CLAIM YOUR REWARD",
				name = def and def.text:format(Config.Format(q.goal or 0)) or "Quest", cost = ("+%d ⭐"):format(q.pts or 0),
				icon = { img = "ui_scroll" }, color = def and def.color or UIKit.Vivid.orange, open = "quests",
			})
			break
		end
	end
	-- Nouveau monde à débloquer (demande de l'auteur 2026-12-03) : le suivant, prestige suffisant et argent en poche.
	-- GO ouvre la carte des mondes (bouton 🔓 qui bat)
	local owned = {}
	for _, id in st.regions or {} do
		owned[id] = true
	end
	for i, r in Config.Regions do
		if not owned[i] then
			if owned[i - 1] and (st.prestige or 0) >= (r.minPrestige or 0) and (st.money or 0) >= (r.unlockCost or math.huge) then
				table.insert(list, {
					key = "world:" .. i, title = "NEW WORLD!", sub = "YOU CAN NOW UNLOCK", name = ("World %d · %s"):format(i, r.name),
					cost = "$" .. Config.Format(r.unlockCost), icon = { img = "hud_map" }, color = UIKit.Vivid.purple, open = "map",
				})
			end
			break
		end
	end
	-- Cadeau du jour
	if st.daily and st.daily.ready then
		local map = workspace:FindFirstChild("Map")
		local gift = map and map:FindFirstChild("Stalls") and map.Stalls:FindFirstChild("Daily")
		table.insert(list, {
			key = "gift", title = "GIFT READY!", sub = "YOUR DAILY REWARD IS WAITING",
			name = "Day " .. tostring(st.daily.day or 1), icon = { e = "🎁" }, color = UIKit.Vivid.purple,
			tp = "gift", near = gift and gift:GetPivot().Position,
		})
	end
	return list
end

-- JOUEUR INACTIF (retour de l'auteur 2026-12-01) : s'il ne fait rien pendant 7 à 10 s, une carte lui propose quelque
-- chose à faire : ce qui est payable ou prêt (recherche, foreuse, caisse…), ramasser l'argent empilé sur ses trésors,
-- aller creuser, aller s'entraîner sur le canapé : à tour de rôle, la moins récemment proposée d'abord.
local idle = { last = os.clock(), delay = 8.5 }
local function markActive()
	idle.last = os.clock()
	idle.delay = 7 + math.random() * 3
end

-- Assis au poste d'un boss de l'arène = combat en cours
local function bossFight()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	return seat ~= nil and seat.Name == "BossSeat"
end

local function idleNotices(st)
	local list = notices(st)
	local bank = tonumber(st.bank) or 0
	if bank >= 1 then
		local plot = C.myPlot and C.myPlot()
		local floor = plot and plot:FindFirstChild("Floor")
		table.insert(list, {
			key = "collect", title = "COLLECT MONEY!", sub = "MONEY IS WAITING ON YOUR TREASURES",
			name = "$" .. Config.Format(bank), icon = { e = "💰" }, color = UIKit.Vivid.gold or UIKit.Vivid.orange,
			tp = "museum", near = floor and floor.Position,
		})
	end
	return list
end

-- GO DIG! et GO PRACTICE! tournent avec le reste (retour de l'auteur 2026-12-02 : l'argent s'empile sans arrêt,
-- donc COLLECT MONEY! sortait à chaque fois et les deux autres jamais). Pas proposés si on y est déjà.

Guide.markActive = markActive

-- Actions qui durent sans clic : objet ou caisse en main (pose), assis sur le canapé de jeu ou au siège d'un boss,
-- à moins de 16 studs d'une de ses foreuses
local function busyHere()
	if C.Build and C.Build.active and C.Build.active() then
		return true
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if seat and (seat.Name == "PracticeSeat" or seat.Name == "BossSeat") then
		return true
	end
	local hrp = hrpOf()
	local plot = C.myPlot and C.myPlot()
	local back = plot and plot:FindFirstChild("Back")
	local slots = back and back:FindFirstChild("DrillSlots")
	if hrp and slots then
		for _, slot in slots:GetChildren() do
			local rig = slot:FindFirstChild("Rig")
			local p = rig and posOf(slot)
			if p and (p - hrp.Position).Magnitude < 16 then
				return true
			end
		end
	end
	return false
end

local function idleGoals()
	local map = workspace:FindFirstChild("Map")
	local dig = map and map:FindFirstChild("DigSite")
	local plot = C.myPlot and C.myPlot()
	local wing = plot and plot:FindFirstChild("Wing")
	local gaming = wing and wing:FindFirstChild("Gaming")
	local list = {
		{
			key = "idle:dig", title = "GO DIG!", sub = "MORE TREASURE IS WAITING", name = "Dig Site",
			icon = { img = "hud_dig" }, color = UIKit.Vivid.orange, tp = "dig", near = posOf(dig), nearDist = dig and (dig:GetAttribute("Radius") or 28) + 2, -- (dans le bac seulement)
		},
	}
	-- GO PRACTICE! seulement quand la zone gaming est ouverte (prestige 1, et installation débloquée : 2026-12-03)
	local st = C.state
	local pr = st and st.practice
	if st and (st.prestige or 0) >= (C.Config.Practice.minPrestige or 0) and not (type(pr) == "table" and pr.locked == true) then
		table.insert(list, {
			key = "idle:practice", title = "GO PRACTICE!", sub = "PLAY ON YOUR COUCH FOR MORE LUCK", name = "Gaming Setup",
			icon = { e = "🎮" }, color = UIKit.Vivid.purple, tp = "practice", near = posOf(gaming),
		})
	end
	return list
end

local function isNear(n)
	local hrp = hrpOf()
	return hrp ~= nil and n.near ~= nil and (n.near - hrp.Position).Magnitude < (n.nearDist or 40)
end

local function closePopup()
	local card = pop.card
	pop.card, pop.key = nil, nil
	if card then
		-- Repart par le bord droit
		TweenService:Create(card, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(1, 20, card.Position.Y.Scale, card.Position.Y.Offset) }):Play()
		task.delay(0.24, function()
			card:Destroy()
		end)
	end
end

local function goTo(n)
	if C.busy then
		return
	end
	closePopup()
	C.Build.deselect()
	if n.open then
		C.Panels.open(C, n.open)
		return
	end
	local ok, msg = C.Remotes.Teleport:InvokeServer(n.tp)
	if not ok and msg then
		C.toast(msg, "error")
	elseif ok then
		-- Caméra derrière le joueur, l'endroit droit devant (sinon elle reste où elle était)
		task.wait(0.15)
		local hrp = hrpOf()
		local cam = workspace.CurrentCamera
		if hrp and cam then
			cam.CFrame = CFrame.lookAt((hrp.CFrame * CFrame.new(0, 8, 15)).Position, hrp.Position + hrp.CFrame.LookVector * 10)
		end
	end
end

local function showPopup(n)
	closePopup()
	local vp = C.gui.AbsoluteSize
	-- En haut à droite, plus petite, entre par le bord droit (retour de l'auteur 2026-12-02 sur iPhone : trop grande,
	-- trop au milieu). Hauteur limitée pour rester au-dessus du bouton INDEX.
	-- Téléphone (retour de l'auteur 2026-12-03) : encore plus petite et plus haute, dans la bande de la barre Roblox à
	-- droite de GO DIG / My Museum quand il y a la place ; plus de ✕ (elle part seule), gros bouton GO.
	local compact = UIKit.compact()
	local h = math.clamp(vp.Y * (compact and 0.2 or 0.22), 70, 190)
	local w = math.min(h * (compact and 2.7 or 2.9), vp.X * (compact and 0.4 or 0.46)) -- (plus large : le texte passait sous GO, retour de l'auteur 2026-12-02)
	local margin = math.max(8, vp.X * 0.012)
	local y = compact and 4 or 10
	if compact then
		local GuiService = game:GetService("GuiService")
		local free = GuiService.TopbarInset
		local bar = C.hud:FindFirstChild("TeleportBar")
		local left = bar and (bar.AbsolutePosition.X + bar.AbsoluteSize.X - C.gui.AbsolutePosition.X + 8) or vp.X
		local room = math.min(vp.X, free.Max.X - C.gui.AbsolutePosition.X) - margin - left
		if free.Height > 10 and room >= h * 2.2 then
			w = math.min(w, room)
			y = free.Min.Y + 4 - GuiService:GetGuiInset().Y
		end
	end
	local card = UIKit.new("Frame", {
		Name = "Notice", BackgroundColor3 = Color3.fromRGB(22, 24, 34), AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(w, h), ZIndex = 70, Position = UDim2.new(1, w + 20, 0, y), Parent = C.gui,
	})
	local head, tile
	local s = h * 0.56
	if UIKit.CARTOON then
		-- Style du pack (2026-12-02) : corps sombre à double contour, bandeau à reflets, ✕ rouge, case d'icône en dégradé
		UIKit.new("UICorner", { CornerRadius = UDim.new(0, UIKit.px(10)), Parent = card })
		UIKit.doubleStroke(card, Color3.fromRGB(10, 10, 16), Color3.fromRGB(70, 75, 95), 3.5, 2)
		head = UIKit.new("Frame", { Name = "Head", Size = UDim2.fromScale(1, 0.27), ZIndex = 71, Parent = card })
		UIKit.band(head, n.color:Lerp(Color3.new(1, 1, 1), 0.15), n.color:Lerp(Color3.new(0, 0, 0), 0.25))
		tile = UIKit.new("Frame", { Name = "Tile", BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.new(0.035, 0, 0.33, 0), Size = UDim2.fromOffset(s, s), ZIndex = 71, Parent = card })
		UIKit.corner(tile, 0.1)
		UIKit.gradient(tile, n.color:Lerp(Color3.new(1, 1, 1), 0.2), n.color:Lerp(Color3.new(0, 0, 0), 0.2))
		UIKit.doubleStroke(tile, Color3.fromRGB(10, 10, 16), n.color:Lerp(Color3.new(1, 1, 1), 0.6), 2.5, 2)
		UIKit.streaks(tile, "button", 0.6)
	else
		UIKit.corner(card, 0.12)
		UIKit.stroke(card, Color3.fromRGB(10, 10, 16), UIKit.px(3))
		head = UIKit.new("Frame", { Name = "Head", BackgroundColor3 = n.color, Size = UDim2.fromScale(1, 0.27), ZIndex = 71, Parent = card })
		UIKit.corner(head, 0.35)
		tile = UIKit.new("Frame", { Name = "Tile", BackgroundColor3 = n.color, Position = UDim2.new(0.035, 0, 0.33, 0), Size = UDim2.fromOffset(s, s), ZIndex = 71, Parent = card })
		UIKit.corner(tile, 0.18)
	end
	-- Bandeau du titre, à la couleur de la notification (plus de ✕ : la carte part seule)
	UIKit.text({ Text = n.title, Outline = true, OutlinePx = 3.5, Max = 40, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.04, 0.1), Size = UDim2.fromScale(0.92, 0.8), ZIndex = 72, Parent = head })
	-- Icône dans un carré de couleur
	if n.icon.img then
		UIKit.image({ Image = UIKit.icon(n.icon.img) or "", Position = UDim2.fromScale(0.06, 0.06), Size = UDim2.fromScale(0.88, 0.88), ZIndex = 72, Parent = tile })
	else
		UIKit.label({ Text = n.icon.e, Position = UDim2.fromScale(0.12, 0.12), Size = UDim2.fromScale(0.76, 0.76), ZIndex = 72, Parent = tile })
	end
	-- Ce que ça dit
	local x0 = (s + w * 0.07) / w
	UIKit.text({ Text = n.sub, Max = 18, TextColor3 = Color3.fromRGB(190, 195, 210), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(x0, 0.33), Size = UDim2.fromScale(0.66 - x0, 0.13), ZIndex = 72, Parent = card })
	UIKit.text({ Text = n.name, Outline = true, OutlinePx = 3, Max = 46, TextColor3 = n.color:Lerp(Color3.new(1, 1, 1), 0.25), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(x0, 0.47), Size = UDim2.fromScale(0.66 - x0, 0.2), ZIndex = 72, Parent = card })
	if n.cost then
		UIKit.text({ Text = n.cost, Outline = true, Max = 30, TextColor3 = Color3.fromRGB(120, 255, 120), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(x0, 0.7), Size = UDim2.fromScale(0.3, 0.15), ZIndex = 72, Parent = card })
	end
	-- Bouton GO : téléporte sur place (gros : toute la hauteur sous le titre, retour de l'auteur 2026-12-03)
	local go = UIKit.roleButton({ Name = "Go", Role = "ok", Text = "GO!", AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(0.965, 0.9), Size = UDim2.fromScale(0.3, 0.54), Parent = card })
	go.ZIndex = 73
	UIKit.minTouch(go)
	-- Barre du temps restant
	local barBg = UIKit.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.97), Size = UDim2.fromScale(0.93, 0.035), ZIndex = 72, Parent = card })
	UIKit.corner(barBg, 0.5)
	local fill = UIKit.new("Frame", { BackgroundColor3 = n.color, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 73, Parent = barBg })
	UIKit.corner(fill, 0.5)
	TweenService:Create(fill, TweenInfo.new(POPUP_TIME, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()
	TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(1, -margin, 0, y) }):Play()
	UIKit.sound("notify", 1, 0.5)
	pop.card, pop.key = card, n.key
	pop.last[n.key] = os.clock()
	go.Activated:Connect(function()
		goTo(n)
	end)
	-- Manette : croix droite = GO!
	C.Gamepad.badge(go, Enum.KeyCode.DPadRight, { size = 0.5 })
	C.Gamepad.bind("PadGo", { Enum.KeyCode.DPadRight }, function()
		if pop.card == card and card.Parent and not C.busy then
			C.Gamepad.unbind("PadGo")
			goTo(n)
			return true
		end
		return false
	end, Enum.ContextActionPriority.Medium.Value)
	task.delay(POPUP_TIME, function()
		if pop.card == card then
			closePopup()
		end
	end)
end

-- Notifications du moment (tests)
function Guide.notices()
	return C.state and notices(C.state) or {}
end

local function updatePopups()
	local st = C.state
	if not st or st.tutorial < Config.TutorialDone then
		return
	end
	local list = notices(st)
	local byKey = {}
	local now = os.clock()
	for _, n in list do
		byKey[n.key] = n
		local rising = not pop.was[n.key]
		-- Une caisse de plus est prête : nouvelle notification même s'il y en avait déjà une
		if n.key == "crates" and (st.depositsReady or 0) > (pop.readyCount or 0) then
			rising = true
		end
		local remind = pop.last[n.key] and now - pop.last[n.key] > REMIND
		if (rising or remind) and not table.find(pop.queue, n.key) and pop.key ~= n.key then
			table.insert(pop.queue, n.key)
		end
	end
	pop.was = {}
	for key in byKey do
		pop.was[key] = true
	end
	pop.readyCount = st.depositsReady or 0
	-- La carte affichée n'a plus lieu d'être (caisse ouverte, foreuse achetée…) : on la retire (pas la carte du
	-- rappel d'inactivité, qui n'est pas dans la liste : elle reste son temps)
	if pop.key and not byKey[pop.key] and not (pop.idleCard and pop.card == pop.idleCard) then
		closePopup()
	end
	-- Une seule chose à la fois à l'écran (retour de l'auteur 2026-12-01) : pas pendant une fouille, une
	-- ouverture de caisse, une animation (caisse trouvée, bouton qui apparaît, gros message), un menu ouvert,
	-- ni dans les secondes qui suivent (C.quietUntil). Une carte déjà affichée se retire si ça commence.
	local blocked = C.screenBusy()
	local welcome = C.gui:FindFirstChild("WelcomeBack") ~= nil
	-- Il fait vraiment quelque chose (fouille, caisse, menu, objet en main, canapé, près d'une foreuse) ou une
	-- carte est à l'écran : il n'est pas inactif. Marcher NE compte PAS (retour de l'auteur 2026-12-03 : tourner en
	-- rond 8 s, ou revenir de la place vers le musée, c'est s'ennuyer : carte quand même).
	if blocked or pop.card or busyHere() then
		markActive()
	end
	if blocked then
		-- Un menu ouvert = le joueur fait quelque chose : la carte part aussi (demande de l'auteur 2026-12-03 :
		-- elle cachait la croix du menu), elle revient une fois le menu fermé
		local menuOpen = C.Panels and C.Panels.current() ~= nil
		if pop.card and (C.busy or not C.hud.Visible or welcome or menuOpen) then
			if not table.find(pop.queue, pop.key) then
				table.insert(pop.queue, 1, pop.key) -- (elle reviendra après)
			end
			closePopup()
		end
		return
	end
	if pop.card then
		return
	end
	while #pop.queue > 0 do
		local key = table.remove(pop.queue, 1)
		local n = byKey[key]
		if n then
			if isNear(n) then
				pop.last[key] = now -- déjà sur place : on compte comme vu
			else
				showPopup(n)
				return
			end
		end
	end
	-- Inactif depuis 7 à 10 s : la chose à faire la moins récemment proposée (prêt / payable, argent à ramasser,
	-- creuser, s'entraîner), sauf là où il est déjà
	if now - idle.last >= idle.delay then
		local list = idleNotices(st)
		for _, n in idleGoals() do
			table.insert(list, n)
		end
		local best
		for _, n in list do
			if not isNear(n) and (not best or (pop.last[n.key] or 0) < (pop.last[best.key] or 0)) then
				best = n
			end
		end
		if best then
			showPopup(best)
			pop.idleCard = pop.card
		end
		markActive()
	end
end

-- BOUCLES ---------------------------------------------------------------------------------------------
function Guide.init(ctx)
	C = ctx
	-- Écran occupé : rien d'autre ne s'affiche (cartes du guide, demande de favori de Favorite.luau)
	function C.screenBusy()
		return C.busy or not C.hud.Visible or os.clock() < (C.quietUntil or 0)
			or (C.revealing and C.revealing()) or (C.Panels and C.Panels.current() ~= nil)
			or C.gui:FindFirstChild("BigMessage") ~= nil or C.gui:FindFirstChild("FoundCrate") ~= nil
			or C.gui:FindFirstChild("WelcomeBack") ~= nil -- fenêtre de l'argent gagné hors ligne
			or bossFight() -- combat de boss (6 s, comme une ouverture de caisse : 2026-12-03)
	end
	-- Inactivité (retour de l'auteur 2026-12-03) : toucher l'écran, une touche ou le joystick ne comptent plus (c'est
	-- surtout marcher ou tourner la caméra). Comptent : une invite utilisée (E / maintenir), l'argent ramassé (remote
	-- Collected), une bulle de visiteur servie (Guide.markActive depuis init), et ce que teste updatePopups / busyHere.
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
	PPS.PromptTriggered:Connect(markActive)
	PPS.PromptButtonHoldBegan:Connect(markActive)
	task.spawn(function()
		local collected = C.Remotes:WaitForChild("Collected", 30)
		if collected then
			collected.OnClientEvent:Connect(markActive)
		end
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
			local ok, target, noShade = pcall(C.spotTarget)
			Guide.spotlight(ok and target or nil, ok and noShade)
		end
	end)
end

return Guide
