# Skoki Narciarskie (Roblox)

Gra o skokach narciarskich na Robloxa: realistyczna fizyka lotu, sklep ze sprzętem, zarobki (monety i Robux),
turnieje Pucharu Świata o stałych godzinach na 20 skoczniach z kalendarza PŚ, cutscenka po lądowaniu,
sygnalizator startowy, komentator, trener, pogoda i wiatr.

## Jak uruchomić

1. Pobierz `build/SkokiNarciarskie.rbxlx` i otwórz w Roblox Studio.
2. Naciśnij **F5** (Graj).

Plik `.rbxlx` jest generowany z kodu w `src/`:

```bash
python3 tools/build_rbxlx.py        # tworzy build/SkokiNarciarskie.rbxlx
```

## Struktura

| Folder | Co zawiera |
|---|---|
| `src/ReplicatedStorage/SkiShared` | Wspólne moduły: `Config` (fizyka, sprzęt, produkty), `Physics`, `HillProfile`, `Scoring`, `Venues` (skocznie PŚ) |
| `src/ServerScriptService/SkiServer` | Serwer: `init.server.lua` (remotes, sprzęt, skoki), `WorldBuilder` (cały świat z kodu), `Tournaments`, `DataManager`, `Monetization`, `Leaderboards` |
| `src/StarterPlayer/StarterPlayerScripts/SkiClient` | Klient: `JumpController` (skok, kamera, cutscenka, sygnalizator), `UI`, `Poses`, `Replay`, `Commentator` |
| `tools/` | Budowanie `.rbxlx` i proste testy statyczne Lua |

## Testy statyczne

```bash
for f in $(find src -name '*.lua'); do python3 tools/luacheck.py "$f"; python3 tools/fwdref.py "$f"; python3 tools/globals.py "$f"; done
```

- `luacheck.py` – domknięcie bloków i nawiasów,
- `fwdref.py` – użycie lokalnej zmiennej przed jej deklaracją,
- `globals.py` – niezadeklarowane identyfikatory.

## Do uzupełnienia po publikacji

W `src/ReplicatedStorage/SkiShared/Config.lua` wpisz numery produktów Developer Products i przepustek
(`Config.Products`, `Config.GamePasses`) oraz włącz w ustawieniach gry dostęp do DataStore.

## Sposób pracy

Zmiany trafiają na osobne gałęzie i Pull Requesty. Każdy PR sprawdza niezależny Claude-recenzent
według [REVIEW.md](REVIEW.md).
