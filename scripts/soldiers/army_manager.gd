extends Node
## Spawns and moves the individual soldier units for every dispatch order.
## Soldiers leave the source tower one by one (spawn_interval), walk to the
## destination with smooth movement, and resolve arrival through TowerManager,
## which owns all combat resolution.
##
## Performance: marching soldiers are lightweight data objects simulated and
## rendered by this manager (no per-soldier scene nodes / scripts). All moving
## soldiers are batched into one MultiMeshInstance3D per owner (player / enemy
## / enemy2), so a big battle still costs at most three draw calls and one
## tight simulation loop. The total number of simultaneously marching soldiers
## is capped (max_active_soldiers); extra queued soldiers wait safely in their
## spawn queues instead of piling up nodes and freezing low-end phones.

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
## Hard cap on moving soldier entities; keeps phones smooth in huge battles.
const ACTIVE_SOLDIERS_HARD_LIMIT := 160
## Slots kept free for direct player dispatches while background streams
## (enemy AI waves, free Reinforce troops) are saturated. Manual orders never
## wait behind minutes of automatic queue backlog.
const BACKGROUND_PRIORITY_RESERVE := 48
const PRIORITY_PLAYER := 0
const PRIORITY_BACKGROUND := 1
const PRIORITY_FREE := 2
## Maximum overflow arrivals resolved per frame when migrating an old snapshot.
const OVERFLOW_ARRIVALS_PER_FRAME := 24

class MarchingSoldier:
	var owner_type: int = 0
	var target_tower_id: int = -1
	var target_position: Vector3 = Vector3.ZERO
	var position: Vector3 = Vector3.ZERO
	var speed: float = 6.5
	var facing: float = 0.0
	var walk_phase: float = 0.0
	var walk_rate: float = 11.0

@export var soldier_speed := 6.5
@export var spawn_interval := 0.08
@export var lane_spread := 1.1
## Maximum soldiers marching at once. Additional queued troops pause in their
## spawn queues until active soldiers arrive and free slots.
@export var max_active_soldiers := ACTIVE_SOLDIERS_HARD_LIMIT

var _tower_manager: Node
var _queues: Array = []
var _pool: Array = []
var _active: Array = []
var _overflow_arrivals: Array = []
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
	# Movement + batched transforms happen together in one process pass.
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
## Visual-only queues use the top priority so a guest always sees every
## relayed dispatch immediately even when many soldiers are already moving.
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
		"priority": PRIORITY_PLAYER,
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
		"priority": PRIORITY_PLAYER if owner_type == TowerData.Owner.PLAYER else PRIORITY_BACKGROUND,
	})

## Ironwall Reinforce ability: marches `count` free soldiers from source to
## target without taking any from the source tower's garrison. Stops early if
## the source tower is lost while the queue is still spawning. Low priority:
## free reinforcements never delay direct player orders.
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
		"priority": PRIORITY_FREE,
	})

func _active_limit() -> int:
	return clampi(max_active_soldiers, 16, ACTIVE_SOLDIERS_HARD_LIMIT)

## Active-soldier budget for background streams (AI + free reinforcements).
## Direct player dispatches may still use the remaining reserved slots.
func get_background_active_limit() -> int:
	var limit: int = _active_limit()
	return maxi(8, limit - mini(BACKGROUND_PRIORITY_RESERVE, limit - 8))

func _process(delta: float) -> void:
	_process_spawn_queues(delta)
	_advance_and_render(delta)
	_drain_overflow_arrivals()

func _process_spawn_queues(delta: float) -> void:
	var limit: int = _active_limit()
	var background_limit: int = get_background_active_limit()
	var i := 0
	while i < _queues.size():
		var queue: Dictionary = _queues[i]
		var priority: int = int(queue.get("priority", PRIORITY_BACKGROUND))
		var allowed_active: int = limit if priority == PRIORITY_PLAYER else background_limit
		var acc: float = float(queue.get("accum", 0.0)) + delta
		while acc >= spawn_interval and int(queue["remaining"]) > 0:
			if _active.size() >= allowed_active:
				# This queue's budget is full. Background queues stop at the
				# lower background budget, leaving reserved slots for direct
				# player dispatches so manual orders never wait minutes behind
				# AI/free troop streams.
				acc = spawn_interval
				break
			acc -= spawn_interval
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
			if _active.size() >= allowed_active:
				acc = spawn_interval
				break
		queue["accum"] = minf(acc, spawn_interval)
		if int(queue["remaining"]) <= 0:
			_queues.remove_at(i)
		else:
			i += 1

## Moves every marching soldier one frame and writes the batched transforms in
## the same pass. Arrived soldiers are resolved after the render pass.
func _advance_and_render(delta: float) -> void:
	for owner_type in RENDER_OWNERS:
		_batch_counts[owner_type] = 0
	if _active.is_empty():
		for owner_type in RENDER_OWNERS:
			var empty_instance: MultiMeshInstance3D = _batches[owner_type]
			empty_instance.visible = false
			empty_instance.multimesh.visible_instance_count = 0
		return
	var active_count: int = _active.size()
	for owner_type in RENDER_OWNERS:
		_ensure_batch_capacity(owner_type, active_count)
	var arrived_list: Array = []
	for item in _active:
		var soldier: MarchingSoldier = item
		var to_target: Vector3 = soldier.target_position - soldier.position
		var distance_sq: float = to_target.length_squared()
		var step: float = soldier.speed * delta
		if distance_sq <= step * step or distance_sq < 0.000001:
			soldier.position = soldier.target_position
			arrived_list.append(soldier)
			continue
		soldier.position += to_target * (step / sqrt(distance_sq))
		soldier.walk_phase = fmod(soldier.walk_phase + delta * soldier.walk_rate, TAU)
		var owner_type: int = soldier.owner_type
		if not _batch_counts.has(owner_type):
			continue
		var slot: int = int(_batch_counts[owner_type])
		_batch_counts[owner_type] = slot + 1
		var bob: float = absf(sin(soldier.walk_phase)) * 0.05
		var waddle: float = sin(soldier.walk_phase) * 0.075
		var basis := Basis(Vector3.UP, soldier.facing) * Basis(Vector3.RIGHT, 0.055) * Basis(Vector3.BACK, waddle)
		var instance: MultiMeshInstance3D = _batches[owner_type]
		instance.multimesh.set_instance_transform(slot, Transform3D(basis, soldier.position + Vector3(0.0, 0.015 + bob, 0.0)))
	for owner_type in RENDER_OWNERS:
		var count: int = int(_batch_counts[owner_type])
		var instance2: MultiMeshInstance3D = _batches[owner_type]
		if count <= 0:
			instance2.visible = false
			instance2.multimesh.visible_instance_count = 0
		else:
			instance2.visible = true
			instance2.multimesh.visible_instance_count = count
	if arrived_list.is_empty():
		return
	for item in arrived_list:
		var arrived: MarchingSoldier = item
		_active.erase(arrived)
		_pool.append(arrived)
	for item in arrived_list:
		_resolve_arrival(item)

func _resolve_arrival(soldier: MarchingSoldier) -> void:
	if _visual_only or _tower_manager == null:
		return
	var result: int = _tower_manager.resolve_soldier_arrival(soldier.target_tower_id, soldier.owner_type)
	arrival_resolved.emit(soldier.target_tower_id, soldier.owner_type, result)

## Old saves could contain more in-flight soldiers than the new cap; resolve
## the excess safely over several frames instead of spawning a huge batch.
func _drain_overflow_arrivals() -> void:
	if _overflow_arrivals.is_empty():
		return
	var budget: int = OVERFLOW_ARRIVALS_PER_FRAME
	while budget > 0 and not _overflow_arrivals.is_empty():
		var entry: Dictionary = _overflow_arrivals.pop_front()
		budget -= 1
		if _visual_only or _tower_manager == null:
			continue
		var target_id: int = int(entry.get("target_id", -1))
		var owner_type: int = int(entry.get("owner_type", 0))
		if target_id < 0:
			continue
		var result: int = _tower_manager.resolve_soldier_arrival(target_id, owner_type)
		arrival_resolved.emit(target_id, owner_type, result)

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
	var soldier: MarchingSoldier = _get_soldier_data()
	soldier.owner_type = owner_type
	soldier.target_tower_id = target_id
	soldier.target_position = to_position
	soldier.position = from_position
	var direction: Vector3 = to_position - from_position
	soldier.facing = atan2(direction.x, direction.z) if direction.length_squared() > 0.000001 else 0.0
	soldier.walk_phase = _rng.randf_range(0.0, TAU)
	var speed: float = soldier_speed
	if owner_type == TowerData.Owner.PLAYER:
		speed *= maxf(player_speed_multiplier, 0.1)
	soldier.speed = speed
	soldier.walk_rate = clampf(speed * 3.4, 4.0, 11.0)
	_active.append(soldier)

func _random_offset(min_radius: float, max_radius: float) -> Vector3:
	var angle := _rng.randf_range(0.0, TAU)
	var radius := _rng.randf_range(min_radius, max_radius)
	return Vector3(cos(angle), 0.0, sin(angle)) * radius

func _get_soldier_data() -> MarchingSoldier:
	if not _pool.is_empty():
		return _pool.pop_back() as MarchingSoldier
	return MarchingSoldier.new()

func get_active_soldier_count() -> int:
	return _active.size()

func get_active_limit() -> int:
	return _active_limit()

func get_queued_soldier_count() -> int:
	var total := 0
	for queue in _queues:
		total += int(queue["remaining"])
	return total

## Pending free Reinforce troops still waiting to spawn (used to keep free
## ability streams bounded when the battlefield is already saturated).
func get_free_queued_soldier_count() -> int:
	var total := 0
	for queue in _queues:
		if bool(queue.get("free", false)) and not bool(queue.get("visual", false)):
			total += int(queue.get("remaining", 0))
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
	for item in _active:
		var soldier: MarchingSoldier = item
		soldiers.append({
			"owner_type": soldier.owner_type,
			"target_id": soldier.target_tower_id,
			"position": [soldier.position.x, soldier.position.y, soldier.position.z],
			"target_position": [soldier.target_position.x, soldier.target_position.y, soldier.target_position.z],
			"speed": soldier.speed,
			"walk_phase": soldier.walk_phase,
		})
	return {"queues": queues, "soldiers": soldiers}

## Restores a snapshot from get_snapshot(). Called once while the level scene
## is being rebuilt, before the first frame of gameplay.
func restore_snapshot(data: Dictionary) -> void:
	_queues.clear()
	_overflow_arrivals.clear()
	for item in _active:
		_pool.append(item)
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
			var restored_free: bool = bool(q.get("free", false))
			var restored_visual: bool = bool(q.get("visual", false))
			var restored_owner: int = int(q.get("owner_type", 0))
			var restored_priority: int = PRIORITY_BACKGROUND
			if restored_free:
				restored_priority = PRIORITY_FREE
			elif restored_visual:
				restored_priority = PRIORITY_PLAYER
			elif restored_owner == TowerData.Owner.PLAYER:
				restored_priority = PRIORITY_PLAYER
			_queues.append({
				"source_id": int(q.get("source_id", -1)),
				"target_id": int(q.get("target_id", -1)),
				"owner_type": restored_owner,
				"remaining": remaining,
				"accum": float(q.get("accum", 0.0)),
				"free": restored_free,
				"priority": restored_priority,
			})
	var limit: int = _active_limit()
	var soldiers_value: Variant = data.get("soldiers", [])
	if typeof(soldiers_value) == TYPE_ARRAY:
		for item in (soldiers_value as Array):
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var s: Dictionary = item
			var target_id: int = int(s.get("target_id", -1))
			if target_id < 0:
				continue
			if _active.size() >= limit:
				_overflow_arrivals.append({
					"target_id": target_id,
					"owner_type": int(s.get("owner_type", 0)),
				})
				continue
			var pos: Vector3 = _vec3_from_snapshot(s.get("position", null), Vector3.ZERO)
			var target_pos: Vector3 = _vec3_from_snapshot(s.get("target_position", null), pos)
			var soldier: MarchingSoldier = _get_soldier_data()
			soldier.owner_type = int(s.get("owner_type", 0))
			soldier.target_tower_id = target_id
			soldier.target_position = target_pos
			soldier.position = pos
			var direction: Vector3 = target_pos - pos
			soldier.facing = atan2(direction.x, direction.z) if direction.length_squared() > 0.000001 else 0.0
			soldier.speed = float(s.get("speed", soldier_speed))
			soldier.walk_phase = float(s.get("walk_phase", 0.0))
			soldier.walk_rate = clampf(soldier.speed * 3.4, 4.0, 11.0)
			_active.append(soldier)

static func _vec3_from_snapshot(value: Variant, fallback: Vector3) -> Vector3:
	if typeof(value) == TYPE_VECTOR3:
		return value
	if typeof(value) == TYPE_ARRAY and (value as Array).size() >= 3:
		var a: Array = value
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback
