--[[
	Sfx (ModuleScript) – StarterPlayerScripts > SkiClient > Sfx
	Dźwięki gry po stronie klienta. Numery audio są w Config.Sounds:
	Id = 0 oznacza „wyłączone” – wtedy grany jest wbudowany dźwięk Robloxa (Fallback), jeśli jest.
	Każdy jednorazowy dźwięk sprząta się sam (Debris), pętle zwraca wywołującemu do zniszczenia.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("SkiShared"):WaitForChild("Config"))

local Sfx = {}

local function soundIdFor(def)
	if not def then return nil end
	if def.Id and def.Id ~= 0 then
		return "rbxassetid://" .. tostring(def.Id)
	end
	return def.Fallback
end

-- czy dany dźwięk jest dostępny (ma numer albo wbudowany zamiennik)
function Sfx.Has(name)
	return soundIdFor(Config.Sounds[name]) ~= nil
end

-- jednorazowy dźwięk; volumeMul skaluje głośność z Config, pitch zmienia wysokość
function Sfx.Play(name, volumeMul, pitch, parent)
	local def = Config.Sounds[name]
	local id = soundIdFor(def)
	if not id then return nil end
	local s = Instance.new("Sound")
	s.Name = "Sfx_" .. name
	s.SoundId = id
	s.Volume = (def.Volume or 0.6) * (volumeMul or 1)
	s.PlaybackSpeed = pitch or 1
	s.Parent = parent or SoundService
	s:Play()
	Debris:AddItem(s, def.MaxTime or 8)
	return s
end

-- dźwięk w pętli (np. wiatr); wywołujący niszczy go sam
function Sfx.Loop(name, parent)
	local def = Config.Sounds[name]
	local id = soundIdFor(def)
	if not id then return nil end
	local s = Instance.new("Sound")
	s.Name = "Sfx_" .. name
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.Parent = parent or SoundService
	s:Play()
	return s, def.Volume or 0.5
end

---------------------------------------------------------------------
-- MUZYKA W LOBBY
---------------------------------------------------------------------
local music
local musicOn = true
local ducked = false

local function applyMusic()
	if not music then return end
	local def = Config.Sounds.LobbyMusic
	local target = (musicOn and not ducked) and (def.Volume or 0.3) or 0
	TweenService:Create(music, TweenInfo.new(0.8), { Volume = target }):Play()
end

function Sfx.MusicAvailable()
	return soundIdFor(Config.Sounds.LobbyMusic) ~= nil
end

function Sfx.InitMusic()
	if music or not Sfx.MusicAvailable() then return end
	music = Instance.new("Sound")
	music.Name = "MuzykaLobby"
	music.SoundId = soundIdFor(Config.Sounds.LobbyMusic)
	music.Looped = true
	music.Volume = 0
	music.Parent = SoundService
	music:Play()
	applyMusic()
end

function Sfx.SetMusicOn(on)
	musicOn = on ~= false
	applyMusic()
end

function Sfx.IsMusicOn()
	return musicOn
end

-- przyciszenie muzyki na czas skoku
function Sfx.DuckMusic(on)
	ducked = on
	applyMusic()
end

return Sfx
