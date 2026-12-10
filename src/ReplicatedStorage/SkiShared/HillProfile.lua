--[[
	HillProfile (ModuleScript)  –  ReplicatedStorage > SkiShared > HillProfile
	Matematyczny profil skoczni (rozbieg + zeskok) w metrach oraz położenie w świecie.
	Ten sam moduł używa serwer (budowa świata, walidacja) i klient (symulacja skoku),
	więc obie strony zawsze widzą identyczną skocznię.
]]

local Config = require(script.Parent:WaitForChild("Config"))

local HillProfile = {}
HillProfile.__index = HillProfile

local DS = 0.25 -- rozdzielczość profilu (m)
local cache = {}

local function smooth(u)
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

local function buildLanding(h, xk)
	local xp, xl, xu = h.XP * xk, h.XL * xk, h.XU * xk
	local b0, b = math.rad(h.Beta0), math.rad(h.Beta)
	local ys, ths, arcs = {}, {}, {}
	local x, y, arc = 0, -h.S, 0
	local xend = xu + Config.OUTRUN_LENGTH
	local i = 0
	while x <= xend + 1e-6 do
		local th
		if x < xp then
			th = b0 + (b - b0) * smooth(x / xp)
		elseif x < xl then
			th = b
		elseif x < xu then
			th = b * (1 - smooth((x - xl) / (xu - xl)))
		else
			th = 0
		end
		i += 1
		ys[i], ths[i], arcs[i] = y, th, arc
		y -= math.tan(th) * DS
		arc += DS / math.cos(th)
		x += DS
	end
	return ys, ths, arcs, xu
end

-- usuwa profil z pamięci (np. gdy arena zmienia obiekt)
function HillProfile.Invalidate(hillId)
	cache[hillId] = nil
end

function HillProfile.Get(hillId)
	if cache[hillId] then
		return cache[hillId]
	end
	local h = Config.HillsById[hillId]
	assert(h, "Nieznana skocznia: " .. tostring(hillId))

	local self = setmetatable({}, HillProfile)
	self.Hill = h

	-- ZESKOK: dobieramy xK tak, aby długość łuku do punktu K wynosiła dokładnie K
	local xk = h.K * 0.85
	local ys, ths, arcs, xu
	for _ = 1, 40 do
		ys, ths, arcs, xu = buildLanding(h, xk)
		local newxk = xk
		for i = 1, #arcs do
			if arcs[i] >= h.K then
				newxk = (i - 1) * DS
				break
			end
		end
		if math.abs(newxk - xk) < 0.01 then
			break
		end
		xk = newxk
	end
	self.LY, self.LTh, self.LArc = ys, ths, arcs
	self.LN = #ys
	self.XU = xu
	self.EndX = (self.LN - 1) * DS
	self.KX = self:XAtArc(h.K)
	self.HSX = self:XAtArc(h.HS)

	-- ROZBIEG: odcinek prosty (Alpha) -> łuk (R1) -> próg (Gamma)
	-- odcinek prosty jest wydłużony o miejsce na belki powyżej belki bazowej
	local GC = Config.Gates
	self.E1 = h.E1 + (GC.Count - GC.Base) * GC.Spacing
	local a, g = math.rad(h.Alpha), math.rad(h.Gamma)
	self.InAlpha, self.InGamma = a, g
	self.InArcLen = h.R1 * (a - g)
	self.InrunLength = self.E1 + self.InArcLen + h.T
	local n = math.ceil(self.InrunLength / DS)
	local dsE = self.InrunLength / n
	self.InDS = dsE
	local xs, yss = { 0 }, { 0 }
	for i = 1, n do
		local s = (i - 0.5) * dsE
		local phi = self:InrunAngle(s)
		xs[i + 1] = xs[i] + math.cos(phi) * dsE
		yss[i + 1] = yss[i] - math.sin(phi) * dsE
	end
	local ox, oy = xs[n + 1], yss[n + 1]
	for i = 1, n + 1 do
		xs[i] -= ox
		yss[i] -= oy
	end
	self.IX, self.IY, self.IN = xs, yss, n + 1

	-- POŁOŻENIE W ŚWIECIE: koniec wybiegu ląduje na X = 0, na wysokości GROUND_Y
	local S = Config.SCALE
	self.OriginX = -self.EndX * S
	self.OriginY = Config.GROUND_Y - ys[#ys] * S
	if h.IsArena then
		self.OriginZ = Config.ARENA_Z
	else
		self.OriginZ = (h.Order - (#Config.Hills + 1) / 2) * Config.HILL_SPACING
	end

	cache[hillId] = self
	return self
end

-- kąt nachylenia rozbiegu (rad, w dół) dla drogi s od belki startowej
function HillProfile:InrunAngle(s)
	local h = self.Hill
	if s < self.E1 then
		return self.InAlpha
	elseif s < self.E1 + self.InArcLen then
		return self.InAlpha - (s - self.E1) / h.R1
	end
	return self.InGamma
end

function HillProfile:InrunCurvature(s)
	local h = self.Hill
	if s >= self.E1 and s < self.E1 + self.InArcLen then
		return 1 / h.R1
	end
	return 0
end

-- pozycja startowa (droga od góry rozbiegu) dla danej belki
function HillProfile:GateS(gate)
	local GC = Config.Gates
	gate = math.clamp(math.floor(gate or GC.Base), 1, GC.Count)
	return (GC.Count - gate) * GC.Spacing
end

-- pozycja (x, y) i kąt na rozbiegu
function HillProfile:InrunAt(s)
	s = math.clamp(s, 0, self.InrunLength)
	local f = s / self.InDS
	local i = math.floor(f) + 1
	if i >= self.IN then
		return self.IX[self.IN], self.IY[self.IN], self:InrunAngle(s)
	end
	local t = f - (i - 1)
	local x = self.IX[i] + (self.IX[i + 1] - self.IX[i]) * t
	local y = self.IY[i] + (self.IY[i + 1] - self.IY[i]) * t
	return x, y, self:InrunAngle(s)
end

-- wysokość zeskoku, kąt nachylenia (rad) i długość łuku od progu dla danego x
function HillProfile:LandingAt(x)
	if x <= 0 then
		return self.LY[1], self.LTh[1], 0
	end
	local f = x / DS
	local i = math.floor(f) + 1
	if i >= self.LN then
		local extra = x - self.EndX
		return self.LY[self.LN], 0, self.LArc[self.LN] + extra
	end
	local t = f - (i - 1)
	local y = self.LY[i] + (self.LY[i + 1] - self.LY[i]) * t
	local th = self.LTh[i] + (self.LTh[i + 1] - self.LTh[i]) * t
	local arc = self.LArc[i] + (self.LArc[i + 1] - self.LArc[i]) * t
	return y, th, arc
end

function HillProfile:XAtArc(arc)
	for i = 2, self.LN do
		if self.LArc[i] >= arc then
			local a0, a1 = self.LArc[i - 1], self.LArc[i]
			local t = (arc - a0) / math.max(a1 - a0, 1e-6)
			return (i - 2 + t) * DS
		end
	end
	return self.EndX
end

-- metry profilu -> Vector3 w świecie
function HillProfile:ToWorld(x, y, zOffset)
	local S = Config.SCALE
	return Vector3.new(self.OriginX + x * S, self.OriginY + y * S, self.OriginZ + (zOffset or 0) * S)
end

return HillProfile
