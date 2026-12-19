extends RefCounted
## Code-built 3D tower models sold in the shop (1000 coins each). They are
## used only for towers the PLAYER owns; enemy / neutral towers always keep
## the classic model from tower.tscn, so ownership stays obvious.
##
## No assets: every model is made of primitive meshes (cached and shared by
## all towers). Materials are per tower and are colored by TowerView:
##   main   team color (or the equipped pattern texture)
##   accent roofs / trims (secondary color for two-tone looks)
##   glow   emissive accent (windows, orbs, crystals)
##   stone / dark / white / lamp  fixed colors
## A child node named "Spin" is rotated slowly by TowerView.
## Models stand on the classic stone plinth (y = 0.28) and stay below the
## soldier count label (y = 4.55).
##
## To add a model: add its id to MODELS, a builder in build(), and a shop
## item of type "tower" in scripts/campaign/cosmetics.gd.

const MODELS := ["keep", "wizard", "pagoda", "crystal", "lighthouse"]
## Top of the classic stone plinth (tower.tscn "Base"), kept for every model.
const PLINTH := 0.28

static var _meshes: Dictionary = {}

static func has_model(id: String) -> bool:
	return MODELS.has(id)

static func make_materials() -> Dictionary:
	var mats: Dictionary = {}
	for key in ["main", "accent", "glow", "stone", "dark", "white", "lamp"]:
		var mat := StandardMaterial3D.new()
		mat.roughness = 0.85
		mats[key] = mat
	(mats["stone"] as StandardMaterial3D).albedo_color = Color(0.56, 0.54, 0.5)
	(mats["dark"] as StandardMaterial3D).albedo_color = Color(0.22, 0.18, 0.15)
	(mats["white"] as StandardMaterial3D).albedo_color = Color(0.95, 0.93, 0.88)
	var glow: StandardMaterial3D = mats["glow"]
	glow.roughness = 0.3
	glow.emission_enabled = true
	glow.emission_energy_multiplier = 1.3
	var lamp: StandardMaterial3D = mats["lamp"]
	lamp.albedo_color = Color(1.0, 0.92, 0.55)
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mats

static func build(id: String, mats: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "ShopModel"
	match id:
		"keep":
			_build_keep(root, mats)
		"wizard":
			_build_wizard(root, mats)
		"pagoda":
			_build_pagoda(root, mats)
		"crystal":
			_build_crystal(root, mats)
		"lighthouse":
			_build_lighthouse(root, mats)
	return root

# --- Models ------------------------------------------------------------------

## Stone Keep: square castle keep, four round corner turrets with cone roofs,
## battlements, a pyramid-roofed inner keep, banners and a glowing window.
static func _build_keep(root: Node3D, m: Dictionary) -> void:
	var y := PLINTH
	_add(root, _box(Vector3(1.6, 2.0, 1.6)), m["main"], Vector3(0, y + 1.0, 0))
	_add(root, _box(Vector3(1.76, 0.14, 1.76)), m["stone"], Vector3(0, y + 2.05, 0))
	var merlon := _box(Vector3(0.3, 0.28, 0.2))
	for o: float in [-0.55, 0.0, 0.55]:
		_add(root, merlon, m["accent"], Vector3(o, y + 2.26, 0.78))
		_add(root, merlon, m["accent"], Vector3(o, y + 2.26, -0.78))
		_add(root, merlon, m["accent"], Vector3(0.78, y + 2.26, o), Vector3(0, PI * 0.5, 0))
		_add(root, merlon, m["accent"], Vector3(-0.78, y + 2.26, o), Vector3(0, PI * 0.5, 0))
	_add(root, _box(Vector3(0.8, 0.7, 0.8)), m["main"], Vector3(0, y + 2.45, 0))
	_add(root, _cyl(0.0, 0.66, 0.75, 4), m["accent"], Vector3(0, y + 3.17, 0), Vector3(0, PI * 0.25, 0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var p := Vector3(sx * 0.78, y, sz * 0.78)
			_add(root, _cyl(0.3, 0.36, 2.7, 12), m["main"], p + Vector3(0, 1.35, 0))
			_add(root, _cyl(0.4, 0.38, 0.12, 12), m["stone"], p + Vector3(0, 2.76, 0))
			_add(root, _cyl(0.0, 0.44, 0.8, 12), m["accent"], p + Vector3(0, 3.22, 0))
			_add(root, _ball(0.07), m["glow"], p + Vector3(0, 3.66, 0))
	_add(root, _box(Vector3(0.44, 0.78, 0.1)), m["dark"], Vector3(0, y + 0.39, 0.81))
	_add(root, _box(Vector3(0.18, 0.32, 0.06)), m["glow"], Vector3(0, y + 1.45, 0.81))
	_add(root, _box(Vector3(0.2, 0.95, 0.04)), m["accent"], Vector3(-0.3, y + 1.3, 0.82))
	_add(root, _box(Vector3(0.2, 0.95, 0.04)), m["accent"], Vector3(0.3, y + 1.3, 0.82))

## Wizard Spire: slim tapered tower, balcony, tall cone roof with a glowing
## orb and three magic gems orbiting it.
static func _build_wizard(root: Node3D, m: Dictionary) -> void:
	var y := PLINTH
	_add(root, _cyl(0.95, 1.08, 0.3, 8), m["stone"], Vector3(0, y + 0.15, 0))
	_add(root, _cyl(0.5, 0.72, 2.2, 16), m["main"], Vector3(0, y + 1.4, 0))
	_add(root, _cyl(0.69, 0.71, 0.1, 16), m["accent"], Vector3(0, y + 0.95, 0))
	_add(root, _cyl(0.59, 0.61, 0.1, 16), m["accent"], Vector3(0, y + 1.95, 0))
	_add(root, _cyl(0.86, 0.6, 0.18, 16), m["stone"], Vector3(0, y + 2.58, 0))
	_add(root, _cyl(0.42, 0.46, 0.45, 16), m["main"], Vector3(0, y + 2.9, 0))
	_add(root, _cyl(0.0, 0.74, 0.9, 16), m["accent"], Vector3(0, y + 3.53, 0))
	_add(root, _ball(0.12), m["glow"], Vector3(0, y + 4.02, 0))
	_add(root, _box(Vector3(0.16, 0.3, 0.06)), m["glow"], Vector3(0, y + 1.45, 0.63))
	_add(root, _box(Vector3(0.14, 0.26, 0.06)), m["glow"], Vector3(0, y + 2.9, 0.44))
	_add(root, _box(Vector3(0.36, 0.55, 0.08)), m["dark"], Vector3(0, y + 0.58, 0.72))
	var spin := _spin_node(root, y + 2.0)
	for i in 3:
		var a: float = TAU * float(i) / 3.0
		_gem(spin, m["glow"], Vector3(cos(a) * 1.05, 0.15 * float(i % 2), sin(a) * 1.05), 0.14)

## Pagoda: three stacked tiers with wide square roofs, hanging lanterns and a
## glowing spire.
static func _build_pagoda(root: Node3D, m: Dictionary) -> void:
	var y := PLINTH
	var turn := Vector3(0, PI * 0.25, 0)
	_add(root, _box(Vector3(1.45, 0.85, 1.45)), m["main"], Vector3(0, y + 0.425, 0))
	_add(root, _cyl(0.5, 1.2, 0.32, 4), m["accent"], Vector3(0, y + 1.01, 0), turn)
	_add(root, _box(Vector3(1.1, 0.7, 1.1)), m["main"], Vector3(0, y + 1.52, 0))
	_add(root, _cyl(0.4, 0.95, 0.3, 4), m["accent"], Vector3(0, y + 2.02, 0), turn)
	_add(root, _box(Vector3(0.78, 0.58, 0.78)), m["main"], Vector3(0, y + 2.46, 0))
	_add(root, _cyl(0.0, 0.75, 0.7, 4), m["accent"], Vector3(0, y + 3.1, 0), turn)
	_add(root, _cyl(0.02, 0.05, 0.6, 6), m["stone"], Vector3(0, y + 3.6, 0))
	for k in 3:
		_add(root, _ball(0.08 - 0.015 * float(k)), m["glow"], Vector3(0, y + 3.5 + 0.13 * float(k), 0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add(root, _ball(0.09), m["lamp"], Vector3(sx * 0.84, y + 0.72, sz * 0.84))
			_add(root, _ball(0.07), m["lamp"], Vector3(sx * 0.66, y + 1.76, sz * 0.66))
	_add(root, _box(Vector3(0.42, 0.6, 0.08)), m["dark"], Vector3(0, y + 0.3, 0.73))
	_add(root, _box(Vector3(0.5, 0.08, 0.06)), m["glow"], Vector3(0, y + 1.6, 0.56))

## Crystal Citadel: hexagonal stone base, a giant team-colored crystal,
## leaning side shards, small glowing shards and orbiting gems.
static func _build_crystal(root: Node3D, m: Dictionary) -> void:
	var y := PLINTH
	_add(root, _cyl(0.95, 1.1, 0.45, 6), m["stone"], Vector3(0, y + 0.225, 0))
	_add(root, _cyl(1.0, 1.0, 0.08, 6), m["accent"], Vector3(0, y + 0.49, 0))
	_add(root, _cyl(0.55, 0.3, 0.4, 6), m["main"], Vector3(0, y + 0.73, 0))
	_add(root, _cyl(0.0, 0.55, 2.6, 6), m["main"], Vector3(0, y + 2.23, 0))
	for i in 4:
		var a: float = TAU * float(i) / 4.0 + PI * 0.25
		var d := Vector3(cos(a), 0.0, sin(a))
		var shard := _add(root, _cyl(0.0, 0.2, 1.1, 6), m["accent"], d * 0.72 + Vector3(0, y + 1.0, 0))
		shard.basis = Basis(Vector3.UP.cross(d).normalized(), 0.32)
	for i in 6:
		var a: float = TAU * float(i) / 6.0
		var d := Vector3(cos(a), 0.0, sin(a))
		var shard := _add(root, _cyl(0.0, 0.11, 0.5, 6), m["glow"], d * 0.86 + Vector3(0, y + 0.72, 0))
		shard.basis = Basis(Vector3.UP.cross(d).normalized(), 0.45)
	var spin := _spin_node(root, y + 2.5)
	for i in 4:
		var a: float = TAU * float(i) / 4.0
		_gem(spin, m["glow"], Vector3(cos(a) * 1.1, 0.2 * float(i % 2), sin(a) * 1.1), 0.15)

## Lighthouse: striped tapered tower (team color / white), gallery with a
## railing, glowing lamp room and two rotating light beams.
static func _build_lighthouse(root: Node3D, m: Dictionary) -> void:
	var y := PLINTH
	_add(root, _cyl(0.95, 1.05, 0.3, 16), m["stone"], Vector3(0, y + 0.15, 0))
	for i in 4:
		var r0: float = 0.82 - 0.07 * float(i)
		_add(root, _cyl(r0 - 0.07, r0, 0.6, 16), m["main"] if i % 2 == 0 else m["white"], Vector3(0, y + 0.6 + 0.6 * float(i), 0))
	_add(root, _cyl(0.8, 0.58, 0.14, 16), m["dark"], Vector3(0, y + 2.77, 0))
	_add(root, _torus(0.7, 0.76), m["dark"], Vector3(0, y + 3.0, 0))
	for i in 6:
		var a: float = TAU * float(i) / 6.0
		_add(root, _cyl(0.025, 0.025, 0.22, 6), m["dark"], Vector3(cos(a) * 0.73, y + 2.9, sin(a) * 0.73))
	_add(root, _cyl(0.36, 0.36, 0.5, 12), m["lamp"], Vector3(0, y + 3.09, 0))
	_add(root, _cyl(0.0, 0.54, 0.55, 16), m["accent"], Vector3(0, y + 3.615, 0))
	_add(root, _ball(0.08), m["accent"], Vector3(0, y + 3.95, 0))
	_add(root, _box(Vector3(0.36, 0.55, 0.08)), m["dark"], Vector3(0, y + 0.58, 0.8))
	_add(root, _box(Vector3(0.14, 0.24, 0.05)), m["dark"], Vector3(0, y + 1.6, 0.7))
	var spin := _spin_node(root, y + 3.09)
	for sx: float in [-1.0, 1.0]:
		var beam := _add(spin, _box(Vector3(1.6, 0.09, 0.09)), m["lamp"], Vector3(sx * 1.15, 0, 0))
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# --- Helpers -----------------------------------------------------------------

static func _spin_node(root: Node3D, y: float) -> Node3D:
	var spin := Node3D.new()
	spin.name = "Spin"
	spin.position = Vector3(0, y, 0)
	root.add_child(spin)
	return spin

## Diamond gem: two 4-sided cones tip to tip.
static func _gem(parent: Node3D, mat: Material, pos: Vector3, size: float) -> void:
	_add(parent, _cyl(0.0, size, size * 1.3, 4), mat, pos + Vector3(0, size * 0.65, 0))
	_add(parent, _cyl(size, 0.0, size * 1.3, 4), mat, pos - Vector3(0, size * 0.65, 0))

static func _add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _cyl(top: float, bottom: float, h: float, seg: int = 16) -> Mesh:
	var key: String = "c%.3f_%.3f_%.3f_%d" % [top, bottom, h, seg]
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = top
		mesh.bottom_radius = bottom
		mesh.height = h
		mesh.radial_segments = seg
		mesh.rings = 1
		_meshes[key] = mesh
	return _meshes[key]

static func _box(size: Vector3) -> Mesh:
	var key: String = "b%.3f_%.3f_%.3f" % [size.x, size.y, size.z]
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		_meshes[key] = mesh
	return _meshes[key]

static func _ball(radius: float) -> Mesh:
	var key: String = "s%.3f" % radius
	if not _meshes.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = 8
		mesh.rings = 4
		_meshes[key] = mesh
	return _meshes[key]

static func _torus(inner: float, outer: float) -> Mesh:
	var key: String = "t%.3f_%.3f" % [inner, outer]
	if not _meshes.has(key):
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = 16
		mesh.ring_segments = 4
		_meshes[key] = mesh
	return _meshes[key]
