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
		Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(10, 10, 18),
		BackgroundTransparency = 0.2, ZIndex = z or 30, Parent = C.gui,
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

	UIKit.label({ Text = box.name, TextColor3 = boxRar.color, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.17), Size = UDim2.fromScale(0.7, 0.09), Parent = overlay })

	local winW = math.min(vp.X * 0.94, vp.Y * 1.5)
	local winH = vp.Y * 0.26
	local window = UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromOffset(winW, winH),
		BackgroundColor3 = colors.dark, ClipsDescendants = true, Parent = overlay,
	})
	UIKit.corner(window, 0.1)
	UIKit.stroke(window, boxRar.color, 4)

	local slot = winH * 0.82
	local gap = slot * 0.12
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
		local f = UIKit.new("Frame", {
			Position = UDim2.fromOffset((i - 1) * (slot + gap), (winH - slot) / 2), Size = UDim2.fromOffset(slot, slot),
			BackgroundColor3 = rar.color:Lerp(colors.dark, 0.55), Parent = strip,
		})
		UIKit.corner(f, 0.15)
		UIKit.stroke(f, rar.color, 3)
		UIKit.label({ Text = def.emoji, Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.1), Parent = f })
		if i == winIndex then
			winSlot = f
		end
	end

	UIKit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0, 4, 1, 0),
		BackgroundColor3 = colors.accent, BorderSizePixel = 0, ZIndex = 5, Parent = window,
	})
	UIKit.label({ Text = "▼", TextColor3 = colors.accent, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.05, 0.05), SizeConstraint = Enum.SizeConstraint.RelativeYY, Parent = overlay })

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
	overlay.Activated:Connect(function()
		-- toucher l'écran accélère la fin
		if tween.PlaybackState == Enum.PlaybackState.Playing and os.clock() - t0 > 0.4 then
			tween:Cancel()
			strip.Position = UDim2.fromOffset(targetX, 0)
		end
	end)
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
		BackgroundColor3 = colors.bg, Parent = overlay,
	})
	UIKit.corner(card, 0.07)
	UIKit.stroke(card, rar.color, 5)
	UIKit.popIn(card, 0.4)

	local title
	if res.isNew then
		title = "NOUVEL OBJET !"
	elseif res.sold then
		title = "DÉJÀ AU MAX : VENDU !"
	elseif res.maxed then
		title = "NIVEAU MAX !"
	else
		title = "DOUBLON : NIVEAU +1"
	end
	UIKit.label({ Text = title, TextColor3 = colors.accent, Position = UDim2.fromScale(0.05, 0.03), Size = UDim2.fromScale(0.9, 0.09), Parent = card })

	local emoji = UIKit.label({ Text = def.emoji, Position = UDim2.fromScale(0.15, 0.13), Size = UDim2.fromScale(0.7, 0.32), Parent = card })
	UIKit.popIn(emoji, 0.2)
	TweenService:Create(emoji, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 6 }):Play()

	UIKit.label({ Text = def.name, Position = UDim2.fromScale(0.05, 0.46), Size = UDim2.fromScale(0.9, 0.08), Parent = card })
	UIKit.label({ Text = rar.name, TextColor3 = rar.color, Position = UDim2.fromScale(0.05, 0.54), Size = UDim2.fromScale(0.9, 0.06), Parent = card })

	-- Barre de niveau
	local barF = UIKit.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(0.1, 0.62), Size = UDim2.fromScale(0.8, 0.055), Parent = card })
	UIKit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0.02, 0), Parent = barF })
	for i = 1, Config.MaxLevel do
		local seg = UIKit.new("Frame", {
			Size = UDim2.new(1 / Config.MaxLevel, -4, 1, 0), BorderSizePixel = 0,
			BackgroundColor3 = i <= res.level and rar.color or colors.panel, LayoutOrder = i, Parent = barF,
		})
		UIKit.corner(seg, 0.4)
		if i == res.level then
			UIKit.popIn(seg, 0.2)
		end
	end
	UIKit.label({ Text = ("Niveau %d / %d"):format(res.level, Config.MaxLevel), TextColor3 = colors.muted, Position = UDim2.fromScale(0.05, 0.68), Size = UDim2.fromScale(0.9, 0.05), Font = Enum.Font.GothamBold, Parent = card })

	local extras = {}
	if res.research then
		table.insert(extras, "+1 🔬 point de recherche")
	end
	if res.permit then
		table.insert(extras, "+1 📜 permis")
	end
	if res.sold then
		table.insert(extras, "+" .. Config.Format(res.sold) .. " $")
	end
	if res.pity then
		table.insert(extras, "🎯 Épique garantie (pity) !")
	end
	UIKit.label({ Text = table.concat(extras, "   ·   "), TextColor3 = Color3.fromRGB(150, 255, 150), Position = UDim2.fromScale(0.05, 0.74), Size = UDim2.fromScale(0.9, 0.06), Parent = card })

	local choice
	if sequence and (res.remaining or 0) > 0 then
		local nextBtn = UIKit.button({ Text = ("Suivante (%d) ▶"):format(res.remaining), BackgroundColor3 = colors.green, Position = UDim2.fromScale(0.06, 0.84), Size = UDim2.fromScale(0.56, 0.12), Parent = card })
		UIKit.pulse(nextBtn, true)
		nextBtn.Activated:Connect(function()
			choice = "next"
		end)
		local closeBtn = UIKit.button({ Text = "Fermer", BackgroundColor3 = colors.panel2, Position = UDim2.fromScale(0.66, 0.84), Size = UDim2.fromScale(0.28, 0.12), Parent = card })
		closeBtn.Activated:Connect(function()
			choice = "close"
		end)
	else
		local okBtn = UIKit.button({ Text = "Super !", BackgroundColor3 = colors.accent, Position = UDim2.fromScale(0.25, 0.84), Size = UDim2.fromScale(0.5, 0.12), Parent = card })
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

-- Ouvre les box une par une (kind = nil : toutes)
function BoxUI.openSequence(C, kind)
	while true do
		local res = C.Remotes.OpenBox:InvokeServer(kind)
		if not res then
			break
		end
		BoxUI.roulette(C, res)
		local choice = BoxUI.showCard(C, res, true)
		if choice ~= "next" then
			break
		end
	end
end

return BoxUI
