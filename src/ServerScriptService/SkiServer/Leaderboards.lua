--[[
	Leaderboards (ModuleScript)  –  ServerScriptService > SkiServer > Leaderboards
	Globalne rekordy odległości (OrderedDataStore) dla każdej skoczni,
	wyświetlane na tablicach w lobby. Odświeżanie co 60 s.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Config"))

local Leaderboards = {}

local REFRESH = 60
local stores = {}
local boards = {}
local nameCache = {}

for _, hill in ipairs(Config.Hills) do
	pcall(function()
		stores[hill.Id] = DataStoreService:GetOrderedDataStore("Rekordy_" .. hill.Id)
	end)
end

local function getName(userId)
	if nameCache[userId] then
		return nameCache[userId]
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	name = ok and name or ("Gracz " .. userId)
	nameCache[userId] = name
	return name
end

-- zapisuje rekord gracza (wywoływane tylko przy nowym rekordzie życiowym)
function Leaderboards.Submit(player, hillId, distance)
	local store = stores[hillId]
	if not store then return end
	nameCache[player.UserId] = player.Name
	local value = math.floor(distance * 10 + 0.5)
	task.spawn(function()
		pcall(function()
			store:UpdateAsync(tostring(player.UserId), function(old)
				if old and old >= value then
					return nil
				end
				return value
			end)
		end)
	end)
end

local function refresh(hillId)
	local rows = boards[hillId]
	local store = stores[hillId]
	if not rows then return end
	if not store then
		rows[1].Text = "  Rekordy dostępne po opublikowaniu gry"
		return
	end
	local ok, page = pcall(function()
		return store:GetSortedAsync(false, 10):GetCurrentPage()
	end)
	if not ok then
		rows[1].Text = "  Rekordy dostępne po opublikowaniu gry"
		return
	end
	for i = 1, 10 do
		local entry = page[i]
		if entry then
			local uid = tonumber(entry.key)
			local name = uid and getName(uid) or entry.key
			rows[i].Text = string.format("  %d.  %s  —  %.1f m", i, name, entry.value / 10)
		else
			rows[i].Text = string.format("  %d.  ---", i)
		end
	end
end

-- dodatkowe tablice (np. klasyfikacja generalna Pucharu Świata)
local extra = {}

function Leaderboards.RegisterBoard(storeName, rows, fmt)
	if not rows then return end
	local store
	pcall(function()
		store = DataStoreService:GetOrderedDataStore(storeName)
	end)
	extra[storeName] = { store = store, rows = rows, fmt = fmt or tostring }
	task.spawn(function()
		while true do
			local e = extra[storeName]
			if e.store then
				local ok, page = pcall(function()
					return e.store:GetSortedAsync(false, #e.rows):GetCurrentPage()
				end)
				if ok then
					for i = 1, #e.rows do
						local entry = page[i]
						if entry then
							local uid = tonumber(entry.key)
							e.rows[i].Text = string.format("  %d.  %s  —  %s", i, uid and getName(uid) or entry.key, e.fmt(entry.value))
						else
							e.rows[i].Text = string.format("  %d.  ---", i)
						end
					end
				else
					e.rows[1].Text = "  Ranking dostępny po opublikowaniu gry"
				end
			else
				e.rows[1].Text = "  Ranking dostępny po opublikowaniu gry"
			end
			task.wait(REFRESH)
		end
	end)
end

function Leaderboards.SubmitRaw(storeName, player, value)
	local e = extra[storeName]
	if not e or not e.store then return end
	nameCache[player.UserId] = player.Name
	task.spawn(function()
		pcall(function()
			e.store:SetAsync(tostring(player.UserId), math.floor(value))
		end)
	end)
end

function Leaderboards.Init(boardRows)
	boards = boardRows
	task.spawn(function()
		while true do
			for _, hill in ipairs(Config.Hills) do
				refresh(hill.Id)
				task.wait(1)
			end
			task.wait(REFRESH)
		end
	end)
end

return Leaderboards
