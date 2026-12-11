--[[
	DataManager (ModuleScript)  –  ServerScriptService > SkiServer > DataManager
	Zapis postępów graczy w DataStore: ponawianie prób, autozapis, zapis przy wyjściu
	i zamknięciu serwera. Jeśli DataStore nie działa (np. Studio bez dostępu do API),
	gra działa dalej, ale postępy nie są zapisywane.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Config"))

local DataManager = {}

local STORE_NAME = "SkokiNarciarskie_v1"
local AUTOSAVE_INTERVAL = 90
local MAX_PURCHASE_HISTORY = 100

local store
do
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(STORE_NAME)
	end)
	if not ok then
		warn("[DataManager] DataStore niedostępny: " .. tostring(err))
	end
end

local profiles = {}  -- [Player] = data
local meta = {}      -- [Player] = { noSave = bool, dirty = bool }
DataManager.Loaded = Instance.new("BindableEvent")

local function deepCopy(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = type(v) == "table" and deepCopy(v) or v
	end
	return c
end

local function defaultProfile()
	local owned = {}
	for _, id in pairs(Config.DefaultEquipped) do
		owned[id] = true
	end
	return {
		Version = 1,
		Coins = 200,
		Owned = owned,
		Equipped = deepCopy(Config.DefaultEquipped),
		Hills = { K60 = true },
		Best = {},
		BestPoints = {},
		TotalJumps = 0,
		LastDaily = 0,
		DailyStreak = 0,
		Purchases = {},
		PurchaseOrder = {},
		Skills = { takeoff = 0, balance = 0, flight = 0, landing = 0 },
		Settings = { Camera = "behind" },
		Bought = {},
		WCPoints = 0,
		Wins = 0,
		Podiums = 0,
		Starts = 0,
		TourWins = 0,
		TutorialDone = false,
		-- etap 3 (misje / osiągnięcia / poziom) – uzupełniane przez Progression.Ensure
		Stats = {},
		Achievements = {},
		Missions = { Day = 0, List = {} },
		QuickPaid = { T = 0, N = 0 }, -- limit nagradzanych szybkich konkursów (okno godzinowe)
	}
end

-- uzupełnia brakujące pola (np. po aktualizacji gry)
local function reconcile(data)
	local def = defaultProfile()
	for k, v in pairs(def) do
		if data[k] == nil then
			data[k] = v
		end
	end
	for cat, id in pairs(Config.DefaultEquipped) do
		data.Owned[id] = true
		if not data.Equipped[cat] or not Config.ItemsById[data.Equipped[cat]] then
			data.Equipped[cat] = id
		end
	end
	data.Hills.K60 = true
	for k, v in pairs(def.Skills) do
		if type(data.Skills[k]) ~= "number" then
			data.Skills[k] = v
		end
	end
	return data
end

local function keyFor(player)
	return "gracz_" .. player.UserId
end

function DataManager.IsEnabled()
	return store ~= nil
end

function DataManager.Load(player)
	local data, success = nil, false
	if store then
		for attempt = 1, 4 do
			success = pcall(function()
				data = store:GetAsync(keyFor(player))
			end)
			if success then
				break
			end
			task.wait(attempt * 1.5)
		end
	end
	if not player.Parent then
		return nil
	end
	local m = { noSave = false, dirty = false }
	if not store or not success then
		-- nie udało się wczytać: dajemy profil tymczasowy i NIE nadpisujemy zapisu
		m.noSave = true
		data = nil
	end
	profiles[player] = reconcile(type(data) == "table" and data or defaultProfile())
	meta[player] = m
	DataManager.Loaded:Fire(player, profiles[player])
	return profiles[player]
end

function DataManager.Get(player)
	return profiles[player]
end

function DataManager.WaitFor(player, timeout)
	local t0 = os.clock()
	while not profiles[player] and player.Parent and os.clock() - t0 < (timeout or 15) do
		task.wait(0.1)
	end
	return profiles[player]
end

function DataManager.SavingEnabled(player)
	return store ~= nil and meta[player] ~= nil and not meta[player].noSave
end

function DataManager.MarkDirty(player)
	if meta[player] then
		meta[player].dirty = true
	end
end

function DataManager.RecordPurchase(player, purchaseId)
	local data = profiles[player]
	if not data then return end
	data.Purchases[purchaseId] = os.time()
	table.insert(data.PurchaseOrder, purchaseId)
	while #data.PurchaseOrder > MAX_PURCHASE_HISTORY do
		local old = table.remove(data.PurchaseOrder, 1)
		data.Purchases[old] = nil
	end
end

-- zwraca true, jeśli zapis się udał (albo zapisy są wyłączone)
function DataManager.SaveNow(player)
	local data = profiles[player]
	if not data then
		return false
	end
	if not DataManager.SavingEnabled(player) then
		return store == nil -- w Studio bez DataStore traktujemy jako sukces
	end
	local ok = false
	for attempt = 1, 3 do
		ok = pcall(function()
			store:UpdateAsync(keyFor(player), function()
				return data
			end)
		end)
		if ok then
			break
		end
		task.wait(attempt)
	end
	if ok and meta[player] then
		meta[player].dirty = false
	end
	if not ok then
		warn("[DataManager] Nie udało się zapisać danych gracza " .. player.Name)
	end
	return ok
end

function DataManager.Release(player)
	DataManager.SaveNow(player)
	profiles[player] = nil
	meta[player] = nil
end

-- autozapis
task.spawn(function()
	while true do
		task.wait(AUTOSAVE_INTERVAL)
		for player, m in pairs(meta) do
			if m.dirty and player.Parent then
				task.spawn(DataManager.SaveNow, player)
			end
		end
	end
end)

-- zapis przy zamknięciu serwera
game:BindToClose(function()
	local pending = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if profiles[player] then
			pending += 1
			task.spawn(function()
				DataManager.SaveNow(player)
				pending -= 1
			end)
		end
	end
	local t0 = os.clock()
	while pending > 0 and os.clock() - t0 < 25 do
		task.wait(0.2)
	end
end)

return DataManager
