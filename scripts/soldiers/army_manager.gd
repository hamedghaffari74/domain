extends Node
## Spawns and moves the individual soldier units for every dispatch order.
## Soldiers leave the source tower one by one (spawn_interval), walk to the
## destination with smooth movement, and report arrival back to
## TowerManager, which owns all combat resolution. Nodes are pooled and
## reused so long fights do not churn scene nodes.
##
## Rendering: all moving soldiers are batched into one MultiMeshInstance3D
## per owner (player / enemy / enemy2), so a battle with dozens of units
## costs at most three draw calls instead of one per soldier. Each owner's
## batch uses a merged, vertex-colored humanoid mesh (shop troop skins for
## the player, default Footman for enemies) shared by every soldier of that
## team, so visuals stay rich with the same one-draw-call-per-owner budget.
## The pooled Soldier nodes still own movement/arrival; their scene mesh is
## hidden.

const SoldierScene := preload("res://scenes/soldiers/soldier.tscn")
const SoldierSkins := preload("res://scripts/soldiers/soldier_skins.gd")
const TowerData := preload("res://scripts/towers/tower_data.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")

## Emitted after an arriving soldier's combat result has been resolved.
signal arrival_resolved(tower_id: int, owner_type: int, result: int)

const INITIAL_BATCH_CAPACITY := 16
const RENDER_OWNERS: Array[int] = [
	TowerData.Owner.PLAYER,
	TowerData.Owner.ENEMY,
	TowerData.Owner.ENEMY2,
]

@export var soldier_speed := 6.5
@export var spawn_interval := 0.08
@export var lane_spread := 1.1

var _tower_manager: Node
var _queues: Array = []
var _pool: Array = []
var _active: Array = []
var _rng := RandomNumberGenerator.new()
## Online guest: spawn moving soldiers as visuals only from host dispatch
## events; never take soldiers or resolve combat locally.
var _visual_only := false
## Royal Siege Workshop bonus: player soldiers march this much faster.
## Kept at 1.0 for symmetric online matches and tests.
var player_speed_multiplier := 1.0

# MultiMesh batches per owner (created in _ready, hidden until needed).
var _batch_root: Node3D
var _batches: Dictionary = {} # owner -> MultiMeshInstance3D
var _batch_capacities: Dictionary = {} # owner -> int
var _batch_counts: Dictionary = {} # owner -> int (reused each frame)
var _soldier_material: StandardMaterial3D

func _ready() -> void:
	# Run after the Soldier nodes have moved this frame so the visual batches
	# always mirror the latest positions (and newly spawned units appear now).
	process_priority = 10
	_rng.randomize()
	_soldier_material = StandardMaterial3D.new()
	_soldier_material.albedo_color = Color.WHITE
	_soldier_material.vertex_color_use_as_albedo = true
	# Palette colors below are authored in sRGB; convert them for the shader
	# so team tunics/shields stay saturated instead of washing out to pastel.
	_soldier_material.vertex_color_is_srgb = true
	_soldier_material.roughness = 0.72
	_build_render_batches()

# --- Batched rendering -----------------------------------------------------

func _build_render_batches() -> void:
	_batch_root = Node3D.new()
	_batch_root.name = "SoldierBatches"
	add_child(_batch_root)
	for owner_type in RENDER_OWNERS:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = false
		multimesh.use_custom_data = false
		var skin_id: String = "footman"
		if owner_type == TowerData.Owner.PLAYER:
			skin_id = TeamColors.player_unit if SoldierSkins.has_skin(TeamColors.player_unit) else SoldierSkins.DEFAULT_SKIN
		multimesh.mesh = SoldierSkins.build_mesh(skin_id, owner_type)
		multimesh.instance_count = INITIAL_BATCH_CAPACITY
		multimesh.visible_instance_count = 0
		var instance := MultiMeshInstance3D.new()
		instance.name = "SoldierBatch%d" % owner_type
		instance.multimesh = multimesh
		instance.material_override = _soldier_material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.visible = false
		_batch_root.add_child(instance)
		_batches[owner_type] = instance
		_batch_capacities[owner_type] = INITIAL_BATCH_CAPACITY
		_batch_counts[owner_type] = 0

func setup(tower_manager: Node) -> void:
	_tower_manager = tower_manager
	_tower_manager.dispatch_requested.connect(_on_dispatch_requested)

func set_visual_only(enabled: bool) -> void:
	_visual_only = enabled

## Called on the online guest from a host relayed "dispatch" event.
func queue_visual_dispatch(source_id: int, target_id: int, owner_type: int, count: int) -> void:
	if count <= 0:
		return
	_queues.append({
		"source_id": source_id,
		"target_id": target_id,
		"owner_type": owner_type,
		"remaining": count,
		"accum": 0.0,
		"visual": true,
	})

## Applies the level config's march speed / spawn cadence to every soldier
## spawned from now on (campaign keeps the shared 6.5 speed; Ironwall Siege
## deliberately slows armies so crossing its wide courtyards takes seconds).
func configure_from_config(config: Resource) -> void:
	if config == null:
		return
	var speed_value: Variant = config.get("soldier_speed")
	if typeof(speed_value) == TYPE_FLOAT or typeof(speed_value) == TYPE_INT:
		soldier_speed = maxf(0.2, float(speed_value))
	var interval_value: Variant = config.get("soldier_spawn_interval")
	if typeof(interval_value) == TYPE_FLOAT or typeof(interval_value) == TYPE_INT:
		spawn_interval = maxf(0.01, float(interval_value))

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

## Ironwall Reinforce ability: marches `count` free soldiers from source to
## target without taking any from the source tower's garrison. Stops early if
## the source tower is lost while the queue is still spawning.
func queue_free_dispatch(source_id: int, target_id: int, owner_type: int, count: int) -> void:
	if count <= 0:
		return
	_queues.append({
		"source_id": source_id,
		"target_id": target_id,
		"owner_type": owner_type,
		"remaining": count,
		"accum": 0.0,
		"free": true,
	})

func _process(delta: float) -> void:
	_process_spawn_queues(delta)
	_update_render_batches()

func _process_spawn_queues(delta: float) -> void:
	var i := 0
	while i < _queues.size():
		var queue: Dictionary = _queues[i]
		queue["accum"] = float(queue["accum"]) + delta
		while float(queue["accum"]) >= spawn_interval and int(queue["remaining"]) > 0:
			queue["accum"] = float(queue["accum"]) - spawn_interval
			var source_id: int = int(queue["source_id"])
			var target_id: int = int(queue["target_id"])
			var source_owner: int = int(queue["owner_type"])
			var tower = _tower_manager.get_tower(source_id)
			var target = _tower_manager.get_tower(target_id)
			if tower == null or target == null:
				queue["remaining"] = 0
				break
			var visual: bool = bool(queue.get("visual", false)) or _visual_only
			var is_free: bool = bool(queue.get("free", false))
			if visual:
				_spawn_soldier(source_id, target_id, source_owner)
			elif is_free:
				# Free ability troops never deduct from the source garrison.
				if tower.owner_type != source_owner:
					queue["remaining"] = 0
					break
				_spawn_soldier(source_id, target_id, source_owner)
			else:
				# Stop safely if the source was captured mid-dispatch or ran dry.
				if tower.owner_type != source_owner or tower.soldier_count <= 0:
					queue["remaining"] = 0
					break
				var taken_owner: int = _tower_manager.take_soldier(source_id)
				if taken_owner < 0:
					queue["remaining"] = 0
					break
				_spawn_soldier(source_id, target_id, taken_owner)
			queue["remaining"] = int(queue["remaining"]) - 1
		if int(queue["remaining"]) <= 0:
			_queues.remove_at(i)
		else:
			i += 1

func _update_render_batches() -> void:
	for owner_type in RENDER_OWNERS:
		_batch_counts[owner_type] = 0
	for soldier in _active:
		var owner_type: int = _soldier_owner(soldier)
		if _batch_counts.has(owner_type):
			_batch_counts[owner_type] = int(_batch_counts[owner_type]) + 1
	for owner_type in RENDER_OWNERS:
		var count: int = int(_batch_counts[owner_type])
		var instance: MultiMeshInstance3D = _batches[owner_type]
		if count <= 0:
			instance.visible = false
			instance.multimesh.visible_instance_count = 0
			continue
		_ensure_batch_capacity(owner_type, count)
		instance.visible = true
		instance.multimesh.visible_instance_count = count
	var slots: Dictionary = {}
	for owner_type in RENDER_OWNERS:
		slots[owner_type] = 0
	for soldier in _active:
		var owner_type: int = _soldier_owner(soldier)
		if not slots.has(owner_type):
			continue
		var slot: int = int(slots[owner_type])
		var instance: MultiMeshInstance3D = _batches[owner_type]
		var pos: Vector3 = (soldier as Node3D).position
		var facing: float = float(soldier.get("facing"))
		var phase: float = float(soldier.get("walk_phase"))
		var bob: float = absf(sin(phase)) * 0.05
		var waddle: float = sin(phase) * 0.075
		var basis := Basis(Vector3.UP, facing) * Basis(Vector3.RIGHT, 0.055) * Basis(Vector3.BACK, waddle)
		instance.multimesh.set_instance_transform(
			slot,
			Transform3D(basis, pos + Vector3(0.0, 0.015 + bob, 0.0))
		)
		slots[owner_type] = slot + 1

func _soldier_owner(soldier) -> int:
	if soldier == null or not is_instance_valid(soldier):
		return -1
	return int(soldier.get("owner_type"))

func _ensure_batch_capacity(owner_type: int, needed: int) -> void:
	var capacity: int = int(_batch_capacities.get(owner_type, 0))
	if needed <= capacity:
		return
	var new_capacity := maxi(INITIAL_BATCH_CAPACITY, capacity * 2)
	while new_capacity < needed:
		new_capacity *= 2
	_batch_capacities[owner_type] = new_capacity
	(_batches[owner_type] as MultiMeshInstance3D).multimesh.instance_count = new_capacity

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
	var speed: float = soldier_speed
	if owner_type == TowerData.Owner.PLAYER:
		speed *= maxf(player_speed_multiplier, 0.1)
	soldier.configure(owner_type, from_position, to_position, target_id, speed, null, _rng.randf_range(0.0, TAU))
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
	if _visual_only:
		soldier.deactivate()
		_pool.append(soldier)
		return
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

## Serializable mid-battle state (Ironwall Siege pause/resume): spawn queues
## not yet emptied and every soldier currently marching.
func get_snapshot() -> Dictionary:
	var queues: Array = []
	for queue in _queues:
		if bool(queue.get("visual", false)):
			continue
		queues.append({
			"source_id": int(queue.get("source_id", -1)),
			"target_id": int(queue.get("target_id", -1)),
			"owner_type": int(queue.get("owner_type", 0)),
			"remaining": int(queue.get("remaining", 0)),
			"accum": float(queue.get("accum", 0.0)),
			"free": bool(queue.get("free", false)),
		})
	var soldiers: Array = []
	for soldier in _active:
		if soldier == null or not is_instance_valid(soldier):
			continue
		var pos: Vector3 = (soldier as Node3D).position
		var target_pos: Vector3 = soldier.target_position
		soldiers.append({
			"owner_type": int(soldier.owner_type),
			"target_id": int(soldier.target_tower_id),
			"position": [pos.x, pos.y, pos.z],
			"target_position": [target_pos.x, target_pos.y, target_pos.z],
			"speed": float(soldier.speed),
			"walk_phase": float(soldier.walk_phase),
		})
	return {"queues": queues, "soldiers": soldiers}

## Restores a snapshot from get_snapshot(). Called once while the level scene
## is being rebuilt, before the first frame of gameplay.
func restore_snapshot(data: Dictionary) -> void:
	_queues.clear()
	for soldier in _active:
		if soldier != null and is_instance_valid(soldier):
			soldier.deactivate()
			_pool.append(soldier)
	_active.clear()
	var queues_value: Variant = data.get("queues", [])
	if typeof(queues_value) == TYPE_ARRAY:
		for item in (queues_value as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var q: Dictionary = item
			var remaining: int = int(q.get("remaining", 0))
			if remaining <= 0:
				continue
			_queues.append({
				"source_id": int(q.get("source_id", -1)),
				"target_id": int(q.get("target_id", -1)),
				"owner_type": int(q.get("owner_type", 0)),
				"remaining": remaining,
				"accum": float(q.get("accum", 0.0)),
				"free": bool(q.get("free", false)),
			})
	var soldiers_value: Variant = data.get("soldiers", [])
	if typeof(soldiers_value) == TYPE_ARRAY:
		for item in (soldiers_value as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var s: Dictionary = item
			var target_id: int = int(s.get("target_id", -1))
			if target_id < 0:
				continue
			var pos: Vector3 = _vec3_from_snapshot(s.get("position", null), Vector3.ZERO)
			var target_pos: Vector3 = _vec3_from_snapshot(s.get("target_position", null), pos)
			var soldier: Node3D = _get_soldier()
			soldier.configure(
				int(s.get("owner_type", 0)),
				pos,
				target_pos,
				target_id,
				float(s.get("speed", soldier_speed)),
				null,
				float(s.get("walk_phase", 0.0))
			)
			_active.append(soldier)

static func _vec3_from_snapshot(value: Variant, fallback: Vector3) -> Vector3:
	if typeof(value) == TYPE_VECTOR3:
		return value
	if typeof(value) == TYPE_ARRAY and (value as Array).size() >= 3:
		var a: Array = value
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback
