--[[
	Config (ModuleScript)  –  ReplicatedStorage > SkiShared > Config
	Wszystkie ustawienia gry w jednym miejscu: skocznie, sprzęt, ceny, nagrody, Robux.
	Po opublikowaniu gry wpisz swoje ID produktów i przepustek w sekcji MONETYZACJA.
]]

local Config = {}

---------------------------------------------------------------------
-- ŚWIAT
---------------------------------------------------------------------
Config.SCALE = 3          -- ile studów to 1 metr (fizyka liczona jest w metrach)
Config.GROUND_Y = 0       -- wysokość terenu w strefie lobby
Config.GROUND_TOP = Config.GROUND_Y - 2.5 -- wierzch wypełnienia terenu (po zaokrągleniu wypada tuż pod wybiegiem)

-- SAMOUCZEK I TRYB ŁATWY
-- Samouczek: pierwszy skok nowego gracza (TotalJumps == 0) na skoczni HillId; nagrodę przyznaje serwer raz.
Config.Tutorial = { HillId = "K60", Reward = 500 }
-- Tryb Łatwy to pomoc w sterowaniu (nie dłuższe skoki): szersze okno wybicia, automatyczna równowaga,
-- wyraźna podpowiedź telemarku. Domyślnie włączony przez pierwsze AutoJumps skoków.
-- Skoki w Łatwym nie liczą się do rankingów, a w turniejach zawsze obowiązuje Normalny.
Config.Easy = { AutoJumps = 10, PressWindowMul = 1.8, AutoBalance = 2.2 }

-- CELE: MISJE DZIENNE, OSIĄGNIĘCIA, POZIOM GRACZA
-- Misje: co dzień (UTC) serwer losuje MissionsPerDay różnych misji. Goal = {min, max} – cel losowany z zakresu.
-- Nagroda przyznawana automatycznie przez serwer w chwili wykonania.
Config.MissionsPerDay = 3
Config.Missions = {
	{ Id = "telemark", Text = "Wyląduj telemarkiem %d razy", Goal = { 3, 5 }, Reward = 300 },
	{ Id = "beyondK", Text = "Skocz za punkt K %d razy", Goal = { 2, 3 }, Reward = 400 },
	{ Id = "jumpsHill", Text = "Oddaj %d skoków na %s", Goal = { 5, 10 }, Reward = 250 },
	{ Id = "jumps", Text = "Oddaj %d skoków", Goal = { 10, 15 }, Reward = 200 },
	{ Id = "perfect", Text = "Zrób %d idealnych wybić", Goal = { 3, 5 }, Reward = 300 },
	{ Id = "streak", Text = "Ustań %d skoków z rzędu", Goal = { 5, 8 }, Reward = 350 },
	{ Id = "tour", Text = "Weź udział w %d konkursie PŚ", Goal = { 1, 1 }, Reward = 500 },
}

-- Osiągnięcia: Stat = licznik w data.Stats (albo pole profilu), Need = próg. BadgeId = numer odznaki Roblox
-- (Creator Dashboard > gra > Associated Items > Badges); 0 = bez odznaki.
Config.Achievements = {
	{ Id = "jumps1", Icon = "⛷", Name = "Pierwszy skok", Desc = "Oddaj pierwszy skok", Stat = "Jumps", Need = 1, Reward = 100, BadgeId = 0 },
	{ Id = "jumps10", Icon = "⛷", Name = "Rozgrzewka", Desc = "Oddaj 10 skoków", Stat = "Jumps", Need = 10, Reward = 200, BadgeId = 0 },
	{ Id = "jumps100", Icon = "🎿", Name = "Stały bywalec", Desc = "Oddaj 100 skoków", Stat = "Jumps", Need = 100, Reward = 1000, BadgeId = 0 },
	{ Id = "jumps500", Icon = "🏔", Name = "Weteran skoczni", Desc = "Oddaj 500 skoków", Stat = "Jumps", Need = 500, Reward = 3000, BadgeId = 0 },
	{ Id = "tele1", Icon = "🦵", Name = "Pierwszy telemark", Desc = "Wyląduj telemarkiem", Stat = "Telemarks", Need = 1, Reward = 150, BadgeId = 0 },
	{ Id = "tele50", Icon = "🦵", Name = "Mistrz telemarku", Desc = "50 lądowań telemarkiem", Stat = "Telemarks", Need = 50, Reward = 800, BadgeId = 0 },
	{ Id = "k1", Icon = "🎯", Name = "Za punktem K", Desc = "Ustań skok za punktem K", Stat = "BeyondK", Need = 1, Reward = 200, BadgeId = 0 },
	{ Id = "k25", Icon = "🎯", Name = "Snajper", Desc = "25 ustanych skoków za punktem K", Stat = "BeyondK", Need = 25, Reward = 800, BadgeId = 0 },
	{ Id = "d50", Icon = "📏", Name = "50 metrów", Desc = "Skocz 50 m", Stat = "BestDist", Need = 50, Reward = 100, BadgeId = 0 },
	{ Id = "d100", Icon = "📏", Name = "Sto metrów!", Desc = "Skocz 100 m", Stat = "BestDist", Need = 100, Reward = 500, BadgeId = 0 },
	{ Id = "d150", Icon = "🚀", Name = "150 metrów", Desc = "Skocz 150 m", Stat = "BestDist", Need = 150, Reward = 1000, BadgeId = 0 },
	{ Id = "d200", Icon = "🚀", Name = "Lotnik", Desc = "Skocz 200 m na mamucie", Stat = "BestDist", Need = 200, Reward = 2500, BadgeId = 0 },
	{ Id = "perfect1", Icon = "⚡", Name = "Idealne wybicie", Desc = "Wybij się idealnie z progu", Stat = "Perfect", Need = 1, Reward = 200, BadgeId = 0 },
	{ Id = "pts120", Icon = "💯", Name = "120 punktów", Desc = "Zdobądź 120 pkt w jednym skoku", Stat = "MaxPoints", Need = 120, Reward = 500, BadgeId = 0 },
	{ Id = "style57", Icon = "👨‍⚖️", Name = "Piękny styl", Desc = "Noty sędziów razem 57+", Stat = "MaxStyle", Need = 57, Reward = 500, BadgeId = 0 },
	{ Id = "hs", Icon = "🔥", Name = "Rozmiar skoczni", Desc = "Ustań skok na odległość HS", Stat = "HSJumps", Need = 1, Reward = 600, BadgeId = 0 },
	{ Id = "kK60", Icon = "🥉", Name = "Pogromca K-60", Desc = "Ustań skok za K na Skoczni Treningowej", Stat = "K_K60", Need = 1, Reward = 200, BadgeId = 0 },
	{ Id = "kK95", Icon = "🥈", Name = "Pogromca K-95", Desc = "Ustań skok za K na Skoczni Normalnej", Stat = "K_K95", Need = 1, Reward = 400, BadgeId = 0 },
	{ Id = "kK125", Icon = "🥇", Name = "Pogromca K-125", Desc = "Ustań skok za K na Skoczni Dużej", Stat = "K_K125", Need = 1, Reward = 700, BadgeId = 0 },
	{ Id = "kK200", Icon = "🏆", Name = "Pogromca mamuta", Desc = "Ustań skok za K na Skoczni Mamuciej", Stat = "K_K200", Need = 1, Reward = 1500, BadgeId = 0 },
	{ Id = "hills", Icon = "🗺", Name = "Wszystkie skocznie", Desc = "Odblokuj wszystkie skocznie", Stat = "HillsOwned", Need = 4, Reward = 2000, BadgeId = 0 },
	{ Id = "tour1", Icon = "🏁", Name = "Debiut w PŚ", Desc = "Wystartuj w konkursie Pucharu Świata", Stat = "Starts", Need = 1, Reward = 300, BadgeId = 0 },
	{ Id = "podium", Icon = "🥇", Name = "Na podium", Desc = "Stań na podium konkursu PŚ", Stat = "Podiums", Need = 1, Reward = 1000, BadgeId = 0 },
	{ Id = "win", Icon = "👑", Name = "Zwycięzca", Desc = "Wygraj konkurs Pucharu Świata", Stat = "Wins", Need = 1, Reward = 2000, BadgeId = 0 },
	{ Id = "lvl10", Icon = "⭐", Name = "Kadrowicz", Desc = "Osiągnij poziom 10", Stat = "Level", Need = 10, Reward = 500, BadgeId = 0 },
	{ Id = "daily7", Icon = "📅", Name = "Cały tydzień", Desc = "Odbierz nagrodę dzienną 7 dni z rzędu", Stat = "DailyStreak", Need = 7, Reward = 700, BadgeId = 0 },
}

-- Poziom: XP za skok = Base + punkty/PointsDiv (+ bonusy). Do następnego poziomu potrzeba Need(L) XP.
Config.Level = {
	Max = 50,
	Base = 10, PointsDiv = 10, Telemark = 5, BeyondK = 10, Fall = 5,
	Need = function(level) return 100 + (level - 1) * 40 end,
	Reward = function(level) return 100 + level * 20 end, -- monety za awans na dany poziom
	Titles = { -- od którego poziomu
		{ 1, "Junior" }, { 5, "Młodzik" }, { 10, "Kadrowicz" }, { 15, "Kontynentalny" }, { 20, "Pucharowicz" },
		{ 25, "Medalista" }, { 30, "Lotnik" }, { 40, "Mistrz Świata" }, { 50, "Legenda" },
	},
}
function Config.TitleFor(level)
	local t = Config.Level.Titles[1][2]
	for _, e in ipairs(Config.Level.Titles) do
		if level >= e[1] then t = e[2] end
	end
	return t
end

-- RYWALE-BOTY (wymyśleni zawodnicy – żadnych prawdziwych nazwisk)
-- W konkursach PŚ: Count botów skacze w każdej serii, żeby na pustym serwerze była rywalizacja.
-- Skill 0..1: średnia odległość ok. K * (0.84 + 0.2 * skill).
Config.Bots = {
	Count = 14, SkillMin = 0.45, SkillMax = 0.95,
	Names = {
		{ "Kalle Vintermo", "🇳🇴" }, { "Eirik Snøvang", "🇳🇴" }, { "Lasse Fjellbru", "🇳🇴" },
		{ "Jonte Isberg", "🇸🇪" }, { "Aatu Lumikko", "🇫🇮" }, { "Veeti Tunturi", "🇫🇮" },
		{ "Lenz Gipfelmayr", "🇦🇹" }, { "Florian Schanzler", "🇦🇹" }, { "Moritz Windhager", "🇩🇪" },
		{ "Jonas Firnberg", "🇩🇪" }, { "Kuba Śnieżyński", "🇵🇱" }, { "Olek Szronowski", "🇵🇱" },
		{ "Tomek Halnik", "🇵🇱" }, { "Jaka Smrekar", "🇸🇮" }, { "Žiga Planinc", "🇸🇮" },
		{ "Riku Yukimura", "🇯🇵" }, { "Sota Kazehaya", "🇯🇵" }, { "Gian Bergmatter", "🇨🇭" },
		{ "Ondra Sněžný", "🇨🇿" }, { "Luca Nevicato", "🇮🇹" }, { "Aldo Mont-Blanchet", "🇫🇷" },
		{ "Ruslan Pikov", "🇰🇿" }, { "Ty Powderidge", "🇺🇸" }, { "Kalev Lumesadu", "🇪🇪" },
	},
}

-- SZYBKI KONKURS: gracz + Bots rywali, 2 serie, nagroda wg miejsca (x mnożnik monet skoczni).
-- Siła rywali rośnie z poziomem gracza (Base + PerLevel * poziom), żeby początkujący też mogli wygrać.
Config.QuickContest = {
	Bots = 9,
	SkillBase = 0.3, SkillPerLevel = 0.012, SkillSpread = 0.15,
	-- nagrody bliskie zwykłemu skokowi (2 skoki ≈ 60–140 monet × mnożnik skoczni), żeby nie psuć progresji
	Prizes = { 150, 100, 70, 40, 30, 25, 20, 15, 10, 10 },
	-- ile konkursów na godzinę daje nagrodę; liczone przy STARCIE (restart = zużyty konkurs), potem towarzyskie
	PaidPerHour = 5,
}

-- DŹWIĘKI
-- Id = numer audio z Creator Store (create.roblox.com/store/audio). Używaj tylko audio oznaczonego jako
-- publiczne/darmowe do użycia w grach – inne nie zagrają w opublikowanej grze. Numer to liczba z adresu strony
-- dźwięku (…/store/asset/<NUMER>/…). Id = 0 = wyłączone: wtedy gra wbudowany dźwięk Robloxa (Fallback), jeśli jest.
Config.Sounds = {
	Wind = { Id = 0, Fallback = "rbxasset://sounds/action_falling.mp3", Volume = 0.55 },     -- szum wiatru (pętla)
	Start = { Id = 0, Fallback = "rbxasset://sounds/action_jump.mp3", Volume = 0.35 },       -- odepchnięcie z belki
	Takeoff = { Id = 0, Fallback = "rbxasset://sounds/action_jump.mp3", Volume = 0.8 },      -- odbicie z progu
	Landing = { Id = 0, Fallback = "rbxasset://sounds/action_jump_land.mp3", Volume = 0.8 }, -- lądowanie
	Crowd = { Id = 0, Volume = 0.8, MaxTime = 8 },     -- wiwat kibiców (np. wyszukaj „crowd cheer”)
	Fanfare = { Id = 0, Volume = 0.7, MaxTime = 8 },   -- fanfara przy rekordzie życiowym („fanfare”)
	Coins = { Id = 0, Volume = 0.45, MaxTime = 3 },    -- brzęk monet („coin”)
	LobbyMusic = { Id = 0, Volume = 0.3 },             -- muzyka w lobby, w pętli („winter”, „ski”)
}
Config.HILL_SPACING = 190 -- odstęp między skoczniami (studs, oś Z)
Config.LANDING_WIDTH = 26 -- szerokość zeskoku (m)
Config.INRUN_WIDTH = 3.4  -- szerokość rozbiegu (m)
Config.OUTRUN_LENGTH = 100 -- długość płaskiego wybiegu (m)
Config.ARENA_Z = 700      -- położenie areny Pucharu Świata (oś Z)

---------------------------------------------------------------------
-- FIZYKA (dostrojona symulacją – nie zmieniaj bez potrzeby)
---------------------------------------------------------------------
Config.Physics = {
	G = 9.81,
	RHO = 1.10,          -- gęstość powietrza
	MASS = 72,           -- skoczek + narty (kg)
	-- aerodynamika zależna od kąta natarcia (alfa, stopnie): L = K1*(alfa-4), D = D0 + K2*alfa^2
	AERO_K1 = 0.022,
	AERO_D0 = 0.12,
	AERO_K2 = 0.00022,
	STALL_ALPHA = 42,    -- powyżej tego kąta narty "przeciągają" (spadek nośności)
	STALL_WIDTH = 40,
	STALL_MIN = 0.3,
	ALPHA_MAX = 60,      -- pochylenie 0 = 60°, pochylenie 1 = 30°
	ALPHA_RANGE = 30,
	ALPHA_TAU = 0.25,    -- jak szybko skoczek zmienia pozycję (s)
	WIND_LIFT = 0.012,   -- dodatkowa nośność od wiatru pod narty (na 1 m/s)
	AIR_PRESSURE = 89900, -- Pa (ok. 1000 m n.p.m.)
	VP0 = 1.4,           -- prędkość odbicia bez wybicia (m/s)
	VP1 = 1.3,           -- dodatkowa prędkość przy idealnym wybiciu (m/s)
	WIND_EFFECT = 1.0,   -- wiatr zmienia prędkość względem powietrza
	INRUN_CDA = 0.24,    -- opór w pozycji najazdowej
	BASE_MU = 0.030,     -- tarcie nart o tory (bez smaru)
	DT = 1 / 120,        -- krok symulacji
	IDEAL_PRESS = 0.05,  -- idealny moment wybicia (s przed progiem)
	PRESS_WINDOW = 0.25, -- tolerancja wybicia (s)
	LATE_WINDOW = 0.20,  -- ile sekund po progu można jeszcze się wybić
	CRASH_VPERP = 7.2,   -- prędkość uderzenia o zeskok = upadek (m/s)
	HAND_VPERP = 6.0,    -- podpórka
	TELEMARK_VPERP = 5.8,
	BAL_RESTORE = 1.25,    -- samostabilizacja w locie (skoczek sam wraca do pionu)
	BAL_GUST = 0.5,        -- siła podmuchów kołyszących skoczka
	CROSSWIND_PUSH = 0.12, -- jak mocno boczny wiatr spycha z równowagi
	ROLL_VISUAL = 0.14,    -- maks. widoczny przechył ciała (rad, ok. 8°)
	BAL_CONTROL = 1.0,     -- siła korekty gracza (A/D)
	LEAN_SPEED = 0.9,      -- szybkość zmiany pochylenia (W/S)
}

---------------------------------------------------------------------
-- SKOCZNIE  (K = punkt konstrukcyjny, HS = rozmiar skoczni)
-- E1/R1/Alpha/Gamma/T = geometria rozbiegu, S/Beta/... = geometria zeskoku
---------------------------------------------------------------------
Config.Hills = {
	{
		Id = "K60", Order = 1, Name = "Skocznia Treningowa",
		K = 60, HS = 68,
		Alpha = 33, E1 = 24.8, R1 = 60, Gamma = 10.0, T = 5.0,
		S = 1.8, Beta = 34, Beta0 = 6, XP = 0.45, XL = 1.05, XU = 1.55,
		MeterValue = 2.2, BasePoints = 60, WindFactor = 6.0, GateFactor = 3.0,
		Price = 0, CoinMult = 1.0, WindMin = -1.0, WindMax = 1.6,
	},
	{
		Id = "K95", Order = 2, Name = "Skocznia Normalna",
		K = 95, HS = 106,
		Alpha = 35, E1 = 29.3, R1 = 85, Gamma = 10.5, T = 6.0,
		S = 2.4, Beta = 35, Beta0 = 8, XP = 0.45, XL = 1.05, XU = 1.55,
		MeterValue = 2.0, BasePoints = 60, WindFactor = 8.0, GateFactor = 4.5,
		Price = 2500, CoinMult = 1.35, WindMin = -1.3, WindMax = 2.0,
		-- albo za darmo: BeyondK ustanych skoków za punktem K na skoczni Hill (etap 4 – szybsza progresja)
		Challenge = { Hill = "K60", BeyondK = 3 },
	},
	{
		Id = "K125", Order = 3, Name = "Skocznia Duża",
		K = 125, HS = 140,
		Alpha = 35, E1 = 38.0, R1 = 100, Gamma = 11.0, T = 6.5,
		S = 3.0, Beta = 35, Beta0 = 8, XP = 0.45, XL = 1.05, XU = 1.55,
		MeterValue = 1.8, BasePoints = 60, WindFactor = 9.0, GateFactor = 6.0,
		Price = 9000, CoinMult = 1.8, WindMin = -1.5, WindMax = 2.2,
		Challenge = { Hill = "K95", BeyondK = 5 },
	},
	{
		Id = "K200", Order = 4, Name = "Skocznia Mamucia",
		K = 200, HS = 240,
		Alpha = 37, E1 = 55.1, R1 = 120, Gamma = 11.0, T = 7.0,
		S = 4.0, Beta = 34, Beta0 = 8, XP = 0.45, XL = 1.10, XU = 1.60,
		MeterValue = 1.2, BasePoints = 120, WindFactor = 12.0, GateFactor = 8.0,
		Price = 25000, CoinMult = 2.0, WindMin = -1.8, WindMax = 2.5,
		Challenge = { Hill = "K125", BeyondK = 8 },
	},
}

-- BELKI STARTOWE (jak w Pucharze Świata: jury przesuwa belkę zależnie od wiatru)
Config.Gates = {
	Count = 20,     -- belki 1..20 (wyższa = dłuższy rozbieg)
	Base = 10,      -- belka odniesienia (dla niej geometria E1)
	Spacing = 0.7,  -- odstęp między belkami (m)
	MaxStep = 2,    -- o ile belek jury może zmienić naraz
	Interval = 12,  -- co ile sekund jury sprawdza warunki
}

Config.HillsById = {}
for _, h in ipairs(Config.Hills) do
	Config.HillsById[h.Id] = h
end

---------------------------------------------------------------------
-- SPRZĘT  (Category: skis/suit/wax/boots wpływają na skok, helmet = wygląd)
---------------------------------------------------------------------
Config.Categories = {
	{ Id = "skis", Name = "Narty", Desc = "Większa siła nośna w locie" },
	{ Id = "suit", Name = "Kombinezony", Desc = "Mniejszy opór powietrza" },
	{ Id = "wax", Name = "Smary", Desc = "Większa prędkość na rozbiegu" },
	{ Id = "boots", Name = "Buty", Desc = "Stabilniejszy lot" },
	{ Id = "helmet", Name = "Kaski", Desc = "Aerodynamika i wygląd" },
	-- kosmetyka (etap 6): tylko wygląd, bez wpływu na odległość; widoczna dla innych graczy
	{ Id = "trail", Name = "Smugi", Desc = "Kolorowa smuga w locie" },
	{ Id = "landfx", Name = "Lądowanie", Desc = "Efekt przy lądowaniu" },
	{ Id = "celebrate", Name = "Cieszynki", Desc = "Radość po skoku" },
	{ Id = "goggles", Name = "Gogle", Desc = "Kolor gogli" },
}

Config.Items = {
	-- KOSMETYKA – tylko wygląd (Cosmetic = true, brak pól wpływających na fizykę)
	{ Id = "trail_none", Category = "trail", Cosmetic = true, Name = "Bez smugi", Price = 0, Desc = "Klasycznie, bez smugi" },
	{ Id = "trail_white", Category = "trail", Cosmetic = true, Name = "Smuga Śnieżna", Price = 500, Color = Color3.fromRGB(245, 248, 255), Desc = "Biała smuga w locie" },
	{ Id = "trail_red", Category = "trail", Cosmetic = true, Name = "Smuga Ognista", Price = 800, Color = Color3.fromRGB(255, 70, 40), Color2 = Color3.fromRGB(255, 200, 40), Desc = "Czerwono-złota smuga" },
	{ Id = "trail_blue", Category = "trail", Cosmetic = true, Name = "Smuga Lodowa", Price = 800, Color = Color3.fromRGB(80, 170, 255), Color2 = Color3.fromRGB(200, 240, 255), Desc = "Lodowo-niebieska smuga" },
	{ Id = "trail_flag", Category = "trail", Cosmetic = true, Name = "Smuga Biało-Czerwona", Price = 1500, Color = Color3.fromRGB(255, 255, 255), Color2 = Color3.fromRGB(220, 25, 40), Desc = "W barwach narodowych" },
	{ Id = "trail_gold", Category = "trail", Cosmetic = true, Name = "Smuga Złota", Price = 3000, Color = Color3.fromRGB(255, 210, 60), Color2 = Color3.fromRGB(255, 255, 200), Desc = "Błyszcząca złota smuga" },
	{ Id = "trail_rainbow", Category = "trail", Cosmetic = true, RobuxOnly = true, Name = "Smuga Tęczowa (Premium)", Price = 0, Rainbow = true, Desc = "Tęcza za skoczkiem" },

	{ Id = "landfx_none", Category = "landfx", Cosmetic = true, Name = "Zwykły śnieg", Price = 0, Desc = "Śnieg spod nart" },
	{ Id = "landfx_burst", Category = "landfx", Cosmetic = true, Name = "Śnieżny wybuch", Price = 700, Color = Color3.fromRGB(240, 248, 255), Desc = "Duża chmura śniegu" },
	{ Id = "landfx_color", Category = "landfx", Cosmetic = true, Name = "Kolorowy pył", Price = 1200, Rainbow = true, Desc = "Kolorowa chmura przy lądowaniu" },
	{ Id = "landfx_sparks", Category = "landfx", Cosmetic = true, Name = "Złote iskry", Price = 2000, Color = Color3.fromRGB(255, 200, 80), Sparks = true, Desc = "Snop złotych iskier" },
	{ Id = "landfx_fireworks", Category = "landfx", Cosmetic = true, RobuxOnly = true, Name = "Fajerwerki (Premium)", Price = 0, Fireworks = true, Desc = "Wybuch fajerwerków nad skoczkiem" },

	{ Id = "cel_none", Category = "celebrate", Cosmetic = true, Name = "Machanie", Price = 0, Emoji = "👋", Desc = "Pomachaj kibicom" },
	{ Id = "cel_victory", Category = "celebrate", Cosmetic = true, Name = "Zwycięstwo", Price = 600, Emoji = "✌", Desc = "Ręce w górę!" },
	{ Id = "cel_muscle", Category = "celebrate", Cosmetic = true, Name = "Siłacz", Price = 1000, Emoji = "💪", Desc = "Pokaż mięśnie" },
	{ Id = "cel_eagle", Category = "celebrate", Cosmetic = true, Name = "Orzeł", Price = 1500, Emoji = "🦅", Desc = "Rozłożone skrzydła" },
	{ Id = "cel_dance", Category = "celebrate", Cosmetic = true, RobuxOnly = true, Name = "Taniec (Premium)", Price = 0, Emoji = "🕺", Desc = "Taniec radości na wybiegu" },

	{ Id = "gog_0", Category = "goggles", Cosmetic = true, Name = "Gogle Przyciemniane", Price = 0, Color = Color3.fromRGB(20, 25, 35), Desc = "Klasyczne gogle" },
	{ Id = "gog_orange", Category = "goggles", Cosmetic = true, Name = "Gogle Pomarańczowe", Price = 400, Color = Color3.fromRGB(255, 130, 20), Desc = "Pomarańczowa szyba" },
	{ Id = "gog_blue", Category = "goggles", Cosmetic = true, Name = "Gogle Niebieskie", Price = 400, Color = Color3.fromRGB(40, 140, 255), Desc = "Niebieska szyba" },
	{ Id = "gog_pink", Category = "goggles", Cosmetic = true, Name = "Gogle Różowe", Price = 400, Color = Color3.fromRGB(255, 90, 190), Desc = "Różowa szyba" },
	{ Id = "gog_mirror", Category = "goggles", Cosmetic = true, Name = "Gogle Lustrzane", Price = 1500, Color = Color3.fromRGB(200, 220, 255), Mirror = true, Desc = "Lustrzana szyba" },

	-- NARTY (fikcyjne marki; Lift = siła nośna, SkiStability = stabilność, Length = długość w m, Color2 = pasek)
	{ Id = "skis_0", Category = "skis", Name = "Narty Treningowe", Price = 0, Lift = 0.00, Length = 2.3, Color = Color3.fromRGB(200, 200, 205), Color2 = Color3.fromRGB(90, 90, 100) },
	{ Id = "skis_1", Category = "skis", Name = "Falco Sport", Price = 900, Lift = 0.01, Length = 2.4, Color = Color3.fromRGB(40, 120, 220), Color2 = Color3.fromRGB(245, 245, 245) },
	{ Id = "skis_stab", Category = "skis", Name = "Borealis Control", Price = 2500, Lift = 0.015, SkiStability = 0.10, Length = 2.4, Color = Color3.fromRGB(40, 170, 90), Color2 = Color3.fromRGB(20, 40, 30) },
	{ Id = "skis_lot", Category = "skis", Name = "Kestrel Air", Price = 3200, Lift = 0.025, SkiStability = -0.10, Length = 2.6, Color = Color3.fromRGB(255, 130, 20), Color2 = Color3.fromRGB(30, 30, 30) },
	{ Id = "skis_2", Category = "skis", Name = "Falco Pro", Price = 4000, Lift = 0.02, Length = 2.5, Color = Color3.fromRGB(220, 40, 40), Color2 = Color3.fromRGB(245, 245, 245) },
	{ Id = "skis_3", Category = "skis", Name = "Vortex Race", Price = 14000, Lift = 0.03, Length = 2.55, Color = Color3.fromRGB(20, 20, 24), Color2 = Color3.fromRGB(255, 200, 40) },
	{ Id = "skis_carbon", Category = "skis", Name = "Vortex Carbon", Price = 22000, Lift = 0.035, SkiStability = -0.05, Length = 2.6, Color = Color3.fromRGB(40, 50, 90), Color2 = Color3.fromRGB(120, 220, 255) },
	{ Id = "skis_kometa", Category = "skis", Name = "Kometa Neon (Premium)", Price = 0, RobuxOnly = true, Lift = 0.03, Length = 2.55, Neon = true, Color = Color3.fromRGB(0, 255, 200), Color2 = Color3.fromRGB(255, 0, 170) },
	{ Id = "skis_vip", Category = "skis", Name = "Złote Narty (VIP)", Price = 0, VipOnly = true, Lift = 0.03, Length = 2.55, Color = Color3.fromRGB(255, 196, 40), Color2 = Color3.fromRGB(60, 40, 10) },
	-- KOMBINEZONY (Color = góra, Color2 = nogi; widać je na postaci podczas skoku)
	{ Id = "suit_0", Category = "suit", Name = "Kombinezon Klubowy", Price = 0, Drag = 0.00, Color = Color3.fromRGB(120, 130, 150), Color2 = Color3.fromRGB(60, 70, 90) },
	{ Id = "suit_1", Category = "suit", Name = "Kombinezon Sportowy", Price = 800, Drag = 0.01, Color = Color3.fromRGB(40, 110, 230), Color2 = Color3.fromRGB(25, 60, 150) },
	{ Id = "suit_pl", Category = "suit", Name = "Kombinezon Biało-Czerwony", Price = 1200, Drag = 0.01, Color = Color3.fromRGB(245, 245, 245), Color2 = Color3.fromRGB(215, 25, 40) },
	{ Id = "suit_ice", Category = "suit", Name = "Kombinezon Lodowy", Price = 2500, Drag = 0.015, Color = Color3.fromRGB(120, 220, 255), Color2 = Color3.fromRGB(230, 245, 255) },
	{ Id = "suit_2", Category = "suit", Name = "Kombinezon Kadry", Price = 3500, Drag = 0.02, Color = Color3.fromRGB(210, 30, 40), Color2 = Color3.fromRGB(25, 25, 30) },
	{ Id = "suit_neon", Category = "suit", Name = "Kombinezon Neon", Price = 5000, Drag = 0.02, Color = Color3.fromRGB(120, 255, 60), Color2 = Color3.fromRGB(20, 20, 25) },
	{ Id = "suit_3", Category = "suit", Name = "Kombinezon Olimpijski", Price = 12000, Drag = 0.03, Color = Color3.fromRGB(25, 40, 110), Color2 = Color3.fromRGB(240, 240, 240) },
	{ Id = "suit_storm", Category = "suit", Name = "Kombinezon Burza", Price = 20000, Drag = 0.035, Color = Color3.fromRGB(120, 40, 200), Color2 = Color3.fromRGB(15, 10, 30) },
	{ Id = "suit_vip", Category = "suit", Name = "Złoty Kombinezon (VIP)", Price = 0, VipOnly = true, Drag = 0.03, Color = Color3.fromRGB(255, 196, 40), Color2 = Color3.fromRGB(40, 30, 10) },
	-- KOMBINEZONY NARODOWE (własne wzory w barwach narodowych; Color = tułów, Color3 = ręce, Color2 = nogi)
	{ Id = "suit_nat_pol", Category = "suit", Name = "Reprezentacja Polski", Price = 6000, Drag = 0.025, Color = Color3.fromRGB(245, 245, 245), Color3 = Color3.fromRGB(215, 25, 40), Color2 = Color3.fromRGB(215, 25, 40) },
	{ Id = "suit_nat_nor", Category = "suit", Name = "Reprezentacja Norwegii", Price = 6000, Drag = 0.025, Color = Color3.fromRGB(190, 20, 40), Color3 = Color3.fromRGB(240, 240, 240), Color2 = Color3.fromRGB(20, 40, 110) },
	{ Id = "suit_nat_aut", Category = "suit", Name = "Reprezentacja Austrii", Price = 6000, Drag = 0.025, Color = Color3.fromRGB(240, 240, 240), Color3 = Color3.fromRGB(200, 20, 35), Color2 = Color3.fromRGB(200, 20, 35) },
	{ Id = "suit_nat_ger", Category = "suit", Name = "Reprezentacja Niemiec", Price = 6000, Drag = 0.025, Color = Color3.fromRGB(25, 25, 25), Color3 = Color3.fromRGB(220, 30, 30), Color2 = Color3.fromRGB(250, 200, 20) },
	{ Id = "suit_nat_slo", Category = "suit", Name = "Reprezentacja Słowenii", Price = 6000, Drag = 0.025, Color = Color3.fromRGB(30, 80, 190), Color3 = Color3.fromRGB(240, 240, 240), Color2 = Color3.fromRGB(80, 200, 90) },
	{ Id = "suit_nat_jpn", Category = "suit", Name = "Reprezentacja Japonii", Price = 6000, Drag = 0.025, Color = Color3.fromRGB(245, 245, 245), Color3 = Color3.fromRGB(200, 15, 40), Color2 = Color3.fromRGB(20, 30, 70) },
	{ Id = "suit_nat_fin", Category = "suit", Name = "Reprezentacja Finlandii", Price = 6000, Drag = 0.025, Color = Color3.fromRGB(245, 245, 245), Color3 = Color3.fromRGB(20, 60, 160), Color2 = Color3.fromRGB(20, 60, 160) },
	{ Id = "suit_nat_sui", Category = "suit", Name = "Reprezentacja Szwajcarii", Price = 6000, Drag = 0.025, Color = Color3.fromRGB(210, 20, 30), Color3 = Color3.fromRGB(245, 245, 245), Color2 = Color3.fromRGB(30, 30, 35) },
	{ Id = "suit_nat_cze", Category = "suit", Name = "Reprezentacja Czech", Price = 6000, Drag = 0.025, Color = Color3.fromRGB(20, 60, 140), Color3 = Color3.fromRGB(245, 245, 245), Color2 = Color3.fromRGB(210, 25, 40) },
	{ Id = "suit_nat_ita", Category = "suit", Name = "Reprezentacja Włoch", Price = 6000, Drag = 0.025, Color = Color3.fromRGB(245, 245, 245), Color3 = Color3.fromRGB(30, 150, 70), Color2 = Color3.fromRGB(210, 30, 40) },
	-- KOMBINEZONY PREMIUM (za Robux; te same parametry co najlepsze za monety – czysty wygląd, bez przewagi)
	{ Id = "suit_aurora", Category = "suit", Name = "Zorza Polarna (Premium)", Price = 0, RobuxOnly = true, Drag = 0.03, Color = Color3.fromRGB(40, 220, 160), Color3 = Color3.fromRGB(140, 60, 220), Color2 = Color3.fromRGB(15, 20, 50) },
	{ Id = "suit_lava", Category = "suit", Name = "Lawa (Premium)", Price = 0, RobuxOnly = true, Drag = 0.03, Color = Color3.fromRGB(255, 110, 20), Color3 = Color3.fromRGB(200, 20, 20), Color2 = Color3.fromRGB(20, 15, 15) },
	{ Id = "suit_galaxy", Category = "suit", Name = "Galaktyka (Premium)", Price = 0, RobuxOnly = true, Drag = 0.03, Color = Color3.fromRGB(30, 20, 90), Color3 = Color3.fromRGB(200, 120, 255), Color2 = Color3.fromRGB(240, 240, 255) },
	-- SMARY
	{ Id = "wax_0", Category = "wax", Name = "Bez smaru", Price = 0, Mu = 0.030 },
	{ Id = "wax_1", Category = "wax", Name = "Smar Parafinowy", Price = 500, Mu = 0.027 },
	{ Id = "wax_2", Category = "wax", Name = "Smar Fluorowy", Price = 2500, Mu = 0.024 },
	{ Id = "wax_3", Category = "wax", Name = "Smar Zawodniczy", Price = 9000, Mu = 0.022 },
	-- BUTY
	{ Id = "boots_0", Category = "boots", Name = "Buty Treningowe", Price = 0, Stability = 0.00 },
	{ Id = "boots_1", Category = "boots", Name = "Buty Sportowe", Price = 600, Stability = 0.15 },
	{ Id = "boots_2", Category = "boots", Name = "Buty Pro", Price = 3000, Stability = 0.25 },
	{ Id = "boots_3", Category = "boots", Name = "Buty Mistrzowskie", Price = 10000, Stability = 0.35 },
	-- KASKI (HelmetDrag = mniejszy opór powietrza; Color = skorupa, Color2 = pas i szybka)
	{ Id = "helmet_0", Category = "helmet", Name = "Kask Biały", Price = 0, HelmetDrag = 0, Color = Color3.fromRGB(240, 240, 240), Color2 = Color3.fromRGB(40, 40, 45) },
	{ Id = "helmet_1", Category = "helmet", Name = "Kask Czerwony", Price = 300, HelmetDrag = 0.002, Color = Color3.fromRGB(210, 30, 40), Color2 = Color3.fromRGB(245, 245, 245) },
	{ Id = "helmet_2", Category = "helmet", Name = "Kask Niebieski", Price = 300, HelmetDrag = 0.002, Color = Color3.fromRGB(30, 90, 210), Color2 = Color3.fromRGB(245, 245, 245) },
	{ Id = "helmet_3", Category = "helmet", Name = "Kask Czarny Mat", Price = 600, HelmetDrag = 0.003, Color = Color3.fromRGB(25, 25, 28), Color2 = Color3.fromRGB(200, 30, 45) },
	{ Id = "helmet_neon", Category = "helmet", Name = "Kask Neon", Price = 900, HelmetDrag = 0.003, Color = Color3.fromRGB(120, 255, 60), Color2 = Color3.fromRGB(20, 20, 25) },
	{ Id = "helmet_aero_pol", Category = "helmet", Name = "Aero Biało-Czerwony", Price = 2500, HelmetDrag = 0.006, Color = Color3.fromRGB(245, 245, 245), Color2 = Color3.fromRGB(215, 25, 40) },
	{ Id = "helmet_aero_nor", Category = "helmet", Name = "Aero Fiord", Price = 2500, HelmetDrag = 0.006, Color = Color3.fromRGB(190, 20, 40), Color2 = Color3.fromRGB(20, 40, 110) },
	{ Id = "helmet_aero_aut", Category = "helmet", Name = "Aero Alpy", Price = 2500, HelmetDrag = 0.006, Color = Color3.fromRGB(200, 20, 35), Color2 = Color3.fromRGB(245, 245, 245) },
	{ Id = "helmet_aero_ger", Category = "helmet", Name = "Aero Schwarz-Gold", Price = 2500, HelmetDrag = 0.006, Color = Color3.fromRGB(25, 25, 25), Color2 = Color3.fromRGB(250, 200, 20) },
	{ Id = "helmet_aero_slo", Category = "helmet", Name = "Aero Triglav", Price = 2500, HelmetDrag = 0.006, Color = Color3.fromRGB(30, 80, 190), Color2 = Color3.fromRGB(80, 200, 90) },
	{ Id = "helmet_aero_jpn", Category = "helmet", Name = "Aero Wschód Słońca", Price = 2500, HelmetDrag = 0.006, Color = Color3.fromRGB(245, 245, 245), Color2 = Color3.fromRGB(200, 15, 40) },
	{ Id = "helmet_carbon", Category = "helmet", Name = "Carbon Elite", Price = 9000, HelmetDrag = 0.010, Color = Color3.fromRGB(35, 38, 45), Color2 = Color3.fromRGB(120, 220, 255) },
	{ Id = "helmet_chrome", Category = "helmet", Name = "Chrom Lustrzany", Price = 12000, HelmetDrag = 0.010, Chrome = true, Color = Color3.fromRGB(200, 205, 215), Color2 = Color3.fromRGB(30, 30, 35) },
	{ Id = "helmet_crystal", Category = "helmet", Name = "Kryształ (Premium)", Price = 0, RobuxOnly = true, HelmetDrag = 0.010, Glass = true, Color = Color3.fromRGB(150, 230, 255), Color2 = Color3.fromRGB(255, 255, 255) },
	{ Id = "helmet_vip", Category = "helmet", Name = "Złoty Kask (VIP)", Price = 0, VipOnly = true, HelmetDrag = 0.010, Color = Color3.fromRGB(255, 196, 40), Color2 = Color3.fromRGB(60, 40, 10) },
}

Config.ItemsById = {}
for _, it in ipairs(Config.Items) do
	Config.ItemsById[it.Id] = it
end

Config.DefaultEquipped = {
	trail = "trail_none",
	landfx = "landfx_none",
	celebrate = "cel_none",
	goggles = "gog_0",
	skis = "skis_0",
	suit = "suit_0",
	wax = "wax_0",
	boots = "boots_0",
	helmet = "helmet_0",
}

---------------------------------------------------------------------
-- TRENER: umiejętności skoczka (poziomy 0-5, kupowane za monety)
---------------------------------------------------------------------
Config.Skills = {
	{ Id = "takeoff", Name = "Wybicie", Icon = "🦵", Desc = "Szersze okno wybicia i mocniejsze odbicie", Costs = { 400, 1200, 3000, 7000, 15000 } },
	{ Id = "balance", Name = "Równowaga", Icon = "⚖", Desc = "Spokojniejszy lot, łatwiej utrzymać równowagę", Costs = { 400, 1200, 3000, 7000, 15000 } },
	{ Id = "flight", Name = "Technika lotu", Icon = "🪽", Desc = "Lepsza pozycja w powietrzu = większa siła nośna", Costs = { 600, 1800, 4500, 10000, 20000 } },
	{ Id = "landing", Name = "Lądowanie", Icon = "🎯", Desc = "Pewniejszy telemark i mniej upadków przy dalekich skokach", Costs = { 300, 900, 2500, 6000, 12000 } },
}
Config.SkillsById = {}
for _, s in ipairs(Config.Skills) do
	Config.SkillsById[s.Id] = s
end
Config.MaxSkillLevel = 5

-- Zamienia założony sprzęt i umiejętności na parametry fizyki
function Config.GetStats(equipped, skills)
	local stats = {
		Lift = 1, Drag = 1, Mu = Config.Physics.BASE_MU, Stability = 0,
		PressWindow = Config.Physics.PRESS_WINDOW, PushMul = 1, LandBonus = 0, SkiLength = 2.3,
	}
	local skiStab = 0
	local suitDrag, helmetDrag = 0, 0
	for _, itemId in pairs(equipped or {}) do
		local it = Config.ItemsById[itemId]
		if it then
			if it.Lift then stats.Lift = 1 + it.Lift end
			if it.Drag then suitDrag = it.Drag end
			if it.HelmetDrag then helmetDrag = it.HelmetDrag end
			if it.Mu then stats.Mu = it.Mu end
			if it.Stability then stats.Stability = it.Stability end
			if it.SkiStability then skiStab = it.SkiStability end
			if it.Length then stats.SkiLength = it.Length end
		end
	end
	stats.Drag = 1 - suitDrag - helmetDrag
	skills = skills or {}
	local lt = math.clamp(skills.takeoff or 0, 0, Config.MaxSkillLevel)
	local lb = math.clamp(skills.balance or 0, 0, Config.MaxSkillLevel)
	local lf = math.clamp(skills.flight or 0, 0, Config.MaxSkillLevel)
	local ll = math.clamp(skills.landing or 0, 0, Config.MaxSkillLevel)
	stats.PressWindow = Config.Physics.PRESS_WINDOW * (1 + 0.08 * lt)
	stats.PushMul = 1 + 0.025 * lt
	stats.Stability = math.clamp(stats.Stability + skiStab + 0.05 * lb, -0.2, 0.65)
	stats.Lift += 0.004 * lf
	stats.LandBonus = 0.15 * ll
	return stats
end

---------------------------------------------------------------------
-- POGODA (zmienia się losowo; wpływa na wiatr, widoczność i śnieg)
---------------------------------------------------------------------
Config.WeatherInterval = { 180, 300 } -- co ile sekund zmiana
Config.Weathers = {
	{ Id = "sun", Temp = -3, CloudCover = 0.25, CloudDensity = 0.2, Name = "Słonecznie", Icon = "☀", WindMul = 0.8, GustMul = 0.7, Snow = 0,
		ClockTime = 13.5, Brightness = 2.6, Density = 0.25, Haze = 1.0, AtmColor = Color3.fromRGB(205, 222, 245), Lamps = false },
	{ Id = "cloudy", Temp = -6, CloudCover = 0.75, CloudDensity = 0.5, Name = "Pochmurno", Icon = "☁", WindMul = 1.0, GustMul = 1.0, Snow = 25,
		ClockTime = 12.5, Brightness = 1.5, Density = 0.38, Haze = 2.0, AtmColor = Color3.fromRGB(190, 198, 210), Lamps = false },
	{ Id = "storm", Temp = -12, CloudCover = 0.95, CloudDensity = 0.85, Name = "Śnieżyca", Icon = "🌨", WindMul = 1.4, GustMul = 1.7, Snow = 450,
		ClockTime = 14, Brightness = 1.1, Density = 0.55, Haze = 3.5, AtmColor = Color3.fromRGB(210, 215, 225), Lamps = true },
	{ Id = "fog", Temp = -2, CloudCover = 0.6, CloudDensity = 0.4, Name = "Mgła", Icon = "🌫", WindMul = 0.6, GustMul = 0.6, Snow = 10,
		ClockTime = 11, Brightness = 1.3, Density = 0.68, Haze = 6.0, AtmColor = Color3.fromRGB(220, 225, 230), Lamps = true },
	{ Id = "night", Temp = -10, CloudCover = 0.35, CloudDensity = 0.3, Name = "Wieczór pod lampami", Icon = "🌙", WindMul = 0.9, GustMul = 1.0, Snow = 40,
		ClockTime = 19.3, Brightness = 0.8, Density = 0.32, Haze = 1.5, AtmColor = Color3.fromRGB(120, 140, 190), Lamps = true },
}
Config.WeathersById = {}
for _, w in ipairs(Config.Weathers) do
	Config.WeathersById[w.Id] = w
end

---------------------------------------------------------------------
-- KOMENTATOR (napisy; opcjonalnie dźwięki – wpisz ID audio z Creator Hub)
---------------------------------------------------------------------
Config.Commentator = {
	Name = "Komentator",
	Volume = 1,
	Sounds = {
		-- przykład: start = { 1234567890, 2345678901 }, perfect = { ... }
		start = {}, takeoffGood = {}, takeoffBad = {}, flight = {}, longFlight = {},
		telemark = {}, landing = {}, fall = {}, record = {}, kpoint = {},
	},
}

---------------------------------------------------------------------
-- NAGRODY
---------------------------------------------------------------------
Config.Rewards = {
	PointsToCoins = 0.6,  -- monety = punkty * 0.6 * mnożnik skoczni
	KPointBonus = 0.2,    -- +20% za ustany skok za punktem K
	FallMultiplier = 0.3, -- upadek = 30% nagrody
	RecordBonus = 150,    -- premia za rekord życiowy (x numer skoczni)
	MinCoins = 5,
}

Config.Daily = {
	Base = 250,
	PerStreak = 75,
	MaxStreak = 7,
	Cooldown = 20 * 3600, -- co ile można odebrać
	Expire = 48 * 3600,   -- po jakim czasie seria się zeruje
}

---------------------------------------------------------------------
-- MONETYZACJA  (wpisz ID z Creator Hub > Monetization; 0 = wyłączone)
---------------------------------------------------------------------
Config.Products = {
	{ Key = "coins_small", Id = 0, Coins = 1000, Name = "Sakiewka monet", Hint = "ok. 25 R$" },
	{ Key = "coins_medium", Id = 0, Coins = 5000, Name = "Worek monet", Hint = "ok. 99 R$" },
	{ Key = "coins_large", Id = 0, Coins = 20000, Name = "Skrzynia monet", Hint = "ok. 299 R$" },
	{ Key = "starter", Id = 0, Coins = 5000, Item = "suit_nat_pol", OneTime = true, Name = "Pakiet Startowy", Hint = "ok. 49 R$ – 5000 monet + kombinezon Polski" },
	{ Key = "item_suit_aurora", Id = 0, Item = "suit_aurora", Name = "Kombinezon Zorza Polarna", Hint = "ok. 149 R$" },
	{ Key = "item_suit_lava", Id = 0, Item = "suit_lava", Name = "Kombinezon Lawa", Hint = "ok. 149 R$" },
	{ Key = "item_suit_galaxy", Id = 0, Item = "suit_galaxy", Name = "Kombinezon Galaktyka", Hint = "ok. 149 R$" },
	{ Key = "item_skis_kometa", Id = 0, Item = "skis_kometa", Name = "Narty Kometa Neon", Hint = "ok. 199 R$" },
	{ Key = "item_helmet_crystal", Id = 0, Item = "helmet_crystal", Name = "Kask Kryształ", Hint = "ok. 99 R$" },
	-- kosmetyka premium (etap 6) – tylko wygląd
	{ Key = "item_trail_rainbow", Id = 0, Item = "trail_rainbow", Name = "Smuga Tęczowa", Hint = "ok. 79 R$" },
	{ Key = "item_landfx_fireworks", Id = 0, Item = "landfx_fireworks", Name = "Fajerwerki przy lądowaniu", Hint = "ok. 99 R$" },
	{ Key = "item_cel_dance", Id = 0, Item = "cel_dance", Name = "Cieszynka: Taniec", Hint = "ok. 59 R$" },
}

Config.ProductByItem = {}
for _, p in ipairs(Config.Products) do
	if p.Item and not p.OneTime then
		Config.ProductByItem[p.Item] = p
	end
end

Config.GamePasses = {
	DoubleCoins = { Id = 0, Name = "2x Monety", Desc = "Podwójne monety za każdy skok", Hint = "ok. 149 R$" },
	VIP = { Id = 0, Name = "VIP", Desc = "+25% monet, Złote Narty i Złoty Kask", Hint = "ok. 249 R$" },
}

Config.VIP_COIN_BONUS = 1.25

return Config
