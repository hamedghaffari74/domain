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
##
## Queue fairness: direct player dispatches reserve their soldiers at order
## time immediately, have top priority and keep a dedicated slice of the
## active-soldier cap. Enemy AI waves and Ironwall free Reinforce troops have
## their own bounded active slices, so manual orders are never stuck behind
## minutes of automatic backlog (and neither automatic stream can starve the
## other or the player).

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
## (enemy AI waves, free Reinforce troops) are saturated.
const BACKGROUND_PRIORITY_RESERVE := 32
## Enemy AI waves and free Reinforce troops each have a reserved active slice
## inside the background budget (96 + 32 = 128 background, 32 player reserve).
const AI_ACTIVE_CAP := 96
const FREE_ACTIVE_CAP := 32
## Backpressure for enemy AI dispatches: once this many AI soldiers are
## already waiting in spawn queues, further AI orders are refused without
## deducting garrison soldiers. The AI simply keeps them home and retries
## after the active slots drain, so queue memory stays bounded all battle.
const BACKGROUND_QUEUE_SOLDIER_CAP := 96
const PRIORITY_PLAYER := 0
const PRIORITY_BACKGROUND := 1
const PRIORITY_FREE := 2
const PRIORITY_ORDER: Array[int] = [PRIORITY_PLAYER, PRIORITY_BACKGROUND, PRIORITY_FREE]
## Maximum overflow arrivals resolved per frame when migrating an old snapshot.
const OVERFLOW_ARRIVALS_PER_FRAME := 24
## Snapshot format: version 2 says queue soldiers are either reserved at order
## time (`reserved: true`) or free Reinforce troops (`free: true`). Older
## snapshots (v1) had un-reserved queue backlogs created before the reservation
## fix; their pending queue entries are dropped on restore because those
## soldiers are still sitting in their source towers.
const SNAPSHOT_VERSION := 2

class MarchingSoldier:
	var owner_type: int = 0
	var target_tower_id: int = -1
	var target_position: Vector3 = Vector3.ZERO
	var position: Vector3 = Vector3.ZERO
	var speed: float = 6.5
	var facing: float = 0.0
	var walk_phase: float = 0.0
	var walk_rate: float = 11.0
	## Queue priority tier that spawned this soldier (for per-tier caps).
	var tier: int = 1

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
var _active_tiers: Dictionary = {PRIORITY_PLAYER: 0, PRIORITY_BACKGROUND: 0, PRIORITY_FREE: 0}
## Active AI soldiers per faction so ENEMY and ENEMY2 share the AI slice fairly.
var _active_background_by_owner: Dictionary = {}
var _ai_faction_count := 1
var _overflow_arrivals: Array = []
var _rng := RandomNumberGenerator.new()
## Online guest: spawn moving soldiers as visuals only from host dispatch
## events; never take soldiers or resolve combat locally.
var _visual_only := false
## Online host: both dispatch owners are human players, so all their orders
## keep the player priority slice and bypass AI queue backpressure.
var _multiplayer_mode := false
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

func set_multiplayer_mode(enabled: bool) -> void:
	_multiplayer_mode = enabled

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

## A normal dispatch order: reserve the requested soldiers from the source
## tower immediately (so its shown garrison drops right away and the order can
## never be duplicated), then queue them at the priority for their owner.
func _on_dispatch_requested(source_id: int, target_id: int, owner_type: int, count: int) -> void:
	if count <= 0 or _tower_manager == null:
		return
	# AI backpressure: when its queues are full, refuse the order before
	# reserving anyone so troops wait safely in their towers instead of
	# building a huge stale queue behind the active-soldier cap. Player
	# orders (and both human sides in online matches) are never throttled.
	var is_human_priority: bool = owner_type == TowerData.Owner.PLAYER or _multiplayer_mode
	if not is_human_priority and get_background_queued_soldier_count(owner_type) + count > BACKGROUND_QUEUE_SOLDIER_CAP:
		return
	var reserved: int = int(_tower_manager.reserve_soldiers(source_id, count))
	if reserved <= 0:
		return
	_queues.append({
		"source_id": source_id,
		"target_id": target_id,
		"owner_type": owner_type,
		"remaining": reserved,
		"accum": 0.0,
		"reserved": true,
		"priority": PRIORITY_PLAYER if is_human_priority else PRIORITY_BACKGROUND,
	})

## Ironwall Reinforce ability: marches `count` free soldiers from source to
## target without taking any from the source tower's garrison. Stops early if
## the source tower is lost while the queue is still spawning. Low priority:
## free reinforcements never delay direct player orders or AI waves.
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

## Total active-soldier budget for background streams (AI + free Reinforce).
## Direct player dispatches can still use the reserved slots above this limit.
func get_background_active_limit() -> int:
	var reserve: int = mini(BACKGROUND_PRIORITY_RESERVE, _active_limit() - 8)
	return maxi(8, _active_limit() - reserve)

func get_ai_active_limit() -> int:
	return mini(AI_ACTIVE_CAP, get_background_active_limit())

func get_free_active_limit() -> int:
	return mini(FREE_ACTIVE_CAP, get_background_active_limit())

## Each AI faction gets a fair slice of the shared AI active budget (96 for
## one enemy faction, 48 each for the three-way ENEMY + ENEMY2 stages).
func set_ai_faction_count(count: int) -> void:
	_ai_faction_count = maxi(1, count)

func get_ai_per_owner_active_limit() -> int:
	return maxi(8, int(ceil(float(get_ai_active_limit()) / float(maxi(1, _ai_faction_count)))))

func _tier_can_spawn(tier: int, owner_type: int = -1) -> bool:
	var total: int = _active.size()
	if tier == PRIORITY_PLAYER:
		return total < _active_limit()
	if total >= get_background_active_limit():
		return false
	if tier == PRIORITY_BACKGROUND:
		if int(_active_tiers.get(PRIORITY_BACKGROUND, 0)) >= get_ai_active_limit():
			return false
		if owner_type >= 0 and int(_active_background_by_owner.get(owner_type, 0)) >= get_ai_per_owner_active_limit():
			return false
		return true
	if tier == PRIORITY_FREE:
		return int(_active_tiers.get(PRIORITY_FREE, 0)) < get_free_active_limit()
	return false

func _process(delta: float) -> void:
	_process_spawn_queues(delta)
	_advance_and_render(delta)
	_drain_overflow_arrivals()

## Spawns queued soldiers in strict tier order: direct player orders first,
## then enemy AI waves, then free Reinforce troops. Each tier has its own
## reserved active slice, so automatic backlogs can never starve any other
## stream (or the player's manual orders).
func _process_spawn_queues(delta: float) -> void:
	if _queues.is_empty():
		return
	for queue in _queues:
		queue["accum"] = float(queue.get("accum", 0.0)) + delta
	for tier in PRIORITY_ORDER:
		var has_any := false
		for queue in _queues:
			if int(queue.get("priority", PRIORITY_BACKGROUND)) == tier:
				has_any = true
				break
		if not has_any:
			continue
		if not _tier_can_spawn(tier):
			for queue in _queues:
				if int(queue.get("priority", PRIORITY_BACKGROUND)) == tier:
					queue["accum"] = minf(float(queue.get("accum", 0.0)), spawn_interval)
			continue
		for queue in _queues:
			if int(queue.get("priority", PRIORITY_BACKGROUND)) != tier:
				continue
			var queue_owner: int = int(queue.get("owner_type", 0))
			var acc: float = float(queue.get("accum", 0.0))
			while acc >= spawn_interval and int(queue["remaining"]) > 0 and _tier_can_spawn(tier, queue_owner):
				acc -= spawn_interval
				if not _spawn_from_queue(queue, tier):
					queue["remaining"] = 0
					break
				queue["remaining"] = int(queue["remaining"]) - 1
			if int(queue["remaining"]) > 0:
				queue["accum"] = minf(acc, spawn_interval)
			else:
				queue["accum"] = 0.0
	# Remove finished queues after all tier passes.
	var i := _queues.size() - 1
	while i >= 0:
		if int(_queues[i].get("remaining", 0)) <= 0:
			_queues.remove_at(i)
		i -= 1

func _spawn_from_queue(queue: Dictionary, tier: int) -> bool:
	var source_id: int = int(queue["source_id"])
	var target_id: int = int(queue["target_id"])
	var source_owner: int = int(queue["owner_type"])
	var tower = _tower_manager.get_tower(source_id)
	var target = _tower_manager.get_tower(target_id)
	if tower == null or target == null:
		return false
	var visual: bool = bool(queue.get("visual", false)) or _visual_only
	if visual:
		_spawn_soldier(source_id, target_id, source_owner, tier)
		return true
	var is_free: bool = bool(queue.get("free", false))
	var is_reserved: bool = bool(queue.get("reserved", false))
	if is_free:
		# Free ability troops never deduct from the source garrison.
		if tower.owner_type != source_owner:
			return false
		_spawn_soldier(source_id, target_id, source_owner, tier)
		return true
	if is_reserved:
		# Soldiers were already deducted from the source when ordered. They
		# still stop if the source tower changed owner before they marched out.
		if tower.owner_type != source_owner:
			return false
		_spawn_soldier(source_id, target_id, source_owner, tier)
		return true
	# Legacy/unreserved dispatch (programmatic): take the soldier at spawn.
	if tower.owner_type != source_owner or tower.soldier_count <= 0:
		return false
	var taken_owner: int = _tower_manager.take_soldier(source_id)
	if taken_owner < 0:
		return false
	_spawn_soldier(source_id, target_id, taken_owner, tier)
	return true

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
		var tier: int = arrived.tier
		_active_tiers[tier] = maxi(0, int(_active_tiers.get(tier, 0)) - 1)
		if tier == PRIORITY_BACKGROUND:
			_active_background_by_owner[arrived.owner_type] = maxi(0, int(_active_background_by_owner.get(arrived.owner_type, 0)) - 1)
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

func _spawn_soldier(source_id: int, target_id: int, owner_type: int, tier: int = PRIORITY_BACKGROUND) -> void:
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
	soldier.tier = tier
	_active.append(soldier)
	_active_tiers[tier] = int(_active_tiers.get(tier, 0)) + 1
	if tier == PRIORITY_BACKGROUND:
		_active_background_by_owner[owner_type] = int(_active_background_by_owner.get(owner_type, 0)) + 1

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

func get_free_active_soldier_count() -> int:
	return int(_active_tiers.get(PRIORITY_FREE, 0))

func get_ai_active_soldier_count(owner_type: int = -1) -> int:
	if owner_type >= 0:
		return int(_active_background_by_owner.get(owner_type, 0))
	return int(_active_tiers.get(PRIORITY_BACKGROUND, 0))

func get_queued_soldier_count() -> int:
	var total := 0
	for queue in _queues:
		total += int(queue["remaining"])
	return total

## Non-free normal dispatch soldiers waiting in the background (AI) queues,
## optionally only for one AI owner faction.
func get_background_queued_soldier_count(owner_type: int = -1) -> int:
	var total := 0
	for queue in _queues:
		if bool(queue.get("free", false)) or bool(queue.get("visual", false)):
			continue
		if int(queue.get("priority", PRIORITY_BACKGROUND)) != PRIORITY_BACKGROUND:
			continue
		if owner_type >= 0 and int(queue.get("owner_type", 0)) != owner_type:
			continue
		total += int(queue.get("remaining", 0))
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
			"reserved": bool(queue.get("reserved", false)),
			"priority": int(queue.get("priority", PRIORITY_BACKGROUND)),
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
			"tier": soldier.tier,
		})
	return {"version": SNAPSHOT_VERSION, "queues": queues, "soldiers": soldiers}

## Restores a snapshot from get_snapshot(). Called once while the level scene
## is being rebuilt, before the first frame of gameplay.
func restore_snapshot(data: Dictionary) -> void:
	_queues.clear()
	_overflow_arrivals.clear()
	for item in _active:
		_pool.append(item)
	_active.clear()
	for tier in PRIORITY_ORDER:
		_active_tiers[tier] = 0
	_active_background_by_owner.clear()
	var version: int = int(data.get("version", 1))
	# Version 1 queue backlogs were un-reserved AI/free orders; those pending
	# soldiers are still standing in their source towers in the saved state, so
	# dropping the stale queue entries loses nothing and unblocks old saves.
	if version >= SNAPSHOT_VERSION:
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
				var restored_reserved: bool = bool(q.get("reserved", false))
				var restored_owner: int = int(q.get("owner_type", 0))
				var restored_priority: int = int(q.get("priority", PRIORITY_BACKGROUND))
				_queues.append({
					"source_id": int(q.get("source_id", -1)),
					"target_id": int(q.get("target_id", -1)),
					"owner_type": restored_owner,
					"remaining": remaining,
					"accum": float(q.get("accum", 0.0)),
					"free": restored_free,
					"reserved": restored_reserved,
					"visual": restored_visual,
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
			soldier.tier = int(s.get("tier", PRIORITY_BACKGROUND)) if version >= SNAPSHOT_VERSION else PRIORITY_BACKGROUND
			_active.append(soldier)
			_active_tiers[soldier.tier] = int(_active_tiers.get(soldier.tier, 0)) + 1
			if soldier.tier == PRIORITY_BACKGROUND:
				_active_background_by_owner[soldier.owner_type] = int(_active_background_by_owner.get(soldier.owner_type, 0)) + 1

static func _vec3_from_snapshot(value: Variant, fallback: Vector3) -> Vector3:
	if typeof(value) == TYPE_VECTOR3:
		return value
	if typeof(value) == TYPE_ARRAY and (value as Array).size() >= 3:
		var a: Array = value
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback
