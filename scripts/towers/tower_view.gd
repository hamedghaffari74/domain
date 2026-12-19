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
@onready var _ledge: MeshInstance3D = $Ledge
@onready var _battlements: Node3D = $Battlements
@onready var _flag_pole: Node3D = $FlagPole
@onready var _pole: MeshInstance3D = $FlagPole/Pole
@onready var _flag: MeshInstance3D = $FlagPole/Flag
@onready var _door: MeshInstance3D = $Door
@onready var _label: Label3D = $SoldierLabel
@onready var _ring: MeshInstance3D = $HighlightRing

var tower_id: int = -1
var _mat_body: StandardMaterial3D
var _mat_crown: StandardMaterial3D
var _mat_flag: StandardMaterial3D
var _mat_ring: StandardMaterial3D
var _crown_battlements: MeshInstance3D = null
var _classic_trim: MeshInstance3D = null
## Shop tower model state: "classic" shows the tower.tscn parts.
var _skin_id: String = "classic"
var _skin_root: Node3D = null
var _skin_spin: Node3D = null
var _skin_mats: Dictionary = {}
var _classic_parts: Array[Node3D] = []
## Crown Hunt: floating crown marker above the designated crown tower.
var _crown_active: bool = false
var _crown_root: Node3D = null
var _flash_tween: Tween = null
const CROWN_BASE_Y := 5.15

# Shared across every tower instance on the map (and every level): merged
# static geometry is built exactly once, never per tower. Classic parts are
# merged into two meshes (Crown+Battlements and Ledge+Pole+Door) to cut the
# per-tower draw calls on weak phones.
static var _shared_battlements: ArrayMesh = null
static var _shared_crown_battlements: ArrayMesh = null
static var _shared_trim: ArrayMesh = null
static var _shared_trim_material: StandardMaterial3D = null

func _ready() -> void:
	_mat_body = _make_material(Color.WHITE)
	_mat_crown = _make_material(Color.WHITE)
	_mat_flag = _make_material(Color.WHITE)
	_mat_ring = _make_material(Color(1.0, 0.88, 0.35))
	_mat_ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_ring.emission_enabled = true
	_mat_ring.emission = Color(1.0, 0.88, 0.35)
	_body.material_override = _mat_body
	_flag.material_override = _mat_flag
	_ring.material_override = _mat_ring
	_ring.visible = false
	if _shared_battlements == null:
		_shared_battlements = _build_battlement_mesh()
	if _shared_crown_battlements == null:
		_shared_crown_battlements = _build_merged_crown_mesh(_crown.mesh, _crown.position, _shared_battlements, _battlements.position)
	if _shared_trim == null:
		_shared_trim = _build_merged_trim_mesh()
	_crown_battlements = MeshInstance3D.new()
	_crown_battlements.name = "CrownBattlements"
	_crown_battlements.mesh = _shared_crown_battlements
	_crown_battlements.material_override = _mat_crown
	_crown_battlements.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crown_battlements)
	_classic_trim = MeshInstance3D.new()
	_classic_trim.name = "ClassicTrim"
	_classic_trim.mesh = _shared_trim
	_classic_trim.material_override = _get_trim_material()
	_classic_trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_classic_trim)
	# Original separate meshes stay in the scene for structure/compatibility
	# but are hidden; the merged meshes above draw the same geometry.
	_crown.visible = false
	_battlements.visible = false
	_ledge.visible = false
	_pole.visible = false
	_door.visible = false
	# Classic parts hidden while a shop model is shown (Base plinth stays).
	for part_name in ["Body", "ClassicTrim", "CrownBattlements", "FlagPole"]:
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

static func _build_merged_crown_mesh(crown_mesh: Mesh, crown_pos: Vector3, battlement_mesh: Mesh, battlement_pos: Vector3) -> ArrayMesh:
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface_tool.append_from(crown_mesh, 0, Transform3D(Basis.IDENTITY, crown_pos))
	surface_tool.append_from(battlement_mesh, 0, Transform3D(Basis.IDENTITY, battlement_pos))
	return surface_tool.commit()

static func _build_merged_trim_mesh() -> ArrayMesh:
	# Positions match tower.tscn: Ledge (0,2.32,0), Door (0,0.33,0.94),
	# FlagPole (0,3.35,0) + Pole (0,0.5,0).
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ledge_mesh := CylinderMesh.new()
	ledge_mesh.top_radius = 1.06
	ledge_mesh.bottom_radius = 0.96
	ledge_mesh.height = 0.16
	ledge_mesh.radial_segments = 14
	surface_tool.append_from(ledge_mesh, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.32, 0.0)))
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(0.34, 0.62, 0.12)
	surface_tool.append_from(door_mesh, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.33, 0.94)))
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.035
	pole_mesh.bottom_radius = 0.045
	pole_mesh.height = 1.0
	pole_mesh.radial_segments = 6
	surface_tool.append_from(pole_mesh, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.85, 0.0)))
	return surface_tool.commit()

static func _get_trim_material() -> StandardMaterial3D:
	if _shared_trim_material == null:
		_shared_trim_material = StandardMaterial3D.new()
		_shared_trim_material.albedo_color = Color(0.34, 0.3, 0.26)
		_shared_trim_material.roughness = 0.9
	return _shared_trim_material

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
	# Crown + battlements share one merged mesh/material.
	var crown_color: Color = accent.darkened(0.3)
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
		_mat_flag.albedo_color = flag_color.lerp(Color.WHITE, 0.65)
		var tween := create_tween()
		tween.tween_property(_mat_body, "albedo_color", body_color, 0.5)
		tween.parallel().tween_property(_mat_crown, "albedo_color", crown_color, 0.5)
		tween.parallel().tween_property(_mat_flag, "albedo_color", flag_color, 0.5)
	else:
		_mat_body.albedo_color = body_color
		_mat_crown.albedo_color = crown_color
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
	# Big battles trigger many arrivals per second; never stack tweens.
	if _flash_tween != null and _flash_tween.is_valid() and _flash_tween.is_running():
		return
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "scale", Vector3(1.07, 1.07, 1.07), 0.08)
	_flash_tween.tween_property(self, "scale", Vector3.ONE, 0.12)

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
	set_process(_skin_spin != null or _crown_active)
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

## Marks this tower as the Crown Hunt objective with a floating gold crown.
func set_crown(on: bool) -> void:
	_crown_active = on
	if on:
		_ensure_crown_marker()
	if _crown_root != null:
		_crown_root.visible = on
	set_process(_skin_spin != null or _crown_active)

func _ensure_crown_marker() -> void:
	if _crown_root != null:
		return
	_crown_root = Node3D.new()
	_crown_root.name = "CrownMarker"
	_crown_root.position = Vector3(0, CROWN_BASE_Y, 0)
	add_child(_crown_root)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.78, 0.22)
	gold.roughness = 0.35
	gold.metallic = 0.55
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.66, 0.12)
	gold.emission_energy_multiplier = 0.9
	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = 0.5
	band_mesh.bottom_radius = 0.56
	band_mesh.height = 0.18
	band_mesh.radial_segments = 12
	var band := MeshInstance3D.new()
	band.mesh = band_mesh
	band.material_override = gold
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crown_root.add_child(band)
	for i in 5:
		var spike_mesh := CylinderMesh.new()
		spike_mesh.top_radius = 0.025
		spike_mesh.bottom_radius = 0.12
		spike_mesh.height = 0.32
		spike_mesh.radial_segments = 6
		var spike := MeshInstance3D.new()
		spike.mesh = spike_mesh
		spike.material_override = gold
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := TAU * float(i) / 5.0
		spike.position = Vector3(cos(angle) * 0.40, 0.22, sin(angle) * 0.40)
		_crown_root.add_child(spike)
	var gem_mesh := SphereMesh.new()
	gem_mesh.radius = 0.12
	gem_mesh.height = 0.24
	gem_mesh.radial_segments = 8
	gem_mesh.rings = 4
	var gem_mat := StandardMaterial3D.new()
	gem_mat.albedo_color = Color(0.24, 0.64, 1.0)
	gem_mat.emission_enabled = true
	gem_mat.emission = Color(0.24, 0.56, 1.0)
	gem_mat.emission_energy_multiplier = 0.8
	var gem := MeshInstance3D.new()
	gem.mesh = gem_mesh
	gem.material_override = gem_mat
	gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gem.position = Vector3(0, 0.24, 0)
	_crown_root.add_child(gem)
	_crown_root.visible = false

## Only runs while a model with a "Spin" node (gems, light beams) is shown
## or while the floating Crown Hunt crown is active.
func _process(delta: float) -> void:
	if _skin_spin != null:
		_skin_spin.rotate_y(delta * 0.9)
	if _crown_root != null and _crown_active:
		_crown_root.rotate_y(delta * 0.7)
		_crown_root.position.y = CROWN_BASE_Y + sin(Time.get_ticks_msec() * 0.003) * 0.08

func color_for_owner(owner_type: int) -> Color:
	return TeamColors.for_owner(owner_type)
