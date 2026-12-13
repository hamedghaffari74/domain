# Phase 0 Report — Project Inspection and Architecture

Project: Domain (2.5D tower-conquest strategy game)
Scope: Inspection and architecture planning only. No gameplay implemented.

## 1. Existing project status (before Phase 0)
- Engine: Godot 4.7, GDScript, feature preset "Mobile".
- Display: stretch mode `canvas_items`, aspect `expand`.
- Physics: Jolt Physics (3D).
- Rendering: `rendering_method = "mobile"`, Windows driver `d3d12`.
- Content before this phase: only the default scaffold — `project.godot`, `icon.svg` (+ import), `.gitignore`, `.gitattributes`, `.editorconfig`, and the engine-managed `.godot/` cache. No scenes, no scripts, no prior architecture. Nothing needed to be removed, migrated, or reconciled.
- Conclusion: the existing configuration (mobile renderer, Jolt physics, canvas_items stretch) is suitable as-is for a 2.5D top-down strategy game viewed through an orthographic camera. No engine settings were changed in this phase.

## 2. Proposed / created folder structure
```
scenes/
  menus/      main menu, campaign/level-select, reusable UI pieces (level button)
  levels/     per-level gameplay scenes (level_01, level_02, ...)
  towers/     tower scene(s) and visuals
  soldiers/   soldier unit scene(s) and visuals
  ui/         HUD, tutorial messages, victory/defeat screens

scripts/
  core/       shared singletons/utilities (e.g. GameConfig resource script)
  campaign/   level list data, unlock/progression state, save/load
  towers/     tower ownership + production logic
  soldiers/   soldier movement + combat logic
  territory/  Voronoi partition + area calculation
  ai/         enemy decision-making
  ui/         UI controller scripts (menus, HUD)

resources/
  configs/    .tres data instances (GameConfig, future level/balance data)
  materials/  shared materials for towers/soldiers/territory

assets/
  models/     simple procedural/primitive meshes, if any are authored
  textures/   minimal textures (most visuals are flat colors/materials)
  fonts/      UI fonts
```
Empty folders were seeded with a placeholder file so git tracks them; these disappear naturally once real files are added.

## 3. System responsibilities and communication plan
- **Separation of logic and presentation**: gameplay systems (tower ownership, combat, territory math) do not reach into UI/visual nodes directly.
- **Centralized ownership changes**: tower ownership changes go through a single gameplay-system entry point — not scattered across scripts — so a future multiplayer sync layer has one place to replicate from.
- **Signal-based communication**: cross-system notifications (tower captured, soldier arrived, territory changed) are emitted as signals from the owning system, rather than systems holding hard references to each other. This keeps territory/UI/AI reactive and keeps player identity out of individual gameplay scripts (per the multiplayer-readiness goal in the master instructions).
- **Config-driven values**: `scripts/core/game_config.gd` defines a `GameConfig` Resource class; `resources/configs/game_config.tres` is the default data instance (base tower capacity, production rate, starting soldier counts, territory capacity-bonus formula inputs, soldier move speed/spawn interval). Gameplay scripts read from an injected `GameConfig` resource instead of hardcoding numbers.
- **Campaign/save system** (`scripts/campaign/`): owns the unlocked-level list and persistence. Scoped for Phase 1, not built in Phase 0.
- **Territory/Voronoi** (`scripts/territory/`): will depend only on tower positions (never soldier counts), matching the fixed-geometry rule, and will expose per-owner area for the capacity formula and UI. Not built in Phase 0.

## 4. Files created in Phase 0
- `scripts/core/game_config.gd` — `GameConfig` Resource class centralizing balancing values.
- `resources/configs/game_config.tres` — default `GameConfig` data instance with the initial values from the master instructions (base capacity 20, production rate 1/s, player/enemy start soldiers 15, territory bonus formula inputs, soldier move speed).
- `ARCHITECTURE.md` — internal architecture notes (same content as this report, kept at the project root for ongoing reference during development).
- Folder scaffolding listed in section 2.

## 5. Technical decisions
- Kept Jolt Physics and the mobile rendering method unchanged — both fit a simple-geometry, performance-focused top-down game.
- No autoload singletons, tower/soldier scenes, or save system were created in Phase 0 — out of scope per the master instructions' scope-protection rule.

## 6. Open items requiring approval
- None blocking. The project was greenfield, so there was no conflicting structure or legacy code to reconcile.

Phase 0 complete. Phase 1 (main menu and campaign level selection) begins after this report, per explicit instruction.
