extends Node
## Autoload singleton: owns the campaign level list and unlocked-level
## progression, and persists it to disk so progress survives app
## restarts. Menu and gameplay scenes only ever read/write progression
## through this singleton; they never touch the save file or level list
## directly. This keeps the menu free of per-level logic (requirement 12)
## and keeps progression centralized, matching the master instructions'
## multiplayer-readiness principle (no gameplay state hidden in UI nodes).

signal progression_changed

# Referenced via preload rather than relying on LevelData's global class_name,
# so this autoload resolves the type even on a first headless run before
# Godot has built its global script class cache (avoids a "Could not find
# type LevelData" parse error order-of-load issue for autoloads).
const LevelData := preload("res://scripts/campaign/level_data.gd")

const SAVE_PATH := "user://campaign_progress.json"
## Every level runs this one scene; only its layout file differs.
const LEVEL_SCENE_PATH := "res://scenes/levels/level.tscn"
const LEVEL_LAYOUT_PATTERN := "res://resources/levels/level_%02d.tres"
## Placeholder entries ("not available yet") fill the list up to this count.
const MIN_LISTED_LEVELS := 5

var _level_list: Array[LevelData] = []
var _unlocked_ids: Array[int] = [1] # Level 1 is always unlocked by default.
# Tutorial progress is part of the same save file so completed steps never
# repeat across sessions (Phase 6 requirement).
var _tutorial_step: int = 0
var _tutorial_skipped: bool = false
# Enemy difficulty selected on the campaign screen (0 Easy, 1 Normal, 2 Hard).
var _difficulty: int = 1
# Level currently being played (session only, not saved). Retry keeps it.
var _current_level_id: int = 1

func _ready() -> void:
	_level_list = _build_default_level_list()
	_load_progress()

func get_level_list() -> Array[LevelData]:
	return _level_list

func get_level(id: int) -> LevelData:
	for level in _level_list:
		if level.id == id:
			return level
	return null

func is_level_unlocked(id: int) -> bool:
	return _unlocked_ids.has(id)

func unlock_level(id: int) -> void:
	if get_level(id) == null:
		push_warning("CampaignManager: tried to unlock unknown level id %d" % id)
		return
	if not _unlocked_ids.has(id):
		_unlocked_ids.append(id)
		_save_progress()
		progression_changed.emit()

## Call this when a level's win condition is reached. Unlocks the next
## level in list order, if one exists. This is the real progression entry
## point gameplay code should call after a victory in a later phase.
func complete_level(id: int) -> void:
	var next_id := _get_next_level_id(id)
	if next_id != -1:
		unlock_level(next_id)

func _get_next_level_id(current_id: int) -> int:
	for i in _level_list.size():
		if _level_list[i].id == current_id:
			if i + 1 < _level_list.size():
				return _level_list[i + 1].id
			return -1
	return -1

## Level list built from the layout files on disk: every
## res://resources/levels/level_XX.tres (01, 02, 03 ... with no gaps) becomes
## a playable level that runs the shared level scene. Adding a level means
## adding one .tres file; no code or menu change. Ids after the last layout
## are listed as "not available yet" placeholders up to MIN_LISTED_LEVELS.
func _build_default_level_list() -> Array[LevelData]:
	var list: Array[LevelData] = []
	var id := 1
	while ResourceLoader.exists(layout_path_for(id)):
		list.append(_make_level(id, "Level %d" % id, LEVEL_SCENE_PATH, layout_path_for(id)))
		id += 1
	while id <= MIN_LISTED_LEVELS:
		list.append(_make_level(id, "Level %d" % id, "", ""))
		id += 1
	return list

func layout_path_for(id: int) -> String:
	return LEVEL_LAYOUT_PATTERN % id

func _make_level(id: int, display_name: String, scene_path: String, layout_path: String) -> LevelData:
	var level := LevelData.new()
	level.id = id
	level.display_name = display_name
	level.scene_path = scene_path
	level.layout_path = layout_path
	return level

## Opens a level through the shared level scene and remembers which level is
## being played, so the level controller (and Retry) load the right layout.
func start_level(id: int) -> bool:
	var level := get_level(id)
	if level == null or level.scene_path.is_empty():
		return false
	_current_level_id = id
	get_tree().change_scene_to_file(level.scene_path)
	return true

func get_current_level_id() -> int:
	return _current_level_id

## Next level id in list order, or -1 after the last level.
func get_next_level_id(current_id: int) -> int:
	return _get_next_level_id(current_id)

func get_tutorial_step() -> int:
	return _tutorial_step

func set_tutorial_step(step: int) -> void:
	if step == _tutorial_step:
		return
	_tutorial_step = step
	_save_progress()

func is_tutorial_skipped() -> bool:
	return _tutorial_skipped

func skip_tutorial() -> void:
	if _tutorial_skipped:
		return
	_tutorial_skipped = true
	_save_progress()

func get_difficulty() -> int:
	return _difficulty

func set_difficulty(value: int) -> void:
	var clamped := clampi(value, 0, 2)
	if clamped == _difficulty:
		return
	_difficulty = clamped
	_save_progress()

func _save_progress() -> void:
	var data := {
		"unlocked": _unlocked_ids,
		"tutorial_step": _tutorial_step,
		"tutorial_skipped": _tutorial_skipped,
		"difficulty": _difficulty,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("CampaignManager: failed to open save file for writing (err %d)" % FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(data))
	file.close()

func _load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("CampaignManager: failed to open save file for reading (err %d)" % FileAccess.get_open_error())
		return
	var text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) == TYPE_DICTIONARY and parsed.has("unlocked"):
		var loaded_ids: Array[int] = []
		for v in parsed["unlocked"]:
			if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
				loaded_ids.append(int(v))
		if loaded_ids.size() > 0:
			_unlocked_ids = loaded_ids
	if parsed.has("tutorial_step"):
		var step_value = parsed["tutorial_step"]
		if typeof(step_value) == TYPE_FLOAT or typeof(step_value) == TYPE_INT:
			_tutorial_step = int(step_value)
	if parsed.has("tutorial_skipped"):
		_tutorial_skipped = bool(parsed["tutorial_skipped"])
	if parsed.has("difficulty"):
		var difficulty_value = parsed["difficulty"]
		if typeof(difficulty_value) == TYPE_FLOAT or typeof(difficulty_value) == TYPE_INT:
			_difficulty = clampi(int(difficulty_value), 0, 2)
	if not _unlocked_ids.has(1):
		_unlocked_ids.append(1) # Level 1 must always be unlocked.
