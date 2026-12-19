extends Node
## Spawns and moves the individual soldier units for every dispatch order.
## Soldiers leave the source tower one by one (spawn_interval), walk to the
## destination with smooth movement, and report arrival back to
## TowerManager, which owns all combat resolution. Nodes are pooled and
## reused so long fights do not churn scene nodes.
##
## Rendering: all moving soldiers are batched into one MultiMeshInstance3D
## per owner (player / enemy / enemy2), so a battle with dozens of units
## costs at most three draw calls instead of one per soldier. Each owner's
## batch uses a merged, vertex-colored humanoid knight mesh (helmet + crest,
## tunic, round shield, spear) shared by every soldier of that team, so the
## visuals stay rich while keeping the same one-draw-call-per-owner budget.
## The pooled Soldier nodes still own movement/arrival; their scene mesh is
## hidden.

const SoldierScene := preload("res://scenes/soldiers/soldier.tscn")
const TowerData := preload("res://scripts/towers/tower_data.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")

## Emitted after an arriving soldier's combat result has been resolved.
signal arrival_resolved(tower_id: int, owner_type: int, result: int)

const INITIAL_BATCH_CAPACITY := 16
const RENDER_OWNERS: Array[int] = [
	TowerData.Owner.PLAYER,
	TowerData.Owner.ENEMY,
	TowerData.Owner.ENEMY2,
]

@export var soldier_speed := 6.5
@export var spawn_interval := 0.08
@export var lane_spread := 1.1

var _tower_manager: Node
var _queues: Array = []
var _pool: Array = []
var _active: Array = []
var _rng := RandomNumberGenerator.new()
## Online guest: spawn moving soldiers as visuals only from host dispatch
## events; never take soldiers or resolve combat locally.
var _visual_only := false

# MultiMesh batches per owner (created in _ready, hidden until needed).
var _batch_root: Node3D
var _batches: Dictionary = {} # owner -> MultiMeshInstance3D
var _batch_capacities: Dictionary = {} # owner -> int
var _batch_counts: Dictionary = {} # owner -> int (reused each frame)
var _soldier_material: StandardMaterial3D

func _ready() -> void:
	# Run after the Soldier nodes have moved this frame so the visual batches
	# always mirror the latest positions (and newly spawned units appear now).
	process_priority = 10
	_rng.randomize()
	_soldier_material = StandardMaterial3D.new()
	_soldier_material.albedo_color = Color.WHITE
	_soldier_material.vertex_color_use_as_albedo = true
	# Palette colors below are authored in sRGB; convert them for the shader
	# so team tunics/shields stay saturated instead of washing out to pastel.
	_soldier_material.vertex_color_is_srgb = true
	_soldier_material.roughness = 0.72
	_build_render_batches()

# --- Humanoid soldier mesh -------------------------------------------------

## Builds one owner's merged soldier mesh. All parts are baked into a single
## ArrayMesh with per-vertex colors (team colors + skin/steel/leather/wood
## details), so a MultiMesh batch draws a whole squad in one call.
func _build_soldier_mesh(owner_type: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var team: Color = TeamColors.soldier_for_owner(owner_type)
	var team_dark: Color = team.darkened(0.28)
	var team_light: Color = team.lightened(0.22)
	var skin := Color(0.9, 0.69, 0.52)
	var steel := Color(0.73, 0.76, 0.82)
	var steel_dark := Color(0.43, 0.46, 0.53)
	var leather := Color(0.27, 0.18, 0.12)
	var wood := Color(0.45, 0.3, 0.17)
	var gold := Color(0.95, 0.77, 0.32)

	# Legs + boots.
	for sx: float in [-1.0, 1.0]:
		_add_soldier_box(tool, Vector3(0.115, 0.22, 0.13), Vector3(sx * 0.085, 0.11, 0.0), leather)
	# Tunic skirt, belt with gold buckle, chest.
	_add_soldier_box(tool, Vector3(0.34, 0.18, 0.25), Vector3(0.0, 0.30, 0.0), team)
	_add_soldier_box(tool, Vector3(0.36, 0.055, 0.27), Vector3(0.0, 0.405, 0.0), leather)
	_add_soldier_box(tool, Vector3(0.075, 0.075, 0.03), Vector3(0.0, 0.405, 0.145), gold)
	_add_soldier_box(tool, Vector3(0.32, 0.25, 0.23), Vector3(0.0, 0.535, 0.0), team)
	# Arms (sleeves) and hands; left arm carries the shield, right the spear.
	_add_soldier_box(tool, Vector3(0.10, 0.21, 0.12), Vector3(-0.215, 0.545, 0.01), team_dark)
	_add_soldier_box(tool, Vector3(0.10, 0.21, 0.12), Vector3(0.215, 0.545, 0.04), team_dark)
	_add_soldier_sphere(tool, 0.052, 0.104, Vector3(-0.235, 0.42, 0.04), skin, 8, 4)
	_add_soldier_sphere(tool, 0.052, 0.104, Vector3(0.25, 0.45, 0.085), skin, 8, 4)
	# Steel shoulder plates.
	for sx: float in [-1.0, 1.0]:
		_add_soldier_sphere(tool, 0.082, 0.088, Vector3(sx * 0.215, 0.65, 0.0), steel_dark, 8, 4)
	# Head + kettle helmet with brim and team-colored crest/plume.
	_add_soldier_sphere(tool, 0.14, 0.27, Vector3(0.0, 0.755, 0.0), skin, 8, 4)
	_add_soldier_sphere(tool, 0.155, 0.185, Vector3(0.0, 0.835, -0.005), steel, 10, 4)
	_add_soldier_cyl(tool, 0.185, 0.205, 0.042, Vector3(0.0, 0.755, 0.0), steel_dark, 10)
	_add_soldier_box(tool, Vector3(0.065, 0.10, 0.27), Vector3(0.0, 0.92, -0.01), team_light)
	_add_soldier_box(tool, Vector3(0.03, 0.105, 0.03), Vector3(0.0, 0.77, 0.16), steel_dark)

	# Round heraldic shield on the left arm: steel rim, team face, gold cross,
	# steel boss. Cylinders are rotated 90° around X so the face points +Z.
	var shield_rot := Vector3(PI * 0.5, 0.0, 0.0)
	_add_soldier_cyl(tool, 0.218, 0.218, 0.055, Vector3(-0.25, 0.50, 0.165), steel_dark, 12, shield_rot)
	_add_soldier_cyl(tool, 0.188, 0.188, 0.045, Vector3(-0.25, 0.50, 0.182), team, 12, shield_rot)
	_add_soldier_box(tool, Vector3(0.045, 0.22, 0.02), Vector3(-0.25, 0.50, 0.207), gold)
	_add_soldier_box(tool, Vector3(0.22, 0.045, 0.02), Vector3(-0.25, 0.50, 0.207), gold)
	_add_soldier_sphere(tool, 0.055, 0.07, Vector3(-0.25, 0.50, 0.212), steel, 8, 4)

	# Spear held upright in the right hand: wooden shaft, gold collar,
	# steel leaf-shaped head and a small team pennant.
	_add_soldier_cyl(tool, 0.018, 0.022, 1.10, Vector3(0.265, 0.64, 0.085), wood, 6)
	_add_soldier_cyl(tool, 0.035, 0.035, 0.05, Vector3(0.265, 1.18, 0.085), gold, 6)
	_add_soldier_cyl(tool, 0.008, 0.07, 0.2, Vector3(0.265, 1.30, 0.085), steel, 6)
	_add_soldier_box(tool, Vector3(0.14, 0.10, 0.025), Vector3(0.345, 1.20, 0.085), team_light)

	return tool.commit()

func _append_part(tool: SurfaceTool, mesh: Mesh, xf: Transform3D, color: Color) -> void:
	var arrays: Array = mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var basis := xf.basis
	if indices.size() > 0:
		for i in indices.size():
			var vi := indices[i]
			var n: Vector3 = (basis * normals[vi]).normalized() if normals.size() > vi else Vector3.UP
			tool.set_color(color)
			tool.set_normal(n)
			tool.add_vertex(xf * verts[vi])
	else:
		for vi in verts.size():
			var n: Vector3 = (basis * normals[vi]).normalized() if normals.size() > vi else Vector3.UP
			tool.set_color(color)
			tool.set_normal(n)
			tool.add_vertex(xf * verts[vi])

func _add_soldier_box(tool: SurfaceTool, size: Vector3, pos: Vector3, color: Color, rot: Vector3 = Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_append_part(tool, mesh, Transform3D(Basis.from_euler(rot), pos), color)

func _add_soldier_cyl(tool: SurfaceTool, top_r: float, bottom_r: float, height: float, pos: Vector3, color: Color, segments: int = 8, rot: Vector3 = Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	_append_part(tool, mesh, Transform3D(Basis.from_euler(rot), pos), color)

func _add_soldier_sphere(tool: SurfaceTool, radius: float, height: float, pos: Vector3, color: Color, segments: int = 8, rings: int = 4) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = rings
	_append_part(tool, mesh, Transform3D(Basis.IDENTITY, pos), color)

# --- Batched rendering -----------------------------------------------------

func _build_render_batches() -> void:
	_batch_root = Node3D.new()
	_batch_root.name = "SoldierBatches"
	add_child(_batch_root)
	for owner_type in RENDER_OWNERS:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = false
		multimesh.use_custom_data = false
		multimesh.mesh = _build_soldier_mesh(owner_type)
		multimesh.instance_count = INITIAL_BATCH_CAPACITY
		multimesh.visible_instance_count = 0
		var instance := MultiMeshInstance3D.new()
		instance.name = "SoldierBatch%d" % owner_type
		instance.multimesh = multimesh
		instance.material_override = _soldier_material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.visible = false
		_batch_root.add_child(instance)
		_batches[owner_type] = instance
		_batch_capacities[owner_type] = INITIAL_BATCH_CAPACITY
		_batch_counts[owner_type] = 0

func setup(tower_manager: Node) -> void:
	_tower_manager = tower_manager
	_tower_manager.dispatch_requested.connect(_on_dispatch_requested)

func set_visual_only(enabled: bool) -> void:
	_visual_only = enabled

## Called on the online guest from a host relayed "dispatch" event.
func queue_visual_dispatch(source_id: int, target_id: int, owner_type: int, count: int) -> void:
	if count <= 0:
		return
	_queues.append({
		"source_id": source_id,
		"target_id": target_id,
		"owner_type": owner_type,
		"remaining": count,
		"accum": 0.0,
		"visual": true,
	})

func _on_dispatch_requested(source_id: int, target_id: int, owner_type: int, count: int) -> void:
	if count <= 0:
		return
	_queues.append({
		"source_id": source_id,
		"target_id": target_id,
		"owner_type": owner_type,
		"remaining": count,
		"accum": 0.0,
	})

func _process(delta: float) -> void:
	_process_spawn_queues(delta)
	_update_render_batches()

func _process_spawn_queues(delta: float) -> void:
	var i := 0
	while i < _queues.size():
		var queue: Dictionary = _queues[i]
		queue["accum"] = float(queue["accum"]) + delta
		while float(queue["accum"]) >= spawn_interval and int(queue["remaining"]) > 0:
			queue["accum"] = float(queue["accum"]) - spawn_interval
			var source_id: int = int(queue["source_id"])
			var target_id: int = int(queue["target_id"])
			var source_owner: int = int(queue["owner_type"])
			var tower = _tower_manager.get_tower(source_id)
			var target = _tower_manager.get_tower(target_id)
			if tower == null or target == null:
				queue["remaining"] = 0
				break
			var visual: bool = bool(queue.get("visual", false)) or _visual_only
			if visual:
				_spawn_soldier(source_id, target_id, source_owner)
			else:
				# Stop safely if the source was captured mid-dispatch or ran dry.
				if tower.owner_type != source_owner or tower.soldier_count <= 0:
					queue["remaining"] = 0
					break
				var taken_owner: int = _tower_manager.take_soldier(source_id)
				if taken_owner < 0:
					queue["remaining"] = 0
					break
				_spawn_soldier(source_id, target_id, taken_owner)
			queue["remaining"] = int(queue["remaining"]) - 1
		if int(queue["remaining"]) <= 0:
			_queues.remove_at(i)
		else:
			i += 1

func _update_render_batches() -> void:
	for owner_type in RENDER_OWNERS:
		_batch_counts[owner_type] = 0
	for soldier in _active:
		var owner_type: int = _soldier_owner(soldier)
		if _batch_counts.has(owner_type):
			_batch_counts[owner_type] = int(_batch_counts[owner_type]) + 1
	for owner_type in RENDER_OWNERS:
		var count: int = int(_batch_counts[owner_type])
		var instance: MultiMeshInstance3D = _batches[owner_type]
		if count <= 0:
			instance.visible = false
			instance.multimesh.visible_instance_count = 0
			continue
		_ensure_batch_capacity(owner_type, count)
		instance.visible = true
		instance.multimesh.visible_instance_count = count
	var slots: Dictionary = {}
	for owner_type in RENDER_OWNERS:
		slots[owner_type] = 0
	for soldier in _active:
		var owner_type: int = _soldier_owner(soldier)
		if not slots.has(owner_type):
			continue
		var slot: int = int(slots[owner_type])
		var instance: MultiMeshInstance3D = _batches[owner_type]
		var pos: Vector3 = (soldier as Node3D).position
		var facing: float = float(soldier.get("facing"))
		var phase: float = float(soldier.get("walk_phase"))
		var bob: float = absf(sin(phase)) * 0.05
		var waddle: float = sin(phase) * 0.075
		var basis := Basis(Vector3.UP, facing) * Basis(Vector3.RIGHT, 0.055) * Basis(Vector3.BACK, waddle)
		instance.multimesh.set_instance_transform(
			slot,
			Transform3D(basis, pos + Vector3(0.0, 0.015 + bob, 0.0))
		)
		slots[owner_type] = slot + 1

func _soldier_owner(soldier) -> int:
	if soldier == null or not is_instance_valid(soldier):
		return -1
	return int(soldier.get("owner_type"))

func _ensure_batch_capacity(owner_type: int, needed: int) -> void:
	var capacity: int = int(_batch_capacities.get(owner_type, 0))
	if needed <= capacity:
		return
	var new_capacity := maxi(INITIAL_BATCH_CAPACITY, capacity * 2)
	while new_capacity < needed:
		new_capacity *= 2
	_batch_capacities[owner_type] = new_capacity
	(_batches[owner_type] as MultiMeshInstance3D).multimesh.instance_count = new_capacity

func _spawn_soldier(source_id: int, target_id: int, owner_type: int) -> void:
	var source = _tower_manager.get_tower(source_id)
	var target = _tower_manager.get_tower(target_id)
	if source == null or target == null:
		return
	var from_position: Vector3 = source.world_position + _random_offset(0.35, 1.5)
	var to_position: Vector3 = target.world_position + _random_offset(0.25, 1.1)
	from_position.y = 0.0
	to_position.y = 0.0
	var soldier: Node3D = _get_soldier()
	soldier.configure(owner_type, from_position, to_position, target_id, soldier_speed, null, _rng.randf_range(0.0, TAU))
	_active.append(soldier)

func _random_offset(min_radius: float, max_radius: float) -> Vector3:
	var angle := _rng.randf_range(0.0, TAU)
	var radius := _rng.randf_range(min_radius, max_radius)
	return Vector3(cos(angle), 0.0, sin(angle)) * radius

func _get_soldier() -> Node3D:
	if not _pool.is_empty():
		return _pool.pop_back()
	var soldier: Node3D = SoldierScene.instantiate()
	soldier.arrived.connect(_on_soldier_arrived)
	add_child(soldier)
	return soldier

func _on_soldier_arrived(soldier: Node3D) -> void:
	_active.erase(soldier)
	var tower_id: int = soldier.target_tower_id
	var owner_type: int = soldier.owner_type
	if _visual_only:
		soldier.deactivate()
		_pool.append(soldier)
		return
	var result: int = _tower_manager.resolve_soldier_arrival(tower_id, owner_type)
	soldier.deactivate()
	_pool.append(soldier)
	arrival_resolved.emit(tower_id, owner_type, result)

func get_active_soldier_count() -> int:
	return _active.size()

func get_queued_soldier_count() -> int:
	var total := 0
	for queue in _queues:
		total += int(queue["remaining"])
	return total

func get_pool_size() -> int:
	return _pool.size()
