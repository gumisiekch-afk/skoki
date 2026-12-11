--[[
	UI (ModuleScript)  –  StarterPlayerScripts > SkiClient > UI
	Cały interfejs gry tworzony z kodu: monety, nagroda dzienna, wybór skoczni,
	sklep ze sprzętem, sklep Robux, pomoc, HUD skoku, tablica wyników, powiadomienia.
]]

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Config"))
local Venues = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Venues"))
local Skala = require(script.Parent:WaitForChild("Skala"))
local getScale = function() return 1 end
local SkiState = ReplicatedStorage:WaitForChild("SkiState")

local player = Players.LocalPlayer
local UI = {}

local C = {
	bg = Color3.fromRGB(15, 21, 37),
	panel = Color3.fromRGB(26, 35, 58),
	panel2 = Color3.fromRGB(34, 46, 76),
	accent = Color3.fromRGB(215, 35, 50),
	blue = Color3.fromRGB(40, 110, 230),
	green = Color3.fromRGB(30, 165, 80),
	gold = Color3.fromRGB(255, 196, 40),
	grey = Color3.fromRGB(85, 92, 110),
	text = Color3.new(1, 1, 1),
	sub = Color3.fromRGB(165, 178, 205),
	stroke = Color3.fromRGB(70, 92, 145),
}

local remotes, callbacks
local state = nil
local stateTime = 0
local gui, menus, hud
local modals = {}
local refs = {}
local shopCategory = "skis"

---------------------------------------------------------------------
-- POMOCNICZE
---------------------------------------------------------------------
local function new(class, props, children)
	local o = Instance.new(class)
	local parent
	for k, v in pairs(props or {}) do
		if k == "Parent" then
			parent = v
		else
			o[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = o
	end
	if parent then
		o.Parent = parent
	end
	return o
end

local function corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 12) })
end

local function stroke(color, t)
	return new("UIStroke", { Color = color or C.stroke, Thickness = t or 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

local function label(props)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = props.Font or Enum.Font.GothamBold
	props.TextColor3 = props.TextColor3 or C.text
	props.TextSize = props.TextSize or 18
	return new("TextLabel", props)
end

local function button(text, color, props, onClick)
	props = props or {}
	props.Text = text
	props.BackgroundColor3 = color
	props.Font = props.Font or Enum.Font.GothamBlack
	props.TextColor3 = props.TextColor3 or C.text
	props.TextSize = props.TextSize or 18
	props.AutoButtonColor = true
	local b = new("TextButton", props, { corner(10) })
	if onClick then
		-- zabezpieczenie: jedno kliknięcie może przyjść jako mysz i dotyk naraz
		local last = 0
		b.Activated:Connect(function()
			if os.clock() - last < 0.3 then return end
			last = os.clock()
			onClick()
		end)
	end
	return b
end

local function fmt(n)
	n = math.floor(n or 0)
	local s = tostring(math.abs(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
	out = out:gsub("^ ", "")
	return (n < 0 and "-" or "") .. out
end
UI.Format = fmt

local function isMobile()
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

---------------------------------------------------------------------
-- POWIADOMIENIA
---------------------------------------------------------------------
function UI.Notify(text, kind)
	if not refs.toasts then return end
	local color = kind == "warn" and C.accent or (kind == "good" and C.green or C.panel2)
	local t = label({
		Parent = refs.toasts, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = color, BackgroundTransparency = 0.1, Text = text, TextWrapped = true,
		TextSize = 18,
	}, nil)
	new("UIPadding", { Parent = t, PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) })
	corner(10).Parent = t
	task.delay(4, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.4), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			task.wait(0.45)
			t:Destroy()
		end
	end)
end

---------------------------------------------------------------------
-- OKNA
---------------------------------------------------------------------
local function closeAll()
	for _, m in pairs(modals) do
		m.Visible = false
	end
end

local function openModal(name)
	local m = modals[name]
	local was = m and m.Visible
	closeAll()
	if m then
		m.Visible = not was
	end
end
UI.OpenModal = openModal

function UI.ShowModal(name)
	closeAll()
	if modals[name] then
		modals[name].Visible = true
	end
end

local function makeModal(name, w, h, title)
	local frame = new("Frame", {
		Parent = gui, Name = name, Size = UDim2.fromOffset(w, h),
		Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.04, Visible = false, ZIndex = 5,
	}, { corner(18), stroke() })
	label({
		Parent = frame, Size = UDim2.new(1, -80, 0, 56), Position = UDim2.fromOffset(22, 4),
		Text = title, TextSize = 28, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
	})
	button("✕", C.accent, {
		Parent = frame, Size = UDim2.fromOffset(42, 42), Position = UDim2.new(1, -54, 0, 10), ZIndex = 6, TextSize = 22,
	}, function()
		frame.Visible = false
	end)
	-- treść w przewijanym polu o stałym rozmiarze płótna: gdy ekran jest mały, okno się zmniejsza
	-- (maks. ~92% ekranu), a treść się przewija – tekst zostaje czytelny
	local content = new("ScrollingFrame", {
		Parent = frame, Size = UDim2.new(1, -36, 1, -80), Position = UDim2.fromOffset(18, 66),
		BackgroundTransparency = 1, ZIndex = 5, BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(w - 36, h - 80), ScrollBarThickness = 8,
		ScrollBarImageColor3 = C.gold, ScrollingDirection = Enum.ScrollingDirection.XY,
		ElasticBehavior = Enum.ElasticBehavior.Never,
	})
	frame:SetAttribute("BaseW", w)
	frame:SetAttribute("BaseH", h)
	modals[name] = frame
	if refs.fitModal then refs.fitModal(frame) end
	return frame, content
end

---------------------------------------------------------------------
-- WYBÓR SKOCZNI
---------------------------------------------------------------------
local function windText(w)
	return Skala.WindRich(w, getScale(), 26, 16)
end
UI.WindText = windText

local function refreshHills()
	local list = refs.hillList
	if not list or not state then return end
	refs.hillWind = {}
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("Frame") then c:Destroy() end
	end
	-- arena Pucharu Świata (aktualny obiekt)
	local vId = SkiState:GetAttribute("ArenaVenue")
	local venue = vId and Venues.ById[vId]
	if venue then
		local card = new("Frame", {
			Parent = list, Size = UDim2.new(1, -8, 0, 84), BackgroundColor3 = Color3.fromRGB(60, 48, 18), LayoutOrder = 0, ZIndex = 5,
		}, { corner(12), stroke(C.gold, 2) })
		label({
			Parent = card, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -220, 0, 34),
			Text = "🏆 " .. venue.Flag .. " " .. venue.Place, TextSize = 24, Font = Enum.Font.GothamBlack,
			TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5, TextColor3 = C.gold,
		})
		label({
			Parent = card, Position = UDim2.fromOffset(16, 44), Size = UDim2.new(1, -220, 0, 28),
			Text = string.format("Arena PŚ • %s • K-%d • HS-%d • trening otwarty", venue.Hill, venue.K, venue.HS),
			TextSize = 15, TextColor3 = C.sub, Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
		})
		card.Size = UDim2.new(1, -8, 0, 110)
		local windLbl = label({
			Parent = card, Position = UDim2.fromOffset(16, 74), Size = UDim2.new(1, -220, 0, 30), RichText = true,
			Text = "", TextSize = 20, Font = Enum.Font.GothamBold, ZIndex = 5, TextXAlignment = Enum.TextXAlignment.Left,
		})
		refs.hillWind.ARENA = windLbl
		button("⛷ TRENING", C.gold, {
			Parent = card, Size = UDim2.fromOffset(180, 56), Position = UDim2.new(1, -194, 0.5, -28), ZIndex = 6, TextSize = 20,
			TextColor3 = Color3.fromRGB(30, 25, 10),
		}, function()
			closeAll()
			callbacks.onJump("ARENA")
		end)
	end
	-- szybki konkurs: ty + 9 rywali, 2 serie (na odblokowanych skoczniach)
	do
		local qc = new("Frame", {
			Parent = list, Size = UDim2.new(1, -8, 0, 96), BackgroundColor3 = Color3.fromRGB(60, 30, 90), LayoutOrder = -1, ZIndex = 5,
		}, { corner(12), stroke(Color3.fromRGB(200, 120, 255), 2) })
		label({
			Parent = qc, Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -32, 0, 30),
			Text = "🏁 SZYBKI KONKURS – ty + 9 rywali, 2 serie, nagroda za miejsce (5 na godzinę)", TextSize = 18, Font = Enum.Font.GothamBlack,
			TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 6,
		})
		local row = new("Frame", {
			Parent = qc, Position = UDim2.fromOffset(16, 40), Size = UDim2.new(1, -32, 0, 48), BackgroundTransparency = 1, ZIndex = 6,
		}, { new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }) })
		-- trwający konkurs (np. po zamknięciu okna wyniku) – wróć do tabeli
		if refs.quickActive then
			button("↩ WRÓĆ DO KONKURSU", C.green, {
				Parent = row, Size = UDim2.fromOffset(230, 48), TextSize = 18, LayoutOrder = -1, ZIndex = 7,
			}, function()
				if callbacks and callbacks.onQuick then
					callbacks.onQuick("resume")
				end
			end)
		end
		for _, hill in ipairs(Config.Hills) do
			if state.Hills[hill.Id] then
				button("K-" .. hill.K, Color3.fromRGB(150, 70, 210), {
					Parent = row, Size = UDim2.fromOffset(110, 48), TextSize = 20, LayoutOrder = hill.Order, ZIndex = 7,
				}, function()
					if callbacks and callbacks.onQuick then
						callbacks.onQuick(hill.Id)
					end
				end)
			end
		end
	end
	for _, hill in ipairs(Config.Hills) do
		local unlocked = state.Hills[hill.Id]
		local card = new("Frame", {
			Parent = list, Size = UDim2.new(1, -8, 0, 84), BackgroundColor3 = C.panel, LayoutOrder = hill.Order, ZIndex = 5,
		}, { corner(12) })
		label({
			Parent = card, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -220, 0, 34),
			Text = hill.Name, TextSize = 24, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
		})
		local best = state.Best[hill.Id]
		if unlocked then
			-- wiatr: kolorowa strzałka + słowo, liczba mniejsza (3. wiersz karty)
			card.Size = UDim2.new(1, -8, 0, 110)
			local windLbl = label({
				Parent = card, Position = UDim2.fromOffset(16, 74), Size = UDim2.new(1, -220, 0, 30), RichText = true,
				Text = "", TextSize = 20, Font = Enum.Font.GothamBold, ZIndex = 5, TextXAlignment = Enum.TextXAlignment.Left,
			})
			refs.hillWind[hill.Id] = windLbl
		end
		label({
			Parent = card, Position = UDim2.fromOffset(16, 44), Size = UDim2.new(1, -220, 0, 28),
			Text = string.format("K-%d  •  HS-%d  •  Rekord: %s  •  Monety x%s", hill.K, hill.HS,
				best and string.format("%.1f m", best) or "—", tostring(hill.CoinMult)),
			TextSize = 16, TextColor3 = C.sub, Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
		})
		if unlocked then
			button("⛷ SKACZ", C.green, {
				Parent = card, Size = UDim2.fromOffset(180, 56), Position = UDim2.new(1, -194, 0.5, -28), ZIndex = 6, TextSize = 22,
			}, function()
				closeAll()
				callbacks.onJump(hill.Id)
			end)
		else
			local can = state.Coins >= hill.Price
			-- druga droga: wyzwanie na poprzedniej skoczni
			local ch = state.Challenges and state.Challenges[hill.Id]
			if ch then
				local prev = Config.HillsById[ch.Hill]
				card.Size = UDim2.new(1, -8, 0, 110)
				label({
					Parent = card, Position = UDim2.fromOffset(16, 76), Size = UDim2.new(1, -220, 0, 26),
					Text = string.format("🎯 albo za darmo: %d %s za K na K-%d (%d/%d)", ch.Need,
						(ch.Need % 10 >= 2 and ch.Need % 10 <= 4 and (ch.Need % 100 < 12 or ch.Need % 100 > 14)) and "skoki" or "skoków",
						prev and prev.K or 0, ch.Have, ch.Need),
					TextSize = 17, TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 6,
				})
			end
			button("🔒 " .. fmt(hill.Price) .. " 💰", can and C.blue or C.grey, {
				Parent = card, Size = UDim2.fromOffset(180, 56), Position = UDim2.new(1, -194, 0.5, -28), ZIndex = 6, TextSize = 20,
			}, function()
				local r = remotes.UnlockHill:InvokeServer(hill.Id)
				if r and not r.ok and r.msg then
					UI.Notify(r.msg, "warn")
				end
			end)
		end
	end
end
refs.refreshHills = refreshHills

---------------------------------------------------------------------
-- SKLEP ZE SPRZĘTEM
---------------------------------------------------------------------
local function statText(item)
	if item.Lift then
		local t = item.Lift > 0 and string.format("+%.1f%% siły nośnej", item.Lift * 100) or "Podstawowe narty"
		if item.SkiStability then
			t ..= string.format("\n%s%d%% stabilności", item.SkiStability > 0 and "+" or "", math.floor(item.SkiStability * 100 + 0.5))
		end
		return t
	elseif item.Drag then
		return item.Drag > 0 and string.format("-%.1f%% oporu powietrza", item.Drag * 100) or "Podstawowy kombinezon"
	elseif item.Mu then
		local p = (Config.Physics.BASE_MU - item.Mu) / Config.Physics.BASE_MU * 100
		return p > 0 and string.format("-%d%% tarcia na rozbiegu", math.floor(p + 0.5)) or "Brak smaru"
	elseif item.HelmetDrag then
		return item.HelmetDrag > 0 and string.format("-%.1f%% oporu (aerodynamika)", item.HelmetDrag * 100) or "Podstawowy kask"
	elseif item.Stability then
		return item.Stability > 0 and string.format("+%d%% stabilności w locie", math.floor(item.Stability * 100 + 0.5)) or "Podstawowe buty"
	end
	return (item.Desc or "Kosmetyczny") .. "\n✨ tylko wygląd"
end

local function refreshShop()
	local grid = refs.shopGrid
	if not grid or not state then return end
	for _, c in ipairs(grid:GetChildren()) do
		if c:IsA("Frame") then c:Destroy() end
	end
	for name, tab in pairs(refs.shopTabs) do
		tab.BackgroundColor3 = name == shopCategory and C.accent or C.panel2
	end
	local vip = state.Passes and state.Passes.VIP
	local order = 0
	for _, item in ipairs(Config.Items) do
		if item.Category == shopCategory then
			order += 1
			local owned = state.Owned[item.Id] or (item.VipOnly and vip)
			local equipped = state.Equipped[item.Category] == item.Id
			local card = new("Frame", {
				Parent = grid, BackgroundColor3 = item.VipOnly and Color3.fromRGB(60, 48, 20) or C.panel,
				LayoutOrder = order, ZIndex = 5,
			}, { corner(12), stroke(equipped and C.green or C.stroke, equipped and 3 or 1) })
			if item.Color then
				local cols = { item.Color }
				if item.Color3 then table.insert(cols, item.Color3) end
				if item.Color2 then table.insert(cols, item.Color2) end
				local n = #cols
				for ci, col in ipairs(cols) do
					new("Frame", {
						Parent = card, Size = UDim2.new(1 / n, -24 / n - 2, 0, 10),
						Position = UDim2.new((ci - 1) / n, 12 - (ci - 1) * 24 / n + (ci - 1) * 2, 0, 10),
						BackgroundColor3 = col, ZIndex = 5,
					}, { corner(5) })
				end
			end
			label({
				Parent = card, Size = UDim2.new(1, -20, 0, 46), Position = UDim2.fromOffset(10, 24),
				Text = item.Name, TextSize = 18, Font = Enum.Font.GothamBlack, TextWrapped = true, ZIndex = 5,
			})
			label({
				Parent = card, Size = UDim2.new(1, -20, 0, 36), Position = UDim2.fromOffset(10, 70),
				Text = statText(item), TextSize = 15, TextColor3 = C.sub, Font = Enum.Font.Gotham, TextWrapped = true, ZIndex = 5,
			})
			local text, color
			if equipped then
				text, color = "✔ ZAŁOŻONE", C.grey
			elseif owned then
				text, color = "ZAŁÓŻ", C.blue
			elseif item.VipOnly then
				text, color = "⭐ WYMAGA VIP", C.gold
			elseif item.RobuxOnly then
				text, color = "💎 PREMIUM (ROBUX)", Color3.fromRGB(0, 160, 120)
			else
				text = "KUP " .. fmt(item.Price) .. " 💰"
				color = state.Coins >= item.Price and C.green or C.grey
			end
			button(text, color, {
				Parent = card, Size = UDim2.new(1, -20, 0, 40), Position = UDim2.new(0, 10, 1, -50), ZIndex = 6, TextSize = 16,
				TextColor3 = item.VipOnly and not owned and Color3.new(0.1, 0.1, 0.1) or C.text,
			}, function()
				if equipped then return end
				local r
				if owned then
					r = remotes.EquipItem:InvokeServer(item.Id)
				elseif item.RobuxOnly then
					local prod = Config.ProductByItem[item.Id]
					if prod and prod.Id > 0 then
						MarketplaceService:PromptProductPurchase(player, prod.Id)
					else
						UI.Notify("Ten przedmiot będzie dostępny wkrótce 💎", "warn")
					end
					return
				elseif item.VipOnly then
					local pass = Config.GamePasses.VIP
					if pass.Id > 0 then
						MarketplaceService:PromptGamePassPurchase(player, pass.Id)
					else
						UI.Notify("VIP nie jest jeszcze skonfigurowany", "warn")
					end
					return
				else
					r = remotes.BuyItem:InvokeServer(item.Id)
					if r and r.ok then
						UI.Notify("Kupiono: " .. item.Name .. " ✔", "good")
					end
				end
				if r and not r.ok and r.msg then
					UI.Notify(r.msg, "warn")
				end
			end)
		end
	end
end

---------------------------------------------------------------------
-- SKLEP ROBUX
---------------------------------------------------------------------
local function refreshRobux()
	local list = refs.robuxList
	if not list or not state then return end
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("Frame") then c:Destroy() end
	end
	local order = 0
	local function row(title, desc, btnText, btnColor, onClick, enabled)
		order += 1
		local card = new("Frame", {
			Parent = list, Size = UDim2.new(1, -8, 0, 72), BackgroundColor3 = C.panel, LayoutOrder = order, ZIndex = 5,
		}, { corner(12) })
		label({
			Parent = card, Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -220, 0, 32),
			Text = title, TextSize = 21, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
		})
		label({
			Parent = card, Position = UDim2.fromOffset(16, 38), Size = UDim2.new(1, -220, 0, 26),
			Text = desc, TextSize = 15, TextColor3 = C.sub, Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
		})
		button(enabled and btnText or "Wkrótce", enabled and btnColor or C.grey, {
			Parent = card, Size = UDim2.fromOffset(180, 50), Position = UDim2.new(1, -194, 0.5, -25), ZIndex = 6, TextSize = 18,
		}, function()
			if enabled then onClick() end
		end)
	end
	for key, pass in pairs(Config.GamePasses) do
		local owned = state.Passes and state.Passes[key]
		row("⭐ " .. pass.Name, pass.Desc .. "  (" .. pass.Hint .. ")", owned and "✔ POSIADASZ" or "KUP", owned and C.grey or C.gold,
			function()
				if not owned then
					MarketplaceService:PromptGamePassPurchase(player, pass.Id)
				end
			end, pass.Id > 0)
	end
	for _, prod in ipairs(Config.Products) do
		local bought = prod.OneTime and state.Bought and state.Bought[prod.Key]
		local ownsItem = prod.Item and not prod.OneTime and state.Owned[prod.Item]
		if not bought then
			local icon = prod.Item and "✨ " or "💰 "
			local desc = prod.Item and (prod.Hint) or ("+" .. fmt(prod.Coins or 0) .. " monet  (" .. prod.Hint .. ")")
			row(icon .. prod.Name, desc, ownsItem and "✔ POSIADASZ" or "KUP", ownsItem and C.grey or C.green, function()
				if not ownsItem then
					MarketplaceService:PromptProductPurchase(player, prod.Id)
				end
			end, prod.Id > 0)
		end
	end
end

---------------------------------------------------------------------
-- TRENER
---------------------------------------------------------------------
local function refreshTrainer()
	local list = refs.trainerList
	if not list or not state then return end
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("Frame") then c:Destroy() end
	end
	local skills = state.Skills or {}
	for i, sk in ipairs(Config.Skills) do
		local lvl = skills[sk.Id] or 0
		local card = new("Frame", {
			Parent = list, Size = UDim2.new(1, -8, 0, 86), BackgroundColor3 = C.panel, LayoutOrder = i, ZIndex = 5,
		}, { corner(12) })
		label({
			Parent = card, Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -230, 0, 30),
			Text = sk.Icon .. "  " .. sk.Name, TextSize = 22, Font = Enum.Font.GothamBlack,
			TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
		})
		label({
			Parent = card, Position = UDim2.fromOffset(16, 36), Size = UDim2.new(1, -230, 0, 20),
			Text = sk.Desc, TextSize = 14, TextColor3 = C.sub, Font = Enum.Font.Gotham,
			TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
		})
		for k = 1, Config.MaxSkillLevel do
			new("Frame", {
				Parent = card, Size = UDim2.fromOffset(34, 10), Position = UDim2.fromOffset(16 + (k - 1) * 40, 64),
				BackgroundColor3 = k <= lvl and C.gold or C.grey, ZIndex = 5,
			}, { corner(5) })
		end
		local maxed = lvl >= Config.MaxSkillLevel
		local cost = not maxed and sk.Costs[lvl + 1] or 0
		button(maxed and "✔ MAKS." or ("TRENUJ " .. fmt(cost) .. " 💰"),
			maxed and C.grey or (state.Coins >= cost and C.green or C.grey), {
				Parent = card, Size = UDim2.fromOffset(190, 52), Position = UDim2.new(1, -204, 0.5, -26), ZIndex = 6, TextSize = 17,
			}, function()
				if maxed then return end
				local r = remotes.UpgradeSkill:InvokeServer(sk.Id)
				if r and r.ok then
					UI.Notify(string.format("%s %s – poziom %d! 💪", sk.Icon, sk.Name, r.level), "good")
				elseif r and r.msg then
					UI.Notify(r.msg, "warn")
				end
			end)
	end
end

---------------------------------------------------------------------
-- POGODA / KAMERA / POWTÓRKA
---------------------------------------------------------------------
function UI.SetWeather(w)
	if refs.weather and w then
		refs.weather.Text = w.Icon .. "  " .. w.Name
	end
end

function UI.SetCameraLabel(name)
	if refs.cameraBtn then
		refs.cameraBtn.Text = "🎥 " .. name:upper()
	end
	if hud and hud.camera then
		hud.camera.Text = "🎥 " .. name .. "  [C]"
	end
end

function UI.ReplayOverlay(on)
	if not refs.replay then return end
	refs.replay.Visible = on
end

---------------------------------------------------------------------
-- STAN
---------------------------------------------------------------------
-- poziom gracza (lewy górny róg) i okno CELE (misje + osiągnięcia)
local function refreshGoals()
	if not state or not state.Progress then return end
	local pr = state.Progress
	if refs.levelText then
		refs.levelText.Text = string.format("⭐ %d  %s", pr.Level, pr.Title)
		refs.levelFill.Size = UDim2.fromScale(pr.XPNeed > 0 and math.clamp(pr.XP / pr.XPNeed, 0, 1) or 1, 1)
	end
	if refs.goalsHeader then
		refs.goalsHeader.Text = string.format("⭐ Poziom %d – %s", pr.Level, pr.Title)
		refs.goalsXP.Text = pr.XPNeed > 0 and string.format("%d / %d XP do następnego poziomu", pr.XP, pr.XPNeed) or "Maksymalny poziom!"
		refs.goalsXPFill.Size = UDim2.fromScale(pr.XPNeed > 0 and math.clamp(pr.XP / pr.XPNeed, 0, 1) or 1, 1)
	end
	if refs.missionList then
		for _, ch in ipairs(refs.missionList:GetChildren()) do
			if ch:IsA("Frame") then ch:Destroy() end
		end
		for i, m in ipairs(pr.Missions or {}) do
			local row = new("Frame", {
				Parent = refs.missionList, Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = C.panel, LayoutOrder = i, ZIndex = 5,
			}, { corner(10) })
			label({
				Parent = row, Size = UDim2.new(1, -150, 0, 28), Position = UDim2.fromOffset(12, 4), ZIndex = 6,
				Text = (m.Done and "✅ " or "🎯 ") .. m.Text, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = m.Done and C.green or C.text,
			})
			label({
				Parent = row, Size = UDim2.fromOffset(130, 28), Position = UDim2.new(1, -140, 0, 4), ZIndex = 6,
				Text = "+" .. fmt(m.Reward) .. " 💰", TextSize = 18, TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Right,
			})
			local bg = new("Frame", {
				Parent = row, Size = UDim2.new(1, -24, 0, 14), Position = UDim2.fromOffset(12, 36), BackgroundColor3 = C.bg, ZIndex = 6,
			}, { corner(7) })
			new("Frame", {
				Parent = bg, Size = UDim2.fromScale(math.clamp(m.Progress / math.max(m.Goal, 1), 0, 1), 1),
				BackgroundColor3 = m.Done and C.green or C.blue, ZIndex = 7,
			}, { corner(7) })
			label({
				Parent = bg, Size = UDim2.fromScale(1, 1), ZIndex = 8, TextSize = 12,
				Text = string.format("%d / %d", m.Progress, m.Goal),
			})
		end
	end
	if refs.achGrid then
		for _, ch in ipairs(refs.achGrid:GetChildren()) do
			if ch:IsA("Frame") then ch:Destroy() end
		end
		local got = 0
		for i, a in ipairs(Config.Achievements) do
			local has = pr.Achievements and pr.Achievements[a.Id]
			if has then got += 1 end
			local cell = new("Frame", {
				Parent = refs.achGrid, BackgroundColor3 = has and Color3.fromRGB(40, 70, 50) or C.panel, LayoutOrder = i, ZIndex = 5,
			}, { corner(10) })
			label({
				Parent = cell, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 4), ZIndex = 6,
				Text = has and a.Icon or "🔒", TextSize = 32,
			})
			label({
				Parent = cell, Size = UDim2.new(1, -8, 0, 22), Position = UDim2.fromOffset(4, 46), ZIndex = 6,
				Text = a.Name, TextSize = 16, TextColor3 = has and C.text or C.sub, TextScaled = false, TextWrapped = true,
			})
			label({
				Parent = cell, Size = UDim2.new(1, -8, 0, 34), Position = UDim2.fromOffset(4, 68), ZIndex = 6,
				Text = a.Desc .. "  +" .. fmt(a.Reward), TextSize = 12, Font = Enum.Font.Gotham, TextColor3 = C.sub, TextWrapped = true,
			})
		end
		refs.achTitle.Text = string.format("🏅 Osiągnięcia: %d / %d", got, #Config.Achievements)
	end
end

local function refreshDifficulty()
	local b = refs.diffBtn
	if not b or not state then return end
	if state.EasyActive then
		b.Text = state.Difficulty == "easy" and "🟢 TRYB: ŁATWY" or "🟢 TRYB: ŁATWY (start)"
		b.BackgroundColor3 = Color3.fromRGB(40, 150, 80)
	else
		b.Text = "🔵 TRYB: NORMALNY"
		b.BackgroundColor3 = C.panel2
	end
end

function UI.SetState(newState)
	if not newState then return end
	state = newState
	stateTime = os.clock()
	refs.coins.Text = "💰 " .. fmt(state.Coins)
	refreshDifficulty()
	refreshGoals()
	-- pierwsze wejście: zaproszenie do samouczka
	if not refs.welcomeShown and (state.TotalJumps or 0) == 0 and not state.TutorialDone and modals.Welcome then
		refs.welcomeShown = true
		UI.ShowModal("Welcome")
	end
	refreshHills()
	refreshShop()
	refreshRobux()
	refreshTrainer()
end

function UI.GetState()
	return state
end

function UI.GetHillWindLabel(id)
	return refs.hillWind and refs.hillWind[id]
end

local function dailyLoop()
	while gui and gui.Parent do
		if state then
			local left = math.max(0, state.DailyReadyIn - (os.clock() - stateTime))
			if left <= 0 then
				refs.daily.Text = "🎁 ODBIERZ NAGRODĘ!"
				refs.daily.BackgroundColor3 = C.green
			else
				local h = math.floor(left / 3600)
				local m = math.floor((left % 3600) / 60)
				local s = math.floor(left % 60)
				refs.daily.Text = string.format("🎁 Nagroda za %02d:%02d:%02d", h, m, s)
				refs.daily.BackgroundColor3 = C.panel2
			end
		end
		task.wait(1)
	end
end

function UI.SetMenusVisible(v)
	menus.Visible = v
	if not v then
		closeAll()
	end
end

---------------------------------------------------------------------
-- HUD SKOKU
---------------------------------------------------------------------
UI.JumpHud = {}

function UI.JumpHud.Show(visible, info)
	hud.root.Visible = visible
	if visible and info then
		local hill = info.hill
		hud.title.Text = string.format("%s  K-%d / HS-%d   •   belka %d   •   %d°C", hill.Name, hill.K, hill.HS,
			info.gate or Config.Gates.Base, info.temp or -5)
		if info.easy then
			hud.title.Text ..= "   •   🟢 ŁATWY"
		end
		local txt, col = Skala.WindRich(info.wind, getScale(), 36, 18)
		hud.wind.Text = txt
		hud.wind.TextColor3 = col
		hud.hint.Text = isMobile()
			and "Przycisk SKOK: start / wybicie / telemark  •  Gałka: pochylenie i równowaga"
			or "SPACJA: start / wybicie / telemark  •  W/S: pochylenie  •  A/D: równowaga"
		hud.message.Text = ""
	end
end

-- duży licznik odległości za punktem K (nil = ukryj); banner = pokaż „ZA PUNKTEM K!”
function UI.JumpHud.LiveDistance(dist, banner)
	if not hud or not hud.root then return end
	if not hud.liveDist then
		hud.liveDist = label({
			Parent = hud.root, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.13),
			Size = UDim2.fromOffset(360, 80), TextSize = 72, Font = Enum.Font.GothamBlack,
			TextColor3 = Color3.fromRGB(255, 220, 70), Text = "", Visible = false,
		})
		new("UIStroke", { Parent = hud.liveDist, Thickness = 3, Color = Color3.fromRGB(40, 28, 0) })
		hud.kBanner = label({
			Parent = hud.root, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.25),
			Size = UDim2.fromOffset(420, 54), TextSize = 40, Font = Enum.Font.GothamBlack,
			BackgroundColor3 = Color3.fromRGB(220, 35, 45), BackgroundTransparency = 0.05,
			Text = "ZA PUNKTEM K!", Visible = false,
		})
		corner(12).Parent = hud.kBanner
	end
	if not dist then
		hud.liveDist.Visible = false
		hud.kBanner.Visible = false
		return
	end
	hud.liveDist.Visible = true
	hud.liveDist.Text = string.format("%.1f m", dist)
	if banner then
		hud.kBanner.Visible = true
		hud.kBanner.Size = UDim2.fromOffset(300, 40)
		TweenService:Create(hud.kBanner, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(420, 54) }):Play()
		local id = (hud.kId or 0) + 1
		hud.kId = id
		task.delay(1.8, function()
			if hud.kId == id then hud.kBanner.Visible = false end
		end)
	end
end

-- monety wlatują do licznika (po skoku)
function UI.FlyCoins(amount)
	if not refs.coins or not gui or (amount or 0) <= 0 then return end
	local n = math.clamp(math.floor(amount / 25), 4, 14)
	local target = refs.coins.AbsolutePosition + refs.coins.AbsoluteSize / 2
	local origin = gui.AbsolutePosition
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then return end
	local tx, ty = (target.X - origin.X) / size.X, (target.Y - origin.Y) / size.Y
	for i = 1, n do
		task.delay(i * 0.06, function()
			local c = label({
				Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(44, 44), TextSize = 36,
				Position = UDim2.fromScale(0.5 + (math.random() - 0.5) * 0.12, 0.55 + (math.random() - 0.5) * 0.1),
				Text = "💰", ZIndex = 30,
			})
			local tw = TweenService:Create(c, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = UDim2.fromScale(tx, ty), TextSize = 22 })
			tw.Completed:Connect(function()
				c:Destroy()
				if i == n and refs.coinsScale then
					refs.coinsScale.Scale = 1.25
					TweenService:Create(refs.coinsScale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
				end
			end)
			tw:Play()
			if i % 3 == 1 and callbacks and callbacks.onCoinSound then
				callbacks.onCoinSound()
			end
		end)
	end
end

-- samouczek zasłania środek ekranu, więc na ten czas chowa zwykłe komunikaty
function UI.JumpHud.MuteMessages(on)
	if hud and hud.message then
		hud.message.Visible = not on
	end
end

function UI.JumpHud.Message(text, color, duration)
	hud.message.Text = text
	hud.message.TextColor3 = color or C.text
	hud.message.TextTransparency = 0
	hud.msgId = (hud.msgId or 0) + 1
	local id = hud.msgId
	if duration then
		task.delay(duration, function()
			if hud.msgId == id then
				TweenService:Create(hud.message, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			end
		end)
	end
end

function UI.JumpHud.Update(d)
	hud.speed.Text = string.format("%.1f km/h", d.speed or 0)
	if d.wind then
		local txt, col = Skala.WindRich(d.wind, getScale(), 36, 18)
		hud.wind.Text = txt
		hud.wind.TextColor3 = col
	end
	-- wybicie
	if d.takeoff then
		hud.takeoff.Visible = true
		hud.takeoffFill.Size = UDim2.fromScale(1, math.clamp(d.takeoff, 0, 1))
		hud.takeoffFill.BackgroundColor3 = d.pressed and C.gold or C.blue
	else
		hud.takeoff.Visible = false
	end
	-- lot
	local flying = d.phase == "flight"
	hud.balance.Visible = flying
	hud.lean.Visible = flying
	if flying then
		local b = math.clamp(d.balance or 0, -1, 1)
		hud.needle.Position = UDim2.new(0.5 + b * 0.5, -3, 0, -4)
		local danger = math.abs(b)
		hud.needle.BackgroundColor3 = danger > 0.7 and C.accent or (danger > 0.4 and C.gold or C.green)
		hud.leanFill.Size = UDim2.fromScale(1, math.clamp(d.lean or 0, 0, 1))
		local l = d.lean or 0
		hud.leanFill.BackgroundColor3 = (l >= 0.55 and l <= 0.70) and C.green or (l > 0.7 and C.gold or C.blue)
	end
	hud.telemark.Visible = d.telemarkHint == true
end

---------------------------------------------------------------------
-- WYNIKI
---------------------------------------------------------------------
function UI.ShowResult(res, extra, onAgain)
	extra = extra or {}
	local m = modals.Result
	local c = refs.resultContent
	for _, ch in ipairs(c:GetChildren()) do
		if not ch:IsA("UIListLayout") then ch:Destroy() end
	end
	c.CanvasPosition = Vector2.zero
	local order = 0
	local function line(text, size, color, font, height)
		order += 1
		return label({
			Parent = c, Size = UDim2.new(1, 0, 0, height or (size + 10)), Text = text, TextSize = size,
			TextColor3 = color or C.text, Font = font or Enum.Font.GothamBold, RichText = true, LayoutOrder = order, ZIndex = 5,
			TextWrapped = true,
		})
	end
	if not res then
		line("Nie udało się zapisać skoku 😕", 22, C.accent)
	else
		local landColor = res.Landing == "telemark" and Color3.fromRGB(90, 230, 120)
			or (res.Landing == "fall" and C.accent or C.gold)
		line(string.format("%.1f m", res.Distance), 64, C.text, Enum.Font.GothamBlack, 72)
		line(res.LandingName .. string.format("  •  prędkość na progu %.1f km/h", extra.edgeSpeed or 0), 18, landColor)
		local notes = {}
		for _, j in ipairs(res.Judges) do
			local n = string.format("%.1f", j.Note)
			table.insert(notes, j.Dropped and ('<font color="#6f7891"><s>' .. n .. "</s></font>") or n)
		end
		line("Noty sędziów:  " .. table.concat(notes, "   ") .. string.format("  =  <b>%.1f</b>", res.StylePoints), 19)
		line(string.format("Odległość: %.1f pkt   •   Wiatr: %+.1f pkt   •   Belka %d: %+.1f pkt",
			res.DistancePoints, res.WindComp, res.Gate or Config.Gates.Base, res.GateComp or 0), 17, C.sub)
		line(string.format("RAZEM: %.1f pkt", res.Total), 32, C.gold, Enum.Font.GothamBlack, 44)
		if res.Quick then
			local q = res.Quick
			if q.Finished then
				line(string.format("🏁 Szybki konkurs: MIEJSCE %d z %d  •  +%s 💰", q.Place or 0, q.Count or 0, fmt(q.Prize or 0)),
					22, C.gold, Enum.Font.GothamBlack)
			else
				line(string.format("🏁 Szybki konkurs: po 1. serii miejsce %d z %d", q.Place or 0, q.Count or 0), 20, C.gold, Enum.Font.GothamBlack)
			end
		end
		if res.TourRound then
			line(string.format("🏆 Konkurs PŚ (%s): miejsce %s z %d", res.TourRound == "r1" and "1. seria" or "finał",
				tostring(res.TourPlace or "?"), res.TourCount or 0), 20, C.gold, Enum.Font.GothamBlack)
		end
		local coinText = "💰 +" .. fmt(res.Coins) .. " monet"
		if res.Multiplier and res.Multiplier > 1 then
			coinText ..= string.format("  (x%.2g)", res.Multiplier)
		end
		line(coinText, 24, Color3.fromRGB(255, 220, 90))
		-- postęp: XP, awans, misje, osiągnięcia
		local pg = res.Progress
		if pg then
			local info = pg.info
			if info then
				line(string.format("⭐ +%d XP  •  poziom %d (%d / %d)", pg.xp or 0, info.Level, info.XP, info.XPNeed), 18, C.gold)
			end
			if pg.levelUp then
				line(string.format("⭐ AWANS! Poziom %d – %s  +%s 💰", pg.levelUp, pg.title or "", fmt(pg.levelReward or 0)), 22,
					C.gold, Enum.Font.GothamBlack)
			end
			-- misje i osiągnięcia zebrane w jednej linii, żeby okno się nie przepełniało
			local done, sum = {}, 0
			for _, m in ipairs(pg.missions or {}) do
				table.insert(done, "🎯 " .. m.Text)
				sum += m.Reward
			end
			for _, a in ipairs(pg.achievements or {}) do
				table.insert(done, a.Icon .. " " .. a.Name)
				sum += a.Reward
			end
			if #done > 0 then
				line(table.concat(done, "  •  ") .. "   +" .. fmt(sum) .. " 💰", 17, C.green, nil, #done > 2 and 48 or 26)
			end
		end
		-- monety wlatują do licznika
		local extraCoins = 0
		if res.Progress then
			extraCoins += res.Progress.levelReward or 0
			for _, m in ipairs(res.Progress.missions or {}) do extraCoins += m.Reward end
			for _, a in ipairs(res.Progress.achievements or {}) do extraCoins += a.Reward end
		end
		UI.FlyCoins((res.Coins or 0) + (res.RecordBonus or 0) + (res.TutorialReward or 0) + extraCoins)
		if res.TutorialReward and res.TutorialReward > 0 then
			line("🎁 Samouczek ukończony!  +" .. fmt(res.TutorialReward) .. " 💰", 24, Color3.fromRGB(90, 230, 120), Enum.Font.GothamBlack)
		end
		if res.Easy then
			line("🟢 Tryb Łatwy – ten skok nie liczy się do rankingu", 18, C.sub)
		end
		if res.Progress and res.Progress.unlocked then
			for _, name in ipairs(res.Progress.unlocked) do
				line("🔓 Wyzwanie wykonane! Odblokowano: " .. name, 22, C.gold, Enum.Font.GothamBlack)
			end
		end
		if res.NewRecord then
			local t = "🏆 NOWY REKORD ŻYCIOWY!"
			if res.RecordBonus and res.RecordBonus > 0 then
				t ..= "  +" .. fmt(res.RecordBonus) .. " 💰"
			end
			line(t, 24, Color3.fromRGB(90, 230, 120), Enum.Font.GothamBlack)
		end
	end
	order += 1
	local row = new("Frame", { Parent = c, Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1, LayoutOrder = order, ZIndex = 5 })
	local quick = res and res.Quick
	button(quick and "🏁 DALEJ – KONKURS" or "⛷ SKACZ PONOWNIE", quick and Color3.fromRGB(150, 70, 210) or C.green, {
		Parent = row, Size = UDim2.new(0.5, -8, 1, 0), ZIndex = 6, TextSize = 20,
	}, function()
		m.Visible = false
		if quick then
			UI.ShowQuick(quick)
		else
			onAgain()
		end
	end)
	button("ZAMKNIJ", C.grey, {
		Parent = row, Size = UDim2.new(0.5, -8, 1, 0), Position = UDim2.new(0.5, 8, 0, 0), ZIndex = 6, TextSize = 20,
	}, function()
		m.Visible = false
	end)
	closeAll()
	m.Visible = true
end

---------------------------------------------------------------------
-- SZYBKI KONKURS
---------------------------------------------------------------------
function UI.ShowQuick(snap)
	local m = modals.Quick
	local c = refs.quickContent
	if not m or not c or not snap then return end
	for _, ch in ipairs(c:GetChildren()) do
		if not ch:IsA("UIListLayout") then ch:Destroy() end
	end
	local hill = Config.HillsById[snap.HillId]
	local wasActive = refs.quickActive
	refs.quickActive = not snap.Finished
	if wasActive ~= refs.quickActive and refs.refreshHills then
		refs.refreshHills()
	end
	local prizeInfo
	if snap.Paid == false then
		prizeInfo = string.format("towarzyski – nagrody znów za %d min", snap.ResetMin or 60)
	elseif snap.PaidLeft then
		prizeInfo = string.format("z nagrodą (zostało %d/h)", snap.PaidLeft)
	end
	refs.quickTitle.Text = string.format("🏁 %s K-%d  •  %s%s", hill and hill.Name or "", hill and hill.K or 0,
		snap.Finished and "WYNIKI KOŃCOWE" or (snap.Round == 1 and "1. seria" or "seria finałowa"),
		prizeInfo and ("  •  " .. prizeInfo) or "")
	for i, r in ipairs(snap.Results or {}) do
		local row = new("Frame", {
			Parent = c, Size = UDim2.new(1, -10, 0, 40), LayoutOrder = i, ZIndex = 5,
			BackgroundColor3 = r.Me and Color3.fromRGB(40, 90, 60) or C.panel,
		}, { corner(8) })
		local medal = i == 1 and "🥇" or (i == 2 and "🥈" or (i == 3 and "🥉" or tostring(i) .. "."))
		label({
			Parent = row, Size = UDim2.new(0.55, 0, 1, 0), Position = UDim2.fromOffset(10, 0), ZIndex = 6, TextSize = 18,
			Text = medal .. "  " .. r.Name .. (r.Me and "  (TY)" or ""), TextXAlignment = Enum.TextXAlignment.Left,
		})
		local d = r.R1D and string.format("%.1f m", r.R1D) or "—"
		if r.R2D then d ..= string.format("  +  %.1f m", r.R2D) end
		label({
			Parent = row, Size = UDim2.new(0.28, 0, 1, 0), Position = UDim2.new(0.55, 0, 0, 0), ZIndex = 6, TextSize = 16,
			Text = r.R1D and d or "czeka na skok", TextColor3 = C.sub, Font = Enum.Font.Gotham,
		})
		label({
			Parent = row, Size = UDim2.new(0.17, -10, 1, 0), Position = UDim2.new(0.83, 0, 0, 0), ZIndex = 6, TextSize = 18,
			Text = string.format("%.1f", r.Total or 0), TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Right,
		})
	end
	local btn = refs.quickBtn
	if snap.Finished then
		btn.Text = string.format("🏆 Miejsce %d  (+%s 💰)  •  ZAGRAJ JESZCZE RAZ", snap.Place or 0, fmt(snap.Prize or 0))
		refs.quickAction = function()
			if callbacks and callbacks.onQuick then callbacks.onQuick(snap.HillId) end
		end
	else
		btn.Text = snap.Round == 1 and "⛷ TWÓJ SKOK – 1. SERIA" or string.format("⛷ TWÓJ SKOK – FINAŁ (miejsce %d)", snap.Place or 0)
		refs.quickAction = function()
			closeAll()
			if callbacks and callbacks.onJump then callbacks.onJump(snap.HillId, "quick") end
		end
	end
	closeAll()
	m.Visible = true
	if snap.Finished and snap.Top then
		UI.ShowPodium(snap.Top, nil, "🏁 SZYBKI KONKURS")
	end
end

---------------------------------------------------------------------
-- TURNIEJE PUCHARU ŚWIATA
---------------------------------------------------------------------
local tour = nil -- ostatni stan turnieju z serwera

local PHASE_NAMES = {}
for _, ph in ipairs(Venues.Schedule.Phases) do
	PHASE_NAMES[ph.Id] = ph.Name
end

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function mmss(sec)
	sec = math.max(0, math.floor(sec))
	return string.format("%02d:%02d", sec // 60, sec % 60)
end

local function amRegistered()
	if not tour or not tour.Registered then return false end
	for _, uid in ipairs(tour.Registered) do
		if uid == player.UserId then return true end
	end
	return false
end

local function myResult()
	if not tour or not tour.Results then return nil end
	for _, r in ipairs(tour.Results) do
		if r.UserId == player.UserId then return r end
	end
	return nil
end

local function amFinalist()
	if not tour or not tour.Finalists then return false end
	for _, uid in ipairs(tour.Finalists) do
		if uid == player.UserId then return true end
	end
	return false
end

-- czy mogę teraz skoczyć w konkursie (wstępnie; serwer i tak sprawdza)
local function canTourJump()
	local ph = SkiState:GetAttribute("TourPhase")
	local me = myResult()
	if ph == "round1" then
		return not (me and me.R1D), "SKOK – 1. SERIA"
	elseif ph == "final" then
		return amFinalist() and not (me and me.R2D), "SKOK – FINAŁ"
	end
	return false, "SKOK KONKURSOWY"
end

local function refreshTour()
	if not refs.tourVenue then return end
	local vId = SkiState:GetAttribute("ArenaVenue")
	local venue = vId and Venues.ById[vId]
	if venue then
		refs.tourVenue.Text = string.format("%s  %s", venue.Flag, venue.Place:upper())
		local t = venue.Tour and Venues.Tours[venue.Tour]
		refs.tourHill.Text = string.format("%s  •  K-%d  •  HS-%d  •  %s  •  %d°C%s", venue.Hill, venue.K, venue.HS, venue.Country,
			venue.Temp, t and ("  •  " .. t.Icon .. " " .. t.Name) or "")
	end
	-- wyniki
	local list = refs.tourList
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("TextLabel") then c:Destroy() end
	end
	local results = (tour and tour.Results) or {}
	if #results == 0 then
		label({ Parent = list, Size = UDim2.new(1, -8, 0, 40), Text = "Brak wyników – zapisz się i oddaj skok!", TextSize = 16,
			TextColor3 = C.sub, ZIndex = 5, LayoutOrder = 1 })
	end
	for i, r in ipairs(results) do
		local me = r.UserId == player.UserId
		label({
			Parent = list, Size = UDim2.new(1, -8, 0, 30), LayoutOrder = i, ZIndex = 5,
			BackgroundTransparency = me and 0.2 or (i % 2 == 0 and 1 or 0.9), BackgroundColor3 = me and C.blue or Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Left, TextSize = 15, Font = Enum.Font.GothamBold,
			TextColor3 = i == 1 and C.gold or C.text,
			Text = string.format("  %2d. %-18s  %s  %s   = %.1f pkt", i, r.Name:sub(1, 18),
				r.R1D and string.format("%.1f m", r.R1D) or "  –  ", r.R2D and string.format("%.1f m", r.R2D) or "  –  ", r.Total or 0),
		})
	end
	-- cykl turniejowy
	if tour and tour.TourKey and tour.Tour and #tour.Tour > 0 then
		local tk = Venues.Tours[tour.TourKey]
		local lines = { (tk and (tk.Icon .. " " .. tk.Name) or "Cykl") .. ":" }
		for i = 1, math.min(3, #tour.Tour) do
			table.insert(lines, string.format("%d. %s – %.1f", i, tour.Tour[i].Name, tour.Tour[i].Points))
		end
		refs.tourCycle.Text = table.concat(lines, "\n")
	else
		refs.tourCycle.Text = ""
	end
	-- harmonogram (czas lokalny gracza)
	local now = serverNow()
	local slot = Venues.SlotIndex(now)
	local sched = {}
	for k = 1, 5 do
		local v = Venues.VenueForSlot(slot + k)
		local start = (slot + k) * Venues.Schedule.SlotLength + Venues.Schedule.Phases[1].Duration
		table.insert(sched, string.format("%s  %s %s (HS%d)", os.date("%H:%M", start), v.Flag, v.Place, v.HS))
	end
	refs.tourSched.Text = "📅 Następne konkursy:\n" .. table.concat(sched, "\n")
	if state then
		refs.tourStats.Text = string.format("🏆 Punkty PŚ: %d   •   🥇 Wygrane: %d   •   🏅 Podia: %d",
			state.WCPoints or 0, state.Wins or 0, state.Podiums or 0)
	end
end

local function tourTick()
	local ph = SkiState:GetAttribute("TourPhase")
	local endT = SkiState:GetAttribute("TourPhaseEnd") or 0
	local left = endT - serverNow()
	local vId = SkiState:GetAttribute("ArenaVenue")
	local venue = vId and Venues.ById[vId]
	local phaseName = PHASE_NAMES[ph or ""] or "—"
	if refs.tourPhase then
		refs.tourPhase.Text = string.format("⏱ %s – %s", phaseName, mmss(left))
		local reg = amRegistered()
		local regOpen = ph == "training" or ph == "round1"
		refs.tourRegBtn.Text = reg and "✔ ZAPISANY" or (regOpen and "📝 ZAPISZ SIĘ" or "ZAPISY ZAMKNIĘTE")
		refs.tourRegBtn.BackgroundColor3 = reg and C.grey or (regOpen and C.green or C.grey)
		local can, txt = canTourJump()
		refs.tourJumpBtn.Text = "⛷ " .. txt
		refs.tourJumpBtn.BackgroundColor3 = can and C.accent or C.grey
		local gate = SkiState:GetAttribute("Gate_ARENA")
		local wind = SkiState:GetAttribute("Wind_ARENA") or 0
		refs.tourCond.Text = string.format("Belka %s   •   wiatr %+.1f m/s", tostring(gate or "–"), wind)
	end
	-- pasek u góry ekranu
	if refs.tourChip and venue then
		local me = myResult()
		local place = me and me.Place
		local active = ph == "round1" or ph == "final" or ph == "training"
		refs.tourChip.Visible = menus.Visible or active
		refs.tourChipText.Text = string.format("🏆 %s %s • %s • %s%s", venue.Flag, venue.Place, phaseName, mmss(left),
			place and string.format(" • miejsce %d", place) or "")
	end
end

function UI.SetTour(snap)
	tour = snap
	refreshTour()
	tourTick()
end

function UI.ShowPodium(top, venueId, title)
	local venue = Venues.ById[venueId or ""]
	local f = refs.podium
	if not f then return end
	for i = 1, 3 do
		local slotLbl = refs.podiumSlots[i]
		local info = top[i]
		slotLbl.Text = info and string.format("%s\n%.1f pkt", info.Name, info.Total or 0) or "—"
	end
	refs.podiumTitle.Text = title and ("🏆 PODIUM – " .. title)
		or string.format("🏆 PODIUM – %s %s", venue and venue.Flag or "", venue and venue.Place or "")
	f.Visible = true
	f.Position = UDim2.new(0.5, 0, -0.4, 0)
	TweenService:Create(f, TweenInfo.new(0.6, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 0.12, 0) }):Play()
	task.delay(9, function()
		TweenService:Create(f, TweenInfo.new(0.4), { Position = UDim2.new(0.5, 0, -0.4, 0) }):Play()
		task.wait(0.45)
		f.Visible = false
	end)
end

local function buildTourUI()
	local _, tc = makeModal("Tour", 860, 540, "🏆 Puchar Świata – turnieje")
	refs.tourVenue = label({ Parent = tc, Size = UDim2.new(1, 0, 0, 36), Text = "", TextSize = 30, Font = Enum.Font.GothamBlack,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5, TextColor3 = C.gold })
	refs.tourHill = label({ Parent = tc, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 38), Text = "", TextSize = 15,
		Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5, TextColor3 = C.sub })
	refs.tourPhase = label({ Parent = tc, Size = UDim2.new(0.5, 0, 0, 28), Position = UDim2.fromOffset(0, 64), Text = "", TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5 })
	refs.tourCond = label({ Parent = tc, Size = UDim2.new(0.5, 0, 0, 28), Position = UDim2.new(0.5, 0, 0, 64), Text = "", TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5, TextColor3 = C.sub })
	refs.tourRegBtn = button("📝 ZAPISZ SIĘ", C.green, {
		Parent = tc, Size = UDim2.new(0.32, -6, 0, 48), Position = UDim2.fromOffset(0, 98), ZIndex = 6, TextSize = 18,
	}, function()
		local r = remotes.TourRegister:InvokeServer()
		if r and r.ok then
			UI.Notify("Zapisano do konkursu! 🏆", "good")
		elseif r and r.msg then
			UI.Notify(r.msg, "warn")
		end
	end)
	refs.tourJumpBtn = button("⛷ SKOK KONKURSOWY", C.grey, {
		Parent = tc, Size = UDim2.new(0.36, -6, 0, 48), Position = UDim2.new(0.32, 0, 0, 98), ZIndex = 6, TextSize = 18,
	}, function()
		local can = canTourJump()
		if not can then
			UI.Notify("Teraz nie możesz oddać skoku konkursowego", "warn")
			return
		end
		closeAll()
		callbacks.onJump("ARENA", "tour")
	end)
	button("🎯 TRENING NA OBIEKCIE", C.blue, {
		Parent = tc, Size = UDim2.new(0.32, 0, 0, 48), Position = UDim2.new(0.68, 0, 0, 98), ZIndex = 6, TextSize = 17,
	}, function()
		closeAll()
		callbacks.onJump("ARENA")
	end)
	refs.tourList = new("ScrollingFrame", {
		Parent = tc, Size = UDim2.new(0.6, -8, 1, -200), Position = UDim2.fromOffset(0, 156), BackgroundColor3 = C.panel,
		BackgroundTransparency = 0.3, ScrollBarThickness = 6, AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(), ZIndex = 5, BorderSizePixel = 0,
	}, { corner(10), new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }) })
	refs.tourSched = label({ Parent = tc, Size = UDim2.new(0.4, 0, 0, 150), Position = UDim2.new(0.6, 8, 0, 156), Text = "",
		TextSize = 15, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 5, TextWrapped = true })
	refs.tourCycle = label({ Parent = tc, Size = UDim2.new(0.4, 0, 0, 100), Position = UDim2.new(0.6, 8, 0, 312), Text = "",
		TextSize = 15, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 5, TextWrapped = true, TextColor3 = C.gold })
	refs.tourStats = label({ Parent = tc, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.new(0, 0, 1, -32), Text = "",
		TextSize = 16, ZIndex = 5, TextColor3 = C.sub })

	-- pasek konkursu u góry ekranu (klik = otwórz okno)
	refs.tourChip = new("TextButton", {
		Parent = gui, Size = UDim2.fromOffset(560, 36), Position = UDim2.new(0.5, -280, 0, 12), BackgroundColor3 = Color3.fromRGB(40, 32, 10),
		BackgroundTransparency = 0.1, Text = "", AutoButtonColor = true, ZIndex = 15, Visible = false,
	}, { corner(18), stroke(C.gold, 2) })
	refs.tourChipText = label({ Parent = refs.tourChip, Size = UDim2.fromScale(1, 1), Text = "", TextSize = 17, ZIndex = 16, TextColor3 = C.gold })
	local last = 0
	refs.tourChip.Activated:Connect(function()
		if os.clock() - last < 0.3 then return end
		last = os.clock()
		if menus.Visible then openModal("Tour") end
	end)

	-- baner podium
	refs.podium = new("Frame", {
		Parent = gui, Size = UDim2.fromOffset(640, 220), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, -0.4, 0),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.05, Visible = false, ZIndex = 40,
	}, { corner(18), stroke(C.gold, 3) })
	refs.podiumTitle = label({ Parent = refs.podium, Size = UDim2.new(1, 0, 0, 44), Text = "🏆 PODIUM", TextSize = 28,
		Font = Enum.Font.GothamBlack, TextColor3 = C.gold, ZIndex = 41 })
	refs.podiumSlots = {}
	local cols = { { 2, 0.5, Color3.fromRGB(255, 200, 40), 110 }, { 1, 0.0, Color3.fromRGB(200, 205, 215), 80 }, { 3, 1.0, Color3.fromRGB(205, 130, 70), 60 } }
	for _, c in ipairs(cols) do
		local place = ({ 1, 2, 3 })[c[1]]
		local x = c[2]
		local box = new("Frame", {
			Parent = refs.podium, Size = UDim2.new(0.3, 0, 0, c[4]), AnchorPoint = Vector2.new(x, 1),
			Position = UDim2.new(0.05 + x * 0.9, 0, 1, -12), BackgroundColor3 = c[3], ZIndex = 41,
		}, { corner(10) })
		label({ Parent = box, Size = UDim2.fromScale(1, 1), Text = tostring(c[1] == 2 and 1 or (c[1] == 1 and 2 or 3)), TextSize = 40,
			Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(30, 30, 30), TextTransparency = 0.5, ZIndex = 42 })
		local nameLbl = label({ Parent = refs.podium, Size = UDim2.new(0.3, 0, 0, 44), AnchorPoint = Vector2.new(x, 1),
			Position = UDim2.new(0.05 + x * 0.9, 0, 1, -18 - c[4]), Text = "", TextSize = 16, ZIndex = 42, TextWrapped = true })
		refs.podiumSlots[c[1] == 2 and 1 or (c[1] == 1 and 2 or 3)] = nameLbl
		local _ = place
	end

	task.spawn(function()
		while gui and gui.Parent do
			tourTick()
			task.wait(1)
		end
	end)
	SkiState:GetAttributeChangedSignal("ArenaVenue"):Connect(refreshTour)
	SkiState:GetAttributeChangedSignal("TourPhase"):Connect(function()
		refreshTour()
		tourTick()
	end)
end

---------------------------------------------------------------------
-- BUDOWA INTERFEJSU
---------------------------------------------------------------------
local function buildHud()
	hud = {}
	local root = new("Frame", { Parent = gui, Name = "JumpHud", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false })
	hud.root = root
	hud.title = label({ Parent = root, Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 14), TextSize = 22, Font = Enum.Font.GothamBlack, TextStrokeTransparency = 0.5 })
	hud.wind = label({
		Parent = root, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 46), TextSize = 26, RichText = true,
		Font = Enum.Font.GothamBlack, TextStrokeTransparency = 0.4,
	})
	hud.message = label({
		Parent = root, Size = UDim2.new(1, -40, 0, 60), Position = UDim2.new(0, 20, 0.22, 0), TextSize = 38,
		Font = Enum.Font.GothamBlack, TextStrokeTransparency = 0.3, TextWrapped = true,
	})
	hud.speed = label({
		Parent = root, Size = UDim2.fromOffset(260, 60), Position = UDim2.new(0, 24, 1, -150), TextSize = 44,
		Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.4,
	})
	hud.hint = label({
		Parent = root, Size = UDim2.new(1, -40, 0, 24), Position = UDim2.new(0, 20, 1, -34), TextSize = 16,
		TextColor3 = Color3.fromRGB(225, 232, 245), TextStrokeTransparency = 0.4, TextWrapped = true,
	})
	hud.camera = label({
		Parent = root, Size = UDim2.fromOffset(260, 24), Position = UDim2.new(1, -280, 0, 16), TextSize = 16,
		Text = "🎥 Zza pleców  [C]", TextXAlignment = Enum.TextXAlignment.Right, TextStrokeTransparency = 0.4,
	})
	hud.telemark = label({
		Parent = root, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.new(0, 0, 0.62, 0), TextSize = 30,
		Font = Enum.Font.GothamBlack, Text = isMobile() and "SKOK = TELEMARK!" or "SPACJA = TELEMARK!",
		TextColor3 = C.gold, TextStrokeTransparency = 0.2, Visible = false,
	})

	-- pasek wybicia
	hud.takeoff = new("Frame", {
		Parent = root, Size = UDim2.fromOffset(44, 280), Position = UDim2.new(1, -90, 0.5, -140),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.25, Visible = false,
	}, { corner(10), stroke(C.text, 2) })
	new("Frame", {
		Parent = hud.takeoff, Size = UDim2.new(1, 0, 0.09, 0), Position = UDim2.fromScale(0, 0.005),
		BackgroundColor3 = C.green, BackgroundTransparency = 0.2, ZIndex = 2,
	}, { corner(8) })
	hud.takeoffFill = new("Frame", {
		Parent = hud.takeoff, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0), BackgroundColor3 = C.blue, ZIndex = 3, BackgroundTransparency = 0.15,
	}, { corner(8) })
	label({ Parent = hud.takeoff, Size = UDim2.new(0, 120, 0, 24), Position = UDim2.new(0.5, -60, 0, -30), Text = "WYBICIE", TextSize = 18, TextStrokeTransparency = 0.4 })

	-- równowaga
	hud.balance = new("Frame", {
		Parent = root, Size = UDim2.fromOffset(380, 22), Position = UDim2.new(0.5, -190, 1, -96),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.25, Visible = false,
	}, {
		corner(11), stroke(C.text, 2),
		new("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, C.accent), ColorSequenceKeypoint.new(0.3, C.gold),
				ColorSequenceKeypoint.new(0.5, C.green), ColorSequenceKeypoint.new(0.7, C.gold),
				ColorSequenceKeypoint.new(1, C.accent),
			}),
		}),
	})
	hud.balance.BackgroundColor3 = Color3.new(1, 1, 1)
	hud.needle = new("Frame", { Parent = hud.balance, Size = UDim2.new(0, 6, 1, 8), BackgroundColor3 = C.green, ZIndex = 3 }, { stroke(Color3.new(0, 0, 0), 2) })
	label({ Parent = hud.balance, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 0, -26), Text = "RÓWNOWAGA  (A ◀ ▶ D)", TextSize = 16, TextStrokeTransparency = 0.4 })

	-- pochylenie
	hud.lean = new("Frame", {
		Parent = root, Size = UDim2.fromOffset(36, 200), Position = UDim2.new(1, -84, 1, -270),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.25, Visible = false,
	}, { corner(10), stroke(C.text, 2) })
	new("Frame", {
		Parent = hud.lean, Size = UDim2.fromScale(1, 0.15), Position = UDim2.fromScale(0, 0.30),
		BackgroundColor3 = C.green, BackgroundTransparency = 0.5, ZIndex = 2,
	})
	hud.leanFill = new("Frame", {
		Parent = hud.lean, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.5), BackgroundColor3 = C.blue, ZIndex = 3, BackgroundTransparency = 0.2,
	}, { corner(8) })
	label({ Parent = hud.lean, Size = UDim2.new(0, 140, 0, 40), Position = UDim2.new(0.5, -70, 0, -44), Text = "POCHYLENIE\n(W ▲ ▼ S)", TextSize = 14, TextStrokeTransparency = 0.4 })
end

local function buildMenus()
	menus = new("Frame", { Parent = gui, Name = "Menus", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })

	-- monety + nagroda dzienna
	local top = new("Frame", {
		Parent = menus, Size = UDim2.fromOffset(250, 54), Position = UDim2.fromOffset(16, 70),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.15,
	}, { corner(14), stroke() })
	refs.coins = label({ Parent = top, Size = UDim2.fromScale(1, 1), Text = "💰 ...", TextSize = 28, Font = Enum.Font.GothamBlack })
	refs.coinsScale = new("UIScale", { Parent = refs.coins })
	refs.daily = button("🎁 ...", C.panel2, {
		Parent = menus, Size = UDim2.fromOffset(250, 42), Position = UDim2.fromOffset(16, 132), TextSize = 17,
	}, function()
		local r = remotes.ClaimDaily:InvokeServer()
		if r and r.ok then
			UI.Notify(string.format("🎁 +%s monet! Seria: %d dni", fmt(r.reward), r.streak), "good")
		elseif r and r.msg then
			UI.Notify(r.msg, "warn")
		end
	end)

	refs.weather = label({
		Parent = menus, Size = UDim2.fromOffset(250, 30), Position = UDim2.fromOffset(16, 180),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.25, Text = "☀ Słonecznie", TextSize = 17,
	})
	corner(10).Parent = refs.weather
	-- muzyka w lobby: włącz / wycisz (tylko gdy właściciel wpisał numer muzyki w Config)
	refs.musicBtn = button("🎵 MUZYKA: WŁ", C.panel2, {
		Parent = menus, Size = UDim2.fromOffset(170, 44), Position = UDim2.fromOffset(16, 218), TextSize = 16,
		Visible = callbacks and callbacks.musicAvailable and callbacks.musicAvailable() or false,
	}, function()
		if callbacks and callbacks.onToggleMusic then
			local on = callbacks.onToggleMusic()
			refs.musicBtn.Text = on and "🎵 MUZYKA: WŁ" or "🔇 MUZYKA: WYŁ"
		end
	end)

	-- poziom gracza
	local lvl = new("Frame", {
		Parent = menus, Size = UDim2.fromOffset(250, 52), Position = UDim2.fromOffset(16, 270),
		BackgroundColor3 = C.bg, BackgroundTransparency = 0.15,
	}, { corner(12), stroke() })
	refs.levelText = label({
		Parent = lvl, Size = UDim2.new(1, -16, 0, 28), Position = UDim2.fromOffset(8, 2), Text = "⭐ 1  Junior",
		TextSize = 20, Font = Enum.Font.GothamBlack, TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Left,
	})
	local lvlBg = new("Frame", {
		Parent = lvl, Size = UDim2.new(1, -16, 0, 12), Position = UDim2.fromOffset(8, 32), BackgroundColor3 = C.panel,
	}, { corner(6) })
	refs.levelFill = new("Frame", { Parent = lvlBg, Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.gold }, { corner(6) })

	-- przyciski główne
	-- kolumna przewijana: na niskim ekranie (telefon poziomo) przyciski nie wychodzą poza ekran
	local col = new("ScrollingFrame", {
		Parent = menus, Size = UDim2.fromOffset(222, 600), Position = UDim2.new(1, -234, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ElasticBehavior = Enum.ElasticBehavior.Never,
	}, { new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }) })
	col.Size = UDim2.new(0, 222, 0, 600)
	refs.mainCol = col
	button("⛷ SKACZ", C.accent, { Parent = col, Size = UDim2.new(1, -12, 0, 70), TextSize = 30, LayoutOrder = 0 }, function()
		openModal("Hills")
	end)
	button("🏆 TURNIEJE", C.gold, { Parent = col, Size = UDim2.new(1, -12, 0, 56), TextSize = 22, LayoutOrder = 1, TextColor3 = Color3.fromRGB(35, 28, 8) }, function()
		openModal("Tour")
	end)
	button("🛒 SKLEP", C.blue, { Parent = col, Size = UDim2.new(1, -12, 0, 56), TextSize = 22, LayoutOrder = 2 }, function()
		openModal("Shop")
	end)
	button("💎 ROBUX", Color3.fromRGB(0, 160, 120), { Parent = col, Size = UDim2.new(1, -12, 0, 56), TextSize = 22, LayoutOrder = 3 }, function()
		openModal("Robux")
	end)
	button("🏋 TRENER", Color3.fromRGB(150, 70, 210), { Parent = col, Size = UDim2.new(1, -12, 0, 56), TextSize = 22, LayoutOrder = 4 }, function()
		openModal("Trainer")
	end)
	refs.cameraBtn = button("🎥 ZZA PLECÓW", C.panel2, { Parent = col, Size = UDim2.new(1, -12, 0, 56), TextSize = 16, LayoutOrder = 5 }, function()
		if callbacks.onCycleCamera then callbacks.onCycleCamera() end
	end)
	button("❓ JAK GRAĆ", C.panel2, { Parent = col, Size = UDim2.new(1, -12, 0, 56), TextSize = 18, LayoutOrder = 6 }, function()
		openModal("Help")
	end)
	button("🎯 CELE", Color3.fromRGB(230, 110, 30), { Parent = col, Size = UDim2.new(1, -12, 0, 56), TextSize = 22, LayoutOrder = 8 }, function()
		openModal("Goals")
	end)
	-- tryb Łatwy / Normalny (zapisywany na serwerze w Settings)
	refs.diffBtn = button("🟢 TRYB: ŁATWY", Color3.fromRGB(40, 150, 80), {
		Parent = col, Size = UDim2.new(1, 0, 0, 44), TextSize = 16, LayoutOrder = 7,
	}, function()
		local newVal = (state and state.EasyActive) and "normal" or "easy"
		task.spawn(function()
			local ok = pcall(function()
				return remotes.SetSetting:InvokeServer("Difficulty", newVal)
			end)
			if ok then
				UI.Notify(newVal == "easy"
					and "🟢 Tryb Łatwy: pomoc w równowadze i wybiciu (skoki nie liczą się do rankingu)"
					or "🔵 Tryb Normalny: pełne sterowanie, skoki liczą się do rankingu", "info")
			end
		end)
	end)

	-- okno skoczni
	local _, hc = makeModal("Hills", 700, 470, "Wybierz skocznię")
	refs.hillList = new("ScrollingFrame", {
		Parent = hc, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 5, BorderSizePixel = 0,
	}, { new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }) })

	-- sklep
	local _, sc = makeModal("Shop", 860, 520, "Sklep ze sprzętem")
	-- zakładki przewijane (z kosmetyką jest ich 9)
	local tabs = new("ScrollingFrame", {
		Parent = sc, Size = UDim2.new(0, 178, 1, 0), BackgroundTransparency = 1, ZIndex = 5, BorderSizePixel = 0,
		ScrollBarThickness = 6, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
	}, {
		new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	refs.shopTabs = {}
	for i, cat in ipairs(Config.Categories) do
		refs.shopTabs[cat.Id] = button(cat.Name, C.panel2, {
			Parent = tabs, Size = UDim2.new(1, 0, 0, 52), LayoutOrder = i, TextSize = 18, ZIndex = 6,
		}, function()
			shopCategory = cat.Id
			refreshShop()
		end)
	end
	refs.shopGrid = new("ScrollingFrame", {
		Parent = sc, Size = UDim2.new(1, -186, 1, 0), Position = UDim2.fromOffset(186, 0), BackgroundTransparency = 1,
		ScrollBarThickness = 6, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 5, BorderSizePixel = 0,
	}, {
		new("UIGridLayout", { CellSize = UDim2.fromOffset(196, 170), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	-- robux
	local _, rc = makeModal("Robux", 700, 470, "Sklep Robux 💎")
	refs.robuxList = new("ScrollingFrame", {
		Parent = rc, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 5, BorderSizePixel = 0,
	}, { new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }) })

	buildTourUI()

	-- trener
	local _, tc = makeModal("Trainer", 720, 500, "🏋 Trener Adam – trening umiejętności")
	refs.trainerList = new("ScrollingFrame", {
		Parent = tc, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 5, BorderSizePixel = 0,
	}, { new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }) })

	-- pomoc: 4 krótkie karty z dużymi ikonami
	local _, help = makeModal("Help", 640, 460, "Jak grać?")
	local btnName = isMobile() and "przycisk SKOK" or "SPACJA"
	local cards = {
		{ "🚦", "START", "Poczekaj na ZIELONE światło.\nPotem " .. btnName .. " – ruszasz z belki." },
		{ "👆", "WYBICIE", "Na samym progu naciśnij " .. btnName .. ".\nW samą porę = daleki skok!" },
		{ "🪂", "LOT", isMobile() and "Gałka góra/dół: pochylenie (zielony pasek).\nGałka w bok: równowaga."
			or "W / S: pochylenie (zielony pasek).\nA / D: równowaga." },
		{ "🦵", "LĄDOWANIE", "Tuż nad śniegiem naciśnij " .. btnName .. "\n= TELEMARK i najlepsze noty!" },
	}
	local cardIcon = label({ Parent = help, Size = UDim2.new(1, 0, 0, 100), Text = "", TextSize = 80, ZIndex = 5 })
	local cardTitle = label({
		Parent = help, Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 100),
		Text = "", TextSize = 34, Font = Enum.Font.GothamBlack, TextColor3 = C.gold, ZIndex = 5,
	})
	local cardText = label({
		Parent = help, Size = UDim2.new(1, -20, 0, 100), Position = UDim2.fromOffset(10, 148),
		Text = "", TextSize = 22, Font = Enum.Font.GothamBold, TextWrapped = true, ZIndex = 5,
	})
	local dots = label({
		Parent = help, Size = UDim2.new(1, -240, 0, 56), Position = UDim2.new(0, 120, 1, -60),
		Text = "", TextSize = 26, ZIndex = 5,
	})
	local cardIdx = 1
	local nextBtn
	local function showCard(i)
		cardIdx = math.clamp(i, 1, #cards)
		local c = cards[cardIdx]
		cardIcon.Text, cardTitle.Text, cardText.Text = c[1], c[2], c[3]
		local d = {}
		for k = 1, #cards do
			d[k] = k == cardIdx and "●" or "○"
		end
		dots.Text = table.concat(d, "  ")
		nextBtn.Text = cardIdx == #cards and "GRAMY!" or "DALEJ"
	end
	button("WSTECZ", C.panel2, {
		Parent = help, Size = UDim2.fromOffset(110, 56), Position = UDim2.new(0, 0, 1, -60), TextSize = 20, ZIndex = 6,
	}, function()
		showCard(cardIdx - 1)
	end)
	nextBtn = button("DALEJ", C.green, {
		Parent = help, Size = UDim2.fromOffset(110, 56), Position = UDim2.new(1, -110, 1, -60), TextSize = 20, ZIndex = 6,
	}, function()
		if cardIdx == #cards then
			closeAll()
			showCard(1)
		else
			showCard(cardIdx + 1)
		end
	end)
	showCard(1)

	-- CELE: poziom, misje dzienne, osiągnięcia
	local _, gc = makeModal("Goals", 820, 560, "Cele")
	local gscroll = new("ScrollingFrame", {
		Parent = gc, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScrollBarThickness = 8,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 5, BorderSizePixel = 0,
	}, { new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }) })
	refs.goalsHeader = label({
		Parent = gscroll, Size = UDim2.new(1, -12, 0, 32), Text = "⭐ Poziom 1", TextSize = 24, Font = Enum.Font.GothamBlack,
		TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1, ZIndex = 5,
	})
	local gxp = new("Frame", {
		Parent = gscroll, Size = UDim2.new(1, -12, 0, 22), BackgroundColor3 = C.panel, LayoutOrder = 2, ZIndex = 5,
	}, { corner(11) })
	refs.goalsXPFill = new("Frame", { Parent = gxp, Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.gold, ZIndex = 6 }, { corner(11) })
	refs.goalsXP = label({ Parent = gxp, Size = UDim2.fromScale(1, 1), Text = "", TextSize = 16, ZIndex = 7 })
	label({
		Parent = gscroll, Size = UDim2.new(1, -12, 0, 30), Text = "🎯 Misje dzienne (nowe codziennie)", TextSize = 22,
		Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 3, ZIndex = 5,
	})
	refs.missionList = new("Frame", {
		Parent = gscroll, Size = UDim2.new(1, -12, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		LayoutOrder = 4, ZIndex = 5,
	}, { new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })
	refs.achTitle = label({
		Parent = gscroll, Size = UDim2.new(1, -12, 0, 30), Text = "🏅 Osiągnięcia", TextSize = 22,
		Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 5, ZIndex = 5,
	})
	refs.achGrid = new("Frame", {
		Parent = gscroll, Size = UDim2.new(1, -12, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		LayoutOrder = 6, ZIndex = 5,
	}, { new("UIGridLayout", { CellSize = UDim2.fromOffset(180, 106), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })

	-- szybki konkurs
	local _, qbox = makeModal("Quick", 760, 560, "Szybki konkurs")
	refs.quickTitle = label({
		Parent = qbox, Size = UDim2.new(1, 0, 0, 30), Text = "", TextSize = 20, Font = Enum.Font.GothamBlack,
		TextColor3 = C.gold, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
	})
	refs.quickContent = new("ScrollingFrame", {
		Parent = qbox, Size = UDim2.new(1, 0, 1, -110), Position = UDim2.fromOffset(0, 36), BackgroundTransparency = 1,
		ScrollBarThickness = 6, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 5, BorderSizePixel = 0,
	}, { new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
	refs.quickBtn = button("⛷ TWÓJ SKOK", C.green, {
		Parent = qbox, Size = UDim2.new(1, 0, 0, 62), Position = UDim2.new(0, 0, 1, -66), TextSize = 22, ZIndex = 6,
	}, function()
		if refs.quickAction then refs.quickAction() end
	end)

	-- powitanie nowego gracza: zaproszenie do samouczka
	local _, wc = makeModal("Welcome", 600, 400, "Witaj na skoczni!")
	label({ Parent = wc, Size = UDim2.new(1, 0, 0, 96), Text = "⛷", TextSize = 80, ZIndex = 5 })
	label({
		Parent = wc, Size = UDim2.new(1, -20, 0, 110), Position = UDim2.fromOffset(10, 96),
		Text = "Zrób pierwszy skok z samouczkiem –\npokażemy ci wszystko krok po kroku.\nNagroda: 500 💰",
		TextSize = 22, TextWrapped = true, ZIndex = 5,
	})
	button("▶ ZACZNIJ SAMOUCZEK", C.green, {
		Parent = wc, Size = UDim2.new(1, -140, 0, 64), Position = UDim2.new(0, 0, 1, -70), TextSize = 24, ZIndex = 6,
	}, function()
		closeAll()
		if callbacks and callbacks.onJump then
			callbacks.onJump(Config.Tutorial.HillId)
		end
	end)
	button("Później", C.panel2, {
		Parent = wc, Size = UDim2.fromOffset(124, 64), Position = UDim2.new(1, -124, 1, -70), TextSize = 20, ZIndex = 6,
	}, function()
		closeAll()
	end)

	-- wyniki
	local _, resBox = makeModal("Result", 660, 540, "Wynik skoku")
	-- przewijane, żeby przy wielu nagrodach przyciski nie wypadały poza okno
	local resC = new("ScrollingFrame", {
		Parent = resBox, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 5, BorderSizePixel = 0,
	})
	refs.resultContent = resC
	new("UIListLayout", { Parent = resC, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center })
	-- okno wyników jest poza "menus", więc widać je od razu po skoku
	modals.Result.Parent = gui
end

function UI.Init(remotesFolder, cb)
	remotes = remotesFolder
	callbacks = cb
	gui = new("ScreenGui", {
		Name = "SkokiUI", ResetOnSpawn = false, IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui"),
	})
	-- skalowanie pod różne ekrany (telefon / tablet / PC) – moduł Skala:
	-- skala min. 0.8, tekst min. ~16 px, przyciski min. ~44 px; okna maks. ~92% ekranu z przewijaniem
	local canvas = Skala.Canvas()
	refs.fitModal = function(frame)
		local w, h = frame:GetAttribute("BaseW"), frame:GetAttribute("BaseH")
		if w and h then
			local fw, fh = math.min(w, math.floor(canvas.X * 0.92)), math.min(h, math.floor(canvas.Y * 0.92))
			frame.Size = UDim2.fromOffset(fw, fh)
			-- jeśli treść ma już własną listę przewijaną na całą wysokość, to ona przewija (bez podwójnego paska)
			local content = frame:FindFirstChildOfClass("ScrollingFrame")
			if content then
				local inner = false
				for _, ch in ipairs(content:GetChildren()) do
					if ch:IsA("ScrollingFrame") and ch.Size.Y.Scale >= 0.99 then
						inner = true
					end
				end
				content.CanvasSize = UDim2.fromOffset(w - 36, (inner and fh or h) - 80)
			end
		end
	end
	local function fitAll()
		for _, m in pairs(modals) do
			refs.fitModal(m)
		end
		if refs.mainCol then
			-- kolumna mieści się między górnym paskiem a dołem ekranu
			refs.mainCol.Size = UDim2.fromOffset(222, math.min(600, math.floor(canvas.Y - 150)))
			refs.mainCol.Position = UDim2.new(1, -234, 0.5, 30)
		end
	end
	refs.fitAll = fitAll
	getScale = Skala.Attach(gui, function(_, cv)
		canvas = cv
		fitAll()
	end)

	refs.toasts = new("Frame", {
		Parent = gui, Size = UDim2.fromOffset(520, 300), Position = UDim2.new(0.5, -260, 0, 80),
		BackgroundTransparency = 1, ZIndex = 20,
	}, { new("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }) })

	buildHud()
	buildMenus()

	-- nakładka powtórki (pasy kinowe)
	refs.replay = new("Frame", { Parent = gui, Name = "Powtorka", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 30 })
	new("Frame", { Parent = refs.replay, Size = UDim2.new(1, 0, 0.11, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 30 })
	new("Frame", { Parent = refs.replay, Size = UDim2.new(1, 0, 0.11, 0), Position = UDim2.fromScale(0, 0.89), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 30 })
	label({
		Parent = refs.replay, Size = UDim2.fromOffset(260, 40), Position = UDim2.new(0, 24, 0.11, 12), ZIndex = 31,
		Text = "● POWTÓRKA", TextSize = 28, Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(255, 70, 80),
		TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.3,
	})
	label({
		Parent = refs.replay, Size = UDim2.new(1, 0, 0.11, 0), Position = UDim2.fromScale(0, 0.89), ZIndex = 31,
		Text = isMobile() and "Dotknij POMIŃ, aby pominąć" or "SPACJA / klik – pomiń", TextSize = 18, TextColor3 = C.sub,
	})
	-- okna (poza wynikami) chowamy razem z menu podczas skoku
	for name, m in pairs(modals) do
		if name ~= "Result" then
			m.Parent = menus
		end
	end
	fitAll()
	task.spawn(dailyLoop)
end

return UI
