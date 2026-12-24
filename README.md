# TERAVEN 2.1

TERAVEN is a 2D side-view excavation game. The surface is a smooth rolling hillside; below it is a brown earth cross-section generated from a cloud of random points.

## How the terrain works

- The generator creates an irregular cloud of points inside the underground volume.
- Delaunay triangulation connects those points into triangles. The faces do not follow a square grid.
- Every face is brown, with a small random tint difference and tiny mineral specks.
- Each point stores links to all triangles and neighboring points connected to it.
- Mining removes the nearest point to the player and all faces attached to that point. The point's links are cleared, creating a real open hole in the earth.
- Ore and oil are embedded in individual faces; anomalies are revealed when their face is opened.
- Save files store the exact removed points so holes remain after loading.

## Controls

| Key | Action |
|---|---|
| A / D or arrows | Walk |
| Space | Jump |
| Left mouse | Remove a nearby point and its connected triangles |
| E | Dig the nearest point to the player |
| Right mouse | Walk along the surface |
| F | Scan an exposed anomaly |
| T | Trade at a surface settlement |
| U | Upgrade the drill |
| C | Talk to a villager |
| F1 | Generate a new valley |
| F5 | Save |
| Esc | Pause |
| F11 or Alt+Enter | Toggle fullscreen / window |

The game starts in fullscreen. Switch to windowed mode with F11 or Alt+Enter. In windowed mode, resizing the window scales the game canvas while preserving its 16:9 aspect ratio.

## Validation

The Windows workflow checks Delaunay point generation, irregular triangle sizes, brown fills, decorative face specks, vertex-to-face adjacency, deletion of all faces around a mined point, ore/oil yields, exposed anomalies, save/load persistence of excavated holes, main-scene startup, and Windows export.
