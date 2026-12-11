--[[
	Replay (ModuleScript)  –  StarterPlayerScripts > SkiClient > Replay
	Filmowa powtórka po skoku: nagrywa ruch skoczka, a potem odtwarza go na kopii
	postaci w 3 ujęciach (wybicie w zwolnionym tempie, lot, lądowanie).
	Można pominąć spacją / kliknięciem / przyciskiem POMIŃ.
]]

local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Config"))
local Poses = require(script.Parent:WaitForChild("Poses"))
local S = Config.SCALE

local Replay = {}

-- nagrywanie: jedna klatka co ok. 1/40 s
function Replay.NewRecorder()
	return { frames = {}, last = 0 }
end

function Replay.Record(rec, t, phase, hrpCF, c0L, c0R, pose)
	if t - rec.last < 0.025 then return end
	rec.last = t
	table.insert(rec.frames, { t = t, phase = phase, cf = hrpCF, l = c0L, r = c0R, pose = pose })
	if #rec.frames > 900 then
		table.remove(rec.frames, 1)
	end
end

local function findIndex(frames, pred)
	for i, f in ipairs(frames) do
		if pred(f) then return i end
	end
	return nil
end

local function sample(frames, t)
	-- liniowa interpolacja pozycji między klatkami
	local n = #frames
	if t <= frames[1].t then return frames[1], frames[1], 0 end
	if t >= frames[n].t then return frames[n], frames[n], 0 end
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if frames[mid].t <= t then lo = mid else hi = mid end
	end
	local a, b = frames[lo], frames[hi]
	return a, b, (t - a.t) / math.max(b.t - a.t, 1e-4)
end

-- odtwarza powtórkę; blokuje do końca (albo pominięcia)
-- opts = { char, profile, ui, landX }
function Replay.Play(rec, opts)
	local frames = rec.frames
	if #frames < 20 then return end
	local iTake = findIndex(frames, function(f) return f.phase == "flight" end)
	local iLand = findIndex(frames, function(f) return f.phase == "outrun" or f.phase == "fallen" end)
	if not iTake or not iLand then return end

	local char = opts.char
	char.Archivable = true
	local ok, clone = pcall(function()
		return char:Clone()
	end)
	char.Archivable = false
	if not ok or not clone then return end

	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ProximityPrompt") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CollisionGroup = "Skoczkowie"
			d.LocalTransparencyModifier = 0
		end
	end
	local hum = clone:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.PlatformStand = true
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then animator:Destroy() end
	end
	local motors = Poses.Collect(clone)
	local root = clone:FindFirstChild("HumanoidRootPart")
	if not root then
		clone:Destroy()
		return
	end
	root.Anchored = true
	local wL, wR
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("Weld") and d.Name == "SkiWeldL" then wL = d end
		if d:IsA("Weld") and d.Name == "SkiWeldP" then wR = d end
	end
	clone.Name = "Powtorka"
	clone.Parent = workspace

	-- ukryj prawdziwą postać na czas powtórki
	local hidden = {}
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") then
			hidden[d] = d.LocalTransparencyModifier
			d.LocalTransparencyModifier = 1
		end
	end

	local skip = false
	ContextActionService:BindActionAtPriority("SkiSkip", function(_, state)
		if state == Enum.UserInputState.Begin then
			skip = true
		end
		return Enum.ContextActionResult.Sink
	end, true, 3100, Enum.KeyCode.Space, Enum.KeyCode.ButtonA, Enum.KeyCode.Return, Enum.UserInputType.MouseButton1)
	ContextActionService:SetTitle("SkiSkip", "POMIŃ")
	ContextActionService:SetPosition("SkiSkip", UDim2.new(1, -170, 1, -170))

	opts.ui.ReplayOverlay(true)

	local profile = opts.profile
	local tTake, tLand = frames[iTake].t, frames[iLand].t
	local tEnd = frames[#frames].t
	local landX = opts.landX or 0
	local landY = profile:LandingAt(landX)

	-- ujęcia: { od, do, prędkość, kamera(pozycjaKlonu) -> CFrame }
	local shots = {
		{
			from = math.max(frames[1].t, tTake - 0.9), to = math.min(tTake + 1.1, tLand), speed = 0.4,
			cam = function()
				local eye = profile:ToWorld(4, 2.5, Config.LANDING_WIDTH * 0.35)
				return CFrame.lookAt(eye, root.Position)
			end,
		},
		{
			from = math.min(tTake + 1.1, tLand), to = math.max(tLand - 0.7, tTake + 1.1), speed = 1.0,
			cam = function()
				local p = root.Position
				return CFrame.lookAt(p + Vector3.new(-6 * S, 3.5 * S, -7 * S), p + Vector3.new(4 * S, -1 * S, 0))
			end,
		},
		{
			from = math.max(tLand - 0.7, tTake), to = math.min(tLand + 1.4, tEnd), speed = 0.35,
			cam = function()
				local eye = profile:ToWorld(landX + 9, landY + 1.5, -Config.LANDING_WIDTH * 0.3)
				return CFrame.lookAt(eye, root.Position)
			end,
		},
	}

	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 60

	for _, shot in ipairs(shots) do
		if skip then break end
		local dur = (shot.to - shot.from) / shot.speed
		if dur > 4.5 then
			shot.speed = (shot.to - shot.from) / 4.5
		end
		local t = shot.from
		while t < shot.to and not skip do
			local dt = RunService.RenderStepped:Wait()
			t += dt * shot.speed
			local a, b, f = sample(frames, t)
			root.CFrame = a.cf:Lerp(b.cf, f)
			if wL and a.l then wL.C0 = a.l:Lerp(b.l, f) end
			if wR and a.r then wR.C0 = a.r:Lerp(b.r, f) end
			if motors then
				if a.pose and b.pose then
					Poses.Apply(motors, Poses.Approach(a.pose, b.pose, f))
				elseif a.pose then
					Poses.Apply(motors, a.pose)
				else
					Poses.Reset(motors)
				end
			end
			cam.CFrame = shot.cam()
		end
	end

	ContextActionService:UnbindAction("SkiSkip")
	opts.ui.ReplayOverlay(false)
	cam.FieldOfView = 70
	clone:Destroy()
	for d, v in pairs(hidden) do
		if d.Parent then
			d.LocalTransparencyModifier = v
		end
	end
end

---------------------------------------------------------------------
-- DUCH REKORDU: półprzezroczysta kopia skoczka odtwarzająca najlepszy skok z tej sesji
-- (tylko lokalnie, u gracza). frames = klatki z Replay.NewRecorder.
---------------------------------------------------------------------
function Replay.NewGhost(char, frames)
	if not char or not frames or #frames < 20 then return nil end
	-- czas liczony od pierwszej klatki rozbiegu
	local t0
	for _, f in ipairs(frames) do
		if f.phase == "inrun" then
			t0 = f.t
			break
		end
	end
	if not t0 then return nil end
	char.Archivable = true
	local ok, clone = pcall(function()
		return char:Clone()
	end)
	char.Archivable = false
	if not ok or not clone then return nil end
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ProximityPrompt") or d:IsA("Sound") or d:IsA("BillboardGui") or d:IsA("SurfaceGui") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			d.CollisionGroup = "Skoczkowie"
			d.LocalTransparencyModifier = 0
			if d.Transparency < 1 then
				d.Transparency = 1 - (1 - d.Transparency) * 0.4
			end
		elseif d:IsA("Decal") then
			d.Transparency = 0.6
		end
	end
	local hum = clone:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.PlatformStand = true
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then animator:Destroy() end
	end
	local root = clone:FindFirstChild("HumanoidRootPart")
	if not root then
		clone:Destroy()
		return nil
	end
	root.Anchored = true
	local wL, wR
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("Weld") and d.Name == "SkiWeldL" then wL = d end
		if d:IsA("Weld") and d.Name == "SkiWeldP" then wR = d end
	end
	local hl = Instance.new("Highlight")
	hl.FillColor = Color3.fromRGB(120, 210, 255)
	hl.OutlineColor = Color3.fromRGB(200, 240, 255)
	hl.FillTransparency = 0.75
	hl.OutlineTransparency = 0.35
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = clone
	clone.Name = "DuchRekordu"
	local motors = Poses.Collect(clone)
	root.CFrame = frames[1].cf
	clone.Parent = workspace

	local ghost = {}
	function ghost.Update(_, tSinceInrun)
		if not clone.Parent then return end
		local a, b, f = sample(frames, t0 + tSinceInrun)
		root.CFrame = a.cf:Lerp(b.cf, f)
		if wL and a.l and b.l then wL.C0 = a.l:Lerp(b.l, f) end
		if wR and a.r and b.r then wR.C0 = a.r:Lerp(b.r, f) end
		if motors then
			if a.pose and b.pose then
				Poses.Apply(motors, Poses.Approach(a.pose, b.pose, f))
			elseif a.pose then
				Poses.Apply(motors, a.pose)
			end
		end
	end
	function ghost.Destroy()
		clone:Destroy()
	end
	return ghost
end

return Replay
