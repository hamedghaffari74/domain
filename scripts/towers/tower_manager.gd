extends Node
## Owns all tower state for one level: soldier counts, ownership,
## automatic production, capacity limits, and combat resolution.
##
## Scoped to a single gameplay level (added directly under the level scene,
## not an autoload) because tower state does not persist across levels the
## way campaign progress does.
##
## Visual nodes (TowerView) never hold or mutate this data directly — the
## level controller wires visuals to manager signals by tower id. Soldier
## movement lives in ArmyManager; this script only resolves what happens
## when a soldier arrives (combat/capture), so movement and combat stay
## separated.

const TowerData := preload("res://scripts/towers/tower_data.gd")

signal soldier_count_changed(tower_id: int, new_count: int)
signal capacity_changed(tower_id: int, new_capacity: int)
signal owner_changed(tower_id: int, new_owner: int)
signal tower_captured(tower_id: int, new_owner: int)
signal combat_occurred(tower_id: int)
## Emitted when a valid dispatch starts. ArmyManager listens to this and
## spawns the soldiers one by one; the manager does not spawn anything
## itself, keeping movement out of the tower system.
signal dispatch_requested(source_id: int, target_id: int, owner_type: int, count: int)

const ARRIVAL_INVALID := 0
const ARRIVAL_REINFORCED := 1
const ARRIVAL_DEFENDER_KILLED := 2
const ARRIVAL_CAPTURED := 3

@export var config: Resource

var _towers: Array = []
var _walls: Array = []
var _production_timer: Timer
## Global base capacity per owner (before per-tower Capacity ability bonuses).
var _owner_base_capacities: Dictionary = {}
## Online guest disables local production; tower counts come from host snapshots.
var production_enabled := true

func _ready() -> void:
	if config == null:
		config = load("res://resources/configs/game_config.tres")
	if config == null:
		var GameConfigScript := preload("res://scripts/core/game_config.gd")
		config = GameConfigScript.new()
	_production_timer = Timer.new()
	_production_timer.name = "ProductionTimer"
	_production_timer.wait_time = 1.0
	_production_timer.autostart = true
	add_child(_production_timer)
	_production_timer.timeout.connect(_on_production_tick)

func get_towers() -> Array:
	return _towers

func get_tower(id: int):
	for tower in _towers:
		if tower.id == id:
			return tower
	return null

func get_tower_count() -> int:
	return _towers.size()

func get_owned_tower_count(owner_type: int) -> int:
	var count := 0
	for tower in _towers:
		if tower.owner_type == owner_type:
			count += 1
	return count

func get_total_soldiers(owner_type: int) -> int:
	var total := 0
	for tower in _towers:
		if tower.owner_type == owner_type:
			total += tower.soldier_count
	return total

## Returns the current base max capacity for an owner (before per-tower
## Capacity ability bonuses), or config.base_capacity if no towers remain.
func get_owner_capacity(owner_type: int) -> int:
	if _owner_base_capacities.has(owner_type):
		return int(_owner_base_capacities[owner_type])
	for tower in _towers:
		if tower.owner_type == owner_type:
			return tower.max_capacity
	return config.base_capacity

## Applies a territory-derived base capacity to every tower of a player, plus
## optional per-tower bonuses (the Capacity ability). Neutral towers keep
## their configured capacity.
func set_owner_capacity(owner_type: int, capacity: int, per_tower_extra: Dictionary = {}) -> void:
	if owner_type == TowerData.Owner.NEUTRAL:
		return
	_owner_base_capacities[owner_type] = capacity
	for tower in _towers:
		if tower.owner_type != owner_type:
			continue
		var target_capacity: int = capacity + int(per_tower_extra.get(tower.id, 0))
		if tower.max_capacity == target_capacity:
			continue
		tower.max_capacity = target_capacity
		capacity_changed.emit(tower.id, target_capacity)

## Applies a territory-derived production rate to every tower of a player.
## Neutral towers never produce and are left untouched. Unlike capacity this
## has no dedicated signal; it only affects future production ticks.
func set_owner_production_rate(owner_type: int, rate: float) -> void:
	if owner_type == TowerData.Owner.NEUTRAL:
		return
	for tower in _towers:
		if tower.owner_type != owner_type:
			continue
		tower.production_rate = rate

## Adds `amount` soldiers to every tower owned by `owner_type`. Used for
## temporary in-stage rewards (e.g. rewarded ads). Intentionally does NOT
## clamp to max_capacity: the bonus may exceed normal capacity, while normal
## production/capacity rules remain unchanged elsewhere.
func add_soldiers_to_owner(owner_type: int, amount: int) -> int:
	if amount <= 0:
		return 0
	var affected := 0
	for tower in _towers:
		if tower.owner_type != owner_type:
			continue
		tower.soldier_count += amount
		affected += 1
		soldier_count_changed.emit(tower.id, tower.soldier_count)
	return affected

## Online guest turns local production off; the host sends tower snapshots.
func set_production_enabled(enabled: bool) -> void:
	production_enabled = enabled

## Advances production by one tick's worth (the configured
## production_tick_interval, 1.0s for the campaign config). Tests may pass an
## explicit delta_seconds to fast-forward production deterministically.
func _on_production_tick(delta_seconds: float = -1.0) -> void:
	if not production_enabled:
		return
	var dt: float = delta_seconds
	if dt <= 0.0:
		dt = _production_timer.wait_time if _production_timer != null else 1.0
	for tower in _towers:
		if tower.owner_type == TowerData.Owner.NEUTRAL:
			continue
		if tower.soldier_count >= tower.max_capacity:
			continue # Capacity enforcement: no production at/above max.
		tower.production_accum += tower.production_rate * dt
		var produced := int(floor(tower.production_accum))
		if produced <= 0:
			continue
		tower.production_accum -= float(produced)
		var new_count: int = min(tower.soldier_count + produced, tower.max_capacity)
		if new_count != tower.soldier_count:
			tower.soldier_count = new_count
			soldier_count_changed.emit(tower.id, new_count)

## Removes up to `count` soldiers immediately when a dispatch order is placed,
## so the source tower's displayed/available garrison drops right away and an
## AI or player can never queue the same soldiers twice. Returns removed count.
func reserve_soldiers(tower_id: int, count: int) -> int:
	if count <= 0:
		return 0
	var tower = get_tower(tower_id)
	if tower == null or tower.soldier_count <= 0:
		return 0
	var taken: int = mini(count, tower.soldier_count)
	tower.soldier_count -= taken
	soldier_count_changed.emit(tower.id, tower.soldier_count)
	return taken

## Deals direct soldier damage to one tower (tower ability arrows). Never
## captures the tower; returns the number of soldiers actually removed.
func damage_tower(tower_id: int, amount: int) -> int:
	if amount <= 0:
		return 0
	var tower = get_tower(tower_id)
	if tower == null or tower.soldier_count <= 0:
		return 0
	var killed: int = mini(amount, tower.soldier_count)
	tower.soldier_count -= killed
	soldier_count_changed.emit(tower.id, tower.soldier_count)
	return killed

## Royal Ballista Keep strike: removes up to `amount` soldiers from the
## non-friendly, not attacker-owned tower (enemy or, when `include_neutral`
## is true, neutral gate/wall towers) holding the largest garrison.
## Returns {"tower_id": int, "killed": int}; tower_id -1 when no target exists.
func strike_enemy_soldiers(attacker_owner: int, amount: int, include_neutral: bool = false) -> Dictionary:
	if amount <= 0:
		return {"tower_id": -1, "killed": 0}
	var target = null
	for tower in _towers:
		if tower.owner_type == attacker_owner:
			continue
		if tower.owner_type == TowerData.Owner.NEUTRAL and not include_neutral:
			continue
		if tower.soldier_count <= 0:
			continue
		if target == null or tower.soldier_count > target.soldier_count:
			target = tower
	if target == null:
		return {"tower_id": -1, "killed": 0}
	var killed: int = mini(amount, target.soldier_count)
	target.soldier_count -= killed
	soldier_count_changed.emit(target.id, target.soldier_count)
	return {"tower_id": target.id, "killed": killed}

## Starts a dispatch from source to target. By design only HALF of the
## soldiers currently in the source tower are sent (rounded down), so a
## tower always keeps a garrison. Returns false when the order is invalid
## (including a source with fewer than 2 soldiers, or a wall blocking the
## straight route).
func request_dispatch(source_id: int, target_id: int) -> bool:
	var source = get_tower(source_id)
	var target = get_tower(target_id)
	if source == null or target == null:
		return false
	if source.owner_type == TowerData.Owner.NEUTRAL:
		return false
	if source_id == target_id:
		return false
	if is_route_blocked(source.world_position, target.world_position):
		return false
	var send_count := get_dispatch_count(source.soldier_count)
	if send_count < 1:
		return false
	dispatch_requested.emit(source_id, target_id, source.owner_type, send_count)
	return true

## True when any wall segment intersects the straight route between two
## towers (XZ plane). Towers sitting on a wall endpoint are still usable;
## the small endpoint epsilon avoids false positives from touching corners.
func is_route_blocked(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for wall in _walls:
		if wall == null:
			continue
		var ws: Vector2 = wall.start
		var we: Vector2 = wall.end
		if _segments_intersect(a, b, ws, we):
			return true
	return false

func get_walls() -> Array:
	return _walls

static func _segments_intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var d1 := _cross2(b - a, c - a)
	var d2 := _cross2(b - a, d - a)
	var d3 := _cross2(d - c, a - c)
	var d4 := _cross2(d - c, b - c)
	if ((d1 > 0.0 and d2 < 0.0) or (d1 < 0.0 and d2 > 0.0)) and ((d3 > 0.0 and d4 < 0.0) or (d3 < 0.0 and d4 > 0.0)):
		return true
	var eps := 0.001
	if absf(d1) <= eps and _on_segment(a, c, b):
		return true
	if absf(d2) <= eps and _on_segment(a, d, b):
		return true
	if absf(d3) <= eps and _on_segment(c, a, d):
		return true
	if absf(d4) <= eps and _on_segment(c, b, d):
		return true
	return false

static func _cross2(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x

static func _on_segment(a: Vector2, p: Vector2, b: Vector2) -> bool:
	return p.x >= minf(a.x, b.x) - 0.001 and p.x <= maxf(a.x, b.x) + 0.001 and p.y >= minf(a.y, b.y) - 0.001 and p.y <= maxf(a.y, b.y) + 0.001

## How many soldiers a tower of this size sends on a dispatch: half,
## rounded down. Used by both the player input and the AI's force checks.
func get_dispatch_count(soldier_count: int) -> int:
	if soldier_count < 2:
		return 0
	return int(floor(float(soldier_count) / 2.0))

## Removes exactly one soldier from a tower when a soldier unit leaves it.
## Returns the tower's owner type, or -1 when no soldier was available, so
## ArmyManager never spawns more units than the tower actually had.
func take_soldier(tower_id: int) -> int:
	var tower = get_tower(tower_id)
	if tower == null or tower.soldier_count <= 0:
		return -1
	tower.soldier_count -= 1
	soldier_count_changed.emit(tower.id, tower.soldier_count)
	return tower.owner_type

## Resolves one arriving soldier against a tower. This is the single entry
## point for combat, so simultaneous and multiple incoming groups are
## handled sequentially on the main thread with no race conditions.
func resolve_soldier_arrival(tower_id: int, attacker_owner: int) -> int:
	var tower = get_tower(tower_id)
	if tower == null:
		return ARRIVAL_INVALID
	if tower.owner_type == attacker_owner:
		# Friendly arrival: reinforce the garrison.
		tower.soldier_count += 1
		soldier_count_changed.emit(tower.id, tower.soldier_count)
		return ARRIVAL_REINFORCED
	if tower.soldier_count > 0:
		# Hostile arrival: one defender and this attacker die.
		tower.soldier_count -= 1
		soldier_count_changed.emit(tower.id, tower.soldier_count)
		combat_occurred.emit(tower.id)
		return ARRIVAL_DEFENDER_KILLED
	# No defenders left: the arriving soldier captures the tower.
	_capture_tower(tower, attacker_owner)
	return ARRIVAL_CAPTURED

func _capture_tower(tower, new_owner: int) -> void:
	tower.owner_type = new_owner
	tower.soldier_count = 1 # The capturing soldier becomes the garrison.
	owner_changed.emit(tower.id, new_owner)
	soldier_count_changed.emit(tower.id, tower.soldier_count)
	tower_captured.emit(tower.id, new_owner)
	combat_occurred.emit(tower.id)

## Builds this level's towers from its LevelLayout (resources/levels/*.tres).
## A layout may carry its own GameConfig as a balance override; otherwise the
## shared config stays. The level controller calls this once, before any
## other system reads the tower list.
func load_layout(layout: Resource) -> void:
	_owner_base_capacities.clear()
	if layout != null and layout.config != null:
		config = layout.config
	_configure_production_timer()
	_towers = _build_towers_from_layout(layout)
	_walls = []
	if layout != null:
		for wall in layout.walls:
			if wall != null:
				_walls.append(wall)

## Each config can ask for smoother, shorter production ticks (Ironwall uses
## 0.2s so towers fill one soldier at a time instead of +4 once a second).
func _configure_production_timer() -> void:
	if _production_timer == null:
		return
	var interval := 1.0
	if config != null:
		var value: Variant = config.get("production_tick_interval")
		if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
			interval = clampf(float(value), 0.05, 1.0)
	_production_timer.wait_time = interval
	_production_timer.start()

func _build_towers_from_layout(layout: Resource) -> Array:
	var list: Array = []
	if layout == null:
		return list
	var base_capacity: int = config.base_capacity
	for spawn in layout.towers:
		if spawn == null:
			continue
		var point: Vector2 = spawn.position
		var spawn_capacity: int = int(spawn.get("capacity")) if spawn.get("capacity") != null else 0
		var tower_capacity: int = spawn_capacity if spawn_capacity > 0 else base_capacity
		var tower = _make_tower(int(spawn.id), int(spawn.owner_type), Vector3(point.x, 0.0, point.y), int(spawn.soldiers), tower_capacity)
		tower.role = int(spawn.get("role")) if spawn.get("role") != null else 0
		tower.layer_index = int(spawn.get("layer_index")) if spawn.get("layer_index") != null else 0
		list.append(tower)
	return list

func _make_tower(id: int, owner_type: int, position: Vector3, soldiers: int, capacity: int):
	var data := TowerData.new()
	data.id = id
	data.owner_type = owner_type
	data.world_position = position
	data.soldier_count = soldiers
	data.base_capacity = capacity
	data.max_capacity = capacity
	data.production_rate = config.production_rate
	return data
