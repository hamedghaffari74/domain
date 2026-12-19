extends Node3D
## Closed-loop territory system — outer-perimeter ("hull") edition.
##
## THE RULE (from the design reference):
##   A tower alone owns no land. Two towers only draw a conceptual line.
##   Three or more towers of the SAME owner that are close enough to belong
##   together form a closed outline; the whole land inside that outline is
##   the owner's territory and ONE unified city. Extra same-owner towers can
##   sit INSIDE the outline (they do not have to be corners). If a tower of
##   another owner (neutral or rival) sits inside the outline, the city does
##   not form.
##
## HOW THE OUTLINE IS FOUND (automatic, no pre-drawn triangles):
##   1. Same-owner towers closer than `max_component_distance` are grouped
##      into connected components (a proximity graph, not Delaunay).
##   2. If one component's hull already contains another same-owner
##      component, they are merged into one bigger city.
##   3. Each component's city outline is the convex hull of its towers — the
##      straight outer perimeter through the outermost towers. No internal
##      triangles/lines are drawn; the city is one seamless filled shape.
##   4. A component is rejected if a foreign tower lies inside its hull.
##
## Everything is DERIVED from tower positions + ownership; a capture only
## changes ownership and triggers a rebuild. Area and population are the
## enclosed hull's.

const TowerData := preload("res://scripts/towers/tower_data.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")

signal territory_updated

@export var map_half_width := 22.0
@export var map_half_depth := 14.0
@export var surface_height := 0.02
@export var border_height := 0.035
@export var border_width := 0.08
## Two same-owner towers belong to the same city when they are at most this
## far apart. This keeps distant clusters as separate cities while allowing
## a loop with ~15-16 unit sides to become one.
@export var max_component_distance := 17.0

const EDGE_EPSILON := 0.0001
## Region fill/border/label reveal + exit timing (seconds).
const REGION_ENTER_DURATION := 0.42
const REGION_EXIT_DURATION := 0.3
const REGION_ENTER_SCALE := 0.9

var _towers: Array = []
var _positions: Dictionary = {} # id -> Vector2
var _owners: Dictionary = {}
var _regions: Array = []
var _regions_by_tower: Dictionary = {} # tower_id -> Array[region_id]
var _region_materials: Dictionary = {}
var _region_nodes: Dictionary = {}
# Region key -> animated visual state (active regions + exiting ones fading out).
var _visuals: Dictionary = {}

func _ready() -> void:
	_refresh_visual_processing()

func build(towers: Array) -> void:
	_towers = towers.duplicate()
	_rebuild()

func _rebuild() -> void:
	_positions.clear()
	_owners.clear()
	for tower in _towers:
		_positions[tower.id] = Vector2(tower.world_position.x, tower.world_position.z)
		_owners[tower.id] = tower.owner_type
	_compute_regions()
	_rebuild_visuals()
	territory_updated.emit()

# --- Region computation: proximity components + convex hull ---------------

func _compute_regions() -> void:
	_regions.clear()
	_regions_by_tower.clear()
	var region_id := 0
	for owner_type in [TowerData.Owner.PLAYER, TowerData.Owner.ENEMY, TowerData.Owner.ENEMY2]:
		var ids: Array = []
		for tower in _towers:
			if tower.owner_type == owner_type:
				ids.append(tower.id)
		if ids.size() < 3:
			continue
		var components: Array = _build_components(ids)
		components = _merge_contained_components(components)
		for component in components:
			if component.size() < 3:
				continue
			var points: Array = []
			for tower_id in component:
				points.append(_positions[tower_id])
			var hull: PackedVector2Array = _convex_hull(points)
			if hull.size() < 3:
				continue
			if _has_foreign_tower(hull, component):
				continue
			var area := _polygon_area(hull)
			if area < 1.0:
				continue
			var centroid := Vector2.ZERO
			for point in hull:
				centroid += point
			centroid /= float(hull.size())
			var region := {
				"id": region_id,
				"owner": owner_type,
				"key": _region_key(owner_type, component),
				"tower_ids": component.duplicate(),
				"polygon": hull,
				"centroid": centroid,
				"area": area,
				"population": int(floor(area / 10.0)) * 10,
			}
			_regions.append(region)
			for tower_id in component:
				if not _regions_by_tower.has(tower_id):
					_regions_by_tower[tower_id] = []
				_regions_by_tower[tower_id].append(region_id)
			region_id += 1

## Groups same-owner towers by proximity (union-find over the distance
## threshold). No triangulation is computed or drawn.
func _build_components(ids: Array) -> Array:
	var parent: Dictionary = {}
	for tower_id in ids:
		parent[tower_id] = tower_id
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: int = ids[i]
			var b: int = ids[j]
			if _positions[a].distance_to(_positions[b]) > max_component_distance:
				continue
			var root_a := _find_id(parent, a)
			var root_b := _find_id(parent, b)
			if root_a != root_b:
				parent[root_b] = root_a
	var groups: Dictionary = {}
	for tower_id in ids:
		var root := _find_id(parent, tower_id)
		if not groups.has(root):
			groups[root] = []
		groups[root].append(tower_id)
	var result: Array = []
	for root in groups.keys():
		result.append(groups[root])
	return result

func _find_id(parent: Dictionary, tower_id: int) -> int:
	var current: int = tower_id
	while int(parent[current]) != current:
		parent[current] = parent[parent[current]]
		current = int(parent[current])
	return current

## If the outline of one component already contains towers of another
## same-owner component, they belong to one city; merge them until stable.
func _merge_contained_components(components: Array) -> Array:
	var result: Array = components.duplicate(true)
	var merging := true
	while merging:
		merging = false
		for i in result.size():
			if result[i].size() < 3:
				continue
			var points: Array = []
			for tower_id in result[i]:
				points.append(_positions[tower_id])
			var hull := _convex_hull(points)
			if hull.size() < 3:
				continue
			for j in result.size():
				if i == j:
					continue
				var contains := false
				for tower_id in result[j]:
					if _point_in_convex_polygon(_positions[tower_id], hull):
						contains = true
						break
				if contains:
					result[i].append_array(result[j])
					result.remove_at(j)
					merging = true
					break
			if merging:
				break
	return result

## Any tower that is neither one of this city's towers nor outside the hull
## blocks the city (the user's "nothing in the middle" rule). Towers exactly
## on the outline also block, to stay conservative.
func _has_foreign_tower(hull: PackedVector2Array, component: Array) -> bool:
	for tower in _towers:
		if component.has(tower.id):
			continue
		if _point_in_convex_polygon(_positions[tower.id], hull):
			return true
	return false

func _convex_hull(points: Array) -> PackedVector2Array:
	if points.size() < 3:
		return PackedVector2Array()
	var sorted: Array = points.duplicate()
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		if absf(a.x - b.x) > 0.0001:
			return a.x < b.x
		return a.y < b.y)
	var lower: Array = []
	for point in sorted:
		while lower.size() >= 2 and _cross(lower[lower.size() - 2], lower[lower.size() - 1], point) <= 0.0:
			lower.pop_back()
		lower.append(point)
	var upper: Array = []
	for index in range(sorted.size() - 1, -1, -1):
		var point: Vector2 = sorted[index]
		while upper.size() >= 2 and _cross(upper[upper.size() - 2], upper[upper.size() - 1], point) <= 0.0:
			upper.pop_back()
		upper.append(point)
	lower.pop_back()
	upper.pop_back()
	var hull := PackedVector2Array()
	for point in lower:
		hull.append(point)
	for point in upper:
		hull.append(point)
	return hull

func _cross(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b - a).cross(c - a)

## True for points inside or on the (convex, CCW) polygon.
func _point_in_convex_polygon(point: Vector2, polygon: PackedVector2Array) -> bool:
	var count := polygon.size()
	if count < 3:
		return false
	for i in count:
		var a := polygon[i]
		var b := polygon[(i + 1) % count]
		if _cross(a, b, point) < -EDGE_EPSILON:
			return false
	return true

func _polygon_area(polygon: PackedVector2Array) -> float:
	var count := polygon.size()
	if count < 3:
		return 0.0
	var total := 0.0
	for i in count:
		var p := polygon[i]
		var q := polygon[(i + 1) % count]
		total += p.x * q.y - q.x * p.y
	return absf(total) * 0.5

# --- Visuals ---------------------------------------------------------------

func _region_key(owner_type: int, tower_ids: Array) -> String:
	var ids: Array = tower_ids.duplicate()
	ids.sort()
	return "%d:%s" % [owner_type, str(ids)]

## Rebuilds the territory overlay with smooth transitions: regions whose
## owner+tower set is unchanged are kept as-is, newly formed regions expand
## and fade in, and regions that broke/merged/changed owner fade back out.
func _rebuild_visuals() -> void:
	_region_materials.clear()
	_region_nodes.clear()
	for visual in _visuals.values():
		visual["keep"] = false
	for region in _regions:
		var owner_type: int = int(region["owner"])
		var key := _region_key(owner_type, region["tower_ids"])
		var visual: Dictionary
		if _visuals.has(key):
			visual = _visuals[key]
			var existing_label: Label3D = visual["label"]
			existing_label.text = str(int(region["population"]))
		else:
			visual = _create_region_visual(region, key)
			_visuals[key] = visual
		visual["keep"] = true
		visual["target"] = 1.0
		_region_nodes[region["id"]] = visual["container"]
		_region_materials[region["id"]] = visual["fill_mat"]
	for key in _visuals.keys():
		var visual: Dictionary = _visuals[key]
		if not bool(visual["keep"]):
			visual["target"] = 0.0
	_refresh_visual_processing()

func _create_region_visual(region: Dictionary, key: String) -> Dictionary:
	var owner_type: int = int(region["owner"])
	var polygon: PackedVector2Array = region["polygon"]
	var centroid: Vector2 = region["centroid"]
	var container := Node3D.new()
	container.name = "Region_%d" % int(region["id"])
	container.position = Vector3(centroid.x, 0.0, centroid.y)
	add_child(container)
	# Ground meshes sit in a scalable child so the population label stays
	# undistorted above them; meshes are local to the centroid pivot.
	var content := Node3D.new()
	content.name = "Content"
	container.add_child(content)

	var local_polygon := PackedVector2Array()
	for point in polygon:
		local_polygon.append(point - centroid)

	var color := color_for_owner(owner_type)
	var fill_color := Color(color.r, color.g, color.b, 0.4)
	var fill_material := StandardMaterial3D.new()
	fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fill_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	fill_material.albedo_color = Color(fill_color.r, fill_color.g, fill_color.b, 0.0)

	# One flat fan for the whole city: no internal seams or triangle lines.
	var fill_vertices := PackedVector3Array()
	for i in range(1, local_polygon.size() - 1):
		fill_vertices.append(Vector3(local_polygon[0].x, surface_height, local_polygon[0].y))
		fill_vertices.append(Vector3(local_polygon[i].x, surface_height, local_polygon[i].y))
		fill_vertices.append(Vector3(local_polygon[i + 1].x, surface_height, local_polygon[i + 1].y))
	_add_flat_mesh_to(content, "Fill", fill_vertices, fill_material)

	# Thick team border around the outer perimeter only.
	var border_color := Color(color.r * 1.1, color.g * 1.1, color.b * 1.1, 0.95)
	var border_material := StandardMaterial3D.new()
	border_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	border_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	border_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	border_material.albedo_color = Color(border_color.r, border_color.g, border_color.b, 0.0)
	var border_vertices := PackedVector3Array()
	for i in local_polygon.size():
		_append_quad(border_vertices, local_polygon[i], local_polygon[(i + 1) % local_polygon.size()], border_width, border_height)
	_add_flat_mesh_to(content, "Border", border_vertices, border_material)

	# Small population nameplate in the top-right corner of the city.
	var min_point := Vector2(INF, INF)
	var max_point := Vector2(-INF, -INF)
	for point in polygon:
		min_point.x = min(min_point.x, point.x)
		min_point.y = min(min_point.y, point.y)
		max_point.x = max(max_point.x, point.x)
		max_point.y = max(max_point.y, point.y)
	var label := Label3D.new()
	label.name = "PopulationLabel"
	label.text = str(int(region["population"]))
	label.position = Vector3(max_point.x - 0.9 - centroid.x, 2.6, min_point.y + 0.9 - centroid.y)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.font_size = 112
	label.pixel_size = 0.0075
	label.outline_size = 36
	label.outline_modulate = Color(0.03, 0.03, 0.04, 0.0)
	label.modulate = Color(1.0, 0.96, 0.88, 0.0)
	container.add_child(label)

	var visual := {
		"key": key,
		"container": container,
		"content": content,
		"fill_mat": fill_material,
		"border_mat": border_material,
		"fill_color": fill_color,
		"border_color": border_color,
		"label": label,
		"label_color": Color(1.0, 0.96, 0.88, 1.0),
		"label_outline": Color(0.03, 0.03, 0.04, 1.0),
		"progress": 0.0,
		"target": 1.0,
		"keep": true,
	}
	_apply_visual_progress(visual, 0.0)
	return visual

func _apply_visual_progress(visual: Dictionary, progress: float) -> void:
	var p: float = clampf(progress, 0.0, 1.0)
	var eased: float = p * p * (3.0 - 2.0 * p)
	var scale_xz: float = lerpf(REGION_ENTER_SCALE, 1.0, eased)
	var content: Node3D = visual["content"]
	content.scale = Vector3(scale_xz, 1.0, scale_xz)
	var fill_color: Color = visual["fill_color"]
	(visual["fill_mat"] as StandardMaterial3D).albedo_color = Color(fill_color.r, fill_color.g, fill_color.b, fill_color.a * eased)
	var border_color: Color = visual["border_color"]
	(visual["border_mat"] as StandardMaterial3D).albedo_color = Color(border_color.r, border_color.g, border_color.b, border_color.a * eased)
	var label: Label3D = visual["label"]
	var label_color: Color = visual["label_color"]
	label.modulate = Color(label_color.r, label_color.g, label_color.b, label_color.a * eased)
	var outline_color: Color = visual["label_outline"]
	label.outline_modulate = Color(outline_color.r, outline_color.g, outline_color.b, outline_color.a * eased)

func _refresh_visual_processing() -> void:
	var animating := false
	for visual in _visuals.values():
		if absf(float(visual["progress"]) - float(visual["target"])) > 0.0001:
			animating = true
			break
	set_process(animating)

func _process(delta: float) -> void:
	var any := false
	for key in _visuals.keys():
		var visual: Dictionary = _visuals[key]
		var progress: float = float(visual["progress"])
		var target: float = float(visual["target"])
		if absf(progress - target) <= 0.0001:
			continue
		var duration: float = REGION_ENTER_DURATION if target > progress else REGION_EXIT_DURATION
		var step: float = delta / maxf(duration, 0.001)
		if progress < target:
			progress = minf(target, progress + step)
		else:
			progress = maxf(target, progress - step)
		visual["progress"] = progress
		_apply_visual_progress(visual, progress)
		if target <= 0.0 and progress <= 0.0:
			var container: Node3D = visual["container"]
			container.queue_free()
			_visuals.erase(key)
		elif absf(progress - target) > 0.0001:
			any = true
	if not any:
		set_process(false)

func _append_quad(vertices: PackedVector3Array, p: Vector2, q: Vector2, width: float, height: float) -> void:
	var direction := q - p
	if direction.length() < 0.0001:
		return
	direction = direction.normalized()
	var perpendicular := Vector2(-direction.y, direction.x) * (width * 0.5)
	var a := p + perpendicular
	var b := p - perpendicular
	var c := q + perpendicular
	var d := q - perpendicular
	vertices.append(Vector3(a.x, height, a.y))
	vertices.append(Vector3(c.x, height, c.y))
	vertices.append(Vector3(b.x, height, b.y))
	vertices.append(Vector3(b.x, height, b.y))
	vertices.append(Vector3(c.x, height, c.y))
	vertices.append(Vector3(d.x, height, d.y))

func _add_flat_mesh_to(parent: Node3D, node_name: String, vertices: PackedVector3Array, material: Material) -> void:
	if vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

## Live update when a tower is captured: ownership changes and cities are
## recomputed (a city may form, grow, merge, or break).
func apply_owner(tower_id: int, owner_type: int) -> void:
	if not _owners.has(tower_id):
		return
	_owners[tower_id] = owner_type
	for tower in _towers:
		if tower.id == tower_id:
			tower.owner_type = owner_type
			break
	_rebuild()

func color_for_owner(owner_type: int) -> Color:
	return TeamColors.territory_for_owner(owner_type)

# --- Queries used by the level controller, HUD, city builder ---------------

func get_regions() -> Array:
	return _regions

func get_regions_for_owner(owner_type: int) -> Array:
	var result: Array = []
	for region in _regions:
		if int(region["owner"]) == owner_type:
			result.append(region)
	return result

func get_region(region_id: int) -> Dictionary:
	if region_id < 0 or region_id >= _regions.size():
		return {}
	return _regions[region_id]

func get_regions_for_tower(tower_id: int) -> Array:
	var result: Array = []
	for region_id in _regions_by_tower.get(tower_id, []):
		result.append(_regions[region_id])
	return result

func get_region_containing_point(point: Vector2) -> int:
	for region in _regions:
		if _point_in_convex_polygon(point, region["polygon"]):
			return int(region["id"])
	return -1

func get_owner_area(owner_type: int) -> float:
	var total := 0.0
	for region in _regions:
		if int(region["owner"]) == owner_type:
			total += float(region["area"])
	return total

func get_total_area() -> float:
	var total := 0.0
	for region in _regions:
		total += float(region["area"])
	return total

func get_owner_population(owner_type: int) -> int:
	var total := 0
	for region in _regions:
		if int(region["owner"]) == owner_type:
			total += int(region["population"])
	return total

func get_total_population() -> int:
	var total := 0
	for region in _regions:
		total += int(region["population"])
	return total

func get_owner_city_count(owner_type: int) -> int:
	var count := 0
	for region in _regions:
		if int(region["owner"]) == owner_type:
			count += 1
	return count

func get_city_count() -> int:
	return _regions.size()

func get_tower_area(tower_id: int) -> float:
	var total := 0.0
	for region_id in _regions_by_tower.get(tower_id, []):
		total += float(_regions[region_id]["area"])
	return total

func get_tower_position_2d(tower_id: int) -> Vector2:
	return _positions.get(tower_id, Vector2.ZERO)
