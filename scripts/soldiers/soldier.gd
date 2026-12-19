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
var _active := false

@onready var _mesh: MeshInstance3D = $Mesh

func _ready() -> void:
	visible = false
	# Drawn through ArmyManager's shared MultiMesh batches (one draw call per
	# owner) instead of one MeshInstance per soldier — much faster in big fights.
	if _mesh != null:
		_mesh.visible = false
	set_process(false)

func configure(p_owner_type: int, from_position: Vector3, to_position: Vector3, p_target_tower_id: int, p_speed: float, material: Material) -> void:
	owner_type = p_owner_type
	target_tower_id = p_target_tower_id
	target_position = to_position
	speed = p_speed
	position = from_position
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
	position += (to_target / distance) * step
