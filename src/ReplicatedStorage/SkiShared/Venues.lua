--[[
	Venues (ModuleScript)  –  ReplicatedStorage > SkiShared > Venues
	Obiekty Pucharu Świata (sezon 2025/26 i klasyki) z ich prawdziwymi rozmiarami
	(punkt K i HS), typowym wiatrem, temperaturą, porą zawodów i wyglądem okolicy.
	Turnieje odbywają się po kolei według kalendarza (Order).

	Theme:   wygląd okolicy (alps, tatry, nordic, japan, planica, forest)
	Inrun:   "tower" = rozbieg na wieży, "slope" = rozbieg na zboczu góry
	Night:   zawody wieczorem przy reflektorach
	Wind:    { Min, Max, Gust } – typowe warunki (m/s, dodatni = pod narty)
	Accent:  kolory obiektu (bandy, flagi)
]]

local Venues = {}

local function C(r, g, b) return Color3.fromRGB(r, g, b) end

Venues.List = {
	{ Id = "LIL", Order = 1, Place = "Lillehammer", Country = "Norwegia", Flag = "🇳🇴", Hill = "Lysgårdsbakken", K = 123, HS = 140,
		Template = "large", Theme = "nordic", Inrun = "slope", Night = false, Temp = -12, Wind = { -0.8, 1.6, 1.0 }, Accent = { C(190, 20, 40), C(20, 40, 110) } },
	{ Id = "FAL", Order = 2, Place = "Falun", Country = "Szwecja", Flag = "🇸🇪", Hill = "Lugnet", K = 120, HS = 134,
		Template = "large", Theme = "nordic", Inrun = "tower", Night = true, Temp = -8, Wind = { -0.6, 1.2, 0.8 }, Accent = { C(0, 90, 170), C(255, 205, 0) } },
	{ Id = "RUK", Order = 3, Place = "Ruka", Country = "Finlandia", Flag = "🇫🇮", Hill = "Rukatunturi", K = 120, HS = 142,
		Template = "large", Theme = "nordic", Inrun = "tower", Night = true, Temp = -16, Wind = { -1.4, 2.2, 1.6 }, Accent = { C(245, 245, 245), C(20, 60, 160) } },
	{ Id = "WIS", Order = 4, Place = "Wisła", Country = "Polska", Flag = "🇵🇱", Hill = "Malinka", K = 120, HS = 134,
		Template = "large", Theme = "tatry", Inrun = "slope", Night = true, Temp = -4, Wind = { -0.8, 1.4, 1.1 }, Accent = { C(245, 245, 245), C(215, 25, 40) } },
	{ Id = "KLI", Order = 5, Place = "Klingenthal", Country = "Niemcy", Flag = "🇩🇪", Hill = "Vogtland Arena", K = 125, HS = 140,
		Template = "large", Theme = "forest", Inrun = "tower", Night = true, Temp = -5, Wind = { -1.2, 1.8, 1.4 }, Accent = { C(25, 25, 25), C(250, 200, 20) } },
	{ Id = "ENG", Order = 6, Place = "Engelberg", Country = "Szwajcaria", Flag = "🇨🇭", Hill = "Gross-Titlis", K = 125, HS = 140,
		Template = "large", Theme = "alps", Inrun = "slope", Night = false, Temp = -6, Wind = { -0.8, 1.4, 1.0 }, Accent = { C(210, 20, 30), C(245, 245, 245) } },
	{ Id = "OBE", Order = 7, Place = "Oberstdorf", Country = "Niemcy", Flag = "🇩🇪", Hill = "Schattenberg", K = 120, HS = 137, Tour = "TCS",
		Template = "large", Theme = "alps", Inrun = "slope", Night = true, Temp = -3, Wind = { -0.8, 1.2, 0.9 }, Accent = { C(25, 25, 25), C(220, 30, 30) } },
	{ Id = "GAP", Order = 8, Place = "Garmisch-Partenkirchen", Country = "Niemcy", Flag = "🇩🇪", Hill = "Große Olympiaschanze", K = 125, HS = 142, Tour = "TCS",
		Template = "large", Theme = "alps", Inrun = "tower", Night = false, Temp = -4, Wind = { -1.4, 1.0, 1.1 }, Accent = { C(250, 200, 20), C(25, 25, 25) } },
	{ Id = "INN", Order = 9, Place = "Innsbruck", Country = "Austria", Flag = "🇦🇹", Hill = "Bergisel", K = 120, HS = 128, Tour = "TCS",
		Template = "large", Theme = "alps", Inrun = "tower", Night = false, Temp = -2, Wind = { -1.6, 1.0, 1.3 }, Accent = { C(200, 20, 35), C(245, 245, 245) } },
	{ Id = "BIS", Order = 10, Place = "Bischofshofen", Country = "Austria", Flag = "🇦🇹", Hill = "Paul-Außerleitner-Schanze", K = 125, HS = 142, Tour = "TCS",
		Template = "large", Theme = "alps", Inrun = "slope", Night = true, Temp = -6, Wind = { -0.6, 1.0, 0.7 }, Accent = { C(200, 20, 35), C(245, 245, 245) } },
	{ Id = "ZAK", Order = 11, Place = "Zakopane", Country = "Polska", Flag = "🇵🇱", Hill = "Wielka Krokiew", K = 125, HS = 140,
		Template = "large", Theme = "tatry", Inrun = "slope", Night = true, Temp = -5, Wind = { -1.2, 2.0, 1.5 }, Accent = { C(245, 245, 245), C(215, 25, 40) } },
	{ Id = "SAP", Order = 12, Place = "Sapporo", Country = "Japonia", Flag = "🇯🇵", Hill = "Ōkurayama", K = 123, HS = 137,
		Template = "large", Theme = "japan", Inrun = "slope", Night = false, Temp = -7, Wind = { -1.0, 1.6, 1.3 }, Accent = { C(245, 245, 245), C(200, 15, 40) } },
	{ Id = "WIL", Order = 13, Place = "Willingen", Country = "Niemcy", Flag = "🇩🇪", Hill = "Mühlenkopfschanze", K = 130, HS = 147,
		Template = "large", Theme = "forest", Inrun = "slope", Night = true, Temp = -2, Wind = { -1.5, 2.2, 1.7 }, Accent = { C(25, 25, 25), C(250, 200, 20) } },
	{ Id = "LAH", Order = 14, Place = "Lahti", Country = "Finlandia", Flag = "🇫🇮", Hill = "Salpausselkä", K = 116, HS = 130,
		Template = "large", Theme = "nordic", Inrun = "tower", Night = true, Temp = -9, Wind = { -0.9, 1.8, 1.2 }, Accent = { C(245, 245, 245), C(20, 60, 160) } },
	{ Id = "OSL", Order = 15, Place = "Oslo", Country = "Norwegia", Flag = "🇳🇴", Hill = "Holmenkollbakken", K = 120, HS = 134, Tour = "NOR",
		Template = "large", Theme = "nordic", Inrun = "tower", Night = false, Temp = -6, Wind = { -1.2, 1.6, 1.4 }, Accent = { C(190, 20, 40), C(20, 40, 110) } },
	{ Id = "TRO", Order = 16, Place = "Trondheim", Country = "Norwegia", Flag = "🇳🇴", Hill = "Granåsen", K = 124, HS = 138, Tour = "NOR",
		Template = "large", Theme = "nordic", Inrun = "slope", Night = true, Temp = -7, Wind = { -1.3, 1.9, 1.5 }, Accent = { C(190, 20, 40), C(20, 40, 110) } },
	{ Id = "VIK", Order = 17, Place = "Vikersund", Country = "Norwegia", Flag = "🇳🇴", Hill = "Vikersundbakken", K = 200, HS = 240, Tour = "NOR",
		Template = "flying", Theme = "nordic", Inrun = "slope", Night = false, Temp = -5, Wind = { -1.0, 1.6, 1.2 }, Accent = { C(190, 20, 40), C(20, 40, 110) } },
	{ Id = "KUL", Order = 18, Place = "Bad Mitterndorf", Country = "Austria", Flag = "🇦🇹", Hill = "Kulm", K = 200, HS = 235,
		Template = "flying", Theme = "alps", Inrun = "slope", Night = false, Temp = -4, Wind = { -0.8, 1.2, 0.9 }, Accent = { C(200, 20, 35), C(245, 245, 245) } },
	{ Id = "OBF", Order = 19, Place = "Oberstdorf", Country = "Niemcy", Flag = "🇩🇪", Hill = "Heini-Klopfer (mamut)", K = 200, HS = 235,
		Template = "flying", Theme = "alps", Inrun = "slope", Night = false, Temp = -3, Wind = { -0.9, 1.3, 1.0 }, Accent = { C(25, 25, 25), C(220, 30, 30) } },
	{ Id = "PLA", Order = 20, Place = "Planica", Country = "Słowenia", Flag = "🇸🇮", Hill = "Letalnica (finał)", K = 200, HS = 240, Tour = "PLA",
		Template = "flying", Theme = "planica", Inrun = "slope", Night = false, Temp = 0, Wind = { -0.6, 1.2, 0.8 }, Accent = { C(30, 80, 190), C(80, 200, 90) } },
}

Venues.ById = {}
for _, v in ipairs(Venues.List) do
	Venues.ById[v.Id] = v
end

-- cykle turniejowe liczone łącznie (suma punktów z kolejnych konkursów)
Venues.Tours = {
	TCS = { Name = "Turniej Czterech Skoczni", Icon = "🦅" },
	NOR = { Name = "Tour Norweski", Icon = "🌊" },
	PLA = { Name = "Wielki Finał w Planicy", Icon = "🏔" },
}

-- szablony geometrii zeskoku i rozbiegu (dostrojone symulacją)
Venues.Templates = {
	large = {
		Alpha = 35, R1 = 100, Gamma = 11.0, T = 6.5, S = 3.0, Beta = 35, Beta0 = 8, XP = 0.45, XL = 1.05, XU = 1.55,
		MeterValue = 1.8, BasePoints = 60, WindFactor = 9.0, GateFactor = 6.0, E1 = 38.0,
	},
	flying = {
		Alpha = 37, R1 = 120, Gamma = 11.0, T = 7.0, S = 4.0, Beta = 34, Beta0 = 8, XP = 0.45, XL = 1.10, XU = 1.60,
		MeterValue = 1.2, BasePoints = 120, WindFactor = 12.0, GateFactor = 8.0, E1 = 55.1,
	},
}

-- punkty Pucharu Świata za miejsca 1-30
Venues.WCPoints = { 100, 80, 60, 50, 45, 40, 36, 32, 29, 26, 24, 22, 20, 18, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1 }

-- harmonogram turniejów: co SlotLength sekund (liczone od północy UTC, więc wszystkie serwery są zgodne)
Venues.Schedule = {
	SlotLength = 20 * 60,
	Phases = {
		{ Id = "training", Name = "Trening i zapisy", Duration = 5 * 60 },
		{ Id = "round1", Name = "1. seria", Duration = 5 * 60 },
		{ Id = "final", Name = "Seria finałowa", Duration = 4 * 60 },
		{ Id = "ceremony", Name = "Dekoracja", Duration = 1 * 60 },
		{ Id = "free", Name = "Wolne skakanie", Duration = 5 * 60 },
	},
	Finalists = 30,
}

function Venues.SlotIndex(now)
	return math.floor(now / Venues.Schedule.SlotLength)
end

function Venues.VenueForSlot(slot)
	local n = #Venues.List
	return Venues.List[(slot % n) + 1]
end

-- zwraca: slot, faza, sekundy do końca fazy, sekundy od początku slotu
function Venues.PhaseAt(now)
	local slot = Venues.SlotIndex(now)
	local t = now - slot * Venues.Schedule.SlotLength
	local acc = 0
	for _, ph in ipairs(Venues.Schedule.Phases) do
		if t < acc + ph.Duration then
			return slot, ph, acc + ph.Duration - t, t
		end
		acc += ph.Duration
	end
	local last = Venues.Schedule.Phases[#Venues.Schedule.Phases]
	return slot, last, 0, t
end

-- konfiguracja skoczni dla obiektu (E1 = długość rozbiegu, dobierana przez serwer)
function Venues.HillConfig(venue, e1)
	local tpl = Venues.Templates[venue.Template] or Venues.Templates.large
	local h = {}
	for k, v in pairs(tpl) do
		h[k] = v
	end
	h.Id = "ARENA"
	h.Order = 99
	h.Name = venue.Place
	h.K = venue.K
	h.HS = venue.HS
	h.E1 = e1 or tpl.E1
	h.Price = 0
	h.CoinMult = venue.Template == "flying" and 2.2 or 1.9
	h.WindMin = venue.Wind[1]
	h.WindMax = venue.Wind[2]
	h.IsArena = true
	h.VenueId = venue.Id
	return h
end

return Venues
