--[[
	UIKit : petites briques d'interface + « juice » (sons, particules, secousses, pulsations).
]]
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local UIKit = {}

UIKit.Colors = {
	bg = Color3.fromRGB(32, 34, 52),
	panel = Color3.fromRGB(48, 52, 78),
	panel2 = Color3.fromRGB(62, 67, 98),
	accent = Color3.fromRGB(255, 170, 40),
	green = Color3.fromRGB(70, 200, 110),
	red = Color3.fromRGB(235, 70, 70),
	blue = Color3.fromRGB(60, 150, 255),
	text = Color3.new(1, 1, 1),
	muted = Color3.fromRGB(165, 170, 200),
	dark = Color3.fromRGB(18, 18, 28),
}

-- Couleurs vives du HUD (style « cartoon » : remplissage en dégradé + contour sombre)
UIKit.Vivid = {
	gold = Color3.fromRGB(255, 196, 30),
	orange = Color3.fromRGB(255, 132, 30),
	green = Color3.fromRGB(80, 220, 70),
	blue = Color3.fromRGB(40, 150, 255),
	purple = Color3.fromRGB(165, 90, 255),
	pink = Color3.fromRGB(255, 80, 160),
	teal = Color3.fromRGB(30, 205, 195),
	red = Color3.fromRGB(255, 70, 70),
	navy = Color3.fromRGB(28, 34, 78),
	outline = Color3.fromRGB(16, 18, 40),
}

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

-- Gros bouton coloré : dégradé, contour sombre, reflet, icône + texte
function UIKit.chunky(props)
	local color = props.Color or UIKit.Vivid.orange
	local b = UIKit.new("TextButton", {
		Name = props.Name, Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1),
		Size = props.Size, Position = props.Position, AnchorPoint = props.AnchorPoint,
		SizeConstraint = props.SizeConstraint or Enum.SizeConstraint.RelativeXY,
		LayoutOrder = props.LayoutOrder or 0, Parent = props.Parent,
	})
	UIKit.corner(b, props.Round or 0.28)
	UIKit.gradient(b, color:Lerp(Color3.new(1, 1, 1), 0.25), color:Lerp(Color3.new(0, 0, 0), 0.18))
	local stroke = UIKit.new("UIStroke", {
		Color = UIKit.Vivid.outline, Thickness = UIKit.px(props.StrokePx or 3.5),
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b,
	})
	-- Reflet en haut
	local shine = UIKit.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.72, BorderSizePixel = 0,
		Position = UDim2.fromScale(0.08, 0.07), Size = UDim2.fromScale(0.84, 0.3), Parent = b,
	})
	UIKit.corner(shine, 0.5)
	b.MouseButton1Down:Connect(function()
		UIKit.getScale(b).Scale = 0.92
	end)
	local function release()
		UIKit.getScale(b).Scale = 1
	end
	b.MouseButton1Up:Connect(release)
	b.MouseLeave:Connect(release)
	b.Activated:Connect(function()
		UIKit.sound("ui", 1.1, 0.35)
	end)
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

-- Pièce d'or dessinée (pas d'emoji : rendu identique partout)
function UIKit.coin(props)
	local c = UIKit.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1), Size = props.Size, Position = props.Position, AnchorPoint = props.AnchorPoint,
		SizeConstraint = Enum.SizeConstraint.RelativeYY, ZIndex = props.ZIndex or 1, Parent = props.Parent,
	})
	UIKit.corner(c, 0.5)
	UIKit.gradient(c, Color3.fromRGB(255, 230, 90), Color3.fromRGB(240, 150, 10))
	UIKit.new("UIStroke", { Color = Color3.fromRGB(150, 80, 0), Thickness = UIKit.px(3), Parent = c })
	local inner = UIKit.new("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62), ZIndex = c.ZIndex, Parent = c,
	})
	UIKit.corner(inner, 0.5)
	UIKit.new("UIStroke", { Color = Color3.fromRGB(200, 120, 0), Thickness = UIKit.px(2.5), Parent = inner })
	UIKit.label({ Text = "★", TextColor3 = Color3.fromRGB(255, 245, 190), Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.1, 0.08), ZIndex = c.ZIndex, Parent = inner })
	return c
end

local SOUNDS = {
	dig = "rbxasset://sounds/clickfast.wav",
	reward = "rbxasset://sounds/electronicpingshort.wav",
	ui = "rbxasset://sounds/button.wav",
	open = "rbxasset://sounds/swoosh.wav",
	place = "rbxasset://sounds/snap.wav",
	tick = "rbxasset://sounds/clickfast.wav",
}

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

function UIKit.label(props)
	local p = {
		BackgroundTransparency = 1, TextColor3 = UIKit.Colors.text, Font = Enum.Font.FredokaOne,
		TextScaled = true, Text = "",
	}
	for k, v in props do
		p[k] = v
	end
	local l = UIKit.new("TextLabel", p)
	return l
end

function UIKit.button(props)
	local p = {
		BackgroundColor3 = UIKit.Colors.accent, TextColor3 = UIKit.Colors.text, Font = Enum.Font.FredokaOne,
		TextScaled = true, AutoButtonColor = true, Text = "",
	}
	for k, v in props do
		p[k] = v
	end
	local b = UIKit.new("TextButton", p)
	UIKit.corner(b, 0.25)
	UIKit.stroke(b, Color3.fromRGB(20, 20, 30), 2)
	UIKit.new("UIPadding", {
		PaddingTop = UDim.new(0.14, 0), PaddingBottom = UDim.new(0.14, 0),
		PaddingLeft = UDim.new(0.06, 0), PaddingRight = UDim.new(0.06, 0), Parent = b,
	})
	b.Activated:Connect(function()
		UIKit.sound("ui", 1.1, 0.35)
	end)
	return b
end

function UIKit.sound(name, pitch, volume)
	local id = SOUNDS[name]
	if not id then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.5
	s.PlaybackSpeed = pitch or 1
	s.Parent = SoundService
	s:Play()
	Debris:AddItem(s, 3)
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
