# TERAVEN 2.0

TERAVEN is now a **2D side-view excavation game**. The player stands on rolling hills and digs downward through a connected underground mesh. The earth is made from irregular triangular rock polygons, not square blocks and not a top-down map.

## The world

- A smooth, gently rolling surface line with grass, trees, and small settlements.
- A deep underground cross-section built from thousands of shared-vertex triangles.
- Vertices are slightly displaced and triangle diagonals vary, so every rock face is imperfect rather than a perfect grid.
- Shallow soil, harder stone, and deep rock use different color layers and drill requirements.
- Every triangle can be removed individually. Mining opens actual gaps in the mesh, allowing the player to fall and explore lower layers.
- Ore and oil seams are embedded in individual terrain polygons. Eight anomalies glow from deep underground.

## Gameplay

- Walk left and right, jump across gaps, select triangles, and dig them out one by one.
- Mine ore and oil, bring resources back to surface settlements, and sell them.
- Upgrade the drill to break harder underground layers.
- Talk to villagers, fulfil delivery contracts, and discover eight anomalies to complete the expedition.
- The camera follows the player as they descend underground.
- Autosave stores the seed, inventory, player position, discovered anomalies, and the exact list of excavated triangles.

## Controls

| Key | Action |
|---|---|
| A / D or arrows | Walk left and right |
| Space | Jump |
| Left mouse | Select / dig a nearby triangle |
| E | Dig the selected triangle |
| Right mouse | Walk along the surface |
| F | Scan a nearby anomaly |
| T | Trade at a surface settlement |
| U | Upgrade the drill at a settlement |
| C | Talk to a villager |
| F1 | Generate a new valley |
| F5 | Save |
| Esc | Pause |
| F11 | Full-screen |

## Build validation

The Windows workflow imports the project, rejects GDScript errors, verifies the custom icon and side-view artwork, validates the irregular triangle mesh, mines actual terrain polygons, checks ore/oil rewards, completes the anomaly campaign, verifies that removed triangles survive saving/loading, launches the main scene, and then exports the Windows executable.
