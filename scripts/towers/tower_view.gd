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
## Shop tower models (player towers only).
const TowerSkins := preload("res://scripts/towers/tower_skins.gd")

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
## Shop tower model state: "classic" shows the tower.tscn parts.
var _skin_id: String = "classic"
var _skin_root: Node3D = null
var _skin_spin: Node3D = null
var _skin_mats: Dictionary = {}
var _classic_parts: Array[Node3D] = []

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
	# Classic parts hidden while a shop model is shown (Base plinth stays).
	for part_name in ["Body", "Ledge", "Crown", "Battlements", "FlagPole", "Door"]:
		var part := get_node_or_null(NodePath(part_name)) as Node3D
		if part != null:
			_classic_parts.append(part)
	set_process(false)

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
	# Shop look (player only): a two-tone color puts the secondary color on the
	# crown, battlements and flag; a pattern textures the body and flag (the
	# texture carries the colors, so their albedo becomes white). Other owners
	# and the default look keep the original plain colors.
	var accent := color
	var texture: Texture2D = null
	if owner_type == TeamColors.TowerData.Owner.PLAYER:
		if TeamColors.player_two_tone:
			accent = TeamColors.player_secondary
		texture = TeamColors.player_pattern_texture()
	_mat_body.albedo_texture = texture
	_mat_flag.albedo_texture = texture
	_mat_body.uv1_scale = Vector3(3, 2, 1) if texture != null else Vector3.ONE
	var body_color: Color = Color.WHITE if texture != null else color
	var flag_color: Color = Color.WHITE if texture != null else accent
	var crown_color: Color = accent.darkened(0.25)
	var battlement_color: Color = accent.darkened(0.35)
	# Shop tower model (player only); enemies / neutrals keep the classic one.
	var model_id: String = TeamColors.player_tower if owner_type == TowerData.Owner.PLAYER else "classic"
	var model_changed: bool = _set_model(model_id)
	if _skin_root != null:
		_color_skin(body_color, accent, texture, animated)
	if model_changed and animated:
		scale = Vector3(0.8, 0.8, 0.8)
		create_tween().tween_property(self, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if animated:
		_mat_body.albedo_color = body_color.lerp(Color.WHITE, 0.65)
		_mat_crown.albedo_color = crown_color.lerp(Color.WHITE, 0.65)
		_mat_battlements.albedo_color = battlement_color.lerp(Color.WHITE, 0.65)
		_mat_flag.albedo_color = flag_color.lerp(Color.WHITE, 0.65)
		var tween := create_tween()
		tween.tween_property(_mat_body, "albedo_color", body_color, 0.5)
		tween.parallel().tween_property(_mat_crown, "albedo_color", crown_color, 0.5)
		tween.parallel().tween_property(_mat_battlements, "albedo_color", battlement_color, 0.5)
		tween.parallel().tween_property(_mat_flag, "albedo_color", flag_color, 0.5)
	else:
		_mat_body.albedo_color = body_color
		_mat_crown.albedo_color = crown_color
		_mat_battlements.albedo_color = battlement_color
		_mat_flag.albedo_color = flag_color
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

# --- Shop tower models -----------------------------------------------------

## Shows the code-built shop model `id`, or the classic parts for "classic"
## / unknown ids. Returns true when the visible model changed.
func _set_model(id: String) -> bool:
	var wanted: String = id if TowerSkins.has_model(id) else "classic"
	if wanted == _skin_id:
		return false
	if _skin_root != null:
		_skin_root.queue_free()
		_skin_root = null
		_skin_spin = null
	_skin_id = wanted
	var classic: bool = wanted == "classic"
	for part in _classic_parts:
		part.visible = classic
	if not classic:
		if _skin_mats.is_empty():
			_skin_mats = TowerSkins.make_materials()
		_skin_root = TowerSkins.build(wanted, _skin_mats)
		add_child(_skin_root)
		_skin_spin = _skin_root.get_node_or_null("Spin") as Node3D
	set_process(_skin_spin != null)
	return true

func _color_skin(body_color: Color, accent: Color, texture: Texture2D, animated: bool) -> void:
	var main: StandardMaterial3D = _skin_mats["main"]
	var acc: StandardMaterial3D = _skin_mats["accent"]
	var glow: StandardMaterial3D = _skin_mats["glow"]
	main.albedo_texture = texture
	main.uv1_scale = Vector3(3, 2, 1) if texture != null else Vector3.ONE
	var accent_color: Color = accent.darkened(0.25)
	var glow_color: Color = accent.lightened(0.35)
	glow.albedo_color = glow_color
	glow.emission = glow_color
	if animated:
		main.albedo_color = body_color.lerp(Color.WHITE, 0.65)
		acc.albedo_color = accent_color.lerp(Color.WHITE, 0.65)
		var tween := create_tween()
		tween.tween_property(main, "albedo_color", body_color, 0.5)
		tween.parallel().tween_property(acc, "albedo_color", accent_color, 0.5)
	else:
		main.albedo_color = body_color
		acc.albedo_color = accent_color

## Only runs while a model with a "Spin" node (gems, light beams) is shown.
func _process(delta: float) -> void:
	if _skin_spin != null:
		_skin_spin.rotate_y(delta * 0.9)

func color_for_owner(owner_type: int) -> Color:
	return TeamColors.for_owner(owner_type)
