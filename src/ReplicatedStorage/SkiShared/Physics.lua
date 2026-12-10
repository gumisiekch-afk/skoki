--[[
	Physics (ModuleScript)  –  ReplicatedStorage > SkiShared > Physics
	Model fizyczny skoku (metry, sekundy):
	  • rozbieg: grawitacja, tarcie zależne od temperatury śniegu, opór, siła odśrodkowa na łuku
	  • wybicie: prędkość prostopadła zależna od trafienia w próg
	  • lot: siła nośna i opór zależne od kąta natarcia (jak w tunelu aerodynamicznym),
	    przeciągnięcie przy zbyt dużym kącie, gęstość powietrza z temperatury,
	    wiatr zmieniający prędkość względem powietrza
	Model dostrojony symulacją do realnych prędkości i odległości.
]]

local Config = require(script.Parent:WaitForChild("Config"))
local HillProfile = require(script.Parent:WaitForChild("HillProfile"))

local P = Config.Physics
local Physics = {}

local function smooth(u)
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

---------------------------------------------------------------------
-- POWIETRZE I ŚNIEG
---------------------------------------------------------------------
function Physics.AirDensity(tempC)
	return P.AIR_PRESSURE / (287.05 * (273.15 + (tempC or -5)))
end

-- tarcie: najszybszy śnieg ok. -6°C, wolniejszy bardzo zimny i mokry
function Physics.SnowMu(baseMu, tempC)
	return baseMu * (1 + 0.012 * math.abs((tempC or -6) + 6))
end

---------------------------------------------------------------------
-- ROZBIEG
---------------------------------------------------------------------
function Physics.InrunStep(profile, state, dt, mu, rho)
	local phi = profile:InrunAngle(state.s)
	local kap = profile:InrunCurvature(state.s)
	local v = state.v
	local acc = P.G * math.sin(phi)
		- mu * (P.G * math.cos(phi) + v * v * kap)
		- 0.5 * (rho or P.RHO) * P.INRUN_CDA / P.MASS * v * v
	state.v = math.max(0, v + acc * dt)
	state.s += state.v * dt
end

function Physics.SimInrun(profile, mu, startS, rho)
	local st = { s = startS or 0, v = 0 }
	local t = 0
	while st.s < profile.InrunLength and t < 60 do
		Physics.InrunStep(profile, st, P.DT, mu, rho)
		t += P.DT
	end
	return st.v, t
end

---------------------------------------------------------------------
-- WYBICIE
---------------------------------------------------------------------
-- jakość wybicia z czasu naciśnięcia (sekundy PRZED progiem; ujemne = po progu)
function Physics.TakeoffQuality(timeBeforeEdge, window)
	return math.clamp(1 - math.abs(timeBeforeEdge - P.IDEAL_PRESS) / (window or P.PRESS_WINDOW), 0, 1)
end

function Physics.TakeoffDirs(profile)
	local g = profile.InGamma
	local dx, dy = math.cos(g), -math.sin(g) -- kierunek progu
	local nx, ny = math.sin(g), math.cos(g)  -- prostopadle w górę
	return dx, dy, nx, ny
end

function Physics.TakeoffVelocity(profile, v, q, passiveOnly, pushMul)
	local dx, dy, nx, ny = Physics.TakeoffDirs(profile)
	local vp = P.VP0 + (passiveOnly and 0 or P.VP1 * q * (pushMul or 1))
	return v * dx + vp * nx, v * dy + vp * ny
end

---------------------------------------------------------------------
-- LOT
---------------------------------------------------------------------
-- docelowy kąt natarcia (stopnie) z pochylenia 0..1
function Physics.TargetAlpha(lean, landingPrep)
	if landingPrep then
		return 52
	end
	return P.ALPHA_MAX - P.ALPHA_RANGE * lean
end

-- powierzchnie siły nośnej i oporu (m^2) dla kąta natarcia alfa
function Physics.LiftDrag(alpha)
	local L = math.max(0, P.AERO_K1 * (alpha - 4))
	local D = P.AERO_D0 + P.AERO_K2 * alpha * alpha
	if alpha > P.STALL_ALPHA then
		L *= math.max(P.STALL_MIN, 1 - (alpha - P.STALL_ALPHA) / P.STALL_WIDTH)
	end
	return L, D
end

-- jeden krok lotu; st = {x, y, vx, vy, t, alpha}; wind > 0 = wiatr pod narty
function Physics.FlightStep(st, dt, lean, balance, landingPrep, wind, stats, rho)
	local target = Physics.TargetAlpha(lean, landingPrep)
	st.alpha = (st.alpha or 45) + (target - (st.alpha or 45)) * math.min(1, dt / P.ALPHA_TAU)
	local L, D = Physics.LiftDrag(st.alpha)
	local ramp = smooth(st.t / 0.7) * 0.75 + 0.25 -- przejście z pozycji wybicia do lotu
	L *= ramp * stats.Lift * (1 + P.WIND_LIFT * wind)
	D = (D * ramp + 0.6 * (1 - ramp)) * stats.Drag
	if balance and balance ~= 0 then
		L *= (1 - 0.35 * balance * balance)
		D *= (1 + 0.30 * balance * balance)
	end
	if landingPrep then
		L *= 0.75
		D *= 1.15
	end
	local rx, ry = st.vx + wind * P.WIND_EFFECT, st.vy
	local v = math.sqrt(rx * rx + ry * ry)
	local k = 0.5 * (rho or P.RHO) / P.MASS
	local ax = -k * D * v * rx + k * L * v * (-ry)
	local ay = -k * D * v * ry + k * L * v * rx - P.G
	st.vx += ax * dt
	st.vy += ay * dt
	st.x += st.vx * dt
	st.y += st.vy * dt
	st.t += dt
end

-- prędkość prostopadła do zeskoku w chwili lądowania
function Physics.ImpactVelocities(vx, vy, theta)
	local tx, ty = math.cos(theta), -math.sin(theta)
	local vpar = vx * tx + vy * ty
	local vperp = math.abs(-vx * ty + vy * tx)
	return vpar, vperp
end

---------------------------------------------------------------------
-- SYMULACJA SKOKU (serwer: ochrona przed oszustwami i wybór belki przez jury)
---------------------------------------------------------------------
function Physics.SimulateJump(hillId, stats, wind, q, lean, gate, tempC)
	local profile = HillProfile.Get(hillId)
	local rho = Physics.AirDensity(tempC)
	local mu = Physics.SnowMu(stats.Mu, tempC)
	local v0 = Physics.SimInrun(profile, mu, profile:GateS(gate), rho)
	local vx, vy = Physics.TakeoffVelocity(profile, v0, q, false, stats.PushMul)
	local st = { x = 0, y = 0, vx = vx, vy = vy, t = 0, alpha = 45 }
	while st.t < 30 do
		Physics.FlightStep(st, P.DT, lean, 0, false, wind, stats, rho)
		local hy = profile:LandingAt(st.x)
		if st.y <= hy then
			break
		end
	end
	local _, _, arc = profile:LandingAt(st.x)
	return arc, st.t, v0
end

function Physics.MaxDistance(hillId, stats, wind, gate, tempC)
	local best = 0
	for _, lean in ipairs({ 0.5, 0.55, 0.6, 0.65, 0.7, 0.8 }) do
		local d = Physics.SimulateJump(hillId, stats, wind, 1, lean, gate, tempC)
		if d > best then
			best = d
		end
	end
	return best
end

return Physics
