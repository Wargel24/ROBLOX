--[[
	Panels : arbre de recherche, carte des régions, musée (socles, ouvriers, prestige), box, infos socle.
]]
local TweenService = game:GetService("TweenService")

local Panels = {}
local current = nil -- { name, dim, content, render, keyFn, key, live }
local selectedNode = nil
local keyResearch -- définie plus bas

local function clear(frame)
	for _, c in frame:GetChildren() do
		if c:IsA("GuiObject") or c:IsA("UIGridLayout") or c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
end

function Panels.close()
	if current then
		current.dim:Destroy()
		current = nil
	end
end

local function makePanel(C, title, widthRatio, heightRatio)
	local UIKit = C.UIKit
	local vp = C.gui.AbsoluteSize
	local hr, wr = heightRatio or 0.8, widthRatio or 1.45
	local compact = UIKit.compact()
	if compact then
		hr, wr = math.min(0.94, hr * 1.15), wr * 1.15
	end
	local h = vp.Y * hr
	local w = math.min(vp.Y * wr, vp.X * (compact and 0.97 or 0.95))
	local dim = UIKit.new("TextButton", {
		Name = "PanelDim", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(10, 12, 40),
		BackgroundTransparency = 0.45, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = C.gui,
	})
	dim.Activated:Connect(Panels.close)
	local card, content, closeBtn = UIKit.panel({ Title = title, Size = UDim2.fromOffset(w, h), Position = UDim2.fromScale(0.5, 0.53), Parent = dim })
	card.Active = true -- un clic sur le panneau ne le ferme pas
	UIKit.popIn(card, 0.85)
	closeBtn.Activated:Connect(Panels.close)
	return dim, content, card
end

-- Petit texte (descriptions, stats) : foncé sur fond clair, taille plafonnée
local function smallLabel(C, props)
	props.Max = props.Max or 22
	return C.UIKit.text(props)
end

-- Texte normal des menus : foncé par défaut (les panneaux sont clairs)
local function label(C, props)
	-- Une icône seule (emoji, sans lettre ni chiffre) peut être grande ; un texte est plafonné
	local isIcon = not tostring(props.Text or ""):find("%w")
	props.Max = props.Max or (isIcon and 120 or 40)
	return C.UIKit.text(props)
end

-- ARBRE DE RECHERCHE -----------------------------------------------------------
local function renderResearch(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	local st = C.state
	clear(content)
	smallLabel(C, {
		Text = ("🔬 %d research point%s   ·   📜 %d permit%s"):format(st.research, st.research == 1 and "" or "s", st.permits, st.permits == 1 and "" or "s"),
		Size = UDim2.fromScale(1, 0.06), TextColor3 = colors.muted, Parent = content,
	})
	local cols = #Config.Branches
	for ci, branch in Config.Branches do
		local x = (ci - 1) / cols
		label(C, { Text = branch.name, TextColor3 = branch.color, Outline = true, Position = UDim2.fromScale(x + 0.01, 0.075), Size = UDim2.fromScale(1 / cols - 0.02, 0.06), Parent = content })
	end
	for _, node in Config.Nodes do
		local ci
		for i, b in Config.Branches do
			if b.id == node.branch then
				ci = i
			end
		end
		local branch = Config.Branches[ci]
		local owned = st.nodes[node.id]
		local available = C.nodeAvailable(st, node)
		local affordable = available and (st[node.currency] or 0) >= node.cost
		local bg = owned and branch.color or (available and Color3.new(1, 1, 1) or colors.panel)
		local b = UIKit.new("TextButton", {
			Text = "", AutoButtonColor = true, BackgroundColor3 = bg,
			Position = UDim2.fromScale((ci - 1) / cols + 0.01, 0.15 + (node.row - 1) * 0.105),
			Size = UDim2.fromScale(1 / cols - 0.02, 0.092), Parent = content,
		})
		UIKit.corner(b, 0.25)
		UIKit.stroke(b, selectedNode == node.id and UIKit.Theme.outline or branch.color, selectedNode == node.id and UIKit.px(4) or UIKit.px(available and 3 or 1.5)).Transparency = (owned or available) and 0 or 0.4
		local costTxt = owned and "✔" or (available and ((node.currency == "permits" and "📜" or "🔬") .. node.cost) or "🔒")
		label(C, { Text = node.emoji, Position = UDim2.fromScale(0.03, 0.1), Size = UDim2.fromScale(0.2, 0.8), Parent = b })
		smallLabel(C, {
			Text = node.name, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.25, 0.12), Size = UDim2.fromScale(0.5, 0.76),
			TextColor3 = owned and Color3.new(1, 1, 1) or ((available and colors.text) or colors.muted), Outline = owned, Parent = b,
		})
		label(C, { Text = costTxt, Position = UDim2.fromScale(0.76, 0.15), Size = UDim2.fromScale(0.22, 0.7), TextColor3 = affordable and colors.good or colors.text, Parent = b })
		if affordable and (st.tutorial == 2 and node.id == "shovel1") then
			UIKit.pulse(b, true)
		end
		b.Activated:Connect(function()
			selectedNode = node.id
			if current then
				current.key = keyResearch(C)
			end
			renderResearch(C, content)
		end)
	end

	-- Détails du nœud choisi
	local node = selectedNode and Config.NodesById[selectedNode]
	local details = UIKit.new("Frame", { BackgroundColor3 = colors.panel, Position = UDim2.fromScale(0, 0.8), Size = UDim2.fromScale(1, 0.19), Parent = content })
	UIKit.corner(details, 0.2)
	if not node then
		smallLabel(C, { Text = "Tap a skill to see what it does.", TextColor3 = colors.muted, Position = UDim2.fromScale(0.03, 0.25), Size = UDim2.fromScale(0.94, 0.5), Parent = details })
		return
	end
	label(C, { Text = node.emoji .. " " .. node.name, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.03, 0.08), Size = UDim2.fromScale(0.6, 0.42), Parent = details })
	smallLabel(C, { Text = node.desc, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = colors.muted, Position = UDim2.fromScale(0.03, 0.52), Size = UDim2.fromScale(0.62, 0.38), Parent = details })
	local owned = st.nodes[node.id]
	local available = C.nodeAvailable(st, node)
	local btnText, btnColor
	if owned then
		btnText, btnColor = "Unlocked ✔", colors.panel2
	elseif not available then
		btnText, btnColor = "🔒 Previous skill", colors.panel2
	else
		btnText = ("Buy  %s %d"):format(node.currency == "permits" and "📜" or "🔬", node.cost)
		btnColor = (st[node.currency] or 0) >= node.cost and colors.green or colors.panel2
	end
	local buy = UIKit.button({ Text = btnText, BackgroundColor3 = btnColor, Position = UDim2.fromScale(0.67, 0.15), Size = UDim2.fromScale(0.31, 0.7), Parent = details })
	if available and (st[node.currency] or 0) >= node.cost then
		UIKit.pulse(buy, true)
	end
	buy.Activated:Connect(function()
		if owned or not available then
			return
		end
		local ok, msg = C.Remotes.BuyNode:InvokeServer(node.id)
		if ok then
			UIKit.sound("reward", 1.1, 0.6)
			UIKit.floatText(C.gui, node.emoji .. " " .. node.name .. "!", colors.green)
		else
			C.toast(msg or "You can't do that", "error")
		end
	end)
end

-- CARTE DES RÉGIONS -------------------------------------------------------------
local function renderMap(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	local st = C.state
	clear(content)
	local n = #Config.Regions
	for i, r in Config.Regions do
		local owned = table.find(st.regions, i) ~= nil
		local isNext = not owned and table.find(st.regions, i - 1) ~= nil
		local isCurrent = st.currentRegion == i
		local f = UIKit.new("Frame", {
			BackgroundColor3 = owned and r.layerColors[1] or colors.panel,
			Position = UDim2.fromScale((i - 1) / n + 0.008, 0.02), Size = UDim2.fromScale(1 / n - 0.016, 0.96), Parent = content,
		})
		UIKit.corner(f, 0.08)
		UIKit.stroke(f, isCurrent and UIKit.Role.special or UIKit.Theme.outline, UIKit.px(isCurrent and 5 or 3))
		local emo = label(C, { Text = r.emoji, Position = UDim2.fromScale(0.1, 0.03), Size = UDim2.fromScale(0.8, 0.22), Parent = f })
		if not owned then
			emo.TextTransparency = 0.55
		end
		label(C, { Text = r.name, Outline = true, Max = 26, Position = UDim2.fromScale(0.05, 0.27), Size = UDim2.fromScale(0.9, 0.11), TextColor3 = owned and Color3.new(1, 1, 1) or Color3.fromRGB(215, 220, 235), Parent = f })
		smallLabel(C, { Text = r.theme .. " · " .. r.soil, Outline = true, Max = 18, Position = UDim2.fromScale(0.05, 0.39), Size = UDim2.fromScale(0.9, 0.07), TextColor3 = Color3.new(1, 1, 1), Parent = f })
		local have, total = 0, #Config.ArtifactsByRegion[i].all
		for _, id in Config.ArtifactsByRegion[i].all do
			if st.artifacts[id] then
				have += 1
			end
		end
		local done = st.collections[tostring(i)]
		smallLabel(C, {
			Text = (done and "🏆 " or "📖 ") .. ("Collection %d/%d"):format(have, total),
			Outline = true, Max = 18, Position = UDim2.fromScale(0.05, 0.48), Size = UDim2.fromScale(0.9, 0.07), TextColor3 = done and UIKit.Role.special or Color3.new(1, 1, 1), Parent = f,
		})
		-- Silhouettes des objets de la collection
		local icons = {}
		for _, id in Config.ArtifactsByRegion[i].all do
			table.insert(icons, st.artifacts[id] and Config.ArtifactsById[id].emoji or "❔")
		end
		label(C, { Text = table.concat(icons, ""), Position = UDim2.fromScale(0.05, 0.57), Size = UDim2.fromScale(0.9, 0.1), Parent = f })

		local text, color, action
		if isCurrent then
			text, color = "Digging here", colors.panel2
		elseif owned then
			text, color, action = "Go", colors.blue, "select"
		elseif isNext then
			text = "🔓 $" .. Config.Format(r.unlockCost)
			color = st.money >= r.unlockCost and colors.green or colors.panel2
			action = "unlock"
		else
			text, color = "🔒 $" .. Config.Format(r.unlockCost), colors.panel
		end
		local b = UIKit.button({ Text = text, BackgroundColor3 = color, Position = UDim2.fromScale(0.07, 0.75), Size = UDim2.fromScale(0.86, 0.18), Parent = f })
		if action == "unlock" and st.money >= r.unlockCost then
			UIKit.pulse(b, true)
		end
		b.Activated:Connect(function()
			if action == "select" then
				C.Remotes.SelectRegion:InvokeServer(i)
			elseif action == "unlock" then
				local ok, msg = C.Remotes.UnlockRegion:InvokeServer(i)
				if ok then
					UIKit.confetti(C.gui, 60, 3)
				else
					C.toast(msg or "You can't do that", "error")
				end
			end
		end)
	end
end

-- CÉRÉMONIE DE PRESTIGE ---------------------------------------------------------
local function ceremony(C, level)
	local UIKit = C.UIKit
	local colors = UIKit.Colors
	local overlay = UIKit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(16, 18, 60), BackgroundTransparency = 0.1, ZIndex = 40, Parent = C.gui })
	local title = UIKit.text({ Text = "✍️ CONTRACT SIGNED!", Outline = true, OutlinePx = 4, Max = 80, TextColor3 = colors.accent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.35), Size = UDim2.fromScale(0.8, 0.14), Parent = overlay })
	UIKit.popIn(title, 0.2)
	UIKit.sound("reward", 0.6, 0.8)
	UIKit.confetti(overlay, 120, 5)
	task.wait(1.6)
	local sub = UIKit.text({ Text = ("🏛️ Floor %d unlocked!"):format(level + 1), Outline = true, Max = 50, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromScale(0.7, 0.1), Parent = overlay })
	UIKit.popIn(sub, 0.2)
	UIKit.sound("reward", 0.9, 0.8)
	task.wait(1.4)
	local sub2 = UIKit.text({ Outline = true, Max = 40,
		Text = ("%sx money forever  ·  +1 📜 permit"):format(tostring(1 + level * C.Config.Prestige.incomeBonus)),
		TextColor3 = colors.green, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.65), Size = UDim2.fromScale(0.7, 0.07), Parent = overlay,
	})
	UIKit.popIn(sub2, 0.2)
	UIKit.sound("reward", 1.2, 0.8)
	UIKit.confetti(overlay, 80, 4)
	task.wait(3)
	TweenService:Create(overlay, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	for _, d in overlay:GetDescendants() do
		if d:IsA("TextLabel") then
			TweenService:Create(d, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		end
	end
	task.wait(0.6)
	overlay:Destroy()
end

local function openContract(C)
	Panels.close()
	local UIKit = C.UIKit
	local colors = UIKit.Light
	local dim, content = makePanel(C, "📜 The Buyout", 1.1, 0.78)
	current = { name = "contract", dim = dim, content = content, render = function() end }
	local lines = {
		{ "🧐 The Collector buys your whole museum.", colors.text },
		{ "❌ You lose: money, items, pedestals, regions, workers.", colors.bad },
		{ "✅ You keep: skill tree, permits, collections.", colors.good },
		{ "🎁 You get: one more floor, +50% money forever, +1 permit.", colors.accent },
	}
	for i, l in lines do
		smallLabel(C, { Text = l[1], TextColor3 = l[2], TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.02, (i - 1) * 0.15), Size = UDim2.fromScale(0.96, 0.12), Parent = content })
	end
	local sign = UIKit.button({ Text = "✍️ Sign the contract", BackgroundColor3 = colors.green, Position = UDim2.fromScale(0.15, 0.68), Size = UDim2.fromScale(0.7, 0.24), Parent = content })
	UIKit.pulse(sign, true)
	sign.Activated:Connect(function()
		local ok, levelOrMsg = C.Remotes.Prestige:InvokeServer()
		Panels.close()
		if ok then
			C.busy = true
			C.hud.Visible = false
			ceremony(C, levelOrMsg)
			C.busy = false
			C.hud.Visible = true
			C.refresh()
		else
			C.toast(levelOrMsg or "You can't do that", "error")
		end
	end)
end

-- MUSÉE (boutique) ----------------------------------------------------------------
local function renderShop(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	local st = C.state
	clear(content)
	local function row(y, emoji, title, sub, btnText, enabled, onClick, pulse)
		local f = UIKit.tile({ Position = UDim2.fromScale(0, y), Size = UDim2.fromScale(1, 0.2), Round = 0.2, Parent = content })
		label(C, { Text = emoji, Position = UDim2.fromScale(0.01, 0.12), Size = UDim2.fromScale(0.1, 0.76), Parent = f })
		label(C, { Text = title, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.12, 0.1), Size = UDim2.fromScale(0.52, 0.45), Parent = f })
		smallLabel(C, { Text = sub, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = colors.muted, Position = UDim2.fromScale(0.12, 0.56), Size = UDim2.fromScale(0.52, 0.34), Parent = f })
		local b = UIKit.button({ Text = btnText, BackgroundColor3 = enabled and colors.green or colors.panel2, Position = UDim2.fromScale(0.66, 0.15), Size = UDim2.fromScale(0.32, 0.7), Parent = f })
		if pulse then
			UIKit.pulse(b, true)
		end
		b.Activated:Connect(onClick)
	end

	-- Ligne de stats mise à jour en direct (sans redessiner le panneau)
	local stats = smallLabel(C, { Name = "Stats", Size = UDim2.fromScale(1, 0.07), TextColor3 = colors.muted, Parent = content })
	if current then
		current.live = function(s)
			stats.Text = ("💰 $%s   ·   +$%s/s   ·   %sx multiplier   ·   %d floor%s"):format(
				Config.Format(s.money), Config.Format(s.income), string.format("%.2f", s.multiplier), s.prestige + 1, s.prestige == 0 and "" or "s")
		end
		current.live(st)
	end

	-- Socles
	local maxP = Config.Museum.maxPedestals
	if st.pedestals < maxP then
		local cost = st.nextPedestalCost
		row(0.1, "🏛️", ("New pedestal (%d/%d)"):format(st.pedestals, maxP), "More pedestals = more money", "$" .. Config.Format(cost), st.money >= cost, function()
			local ok, msg = C.Remotes.BuyPedestal:InvokeServer()
			if ok then
				UIKit.sound("place", 1, 0.7)
			else
				C.toast(msg or "You can't do that", "error")
			end
		end, st.money >= cost)
	else
		row(0.1, "🏛️", ("Pedestals (%d/%d)"):format(maxP, maxP), "Your floor is full!", "✔", false, function() end)
	end

	-- Ouvriers
	if st.effects.workers then
		if st.workers < Config.Workers.max then
			local cost = st.nextWorkerCost
			row(0.33, "👷", ("Worker (%d/%d)"):format(st.workers, Config.Workers.max), "Digs with you on every dig", "$" .. Config.Format(cost), st.money >= cost, function()
				local ok, msg = C.Remotes.BuyWorker:InvokeServer()
				if ok then
					UIKit.sound("reward", 1, 0.6)
				else
					C.toast(msg or "You can't do that", "error")
				end
			end)
		else
			row(0.33, "👷", "Workers (3/3)", "Your team is full!", "✔", false, function() end)
		end
	else
		row(0.33, "👷", "Workers", "Unlock the red \"Workers\" skill (📜)", "🔒", false, function()
			Panels.open(C, "research")
		end)
	end

	-- Prestige
	row(0.56, "📜", "The Buyout (prestige)", st.canPrestige and "The Collector is waiting: new floor!" or "Unlock region 3 to sign",
		st.canPrestige and "See the contract" or "🔒", st.canPrestige, function()
			if st.canPrestige then
				openContract(C)
			else
				C.toast("Unlock Y2K Quarry on the map first 🗺️")
			end
		end, st.canPrestige)

	smallLabel(C, {
		Text = "💡 Tap visitors with a bubble for a 2x bonus!",
		Position = UDim2.fromScale(0, 0.82), Size = UDim2.fromScale(1, 0.08), TextColor3 = colors.muted, Parent = content,
	})
end

-- BOX --------------------------------------------------------------------------
local function renderBoxes(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	local st = C.state
	clear(content)
	local total = C.totalBoxes(st)
	for i, kind in Config.BoxOrder do
		local box = Config.Boxes[kind]
		local rar = Config.Rarity[box.rarity]
		local count = st.boxes[kind] or 0
		local f = UIKit.tile({ Position = UDim2.fromScale(0, (i - 1) * 0.17), Size = UDim2.fromScale(1, 0.15), Round = 0.2, Edge = count > 0 and rar.color or nil, EdgePx = count > 0 and 3.5 or 2, Parent = content })
		local icon = UIKit.new("Frame", { BackgroundColor3 = rar.color, Position = UDim2.fromScale(0.01, 0.1), Size = UDim2.fromScale(0.8, 0.8), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = f })
		UIKit.corner(icon, 0.2)
		UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(2.5), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = icon })
		label(C, { Text = "📦", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), Parent = icon })
		label(C, { Text = ("%s  ×%d"):format(box.name, count), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = count > 0 and colors.text or colors.muted, Position = UDim2.fromScale(0.12, 0.08), Size = UDim2.fromScale(0.5, 0.46), Parent = f })
		-- Taux affichés (garde-fou public jeune)
		local rates = {}
		local sum = 0
		for _, w in box.weights do
			sum += w
		end
		for _, r in Config.RarityOrder do
			local w = box.weights[r] or 0
			if w > 0 then
				table.insert(rates, ("%s %d%%"):format(Config.Rarity[r].name, math.floor(w / sum * 100 + 0.5)))
			end
		end
		smallLabel(C, { Text = table.concat(rates, " · "), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = colors.muted, Position = UDim2.fromScale(0.12, 0.56), Size = UDim2.fromScale(0.52, 0.36), Parent = f })
		local b = UIKit.button({ Text = "Open", BackgroundColor3 = count > 0 and colors.green or colors.panel2, Position = UDim2.fromScale(0.7, 0.15), Size = UDim2.fromScale(0.28, 0.7), Parent = f })
		b.Activated:Connect(function()
			if count > 0 then
				C.openBoxes(kind)
			end
		end)
	end
	smallLabel(C, {
		Text = ("🎯 Guaranteed Epic in %d boxes  ·  Boxes can only be earned by playing"):format(math.max(1, st.pityMax - st.pity)),
		Position = UDim2.fromScale(0, 0.69), Size = UDim2.fromScale(1, 0.07), TextColor3 = colors.muted, Parent = content,
	})
	local all = UIKit.button({ Text = ("📦 Open all (%d)"):format(total), BackgroundColor3 = total > 0 and colors.accent or colors.panel2, Position = UDim2.fromScale(0.25, 0.79), Size = UDim2.fromScale(0.5, 0.17), Parent = content })
	if total > 0 then
		UIKit.pulse(all, true)
	end
	all.Activated:Connect(function()
		if total > 0 then
			C.openBoxes(nil)
		end
	end)
end

-- INDEX (toutes les collections) -----------------------------------------------------
local function renderIndex(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	local st = C.state
	clear(content)
	local found, total = 0, #Config.Artifacts
	for _ in st.artifacts do
		found += 1
	end
	smallLabel(C, {
		Text = ("📖 %d / %d items found   ·   🏆 +%d%% money per complete collection"):format(found, total, math.floor(Config.CollectionBonus * 100 + 0.5)),
		Size = UDim2.fromScale(1, 0.06), TextColor3 = colors.muted, Parent = content,
	})
	local n = #Config.Regions
	local rowH = 0.92 / n
	for i, r in Config.Regions do
		local y = 0.08 + (i - 1) * rowH
		local done = st.collections[tostring(i)]
		local unlocked = table.find(st.regions, i) ~= nil
		local row = UIKit.tile({
			Color = done and Color3.fromRGB(255, 240, 170) or colors.panel, Edge = done and UIKit.Role.special or nil, EdgePx = done and 4 or 2,
			Position = UDim2.fromScale(0, y), Size = UDim2.fromScale(1, rowH - 0.015), Round = 0.2, Parent = content,
		})
		label(C, { Text = unlocked and r.emoji or "🔒", Position = UDim2.fromScale(0.01, 0.12), Size = UDim2.fromScale(0.07, 0.76), Parent = row })
		local have = 0
		for _, id in Config.ArtifactsByRegion[i].all do
			if st.artifacts[id] then
				have += 1
			end
		end
		label(C, { Text = r.name, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.09, 0.1), Size = UDim2.fromScale(0.22, 0.45), TextColor3 = unlocked and colors.text or colors.muted, Parent = row })
		smallLabel(C, {
			Text = (done and "🏆 Complete!" or ("%d / %d"):format(have, #Config.ArtifactsByRegion[i].all)),
			TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.09, 0.56), Size = UDim2.fromScale(0.22, 0.32),
			TextColor3 = done and colors.accent or colors.muted, Parent = row,
		})
		-- Une case par objet : couleur de rareté si trouvé, silhouette sinon
		for j, id in Config.ArtifactsByRegion[i].all do
			local def = Config.ArtifactsById[id]
			local rar = Config.Rarity[def.rarity]
			local owned = st.artifacts[id]
			local cell = UIKit.new("Frame", {
				BackgroundColor3 = owned and rar.color or Color3.new(1, 1, 1),
				Position = UDim2.fromScale(0.33 + (j - 1) * 0.134, 0.08), Size = UDim2.fromScale(0.124, 0.84), Parent = row,
			})
			UIKit.corner(cell, 0.2)
			UIKit.stroke(cell, owned and UIKit.Theme.outline or rar.color, UIKit.px(owned and 3 or 2.5))
			if not owned then
				-- Silhouette : un « ? » de la couleur de la rareté
				label(C, { Text = "?", TextColor3 = rar.color, Outline = true, Max = 34, Position = UDim2.fromScale(0.1, 0.1), Size = UDim2.fromScale(0.8, 0.8), Parent = cell })
			else
				label(C, { Text = def.emoji, Position = UDim2.fromScale(0.05, 0.04), Size = UDim2.fromScale(0.42, 0.9), Parent = cell })
				smallLabel(C, {
					Text = def.name, Outline = true, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
					Position = UDim2.fromScale(0.48, 0.06), Size = UDim2.fromScale(0.5, 0.56), Parent = cell,
				})
				smallLabel(C, { Text = ("Lv. %d"):format(owned.level), Outline = true, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.48, 0.62), Size = UDim2.fromScale(0.5, 0.32), Parent = cell })
			end
		end
	end
end

-- BOUTIQUE ------------------------------------------------------------------------
local function renderStore(C, content)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	clear(content)
	local items = Config.Store
	local w = 1 / #items
	for i, item in items do
		local card = UIKit.new("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale((i - 1) * w + 0.01, 0.02), Size = UDim2.fromScale(w - 0.02, 0.84), Parent = content,
		})
		UIKit.corner(card, 0.08)
		UIKit.gradient(card, Color3.fromRGB(255, 215, 40), Color3.fromRGB(255, 145, 0))
		UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(4), ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
		label(C, { Text = item.emoji, Position = UDim2.fromScale(0.2, 0.04), Size = UDim2.fromScale(0.6, 0.3), Parent = card })
		label(C, { Text = item.name, Outline = true, OutlinePx = 3, TextColor3 = Color3.new(1, 1, 1), Max = 34, Position = UDim2.fromScale(0.05, 0.36), Size = UDim2.fromScale(0.9, 0.12), Parent = card })
		smallLabel(C, { Text = item.desc, TextWrapped = true, Outline = true, TextColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale(0.07, 0.5), Size = UDim2.fromScale(0.86, 0.22), Parent = card })
		local live = (item.gamepassId or 0) > 0
		local b = UIKit.roleButton({ Role = live and "ok" or "off", Text = live and "View" or "Soon", Position = UDim2.fromScale(0.1, 0.77), Size = UDim2.fromScale(0.8, 0.17), Parent = card })
		b.Activated:Connect(function()
			if live then
				game:GetService("MarketplaceService"):PromptGamePassPurchase(C.player, item.gamepassId)
			end
		end)
	end
	smallLabel(C, {
		Text = "Boxes can only be earned by playing: nothing here gives boxes.",
		Position = UDim2.fromScale(0, 0.89), Size = UDim2.fromScale(1, 0.08), TextColor3 = colors.muted, Parent = content,
	})
end

local function keyIndex(C)
	local st = C.state
	local parts = {}
	for id, a in st.artifacts do
		table.insert(parts, id .. ":" .. a.level)
	end
	table.sort(parts)
	for k in st.collections do
		table.insert(parts, "c" .. k)
	end
	table.insert(parts, #st.regions)
	return table.concat(parts, ",")
end

-- Clés : on ne redessine un panneau que si ce qu'il affiche a vraiment changé
-- (sinon les boutons seraient recréés à chaque pièce gagnée)
function keyResearch(C)
	local st = C.state
	local parts = { st.research, st.permits, tostring(selectedNode) }
	for _, n in C.Config.Nodes do
		table.insert(parts, st.nodes[n.id] and "1" or "0")
	end
	return table.concat(parts, ",")
end

local function keyMap(C)
	local st = C.state
	local parts = { st.currentRegion, #st.regions }
	for _, r in C.Config.Regions do
		table.insert(parts, st.money >= r.unlockCost and "1" or "0")
	end
	for id in st.artifacts do
		table.insert(parts, id)
	end
	return table.concat(parts, ",")
end

local function keyShop(C)
	local st = C.state
	return table.concat({
		st.pedestals, st.workers, tostring(st.effects.workers), tostring(st.canPrestige),
		tostring(st.money >= st.nextPedestalCost), tostring(st.money >= st.nextWorkerCost),
	}, ",")
end

local function keyBoxes(C)
	local st = C.state
	return table.concat({ st.boxes.Basic or 0, st.boxes.Rare or 0, st.boxes.Epic or 0, st.boxes.Legendary or 0, st.pity, st.pityMax }, ",")
end

local RENDER = {
	research = { title = "🔬 Research", render = renderResearch, key = keyResearch, w = 1.55, h = 0.86 },
	map = { title = "🗺️ Island Map", render = renderMap, key = keyMap, w = 1.7, h = 0.8 },
	shop = { title = "🏛️ My Museum", render = renderShop, key = keyShop, w = 1.3, h = 0.8 },
	boxes = { title = "📦 My Boxes", render = renderBoxes, key = keyBoxes, w = 1.25, h = 0.82 },
	index = { title = "📖 Item Index", render = renderIndex, key = keyIndex, w = 1.75, h = 0.86 },
	store = { title = "⭐ Store", render = renderStore, w = 1.3, h = 0.75 },
}

function Panels.open(C, name)
	if not C.state or C.busy then
		return
	end
	Panels.close()
	local def = RENDER[name]
	if not def then
		return
	end
	if name == "research" and not selectedNode then
		local n = C.affordableNode(C.state)
		selectedNode = n and n.id or nil
	end
	local dim, content = makePanel(C, def.title, def.w, def.h)
	current = { name = name, dim = dim, content = content, render = def.render, keyFn = def.key }
	current.key = def.key and def.key(C)
	def.render(C, content)
end

function Panels.refresh(C)
	if not (current and current.content and current.content.Parent and C.state) then
		return
	end
	if current.live then
		current.live(C.state)
	end
	if current.keyFn then
		local key = current.keyFn(C)
		if key ~= current.key then
			current.key = key
			current.live = nil
			current.render(C, current.content)
		end
	end
end

-- Petit panneau quand on touche un socle occupé
function Panels.pedestalInfo(C, index, id)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Light
	local st = C.state
	local def = Config.ArtifactsById[id]
	local rar = Config.Rarity[def.rarity]
	local level = st.artifacts[id] and st.artifacts[id].level or 1
	Panels.close()
	local dim, content = makePanel(C, def.emoji .. " " .. def.name, 0.95, 0.55)
	current = { name = "pedestal", dim = dim, content = content, render = function() end }
	local value = def.value * (1 + (level - 1) * Config.Museum.levelBonus) * st.multiplier
	smallLabel(C, { Text = ("%s  ·  Level %d/%d"):format(rar.name, level, Config.MaxLevel), TextColor3 = rar.color, Size = UDim2.fromScale(1, 0.16), Parent = content })
	smallLabel(C, { Text = ("Earns $%s per visitor"):format(Config.Format(value)), Position = UDim2.fromScale(0, 0.2), Size = UDim2.fromScale(1, 0.14), Parent = content })
	smallLabel(C, { Text = "Duplicates from boxes level it up.", TextColor3 = colors.muted, Position = UDim2.fromScale(0, 0.37), Size = UDim2.fromScale(1, 0.12), Parent = content })
	local take = UIKit.button({ Text = "Take back", BackgroundColor3 = colors.panel2, Position = UDim2.fromScale(0.05, 0.62), Size = UDim2.fromScale(0.42, 0.3), Parent = content })
	take.Activated:Connect(function()
		C.Remotes.PlaceArtifact:InvokeServer(index, nil)
		Panels.close()
	end)
	local ok = UIKit.button({ Text = "OK", BackgroundColor3 = colors.accent, Position = UDim2.fromScale(0.53, 0.62), Size = UDim2.fromScale(0.42, 0.3), Parent = content })
	ok.Activated:Connect(Panels.close)
end

return Panels
