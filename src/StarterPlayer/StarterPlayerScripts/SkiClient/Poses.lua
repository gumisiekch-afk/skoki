--[[
	Poses (ModuleScript)  –  StarterPlayerScripts > SkiClient > Poses
	Proceduralna animacja skoczka (postać R15): ustawia stawy (Motor6D.Transform)
	w pozycje: siedzenie na belce, pozycja najazdowa, wybicie, sylwetka w locie
	(ręce wzdłuż ciała), telemark, lądowanie, radość po skoku.
	Dla postaci R6 moduł nic nie robi (używane jest samo pochylenie ciała).
]]

local Poses = {}

local JOINT_PARTS = {
	Waist = "UpperTorso", Neck = "Head",
	LeftHip = "LeftUpperLeg", LeftKnee = "LeftLowerLeg", LeftAnkle = "LeftFoot",
	RightHip = "RightUpperLeg", RightKnee = "RightLowerLeg", RightAnkle = "RightFoot",
	LeftShoulder = "LeftUpperArm", LeftElbow = "LeftLowerArm", LeftWrist = "LeftHand",
	RightShoulder = "RightUpperArm", RightElbow = "RightLowerArm", RightWrist = "RightHand",
}

local function A(x, y, z)
	return CFrame.Angles(x or 0, y or 0, z or 0)
end

-- kąty w radianach: dodatni X przy biodrze = noga do przodu, ujemny X w kolanie = zgięcie
Poses.Library = {
	stand = {},
	gate = {
		Waist = A(-0.35), Neck = A(0.3),
		LeftHip = A(1.25), RightHip = A(1.25), LeftKnee = A(-1.45), RightKnee = A(-1.45),
		LeftShoulder = A(0.5, 0, -0.15), RightShoulder = A(0.5, 0, 0.15),
		LeftElbow = A(0.6), RightElbow = A(0.6),
	},
	crouch = {
		Waist = A(-0.6), Neck = A(0.55),
		LeftHip = A(1.4), RightHip = A(1.4), LeftKnee = A(-1.8), RightKnee = A(-1.8),
		LeftAnkle = A(0.45), RightAnkle = A(0.45),
		LeftShoulder = A(-0.35, 0, -0.08), RightShoulder = A(-0.35, 0, 0.08),
		LeftElbow = A(0.15), RightElbow = A(0.15),
	},
	takeoff = {
		Waist = A(-0.25), Neck = A(0.4),
		LeftHip = A(0.45), RightHip = A(0.45), LeftKnee = A(-0.45), RightKnee = A(-0.45),
		LeftShoulder = A(-0.7, 0, -0.1), RightShoulder = A(-0.7, 0, 0.1),
	},
	flight = {
		Waist = A(0.05), Neck = A(0.75),
		LeftHip = A(0.12, 0, -0.1), RightHip = A(0.12, 0, 0.1),
		LeftKnee = A(-0.05), RightKnee = A(-0.05),
		LeftAnkle = A(0.35), RightAnkle = A(0.35),
		LeftShoulder = A(-0.25, 0, -0.32), RightShoulder = A(-0.25, 0, 0.32),
		LeftWrist = A(0, 0, 0.2), RightWrist = A(0, 0, -0.2),
	},
	telemark = {
		Waist = A(-0.25), Neck = A(0.2),
		LeftHip = A(0.75), LeftKnee = A(-1.0), LeftAnkle = A(0.25),
		RightHip = A(-0.45), RightKnee = A(-1.05), RightAnkle = A(0.6),
		LeftShoulder = A(0.15, 0, -1.25), RightShoulder = A(0.15, 0, 1.25),
		LeftElbow = A(0.2), RightElbow = A(0.2),
	},
	land = {
		Waist = A(-0.35), Neck = A(0.3),
		LeftHip = A(0.8), RightHip = A(0.8), LeftKnee = A(-1.2), RightKnee = A(-1.2),
		LeftAnkle = A(0.35), RightAnkle = A(0.35),
		LeftShoulder = A(0.3, 0, -0.7), RightShoulder = A(0.3, 0, 0.7),
	},
	-- moment uderzenia o zeskok: głęboka amortyzacja w kolanach, ręce do przodu i na boki
	absorb = {
		Waist = A(-0.6), Neck = A(0.5),
		LeftHip = A(1.3, 0, -0.04), RightHip = A(1.3, 0, 0.04), LeftKnee = A(-1.8), RightKnee = A(-1.8),
		LeftAnkle = A(0.55), RightAnkle = A(0.55),
		LeftShoulder = A(0.7, 0, -0.95), RightShoulder = A(0.7, 0, 0.95),
		LeftElbow = A(0.35), RightElbow = A(0.35),
	},
	-- głęboki telemark tuż po kontakcie (potem skoczek się lekko podnosi)
	telemarkDeep = {
		Waist = A(-0.4), Neck = A(0.35),
		LeftHip = A(1.0), LeftKnee = A(-1.35), LeftAnkle = A(0.35),
		RightHip = A(-0.55), RightKnee = A(-1.4), RightAnkle = A(0.75),
		LeftShoulder = A(0.35, 0, -1.15), RightShoulder = A(0.35, 0, 1.15),
		LeftElbow = A(0.25), RightElbow = A(0.25),
	},
	-- jazda po wybiegu: lekko ugięte nogi, ręce opuszczane
	outrun = {
		Waist = A(-0.2), Neck = A(0.2),
		LeftHip = A(0.45), RightHip = A(0.45), LeftKnee = A(-0.7), RightKnee = A(-0.7),
		LeftAnkle = A(0.25), RightAnkle = A(0.25),
		LeftShoulder = A(0.15, 0, -0.45), RightShoulder = A(0.15, 0, 0.45),
		LeftElbow = A(0.2), RightElbow = A(0.2),
	},
	-- hamowanie pługiem: szeroko rozstawione nogi, kolana do środka
	brake = {
		Waist = A(-0.3), Neck = A(0.3),
		LeftHip = A(0.6, 0, -0.22), RightHip = A(0.6, 0, 0.22), LeftKnee = A(-0.85, 0, 0.1), RightKnee = A(-0.85, 0, -0.1),
		LeftAnkle = A(0.3, 0, 0.15), RightAnkle = A(0.3, 0, -0.15),
		LeftShoulder = A(0.25, 0, -0.6), RightShoulder = A(0.25, 0, 0.6),
		LeftElbow = A(0.3), RightElbow = A(0.3),
	},
	-- hamowanie bokiem (jak hokejowe zatrzymanie): biodra skręcone, mocne pochylenie
	hockeyStop = {
		Waist = A(-0.3, -0.45, 0), Neck = A(0.25, 0.35, 0),
		LeftHip = A(0.75, 0, -0.12), RightHip = A(0.75, 0, 0.12), LeftKnee = A(-1.05), RightKnee = A(-1.05),
		LeftAnkle = A(0.35), RightAnkle = A(0.35),
		LeftShoulder = A(0.4, 0, -0.85), RightShoulder = A(0.4, 0, 0.85),
		LeftElbow = A(0.3), RightElbow = A(0.3),
	},
	-- radość z machaniem jedną ręką do kibiców
	wave = {
		Waist = A(0.05), Neck = A(0.2),
		LeftHip = A(0.15), RightHip = A(0.15), LeftKnee = A(-0.25), RightKnee = A(-0.25),
		LeftShoulder = A(0.1, 0, -0.25), RightShoulder = A(2.7, 0, 0.5),
		RightElbow = A(0.5),
	},
	wave2 = {
		Waist = A(0.05), Neck = A(0.2),
		LeftHip = A(0.15), RightHip = A(0.15), LeftKnee = A(-0.25), RightKnee = A(-0.25),
		LeftShoulder = A(0.1, 0, -0.25), RightShoulder = A(2.7, 0, 0.05),
		RightElbow = A(0.9),
	},
	-- zawód po słabym skoku: głowa w dół, ręce opuszczone
	disappointed = {
		Waist = A(-0.2), Neck = A(-0.45),
		LeftHip = A(0.2), RightHip = A(0.2), LeftKnee = A(-0.3), RightKnee = A(-0.3),
		LeftShoulder = A(0.05, 0, -0.08), RightShoulder = A(0.05, 0, 0.08),
	},
	-- cieszynki (kosmetyka)
	muscle = {
		Waist = A(0.05), Neck = A(0.15),
		LeftHip = A(0.1, 0, -0.12), RightHip = A(0.1, 0, 0.12), LeftKnee = A(-0.15), RightKnee = A(-0.15),
		LeftShoulder = A(0, 0, -1.5), RightShoulder = A(0, 0, 1.5), LeftElbow = A(1.6), RightElbow = A(1.6),
	},
	muscle2 = {
		Waist = A(0.1), Neck = A(0.25),
		LeftHip = A(0.1, 0, -0.12), RightHip = A(0.1, 0, 0.12), LeftKnee = A(-0.15), RightKnee = A(-0.15),
		LeftShoulder = A(0, 0, -1.4), RightShoulder = A(0, 0, 1.4), LeftElbow = A(2.0), RightElbow = A(2.0),
	},
	eagle = {
		Waist = A(0.1), Neck = A(0.35),
		LeftHip = A(0.05, 0, -0.08), RightHip = A(0.05, 0, 0.08),
		LeftShoulder = A(0, 0, -1.55), RightShoulder = A(0, 0, 1.55),
	},
	dance1 = {
		Waist = A(0, 0.35, 0.12), Neck = A(0.1, -0.2, 0),
		LeftHip = A(0.5), RightHip = A(-0.1), LeftKnee = A(-0.8), RightKnee = A(-0.1),
		LeftShoulder = A(2.4, 0, -0.4), RightShoulder = A(0.3, 0, 0.5), LeftElbow = A(0.4), RightElbow = A(1.2),
	},
	dance2 = {
		Waist = A(0, -0.35, -0.12), Neck = A(0.1, 0.2, 0),
		LeftHip = A(-0.1), RightHip = A(0.5), LeftKnee = A(-0.1), RightKnee = A(-0.8),
		LeftShoulder = A(0.3, 0, -0.5), RightShoulder = A(2.4, 0, 0.4), LeftElbow = A(1.2), RightElbow = A(0.4),
	},
	celebrate2 = {
		Waist = A(0.15), Neck = A(0.35),
		LeftHip = A(0.2), RightHip = A(0.2), LeftKnee = A(-0.35), RightKnee = A(-0.35),
		LeftShoulder = A(2.6, 0, -0.65), RightShoulder = A(2.6, 0, 0.65),
		LeftElbow = A(0.6), RightElbow = A(0.6),
	},
	celebrate = {
		Waist = A(0.1), Neck = A(0.25),
		LeftHip = A(0.2), RightHip = A(0.2), LeftKnee = A(-0.3), RightKnee = A(-0.3),
		LeftShoulder = A(2.9, 0, -0.35), RightShoulder = A(2.9, 0, 0.35),
		LeftElbow = A(0.3), RightElbow = A(0.3),
	},
}

-- zbiera stawy postaci; zwraca nil dla R6
function Poses.Collect(char)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.RigType ~= Enum.HumanoidRigType.R15 then
		return nil
	end
	local motors = {}
	for joint, partName in pairs(JOINT_PARTS) do
		local part = char:FindFirstChild(partName)
		local m = part and part:FindFirstChild(joint)
		if m and m:IsA("Motor6D") then
			motors[joint] = m
		end
	end
	if not motors.LeftHip or not motors.RightHip then
		return nil
	end
	return motors
end

-- mieszanka dwóch póz: zwraca tabelę staw -> CFrame
function Poses.Blend(a, b, t)
	local A1 = Poses.Library[a] or {}
	local B1 = Poses.Library[b] or {}
	local out = {}
	for joint in pairs(JOINT_PARTS) do
		local ca, cb = A1[joint], B1[joint]
		if ca or cb then
			out[joint] = (ca or CFrame.identity):Lerp(cb or CFrame.identity, t)
		end
	end
	return out
end

-- płynne przejście z bieżącej pozy do docelowej
function Poses.Approach(current, target, alpha)
	local out = {}
	for joint in pairs(JOINT_PARTS) do
		local c, t = current and current[joint], target[joint]
		if c or t then
			out[joint] = (c or CFrame.identity):Lerp(t or CFrame.identity, alpha)
		end
	end
	return out
end

function Poses.Apply(motors, pose)
	if not motors then return end
	for joint, m in pairs(motors) do
		if m.Parent then
			m.Transform = pose[joint] or CFrame.identity
		end
	end
end

function Poses.Reset(motors)
	if not motors then return end
	for _, m in pairs(motors) do
		if m.Parent then
			m.Transform = CFrame.identity
		end
	end
end

-- wyłącza zwykłe animacje Robloxa na czas skoku; zwraca funkcję przywracającą
function Poses.SuspendAnimations(char)
	local animate = char:FindFirstChild("Animate")
	local hum = char:FindFirstChildOfClass("Humanoid")
	local wasEnabled = animate and animate.Enabled
	if animate then
		animate.Enabled = false
	end
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			track:Stop(0)
		end
	end
	return function()
		if animate and animate.Parent and wasEnabled then
			animate.Enabled = true
		end
	end
end

return Poses
