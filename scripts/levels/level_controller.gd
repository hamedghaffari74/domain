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

func _ready() -> void:
	_layout = _load_layout()
	_apply_layout()
	_army_manager.setup(_tower_manager)
	_ai.setup(_tower_manager)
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

	_apply_difficulty()
	_recalculate_capacities()
	_update_hud()
	if _layout.show_tutorial:
		_tutorial.begin(CampaignManager.get_tutorial_step(), CampaignManager.is_tutorial_skipped())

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
	if _tower_manager.request_dispatch(source_id, target_id):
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

func _on_tower_captured(tower_id: int, new_owner: int) -> void:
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
	_update_hud()

## Reads the difficulty chosen on the campaign screen and applies it to the
## enemy side only: starting soldiers, production multiplier, and AI preset.
func _apply_difficulty() -> void:
	_difficulty = CampaignManager.get_difficulty()
	var preset: Dictionary = DifficultyPresets.get_preset(_difficulty)
	_enemy_production_multiplier = float(preset["enemy_production_multiplier"])
	for tower in _tower_manager.get_towers():
		if tower.owner_type == TowerData.Owner.ENEMY:
			tower.soldier_count = int(preset["enemy_start_soldiers"])
			var view = _tower_views.get(tower.id, null)
			if view != null:
				view.update_soldier_count(tower.soldier_count)
			tower.production_rate = float(_tower_manager.config.production_rate) * _enemy_production_multiplier
	_ai.apply_difficulty(_difficulty)
	_hud.set_difficulty(str(preset["label"]))

func _recalculate_capacities() -> void:
	var base: int = _tower_manager.config.base_capacity
	var area_per_bonus: float = _tower_manager.config.area_per_capacity_bonus
	var bonus: int = _tower_manager.config.capacity_bonus
	var player_area: float = _territory.get_owner_area(TowerData.Owner.PLAYER)
	var enemy_area: float = _territory.get_owner_area(TowerData.Owner.ENEMY)
	var player_bonus := int(floor(player_area / area_per_bonus)) * bonus
	var enemy_bonus := int(floor(enemy_area / area_per_bonus)) * bonus
	_tower_manager.set_owner_capacity(TowerData.Owner.PLAYER, base + player_bonus)
	_tower_manager.set_owner_capacity(TowerData.Owner.ENEMY, base + enemy_bonus)
	_recalculate_production_rates(player_area, enemy_area)

## Territory-based production progression (grows far slower than capacity):
## rate = base_rate + floor(area / area_per_production_bonus) * production_bonus.
## The enemy's difficulty multiplier is kept as a separate factor on top.
func _recalculate_production_rates(player_area: float, enemy_area: float) -> void:
	var base_rate: float = _tower_manager.config.production_rate
	var area_per_bonus: float = _tower_manager.config.area_per_production_bonus
	var bonus: float = _tower_manager.config.production_bonus
	var player_rate: float = base_rate + float(floor(player_area / area_per_bonus)) * bonus
	var enemy_rate: float = (base_rate + float(floor(enemy_area / area_per_bonus)) * bonus) * _enemy_production_multiplier
	_current_player_production_rate = player_rate
	_tower_manager.set_owner_production_rate(TowerData.Owner.PLAYER, player_rate)
	_tower_manager.set_owner_production_rate(TowerData.Owner.ENEMY, enemy_rate)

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
	elif _tower_manager.get_owned_tower_count(TowerData.Owner.ENEMY) == total:
		_show_result(false)

func _show_result(victory: bool) -> void:
	_game_over = true
	_drag_source = -1
	_drag_target = -1
	if victory:
		var next_id: int = CampaignManager.get_next_level_id(_level_id)
		CampaignManager.complete_level(_level_id)
		var message := "You captured every tower."
		if next_id != -1:
			message += "\nLevel %d has been unlocked." % next_id
		else:
			message += "\nCampaign complete!"
		_result_screen.show_result(true, message)
	else:
		_result_screen.show_result(false, "The enemy captured every tower.")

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
