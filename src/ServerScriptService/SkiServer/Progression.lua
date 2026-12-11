--[[
	Progression (ModuleScript) – ServerScriptService > SkiServer > Progression
	Misje dzienne, osiągnięcia i poziom gracza. Wszystko liczone na serwerze z danych sesji skoku
	(FinishJump) i wyników turniejów – klient tylko wyświetla.
]]

local Players = game:GetService("Players")
local BadgeService = game:GetService("BadgeService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Config"))

local Progression = {}
local deps -- { notify = fn, onLevel = fn(player, level, title) }

local STAT_KEYS = { "Jumps", "Telemarks", "BeyondK", "BestDist", "Perfect", "MaxPoints", "MaxStyle", "HSJumps", "FallStreak" }
local PERFECT_Q = 0.95

local function today()
	return math.floor(os.time() / 86400) -- dzień UTC
end

---------------------------------------------------------------------
-- POZIOM
---------------------------------------------------------------------
-- zwraca poziom, XP w obecnym poziomie i XP potrzebne do następnego
function Progression.LevelInfo(totalXP)
	local L = Config.Level
	local level, rest = 1, totalXP or 0
	while level < L.Max and rest >= L.Need(level) do
		rest -= L.Need(level)
		level += 1
	end
	return level, rest, level < L.Max and L.Need(level) or 0
end

---------------------------------------------------------------------
-- MIGRACJA / UZUPEŁNIANIE PÓL
---------------------------------------------------------------------
function Progression.Ensure(data)
	data.Stats = type(data.Stats) == "table" and data.Stats or {}
	for _, k in ipairs(STAT_KEYS) do
		if type(data.Stats[k]) ~= "number" then
			data.Stats[k] = 0
		end
	end
	data.Achievements = type(data.Achievements) == "table" and data.Achievements or {}
	if type(data.XP) ~= "number" then
		-- stare zapisy: XP za już oddane skoki, bez nagród za „zaległe” awanse
		data.XP = (data.TotalJumps or 0) * 15
		data.Stats.Jumps = math.max(data.Stats.Jumps, data.TotalJumps or 0)
		data.LevelRewarded = Progression.LevelInfo(data.XP)
	end
	if type(data.LevelRewarded) ~= "number" then
		data.LevelRewarded = Progression.LevelInfo(data.XP)
	end
	if type(data.Missions) ~= "table" then
		data.Missions = { Day = 0, List = {} }
	end
end

---------------------------------------------------------------------
-- MISJE
---------------------------------------------------------------------
local MISSION_BY_ID = {}
for _, m in ipairs(Config.Missions) do
	MISSION_BY_ID[m.Id] = m
end

local function rollMissions(data)
	local rng = Random.new()
	local pool = table.clone(Config.Missions)
	local list = {}
	-- skocznie, które gracz ma (do misji „na skoczni X”)
	local owned = {}
	for _, h in ipairs(Config.Hills) do
		if data.Hills[h.Id] then
			table.insert(owned, h)
		end
	end
	while #list < Config.MissionsPerDay and #pool > 0 do
		local m = table.remove(pool, rng:NextInteger(1, #pool))
		local goal = rng:NextInteger(m.Goal[1], m.Goal[2])
		local entry = { Id = m.Id, Goal = goal, Progress = 0, Done = false, Reward = m.Reward }
		if m.Id == "jumpsHill" then
			local h = owned[rng:NextInteger(1, math.max(#owned, 1))]
			if not h then continue end
			entry.Hill = h.Id
			entry.Text = string.format(m.Text, goal, "skoczni K-" .. h.K)
		else
			entry.Text = string.format(m.Text, goal)
		end
		table.insert(list, entry)
	end
	data.Missions = { Day = today(), List = list }
end

-- nowe misje o północy UTC
function Progression.RefreshMissions(data)
	Progression.Ensure(data)
	if data.Missions.Day ~= today() then
		rollMissions(data)
		return true
	end
	return false
end

local function bumpMission(player, data, id, amount, hillId, out)
	for _, e in ipairs(data.Missions.List) do
		if e.Id == id and not e.Done and (not e.Hill or e.Hill == hillId) then
			e.Progress = math.min(e.Goal, e.Progress + (amount or 1))
			if e.Progress >= e.Goal then
				e.Done = true
				data.Coins += e.Reward
				table.insert(out.missions, { Text = e.Text, Reward = e.Reward })
				if deps and deps.notify then
					deps.notify(player, "🎯 Misja wykonana: " .. e.Text .. "  +" .. e.Reward .. " 💰", "good")
				end
			end
		end
	end
end

local function setMission(data, id, value)
	for _, e in ipairs(data.Missions.List) do
		if e.Id == id and not e.Done then
			e.Progress = math.min(e.Goal, value)
		end
	end
end

---------------------------------------------------------------------
-- OSIĄGNIĘCIA
---------------------------------------------------------------------
local function statValue(data, key)
	if key == "Starts" or key == "Podiums" or key == "Wins" or key == "DailyStreak" then
		return data[key] or 0
	elseif key == "Level" then
		return (Progression.LevelInfo(data.XP))
	elseif key == "HillsOwned" then
		local n = 0
		for _, h in ipairs(Config.Hills) do
			if data.Hills[h.Id] then n += 1 end
		end
		return n
	elseif key:sub(1, 2) == "K_" then
		return data.Stats[key] or 0
	end
	return data.Stats[key] or 0
end

local function awardBadge(player, badgeId)
	if not badgeId or badgeId == 0 then return end
	task.spawn(function()
		pcall(function()
			if not BadgeService:UserHasBadgeAsync(player.UserId, badgeId) then
				BadgeService:AwardBadge(player.UserId, badgeId)
			end
		end)
	end)
end

-- sprawdza wszystkie osiągnięcia (wywoływane po skoku, turnieju, nagrodzie dziennej, zakupie skoczni)
function Progression.Check(player, data, out)
	Progression.Ensure(data)
	out = out or { achievements = {}, missions = {} }
	for _, a in ipairs(Config.Achievements) do
		if not data.Achievements[a.Id] and statValue(data, a.Stat) >= a.Need then
			data.Achievements[a.Id] = true
			data.Coins += a.Reward
			table.insert(out.achievements, { Icon = a.Icon, Name = a.Name, Reward = a.Reward })
			awardBadge(player, a.BadgeId)
			if deps and deps.notify then
				deps.notify(player, string.format("%s Osiągnięcie: %s  +%d 💰", a.Icon, a.Name, a.Reward), "good")
			end
		end
	end
	return out
end

---------------------------------------------------------------------
-- XP i AWANSE
---------------------------------------------------------------------
local function addXP(player, data, xp, out)
	local before = Progression.LevelInfo(data.XP)
	data.XP += xp
	local after = Progression.LevelInfo(data.XP)
	out.xp = xp
	if after > before then
		-- nagroda za każdy nowy poziom (tylko raz – LevelRewarded)
		for lvl = math.max(before + 1, data.LevelRewarded + 1), after do
			local r = Config.Level.Reward(lvl)
			data.Coins += r
			out.levelReward = (out.levelReward or 0) + r
		end
		data.LevelRewarded = math.max(data.LevelRewarded, after)
		out.levelUp = after
		out.title = Config.TitleFor(after)
		if deps and deps.onLevel then
			deps.onLevel(player, after, out.title)
		end
	end
end

---------------------------------------------------------------------
-- PO SKOKU (wywołuje FinishJump z danymi zweryfikowanymi przez serwer)
-- j = { hillId, distance, landing, takeoffQ, points, style, K, HS, tour }
---------------------------------------------------------------------
function Progression.OnJump(player, data, j)
	Progression.Ensure(data)
	Progression.RefreshMissions(data)
	local out = { achievements = {}, missions = {} }
	local st = data.Stats
	local stood = j.landing ~= "fall"
	local beyondK = stood and j.distance >= j.K
	st.Jumps += 1
	if j.landing == "telemark" then st.Telemarks += 1 end
	if beyondK then
		st.BeyondK += 1
		if j.hillId ~= "ARENA" then
			st["K_" .. j.hillId] = (st["K_" .. j.hillId] or 0) + 1
		end
	end
	if stood then
		st.BestDist = math.max(st.BestDist, j.distance)
		if j.distance >= j.HS then st.HSJumps += 1 end
		st.FallStreak += 1 -- seria skoków bez upadku
	else
		st.FallStreak = 0
	end
	if (j.takeoffQ or 0) >= PERFECT_Q then st.Perfect += 1 end
	st.MaxPoints = math.max(st.MaxPoints, j.points or 0)
	st.MaxStyle = math.max(st.MaxStyle, j.style or 0)

	-- misje
	bumpMission(player, data, "jumps", 1, nil, out)
	bumpMission(player, data, "jumpsHill", 1, j.hillId, out)
	if j.landing == "telemark" then bumpMission(player, data, "telemark", 1, nil, out) end
	if beyondK then bumpMission(player, data, "beyondK", 1, nil, out) end
	if (j.takeoffQ or 0) >= PERFECT_Q then bumpMission(player, data, "perfect", 1, nil, out) end
	setMission(data, "streak", st.FallStreak)
	bumpMission(player, data, "streak", 0, nil, out)

	-- XP
	local L = Config.Level
	local xp = stood and (L.Base + math.floor((j.points or 0) / L.PointsDiv)) or L.Fall
	if j.landing == "telemark" then xp += L.Telemark end
	if beyondK then xp += L.BeyondK end
	addXP(player, data, xp, out)

	Progression.Check(player, data, out)
	return out
end

-- start w konkursie PŚ (wynik konkursu liczony w Tournaments)
function Progression.OnTour(player, data)
	Progression.Ensure(data)
	Progression.RefreshMissions(data)
	local out = { achievements = {}, missions = {} }
	bumpMission(player, data, "tour", 1, nil, out)
	Progression.Check(player, data, out)
	return out
end

---------------------------------------------------------------------
-- STAN DLA KLIENTA
---------------------------------------------------------------------
function Progression.State(data)
	Progression.Ensure(data)
	local level, cur, need = Progression.LevelInfo(data.XP)
	local missions = {}
	for _, e in ipairs(data.Missions.List) do
		table.insert(missions, { Text = e.Text, Progress = e.Progress, Goal = e.Goal, Reward = e.Reward, Done = e.Done })
	end
	return {
		Level = level, XP = cur, XPNeed = need, Title = Config.TitleFor(level),
		Missions = missions, Achievements = data.Achievements,
	}
end

---------------------------------------------------------------------
-- TYTUŁ NAD GŁOWĄ
---------------------------------------------------------------------
function Progression.ApplyTitle(player, data)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head then return end
	local level = Progression.LevelInfo(data.XP or 0)
	local bb = head:FindFirstChild("TytulGracza")
	if not bb then
		bb = Instance.new("BillboardGui")
		bb.Name = "TytulGracza"
		bb.Size = UDim2.fromOffset(220, 34)
		bb.StudsOffset = Vector3.new(0, 3.2, 0)
		bb.MaxDistance = 90
		bb.LightInfluence = 0
		local l = Instance.new("TextLabel")
		l.Name = "Tekst"
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBlack
		l.TextScaled = true
		l.TextColor3 = Color3.fromRGB(255, 220, 90)
		l.TextStrokeTransparency = 0.3
		l.Parent = bb
		bb.Parent = head
	end
	bb.Tekst.Text = string.format("⭐%d %s", level, Config.TitleFor(level))
end

function Progression.Init(d)
	deps = d
end

return Progression
