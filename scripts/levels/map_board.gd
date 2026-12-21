extends Node3D
## Builds the playfield for a level from its map size: ground plane, the
## surrounding water, and the four perimeter walls. Meshes and materials are
## created in code, so no level stores its own copy of them.

const LevelLayout := preload("res://scripts/levels/level_layout.gd")
const GROUND_COLOR := Color(0.33, 0.46, 0.28)
const WATER_COLOR := Color(0.2, 0.42, 0.6)
const WALL_COLOR := Color(0.56, 0.52, 0.45)
const WALL_THICKNESS := 0.4
const WALL_HEIGHT := 0.9
const BARRIER_COLOR := Color(0.52, 0.48, 0.43)
const BARRIER_ACCENT := Color(0.62, 0.58, 0.52)
const PILLAR_COLOR := Color(0.58, 0.54, 0.48)
## Ironwall Siege palette: warm dusty ground, dark moat water and stone border.
const IRONWALL_GROUND := Color(0.36, 0.32, 0.25)
const IRONWALL_WATER := Color(0.12, 0.2, 0.27)
const IRONWALL_BORDER := Color(0.4, 0.37, 0.34)
## Barrier colors per wall layer (index layer-1): [body, cap/accent, pillar].
const IRONWALL_LAYER_COLORS := [
	[Color(0.62, 0.53, 0.4), Color(0.76, 0.66, 0.49), Color(0.52, 0.44, 0.33)],
	[Color(0.55, 0.54, 0.52), Color(0.69, 0.68, 0.65), Color(0.45, 0.44, 0.43)],
	[Color(0.42, 0.43, 0.47), Color(0.57, 0.58, 0.63), Color(0.34, 0.35, 0.39)],
	[Color(0.34, 0.35, 0.4), Color(0.48, 0.5, 0.56), Color(0.27, 0.28, 0.33)],
	[Color(0.38, 0.33, 0.29), Color(0.66, 0.5, 0.28), Color(0.29, 0.26, 0.24)],
]

func build(map_size: Vector2, ironwall: bool = false, layout: Resource = null) -> void:
	for child in get_children():
		child.queue_free()
	var shape := LevelLayout.MapShape.RECTANGLE
	if layout != null:
		var shape_value: Variant = layout.get("map_shape")
		if typeof(shape_value) == TYPE_INT:
			shape = int(shape_value)
	var ground_color: Color = IRONWALL_GROUND if ironwall else GROUND_COLOR
	var water_color: Color = IRONWALL_WATER if ironwall else WATER_COLOR
	var border_color: Color = IRONWALL_BORDER if ironwall else WALL_COLOR
	var ground_material := _material(ground_color, 0.97)
	var water_material := _material(water_color, 0.25)
	var wall_material := _material(border_color, 0.92)

	var water := PlaneMesh.new()
	water.size = Vector2(maxf(120.0, map_size.x * 2.8), maxf(80.0, map_size.y * 2.8))
	_add("Water", water, water_material, Vector3(0.0, -0.12, 0.0))

	if shape != LevelLayout.MapShape.RECTANGLE:
		_build_shaped_ground(map_size, shape, ground_material, border_color)
		return

	var ground := PlaneMesh.new()
	ground.size = map_size
	_add("Ground", ground, ground_material, Vector3.ZERO)

	var half := map_size * 0.5
	var wall_ns := BoxMesh.new()
	wall_ns.size = Vector3(map_size.x + WALL_THICKNESS, WALL_HEIGHT, WALL_THICKNESS)
	var wall_ew := BoxMesh.new()
	wall_ew.size = Vector3(WALL_THICKNESS, WALL_HEIGHT, map_size.y + WALL_THICKNESS)
	var wall_y := WALL_HEIGHT * 0.5
	_add("WallNorth", wall_ns, wall_material, Vector3(0.0, wall_y, -half.y))
	_add("WallSouth", wall_ns, wall_material, Vector3(0.0, wall_y, half.y))
	_add("WallEast", wall_ew, wall_material, Vector3(half.x, wall_y, 0.0))
	_add("WallWest", wall_ew, wall_material, Vector3(-half.x, wall_y, 0.0))

## Circular / triangular Ironwall islands: one polygon ground mesh plus a
## raised stone rim following the shoreline, surrounded by the same water.
func _build_shaped_ground(map_size: Vector2, shape: int, ground_material: StandardMaterial3D, border_color: Color) -> void:
	var outer: PackedVector2Array = LevelLayout.shape_polygon(map_size, shape, 0.0)
	var inner: PackedVector2Array = LevelLayout.shape_polygon(map_size, shape, 0.95)
	var ground_mesh := _polygon_surface(outer, 0.0, Vector3.UP)
	ground_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ground_instance := MeshInstance3D.new()
	ground_instance.name = "Ground"
	ground_instance.mesh = ground_mesh
	ground_instance.material_override = ground_material
	ground_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground_instance)
	var rim_material := _material(border_color, 0.92)
	rim_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rim_mesh := _rim_surface(outer, inner, 0.0, 0.26, -0.65)
	var rim_instance := MeshInstance3D.new()
	rim_instance.name = "IslandRim"
	rim_instance.mesh = rim_mesh
	rim_instance.material_override = rim_material
	rim_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rim_instance)

func _polygon_surface(polygon: PackedVector2Array, y: float, normal: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(normal)
	var indices: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
	for i in indices.size():
		var p: Vector2 = polygon[indices[i]]
		st.add_vertex(Vector3(p.x, y, p.y))
	return st.commit()

func _rim_surface(outer: PackedVector2Array, inner: PackedVector2Array, ground_y: float, top_y: float, bottom_y: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var count: int = outer.size()
	for i in count:
		var j: int = (i + 1) % count
		var oa: Vector2 = outer[i]
		var ob: Vector2 = outer[j]
		var ia: Vector2 = inner[i]
		var ib: Vector2 = inner[j]
		# Top cap ring.
		_add_quad(st,
			Vector3(oa.x, top_y, oa.y), Vector3(ob.x, top_y, ob.y),
			Vector3(ib.x, top_y, ib.y), Vector3(ia.x, top_y, ia.y))
		# Outer cliff down into the water.
		_add_quad(st,
			Vector3(oa.x, bottom_y, oa.y), Vector3(ob.x, bottom_y, ob.y),
			Vector3(ob.x, top_y, ob.y), Vector3(oa.x, top_y, oa.y))
		# Inner lip down to the ground.
		_add_quad(st,
			Vector3(ia.x, ground_y, ia.y), Vector3(ib.x, ground_y, ib.y),
			Vector3(ib.x, top_y, ib.y), Vector3(ia.x, top_y, ia.y))
	return st.commit()

func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)

func _add(node_name: String, mesh: Mesh, material: Material, at: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

func build_walls(walls: Array) -> void:
	# Remove previous barrier visuals (keep ground/water/border walls).
	for child in get_children():
		if str(child.name).begins_with("Barrier"):
			child.queue_free()
	if walls.is_empty():
		return
	var ironwall := false
	for wall in walls:
		if wall != null and int(wall.get("layer_index")) > 0:
			ironwall = true
			break
	if ironwall:
		_build_ironwall_walls(walls)
		return
	var wall_mat := _material(BARRIER_COLOR, 0.9)
	var accent_mat := _material(BARRIER_ACCENT, 0.85)
	var pillar_mat := _material(PILLAR_COLOR, 0.88)
	for i in walls.size():
		var wall = walls[i]
		if wall == null:
			continue
		var a := Vector2(wall.start.x, wall.start.y)
		var b := Vector2(wall.end.x, wall.end.y)
		var delta := b - a
		var length := delta.length()
		if length < 0.1:
			continue
		var mid := (a + b) * 0.5
		var angle := atan2(delta.y, delta.x)
		# Main wall body.
		var body := BoxMesh.new()
		body.size = Vector3(length, 1.15, 0.55)
		_add("BarrierBody%d" % i, body, wall_mat, Vector3(mid.x, 0.575, mid.y))
		var body_node := get_node_or_null("BarrierBody%d" % i) as Node3D
		if body_node != null:
			body_node.rotation.y = -angle
		# Top cap for readability.
		var cap := BoxMesh.new()
		cap.size = Vector3(length + 0.1, 0.16, 0.72)
		_add("BarrierCap%d" % i, cap, accent_mat, Vector3(mid.x, 1.2, mid.y))
		var cap_node := get_node_or_null("BarrierCap%d" % i) as Node3D
		if cap_node != null:
			cap_node.rotation.y = -angle
		# End pillars / gate posts.
		for j in 2:
			var p: Vector2 = a if j == 0 else b
			var pillar := BoxMesh.new()
			pillar.size = Vector3(0.95, 1.7, 0.95)
			_add("BarrierPillar%d_%d" % [i, j], pillar, pillar_mat, Vector3(p.x, 0.85, p.y))
			var cap_p := BoxMesh.new()
			cap_p.size = Vector3(1.15, 0.2, 1.15)
			_add("BarrierPillarCap%d_%d" % [i, j], cap_p, accent_mat, Vector3(p.x, 1.75, p.y))

## Ironwall Siege walls: taller layered masonry with crenellated battlements,
## a stone plinth and heavy gate posts. Merlons are batched into one
## MultiMeshInstance3D so the extra detail costs a single draw call.
func _build_ironwall_walls(walls: Array) -> void:
	var wall_height := 1.35
	var wall_thick := 0.64
	var merlon_spacing := 1.38
	var merlon_size := Vector3(0.44, 0.34, 0.8)
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var layer_mats: Dictionary = {}
	for i in walls.size():
		var wall = walls[i]
		if wall == null:
			continue
		var a := Vector2(wall.start.x, wall.start.y)
		var b := Vector2(wall.end.x, wall.end.y)
		var delta := b - a
		var length := delta.length()
		if length < 0.1:
			continue
		var layer: int = maxi(1, int(wall.get("layer_index")))
		var palette: Array = IRONWALL_LAYER_COLORS[(layer - 1) % IRONWALL_LAYER_COLORS.size()]
		var body_color: Color = palette[0]
		var accent_color: Color = palette[1]
		var pillar_color: Color = palette[2]
		var mats: Dictionary = layer_mats.get(layer, {})
		if mats.is_empty():
			mats = {
				"body": _material(body_color, 0.9),
				"accent": _material(accent_color, 0.85),
				"pillar": _material(pillar_color, 0.9),
				"plinth": _material(body_color.darkened(0.22), 0.95),
				"iron": _material(Color(0.16, 0.17, 0.19), 0.55),
			}
			layer_mats[layer] = mats
		var mid := (a + b) * 0.5
		var angle := atan2(delta.y, delta.x)
		# Paved base strip under the curtain wall.
		var plinth := BoxMesh.new()
		plinth.size = Vector3(length + 0.6, 0.16, 1.5)
		_add("BarrierPlinth%d" % i, plinth, mats["plinth"], Vector3(mid.x, 0.08, mid.y))
		var plinth_node := get_node_or_null("BarrierPlinth%d" % i) as Node3D
		if plinth_node != null:
			plinth_node.rotation.y = -angle
		# Main wall body.
		var body := BoxMesh.new()
		body.size = Vector3(length, wall_height, wall_thick)
		_add("BarrierBody%d" % i, body, mats["body"], Vector3(mid.x, wall_height * 0.5, mid.y))
		var body_node := get_node_or_null("BarrierBody%d" % i) as Node3D
		if body_node != null:
			body_node.rotation.y = -angle
		# Walkway cap.
		var cap := BoxMesh.new()
		cap.size = Vector3(length + 0.12, 0.18, wall_thick + 0.26)
		_add("BarrierCap%d" % i, cap, mats["accent"], Vector3(mid.x, wall_height + 0.02, mid.y))
		var cap_node := get_node_or_null("BarrierCap%d" % i) as Node3D
		if cap_node != null:
			cap_node.rotation.y = -angle
		# End pillars / gate posts, taller with metal cap.
		for j in 2:
			var p: Vector2 = a if j == 0 else b
			var pillar := BoxMesh.new()
			pillar.size = Vector3(1.05, 2.05, 1.05)
			_add("BarrierPillar%d_%d" % [i, j], pillar, mats["pillar"], Vector3(p.x, 1.025, p.y))
			var band := BoxMesh.new()
			band.size = Vector3(1.22, 0.18, 1.22)
			_add("BarrierPillarBand%d_%d" % [i, j], band, mats["iron"], Vector3(p.x, 1.55, p.y))
			var cap_p := BoxMesh.new()
			cap_p.size = Vector3(1.28, 0.22, 1.28)
			_add("BarrierPillarCap%d_%d" % [i, j], cap_p, mats["accent"], Vector3(p.x, 2.11, p.y))
		# Collect merlons along the top edge.
		var count: int = maxi(2, int(floor(length / merlon_spacing)))
		var direction := delta / length
		var step := length / float(count)
		for k in count:
			var d: float = step * (float(k) + 0.5)
			var pos: Vector2 = a + direction * d
			var basis := Basis(Vector3.UP, -angle)
			transforms.append(Transform3D(basis, Vector3(pos.x, wall_height + 0.28, pos.y)))
			colors.append(accent_color.lightened(0.05))
	if transforms.is_empty():
		return
	var merlon_mesh := BoxMesh.new()
	merlon_mesh.size = merlon_size
	var merlon_mat := StandardMaterial3D.new()
	merlon_mat.albedo_color = Color.WHITE
	merlon_mat.vertex_color_use_as_albedo = true
	merlon_mat.vertex_color_is_srgb = true
	merlon_mat.roughness = 0.86
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = merlon_mesh
	multimesh.instance_count = transforms.size()
	for k in transforms.size():
		multimesh.set_instance_transform(k, transforms[k])
		multimesh.set_instance_color(k, colors[k])
	var instance := MultiMeshInstance3D.new()
	instance.name = "BarrierMerlons"
	instance.multimesh = multimesh
	instance.material_override = merlon_mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
