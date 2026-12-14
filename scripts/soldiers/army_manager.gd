extends Node
## Spawns and moves the individual soldier units for every dispatch order.
## Soldiers leave the source tower one by one (spawn_interval), walk to the
## destination with smooth movement, and report arrival back to
## TowerManager, which owns all combat resolution. Nodes are pooled and
## reused so long fights do not churn scene nodes.

const SoldierScene := preload("res://scenes/soldiers/soldier.tscn")
const TowerData := preload("res://scripts/towers/tower_data.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")

## Emitted after an arriving soldier's combat result has been resolved.
signal arrival_resolved(tower_id: int, owner_type: int, result: int)

@export var soldier_speed := 6.5
@export var spawn_interval := 0.08
@export var lane_spread := 1.1

var _tower_manager: Node
var _queues: Array = []
var _pool: Array = []
var _active: Array = []
var _materials: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_materials[TowerData.Owner.PLAYER] = _make_material(TeamColors.player_soldier)
	_materials[TowerData.Owner.ENEMY] = _make_material(TeamColors.ENEMY_SOLDIER)
	_materials[TowerData.Owner.ENEMY2] = _make_material(TeamColors.ENEMY2_SOLDIER)

func _make_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	mat.emission_enabled = true
	mat.emission = color * 0.35
	return mat

func setup(tower_manager: Node) -> void:
	_tower_manager = tower_manager
	_tower_manager.dispatch_requested.connect(_on_dispatch_requested)

func _on_dispatch_requested(source_id: int, target_id: int, owner_type: int, count: int) -> void:
	if count <= 0:
		return
	_queues.append({
		"source_id": source_id,
		"target_id": target_id,
		"owner_type": owner_type,
		"remaining": count,
		"accum": 0.0,
	})

func _process(delta: float) -> void:
	var i := 0
	while i < _queues.size():
		var queue: Dictionary = _queues[i]
		queue["accum"] = float(queue["accum"]) + delta
		while float(queue["accum"]) >= spawn_interval and int(queue["remaining"]) > 0:
			queue["accum"] = float(queue["accum"]) - spawn_interval
			var source_id: int = int(queue["source_id"])
			var source_owner: int = int(queue["owner_type"])
			var tower = _tower_manager.get_tower(source_id)
			# Stop safely if the source was captured mid-dispatch or ran dry.
			if tower == null or tower.owner_type != source_owner or tower.soldier_count <= 0:
				queue["remaining"] = 0
				break
			var taken_owner: int = _tower_manager.take_soldier(source_id)
			if taken_owner < 0:
				queue["remaining"] = 0
				break
			_spawn_soldier(source_id, int(queue["target_id"]), taken_owner)
			queue["remaining"] = int(queue["remaining"]) - 1
		if int(queue["remaining"]) <= 0:
			_queues.remove_at(i)
		else:
			i += 1

func _spawn_soldier(source_id: int, target_id: int, owner_type: int) -> void:
	var source = _tower_manager.get_tower(source_id)
	var target = _tower_manager.get_tower(target_id)
	if source == null or target == null:
		return
	var from_position: Vector3 = source.world_position + _random_offset(0.35, 1.5)
	var to_position: Vector3 = target.world_position + _random_offset(0.25, 1.1)
	from_position.y = 0.0
	to_position.y = 0.0
	var soldier: Node3D = _get_soldier()
	soldier.configure(owner_type, from_position, to_position, target_id, soldier_speed, _materials.get(owner_type, null))
	_active.append(soldier)

func _random_offset(min_radius: float, max_radius: float) -> Vector3:
	var angle := _rng.randf_range(0.0, TAU)
	var radius := _rng.randf_range(min_radius, max_radius)
	return Vector3(cos(angle), 0.0, sin(angle)) * radius

func _get_soldier() -> Node3D:
	if not _pool.is_empty():
		return _pool.pop_back()
	var soldier: Node3D = SoldierScene.instantiate()
	soldier.arrived.connect(_on_soldier_arrived)
	add_child(soldier)
	return soldier

func _on_soldier_arrived(soldier: Node3D) -> void:
	_active.erase(soldier)
	var tower_id: int = soldier.target_tower_id
	var owner_type: int = soldier.owner_type
	var result: int = _tower_manager.resolve_soldier_arrival(tower_id, owner_type)
	soldier.deactivate()
	_pool.append(soldier)
	arrival_resolved.emit(tower_id, owner_type, result)

func get_active_soldier_count() -> int:
	return _active.size()

func get_queued_soldier_count() -> int:
	var total := 0
	for queue in _queues:
		total += int(queue["remaining"])
	return total

func get_pool_size() -> int:
	return _pool.size()
