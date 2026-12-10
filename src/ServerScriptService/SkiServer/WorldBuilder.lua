--[[
	WorldBuilder (ModuleScript)  –  ServerScriptService > SkiServer > WorldBuilder
	Buduje cały świat z kodu: 4 skocznie (rozbieg, próg, zeskok, linie odległości,
	punkt K i HS, wieżę sędziowską, bandy, drzewa), teren, lobby, tablice rekordów
	i zimowe oświetlenie. Nie trzeba niczego budować ręcznie.
]]

local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("SkiShared")
local Config = require(Shared:WaitForChild("Config"))
local HillProfile = require(Shared:WaitForChild("HillProfile"))

local WorldBuilder = {}

local S = Config.SCALE
local terrain = workspace.Terrain

local SNOW = Color3.fromRGB(246, 249, 255)
local ICE = Color3.fromRGB(150, 190, 225)

local function make(className, props)
	local inst = Instance.new(className)
	local parent = props.Parent
	props.Parent = nil
	for k, v in pairs(props) do
		inst[k] = v
	end
	if inst:IsA("BasePart") then
		inst.Anchored = true
		inst.TopSurface = Enum.SurfaceType.Smooth
		inst.BottomSurface = Enum.SurfaceType.Smooth
	end
	inst.Parent = parent
	return inst
end

-- belka między dwoma punktami; górna ściana leży na linii p0-p1
local function beam(parent, p0, p1, width, thick, props)
	local dir = p1 - p0
	local len = dir.Magnitude
	if len < 0.01 then
		return nil
	end
	local mid = (p0 + p1) / 2
	local cf = CFrame.lookAt(mid, p1, Vector3.yAxis) * CFrame.new(0, -thick / 2, 0)
	props = props or {}
	props.Parent = parent
	props.CFrame = cf
	props.Size = Vector3.new(width, thick, len + 0.35)
	return make("Part", props)
end

local function billboardText(parent, pos, text, color, size)
	local post = make("Part", {
		Parent = parent, Size = Vector3.new(0.4, 4, 0.4),
		CFrame = CFrame.new(pos + Vector3.new(0, 2, 0)),
		Color = Color3.fromRGB(60, 60, 70), Material = Enum.Material.Metal,
	})
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(size or 5, 0, (size or 5) * 0.55, 0)
	bb.StudsOffset = Vector3.new(0, 3.5, 0)
	bb.MaxDistance = 450
	bb.LightInfluence = 0
	bb.Parent = post
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = color
	lbl.BackgroundTransparency = 0.05
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.TextScaled = true
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = text
	lbl.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.2, 0)
	c.Parent = lbl
	return post
end

local function disc(parent, center, diameter, height, color, material)
	return make("Part", {
		Parent = parent, Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, diameter, diameter),
		CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color, Material = material, CanCollide = false, CastShadow = true,
	})
end

-- świerk: pień + 5 pięter opadających gałęzi (spłaszczone kule), przyprószonych śniegiem
local function makeTree(parent, base, rng)
	local h = rng:NextNumber(6, 10) * S
	local model = make("Model", { Parent = parent, Name = "Swierk" })
	make("Part", {
		Parent = model, Size = Vector3.new(0.45 * S, h * 0.35, 0.45 * S),
		CFrame = CFrame.new(base + Vector3.new(0, h * 0.175, 0)),
		Color = Color3.fromRGB(78, 55, 38), Material = Enum.Material.Wood, CanCollide = false,
	})
	local green = Color3.fromRGB(rng:NextInteger(40, 52), rng:NextInteger(96, 112), rng:NextInteger(58, 70))
	local tiers = 5
	local yaw = rng:NextNumber(0, math.pi)
	for i = 0, tiers - 1 do
		local f = i / (tiers - 1)
		local d = h * (0.6 - f * 0.45)
		local th = h * (0.3 - f * 0.08)
		local y = h * (0.2 + f * 0.62)
		local cf = CFrame.new(base + Vector3.new(0, y, 0)) * CFrame.Angles(0, yaw + i * 0.7, 0)
		make("Part", {
			Parent = model, Shape = Enum.PartType.Ball, Size = Vector3.new(d, th, d * 0.92), CFrame = cf,
			Color = green:Lerp(Color3.fromRGB(30, 75, 45), f * 0.35), Material = Enum.Material.LeafyGrass, CanCollide = false,
		})
		make("Part", {
			Parent = model, Shape = Enum.PartType.Ball, Size = Vector3.new(d * 0.78, th * 0.45, d * 0.72),
			CFrame = cf * CFrame.new(0, th * 0.3, 0),
			Color = SNOW, Material = Enum.Material.Snow, CanCollide = false,
		})
	end
	make("Part", {
		Parent = model, Shape = Enum.PartType.Ball, Size = Vector3.new(h * 0.12, h * 0.2, h * 0.12),
		CFrame = CFrame.new(base + Vector3.new(0, h * 0.95, 0)),
		Color = SNOW, Material = Enum.Material.Snow, CanCollide = false,
	})
end

local function buildBoard(parent, hill, profile)
	local pos = Vector3.new(135, Config.GROUND_Y + 15, profile.OriginZ)
	local board = make("Part", {
		Parent = parent, Name = "Tablica_" .. hill.Id,
		Size = Vector3.new(40, 28, 1.2),
		CFrame = CFrame.lookAt(pos, pos + Vector3.new(-1, 0, 0)),
		Color = Color3.fromRGB(20, 30, 55), Material = Enum.Material.SmoothPlastic,
	})
	for _, dz in ipairs({ -17, 17 }) do
		make("Part", {
			Parent = parent, Size = Vector3.new(1.2, 30, 1.2),
			CFrame = CFrame.new(pos + Vector3.new(0.8, -1, dz)),
			Color = Color3.fromRGB(50, 50, 60), Material = Enum.Material.Metal,
		})
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	gui.Parent = board

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 80)
	title.BackgroundColor3 = Color3.fromRGB(200, 30, 45)
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.Text = string.format("🏆 %s  K-%d  HS-%d", hill.Name:upper(), hill.K, hill.HS)
	title.Parent = gui

	local rows = {}
	for i = 1, 10 do
		local row = Instance.new("TextLabel")
		row.Size = UDim2.new(1, -40, 0, 44)
		row.Position = UDim2.new(0, 20, 0, 90 + (i - 1) * 46)
		row.BackgroundTransparency = i % 2 == 0 and 1 or 0.85
		row.BackgroundColor3 = Color3.new(1, 1, 1)
		row.TextColor3 = i == 1 and Color3.fromRGB(255, 210, 60) or Color3.new(1, 1, 1)
		row.Font = Enum.Font.GothamBold
		row.TextSize = 32
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Text = string.format("  %d.  ---", i)
		row.Parent = gui
		rows[i] = row
	end
	return rows
end

local screens = {}

local function buildHill(root, hill)
	local profile = HillProfile.Get(hill.Id)
	local folder = make("Folder", { Parent = root, Name = "Skocznia_" .. hill.Id })
	local W = Config.LANDING_WIDTH
	local WI = Config.INRUN_WIDTH
	local rng = Random.new(1000 + hill.Order)
	local bottomY = Config.GROUND_Y - 8

	-------------------------------------------------- ZESKOK
	local surf = make("Folder", { Parent = folder, Name = "Zeskok" })
	local STEP = 8 -- 8 * 0.25 m = 2 m
	local i = 1
	local seg = 0
	while i < profile.LN do
		local j = math.min(i + STEP, profile.LN)
		local p0 = profile:ToWorld((i - 1) * 0.25, profile.LY[i])
		local p1 = profile:ToWorld((j - 1) * 0.25, profile.LY[j])
		seg += 1
		-- delikatne pasy po ratraku
		local shade = (seg % 2 == 0) and SNOW or Color3.fromRGB(240, 245, 252)
		beam(surf, p0, p1, W * S, 1.5, { Color = shade, Material = Enum.Material.Snow })
		for _, side in ipairs({ -1, 1 }) do
			-- gałęzie świerkowe przy krawędziach zeskoku (jak na prawdziwych skoczniach)
			local o = Vector3.new(0, 0.07, side * (W / 2 - 0.9) * S)
			beam(surf, p0 + o, p1 + o, 1.6 * S, 0.12, {
				Color = Color3.fromRGB(38, 82, 52), Material = Enum.Material.LeafyGrass, CanCollide = false,
			})
			-- wał śnieżny wzdłuż krawędzi
			local w = Vector3.new(0, 0.9, side * (W / 2 + 0.6) * S)
			beam(surf, p0 + w, p1 + w, 1.4 * S, 1.2, { Color = Color3.fromRGB(232, 238, 248), Material = Enum.Material.Snow })
		end
		i = j
	end

	-- teren pod zeskokiem (kolumny co 2 m)
	i = 1
	while i < profile.LN do
		local j = math.min(i + 8, profile.LN)
		local x0, x1 = (i - 1) * 0.25, (j - 1) * 0.25
		local yTop = math.min(profile.LY[i], profile.LY[j]) - 1.5
		local topW = profile.OriginY + yTop * S
		if topW > bottomY + 4 then
			local cx = profile.OriginX + (x0 + x1) / 2 * S
			local h = topW - bottomY
			terrain:FillBlock(
				CFrame.new(cx, bottomY + h / 2, profile.OriginZ),
				Vector3.new((x1 - x0) * S + 2, h, (W + 50) * S),
				Enum.Material.Snow
			)
		end
		i = j
	end

	-- bandy reklamowe wzdłuż zeskoku
	local banners = make("Folder", { Parent = folder, Name = "Bandy" })
	i = 1
	local n = 0
	local xuIdx = math.floor(profile.XU / 0.25) + 1
	while i < xuIdx do
		local j = math.min(i + 16, xuIdx)
		n += 1
		local acc = hill.Accent or { Color3.fromRGB(220, 35, 45), Color3.fromRGB(30, 80, 200) }
		local col = n % 2 == 0 and acc[2] or acc[1]
		for _, side in ipairs({ -1, 1 }) do
			local z = side * W / 2
			local p0 = profile:ToWorld((i - 1) * 0.25, profile.LY[i], z) + Vector3.new(0, 3, 0)
			local p1 = profile:ToWorld((j - 1) * 0.25, profile.LY[j], z) + Vector3.new(0, 3, 0)
			beam(banners, p0, p1, 0.5, 3, { Color = col, Material = Enum.Material.Fabric })
			beam(banners, p0 + Vector3.new(0, 0.25, 0), p1 + Vector3.new(0, 0.25, 0), 0.55, 0.25, {
				Color = Color3.fromRGB(245, 245, 250), Material = Enum.Material.SmoothPlastic, CanCollide = false,
			})
		end
		i = j
	end

	-- linie odległości, punkt K (czerwony) i HS (zielony)
	local lines = make("Folder", { Parent = folder, Name = "Linie" })
	local startD = math.floor(hill.K * 0.5 / 5) * 5
	for d = startD, hill.HS + 15, 5 do
		local x = profile:XAtArc(d)
		if x < profile.XU + 10 then
			local y, th = profile:LandingAt(x)
			local pos = profile:ToWorld(x, y) + Vector3.new(math.sin(th), math.cos(th), 0) * 0.08
			local color, thick = Color3.fromRGB(70, 130, 230), 0.4
			if d % 10 == 0 then
				color, thick = Color3.fromRGB(30, 70, 190), 0.7
			end
			make("Part", {
				Parent = lines, Size = Vector3.new(thick, 0.1, W * S),
				CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, -th),
				Color = color, Material = Enum.Material.SmoothPlastic, CanCollide = false,
			})
			if d % 10 == 0 then
				for _, side in ipairs({ -1, 1 }) do
					local sp = profile:ToWorld(x, y, side * (W / 2 + 1.5))
					billboardText(lines, sp, tostring(d), Color3.fromRGB(30, 70, 190), 5)
				end
			end
		end
	end
	for _, mark in ipairs({ { hill.K, Color3.fromRGB(230, 20, 30), "K " }, { hill.HS, Color3.fromRGB(20, 190, 70), "HS " } }) do
		local x = profile:XAtArc(mark[1])
		local y, th = profile:LandingAt(x)
		local pos = profile:ToWorld(x, y) + Vector3.new(math.sin(th), math.cos(th), 0) * 0.1
		make("Part", {
			Parent = lines, Size = Vector3.new(1.4, 0.12, W * S),
			CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, -th),
			Color = mark[2], Material = Enum.Material.Neon, CanCollide = false,
		})
		billboardText(lines, profile:ToWorld(x, y, W / 2 + 4), mark[3] .. mark[1], mark[2], 7)
	end

	-------------------------------------------------- ROZBIEG
	local inrun = make("Folder", { Parent = folder, Name = "Rozbieg" })
	local ds = 1.5
	local s = 0
	while s < profile.InrunLength do
		local s1 = math.min(s + ds, profile.InrunLength)
		local x0, y0 = profile:InrunAt(s)
		local x1, y1 = profile:InrunAt(s1)
		local p0, p1 = profile:ToWorld(x0, y0), profile:ToWorld(x1, y1)
		beam(inrun, p0, p1, WI * S, 1.2, { Color = SNOW, Material = Enum.Material.Snow })
		beam(inrun, p0 - Vector3.new(0, 1.2, 0), p1 - Vector3.new(0, 1.2, 0), (WI + 0.6) * S, 3, {
			Color = Color3.fromRGB(150, 152, 158), Material = Enum.Material.Concrete,
		})
		local acc = hill.Accent or { Color3.fromRGB(220, 35, 45), Color3.fromRGB(30, 80, 200) }
		for _, side in ipairs({ -1, 1 }) do
			-- drewniane burty i panele w barwach obiektu
			local b = Vector3.new(0, 0.9, side * (WI / 2 + 0.15) * S)
			beam(inrun, p0 + b, p1 + b, 0.35, 1.8, { Color = Color3.fromRGB(150, 105, 65), Material = Enum.Material.WoodPlanks })
			local pnl = Vector3.new(0, 1.6, side * (WI / 2 + 0.4) * S)
			beam(inrun, p0 + pnl, p1 + pnl, 0.12, 1.1, { Color = acc[1], Material = Enum.Material.Fabric, CanCollide = false })
			-- listwa LED
			local led = Vector3.new(0, 0.12, side * (WI / 2 - 0.25) * S)
			beam(inrun, p0 + led, p1 + led, 0.15, 0.08, {
				Color = Color3.fromRGB(200, 225, 255), Material = Enum.Material.Neon, CanCollide = false, Transparency = 0.2,
			})
		end
		for _, side in ipairs({ -1, 1 }) do
			-- lodowe tory
			local o = Vector3.new(0, 0.06, side * 0.55 * S)
			beam(inrun, p0 + o, p1 + o, 0.45 * S, 0.1, { Color = ICE, Material = Enum.Material.Ice, CanCollide = false })
			-- barierki
			local r = Vector3.new(0, 2.6, side * (WI / 2) * S)
			beam(inrun, p0 + r, p1 + r, 0.35, 0.35, { Color = Color3.fromRGB(200, 30, 40), Material = Enum.Material.Metal })
		end
		-- teren pod rozbiegiem (rozbieg na zboczu) albo kratownica (rozbieg na wieży)
		if x1 < -1 and not hill.InrunTower then
			local topW = profile.OriginY + (math.min(y0, y1) - 4) * S
			if topW > bottomY + 4 then
				local h = topW - bottomY
				terrain:FillBlock(
					CFrame.new(profile.OriginX + (x0 + x1) / 2 * S, bottomY + h / 2, profile.OriginZ),
					Vector3.new(math.abs(x1 - x0) * S + 2, h, 30 * S),
					Enum.Material.Snow
				)
			end
		end
		s = s1
	end

	-- stalowa konstrukcja wieży rozbiegu
	if hill.InrunTower then
		local steel = Color3.fromRGB(150, 155, 165)
		local groundAt = Config.GROUND_Y - 2
		local sx0 = 2
		while sx0 < profile.InrunLength - 4 do
			local lx, ly = profile:InrunAt(sx0)
			local top = profile:ToWorld(lx, ly) - Vector3.new(0, 2.5, 0)
			local h = top.Y - groundAt
			if h > 6 then
				for _, side in ipairs({ -1, 1 }) do
					local zc = side * (WI / 2 + 0.6) * S
					make("Part", {
						Parent = inrun, Size = Vector3.new(1.4, h, 1.4),
						CFrame = CFrame.new(top.X, groundAt + h / 2, profile.OriginZ + zc),
						Color = steel, Material = Enum.Material.Metal,
					})
				end
				local hy = groundAt + 12
				while hy < top.Y - 4 do
					make("Part", {
						Parent = inrun, Size = Vector3.new(0.8, 0.8, (WI + 1.2) * S + 1.4),
						CFrame = CFrame.new(top.X, hy, profile.OriginZ),
						Color = steel, Material = Enum.Material.Metal,
					})
					-- ukośne stężenia kratownicy
					for _, side in ipairs({ -1, 1 }) do
						local zc = profile.OriginZ + side * (WI / 2 + 0.6) * S
						local a0 = Vector3.new(top.X - 3.5, hy, zc)
						local a1 = Vector3.new(top.X + 3.5, math.min(hy + 18, top.Y - 4), zc)
						if a1.Y > a0.Y + 2 then
							beam(inrun, a0, a1, 0.5, 0.5, { Color = steel, Material = Enum.Material.Metal, CanCollide = false })
						end
					end
					hy += 18
				end
			end
			sx0 += 7
		end
	end

	-- próg (krawędź) – czerwony pasek
	local ex, ey = profile:InrunAt(profile.InrunLength)
	local edge = profile:ToWorld(ex, ey)
	make("Part", {
		Parent = inrun, Name = "Prog", Size = Vector3.new(0.4, 0.3, WI * S),
		CFrame = CFrame.new(edge + Vector3.new(-0.2, 0.05, 0)) * CFrame.Angles(0, 0, -profile.InGamma),
		Color = Color3.fromRGB(230, 20, 30), Material = Enum.Material.Neon, CanCollide = false,
	})

	-- stół progu (beton) i podest trenerów obok progu
	make("Part", {
		Parent = inrun, Name = "StolProgu", Size = Vector3.new(6 * S, 5 * S, (WI + 1.2) * S),
		CFrame = CFrame.new(edge + Vector3.new(-3 * S, -3.1 * S, 0)) * CFrame.Angles(0, 0, -profile.InGamma),
		Color = Color3.fromRGB(165, 168, 175), Material = Enum.Material.Concrete,
	})
	local coachBase = edge + Vector3.new(-2 * S, -0.4 * S, -(WI / 2 + 4) * S)
	make("Part", {
		Parent = inrun, Name = "PodestTrenerow", Size = Vector3.new(9 * S, 0.5 * S, 5 * S),
		CFrame = CFrame.new(coachBase),
		Color = Color3.fromRGB(140, 100, 62), Material = Enum.Material.WoodPlanks,
	})
	if coachBase.Y - Config.GROUND_Y > 3 then
		make("Part", {
			Parent = inrun, Size = Vector3.new(1.2 * S, (coachBase.Y - Config.GROUND_Y) + 2, 1.2 * S),
			CFrame = CFrame.new(Vector3.new(coachBase.X, (coachBase.Y + Config.GROUND_Y) / 2 - 1, coachBase.Z)),
			Color = Color3.fromRGB(140, 145, 155), Material = Enum.Material.Metal,
		})
	end
	for _, rz in ipairs({ -2.4, 2.4 }) do
		make("Part", {
			Parent = inrun, Size = Vector3.new(9 * S, 0.15 * S, 0.15 * S),
			CFrame = CFrame.new(coachBase + Vector3.new(0, 1.1 * S, rz * S)),
			Color = Color3.fromRGB(200, 205, 215), Material = Enum.Material.Metal, CanCollide = false,
		})
	end
	for k = -1, 1 do
		local cp = coachBase + Vector3.new(k * 2.4 * S, 0.25 * S, 0)
		make("Part", {
			Parent = inrun, Size = Vector3.new(1.6, 2.6, 1.0), CFrame = CFrame.new(cp + Vector3.new(0, 2.5, 0)),
			Color = (k == 0) and Color3.fromRGB(200, 30, 45) or Color3.fromRGB(30, 60, 140), Material = Enum.Material.Fabric, CanCollide = false,
		})
		make("Part", {
			Parent = inrun, Size = Vector3.new(1.4, 1.4, 0.9), CFrame = CFrame.new(cp + Vector3.new(0, 0.6, 0)),
			Color = Color3.fromRGB(30, 30, 38), Material = Enum.Material.Fabric, CanCollide = false,
		})
		make("Part", {
			Parent = inrun, Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.2, 1.2), CFrame = CFrame.new(cp + Vector3.new(0, 4.4, 0)),
			Color = Color3.fromRGB(240, 240, 245), Material = Enum.Material.Fabric, CanCollide = false,
		})
	end

	-- belka startowa i domek startowy
	local sx, sy = profile:InrunAt(0)
	local start = profile:ToWorld(sx, sy)
	make("Part", {
		Parent = inrun, Name = "BelkaStartowa", Transparency = 1, CanCollide = false, Size = Vector3.new(0.4, 0.4, WI * S),
		CFrame = CFrame.new(start + Vector3.new(0.3, 2.2, 0)),
		Color = Color3.fromRGB(255, 200, 40), Material = Enum.Material.Metal,
	})
	make("Part", {
		Parent = inrun, Name = "DomekStartowy", Size = Vector3.new(7 * S, 4 * S, 7 * S),
		CFrame = CFrame.new(start + Vector3.new(-1.5 * S, 1.6 * S, -(WI / 2 + 4.5) * S)),
		Color = Color3.fromRGB(150, 95, 60), Material = Enum.Material.WoodPlanks,
	})
	make("Part", {
		Parent = inrun, Size = Vector3.new(8 * S, 0.6 * S, 8 * S),
		CFrame = CFrame.new(start + Vector3.new(-1.5 * S, 3.9 * S, -(WI / 2 + 4.5) * S)),
		Color = Color3.fromRGB(70, 60, 58), Material = Enum.Material.RoofShingles,
	})
	make("Part", {
		Parent = inrun, Size = Vector3.new(7.6 * S, 0.3 * S, 7.6 * S),
		CFrame = CFrame.new(start + Vector3.new(-1.5 * S, 4.35 * S, -(WI / 2 + 4.5) * S)),
		Color = SNOW, Material = Enum.Material.Snow, CanCollide = false,
	})
	make("Part", {
		Parent = inrun, Size = Vector3.new(3 * S, 1.4 * S, 0.2),
		CFrame = CFrame.new(start + Vector3.new(-1.5 * S, 2 * S, -(WI / 2 + 0.95) * S)),
		Color = Color3.fromRGB(255, 214, 140), Material = Enum.Material.Neon, Transparency = 0.2, CanCollide = false,
	})

	-- sygnalizator startowy: czerwone / żółte / zielone (sterowany lokalnie przez skaczącego gracza)
	do
		local sigS = math.min(9, profile.InrunLength * 0.12)
		local lx, ly = profile:InrunAt(sigS)
		local base = profile:ToWorld(lx, ly, -(WI / 2 + 1.3))
		local sig = make("Model", { Parent = inrun, Name = "Sygnalizator_" .. hill.Id })
		local poleH = 3.2 * S
		make("Part", {
			Parent = sig, Size = Vector3.new(0.35, poleH, 0.35), CFrame = CFrame.new(base + Vector3.new(0, poleH / 2, 0)),
			Color = Color3.fromRGB(60, 62, 70), Material = Enum.Material.Metal, CanCollide = false,
		})
		local boxCF = CFrame.lookAt(base + Vector3.new(0, poleH, 0), base + Vector3.new(-10, poleH + 6, 2.5))
		make("Part", {
			Parent = sig, Name = "Obudowa", Size = Vector3.new(1.3 * S * 0.45, 3.2 * S * 0.45, 0.9 * S * 0.45), CFrame = boxCF,
			Color = Color3.fromRGB(25, 27, 32), Material = Enum.Material.SmoothPlastic, CanCollide = false,
		})
		local lamps = { { "Czerwone", Color3.fromRGB(255, 45, 45), 1 }, { "Zolte", Color3.fromRGB(255, 195, 40), 0 }, { "Zielone", Color3.fromRGB(50, 255, 100), -1 } }
		for _, l in ipairs(lamps) do
			local lamp = make("Part", {
				Parent = sig, Name = l[1], Shape = Enum.PartType.Ball, Size = Vector3.new(0.42 * S, 0.42 * S, 0.42 * S),
				CFrame = boxCF * CFrame.new(0, l[3] * 0.46 * S, -0.16 * S),
				Color = l[2]:Lerp(Color3.new(0, 0, 0), 0.75), Material = Enum.Material.SmoothPlastic, CanCollide = false,
			})
			local pl = Instance.new("PointLight")
			pl.Range = 14
			pl.Brightness = 3
			pl.Color = l[2]
			pl.Enabled = false
			pl.Parent = lamp
			-- daszek nad lampą
			make("Part", {
				Parent = sig, Size = Vector3.new(0.5 * S, 0.06 * S, 0.22 * S),
				CFrame = boxCF * CFrame.new(0, l[3] * 0.46 * S + 0.24 * S, -0.3 * S),
				Color = Color3.fromRGB(25, 27, 32), Material = Enum.Material.SmoothPlastic, CanCollide = false,
			})
		end
	end

	-- belki startowe (numerowane)
	local gates = make("Folder", { Parent = inrun, Name = "Belki" })
	for g = 1, Config.Gates.Count do
		local gs = profile:GateS(g)
		local gx, gy, gphi = profile:InrunAt(gs)
		local gp = profile:ToWorld(gx, gy)
		local isMain = g % 5 == 0
		make("Part", {
			Parent = gates, Name = "Belka" .. g, Size = Vector3.new(0.25, 0.2, WI * S),
			CFrame = CFrame.new(gp + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, -gphi),
			Color = isMain and Color3.fromRGB(255, 200, 40) or Color3.fromRGB(255, 240, 160),
			Material = Enum.Material.SmoothPlastic, CanCollide = false,
		})
	end

	-------------------------------------------------- WIEŻA SĘDZIOWSKA
	local tx = profile.KX * 0.72
	local ty = profile:LandingAt(tx)
	local base = profile:ToWorld(tx, ty, W / 2 + 14)
	local towerH = 14 * S
	local tower = make("Model", { Parent = folder, Name = "WiezaSedziowska" })
	make("Part", {
		Parent = tower, Size = Vector3.new(6 * S, towerH, 6 * S),
		CFrame = CFrame.new(base + Vector3.new(0, towerH / 2 - 3 * S, 0)),
		Color = Color3.fromRGB(232, 230, 225), Material = Enum.Material.Plaster,
	})
	-- przeszklona kabina sędziów (5 stanowisk) z ramami
	local cabY = towerH - 4.5 * S
	make("Part", {
		Parent = tower, Size = Vector3.new(6.4 * S, 2.2 * S, 6.4 * S),
		CFrame = CFrame.new(base + Vector3.new(0, cabY, 0)),
		Color = Color3.fromRGB(110, 160, 210), Material = Enum.Material.Glass, Transparency = 0.35,
	})
	for k = 0, 5 do
		make("Part", {
			Parent = tower, Size = Vector3.new(6.5 * S, 2.2 * S, 0.25),
			CFrame = CFrame.new(base + Vector3.new(0, cabY, (-3.2 + k * 1.28) * S)),
			Color = Color3.fromRGB(60, 64, 72), Material = Enum.Material.Metal, CanCollide = false,
		})
	end
	make("Part", {
		Parent = tower, Size = Vector3.new(7.4 * S, 0.5 * S, 7.4 * S),
		CFrame = CFrame.new(base + Vector3.new(0, cabY + 1.35 * S, 0)),
		Color = Color3.fromRGB(55, 58, 66), Material = Enum.Material.Metal,
	})
	make("Part", {
		Parent = tower, Size = Vector3.new(7 * S, 0.3 * S, 7 * S),
		CFrame = CFrame.new(base + Vector3.new(0, cabY + 1.7 * S, 0)),
		Color = SNOW, Material = Enum.Material.Snow, CanCollide = false,
	})
	-- pas w barwach obiektu i schody
	local accT = hill.Accent or { Color3.fromRGB(220, 35, 45) }
	make("Part", {
		Parent = tower, Size = Vector3.new(6.1 * S, 0.6 * S, 6.1 * S),
		CFrame = CFrame.new(base + Vector3.new(0, cabY - 1.5 * S, 0)),
		Color = accT[1], Material = Enum.Material.SmoothPlastic,
	})
	for k = 0, 7 do
		make("Part", {
			Parent = tower, Size = Vector3.new(1.4 * S, 0.3 * S, 1.6 * S),
			CFrame = CFrame.new(base + Vector3.new(-3.7 * S, -2 * S + k * 1.2 * S, (-2.4 + k * 0.6) * S)),
			Color = Color3.fromRGB(120, 125, 135), Material = Enum.Material.DiamondPlate,
		})
	end

	-------------------------------------------------- DRZEWA
	local trees = make("Folder", { Parent = folder, Name = "Drzewa" })
	for _ = 1, 34 do
		local x = rng:NextNumber(-10, profile.XU)
		local side = rng:NextInteger(0, 1) == 0 and -1 or 1
		local z = side * (W / 2 + rng:NextNumber(7, 19))
		local y
		if x < 0 then
			local _, iy = profile:InrunAt(profile.InrunLength + x * 1.05)
			y = iy - 4
			z = side * rng:NextNumber(9, 14)
		else
			y = profile:LandingAt(x) - 1.6
		end
		makeTree(trees, profile:ToWorld(x, y, z), rng)
	end

	-------------------------------------------------- FLAGI WIATRU
	local flags = make("Folder", { Parent = folder, Name = "FlagiWiatru" })
	for _, frac in ipairs({ 0.0, 0.45, 0.8, 1.0, 1.12 }) do
		local arc = math.max(hill.K * frac, 2)
		local x = profile:XAtArc(arc)
		local y = profile:LandingAt(x)
		local base = profile:ToWorld(x, y, W / 2 + 2.5)
		local poleH = 6 * S
		make("Part", {
			Parent = flags, Size = Vector3.new(0.5, poleH, 0.5),
			CFrame = CFrame.new(base + Vector3.new(0, poleH / 2, 0)),
			Color = Color3.fromRGB(230, 230, 235), Material = Enum.Material.Metal,
		})
		local top = base + Vector3.new(0, poleH - 0.6, 0)
		local flag = make("Part", {
			Parent = flags, Name = "Flaga", Size = Vector3.new(4.5, 2.4, 0.15),
			CFrame = CFrame.new(top + Vector3.new(-2.25, -1.2, 0)),
			Color = Color3.fromRGB(255, 120, 20), Material = Enum.Material.Fabric, CanCollide = false, CanQuery = false,
		})
		flag:SetAttribute("HillId", hill.Id)
		flag:SetAttribute("Pivot", top)
		CollectionService:AddTag(flag, "WiatrFlaga")
	end

	-------------------------------------------------- REFLEKTORY (włączane wieczorem i przy złej pogodzie)
	local lamps = make("Folder", { Parent = folder, Name = "Reflektory" })
	local function lampAt(x, y, side, aimTarget)
		local base = profile:ToWorld(x, y, side * (W / 2 + 9))
		local h = 14 * S
		make("Part", {
			Parent = lamps, Size = Vector3.new(1.2, h, 1.2),
			CFrame = CFrame.new(base + Vector3.new(0, h / 2 - 2, 0)),
			Color = Color3.fromRGB(70, 75, 85), Material = Enum.Material.Metal,
		})
		local headPos = base + Vector3.new(0, h - 1, 0)
		local head = make("Part", {
			Parent = lamps, Name = "Lampa", Size = Vector3.new(6, 2.5, 1.2),
			CFrame = CFrame.lookAt(headPos, aimTarget),
			Color = Color3.fromRGB(90, 90, 95), Material = Enum.Material.SmoothPlastic, CanCollide = false,
		})
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Angle = 75
		light.Range = 60
		light.Brightness = 4
		light.Color = Color3.fromRGB(255, 244, 220)
		light.Shadows = false
		light.Enabled = false
		light.Parent = head
		CollectionService:AddTag(head, "Lampa")
	end
	local step = 40
	local xLamp = -profile.InrunLength * 0.9
	while xLamp < profile.XU + 30 do
		local y
		if xLamp < 0 then
			local s = math.clamp(profile.InrunLength + xLamp / math.cos(profile.InAlpha), 0, profile.InrunLength)
			local _, iy = profile:InrunAt(s)
			y = iy
		else
			y = profile:LandingAt(xLamp)
		end
		for _, side in ipairs({ -1, 1 }) do
			lampAt(xLamp, y, side, profile:ToWorld(xLamp + 10, y - 8, 0))
		end
		xLamp += step
	end

	-------------------------------------------------- TRYBUNY Z KIBICAMI
	local stands = make("Folder", { Parent = folder, Name = "Trybuny" })
	local shirtColors = {
		Color3.fromRGB(220, 30, 40), Color3.fromRGB(245, 245, 245), Color3.fromRGB(30, 90, 210),
		Color3.fromRGB(255, 200, 40), Color3.fromRGB(40, 160, 80), Color3.fromRGB(30, 30, 35),
	}
	local xs0 = profile.EndX - 75
	local yEnd = profile.LY[profile.LN]
	for _, side in ipairs({ -1, 1 }) do
		for row = 0, 3 do
			local zc = side * (W / 2 + 5 + row * 2.2)
			local pos = profile:ToWorld(xs0 + 25, yEnd, zc)
			local h = (row + 1) * 1.1 * S
			make("Part", {
				Parent = stands, Size = Vector3.new(50 * S, h + 3, 2.2 * S),
				CFrame = CFrame.new(pos + Vector3.new(0, (h - 3) / 2, 0)),
				Color = Color3.fromRGB(170, 172, 178), Material = Enum.Material.Concrete,
			})
			local accS = hill.Accent or { Color3.fromRGB(220, 35, 45), Color3.fromRGB(30, 80, 200) }
			make("Part", {
				Parent = stands, Size = Vector3.new(50 * S, 0.5, 0.9 * S),
				CFrame = CFrame.new(pos + Vector3.new(0, h + 0.25, side * 0.4 * S)),
				Color = row % 2 == 0 and accS[1] or accS[2], Material = Enum.Material.Plastic, CanCollide = false,
			})
			if row == 3 then
				make("Part", {
					Parent = stands, Size = Vector3.new(50 * S, 3 * S, 0.4),
					CFrame = CFrame.new(pos + Vector3.new(0, h + 1.5 * S, side * 1.3 * S)),
					Color = accS[1], Material = Enum.Material.Fabric,
				})
			end
			for k = 0, 17 do
				if rng:NextNumber() < 0.8 then
					local px = pos + Vector3.new((-24 + k * 2.8 + rng:NextNumber(-0.4, 0.4)) * S, h, 0)
					local col = shirtColors[rng:NextInteger(1, #shirtColors)]
					make("Part", {
						Parent = stands, Size = Vector3.new(1.6, 2.6, 1.0),
						CFrame = CFrame.new(px + Vector3.new(0, 1.3, 0)) * CFrame.Angles(0, side > 0 and math.pi or 0, 0),
						Color = col, Material = Enum.Material.Fabric, CanCollide = false,
					})
					make("Part", {
						Parent = stands, Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.2, 1.2),
						CFrame = CFrame.new(px + Vector3.new(0, 3.2, 0)),
						Color = Color3.fromRGB(255, 205, 160), Material = Enum.Material.SmoothPlastic, CanCollide = false,
					})
					-- czapka zimowa
					make("Part", {
						Parent = stands, Size = Vector3.new(1.25, 0.5, 1.25),
						CFrame = CFrame.new(px + Vector3.new(0, 3.75, 0)),
						Color = shirtColors[rng:NextInteger(1, #shirtColors)], Material = Enum.Material.Fabric, CanCollide = false,
					})
					if rng:NextNumber() < 0.18 then
						local acc2 = hill.Accent or { Color3.fromRGB(220, 35, 45), Color3.fromRGB(245, 245, 245) }
						make("Part", {
							Parent = stands, Size = Vector3.new(0.15, 4, 0.15),
							CFrame = CFrame.new(px + Vector3.new(0.9, 4, 0)),
							Color = Color3.fromRGB(90, 70, 50), Material = Enum.Material.Wood, CanCollide = false,
						})
						make("Part", {
							Parent = stands, Size = Vector3.new(2.4, 1.5, 0.08),
							CFrame = CFrame.new(px + Vector3.new(2.1, 5.2, 0)),
							Color = acc2[rng:NextInteger(1, 2)], Material = Enum.Material.Fabric, CanCollide = false,
						})
					end
				end
			end
		end
	end

	-------------------------------------------------- TELEBIM (wynik ostatniego skoku)
	local tbx = profile.EndX - 40
	local tbPos = profile:ToWorld(tbx, yEnd, -(W / 2 + 16)) + Vector3.new(0, 9 * S, 0)
	local screen = make("Part", {
		Parent = folder, Name = "Telebim", Size = Vector3.new(16 * S, 9 * S, 1),
		CFrame = CFrame.lookAt(tbPos, tbPos + Vector3.new(-1, 0, 0.6)),
		Color = Color3.fromRGB(10, 12, 18), Material = Enum.Material.SmoothPlastic,
	})
	make("Part", {
		Parent = folder, Size = Vector3.new(1.5, 9 * S, 1.5),
		CFrame = CFrame.new(tbPos - Vector3.new(0, 8 * S, 0)),
		Color = Color3.fromRGB(60, 60, 70), Material = Enum.Material.Metal,
	})
	local tsg = Instance.new("SurfaceGui")
	tsg.Face = Enum.NormalId.Front
	tsg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	tsg.PixelsPerStud = 14
	tsg.LightInfluence = 0
	tsg.Brightness = 1.6
	tsg.Parent = screen
	local function tl(y, h, size, color, text)
		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(1, -40, 0, h)
		l.Position = UDim2.new(0, 20, 0, y)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBlack
		l.TextSize = size
		l.TextColor3 = color
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Text = text
		l.Parent = tsg
		return l
	end
	local head = Instance.new("Frame")
	head.Size = UDim2.new(1, 0, 0, 70)
	head.BackgroundColor3 = Color3.fromRGB(200, 30, 45)
	head.BorderSizePixel = 0
	head.Parent = tsg
	tl(8, 54, 44, Color3.new(1, 1, 1), "⛷ " .. hill.Name:upper() .. "  K-" .. hill.K)
	screens[hill.Id] = {
		Name = tl(95, 70, 60, Color3.new(1, 1, 1), "Czekamy na skoczka..."),
		Dist = tl(175, 110, 100, Color3.fromRGB(255, 210, 60), ""),
		Info = tl(295, 50, 36, Color3.fromRGB(180, 200, 230), ""),
		Points = tl(350, 60, 48, Color3.fromRGB(110, 235, 140), ""),
	}

	-------------------------------------------------- LAS
	local forest = make("Folder", { Parent = folder, Name = "Las" })
	for _ = 1, 55 do
		local x = rng:NextNumber(0, profile.EndX)
		local side = rng:NextInteger(0, 1) == 0 and -1 or 1
		local z = side * (W / 2 + rng:NextNumber(17, 23))
		local y = profile:LandingAt(x) - 1.6
		makeTree(forest, profile:ToWorld(x, y, z), rng)
	end

	-------------------------------------------------- WYBIEG: bandy, siatka i materace
	local outrun = make("Folder", { Parent = folder, Name = "Wybieg" })
	local accO = hill.Accent or { Color3.fromRGB(220, 35, 45), Color3.fromRGB(30, 80, 200) }
	local xb = profile.XU
	local nb = 0
	while xb < profile.EndX - 6 do
		nb += 1
		for _, side in ipairs({ -1, 1 }) do
			local bp = profile:ToWorld(xb + 4, yEnd, side * (W / 2 + 0.5)) + Vector3.new(0, 1.2 * S, 0)
			make("Part", {
				Parent = outrun, Size = Vector3.new(8 * S - 0.4, 2.2 * S, 0.4), CFrame = CFrame.new(bp),
				Color = nb % 2 == 0 and accO[1] or accO[2], Material = Enum.Material.Fabric,
			})
			make("Part", {
				Parent = outrun, Size = Vector3.new(8 * S - 0.4, 0.35 * S, 0.45), CFrame = CFrame.new(bp + Vector3.new(0, 1.2 * S, 0)),
				Color = Color3.fromRGB(245, 245, 250), Material = Enum.Material.SmoothPlastic, CanCollide = false,
			})
		end
		xb += 8
	end
	-- materace i siatka bezpieczeństwa na końcu wybiegu
	local endP = profile:ToWorld(profile.EndX - 1, yEnd, 0)
	make("Part", {
		Parent = outrun, Name = "Materace", Size = Vector3.new(2 * S, 3 * S, W * S),
		CFrame = CFrame.new(endP + Vector3.new(0, 1.5 * S, 0)),
		Color = Color3.fromRGB(30, 90, 200), Material = Enum.Material.Fabric,
	})
	make("Part", {
		Parent = outrun, Name = "Siatka", Size = Vector3.new(0.2, 5 * S, (W + 4) * S),
		CFrame = CFrame.new(endP + Vector3.new(1.2 * S, 5 * S, 0)),
		Color = Color3.fromRGB(255, 120, 30), Material = Enum.Material.Fabric, Transparency = 0.45, CanCollide = false,
	})

	-------------------------------------------------- BRAMA NAD WYBIEGIEM
	local gx = profile.EndX - 20
	local gp = profile:ToWorld(gx, yEnd, 0)
	local gw = (W + 4) * S
	for _, side in ipairs({ -1, 1 }) do
		make("Part", {
			Parent = folder, Size = Vector3.new(2, 9 * S, 2),
			CFrame = CFrame.new(gp + Vector3.new(0, 4.5 * S, side * gw / 2)),
			Color = Color3.fromRGB(200, 30, 45), Material = Enum.Material.SmoothPlastic,
		})
	end
	local beamPart = make("Part", {
		Parent = folder, Name = "Brama", Size = Vector3.new(1.5, 3 * S, gw + 2),
		CFrame = CFrame.new(gp + Vector3.new(0, 8.5 * S, 0)),
		Color = Color3.fromRGB(20, 30, 60), Material = Enum.Material.SmoothPlastic,
	})
	for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 12
		sg.LightInfluence = 0
		sg.Parent = beamPart
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.TextScaled = true
		t.Font = Enum.Font.GothamBlack
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Text = "⛷ PUCHAR ŚWIATA • " .. hill.Name:upper()
		t.Parent = sg
	end

	return profile
end

local function setupLighting()
	Lighting.ClockTime = 13.5
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(110, 120, 140)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 160, 185)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6
	local atm = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atm.Density = 0.3
	atm.Offset = 0.1
	atm.Color = Color3.fromRGB(205, 222, 245)
	atm.Decay = Color3.fromRGB(110, 140, 175)
	atm.Glare = 0.2
	atm.Haze = 1.4
	atm.Parent = Lighting
	if not Lighting:FindFirstChildOfClass("Sky") then
		local sky = Instance.new("Sky")
		sky.SunAngularSize = 14
		sky.Parent = Lighting
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect")
	bloom.Intensity = 0.35
	bloom.Size = 24
	bloom.Threshold = 0.92
	bloom.Parent = Lighting
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") or Instance.new("ColorCorrectionEffect")
	cc.Saturation = 0.12
	cc.Contrast = 0.06
	cc.TintColor = Color3.fromRGB(245, 250, 255)
	cc.Parent = Lighting
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect") or Instance.new("SunRaysEffect")
	rays.Intensity = 0.06
	rays.Spread = 0.6
	rays.Parent = Lighting
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	-- kolory materiałów terenu: czysty śnieg, chłodna skała, niebieskawy lód
	pcall(function()
		terrain:SetMaterialColor(Enum.Material.Snow, Color3.fromRGB(240, 245, 252))
		terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(108, 110, 118))
		terrain:SetMaterialColor(Enum.Material.Slate, Color3.fromRGB(92, 96, 106))
		terrain:SetMaterialColor(Enum.Material.Ice, Color3.fromRGB(170, 205, 232))
		terrain:SetMaterialColor(Enum.Material.Glacier, Color3.fromRGB(200, 225, 245))
		terrain.Decoration = false
	end)
	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect") or Instance.new("DepthOfFieldEffect")
	dof.FarIntensity = 0.12
	dof.NearIntensity = 0
	dof.FocusDistance = 120
	dof.InFocusRadius = 160
	dof.Parent = Lighting
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.3
	clouds.Density = 0.25
	clouds.Color = Color3.fromRGB(245, 248, 255)
	clouds.Parent = workspace.Terrain
end

---------------------------------------------------------------------
-- DOMKI, LATARNIE, FLAGI (wystrój)
---------------------------------------------------------------------
local HOUSE_STYLES = {
	alps = { walls = { Color3.fromRGB(240, 236, 228) }, upper = Color3.fromRGB(120, 80, 50), roof = Color3.fromRGB(85, 55, 38), angle = 30 },
	tatry = { walls = { Color3.fromRGB(150, 100, 60), Color3.fromRGB(135, 90, 55) }, roof = Color3.fromRGB(55, 42, 32), angle = 48 },
	nordic = { walls = { Color3.fromRGB(170, 40, 35), Color3.fromRGB(220, 170, 60), Color3.fromRGB(235, 235, 230) }, roof = Color3.fromRGB(40, 40, 45), angle = 35 },
	japan = { walls = { Color3.fromRGB(240, 238, 232) }, upper = Color3.fromRGB(90, 40, 35), roof = Color3.fromRGB(50, 60, 80), angle = 24 },
	planica = { walls = { Color3.fromRGB(240, 236, 228) }, upper = Color3.fromRGB(110, 75, 45), roof = Color3.fromRGB(70, 50, 38), angle = 32 },
	forest = { walls = { Color3.fromRGB(215, 205, 190), Color3.fromRGB(150, 110, 70) }, roof = Color3.fromRGB(60, 45, 40), angle = 38 },
}

local function makeHouse(parent, ground, yaw, w, d, h, style, rng, label)
	local st = HOUSE_STYLES[style] or HOUSE_STYLES.alps
	local base = CFrame.new(ground) * CFrame.Angles(0, yaw, 0)
	local wall = st.walls[rng:NextInteger(1, #st.walls)]
	local model = make("Model", { Parent = parent, Name = label or "Domek" })
	make("Part", {
		Parent = model, Size = Vector3.new(w, h, d), CFrame = base * CFrame.new(0, h / 2, 0),
		Color = wall, Material = st.upper and Enum.Material.Plaster or Enum.Material.WoodPlanks,
	})
	-- podmurówka z kamienia
	make("Part", {
		Parent = model, Size = Vector3.new(w + 0.4, 4, d + 0.4), CFrame = base * CFrame.new(0, -0.6, 0),
		Color = Color3.fromRGB(120, 118, 115), Material = Enum.Material.Cobblestone,
	})
	if st.upper then
		make("Part", {
			Parent = model, Size = Vector3.new(w + 0.3, h * 0.4, d + 0.3), CFrame = base * CFrame.new(0, h * 0.8, 0),
			Color = st.upper, Material = Enum.Material.WoodPlanks,
		})
	end
	local a = math.rad(st.angle)
	local slabW = (w / 2) / math.cos(a) + 1.2
	local rise = (w / 4) * math.tan(a)
	for _, side in ipairs({ -1, 1 }) do
		make("Part", {
			Parent = model, Size = Vector3.new(slabW, 0.8, d + 2),
			CFrame = base * CFrame.new(side * w / 4, h + rise, 0) * CFrame.Angles(0, 0, -side * a),
			Color = st.roof, Material = style == "japan" and Enum.Material.ClayRoofTiles or Enum.Material.RoofShingles,
		})
	end
	-- śnieg na dachu
	for _, side in ipairs({ -1, 1 }) do
		make("Part", {
			Parent = model, Size = Vector3.new(slabW * 0.9, 0.3, d + 1.6),
			CFrame = base * CFrame.new(side * w / 4, h + rise + 0.5, 0) * CFrame.Angles(0, 0, -side * a),
			Color = SNOW, Material = Enum.Material.Snow, CanCollide = false,
		})
	end
	-- komin z cegły
	make("Part", {
		Parent = model, Size = Vector3.new(1.6, h * 0.5, 1.6), CFrame = base * CFrame.new(w * 0.22, h + rise + h * 0.15, d * 0.2),
		Color = Color3.fromRGB(140, 70, 55), Material = Enum.Material.Brick,
	})
	-- okna (ciepłe światło) z drewnianymi ramami i okiennicami
	for _, wx in ipairs({ -w * 0.28, w * 0.28 }) do
		local wcf = base * CFrame.new(wx, h * 0.5, -d / 2 - 0.1)
		make("Part", {
			Parent = model, Size = Vector3.new(w * 0.2, h * 0.25, 0.15), CFrame = wcf * CFrame.new(0, 0, 0.02),
			Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood, CanCollide = false,
		})
		make("Part", {
			Parent = model, Size = Vector3.new(w * 0.16, h * 0.2, 0.2), CFrame = wcf,
			Color = Color3.fromRGB(255, 214, 140), Material = Enum.Material.Neon, Transparency = 0.15, CanCollide = false,
		})
		for _, sx in ipairs({ -1, 1 }) do
			make("Part", {
				Parent = model, Size = Vector3.new(w * 0.07, h * 0.25, 0.15), CFrame = wcf * CFrame.new(sx * w * 0.135, 0, -0.05),
				Color = st.roof, Material = Enum.Material.WoodPlanks, CanCollide = false,
			})
		end
	end
	-- balkon
	make("Part", {
		Parent = model, Size = Vector3.new(w * 0.7, 0.4, 1.8), CFrame = base * CFrame.new(0, h * 0.78, -d / 2 - 0.9),
		Color = Color3.fromRGB(120, 82, 52), Material = Enum.Material.WoodPlanks,
	})
	make("Part", {
		Parent = model, Size = Vector3.new(w * 0.7, 1.2, 0.2), CFrame = base * CFrame.new(0, h * 0.78 + 0.8, -d / 2 - 1.75),
		Color = Color3.fromRGB(120, 82, 52), Material = Enum.Material.WoodPlanks, CanCollide = false,
	})
	make("Part", {
		Parent = model, Size = Vector3.new(w * 0.16, h * 0.45, 0.25), CFrame = base * CFrame.new(0, h * 0.225, -d / 2 - 0.1),
		Color = Color3.fromRGB(70, 45, 30), Material = Enum.Material.Wood,
	})
	return model, base
end

local function lampPost(parent, ground)
	make("Part", {
		Parent = parent, Size = Vector3.new(0.6, 12, 0.6), CFrame = CFrame.new(ground + Vector3.new(0, 6, 0)),
		Color = Color3.fromRGB(35, 38, 45), Material = Enum.Material.Metal,
	})
	local head = make("Part", {
		Parent = parent, Name = "Lampa", Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 1.6, 1.6),
		CFrame = CFrame.new(ground + Vector3.new(0, 12.6, 0)),
		Color = Color3.fromRGB(90, 90, 95), Material = Enum.Material.SmoothPlastic, CanCollide = false,
	})
	local pl = Instance.new("PointLight")
	pl.Range = 26
	pl.Brightness = 2
	pl.Color = Color3.fromRGB(255, 225, 170)
	pl.Shadows = false
	pl.Enabled = false
	pl.Parent = head
	CollectionService:AddTag(head, "Lampa")
end

local function flagPole(parent, ground, c1, c2)
	make("Part", {
		Parent = parent, Size = Vector3.new(0.4, 16, 0.4), CFrame = CFrame.new(ground + Vector3.new(0, 8, 0)),
		Color = Color3.fromRGB(230, 230, 235), Material = Enum.Material.Metal,
	})
	make("Part", {
		Parent = parent, Size = Vector3.new(5, 1.6, 0.12), CFrame = CFrame.new(ground + Vector3.new(2.5, 15, 0)),
		Color = c1, Material = Enum.Material.Fabric, CanCollide = false,
	})
	make("Part", {
		Parent = parent, Size = Vector3.new(5, 1.6, 0.12), CFrame = CFrame.new(ground + Vector3.new(2.5, 13.4, 0)),
		Color = c2, Material = Enum.Material.Fabric, CanCollide = false,
	})
end

local function signGui(part, face, lines)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face or Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 20
	sg.LightInfluence = 0
	sg.Parent = part
	local list = Instance.new("UIListLayout")
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Parent = sg
	local out = {}
	for i, ln in ipairs(lines) do
		local t = Instance.new("TextLabel")
		t.Size = UDim2.new(1, -20, 0, ln.h or 60)
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.GothamBlack
		t.TextScaled = true
		t.TextColor3 = ln.color or Color3.new(1, 1, 1)
		t.Text = ln.text or ""
		t.LayoutOrder = i
		t.Parent = sg
		out[i] = t
	end
	return out
end

---------------------------------------------------------------------
-- ARENA PUCHARU ŚWIATA
---------------------------------------------------------------------
local function decorateArena(venue, profile, folder)
	local rng = Random.new(#venue.Id * 97 + venue.K)
	local W = Config.LANDING_WIDTH
	local yEnd = profile.LY[profile.LN]
	local theme = venue.Theme
	local deco = make("Folder", { Parent = folder, Name = "Wystroj" })

	-- domki przy wybiegu
	for i = 1, 12 do
		local side = i % 2 == 0 and 1 or -1
		local x = profile.XU + rng:NextNumber(5, Config.OUTRUN_LENGTH - 10)
		local z = side * (W / 2 + rng:NextNumber(18, 27))
		local ground = profile:ToWorld(x, yEnd, z)
		makeHouse(deco, ground, (side > 0 and math.pi or 0) + rng:NextNumber(-0.2, 0.2),
			rng:NextNumber(14, 20), rng:NextNumber(12, 16), rng:NextNumber(9, 13), theme, rng)
	end

	-- krajobraz zależny od obiektu
	local topY = profile.OriginY + profile.IY[1] * S
	local backX = profile.OriginX + profile.IX[1] * S
	if theme == "tatry" or theme == "alps" then
		for i = 1, 7 do
			local r = rng:NextNumber(150, 240)
			local c = Vector3.new(backX - rng:NextNumber(150, 420), topY - r * 0.35 + rng:NextNumber(0, 60), profile.OriginZ + rng:NextNumber(-160, 160))
			terrain:FillBall(c, r, Enum.Material.Rock)
			terrain:FillBall(c + Vector3.new(0, r * 0.4, 0), r * 0.62, Enum.Material.Snow)
		end
	elseif theme == "planica" then
		-- strome skalne ściany doliny po obu stronach zeskoku
		local xi = 0
		while xi < profile.XU do
			local y = profile:LandingAt(xi)
			for _, side in ipairs({ -1, 1 }) do
				local base = profile:ToWorld(xi, y, side * (W / 2 + 45))
				terrain:FillBlock(CFrame.new(base + Vector3.new(0, 60 * S / 2 - 20, 0)), Vector3.new(30 * S, 60 * S, 18 * S), Enum.Material.Rock)
				terrain:FillBlock(CFrame.new(base + Vector3.new(0, 60 * S - 14, 0)), Vector3.new(30 * S, 10, 20 * S), Enum.Material.Snow)
			end
			xi += 28
		end
	elseif theme == "nordic" then
		local lake = profile:ToWorld(profile.XU + 40, yEnd, W / 2 + 45)
		terrain:FillBlock(CFrame.new(lake - Vector3.new(0, 1, 0)), Vector3.new(90 * S, 3, 45 * S), Enum.Material.Ice)
		for i = 1, 5 do
			local r = rng:NextNumber(120, 180)
			terrain:FillBall(Vector3.new(backX - rng:NextNumber(150, 350), topY - r * 0.6, profile.OriginZ + rng:NextNumber(-150, 150)), r, Enum.Material.Snow)
		end
	elseif theme == "japan" then
		-- miasto w tle (wieżowce ze świecącymi oknami)
		for i = 1, 16 do
			local h = rng:NextNumber(40, 140)
			local pos = Vector3.new(rng:NextNumber(200, 420), Config.GROUND_Y + h / 2, Config.ARENA_Z + rng:NextNumber(-160, 160))
			make("Part", {
				Parent = deco, Size = Vector3.new(rng:NextNumber(18, 34), h, rng:NextNumber(18, 34)), CFrame = CFrame.new(pos),
				Color = Color3.fromRGB(70, 80, 100), Material = Enum.Material.Glass, Transparency = 0.1,
			})
			make("Part", {
				Parent = deco, Size = Vector3.new(4, h * 0.8, 0.3), CFrame = CFrame.new(pos + Vector3.new(-12, 0, 0)),
				Color = Color3.fromRGB(255, 220, 160), Material = Enum.Material.Neon, CanCollide = false,
			})
		end
	end
	-- dodatkowy las
	local trees = make("Folder", { Parent = deco, Name = "Las" })
	local count = (theme == "forest" or theme == "nordic") and 90 or 40
	for _ = 1, count do
		local x = rng:NextNumber(0, profile.XU)
		local side = rng:NextInteger(0, 1) == 0 and -1 or 1
		local z = side * (W / 2 + rng:NextNumber(16, 24))
		makeTree(trees, profile:ToWorld(x, profile:LandingAt(x) - 1.6, z), rng)
	end
end

function WorldBuilder.BuildArena(venue, world)
	local root = workspace:FindFirstChild("SkiWorld")
	if not root then return end
	local old = root:FindFirstChild("Arena")
	if old then old:Destroy() end

	local profile = HillProfile.Get("ARENA")
	local hill = Config.HillsById.ARENA
	hill.InrunTower = venue.Inrun == "tower"
	hill.Accent = venue.Accent

	-- czyszczenie terenu po poprzednim obiekcie
	local x0 = profile.OriginX + profile.IX[1] * S - 700
	local x1 = 450
	local yTop = profile.OriginY + profile.IY[1] * S + 300
	local yBot = Config.GROUND_Y - 24
	local zc = Config.ARENA_Z
	terrain:FillBlock(CFrame.new((x0 + x1) / 2, (yTop + yBot) / 2, zc), Vector3.new(x1 - x0, yTop - yBot, 440), Enum.Material.Air)
	-- wierzch terenu nieco poniżej wybiegu (teren zaokrągla się do bloków 4 studsów i inaczej przykrywa nogi skoczka)
	terrain:FillBlock(CFrame.new((x0 + x1) / 2, Config.GROUND_TOP - 8, zc), Vector3.new(x1 - x0, 16, 440), Enum.Material.Snow)

	local folder = make("Folder", { Parent = root, Name = "Arena" })
	buildHill(folder, hill)
	decorateArena(venue, profile, folder)

	-- plac areny z podium
	make("Part", {
		Parent = folder, Name = "PlacAreny", Size = Vector3.new(150, 1, 200),
		CFrame = CFrame.new(75, Config.GROUND_Y - 0.3, zc),
		Color = Color3.fromRGB(225, 230, 238), Material = Enum.Material.Snow,
	})
	local podiumBase = CFrame.lookAt(Vector3.new(55, Config.GROUND_Y, zc + 55), Vector3.new(120, Config.GROUND_Y, zc + 55))
	local spots = {}
	for place, d in ipairs({ { 0, 4, Color3.fromRGB(255, 200, 40) }, { 6, 2.8, Color3.fromRGB(200, 205, 215) }, { -6, 2, Color3.fromRGB(205, 130, 70) } }) do
		local cf = podiumBase * CFrame.new(d[1], d[2] / 2, 0)
		local block = make("Part", {
			Parent = folder, Name = "Podium" .. place, Size = Vector3.new(6, d[2], 6), CFrame = cf,
			Color = d[3], Material = Enum.Material.SmoothPlastic,
		})
		signGui(block, Enum.NormalId.Front, { { text = tostring(place), h = 60 } })
		spots[place] = podiumBase * CFrame.new(d[1], d[2] + 3, 0)
	end
	local banner = make("Part", {
		Parent = folder, Size = Vector3.new(26, 7, 0.6), CFrame = podiumBase * CFrame.new(0, 13, 3),
		Color = Color3.fromRGB(20, 30, 60), Material = Enum.Material.SmoothPlastic,
	})
	signGui(banner, Enum.NormalId.Front, {
		{ text = "PUCHAR ŚWIATA", h = 50, color = Color3.fromRGB(255, 210, 60) },
		{ text = venue.Flag .. " " .. venue.Place:upper() .. " • " .. venue.Hill, h = 50 },
	})
	world.ArenaPodium = function()
		return spots
	end
	world.ArenaVenue = venue
end

local function buildWCBoard(parent, pos)
	local board = make("Part", {
		Parent = parent, Name = "TablicaPS", Size = Vector3.new(40, 28, 1.2),
		CFrame = CFrame.lookAt(pos, pos + Vector3.new(-1, 0, 0)),
		Color = Color3.fromRGB(20, 30, 55), Material = Enum.Material.SmoothPlastic,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	gui.Parent = board
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 80)
	title.BackgroundColor3 = Color3.fromRGB(255, 190, 30)
	title.TextColor3 = Color3.fromRGB(20, 20, 30)
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.Text = "🏆 KLASYFIKACJA GENERALNA PŚ"
	title.Parent = gui
	local rows = {}
	for i = 1, 10 do
		local row = Instance.new("TextLabel")
		row.Size = UDim2.new(1, -40, 0, 44)
		row.Position = UDim2.new(0, 20, 0, 90 + (i - 1) * 46)
		row.BackgroundTransparency = i % 2 == 0 and 1 or 0.85
		row.BackgroundColor3 = Color3.new(1, 1, 1)
		row.TextColor3 = i == 1 and Color3.fromRGB(255, 210, 60) or Color3.new(1, 1, 1)
		row.Font = Enum.Font.GothamBold
		row.TextSize = 32
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Text = string.format("  %d.  ---", i)
		row.Parent = gui
		rows[i] = row
	end
	return rows
end

local function buildLobby(root, maxZ)
	local lobby = make("Folder", { Parent = root, Name = "Lobby" })
	local G = Config.GROUND_Y
	-- brukowany plac i ścieżki
	make("Part", {
		Parent = lobby, Name = "Plac", Size = Vector3.new(130, 0.4, 150), CFrame = CFrame.new(85, G + 0.15, 0),
		Color = Color3.fromRGB(150, 155, 165), Material = Enum.Material.Cobblestone,
	})
	for _, z in ipairs({ -285, -95, 95, 285 }) do
		make("Part", {
			Parent = lobby, Size = Vector3.new(40, 0.3, 26), CFrame = CFrame.new(20, G + 0.12, z),
			Color = Color3.fromRGB(150, 150, 155), Material = Enum.Material.Pavement,
		})
	end
	make("Part", {
		Parent = lobby, Name = "DrogaNaArene", Size = Vector3.new(26, 0.3, Config.ARENA_Z - 100 - (maxZ + 80)),
		CFrame = CFrame.new(40, G + 0.12, (Config.ARENA_Z - 100 + maxZ + 80) / 2),
			Color = Color3.fromRGB(150, 150, 155), Material = Enum.Material.Pavement,
	})
	make("Part", {
		Parent = lobby, Size = Vector3.new(170, 1, Config.ARENA_Z - 100 - (maxZ + 80) + 20),
		CFrame = CFrame.new(85, G - 0.3, (Config.ARENA_Z - 100 + maxZ + 80) / 2),
		Color = Color3.fromRGB(235, 240, 248), Material = Enum.Material.Snow,
	})
	local rng = Random.new(2026)
	-- domki: sklep i sklep Robux (otwierają okna po podejściu)
	for _, info in ipairs({ { z = -50, label = "🛒 SKLEP", ui = "Shop" }, { z = 50, label = "💎 SKLEP PREMIUM", ui = "Robux" } }) do
		local model, base = makeHouse(lobby, Vector3.new(112, G, info.z), math.pi / 2, 18, 14, 10, "alps", rng, info.label)
		local sign = make("Part", {
			Parent = model, Size = Vector3.new(12, 3, 0.4), CFrame = base * CFrame.new(0, 12.5, -7.6),
			Color = Color3.fromRGB(20, 30, 55), Material = Enum.Material.SmoothPlastic,
		})
		signGui(sign, Enum.NormalId.Front, { { text = info.label, h = 50, color = Color3.fromRGB(255, 210, 60) } })
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Otwórz"
		prompt.ObjectText = info.label
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 16
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("OpenUI", info.ui)
		prompt.Parent = sign
		CollectionService:AddTag(prompt, "LobbyPrompt")
	end
	-- Centrum Pucharu Świata (ekran z najbliższym konkursem)
	local hall = make("Part", {
		Parent = lobby, Name = "CentrumPS", Size = Vector3.new(28, 20, 40), CFrame = CFrame.new(140, G + 10, 0),
		Color = Color3.fromRGB(235, 236, 240), Material = Enum.Material.Plaster,
	})
	-- przeszklone pasy elewacji
	for _, z in ipairs({ -17, 17 }) do
		make("Part", {
			Parent = lobby, Size = Vector3.new(0.4, 16, 5), CFrame = CFrame.new(125.9, G + 10, z),
			Color = Color3.fromRGB(120, 170, 215), Material = Enum.Material.Glass, Transparency = 0.25,
		})
	end
	make("Part", {
		Parent = lobby, Size = Vector3.new(6, 0.4, 16), CFrame = CFrame.new(123, G + 0.25, 0),
		Color = Color3.fromRGB(150, 30, 40), Material = Enum.Material.Carpet,
	})
	make("Part", {
		Parent = lobby, Size = Vector3.new(30, 1.2, 42), CFrame = CFrame.new(140, G + 20.6, 0),
		Color = Color3.fromRGB(200, 30, 45), Material = Enum.Material.SmoothPlastic,
	})
	local screen = make("Part", {
		Parent = lobby, Name = "EkranPS", Size = Vector3.new(0.6, 14, 30), CFrame = CFrame.new(125.7, G + 11, 0),
		Color = Color3.fromRGB(10, 12, 18), Material = Enum.Material.SmoothPlastic,
	})
	local lines = signGui(screen, Enum.NormalId.Left, {
		{ text = "🏆 PUCHAR ŚWIATA", h = 60, color = Color3.fromRGB(255, 210, 60) },
		{ text = "", h = 56 }, { text = "", h = 44, color = Color3.fromRGB(180, 200, 230) },
		{ text = "", h = 70, color = Color3.fromRGB(110, 235, 140) },
	})
	screen:SetAttribute("Ready", true)
	local hallPrompt = Instance.new("ProximityPrompt")
	hallPrompt.ActionText = "Turnieje"
	hallPrompt.ObjectText = "Centrum Pucharu Świata"
	hallPrompt.HoldDuration = 0
	hallPrompt.MaxActivationDistance = 22
	hallPrompt.RequiresLineOfSight = false
	hallPrompt:SetAttribute("OpenUI", "Tour")
	hallPrompt.Parent = screen
	CollectionService:AddTag(hallPrompt, "LobbyPrompt")
	-- latarnie, flagi i choinka
	for _, pos in ipairs({ { 30, -70 }, { 30, 70 }, { 60, -70 }, { 60, 70 }, { 95, -70 }, { 95, 70 }, { 125, -70 }, { 125, 70 } }) do
		lampPost(lobby, Vector3.new(pos[1], G, pos[2]))
	end
	local Venues = require(ReplicatedStorage.SkiShared.Venues)
	local seen, k = {}, 0
	for _, v in ipairs(Venues.List) do
		if not seen[v.Country] then
			seen[v.Country] = true
			k += 1
			flagPole(lobby, Vector3.new(30 + k * 8, G, -76), v.Accent[1], v.Accent[2])
		end
	end
	local treeBase = Vector3.new(58, G, -32)
	for i = 0, 4 do
		local r = 14 - i * 2.6
		make("Part", {
			Parent = lobby, Shape = Enum.PartType.Ball, Size = Vector3.new(r, r, r),
			CFrame = CFrame.new(treeBase + Vector3.new(0, 4 + i * 3.6, 0)),
			Color = Color3.fromRGB(25, 90 + i * 6, 45), Material = Enum.Material.LeafyGrass, CanCollide = i == 0,
		})
	end
	for i = 1, 26 do
		local a = i * 2.4
		local hgt = 3 + (i % 13) * 1.3
		local rr = 7 - (i % 13) * 0.45
		make("Part", {
			Parent = lobby, Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.7, 0.7),
			CFrame = CFrame.new(treeBase + Vector3.new(math.cos(a) * rr, hgt, math.sin(a) * rr)),
			Color = (i % 3 == 0) and Color3.fromRGB(255, 70, 70) or ((i % 3 == 1) and Color3.fromRGB(255, 210, 80) or Color3.fromRGB(90, 160, 255)),
			Material = Enum.Material.Neon, CanCollide = false,
		})
	end
	make("Part", {
		Parent = lobby, Size = Vector3.new(1.6, 1.6, 1.6), CFrame = CFrame.new(treeBase + Vector3.new(0, 21, 0)) * CFrame.Angles(0, 0, math.rad(45)),
		Color = Color3.fromRGB(255, 220, 60), Material = Enum.Material.Neon, CanCollide = false,
	})
	return buildWCBoard(lobby, Vector3.new(148, G + 36, 0)), lines
end

function WorldBuilder.Build()
	local old = workspace:FindFirstChild("Baseplate")
	if old then
		old:Destroy()
	end
	setupLighting()

	local root = make("Folder", { Parent = workspace, Name = "SkiWorld" })
	local minX, maxZ = 0, 0
	local boards = {}
	for _, hill in ipairs(Config.Hills) do
		local profile = buildHill(root, hill)
		local ix = profile:InrunAt(0)
		minX = math.min(minX, profile.OriginX + ix * S)
		maxZ = math.max(maxZ, math.abs(profile.OriginZ))
		boards[hill.Id] = buildBoard(root, hill, profile)
		task.wait() -- nie blokujemy serwera
	end

	-- podłoże
	local zSize = (Config.ARENA_Z + 260) * 2
	terrain:FillBlock(
		CFrame.new((minX - 300 + 450) / 2, Config.GROUND_TOP - 8, 0),
		Vector3.new(450 - (minX - 300), 16, zSize),
		Enum.Material.Snow
	)

	-- lobby
	make("Part", {
		Parent = root, Name = "Lobby", Size = Vector3.new(170, 1, (maxZ + 90) * 2),
		CFrame = CFrame.new(85, Config.GROUND_Y - 0.3, 0),
		Color = Color3.fromRGB(235, 240, 248), Material = Enum.Material.Snow,
	})
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.CFrame = CFrame.new(80, Config.GROUND_Y + 0.4, 0)
	spawn.Color = Color3.fromRGB(200, 30, 45)
	spawn.Material = Enum.Material.Pavement
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Duration = 0
	spawn.Parent = root

	-- góry w tle
	local mrng = Random.new(77)
	for i = 1, 14 do
		local side = i % 2 == 0 and 1 or -1
		local cx = mrng:NextNumber(minX - 250, 300)
		local cz = side > 0 and mrng:NextNumber(Config.ARENA_Z + 280, Config.ARENA_Z + 520) or -mrng:NextNumber(maxZ + 260, maxZ + 520)
		local r = mrng:NextNumber(140, 230)
		local c = Vector3.new(cx, Config.GROUND_Y - r * 0.35, cz)
		terrain:FillBall(c, r, Enum.Material.Rock)
		terrain:FillBall(c + Vector3.new(0, r * 0.32, 0), r * 0.72, Enum.Material.Snow)
		terrain:FillBall(c + Vector3.new(r * 0.3, r * 0.1, 0), r * 0.55, Enum.Material.Slate)
	end
	for i = 1, 6 do
		local r = mrng:NextNumber(180, 260)
		local c = Vector3.new(minX - 380 - i * 20, Config.GROUND_Y - r * 0.3, (i - 3.5) * 260)
		terrain:FillBall(c, r, Enum.Material.Rock)
		terrain:FillBall(c + Vector3.new(0, r * 0.35, 0), r * 0.7, Enum.Material.Snow)
	end

	-- stanowisko trenera
	local trainerPos = Vector3.new(55, Config.GROUND_Y, 40)
	make("Part", {
		Parent = root, Name = "PlacTrenera", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 22, 22),
		CFrame = CFrame.new(trainerPos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(40, 110, 230), Material = Enum.Material.Rubber,
	})
	local sign = make("Part", {
		Parent = root, Size = Vector3.new(10, 4, 0.6),
		CFrame = CFrame.lookAt(trainerPos + Vector3.new(-6, 9, 0), trainerPos + Vector3.new(10, 9, 0)),
		Color = Color3.fromRGB(20, 30, 55), Material = Enum.Material.SmoothPlastic,
	})
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.Parent = sign
	local st = Instance.new("TextLabel")
	st.Size = UDim2.fromScale(1, 1)
	st.BackgroundTransparency = 1
	st.TextScaled = true
	st.Font = Enum.Font.GothamBlack
	st.TextColor3 = Color3.fromRGB(255, 210, 60)
	st.Text = "🏋 TRENER"
	st.Parent = sg

	local wcRows, hallLines = buildLobby(root, maxZ)

	return { Boards = boards, Screens = screens, WCBoard = wcRows, HallLines = hallLines, TrainerCFrame = CFrame.lookAt(trainerPos + Vector3.new(0, 3.2, 0), Vector3.new(80, Config.GROUND_Y + 3.2, 0)) }
end

return WorldBuilder
