extends Node3D
## Deterministic map scenery: pine/broadleaf trees and rocks in the open
## ground between cities. Makes the map read as a stylized medieval world
## instead of an empty plane.
##
## All meshes/materials are built once in _ready() and shared by every
## instance, and placement uses a seeded RNG, so cost stays flat per level
## no matter how many levels the campaign grows to.
##
## Performance: every tree/rock part is batched into a MultiMeshInstance3D
## per (mesh, material), so hundreds of scenery pieces cost a handful of
## draw calls instead of hundreds of separate MeshInstance3D nodes.

const TowerData := preload("res://scripts/towers/tower_data.gd")

const LevelLayout := preload("res://scripts/levels/level_layout.gd")
const LEAF_DARK := Color(0.24, 0.45, 0.22)
const LEAF_LIGHT := Color(0.34, 0.58, 0.28)
const LEAF_AUTUMN := Color(0.62, 0.5, 0.22)
const TRUNK := Color(0.36, 0.26, 0.18)
const ROCK := Color(0.5, 0.51, 0.55)

## Area the scenery may use (half width, half depth) plus seed and amount.
## Set per level from its LevelLayout through configure().
var half_extents := Vector2(21.5, 13.5)
var scenery_seed := 20241207
var max_items := 90
var _map_size := Vector2(44.0, 28.0)
var _map_shape := LevelLayout.MapShape.RECTANGLE

var _tree_mesh: CylinderMesh
var _crown_mesh_a: CylinderMesh
var _crown_mesh_b: SphereMesh
var _rock_mesh: SphereMesh
var _trunk_material: StandardMaterial3D
var _leaf_materials: Array = []
var _rock_material: StandardMaterial3D
var _count := 0
var _batches: Dictionary = {}

func _ready() -> void:
	_tree_mesh = CylinderMesh.new()
	_tree_mesh.top_radius = 0.07
	_tree_mesh.bottom_radius = 0.12
	_tree_mesh.height = 0.5
	_tree_mesh.radial_segments = 5

	_crown_mesh_a = CylinderMesh.new()
	_crown_mesh_a.top_radius = 0.02
	_crown_mesh_a.bottom_radius = 0.36
	_crown_mesh_a.height = 0.85
	_crown_mesh_a.radial_segments = 6

	_crown_mesh_b = SphereMesh.new()
	_crown_mesh_b.radius = 0.24
	_crown_mesh_b.height = 0.42
	_crown_mesh_b.radial_segments = 6
	_crown_mesh_b.rings = 3

	_rock_mesh = SphereMesh.new()
	_rock_mesh.radius = 0.2
	_rock_mesh.height = 0.26
	_rock_mesh.radial_segments = 5
	_rock_mesh.rings = 3

	var leaf_materials := [LEAF_DARK, LEAF_LIGHT, LEAF_AUTUMN]
	for color in leaf_materials:
		_leaf_materials.append(_make_material(color))
	_trunk_material = _make_material(TRUNK)
	_rock_material = _make_material(ROCK)

## Called once from the level controller after the territory exists. Every
## tree/rock is placed deterministically from the map seed and kept out of
## city regions and off the towers.
func configure(p_half_extents: Vector2, p_seed: int, p_max_items: int, p_layout: Resource = null) -> void:
	half_extents = p_half_extents
	scenery_seed = p_seed
	max_items = p_max_items
	_map_size = half_extents * 2.0 + Vector2(1.0, 1.0)
	_map_shape = LevelLayout.MapShape.RECTANGLE
	if p_layout != null:
		var shape_value: Variant = p_layout.get("map_shape")
		if typeof(shape_value) == TYPE_INT:
			_map_shape = int(shape_value)
		var size_value: Variant = p_layout.get("map_size")
		if typeof(size_value) == TYPE_VECTOR2:
			_map_size = size_value

func build(territory, towers: Array = []) -> void:
	for child in get_children():
		child.queue_free()
	_batches.clear()
	_count = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = scenery_seed
	var tower_points: Array = []
	for tower in towers:
		tower_points.append(Vector2(tower.world_position.x, tower.world_position.z))
	var attempts := 0
	var max_attempts := int(float(max_items) * 6.67)
	while _count < max_items and attempts < max_attempts:
		attempts += 1
		var point := Vector2(rng.randf_range(-half_extents.x, half_extents.x), rng.randf_range(-half_extents.y, half_extents.y))
		if _map_shape != LevelLayout.MapShape.RECTANGLE and not LevelLayout.shape_contains_point(_map_size, _map_shape, point, 1.4):
			continue
		if _too_close(point, tower_points, 2.6):
			continue
		if territory.get_region_containing_point(point) != -1:
			continue
		var scale_factor := rng.randf_range(0.8, 1.5)
		if rng.randf() < 0.78:
			_add_tree(point, rng, scale_factor)
		else:
			_add_rock(point, rng, scale_factor)
		_count += 1
	_flush_batches()

func _flush_batches() -> void:
	for key in _batches.keys():
		var entry: Dictionary = _batches[key]
		var xforms: Array = entry["xforms"]
		if xforms.is_empty():
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = false
		multimesh.use_custom_data = false
		multimesh.mesh = entry["mesh"]
		multimesh.instance_count = xforms.size()
		for i in xforms.size():
			multimesh.set_instance_transform(i, xforms[i] as Transform3D)
		var instance := MultiMeshInstance3D.new()
		instance.name = "Scenery_%s" % str(key)
		instance.multimesh = multimesh
		instance.material_override = entry["material"]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)

func _record_part(key: String, mesh: Mesh, material: Material, xform: Transform3D) -> void:
	if not _batches.has(key):
		_batches[key] = {"mesh": mesh, "material": material, "xforms": []}
	(_batches[key] as Dictionary)["xforms"].append(xform)

func _add_tree(point: Vector2, rng: RandomNumberGenerator, scale_factor: float) -> void:
	var rotation_y := rng.randf_range(0.0, TAU)
	var root_basis := Basis(Vector3.UP, rotation_y) * Basis.IDENTITY.scaled(Vector3.ONE * scale_factor)
	var root := Transform3D(root_basis, Vector3(point.x, 0.0, point.y))
	_record_part("trunk", _tree_mesh, _trunk_material, root * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.25, 0.0)))
	var leaf_index := rng.randi_range(0, _leaf_materials.size() - 1)
	_record_part("crown_a_%d" % leaf_index, _crown_mesh_a, _leaf_materials[leaf_index], root * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.85, 0.0)))
	if rng.randf() < 0.5:
		var leaf_b_index := rng.randi_range(0, _leaf_materials.size() - 1)
		var offset := Vector3(rng.randf_range(-0.25, 0.25), 0.45, rng.randf_range(-0.25, 0.25))
		_record_part("crown_b_%d" % leaf_b_index, _crown_mesh_b, _leaf_materials[leaf_b_index], root * Transform3D(Basis.IDENTITY, offset))

func _add_rock(point: Vector2, rng: RandomNumberGenerator, scale_factor: float) -> void:
	var sx := scale_factor * rng.randf_range(0.8, 1.6)
	var sy := scale_factor * rng.randf_range(0.6, 1.2)
	var sz := scale_factor * rng.randf_range(0.8, 1.4)
	var rotation_y := rng.randf_range(0.0, TAU)
	var basis := Basis(Vector3.UP, rotation_y) * Basis.IDENTITY.scaled(Vector3(sx, sy, sz))
	_record_part("rock", _rock_mesh, _rock_material, Transform3D(basis, Vector3(point.x, 0.12 * scale_factor, point.y)))

func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	return material

func _too_close(point: Vector2, points: Array, minimum: float) -> bool:
	for other in points:
		if point.distance_to(other) < minimum:
			return true
	return false

func get_scenery_count() -> int:
	return _count
