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
var _crown_mat: StandardMaterial3D = null
var _crown_tint := Color(1.0, 0.78, 0.22)
## Ironwall Siege: floating bronze shield/emblem above gate keeps.
var _gate_root: Node3D = null
var _gate_mat: StandardMaterial3D = null
## Ironwall Siege: floating relic emblem (gold coin / war drum / signal spire).
var _relic_root: Node3D = null
var _relic_mat: StandardMaterial3D = null
var _relic_role := 0
var _relic_base_y := 5.05
## Ironwall Siege tower abilities: side badges for Arrow Volley / Reinforce
## and a small gold vault badge for the Capacity storage upgrade.
var _ability_root: Node3D = null
var _volley_marker: Node3D = null
var _reinforce_marker: Node3D = null
var _capacity_marker: Node3D = null
var _volley_mat: StandardMaterial3D = null
var _reinforce_mat: StandardMaterial3D = null
var _capacity_mat: StandardMaterial3D = null
var _flash_tween: Tween = null
## Ironwall Siege: Gold Mine floating gold bars emblem.
var _goldmine_root: Node3D = null
var _goldmine_mat: StandardMaterial3D = null
const CROWN_BASE_Y := 5.15
const GATE_MARKER_Y := 5.25
const ABILITY_MARKER_Y := 4.25
const GOLDMINE_BASE_Y := 5.05

## Classic-tower trim palette (baked as vertex colors into one shared mesh).
const TRIM_STONE_LIGHT := Color(0.70, 0.67, 0.61)
const TRIM_STONE_MID := Color(0.56, 0.53, 0.48)
const TRIM_STONE_DARK := Color(0.40, 0.38, 0.35)
const TRIM_WOOD_DOOR := Color(0.32, 0.21, 0.13)
const TRIM_WOOD_DARK := Color(0.20, 0.13, 0.08)
const TRIM_IRON := Color(0.20, 0.21, 0.24)
const TRIM_GOLD := Color(0.96, 0.76, 0.30)
const TRIM_WINDOW := Color(1.0, 0.86, 0.42)

# Shared across every tower instance on the map (and every level): merged
# static geometry is built exactly once, never per tower. The classic tower
# is split into two shared meshes (team-colored roof/emblem + vertex-colored
# stone/wood/gold trim), keeping the per-tower draw calls low on phones.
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
	if _shared_crown_battlements == null:
		_shared_crown_battlements = _build_classic_team_mesh()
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

## Team-colored parts of the classic tower: a two-tier conical roof and the
## inner heraldic panel on the front shield plaque. Tinted by _mat_crown.
static func _build_classic_team_mesh() -> ArrayMesh:
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lower_roof := CylinderMesh.new()
	lower_roof.top_radius = 0.32
	lower_roof.bottom_radius = 1.0
	lower_roof.height = 0.58
	lower_roof.radial_segments = 14
	lower_roof.rings = 1
	surface_tool.append_from(lower_roof, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 2.79, 0.0)))
	var upper_roof := CylinderMesh.new()
	upper_roof.top_radius = 0.025
	upper_roof.bottom_radius = 0.33
	upper_roof.height = 0.46
	upper_roof.radial_segments = 14
	upper_roof.rings = 1
	surface_tool.append_from(upper_roof, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.30, 0.0)))
	var emblem := BoxMesh.new()
	emblem.size = Vector3(0.27, 0.33, 0.05)
	surface_tool.append_from(emblem, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.77, 0.928)))
	return surface_tool.commit()

## Stone, wood and metal details of the classic tower, merged into one
## vertex-colored mesh so the whole facade costs a single draw call.
static func _build_merged_trim_mesh() -> ArrayMesh:
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var identity := Basis.IDENTITY

	# Stepped cap on the plinth, foundation collar and molding lip.
	_append_colored_cyl(surface_tool, 1.21, 1.255, 0.08, 14, Transform3D(identity, Vector3(0, 0.32, 0)), TRIM_STONE_LIGHT)
	_append_colored_cyl(surface_tool, 1.02, 1.065, 0.20, 14, Transform3D(identity, Vector3(0, 0.44, 0)), TRIM_STONE_MID)
	_append_colored_cyl(surface_tool, 1.00, 1.03, 0.055, 14, Transform3D(identity, Vector3(0, 0.555, 0)), TRIM_STONE_LIGHT)

	# Engaged stone columns following the tower wall's taper.
	var column_tilt: float = -atan2(0.16, 2.05)
	for angle: float in [-1.02, 1.02, -2.12, 2.12]:
		var radial := Vector3(sin(angle), 0.0, cos(angle))
		var column_basis := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, column_tilt)
		var column_pos: Vector3 = radial * 0.95 + Vector3(0.0, 1.39, 0.0)
		_append_colored_cyl(surface_tool, 0.06, 0.08, 1.68, 10, Transform3D(column_basis, column_pos), TRIM_STONE_LIGHT)

	# Corbel ledge, parapet ring, battlement merlons.
	_append_colored_cyl(surface_tool, 1.10, 0.86, 0.22, 14, Transform3D(identity, Vector3(0, 2.27, 0)), TRIM_STONE_MID)
	_append_colored_cyl(surface_tool, 1.07, 1.09, 0.18, 14, Transform3D(identity, Vector3(0, 2.47, 0)), TRIM_STONE_LIGHT)
	for i in 8:
		var a: float = TAU * float(i) / 8.0
		var merlon_xf := Transform3D(Basis(Vector3.UP, a), Vector3(sin(a) * 1.0, 2.69, cos(a) * 1.0))
		_append_colored_box(surface_tool, Vector3(0.30, 0.26, 0.22), merlon_xf, TRIM_STONE_LIGHT)

	# Gold finial orb at the roof peak; flag pole.
	_append_colored_sphere(surface_tool, 0.10, 0.20, 8, 4, Transform3D(identity, Vector3(0, 3.53, 0)), TRIM_GOLD)
	_append_colored_cyl(surface_tool, 0.035, 0.045, 1.0, 8, Transform3D(identity, Vector3(0, 3.85, 0)), TRIM_IRON)

	# Arched doorway: threshold step, stone surround and keystone, wooden
	# door with plank seams, iron bands and a gold handle.
	_append_colored_box(surface_tool, Vector3(0.56, 0.08, 0.24), Transform3D(identity, Vector3(0, 0.545, 1.02)), TRIM_STONE_LIGHT)
	_append_colored_box(surface_tool, Vector3(0.36, 0.58, 0.08), Transform3D(identity, Vector3(0, 0.875, 0.995)), TRIM_WOOD_DOOR)
	for sx: float in [-0.095, 0.095]:
		_append_colored_box(surface_tool, Vector3(0.022, 0.54, 0.02), Transform3D(identity, Vector3(sx, 0.875, 1.04)), TRIM_WOOD_DARK)
	for band_y: float in [0.72, 1.02]:
		_append_colored_box(surface_tool, Vector3(0.37, 0.045, 0.025), Transform3D(identity, Vector3(0, band_y, 1.043)), TRIM_IRON)
	_append_colored_box(surface_tool, Vector3(0.045, 0.09, 0.025), Transform3D(identity, Vector3(0.10, 0.87, 1.05)), TRIM_GOLD)
	for sx: float in [-0.25, 0.25]:
		_append_colored_box(surface_tool, Vector3(0.10, 0.68, 0.14), Transform3D(identity, Vector3(sx, 0.88, 1.00)), TRIM_STONE_LIGHT)
	_append_colored_box(surface_tool, Vector3(0.62, 0.12, 0.15), Transform3D(identity, Vector3(0, 1.25, 1.00)), TRIM_STONE_LIGHT)
	_append_colored_box(surface_tool, Vector3(0.14, 0.17, 0.09), Transform3D(identity, Vector3(0, 1.255, 1.07)), TRIM_STONE_MID)

	# Glowing mullioned windows on the front-left / front-right facets.
	var body_r := 0.902
	for side: float in [-1.0, 1.0]:
		var a: float = side * 0.62
		var normal := Vector3(sin(a), 0.0, cos(a))
		var yaw_basis := Basis(Vector3.UP, a)
		_append_colored_box(surface_tool, Vector3(0.25, 0.37, 0.07), Transform3D(yaw_basis, normal * (body_r + 0.02) + Vector3(0, 1.76, 0)), TRIM_STONE_LIGHT)
		_append_colored_box(surface_tool, Vector3(0.15, 0.23, 0.04), Transform3D(yaw_basis, normal * (body_r + 0.06) + Vector3(0, 1.76, 0)), TRIM_WINDOW)
		_append_colored_box(surface_tool, Vector3(0.028, 0.23, 0.025), Transform3D(yaw_basis, normal * (body_r + 0.082) + Vector3(0, 1.76, 0)), TRIM_IRON)
		_append_colored_box(surface_tool, Vector3(0.15, 0.028, 0.025), Transform3D(yaw_basis, normal * (body_r + 0.082) + Vector3(0, 1.76, 0)), TRIM_IRON)
		_append_colored_box(surface_tool, Vector3(0.30, 0.06, 0.12), Transform3D(yaw_basis, normal * (body_r + 0.03) + Vector3(0, 1.55, 0)), TRIM_STONE_MID)
		_append_colored_box(surface_tool, Vector3(0.29, 0.075, 0.09), Transform3D(yaw_basis, normal * (body_r + 0.025) + Vector3(0, 1.97, 0)), TRIM_STONE_MID)

	# Heraldic shield plaque above the door (gold diamond over the team panel).
	_append_colored_box(surface_tool, Vector3(0.42, 0.46, 0.06), Transform3D(identity, Vector3(0, 1.77, 0.905)), TRIM_STONE_LIGHT)
	_append_colored_box(surface_tool, Vector3(0.105, 0.105, 0.03), Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(0, 1.78, 0.965)), TRIM_GOLD)

	return surface_tool.commit()

static func _append_colored_part(surface_tool: SurfaceTool, mesh: Mesh, xf: Transform3D, color: Color) -> void:
	var arrays: Array = mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var basis := xf.basis
	if indices.size() > 0:
		for i in indices.size():
			var vi := indices[i]
			var normal: Vector3 = (basis * normals[vi]).normalized() if normals.size() > vi else Vector3.UP
			surface_tool.set_color(color)
			surface_tool.set_normal(normal)
			surface_tool.add_vertex(xf * verts[vi])
	else:
		for vi in verts.size():
			var normal: Vector3 = (basis * normals[vi]).normalized() if normals.size() > vi else Vector3.UP
			surface_tool.set_color(color)
			surface_tool.set_normal(normal)
			surface_tool.add_vertex(xf * verts[vi])

static func _append_colored_box(surface_tool: SurfaceTool, size: Vector3, xf: Transform3D, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_append_colored_part(surface_tool, mesh, xf, color)

static func _append_colored_cyl(surface_tool: SurfaceTool, top_r: float, bottom_r: float, height: float, segments: int, xf: Transform3D, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	_append_colored_part(surface_tool, mesh, xf, color)

static func _append_colored_sphere(surface_tool: SurfaceTool, radius: float, height: float, segments: int, rings: int, xf: Transform3D, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = rings
	_append_colored_part(surface_tool, mesh, xf, color)

static func _get_trim_material() -> StandardMaterial3D:
	if _shared_trim_material == null:
		_shared_trim_material = StandardMaterial3D.new()
		_shared_trim_material.albedo_color = Color.WHITE
		_shared_trim_material.vertex_color_use_as_albedo = true
		# Trim palette constants are authored in sRGB.
		_shared_trim_material.vertex_color_is_srgb = true
		_shared_trim_material.roughness = 0.84
	return _shared_trim_material

func _make_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88
	return mat

func setup(data) -> void:
	tower_id = data.id
	position = data.world_position
	var role: int = int(data.role) if data.get("role") != null else 0
	if role == TowerData.Role.GATE:
		# Gate keeps are slightly larger and carry a floating bronze emblem so
		# the wall openings are immediately readable.
		scale = Vector3(1.14, 1.14, 1.14)
		_ensure_gate_marker()
		_update_gate_marker_color(data.owner_type)
		set_process(true)
	elif role == TowerData.Role.GOLD_MINE:
		# Gold Mine: floating gold bars show where battle gold comes from.
		scale = Vector3(1.1, 1.1, 1.1)
		_ensure_goldmine_marker()
		set_process(true)
	elif role == TowerData.Role.VAULT or role == TowerData.Role.DRUM or role == TowerData.Role.SIGNAL:
		# Reclaimable Royal Relic towers stand out with a glowing, spinning
		# gold coin / war drum / signal crystal floating above the keep.
		scale = Vector3(1.1, 1.1, 1.1)
		_relic_role = role
		_ensure_relic_marker(role)
		set_process(true)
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
	# Roof + heraldic emblem share one merged mesh/material.
	var crown_color: Color = accent.darkened(0.18)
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
	if _gate_mat != null:
		_update_gate_marker_color(owner_type)

func update_soldier_count(count: int) -> void:
	_label.text = str(count)
	# Keep 3-4 digit Ironwall garrisons compact above crowded walls.
	if count >= 10000:
		_label.font_size = 96
	elif count >= 1000:
		_label.font_size = 108
	elif count >= 100:
		_label.font_size = 118
	else:
		_label.font_size = 128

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
	set_process(_skin_spin != null or _crown_active or _gate_root != null or _relic_root != null or _goldmine_root != null or (_ability_root != null and _ability_root.visible))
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

## Marks this tower as an objective with a floating crown. The tint can be
## changed per mode (gold for Crown Hunt, gold/blue for Ironwall bases).
func set_crown(on: bool, tint: Color = Color(1.0, 0.78, 0.22)) -> void:
	_crown_active = on
	_crown_tint = tint
	if on:
		_ensure_crown_marker()
		_apply_crown_tint()
	if _crown_root != null:
		_crown_root.visible = on
	set_process(_skin_spin != null or _crown_active or _gate_root != null or _relic_root != null or _goldmine_root != null or (_ability_root != null and _ability_root.visible))

func _apply_crown_tint() -> void:
	if _crown_mat == null:
		return
	_crown_mat.albedo_color = _crown_tint
	_crown_mat.emission = _crown_tint.darkened(0.1)

func _ensure_crown_marker() -> void:
	if _crown_root != null:
		return
	_crown_root = Node3D.new()
	_crown_root.name = "CrownMarker"
	_crown_root.position = Vector3(0, CROWN_BASE_Y, 0)
	add_child(_crown_root)
	_crown_mat = StandardMaterial3D.new()
	_crown_mat.albedo_color = _crown_tint
	_crown_mat.roughness = 0.35
	_crown_mat.metallic = 0.55
	_crown_mat.emission_enabled = true
	_crown_mat.emission = _crown_tint.darkened(0.1)
	_crown_mat.emission_energy_multiplier = 0.9
	var gold := _crown_mat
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

## Gate-keep emblem: a floating bronze shield plate that takes the owner's
## color once captured (neutral = bronze).
func _ensure_gate_marker() -> void:
	if _gate_root != null:
		return
	_gate_root = Node3D.new()
	_gate_root.name = "GateMarker"
	_gate_root.position = Vector3(0, GATE_MARKER_Y, 0)
	add_child(_gate_root)
	_gate_mat = StandardMaterial3D.new()
	_gate_mat.albedo_color = Color(0.92, 0.68, 0.34)
	_gate_mat.roughness = 0.4
	_gate_mat.metallic = 0.5
	_gate_mat.emission_enabled = true
	_gate_mat.emission = Color(0.7, 0.44, 0.16)
	_gate_mat.emission_energy_multiplier = 0.55
	var plate := BoxMesh.new()
	plate.size = Vector3(0.62, 0.74, 0.14)
	var plate_node := MeshInstance3D.new()
	plate_node.name = "GateShield"
	plate_node.mesh = plate
	plate_node.material_override = _gate_mat
	plate_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gate_root.add_child(plate_node)
	# Small darker center bar reads as a portcullis/gate slit.
	var slit_mat := StandardMaterial3D.new()
	slit_mat.albedo_color = Color(0.2, 0.15, 0.1)
	slit_mat.roughness = 0.9
	var slit := BoxMesh.new()
	slit.size = Vector3(0.18, 0.5, 0.16)
	var slit_node := MeshInstance3D.new()
	slit_node.mesh = slit
	slit_node.material_override = slit_mat
	slit_node.position = Vector3(0, -0.02, 0.01)
	slit_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gate_root.add_child(slit_node)

func _update_gate_marker_color(owner_type: int) -> void:
	if _gate_mat == null:
		return
	if owner_type == TowerData.Owner.NEUTRAL:
		_gate_mat.albedo_color = Color(0.92, 0.68, 0.34)
		_gate_mat.emission = Color(0.7, 0.44, 0.16)
	else:
		var col := color_for_owner(owner_type).lightened(0.15)
		_gate_mat.albedo_color = col
		_gate_mat.emission = col.darkened(0.2)

func _ensure_relic_marker(role: int) -> void:
	if _relic_root != null:
		return
	_relic_root = Node3D.new()
	_relic_root.name = "RelicMarker"
	_relic_root.position = Vector3(0, _relic_base_y, 0)
	add_child(_relic_root)
	var color := Color(1.0, 0.82, 0.32)
	var shape := "coin"
	if role == TowerData.Role.DRUM:
		color = Color(1.0, 0.46, 0.26)
		shape = "drum"
	elif role == TowerData.Role.SIGNAL:
		color = Color(0.4, 0.82, 1.0)
		shape = "signal"
	_relic_mat = StandardMaterial3D.new()
	_relic_mat.albedo_color = color
	_relic_mat.roughness = 0.35
	_relic_mat.metallic = 0.45
	_relic_mat.emission_enabled = true
	_relic_mat.emission = color.darkened(0.15)
	_relic_mat.emission_energy_multiplier = 1.25
	var dark := StandardMaterial3D.new()
	dark.albedo_color = color.darkened(0.5)
	dark.roughness = 0.6
	if shape == "coin":
		var coin := CylinderMesh.new()
		coin.top_radius = 0.44
		coin.bottom_radius = 0.44
		coin.height = 0.12
		coin.radial_segments = 14
		var node := MeshInstance3D.new()
		node.mesh = coin
		node.material_override = _relic_mat
		node.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_relic_root.add_child(node)
		var inner := CylinderMesh.new()
		inner.top_radius = 0.25
		inner.bottom_radius = 0.25
		inner.height = 0.15
		inner.radial_segments = 10
		var inner_node := MeshInstance3D.new()
		inner_node.mesh = inner
		inner_node.material_override = dark
		inner_node.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		inner_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_relic_root.add_child(inner_node)
	elif shape == "drum":
		var body := CylinderMesh.new()
		body.top_radius = 0.42
		body.bottom_radius = 0.42
		body.height = 0.56
		body.radial_segments = 12
		var node2 := MeshInstance3D.new()
		node2.mesh = body
		node2.material_override = _relic_mat
		node2.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		node2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_relic_root.add_child(node2)
		for side in [-0.31, 0.31]:
			var rim := CylinderMesh.new()
			rim.top_radius = 0.47
			rim.bottom_radius = 0.47
			rim.height = 0.09
			rim.radial_segments = 12
			var rim_node := MeshInstance3D.new()
			rim_node.mesh = rim
			rim_node.material_override = _relic_mat
			rim_node.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			rim_node.position = Vector3(0, 0, side)
			rim_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_relic_root.add_child(rim_node)
	else:
		var up := CylinderMesh.new()
		up.top_radius = 0.03
		up.bottom_radius = 0.34
		up.height = 0.52
		up.radial_segments = 6
		var up_node := MeshInstance3D.new()
		up_node.mesh = up
		up_node.material_override = _relic_mat
		up_node.position = Vector3(0, 0.22, 0)
		up_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_relic_root.add_child(up_node)
		var down_node := MeshInstance3D.new()
		down_node.mesh = up
		down_node.material_override = _relic_mat
		down_node.position = Vector3(0, -0.22, 0)
		down_node.rotation = Vector3(PI, 0, 0)
		down_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_relic_root.add_child(down_node)
		var halo := TorusMesh.new()
		halo.inner_radius = 0.5
		halo.outer_radius = 0.58
		halo.rings = 12
		halo.ring_segments = 5
		var halo_node := MeshInstance3D.new()
		halo_node.mesh = halo
		halo_node.material_override = _relic_mat
		halo_node.rotation = Vector3(PI * 0.5, 0, 0)
		halo_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_relic_root.add_child(halo_node)

## Gives a tower visual badges for its bought abilities: left = Arrow Volley,
## right = Reinforce, gold badge on the front = Capacity upgrade. Pass 0 for
## a mode to hide that badge.
func set_ability_levels(volley_level: int, reinforce_level: int, capacity_level: int = 0) -> void:
	var volley: int = clampi(volley_level, 0, 5)
	var reinforce: int = clampi(reinforce_level, 0, 5)
	var capacity: int = clampi(capacity_level, 0, 5)
	if volley <= 0 and reinforce <= 0 and capacity <= 0:
		if _ability_root != null:
			_ability_root.visible = false
		set_process(_skin_spin != null or _crown_active or _gate_root != null or _relic_root != null or _goldmine_root != null or (_ability_root != null and _ability_root.visible))
		return
	_ensure_ability_markers()
	_ability_root.visible = true
	if _volley_marker != null:
		_volley_marker.visible = volley > 0
		if volley > 0:
			_volley_marker.scale = Vector3.ONE * (0.95 + 0.065 * float(volley))
		if _volley_mat != null:
			_volley_mat.emission_energy_multiplier = 1.0 + 0.2 * float(volley)
	if _reinforce_marker != null:
		_reinforce_marker.visible = reinforce > 0
		if reinforce > 0:
			_reinforce_marker.scale = Vector3.ONE * (0.95 + 0.065 * float(reinforce))
		if _reinforce_mat != null:
			_reinforce_mat.emission_energy_multiplier = 1.0 + 0.2 * float(reinforce)
	if _capacity_marker != null:
		_capacity_marker.visible = capacity > 0
		if capacity > 0:
			_capacity_marker.scale = Vector3.ONE * (0.85 + 0.07 * float(capacity))
		if _capacity_mat != null:
			_capacity_mat.emission_energy_multiplier = 0.95 + 0.22 * float(capacity)
	set_process(true)

func _make_ability_mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.38
	mat.metallic = 0.2
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.1
	return mat

func _ensure_ability_markers() -> void:
	if _ability_root != null:
		return
	_ability_root = Node3D.new()
	_ability_root.name = "AbilityMarkers"
	_ability_root.position = Vector3(0.0, ABILITY_MARKER_Y, 0.0)
	add_child(_ability_root)
	# Arrow Volley badge: little glowing arrow on the left shoulder.
	_volley_marker = Node3D.new()
	_volley_marker.name = "VolleyBadge"
	_volley_marker.position = Vector3(-1.22, 0.0, 0.12)
	_ability_root.add_child(_volley_marker)
	_volley_mat = _make_ability_mat(Color(1.0, 0.42, 0.24))
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = 0.07
	shaft_mesh.bottom_radius = 0.07
	shaft_mesh.height = 0.5
	shaft_mesh.radial_segments = 6
	shaft_mesh.rings = 1
	var shaft := MeshInstance3D.new()
	shaft.mesh = shaft_mesh
	shaft.material_override = _volley_mat
	shaft.position = Vector3(0.0, -0.08, 0.0)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_volley_marker.add_child(shaft)
	var head_mesh := CylinderMesh.new()
	head_mesh.top_radius = 0.015
	head_mesh.bottom_radius = 0.17
	head_mesh.height = 0.32
	head_mesh.radial_segments = 8
	head_mesh.rings = 1
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.material_override = _volley_mat
	head.position = Vector3(0.0, 0.38, 0.0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_volley_marker.add_child(head)
	for side in [-1.0, 1.0]:
		var fin_mesh := BoxMesh.new()
		fin_mesh.size = Vector3(0.2, 0.1, 0.06)
		var fin := MeshInstance3D.new()
		fin.mesh = fin_mesh
		fin.material_override = _volley_mat
		fin.position = Vector3(side * 0.11, -0.28, 0.0)
		fin.rotation = Vector3(0.0, 0.0, side * 0.5)
		fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_volley_marker.add_child(fin)
	# Reinforce badge: glowing blue plus cross on the right shoulder.
	_reinforce_marker = Node3D.new()
	_reinforce_marker.name = "ReinforceBadge"
	_reinforce_marker.position = Vector3(1.22, 0.0, 0.12)
	_ability_root.add_child(_reinforce_marker)
	_reinforce_mat = _make_ability_mat(Color(0.32, 0.76, 1.0))
	var h_mesh := BoxMesh.new()
	h_mesh.size = Vector3(0.52, 0.16, 0.16)
	var h_bar := MeshInstance3D.new()
	h_bar.mesh = h_mesh
	h_bar.material_override = _reinforce_mat
	h_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_reinforce_marker.add_child(h_bar)
	var v_mesh := BoxMesh.new()
	v_mesh.size = Vector3(0.16, 0.52, 0.16)
	var v_bar := MeshInstance3D.new()
	v_bar.mesh = v_mesh
	v_bar.material_override = _reinforce_mat
	v_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_reinforce_marker.add_child(v_bar)
	# Capacity badge: small golden vault safe hanging on the tower front.
	_capacity_marker = Node3D.new()
	_capacity_marker.name = "CapacityBadge"
	_capacity_marker.position = Vector3(0.0, -0.84, 0.48)
	_ability_root.add_child(_capacity_marker)
	_capacity_mat = _make_ability_mat(Color(1.0, 0.8, 0.28))
	var vault_mesh := BoxMesh.new()
	vault_mesh.size = Vector3(0.46, 0.36, 0.24)
	var vault := MeshInstance3D.new()
	vault.mesh = vault_mesh
	vault.material_override = _capacity_mat
	vault.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_capacity_marker.add_child(vault)
	var seam_mat := StandardMaterial3D.new()
	seam_mat.albedo_color = Color(0.22, 0.15, 0.06)
	seam_mat.roughness = 0.7
	var seam_mesh := BoxMesh.new()
	seam_mesh.size = Vector3(0.24, 0.08, 0.27)
	var seam := MeshInstance3D.new()
	seam.mesh = seam_mesh
	seam.material_override = seam_mat
	seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_capacity_marker.add_child(seam)
	_volley_marker.visible = false
	_reinforce_marker.visible = false
	_capacity_marker.visible = false
	_ability_root.visible = false

## Gold Mine emblem: a little stack of glowing gold bars floating over the
## tower so gold-producing keeps are obvious from the map view.
func _ensure_goldmine_marker() -> void:
	if _goldmine_root != null:
		return
	_goldmine_root = Node3D.new()
	_goldmine_root.name = "GoldMineMarker"
	_goldmine_root.position = Vector3(0.0, GOLDMINE_BASE_Y, 0.0)
	add_child(_goldmine_root)
	_goldmine_mat = _make_ability_mat(Color(1.0, 0.78, 0.22))
	_goldmine_mat.emission_energy_multiplier = 1.35
	var bars: Array = [
		[Vector3(-0.27, -0.16, 0.02), 0.52, 0.2, 0.36],
		[Vector3(0.27, -0.16, -0.02), 0.52, 0.2, 0.36],
		[Vector3(0.0, 0.08, 0.0), 0.56, 0.2, 0.38],
	]
	for item in bars:
		var arr: Array = item
		var pos: Vector3 = arr[0]
		var mesh := BoxMesh.new()
		mesh.size = Vector3(float(arr[1]), float(arr[2]), float(arr[3]))
		var bar := MeshInstance3D.new()
		bar.mesh = mesh
		bar.material_override = _goldmine_mat
		bar.position = pos
		bar.rotation = Vector3(0.0, 0.22 if pos.x <= 0.0 else -0.22, 0.0)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_goldmine_root.add_child(bar)

## Only runs while a model with a "Spin" node (gems, light beams) is shown
## or while a floating objective marker is active.
func _process(delta: float) -> void:
	if _skin_spin != null:
		_skin_spin.rotate_y(delta * 0.9)
	if _crown_root != null and _crown_active:
		_crown_root.rotate_y(delta * 0.7)
		_crown_root.position.y = CROWN_BASE_Y + sin(Time.get_ticks_msec() * 0.003) * 0.08
	if _gate_root != null:
		_gate_root.rotate_y(delta * 0.8)
		_gate_root.position.y = GATE_MARKER_Y + sin(Time.get_ticks_msec() * 0.0032 + 1.4) * 0.07
	if _relic_root != null:
		_relic_root.rotate_y(delta * 0.9)
		_relic_root.position.y = _relic_base_y + sin(Time.get_ticks_msec() * 0.004 + 2.1) * 0.12
		if _relic_mat != null:
			_relic_mat.emission_energy_multiplier = 1.2 + 0.45 * sin(Time.get_ticks_msec() * 0.005)
	if _ability_root != null and _ability_root.visible:
		_ability_root.position.y = ABILITY_MARKER_Y + sin(Time.get_ticks_msec() * 0.0042 + 0.7) * 0.07
		if _volley_marker != null and _volley_marker.visible:
			_volley_marker.rotation.y += delta * 1.15
		if _reinforce_marker != null and _reinforce_marker.visible:
			_reinforce_marker.rotation.y -= delta * 0.95
		if _capacity_marker != null and _capacity_marker.visible:
			_capacity_marker.rotation.y += delta * 0.75
	if _goldmine_root != null:
		_goldmine_root.rotate_y(delta * 0.65)
		_goldmine_root.position.y = GOLDMINE_BASE_Y + sin(Time.get_ticks_msec() * 0.0036 + 2.4) * 0.1
		if _goldmine_mat != null:
			_goldmine_mat.emission_energy_multiplier = 1.3 + 0.35 * sin(Time.get_ticks_msec() * 0.005 + 1.0)

func color_for_owner(owner_type: int) -> Color:
	return TeamColors.for_owner(owner_type)
