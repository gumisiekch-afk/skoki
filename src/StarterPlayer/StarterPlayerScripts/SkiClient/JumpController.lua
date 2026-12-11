--[[
	JumpController (ModuleScript)  –  StarterPlayerScripts > SkiClient > JumpController
	Przebieg skoku po stronie gracza: belka startowa -> rozbieg -> wybicie -> lot
	-> lądowanie -> wybieg (albo upadek). Symulacja w stałych krokach 1/120 s,
	postać i narty ustawiane co klatkę, kamera telewizyjna, sterowanie PC/pad/telefon.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("SkiShared")
local Config = require(Shared:WaitForChild("Config"))
local HillProfile = require(Shared:WaitForChild("HillProfile"))
local Physics = require(Shared:WaitForChild("Physics"))
local Commentator = require(script.Parent:WaitForChild("Commentator"))
local Replay = require(script.Parent:WaitForChild("Replay"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Poses = require(script.Parent:WaitForChild("Poses"))
local Skala = require(script.Parent:WaitForChild("Skala"))
local SkiState = ReplicatedStorage:WaitForChild("SkiState")

local player = Players.LocalPlayer
local P = Config.Physics
local S = Config.SCALE
local STEP = P.DT

local JC = {}
local UI, remotes
local J = nil -- aktywny skok

-- tryby kamery: zza pleców (domyślny), 1. osoba, telewizyjna
local CAMERA_MODES = { "behind", "first", "tv" }
local CAMERA_NAMES = { behind = "Zza pleców", first = "Pierwsza osoba", tv = "Telewizyjna" }
JC.CameraMode = "behind"
JC.CameraNames = CAMERA_NAMES

---------------------------------------------------------------------
-- STEROWANIE
---------------------------------------------------------------------
local controls
local function getControls()
	if controls then return controls end
	local ok, pm = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 5))
	end)
	if ok and pm then
		controls = pm:GetControls()
	end
	return controls
end

local function moveVector()
	local c = getControls()
	if c then
		local ok, v = pcall(function()
			return c:GetMoveVector()
		end)
		if ok and v and v.Magnitude > 0.01 then
			return v
		end
	end
	-- zapas: klawiatura bezpośrednio
	local x, z = 0, 0
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then x -= 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then x += 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then z -= 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then z += 1 end
	return Vector3.new(x, 0, z)
end

---------------------------------------------------------------------
-- POMOCNICZE
---------------------------------------------------------------------
local function hipOffset(hum, hrp)
	if hum.RigType == Enum.HumanoidRigType.R6 then
		return 3
	end
	return hum.HipHeight + hrp.Size.Y / 2
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function skiCF(base, side, vAng, len)
	len = len or 7.5
	local tail = base * CFrame.new(side * 0.45, 0.06, len / 2 - 0.6)
	return tail * CFrame.Angles(0, -side * vAng, 0) * CFrame.new(0, 0, -len / 2)
end

local function setCharacterHidden(jr, hidden)
	-- w trybie 1. osoby chowamy własną postać (oprócz nart), żeby nie zasłaniała widoku
	if jr.hiddenState == hidden then return end
	jr.hiddenState = hidden
	local gear = jr.hrp.Parent and jr.hrp.Parent:FindFirstChild("SkiGear")
	for _, d in ipairs(jr.hrp.Parent:GetDescendants()) do
		if (d:IsA("BasePart") or d:IsA("Decal")) and not (gear and d:IsDescendantOf(gear) and d.Name:sub(1, 5) == "Narta") then
			d.LocalTransparencyModifier = hidden and 1 or 0
		end
	end
end

local function takeoffRating(q)
	if q >= 0.9 then
		return "IDEALNE WYBICIE!", Color3.fromRGB(90, 230, 120)
	elseif q >= 0.65 then
		return "Dobre wybicie", Color3.fromRGB(160, 230, 120)
	elseif q >= 0.35 then
		return "Słabe wybicie", Color3.fromRGB(255, 200, 60)
	end
	return "Nieudane wybicie", Color3.fromRGB(255, 100, 100)
end


---------------------------------------------------------------------
-- SYGNALIZATOR STARTOWY (czerwone = czekaj, żółte = zły wiatr, zielone = start)
---------------------------------------------------------------------
local GREEN_TIME = 10
local LAMPS = {
	red = { "Czerwone", Color3.fromRGB(255, 45, 45) },
	yellow = { "Zolte", Color3.fromRGB(255, 195, 40) },
	green = { "Zielone", Color3.fromRGB(50, 255, 100) },
}

local function findHillFolder(hillId)
	local root = workspace:FindFirstChild("SkiWorld")
	return root and root:FindFirstChild("Skocznia_" .. hillId, true)
end

local function makeSignalGui()
	local sg = Instance.new("ScreenGui")
	sg.Name = "Sygnalizacja"
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 8
	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(1, 0)
	box.Position = UDim2.new(1, -16, 0, 64)
	box.Size = UDim2.fromOffset(262, 64)
	box.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
	box.BackgroundTransparency = 0.12
	box.Parent = sg
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 14)
	bc.Parent = box
	local bs = Instance.new("UIStroke")
	bs.Color = Color3.fromRGB(70, 80, 100)
	bs.Thickness = 1.5
	bs.Parent = box
	local lamps = {}
	for i, key in ipairs({ "red", "yellow", "green" }) do
		local c = Instance.new("Frame")
		c.Size = UDim2.fromOffset(40, 40)
		c.Position = UDim2.fromOffset(12 + (i - 1) * 48, 12)
		c.BackgroundColor3 = LAMPS[key][2]:Lerp(Color3.new(0, 0, 0), 0.78)
		c.Parent = box
		local cc = Instance.new("UICorner")
		cc.CornerRadius = UDim.new(1, 0)
		cc.Parent = c
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(30, 30, 36)
		st.Thickness = 2
		st.Parent = c
		lamps[key] = c
	end
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(160, 6)
	label.Size = UDim2.fromOffset(92, 32)
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 22
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = "STOP"
	label.Parent = box
	local barBg = Instance.new("Frame")
	barBg.Position = UDim2.fromOffset(162, 42)
	barBg.Size = UDim2.fromOffset(88, 10)
	barBg.BackgroundColor3 = Color3.fromRGB(40, 44, 56)
	barBg.BorderSizePixel = 0
	barBg.Parent = box
	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(0, 1)
	bar.BackgroundColor3 = LAMPS.green[2]
	bar.BorderSizePixel = 0
	bar.Parent = barBg
	for _, f in ipairs({ barBg, bar }) do
		local k = Instance.new("UICorner")
		k.CornerRadius = UDim.new(1, 0)
		k.Parent = f
	end
	sg.Parent = player:WaitForChild("PlayerGui")
	return { gui = sg, lamps = lamps, label = label, bar = bar }
end

local function setSignal(jr, state)
	if jr.signalState == state then return end
	jr.signalState = state
	if jr.signal3D then
		for key, l in pairs(LAMPS) do
			local part = jr.signal3D:FindFirstChild(l[1], true)
			if part then
				local on = key == state
				part.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
				part.Color = on and l[2] or l[2]:Lerp(Color3.new(0, 0, 0), 0.75)
				local light = part:FindFirstChildOfClass("PointLight")
				if light then
					light.Enabled = on
					light.Color = l[2]
				end
			end
		end
	end
	if jr.signalGui then
		for key, frame in pairs(jr.signalGui.lamps) do
			local on = key == state
			frame.BackgroundColor3 = on and LAMPS[key][2] or LAMPS[key][2]:Lerp(Color3.new(0, 0, 0), 0.78)
		end
	end
end

---------------------------------------------------------------------
-- CUTSCENKA PO LĄDOWANIU
---------------------------------------------------------------------
local function emitterPart(pos)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(pos)
	p.Parent = workspace.CurrentCamera
	return p
end

local function rainbow()
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 60, 60)),
		ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 50)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(70, 230, 110)),
		ColorSequenceKeypoint.new(0.75, Color3.fromRGB(70, 150, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(230, 90, 255)),
	})
end

-- fajerwerk: wybuch kolorowych iskier na niebie
local function firework(pos, color)
	local p = emitterPart(pos)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Speed = NumberRange.new(28, 42)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Lifetime = NumberRange.new(1.0, 1.8)
	e.Acceleration = Vector3.new(0, -14, 0)
	e.Drag = 1.6
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Color = color and ColorSequence.new(color, Color3.new(1, 1, 1)) or rainbow()
	e.Parent = p
	local flash = Instance.new("PointLight")
	flash.Range = 60
	flash.Brightness = 6
	flash.Color = color or Color3.fromRGB(255, 220, 160)
	flash.Parent = p
	e:Emit(140)
	task.delay(0.25, function() flash.Enabled = false end)
	Debris:AddItem(p, 2.5)
end

-- konfetti spadające na skoczka
local function confetti(pos, amount)
	local p = emitterPart(pos)
	p.Size = Vector3.new(8 * S, 1, 8 * S)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Shape = Enum.ParticleEmitterShape.Box
	e.Speed = NumberRange.new(2, 7)
	e.SpreadAngle = Vector2.new(60, 60)
	e.Lifetime = NumberRange.new(2.5, 4)
	e.Acceleration = Vector3.new(0, -6, 0)
	e.Drag = 1.2
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-260, 260)
	e.Size = NumberSequence.new(0.32)
	e.LightEmission = 0.35
	e.Color = rainbow()
	e.Parent = p
	e:Emit(amount or 180)
	Debris:AddItem(p, 5)
end

-- raca kibiców (czerwony dym i iskry)
local function flare(pos)
	local p = emitterPart(pos)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Rate = 14
	smoke.Speed = NumberRange.new(2, 4)
	smoke.SpreadAngle = Vector2.new(15, 15)
	smoke.Lifetime = NumberRange.new(3, 5)
	smoke.Acceleration = Vector3.new(0, 2.5, 0)
	smoke.Drag = 0.6
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-20, 20)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 10) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	smoke.Color = ColorSequence.new(Color3.fromRGB(255, 70, 60), Color3.fromRGB(200, 120, 120))
	smoke.Parent = p
	local sparks = Instance.new("ParticleEmitter")
	sparks.Rate = 40
	sparks.Speed = NumberRange.new(4, 8)
	sparks.SpreadAngle = Vector2.new(25, 25)
	sparks.Lifetime = NumberRange.new(0.3, 0.6)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 200, 120), Color3.fromRGB(255, 80, 40))
	sparks.Parent = p
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 70, 50)
	light.Range = 24
	light.Brightness = 3
	light.Parent = p
	return p
end

local function makeCutGui(jr)
	local sg = Instance.new("ScreenGui")
	sg.Name = "Cutscenka"
	sg.IgnoreGuiInset = true
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 15
	local function bar(bottom)
		local f = Instance.new("Frame")
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BorderSizePixel = 0
		f.Size = UDim2.new(1, 0, 0, 0)
		f.AnchorPoint = Vector2.new(0, bottom and 1 or 0)
		f.Position = UDim2.new(0, 0, bottom and 1 or 0, 0)
		f.ZIndex = 10
		f.Parent = sg
		TweenService:Create(f, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Size = UDim2.new(1, 0, 0.11, 0) }):Play()
		return f
	end
	bar(false)
	local bottom = bar(true)
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.Size = UDim2.fromScale(1, 1)
	hint.Font = Enum.Font.GothamMedium
	hint.TextSize = 15
	hint.TextColor3 = Color3.fromRGB(170, 175, 190)
	hint.Text = "SPACJA – pomiń"
	hint.ZIndex = 11
	hint.Parent = bottom
	-- belka z wynikiem w stylu telewizyjnym
	local lt = Instance.new("Frame")
	lt.AnchorPoint = Vector2.new(0, 1)
	lt.Position = UDim2.new(0, -560, 0.86, -10)
	lt.Size = UDim2.fromOffset(540, 108)
	lt.BackgroundColor3 = Color3.fromRGB(14, 20, 34)
	lt.BackgroundTransparency = 0.08
	lt.BorderSizePixel = 0
	lt.ZIndex = 12
	lt.Parent = sg
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.fromRGB(28, 40, 70), Color3.fromRGB(12, 16, 28))
	grad.Parent = lt
	local stripe = Instance.new("Frame")
	stripe.Size = UDim2.new(0, 8, 1, 0)
	stripe.BackgroundColor3 = Color3.fromRGB(220, 35, 45)
	stripe.BorderSizePixel = 0
	stripe.ZIndex = 13
	stripe.Parent = lt
	local function txt(x, y, w, h, size, font, color, align)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromOffset(x, y)
		l.Size = UDim2.fromOffset(w, h)
		l.Font = font
		l.TextSize = size
		l.TextColor3 = color
		l.TextXAlignment = align or Enum.TextXAlignment.Left
		l.ZIndex = 13
		l.Parent = lt
		return l
	end
	local name = txt(24, 8, 320, 32, 26, Enum.Font.GothamBlack, Color3.new(1, 1, 1))
	name.Text = string.upper(player.DisplayName)
	local dist = txt(330, 6, 196, 60, 48, Enum.Font.GothamBlack, Color3.fromRGB(255, 210, 60), Enum.TextXAlignment.Right)
	local info = txt(24, 44, 320, 24, 17, Enum.Font.GothamMedium, Color3.fromRGB(180, 195, 225))
	local pts = txt(24, 72, 500, 28, 20, Enum.Font.GothamBold, Color3.fromRGB(110, 235, 140))
	pts.Text = "Sędziowie oceniają skok..."
	local badge = Instance.new("TextLabel")
	badge.AnchorPoint = Vector2.new(0, 1)
	badge.Position = UDim2.new(0, 0, 0, -8)
	badge.Size = UDim2.fromOffset(260, 34)
	badge.BackgroundColor3 = Color3.fromRGB(255, 196, 40)
	badge.Font = Enum.Font.GothamBlack
	badge.TextSize = 19
	badge.TextColor3 = Color3.fromRGB(30, 24, 8)
	badge.Text = "🏆 NOWY REKORD ŻYCIOWY"
	badge.Visible = false
	badge.ZIndex = 13
	badge.Parent = lt
	local bcor = Instance.new("UICorner")
	bcor.CornerRadius = UDim.new(0, 8)
	bcor.Parent = badge
	sg.Parent = player:WaitForChild("PlayerGui")
	return { gui = sg, lt = lt, dist = dist, info = info, pts = pts, badge = badge }
end

local LANDING_NAMES = { telemark = "TELEMARK", two = "Lądowanie na dwie nogi", hand = "Podpórka" }

local function startCutscene(jr)
	local K = jr.profile.Hill.K
	local d = jr.distance or 0
	local mood
	if jr.landing == "hand" then
		mood = "meh"
	elseif d >= K or (jr.landing == "telemark" and d >= K * 0.95) then
		mood = "great"
	elseif d >= K * 0.8 then
		mood = "good"
	else
		mood = "meh"
	end
	local cut = { t0 = os.clock(), shot = 1, shotT0 = os.clock(), snap = true, mood = mood, effects = {} }
	jr.cut = cut
	cut.ui = makeCutGui(jr)
	cut.ui.dist.Text = string.format("%.1f m", math.floor(d * 2) / 2)
	local venue = jr.profile.Hill.Name or ""
	cut.ui.info.Text = string.format("%s  •  %s", LANDING_NAMES[jr.landing] or "", venue)
	local folder = findHillFolder(jr.hillId)
	cut.telebim = folder and folder:FindFirstChild("Telebim")
	UI.JumpHud.Show(false)
	if jr.signalGui then jr.signalGui.gui.Enabled = false end
end

local function cutNextShot(cut)
	cut.shot += 1
	cut.shotT0 = os.clock()
	cut.snap = true
end

local function cutEffectsAtStop(jr, feet)
	local cut = jr.cut
	if cut.effectsDone then return end
	cut.effectsDone = true
	-- belka z wynikiem wjeżdża z lewej
	TweenService:Create(cut.ui.lt, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0.04, 0, 0.86, -10) }):Play()
	if cut.mood == "great" then
		confetti(feet + Vector3.new(0, 9 * S, 0), 220)
		local yEnd = jr.profile.LY[jr.profile.LN]
		for _, side in ipairs({ -1, 1 }) do
			local fp = jr.profile:ToWorld(jr.profile.EndX - 50, yEnd, side * (Config.LANDING_WIDTH / 2 + 9)) + Vector3.new(0, 4 * S, 0)
			table.insert(cut.effects, flare(fp))
		end
		local colors = { Color3.fromRGB(255, 80, 80), Color3.fromRGB(255, 210, 70), Color3.fromRGB(90, 170, 255), nil }
		for i = 1, 5 do
			task.delay(0.2 + i * 0.45, function()
				if jr.cut ~= cut then return end
				local off = Vector3.new(math.random(-12, 12) * S, math.random(16, 24) * S, math.random(-14, 14) * S)
				firework(feet + off, colors[(i % 4) + 1])
			end)
		end
	elseif cut.mood == "good" then
		confetti(feet + Vector3.new(0, 9 * S, 0), 90)
	end
end

-- kamera cutscenki: zwraca CFrame i pole widzenia
local function cutCamera(jr, feet, fwd, up)
	local cut = jr.cut
	local st = os.clock() - cut.shotT0
	local right = fwd:Cross(up).Unit
	local face = jr.faceDir or fwd
	local faceFlat = Vector3.new(face.X, 0, face.Z)
	faceFlat = faceFlat.Magnitude > 0.05 and faceFlat.Unit or Vector3.xAxis
	local head = feet + Vector3.new(0, 1.45 * S, 0)
	if cut.shot == 1 then
		-- 1: niska kamera przy śniegu przed skoczkiem, skoczek nadjeżdża i hamuje
		if jr.stopped or st > 7 then
			cutNextShot(cut)
			cutEffectsAtStop(jr, feet)
			return cutCamera(jr, feet, fwd, up)
		end
		local dd = lerp(13, 7, math.clamp(st / 5, 0, 1)) * S
		local pos = feet + Vector3.new(fwd.X, 0, 0).Unit * dd + right * 5.5 * S + Vector3.new(0, 0.7 * S, 0)
		return CFrame.lookAt(pos, feet + Vector3.new(0, 1.0 * S, 0)), 55
	elseif cut.shot == 2 then
		-- 2: zbliżenie, kamera powoli okrąża skoczka (radość albo zawód)
		if st > 3.4 then
			cutNextShot(cut)
			return cutCamera(jr, feet, fwd, up)
		end
		local a = lerp(-0.7, 0.45, st / 3.4)
		local sideV = Vector3.yAxis:Cross(faceFlat).Unit
		local dirV = faceFlat * math.cos(a) + sideV * math.sin(a)
		local pos = head + dirV * 6 * S + Vector3.new(0, -0.35 * S, 0)
		return CFrame.lookAt(pos, head - Vector3.new(0, 0.25 * S, 0)), 42
	elseif cut.shot == 3 then
		-- 3: telebim z wynikiem (albo szeroki plan mety)
		if st > 2.8 then
			cutNextShot(cut)
			return cutCamera(jr, feet, fwd, up)
		end
		local tb = cut.telebim
		if tb and tb.Parent then
			local back = tb.CFrame.LookVector
			local pos = tb.Position + back * lerp(30, 23, st / 2.8) * S - Vector3.new(0, 2 * S, 0)
			return CFrame.lookAt(pos, tb.Position), 50
		end
		local pos = feet + Vector3.new(-22 * S, (10 + st * 2) * S, 16 * S)
		return CFrame.lookAt(pos, feet), 55
	else
		-- 4: dźwig – kamera unosi się nad metą, w tle trybuny i fajerwerki
		if st > 2.4 then
			cut.finished = true
		end
		local pos = feet + right * 13 * S - Vector3.new(fwd.X, 0, 0).Unit * 7 * S + Vector3.new(0, (3 + st * 2.2) * S, 0)
		return CFrame.lookAt(pos, feet + Vector3.new(fwd.X, 0, 0).Unit * 10 * S + Vector3.new(0, 3 * S, 0)), 60
	end
end

local function cleanupCutscene(jr)
	local cut = jr.cut
	if not cut then return end
	if cut.ui and cut.ui.gui then cut.ui.gui:Destroy() end
	for _, e in ipairs(cut.effects) do
		if e.Parent then e:Destroy() end
	end
	cut.effects = {}
end


---------------------------------------------------------------------
-- SAMOUCZEK I PODPOWIEDZI TRYBU ŁATWEGO (duże ikony, mało tekstu)
---------------------------------------------------------------------
local function touchOnly()
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function makeTutorialGui()
	local sg = Instance.new("ScreenGui")
	sg.Name = "Samouczek"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 12
	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.36)
	box.Size = UDim2.fromOffset(560, 210)
	box.BackgroundColor3 = Color3.fromRGB(12, 16, 28)
	box.BackgroundTransparency = 0.25
	box.Visible = false
	box.Parent = sg
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 22)
	c.Parent = box
	local st = Instance.new("UIStroke")
	st.Thickness = 3
	st.Color = Color3.fromRGB(255, 210, 60)
	st.Parent = box
	local icon = Instance.new("TextLabel")
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.new(1, 0, 0, 84)
	icon.Position = UDim2.fromOffset(0, 8)
	icon.Font = Enum.Font.GothamBlack
	icon.TextSize = 72
	icon.TextColor3 = Color3.new(1, 1, 1)
	icon.Parent = box
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, -24, 0, 52)
	title.Position = UDim2.fromOffset(12, 94)
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 40
	title.TextScaled = false
	title.TextColor3 = Color3.fromRGB(255, 220, 70)
	title.Parent = box
	local ts = Instance.new("UIStroke")
	ts.Thickness = 2
	ts.Color = Color3.fromRGB(40, 30, 0)
	ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	ts.Parent = title
	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Size = UDim2.new(1, -24, 0, 52)
	sub.Position = UDim2.fromOffset(12, 148)
	sub.Font = Enum.Font.GothamBold
	sub.TextSize = 22
	sub.TextWrapped = true
	sub.TextColor3 = Color3.fromRGB(220, 228, 245)
	sub.Parent = box
	local scale = Instance.new("UIScale")
	scale.Parent = box
	sg.Parent = player:WaitForChild("PlayerGui")
	return { gui = sg, box = box, icon = icon, title = title, sub = sub, stroke = st, scale = scale, key = nil }
end

local function tutShow(jr, key, icon, title, sub, color)
	local t = jr.tut
	if not t then return end
	if not t.box.Visible then
		UI.JumpHud.MuteMessages(true)
	end
	t.box.Visible = true
	if t.key ~= key then
		t.key = key
		t.icon.Text = icon
		t.title.Text = title
		t.sub.Text = sub or ""
		t.title.TextColor3 = color or Color3.fromRGB(255, 220, 70)
		t.stroke.Color = color or Color3.fromRGB(255, 210, 60)
	end
	-- delikatne pulsowanie, żeby przyciągało wzrok
	t.scale.Scale = 1 + 0.05 * math.sin(os.clock() * 8)
end

local function tutHide(jr)
	local t = jr.tut
	if t then
		if t.box.Visible then
			UI.JumpHud.MuteMessages(false)
		end
		t.box.Visible = false
		t.key = nil
	end
end

-- wywoływane co klatkę: decyduje, co pokazać i czy zwolnić czas
local function updateTutorial(jr, ph)
	jr.timeScale = 1
	if not jr.tut then return end
	if jr.cut then
		tutHide(jr)
		return
	end
	local btn = touchOnly() and "przycisk SKOK" or "SPACJA"
	local profile = jr.profile
	if jr.tutorial then
		if ph == "gate" then
			if jr.sig and jr.sig.state == "green" then
				tutShow(jr, "go", "🟢", "ZIELONE – RUSZAJ!", "Naciśnij " .. btn, Color3.fromRGB(90, 240, 120))
			else
				tutShow(jr, "wait", "🔴", "CZEKAJ NA ZIELONE", "Zaraz zapali się zielone światło")
			end
		elseif ph == "inrun" then
			local tte = (profile.InrunLength - jr.s) / math.max(jr.v, 1)
			-- dobre wybicie (jakość >= 0.6) mieści się w ostatnich goodT sekundach przed progiem
			local goodT = P.IDEAL_PRESS + jr.stats.PressWindow * 0.4
			if jr.pressTime then
				tutShow(jr, "pressed", "👍", "SUPER!", "Teraz lecisz...", Color3.fromRGB(90, 240, 120))
			elseif tte < goodT then
				-- mocno zwolnione tempo w oknie dobrego wybicia
				jr.timeScale = 0.2
				tutShow(jr, "press", "👆", "NACIŚNIJ TERAZ!", btn .. " = wybicie z progu", Color3.fromRGB(255, 90, 70))
			elseif tte < 0.9 then
				jr.timeScale = 0.35
				tutShow(jr, "hold", "✋", "JESZCZE NIE...", "Czekaj na napis TERAZ!")
			elseif tte < 2.5 then
				tutShow(jr, "ready", "⛷", "PRZYGOTUJ SIĘ", "Na progu naciśniesz " .. btn)
			else
				tutShow(jr, "speed", "💨", "NABIERASZ PRĘDKOŚCI", "Za chwilę próg!")
			end
		elseif ph == "flight" then
			if jr.crashed then
				tutHide(jr)
			elseif not jr.prepT and (jr.tti or 99) < 0.8 and jr.t > 0.4 then
				jr.timeScale = 0.35
				tutShow(jr, "tele", "🦵", "TELEMARK – NACIŚNIJ!", btn .. " tuż nad śniegiem = najlepsze noty", Color3.fromRGB(255, 90, 70))
			elseif jr.prepT then
				tutShow(jr, "teleok", "✨", "PIĘKNIE!", "Lądujesz telemarkiem", Color3.fromRGB(90, 240, 120))
			elseif jr.t < 1.3 then
				tutShow(jr, "lean", "⬆⬇", "POCHYLENIE",
					touchOnly() and "Gałka w górę / w dół – trzymaj zielony pasek" or "W / S – trzymaj zielony pasek")
			else
				tutShow(jr, "bal", "⬅➡", "RÓWNOWAGA",
					touchOnly() and "Gałka w bok – wskazówka na środek" or "A / D – wskazówka na środek")
			end
		else
			tutHide(jr)
		end
	elseif jr.easy then
		-- tryb Łatwy: tylko wyraźne podpowiedzi wybicia i telemarku (bez zwalniania czasu)
		if ph == "inrun" and not jr.pressTime then
			local tte = (profile.InrunLength - jr.s) / math.max(jr.v, 1)
			if tte < P.IDEAL_PRESS + jr.stats.PressWindow * 0.55 then
				tutShow(jr, "press", "👆", "TERAZ!", btn .. " = wybicie", Color3.fromRGB(255, 90, 70))
			else
				tutHide(jr)
			end
		elseif ph == "flight" and not jr.prepT and not jr.crashed and jr.t > 0.4 and (jr.tti or 99) < 0.8 then
			tutShow(jr, "tele", "🦵", "TELEMARK!", btn .. " tuż nad śniegiem", Color3.fromRGB(255, 90, 70))
		else
			tutHide(jr)
		end
	end
end

---------------------------------------------------------------------
-- DUCH REKORDU (najlepszy skok w tej sesji na danej skoczni, tylko lokalnie)
---------------------------------------------------------------------
local ghosts = {} -- [klucz skoczni] = { frames, dist }

local function ghostKey(jr)
	if jr.hillId == "ARENA" then
		return "ARENA_" .. tostring(SkiState:GetAttribute("ArenaVenue"))
	end
	return jr.hillId
end

---------------------------------------------------------------------
-- ZAKOŃCZENIE / PRZERWANIE
---------------------------------------------------------------------
-- duży przycisk SKOK na dotyk (prawy dolny róg, pod kciukiem) – zamiast małego przycisku ContextAction
local touchSkok
local function destroyTouchSkok()
	if touchSkok then
		touchSkok:Destroy()
		touchSkok = nil
	end
end

local function restoreCharacter(jr, teleport)
	if jr.conn then jr.conn:Disconnect() end
	if jr.diedConn then jr.diedConn:Disconnect() end
	ContextActionService:UnbindAction("SkiAction")
	ContextActionService:UnbindAction("SkiCamera")
	destroyTouchSkok()
	if jr.poseConn then jr.poseConn:Disconnect() end
	if jr.motors then Poses.Reset(jr.motors) end
	if jr.resumeAnim then jr.resumeAnim() end
	if jr.spray then jr.spray:Destroy() end
	if jr.sndWind then jr.sndWind:Destroy() end
	Sfx.DuckMusic(false)
	UI.JumpHud.LiveDistance(nil)
	cleanupCutscene(jr)
	if jr.ghost then
		jr.ghost.Destroy()
		jr.ghost = nil
	end
	if jr.titleBB and jr.titleBB.Parent then
		jr.titleBB.Enabled = true
	end
	setSignal(jr, "off")
	if jr.signalGui then jr.signalGui.gui:Destroy() end
	if jr.tut then
		jr.tut.gui:Destroy()
		jr.tut = nil
		UI.JumpHud.MuteMessages(false)
	end
	task.spawn(function()
		pcall(function()
			remotes.JumpEnded:FireServer()
		end)
	end)
	if jr.hrp.Parent then
		setCharacterHidden(jr, false)
	end
	if jr.hrp.Anchored then
		jr.hrp.Anchored = false
	end
	for weld, c0 in pairs(jr.weldC0) do
		if weld.Parent then weld.C0 = c0 end
	end
	for part, group in pairs(jr.groups) do
		if part.Parent then part.CollisionGroup = group end
	end
	local hum, hrp = jr.hum, jr.hrp
	if hum.Parent and hum.Health > 0 then
		hum.PlatformStand = false
		hum.AutoRotate = true
		if teleport and hrp.Parent then
			local pos = Vector3.new(16, Config.GROUND_Y + 4, jr.profile.OriginZ)
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			hrp.CFrame = CFrame.lookAt(pos, pos + Vector3.new(1, 0, 0))
		end
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	cam.CameraSubject = hum
	cam.FieldOfView = 70
	UI.JumpHud.Show(false)
	UI.SetMenusVisible(true)
end

local function finish(jr)
	if J ~= jr then return end
	J = nil
	if jr.conn then jr.conn:Disconnect() end
	ContextActionService:UnbindAction("SkiAction")
	ContextActionService:UnbindAction("SkiCamera")
	destroyTouchSkok()
	-- filmowa powtórka (postać stoi w miejscu w czasie odtwarzania)
	cleanupCutscene(jr)
	if jr.signalGui then jr.signalGui.gui.Enabled = false end
	UI.JumpHud.Show(false)
	if jr.hrp.Parent and jr.hum.Health > 0 then
		jr.hrp.AssemblyLinearVelocity = Vector3.zero
		jr.hrp.Anchored = true
		setCharacterHidden(jr, false)
		Commentator.Say("replay", nil, 3)
		local ok, err = pcall(Replay.Play, jr.recorder, {
			char = jr.hrp.Parent, profile = jr.profile, ui = UI, landX = jr.landX,
		})
		if not ok then
			warn("[Powtórka] " .. tostring(err))
		end
	end
	restoreCharacter(jr, true)
	-- czekamy na wynik z serwera (maks. 10 s)
	local t0 = os.clock()
	while not jr.resultArrived and os.clock() - t0 < 10 do
		task.wait(0.1)
	end
	local r = jr.result
	local res = r and r.ok and r.result or nil
	-- duch: zapamiętaj najlepszy ustany skok z tej sesji na tej skoczni
	-- (bez samouczka: tam jest zwolnione tempo, a duch jedzie według zwykłego zegara)
	if res and jr.landing ~= "fall" and jr.recorder and not jr.tutorial then
		local key = ghostKey(jr)
		if not ghosts[key] or res.Distance > ghosts[key].dist then
			ghosts[key] = { frames = jr.recorder.frames, dist = res.Distance }
		end
	end
	if res then
		if res.NewRecord then
			Commentator.Say("record", nil, 4)
		else
			Commentator.Say("result", { points = string.format("%.1f", res.Total) }, 4)
		end
	end
	UI.ShowResult(res, { edgeSpeed = jr.edgeSpeed }, function()
		JC.Start(jr.hillId) -- "skacz ponownie" = trening (skok konkursowy tylko z okna turnieju)
	end)
end

local function abort(jr)
	if J ~= jr then return end
	J = nil
	restoreCharacter(jr, false)
	task.spawn(function()
		pcall(function()
			remotes.CancelJump:InvokeServer()
		end)
	end)
end

local function sendResult(jr)
	jr.sentResult = true
	local payload = {
		jumpId = jr.jumpId,
		distance = jr.distance,
		landing = jr.landing,
		takeoffQ = jr.q or 0,
		balAvg = jr.balTime > 0 and (jr.balSum / jr.balTime) or 0,
		balMax = jr.balMax,
	}
	task.spawn(function()
		local ok, r = pcall(function()
			return remotes.FinishJump:InvokeServer(payload)
		end)
		jr.result = ok and r or nil
		jr.resultArrived = true
	end)
end

---------------------------------------------------------------------
-- AKCJA (SPACJA / A / przycisk SKOK)
---------------------------------------------------------------------
local function handlePress()
	local jr = J
	if not jr then return end
	if jr.cut and not jr.cut.finished then
		-- pominięcie cutscenki (dopiero po 2 s, żeby spóźniony telemark jej nie przerwał)
		if os.clock() - jr.cut.t0 > 2 then
			jr.cut.finished = true
		end
		return
	end
	if jr.phase == "outrun" then
		return
	end
	if jr.phase == "gate" then
		if jr.sig and jr.sig.state ~= "green" then
			UI.JumpHud.Message(jr.sig.state == "yellow" and "🟡 Czekaj – sędziowie czekają na lepszy wiatr" or "🔴 Czekaj na zielone światło!",
				Color3.fromRGB(255, 120, 100), 1.6)
			return
		end
		jr.phase = "inrun"
		Sfx.Play("Start")
		UI.JumpHud.Message("", nil)
		Commentator.Say("inrun", nil, 2.5)
	elseif jr.phase == "inrun" then
		local tte = (jr.profile.InrunLength - jr.s) / math.max(jr.v, 1)
		if tte < 1.0 and not jr.pressTime then
			jr.pressTime = tte
		end
	elseif jr.phase == "flight" then
		if not jr.resolved and jr.t <= P.LATE_WINDOW then
			-- spóźnione wybicie już w powietrzu
			local q = Physics.TakeoffQuality(-jr.t, jr.stats.PressWindow) * 0.8
			local _, _, nx, ny = Physics.TakeoffDirs(jr.profile)
			jr.vx += P.VP1 * q * nx * jr.stats.PushMul
			jr.vy += P.VP1 * q * ny * jr.stats.PushMul
			Commentator.Say("takeoffBad")
			jr.q = q
			jr.resolved = true
			jr.bal = (math.random() < 0.5 and -1 or 1) * (1 - q) * 0.3
			local txt, col = takeoffRating(q)
			UI.JumpHud.Message(txt .. " (spóźnione)", col, 1.5)
		elseif jr.resolved and jr.t > 0.3 and not jr.prepT and not jr.crashed then
			jr.prepT = jr.t
		end
	end
end

-- tworzony przy starcie skoku (obsługa: handlePress)
local function makeTouchSkok()
	destroyTouchSkok()
	if not UserInputService.TouchEnabled then return end
	local sg = Instance.new("ScreenGui")
	sg.Name = "PrzyciskSkok"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 15
	local size = math.floor(150 * math.clamp(Skala.Compute(), 0.85, 1.15))
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 1)
	b.Position = UDim2.new(1, -28, 1, -28)
	b.Size = UDim2.fromOffset(size, size)
	b.BackgroundColor3 = Color3.fromRGB(225, 45, 60)
	b.BackgroundTransparency = 0.1
	b.AutoButtonColor = true
	b.Font = Enum.Font.GothamBlack
	b.Text = "SKOK"
	b.TextSize = math.floor(size * 0.24)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Parent = sg
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = b
	local st = Instance.new("UIStroke")
	st.Thickness = 4
	st.Color = Color3.new(1, 1, 1)
	st.Transparency = 0.3
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = b
	-- reakcja już przy dotknięciu (nie przy puszczeniu) – ważne przy wybiciu
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			if J then handlePress() end
		end
	end)
	sg.Parent = player:WaitForChild("PlayerGui")
	touchSkok = sg
end

local function onAction(_, inputState)
	if not J then
		return Enum.ContextActionResult.Pass
	end
	if inputState == Enum.UserInputState.Begin then
		handlePress()
	end
	return Enum.ContextActionResult.Sink
end

---------------------------------------------------------------------
-- KROK SYMULACJI
---------------------------------------------------------------------
local function startFall(jr)
	jr.phase = "fallen"
	jr.phaseT = 0
	if jr.motors then
		jr.curPose = nil
		Poses.Reset(jr.motors)
	end
	for part, group in pairs(jr.groups) do
		if part.Parent then part.CollisionGroup = "Gracze" end
	end
	for weld, c0 in pairs(jr.weldC0) do
		if weld.Parent then weld.C0 = c0 end
	end
	local hrp = jr.hrp
	hrp.AssemblyLinearVelocity = Vector3.new(jr.vx * S, jr.vy * S * 0.3, 0)
	hrp.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), math.random(-3, 3), -8)
	UI.JumpHud.Message("UPADEK! 😵", Color3.fromRGB(255, 90, 90), 2.5)
end

local function land(jr, hy, th)
	local vpar, vperp = Physics.ImpactVelocities(jr.vx, jr.vy, th)
	local _, _, arc = jr.profile:LandingAt(jr.x)
	jr.distance = arc
	jr.y = hy
	local landing
	local lb = jr.stats.LandBonus or 0
	jr.landX = jr.x
	if jr.crashed or vperp > P.CRASH_VPERP + lb then
		landing = "fall"
	elseif vperp > P.HAND_VPERP + lb or math.abs(jr.bal) > 0.8 then
		landing = "hand"
	elseif jr.prepT and (jr.t - jr.prepT) >= 0.12 and (jr.t - jr.prepT) <= 1.0 + lb * 0.6 and vperp <= P.TELEMARK_VPERP + lb then
		landing = "telemark"
	else
		landing = "two"
	end
	jr.landing = landing
	sendResult(jr)
	local d = math.floor(arc * 2) / 2
	Commentator.Say(landing, { dist = string.format("%.1f", d) }, 4)
	jr.shake = math.clamp(vperp / 5, 0.3, 1.5)
	jr.impact = vperp
	jr.camDip = math.clamp(vperp / 6, 0.25, 1.1) * 0.9 * S
	local power = math.clamp(vperp / 5, 0.4, 1.6)
	if jr.spray then
		local e = jr.spray:FindFirstChild("Pryszcz")
		if e then e:Emit(math.floor((landing == "fall" and 170 or 100) * power)) end
		local cloud = jr.spray:FindFirstChild("Pyl")
		if cloud then cloud:Emit(math.floor((landing == "fall" and 40 or 22) * power)) end
	end
	Sfx.Play("Landing", math.clamp(0.45 + vperp * 0.12, 0.45, 1.25), landing == "fall" and 0.7 or 0.9)
	remotes.JumpFx:FireServer("trail", false)
	if landing ~= "fall" then
		remotes.JumpFx:FireServer("land")
	end
	-- kibice: im dalej za punktem K, tym głośniej
	if landing ~= "fall" then
		local rel = (jr.distance or 0) / jr.profile.Hill.K
		Sfx.Play("Crowd", math.clamp((rel - 0.7) / 0.4, 0.25, 1.2))
	end
	UI.JumpHud.LiveDistance(nil)
	if landing == "fall" then
		startFall(jr)
	else
		jr.phase = "outrun"
		jr.phaseT = 0
		jr.vs = vpar
		local names = { telemark = "TELEMARK!", two = "Lądowanie na dwie nogi", hand = "Podpórka!" }
		local col = landing == "telemark" and Color3.fromRGB(90, 230, 120) or Color3.fromRGB(255, 200, 60)
		UI.JumpHud.Message(string.format("%.1f m  •  %s", d, names[landing]), col, 3)
	end
end

local function step(jr, dt)
	local profile = jr.profile
	local stats = jr.stats
	jr.phaseT += dt

	if jr.phase == "gate" then
		local sig = jr.sig
		sig.t += dt
		if sig.state == "red" and sig.t >= sig.redT then
			sig.t = 0
			if sig.windWait > 0 then
				sig.state = "yellow"
				jr.pendingMsg = { "🟡 Zły wiatr – czekamy chwilę...", Color3.fromRGB(255, 200, 60), 2 }
			else
				sig.state = "green"
				jr.pendingMsg = { "🟢 ZIELONE ŚWIATŁO! Naciśnij SPACJĘ", Color3.fromRGB(90, 240, 120), 3 }
			end
		elseif sig.state == "yellow" and sig.t >= sig.windWait then
			sig.t = 0
			sig.state = "green"
			jr.pendingMsg = { "🟢 ZIELONE ŚWIATŁO! Naciśnij SPACJĘ", Color3.fromRGB(90, 240, 120), 3 }
		elseif sig.state == "green" and sig.t >= GREEN_TIME then
			-- czas minął: trener daje znak i skoczek rusza
			jr.phase = "inrun"
			jr.pendingMsg = { "Czas minął – start!", Color3.fromRGB(255, 200, 60), 1.5 }
		end

	elseif jr.phase == "inrun" then
		Physics.InrunStep(profile, jr, dt, jr.mu, jr.rho)
		if jr.s >= profile.InrunLength then
			jr.edgeSpeed = jr.v * 3.6
			if jr.pressTime then
				jr.q = Physics.TakeoffQuality(jr.pressTime, stats.PressWindow)
				jr.resolved = true
				jr.vx, jr.vy = Physics.TakeoffVelocity(profile, jr.v, jr.q, false, stats.PushMul)
				Sfx.Play("Takeoff", 0.5 + 0.5 * jr.q, 0.9 + 0.2 * jr.q)
				local spd = string.format("%.1f", jr.edgeSpeed)
				if jr.q >= 0.9 then
					Commentator.Say("takeoffPerfect", { speed = spd })
				elseif jr.q >= 0.6 then
					Commentator.Say("takeoffGood", { speed = spd })
				else
					Commentator.Say("takeoffBad")
				end
				jr.bal = (math.random() < 0.5 and -1 or 1) * (1 - jr.q) * 0.3
				local txt, col = takeoffRating(jr.q)
				if jr.pressTime > P.IDEAL_PRESS + 0.12 then
					txt ..= " (za wcześnie)"
				end
				UI.JumpHud.Message(txt, col, 1.5)
			else
				jr.q = 0
				jr.resolved = false
				jr.vx, jr.vy = Physics.TakeoffVelocity(profile, jr.v, 0, true)
			end
			jr.x, jr.y, jr.t = 0, 0, 0
			jr.alpha = 45
			jr.phase = "flight"
			jr.phaseT = 0
			-- smuga (kosmetyka) – włączana przez serwer, widoczna dla wszystkich
			remotes.JumpFx:FireServer("trail", true)
		end

	elseif jr.phase == "flight" then
		if not jr.resolved and jr.t > P.LATE_WINDOW then
			jr.resolved = true
			jr.q = 0
			jr.bal = (math.random() < 0.5 and -1 or 1) * 0.3
			UI.JumpHud.Message("Brak wybicia!", Color3.fromRGB(255, 100, 100), 1.5)
			Commentator.Say("takeoffBad")
		end
		local mv = moveVector()
		if not jr.crashed then
			jr.lean = math.clamp(jr.lean + (-mv.Z) * P.LEAN_SPEED * dt, 0, 1)
			local amp = (0.2 + 0.7 * jr.lean * jr.lean) * (1 - stats.Stability) * (0.75 + 0.25 * jr.gust)
			local t = jr.t
			local gust = math.sin(t * 1.7 + jr.g1) * 0.6 + math.sin(t * 2.9 + jr.g2) * 0.4 + math.sin(t * 5.3 + jr.g3) * 0.25
			local side = SkiState:GetAttribute("Side_" .. jr.hillId) or jr.side or 0
			-- tryb Łatwy / samouczek: automatyczna korekta równowagi (gracz może dalej sterować)
			local ctrl = mv.X
			if jr.easy or jr.tutorial then
				ctrl = math.clamp(ctrl - jr.bal * Config.Easy.AutoBalance, -1, 1)
			end
			jr.bal += (gust * amp * P.BAL_GUST - P.BAL_RESTORE * jr.bal + ctrl * P.BAL_CONTROL + side * P.CROSSWIND_PUSH) * dt
			jr.balSum += math.abs(jr.bal) * dt
			jr.balTime += dt
			jr.balMax = math.max(jr.balMax, math.abs(jr.bal))
			if math.abs(jr.bal) >= 1 then
				jr.crashed = true
				jr.bal = math.sign(jr.bal)
				UI.JumpHud.Message("Utrata równowagi!", Color3.fromRGB(255, 90, 90), 2)
			end
		end
		local windNow = jr.wind + 0.35 * jr.gust * math.sin(jr.t * 0.9 + jr.g4)
		jr.windNow = windNow
		if not jr.saidFlight and jr.t > 1.2 and not jr.crashed then
			jr.saidFlight = true
			Commentator.Say(math.abs(jr.bal) > 0.55 and "unstable" or "flight", nil, 2.5)
		end
		if jr.x > profile.KX and not jr.crashed then
			local _, _, arcNow = profile:LandingAt(jr.x)
			jr.liveDist = arcNow
			if not jr.pastK then
				jr.pastK = true
				jr.pendingK = true
			end
		end
		if not jr.saidLong and jr.x > profile.KX * 0.97 and not jr.crashed then
			jr.saidLong = true
			Commentator.Say("longFlight", nil, 2.5)
		end
		local prep = jr.prepT ~= nil or jr.crashed
		Physics.FlightStep(jr, dt, jr.crashed and 0.1 or jr.lean, jr.bal, prep, windNow, stats, jr.rho)
		local hy, th = profile:LandingAt(jr.x)
		jr.heightAbove = jr.y - hy
		-- czas do zetknięcia ze zeskokiem (podpowiedź telemarku w samouczku i trybie Łatwym)
		local approach = -(jr.vy + math.tan(th) * jr.vx)
		jr.tti = jr.heightAbove / math.max(approach, 0.1)
		if jr.y <= hy then
			land(jr, hy, th)
		end

	elseif jr.phase == "outrun" then
		local _, th = profile:LandingAt(jr.x)
		local brake = jr.x > profile.XU and (jr.cut and 6.5 or 4.5) or 0
		local a = P.G * math.sin(th) - 0.05 * P.G * math.cos(th) - 0.5 * P.RHO * 0.5 / P.MASS * jr.vs * jr.vs - brake
		jr.vs = math.max(0, jr.vs + a * dt)
		jr.x += jr.vs * math.cos(th) * dt
		jr.y = profile:LandingAt(jr.x)
		if not jr.stopped and ((jr.vs < 1.5 and jr.x > profile.XU) or jr.x >= profile.EndX - 1 or jr.phaseT > 25) then
			jr.stopped = true
			jr.stopT = jr.phaseT
		end
		if jr.stopped then
			jr.vs = 0
		end
		-- koniec po cutscence (albo od razu, jeśli jej nie ma)
		if (jr.cut and jr.cut.finished) or (jr.stopped and (not jr.cut or jr.phaseT - jr.stopT > 14)) then
			jr.phase = "done"
			jr.doneFrom = "outrun"
		end

	elseif jr.phase == "fallen" then
		if jr.phaseT > 3.5 then
			jr.phase = "done"
			jr.doneFrom = "fallen"
		end
	end
end

---------------------------------------------------------------------
-- WIZUALIZACJA I KAMERA
---------------------------------------------------------------------
-- mierzy, gdzie są stopy względem tułowia (zależy od pozy); dzięki temu narty i stopy
-- zawsze stoją na śniegu niezależnie od zgięcia nóg
local function measureFeet(jr)
	if not jr.motors or not jr.lfoot or not jr.rfoot then return end
	local function bottom(f)
		return f.Position - f.CFrame.UpVector * (f.Size.Y / 2)
	end
	local loc = jr.hrp.CFrame:PointToObjectSpace((bottom(jr.lfoot) + bottom(jr.rfoot)) / 2)
	if loc.Magnitude < 10 then
		jr.footLocal = jr.footLocal and jr.footLocal:Lerp(loc, 0.5) or loc
	end
end

local function setPose(jr, target, speed, dt)
	if not jr.motors then return end
	jr.curPose = Poses.Approach(jr.curPose, Poses.Library[target] or target, 1 - math.exp(-(speed or 12) * dt))
	Poses.Apply(jr.motors, jr.curPose)
end

local function setBody(jr, feet, fwd, up, pitch, roll, vel)
	local base = CFrame.lookAt(feet, feet + fwd, up)
	local foot = jr.footLocal or Vector3.new(0, -jr.hip, 0)
	local cf = base * CFrame.Angles(-pitch, 0, roll or 0) * CFrame.new(-foot)
	jr.hrp.CFrame = cf
	jr.hrp.AssemblyLinearVelocity = vel
	jr.hrp.AssemblyAngularVelocity = Vector3.zero
	return cf
end

local function setSkis(jr, hrpCF, skiBase, vAng, shifts)
	for side, weld in pairs(jr.skiWelds) do
		local b = skiBase
		local sh = shifts and shifts[side]
		if sh and sh ~= 0 then
			b = skiBase * CFrame.new(0, 0, -sh)
		end
		weld.C0 = hrpCF:Inverse() * skiCF(b, side, vAng, jr.skiLen)
	end
end

-- narty idą za stopami (telemark: jedna narta wysunięta do przodu)
local function footShifts(jr, feet, fwd, dt)
	if not jr.motors or not jr.lfoot or not jr.rfoot then return nil end
	local dl = (jr.lfoot.Position - feet):Dot(fwd)
	local dr = (jr.rfoot.Position - feet):Dot(fwd)
	local mid = (dl + dr) / 2
	local k = 1 - math.exp(-14 * dt)
	jr.shiftL = lerp(jr.shiftL or 0, math.clamp(dl - mid, -1.4, 1.4), k)
	jr.shiftR = lerp(jr.shiftR or 0, math.clamp(dr - mid, -1.4, 1.4), k)
	return { [-1] = jr.shiftL, [1] = jr.shiftR }
end

-- ślady nart na śniegu (lokalne, znikają przy następnym skoku)
local trackFolder
local function clearTracks()
	if trackFolder then trackFolder:Destroy() end
	trackFolder = Instance.new("Folder")
	trackFolder.Name = "SladyNart"
	trackFolder.Parent = workspace.CurrentCamera
end

local function addTracks(jr, feet, fwd, up)
	if not trackFolder or not trackFolder.Parent then return end
	if not jr.lastTrack then
		jr.lastTrack = feet
		return
	end
	local d = feet - jr.lastTrack
	if d.Magnitude < 1.4 * S then return end
	local right = fwd:Cross(up).Unit
	local spread = jr.x > jr.profile.XU and 0.6 or 0.45
	for _, side in ipairs({ -1, 1 }) do
		local o = right * side * spread * S + up * 0.04
		local a, b = jr.lastTrack + o, feet + o
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Snow
		p.Color = Color3.fromRGB(205, 218, 238)
		p.Transparency = 0.2
		p.Size = Vector3.new(0.28 * S, 0.05, (b - a).Magnitude + 0.1)
		p.CFrame = CFrame.lookAt((a + b) / 2, b, up)
		p.Parent = trackFolder
	end
	jr.lastTrack = feet
	jr.trackCount = (jr.trackCount or 0) + 1
end

-- kamera dla wybranego trybu: zwraca CFrame (oraz czy ustawić od razu, bez wygładzania)
local function cameraFor(jr, mode, feet, dir, up, phase)
	local tvPos, tvTarget = jr.tvPos, jr.tvTarget
	if mode == "tv" or phase == "fallen" then
		return CFrame.lookAt(tvPos, tvTarget), false
	end
	if mode == "first" and phase ~= "fallen" then
		local headPos = (jr.head and jr.head.Parent) and (jr.head.Position + dir * 0.4) or (jr.hrp.CFrame * CFrame.new(0, 1.6, -0.6)).Position
		local look = (dir - up * 0.28).Unit
		return CFrame.lookAt(headPos, headPos + look, Vector3.yAxis), true
	end
	-- zza pleców
	local flat = Vector3.new(dir.X, math.min(dir.Y, 0) * 0.6, 0)
	if flat.Magnitude < 0.1 then flat = Vector3.xAxis end
	flat = flat.Unit
	local pos = feet - flat * 7 * S + Vector3.new(0, 2.6 * S, 0)
	local target = feet + flat * 8 * S - Vector3.new(0, 1 * S, 0)
	-- po wylądowaniu kamera płynnie wychodzi na bok, żeby pokazać telemark i radość
	-- (interpolujemy pozycję i punkt patrzenia osobno, więc horyzont zawsze jest poziomy)
	if phase == "outrun" then
		local k = math.clamp((jr.phaseT - 0.55) / 1.3, 0, 1)
		if k > 0 then
			k = k * k * (3 - 2 * k)
			local sidePos = feet + flat * 3.5 * S + Vector3.new(0, 2.2 * S, 9.5 * S)
			local sideTarget = feet + Vector3.new(0, 1.4 * S, 0)
			pos = pos:Lerp(sidePos, k)
			target = target:Lerp(sideTarget, k)
		end
	end
	return CFrame.lookAt(pos, target, Vector3.yAxis), false
end

local function render(jr, dt)
	local profile = jr.profile
	local feet, camPos, camTarget
	local dir, upv = Vector3.xAxis, Vector3.yAxis
	local ph = jr.phase
	if ph == "done" then
		ph = jr.doneFrom or "fallen"
	end
	if ph ~= "fallen" then
		measureFeet(jr)
	end
	local posed = jr.motors ~= nil

	if ph == "gate" or ph == "inrun" then
		local x, y, phi = profile:InrunAt(jr.s)
		local fwd = Vector3.new(math.cos(phi), -math.sin(phi), 0)
		local up = Vector3.new(math.sin(phi), math.cos(phi), 0)
		feet = profile:ToWorld(x, y)
		local pitch = ph == "gate" and 0.25 or 0.8
		local tte = (profile.InrunLength - jr.s) / math.max(jr.v, 1)
		if ph == "inrun" and tte < 0.25 then
			pitch = lerp(0.35, 0.8, tte / 0.25) -- prostowanie przy wybiciu
		end
		if posed then
			if ph == "gate" then
				pitch = 0.1
				setPose(jr, "gate", 10, dt)
			elseif tte < 0.22 then
				pitch = lerp(0.45, 0.55, tte / 0.22)
				setPose(jr, "takeoff", 25, dt)
			else
				pitch = 0.55
				setPose(jr, "crouch", 8, dt)
			end
		end
		local cf = setBody(jr, feet, fwd, up, pitch, 0, fwd * jr.v * S)
		setSkis(jr, cf, CFrame.lookAt(feet, feet + fwd, up), 0)
		camPos = feet + Vector3.new(-9 * S, 4 * S, 2.5 * S)
		camTarget = feet + Vector3.new(6 * S, -2.5 * S, 0)
		dir, upv = fwd, up

	elseif ph == "flight" then
		feet = profile:ToWorld(jr.x, jr.y)
		local t = jr.t
		local pitch
		local gamma = math.atan2(jr.vy, jr.vx)
		local skiAngle = gamma + math.rad(jr.alpha or 40)
		local flightPitch = math.clamp(math.pi / 2 - (skiAngle + 0.17), 0.5, 1.5)
		if jr.prepT then
			pitch = lerp(flightPitch, 0.3, math.clamp((t - jr.prepT) / 0.35, 0, 1))
			setPose(jr, "telemark", 10, dt)
		elseif jr.crashed then
			pitch = 1.6 + t * 0.8
			setPose(jr, "land", 6, dt)
		else
			pitch = lerp(0.45, flightPitch, math.clamp(t / 0.45, 0, 1))
			setPose(jr, t < 0.25 and "takeoff" or "flight", t < 0.25 and 20 or 7, dt)
		end
		-- płynny, niewielki przechył (bez szarpania kamerą i ciałem)
		jr.rollVis = lerp(jr.rollVis or 0, -jr.bal * P.ROLL_VISUAL, 1 - math.exp(-5 * dt))
		local roll = jr.crashed and -jr.bal * 0.6 or jr.rollVis
		local vel = Vector3.new(jr.vx, jr.vy, 0) * S
		local cf = setBody(jr, feet, Vector3.new(1, 0, 0), Vector3.yAxis, pitch, roll, vel)
		local a = jr.prepT and (gamma + 0.05) or (gamma + math.rad(jr.alpha or 40) * 0.85)
		local skiFwd = Vector3.new(math.cos(a), math.sin(a), 0)
		local skiUp = Vector3.new(-math.sin(a), math.cos(a), 0)
		local vAng = jr.prepT and 0.03 or lerp(0.05, 0.3, math.clamp(t / 0.4, 0, 1))
		local shifts = jr.prepT and footShifts(jr, feet, skiFwd, dt) or nil
		setSkis(jr, cf, CFrame.lookAt(feet, feet + skiFwd, skiUp) * CFrame.Angles(0, 0, roll * 0.5), vAng, shifts)
		camPos = feet + Vector3.new(-3 * S, 3 * S, 13 * S)
		camTarget = feet + Vector3.new(4 * S, -1.5 * S, 0)
		if vel.Magnitude > 0.1 then dir = vel.Unit end

	elseif ph == "outrun" then
		local y, th = profile:LandingAt(jr.x)
		feet = profile:ToWorld(jr.x, y)
		local fwd = Vector3.new(math.cos(th), -math.sin(th), 0)
		local up = Vector3.new(math.sin(th), math.cos(th), 0)
		local lt = jr.phaseT
		local impact = math.clamp(((jr.impact or 4) - 2) / 5, 0.25, 1)
		local braking = jr.x > profile.XU
		local tele = jr.landing == "telemark"
		-- cutscenka startuje chwilę po lądowaniu (żeby było widać telemark)
		if not jr.cut and lt > 0.9 and jr.landing ~= "fall" then
			startCutscene(jr)
		end
		-- hamowanie bokiem pod koniec wybiegu
		local turnTarget = 0
		if jr.stopped then
			turnTarget = 1.15
		elseif braking and jr.vs < 9 then
			turnTarget = math.clamp((9 - jr.vs) / 6, 0, 1) * 1.15
		end
		jr.turn = lerp(jr.turn or 0, turnTarget, 1 - math.exp(-5 * dt))
		local right = fwd:Cross(up).Unit
		local face = (fwd * math.cos(jr.turn) + right * math.sin(jr.turn)).Unit
		jr.faceDir = face
		local pitch = lerp(0.15, 0.45, math.clamp(1 - lt / 1.2, 0, 1))
		if posed then
			local mood = jr.cut and jr.cut.mood
			local flip = math.floor(os.clock() / 0.45) % 2 == 0
			if lt < 0.14 then
				-- uderzenie: amortyzacja tym głębsza, im twardsze lądowanie
				setPose(jr, tele and "telemarkDeep" or "absorb", 18 + 12 * impact, dt)
				pitch = 0.3 + 0.25 * impact
			elseif lt < 1.5 then
				setPose(jr, tele and "telemark" or "land", 5, dt)
				pitch = lerp(0.3 + 0.25 * impact, 0.22, math.clamp((lt - 0.14) / 1.0, 0, 1))
			elseif jr.stopped and jr.stopT and lt - jr.stopT > 0.5 then
				-- po zatrzymaniu: radość, machanie albo zawód (cieszynka z kosmetyki)
				local cel = jr.celebrateId or "cel_none"
				if (mood == "great" or mood == "good") and not jr.celebrated then
					jr.celebrated = true
					remotes.JumpFx:FireServer("celebrate")
				end
				if (mood == "great" or mood == "good") and cel ~= "cel_none" then
					local fast = math.floor(os.clock() / 0.3) % 2 == 0
					if cel == "cel_victory" then
						setPose(jr, flip and "celebrate2" or "celebrate", 6, dt)
					elseif cel == "cel_muscle" then
						setPose(jr, flip and "muscle" or "muscle2", 6, dt)
					elseif cel == "cel_eagle" then
						setPose(jr, "eagle", 5, dt)
					else
						setPose(jr, fast and "dance1" or "dance2", 9, dt)
					end
				elseif mood == "great" then
					setPose(jr, flip and "celebrate" or "celebrate2", 6, dt)
				elseif mood == "good" then
					setPose(jr, flip and "wave" or "wave2", 6, dt)
				elseif mood == "meh" then
					setPose(jr, "disappointed", 4, dt)
				else
					setPose(jr, "stand", 4, dt)
				end
				pitch = 0.05
			elseif jr.turn > 0.35 then
				setPose(jr, "hockeyStop", 6, dt)
				pitch = 0.2
			elseif braking then
				setPose(jr, "brake", 4, dt)
				pitch = 0.22
			else
				setPose(jr, "outrun", 4, dt)
				pitch = 0.18
			end
		end
		-- krótkie, tłumione zachwianie po kontakcie ze śniegiem
		local roll = 0.06 * impact * math.sin(lt * 15) * math.exp(-lt * 3.5)
		if jr.landing == "hand" then
			roll = 0.16 * math.sin(lt * 9) * math.exp(-lt * 2)
		end
		-- przy hamowaniu bokiem skoczek pochyla się do stoku
		roll += -0.22 * math.clamp(jr.turn / 1.15, 0, 1) * math.clamp(jr.vs / 6, 0, 1)
		local cf = setBody(jr, feet, face, up, pitch, roll, fwd * jr.vs * S)
		-- narty: domknięcie V w chwili lądowania, pług przy hamowaniu (gdy jeszcze nie bokiem)
		local vAng = 0
		if lt < 0.1 then
			vAng = lerp(0.1, 0, lt / 0.1)
		elseif braking and jr.turn < 0.3 then
			vAng = -0.17 * math.clamp((jr.x - profile.XU) / 12, 0, 1)
		end
		setSkis(jr, cf, CFrame.lookAt(feet, feet + face, up), vAng, footShifts(jr, feet, face, dt))
		if not jr.stopped then
			addTracks(jr, feet, fwd, up)
		end
		camPos = feet + Vector3.new(7 * S, 3 * S, 10 * S)
		camTarget = feet
		dir, upv = fwd, up

	elseif ph == "fallen" then
		feet = jr.hrp.Position
		camPos = feet + Vector3.new(-4 * S, 4 * S, 12 * S)
		camTarget = feet
	end

	-- nagrywanie do powtórki
	if jr.recorder and not (ph == "outrun" and jr.phaseT > 2.5) and (ph == "inrun" or ph == "flight" or ph == "outrun" or ph == "fallen") then
		local wl, wr = jr.skiWelds[-1], jr.skiWelds[1]
		Replay.Record(jr.recorder, os.clock(), ph, jr.hrp.CFrame, wl and wl.C0, wr and wr.C0, jr.curPose)
	end

	-- kamera
	jr.tvPos, jr.tvTarget = camPos, camTarget
	local mode = JC.CameraMode
	setCharacterHidden(jr, mode == "first" and ph ~= "fallen" and not jr.cut)
	local cam = workspace.CurrentCamera
	local desired, snap = cameraFor(jr, mode, feet, dir, upv, ph)
	local cutFov
	if jr.cut and not jr.cut.finished and ph == "outrun" then
		desired, cutFov = cutCamera(jr, feet, dir, upv)
		snap = jr.cut.snap
		jr.cut.snap = false
	end
	cam.FieldOfView = mode == "first" and 85 or 70
	-- wygładzona pozycja kamery bez efektów (efekty nakładamy osobno, żeby się nie kumulowały)
	-- wygładzamy osobno pozycję i kierunek patrzenia, zawsze bez przechyłu horyzontu
	if jr.firstFrame or snap or not jr.camPosS then
		jr.camPosS = desired.Position
		jr.camLookS = desired.LookVector
		jr.firstFrame = false
	else
		local k = 1 - math.exp(-(cutFov and 4 or 7) * dt)
		jr.camPosS = jr.camPosS:Lerp(desired.Position, k)
		jr.camLookS = jr.camLookS:Lerp(desired.LookVector, k)
		if jr.camLookS.Magnitude < 0.01 then jr.camLookS = desired.LookVector end
	end
	jr.camBase = CFrame.lookAt(jr.camPosS, jr.camPosS + jr.camLookS.Unit, Vector3.yAxis)
	cam.CFrame = jr.camBase
	-- wrażenie prędkości i wstrząs przy lądowaniu
	local spd = 0
	if ph == "inrun" then spd = jr.v elseif ph == "flight" then spd = math.sqrt(jr.vx * jr.vx + jr.vy * jr.vy) elseif ph == "outrun" then spd = jr.vs end
	if cutFov then
		cam.FieldOfView = cutFov
	elseif mode ~= "first" then
		cam.FieldOfView = 68 + math.clamp(spd * 3.6 * 0.08, 0, 9)
	end
	if jr.camDip and jr.camDip > 0.01 then
		-- ugięcie kamery razem ze skoczkiem przy lądowaniu
		cam.CFrame += Vector3.new(0, -jr.camDip * math.min(1, (jr.phase == "outrun" and jr.phaseT or 0) * 12), 0)
		jr.camDip *= math.exp(-5 * dt)
	end
	if jr.shake and jr.shake > 0.01 then
		-- wstrząs przesuwa kamerę, nie obraca jej – horyzont zostaje poziomy
		local a = 0.12 * S * jr.shake
		cam.CFrame += Vector3.new((math.random() - 0.5) * a, (math.random() - 0.5) * a, (math.random() - 0.5) * a)
		jr.shake *= math.exp(-6 * dt)
	end
	-- śnieg spod nart
	if jr.spray and feet then
		local e = jr.spray:FindFirstChild("Pryszcz")
		jr.spray.CFrame = CFrame.lookAt(feet, feet + dir)
		if e then
			e.Rate = (ph == "inrun" and 35)
				or (ph == "outrun" and not jr.stopped and ((jr.turn or 0) > 0.3 and 260 or (jr.x > profile.XU and 150 or (40 + jr.vs * 1.2))))
				or 0
		end
		local mist = jr.spray:FindFirstChild("Pyl")
		if mist then
			mist.Rate = (ph == "outrun" and jr.x > profile.XU and jr.vs > 4) and 10 or 0
		end
	end
	-- świst wiatru zależny od prędkości
	if jr.sndWind then
		local target = 0
		if ph == "inrun" or ph == "flight" then
			target = math.clamp(spd / 28, 0, 1) * (jr.windVol or 0.55)
		elseif ph == "outrun" then
			target = math.clamp(jr.vs / 30, 0, 1) * (jr.windVol or 0.55) * 0.55
		end
		jr.sndWind.Volume = lerp(jr.sndWind.Volume, target, 1 - math.exp(-4 * dt))
		jr.sndWind.PlaybackSpeed = 0.75 + math.clamp(spd / 60, 0, 0.6)
	end

	updateTutorial(jr, ph)
	-- duch rekordu startuje razem z nami z belki
	if ph == "inrun" and not jr.ghostStarted then
		jr.ghostStarted = true
		jr.inrunClock = os.clock()
		local g = ghosts[ghostKey(jr)]
		if g and jr.hrp.Parent then
			jr.ghost = Replay.NewGhost(jr.hrp.Parent, g.frames)
			if jr.ghost then
				UI.Notify(string.format("👻 Duch twojego rekordu: %.1f m", g.dist), "info")
			end
		end
	end
	if jr.ghost then
		if jr.cut then
			jr.ghost.Destroy()
			jr.ghost = nil
		else
			jr.ghost:Update(os.clock() - jr.inrunClock)
		end
	end
	-- licznik odległości na żywo za punktem K
	if ph == "flight" and jr.liveDist then
		UI.JumpHud.LiveDistance(jr.liveDist, jr.pendingK)
		jr.pendingK = false
	end
	-- rekord życiowy: konfetti i fanfara, gdy wynik przyjdzie z serwera
	if jr.result and jr.result.ok and jr.result.result and jr.result.result.NewRecord and not jr.recordFx and feet then
		jr.recordFx = true
		if (jr.result.result.PrevBest or 0) > 0 then
			confetti(feet + Vector3.new(0, 9 * S, 0), 160)
			Sfx.Play("Fanfare")
		end
	end
	-- komunikaty z kroku symulacji
	if jr.pendingMsg then
		local m = jr.pendingMsg
		jr.pendingMsg = nil
		UI.JumpHud.Message(m[1], m[2], m[3])
		if jr.phase == "inrun" then
			Commentator.Say("inrun", nil, 2.5)
		end
	end
	-- sygnalizator
	if jr.sig then
		setSignal(jr, jr.sig.state)
		local g = jr.signalGui
		if g then
			if ph == "gate" then
				if jr.sig.state == "green" then
					local left = math.max(0, GREEN_TIME - jr.sig.t)
					g.label.Text = string.format("%d s", math.ceil(left))
					g.bar.Size = UDim2.fromScale(left / GREEN_TIME, 1)
				else
					g.label.Text = jr.sig.state == "yellow" and "WIATR" or "STOP"
					g.bar.Size = UDim2.fromScale(0, 1)
				end
			else
				g.label.Text = "START"
				g.bar.Size = UDim2.fromScale(0, 1)
				jr.sigHideT = jr.sigHideT or os.clock()
				if os.clock() - jr.sigHideT > 1.5 then
					g.gui.Enabled = false
				end
			end
		end
		if ph == "inrun" or ph == "flight" then
			jr.sig.state = "green"
		end
	end
	-- wynik w belce cutscenki (gdy przyjdzie z serwera)
	if jr.cut and jr.cut.ui and jr.result and not jr.cut.resultShown then
		local r = jr.result
		if r.ok and r.result then
			jr.cut.resultShown = true
			local res = r.result
			local txt = string.format("%.1f pkt", res.Total or 0)
			if res.TourPlace then
				txt ..= string.format("   •   miejsce %d/%d", res.TourPlace, res.TourCount or res.TourPlace)
			end
			txt ..= string.format("   •   +%d 💰", (res.Coins or 0) + (res.RecordBonus or 0))
			jr.cut.ui.pts.Text = txt
			if res.NewRecord then
				jr.cut.ui.badge.Visible = true
			end
		end
	end
	if jr.cut then
		return
	end

	-- HUD
	local speed = 0
	if ph == "inrun" or ph == "gate" then
		speed = jr.v * 3.6
	elseif ph == "flight" then
		speed = math.sqrt(jr.vx * jr.vx + jr.vy * jr.vy) * 3.6
	elseif ph == "outrun" then
		speed = jr.vs * 3.6
	end
	local takeoff
	if ph == "inrun" then
		local tte = (profile.InrunLength - jr.s) / math.max(jr.v, 1)
		if tte < 1.5 then
			takeoff = 1 - tte / 1.5
		end
	end
	UI.JumpHud.Update({
		wind = jr.windNow or (SkiState:GetAttribute("Wind_" .. jr.hillId) or jr.wind),
		phase = ph,
		speed = speed,
		takeoff = takeoff,
		pressed = jr.pressTime ~= nil,
		balance = jr.bal,
		lean = jr.lean,
		telemarkHint = ph == "flight" and jr.resolved and not jr.prepT and not jr.crashed
			and jr.t > 0.5 and (jr.heightAbove or 99) < 6,
	})
end

---------------------------------------------------------------------
-- START SKOKU
---------------------------------------------------------------------
function JC.IsJumping()
	return J ~= nil
end

function JC.Start(hillId, mode)
	if J then return end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 then
		UI.Notify("Poczekaj na odrodzenie postaci", "warn")
		return
	end
	local gear = char:FindFirstChild("SkiGear") or char:WaitForChild("SkiGear", 5)
	if not gear then
		UI.Notify("Ładowanie sprzętu... spróbuj za chwilę", "warn")
		return
	end

	local ok, res = pcall(function()
		return remotes.StartJump:InvokeServer(hillId, mode)
	end)
	if not ok or not res or not res.ok then
		UI.Notify(ok and res and res.msg or "Nie udało się rozpocząć skoku", "warn")
		return
	end

	local profile = HillProfile.Get(hillId)
	local jr = {
		hillId = hillId, profile = profile, hill = profile.Hill,
		jumpId = res.jumpId, wind = res.wind, stats = res.stats,
		phase = "gate", phaseT = 0, s = 0, v = 0,
		x = 0, y = 0, vx = 0, vy = 0, t = 0,
		lean = 0.55, bal = 0, balSum = 0, balTime = 0, balMax = 0,
		hum = hum, hrp = hrp, hip = hipOffset(hum, hrp),
		g1 = math.random() * 10, g2 = math.random() * 10, g3 = math.random() * 10, g4 = math.random() * 10,
		weldC0 = {}, groups = {}, skiWelds = {}, firstFrame = true, edgeSpeed = 0,
		gust = res.gust or 1, skiLen = (res.stats.SkiLength or 2.5) * S,
		recorder = Replay.NewRecorder(),
	}
	-- belka startowa, temperatura, powietrze i śnieg
	jr.gate = res.gate or Config.Gates.Base
	jr.temp = res.temp or -5
	jr.side = res.side or 0
	jr.s = profile:GateS(jr.gate)
	jr.rho = Physics.AirDensity(jr.temp)
	jr.mu = Physics.SnowMu(res.stats.Mu, jr.temp)
	-- animacja ciała (R15)
	jr.motors = Poses.Collect(char)
	jr.lfoot = char:FindFirstChild("LeftFoot")
	jr.rfoot = char:FindFirstChild("RightFoot")
	jr.head = char:FindFirstChild("Head")
	jr.resumeAnim = Poses.SuspendAnimations(char)
	if jr.motors then
		jr.poseConn = RunService.Stepped:Connect(function()
			if jr.curPose and jr.phase ~= "fallen" then
				Poses.Apply(jr.motors, jr.curPose)
			end
		end)
	end
	-- śnieg spod nart (efekt lokalny)
	local spray = Instance.new("Part")
	spray.Name = "SniegSpodNart"
	spray.Anchored = true
	spray.CanCollide = false
	spray.CanQuery = false
	spray.CanTouch = false
	spray.Transparency = 1
	spray.Size = Vector3.new(2, 0.2, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Pryszcz"
	pe.EmissionDirection = Enum.NormalId.Back
	pe.Rate = 0
	pe.Lifetime = NumberRange.new(0.35, 0.8)
	pe.Speed = NumberRange.new(6, 14)
	pe.SpreadAngle = Vector2.new(25, 35)
	pe.Acceleration = Vector3.new(0, -25, 0)
	pe.Drag = 2
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.4) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
	pe.Color = ColorSequence.new(Color3.fromRGB(245, 250, 255))
	pe.LightEmission = 0.2
	pe.Parent = spray
	-- chmura pyłu śnieżnego po lądowaniu (duże, wolne, półprzezroczyste kłęby)
	local mist = Instance.new("ParticleEmitter")
	mist.Name = "Pyl"
	mist.EmissionDirection = Enum.NormalId.Back
	mist.Rate = 0
	mist.Lifetime = NumberRange.new(1.2, 2.4)
	mist.Speed = NumberRange.new(2, 7)
	mist.SpreadAngle = Vector2.new(70, 50)
	mist.Acceleration = Vector3.new(0, 0.6, 0)
	mist.Drag = 1.6
	mist.RotSpeed = NumberRange.new(-30, 30)
	mist.Rotation = NumberRange.new(0, 360)
	mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 7) })
	mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.6, 0.75), NumberSequenceKeypoint.new(1, 1) })
	mist.Color = ColorSequence.new(Color3.fromRGB(240, 246, 255))
	mist.LightEmission = 0.1
	mist.Parent = spray
	spray.Parent = workspace.CurrentCamera
	jr.spray = spray
	clearTracks()
	-- dźwięki: świst wiatru i uderzenie nart o śnieg
	jr.sndWind, jr.windVol = Sfx.Loop("Wind", workspace.CurrentCamera)
	Sfx.DuckMusic(true)
	jr.stats.PressWindow = jr.stats.PressWindow or P.PRESS_WINDOW
	jr.stats.PushMul = jr.stats.PushMul or 1
	jr.stats.LandBonus = jr.stats.LandBonus or 0
	-- tryb Łatwy i samouczek: szersze okno wybicia (decyduje serwer, który tryb obowiązuje)
	jr.easy = res.easy == true
	jr.tutorial = res.tutorial == true
	if jr.easy or jr.tutorial then
		jr.stats.PressWindow *= Config.Easy.PressWindowMul
	end
	if jr.easy or jr.tutorial then
		jr.tut = makeTutorialGui()
	end
	for _, d in ipairs(gear:GetDescendants()) do
		if d:IsA("Weld") then
			jr.weldC0[d] = d.C0
			if d.Name == "SkiWeldL" then jr.skiWelds[-1] = d end
			if d.Name == "SkiWeldP" then jr.skiWelds[1] = d end
		end
	end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") then
			jr.groups[d] = d.CollisionGroup
			d.CollisionGroup = "Skoczkowie"
		end
	end
	J = jr

	hum.PlatformStand = true
	hum.AutoRotate = false
	workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	UI.SetMenusVisible(false)
	UI.JumpHud.Show(true, { hill = profile.Hill, wind = res.wind, gate = jr.gate, temp = jr.temp, easy = jr.easy or jr.tutorial })
	jr.tour = res.tour
	-- sygnalizator: najpierw czerwone, czasem żółte (zły wiatr), potem 10 s zielonego
	local windy = math.abs(res.wind or 0) > 1.6 or math.abs(jr.side or 0) > 1.2
	jr.sig = {
		state = "red", t = 0,
		redT = 1.2 + math.random() * 1.6,
		windWait = windy and (2 + math.random() * 1.5) or (math.random() < 0.2 and 1.5 + math.random() or 0),
	}
	-- wybrana cieszynka (kosmetyka) – pozy widzi skaczący, emotkę nad głową wszyscy
	local st = UI.GetState and UI.GetState()
	jr.celebrateId = st and st.Equipped and st.Equipped.celebrate or "cel_none"
	-- tytuł nad głową (⭐ poziom) chowamy u siebie na czas skoku, żeby nie zasłaniał ujęć
	local head = char:FindFirstChild("Head")
	jr.titleBB = head and head:FindFirstChild("TytulGracza")
	if jr.titleBB then
		jr.titleBB.Enabled = false
	end
	if jr.tutorial then
		-- w samouczku krótko na czerwonym i bez czekania na wiatr
		jr.sig.redT = 1.5
		jr.sig.windWait = 0
	end
	local hf = findHillFolder(hillId)
	jr.signal3D = hf and hf:FindFirstChild("Sygnalizator_" .. hillId)
	jr.signalGui = makeSignalGui()
	setSignal(jr, "red")
	UI.JumpHud.Message("🔴 Czekaj na zielone światło...", Color3.new(1, 1, 1), 3)

	-- na dotyku własny duży przycisk (makeTouchSkok), więc bez małego przycisku ContextAction
	ContextActionService:BindActionAtPriority("SkiAction", onAction, false, 3000,
		Enum.KeyCode.Space, Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonR2)
	makeTouchSkok()
	ContextActionService:BindActionAtPriority("SkiCamera", function(_, state)
		if state == Enum.UserInputState.Begin then
			JC.CycleCamera()
		end
		return Enum.ContextActionResult.Sink
	end, true, 3000, Enum.KeyCode.C, Enum.KeyCode.ButtonY)
	ContextActionService:SetTitle("SkiCamera", "KAMERA")
	ContextActionService:SetPosition("SkiCamera", UDim2.new(1, -290, 1, -110))

	local w = Config.WeathersById[res.weather or ""]
	local windTxt = math.abs(res.wind) < 0.05 and "brak wiatru"
		or string.format("%.1f m/s %s", math.abs(res.wind), res.wind > 0 and "pod narty" or "w plecy")
	Commentator.Say("start", { wind = windTxt, weather = w and w.Name:lower() or "dobre" }, 4)

	jr.diedConn = hum.Died:Connect(function()
		abort(jr)
	end)

	local acc = 0
	local started = os.clock()
	jr.conn = RunService.Heartbeat:Connect(function(dt)
		if J ~= jr then return end
		if not hrp.Parent or os.clock() - started > 120 then
			abort(jr)
			return
		end
		dt = math.min(dt, 0.1)
		acc += dt * (jr.timeScale or 1)
		while acc >= STEP do
			step(jr, STEP)
			acc -= STEP
			if jr.phase == "done" then break end
		end
		render(jr, dt)
		if jr.phase == "done" then
			if not jr.sentResult then
				jr.landing = jr.landing or "fall"
				jr.distance = jr.distance or 0
				sendResult(jr)
			end
			task.spawn(finish, jr)
		end
	end)
end

function JC.SetCameraMode(mode, save)
	if not CAMERA_NAMES[mode] then return end
	JC.CameraMode = mode
	if UI and UI.SetCameraLabel then
		UI.SetCameraLabel(CAMERA_NAMES[mode])
	end
	if save and remotes then
		task.spawn(function()
			pcall(function()
				remotes.SetSetting:InvokeServer("Camera", mode)
			end)
		end)
	end
end

function JC.CycleCamera()
	local idx = table.find(CAMERA_MODES, JC.CameraMode) or 1
	local nextMode = CAMERA_MODES[idx % #CAMERA_MODES + 1]
	JC.SetCameraMode(nextMode, true)
	if UI then
		UI.Notify("🎥 Kamera: " .. CAMERA_NAMES[nextMode], "info")
	end
end

function JC.Init(ui, remotesFolder)
	UI = ui
	remotes = remotesFolder
	task.spawn(getControls)
end

return JC
