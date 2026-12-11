--[[
	SkiServer (Script)  –  ServerScriptService > SkiServer
	Główny skrypt serwera: budowa świata, dane graczy, skoki (z walidacją
	przeciw oszustom), punktacja, nagrody, sklep, nagroda dzienna, sprzęt na postaci.
	Moduły-dzieci: DataManager, Monetization, WorldBuilder, Leaderboards.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsService = game:GetService("PhysicsService")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("SkiShared")
local Config = require(Shared:WaitForChild("Config"))
local HillProfile = require(Shared:WaitForChild("HillProfile"))
local Physics = require(Shared:WaitForChild("Physics"))
local Scoring = require(Shared:WaitForChild("Scoring"))
local Venues = require(Shared:WaitForChild("Venues"))

local DataManager = require(script:WaitForChild("DataManager"))
local Monetization = require(script:WaitForChild("Monetization"))
local WorldBuilder = require(script:WaitForChild("WorldBuilder"))
local Leaderboards = require(script:WaitForChild("Leaderboards"))
local Tournaments = require(script:WaitForChild("Tournaments"))
local Progression = require(script:WaitForChild("Progression"))
local QuickContest = require(script:WaitForChild("QuickContest"))

-- postacie pojawiają się dopiero, gdy mapa jest gotowa
Players.CharacterAutoLoads = false

---------------------------------------------------------------------
-- GRUPY KOLIZJI: gracze nie popychają się nawzajem, skoczek nie zahacza o skocznię
---------------------------------------------------------------------
for _, g in ipairs({ "Gracze", "Skoczkowie" }) do
	pcall(function()
		PhysicsService:RegisterCollisionGroup(g)
	end)
end
PhysicsService:CollisionGroupSetCollidable("Gracze", "Gracze", false)
PhysicsService:CollisionGroupSetCollidable("Skoczkowie", "Default", false)
PhysicsService:CollisionGroupSetCollidable("Skoczkowie", "Gracze", false)
PhysicsService:CollisionGroupSetCollidable("Skoczkowie", "Skoczkowie", false)

---------------------------------------------------------------------
-- REMOTES
---------------------------------------------------------------------
local Remotes = Instance.new("Folder")
Remotes.Name = "SkiRemotes"
local function rf(name)
	local r = Instance.new("RemoteFunction")
	r.Name = name
	r.Parent = Remotes
	return r
end
local function re(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = Remotes
	return r
end
local GetState = rf("GetState")
local StartJump = rf("StartJump")
local FinishJump = rf("FinishJump")
local CancelJump = rf("CancelJump")
local BuyItem = rf("BuyItem")
local EquipItem = rf("EquipItem")
local UnlockHill = rf("UnlockHill")
local ClaimDaily = rf("ClaimDaily")
local UpgradeSkill = rf("UpgradeSkill")
local SetSetting = rf("SetSetting")
local QuickStart = rf("QuickStart")
local JumpFx = re("JumpFx")
local OpenTrainer = re("OpenTrainer")
local OpenUI = re("OpenUI")
local TourUpdate = re("TourUpdate")
local Podium = re("Podium")
local TourRegister = rf("TourRegister")
local GetTour = rf("GetTour")
local StateChanged = re("StateChanged")
local Notify = re("Notify")
local JumpEnded = re("JumpEnded")
Remotes.Parent = ReplicatedStorage

---------------------------------------------------------------------
-- ŚWIAT
---------------------------------------------------------------------
local world = WorldBuilder.Build()
Leaderboards.Init(world.Boards)

-- stan świata widoczny dla klientów (pogoda, wiatr na każdej skoczni)
local State = Instance.new("Folder")
State.Name = "SkiState"
State.Parent = ReplicatedStorage
Players.CharacterAutoLoads = true
task.spawn(function()
	for _, p in ipairs(Players:GetPlayers()) do
		if not p.Character then
			pcall(function()
				p:LoadCharacter()
			end)
		end
	end
end)

---------------------------------------------------------------------
-- STAN GRACZA
---------------------------------------------------------------------
local function notify(player, text, kind)
	if player and player.Parent then
		Notify:FireClient(player, text, kind or "info")
	end
end

local function notifyAll(text, kind)
	Notify:FireAllClients(text, kind or "info")
end

Progression.Init({
	notify = notify,
	onLevel = function(player, level, title)
		local data = DataManager.Get(player)
		if data then
			Progression.ApplyTitle(player, data)
		end
		notify(player, string.format("⭐ AWANS! Poziom %d – %s", level, title), "good")
	end,
})

local function updateLeaderstats(player, data)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		local c = Instance.new("IntValue")
		c.Name = "Monety"
		c.Parent = ls
		local r = Instance.new("NumberValue")
		r.Name = "Rekord"
		r.Parent = ls
		ls.Parent = player
	end
	ls.Monety.Value = data.Coins
	local best = 0
	for _, d in pairs(data.Best) do
		best = math.max(best, d)
	end
	ls.Rekord.Value = best
end

-- wyzwanie odblokowania skoczni: ustane skoki za K na poprzedniej skoczni (liczone przez Progression)
local function challengeProgress(data, hill)
	local c = hill.Challenge
	if not c then return nil end
	local have = (data.Stats and data.Stats["K_" .. c.Hill]) or 0
	return math.min(have, c.BeyondK), c.BeyondK
end

-- tryb Łatwy: wybór gracza ("easy"/"normal") albo automatycznie przez pierwsze skoki
local function isEasy(data)
	local d = data.Settings and data.Settings.Difficulty
	if d == "easy" then
		return true
	elseif d == "normal" then
		return false
	end
	return (data.TotalJumps or 0) < Config.Easy.AutoJumps
end

local function buildState(player)
	local data = DataManager.Get(player)
	if not data then
		return nil
	end
	local now = os.time()
	return {
		Coins = data.Coins,
		Owned = data.Owned,
		Equipped = data.Equipped,
		Hills = data.Hills,
		Best = data.Best,
		BestPoints = data.BestPoints,
		TotalJumps = data.TotalJumps,
		DailyReadyIn = math.max(0, data.LastDaily + Config.Daily.Cooldown - now),
		DailyStreak = data.DailyStreak,
		Skills = data.Skills,
		Settings = data.Settings,
		EasyActive = isEasy(data),
		Challenges = (function()
			local t = {}
			for _, h in ipairs(Config.Hills) do
				local have, need = challengeProgress(data, h)
				if have then t[h.Id] = { Have = have, Need = need, Hill = h.Challenge.Hill } end
			end
			return t
		end)(),
		Progress = Progression.State(data),
		Difficulty = (data.Settings and data.Settings.Difficulty) or "auto",
		TutorialDone = data.TutorialDone == true,
		Bought = data.Bought or {},
		WCPoints = data.WCPoints or 0,
		Podiums = data.Podiums or 0,
		Wins = data.Wins or 0,
		Passes = Monetization.GetPasses(player),
		SaveEnabled = DataManager.SavingEnabled(player),
	}
end

local refreshGear -- zdefiniowane niżej (sekcja SPRZĘT)

local function pushState(player)
	local data = DataManager.Get(player)
	if not data or not player.Parent then
		return
	end
	-- osiągnięcia zależne od stanu (nagroda dzienna, skocznie, turnieje) sprawdzamy przy każdej zmianie stanu
	Progression.Check(player, data)
	updateLeaderstats(player, data)
	refreshGear(player)
	StateChanged:FireClient(player, buildState(player))
end

local throttle = {}
local function throttled(player, key, seconds)
	throttle[player] = throttle[player] or {}
	local t = throttle[player][key]
	local now = os.clock()
	if t and now - t < seconds then
		return true
	end
	throttle[player][key] = now
	return false
end

---------------------------------------------------------------------
-- SPRZĘT NA POSTACI (narty i kask, widoczne podczas skoku)
---------------------------------------------------------------------
local function hipOffset(humanoid, hrp)
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		return 3
	end
	return humanoid.HipHeight + hrp.Size.Y / 2
end

local function setGroup(character, group)
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CollisionGroup = group
		end
	end
end

function refreshGear(player)
	local char = player.Character
	local data = DataManager.Get(player)
	if not char or not data then return end
	local gear = char:FindFirstChild("SkiGear")
	if not gear then return end
	local skis = Config.ItemsById[data.Equipped.skis]
	local helmet = Config.ItemsById[data.Equipped.helmet]
	local len = ((skis and skis.Length) or 2.5) * Config.SCALE
	local skiMat = (skis and skis.Neon) and Enum.Material.Neon or Enum.Material.SmoothPlastic
	for _, p in ipairs(gear:GetDescendants()) do
		if p:IsA("BasePart") then
			if p.Name == "NartaL" or p.Name == "NartaP" then
				p.Color = skis and skis.Color or Color3.new(1, 1, 1)
				p.Material = skiMat
				p.Size = Vector3.new(0.36, 0.12, len)
			elseif p.Name == "NartaDziob" then
				p.Color = skis and skis.Color or Color3.new(1, 1, 1)
				p.Material = skiMat
				local w = p:FindFirstChildOfClass("Weld")
				if w then w.C0 = CFrame.new(0, 0.1, -len / 2 - 0.32) * CFrame.Angles(math.rad(28), 0, 0) end
			elseif p.Name == "NartaPasek" then
				p.Color = skis and skis.Color2 or Color3.fromRGB(40, 40, 40)
				p.Size = Vector3.new(0.14, 0.13, len * 0.75)
			elseif p.Name == "Kask" then
				p.Color = helmet and helmet.Color or Color3.new(1, 1, 1)
				p.Material = (helmet and helmet.Chrome and Enum.Material.Foil)
					or (helmet and helmet.Glass and Enum.Material.Glass) or Enum.Material.SmoothPlastic
				p.Reflectance = (helmet and helmet.Chrome) and 0.5 or 0
			elseif p.Name == "KaskPas" then
				p.Color = helmet and helmet.Color2 or Color3.fromRGB(40, 40, 45)
			elseif p.Name == "ButPasek" then
				p.Color = skis and (skis.Color2 or skis.Color) or Color3.fromRGB(220, 35, 45)
			elseif p.Name == "KaskSzyba" then
				-- gogle (kosmetyka)
				local gog = Config.ItemsById[data.Equipped.goggles or "gog_0"]
				p.Color = gog and gog.Color or Color3.fromRGB(20, 25, 35)
				p.Material = (gog and gog.Mirror) and Enum.Material.Foil or Enum.Material.Glass
				p.Reflectance = (gog and gog.Mirror) and 0.6 or 0
			end
		end
	end
end

---------------------------------------------------------------------
-- KOSMETYKA: smuga w locie, efekt lądowania, emotka cieszynki (widoczne dla wszystkich)
---------------------------------------------------------------------
local function rainbowSeq()
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 60, 60)), ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 210, 50)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(70, 230, 110)), ColorSequenceKeypoint.new(0.75, Color3.fromRGB(70, 150, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(230, 90, 255)),
	})
end

local function getTrail(player)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end
	local trail = hrp:FindFirstChild("SmugaLotu")
	if not trail then
		local a0 = Instance.new("Attachment")
		a0.Name = "SmugaA"
		a0.Position = Vector3.new(0, 1.1, 0)
		a0.Parent = hrp
		local a1 = Instance.new("Attachment")
		a1.Name = "SmugaB"
		a1.Position = Vector3.new(0, -1.1, 0)
		a1.Parent = hrp
		trail = Instance.new("Trail")
		trail.Name = "SmugaLotu"
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.7
		trail.MinLength = 0.2
		trail.LightEmission = 0.5
		trail.FaceCamera = true
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
		trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) })
		trail.Enabled = false
		trail.Parent = hrp
	end
	return trail
end

local function setTrail(player, on)
	local data = DataManager.Get(player)
	local item = data and Config.ItemsById[data.Equipped.trail or "trail_none"]
	local trail = getTrail(player)
	if not trail then return end
	if not on or not item or item.Id == "trail_none" then
		trail.Enabled = false
		return
	end
	trail.Color = item.Rainbow and rainbowSeq() or ColorSequence.new(item.Color, item.Color2 or item.Color)
	trail.Enabled = true
end

local function landingFx(player)
	local data = DataManager.Get(player)
	local item = data and Config.ItemsById[data.Equipped.landfx or "landfx_none"]
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not item or item.Id == "landfx_none" or not hrp then return end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(hrp.Position)
	p.Parent = workspace
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rotation = NumberRange.new(0, 360)
	if item.Sparks or item.Fireworks then
		e.Speed = NumberRange.new(18, 34)
		e.Lifetime = NumberRange.new(0.6, 1.4)
		e.Acceleration = Vector3.new(0, -20, 0)
		e.LightEmission = 1
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
		e.Color = item.Fireworks and rainbowSeq() or ColorSequence.new(item.Color, Color3.new(1, 1, 1))
		if item.Fireworks then
			p.CFrame = CFrame.new(hrp.Position + Vector3.new(0, 18, 0))
		end
	else
		e.Speed = NumberRange.new(6, 16)
		e.Lifetime = NumberRange.new(1, 2)
		e.Drag = 1.5
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		e.Color = item.Rainbow and rainbowSeq() or ColorSequence.new(item.Color or Color3.new(1, 1, 1))
	end
	e.Parent = p
	e:Emit(item.Fireworks and 160 or 90)
	if item.Fireworks then
		task.delay(0.5, function() if e.Parent then e:Emit(140) end end)
	end
	Debris:AddItem(p, 3)
end

local function celebrateFx(player)
	local data = DataManager.Get(player)
	local item = data and Config.ItemsById[data.Equipped.celebrate or "cel_none"]
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not item or not head then return end
	local bb = Instance.new("BillboardGui")
	bb.Name = "Cieszynka"
	bb.Size = UDim2.fromOffset(90, 90)
	bb.StudsOffset = Vector3.new(0, 3, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 150
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.TextScaled = true
	l.Text = item.Emoji or "👋"
	l.Parent = bb
	bb.Parent = head
	TweenService:Create(bb, TweenInfo.new(2.2, Enum.EasingStyle.Quad), { StudsOffset = Vector3.new(0, 6, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(2.2), { TextTransparency = 1 }):Play()
	Debris:AddItem(bb, 2.4)
end

local function setGearVisible(player, visible)
	local char = player.Character
	local gear = char and char:FindFirstChild("SkiGear")
	if not gear then return end
	for _, p in ipairs(gear:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Transparency = visible and (p:GetAttribute("VisibleT") or 0) or 1
		elseif p:IsA("SurfaceGui") then
			p.Enabled = visible
		end
	end
end

-- kombinezon widoczny na postaci podczas skoku
local suitBackup = {}
local LIMBS = { "LeftArmColor3", "RightArmColor3" }
local LEGS = { "LeftLegColor3", "RightLegColor3" }

local function applySuit(player, on)
	local char = player.Character
	local data = DataManager.Get(player)
	if not char or not data then return end
	if on then
		if suitBackup[player] then return end
		local suit = Config.ItemsById[data.Equipped.suit]
		if not suit or not suit.Color then return end
		local b = { clothes = {}, char = char }
		for _, c in ipairs(char:GetChildren()) do
			-- ubrania i akcesoria awatara (włosy, czapki, ubrania 3D) zdejmujemy na czas skoku,
			-- żeby było widać kombinezon, a kask nie przenikał przez włosy
			if c:IsA("Shirt") or c:IsA("Pants") or c:IsA("ShirtGraphic") or c:IsA("Accessory") then
				table.insert(b.clothes, c)
				c.Parent = nil
			end
		end
		local bc = char:FindFirstChildOfClass("BodyColors")
		if not bc then
			bc = Instance.new("BodyColors")
			b.createdBC = bc
			bc.HeadColor3 = (char:FindFirstChild("Head") and char.Head.Color) or Color3.fromRGB(234, 184, 146)
			bc.Parent = char
		else
			b.colors = { TorsoColor3 = bc.TorsoColor3 }
			for _, k in ipairs(LIMBS) do b.colors[k] = bc[k] end
			for _, k in ipairs(LEGS) do b.colors[k] = bc[k] end
		end
		bc.TorsoColor3 = suit.Color
		for _, k in ipairs(LIMBS) do bc[k] = suit.Color3 or suit.Color end
		for _, k in ipairs(LEGS) do bc[k] = suit.Color2 or suit.Color end
		b.bc = bc
		suitBackup[player] = b
	else
		local b = suitBackup[player]
		suitBackup[player] = nil
		if not b or b.char ~= char then return end
		for _, c in ipairs(b.clothes) do
			c.Parent = char
		end
		if b.createdBC then
			b.createdBC:Destroy()
		elseif b.colors and b.bc and b.bc.Parent then
			for k, v in pairs(b.colors) do
				b.bc[k] = v
			end
		end
	end
end

local function setupCharacter(player, char)
	local hum = char:WaitForChild("Humanoid", 10)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	local head = char:WaitForChild("Head", 10)
	if not hum or not hrp or not head then return end
	setGroup(char, "Gracze")
	char.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") and d.CollisionGroup == "Default" then
			d.CollisionGroup = "Gracze"
		end
	end)

	local gear = Instance.new("Folder")
	gear.Name = "SkiGear"
	local h = hipOffset(hum, hrp)
	for _, side in ipairs({ -1, 1 }) do
		local ski = Instance.new("Part")
		ski.Name = side < 0 and "NartaL" or "NartaP"
		ski.Size = Vector3.new(0.36, 0.12, 7.5)
		ski.Massless = true
		ski.CanCollide = false
		ski.CanQuery = false
		ski.CanTouch = false
		ski.Material = Enum.Material.SmoothPlastic
		ski.Transparency = 1
		ski.CFrame = hrp.CFrame
		local w = Instance.new("Weld")
		w.Name = side < 0 and "SkiWeldL" or "SkiWeldP"
		w.Part0 = hrp
		w.Part1 = ski
		w.C0 = CFrame.new(side * 0.45, -h + 0.06, -0.6)
		w.Parent = ski
		ski.Parent = gear
		-- dziób, pasek i wiązanie (przyspawane do narty)
		local function sub(name, size, c0, color)
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.Massless = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = color or Color3.new(1, 1, 1)
			p.Transparency = 1
			p.CFrame = ski.CFrame * c0
			local sw = Instance.new("Weld")
			sw.Part0 = ski
			sw.Part1 = p
			sw.C0 = c0
			sw.Parent = p
			p.Parent = ski
			return p
		end
		sub("NartaDziob", Vector3.new(0.36, 0.1, 0.8), CFrame.new(0, 0.1, -4.1) * CFrame.Angles(math.rad(28), 0, 0))
		sub("NartaPasek", Vector3.new(0.14, 0.13, 5.5), CFrame.new(0, 0.01, 0))
		sub("NartaWiazanie", Vector3.new(0.4, 0.25, 0.9), CFrame.new(0, 0.15, 0.6), Color3.fromRGB(30, 30, 35))
	end
	local helmet = Instance.new("Part")
	helmet.Name = "Kask"
	helmet.Shape = Enum.PartType.Ball
	helmet.Size = Vector3.new(1.4, 1.4, 1.4)
	helmet.Massless = true
	helmet.CanCollide = false
	helmet.CanQuery = false
	helmet.CanTouch = false
	helmet.Material = Enum.Material.SmoothPlastic
	helmet.Transparency = 1
	helmet.CFrame = head.CFrame
	local hw = Instance.new("Weld")
	hw.Part0 = head
	hw.Part1 = helmet
	hw.C0 = CFrame.new(0, 0.22, 0.05)
	hw.Parent = helmet
	helmet.Parent = gear
	local function hpart(name, size, c0, color, mat, vt, shape)
		local p = Instance.new("Part")
		p.Name = name
		if shape then p.Shape = shape end
		p.Size = size
		p.Massless = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = mat or Enum.Material.SmoothPlastic
		p.Color = color
		p.Transparency = 1
		p:SetAttribute("VisibleT", vt or 0)
		p.CFrame = helmet.CFrame * c0
		local w2 = Instance.new("Weld")
		w2.Part0 = helmet
		w2.Part1 = p
		w2.C0 = c0
		w2.Parent = p
		p.Parent = helmet
	end
	hpart("KaskPas", Vector3.new(0.3, 1.44, 1.44), CFrame.new(0, 0.01, 0), Color3.fromRGB(40, 40, 45), nil, 0, Enum.PartType.Cylinder)
	hpart("KaskSzyba", Vector3.new(1.2, 0.45, 0.25), CFrame.new(0, -0.15, -0.62), Color3.fromRGB(20, 25, 35), Enum.Material.Glass, 0.15)
	-- buty narciarskie (R15)
	for _, footName in ipairs({ "LeftFoot", "RightFoot" }) do
		local foot = char:FindFirstChild(footName)
		if foot and foot:IsA("BasePart") then
			local boot = Instance.new("Part")
			boot.Name = "But"
			boot.Size = Vector3.new(foot.Size.X * 1.25, foot.Size.Y * 1.6, foot.Size.Z * 1.2)
			boot.Massless = true
			boot.CanCollide = false
			boot.CanQuery = false
			boot.CanTouch = false
			boot.Material = Enum.Material.SmoothPlastic
			boot.Color = Color3.fromRGB(28, 30, 36)
			boot.Transparency = 1
			boot.CFrame = foot.CFrame * CFrame.new(0, foot.Size.Y * 0.25, -foot.Size.Z * 0.05)
			local bw = Instance.new("Weld")
			bw.Part0 = foot
			bw.Part1 = boot
			bw.C0 = CFrame.new(0, foot.Size.Y * 0.25, -foot.Size.Z * 0.05)
			bw.Parent = boot
			boot.Parent = gear
			local strap = Instance.new("Part")
			strap.Name = "ButPasek"
			strap.Size = Vector3.new(boot.Size.X + 0.04, boot.Size.Y * 0.18, boot.Size.Z * 0.5)
			strap.Massless = true
			strap.CanCollide = false
			strap.CanQuery = false
			strap.CanTouch = false
			strap.Material = Enum.Material.SmoothPlastic
			strap.Color = Color3.fromRGB(220, 35, 45)
			strap.Transparency = 1
			strap.CFrame = boot.CFrame * CFrame.new(0, boot.Size.Y * 0.25, 0)
			local sw = Instance.new("Weld")
			sw.Part0 = boot
			sw.Part1 = strap
			sw.C0 = CFrame.new(0, boot.Size.Y * 0.25, 0)
			sw.Parent = strap
			strap.Parent = gear
		end
	end
	-- numer startowy (plastron) z przodu i z tyłu
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		local bibNo = tostring(math.random(1, 70))
		for _, side in ipairs({ -1, 1 }) do
			local bib = Instance.new("Part")
			bib.Name = "Plastron"
			bib.Size = Vector3.new(torso.Size.X * 0.7, torso.Size.Y * 0.62, 0.05)
			bib.Massless = true
			bib.CanCollide = false
			bib.CanQuery = false
			bib.CanTouch = false
			bib.Material = Enum.Material.Fabric
			bib.Color = Color3.fromRGB(245, 245, 248)
			bib.Transparency = 1
			local c0 = CFrame.new(0, torso.Size.Y * 0.05, side * (torso.Size.Z / 2 + 0.03))
			if side > 0 then c0 = c0 * CFrame.Angles(0, math.pi, 0) end
			bib.CFrame = torso.CFrame * c0
			local w3 = Instance.new("Weld")
			w3.Part0 = torso
			w3.Part1 = bib
			w3.C0 = c0
			w3.Parent = bib
			local sg = Instance.new("SurfaceGui")
			sg.Face = Enum.NormalId.Front
			sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			sg.PixelsPerStud = 60
			sg.Enabled = false
			sg.Parent = bib
			local bar = Instance.new("Frame")
			bar.Size = UDim2.new(1, 0, 0.22, 0)
			bar.BackgroundColor3 = Color3.fromRGB(200, 30, 45)
			bar.BorderSizePixel = 0
			bar.Parent = sg
			local bibLabel = Instance.new("TextLabel")
			bibLabel.Size = UDim2.new(1, 0, 0.74, 0)
			bibLabel.Position = UDim2.new(0, 0, 0.24, 0)
			bibLabel.BackgroundTransparency = 1
			bibLabel.Font = Enum.Font.GothamBlack
			bibLabel.TextScaled = true
			bibLabel.TextColor3 = Color3.fromRGB(20, 20, 30)
			bibLabel.Text = bibNo
			bibLabel.Parent = sg
			bib.Parent = gear
		end
	end
	gear.Parent = char
	refreshGear(player)
end

---------------------------------------------------------------------
-- GRACZE
---------------------------------------------------------------------
local sessions = {}
local ending = {}
local rng = Random.new()
local updateScreen

local function onPlayerAdded(player)
	player.CharacterAdded:Connect(function(char)
		sessions[player] = nil
		suitBackup[player] = nil
		task.spawn(setupCharacter, player, char)
		task.delay(1, function()
			local d = DataManager.Get(player)
			if d then Progression.ApplyTitle(player, d) end
		end)
	end)
	if player.Character then
		task.spawn(setupCharacter, player, player.Character)
	end
	local data = DataManager.Load(player)
	if not data then return end
	Progression.Ensure(data)
	Progression.RefreshMissions(data)
	Progression.ApplyTitle(player, data)
	pushState(player)
	refreshGear(player)
	if not DataManager.SavingEnabled(player) then
		task.delay(4, notify, player,
			"⚠ Zapis postępów niedostępny (w Studio włącz: Game Settings > Security > Enable Studio Access to API Services)",
			"warn")
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, p)
end

Players.PlayerRemoving:Connect(function(player)
	QuickContest.Cancel(player)
	sessions[player] = nil
	throttle[player] = nil
	suitBackup[player] = nil
	DataManager.Release(player)
end)

Monetization.Init(DataManager, pushState, notify)

---------------------------------------------------------------------
-- REMOTE: STAN
---------------------------------------------------------------------
GetState.OnServerInvoke = function(player)
	DataManager.WaitFor(player, 20)
	return buildState(player)
end

---------------------------------------------------------------------
-- TELEBIM
---------------------------------------------------------------------
updateScreen = function(hillId, player, res, gate)
	local sc = world.Screens and world.Screens[hillId]
	if not sc then return end
	sc.Name.Text = player.DisplayName
	sc.Dist.Text = string.format("%.1f m", res.Distance)
	sc.Info.Text = string.format("%s  •  belka %d  •  wiatr %+.1f m/s", res.LandingName, gate, res.Wind or 0)
	sc.Points.Text = string.format("%.1f pkt", res.Total)
end

---------------------------------------------------------------------
-- REMOTE: SKOKI
---------------------------------------------------------------------
local function num(v, lo, hi, default)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then
		return default
	end
	return math.clamp(v, lo, hi)
end

local VALID_LANDING = { telemark = true, two = true, hand = true, fall = true }

StartJump.OnServerInvoke = function(player, hillId, mode)
	if throttled(player, "start", 1) then
		return { ok = false, msg = "Chwileczkę..." }
	end
	local data = DataManager.Get(player)
	if not data then
		return { ok = false, msg = "Wczytywanie danych..." }
	end
	local hill = type(hillId) == "string" and Config.HillsById[hillId]
	if not hill then
		return { ok = false, msg = "Nieznana skocznia" }
	end
	local isArena = hillId == "ARENA"
	if not isArena and not data.Hills[hillId] then
		return { ok = false, msg = "Ta skocznia jest zablokowana" }
	end
	local tourRound
	if mode == "tour" then
		if not isArena then
			return { ok = false, msg = "Konkurs odbywa się na arenie Pucharu Świata" }
		end
		local why
		tourRound, why = Tournaments.CanJump(player)
		if not tourRound then
			return { ok = false, msg = why }
		end
	end
	local s = sessions[player]
	if s and os.clock() - s.t0 < 90 then
		return { ok = false, msg = "Już jesteś w trakcie skoku" }
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return { ok = false, msg = "Poczekaj na odrodzenie" }
	end

	local weather = Config.WeathersById[State:GetAttribute("Weather")] or Config.Weathers[1]
	local wind = State:GetAttribute("Wind_" .. hillId) or 0
	local gust = isArena and (State:GetAttribute("Gust_ARENA") or 1) or weather.GustMul
	local stats = Config.GetStats(data.Equipped, data.Skills)
	local gate = State:GetAttribute("Gate_" .. hillId) or Config.Gates.Base
	local temp = isArena and (State:GetAttribute("Temp_ARENA") or -5) or (State:GetAttribute("Temp") or -5)
	local maxD = Physics.MaxDistance(hillId, stats, wind + 0.6 * gust, gate, temp) * 1.05 + 3
	local id = HttpService:GenerateGUID(false)
	-- tryb Łatwy nie obowiązuje w turnieju; samouczek tylko przy pierwszym skoku na K-60
	local quickRound
	if mode == "quick" then
		local why
		quickRound, why = QuickContest.CanJump(player, hillId)
		if not quickRound then
			return { ok = false, msg = why }
		end
	end
	-- w konkursach (PŚ i szybki konkurs) zawsze tryb Normalny
	local easy = mode ~= "tour" and mode ~= "quick" and isEasy(data)
	local tutorial = mode ~= "tour" and mode ~= "quick" and not data.TutorialDone and (data.TotalJumps or 0) == 0
		and hillId == Config.Tutorial.HillId
	sessions[player] = {
		id = id, hillId = hillId, t0 = os.clock(), wind = wind, maxD = maxD, gate = gate, tour = tourRound,
		easy = easy, tutorial = tutorial, quick = quickRound,
	}
	ending[player] = nil
	setGearVisible(player, true)
	applySuit(player, true)

	local profile = HillProfile.Get(hillId)
	local sx, sy = profile:InrunAt(0)
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(profile:ToWorld(sx, sy))
		end)
	end)
	return {
		ok = true, jumpId = id, wind = wind, gust = gust, weather = weather.Id, stats = stats,
		gate = gate, temp = temp, side = State:GetAttribute("Side_" .. hillId) or 0,
		tour = tourRound, venue = isArena and State:GetAttribute("ArenaVenue") or nil,
		easy = easy, tutorial = tutorial, quick = quickRound,
	}
end

local fxThrottle = {}
Players.PlayerRemoving:Connect(function(player)
	fxThrottle[player] = nil
end)
JumpFx.OnServerEvent:Connect(function(player, kind, on)
	local now = os.clock()
	local key = tostring(kind)
	fxThrottle[player] = fxThrottle[player] or {}
	if now - (fxThrottle[player][key] or 0) < 0.5 then return end
	fxThrottle[player][key] = now
	-- tylko w trakcie skoku (albo tuż po nim – cieszynka na wybiegu)
	if kind == "trail" then
		if sessions[player] then setTrail(player, on == true) end
	elseif kind == "land" then
		if sessions[player] then landingFx(player) end
	elseif kind == "celebrate" then
		if ending[player] then celebrateFx(player) end
	end
end)

JumpEnded.OnServerEvent:Connect(function(player)
	setTrail(player, false)
	if sessions[player] then return end
	ending[player] = nil
	setGearVisible(player, false)
	applySuit(player, false)
end)

CancelJump.OnServerInvoke = function(player)
	sessions[player] = nil
	setTrail(player, false)
	setGearVisible(player, false)
	applySuit(player, false)
	return true
end

FinishJump.OnServerInvoke = function(player, payload)
	local s = sessions[player]
	if not s or type(payload) ~= "table" or payload.jumpId ~= s.id then
		return { ok = false, msg = "Brak aktywnego skoku" }
	end
	sessions[player] = nil
	-- sprzęt i kombinezon zostają na wybieg, cutscenkę i powtórkę;
	-- zdejmujemy je, gdy klient zgłosi koniec skoku (JumpEnded) albo po 60 s
	local token = {}
	ending[player] = token
	task.delay(60, function()
		if ending[player] == token and not sessions[player] then
			ending[player] = nil
			setGearVisible(player, false)
			applySuit(player, false)
		end
	end)
	local data = DataManager.Get(player)
	if not data then
		return { ok = false }
	end
	if os.clock() - s.t0 < 3 then
		return { ok = false, msg = "Nieprawidłowy skok" }
	end

	local hill = Config.HillsById[s.hillId]
	local landing = VALID_LANDING[payload.landing] and payload.landing or "two"
	local jump = {
		distance = num(payload.distance, 0, s.maxD, 0),
		landing = landing,
		takeoffQ = num(payload.takeoffQ, 0, 1, 0),
		balAvg = num(payload.balAvg, 0, 1, 0.5),
		balMax = num(payload.balMax, 0, 2, 1),
		wind = s.wind,
		gate = s.gate,
	}
	local res = Scoring.Compute(hill, jump, rng)

	local R = Config.Rewards
	local mult = Monetization.CoinMultiplier(player)
	local coins = res.Total * R.PointsToCoins * hill.CoinMult
	if landing == "fall" then
		coins *= R.FallMultiplier
	elseif res.Distance >= hill.K then
		coins *= 1 + R.KPointBonus
	end
	coins = math.max(R.MinCoins, math.floor(coins * mult))

	local bestKey = s.hillId == "ARENA" and ("V_" .. tostring(State:GetAttribute("ArenaVenue") or "?")) or s.hillId
	local prevBest = data.Best[bestKey] or 0
	local record = landing ~= "fall" and res.Distance > prevBest
	local bonus = 0
	if record then
		data.Best[bestKey] = res.Distance
		if prevBest > 0 then
			bonus = R.RecordBonus * math.min(hill.Order, 4)
		end
		-- skoki w trybie Łatwym nie trafiają do rankingów
		if s.hillId ~= "ARENA" and not s.easy then
			Leaderboards.Submit(player, s.hillId, res.Distance)
		end
	end
	if res.Total > (data.BestPoints[s.hillId] or 0) then
		data.BestPoints[s.hillId] = res.Total
	end
	data.Coins += coins + bonus
	-- nagroda za samouczek: tylko raz, decyduje serwer
	local tutorialReward = 0
	if s.tutorial and not data.TutorialDone then
		data.TutorialDone = true
		tutorialReward = Config.Tutorial.Reward
		data.Coins += tutorialReward
	end
	data.TotalJumps += 1
	-- misje, osiągnięcia i XP – tylko z danych zweryfikowanych przez serwer
	local prog = Progression.OnJump(player, data, {
		hillId = s.hillId, distance = res.Distance, landing = landing, takeoffQ = jump.takeoffQ,
		points = res.Total, style = res.StylePoints, K = hill.K, HS = hill.HS, tour = s.tour,
	})
	-- wyzwania: odblokowanie skoczni za darmo
	for _, h in ipairs(Config.Hills) do
		local have, need = challengeProgress(data, h)
		if have and not data.Hills[h.Id] and have >= need and data.Hills[h.Challenge.Hill] then
			data.Hills[h.Id] = true
			prog.unlocked = prog.unlocked or {}
			table.insert(prog.unlocked, h.Name .. " K-" .. h.K)
			notify(player, "🔓 Wyzwanie wykonane! Odblokowano: " .. h.Name .. " K-" .. h.K .. " 🎉", "good")
		end
	end
	prog.info = Progression.State(data)
	-- szybki konkurs: wynik liczy serwer (boty, miejsce, nagroda)
	if s.quick then
		res.Quick = QuickContest.Record(player, data, s.quick, res.Distance, res.Total)
	end
	DataManager.MarkDirty(player)
	pushState(player)

	updateScreen(s.hillId, player, res, s.gate)
	if s.tour then
		local place, count = Tournaments.RecordJump(player, s.tour, res.Distance, res.Total)
		res.TourRound = s.tour
		res.TourPlace = place
		res.TourCount = count
	end
	res.Coins = coins
	res.RecordBonus = bonus
	res.NewRecord = record
	res.PrevBest = prevBest
	res.Multiplier = mult
	res.Wind = s.wind
	res.HillId = s.hillId
	res.Easy = s.easy
	res.TutorialReward = tutorialReward
	res.Progress = prog
	return { ok = true, result = res }
end

---------------------------------------------------------------------
-- REMOTE: SKLEP
---------------------------------------------------------------------
local function canUseVip(player, item)
	return not item.VipOnly or Monetization.HasPass(player, "VIP")
end

BuyItem.OnServerInvoke = function(player, itemId)
	if throttled(player, "shop", 0.3) then return { ok = false } end
	local data = DataManager.Get(player)
	local item = type(itemId) == "string" and Config.ItemsById[itemId]
	if not data or not item then
		return { ok = false, msg = "Nieznany przedmiot" }
	end
	if not canUseVip(player, item) then
		return { ok = false, msg = "Ten przedmiot wymaga VIP", needVip = true }
	end
	if item.RobuxOnly and not data.Owned[itemId] then
		return { ok = false, msg = "Ten przedmiot kupisz w sklepie Robux 💎", needRobux = true }
	end
	if not data.Owned[itemId] then
		if data.Coins < item.Price then
			return { ok = false, msg = "Za mało monet" }
		end
		data.Coins -= item.Price
		data.Owned[itemId] = true
	end
	data.Equipped[item.Category] = itemId
	DataManager.MarkDirty(player)
	refreshGear(player)
	pushState(player)
	return { ok = true }
end

EquipItem.OnServerInvoke = function(player, itemId)
	if throttled(player, "shop", 0.2) then return { ok = false } end
	local data = DataManager.Get(player)
	local item = type(itemId) == "string" and Config.ItemsById[itemId]
	if not data or not item then return { ok = false } end
	local owned = data.Owned[itemId] or (item.VipOnly and Monetization.HasPass(player, "VIP"))
	if not owned then
		return { ok = false, msg = "Najpierw kup ten przedmiot" }
	end
	data.Equipped[item.Category] = itemId
	DataManager.MarkDirty(player)
	refreshGear(player)
	pushState(player)
	return { ok = true }
end

UnlockHill.OnServerInvoke = function(player, hillId)
	if throttled(player, "shop", 0.3) then return { ok = false } end
	local data = DataManager.Get(player)
	local hill = type(hillId) == "string" and Config.HillsById[hillId]
	if not data or not hill then return { ok = false } end
	if data.Hills[hillId] then return { ok = true } end
	if data.Coins < hill.Price then
		return { ok = false, msg = "Za mało monet" }
	end
	data.Coins -= hill.Price
	data.Hills[hillId] = true
	DataManager.MarkDirty(player)
	DataManager.SaveNow(player)
	pushState(player)
	notify(player, "Odblokowano: " .. hill.Name .. " K-" .. hill.K .. " 🎉", "good")
	return { ok = true }
end

ClaimDaily.OnServerInvoke = function(player)
	if throttled(player, "daily", 1) then return { ok = false } end
	local data = DataManager.Get(player)
	if not data then return { ok = false } end
	local now = os.time()
	local D = Config.Daily
	if now - data.LastDaily < D.Cooldown then
		return { ok = false, msg = "Nagroda jeszcze niedostępna" }
	end
	if now - data.LastDaily > D.Expire then
		data.DailyStreak = 1
	else
		data.DailyStreak = math.min(data.DailyStreak + 1, D.MaxStreak)
	end
	local reward = D.Base + D.PerStreak * (data.DailyStreak - 1)
	data.LastDaily = now
	data.Coins += reward
	DataManager.MarkDirty(player)
	DataManager.SaveNow(player)
	pushState(player)
	return { ok = true, reward = reward, streak = data.DailyStreak }
end

---------------------------------------------------------------------
-- REMOTE: TRENER I USTAWIENIA
---------------------------------------------------------------------
UpgradeSkill.OnServerInvoke = function(player, skillId)
	if throttled(player, "skill", 0.3) then return { ok = false } end
	local data = DataManager.Get(player)
	local skill = type(skillId) == "string" and Config.SkillsById[skillId]
	if not data or not skill then
		return { ok = false, msg = "Nieznana umiejętność" }
	end
	local lvl = data.Skills[skillId] or 0
	if lvl >= Config.MaxSkillLevel then
		return { ok = false, msg = "Maksymalny poziom!" }
	end
	local cost = skill.Costs[lvl + 1]
	if data.Coins < cost then
		return { ok = false, msg = "Za mało monet" }
	end
	data.Coins -= cost
	data.Skills[skillId] = lvl + 1
	DataManager.MarkDirty(player)
	pushState(player)
	return { ok = true, level = lvl + 1 }
end

local VALID_CAMERA = { behind = true, first = true, tv = true }
local VALID_DIFFICULTY = { easy = true, normal = true }
SetSetting.OnServerInvoke = function(player, key, value)
	local data = DataManager.Get(player)
	if not data then return false end
	if key == "Music" and type(value) == "boolean" then
		data.Settings.Music = value
		DataManager.MarkDirty(player)
		return true
	end
	if key == "Difficulty" and VALID_DIFFICULTY[value] then
		data.Settings.Difficulty = value
		DataManager.MarkDirty(player)
		pushState(player)
		return true
	end
	if key == "Camera" and VALID_CAMERA[value] then
		data.Settings.Camera = value
		DataManager.MarkDirty(player)
		return true
	end
	return false
end

---------------------------------------------------------------------
-- TRENER (postać w lobby)
---------------------------------------------------------------------
task.spawn(function()
	local ok, npc = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor = Color3.fromRGB(234, 184, 146)
		desc.LeftArmColor = Color3.fromRGB(200, 30, 45)
		desc.RightArmColor = Color3.fromRGB(200, 30, 45)
		desc.TorsoColor = Color3.fromRGB(200, 30, 45)
		desc.LeftLegColor = Color3.fromRGB(30, 30, 40)
		desc.RightLegColor = Color3.fromRGB(30, 30, 40)
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	local root
	if ok and npc then
		npc.Name = "Trener Adam"
		npc:PivotTo(world.TrainerCFrame)
		npc.Parent = workspace
		root = npc:WaitForChild("HumanoidRootPart")
		root.Anchored = true
		local hum = npc:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayName = "Trener Adam"
			hum.NameDisplayDistance = 60
		end
	else
		warn("[SkiServer] Nie udało się stworzyć postaci trenera: " .. tostring(npc))
		root = Instance.new("Part")
		root.Name = "Trener"
		root.Anchored = true
		root.Size = Vector3.new(2, 6, 2)
		root.Color = Color3.fromRGB(200, 30, 45)
		root.CFrame = world.TrainerCFrame
		root.Parent = workspace
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Trenuj"
	prompt.ObjectText = "Trener Adam"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	prompt.Triggered:Connect(function(p)
		OpenTrainer:FireClient(p)
	end)
end)

---------------------------------------------------------------------
-- POGODA
---------------------------------------------------------------------
local currentWeather = Config.Weathers[1]

local function applyWeather(w, instant)
	currentWeather = w
	State:SetAttribute("Weather", w.Id)
	State:SetAttribute("Temp", w.Temp or -5)
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		TweenService:Create(clouds, TweenInfo.new(instant and 0 or 20), { Cover = w.CloudCover or 0.4, Density = w.CloudDensity or 0.3 }):Play()
	end
	local info = TweenInfo.new(instant and 0 or 20, Enum.EasingStyle.Sine)
	TweenService:Create(Lighting, info, { ClockTime = w.ClockTime, Brightness = w.Brightness }):Play()
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm then
		TweenService:Create(atm, info, { Density = w.Density, Haze = w.Haze, Color = w.AtmColor }):Play()
	end
	for _, head in ipairs(CollectionService:GetTagged("Lampa")) do
		local light = head:FindFirstChildWhichIsA("Light")
		if light then light.Enabled = w.Lamps end
		head.Material = w.Lamps and Enum.Material.Neon or Enum.Material.SmoothPlastic
		head.Color = w.Lamps and Color3.fromRGB(255, 245, 215) or Color3.fromRGB(90, 90, 95)
	end
	if not instant then
		notifyAll(string.format("%s Zmiana pogody: %s", w.Icon, w.Name), "info")
	end
end

applyWeather(currentWeather, true)
task.spawn(function()
	while true do
		task.wait(rng:NextNumber(Config.WeatherInterval[1], Config.WeatherInterval[2]))
		while Tournaments.IsCompetitionPhase() do
			task.wait(10) -- w trakcie konkursu pogoda się nie zmienia
		end
		local options = {}
		for _, w in ipairs(Config.Weathers) do
			if w ~= currentWeather then table.insert(options, w) end
		end
		applyWeather(options[rng:NextInteger(1, #options)], false)
	end
end)

---------------------------------------------------------------------
-- WIATR NA ŻYWO (zmienia się płynnie na każdej skoczni)
---------------------------------------------------------------------
local windBase = {}
local sideBase = {}
for _, hill in ipairs(Config.Hills) do
	windBase[hill.Id] = rng:NextNumber(hill.WindMin, hill.WindMax)
end
task.spawn(function()
	while true do
		for _, hill in ipairs(Config.Hills) do
			local b = windBase[hill.Id] + rng:NextNumber(-0.12, 0.12)
			b = math.clamp(b, hill.WindMin, hill.WindMax)
			windBase[hill.Id] = b
			local w = math.floor(b * currentWeather.WindMul * 10 + 0.5) / 10
			State:SetAttribute("Wind_" .. hill.Id, w)
			-- boczny wiatr (spycha z równowagi)
			local side = math.clamp((sideBase[hill.Id] or 0) + rng:NextNumber(-0.08, 0.08), -1.2, 1.2)
			sideBase[hill.Id] = side
			State:SetAttribute("Side_" .. hill.Id, math.floor(side * currentWeather.GustMul * 10 + 0.5) / 10)
		end
		-- arena Pucharu Świata: wiatr typowy dla obiektu
		local arena = Config.HillsById.ARENA
		if arena then
			local b = math.clamp((windBase.ARENA or (arena.WindMin + arena.WindMax) / 2) + rng:NextNumber(-0.12, 0.12), arena.WindMin, arena.WindMax)
			windBase.ARENA = b
			State:SetAttribute("Wind_ARENA", math.floor(b * 10 + 0.5) / 10)
			local g = State:GetAttribute("Gust_ARENA") or 1
			local side = math.clamp((sideBase.ARENA or 0) + rng:NextNumber(-0.08, 0.08), -1.2, 1.2)
			sideBase.ARENA = side
			State:SetAttribute("Side_ARENA", math.floor(side * g * 10 + 0.5) / 10)
		end
		task.wait(0.5)
	end
end)

---------------------------------------------------------------------
-- JURY: wybór belki startowej (jak w Pucharze Świata)
-- belka ustawiana tak, by bardzo dobry skoczek nie przekroczył HS przy obecnym wietrze
---------------------------------------------------------------------
local REF_STATS = Config.GetStats(
	{ skis = "skis_2", suit = "suit_2", wax = "wax_2", boots = "boots_2", helmet = "helmet_0" },
	{ takeoff = 2, balance = 2, flight = 2, landing = 2 }
)

local function idealGate(hill)
	local gustMul = hill.IsArena and (State:GetAttribute("Gust_ARENA") or 1) or currentWeather.GustMul
	local wind = (State:GetAttribute("Wind_" .. hill.Id) or 0) + 0.3 * gustMul
	local temp = hill.IsArena and (State:GetAttribute("Temp_ARENA") or -5) or (State:GetAttribute("Temp") or -5)
	local limit = hill.HS * 0.98
	local lo, hi = 1, Config.Gates.Count
	if Physics.SimulateJump(hill.Id, REF_STATS, wind, 1, 0.6, lo, temp) > limit then
		return 1
	end
	while lo < hi do
		local mid = math.ceil((lo + hi) / 2)
		if Physics.SimulateJump(hill.Id, REF_STATS, wind, 1, 0.6, mid, temp) <= limit then
			lo = mid
		else
			hi = mid - 1
		end
	end
	return lo
end

for _, hill in ipairs(Config.Hills) do
	State:SetAttribute("Gate_" .. hill.Id, idealGate(hill))
end
task.spawn(function()
	while true do
		task.wait(Config.Gates.Interval)
		for _, hill in ipairs(Config.Hills) do
			local cur = State:GetAttribute("Gate_" .. hill.Id) or Config.Gates.Base
			local target = idealGate(hill)
			local step = math.clamp(target - cur, -Config.Gates.MaxStep, Config.Gates.MaxStep)
			if step ~= 0 then
				State:SetAttribute("Gate_" .. hill.Id, cur + step)
			end
			task.wait(0.2)
		end
	end
end)

---------------------------------------------------------------------
-- TURNIEJE PUCHARU ŚWIATA
---------------------------------------------------------------------
local function podiumCeremony(top, venue)
	local spots = world.ArenaPodium and world.ArenaPodium() or {}
	for place, info in pairs(top) do
		local p = Players:GetPlayerByUserId(info.UserId)
		local char = p and p.Character
		if char and spots[place] and not sessions[p] then
			pcall(function()
				char:PivotTo(spots[place])
			end)
		end
	end
	Podium:FireAllClients(top, venue.Id)
end

TourRegister.OnServerInvoke = function(player)
	if throttled(player, "tour", 0.5) then return { ok = false } end
	return Tournaments.Register(player)
end
GetTour.OnServerInvoke = function()
	return Tournaments.Snapshot()
end

Leaderboards.RegisterBoard("PucharSwiata_S1", world.WCBoard, function(v)
	return string.format("%d pkt", v)
end)

QuickContest.Init({
	State = State,
	BotJump = Tournaments.BotJump,
	LevelOf = function(d)
		return (Progression.LevelInfo(d.XP or 0))
	end,
})

QuickStart.OnServerInvoke = function(player, hillId)
	if throttled(player, "quick", 1) then return { ok = false, msg = "Chwileczkę..." } end
	local data = DataManager.Get(player)
	if not data then return { ok = false, msg = "Wczytywanie danych..." } end
	if sessions[player] then return { ok = false, msg = "Już jesteś w trakcie skoku" } end
	-- powrót do trwającego konkursu (bez zużywania limitu)
	if hillId == "resume" then
		local snap = QuickContest.Snapshot(player)
		if snap then return { ok = true, contest = snap } end
		return { ok = false, msg = "Nie masz trwającego konkursu" }
	end
	local res = QuickContest.Start(player, data, hillId)
	if res.ok then DataManager.MarkDirty(player) end
	return res
end

Tournaments.Init({
	State = State,
	DataManager = DataManager,
	Monetization = Monetization,
	RefStats = REF_STATS,
	IdealGate = idealGate,
	TourUpdate = TourUpdate,
	pushState = pushState,
	notify = notify,
	OnTourResult = function(player, data)
		Progression.OnTour(player, data)
	end,
	notifyAll = notifyAll,
	BuildArena = function(venue)
		WorldBuilder.BuildArena(venue, world)
	end,
	Podium = podiumCeremony,
	SubmitWC = function(player, total)
		Leaderboards.SubmitRaw("PucharSwiata_S1", player, total)
	end,
	SetWeatherFor = function(venue)
		local w
		if venue.Night then
			w = Config.WeathersById.night
		else
			w = (venue.Temp <= -10) and Config.WeathersById.cloudy or Config.WeathersById.sun
		end
		if w then
			applyWeather(w, w == currentWeather) -- ponowne zastosowanie włącza też nowe reflektory areny
		end
	end,
})

-- budynki w lobby otwierają okna interfejsu
for _, prompt in ipairs(CollectionService:GetTagged("LobbyPrompt")) do
	prompt.Triggered:Connect(function(p)
		OpenUI:FireClient(p, prompt:GetAttribute("OpenUI"))
	end)
end

print("[SkiServer] Gra Skoki Narciarskie gotowa ⛷")
