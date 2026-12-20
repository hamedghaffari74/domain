extends Node3D
## One individual soldier unit. Purely movement + visuals: it walks from a
## spawn point to its destination and emits `arrived` when it gets there.
## It never decides anything about combat — TowerManager resolves combat
## when the soldier arrives, keeping movement and combat separated.

signal arrived(soldier: Node3D)

var owner_type: int = 0
var target_tower_id: int = -1
var target_position := Vector3.ZERO
var speed := 6.5
## Direction the soldier model faces (radians around Y); model faces +Z.
var facing := 0.0
## Advances while marching so the batched visual can bob/sway naturally.
var walk_phase := 0.0
## Stride speed for the batched walk animation (slower armies step slower).
var walk_rate := 11.0
var _active := false

@onready var _mesh: MeshInstance3D = $Mesh

func _ready() -> void:
	visible = false
	# Drawn through ArmyManager's shared MultiMesh batches (one draw call per
	# owner) instead of one MeshInstance per soldier — much faster in big fights.
	if _mesh != null:
		_mesh.visible = false
	set_process(false)

func configure(p_owner_type: int, from_position: Vector3, to_position: Vector3, p_target_tower_id: int, p_speed: float, material: Material = null, p_phase: float = 0.0) -> void:
	owner_type = p_owner_type
	target_tower_id = p_target_tower_id
	target_position = to_position
	speed = p_speed
	walk_rate = clampf(speed * 3.4, 4.0, 11.0)
	position = from_position
	var direction := to_position - from_position
	if direction.length_squared() > 0.000001:
		facing = atan2(direction.x, direction.z)
	walk_phase = p_phase
	if _mesh != null and material != null:
		_mesh.material_override = material
	_active = true
	visible = true
	set_process(true)

func deactivate() -> void:
	_active = false
	visible = false
	set_process(false)

func _process(delta: float) -> void:
	if not _active:
		return
	var to_target := target_position - position
	var distance := to_target.length()
	var step := speed * delta
	if distance <= step or distance < 0.001:
		position = target_position
		_active = false
		set_process(false)
		arrived.emit(self)
		return
	var direction := to_target / distance
	facing = atan2(direction.x, direction.z)
	walk_phase = fmod(walk_phase + delta * walk_rate, TAU)
	position += direction * step
