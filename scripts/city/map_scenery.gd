extends Node3D
## Deterministic map scenery: pine/broadleaf trees and rocks in the open
## ground between cities. Makes the map read as a stylized medieval world
## instead of an empty plane.
##
## All meshes/materials are built once in _ready() and shared by every
## instance, and placement uses a seeded RNG, so cost stays flat per level
## no matter how many levels the campaign grows to.

const TowerData := preload("res://scripts/towers/tower_data.gd")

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

var _tree_mesh: CylinderMesh
var _crown_mesh_a: CylinderMesh
var _crown_mesh_b: SphereMesh
var _rock_mesh: SphereMesh
var _trunk_material: StandardMaterial3D
var _leaf_materials: Array = []
var _rock_material: StandardMaterial3D
var _count := 0

func _ready() -> void:
	_tree_mesh = CylinderMesh.new()
	_tree_mesh.top_radius = 0.07
	_tree_mesh.bottom_radius = 0.12
	_tree_mesh.height = 0.5
	_tree_mesh.radial_segments = 6

	_crown_mesh_a = CylinderMesh.new()
	_crown_mesh_a.top_radius = 0.02
	_crown_mesh_a.bottom_radius = 0.36
	_crown_mesh_a.height = 0.85
	_crown_mesh_a.radial_segments = 7

	_crown_mesh_b = SphereMesh.new()
	_crown_mesh_b.radius = 0.24
	_crown_mesh_b.height = 0.42
	_crown_mesh_b.radial_segments = 7
	_crown_mesh_b.rings = 4

	_rock_mesh = SphereMesh.new()
	_rock_mesh.radius = 0.2
	_rock_mesh.height = 0.26
	_rock_mesh.radial_segments = 6
	_rock_mesh.rings = 3

	var leaf_materials := [LEAF_DARK, LEAF_LIGHT, LEAF_AUTUMN]
	for color in leaf_materials:
		_leaf_materials.append(_make_material(color))
	_trunk_material = _make_material(TRUNK)
	_rock_material = _make_material(ROCK)

## Called once from the level controller after the territory exists. Every
## tree/rock is placed deterministically from the map seed and kept out of
## city regions and off the towers.
func configure(p_half_extents: Vector2, p_seed: int, p_max_items: int) -> void:
	half_extents = p_half_extents
	scenery_seed = p_seed
	max_items = p_max_items

func build(territory, towers: Array = []) -> void:
	for child in get_children():
		child.queue_free()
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

func _add_tree(point: Vector2, rng: RandomNumberGenerator, scale_factor: float) -> void:
	var root := Node3D.new()
	root.position = Vector3(point.x, 0.0, point.y)
	root.scale = Vector3.ONE * scale_factor
	root.rotation.y = rng.randf_range(0.0, TAU)
	add_child(root)
	var trunk := MeshInstance3D.new()
	trunk.mesh = _tree_mesh
	trunk.material_override = _trunk_material
	trunk.position.y = 0.25
	root.add_child(trunk)
	var crown := MeshInstance3D.new()
	crown.mesh = _crown_mesh_a
	crown.material_override = _leaf_materials[rng.randi_range(0, _leaf_materials.size() - 1)]
	crown.position.y = 0.85
	root.add_child(crown)
	if rng.randf() < 0.5:
		var crown_b := MeshInstance3D.new()
		crown_b.mesh = _crown_mesh_b
		crown_b.material_override = _leaf_materials[rng.randi_range(0, _leaf_materials.size() - 1)]
		crown_b.position = Vector3(rng.randf_range(-0.25, 0.25), 0.45, rng.randf_range(-0.25, 0.25))
		root.add_child(crown_b)

func _add_rock(point: Vector2, rng: RandomNumberGenerator, scale_factor: float) -> void:
	var rock := MeshInstance3D.new()
	rock.mesh = _rock_mesh
	rock.material_override = _rock_material
	rock.position = Vector3(point.x, 0.12 * scale_factor, point.y)
	rock.scale = Vector3(scale_factor * rng.randf_range(0.8, 1.6), scale_factor * rng.randf_range(0.6, 1.2), scale_factor * rng.randf_range(0.8, 1.4))
	rock.rotation.y = rng.randf_range(0.0, TAU)
	add_child(rock)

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
