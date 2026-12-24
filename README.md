# TERAVEN

TERAVEN is an original 2D valley exploration and resource-trading game made with Godot 4.3. All scenery, characters, settlements, terrain, icons, menus, and sound effects are original project assets or generated in code.

## Included in this build

- Custom title screen, pause menu, controls screen, app icon, and title illustration.
- Procedural triangulated valleys with a mountain rim, forest groves, paths, and distinct terrain colors.
- 3–5 settlements, 2–5 houses in each, and named villagers you can talk to.
- 68 finite ore and oil deposits and 8 animated anomalies.
- Character movement using WASD/arrow keys or right-click destination movement.
- Mining, anomaly research, trade, delivery contracts, drill upgrades, and a day-based market.
- A clear campaign ending after discovering all eight anomalies, with a final reward and replay option.
- Autosave and manual save/continue.
- Full-screen toggle and synthesized original sound effects.

## Кампания и управление

Основная цель — найти все восемь аномалий и пробудить сердце долины. По пути добывай ресурсы, выполняй контракты, торгуй, улучшай бур и разговаривай с жителями. После финала можно сразу начать новую экспедицию.

## Controls

| Key | Action |
|---|---|
| WASD / arrows | Move |
| Right mouse | Walk to a location |
| E | Extract a nearby deposit |
| F | Research a nearby anomaly |
| T | Trade while near a settlement |
| U | Upgrade the drill while near a settlement |
| C | Talk to a nearby resident |
| F1 | Generate a new valley |
| F5 | Save |
| Esc | Pause / resume |
| F11 | Full-screen toggle |

## Build and verification

The Windows workflow imports the project, checks that the game script and visual resources load, runs gameplay smoke tests, launches the main scene headlessly, rejects Godot script/parser errors, and only then exports the Windows executable.

Open **Actions** in GitHub and download the **TERAVEN-Windows** artifact from the latest successful run.
