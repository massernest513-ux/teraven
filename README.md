# TERAVEN beta 1.1.4


## Project note

**TERAVEN is a vibe-coded indie game project.** It is developed collaboratively with AI assistance: AI tools help implement code, prototypes, procedural systems, and debugging, while the project direction, gameplay ideas, design decisions, and creative vision are driven by the human developer.


TERAVEN is a procedural 2D side-view exploration and excavation game. The world is wider and deeper, and its underground geology is a dense Delaunay triangulation of randomly placed points.

## Visuals and geology

- The ground is generated from a dense random point cloud rather than a grid. Faces remain triangulated after excavation.
- Every triangular face has a subtle three-point color gradient, independent brown mineral tint, fine grain streaks, and tiny scattered flecks.
- Grass blades are individually tapered shapes; tree crowns use irregular leafy silhouettes and leaf highlights; clouds use layered, broken silhouettes. All are drawn procedurally without downloaded image textures.
- Mined regions retain their triangles in the mesh, recolored slate-grey and made passable. A dark underground backing with sediment seams prevents caves from opening onto the sky.
- Tree trunks and foliage are only drawn while the ground beneath them still supports them. The title scene is a still illustration rather than a moving game simulation.
- Houses rotate to match the local terrain slope. A foreground soil lip is drawn after the buildings, so curved hillsides can cover their foundations.
- Settlement name labels have been removed.
- The Windows executable uses its own TERAVEN .ico, not the Godot editor icon.

## Gameplay

- Aim toward nearby soil to mine the connected triangular layer. Mined faces remain visible as grey cave surfaces while becoming passable.
- Explore ore, oil and anomalies, trade with settlements, talk to residents and upgrade the drill.
- Saving preserves the removed vertices and uncovered anomalies.

## Controls

| Key | Action |
|---|---|
| A / D or arrows | Walk |
| Space | Jump |
| Left mouse or E | Mine a layer in the direction the character is facing / aiming |
| Right mouse | Walk along the surface |
| F | Scan an exposed anomaly |
| T | Trade at a settlement |
| U | Upgrade the drill |
| C | Talk to a resident |
| F1 | Generate a new valley |
| F5 | Save |
| Esc | Pause |
| F11 or Alt+Enter | Toggle fullscreen / window |

The game starts fullscreen. In windowed mode the canvas scales with the window while preserving its 16:9 aspect ratio.

## Validation

The Windows workflow imports the project, validates the dense random point cloud and small average face area, checks brown gradient face materials and decorative grain, verifies slope-aware settlements, tests mining and neighbor-link removal, checks resources/anomalies and save persistence, launches the game, and exports the Windows executable.


## Versioning

Current version: **beta 1.1.4**

- The first number counts global changes.
- The second number counts small changes.
- The third number counts how many times a small change has been fixed.

The version is displayed in the main menu and the in-game HUD, and is embedded in the Windows executable metadata.


## beta 1.1.4

- Mining no longer deletes mesh vertices or triangles. Excavated faces are recolored slate-grey and become passable; save files preserve mined face IDs.
- Added a dark underground backdrop and sediment seams so cavities do not reveal the surface sky.
- Added a walk cycle, arm swing, jump pose and short pickaxe swing. Removed the character's floating bob and ground shadow, and aligned the feet with the collision body.
- Replaced circular tree blobs with procedurally layered foliage and leaf details. Trees disappear when their root loses ground support.
- Replaced short grass strokes with tapered grass blades and reduced the solid turf strip. Reworked cloud silhouettes and froze title-screen world animation.
- Redesigned the HUD and title screen with clearer hierarchy, restrained colors and compact field-journal styling.

## beta 1.1.3

- Mining follows the cursor direction rather than selecting only by proximity.
- Reworked the player into a smaller, detailed humanoid silhouette.
- Refined the continuous soil and turf surface and reduced terrain drawing overhead.
- Removed the extra seed-field instruction and refreshed the title screen and HUD with a darker, mysterious visual style.

## beta 1.1.2

- Reduced redraw load in the title menu and capped the project at 60 FPS with VSync.
- Removed per-triangle wireframe outlines and reduced decorative draw calls.
- Added a solid turf ribbon; grass fibers are short accents on top of it.
- Mineral deposits are hidden inside intact ground and reveal only near excavation edges.
- Six mineral variants: copper, iron, silver, gold, cobalt and quartz. Their rarity and yield differ.
- Added a visible blinking caret and I-beam mouse cursor to the seed field.
- Changed the save path because terrain generation data changed.
