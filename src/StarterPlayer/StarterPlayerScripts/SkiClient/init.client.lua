--[[
	SkiClient (LocalScript)  –  StarterPlayer > StarterPlayerScripts > SkiClient
	Start klienta: interfejs, kontroler skoku, synchronizacja stanu, padający śnieg.
	Moduły-dzieci: UI, JumpController.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("SkiRemotes")
local SkiState = ReplicatedStorage:WaitForChild("SkiState")
local Config = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Config"))
local Venues = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Venues"))
local HillProfile = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("HillProfile"))

-- arena Pucharu Świata: ta sama konfiguracja co na serwerze (obiekt + długość rozbiegu)
local function syncArena()
	local v = Venues.ById[SkiState:GetAttribute("ArenaVenue") or ""]
	local e1 = SkiState:GetAttribute("ArenaE1")
	if v and e1 then
		Config.HillsById.ARENA = Venues.HillConfig(v, e1)
		HillProfile.Invalidate("ARENA")
	end
end
SkiState:GetAttributeChangedSignal("ArenaVenue"):Connect(syncArena)
SkiState:GetAttributeChangedSignal("ArenaE1"):Connect(syncArena)
syncArena()
local UI = require(script:WaitForChild("UI"))
local JumpController = require(script:WaitForChild("JumpController"))
local Sfx = require(script:WaitForChild("Sfx"))

UI.Init(remotes, {
	onJump = function(hillId, mode)
		if hillId == "ARENA" then
			syncArena()
			if not Config.HillsById.ARENA then
				UI.Notify("Arena jest jeszcze przygotowywana – spróbuj za chwilę", "warn")
				return
			end
		end
		JumpController.Start(hillId, mode)
	end,
	onCycleCamera = function()
		JumpController.CycleCamera()
	end,
	musicAvailable = function()
		return Sfx.MusicAvailable()
	end,
	onToggleMusic = function()
		local on = not Sfx.IsMusicOn()
		Sfx.SetMusicOn(on)
		task.spawn(function()
			pcall(function()
				remotes.SetSetting:InvokeServer("Music", on)
			end)
		end)
		return on
	end,
	onCoinSound = function()
		Sfx.Play("Coins")
	end,
	onQuick = function(hillId)
		local ok, r = pcall(function()
			return remotes.QuickStart:InvokeServer(hillId)
		end)
		if ok and r and r.ok then
			UI.ShowQuick(r.contest)
		else
			UI.Notify(ok and r and r.msg or "Nie udało się rozpocząć konkursu", "warn")
		end
	end,
})
JumpController.Init(UI, remotes)

local cameraLoaded = false
local musicLoaded = false
local function onState(state)
	UI.SetState(state)
	if not musicLoaded and state and state.Settings then
		musicLoaded = true
		Sfx.SetMusicOn(state.Settings.Music ~= false)
		Sfx.InitMusic()
	end
	if not cameraLoaded and state and state.Settings and state.Settings.Camera then
		cameraLoaded = true
		JumpController.SetCameraMode(state.Settings.Camera, false)
	end
end

remotes:WaitForChild("StateChanged").OnClientEvent:Connect(onState)
remotes:WaitForChild("TourUpdate").OnClientEvent:Connect(function(snap)
	UI.SetTour(snap)
end)
remotes:WaitForChild("Podium").OnClientEvent:Connect(function(top, venueId)
	UI.ShowPodium(top, venueId)
end)
remotes:WaitForChild("OpenUI").OnClientEvent:Connect(function(name)
	if not JumpController.IsJumping() and type(name) == "string" then
		UI.ShowModal(name)
	end
end)
task.spawn(function()
	local ok, snap = pcall(function()
		return remotes:WaitForChild("GetTour"):InvokeServer()
	end)
	if ok and snap then
		UI.SetTour(snap)
	end
end)

-- ekran w hali Centrum PŚ (aktualizowany lokalnie)
task.spawn(function()
	local screen
	while not screen do
		local w = workspace:FindFirstChild("SkiWorld")
		local lobby = w and w:FindFirstChild("Lobby")
		screen = lobby and lobby:FindFirstChild("EkranPS")
		task.wait(1)
	end
	local sg = screen:WaitForChild("SurfaceGui")
	while screen.Parent do
		local labels = {}
		for _, c in ipairs(sg:GetChildren()) do
			if c:IsA("TextLabel") then labels[c.LayoutOrder] = c end
		end
		local v = Venues.ById[SkiState:GetAttribute("ArenaVenue") or ""]
		local ph = SkiState:GetAttribute("TourPhase")
		local left = math.max(0, (SkiState:GetAttribute("TourPhaseEnd") or 0) - workspace:GetServerTimeNow())
		local phaseName = "—"
		for _, p in ipairs(Venues.Schedule.Phases) do
			if p.Id == ph then phaseName = p.Name end
		end
		if v and labels[2] then
			labels[2].Text = v.Flag .. " " .. v.Place:upper()
			labels[3].Text = string.format("%s • HS %d", v.Hill, v.HS)
			labels[4].Text = string.format("%s  %02d:%02d", phaseName, math.floor(left) // 60, math.floor(left) % 60)
		end
		task.wait(1)
	end
end)

remotes:WaitForChild("OpenTrainer").OnClientEvent:Connect(function()
	if not JumpController.IsJumping() then
		UI.ShowModal("Trainer")
	end
end)

-- klawisz C zmienia kamerę także w lobby (ustawienie na następny skok)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or JumpController.IsJumping() then return end
	if input.KeyCode == Enum.KeyCode.C then
		JumpController.CycleCamera()
	end
end)
remotes:WaitForChild("Notify").OnClientEvent:Connect(function(text, kind)
	UI.Notify(text, kind)
end)

task.spawn(function()
	local state
	for _ = 1, 5 do
		local ok, r = pcall(function()
			return remotes:WaitForChild("GetState"):InvokeServer()
		end)
		if ok and r then
			state = r
			break
		end
		task.wait(2)
	end
	if state then
		onState(state)
		if state.TotalJumps == 0 then
			UI.Notify("Witaj na skoczni! Kliknij ⛷ SKACZ, a potem ❓ JAK GRAĆ", "good")
		end
	end
end)

-- padający śnieg wokół kamery (tylko lokalnie)
local snow = Instance.new("Part")
snow.Name = "Snieg"
snow.Anchored = true
snow.CanCollide = false
snow.CanQuery = false
snow.CanTouch = false
snow.Transparency = 1
snow.Size = Vector3.new(160, 1, 160)
snow.Parent = workspace.CurrentCamera
local emitter = Instance.new("ParticleEmitter")
emitter.EmissionDirection = Enum.NormalId.Bottom
emitter.Rate = 90
emitter.Lifetime = NumberRange.new(5, 8)
emitter.Speed = NumberRange.new(6, 10)
emitter.SpreadAngle = Vector2.new(15, 15)
emitter.Size = NumberSequence.new(0.22)
emitter.Color = ColorSequence.new(Color3.new(1, 1, 1))
emitter.LightEmission = 0.4
emitter.Transparency = NumberSequence.new(0.15)
emitter.Acceleration = Vector3.new(1.5, 0, 0.5)
emitter.Parent = snow

RunService.RenderStepped:Connect(function()
	local cam = workspace.CurrentCamera
	if cam then
		snow.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 45, 0))
	end
end)

-- pogoda: ikona w menu i intensywność śniegu
local function onWeather()
	local w = Config.WeathersById[SkiState:GetAttribute("Weather") or ""] or Config.Weathers[1]
	UI.SetWeather(w)
	emitter.Rate = w.Snow
	emitter.Speed = NumberRange.new(6 + w.GustMul * 3, 10 + w.GustMul * 6)
	emitter.Acceleration = Vector3.new(1.5 * w.GustMul * 3, 0, 0.5 * w.GustMul)
end
SkiState:GetAttributeChangedSignal("Weather"):Connect(onWeather)
onWeather()

-- wiatr na żywo w oknie wyboru skoczni
task.spawn(function()
	while true do
		local st = UI.GetState()
		if st then
			for _, id in ipairs({ "K60", "K95", "K125", "K200", "ARENA" }) do
				local lbl = UI.GetHillWindLabel and UI.GetHillWindLabel(id)
				if lbl then
					local txt, col = UI.WindText(SkiState:GetAttribute("Wind_" .. id) or 0)
					lbl.Text = txt
					lbl.TextColor3 = col
				end
			end
		end
		task.wait(0.5)
	end
end)

-- flagi wiatru na skoczniach (animowane lokalnie)
local flags = {}
local function addFlag(f)
	table.insert(flags, { part = f, pivot = f:GetAttribute("Pivot"), hill = f:GetAttribute("HillId"), seed = math.random() * 10 })
end
for _, f in ipairs(CollectionService:GetTagged("WiatrFlaga")) do addFlag(f) end
CollectionService:GetInstanceAddedSignal("WiatrFlaga"):Connect(addFlag)

local flagAcc = 0
RunService.Heartbeat:Connect(function(dt)
	flagAcc += dt
	if flagAcc < 1 / 30 then return end
	flagAcc = 0
	local t = os.clock()
	local w = Config.WeathersById[SkiState:GetAttribute("Weather") or ""] or Config.Weathers[1]
	for _, fl in ipairs(flags) do
		local part, pivot = fl.part, fl.pivot
		if part.Parent and pivot then
			local wind = SkiState:GetAttribute("Wind_" .. fl.hill) or 0
			local strength = math.clamp(math.abs(wind) / 2.2 + 0.1 * w.GustMul, 0.08, 1)
			local dirX = wind >= 0 and -1 or 1 -- wiatr pod narty wieje pod górę skoczni
			local theta = math.rad(12 + 76 * strength) + math.sin(t * 6 + fl.seed) * 0.08 * strength
			local v = Vector3.new(math.sin(theta) * dirX, -math.cos(theta), 0)
			local half = part.Size.X / 2
			local center = pivot + v * half
			local cf = CFrame.fromMatrix(center, v, Vector3.new(-v.Y, v.X, 0))
			part.CFrame = cf * CFrame.Angles(math.sin(t * 9 + fl.seed) * 0.25 * strength, 0, 0)
		end
	end
end)
