extends Node
## Simple enemy AI controller. Every `decision_interval` seconds it looks at
## its towers, picks a worthwhile target, and issues exactly the same
## dispatch command the human player uses (TowerManager.request_dispatch),
## so ownership/combat rules are identical for both sides.
##
## Deliberately simple: no long-term planning, no machine learning. It
## avoids attacking with insufficient force, keeps its current target until
## it is captured or clearly out of reach (so it does not flip-flop), and
## never exceeds tower capacity or production rules because those live in
## TowerManager.

const TowerData := preload("res://scripts/towers/tower_data.gd")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")

@export var decision_interval := 4.0
@export var minimum_force := 6
@export var force_ratio := 1.25
## Which faction this controller plays (ENEMY or ENEMY2). Every tower not
## owned by this faction is a valid target, so two AIs on the same map also
## fight each other (free-for-all).
@export var owner_id: int = TowerData.Owner.ENEMY

var _tower_manager: Node
var _target_id := -1
var _timer: Timer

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
	if target != null and _max_force(mine) <= target.soldier_count * _ratio_for(target) + 1:
		# Current target has become too strong for everything we have;
		# look for a weaker option instead of stalling forever.
		target = null
	if target == null:
		target = _choose_target(mine, candidates)
		_target_id = target.id if target != null else -1
	if target == null:
		return

	var min_force: int = _min_force_for(target)
	var ratio: float = _ratio_for(target)
	for tower in mine:
		# Only half of a tower's soldiers are sent per dispatch, so the AI
		# must count that available force -- not the full garrison.
		var available: int = _tower_manager.get_dispatch_count(tower.soldier_count)
		if available < min_force:
			continue
		if available <= target.soldier_count * ratio:
			continue
		_tower_manager.request_dispatch(tower.id, target.id)

## Neutral/empty towers are cheap opportunities: expand faster without making
## attacks on defended enemy/player towers reckless.
func _min_force_for(target) -> int:
	if target != null and target.owner_type == TowerData.Owner.NEUTRAL:
		return mini(minimum_force, 3)
	return minimum_force

func _ratio_for(target) -> float:
	if target != null and target.owner_type == TowerData.Owner.NEUTRAL:
		return minf(force_ratio, 1.0)
	return force_ratio
func _current_target(candidates: Array):
	if _target_id == -1:
		return null
	for candidate in candidates:
		if candidate.id == _target_id:
			return candidate
	return null

func _max_force(mine: Array) -> int:
	var best := 0
	for tower in mine:
		best = max(best, _tower_manager.get_dispatch_count(tower.soldier_count))
	return best

func _choose_target(mine: Array, candidates: Array):
	var best = null
	var best_score := INF
	for candidate in candidates:
		var nearest := INF
		for tower in mine:
			nearest = min(nearest, tower.world_position.distance_to(candidate.world_position))
		# Prefer weak defenders and short travel distances.
		var score := float(candidate.soldier_count) + nearest * 0.08
		if score < best_score:
			best_score = score
			best = candidate
	return best
