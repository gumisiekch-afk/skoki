--[[
	QuickContest (ModuleScript) – ServerScriptService > SkiServer > QuickContest
	„Szybki konkurs”, dostępny w każdej chwili: gracz + rywale-boty, 2 serie, nagroda wg miejsca.
	Wszystko liczy serwer: wyniki botów, kolejność, nagrody. Klient tylko uruchamia skoki (tryb "quick").
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("SkiShared")
local Config = require(Shared:WaitForChild("Config"))

local QuickContest = {}
local deps -- { State, BotJump(hill, skill, wind, gate, rng), LevelOf(data) }
local contests = {} -- [Player] = { hillId, round, bots, entries, finished }

local function botSkill(level, rng)
	local c = Config.QuickContest
	local base = c.SkillBase + c.SkillPerLevel * (level or 1)
	return math.clamp(base + rng:NextNumber(-c.SkillSpread, c.SkillSpread), 0.15, 0.97)
end

local function ranking(c)
	local list = {}
	for _, e in pairs(c.entries) do
		e.total = math.floor(((e.r1 and e.r1.p or 0) + (e.r2 and e.r2.p or 0)) * 10 + 0.5) / 10
		table.insert(list, e)
	end
	table.sort(list, function(a, b)
		if a.total ~= b.total then return a.total > b.total end
		return (a.r1 and a.r1.d or 0) > (b.r1 and b.r1.d or 0)
	end)
	return list
end

local function snapshot(player, c)
	local out = {}
	local place
	for i, e in ipairs(ranking(c)) do
		out[i] = {
			Name = e.name, Me = e.me == true, Total = e.total,
			R1D = e.r1 and e.r1.d, R2D = e.r2 and e.r2.d,
		}
		if e.me then place = i end
	end
	return {
		HillId = c.hillId, Round = c.round, Finished = c.finished, Results = out, Place = place,
		Count = #out, Prize = c.prize, Paid = c.paid, PaidLeft = c.paidLeft,
		ResetMin = c.paidReset and math.ceil(c.paidReset / 60) or nil,
	}
end

-- boty oddają skoki danej serii (od razu – gracz skacze „ostatni”)
local function botsJump(c, round)
	local hill = Config.HillsById[c.hillId]
	local State = deps.State
	local rng = Random.new()
	for _, b in ipairs(c.bots) do
		local res = deps.BotJump(hill, b.skill, State:GetAttribute("Wind_" .. c.hillId), State:GetAttribute("Gate_" .. c.hillId), rng)
		c.entries[b.id][round] = { d = res.Distance, p = res.Total }
	end
end

function QuickContest.Start(player, data, hillId)
	local hill = type(hillId) == "string" and Config.HillsById[hillId]
	if not hill or hillId == "ARENA" then
		return { ok = false, msg = "Wybierz skocznię" }
	end
	if not data.Hills[hillId] then
		return { ok = false, msg = "Ta skocznia jest zablokowana" }
	end
	-- limit nagradzanych konkursów: liczony przy starcie, więc restartowanie w poszukiwaniu słabszych rywali
	-- zużywa pulę; po jej wyczerpaniu konkurs jest towarzyski (bez monet)
	local qp = data.QuickPaid
	if type(qp) ~= "table" then
		qp = { T = 0, N = 0 }
		data.QuickPaid = qp
	end
	local now = os.time()
	if now - (qp.T or 0) >= 3600 then
		qp.T, qp.N = now, 0
	end
	local limit = Config.QuickContest.PaidPerHour or 5
	local paid = (qp.N or 0) < limit
	if paid then
		qp.N = (qp.N or 0) + 1
	end
	local rng = Random.new()
	local level = deps.LevelOf(data)
	local names = table.clone(Config.Bots.Names)
	local c = {
		hillId = hillId, round = 1, bots = {}, entries = {}, finished = false,
		paid = paid, paidLeft = math.max(0, limit - qp.N),
		paidReset = math.max(0, 3600 - (now - qp.T)),
	}
	c.entries.me = { name = player.DisplayName, me = true }
	for i = 1, math.min(Config.QuickContest.Bots, #names) do
		local n = table.remove(names, rng:NextInteger(1, #names))
		local id = "b" .. i
		table.insert(c.bots, { id = id, skill = botSkill(level, rng) })
		c.entries[id] = { name = n[2] .. " " .. n[1] }
	end
	botsJump(c, "r1")
	contests[player] = c
	return { ok = true, contest = snapshot(player, c) }
end

-- czy gracz może teraz skoczyć w szybkim konkursie na tej skoczni; zwraca "r1"/"r2" albo nil
function QuickContest.CanJump(player, hillId)
	local c = contests[player]
	if not c or c.finished or c.hillId ~= hillId then
		return nil, "Najpierw rozpocznij szybki konkurs"
	end
	local round = c.round == 1 and "r1" or "r2"
	if c.entries.me[round] then
		return nil, "Skok w tej serii już oddany"
	end
	return round
end

-- zapis skoku gracza (dane z FinishJump, zweryfikowane przez serwer); zwraca stan konkursu
function QuickContest.Record(player, data, round, distance, points)
	local c = contests[player]
	if not c or c.finished then return nil end
	c.entries.me[round] = { d = distance, p = points }
	if round == "r1" then
		c.round = 2 -- miejsce po 1. serii liczone tylko z 1. serii (boty skaczą w finale razem z graczem)
	else
		botsJump(c, "r2") -- finał: wszyscy 10 zawodników
		c.finished = true
		local list = ranking(c)
		local place = 1
		for i, e in ipairs(list) do
			if e.me then place = i end
		end
		local hill = Config.HillsById[c.hillId]
		local prize = c.paid and math.floor((Config.QuickContest.Prizes[place] or 0) * (hill.CoinMult or 1)) or 0
		data.Coins += prize
		c.prize = prize
		local top = {}
		for i = 1, math.min(3, #list) do
			top[i] = { Name = list[i].name, Total = list[i].total }
		end
		c.top = top
	end
	local snap = snapshot(player, c)
	snap.Top = c.top
	if c.finished then
		contests[player] = nil
	end
	return snap
end

-- aktywny (niezakończony) konkurs gracza – do powrotu do tabeli po zamknięciu okna wyniku
function QuickContest.Snapshot(player)
	local c = contests[player]
	if not c or c.finished then return nil end
	return snapshot(player, c)
end

function QuickContest.Cancel(player)
	contests[player] = nil
end

function QuickContest.Init(d)
	deps = d
end

return QuickContest
