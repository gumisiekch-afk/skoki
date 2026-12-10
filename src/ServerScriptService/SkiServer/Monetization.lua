--[[
	Monetization (ModuleScript)  –  ServerScriptService > SkiServer > Monetization
	Zakupy za Robux: pakiety monet (Developer Products) i przepustki (Game Passes).
	ProcessReceipt jest odporny na duplikaty: każdy zakup jest zapisywany w profilu
	i przyznawany tylko raz, dopiero po udanym zapisie danych.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Config"))

local Monetization = {}

local DataManager
local onChanged = function() end
local notify = function() end
local passCache = {} -- [Player] = { DoubleCoins = bool, VIP = bool }

local productsById = {}
for _, p in ipairs(Config.Products) do
	if p.Id and p.Id > 0 then
		productsById[p.Id] = p
	end
end

local function checkPasses(player)
	local cache = {}
	for key, pass in pairs(Config.GamePasses) do
		cache[key] = false
		if pass.Id and pass.Id > 0 then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id)
			end)
			cache[key] = ok and owns or false
		end
	end
	passCache[player] = cache
	onChanged(player)
end

function Monetization.HasPass(player, key)
	local c = passCache[player]
	return c ~= nil and c[key] == true
end

function Monetization.GetPasses(player)
	return {
		DoubleCoins = Monetization.HasPass(player, "DoubleCoins"),
		VIP = Monetization.HasPass(player, "VIP"),
	}
end

function Monetization.CoinMultiplier(player)
	local m = 1
	if Monetization.HasPass(player, "DoubleCoins") then
		m *= 2
	end
	if Monetization.HasPass(player, "VIP") then
		m *= Config.VIP_COIN_BONUS
	end
	return m
end

local function processReceipt(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = DataManager.WaitFor(player, 10)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(receipt.PurchaseId)
	if data.Purchases[purchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local product = productsById[receipt.ProductId]
	if not product then
		warn("[Monetization] Nieznany produkt: " .. tostring(receipt.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local coins = product.Coins or 0
	local item = product.Item and Config.ItemsById[product.Item]
	local hadItem = item and data.Owned[item.Id]
	data.Coins += coins
	if item then
		data.Owned[item.Id] = true
		data.Equipped[item.Category] = item.Id
	end
	data.Bought = data.Bought or {}
	local hadBought = data.Bought[product.Key]
	data.Bought[product.Key] = true
	DataManager.RecordPurchase(player, purchaseId)
	if not DataManager.SaveNow(player) then
		-- cofamy, Roblox ponowi próbę później
		data.Coins -= coins
		if item and not hadItem then data.Owned[item.Id] = nil end
		data.Bought[product.Key] = hadBought
		data.Purchases[purchaseId] = nil
		local order = data.PurchaseOrder
		if order[#order] == purchaseId then
			table.remove(order)
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	onChanged(player)
	if item then
		notify(player, "Dziękujemy! Odblokowano: " .. item.Name .. " ✨", "good")
	end
	if coins > 0 then
		notify(player, "Dziękujemy! +" .. coins .. " monet 💰", "good")
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function Monetization.Init(dataManager, changedCallback, notifyCallback)
	DataManager = dataManager
	onChanged = changedCallback or onChanged
	notify = notifyCallback or notify

	MarketplaceService.ProcessReceipt = processReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then return end
		for key, pass in pairs(Config.GamePasses) do
			if pass.Id == passId then
				passCache[player] = passCache[player] or {}
				passCache[player][key] = true
				onChanged(player)
				notify(player, "Odblokowano: " .. pass.Name .. " ⭐")
			end
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		task.spawn(checkPasses, player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(checkPasses, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		passCache[player] = nil
	end)
end

return Monetization
