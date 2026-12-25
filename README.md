# TERAVEN beta 1.3.3


## Project note

**TERAVEN is a vibe-coded indie game project.** It is developed collaboratively with AI assistance: AI tools help implement code, prototypes, procedural systems, and debugging, while the project direction, gameplay ideas, design decisions, and creative vision are driven by the human developer.


TERAVEN is a procedural 2D side-view exploration and excavation game. The world is wider and deeper, and its underground geology is a dense Delaunay triangulation of randomly placed points.

## Visuals and geology

- The ground is generated from a dense random point cloud rather than a grid. Faces remain triangulated after excavation.
- Every triangular face has a subtle three-point color gradient, independent brown mineral tint, fine grain streaks, and tiny scattered flecks.
- The `cloud.png` sprite atlas supplies layered tree crowns, two trunk variants, exposed root sprites, front/back grass patches and clouds. The electric-blue and near-black atlas backgrounds are chroma-keyed to transparency once at startup; sprite layers receive small scale and position variations.
- Mined regions retain their triangles in the mesh, recolored slate-grey and made passable. A dark underground backing with sediment seams prevents caves from opening onto the sky.
- Trees stay anchored to their original surface roots even when the soil faces directly beneath them are excavated. The title scene is a still illustration rather than a moving game simulation.
- A soft, layered lantern falloff lights nearby cave surfaces around the explorer.
- The day/night sky transitions are cross-faded between cached palettes and the in-game surface receives a gradual night tint.
- Ground triangles are pre-batched into persistent 128-pixel render chunks. Mining rebuilds only chunks containing changed faces; revealed resource markers are kept in a compact list instead of scanning all visible collision buckets every frame.
- The sky gradient palette is precomputed and cross-faded smoothly; a complete day/night cycle lasts ten minutes. Atlas alpha is prepared once at startup. Surface support checks use local point-face adjacency rather than repeated full triangle tests.
- Houses rotate to match the local terrain slope. A foreground soil lip is drawn after the buildings, so curved hillsides can cover their foundations.
- Settlement name labels have been removed.
- The Windows executable uses its own TERAVEN .ico, not the Godot editor icon.

## Gameplay

- Aim toward nearby soil to mine the connected triangular layer. Mined faces remain visible as grey cave surfaces while becoming passable.
- Explore ore, oil and anomalies, trade with settlements, talk to residents and upgrade the drill.
- Saving preserves mined faces and exposed anomalies. Beta 1.1.3 saves are migrated automatically into the retained-triangle format.

## Controls

| Key | Action |
|---|---|
| A / D or arrows | Walk |
| Space | Jump |
| Left mouse or E | Mine a layer in the direction the character is facing / aiming |
| Right mouse | No automatic movement (use A / D) |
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

The Windows workflow imports the project, validates the dense random point cloud and face materials, checks blue and black atlas chroma removal, RGBA alpha output and preserved sprite pixels, continuous fog density, smooth permanent reveal and save restoration, 95% slope limit, wall depenetration, slower movement and jump, no click-to-move and travel-facing animation, grass patches and chunk-mesh coverage, verifies persistent tree roots, the non-circular exploratory fog veil and permanent fog discovery across save/load, and smooth ten-minute day/night transitions, exercises slope walking without jumping, tests that excavation retains mesh vertices and links while making mined faces passable, renders a cave view, verifies tree-root support, resource extraction, anomaly discovery, current-format saves and beta 1.1.3 save migration, launches the game, and exports the Windows executable.


## Versioning

Current version: **beta 1.3.3**

- The first number counts global changes.
- The second number counts small changes.
- The third number counts how many times a small change has been fixed.

The version is displayed in the main menu and the in-game HUD, and is embedded in the Windows executable metadata.


## beta 1.3.3

**Release verification:** Godot import, dense-world tests, fog reveal/save migration, 95% slope, wall ejection, a stationary-in-free-air check for disabled click-to-move, movement tuning, travel-facing animation, game-scene launch and Windows x64 export are run by the repository workflow for this tag.

- Replaced sparse cave fog ribbons with a dense, continuous, multi-octave cloud-bank texture spanning the underground. The texture has an 8-world-pixel reveal mask, warped organic edges, a broad feathered visibility radius and permanent per-pixel discovery stored in saves. Existing coarse fog discoveries are migrated into soft patches.
- Limited uphill surface traversal to a 95% grade; sharper slopes stop horizontal movement instead of requiring a jump into the wall.
- Reduced horizontal speed by 1.5 and tuned jump impulse to halve jump height while retaining the existing gravity.
- Added a body-depenetration pass so a diagonal jump into a wall pushes the explorer back into free space.
- Disabled automatic walking toward out-of-reach mining targets and town clicks; right-click no longer starts click-to-move.
- During a walking stride the explorer faces the direction of travel; when stopped the body returns to following the mouse aim. Adjusted gait cadence, knee bend and torso sway.
- Removed filled HUD bands, made interface labels white with a black outline and left only transparent button outlines.
- Updated version metadata and Windows release to beta 1.3.3.

## beta 1.3.2

- Fixed sprite atlas transparency at the image-format level: the RGB source is converted to RGBA before removing the blue/black matte, so removed background pixels are truly transparent instead of becoming opaque black rectangles.
- Added edge-color bleeding under transparent pixels to prevent dark or blue fringes from texture filtering while preserving dark sprite outlines.
- Removed filled HUD bars and opaque button fills. White interface labels now use a dark blue-grey text outline; compact controls and menu frames are outlined and transparent, keeping the world visible behind them.
- Updated version metadata and Windows release to beta 1.3.2.

## beta 1.3.1

- Added an underground fog-of-war veil made from layered, irregular drifting ribbon strokes rather than circles or polygon fills.
- Fog clears permanently in nearby world regions as the explorer approaches. Discovered cells are saved and restored; discovery is also written incrementally so exploration is not lost between manual saves.
- Fog is clipped to the actual ground boundary, stays below the surface and is rendered as a subtle cool mist over unexplored earth. Smooth polyline ribbons avoid unstable polygon triangulation.
- Fixed the preceding light-HUD syntax issue and retained the compact white panels with dark blue-grey outlines.
- Updated the project and Windows executable metadata to beta 1.3.1.

## beta 1.2.3

- Reframed the camera upward so the explorer stays slightly below the viewport center and less of the screen is occupied by the underground mass.
- Added a complete dawn/day/sunset/night cycle with cached sky palettes, a moving sun/moon and night stars.
- Reworked surface and cave collision contact, introduced a short step-up helper, coyote time and buffered jumping; softened the explorer's leg cadence to stop rapid foot jitter.
- Major visual and gameplay pass: persistent excavated cave faces, underground lighting, animated explorer, redesigned procedural foliage, grass and clouds, grounded tree roots, and updated field-journal interface.
- Mining no longer deletes mesh vertices or triangles. Excavated faces are recolored slate-grey and become passable; save files preserve mined face IDs.
- Added a dark underground backing, sediment seams and soft lantern falloff so cavities do not reveal the surface sky and mined walls gain depth.
- Added a walk cycle, arm swing, jump pose and short pickaxe swing. Removed the character's floating bob and ground shadow, and aligned the feet with the collision body.
- Replaced circular tree blobs with procedurally layered foliage and leaf details. Trees disappear when their exact trunk root loses ground support.
- Replaced short grass strokes with tapered grass blades and reduced the solid turf strip. Reworked cloud silhouettes and froze title-screen world animation.
- Added a bent-leg jump pose and arm movement while keeping the explorer's feet aligned to the ground without a detached shadow.
- Beta 1.1.3 saves migrate automatically: mined vertices become persistent grey cave faces while resources, day and player progress are retained.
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
