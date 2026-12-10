# Kontekst projektu dla Claude

- Gra Roblox „Skoki Narciarskie”, kod Luau w `src/`, świat budowany w całości z kodu (`WorldBuilder.lua`).
- Jednostki: fizyka w metrach, `Config.SCALE = 3` studsy na metr. Krok symulacji 1/120 s.
- Skok liczy klient (`JumpController.lua`), serwer waliduje wynik i przyznaje monety (`FinishJump`).
- Turnieje PŚ: sloty 20-minutowe liczone od UTC (`Venues.lua`, `Tournaments.lua`), arena przebudowywana pod obiekt.
- Bez prawdziwych marek nart/kasków i wizerunków zawodników – tylko fikcyjne marki i barwy narodowe.
- Po zmianach: uruchom testy statyczne z README i `python3 tools/build_rbxlx.py`, zatwierdź też `build/SkokiNarciarskie.rbxlx`.
- Komunikacja z właścicielem po polsku.
- Każda zmiana na osobnej gałęzi + Pull Request; recenzję robi drugi Claude według `REVIEW.md`.
