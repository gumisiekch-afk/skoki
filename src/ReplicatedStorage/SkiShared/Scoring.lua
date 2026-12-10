--[[
	Scoring (ModuleScript)  –  ReplicatedStorage > SkiShared > Scoring
	Punktacja wzorowana na przepisach FIS:
	  punkty za odległość + noty 5 sędziów (najwyższa i najniższa odrzucone)
	  + rekompensata za wiatr.
]]

local Config = require(script.Parent:WaitForChild("Config"))

local Scoring = {}

local function roundHalf(v)
	return math.floor(v * 2 + 0.5) / 2
end

local function round1(v)
	return math.floor(v * 10 + 0.5) / 10
end

Scoring.LandingNames = {
	telemark = "Telemark",
	two = "Lądowanie na dwie nogi",
	hand = "Podpórka",
	fall = "Upadek",
}

local LANDING_DEDUCTION = { telemark = 0, two = 2.0, hand = 6.0, fall = 10.0 }

-- jump = { distance, landing, takeoffQ, balAvg, balMax, wind }
function Scoring.Compute(hill, jump, rng)
	rng = rng or Random.new()
	local dist = math.floor(jump.distance * 2) / 2 -- FIS: zaokrąglenie w dół do 0.5 m
	local distPts = math.max(0, hill.BasePoints + (dist - hill.K) * hill.MeterValue)

	local wind = jump.wind or 0
	local windComp
	if wind >= 0 then
		windComp = -wind * hill.WindFactor
	else
		windComp = -wind * hill.WindFactor * 1.21
	end
	windComp = round1(windComp)

	-- rekompensata za belkę: niższa belka = punkty dodatnie, wyższa = ujemne
	local gate = jump.gate or Config.Gates.Base
	local gateComp = round1((Config.Gates.Base - gate) * (hill.GateFactor or 0))

	local deduction = (1 - math.clamp(jump.takeoffQ or 0, 0, 1)) * 1.5
		+ math.clamp(jump.balAvg or 0, 0, 1) * 3.5
		+ ((jump.balMax or 0) > 0.7 and 1 or 0)
		+ (LANDING_DEDUCTION[jump.landing] or 2)

	local judges = {}
	for i = 1, 5 do
		local note = roundHalf(20 - deduction + rng:NextInteger(-1, 1) * 0.5)
		judges[i] = { Note = math.clamp(note, 0, 20), Dropped = false }
	end
	-- odrzucamy najwyższą i najniższą notę
	local hi, lo = 1, 1
	for i = 2, 5 do
		if judges[i].Note > judges[hi].Note then hi = i end
		if judges[i].Note < judges[lo].Note then lo = i end
	end
	if hi == lo then lo = (hi % 5) + 1 end
	judges[hi].Dropped = true
	judges[lo].Dropped = true
	local style = 0
	for _, j in ipairs(judges) do
		if not j.Dropped then
			style += j.Note
		end
	end

	local total = round1(math.max(0, distPts + style + windComp + gateComp))
	return {
		Distance = dist,
		DistancePoints = round1(distPts),
		WindComp = windComp,
		GateComp = gateComp,
		Gate = gate,
		Judges = judges,
		StylePoints = style,
		Total = total,
		Landing = jump.landing,
		LandingName = Scoring.LandingNames[jump.landing] or "?",
	}
end

return Scoring
