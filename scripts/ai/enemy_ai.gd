extends Node
## Simple enemy AI controller. Every `decision_interval` seconds it looks at
## its towers, picks a worthwhile target, and issues exactly the same
## dispatch command the human player uses (TowerManager.request_dispatch),
## so ownership/combat rules are identical for both sides.
##
## Deliberately simple: no long-term planning, no machine learning. It
## avoids attacking with insufficient force, prefers weak/closer targets,
## respects walls, and keeps its current target while it is still feasible.
##
## Full towers are never allowed to sit idle: after `full_wait_seconds` a
## tower that cannot attack a feasible target reinforces a forward owned
## tower, or pressures the weakest reachable target if there is no forward
## tower to reinforce.

const TowerData := preload("res://scripts/towers/tower_data.gd")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")

@export var decision_interval := 4.0
@export var minimum_force := 6
@export var force_ratio := 1.25
## How long a full tower may wait before the AI takes an overflow action.
@export var full_wait_seconds := 3.0
## Optional Crown Hunt objective: this tower is targeted first when feasible.
var priority_tower_id := -1
## Ironwall Siege planner state. Enabled by setup_siege() only in that mode.
var _siege_mode := false
var _siege_home_layer := 0
## Which faction this controller plays (ENEMY or ENEMY2). Every tower not
## owned by this faction is a valid target, so two AIs on the same map also
## fight each other (free-for-all).
@export var owner_id: int = TowerData.Owner.ENEMY

var _tower_manager: Node
var _target_id := -1
var _timer: Timer
var _game_time := 0.0
var _full_time: Dictionary = {}
var _dispatch_cooldown_until: Dictionary = {}
var _overflow_cooldown := 0.0

func setup(tower_manager: Node) -> void:
	_tower_manager = tower_manager
	if _timer != null:
		return
	_timer = Timer.new()
	_timer.name = "AIDecisionTimer"
	_timer.wait_time = decision_interval
	_timer.autostart = true
	add_child(_timer)
	_timer.timeout.connect(_on_decision)

## Enables the Ironwall Siege breach planner. `home_layer` is the AI base's
## layer index (the Citadel sits behind the highest wall layer, so the AI
## breaches layers from high to low).
func setup_siege(home_layer: int) -> void:
	_siege_mode = true
	_siege_home_layer = home_layer
	_target_id = -1

## Applies one of the three difficulty presets (Easy/Normal/Hard) to the
## enemy AI. The player's dispatch rules are unaffected.
func apply_difficulty(level: int) -> void:
	var preset: Dictionary = DifficultyPresets.get_preset(level)
	decision_interval = float(preset["ai_interval"])
	minimum_force = int(preset["ai_min_force"])
	force_ratio = float(preset["ai_ratio"])
	if _timer != null:
		_timer.wait_time = decision_interval
		_timer.start()

func _process(delta: float) -> void:
	_game_time += delta
	if _tower_manager == null:
		return
	if _overflow_cooldown > 0.0:
		_overflow_cooldown = maxf(0.0, _overflow_cooldown - delta)

	var any_full_ready := false
	var owned := {}
	for tower in _tower_manager.get_towers():
		if tower.owner_type != owner_id:
			continue
		owned[tower.id] = true
		if tower.max_capacity > 0 and tower.soldier_count >= tower.max_capacity:
			var full_for: float = float(_full_time.get(tower.id, 0.0)) + delta
			_full_time[tower.id] = full_for
			if full_for >= full_wait_seconds:
				any_full_ready = true
		else:
			_full_time[tower.id] = 0.0

	for id in _full_time.keys():
		if not owned.has(id):
			_full_time.erase(id)
	for id in _dispatch_cooldown_until.keys():
		if not owned.has(id):
			_dispatch_cooldown_until.erase(id)

	if any_full_ready and _overflow_cooldown <= 0.0:
		_overflow_cooldown = 1.0
		_on_decision()

func _on_decision() -> void:
	if _tower_manager == null:
		return
	var mine: Array = []
	var candidates: Array = []
	for tower in _tower_manager.get_towers():
		if tower.owner_type == owner_id:
			mine.append(tower)
		else:
			candidates.append(tower)
	if mine.is_empty() or candidates.is_empty():
		return

	var target = _current_target(candidates)
	if target != null and not _target_feasible_for_any(target, mine):
		target = null
	if target == null:
		target = _choose_feasible_target(mine, candidates)
		_target_id = target.id if target != null else -1

	for tower in mine:
		if _is_on_cooldown(tower):
			continue
		# Keep Gold Mine soldiers stationed: their garrison is the AI's
		# steady battle-gold income (the mine itself does not attack).
		if int(tower.role) == TowerData.Role.GOLD_MINE:
			continue
		var available: int = _tower_manager.get_dispatch_count(tower.soldier_count)
		if available <= 0:
			continue

		if target != null and _can_attack(tower, target):
			_dispatch(tower, target, available)
			continue

		var local_target = _choose_target_for_tower(tower, candidates)
		if local_target != null:
			_dispatch(tower, local_target, available)
			continue

		# No feasible attack. If this tower has been full for the grace
		# period, use its excess force instead of leaving it idle.
		if _is_full(tower) and float(_full_time.get(tower.id, 0.0)) >= full_wait_seconds:
			var reinforce_target = _choose_reinforce_target(tower, mine, candidates)
			if reinforce_target != null:
				_dispatch(tower, reinforce_target, available)
				continue
			var pressure_target = _choose_pressure_target(tower, candidates)
			if pressure_target != null:
				_dispatch(tower, pressure_target, available)

func _dispatch(source, target, count: int) -> void:
	if source == null or target == null or count <= 0:
		return
	if _tower_manager.is_route_blocked(source.world_position, target.world_position):
		return
	if not _tower_manager.request_dispatch(source.id, target.id):
		return
	_full_time[source.id] = 0.0
	var spawn_interval := 0.08
	if _tower_manager.config != null:
		spawn_interval = float(_tower_manager.config.soldier_spawn_interval)
	var cooldown: float = maxf(0.5, float(count) * spawn_interval + 0.25)
	_dispatch_cooldown_until[source.id] = _game_time + cooldown

func _is_full(tower) -> bool:
	return tower != null and tower.max_capacity > 0 and tower.soldier_count >= tower.max_capacity

func _is_on_cooldown(tower) -> bool:
	if tower == null:
		return false
	return _game_time < float(_dispatch_cooldown_until.get(tower.id, 0.0))

## A tower can attack `target` when the route is not blocked, the tower has
## enough force under the current difficulty, and the target is beatable.
func _can_attack(tower, target) -> bool:
	if tower == null or target == null:
		return false
	if target.owner_type == owner_id:
		return false
	if int(tower.role) == TowerData.Role.GOLD_MINE:
		return false
	if _is_on_cooldown(tower):
		return false
	if _tower_manager.is_route_blocked(tower.world_position, target.world_position):
		return false
	var available: int = _tower_manager.get_dispatch_count(tower.soldier_count)
	if available <= 0:
		return false
	var max_sendable: int = _tower_manager.get_dispatch_count(tower.max_capacity)
	var required_force: int = mini(minimum_force, max_sendable)
	if available < required_force:
		return false
	if available <= target.soldier_count * force_ratio:
		# Ironwall Siege: neutral gates and wall towers are fortifications, not
		# producing players. Trading soldiers 1:1 in attrition waves is how a
		# siege works, so those targets ignore the usual ratio check.
		if not _is_siege_attrition_target(target):
			return false
	return true

func _is_siege_attrition_target(target) -> bool:
	if not _siege_mode or target == null:
		return false
	if int(target.owner_type) != TowerData.Owner.NEUTRAL:
		return false
	var role: int = int(target.role)
	return role == TowerData.Role.GATE or role == TowerData.Role.WALL_TOWER or role == TowerData.Role.VAULT or role == TowerData.Role.DRUM or role == TowerData.Role.SIGNAL or role == TowerData.Role.GOLD_MINE or role == TowerData.Role.WAR_CAMP

## Highest wall layer that still has no gate owned by this AI. The enemy base
## is at the top, so it must breach layers from high to low.
func _siege_front_layer() -> int:
	if not _siege_mode or _tower_manager == null:
		return 0
	var max_layer := 0
	for tower in _tower_manager.get_towers():
		if int(tower.role) == TowerData.Role.GATE:
			max_layer = maxi(max_layer, int(tower.layer_index))
	for layer in range(max_layer, 0, -1):
		var breached := false
		for tower in _tower_manager.get_towers():
			if int(tower.role) == TowerData.Role.GATE and int(tower.layer_index) == layer and int(tower.owner_type) == owner_id:
				breached = true
				break
		if not breached:
			return layer
	return 0

## Priority offset used by the siege target scoring: gates of the current
## breach layer come first, then the enemy Camp Keep, while a captured own
## Citadel is always retaken with top urgency. Side wall towers are still a
## little more attractive than open-field targets.
func _siege_score_bonus(candidate) -> float:
	if not _siege_mode or candidate == null:
		return 0.0
	var bonus := 0.0
	var role: int = int(candidate.role)
	if role == TowerData.Role.CITADEL:
		if int(candidate.owner_type) != owner_id:
			bonus -= 20000.0
	elif role == TowerData.Role.CAMP:
		if int(candidate.owner_type) != owner_id:
			bonus -= 3500.0
	if role == TowerData.Role.GATE:
		var layer: int = int(candidate.layer_index)
		var front: int = _siege_front_layer()
		if layer == front and front > 0:
			bonus -= 600.0
		elif layer == front - 1 or layer == front + 1:
			bonus -= 150.0
		else:
			bonus -= 50.0
		if int(candidate.owner_type) == TowerData.Owner.PLAYER:
			# A player-held gate is a bridgehead that must be taken back.
			bonus -= 900.0
	elif role == TowerData.Role.WALL_TOWER:
		# Flank/courtyard towers are softer, boost production and grow the AI's
		# territory, so the siege planner clears reachable ones before a heavy
		# gate keep. Once none are reachable the front gate comes next.
		bonus -= 700.0
	elif role == TowerData.Role.GOLD_MINE:
		# Gold Mines fund the AI's own tower upgrades and soldier waves.
		bonus -= 1300.0
	elif role == TowerData.Role.WAR_CAMP:
		# Rival warlord's seat: a valuable three-way target once reachable.
		if int(candidate.owner_type) != owner_id:
			bonus -= 2400.0
	return bonus

func _target_feasible_for_any(target, mine: Array) -> bool:
	if target == null:
		return false
	for tower in mine:
		if _can_attack(tower, target):
			return true
	return false

func _current_target(candidates: Array):
	if _target_id == -1:
		return null
	for candidate in candidates:
		if candidate.id == _target_id:
			return candidate
	return null

func _choose_feasible_target(mine: Array, candidates: Array):
	var best = null
	var best_score := INF
	for candidate in candidates:
		var nearest := INF
		var feasible := false
		for tower in mine:
			if not _can_attack(tower, candidate):
				continue
			feasible = true
			nearest = minf(nearest, float(tower.world_position.distance_to(candidate.world_position)))
		if not feasible:
			continue
		# Prefer weak defenders and short travel distances.
		var score: float = float(candidate.soldier_count) + nearest * 0.08 + _siege_score_bonus(candidate)
		if priority_tower_id != -1 and candidate.id == priority_tower_id:
			score -= 1000.0
		if score < best_score:
			best_score = score
			best = candidate
	return best

func _choose_target_for_tower(tower, candidates: Array):
	var best = null
	var best_score := INF
	for candidate in candidates:
		if not _can_attack(tower, candidate):
			continue
		var score: float = float(candidate.soldier_count) + float(tower.world_position.distance_to(candidate.world_position)) * 0.08 + _siege_score_bonus(candidate)
		if priority_tower_id != -1 and candidate.id == priority_tower_id:
			score -= 1000.0
		if score < best_score:
			best_score = score
			best = candidate
	return best

## Rearm a full tower by sending its excess soldiers to an owned tower that
## is closer to the front. Only towers with a strictly better reachable
## target distance are chosen, so soldiers do not bounce back and forth.
func _choose_reinforce_target(source, mine: Array, candidates: Array):
	var source_distance: float = _nearest_reachable_candidate_distance(source, candidates)
	var best = null
	var best_distance := source_distance
	for tower in mine:
		if tower.id == source.id:
			continue
		if _tower_manager.is_route_blocked(source.world_position, tower.world_position):
			continue
		var front_distance: float = _nearest_reachable_candidate_distance(tower, candidates)
		if front_distance >= INF:
			continue
		if front_distance < best_distance - 0.001:
			best_distance = front_distance
			best = tower
	return best

## Fallback for a full tower with no feasible attack and no forward tower:
## push toward the weakest reachable target anyway so the tower does not sit
## full forever.
func _choose_pressure_target(source, candidates: Array):
	var best = null
	var best_score := INF
	for candidate in candidates:
		if candidate == null or candidate.owner_type == owner_id:
			continue
		if _tower_manager.is_route_blocked(source.world_position, candidate.world_position):
			continue
		var score: float = float(candidate.soldier_count) + float(source.world_position.distance_to(candidate.world_position)) * 0.08 + _siege_score_bonus(candidate)
		if priority_tower_id != -1 and candidate.id == priority_tower_id:
			score -= 1000.0
		if score < best_score:
			best_score = score
			best = candidate
	return best

func _nearest_reachable_candidate_distance(tower, candidates: Array) -> float:
	var nearest := INF
	for candidate in candidates:
		if candidate == null or candidate.owner_type == owner_id:
			continue
		if _tower_manager.is_route_blocked(tower.world_position, candidate.world_position):
			continue
		nearest = minf(nearest, float(tower.world_position.distance_to(candidate.world_position)))
	return nearest
