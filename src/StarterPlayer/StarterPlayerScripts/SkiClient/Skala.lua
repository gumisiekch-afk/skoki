--[[
	Skala (ModuleScript) – StarterPlayerScripts > SkiClient > Skala
	Wspólne skalowanie interfejsu pod telefon / tablet / PC.

	Zasady (etap 7):
	- interfejs projektowany pod 1280×720; skala = min(szer/1280, wys/720), ale nie mniej niż MIN_SCALE,
	  żeby na telefonie tekst nie robił się drobny – zamiast zmniejszać, okna dostają przewijanie;
	- tekst po skalowaniu ma co najmniej MIN_TEXT px (ok. 16 px), przyciski co najmniej MIN_TOUCH px (ok. 44 px)
	  wysokości i szerokości – pilnowane automatycznie dla każdego elementu w podpiętym ScreenGui.
]]

local Skala = {}

Skala.MIN_TEXT = 16   -- px po skalowaniu
Skala.MIN_TOUCH = 44  -- px po skalowaniu (minimalny rozmiar przycisku na dotyk)
Skala.MIN_SCALE = 0.8
Skala.MAX_SCALE = 1.25
Skala.BASE = Vector2.new(1280, 720)

function Skala.Compute(vp)
	vp = vp or (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Skala.BASE
	return math.clamp(math.min(vp.X / Skala.BASE.X, vp.Y / Skala.BASE.Y), Skala.MIN_SCALE, Skala.MAX_SCALE)
end

-- rozmiar „płótna” w jednostkach interfejsu (to, co widzi układ po podzieleniu przez skalę)
function Skala.Canvas(scale)
	local vp = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Skala.BASE
	return vp / (scale or Skala.Compute(vp))
end

-- minimalny tekst i rozmiar przycisku dla jednego elementu.
-- Atrybuty Base*/Set* pamiętają rozmiar zadany przez kod gry, żeby późniejsze zmiany kodu nie ginęły.
function Skala.Adapt(o, scale)
	if (o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")) and not o.TextScaled
		and not o:GetAttribute("NoMinText") then
		local base = o:GetAttribute("BaseTextSize")
		if not base or o.TextSize ~= o:GetAttribute("SetTextSize") then
			base = o.TextSize
			o:SetAttribute("BaseTextSize", base)
		end
		local t = math.max(base, math.ceil(Skala.MIN_TEXT / scale))
		o:SetAttribute("SetTextSize", t)
		if o.TextSize ~= t then
			o.TextSize = t
		end
	end
	if o:IsA("GuiButton") and not o:GetAttribute("NoMinTouch") then
		local sz = o.Size
		local min = math.ceil(Skala.MIN_TOUCH / scale)
		local bh, bw = o:GetAttribute("BaseH"), o:GetAttribute("BaseW")
		if not bh or sz ~= o:GetAttribute("SetSize") then
			bh, bw = sz.Y.Offset, sz.X.Offset
			o:SetAttribute("BaseH", bh)
			o:SetAttribute("BaseW", bw)
		end
		local h = sz.Y.Scale == 0 and math.max(bh, min) or sz.Y.Offset
		local w = sz.X.Scale == 0 and math.max(bw, min) or sz.X.Offset
		local new = UDim2.new(sz.X.Scale, w, sz.Y.Scale, h)
		o:SetAttribute("SetSize", new)
		if new ~= sz then
			o.Size = new
		end
	end
end

-- podpina ScreenGui: UIScale + pilnowanie minimów (także dla elementów dodanych później).
-- onRescale(scale, canvas) – opcjonalnie, np. do dopasowania okien do ekranu.
function Skala.Attach(gui, onRescale, opts)
	opts = opts or {}
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = gui
	local current = 1
	local function adaptAll()
		for _, o in ipairs(gui:GetDescendants()) do
			if o:IsA("GuiObject") then
				Skala.Adapt(o, current * (opts.extra or 1))
			end
		end
	end
	local function rescale()
		current = Skala.Compute()
		uiScale.Scale = current
		adaptAll()
		if onRescale then
			onRescale(current, Skala.Canvas(current))
		end
	end
	gui.DescendantAdded:Connect(function(o)
		if o:IsA("GuiObject") then
			Skala.Adapt(o, current * (opts.extra or 1))
		end
	end)
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	return function()
		return current
	end
end

-- prosty wskaźnik wiatru dla dzieci: kolorowa strzałka + słowo, liczba m/s mniejszą czcionką
-- w > 0 = pod narty (pomaga, zielony), w < 0 = w plecy (przeszkadza, czerwony)
function Skala.Wind(w)
	local a = math.abs(w or 0)
	if a < 0.2 then
		return "⏺", "bez wiatru", Color3.fromRGB(225, 230, 240), a
	end
	local strength = a < 1 and "lekko " or (a >= 2 and "mocno " or "")
	if w > 0 then
		local col = a >= 2 and Color3.fromRGB(70, 255, 110) or (a >= 1 and Color3.fromRGB(110, 235, 140) or Color3.fromRGB(170, 235, 185))
		return "⬆", strength .. "pod narty", col, a
	end
	local col = a >= 2 and Color3.fromRGB(255, 70, 70) or (a >= 1 and Color3.fromRGB(255, 120, 90) or Color3.fromRGB(255, 180, 150))
	return "⬇", strength .. "w plecy", col, a
end

-- tekst RichText: duża strzałka, słowo, mała liczba (min. MIN_TEXT px po skalowaniu)
function Skala.WindRich(w, scale, arrowSize, numSize)
	local arrow, word, col, a = Skala.Wind(w)
	local minPx = math.ceil(Skala.MIN_TEXT / (scale or 1))
	local num = math.max(numSize or 16, minPx)
	return string.format('<font size="%d">%s</font> %s  <font size="%d" color="#C8D0E0">%.1f m/s</font>',
		math.max(arrowSize or 26, minPx), arrow, word, num, a), col
end

return Skala
