extends Node3D
## Tower visual: a compact medieval stone tower. Reads its owner color from
## TowerView (body, crown, battlements, flag) so team ownership is obvious
## at a glance from the top-down camera, with the soldier count label kept
## large and outlined for readability.
##
## Visual only: all state lives in TowerData/TowerManager, and the level
## controller drives this script through setup()/update_*().

const TowerData := preload("res://scripts/towers/tower_data.gd")
## Team colors are shared with cities, territory and soldiers.
const TeamColors := preload("res://scripts/core/team_colors.gd")

@onready var _body: MeshInstance3D = $Body
@onready var _crown: MeshInstance3D = $Crown
@onready var _battlements: Node3D = $Battlements
@onready var _battlement_mesh: MeshInstance3D = null
@onready var _flag: MeshInstance3D = $FlagPole/Flag
@onready var _label: Label3D = $SoldierLabel
@onready var _ring: MeshInstance3D = $HighlightRing

var tower_id: int = -1
var _mat_body: StandardMaterial3D
var _mat_crown: StandardMaterial3D
var _mat_battlements: StandardMaterial3D
var _mat_flag: StandardMaterial3D
var _mat_ring: StandardMaterial3D

# Shared across every tower instance on the map (and every level): the ring
# of crenellations is built exactly once, never per tower.
static var _shared_battlements: ArrayMesh = null

func _ready() -> void:
	_mat_body = _make_material(Color.WHITE)
	_mat_crown = _make_material(Color.WHITE)
	_mat_battlements = _make_material(Color.WHITE)
	_mat_flag = _make_material(Color.WHITE)
	_mat_ring = _make_material(Color(1.0, 0.88, 0.35))
	_mat_ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_ring.emission_enabled = true
	_mat_ring.emission = Color(1.0, 0.88, 0.35)
	_body.material_override = _mat_body
	_crown.material_override = _mat_crown
	_flag.material_override = _mat_flag
	_ring.material_override = _mat_ring
	_ring.visible = false
	if _shared_battlements == null:
		_shared_battlements = _build_battlement_mesh()
	_battlement_mesh = MeshInstance3D.new()
	_battlement_mesh.mesh = _shared_battlements
	_battlement_mesh.material_override = _mat_battlements
	_battlements.add_child(_battlement_mesh)

## A ring of 10 stone merlons around the top of the tower, built once and
## shared by every tower instance.
static func _build_battlement_mesh() -> ArrayMesh:
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var merlon := BoxMesh.new()
	merlon.size = Vector3(0.26, 0.24, 0.2)
	for i in 10:
		var angle := TAU * float(i) / 10.0
		var basis := Basis(Vector3.UP, -angle)
		var position := Vector3(cos(angle) * 0.92, 0.0, sin(angle) * 0.92)
		surface_tool.append_from(merlon, 0, Transform3D(basis, position))
	return surface_tool.commit()

func _make_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88
	return mat

func setup(data) -> void:
	tower_id = data.id
	position = data.world_position
	update_ownership(data.owner_type, false)
	update_soldier_count(data.soldier_count)

func update_ownership(owner_type: int, animated := true) -> void:
	if _mat_body == null:
		return
	var color := color_for_owner(owner_type)
	if animated:
		_mat_body.albedo_color = color.lerp(Color.WHITE, 0.65)
		_mat_crown.albedo_color = color.lerp(Color.WHITE, 0.65)
		_mat_battlements.albedo_color = color.lerp(Color.WHITE, 0.65)
		_mat_flag.albedo_color = color.lerp(Color.WHITE, 0.65)
		var tween := create_tween()
		tween.tween_property(_mat_body, "albedo_color", color, 0.5)
		tween.parallel().tween_property(_mat_crown, "albedo_color", color.darkened(0.25), 0.5)
		tween.parallel().tween_property(_mat_battlements, "albedo_color", color.darkened(0.35), 0.5)
		tween.parallel().tween_property(_mat_flag, "albedo_color", color, 0.5)
	else:
		_mat_body.albedo_color = color
		_mat_crown.albedo_color = color.darkened(0.25)
		_mat_battlements.albedo_color = color.darkened(0.35)
		_mat_flag.albedo_color = color
	_label.modulate = color.lightened(0.35)

func update_soldier_count(count: int) -> void:
	_label.text = str(count)

func set_highlight(on: bool, color := Color(1.0, 0.88, 0.35)) -> void:
	if _ring == null:
		return
	_ring.visible = on
	_mat_ring.albedo_color = color
	_mat_ring.emission = color

func flash_combat() -> void:
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3(1.07, 1.07, 1.07), 0.08)
	tween.tween_property(self, "scale", Vector3.ONE, 0.12)

func color_for_owner(owner_type: int) -> Color:
	return TeamColors.for_owner(owner_type)
