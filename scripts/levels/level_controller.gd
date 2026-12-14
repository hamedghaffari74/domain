extends Node3D
## Shared gameplay controller for EVERY campaign level.
##
## There is a single level scene (scenes/levels/level.tscn). What makes one
## level different from another is only its LevelLayout resource
## (resources/levels/level_XX.tres): map size, tower list, optional balance
## override, tutorial flag and scenery seed. CampaignManager tells this
## controller which level is being played.
##
## HUD, tutorial and result screen are separate scenes instanced under UI,
## so their look is edited once for all levels. Game rules stay in the
## systems; this script only wires them together and translates player
## input into the same dispatch command the AI uses.

const TowerData := preload("res://scripts/towers/tower_data.gd")
const TowerViewScene := preload("res://scenes/towers/tower.tscn")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")
const EnemyAIScript := preload("res://scripts/ai/enemy_ai.gd")
## Every AI-controlled faction. ENEMY2 only appears in levels 7+; the two
## enemies are hostile to the player and to each other (free-for-all).
const ENEMY_OWNERS: Array[int] = [TowerData.Owner.ENEMY, TowerData.Owner.ENEMY2]

## Used when the scene is run directly from the editor (F6) or the campaign
## has no layout for the current level id.
const FALLBACK_LAYOUT_PATH := "res://resources/levels/level_01.tres"

@onready var _board: Node3D = $MapBoard
@onready var _camera: Camera3D = $MapCamera
@onready var _tower_manager: Node = $TowerManager
@onready var _army_manager: Node = $ArmyManager
@onready var _territory: Node3D = $Territory
@onready var _city: Node3D = $Buildings
@onready var _scenery: Node3D = $Scenery
@onready var _ai: Node = $EnemyAI
@onready var _tower_root: Node3D = $Towers
@onready var _hud: Control = $UI/HUD
@onready var _tutorial: Control = $UI/Tutorial
@onready var _result_screen: Control = $UI/ResultScreen

var _layout: Resource
var _level_id := 1
var _tower_views: Dictionary = {}
var _drag_source := -1
var _drag_target := -1
var _game_over := false
var _player_captures := 0
var _difficulty: int = DifficultyPresets.Level.NORMAL
var _enemy_production_multiplier := 1.0
var _current_player_production_rate := 1.0
## One AI controller per enemy faction present in the layout.
var _ais: Array = []
## True when the layout starts with two enemy factions (levels 7+).
var _multi_enemy := false
## Audio bookkeeping only (never read by game rules): last known owner per
## tower and the player's city count, used to pick capture / lost / city
## sounds, plus the frame of the last capture sound so the combat hit that
## TowerManager emits right after a capture does not double it.
var _known_owners: Dictionary = {}
var _player_city_count := 0
var _capture_sound_frame := -1

func _ready() -> void:
	_layout = _load_layout()
	_apply_layout()
	_army_manager.setup(_tower_manager)
	_setup_ais()
	var towers: Array = _tower_manager.get_towers()
	_territory.build(towers)
	_spawn_tower_views()
	_city.build(_territory, towers)
	_scenery.build(_territory, towers)

	_tower_manager.soldier_count_changed.connect(_on_soldier_count_changed)
	_tower_manager.capacity_changed.connect(_on_capacity_changed)
	_tower_manager.tower_captured.connect(_on_tower_captured)
	_tower_manager.combat_occurred.connect(_on_combat_occurred)
	_territory.territory_updated.connect(_on_territory_updated)

	_hud.back_pressed.connect(_on_back_pressed)
	_result_screen.retry_pressed.connect(_on_retry_pressed)
	_result_screen.campaign_pressed.connect(_on_back_pressed)
	_tutorial.highlight_requested.connect(_on_tutorial_highlight)

	for tower in towers:
		_known_owners[tower.id] = tower.owner_type
	_player_city_count = int(_territory.get_owner_city_count(TowerData.Owner.PLAYER))
	AudioManager.play_music(&"gameplay")

	_apply_difficulty()
	_recalculate_capacities()
	_update_hud()
	if _layout.show_tutorial:
		_tutorial.begin(CampaignManager.get_tutorial_step(), CampaignManager.is_tutorial_skipped())

## The scene's EnemyAI plays ENEMY. If the layout also has ENEMY2 towers a
## second controller is created for that faction with the same rules.
func _setup_ais() -> void:
	_ai.owner_id = TowerData.Owner.ENEMY
	_ais = [_ai]
	_multi_enemy = false
	for tower in _tower_manager.get_towers():
		if tower.owner_type == TowerData.Owner.ENEMY2:
			_multi_enemy = true
			break
	if _multi_enemy:
		var ai2: Node = EnemyAIScript.new()
		ai2.name = "EnemyAI2"
		ai2.owner_id = TowerData.Owner.ENEMY2
		add_child(ai2)
		_ais.append(ai2)
	for ai in _ais:
		ai.setup(_tower_manager)

# --- Level data ----------------------------------------------------------

func _load_layout() -> Resource:
	_level_id = CampaignManager.get_current_level_id()
	var path: String = FALLBACK_LAYOUT_PATH
	var level = CampaignManager.get_level(_level_id)
	if level != null and not level.layout_path.is_empty():
		path = level.layout_path
	else:
		_level_id = 1
	var layout: Resource = load(path)
	if layout == null and path != FALLBACK_LAYOUT_PATH:
		push_error("Level: could not load layout %s, falling back to Level 1" % path)
		_level_id = 1
		layout = load(FALLBACK_LAYOUT_PATH)
	return layout

## Pushes the layout into every system that depends on the map: board,
## camera framing, territory bounds, scenery, and the tower list.
func _apply_layout() -> void:
	var map_size: Vector2 = _layout.map_size
	_board.build(map_size)
	_camera.configure(map_size + Vector2.ONE)
	_territory.map_half_width = map_size.x * 0.5
	_territory.map_half_depth = map_size.y * 0.5
	_scenery.configure(map_size * 0.5 - Vector2(0.5, 0.5), int(_layout.scenery_seed), int(_layout.scenery_count))
	_tower_manager.load_layout(_layout)
	_board.build_walls(_tower_manager.get_walls())

func _spawn_tower_views() -> void:
	for data in _tower_manager.get_towers():
		var view := TowerViewScene.instantiate()
		_tower_root.add_child(view)
		view.setup(data)
		_tower_views[data.id] = view

# --- Player input: drag from owned tower to any other tower -------------

func _unhandled_input(event: InputEvent) -> void:
	if _game_over:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_drag(event.position)
		else:
			_end_drag(event.position)
	elif event is InputEventMouseMotion and _drag_source != -1:
		_update_drag_hover(event.position)

func _begin_drag(screen_position: Vector2) -> void:
	var tower_id := _tower_at_screen(screen_position)
	if tower_id == -1:
		return
	var tower = _tower_manager.get_tower(tower_id)
	if tower == null or tower.owner_type != TowerData.Owner.PLAYER:
		return
	if tower.soldier_count < 2:
		return
	_drag_source = tower_id
	_drag_target = -1
	var view = _tower_views.get(tower_id, null)
	if view != null:
		view.set_highlight(true, Color(1.0, 0.9, 0.4))
	_update_drag_hover(screen_position)

func _update_drag_hover(screen_position: Vector2) -> void:
	var tower_id := _tower_at_screen(screen_position)
	if tower_id == _drag_target:
		return
	_clear_target_highlight()
	_drag_target = tower_id
	if _drag_target != -1 and _drag_target != _drag_source:
		var view = _tower_views.get(_drag_target, null)
		if view != null:
			view.set_highlight(true, Color(1.0, 0.75, 0.3))

func _end_drag(screen_position: Vector2) -> void:
	if _drag_source == -1:
		return
	_update_drag_hover(screen_position)
	var source_id := _drag_source
	var target_id := _drag_target
	_clear_target_highlight()
	var source_view = _tower_views.get(source_id, null)
	if source_view != null:
		source_view.set_highlight(false)
	_drag_source = -1
	_drag_target = -1
	if target_id == -1 or target_id == source_id:
		return
	var source = _tower_manager.get_tower(source_id)
	var target = _tower_manager.get_tower(target_id)
	if source != null and target != null and _tower_manager.is_route_blocked(source.world_position, target.world_position):
		AudioManager.play_ui(&"error")
		return
	if _tower_manager.request_dispatch(source_id, target_id):
		AudioManager.play_sfx(&"dispatch")
		_tutorial.notify_event("dispatch")

func _clear_target_highlight() -> void:
	if _drag_target != -1 and _drag_target != _drag_source:
		var previous = _tower_views.get(_drag_target, null)
		if previous != null:
			previous.set_highlight(false)

## Finds the tower under a screen position using a ray against the plane at
## tower body height, then a radius check in world space.
func _tower_at_screen(screen_position: Vector2) -> int:
	var origin := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	var hit = Plane(Vector3.UP, 0.9).intersects_ray(origin, direction)
	if hit == null:
		return -1
	var best_id := -1
	var best_distance := 2.4
	for tower in _tower_manager.get_towers():
		var delta := Vector2(hit.x - tower.world_position.x, hit.z - tower.world_position.z)
		var distance := delta.length()
		if distance < best_distance:
			best_distance = distance
			best_id = tower.id
	return best_id

# --- Game state reactions ------------------------------------------------

func _on_soldier_count_changed(tower_id: int, new_count: int) -> void:
	var view = _tower_views.get(tower_id, null)
	if view != null:
		view.update_soldier_count(new_count)
	_update_hud()

func _on_capacity_changed(_tower_id: int, _new_capacity: int) -> void:
	_update_hud()

func _on_combat_occurred(tower_id: int) -> void:
	var view = _tower_views.get(tower_id, null)
	if view != null:
		view.flash_combat()
	# AudioManager rate-limits this (cooldown + voice cap) for big battles.
	if not _game_over and Engine.get_process_frames() != _capture_sound_frame:
		AudioManager.play_sfx(&"combat")

func _on_tower_captured(tower_id: int, new_owner: int) -> void:
	var previous_owner: int = int(_known_owners.get(tower_id, -1))
	_known_owners[tower_id] = new_owner
	if not _game_over:
		if new_owner == TowerData.Owner.PLAYER:
			AudioManager.play_sfx(&"capture")
			_capture_sound_frame = Engine.get_process_frames()
		elif previous_owner == TowerData.Owner.PLAYER:
			AudioManager.play_sfx(&"tower_lost")
			_capture_sound_frame = Engine.get_process_frames()
	_territory.apply_owner(tower_id, new_owner)
	# apply_owner rebuilds the loop graph and emits territory_updated, which
	# recalculates capacity/production, rebuilds cities, and refreshes HUD.
	var view = _tower_views.get(tower_id, null)
	if view != null:
		view.update_ownership(new_owner, true)
	if new_owner == TowerData.Owner.PLAYER:
		_player_captures += 1
		_tutorial.notify_event("capture")
	_check_game_over()
	_update_hud()

func _on_territory_updated() -> void:
	_recalculate_capacities()
	var towers: Array = _tower_manager.get_towers()
	_city.build(_territory, towers)
	_scenery.build(_territory, towers)
	var cities: int = int(_territory.get_owner_city_count(TowerData.Owner.PLAYER))
	if cities > _player_city_count and not _game_over:
		AudioManager.play_sfx(&"city_formed")
	_player_city_count = cities
	_update_hud()

## Reads the difficulty chosen on the campaign screen and applies it to the
## enemy side only: starting soldiers, production multiplier, and AI preset.
func _apply_difficulty() -> void:
	_difficulty = CampaignManager.get_difficulty()
	var preset: Dictionary = DifficultyPresets.get_preset(_difficulty)
	_enemy_production_multiplier = float(preset["enemy_production_multiplier"])
	for tower in _tower_manager.get_towers():
		if ENEMY_OWNERS.has(tower.owner_type):
			tower.soldier_count = int(preset["enemy_start_soldiers"])
			var view = _tower_views.get(tower.id, null)
			if view != null:
				view.update_soldier_count(tower.soldier_count)
			tower.production_rate = float(_tower_manager.config.production_rate) * _enemy_production_multiplier
	for ai in _ais:
		ai.apply_difficulty(_difficulty)
	_hud.set_difficulty(str(preset["label"]))

func _recalculate_capacities() -> void:
	var base: int = _tower_manager.config.base_capacity
	var area_per_bonus: float = _tower_manager.config.area_per_capacity_bonus
	var bonus: int = _tower_manager.config.capacity_bonus
	var player_area: float = _territory.get_owner_area(TowerData.Owner.PLAYER)
	var player_bonus := int(floor(player_area / area_per_bonus)) * bonus
	_tower_manager.set_owner_capacity(TowerData.Owner.PLAYER, base + player_bonus)
	var enemy_areas: Dictionary = {}
	for enemy_owner in ENEMY_OWNERS:
		var enemy_area: float = _territory.get_owner_area(enemy_owner)
		enemy_areas[enemy_owner] = enemy_area
		var enemy_bonus := int(floor(enemy_area / area_per_bonus)) * bonus
		_tower_manager.set_owner_capacity(enemy_owner, base + enemy_bonus)
	_recalculate_production_rates(player_area, enemy_areas)

## Territory-based production progression (grows far slower than capacity):
## rate = base_rate + floor(area / area_per_production_bonus) * production_bonus.
## The enemy's difficulty multiplier is kept as a separate factor on top.
func _recalculate_production_rates(player_area: float, enemy_areas: Dictionary) -> void:
	var base_rate: float = _tower_manager.config.production_rate
	var area_per_bonus: float = _tower_manager.config.area_per_production_bonus
	var bonus: float = _tower_manager.config.production_bonus
	var player_rate: float = base_rate + float(floor(player_area / area_per_bonus)) * bonus
	_current_player_production_rate = player_rate
	_tower_manager.set_owner_production_rate(TowerData.Owner.PLAYER, player_rate)
	for enemy_owner in enemy_areas.keys():
		var enemy_area: float = float(enemy_areas[enemy_owner])
		var enemy_rate: float = (base_rate + float(floor(enemy_area / area_per_bonus)) * bonus) * _enemy_production_multiplier
		_tower_manager.set_owner_production_rate(int(enemy_owner), enemy_rate)

func _update_hud() -> void:
	var player_area: float = _territory.get_owner_area(TowerData.Owner.PLAYER)
	var total_area: float = _territory.get_total_area()
	var percent := 0.0
	if total_area > 0.0:
		percent = player_area / total_area * 100.0
	_hud.update_stats({
		"percent": percent,
		"area": player_area,
		"cities": _territory.get_owner_city_count(TowerData.Owner.PLAYER),
		"soldiers": _tower_manager.get_total_soldiers(TowerData.Owner.PLAYER),
		"towers_owned": _tower_manager.get_owned_tower_count(TowerData.Owner.PLAYER),
		"tower_total": _tower_manager.get_tower_count(),
		"capacity": _tower_manager.get_owner_capacity(TowerData.Owner.PLAYER),
		"production": _current_player_production_rate,
		"population": _territory.get_owner_population(TowerData.Owner.PLAYER),
	})

func _check_game_over() -> void:
	if _game_over:
		return
	var total: int = _tower_manager.get_tower_count()
	if _tower_manager.get_owned_tower_count(TowerData.Owner.PLAYER) == total:
		_show_result(true)
		return
	# Defeat: the enemy factions together hold every tower (identical to the
	# old rule on single-enemy levels 1-6). With two enemies (levels 7+) the
	# player also loses as soon as they hold no tower at all, so they never
	# wait while the two enemies fight over the remaining towers.
	var enemy_total := 0
	for enemy_owner in ENEMY_OWNERS:
		enemy_total += int(_tower_manager.get_owned_tower_count(enemy_owner))
	if enemy_total == total:
		_show_result(false)
	elif _multi_enemy and _tower_manager.get_owned_tower_count(TowerData.Owner.PLAYER) == 0:
		_show_result(false)

func _show_result(victory: bool) -> void:
	_game_over = true
	# Music fades out under the result jingle; Retry restarts the gameplay
	# track and Continue/Back return to the menu track.
	AudioManager.stop_music(0.8)
	AudioManager.play_sfx(&"victory" if victory else &"defeat")
	_drag_source = -1
	_drag_target = -1
	if victory:
		# The only place a victory is recorded: marks just this level and the
		# difficulty of this run, awards its medal, pays its reward once and
		# saves immediately. Defeat and quitting never reach this.
		var result: Dictionary = CampaignManager.record_victory(_level_id, _difficulty)
		var title: String = "Level %d" % _level_id
		var level = CampaignManager.get_level(_level_id)
		if level != null:
			title = level.get_title()
		var message := "You captured every tower."
		var unlocked_id: int = int(result.get("unlocked_level_id", -1))
		if unlocked_id != -1:
			var unlocked_d: int = int(result.get("unlocked_difficulty", _difficulty))
			message += "\nLevel %d (%s) has been unlocked." % [unlocked_id, DifficultyPresets.label_for(unlocked_d)]
		elif CampaignManager.get_next_level_id(_level_id) == -1:
			message += "\nCampaign complete!"
		_result_screen.show_victory(title, result, message)
	else:
		var defeat_text := "The enemy captured every tower."
		if _multi_enemy:
			defeat_text = "You lost all of your towers."
		_result_screen.show_result(false, defeat_text)

func _on_tutorial_highlight(kind: String, tower_id: int) -> void:
	if kind == "player_tower":
		_pulse_tower_highlight(tower_id)
	elif kind == "capacity":
		_hud.pulse_capacity()

func _pulse_tower_highlight(tower_id: int) -> void:
	var view = _tower_views.get(tower_id, null)
	if view == null:
		return
	view.set_highlight(true, Color(1.0, 0.9, 0.4))
	await get_tree().create_timer(5.0).timeout
	if tower_id != _drag_source and tower_id != _drag_target:
		view.set_highlight(false)

# --- UI buttons ----------------------------------------------------------

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/campaign_select.tscn")

func _on_retry_pressed() -> void:
	get_tree().reload_current_scene()
