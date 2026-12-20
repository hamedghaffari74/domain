extends Node3D
## Hero landmark for an owned Royal Building in an Ironwall Siege city.
## Built from layered primitives with distinct silhouettes, emissive highlights
## and always-running procedural animation (spinning gear/coin/crown, swaying
## ballista and flags, rising workshop smoke, orbiting sparks). Only the five
## owned Royal Buildings are spawned, so a handful of nodes gives the captured
## courtyard a rich animated "Royal City" showcase without filling it with
## generic houses.

const RoyalBuildings := preload("res://scripts/campaign/royal_buildings.gd")

var building_id: String = RoyalBuildings.ID_BARRACKS
var level: int = 1
var footprint_radius: float = 1.6
var target_scale: float = 1.0

var _time := 0.0
var _appear_elapsed := 0.0
var _appear_delay := 0.0
var _appearing := true
var _spinners: Array[Dictionary] = []
var _swayers: Array[Dictionary] = []
var _bobbers: Array[Dictionary] = []
var _pulse_mats: Array[Dictionary] = []
var _orbiters: Array[Dictionary] = []
var _smokes: Array[Dictionary] = []
var _flickers: Array[Dictionary] = []

func _ready() -> void:
	set_process(true)

func setup(id: String, building_level: int, fit_scale: float, delay: float, at: Vector3) -> void:
	building_id = id
	level = maxi(1, building_level)
	target_scale = maxf(0.25, fit_scale)
	_appear_delay = maxf(0.0, delay)
	position = at
	scale = Vector3.ONE * 0.001
	_build_model()
	_apply_level_glow()

func _apply_level_glow() -> void:
	# Higher building levels add a stronger gold aura / extra orbits.
	if level >= 6:
		for entry in _pulse_mats:
			entry["energy"] = float(entry.get("energy", 1.0)) * 1.25

func _process(delta: float) -> void:
	_time += delta
	if _appearing:
		_appear_elapsed += delta
		var t: float = clampf((_appear_elapsed - _appear_delay) / 0.55, 0.0, 1.0)
		var e: float = _ease_out_back(t)
		scale = Vector3.ONE * maxf(0.001, target_scale * maxf(0.001, e))
		if t >= 1.0:
			_appearing = false
			scale = Vector3.ONE * target_scale
	for entry in _spinners:
		var node: Node3D = entry["node"]
		if node != null and is_instance_valid(node):
			node.rotate_object_local(entry["axis"] as Vector3, float(entry["speed"]) * delta)
	for entry in _swayers:
		var node: Node3D = entry["node"]
		if node != null and is_instance_valid(node):
			var base: Vector3 = entry["base"]
			node.rotation = Vector3(
				base.x + sin(_time * float(entry["speed"]) + float(entry["phase"])) * float(entry["amp_x"]),
				base.y + sin(_time * float(entry["speed"]) * 0.83 + float(entry["phase"])) * float(entry["amp_y"]),
				base.z + sin(_time * float(entry["speed"]) * 0.71 + float(entry["phase"]) + 0.8) * float(entry["amp_z"])
			)
	for entry in _bobbers:
		var node: Node3D = entry["node"]
		if node != null and is_instance_valid(node):
			var base_y: float = float(entry["base_y"])
			node.position.y = base_y + sin(_time * float(entry["speed"]) + float(entry["phase"])) * float(entry["amp"])
	for entry in _pulse_mats:
		var mat: StandardMaterial3D = entry["mat"]
		if mat != null:
			var base_energy: float = float(entry["energy"])
			var amp: float = float(entry["amp"])
			mat.emission_energy_multiplier = base_energy + sin(_time * float(entry["speed"]) + float(entry["phase"])) * amp
	for entry in _orbiters:
		var node: Node3D = entry["node"]
		if node != null and is_instance_valid(node):
			var angle: float = _time * float(entry["speed"]) + float(entry["phase"])
			var center: Vector3 = entry["center"]
			var rad: float = float(entry["radius"])
			node.position = center + Vector3(cos(angle) * rad, sin(angle * 2.0 + float(entry["phase"])) * float(entry["bob"]), sin(angle) * rad * 0.65)
			node.rotation.y = -angle
	for entry in _smokes:
		var node: Node3D = entry["node"]
		if node != null and is_instance_valid(node):
			var t: float = fmod(_time * float(entry["speed"]) + float(entry["phase"]), 1.0)
			var base_pos: Vector3 = entry["base"]
			var base_s: float = float(entry["base_scale"])
			node.position = base_pos + Vector3(sin(t * 5.0 + float(entry["phase"])) * float(entry["drift"]), t * float(entry["rise"]), 0.0)
			var s: float = (0.45 + t * 0.95) * base_s
			node.scale = Vector3.ONE * s
			var mesh := node as MeshInstance3D
			if mesh != null:
				mesh.transparency = clampf(t * 1.15 - 0.25, 0.0, 1.0) * 0.72
	for entry in _flickers:
		var node: Node3D = entry["node"]
		if node != null and is_instance_valid(node):
			var s: float = 1.0 + sin(_time * float(entry["speed"]) + float(entry["phase"])) * float(entry["amp"])
			node.scale = Vector3.ONE * s

static func _ease_out_back(t: float) -> float:
	var u: float = t - 1.0
	return 1.0 + 2.4 * u * u * u + 1.4 * u * u

# --- Primitive helpers -----------------------------------------------------

func _mat(color: Color, emission := 0.0, metallic := 0.0, roughness := 0.78) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color.lightened(0.15)
		mat.emission_energy_multiplier = emission
	return mat

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.rotation = rot
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst

func _cyl(parent: Node3D, top_r: float, bottom_r: float, height: float, pos: Vector3, mat: Material, segments := 10, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.rotation = rot
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst

func _cone(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, segments := 10, rot := Vector3.ZERO) -> MeshInstance3D:
	return _cyl(parent, 0.02, radius, height, pos, mat, segments, rot)

func _sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material, height_scale := 1.0) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0 * height_scale
	mesh.radial_segments = 10
	mesh.rings = 5
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst

func _prism(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.rotation = rot
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst

func _ring(parent: Node3D, inner: float, outer: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 14
	mesh.ring_segments = 6
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.rotation = rot
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst

func _register_spin(node: Node3D, axis: Vector3, speed: float) -> void:
	_spinners.append({"node": node, "axis": axis, "speed": speed})

func _register_sway(node: Node3D, amp_x: float, amp_y: float, amp_z: float, speed: float, phase := 0.0) -> void:
	_swayers.append({"node": node, "base": node.rotation, "amp_x": amp_x, "amp_y": amp_y, "amp_z": amp_z, "speed": speed, "phase": phase})

func _register_bob(node: Node3D, amp: float, speed: float, phase := 0.0) -> void:
	_bobbers.append({"node": node, "base_y": node.position.y, "amp": amp, "speed": speed, "phase": phase})

func _register_pulse(mat: StandardMaterial3D, base_energy: float, amp: float, speed: float, phase := 0.0) -> void:
	_pulse_mats.append({"mat": mat, "energy": base_energy, "amp": amp, "speed": speed, "phase": phase})

func _register_orbit(node: Node3D, center: Vector3, radius: float, speed: float, phase: float, bob := 0.12) -> void:
	_orbiters.append({"node": node, "center": center, "radius": radius, "speed": speed, "phase": phase, "bob": bob})

func _register_smoke(node: Node3D, base: Vector3, rise: float, drift: float, speed: float, phase: float, base_scale: float) -> void:
	_smokes.append({"node": node, "base": base, "rise": rise, "drift": drift, "speed": speed, "phase": phase, "base_scale": base_scale})

func _register_flicker(node: Node3D, amp: float, speed: float, phase := 0.0) -> void:
	_flickers.append({"node": node, "amp": amp, "speed": speed, "phase": phase})

func _plaza(accent: Material, glow_mat: StandardMaterial3D) -> void:
	var base_mat := _mat(Color(0.34, 0.31, 0.27), 0.0, 0.0, 0.95)
	_cyl(self, 1.72, 1.86, 0.11, Vector3(0, 0.055, 0), base_mat, 16)
	_cyl(self, 1.46, 1.54, 0.07, Vector3(0, 0.14, 0), _mat(Color(0.5, 0.45, 0.36), 0.0, 0.0, 0.9), 16)
	_ring(self, 1.56, 1.72, Vector3(0, 0.105, 0), accent)
	_ring(self, 1.18, 1.26, Vector3(0, 0.185, 0), glow_mat)
	_register_pulse(glow_mat, 1.15, 0.35, 2.1)

func _build_model() -> void:
	match building_id:
		RoyalBuildings.ID_BALLISTA:
			_build_ballista()
		RoyalBuildings.ID_MINT:
			_build_mint()
		RoyalBuildings.ID_WORKSHOP:
			_build_workshop()
		RoyalBuildings.ID_CITADEL:
			_build_citadel()
		_:
			_build_barracks()

# --- Royal Barracks --------------------------------------------------------

func _build_barracks() -> void:
	var accent := Color(0.8, 0.25, 0.18)
	var accent_mat := _mat(accent, 0.15)
	var gold_mat := _mat(Color(1.0, 0.8, 0.3), 0.55, 0.45, 0.38)
	var glow_gold := _mat(Color(1.0, 0.78, 0.34), 1.6)
	_plaza(accent_mat, glow_gold)
	var stone := _mat(Color(0.72, 0.68, 0.6))
	var stone_dark := _mat(Color(0.42, 0.4, 0.37))
	var plaster := _mat(Color(0.95, 0.87, 0.7))
	var timber := _mat(Color(0.34, 0.23, 0.14))
	var roof := _mat(Color(0.72, 0.26, 0.18), 0.08)
	var roof_dark := _mat(Color(0.48, 0.16, 0.12))
	var door := _mat(Color(0.28, 0.17, 0.1))
	var win := _mat(Color(1.0, 0.82, 0.38), 1.9)
	_register_pulse(win, 1.9, 0.5, 2.7)
	# Main drill hall.
	_box(self, Vector3(2.25, 0.14, 1.45), Vector3(0, 0.24, 0), stone)
	_box(self, Vector3(2.05, 0.72, 1.25), Vector3(0, 0.66, 0), plaster)
	# Timber framing.
	for x in [-1.02, -0.34, 0.34, 1.02]:
		_box(self, Vector3(0.09, 0.74, 0.06), Vector3(x, 0.66, 0.635), timber)
	_box(self, Vector3(2.08, 0.09, 0.06), Vector3(0, 0.98, 0.635), timber)
	_box(self, Vector3(2.08, 0.09, 0.06), Vector3(0, 0.36, 0.635), timber)
	# Big red roof + ridge gold.
	_prism(self, Vector3(2.55, 0.74, 1.62), Vector3(0, 1.39, 0), roof)
	_box(self, Vector3(2.6, 0.075, 0.14), Vector3(0, 1.77, 0), roof_dark)
	_box(self, Vector3(0.13, 0.12, 0.14), Vector3(-1.08, 1.76, 0), gold_mat)
	_box(self, Vector3(0.13, 0.12, 0.14), Vector3(1.08, 1.76, 0), gold_mat)
	# Door and warm windows.
	_box(self, Vector3(0.42, 0.52, 0.07), Vector3(0, 0.51, 0.64), door)
	_box(self, Vector3(0.5, 0.07, 0.09), Vector3(0, 0.79, 0.65), stone_dark)
	for x in [-0.66, 0.66]:
		_box(self, Vector3(0.28, 0.26, 0.06), Vector3(x, 0.72, 0.64), win)
		_box(self, Vector3(0.36, 0.05, 0.08), Vector3(x, 0.58, 0.655), stone_dark)
	# Side drill towers with banners.
	for side in [-1.0, 1.0]:
		var tower := Node3D.new()
		tower.position = Vector3(side * 1.28, 0.18, -0.08)
		add_child(tower)
		_cyl(tower, 0.43, 0.52, 1.35, Vector3(0, 0.675, 0), stone, 10)
		_cyl(tower, 0.52, 0.58, 0.15, Vector3(0, 1.37, 0), stone_dark, 10)
		for k in 6:
			var a: float = TAU * float(k) / 6.0
			_box(tower, Vector3(0.2, 0.2, 0.2), Vector3(cos(a) * 0.42, 1.51, sin(a) * 0.42), stone)
		_cone(tower, 0.56, 0.72, Vector3(0, 1.98, 0), roof, 10)
		_sphere(tower, 0.085, Vector3(0, 2.38, 0), gold_mat)
	_register_spin(_make_banner(Vector3(-1.28, 2.0, -0.08), accent, 0.85), Vector3.UP, 0.55)
	_register_spin(_make_banner(Vector3(1.28, 2.0, -0.08), accent, 0.85), Vector3.UP, -0.55)
	# Crossed swords and shield over the door.
	_box(self, Vector3(0.07, 0.62, 0.05), Vector3(-0.09, 1.08, 0.69), _mat(Color(0.84, 0.87, 0.92), 0.15, 0.75, 0.3), Vector3(0, 0, 0.62))
	_box(self, Vector3(0.07, 0.62, 0.05), Vector3(0.09, 1.08, 0.69), _mat(Color(0.84, 0.87, 0.92), 0.15, 0.75, 0.3), Vector3(0, 0, -0.62))
	_cyl(self, 0.22, 0.22, 0.06, Vector3(-0.9, 0.22, 0.72), timber, 10, Vector3(PI * 0.5, 0, 0))
	_box(self, Vector3(0.62, 0.07, 0.09), Vector3(0.82, 0.24, 0.73), timber)
	_box(self, Vector3(0.09, 0.42, 0.09), Vector3(0.82, 0.5, 0.73), stone_dark)
	_box(self, Vector3(0.34, 0.32, 0.1), Vector3(0.82, 0.78, 0.73), _mat(Color(0.76, 0.68, 0.5)))
	_sphere(self, 0.075, Vector3(0.82, 0.78, 0.8), gold_mat)
	# Floating training emblem.
	var emblem := Node3D.new()
	emblem.position = Vector3(0, 2.62, 0)
	add_child(emblem)
	_cyl(emblem, 0.24, 0.24, 0.07, Vector3.ZERO, gold_mat, 10, Vector3(PI * 0.5, 0, 0))
	_box(emblem, Vector3(0.08, 0.3, 0.09), Vector3(0, 0, 0), accent_mat)
	_box(emblem, Vector3(0.24, 0.08, 0.09), Vector3(0, 0.05, 0), accent_mat)
	_register_bob(emblem, 0.11, 2.1)
	_register_spin(emblem, Vector3.UP, 0.85)

func _make_banner(at: Vector3, color: Color, pole_h: float) -> Node3D:
	var pole := Node3D.new()
	pole.position = at
	add_child(pole)
	_cyl(pole, 0.035, 0.045, pole_h, Vector3(0, pole_h * 0.5, 0), _mat(Color(0.24, 0.16, 0.1)), 6)
	var flag_mat := _mat(color, 0.2)
	_box(pole, Vector3(0.48, 0.28, 0.04), Vector3(0.25, pole_h - 0.2, 0), flag_mat)
	_sphere(pole, 0.065, Vector3(0, pole_h + 0.04, 0), _mat(Color(1.0, 0.8, 0.3), 0.6, 0.4))
	return pole

# --- Ballista Keep ---------------------------------------------------------

func _build_ballista() -> void:
	var accent := Color(0.24, 0.48, 0.82)
	var accent_mat := _mat(accent, 0.22)
	var gold_mat := _mat(Color(1.0, 0.8, 0.3), 0.55, 0.45, 0.38)
	var glow_blue := _mat(Color(0.36, 0.68, 1.0), 1.8)
	_plaza(accent_mat, glow_blue)
	var stone := _mat(Color(0.62, 0.63, 0.68))
	var stone_light := _mat(Color(0.78, 0.79, 0.83))
	var stone_dark := _mat(Color(0.37, 0.38, 0.43))
	var wood := _mat(Color(0.48, 0.32, 0.18))
	var wood_dark := _mat(Color(0.29, 0.19, 0.11))
	var iron := _mat(Color(0.22, 0.24, 0.28), 0.05, 0.55, 0.38)
	# Round keep.
	_cyl(self, 1.16, 1.34, 0.18, Vector3(0, 0.24, 0), stone_dark, 12)
	_cyl(self, 0.94, 1.12, 1.42, Vector3(0, 1.04, 0), stone, 12)
	_cyl(self, 1.14, 1.0, 0.16, Vector3(0, 1.8, 0), stone_light, 12)
	for i in 10:
		var a: float = TAU * float(i) / 10.0
		_box(self, Vector3(0.26, 0.24, 0.24), Vector3(cos(a) * 0.96, 1.98, sin(a) * 0.96), stone_light, Vector3(0, -a, 0))
	# Windows glowing blue.
	for x in [-0.5, 0.5]:
		_box(self, Vector3(0.16, 0.26, 0.08), Vector3(x, 1.1, 1.02), glow_blue)
	# Door.
	_box(self, Vector3(0.42, 0.56, 0.12), Vector3(0, 0.56, 1.1), wood_dark)
	_cyl(self, 0.21, 0.21, 0.25, Vector3(0, 0.86, 1.1), wood_dark, 8, Vector3(PI * 0.5, 0, 0))
	# Wooden hoarding platform on top.
	_cyl(self, 1.08, 1.08, 0.14, Vector3(0, 2.18, 0), wood, 12)
	_ring(self, 0.86, 1.04, Vector3(0, 2.3, 0), gold_mat)
	# Rotating-ballista turret.
	var turret := Node3D.new()
	turret.position = Vector3(0, 2.3, 0)
	add_child(turret)
	_cyl(turret, 0.34, 0.42, 0.26, Vector3(0, 0.12, 0), wood_dark, 10)
	_cyl(turret, 0.075, 0.09, 0.72, Vector3(0, 0.5, 0), wood, 8)
	# Ballista arms (V shaped), stock and glowing bolt.
	for side in [-1.0, 1.0]:
		_box(turret, Vector3(0.82, 0.09, 0.11), Vector3(side * 0.35, 0.76, 0.2), wood, Vector3(0, side * 0.62, 0))
		_box(turret, Vector3(0.13, 0.13, 0.13), Vector3(side * 0.7, 0.9, 0.36), iron)
	_box(turret, Vector3(0.13, 0.11, 0.95), Vector3(0, 0.75, 0.28), wood_dark)
	_box(turret, Vector3(0.055, 0.055, 1.22), Vector3(0, 0.82, 0.56), _mat(Color(0.9, 0.9, 0.86)), Vector3.ZERO)
	_box(turret, Vector3(0.16, 0.12, 0.28), Vector3(0, 0.82, 1.18), glow_blue)
	_register_sway(turret, 0.0, 0.95, 0.0, 1.15, 0.4)
	# Floating blue crown-crystal above the keep.
	var crystal := Node3D.new()
	crystal.position = Vector3(0, 4.0, 0)
	add_child(crystal)
	_cyl(crystal, 0.02, 0.22, 0.42, Vector3(0, 0, 0), glow_blue, 4)
	_cyl(crystal, 0.22, 0.02, 0.42, Vector3(0, -0.42, 0), glow_blue, 4)
	_ring(crystal, 0.42, 0.5, Vector3(0, -0.2, 0), gold_mat, Vector3(PI * 0.5, 0, 0))
	_register_spin(crystal, Vector3.UP, 1.1)
	_register_bob(crystal, 0.12, 1.7, 1.1)
	# Orbits of blue motes.
	for i in 3:
		var mote := _sphere(self, 0.08, Vector3(0, 2.7, 0), glow_blue)
		_register_orbit(mote, Vector3(0, 2.75, 0), 1.45 + 0.14 * float(i), 0.9 + 0.16 * float(i), float(i) * 1.7, 0.24)
	# Banners.
	_register_spin(_make_banner(Vector3(-1.32, 0.35, 0.45), accent, 1.0), Vector3.UP, 0.45)
	_register_spin(_make_banner(Vector3(1.32, 0.35, 0.45), accent, 1.0), Vector3.UP, -0.45)
	# Small shield plaque.
	_cyl(self, 0.2, 0.2, 0.07, Vector3(0, 1.35, 1.08), gold_mat, 10, Vector3(PI * 0.5, 0, 0))
	_box(self, Vector3(0.055, 0.26, 0.09), Vector3(0, 1.35, 1.1), accent_mat)

# --- Royal Mint ------------------------------------------------------------

func _build_mint() -> void:
	var accent := Color(0.86, 0.62, 0.16)
	var gold_mat := _mat(Color(1.0, 0.8, 0.28), 0.5, 0.55, 0.34)
	var glow_gold := _mat(Color(1.0, 0.78, 0.24), 1.9)
	_plaza(_mat(accent, 0.25), glow_gold)
	var stone := _mat(Color(0.76, 0.72, 0.64))
	var marble := _mat(Color(0.96, 0.9, 0.78))
	var purple_roof := _mat(Color(0.48, 0.3, 0.68), 0.12)
	var wood_dark := _mat(Color(0.3, 0.2, 0.12))
	var win := _mat(Color(1.0, 0.84, 0.36), 1.8)
	_register_pulse(win, 1.8, 0.45, 2.3)
	# Big classical base + hall.
	_box(self, Vector3(2.75, 0.16, 1.85), Vector3(0, 0.25, 0), stone)
	_box(self, Vector3(2.25, 0.18, 1.55), Vector3(0, 0.42, 0), marble)
	_box(self, Vector3(2.05, 0.82, 1.35), Vector3(0, 0.9, 0), marble)
	# Gold columns across the front.
	for x in [-0.86, -0.43, 0.0, 0.43, 0.86]:
		_cyl(self, 0.09, 0.11, 0.88, Vector3(x, 0.93, 0.72), gold_mat, 8)
		_cyl(self, 0.14, 0.14, 0.07, Vector3(x, 1.41, 0.72), gold_mat, 8)
	_box(self, Vector3(2.3, 0.14, 1.5), Vector3(0, 1.45, 0), stone)
	# Purple roof and golden dome.
	_prism(self, Vector3(2.55, 0.7, 1.68), Vector3(0, 1.86, 0), purple_roof)
	_cyl(self, 0.5, 0.62, 0.26, Vector3(0, 1.62, 0), purple_roof, 12)
	_sphere(self, 0.56, Vector3(0, 2.22, 0), gold_mat, 0.85)
	_cyl(self, 0.05, 0.09, 0.34, Vector3(0, 2.88, 0), gold_mat, 6)
	_sphere(self, 0.11, Vector3(0, 3.08, 0), glow_gold)
	# Door and golden windows.
	_box(self, Vector3(0.48, 0.64, 0.09), Vector3(0, 0.82, 0.7), wood_dark)
	_cyl(self, 0.24, 0.24, 0.15, Vector3(0, 1.14, 0.7), wood_dark, 10, Vector3(PI * 0.5, 0, 0))
	for x in [-0.74, 0.74]:
		_box(self, Vector3(0.22, 0.3, 0.07), Vector3(x, 0.92, 0.69), win)
	# Rotating giant coin above the dome (face toward camera).
	var coin := Node3D.new()
	coin.position = Vector3(0, 3.55, 0)
	add_child(coin)
	_cyl(coin, 0.34, 0.34, 0.085, Vector3.ZERO, gold_mat, 16, Vector3(PI * 0.5, 0, 0))
	_ring(coin, 0.24, 0.33, Vector3(0, 0, 0.055), glow_gold, Vector3(PI * 0.5, 0, 0))
	_box(coin, Vector3(0.07, 0.3, 0.12), Vector3(0, 0, 0.02), _mat(Color(0.55, 0.34, 0.08), 0.1, 0.4))
	_register_spin(coin, Vector3.UP, 1.25)
	_register_bob(coin, 0.12, 1.8, 0.6)
	# Orbiting coins as sparkles.
	for i in 4:
		var spark := _cyl(self, 0.085, 0.085, 0.035, Vector3(0, 3.0, 0), glow_gold, 10, Vector3(PI * 0.5, 0, 0))
		_register_orbit(spark, Vector3(0, 3.15, 0), 1.25 + 0.18 * float(i), 1.05 + 0.2 * float(i), float(i) * 1.57, 0.26)
	# Coin stacks outside.
	for side in [-1.0, 1.0]:
		for row in 4:
			_cyl(self, 0.14 - row * 0.012, 0.15, 0.085, Vector3(side * (1.12 + row * 0.02), 0.28 + float(row) * 0.08, 0.58), gold_mat, 10)
	_register_spin(_make_banner(Vector3(-1.38, 0.3, -0.35), accent, 1.0), Vector3.UP, 0.5)
	_register_spin(_make_banner(Vector3(1.38, 0.3, -0.35), accent, 1.0), Vector3.UP, -0.5)

# --- Siege Workshop --------------------------------------------------------

func _build_workshop() -> void:
	var accent := Color(0.88, 0.48, 0.16)
	var iron := _mat(Color(0.24, 0.26, 0.3), 0.05, 0.6, 0.4)
	var gold_mat := _mat(Color(1.0, 0.8, 0.3), 0.5, 0.5, 0.36)
	var glow_orange := _mat(Color(1.0, 0.58, 0.18), 1.9)
	_plaza(_mat(accent, 0.25), glow_orange)
	var stone := _mat(Color(0.64, 0.61, 0.55))
	var timber := _mat(Color(0.5, 0.33, 0.18))
	var timber_dark := _mat(Color(0.31, 0.2, 0.11))
	var plaster := _mat(Color(0.9, 0.8, 0.62))
	var roof := _mat(Color(0.82, 0.42, 0.16), 0.1)
	var roof_dark := _mat(Color(0.5, 0.24, 0.1))
	# Stone/timber hall.
	_box(self, Vector3(2.35, 0.16, 1.55), Vector3(0, 0.25, 0), stone)
	_box(self, Vector3(2.05, 0.68, 1.25), Vector3(0, 0.66, -0.05), plaster)
	for x in [-0.98, -0.35, 0.35, 0.98]:
		_box(self, Vector3(0.1, 0.7, 0.07), Vector3(x, 0.66, 0.59), timber)
	_box(self, Vector3(2.08, 0.09, 0.07), Vector3(0, 0.96, 0.59), timber)
	_box(self, Vector3(2.08, 0.09, 0.07), Vector3(0, 0.38, 0.59), timber)
	_prism(self, Vector3(2.55, 0.72, 1.64), Vector3(0, 1.38, -0.05), roof)
	_box(self, Vector3(2.6, 0.08, 0.13), Vector3(0, 1.76, -0.05), roof_dark)
	# Glowing furnace door and window.
	_box(self, Vector3(0.5, 0.5, 0.08), Vector3(-0.56, 0.6, 0.61), _mat(Color(0.22, 0.13, 0.08)))
	_box(self, Vector3(0.36, 0.32, 0.07), Vector3(-0.56, 0.57, 0.66), glow_orange)
	_register_pulse(glow_orange, 1.7, 0.55, 3.1)
	_box(self, Vector3(0.3, 0.26, 0.07), Vector3(0.62, 0.73, 0.6), _mat(Color(1.0, 0.78, 0.36), 1.6))
	# Chimney and animated smoke puffs.
	_cyl(self, 0.15, 0.2, 0.95, Vector3(0.72, 2.05, -0.35), stone, 8)
	_cyl(self, 0.23, 0.23, 0.1, Vector3(0.72, 2.55, -0.35), iron, 8)
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.albedo_color = Color(0.82, 0.8, 0.78, 0.8)
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.roughness = 1.0
	for i in 3:
		var puff := _sphere(self, 0.2, Vector3(0.72, 2.62, -0.35), smoke_mat)
		_register_smoke(puff, Vector3(0.72, 2.58, -0.35), 1.05, 0.28, 0.32 + float(i) * 0.02, float(i) / 3.0, 1.0 + 0.12 * float(i))
	# Big rotating iron gear on the front-right.
	var gear := Node3D.new()
	gear.position = Vector3(0.86, 0.78, 0.74)
	add_child(gear)
	_cyl(gear, 0.36, 0.36, 0.13, Vector3.ZERO, iron, 12, Vector3(PI * 0.5, 0, 0))
	for i in 8:
		var a: float = TAU * float(i) / 8.0
		_box(gear, Vector3(0.13, 0.13, 0.14), Vector3(cos(a) * 0.38, sin(a) * 0.38, 0), iron)
	_cyl(gear, 0.13, 0.13, 0.16, Vector3.ZERO, gold_mat, 10, Vector3(PI * 0.5, 0, 0))
	_register_spin(gear, Vector3.BACK, 1.5)
	# Second smaller gear linked visually.
	var gear2 := Node3D.new()
	gear2.position = Vector3(0.38, 0.42, 0.78)
	add_child(gear2)
	_cyl(gear2, 0.2, 0.2, 0.1, Vector3.ZERO, _mat(Color(0.4, 0.42, 0.46), 0.03, 0.5, 0.45), 10, Vector3(PI * 0.5, 0, 0))
	for i in 6:
		var a2: float = TAU * float(i) / 6.0
		_box(gear2, Vector3(0.09, 0.09, 0.11), Vector3(cos(a2) * 0.22, sin(a2) * 0.22, 0), iron)
	_register_spin(gear2, Vector3.BACK, -2.4)
	# Swinging siege crane arm with a glowing bolt.
	var crane := Node3D.new()
	crane.position = Vector3(-0.82, 1.4, 0.45)
	add_child(crane)
	_cyl(crane, 0.07, 0.09, 1.0, Vector3(0, 0.5, 0), timber, 8)
	_box(crane, Vector3(1.0, 0.12, 0.13), Vector3(0.42, 0.98, 0), timber_dark)
	_box(crane, Vector3(0.09, 0.55, 0.09), Vector3(0.82, 0.7, 0), iron)
	_sphere(crane, 0.13, Vector3(0.82, 0.4, 0), glow_orange)
	_register_sway(crane, 0.0, 0.55, 0.0, 1.0, 1.3)
	# Anvil, crates and barrels.
	_box(self, Vector3(0.38, 0.16, 0.24), Vector3(-0.48, 0.26, 0.82), iron)
	_box(self, Vector3(0.24, 0.16, 0.2), Vector3(-0.48, 0.15, 0.82), timber_dark)
	_box(self, Vector3(0.34, 0.3, 0.34), Vector3(0.04, 0.36, 0.86), timber)
	_cyl(self, 0.15, 0.17, 0.36, Vector3(1.35, 0.39, 0.25), timber, 8)
	_ring(self, 0.16, 0.2, Vector3(1.35, 0.48, 0.25), iron)
	# Swinging lantern.
	var lantern := Node3D.new()
	lantern.position = Vector3(-1.28, 1.05, 0.5)
	add_child(lantern)
	_cyl(lantern, 0.03, 0.03, 0.65, Vector3(0, 0.33, 0), timber_dark, 6)
	_sphere(lantern, 0.17, Vector3(0, -0.12, 0), glow_orange)
	_register_sway(lantern, 0.18, 0.0, 0.1, 1.4, 0.3)
	_register_spin(_make_banner(Vector3(1.38, 0.3, -0.35), accent, 1.0), Vector3.UP, -0.5)

# --- Citadel ---------------------------------------------------------------

func _build_citadel() -> void:
	var accent := Color(0.42, 0.32, 0.74)
	var accent_mat := _mat(accent, 0.25)
	var gold_mat := _mat(Color(1.0, 0.8, 0.3), 0.55, 0.5, 0.34)
	var glow_gold := _mat(Color(1.0, 0.8, 0.34), 1.8)
	_plaza(accent_mat, glow_gold)
	var stone := _mat(Color(0.58, 0.57, 0.61))
	var stone_light := _mat(Color(0.76, 0.74, 0.74))
	var stone_dark := _mat(Color(0.34, 0.34, 0.39))
	var slate := _mat(Color(0.26, 0.34, 0.58), 0.1)
	var slate_dark := _mat(Color(0.17, 0.23, 0.42))
	var wood := _mat(Color(0.3, 0.19, 0.11))
	var win := _mat(Color(1.0, 0.8, 0.34), 1.8)
	_register_pulse(win, 1.8, 0.45, 2.2)
	# Curtain wall and battlements.
	_box(self, Vector3(2.95, 0.82, 0.78), Vector3(0, 0.62, 0.18), stone)
	_box(self, Vector3(3.05, 0.14, 0.9), Vector3(0, 1.06, 0.18), stone_light)
	for i in 7:
		var x: float = -1.25 + float(i) * 0.42
		_box(self, Vector3(0.24, 0.22, 0.24), Vector3(x, 1.23, 0.55), stone_light)
	# Gatehouse.
	_box(self, Vector3(0.95, 1.02, 0.95), Vector3(0, 0.72, 0.22), stone_dark)
	_box(self, Vector3(0.5, 0.68, 0.12), Vector3(0, 0.55, 0.72), wood)
	_cyl(self, 0.25, 0.25, 0.2, Vector3(0, 0.94, 0.72), wood, 10, Vector3(PI * 0.5, 0, 0))
	_box(self, Vector3(1.08, 0.14, 1.06), Vector3(0, 1.26, 0.22), stone_light)
	for side in [-1.0, 1.0]:
		_box(self, Vector3(0.22, 0.22, 0.22), Vector3(side * 0.42, 1.44, 0.68), stone_light)
	# Flanking towers.
	for side in [-1.0, 1.0]:
		var tx: float = side * 1.12
		_cyl(self, 0.33, 0.42, 1.35, Vector3(tx, 0.93, 0.1), stone, 10)
		_cyl(self, 0.4, 0.46, 0.13, Vector3(tx, 1.63, 0.1), stone_light, 10)
		for k in 6:
			var a: float = TAU * float(k) / 6.0
			_box(self, Vector3(0.17, 0.17, 0.17), Vector3(tx + cos(a) * 0.34, 1.75, 0.1 + sin(a) * 0.34), stone)
		_cone(self, 0.46, 0.78, Vector3(tx, 2.24, 0.1), slate, 10)
		_sphere(self, 0.08, Vector3(tx, 2.68, 0.1), gold_mat)
		_box(self, Vector3(0.16, 0.28, 0.07), Vector3(tx, 1.18, 0.45), win)
	# Central high keep.
	_box(self, Vector3(0.9, 1.62, 0.86), Vector3(0, 1.06, -0.1), stone)
	_box(self, Vector3(1.02, 0.16, 0.98), Vector3(0, 1.91, -0.1), stone_light)
	for side in [-1.0, 1.0]:
		_box(self, Vector3(0.22, 0.24, 0.22), Vector3(side * 0.34, 2.11, 0.3), stone_light)
	_prism(self, Vector3(1.16, 0.78, 1.06), Vector3(0, 2.46, -0.1), slate)
	_box(self, Vector3(1.18, 0.08, 0.1), Vector3(0, 2.86, -0.1), slate_dark)
	_box(self, Vector3(0.24, 0.34, 0.07), Vector3(0, 1.38, 0.34), win)
	_box(self, Vector3(0.18, 0.24, 0.07), Vector3(0, 0.98, 0.34), win)
	# Blue banners.
	_register_spin(_make_banner(Vector3(-0.75, 2.94, -0.1), accent, 0.9), Vector3.UP, 0.5)
	_register_spin(_make_banner(Vector3(0.75, 2.94, -0.1), accent, 0.9), Vector3.UP, -0.5)
	# Floating golden crown/shield emblem.
	var crown := Node3D.new()
	crown.position = Vector3(0, 3.7, 0)
	add_child(crown)
	_cyl(crown, 0.38, 0.3, 0.17, Vector3(0, 0, 0), gold_mat, 12)
	for i in 5:
		var a: float = TAU * float(i) / 5.0
		_cone(crown, 0.1, 0.3, Vector3(cos(a) * 0.32, 0.2, sin(a) * 0.32), gold_mat, 6)
		_sphere(crown, 0.055, Vector3(cos(a) * 0.32, 0.39, sin(a) * 0.32), glow_gold)
	_ring(crown, 0.46, 0.56, Vector3(0, -0.05, 0), glow_gold, Vector3(PI * 0.5, 0, 0))
	_register_spin(crown, Vector3.UP, 0.85)
	_register_bob(crown, 0.14, 1.6, 0.2)
	# Halo ring and orbiting sparks.
	var halo := _ring(self, 0.85, 0.95, Vector3(0, 3.5, 0), accent_mat, Vector3(PI * 0.5, 0, 0))
	_register_spin(halo, Vector3.UP, -0.45)
	for i in 4:
		var mote := _sphere(self, 0.075, Vector3(0, 3.4, 0), glow_gold)
		_register_orbit(mote, Vector3(0, 3.55, 0), 1.35 + 0.12 * float(i), 0.8 + 0.18 * float(i), float(i) * 1.5, 0.22)
	# Gold shield over gate.
	_cyl(self, 0.2, 0.2, 0.07, Vector3(0, 1.05, 0.72), gold_mat, 10, Vector3(PI * 0.5, 0, 0))
	_box(self, Vector3(0.06, 0.26, 0.09), Vector3(0, 1.05, 0.74), accent_mat)
	# Little stone steps.
	_box(self, Vector3(1.1, 0.1, 0.36), Vector3(0, 0.25, 0.9), stone_dark)
	_box(self, Vector3(1.28, 0.08, 0.5), Vector3(0, 0.19, 0.98), stone)
