--[[
	Tournaments (ModuleScript)  –  ServerScriptService > SkiServer > Tournaments
	Turnieje Pucharu Świata między graczami, o stałych godzinach:
	  co 20 minut (o :00, :20, :40 czasu UTC – jednocześnie na wszystkich serwerach)
	  kolejny obiekt z kalendarza PŚ. Fazy: trening i zapisy -> 1. seria -> seria
	  finałowa (najlepsza 30) -> dekoracja na podium -> wolne skakanie.
	Punkty PŚ jak w prawdziwym cyklu (100, 80, 60...), klasyfikacja generalna,
	cykle liczone łącznie (Turniej Czterech Skoczni, Tour Norweski), nagrody w monetach.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("SkiShared")
local Config = require(Shared:WaitForChild("Config"))
local Venues = require(Shared:WaitForChild("Venues"))
local HillProfile = require(Shared:WaitForChild("HillProfile"))
local Physics = require(Shared:WaitForChild("Physics"))
local Scoring = require(Shared:WaitForChild("Scoring"))

local Tournaments = {}

local deps
local State
local currentSlot = -1
local currentVenue = nil
local currentPhase = nil
local entries = {}      -- [userId] = { userId, name, r1 = {d, p}, r2 = {d, p}, total }
local registered = {}   -- [userId] = true
local finalists = {}    -- [userId] = true
local tourKey = nil
local tourTotals = {}   -- [userId] = { name, points }
local bots = {}         -- rywale-boty obecnego konkursu (userId < 0)

local PRIZES = { 6000, 4000, 2500, 1500, 1200, 1000, 900, 800, 700, 600 }
local PRIZE_TOP30 = 300
local PRIZE_START = 150
local TOUR_WIN_BONUS = 10000

---------------------------------------------------------------------
-- ARENA: strojenie rozbiegu i budowa obiektu
---------------------------------------------------------------------
local function tuneE1(venue)
	local lo, hi = 8, 120
	local limit = venue.HS * 0.98
	for _ = 1, 20 do
		local mid = (lo + hi) / 2
		Config.HillsById.ARENA = Venues.HillConfig(venue, mid)
		HillProfile.Invalidate("ARENA")
		local d = Physics.SimulateJump("ARENA", deps.RefStats, 0.6, 1, 0.6, Config.Gates.Base, venue.Temp)
		if d > limit then
			hi = mid
		else
			lo = mid
		end
		task.wait()
	end
	return math.floor(lo * 10 + 0.5) / 10
end

local function setupArena(venue)
	local e1 = tuneE1(venue)
	Config.HillsById.ARENA = Venues.HillConfig(venue, e1)
	HillProfile.Invalidate("ARENA")
	State:SetAttribute("ArenaE1", e1)
	State:SetAttribute("ArenaVenue", venue.Id)
	State:SetAttribute("Temp_ARENA", venue.Temp)
	State:SetAttribute("Gust_ARENA", venue.Wind[3])
	deps.BuildArena(venue)
	State:SetAttribute("Gate_ARENA", deps.IdealGate(Config.HillsById.ARENA))
end

---------------------------------------------------------------------
-- RYWALE-BOTY
---------------------------------------------------------------------
local function makeBots()
	bots = {}
	local cfg = Config.Bots
	local rng = Random.new()
	local names = table.clone(cfg.Names)
	for i = 1, math.min(cfg.Count, #names) do
		local n = table.remove(names, rng:NextInteger(1, #names))
		table.insert(bots, {
			-- ujemne ID od -1001, żeby nie kolidowały z graczami testowymi w Studio (-1, -2, …)
			userId = -1000 - i, name = n[2] .. " " .. n[1], bot = true,
			skill = rng:NextNumber(cfg.SkillMin, cfg.SkillMax),
		})
	end
end

-- odległość i noty bota wokół punktu K (realistyczny rozrzut, czasem upadek)
function Tournaments.BotJump(hill, skill, wind, gate, rng)
	rng = rng or Random.new()
	local K, HS = hill.K, hill.HS
	local fall = rng:NextNumber() < 0.04 * (1 - skill) + 0.01
	local d = K * (0.84 + 0.2 * skill) + rng:NextNumber(-1, 1) * K * 0.05
	d = math.clamp(d, K * 0.6, HS * 1.03)
	local landing = fall and "fall" or (rng:NextNumber() < 0.55 + 0.35 * skill and "telemark" or "two")
	return Scoring.Compute(hill, {
		distance = d, landing = landing, takeoffQ = 0.6 + 0.4 * skill, balAvg = (1 - skill) * 0.25, balMax = 0.4,
		wind = wind or 0, gate = gate or Config.Gates.Base,
	}, rng)
end

local broadcast -- niżej

local function botJump(bot, round)
	local hill = Config.HillsById.ARENA
	if not hill then return end
	local res = Tournaments.BotJump(hill, bot.skill, State:GetAttribute("Wind_ARENA"), State:GetAttribute("Gate_ARENA"))
	local e = entries[bot.userId] or { userId = bot.userId, name = bot.name, bot = true }
	entries[bot.userId] = e
	e[round] = { d = res.Distance, p = res.Total }
	broadcast()
end

-- boty oddają skoki w losowych chwilach serii (jak kolejni zawodnicy)
local function scheduleBots(round, window)
	local slot = currentSlot
	for _, b in ipairs(bots) do
		if round == "r1" or finalists[b.userId] then
			task.delay(math.random(6, window), function()
				local phaseOk = currentPhase and ((round == "r1" and currentPhase.Id == "round1") or (round == "r2" and currentPhase.Id == "final"))
				if currentSlot == slot and phaseOk then
					botJump(b, round)
				end
			end)
		end
	end
end

---------------------------------------------------------------------
-- WYNIKI
---------------------------------------------------------------------
local function ranking()
	local list = {}
	for _, e in pairs(entries) do
		if e.r1 then
			e.total = math.floor(((e.r1 and e.r1.p or 0) + (e.r2 and e.r2.p or 0)) * 10 + 0.5) / 10
			table.insert(list, e)
		end
	end
	table.sort(list, function(a, b)
		if a.total ~= b.total then
			return a.total > b.total
		end
		return (a.r1 and a.r1.d or 0) > (b.r1 and b.r1.d or 0)
	end)
	return list
end

local function snapshot()
	local list = ranking()
	local out = {}
	for i, e in ipairs(list) do
		out[i] = {
			UserId = e.userId, Name = e.name, Place = i, Total = e.total, Bot = e.bot == true,
			R1D = e.r1 and e.r1.d, R1P = e.r1 and e.r1.p,
			R2D = e.r2 and e.r2.d, R2P = e.r2 and e.r2.p,
		}
	end
	local reg = {}
	for uid in pairs(registered) do
		table.insert(reg, uid)
	end
	local tour = {}
	if tourKey then
		for uid, t in pairs(tourTotals) do
			table.insert(tour, { UserId = uid, Name = t.name, Points = t.points })
		end
		table.sort(tour, function(a, b) return a.Points > b.Points end)
	end
	return {
		VenueId = currentVenue and currentVenue.Id,
		Phase = currentPhase and currentPhase.Id,
		Results = out,
		Registered = reg,
		Finalists = (function()
			local arr = {}
			for uid in pairs(finalists) do table.insert(arr, uid) end
			return arr
		end)(),
		TourKey = tourKey,
		Tour = tour,
	}
end

function broadcast()
	deps.TourUpdate:FireAllClients(snapshot())
end

---------------------------------------------------------------------
-- FAZY
---------------------------------------------------------------------
local function onRound1()
	local hill = Config.HillsById.ARENA
	if hill then
		-- belka na całą serię (jak w prawdziwych zawodach)
		State:SetAttribute("Gate_ARENA", deps.IdealGate(hill))
	end
	deps.notifyAll(string.format("🏆 %s %s – START 1. SERII! Masz jeden skok (belka %d).",
		currentVenue.Flag, currentVenue.Place, State:GetAttribute("Gate_ARENA") or 10), "good")
	scheduleBots("r1", 200)
end

local function onFinal()
	finalists = {}
	local list = ranking()
	for i, e in ipairs(list) do
		if i <= Venues.Schedule.Finalists then
			finalists[e.userId] = true
		end
	end
	local hill = Config.HillsById.ARENA
	if hill then
		State:SetAttribute("Gate_ARENA", deps.IdealGate(hill))
	end
	deps.notifyAll(string.format("🏆 %s – SERIA FINAŁOWA! Startuje najlepsza %d.", currentVenue.Place, Venues.Schedule.Finalists), "good")
	scheduleBots("r2", 150)
end

local function onCeremony()
	local list = ranking()
	local humans = 0
	for _, e in ipairs(list) do
		if not e.bot then humans += 1 end
	end
	if humans == 0 then
		local winner = list[1]
		deps.notifyAll("🏆 Konkurs w " .. currentVenue.Place .. (winner and (" wygrał " .. winner.name) or " bez uczestników")
			.. ". Zapisz się na następny i pokonaj rywali!", "info")
		return
	end
	local names = {}
	for place, e in ipairs(list) do
		local player = Players:GetPlayerByUserId(e.userId)
		local data = player and deps.DataManager.Get(player)
		if data then
			-- nagroda zależy od prawdziwego miejsca wśród graczy i botów (samotny gracz nie dostaje już
			-- automatycznie nagrody za 1. miejsce – musi pokonać rywali)
			local coins = PRIZES[place] or (place <= 30 and PRIZE_TOP30 or PRIZE_START)
			coins = math.floor(coins * deps.Monetization.CoinMultiplier(player))
			local wc = Venues.WCPoints[place] or 0
			data.Coins += coins
			data.WCPoints = (data.WCPoints or 0) + wc
			data.Starts = (data.Starts or 0) + 1
			if place <= 3 then data.Podiums = (data.Podiums or 0) + 1 end
			if place == 1 then data.Wins = (data.Wins or 0) + 1 end
			if deps.OnTourResult then deps.OnTourResult(player, data) end
			deps.DataManager.MarkDirty(player)
			deps.pushState(player)
			deps.SubmitWC(player, data.WCPoints)
			deps.notify(player, string.format("🏅 Zająłeś %d. miejsce! +%d pkt PŚ, +%s monet", place, wc, tostring(coins)), "good")
		end
		-- klasyfikacja cyklu tylko dla graczy: boty co konkurs są losowane od nowa
		if tourKey and not e.bot then
			local t = tourTotals[e.userId] or { name = e.name, points = 0 }
			t.points = math.floor((t.points + e.total) * 10 + 0.5) / 10
			tourTotals[e.userId] = t
		end
		if place <= 3 then
			names[place] = { Name = e.name, Total = e.total, UserId = e.userId }
		end
	end
	deps.Podium(names, currentVenue)
	-- koniec cyklu?
	local nextVenue = Venues.VenueForSlot(currentSlot + 1)
	if tourKey and (not nextVenue.Tour or nextVenue.Tour ~= tourKey) then
		local best, bestUid
		for uid, t in pairs(tourTotals) do
			if not best or t.points > best.points then
				best, bestUid = t, uid
			end
		end
		if best then
			local tour = Venues.Tours[tourKey]
			deps.notifyAll(string.format("%s %s wygrywa: %s (%.1f pkt)!", tour.Icon, tour.Name, best.name, best.points), "good")
			local player = Players:GetPlayerByUserId(bestUid)
			local data = player and deps.DataManager.Get(player)
			if data then
				data.Coins += TOUR_WIN_BONUS
				data.TourWins = (data.TourWins or 0) + 1
				deps.DataManager.MarkDirty(player)
				deps.pushState(player)
			end
		end
	end
end

local function startSlot(slot)
	currentSlot = slot
	currentVenue = Venues.VenueForSlot(slot)
	entries, registered, finalists = {}, {}, {}
	makeBots()
	if currentVenue.Tour ~= tourKey then
		tourKey = currentVenue.Tour
		tourTotals = {}
	end
	setupArena(currentVenue)
	deps.SetWeatherFor(currentVenue)
	State:SetAttribute("TourSlot", slot)
	deps.notifyAll(string.format("🏆 Następny konkurs PŚ: %s %s (%s, HS%d). Zapisy otwarte!",
		currentVenue.Flag, currentVenue.Place, currentVenue.Hill, currentVenue.HS), "good")
end

---------------------------------------------------------------------
-- API DLA SERWERA
---------------------------------------------------------------------
function Tournaments.Register(player)
	if not currentPhase then return { ok = false, msg = "Brak konkursu" } end
	if currentPhase.Id ~= "training" and currentPhase.Id ~= "round1" then
		return { ok = false, msg = "Zapisy są zamknięte – poczekaj na następny konkurs" }
	end
	registered[player.UserId] = true
	broadcast()
	return { ok = true }
end

-- czy gracz może teraz oddać skok konkursowy; zwraca runda albo nil + komunikat
function Tournaments.CanJump(player)
	if not currentPhase then return nil, "Brak konkursu" end
	local uid = player.UserId
	local e = entries[uid]
	if currentPhase.Id == "round1" then
		if not registered[uid] then
			registered[uid] = true -- późny zapis
		end
		if e and e.r1 then return nil, "Skok w 1. serii już oddany" end
		return "r1"
	elseif currentPhase.Id == "final" then
		if not finalists[uid] then return nil, "Nie awansowałeś do finału" end
		if e and e.r2 then return nil, "Skok finałowy już oddany" end
		return "r2"
	end
	return nil, "Teraz trwa: " .. currentPhase.Name
end

function Tournaments.RecordJump(player, round, distance, points)
	local uid = player.UserId
	local e = entries[uid] or { userId = uid, name = player.DisplayName }
	entries[uid] = e
	e[round] = { d = distance, p = points }
	broadcast()
	local list = ranking()
	for i, x in ipairs(list) do
		if x.userId == uid then
			return i, #list
		end
	end
	return nil, #list
end

function Tournaments.Snapshot()
	return snapshot()
end

function Tournaments.CurrentVenue()
	return currentVenue
end

function Tournaments.IsCompetitionPhase()
	return currentPhase ~= nil and (currentPhase.Id == "round1" or currentPhase.Id == "final" or currentPhase.Id == "ceremony")
end

function Tournaments.Init(d)
	deps = d
	State = d.State
	task.spawn(function()
		while true do
			local now = os.time()
			local slot, phase, left = Venues.PhaseAt(now)
			if slot ~= currentSlot then
				currentPhase = nil
				startSlot(slot)
			end
			if not currentPhase or currentPhase.Id ~= phase.Id then
				local prev = currentPhase
				currentPhase = phase
				State:SetAttribute("TourPhase", phase.Id)
				if prev then
					if phase.Id == "round1" then onRound1()
					elseif phase.Id == "final" then onFinal()
					elseif phase.Id == "ceremony" then onCeremony()
					elseif phase.Id == "free" then
						deps.notifyAll("Wolne skakanie na obiekcie " .. currentVenue.Place .. ". Następny konkurs wkrótce!", "info")
					end
				end
				broadcast()
			end
			State:SetAttribute("TourPhaseEnd", now + left)
			-- przypomnienie o zapisach
			if phase.Id == "training" and (left == 60 or left == 180) then
				deps.notifyAll(string.format("⏰ Konkurs w %s za %d min – zapisz się w zakładce 🏆 TURNIEJE!", currentVenue.Place, left // 60), "info")
			end
			-- poza seriami jury może zmieniać belkę areny
			if (phase.Id == "training" or phase.Id == "free") and now % 20 == 0 and Config.HillsById.ARENA then
				State:SetAttribute("Gate_ARENA", deps.IdealGate(Config.HillsById.ARENA))
			end
			task.wait(1)
		end
	end)
end

return Tournaments
