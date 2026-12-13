# agent.md — Domain Project Agent Notes

Living technical reference for the Domain project. Updated at the end of every phase.
Phase reports are written in Persian as `PHASE{N}_REPORT.md` at the project root (corrective,
non-phase work uses a descriptive `*_REPORT.md`); this file is kept in English so any agent can
pick the project up quickly.

## Project

- Name: **Domain** — a 2.5D (tilted orthographic 3D, medieval low-poly style) tower-conquest
  strategy game.
- Engine: Godot 4.7.2 (GDScript), feature preset "Mobile".
- Physics: Jolt Physics (3D). Rendering: mobile renderer, Windows d3d12.
- Display stretch: `canvas_items` / `expand`.
- Project path on this machine: `D:\ghaffari\Domain\domain`
- Godot console binary for headless runs:
  `C:\Users\epmpc6\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`
  (that path is a directory; the `.exe` with the same name is inside it)
- Main scene: `res://scenes/menus/main_menu.tscn` (set in `project.godot`).
- Autoload: `CampaignManager` (`res://scripts/campaign/campaign_manager.gd`).

## Standing process agreement

After each phase:
1. Write a Persian phase report `PHASE{N}_REPORT.md` at the project root.
2. Update this `agent.md` with architecture, decisions, gotchas, and status.

## How to run / test

Run the game:
```
"C:\Users\epmpc6\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" --path "D:\ghaffari\Domain\domain"
```
Or open the folder in Godot 4.7 and press F5.

Headless scene smoke test:
```
& "<console exe>" --headless --path "D:\ghaffari\Domain\domain" "res://scenes/levels/level.tscn" --quit-after 120
```
Headless test scripts (`-s`) use `extends SceneTree`; see "Godot gotchas" below.

Reliable shell pattern on this machine: run Godot in the background redirecting output with
PowerShell `*>` to a log file, then read the log separately. Do **not** pass the shell tool's
`workdir` parameter (it made every command die instantly with SIGTERM during this project);
`cd` inside the command instead.

## Folder structure (current)

```
scenes/
  menus/      main_menu, campaign_select, level_button
  levels/     level.tscn (the ONE shared scene used by every level; levels differ only by data)
  ui/         hud.tscn, tutorial.tscn, result_screen.tscn (shared UI scenes instanced by level.tscn)
  towers/     tower.tscn (body/crown/flag/label/highlight ring)
  soldiers/   soldier.tscn (small capsule unit)
scripts/
  core/       game_config.gd (GameConfig Resource: all balancing values), map_camera.gd (aspect-fit level camera,
              configure(map_size, center)), difficulty.gd (enemy presets), team_colors.gd (single team palette)
  levels/     level_controller.gd (shared level controller), level_layout.gd (LevelLayout Resource),
              tower_spawn.gd (TowerSpawn Resource), map_board.gd (ground/water/walls built from map_size)
  campaign/   level_data.gd, campaign_manager.gd (autoload: levels, unlocks, save, tutorial progress)
  towers/     tower_data.gd, tower_manager.gd, tower_view.gd
  soldiers/   soldier.gd (movement only), army_manager.gd (spawn queues + pooling)
  territory/  closed_territory.gd (proximity-grouped, convex-hull cities + labels)
  city/       city_builder.gd (modular medieval buildings), map_scenery.gd (trees/rocks)
  ai/         enemy_ai.gd (simple enemy controller)
  ui/         main_menu.gd, campaign_select.gd, level_button.gd, hud.gd, result_screen.gd, tutorial.gd
resources/
  configs/    game_config.tres (base capacity 20, production 1/s, area formula 100/5, etc.)
  levels/     level_01.tres ... level_06.tres (one LevelLayout per level, contiguous numbering, auto-discovered)
  ui/         game_theme.tres (shared UI theme; type variations CardSlim, HudCaption, HudDetail)
```

## Architecture and data flow

- **Data/presentation split (core rule):** `TowerData` (Resource) holds all tower state;
  `TowerManager` owns the list, production, capacity, dispatch validation and combat resolution;
  `TowerView` is a dumb visual fed by `setup()`/`update_soldier_count()`/`update_ownership()`.
  The shared level controller (`scripts/levels/level_controller.gd`) wires them by tower id.
- **Movement vs combat:** `Soldier` only moves and emits `arrived`. `ArmyManager` listens to
  `TowerManager.dispatch_requested`, spawns soldiers one by one (source count decremented per
  spawn via `take_soldier()`), and on arrival calls the single combat entry point
  `TowerManager.resolve_soldier_arrival()`. A dispatch sends half of the garrison
  (`get_dispatch_count()`, rounded down; at least 2 soldiers required), so the source keeps a
  reserve. All combat/ownership changes are sequential on the main thread, so simultaneous
  attacks cannot race.
- **TowerManager signals:** `soldier_count_changed`, `capacity_changed`, `owner_changed`,
  `tower_captured`, `combat_occurred`, `dispatch_requested`.
- **Territory (closed loops, replaced Voronoi):** `ClosedTerritory.build(towers)` groups each
  owner's towers by proximity (`max_component_distance`, default 17) with union-find, merges
  components whose outer outline already contains another same-owner component, then takes the
  **convex hull** of each component as the city outline. No Delaunay triangles or visible road
  lines are used; the city is one seamless filled polygon. A component is rejected if any foreign
  tower (neutral or rival) lies inside its hull; same-owner towers may sit inside the hull freely.
  Area is the hull's shoelace area, population = `floor(area/10)*10`. Everything is derived from
  positions + ownership, so `apply_owner(id, owner)` just updates ownership, rebuilds, and emits
  `territory_updated`. Old `voronoi_territory.gd` was deleted.
- **Capacity:** in `level_controller._recalculate_capacities()`:
  `base + floor(owner_area / 100) * 5`, applied to every tower of that owner via
  `TowerManager.set_owner_capacity()`. Neutral towers keep base capacity. Lowering capacity never
  deletes soldiers; production stops while count >= capacity.
- **Production:** `base_rate + floor(owner_area / 100) * 0.05` in
  `_recalculate_production_rates()`, applied per owner via `set_owner_production_rate()`. Grows far
  slower than capacity by design.
- **City:** `CityBuilder.build(territory, towers)` fills every city polygon with deterministic
  modular medieval buildings (wood/stone houses, town hall, market, farm, well, windmill), sampled
  inside the hull with an edge margin and type-specific clearance, away from towers, no colliders.
  Building count/mix scale with region population. All meshes and (type, owner) materials are built
  once and shared; placement seed is the sorted tower ids of the region, so other regions changing
  does not reshuffle a city. `territory_updated` rebuilds cities, so a capture that grows/breaks a
  city updates it immediately.
- **Scenery:** `MapScenery.configure(half_extents, seed, count)` then `build(territory, towers)` scatters shared-mesh trees/rocks deterministically
  outside city regions.
- **AI:** `EnemyAI` on a configurable timer reuses `TowerManager.request_dispatch()`; keeps one
  target until captured/out of reach, requires force > defender * 1.25 and >= 6 soldiers.
- **Level flow:** `level_controller.gd` handles drag input (camera ray -> tower), highlights, tutorials,
  HUD, win/loss (`all towers owned by one side`), result screen, Retry (reload scene), Return to
  campaign.
- **Campaign/save:** `CampaignManager` owns the level list, unlocked ids, tutorial progress, and
  enemy difficulty. Save file: `user://campaign_progress.json` with keys
  `unlocked` (array of ids), `tutorial_step` (int), `tutorial_skipped` (bool),
  `difficulty` (int: 0 Easy, 1 Normal, 2 Hard).
  Level 1 is always unlocked. `complete_level(id)` unlocks the next level in list order.

## Status by phase

### Phase 0 — Inspection & architecture (complete)
Greenfield project; folder scaffolding, GameConfig resource, architecture notes
(`PHASE0_REPORT.md`). No gameplay.

### Phase 1 — Main menu & campaign level selection (complete)
Main menu (`main_menu.tscn`), campaign select built dynamically from `CampaignManager`
(`campaign_select.tscn`), persistent unlock save, locked levels disabled, Level 1 opens the
gameplay scene, Back button, debug completion harness (later removed in Phase 6). Report:
`PHASE1_REPORT.md`.

### Phase 2 — Map and tower system (complete)
Bounded 44x28 map with walls, orthographic top-down camera, exactly 10 towers
(1 player / 1 enemy / 8 neutral) with unique ids and configurable fixed positions, soldier count
Label3D above each tower, red/blue/gray ownership colors plus a small flag indicator, automatic
1 soldier/sec production, strict max capacity. Report: `PHASE2_REPORT.md`.
Post-playtest fix: tower label was too small to read top-down; label size/pixel_size/outline were
increased and moved above the flag.

### Phase 3 — Soldier movement and tower combat (complete)
Drag from an owned tower to another tower with source/target highlight rings, dispatch of all
available soldiers, one-by-one spawning, individual smooth-moving capsule soldiers with team
colors and fanned lanes, per-soldier combat on arrival, neutral/enemy defenders, capture only when
defenders are gone and an attacker remains, failed attacks keep ownership, safe sequential
resolution of simultaneous arrivals, pooled soldier nodes, no negative counts, UI always driven by
signals. Report: `PHASE3_REPORT.md`.

### Phase 4 — Dynamic Voronoi territory (complete; later replaced)
Bounded Voronoi cells (one per tower seed), computed once at level init, clipped to the 44x28 map,
flat semi-transparent unshaded cells 0.02 above ground (no z-fighting), unique thin dark boundary
strips, ownership recolor only (no geometry rebuild), Shoelace area per cell + per owner + total,
verify total area equals 1232.000. Report: `PHASE4_REPORT.md`.
Note: the Voronoi rule was replaced after Phase 7 by the closed-loop territory described at the
bottom of this status list; Phase 4 text is kept as history.

### Phase 5 — Territory capacity and city visuals (complete)
Capacity formula 20 + floor(area/100)*5 applied per owner to all their towers, neutral base 20,
recalculated on ownership changes, production stops above capacity, existing soldiers never
deleted. Deterministic decorative city inside each cell (count by area, seeded by tower id, inside
polygon, away from towers, no collision, tint follows ownership). Report: `PHASE5_REPORT.md`.

### Phase 6 — Enemy AI and tutorial (complete)
Simple AI: periodic decisions, target stickiness, force ratio check, same dispatch API as the
player. Six-step non-modal tutorial with exact requested texts, progressive triggers, player-tower
and capacity highlights, dismiss/skip, progress persisted so completed steps never repeat.
Victory (all towers) / defeat (all towers to enemy) result screens with Retry and Return to
Campaign; victory calls `CampaignManager.complete_level(1)` and unlocks Level 2. The Phase 1 debug
harness was removed. Levels 2-5 have no scene and show "not available yet". Report:
`PHASE6_REPORT.md`.

### Phase 7 — Final integration, testing, polish (complete)
Full integration test (real scene, simulated real mouse drag via `push_input`) covering all 25
requested areas: 58 checks, `RESULT: ALL PASS`. Visual verification via Movie Maker frames.
34 fps budget measured at 1152x648 on Intel UHD 730: ~2.85 ms CPU + ~2.6 ms GPU per frame with 25
soldiers. Report: `PHASE7_REPORT.md`.

### Post-Phase 7 gameplay tuning — half dispatch & difficulty (complete)
Report: `CHANGES_REPORT.md` (Persian).
- **Half dispatch:** `TowerManager.request_dispatch()` now sends `floor(soldier_count / 2)`
  soldiers (odd counts round down) and refuses towers with fewer than 2 soldiers. The source tower
  always keeps its other half. This applies to the player and the AI because both use the same
  command path; the AI's force check now uses `get_dispatch_count()` (the half) instead of the
  full garrison.
- **Three enemy difficulty presets** in `scripts/core/difficulty.gd`:
  Easy (8 start, x1.0 production, 6s AI interval, min force 12, ratio 1.8),
  Normal (12, x1.0, 4.5s, 9, 1.5) — default,
  Hard (15, x1.0, 3.5s, 6, 1.2).
  Production multiplier is now 1.0 (same rate as the player) across all three presets — difficulty
  only varies starting soldiers and AI decision interval/aggressiveness. Player rules are
  unaffected. Difficulty is chosen with the "Enemy difficulty" dropdown on the campaign screen,
  saved as `difficulty` in the campaign JSON, and shown in the level HUD.
- Verified with the regression suite: 69 checks, all pass. Re-verified after the production-rate
  and AI-interval update (2026-12-07): same 69 checks pass.

### Post-Phase 7 closed-loop territory & 2.5D city visuals update (complete, 2026-12-07)
Report: `CLOSED_TERRITORY_CITIES_REPORT.md` (Persian). Supersedes the territory visuals of
`CITY_POPULATION_PRODUCTION_REPORT.md`; its formulas and HUD fields remain valid.
- **Rule change (per user's design reference + explicit answers):** a tower alone owns no land, two
  towers only draw a conceptual line, and 3+ same-owner towers that belong together claim the whole
  land inside their **outer perimeter** as one unified city. Same-owner towers may sit inside the
  perimeter (they do not need to be corners). A neutral/enemy tower inside the perimeter prevents
  the city from forming. No internal lines/triangles are drawn.
- **Algorithm:** `scripts/territory/closed_territory.gd` — same-owner towers within
  `max_component_distance` (default 17) are grouped by union-find; a component whose hull contains
  another same-owner component absorbs it; each component's city is the convex hull of its towers
  (monotone chain). `scripts/territory/voronoi_territory.gd` deleted. Public API used by the
  level/city/HUD callers: `build`, `apply_owner`, `get_owner_area`, `get_total_area`,
  `get_owner_population`, `get_regions`, `get_tower_area`, `get_region_containing_point`,
  `get_tower_position_2d`, `color_for_owner`, `territory_updated`.
- **City visuals:** `scripts/city/city_builder.gd` rewritten — 7 modular medieval structures
  (wood house, stone house, town hall with corner turret, market with awning, farm with crop rows,
  covered well, windmill with blades), pitched `PrismMesh` roofs, doors/windows, team tint (light on
  walls, strong on roofs), density/type mix from region population, deterministic seed from sorted
  region tower ids. All meshes/materials are built once and shared; no per-instance/per-level
  duplication.
- **Scenery:** new `scripts/city/map_scenery.gd` — deterministic shared-mesh trees and rocks outside
  city regions, so the map reads as a stylized world rather than an empty plane.
- **Map/camera:** `level_01.tscn` now uses a 56° tilted orthographic camera (2.5D isometric feel),
  grass ground, water border, warm directional light with shadows, `Scenery` node, and a
  `CitiesLabel` in the HUD. Tower picking still uses a ray against the tower plane and was verified
  with real mouse input.
- **Towers:** `tower.tscn`/`tower_view.gd` — stepped stone drum, stone ledge, a ring of 10 merlons
  (one shared static `ArrayMesh` built with `SurfaceTool`, reused by every tower), cone roof, flag,
  large outlined soldier label. Ownership recolor covers body/roof/battlements/flag.
- **Starting layout:** `TowerManager._build_default_towers()` now gives each side a 3-tower triangle
  (player 1/3/5, enemy 2/4/6) and four neutral towers between them, so both sides start with a city
  and the loop rule is visible immediately. Enemy tower soldiers are all set from the difficulty
  preset.
- **HUD:** `Area`, `Cities`, `Capacity`, `Difficulty`, `Towers`, `Soldiers`, `Population`,
  `Production` (English, per earlier user decision). The old `Roads` counter was removed together
  with the visible tower-to-tower lines. Population labels are also drawn in 3D at the top-right
  corner of every city.
- **Image generation still unavailable:** tried twice more (house, tower) — both failed with
  "Invalid credential" (jobs `image_250775034001opykbbeQq0jp0C`, `image_250943f4e001nln8uNt8XWpYsk`).
  All visuals remain procedural Godot primitives with shared materials; no textures/images exist.
- **Tests:** targeted hull suite 13 checks + full regression suite 75 checks on the real
  `level_01.tscn`, headless: **88/88 pass, 0 failures**. Visual verification with `--write-movie`
  frames: two starting cities; after capturing the four neutral towers, 7 red towers form ONE
  unified city (area 426, population 420, capacity 40, production 1.20/s) with no internal seams.
  Test scripts/logs/screenshots deleted afterwards.

### Post-Phase 7 visual/population/territory-progression update (complete, 2026-12-07)
Report: `CITY_POPULATION_PRODUCTION_REPORT.md` (Persian). Historical: its territory visuals were
later replaced by the closed-loop system; its population/capacity/production formulas still apply.
- **Root cause of "invisible city":** diagnosed from a real headless `--write-movie` screenshot
  capture of the running scene, not from code inspection alone. Old decorative buildings were too
  small and their tan/beige color had too little contrast against the dark ground and the
  semi-transparent Voronoi territory overlay, so they existed and were placed correctly but were
  not visibly readable from the game camera.
- **City visuals (`scripts/city/city_builder.gd`, full rewrite):** 4 building types (small house,
  large house, tall building, market), all noticeably larger than before, with gabled/pitched
  roofs built from `PrismMesh` on `BoxMesh` bodies. All meshes/materials per type are built once in
  `_ready()` and shared across every instance (no per-cell/per-level duplication). Team color
  tinting uses the same `COLOR_PLAYER`/`COLOR_ENEMY`/`COLOR_NEUTRAL` palette as `TowerView` via a
  `_tint()` blend. Building count + type mix is driven by `territory.get_cell_population(tower_id)`.
  A small decorative prop (cylinder+sphere) is scattered proportionally to population. Placement
  stays deterministic (seeded RNG per tower id); only `apply_owner()` recolor changes on capture,
  geometry is still static. `MIN_BUILDING_DISTANCE`/`MIN_TOWER_DISTANCE`/`EDGE_MARGIN` were enlarged
  to fit the bigger buildings without overlap.
- **Tower visuals (`scenes/towers/tower.tscn`, full rewrite):** added a `Parapet` ring node between
  `Body` and `Crown` for a compact stone-tower silhouette; resized `Base`/`Body`/`Crown` radii and
  heights. Node names/structure (`Base`, `Body`, `Crown`, `FlagPole`, `SoldierLabel`,
  `HighlightRing`) are unchanged, so `scripts/towers/tower_view.gd` needed zero code changes.
- **Population system (derived, not stored):** `CellPopulation = floor(CellArea / 10) * 10`. Added
  to `scripts/territory/voronoi_territory.gd`: `get_cell_population(tower_id)`,
  `get_owner_population(owner_type)`, `get_total_population()`. Population is never stored in a
  variable — it is recomputed from current cell area/ownership every time, so capture "transfers"
  population automatically with no extra logic. Explicitly not a citizen/AI/food/jobs/economy sim —
  it is a display number and a visual-density input for the city builder.
- **Production progression (new, capacity formula unchanged):** `Capacity = 20 + floor(area/100)*5`
  (unchanged). New: `ProductionRate = 1.0 + floor(area/100)*0.05` — grows far slower than capacity
  (e.g. at area 400: capacity 40, production 1.20/s). Added `GameConfig.area_per_production_bonus
  = 100.0` and `GameConfig.production_bonus = 0.05` (`game_config.gd` + `game_config.tres`). Added
  `TowerManager.set_owner_production_rate(owner_type, rate)` (mirrors `set_owner_capacity`);
  `_on_production_tick()` now reads each tower's own `production_rate` instead of one global rate.
  `level_01.gd` gained `_recalculate_production_rates(player_area, enemy_area)`, called alongside
  the existing capacity recalculation; enemy rate is still multiplied by the difficulty's
  `_enemy_production_multiplier` (currently 1.0 everywhere, so player/enemy progress identically).
  Neutral towers keep base capacity and base production rate. Lowering capacity or pausing
  production never deletes existing soldiers (pause only, same rule as before).
- **HUD:** added `PopulationLabel` and `ProductionLabel` to `scenes/levels/level_01.tscn` under
  `UI/HUD/InfoPanel/VBox` (panel resized taller); `scripts/ui/level_01.gd` updates both in
  `_update_hud()`. User explicitly decided to keep all HUD/UI text in English; only this work's
  final report is Persian.
- **Image generation unavailable:** `experimental_image_generate` failed with "Invalid credential"
  in this environment (job `image_250775034001opykbbeQq0jp0C`). All new visuals are procedural
  Godot primitive meshes (`BoxMesh`/`PrismMesh`/`CylinderMesh`/`SphereMesh`) with shared materials —
  no image assets were generated or faked. Re-check this if image generation is needed later.
- Verified with a targeted test (51 checks: city visibility/building counts, population
  formula/transfer, tower colors/mesh structure/soldier label, simulated drag, capacity formula at
  areas 0/99/100/199/200/300/400, production formula at areas 0/100/200/300/400, pause-not-delete
  behavior) and the full regression suite (45 checks) against the real `level_01.tscn` scene,
  headless: 96/96 total, 0 failures. Both test scripts and their logs/screenshots were deleted
  after verification per project convention.

### Data-driven levels, shared UI scenes, single color palette (complete, 2026-12-10)
Report: `LEVEL_DATA_REFACTOR_REPORT.md` (Persian). Goal: support 20-200 levels without growing the
game and keep tower/city visuals replaceable in one place. Gameplay rules and balance unchanged.
- **One level scene:** `scenes/levels/level.tscn` + `scripts/levels/level_controller.gd` replace
  `scenes/levels/level_01.tscn` and `scripts/ui/level_01.gd` (both deleted). The controller loads
  the current level's `LevelLayout`, then: `MapBoard.build(map_size)`, `MapCamera.configure(map_size + 1)`,
  territory bounds = map_size / 2, `MapScenery.configure(...)`, `TowerManager.load_layout(layout)`.
  Running the scene directly (F6) falls back to `res://resources/levels/level_01.tres`.
- **Level data:** `LevelLayout` (`map_size`, `towers: Array[TowerSpawn]`, optional `config`
  GameConfig override, `show_tutorial`, `scenery_seed`, `scenery_count`). `TowerSpawn` = `id`,
  `owner_type` (0 Neutral, 1 Player, 2 Enemy), `position` (Vector2, y = world z), `soldiers`.
  Enemy starting soldiers are still overridden by the difficulty preset. Level 1 data is exactly
  the old hardcoded layout (10 towers, 44x28, tutorial on). `TowerManager._build_default_towers()`
  was removed; `_ready()` no longer creates towers.
- **Campaign:** `CampaignManager` builds the list from `res://resources/levels/level_%02d.tres`
  (01, 02 ... stops at the first gap) and pads "not available yet" placeholders up to
  `MIN_LISTED_LEVELS = 5`. New API: `start_level(id)`, `get_current_level_id()`,
  `get_next_level_id(id)`, `layout_path_for(id)`; `LevelData.layout_path` added.
  `campaign_select.gd` calls `start_level()`. Retry reloads the scene and keeps the same level id.
- **How to add a level:** duplicate `resources/levels/level_01.tres` as the next number, edit
  towers/map size/seed, set `show_tutorial = false`. No code, scene or menu change. A layout file is a
  few KB; all meshes/materials/UI are shared.
- **Shared UI:** `scenes/ui/hud.tscn` (`hud.gd`: `update_stats(dict)`, `set_difficulty(label)`,
  `pulse_capacity()`, signal `back_pressed`), `scenes/ui/tutorial.tscn` (existing `tutorial.gd`),
  `scenes/ui/result_screen.tscn` (`result_screen.gd`: `show_result(victory, message)`, signals
  `retry_pressed`, `campaign_pressed`). Common style: `resources/ui/game_theme.tres`.
- **Team colors:** `scripts/core/team_colors.gd` (`for_owner`, `soldier_for_owner`,
  `territory_for_owner` + constants). Used by `tower_view.gd`, `city_builder.gd`,
  `closed_territory.gd`, `army_manager.gd`; no other file defines team colors. Values unchanged.
- **Replacing visuals later:** towers = `scenes/towers/tower.tscn` + `tower_view.gd`; buildings =
  `city_builder.gd`; both are shared by all levels, so a new model changes every level at once.
- **Tests (2026-12-10):** editor import clean, `.uid` files generated; headless smoke run of
  `level.tscn` (120 frames) with no ERROR/WARNING; temporary suite 23/23 PASS (level discovery,
  placeholders, path pattern, next id, colors unchanged, 10 towers + views from layout, tower
  positions, board/scenery built, HUD/result/tutorial scenes instanced, territory bounds).
  `--write-movie` frame matches the previous look. Test script deleted afterwards.

### Campaign levels 2-6 (complete, 2026-12-12, data only)
Report: `LEVELS_02_06_REPORT.md` (Persian). Five new `LevelLayout` files `level_02.tres` to
`level_06.tres`; no code/scene/menu change (user explicitly asked: current structure only, no new
mechanics). Campaign now lists 6 playable levels. Difficulty comes from layout, neutral garrisons
and the territory race, because enemy `soldiers` are overridden by the difficulty preset.
- **L2** 40x34, 12 towers (2P/2E/8N): no starting cities; neutral 5 (4 soldiers) gives the first
  city; 7/9 (6) grow it; center 11/12 (12).
- **L3** 52x30, 13 towers (4/4/5): each side's 4-tower rectangle is blocked by a neutral keep;
  player keep 9 = 26 soldiers, enemy keep 10 = 6 (deliberate handicap); center 13 (14).
- **L4** 60x36, 16 towers (3/4/9): start areas P 56 / E 126; bridges 10/12 (12), clusters 7/9 and
  13/15 (10); heart 14 (24) blocks the unified ~756 city.
- **L5** 56x34, 16 towers (3/5/8): start areas P 64 / E 280; capturing enemy tower 10 (inside the
  enemy hull) breaks the enemy city; outposts 15/16.
- **L6** 64x38, 20 towers (3/6/11): player centered, city blocked by core 20 (24); enemy west
  2/4/6 and east 8/10/12 (108 each, 216 total); ring 7/9/11/13/15/19 (19 = 22) ~413; corners
  14/16/17/18 (14).
- **Tests:** headless SceneTree script loading each level via `start_level(id)` on the real
  `level.tscn`: level list size, layout path, tower count, unique ids, in-bounds, start areas —
  ALL PASS. Script/log deleted. Note: `TowerData` capacity field is `max_capacity`.

## Godot gotchas learned (do not reintroduce)

1. **Autoload scripts and global `class_name`:** an autoload that references another script by its
   global class name can fail to parse on a fresh run ("Could not find type X"). Use
   `const X := preload("res://...")` inside the autoload instead.
2. **`set_owner` collides with `Node.set_owner(Node)`** — overriding it is a parse error. Territory
   and city use `apply_owner(tower_id, owner_type)`.
3. **SceneTree scripts (`-s`):** `_init()` and `_initialize()` run before autoloads are attached;
   use `_process()` for the first frame. Autoload globals are also not compile-time identifiers
   inside the `-s` script; fetch the node with `root.get_node("CampaignManager")`.
4. **Typed arrays from outside:** assign `Array[int]`/`Array[TowerData]` properties from an
   explicitly typed local variable, not a bare literal.
5. **Headless viewport is 64x64:** when a test needs camera projection/mouse coordinates, set
   `root.size = Vector2i(1152, 648)` first.
6. **`preload` for class types** in scene scripts avoids first-load class-cache ordering issues.
7. **UI overlays should not eat map clicks:** tutorial/HUD background panels use
   `mouse_filter = IGNORE`; only their buttons stop the mouse. Result screen intentionally blocks.
8. **Test-time fast-forwarding:** production is a public method `_on_production_tick()`; army
   speed/spawn interval are exported so tests can accelerate movement without changing gameplay
   code.
9. **GDScript lambdas capture scalars by value.** To collect a signal payload in a test lambda,
   append to an `Array` (reference) instead of assigning to a local int — assigning to a captured
   int does not update the outer variable.
10. **Outer-perimeter territory needs the convex hull, not Delaunay triangles.** The user rejected
    triangle-based regions because they leave notches between distant same-owner towers. The
    territory now groups same-owner towers by distance (`max_component_distance`) and fills the
    convex hull; no internal edges are drawn.
11. **`ArrayMesh` has no `append_from()` in Godot 4.7.** To combine many primitive meshes into one
    resource, use `SurfaceTool.begin()`, `SurfaceTool.append_from(mesh, 0, transform)` per part,
    then `commit()`.
12. **Team-tinted buildings need low wall tint and high roof tint.** With a strong tint on both,
    buildings read as flat colored blobs from the tilted camera; light walls + strong roof keeps
    the medieval silhouette readable.
13. **Warning-as-error type inference:** `var x := some_untyped_call()` fails to parse ("variable
    type is being inferred from a Variant value"). Use explicit types (`var x: float = ...`).
14. **Movie Maker + headless crashes** (`texture_2d_get`). Visual verification runs without
    `--headless`; only logic tests use `--headless`.

## Verification approach

- Temporary test scripts live in `scripts/test/`, are run headlessly with
  `godot --headless --path <project> -s res://scripts/test/<name>.gd`, then deleted together with
  their `.uid` files and logs.
- The latest suites load the real `level_01.tscn`, resize the headless viewport to 1152x648, drive
  territory/ownership/dispatch/combat and assert tower, region/city, capacity, production, HUD,
  AI/tutorial/campaign wiring. A separate visual harness scene was used with `--write-movie` to
  verify the rendered cities (deleted afterwards).
- Visual checks are rendered with `--write-movie <dir>/shot.png` while running the level scene,
  then inspected as PNG frames. `--headless` must NOT be used for movie capture.
- Current status: targeted 13 + regression 75 = 88 checks, all passing (2026-12-07).

### UI/camera refresh (2026-12-10, corrective)
- **Camera:** new `scripts/core/map_camera.gd` attached to `MapCamera`. It centers the tilted
  orthographic camera on the playfield and computes `size` from the viewport aspect using the
  foreshortened map depth (`29 * sin(56°)`) plus 0.6 world units of padding, then re-fits on
  `Viewport.size_changed`. The water plane was enlarged to 120x80 and the environment background
  darkened to the water tone, so no sky band is visible around the map at any aspect.
- **HUD:** the tall `InfoPanel` was replaced by three compact translucent cards: `TerritoryCard`
  (area %, area, cities, thin progress bar, top-left), `ArmyCard` (soldiers / towers / capacity,
  bottom-left) and `EconomyCard` (production / population / difficulty, bottom-right). Values still
  flow through `_update_hud()`; the label paths in `level_01.gd` moved with the nodes. Cards keep
  `mouse_filter = IGNORE` so map drag input passes through.
- **Tutorial/buttons:** the tutorial panel is now a 500x96 design-unit compact card with the same
  node paths, matching rounded style, and smaller buttons; the Campaign button uses the same dark
  rounded style. Verified with `--write-movie` captures at 1152x648 and 1900x987.

## Extension guide

To add a new campaign level:
1. Copy the last `resources/levels/level_XX.tres` to the next free number (no gaps; currently
   `level_07.tres`).
2. Edit `map_size`, the `TowerSpawn` list (unique contiguous ids, owner 0/1/2, position, soldiers),
   `scenery_seed`; keep `show_tutorial = false`.
3. Check city geometry against `closed_territory.gd` (distance 17, convex hull, foreign tower
   blocks the city). `CampaignManager` discovers the file; victory unlocks the next level
   automatically. No code, scene or menu change.

## Release checklist / known limitations

- Difficulty is chosen on the campaign screen and stored in the save file; default is Normal.
- Half dispatch is a global rule (player and AI); an army never sends more than half a garrison.
- Levels 1-6 are playable (data-only layouts); ids up to `MIN_LISTED_LEVELS` without a layout
  would show "not available yet" (none currently).
- No audio, settings screen, or multiplayer yet (explicitly out of scope so far).
- AI is intentionally simple; no strategic planning.
- Territory uses the outer-perimeter rule: one tower or two towers never claim land; 3+ nearby
  same-owner towers fill their convex hull as one unified city; interior same-owner towers are
  allowed; any neutral/enemy tower inside the hull blocks the city. No tower-to-tower lines are
  drawn.
- `max_component_distance` (default 17) controls how far apart same-owner towers can be and still
  belong to the same city.
- Image generation is unavailable ("Invalid credential"), so every visual is a procedural Godot
  primitive with shared materials; adding painted textures later would be a visual-only change.
- If a future level uses different balance values, pass a different `GameConfig` resource to its
  TowerManager (the level scene currently references `resources/configs/game_config.tres`).
