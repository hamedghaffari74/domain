extends Node3D
## Modular, shared-mesh medieval city builder for the closed-loop territory.
##
## Buildings are only placed INSIDE real enclosed regions (the ground a
## closed loop of same-owner towers surrounds) — a lone tower or an open
## pair of towers gets no city at all, matching the design rule.
##
## Style goal: colorful, stylized low-poly 2.5D medieval — warm plaster
## walls, terracotta/scaled roofs, market awnings, farms, windmills, wells —
## built from shared primitive meshes and per-(type, owner) shared materials,
## so 100-200 future levels reuse exactly the same resources.
##
## Performance: every building part is accumulated as a transform and flushed
## into one MultiMeshInstance3D per (owner, role). A whole map of cities then
## costs a couple of dozen draw calls instead of hundreds of MeshInstance3D
## nodes, which keeps weak mobile GPUs smooth. Everything is still static and
## deterministic (seeded by region id and tower ids); decorative only: no
## collision, no economy.

const TowerData := preload("res://scripts/towers/tower_data.gd")
## Team tint colors come from the shared palette.
const TeamColors := preload("res://scripts/core/team_colors.gd")

## Warm medieval building palette (walls, before team tinting).
const WALL_WOOD := Color(0.78, 0.6, 0.4)
const WALL_PLASTER := Color(0.9, 0.82, 0.66)
const WALL_STONE := Color(0.62, 0.62, 0.66)
const WALL_MARKET := Color(0.95, 0.85, 0.6)
const ROOF_TERRACOTTA := Color(0.62, 0.3, 0.22)
const ROOF_STONE := Color(0.34, 0.36, 0.42)
const ROOF_CANVAS := Color(0.82, 0.28, 0.26)
const WOOD_DARK := Color(0.35, 0.25, 0.18)
const STONE_TRIM := Color(0.5, 0.5, 0.54)
const LEAF_GREEN := Color(0.28, 0.5, 0.24)
const LEAF_GREEN_LIGHT := Color(0.38, 0.62, 0.3)
const GOLD_CROP := Color(0.82, 0.68, 0.25)
const SOIL_BROWN := Color(0.38, 0.28, 0.2)
const WATER_BLUE := Color(0.32, 0.56, 0.72)
const CANVAS_WHITE := Color(0.92, 0.9, 0.84)

const TYPE_WOOD_HOUSE := 0
const TYPE_STONE_HOUSE := 1
const TYPE_TOWN_HALL := 2
const TYPE_MARKET := 3
const TYPE_FARM := 4
const TYPE_WELL := 5
const TYPE_WINDMILL := 6

const BUILDING_SCALE := 1.5
const MIN_BUILDING_DISTANCE := 2.1
const MIN_TOWER_DISTANCE := 2.4
const EDGE_MARGIN := 1.25

# Shared meshes built once in _ready(), reused by every building instance.
var _meshes: Dictionary = {}
# Shared materials: [owner][role] -> StandardMaterial3D.
var _materials: Dictionary = {}
var _region_building_counts: Dictionary = {}
# Key "owner|role" -> { "owner": int, "role": String, "xforms": Array }
var _batches: Dictionary = {}

func _ready() -> void:
	_build_shared_meshes()
	_build_shared_materials()

func _build_shared_meshes() -> void:
	_meshes["wall_wood"] = _box(Vector3(0.95, 0.72, 0.86) * BUILDING_SCALE)
	_meshes["wall_stone"] = _box(Vector3(1.0, 0.66, 0.9) * BUILDING_SCALE)
	_meshes["hall_wall"] = _box(Vector3(1.5, 0.9, 1.2) * BUILDING_SCALE)
	_meshes["tower_wall"] = _box(Vector3(0.55, 1.3, 0.55) * BUILDING_SCALE)
	_meshes["roof_house"] = _prism(Vector3(1.15, 0.6, 1.0) * BUILDING_SCALE, 0.62)
	_meshes["roof_hall"] = _prism(Vector3(1.7, 0.8, 1.4) * BUILDING_SCALE, 0.85)
	_meshes["roof_tower"] = _cone(0.5 * BUILDING_SCALE, 0.9 * BUILDING_SCALE)
	_meshes["market_base"] = _box(Vector3(1.1, 0.18, 0.9) * BUILDING_SCALE)
	_meshes["market_post"] = _box(Vector3(0.09, 1.0, 0.09) * BUILDING_SCALE)
	_meshes["market_awning"] = _prism(Vector3(1.3, 0.28, 1.05) * BUILDING_SCALE, 0.24)
	_meshes["farm_soil"] = _box(Vector3(1.5, 0.08, 1.2) * BUILDING_SCALE)
	_meshes["farm_crop_row"] = _box(Vector3(0.09, 0.1, 1.0) * BUILDING_SCALE)
	_meshes["farm_fence_post"] = _box(Vector3(0.05, 0.3, 0.05) * BUILDING_SCALE)
	_meshes["well_base"] = _cylinder(0.38 * BUILDING_SCALE, 0.32 * BUILDING_SCALE, 0.36 * BUILDING_SCALE, 8)
	_meshes["well_roof"] = _cone(0.5 * BUILDING_SCALE, 0.3 * BUILDING_SCALE)
	_meshes["well_post"] = _box(Vector3(0.06, 0.7, 0.06) * BUILDING_SCALE)
	_meshes["windmill_tower"] = _cylinder(0.35 * BUILDING_SCALE, 0.55 * BUILDING_SCALE, 1.3 * BUILDING_SCALE, 8)
	_meshes["windmill_roof"] = _cone(0.62 * BUILDING_SCALE, 0.55 * BUILDING_SCALE)
	_meshes["windmill_blade"] = _box(Vector3(0.09, 0.85, 0.03) * BUILDING_SCALE)
	_meshes["windmill_hub"] = _cylinder(0.09 * BUILDING_SCALE, 0.09 * BUILDING_SCALE, 0.06 * BUILDING_SCALE, 6)
	_meshes["door"] = _box(Vector3(0.26, 0.42, 0.05) * BUILDING_SCALE)
	_meshes["window"] = _box(Vector3(0.16, 0.16, 0.04) * BUILDING_SCALE)
	_meshes["chimney"] = _box(Vector3(0.16, 0.35, 0.16) * BUILDING_SCALE)
	_meshes["barrel"] = _cylinder(0.13 * BUILDING_SCALE, 0.15 * BUILDING_SCALE, 0.26 * BUILDING_SCALE, 6)
	_meshes["crate"] = _box(Vector3(0.24, 0.22, 0.24) * BUILDING_SCALE)

	# Map-wide scenery (trees / rocks), shared meshes too.
	_meshes["tree_trunk"] = _cylinder(0.07, 0.1, 0.45, 5)
	_meshes["tree_crown_1"] = _cone(0.34, 0.6)
	_meshes["tree_crown_2"] = _cone(0.26, 0.45)
	_meshes["rock"] = _sphere(0.24)

func _build_shared_materials() -> void:
	for owner_type in [TowerData.Owner.PLAYER, TowerData.Owner.ENEMY, TowerData.Owner.ENEMY2, TowerData.Owner.NEUTRAL]:
		var entry: Dictionary = {}
		for role in ["wall_wood", "wall_stone", "hall_wall", "tower_wall", "roof_house", "roof_hall", "roof_tower", "market_awning", "market_base", "market_post", "door", "window", "chimney", "farm_soil", "farm_crop_row", "farm_fence_post", "well_base", "well_roof", "well_post", "windmill_tower", "windmill_roof", "windmill_blade", "windmill_hub", "barrel", "crate"]:
			entry[role] = _make_material(_role_color(role, owner_type))
		_materials[owner_type] = entry
	_materials["scenery"] = {
		"tree_trunk": _make_material(WOOD_DARK),
		"tree_crown_1": _make_material(LEAF_GREEN),
		"tree_crown_2": _make_material(LEAF_GREEN_LIGHT.darkened(0.12)),
		"rock": _make_material(STONE_TRIM.darkened(0.08)),
		"water": _make_material(WATER_BLUE),
	}

func _role_color(role: String, owner_type: int) -> Color:
	match role:
		"wall_wood":
			return _tint(WALL_WOOD, owner_type, 0.08)
		"wall_stone":
			return _tint(WALL_STONE, owner_type, 0.08)
		"hall_wall":
			return _tint(WALL_PLASTER, owner_type, 0.06)
		"tower_wall":
			return _tint(WALL_STONE.darkened(0.05), owner_type, 0.3)
		"roof_house":
			return _tint(ROOF_TERRACOTTA, owner_type, 0.3)
		"roof_hall":
			return _tint(ROOF_TERRACOTTA.darkened(0.1), owner_type, 0.4)
		"roof_tower":
			return _tint(ROOF_STONE, owner_type, 0.45)
		"market_awning":
			return _tint(ROOF_CANVAS, owner_type, 0.25)
		"market_base":
			return _tint(WALL_MARKET, owner_type, 0.08)
		"market_post":
			return WOOD_DARK
		"door":
			return WOOD_DARK
		"window":
			return CANVAS_WHITE
		"chimney":
			return STONE_TRIM.darkened(0.12)
		"farm_soil":
			return SOIL_BROWN
		"farm_crop_row":
			return GOLD_CROP
		"farm_fence_post":
			return WOOD_DARK
		"well_base":
			return STONE_TRIM
		"well_roof":
			return _tint(ROOF_TERRACOTTA, owner_type, 0.3)
		"well_post":
			return WOOD_DARK
		"windmill_tower":
			return _tint(WALL_PLASTER, owner_type, 0.1)
		"windmill_roof":
			return _tint(ROOF_TERRACOTTA, owner_type, 0.35)
		"windmill_blade":
			return WOOD_DARK
		"windmill_hub":
			return WOOD_DARK
		"barrel", "crate":
			return WOOD_DARK.lightened(0.12)
	return Color.WHITE

func _tint(base: Color, owner_type: int, weight: float) -> Color:
	return base.lerp(TeamColors.for_owner(owner_type), weight)

func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh

func _prism(size: Vector3, height: float) -> PrismMesh:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(size.x, height * BUILDING_SCALE, size.z)
	return mesh

func _cone(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.02
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	return mesh

func _cylinder(top: float, bottom: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	return mesh

func _sphere(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	return mesh

func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material

## Rebuilds every city from the current territory regions. Called at level
## start and after every capture (the loop the tower belonged to may have
## formed, merged, or broken, so the city layout genuinely changes).
func build(territory, towers: Array) -> void:
	for child in get_children():
		child.queue_free()
	_region_building_counts.clear()
	_batches.clear()

	var all_points: Array = []
	for tower in towers:
		all_points.append(Vector2(tower.world_position.x, tower.world_position.z))

	for region in territory.get_regions():
		var owner_type: int = region["owner"]
		var region_id: int = region["id"]
		var population: int = region["population"]
		var polygon: PackedVector2Array = region["polygon"]
		if polygon.size() < 3:
			continue

		# Density from population (itself derived from enclosed area): a
		# small enclosure is a hamlet, a big one is a busy town.
		var count := int(clampf(roundf(float(population) / 9.0), 3.0, 30.0))
		var rng := RandomNumberGenerator.new()
		# Seed from the region's own tower ids (sorted) so a city's layout
		# stays identical across rebuilds as long as its loop is unchanged,
		# even when other regions appear or disappear elsewhere on the map.
		var seed_ids: Array = region["tower_ids"].duplicate()
		seed_ids.sort()
		var seed_value := 421
		for tower_id in seed_ids:
			seed_value = seed_value * 31 + int(tower_id) * 7919
		rng.seed = seed_value
		var placed: Array = []
		var attempts := 0
		var town_hall_placed := false
		var windmill_placed := false
		var market_placed := false
		while placed.size() < count and attempts < count * 90:
			attempts += 1
			var point := _random_point_in_polygon(rng, polygon)
			if point == Vector2.INF:
				continue
			if not _inside_with_margin(polygon, point, EDGE_MARGIN):
				continue
			if _too_close_to_any(point, all_points, MIN_TOWER_DISTANCE):
				continue
			var building_type := _choose_type(rng, population, town_hall_placed, windmill_placed, market_placed)
			# Wider structures need more empty ground around them.
			var clearance := _clearance_for_type(building_type)
			if _too_close_to_any(point, placed, clearance):
				continue
			match building_type:
				TYPE_TOWN_HALL:
					town_hall_placed = true
				TYPE_WINDMILL:
					windmill_placed = true
				TYPE_MARKET:
					market_placed = true
			placed.append(point)
			_add_building(point, rng, building_type, owner_type)
		_region_building_counts[region_id] = placed.size()
	_flush_batches()

func _flush_batches() -> void:
	for key in _batches.keys():
		var entry: Dictionary = _batches[key]
		var xforms: Array = entry["xforms"]
		if xforms.is_empty():
			continue
		var owner_type: int = int(entry["owner"])
		var role: String = str(entry["role"])
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = false
		multimesh.use_custom_data = false
		multimesh.mesh = _meshes[role]
		multimesh.instance_count = xforms.size()
		for i in xforms.size():
			multimesh.set_instance_transform(i, xforms[i] as Transform3D)
		var instance := MultiMeshInstance3D.new()
		instance.name = "CityParts_%d_%s" % [owner_type, role]
		instance.multimesh = multimesh
		instance.material_override = (_materials[owner_type] as Dictionary)[role]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)

func _clearance_for_type(building_type: int) -> float:
	match building_type:
		TYPE_TOWN_HALL:
			return 3.4
		TYPE_FARM:
			return 3.2
		TYPE_MARKET:
			return 2.8
		TYPE_WINDMILL:
			return 2.6
		TYPE_WELL:
			return 1.5
		_:
			return MIN_BUILDING_DISTANCE

func _choose_type(rng: RandomNumberGenerator, population: int, town_hall: bool, windmill: bool, market: bool) -> int:
	# Prized buildings first (one each in larger towns), then a natural mix
	# of houses and an occasional farm/well/market.
	if not town_hall and population >= 200 and rng.randf() < 0.5:
		return TYPE_TOWN_HALL
	if not windmill and population >= 150 and rng.randf() < 0.35:
		return TYPE_WINDMILL
	if not market and population >= 100 and rng.randf() < 0.3:
		return TYPE_MARKET
	var roll := rng.randf()
	if roll < 0.12:
		return TYPE_FARM
	if roll < 0.22:
		return TYPE_WELL
	if roll < 0.36:
		return TYPE_STONE_HOUSE
	if roll < 0.48 and population >= 150:
		return TYPE_MARKET
	return TYPE_WOOD_HOUSE

func _add_building(point: Vector2, rng: RandomNumberGenerator, building_type: int, owner_type: int) -> void:
	var rotation_y: float = float(rng.randi_range(0, 3)) * (PI * 0.5)
	var root := Transform3D(Basis(Vector3.UP, rotation_y), Vector3(point.x, 0.0, point.y))
	var scale_variation: float = rng.randf_range(0.9, 1.12)

	match building_type:
		TYPE_WOOD_HOUSE:
			var wall_h := 0.72 * BUILDING_SCALE
			_add_part(root, "wall_wood", Vector3(0, wall_h * 0.5, 0), scale_variation, owner_type)
			_add_part(root, "roof_house", Vector3(0, wall_h + 0.62 * BUILDING_SCALE * 0.5, 0), scale_variation, owner_type)
			_add_door_and_windows(root, owner_type, Vector3(1.0, 0, 0), wall_h, 0.72)
			if rng.randf() < 0.35:
				_add_part(root, "chimney", Vector3(0.3, wall_h + 0.3, -0.2), 1.0, owner_type)
		TYPE_STONE_HOUSE:
			var wall_h := 0.66 * BUILDING_SCALE
			_add_part(root, "wall_stone", Vector3(0, wall_h * 0.5, 0), scale_variation, owner_type)
			_add_part(root, "roof_house", Vector3(0, wall_h + 0.62 * BUILDING_SCALE * 0.5, 0), scale_variation, owner_type)
			_add_door_and_windows(root, owner_type, Vector3(1.0, 0, 0), wall_h, 0.74)
		TYPE_TOWN_HALL:
			var wall_h := 0.9 * BUILDING_SCALE
			_add_part(root, "hall_wall", Vector3(0, wall_h * 0.5, 0), 1.0, owner_type)
			_add_part(root, "roof_hall", Vector3(0, wall_h + 0.85 * BUILDING_SCALE * 0.5, 0), 1.0, owner_type)
			_add_part(root, "tower_wall", Vector3(1.15, 1.3 * BUILDING_SCALE * 0.5, 1.15), 0.85, owner_type)
			_add_part(root, "roof_tower", Vector3(1.15, 1.3 * BUILDING_SCALE * 0.85 + 0.9 * BUILDING_SCALE * 0.5, 1.15), 0.85, owner_type)
			_add_door_and_windows(root, owner_type, Vector3(1.0, 0, 0), wall_h, 1.2)
		TYPE_MARKET:
			var base_h := 0.18 * BUILDING_SCALE
			var post_h := 1.0 * BUILDING_SCALE
			_add_part(root, "market_base", Vector3(0, base_h * 0.5, 0), 1.0, owner_type)
			for corner in [Vector3(-0.48, 0, -0.38), Vector3(0.48, 0, -0.38), Vector3(-0.48, 0, 0.38), Vector3(0.48, 0, 0.38)]:
				_add_part(root, "market_post", Vector3(corner.x * BUILDING_SCALE, post_h * 0.5, corner.z * BUILDING_SCALE), 1.0, owner_type)
			_add_part(root, "market_awning", Vector3(0, post_h + 0.24 * BUILDING_SCALE * 0.5, 0), 1.0, owner_type)
			if rng.randf() < 0.6:
				_add_part(root, "barrel", Vector3(-0.25, 0.13 * BUILDING_SCALE, 0.15), 1.0, owner_type)
		TYPE_FARM:
			_add_part(root, "farm_soil", Vector3(0, 0.076, 0), 1.0, owner_type)
			for row in 4:
				var x := (-0.6 + row * 0.4) * BUILDING_SCALE
				for patch in 3:
					var z := (-0.6 + patch * 0.6) * BUILDING_SCALE
					_add_part(root, "farm_crop_row", Vector3(x, 0.2, z), 1.0, owner_type)
			for corner in [Vector3(-1.4, 0, -1.1), Vector3(1.4, 0, -1.1), Vector3(-1.4, 0, 1.1), Vector3(1.4, 0, 1.1)]:
				_add_part(root, "farm_fence_post", Vector3(corner.x, 0.19, corner.z), 1.0, owner_type)
		TYPE_WELL:
			var base_h := 0.36 * BUILDING_SCALE
			var post_h := 0.7 * BUILDING_SCALE
			_add_part(root, "well_base", Vector3(0, base_h * 0.5, 0), 1.0, owner_type)
			_add_part(root, "well_post", Vector3(0.3 * BUILDING_SCALE, post_h * 0.5, 0), 1.0, owner_type)
			_add_part(root, "well_post", Vector3(-0.3 * BUILDING_SCALE, post_h * 0.5, 0), 1.0, owner_type)
			_add_part(root, "well_roof", Vector3(0, post_h + 0.3 * BUILDING_SCALE * 0.5, 0), 1.0, owner_type)
		TYPE_WINDMILL:
			var tower_h := 1.3 * BUILDING_SCALE
			_add_part(root, "windmill_tower", Vector3(0, tower_h * 0.5, 0), 1.0, owner_type)
			_add_part(root, "windmill_roof", Vector3(0, tower_h + 0.55 * BUILDING_SCALE * 0.5, 0), 1.0, owner_type)
			_add_windmill_blades(root, owner_type, tower_h)

func _add_part(root: Transform3D, role: String, offset: Vector3, scale_factor: float, owner_type: int) -> void:
	_record_part(owner_type, role, root * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_factor), offset))

func _record_part(owner_type: int, role: String, xform: Transform3D) -> void:
	var key := "%d|%s" % [owner_type, role]
	if not _batches.has(key):
		_batches[key] = {"owner": owner_type, "role": role, "xforms": []}
	(_batches[key] as Dictionary)["xforms"].append(xform)

func _add_door_and_windows(root: Transform3D, owner_type: int, forward: Vector3, wall_height: float, wall_offset: float) -> void:
	var offset := forward * wall_offset
	_add_part(root, "door", Vector3(offset.x, 0.42 * BUILDING_SCALE * 0.5, offset.z), 1.0, owner_type)
	var side := Vector3(forward.z, 0, -forward.x) * 0.32
	_add_part(root, "window", Vector3(offset.x + side.x, wall_height * 0.62, offset.z + side.z), 1.0, owner_type)
	_add_part(root, "window", Vector3(offset.x - side.x, wall_height * 0.62, offset.z - side.z), 1.0, owner_type)

func _add_windmill_blades(root: Transform3D, owner_type: int, tower_h: float) -> void:
	var hub_pos := Vector3(0, tower_h * 0.78, 0.42 * BUILDING_SCALE)
	var hub_base := root * Transform3D(Basis.IDENTITY, hub_pos)
	_record_part(owner_type, "windmill_hub", hub_base * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	for i in 4:
		var arm := hub_base * Transform3D(Basis(Vector3.BACK, i * PI * 0.5), Vector3.ZERO)
		_record_part(owner_type, "windmill_blade", arm * Transform3D(Basis.IDENTITY, Vector3(0, 0.42 * BUILDING_SCALE, 0)))

func _random_point_in_polygon(rng: RandomNumberGenerator, polygon: PackedVector2Array) -> Vector2:
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for point in polygon:
		min_x = min(min_x, point.x)
		max_x = max(max_x, point.x)
		min_y = min(min_y, point.y)
		max_y = max(max_y, point.y)
	for _attempt in 32:
		var candidate := Vector2(rng.randf_range(min_x, max_x), rng.randf_range(min_y, max_y))
		if _point_in_polygon(polygon, candidate):
			return candidate
	return Vector2.INF

func _point_in_polygon(polygon: PackedVector2Array, point: Vector2) -> bool:
	var inside := false
	var count := polygon.size()
	var j := count - 1
	for i in count:
		var pi := polygon[i]
		var pj := polygon[j]
		if ((pi.y > point.y) != (pj.y > point.y)) and (point.x < (pj.x - pi.x) * (point.y - pi.y) / (pj.y - pi.y) + pi.x):
			inside = not inside
		j = i
	return inside

func _inside_with_margin(polygon: PackedVector2Array, point: Vector2, margin: float) -> bool:
	var count := polygon.size()
	for i in count:
		var a := polygon[i]
		var b := polygon[(i + 1) % count]
		if _point_segment_distance(point, a, b) < margin:
			return false
	return true

func _point_segment_distance(point: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var length_squared := ab.length_squared()
	if length_squared < 0.000001:
		return point.distance_to(a)
	var t := clampf((point - a).dot(ab) / length_squared, 0.0, 1.0)
	return point.distance_to(a + ab * t)

func _too_close_to_any(point: Vector2, points: Array, minimum: float) -> bool:
	for other in points:
		if point.distance_to(other) < minimum:
			return true
	return false

func get_region_building_count(region_id: int) -> int:
	return int(_region_building_counts.get(region_id, 0))

func get_total_building_count() -> int:
	var total := 0
	for count in _region_building_counts.values():
		total += int(count)
	return total
