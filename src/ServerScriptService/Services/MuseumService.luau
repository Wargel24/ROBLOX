--[[
	MuseumService : un plot par joueur, socles, étages (prestige), visiteurs PNJ qui paient,
	bulles d'envie, likes entre joueurs.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Museum = {}
local S
local plotsFolder = workspace:WaitForChild("Plots")
local playerPlot = {}
local boosts = {}
local visitorsByPlot = {}
local accum = {}
local liked = {}
local lastTeleport = {}
local rng = Random.new()
local TELEPORT_COOLDOWN = 1.5

local BODY_HALF = 1.2
local VISITOR_COLORS = {
	Color3.fromRGB(240, 110, 110), Color3.fromRGB(110, 170, 240), Color3.fromRGB(120, 210, 140),
	Color3.fromRGB(240, 200, 90), Color3.fromRGB(190, 130, 230), Color3.fromRGB(250, 160, 90),
}
local SKIN = { Color3.fromRGB(255, 220, 185), Color3.fromRGB(225, 180, 140), Color3.fromRGB(160, 110, 75), Color3.fromRGB(110, 75, 50) }

function Museum.Init(services)
	S = services
end

function Museum.GetPlot(player)
	return playerPlot[player]
end

function Museum.GetBoost(player)
	local t = boosts[player]
	if t and t > os.clock() then
		return Config.Museum.boostMult
	end
	return 1
end

function Museum.GetBoostLeft(player)
	local t = boosts[player]
	return t and math.max(0, t - os.clock()) or 0
end

local function floorY(plot)
	return plot.Floor.Position.Y + plot.Floor.Size.Y / 2
end

-- VISUELS -------------------------------------------------------------------
local function makeDisplay(ped, id, level, plotIndex, pedIndex)
	local def = Config.ArtifactsById[id]
	local rar = Config.Rarity[def.rarity]
	local top = ped.Top
	local m = Instance.new("Model")
	m.Name = "Display"
	m:SetAttribute("Key", id .. ":" .. level)

	local item = Instance.new("Part")
	item.Name = "Item"
	item.Anchored = true
	item.CanCollide = false
	item.TopSurface = Enum.SurfaceType.Smooth
	item.BottomSurface = Enum.SurfaceType.Smooth
	item.Shape = (rar.rank % 2 == 0) and Enum.PartType.Ball or Enum.PartType.Block
	item.Size = Vector3.one * (1.4 + rar.rank * 0.2)
	item.Color = rar.color
	item.Material = rar.rank >= 3 and Enum.Material.Neon or Enum.Material.SmoothPlastic
	item.Transparency = 0.15
	item.CFrame = top.CFrame * CFrame.new(0, top.Size.Y / 2 + item.Size.Y / 2 + 0.2, 0) * CFrame.Angles(0, math.rad(45), 0)
	item:SetAttribute("PedestalIndex", pedIndex)
	item:SetAttribute("PlotIndex", plotIndex)
	local cd = Instance.new("ClickDetector")
	cd.Name = "PedClick"
	cd.MaxActivationDistance = 400
	cd.Parent = item
	if rar.rank == 4 then
		local light = Instance.new("PointLight")
		light.Color = rar.color
		light.Range = 12
		light.Brightness = 2
		light.Parent = item
	end

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(4, 0, 5, 0)
	bb.StudsOffset = Vector3.new(0, 3, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 160
	bb.Parent = item
	local emo = Instance.new("TextLabel")
	emo.Size = UDim2.fromScale(1, 0.72)
	emo.BackgroundTransparency = 1
	emo.TextScaled = true
	emo.Text = def.emoji
	emo.Parent = bb
	local lv = Instance.new("TextLabel")
	lv.Position = UDim2.fromScale(0, 0.72)
	lv.Size = UDim2.fromScale(1, 0.28)
	lv.BackgroundTransparency = 1
	lv.TextScaled = true
	lv.Font = Enum.Font.FredokaOne
	lv.TextColor3 = rar.color
	lv.TextStrokeTransparency = 0.2
	lv.Text = ("Nv %d"):format(level)
	lv.Parent = bb

	item.Parent = m
	m.Parent = ped
	top.Color = rar.color:Lerp(Color3.new(0, 0, 0), 0.35)
end

-- Étages gagnés par la renaissance : empilés au-dessus du rez-de-chaussée, en verre avec des cadres
-- à la couleur du musée. Visuels pour l'instant : l'ascenseur et la pose à l'étage arrivent en phase 4.
local function buildFloor(plot, k)
	local floor = plot.Floor
	local w, d = floor.Size.X, floor.Size.Z
	local h = plot:GetAttribute("StoryHeight") or 16
	local accent = plot:GetAttribute("Accent") or Color3.fromRGB(255, 205, 0)
	local level = floor.Size.Y / 2 + k * (h + 1) -- plancher de l'étage k (posé sur le toit du dessous)
	local function at(x, y, z)
		return floor.CFrame * CFrame.new(x, level + y, z)
	end
	local function part(props)
		local p = Instance.new("Part")
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = Enum.Material.SmoothPlastic
		for key, v in props do
			p[key] = v
		end
		p.Parent = plot.Floors
		return p
	end
	local function glass(name, size, cf)
		return part({ Name = name, Size = size, CFrame = cf, Color = Color3.fromRGB(170, 225, 255), Material = Enum.Material.Glass, Transparency = 0.5 })
	end
	local front = glass("Glass" .. k, Vector3.new(w, h, 0.4), at(0, h / 2, -d / 2))
	glass("GlassBack" .. k, Vector3.new(w, h, 0.4), at(0, h / 2, d / 2))
	glass("GlassLeft" .. k, Vector3.new(0.4, h, d), at(-w / 2, h / 2, 0))
	glass("GlassRight" .. k, Vector3.new(0.4, h, d), at(w / 2, h / 2, 0))
	for _, x in { -w / 2, w / 2 } do
		for _, z in { -d / 2, d / 2 } do
			part({ Name = "Pillar", Size = Vector3.new(1.6, h, 1.6), CFrame = at(x, h / 2, z), Color = accent })
		end
	end
	part({ Name = "Roof" .. k, Size = Vector3.new(w + 2, 1, d + 2), CFrame = at(0, h + 0.5, 0), Color = accent })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.PixelsPerStud = 20
	sg.Parent = front
	local t = Instance.new("TextLabel")
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Position = UDim2.fromScale(0.5, 0.5)
	t.Size = UDim2.fromScale(0.4, 0.4)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.2
	t.Text = ("FLOOR %d"):format(k + 1)
	t.Parent = sg
end

function Museum.Render(plot, data)
	local plotIndex = plot:GetAttribute("PlotIndex")
	for i = 1, Config.Museum.maxPedestals do
		local ped = plot.Pedestals:FindFirstChild("P" .. i)
		if ped then
			local owned = data ~= nil and i <= data.pedestals
			local id = data and data.displayed[tostring(i)]
			ped.Top.Transparency = (data == nil or owned) and 0 or 0.65
			ped.Base.Transparency = (data == nil or owned) and 0 or 0.65
			ped.Top.LockGui.Enabled = data ~= nil and not owned
			local disp = ped:FindFirstChild("Display")
			local key = id and (id .. ":" .. data.artifacts[id].level) or ""
			local currentKey = disp and disp:GetAttribute("Key") or ""
			if currentKey ~= key then
				if disp then
					disp:Destroy()
				end
				ped.Top.Color = Color3.fromRGB(90, 70, 110)
				if id then
					makeDisplay(ped, id, data.artifacts[id].level, plotIndex, i)
				end
			end
		end
	end
	local want = data and data.prestige or 0
	local have = plot:GetAttribute("FloorsBuilt") or 0
	if have ~= want then
		plot.Floors:ClearAllChildren()
		for k = 1, want do
			buildFloor(plot, k)
		end
		plot:SetAttribute("FloorsBuilt", want)
	end
	local sg = plot.Sign.SurfaceGui
	if data then
		sg.Info.Text = ("%d floor%s  ·  ❤️ %d"):format(want + 1, want == 0 and "" or "s", plot:GetAttribute("Likes") or 0)
	else
		sg.Title.Text = "Available Museum"
		sg.Info.Text = ""
	end
end

function Museum.Refresh(player)
	local plot = playerPlot[player]
	if plot then
		Museum.Render(plot, S.Data.Get(player))
	end
end

-- PLOTS -------------------------------------------------------------------
function Museum.Assign(player)
	local list = plotsFolder:GetChildren()
	table.sort(list, function(a, b)
		return a:GetAttribute("PlotIndex") < b:GetAttribute("PlotIndex")
	end)
	for _, plot in list do
		if (plot:GetAttribute("OwnerUserId") or 0) == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			plot:SetAttribute("OwnerName", player.DisplayName)
			plot:SetAttribute("Likes", 0)
			plot.Sign.SurfaceGui.Title.Text = player.DisplayName .. "'s Museum"
			playerPlot[player] = plot
			visitorsByPlot[plot] = {}
			accum[player] = 0
			return plot
		end
	end
	return nil
end

function Museum.SpawnCharacter(player, character)
	local plot = playerPlot[player]
	if not plot then
		return
	end
	local hrp = character:WaitForChild("HumanoidRootPart", 10)
	if hrp then
		task.wait()
		character:PivotTo(plot.SpawnPoint.CFrame + Vector3.new(0, 3, 0))
	end
end

-- Destination de la barre de téléportation ("dig" | "museum" | "shops"), ou nil si inconnue
function Museum.TeleportTarget(player, where)
	if where == "museum" then
		local plot = playerPlot[player]
		local spawn = plot and plot:FindFirstChild("SpawnPoint")
		return spawn and spawn.CFrame
	elseif where == "dig" then
		return S.City.DigTarget()
	elseif where == "shops" then
		return S.City.ShopsTarget()
	end
	return nil
end

function Museum.Release(player)
	local plot = playerPlot[player]
	if plot then
		for _, v in visitorsByPlot[plot] or {} do
			v:Destroy()
		end
		visitorsByPlot[plot] = nil
		plot.Visitors:ClearAllChildren()
		plot:SetAttribute("OwnerUserId", 0)
		plot:SetAttribute("OwnerName", "")
		plot:SetAttribute("Likes", 0)
		Museum.Render(plot, nil)
	end
	playerPlot[player] = nil
	boosts[player] = nil
	accum[player] = nil
	liked[player] = nil
	lastTeleport[player] = nil
end

function Museum.AutoPlace(player, data, id)
	for i = 1, data.pedestals do
		if not data.displayed[tostring(i)] then
			local pos = table.find(data.inventory, id)
			if pos then
				table.remove(data.inventory, pos)
				data.displayed[tostring(i)] = id
			end
			return
		end
	end
end

-- VISITEURS ---------------------------------------------------------------
local function popMoney(part, amount)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(5, 0, 1.6, 0)
	bb.StudsOffset = Vector3.new(0, 4, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 140
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(120, 255, 120)
	t.TextStrokeTransparency = 0
	t.Text = "+$" .. Config.Format(amount)
	t.Parent = bb
	bb.Parent = part
	TweenService:Create(bb, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 7.5, 0) }):Play()
	TweenService:Create(t, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(bb, 1.3)
end

local function payAt(player, idx)
	local data = S.Data.Get(player)
	if not data then
		return 0
	end
	local id = data.displayed[tostring(idx)]
	if not id then
		return 0
	end
	local amount = S.Progression.ArtifactValue(data, id) * Museum.GetBoost(player)
	data.money += amount
	S.Progression.MarkDirty(player)
	return amount
end

local function makeVisitor()
	local m = Instance.new("Model")
	m.Name = "Visitor"
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(1.8, BODY_HALF * 2, 1.2)
	body.Anchored = true
	body.CanCollide = false
	body.Material = Enum.Material.SmoothPlastic
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.Color = VISITOR_COLORS[rng:NextInteger(1, #VISITOR_COLORS)]
	body.Parent = m
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.one * 1.5
	head.Anchored = false
	head.CanCollide = false
	head.Massless = true
	head.Material = Enum.Material.SmoothPlastic
	head.Color = SKIN[rng:NextInteger(1, #SKIN)]
	head.CFrame = body.CFrame * CFrame.new(0, BODY_HALF + 0.7, 0)
	head.Parent = m
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = body
	weld.Part1 = head
	weld.Parent = body
	local cd = Instance.new("ClickDetector")
	cd.Name = "VisitorClick"
	cd.MaxActivationDistance = 400
	cd.Parent = body
	m.PrimaryPart = body
	return m
end

local function walkTo(body, pos, speed)
	local from = body.Position
	local dir = (pos - from) * Vector3.new(1, 0, 1)
	local dist = dir.Magnitude
	if dist < 0.1 then
		return
	end
	body.CFrame = CFrame.lookAt(from, from + dir.Unit)
	local tween = TweenService:Create(body, TweenInfo.new(dist / speed, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(pos, pos + dir.Unit) })
	tween:Play()
	tween.Completed:Wait()
end

local function setWish(visitor, id)
	visitor:SetAttribute("Wish", id)
	local old = visitor.Body:FindFirstChild("WishGui")
	if old then
		old:Destroy()
	end
	if not id then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "WishGui"
	bb.Size = UDim2.new(3.4, 0, 3.4, 0)
	bb.StudsOffset = Vector3.new(0, 4.4, 0)
	bb.LightInfluence = 0
	bb.AlwaysOnTop = true
	bb.MaxDistance = 160
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.new(1, 1, 1)
	bg.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = bg
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(255, 190, 40)
	st.Thickness = 3
	st.Parent = bg
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(0.8, 0.8)
	t.Position = UDim2.fromScale(0.1, 0.1)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.Text = Config.ArtifactsById[id].emoji
	t.Parent = bg
	bb.Parent = visitor.Body
end

local function spawnVisitor(player, plot)
	local data = S.Data.Get(player)
	if not data then
		return
	end
	local indices = {}
	for k in data.displayed do
		table.insert(indices, tonumber(k))
	end
	if #indices == 0 then
		return
	end
	local list = visitorsByPlot[plot]
	if not list then
		return
	end
	if #list >= Config.Museum.maxVisibleVisitors then
		-- Visiteur « invisible » : il paie quand même (le compteur montre le vrai nombre)
		for _, i in indices do
			payAt(player, i)
		end
		return
	end
	for i = #indices, 2, -1 do
		local j = rng:NextInteger(1, i)
		indices[i], indices[j] = indices[j], indices[i]
	end
	local v = makeVisitor()
	local y = floorY(plot) + BODY_HALF
	local doorPos = (plot.Floor.CFrame * CFrame.new(rng:NextNumber(-3, 3), 0, -26)).Position
	doorPos = Vector3.new(doorPos.X, y, doorPos.Z)
	v.Body.CFrame = CFrame.new(doorPos)
	v.Head.CFrame = v.Body.CFrame * CFrame.new(0, BODY_HALF + 0.7, 0)
	v.Parent = plot.Visitors
	table.insert(list, v)

	task.spawn(function()
		local visualStops = math.min(#indices, 4)
		for k, idx in indices do
			if not v.Parent or playerPlot[player] ~= plot then
				break
			end
			if k <= visualStops then
				local top = plot.Pedestals["P" .. idx].Top
				local stand = top.Position + plot.Floor.CFrame.LookVector * 3.6 + plot.Floor.CFrame.RightVector * rng:NextNumber(-1, 1)
				stand = Vector3.new(stand.X, y, stand.Z)
				walkTo(v.Body, stand, 8)
				if not v.Parent then
					break
				end
				v.Body.CFrame = CFrame.lookAt(stand, Vector3.new(top.Position.X, y, top.Position.Z))
				task.wait(1)
				local amount = payAt(player, idx)
				if amount > 0 then
					popMoney(top, amount)
				end
				task.wait(0.3)
			else
				payAt(player, idx)
			end
		end
		if v.Parent then
			walkTo(v.Body, doorPos, 8)
		end
		local pos = table.find(list, v)
		if pos then
			table.remove(list, pos)
		end
		v:Destroy()
	end)
end

-- START -------------------------------------------------------------------
function Museum.Start()
	-- Revenus : un visiteur toutes les X secondes, il paie devant chaque artefact
	RunService.Heartbeat:Connect(function(dt)
		for player, plot in playerPlot do
			local data = S.Data.Get(player)
			if data and next(data.displayed) then
				accum[player] = (accum[player] or 0) + dt
				local interval = S.Progression.VisitorInterval(data)
				if accum[player] >= interval then
					accum[player] -= interval
					spawnVisitor(player, plot)
				end
			end
		end
	end)

	-- Bulles d'envie
	task.spawn(function()
		while true do
			task.wait(Config.Museum.wishInterval)
			for player, plot in playerPlot do
				local data = S.Data.Get(player)
				local list = visitorsByPlot[plot]
				if data and list and #list > 0 and data.tutorial >= 5 then
					local ids = {}
					for _, id in data.displayed do
						table.insert(ids, id)
					end
					local candidates = {}
					for _, v in list do
						if not v:GetAttribute("Wish") then
							table.insert(candidates, v)
						end
					end
					if #ids > 0 and #candidates > 0 then
						setWish(candidates[rng:NextInteger(1, #candidates)], ids[rng:NextInteger(1, #ids)])
					end
				end
			end
		end
	end)

	Remotes.ServeVisitor.OnServerInvoke = function(player, visitor)
		local plot = playerPlot[player]
		local data = S.Data.Get(player)
		if not plot or not data or typeof(visitor) ~= "Instance" or visitor.Parent ~= plot.Visitors then
			return false, "This visitor isn't in your museum"
		end
		local wish = visitor:GetAttribute("Wish")
		if not wish or not data.artifacts[wish] then
			return false
		end
		setWish(visitor, nil)
		local e = S.Progression.GetEffects(data)
		local amount = Config.Museum.wishReward * S.Progression.ArtifactValue(data, wish) * (1 + e.wishMult)
		data.money += amount
		boosts[player] = os.clock() + Config.Museum.boostTime
		popMoney(visitor.Body, amount)
		S.Progression.MarkDirty(player)
		return true, amount
	end

	-- Barre de téléportation : destination connue, personnage vivant, pas en pleine fouille, 1 fois / 1,5 s
	local teleportRemote = Remotes:FindFirstChild("Teleport")
	if teleportRemote then
		teleportRemote.OnServerInvoke = function(player, where)
			if typeof(where) ~= "string" then
				return false
			end
			local now = os.clock()
			if lastTeleport[player] and now - lastTeleport[player] < TELEPORT_COOLDOWN then
				return false
			end
			if S.Dig.IsDigging(player) then
				return false, "Finish your dig first"
			end
			local cf = Museum.TeleportTarget(player, where)
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if not cf or not hum or hum.Health <= 0 then
				return false
			end
			lastTeleport[player] = now
			char:PivotTo(cf + Vector3.new(0, 4, 0))
			return true
		end
	else
		warn("[MuseumService] Remote Teleport absent : relancer tools/BuildMap.luau")
	end

	Remotes.PlaceArtifact.OnServerInvoke = function(player, pedIndex, id)
		local data = S.Data.Get(player)
		if not data or typeof(pedIndex) ~= "number" then
			return false
		end
		pedIndex = math.floor(pedIndex)
		if pedIndex < 1 or pedIndex > data.pedestals then
			return false, "This pedestal is locked"
		end
		local key = tostring(pedIndex)
		if id == nil then
			local cur = data.displayed[key]
			if cur then
				data.displayed[key] = nil
				table.insert(data.inventory, cur)
			end
		else
			if typeof(id) ~= "string" then
				return false
			end
			local pos = table.find(data.inventory, id)
			if not pos then
				return false, "Item not found"
			end
			table.remove(data.inventory, pos)
			local cur = data.displayed[key]
			if cur then
				table.insert(data.inventory, cur)
			end
			data.displayed[key] = id
			if data.tutorial == 1 then
				data.tutorial = 2
			end
		end
		Museum.Refresh(player)
		S.Progression.MarkDirty(player)
		return true
	end

	-- Likes : petit bonus pour les deux joueurs, une fois par musée et par session
	for _, plot in plotsFolder:GetChildren() do
		local prompt = plot:FindFirstChild("LikePart") and plot.LikePart:FindFirstChild("LikePrompt")
		if prompt then
			prompt.Triggered:Connect(function(liker)
				local ownerId = plot:GetAttribute("OwnerUserId") or 0
				if ownerId == 0 then
					return
				end
				if ownerId == liker.UserId then
					S.Progression.Notify(liker, "This is your museum! Bring friends here to get likes ❤️")
					return
				end
				liked[liker] = liked[liker] or {}
				if liked[liker][ownerId] then
					S.Progression.Notify(liker, "You already liked this museum")
					return
				end
				liked[liker][ownerId] = true
				plot:SetAttribute("Likes", (plot:GetAttribute("Likes") or 0) + 1)
				local owner = game:GetService("Players"):GetPlayerByUserId(ownerId)
				for _, p in { liker, owner } do
					local d = p and S.Data.Get(p)
					if d then
						local bonus = math.max(25, S.Progression.IncomePerSecond(d) * 60)
						d.money += bonus
						S.Progression.MarkDirty(p)
						S.Progression.Notify(p, (p == liker and "❤️ Like sent! +$%s" or ("❤️ " .. liker.DisplayName .. " liked your museum! +$%s")):format(Config.Format(bonus)), "big")
					end
				end
				if owner then
					Museum.Refresh(owner)
				end
			end)
		end
	end
end

return Museum
