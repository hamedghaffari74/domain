extends Node3D
## Builds the playfield for a level from its map size: ground plane, the
## surrounding water, and the four perimeter walls. Meshes and materials are
## created in code, so no level stores its own copy of them.

const GROUND_COLOR := Color(0.33, 0.46, 0.28)
const WATER_COLOR := Color(0.2, 0.42, 0.6)
const WALL_COLOR := Color(0.56, 0.52, 0.45)
const WALL_THICKNESS := 0.4
const WALL_HEIGHT := 0.9
const BARRIER_COLOR := Color(0.52, 0.48, 0.43)
const BARRIER_ACCENT := Color(0.62, 0.58, 0.52)
const PILLAR_COLOR := Color(0.58, 0.54, 0.48)

func build(map_size: Vector2) -> void:
	for child in get_children():
		child.queue_free()
	var ground_material := _material(GROUND_COLOR, 0.97)
	var water_material := _material(WATER_COLOR, 0.25)
	var wall_material := _material(WALL_COLOR, 0.92)

	var water := PlaneMesh.new()
	water.size = Vector2(maxf(120.0, map_size.x * 2.8), maxf(80.0, map_size.y * 2.8))
	_add("Water", water, water_material, Vector3(0.0, -0.12, 0.0))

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
