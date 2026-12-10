--[[
	Commentator (ModuleScript)  –  StarterPlayerScripts > SkiClient > Commentator
	Komentator na żywo: krótkie komentarze napisami (z efektem pisania) do każdego
	etapu skoku. Jeśli w Config.Commentator.Sounds wpiszesz ID nagrań, komentator
	będzie też mówił.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Config"))

local player = Players.LocalPlayer
local Commentator = {}

local LINES = {
	start = {
		"{name} na belce startowej. Wiatr {wind}.",
		"Przed nami {name}! Sprawdźmy, na co go dziś stać.",
		"Zielone światło dla {name}. Cisza na trybunach...",
		"{name} poprawia gogle... warunki: {weather}.",
	},
	inrun = {
		"Rusza! Dobra pozycja najazdowa.",
		"Nabiera prędkości... zbliża się do progu!",
		"Ładnie złożony na rozbiegu.",
	},
	takeoffPerfect = {
		"Fantastyczne wybicie! {speed} km/h na progu!",
		"Idealnie trafił w próg! To było wybicie mistrza!",
		"Perfekcyjnie! Wystrzelił jak z procy!",
	},
	takeoffGood = {
		"Dobre wybicie, {speed} km/h.",
		"Solidnie z progu!",
	},
	takeoffBad = {
		"Oj, spóźnione wybicie...",
		"Nie trafił w próg, to będzie trudny skok.",
		"Za wcześnie! Stracił sporo energii.",
	},
	flight = {
		"Leci, leci...!",
		"Piękna pozycja w powietrzu, narty w V!",
		"Bardzo spokojny lot!",
	},
	unstable = {
		"Problemy z równowagą!",
		"Uwaga, chwieje się w powietrzu!",
	},
	longFlight = {
		"Będzie daleko!! Jest już za punktem K!",
		"Co za lot! To może być rekord!",
		"Leci i leci! Fenomenalnie!",
	},
	telemark = {
		"Telemark! Książkowe lądowanie! {dist} metrów!",
		"Pięknie ustany telemark! {dist} metrów!",
		"Sędziowie będą zachwyceni! {dist} metrów!",
	},
	two = {
		"Ląduje na dwie nogi, {dist} metrów.",
		"{dist} metrów, ale bez telemarku – sędziowie odejmą noty.",
	},
	hand = {
		"Podpórka... szkoda! {dist} metrów.",
		"Dotknął śniegu ręką. {dist} metrów.",
	},
	fall = {
		"Upadek! Na szczęście nic mu się nie stało.",
		"Ojej! Leży na zeskoku... wstaje, wszystko w porządku.",
		"Upadek przy {dist} metrach. Następnym razem będzie lepiej!",
	},
	record = {
		"Nowy rekord życiowy! Brawo {name}!",
		"Rekord! Publiczność szaleje!",
	},
	result = {
		"{points} punktów! Zobaczymy, jak to wystarczy.",
		"Nota łączna: {points} punktów.",
	},
	replay = {
		"Zobaczmy to jeszcze raz w zwolnionym tempie...",
		"Powtórka! Spójrzcie na to wybicie.",
	},
}

local gui, box, nameLbl, textLbl
local msgId = 0
local lastSound = 0

local function ensureGui()
	if gui and gui.Parent then return end
	gui = Instance.new("ScreenGui")
	gui.Name = "Komentator"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	box = Instance.new("Frame")
	box.Size = UDim2.new(0, 460, 0, 74)
	box.Position = UDim2.new(0, 20, 1, -250)
	box.BackgroundColor3 = Color3.fromRGB(12, 18, 34)
	box.BackgroundTransparency = 0.15
	box.Visible = false
	box.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = box
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(215, 35, 50)
	st.Thickness = 2
	st.Parent = box
	local sc = Instance.new("UIScale")
	sc.Parent = gui
	local function rescale()
		local vp = workspace.CurrentCamera.ViewportSize
		sc.Scale = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.5, 1.25)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -20, 0, 22)
	nameLbl.Position = UDim2.fromOffset(12, 4)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBlack
	nameLbl.TextSize = 15
	nameLbl.TextColor3 = Color3.fromRGB(255, 90, 100)
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.Text = "🎙 " .. Config.Commentator.Name:upper()
	nameLbl.Parent = box

	textLbl = Instance.new("TextLabel")
	textLbl.Size = UDim2.new(1, -24, 0, 44)
	textLbl.Position = UDim2.fromOffset(12, 26)
	textLbl.BackgroundTransparency = 1
	textLbl.Font = Enum.Font.GothamBold
	textLbl.TextSize = 19
	textLbl.TextWrapped = true
	textLbl.TextColor3 = Color3.new(1, 1, 1)
	textLbl.TextXAlignment = Enum.TextXAlignment.Left
	textLbl.TextYAlignment = Enum.TextYAlignment.Top
	textLbl.Text = ""
	textLbl.Parent = box
end

local function playSound(event)
	local list = Config.Commentator.Sounds[event]
	if not list or #list == 0 or os.clock() - lastSound < 1.5 then return end
	lastSound = os.clock()
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. tostring(list[math.random(1, #list)])
	s.Volume = Config.Commentator.Volume
	s.Parent = SoundService
	s:Play()
	s.Ended:Connect(function() s:Destroy() end)
	task.delay(15, function() if s.Parent then s:Destroy() end end)
end

-- event: klucz z LINES, vars: { name, wind, speed, dist, points, weather }
function Commentator.Say(event, vars, duration)
	local list = LINES[event]
	if not list then return end
	ensureGui()
	vars = vars or {}
	vars.name = vars.name or player.DisplayName
	local text = list[math.random(1, #list)]:gsub("{(%w+)}", function(k)
		return vars[k] ~= nil and tostring(vars[k]) or ""
	end)
	msgId += 1
	local id = msgId
	box.Visible = true
	box.BackgroundTransparency = 0.15
	textLbl.TextTransparency = 0
	nameLbl.TextTransparency = 0
	playSound(event)
	-- efekt pisania
	task.spawn(function()
		local n = utf8.len(text) or #text
		for i = 1, n do
			if msgId ~= id then return end
			local cut = utf8.offset(text, i + 1)
			textLbl.Text = cut and text:sub(1, cut - 1) or text
			task.wait(0.018)
		end
		textLbl.Text = text
	end)
	task.delay(duration or 3.8, function()
		if msgId == id then
			Commentator.Hide()
		end
	end)
end

function Commentator.Hide()
	if not box then return end
	msgId += 1
	box.Visible = false
end

return Commentator
