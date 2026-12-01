--[[
	BoxUI : roulette animée (le résultat est déjà tiré par le serveur), flash de rareté, carte d'objet.
]]
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BoxUI = {}

local function pickWeighted(weights)
	local total = 0
	for _, w in weights do
		total += w
	end
	local r = math.random() * total
	local last
	for k, w in weights do
		if w > 0 then
			last = k
			r -= w
			if r <= 0 then
				return k
			end
		end
	end
	return last
end

local function overlayFrame(C, z)
	return C.UIKit.new("TextButton", {
		Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(14, 16, 52),
		BackgroundTransparency = 0.25, ZIndex = z or 30, Parent = C.gui,
	})
end

function BoxUI.flash(C, parent, color)
	local f = C.UIKit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BackgroundTransparency = 0.15, ZIndex = 70, Parent = parent })
	TweenService:Create(f, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	game:GetService("Debris"):AddItem(f, 0.7)
end

-- Roulette de 2 à 3 secondes, son qui monte, arrêt sur le résultat du serveur
function BoxUI.roulette(C, res)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Colors
	local box = Config.Boxes[res.box]
	local boxRar = Config.Rarity[box.rarity]
	local vp = C.gui.AbsoluteSize
	local overlay = overlayFrame(C, 30)

	UIKit.text({ Text = box.name .. " · World " .. tostring(res.region or 1), Outline = true, OutlinePx = 4, Max = 60, TextColor3 = boxRar.color, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.15), Size = UDim2.fromScale(0.7, 0.1), Parent = overlay })

	local winW = math.min(vp.X * 0.96, vp.Y * 1.9)
	local winH = vp.Y * (UIKit.compact() and 0.36 or 0.3)
	local window = UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromOffset(winW, winH),
		BackgroundColor3 = Color3.fromRGB(35, 40, 60), ClipsDescendants = true, Parent = overlay,
	})
	UIKit.corner(window, 0.1)
	UIKit.stroke(window, UIKit.Theme.outline, UIKit.px(5))

	local slot = winH * 0.8 -- largeur d'une carte (un peu plus haute que large)
	local slotH = winH * 0.86
	local gap = slot * 0.08
	local count = 34
	local winIndex = 29
	local strip = UIKit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(count * (slot + gap), winH), Parent = window })

	local pool = Config.ArtifactsByRegion[res.region] or Config.ArtifactsByRegion[1]
	local winSlot
	for i = 1, count do
		local id
		if i == winIndex then
			id = res.id
		else
			local r = pickWeighted(box.weights) or "Common"
			local list = pool[r]
			if #list == 0 then
				list = pool.all
			end
			id = list[math.random(1, #list)]
		end
		local def = Config.ArtifactsById[id]
		local rar = Config.Rarity[def.rarity]
		-- Revenu par seconde affiché en phase 5 (argent par objet) ; d'ici là : la rareté
		local f = UIKit.itemCard({
			Color = rar.color, Title = def.name, Image = UIKit.icon(def.id), Icon = def.emoji, Subtitle = rar.name,
			Position = UDim2.fromOffset((i - 1) * (slot + gap), (winH - slotH) / 2), Size = UDim2.fromOffset(slot, slotH), Parent = strip,
		})
		if i == winIndex then
			winSlot = f
		end
	end

	local needle = UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromOffset(UIKit.px(7), winH * 1.12),
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 5, Parent = overlay,
	})
	UIKit.corner(needle, 1)
	UIKit.new("UIStroke", { Color = UIKit.Theme.outline, Thickness = UIKit.px(2.5), Parent = needle })
	local skipBtn = UIKit.button({
		Text = "Skip", BackgroundColor3 = UIKit.Role.go, Max = 44, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.48, winH * 0.62), Size = UDim2.fromOffset(math.max(140, winH * 0.75), math.max(48, winH * 0.3)), ZIndex = 6, Parent = overlay,
	})

	local step = slot + gap
	local targetX = -((winIndex - 1) * step + slot / 2) + winW / 2 + (math.random() - 0.5) * slot * 0.6
	local duration = 2.6 + Config.Rarity[res.rarity].rank * 0.15
	UIKit.sound("open", 1, 0.6)
	local tween = TweenService:Create(strip, TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(targetX, 0) })
	tween:Play()
	local lastIdx = -1
	local t0 = os.clock()
	local conn = RunService.RenderStepped:Connect(function()
		local x = strip.Position.X.Offset
		local idx = math.floor((-x + winW / 2) / step)
		if idx ~= lastIdx then
			lastIdx = idx
			local progress = math.clamp((os.clock() - t0) / duration, 0, 1)
			UIKit.sound("tick", 1 + progress * 0.8, 0.35)
		end
	end)
	local function skip()
		-- « Skip » ou toucher l'écran : on saute à la fin (le résultat est déjà décidé par le serveur)
		if tween.PlaybackState == Enum.PlaybackState.Playing and os.clock() - t0 > 0.4 then
			tween:Cancel()
			strip.Position = UDim2.fromOffset(targetX, 0)
		end
	end
	overlay.Activated:Connect(skip)
	skipBtn.Activated:Connect(skip)
	while os.clock() - t0 < duration and strip.Position.X.Offset ~= targetX do
		task.wait()
	end
	conn:Disconnect()

	local rar = Config.Rarity[res.rarity]
	BoxUI.flash(C, overlay, rar.color)
	if winSlot then
		UIKit.jump(winSlot)
	end
	UIKit.sound("reward", 0.7 + rar.rank * 0.2, 0.4 + rar.rank * 0.15)
	task.wait(0.6)
	overlay:Destroy()
end

-- Carte « Nouvel objet ! » ; renvoie "next" ou "close"
function BoxUI.showCard(C, res, sequence)
	local UIKit, Config = C.UIKit, C.Config
	local colors = UIKit.Colors
	local def = Config.ArtifactsById[res.id]
	local rar = Config.Rarity[def.rarity]
	local vp = C.gui.AbsoluteSize
	local overlay = overlayFrame(C, 32)
	BoxUI.flash(C, overlay, rar.color)

	local h = vp.Y * 0.84
	local card = UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(math.min(h * 0.72, vp.X * 0.9), h),
		BackgroundColor3 = UIKit.Theme.body, Parent = overlay,
	})
	UIKit.corner(card, 0.07)
	UIKit.stroke(card, rar.color, UIKit.px(7))
	UIKit.popIn(card, 0.4)

	local title
	if res.isNew then
		title = "NEW ITEM!"
	elseif res.back then
		title = "IT'S BACK!"
	elseif res.sold then
		title = "ALREADY MAXED: SOLD!"
	elseif res.maxed then
		title = "MAX LEVEL!"
	elseif res.levelUp then
		title = ("LEVEL UP! LEVEL %d"):format(res.level)
	else
		title = ("DUPLICATE! %d / %d"):format(res.copies or 0, res.need or 0)
	end
	UIKit.text({ Text = title, Outline = true, OutlinePx = 3.5, Max = 44, TextColor3 = UIKit.Role.special, Position = UDim2.fromScale(0.05, 0.03), Size = UDim2.fromScale(0.9, 0.09), Parent = card })

	local emoji = UIKit.image({ Image = UIKit.icon(def.id), Position = UDim2.fromScale(0.12, 0.1), Size = UDim2.fromScale(0.76, 0.36), Parent = card })
	UIKit.popIn(emoji, 0.2)
	TweenService:Create(emoji, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 6 }):Play()

	UIKit.text({ Text = def.name, Max = 40, Position = UDim2.fromScale(0.05, 0.46), Size = UDim2.fromScale(0.9, 0.08), Parent = card })
	UIKit.text({ Text = rar.name, Outline = true, Max = 30, TextColor3 = rar.color, Position = UDim2.fromScale(0.05, 0.54), Size = UDim2.fromScale(0.9, 0.06), Parent = card })

	-- Barre de niveau
	local barF = UIKit.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(0.1, 0.62), Size = UDim2.fromScale(0.8, 0.055), Parent = card })
	UIKit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0.02, 0), Parent = barF })
	for i = 1, Config.MaxLevel do
		local seg = UIKit.new("Frame", {
			Size = UDim2.new(1 / Config.MaxLevel, -4, 1, 0), BorderSizePixel = 0,
			BackgroundColor3 = i <= res.level and rar.color or UIKit.Light.panel, LayoutOrder = i, Parent = barF,
		})
		UIKit.corner(seg, 0.4)
		if i == res.level then
			UIKit.popIn(seg, 0.2)
		end
	end
	-- Niveaux par doubles : combien il en manque pour le niveau suivant
	local levelText = ("Level %d / %d"):format(res.level, Config.MaxLevel)
	local need = Config.LevelCopies[res.level]
	if need then
		levelText ..= ("   ·   %d / %d duplicates to Level %d"):format(res.copies or 0, need, res.level + 1)
	end
	UIKit.text({ Text = levelText, Max = 24, TextColor3 = UIKit.Light.muted, Position = UDim2.fromScale(0.05, 0.68), Size = UDim2.fromScale(0.9, 0.05), Parent = card })

	local extras = {}
	if res.research then
		table.insert(extras, ("+%d 🔬 research point%s"):format(res.research, res.research == 1 and "" or "s"))
	end
	if res.permit then
		table.insert(extras, "+1 📜 permit")
	end
	if res.sold then
		table.insert(extras, "+$" .. Config.Format(res.sold))
	end
	if res.pity then
		table.insert(extras, "🎯 Guaranteed Epic (pity)!")
	end
	UIKit.text({ Text = table.concat(extras, "   ·   "), Max = 24, TextColor3 = UIKit.Light.good, Position = UDim2.fromScale(0.05, 0.74), Size = UDim2.fromScale(0.9, 0.06), Parent = card })

	local choice
	if sequence and (res.remaining or 0) > 0 then
		local nextBtn = UIKit.button({ Text = ("Next (%d) ▶"):format(res.remaining), BackgroundColor3 = colors.green, Position = UDim2.fromScale(0.06, 0.84), Size = UDim2.fromScale(0.5, 0.12), Parent = card })
		UIKit.pulse(nextBtn, true)
		nextBtn.Activated:Connect(function()
			choice = "next"
		end)
		local closeBtn = UIKit.button({ Text = "Close", BackgroundColor3 = UIKit.Role.off, Position = UDim2.fromScale(0.64, 0.84), Size = UDim2.fromScale(0.3, 0.12), Parent = card })
		closeBtn.Activated:Connect(function()
			choice = "close"
		end)
	else
		local okBtn = UIKit.button({ Text = "Awesome!", BackgroundColor3 = UIKit.Role.ok, Max = 40, Position = UDim2.fromScale(0.25, 0.84), Size = UDim2.fromScale(0.5, 0.12), Parent = card })
		okBtn.Activated:Connect(function()
			choice = "close"
		end)
	end
	while not choice do
		task.wait()
	end
	overlay:Destroy()
	return choice
end


return BoxUI
