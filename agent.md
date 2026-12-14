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
- Autoloads, in order: `AudioManager` (`res://scripts/audio/audio_manager.gd`),
  `GameSettings` (`res://scripts/core/game_settings.gd`), `CampaignManager`
  (`res://scripts/campaign/campaign_manager.gd`). AudioManager must stay first so
  GameSettings can apply bus volumes at startup; CampaignManager stays last.
- Audio bus layout: `default_bus_layout.tres` (Master, Music, SFX, UI; all children send to Master).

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
  menus/      main_menu.tscn (background/layout/buttons + settings overlay instance),
              settings_panel.tscn (empty Control + script; panel built in code),
              campaign_select (root Control only; UI built in code)
  levels/     level.tscn (the ONE shared scene used by every level; levels differ only by data)
  ui/         hud.tscn, tutorial.tscn, result_screen.tscn (shared UI scenes instanced by level.tscn)
  towers/     tower.tscn (body/crown/flag/label/highlight ring)
  soldiers/   soldier.tscn (small capsule unit)
scripts/
  audio/      audio_manager.gd (autoload: buses, music fades, UI/SFX pools + cooldowns, button wiring)
  core/       game_settings.gd (autoload: settings values, persistence, display/audio/tooltips apply),
              game_config.gd (GameConfig Resource: all balancing values), map_camera.gd (aspect-fit level camera,
              configure(map_size, center)), difficulty.gd (enemy presets), team_colors.gd (single team palette)
  levels/     level_controller.gd (shared level controller), level_layout.gd (LevelLayout Resource),
              tower_spawn.gd (TowerSpawn Resource), map_board.gd (ground/water/walls built from map_size)
  campaign/   level_data.gd, campaign_manager.gd (autoload: levels, unlocks, per-difficulty medals/rewards,
              wallet, save, celebration, shop cosmetics), progress_store.gd (crash-safe JSON v2), reward_config.gd,
              cosmetics.gd (shop catalog: colors / two-tone / patterns / tower models)
  towers/     tower_data.gd, tower_manager.gd, tower_view.gd, tower_skins.gd (5 code-built shop tower models)
  soldiers/   soldier.gd (movement only), army_manager.gd (spawn queues + pooling)
  territory/  closed_territory.gd (proximity-grouped, convex-hull cities + labels)
  city/       city_builder.gd (modular medieval buildings), map_scenery.gd (trees/rocks)
  ai/         enemy_ai.gd (simple enemy controller)
  ui/         main_menu.gd, menu_background.gd (animated code-drawn title backdrop),
              menu_emblem.gd (code-drawn crest), settings_panel.gd (Audio/Display/Gameplay overlay),
              campaign_select.gd (scroll/inertia/input), campaign_map.gd (map drawing),
              map_decor.gd, cloud_layer.gd, level_panel.gd, map_preview.gd, ui_art.gd (vector icons/styles,
              button focus ring + hover animation helpers), game_icon.gd, hud.gd,
              result_screen.gd (victory screen), tutorial.gd, shop_panel.gd (shop overlay, built in code),
              cosmetic_swatch.gd (code-drawn item previews)
assets/
  audio/      CREDITS.md, ui/*.ogg (9 interface sounds), sfx/*.ogg (8 gameplay/jingle sounds),
              music/menu_theme.ogg, music/gameplay_theme.ogg (all CC0, loudness-normalized)
resources/
  configs/    game_config.tres (base capacity 20, production 1/s, area formula 100/5, etc.),
              campaign_rewards.tres (central reward table)
  levels/     level_01.tres ... level_20.tres (one LevelLayout per level, contiguous numbering, auto-discovered)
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
- **Audio (single entry point):** every sound goes through the `AudioManager` autoload; no screen
  creates an `AudioStreamPlayer` of its own. Buses: `Master`, `Music`, `SFX`, `UI`. Music:
  `play_music(&"menu"|&"gameplay")` is a no-op for the track already playing; the old track fades
  completely out before the new one fades in (`get_active_music_count()` is 1 once settled,
  `stop_music()` before result jingles). UI: `play_ui(hover|click|open|close|select|confirm|error|
  toggle|back)` with per-sound cooldowns, hover suppression for 120 ms after a stronger sound, and
  the same sound restarts instead of stacking. Gameplay: `play_sfx(dispatch|combat|capture|
  tower_lost|city_formed|test|victory|defeat)` with cooldowns, voice caps and small random pitch.
  `shutdown()` stops every voice for a clean exit.
- **Button sounds are automatic:** `AudioManager` connects `node_added` and wires every `BaseButton`
  (hover, keyboard focus, press; `OptionButton.item_selected` -> select). Per-button overrides via
  metadata: `set_meta(&"ui_sound", &"confirm"/&"back"/&"select")` for the press sound, `&""` when
  the screen plays its own result sound, and `set_meta(&"ui_silent", true)` to mute a button.
  CheckButton/CheckBox default to `toggle`. Keyboard focus only plays hover within 250 ms of a
  `ui_*` navigation action, so `grab_focus()` from code stays quiet.
- **Settings:** `GameSettings` (autoload) owns `user://settings.cfg` (ConfigFile), separate from the
  campaign save. Sections/keys: `audio {master, music, sfx, ui, mute_all}`,
  `display {fullscreen, resolution, vsync}`, `gameplay {show_tooltips, map_scroll_sensitivity}`.
  Audio changes apply to the AudioServer immediately; display changes are batched behind Apply
  (`set_display`), and are disabled on headless/mobile/web (`is_display_configurable()`).
  Slider drags save on a 0.4 s debounce and on closing Settings; toggles save immediately.
  `reset_to_defaults(section)` resets one tab and emits `settings_reset`; `setting_changed` is
  emitted for every change. Tooltips are remembered per Control in meta `_tooltip_text` and can be
  hidden/restored live. `map_scroll_sensitivity` scales the campaign map wheel impulse (0.25-2.0).
- **Main menu:** `main_menu.tscn` + `main_menu.gd`; the background (`menu_background.gd`) and crest
  (`menu_emblem.gd`) are drawn in code (no textures), the background redraws at 30 fps. Buttons
  Play/Settings/Exit have styled normal/hover/pressed/focus states and a scale hover tween; the
  intro is a black fade + staggered fade-in. Settings opens `settings_panel.tscn` as a full-screen
  overlay (Audio/Display/Gameplay tabs, Reset to Default and Back); Esc or a click on the dim closes
  it. Play fades to `campaign_select.tscn`; Exit stops audio and quits.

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

### Campaign map + progression system (complete, 2026-12-13)
Report: `CAMPAIGN_MAP_REPORT.md` (Persian). Level selection redesigned as a scrolling low-poly map;
per-difficulty medals and one-time rewards; new victory screen. Gameplay untouched.
- **Progression:** `CampaignManager.record_victory(level_id, difficulty)` is the ONLY victory path
  (called from `level_controller._show_result(true)`). It marks only that difficulty, grants the
  medal, pays the reward once (`reward_claimed`), unlocks the next level, saves immediately and
  queues a celebration. Defeat/quit/restart pays nothing.
- **Save v2** (`user://campaign_progress.json`, via `progress_store.gd`, tmp+bak write):
  `levels["<id>"]["easy|normal|hard"] = {completed, medal, reward_claimed, wins}`, `coins`, `gems`,
  `unlocked`, `highest_unlocked`, `tutorial_*`, `difficulty`, `version: 2`. v1 saves migrate
  (unlocks/tutorial kept, no medals/coins). Keyed by stable level id.
- **Rewards:** `resources/configs/campaign_rewards.tres` (`RewardConfig`: base_coins 100/200/350,
  coins_per_level 20/40/70, gems 0/1/3). Per-level overrides: `LevelLayout.reward_coins/reward_gems`.
  UI always calls `CampaignManager.get_reward(id, d)`; nothing hardcoded in UI.
- **Medals:** Easy Bronze, Normal Silver, Hard Gold (`ui_art.gd`). Max = playable levels x 3.
- **Map UI:** `campaign_select.gd` = scroll view (drag, inertia FRICTION 0.05, wheel, drag
  threshold 12 px so drags never select), top bar (Back, medals, coins, gems), cloud parallax,
  toast, auto-glide to `get_focus_level_id()`, celebration playback from `consume_celebration()`.
  `campaign_map.gd` draws everything (hex islands, road, decor, medals, PLAY marker, fog) and only
  draws rows inside `set_view()`. Locked click = shake + toast. `level_panel.gd` = animated info
  panel with preview, description, 3 difficulty cards and Play (replaces the old dropdown).
- **Removed:** `level_button.gd/.tscn` (unused), old GridContainer/OptionButton layout.
- **Tests:** headless suite (29 checks, ALL PASS): easy win does not mark normal/hard, reward paid
  once, hard pays its own reward, reload, v1 migration, last-level win, celebration once, map
  nodes/level_at, panel opens. Visual check with `--write-movie` at 1152x648. Test files deleted.

### Levels 7-11 (two enemies) + per-difficulty unlock (complete, 2026-12-13)
Report: `LEVELS_07_11_REPORT.md` (Persian). Scope was strictly these two features; nothing else changed.
- **Second enemy faction:** `TowerData.Owner { NEUTRAL=0, PLAYER=1, ENEMY=2, ENEMY2=3 }` (old values
  unchanged, old .tres valid). `TowerSpawn.owner_type` export_enum has "Enemy2". ENEMY2 is purple
  (`TeamColors.ENEMY2 / ENEMY2_SOLDIER / ENEMY2_TERRITORY`, handled in all three `*_for_owner`).
  `army_manager` makes an ENEMY2 soldier material, `closed_territory` computes ENEMY2 cities,
  `city_builder` builds ENEMY2 materials.
- **AI:** `enemy_ai.gd` has `@export var owner_id` (default ENEMY). Every tower not owned by
  `owner_id` is a candidate, so two AIs fight each other too (free-for-all).
- **level_controller:** `ENEMY_OWNERS = [ENEMY, ENEMY2]`. `_setup_ais()` uses the scene's `EnemyAI`
  for ENEMY and creates `EnemyAI2` (script instance) only when the layout has ENEMY2 towers
  (`_multi_enemy`). Difficulty preset, capacity and production are applied per enemy owner.
  Victory = player owns all towers. Defeat = enemies together own all towers (identical to old rule on
  levels 1-6); with two enemies also when the player owns 0 towers (text "You lost all of your towers.").
- **Levels:** `level_07..11.tres` (Three Crowns 15 towers 3/2/2, Crossroads 17 3/2/2, Pincer 19 3/3/3,
  Cornered 21 3/4/4, War of Kings 26 3/5/5). Enemy start soldiers still come from the difficulty preset.
- **Per-difficulty unlock (all levels):** `CampaignManager.is_difficulty_unlocked(id, d)`: first level
  always open; otherwise previous level must be completed on the SAME d. `is_level_unlocked` = any d
  open. `get_unlocked_difficulty(id, preferred)` for panel defaults. `start_level` refuses locked d.
  `record_victory` result adds `unlocked_difficulty` and `level_newly_opened` (also in the celebration).
  The saved `unlocked` list is rebuilt from victories by `_refresh_unlocked_ids()`; access is derived
  ONLY from saved wins, so legacy saves with unlocks but no wins relock (user's real save -> only L1).
- **UI:** `level_panel` locked cards = disabled, grey, lock icon, "Win <prev> on <Difficulty> to
  unlock"; Play guarded. `campaign_map` draws a small lock over locked medal slots; island unlock
  animation only when `level_newly_opened`. `campaign_select` toast "<Diff> unlocked on Level N!" and
  play guard via `is_difficulty_unlocked`. Victory screen names the unlocked difficulty.
- **Tests:** temp headless suite, 74 checks ALL PASS (11 levels load, ENEMY2 only in 7-11, unlock
  chain, reload, legacy relock, two AIs with correct owner both dispatch, 2-enemy defeat). Test files,
  logs and test saves deleted; real save untouched.

### Temporary developer unlock-all button (2026-12-13)
Report: `DEV_UNLOCK_REPORT.md` (Persian). Campaign map top bar has a debug-only button ("DEV: Unlock All"
/ "DEV: Locks OFF") in `campaign_select.gd` (`_dev_button`, `_on_dev_unlock_pressed`). It toggles
`CampaignManager.set_dev_unlock_all(on)` (session var `_dev_unlock_all`, default false, NOT saved;
`is_dev_unlock_all()` = var and `OS.is_debug_build()`). While on, `is_difficulty_unlocked` is true for
every known level, so panel/map/start_level locks open. The real rule is `_is_unlocked_by_progress` /
`_is_level_open_by_progress`, used by `_refresh_unlocked_ids`, `get_highest_unlocked_level_id`,
`get_current_campaign_level_id` and `record_victory`, so save, celebrations and map current-level stay
based on real wins. Headless test ALL PASS, real save hash unchanged; test deleted.

### Shop: team colors, patterns and tower models (complete, 2026-12-13)
Report: `SHOP_REPORT.md` (Persian). The campaign map has a **Shop** button (`campaign_select.gd`: `_shop`,
ui_cancel closes it). `shop_panel.gd` is a code-built overlay with tabs Colors / Two-Tone / Patterns /
Towers, a 5-column card grid, a preview swatch + label ("Your look: <color> + <pattern> | Tower: <model>")
and a debug-only "DEV +1000" coins button. Purely cosmetic; gameplay unchanged.
- **Catalog** `scripts/campaign/cosmetics.gd` (preload, no class_name). Item types: `color` (20, 100 coins),
  `two_tone` (10, 100 coins), `pattern` (stripes 300, checker 350, dots 400, zigzag 450, diamonds 500),
  `tower` (keep, wizard, pagoda, crystal, lighthouse at `TOWER_PRICE` 1000). Free defaults: `red`, `none`,
  `classic`. Slots: color + two_tone share the "color" slot; "pattern" and "tower" are separate
  (`slot_of`).
- **State** `CampaignManager`: `buy_cosmetic(id)` -> {ok, reason: unknown|owned|coins} (spends coins,
  owns, equips, saves, emits `wallet_changed` + `cosmetics_changed`), `equip_cosmetic`, `is_cosmetic_owned`,
  `is_cosmetic_equipped`, `get_equipped_color_id/pattern_id/tower_id`, `get_cosmetic_price`,
  `dev_add_coins` (debug builds only). Save key `"cosmetics": {owned, color, pattern, tower}`, optional;
  `_load_cosmetics` validates ids/slots and falls back to defaults.
- **Live look** `TeamColors` static vars `player_primary/secondary/two_tone/pattern/soldier/territory/tower`,
  set by `_apply_cosmetics()` via `set_player_look()` / `set_player_tower()`. Pattern textures are
  generated `Image`s, cached. Default red keeps the original soldier/territory constants.
- **Tower models** `scripts/towers/tower_skins.gd`: primitive meshes (cached, shared), per-tower material
  set from `make_materials()` (keys main/accent/glow/stone/dark/white/lamp). Models stand on the classic
  plinth (y 0.28) and stay under the label (y 4.55); a child "Spin" node (gems, light beams) is rotated in
  `TowerView._process` (processing only enabled when a Spin exists). `tower_view.gd` shows the shop
  model only for PLAYER towers (`_set_model`, `_color_skin`), hides Body/Ledge/Crown/Battlements/FlagPole/
  Door (Base stays), and pops the scale on change. Enemy/neutral towers always use the classic model.
- **Tests:** temp headless suites ALL PASS. Models: 5 built, classic hidden, enemy fallback. UI: Towers tab
  with 6 cards, other tabs 21/10/6. Buy/equip/save/reload: 29 checks on `user://test_shop_progress.json`.
  Real save hash unchanged; tests and test saves deleted.

### Levels 12-20 (complete, 2026-12-13, data only)
Report: `LEVELS_12_20_REPORT.md` (Persian). Nine new `LevelLayout` files `level_12..20.tres`; no code,
scene or menu change. Rewards come from the central table (no overrides). Scenery seeds 20241312..20241320.
- **12 The Long Valley** 72x28, 17 towers (P/E/E2/N 3/3/0/11): narrow corridor, central neutral fort 24.
- **13 Iron Siege** 60x40, 21 (3/4/0/14): 4-tower enemy ring around a neutral keep (0,0) of 26; the keep
  blocks the enemy city at start.
- **14 Blitz** 46x30, 17 (3/3/3/8): small map, red next to the player.
- **15 Scattered Lords** 64x40, 23 (4/3/0/16): 4 lone player corner towers (12 each), no player city.
- **16 Ring of Kingdoms** 60x40, 18 (3/3/3/9): three factions on a ring, central triangle of 18s.
- **17 The Great Wall** 66x40, 22 (3/4/0/15): wall of 24-26 keeps at x=0, weak gate (0,0) of 6.
- **18 Archipelago** 68x42, 21 (3/3/3/12): six 3-tower islands.
- **19 Underdog** 64x38, 22 (2/4/4/12): player has 2 towers and no city vs 4 red + 4 purple.
- **20 Empire's End** 74x44, 33 (3/6/6/18): two 6-tower empires, central citadel of 26.
- ENEMY2 levels are now 7-11, 14, 16, 18, 19, 20. Min edge margin 4, min tower gap 5.1.
- **Tests:** temp headless suite ALL PASS: 20 playable levels, 60 max medals, ids contiguous, positions
  inside the map, ENEMY2 only where intended, start cities computed with `closed_territory`, unlock
  chain 11->12 and 19->20 per difficulty, level 20 has no next level, each of 12-20 instantiated for 30
  frames with the right tower and AI count and no early game over. Real save hash unchanged; test
  files and test saves deleted.

### Main menu redesign, settings screen and central audio (complete, 2026-12-14)
Report: `MENU_SETTINGS_AUDIO_REPORT.md` (Persian). Cinematic dark title screen; fully working
Audio/Display/Gameplay settings; one audio service for the whole game. Gameplay rules untouched.
- **Main menu:** `scenes/menus/main_menu.tscn`, `scripts/ui/main_menu.gd`. Code-drawn animated
  backdrop (`menu_background.gd`: navy gradient, stars, dusk glows, two low-poly ridges, drifting
  mist/embers, vignette, 30 fps redraw), animated gold crest (`menu_emblem.gd`), DOMAIN logo,
  tagline and Play / Campaign, Settings, Exit. Normal/hover/pressed/focus styles, subtle hover
  scale, staggered intro over a black fade, fade-to-black on Play/Exit. Play ->
  `campaign_select.tscn`; Settings -> overlay; Exit -> `AudioManager.shutdown()` + quit.
  The old "Settings (coming soon)" disabled button is gone.
- **Settings overlay:** `scenes/menus/settings_panel.tscn` + `scripts/ui/settings_panel.gd`, built
  in code and opened from the menu (Esc/dim/Back close it). Audio: Master/Music/SFX/UI sliders with
  live % labels, Mute All, Test SFX (SFX bus). Display: resolution list filtered by the screen,
  Fullscreen (windowed when off), VSync, Apply, disabled with a note where the OS owns the window.
  Gameplay: Show tooltips and campaign-map scroll sensitivity (0.25x-2.0x); a note explains the
  battle camera is auto-fit, so there is no camera sensitivity. Footer: Reset to Default resets the
  open tab; Back returns to the menu. Tab content fades, keyboard focus follows the active tab.
- **Audio:** `scripts/audio/audio_manager.gd` + `default_bus_layout.tres` (Master/Music/SFX/UI).
  Menu/gameplay tracks fade through each other (never audibly layered), UI pool with cooldowns and
  hover suppression, SFX pool with cooldowns/voice caps. Every BaseButton is auto-wired with hover,
  keyboard focus and press sounds (metadata overrides documented above). Gameplay hooks:
  dispatch on successful player dispatch, combat (suppressed on a capture frame), capture/tower_lost
  from ownership changes, city_formed when the player's city count grows, victory/defeat jingles with
  music stopped at the result screen.
- **Settings store:** `scripts/core/game_settings.gd`, `user://settings.cfg`; applied at startup.
  Audio sliders apply live, drags save on a 0.4 s debounce, display is behind Apply, resets are
  immediate. `project.godot` autoload order is AudioManager, GameSettings, CampaignManager.
- **Audio assets:** `assets/audio/{ui,sfx,music}` + `CREDITS.md`; all CC0 (Kenney Interface/Impact/
  Music Jingles, OpenGameArt "The Field Of Dreams" and "Insistent"). Music normalized to -18 LUFS
  and re-encoded to Ogg with ffmpeg; no placeholder/silent files.
- **Tests:** temporary headless suite 53/53 PASS (buses, settings save/load/defaults for all three
  sections, set_display, music switching/no-op/stop, UI cooldown + hover suppression, SFX cooldown,
  tooltip hide/restore, menu scene + settings open/close + live slider + reset + Play->Campaign);
  level audio suite 8/8 PASS (gameplay music, idle silence, combat/capture hooks, capture follow-up
  suppression, result stop + defeat jingle); real-window display suite 4/4 PASS (1280x720, windowed,
  fullscreen, restore); visual PNG checks of the menu and all three tabs. Real campaign save hash
  unchanged. Test scripts/screenshots deleted. Normal windowed run had an empty stderr; headless
  forced exits can log the engine's Dummy-driver Ogg leak warning (see gotcha 18).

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
15. **`-s` scripts must not preload scripts that use autoload globals** (e.g. `shop_panel.gd` uses
    `CampaignManager`, `main_menu.gd`/`settings_panel.gd` use `AudioManager`/`GameSettings`): the `-s`
    script compiles before autoload globals exist ("Identifier not found: CampaignManager"). `load()`
    such scenes/scripts at runtime inside `_process`. `--check-only -s` on these files reports the same
    false error; the normal project run is the real parse check.
16. **Test saves leave `.bak` backups.** `ProgressStore` falls back to `<path>.bak` when the main file
    is missing, so a stale backup from an earlier run silently pre-fills a "fresh" test save. Delete
    `<path>`, `<path>.bak` and `<path>.tmp` before and after every test.
17. **Every BaseButton already has sounds.** `AudioManager` auto-wires buttons when they enter the
    tree. Do not connect extra UI sounds in screen scripts. If a screen plays its own result sound
    (panel open/close, buy confirm/error), set `button.set_meta(&"ui_sound", &"")`; use
    `set_meta(&"ui_silent", true)` to mute a button entirely. `UiArt.style_button()` clears the focus
    style, so call `UiArt.focus_ring(button, color)` after it when keyboard focus must be visible.
18. **Headless audio exit warning is a Dummy-driver artifact.** An Ogg stream still playing when the
    engine force-quits with `--quit-after` can log 4 leaked playback objects / 2 resources at exit.
    `AudioManager.shutdown()` is called on exit and the game stops music first; a normal windowed run
    (real audio driver) exits with empty stderr. Only headless test harnesses see the warning; do not
    "fix" gameplay code for it.
19. **Settings tests must redirect `GameSettings.save_path`** (e.g. `user://settings_test.cfg`) before
    changing values, and restore `GameSettings.SAVE_PATH` + `load_settings()` at the end. The real
    settings file is `user://settings.cfg`; the real campaign save is untouched by settings work.
20. **Volume sliders apply live but persist on a debounce.** `GameSettings.set_value(..., persist:
    false)` + `save_settings()` on close is intentional; do not save the ConfigFile on every
    `value_changed` during a drag.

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
- Historical: targeted 13 + regression 75 = 88 checks, all passing (2026-12-07).
- Current status (2026-12-14): menu/settings/audio suite 53/53, level audio 8/8, display 4/4,
  visual PNG checks of the menu and all three settings tabs; real campaign save hash unchanged.
  Test scripts, test saves and screenshots are deleted after the phase. Settings-only tests use
  `user://settings_test.cfg`; they must never write `user://settings.cfg`.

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
   `level_21.tres`).
2. Edit `map_size`, the `TowerSpawn` list (unique contiguous ids, owner 0/1/2/3 where 3 = second
   enemy; a second AI is created automatically when owner 3 exists, position, soldiers),
   `scenery_seed`; keep `show_tutorial = false`.
3. Check city geometry against `closed_territory.gd` (distance 17, convex hull, foreign tower
   blocks the city). `CampaignManager` discovers the file; a victory on difficulty d unlocks the
   next level on that same d automatically. No code, scene or menu change.
4. Set `display_name` and `description` in the layout (shown on the map and the level panel).
   Optional `reward_coins` / `reward_gems` ([Easy, Normal, Hard], 0 = central table). The campaign
   map grows by itself (one island per level, NODE_SPACING 220).

To change rewards globally edit `resources/configs/campaign_rewards.tres`.

To add a shop item:
- Color / two-tone / pattern: add a row to `ITEMS` in `scripts/campaign/cosmetics.gd` (a new pattern
  also needs its texture painter in `TeamColors.pattern_texture`).
- Tower model: add the id to `MODELS` in `scripts/towers/tower_skins.gd`, write a `_build_<id>` builder
  (use the material keys, stand on `PLINTH`, stay below y 4.55, optional "Spin" child), call it from
  `build()`, add a `"tower"` item in `cosmetics.gd`, and optionally a silhouette in
  `cosmetic_swatch.gd::_draw_tower()` (unknown ids draw the classic silhouette).

To add music / sounds:
- Put the file in `assets/audio/music|ui|sfx`, add an entry to `MUSIC_TRACKS`, `UI_SOUNDS` or
  `SFX_SOUNDS` in `scripts/audio/audio_manager.gd` (path, dB, cooldown; SFX also pitch/voices),
  then call `AudioManager.play_music(&"id")` / `play_ui` / `play_sfx`. Update `CREDITS.md` (CC0 or
  a compatible license only). Music files should be Ogg Vorbis, loopable and loudness-normalized.
- UI sounds are already automatic for buttons; only call `play_ui` for non-button events.

To add a setting:
- Add a default under `DEFAULTS` in `scripts/core/game_settings.gd`, extend `_sanitize` if the type
  needs clamping, add a row/control in `settings_panel.gd` and refresh logic; call
  `GameSettings.set_value(section, key, value)` (persist false + `_queue_save()` for drags).
  Save keys are section/key pairs in `user://settings.cfg`; resets use `reset_to_defaults(section)`.

## Release checklist / known limitations

- Optional: remove the temporary DEV unlock button from `campaign_select.gd` (hidden and inactive
  in release exports anyway).
- Optional: remove the temporary "DEV +1000" coins button from `shop_panel.gd` (`_build` header block,
  `_on_dev_coins_pressed`) and `CampaignManager.dev_add_coins` (both debug-only already).
- Difficulty is chosen per level in the level panel (difficulty cards) and the last choice is
  stored in the save file; default is Normal. Each difficulty has its own medal and reward.
- Half dispatch is a global rule (player and AI); an army never sends more than half a garrison.
- Levels 1-20 are playable (data-only layouts; 7-11, 14, 16, 18, 19 and 20 have two enemy factions). Each level/difficulty
  unlocks only after winning the previous level on the same difficulty. Ids up to `MIN_LISTED_LEVELS` without a layout
  would show "not available yet" (none currently).
- Audio, the main-menu settings screen and music/UI/SFX management are implemented (2026-12-14).
  No multiplayer yet. All audio is CC0 (see `assets/audio/CREDITS.md`).
- The settings screen has no language option yet: the project is English-only. Camera sensitivity
  is intentionally absent because the battle camera is auto-fitted; map wheel sensitivity is the
  gameplay-facing substitute.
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
