extends RefCounted
## Code-built soldier skins for the player's moving troops (shop cosmetics).
## Each skin is baked into ONE vertex-colored ArrayMesh per owner, so the
## whole squad still draws in a single MultiMesh call per team. Enemy and
## neutral troops always use the default Footman.
##
## Model conventions (soldier local space): +Z is forward, +Y up, feet at 0.
## Keep the silhouette readable from the tilted top-down camera: team color on
## the shield/tunic/crest/cape, plus a distinctive weapon or hat.

const TeamColors := preload("res://scripts/core/team_colors.gd")

const SKINS := ["footman", "mace_guard", "ranger", "knight", "mage"]
const DEFAULT_SKIN := "footman"

static func has_skin(id: String) -> bool:
	return SKINS.has(id)

## Builds the merged vertex-colored mesh for `skin_id` and team owner.
static func build_mesh(skin_id: String, owner_type: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := _palette(owner_type)
	match skin_id:
		"mace_guard":
			_build_mace_guard(tool, p)
		"ranger":
			_build_ranger(tool, p)
		"knight":
			_build_knight(tool, p)
		"mage":
			_build_mage(tool, p)
		_:
			_build_footman(tool, p)
	return tool.commit()

static func _palette(owner_type: int) -> Dictionary:
	var team: Color = TeamColors.soldier_for_owner(owner_type)
	return {
		"team": team,
		"team_dark": team.darkened(0.28),
		"team_light": team.lightened(0.22),
		"team_glow": team.lightened(0.48),
		"skin": Color(0.9, 0.69, 0.52),
		"steel": Color(0.73, 0.76, 0.82),
		"steel_dark": Color(0.43, 0.46, 0.53),
		"leather": Color(0.27, 0.18, 0.12),
		"wood": Color(0.45, 0.3, 0.17),
		"gold": Color(0.95, 0.77, 0.32),
		"white": Color(0.94, 0.92, 0.84),
	}

# --- Skins -----------------------------------------------------------------

## Default spear-and-round-shield footman (the original soldier look).
static func _build_footman(tool: SurfaceTool, p: Dictionary) -> void:
	for sx: float in [-1.0, 1.0]:
		_add_box(tool, Vector3(0.115, 0.22, 0.13), Vector3(sx * 0.085, 0.11, 0.0), p["leather"])
	_add_box(tool, Vector3(0.34, 0.18, 0.25), Vector3(0.0, 0.30, 0.0), p["team"])
	_add_box(tool, Vector3(0.36, 0.055, 0.27), Vector3(0.0, 0.405, 0.0), p["leather"])
	_add_box(tool, Vector3(0.075, 0.075, 0.03), Vector3(0.0, 0.405, 0.145), p["gold"])
	_add_box(tool, Vector3(0.32, 0.25, 0.23), Vector3(0.0, 0.535, 0.0), p["team"])
	_add_box(tool, Vector3(0.10, 0.21, 0.12), Vector3(-0.215, 0.545, 0.01), p["team_dark"])
	_add_box(tool, Vector3(0.10, 0.21, 0.12), Vector3(0.215, 0.545, 0.04), p["team_dark"])
	_add_sphere(tool, 0.052, 0.104, Vector3(-0.235, 0.42, 0.04), p["skin"], 8, 4)
	_add_sphere(tool, 0.052, 0.104, Vector3(0.25, 0.45, 0.085), p["skin"], 8, 4)
	for sx: float in [-1.0, 1.0]:
		_add_sphere(tool, 0.082, 0.088, Vector3(sx * 0.215, 0.65, 0.0), p["steel_dark"], 8, 4)
	_add_sphere(tool, 0.14, 0.27, Vector3(0.0, 0.755, 0.0), p["skin"], 8, 4)
	_add_sphere(tool, 0.155, 0.185, Vector3(0.0, 0.835, -0.005), p["steel"], 10, 4)
	_add_cyl(tool, 0.185, 0.205, 0.042, Vector3(0.0, 0.755, 0.0), p["steel_dark"], 10)
	_add_box(tool, Vector3(0.065, 0.10, 0.27), Vector3(0.0, 0.92, -0.01), p["team_light"])
	_add_box(tool, Vector3(0.03, 0.105, 0.03), Vector3(0.0, 0.77, 0.16), p["steel_dark"])
	# Round shield on the left arm.
	var flat_rot := Vector3(PI * 0.5, 0.0, 0.0)
	_add_cyl(tool, 0.218, 0.218, 0.055, Vector3(-0.25, 0.50, 0.165), p["steel_dark"], 12, flat_rot)
	_add_cyl(tool, 0.188, 0.188, 0.045, Vector3(-0.25, 0.50, 0.182), p["team"], 12, flat_rot)
	_add_box(tool, Vector3(0.045, 0.22, 0.02), Vector3(-0.25, 0.50, 0.207), p["gold"])
	_add_box(tool, Vector3(0.22, 0.045, 0.02), Vector3(-0.25, 0.50, 0.207), p["gold"])
	_add_sphere(tool, 0.055, 0.07, Vector3(-0.25, 0.50, 0.212), p["steel"], 8, 4)
	# Upright spear with pennant.
	_add_cyl(tool, 0.018, 0.022, 1.10, Vector3(0.265, 0.64, 0.085), p["wood"], 6)
	_add_cyl(tool, 0.035, 0.035, 0.05, Vector3(0.265, 1.18, 0.085), p["gold"], 6)
	_add_cyl(tool, 0.008, 0.07, 0.2, Vector3(0.265, 1.30, 0.085), p["steel"], 6)
	_add_box(tool, Vector3(0.14, 0.10, 0.025), Vector3(0.345, 1.20, 0.085), p["team_light"])

## Mace Guard: bulkier armored infantry with a big round shield and a spiked
## morningstar mace held upright.
static func _build_mace_guard(tool: SurfaceTool, p: Dictionary) -> void:
	for sx: float in [-1.0, 1.0]:
		_add_box(tool, Vector3(0.13, 0.22, 0.14), Vector3(sx * 0.095, 0.11, 0.0), p["leather"])
		_add_box(tool, Vector3(0.105, 0.12, 0.04), Vector3(sx * 0.095, 0.16, 0.085), p["steel_dark"])
	_add_box(tool, Vector3(0.38, 0.46, 0.045), Vector3(0.0, 0.52, -0.165), p["team_dark"])
	_add_box(tool, Vector3(0.38, 0.18, 0.27), Vector3(0.0, 0.30, 0.0), p["team"])
	_add_box(tool, Vector3(0.40, 0.06, 0.29), Vector3(0.0, 0.405, 0.0), p["leather"])
	_add_box(tool, Vector3(0.085, 0.085, 0.03), Vector3(0.0, 0.405, 0.155), p["gold"])
	_add_box(tool, Vector3(0.36, 0.26, 0.27), Vector3(0.0, 0.54, 0.0), p["team"])
	_add_box(tool, Vector3(0.28, 0.17, 0.04), Vector3(0.0, 0.58, 0.145), p["steel"])
	_add_box(tool, Vector3(0.08, 0.08, 0.025), Vector3(0.0, 0.58, 0.17), p["gold"], Vector3(0, 0, PI * 0.25))
	for sx: float in [-1.0, 1.0]:
		_add_sphere(tool, 0.115, 0.12, Vector3(sx * 0.245, 0.66, 0.0), p["steel_dark"], 8, 4)
		_add_box(tool, Vector3(0.125, 0.22, 0.145), Vector3(sx * 0.245, 0.54, 0.02), p["team_dark"])
		_add_sphere(tool, 0.06, 0.12, Vector3(sx * 0.255, 0.43, 0.06), p["steel_dark"], 8, 4)
	_add_sphere(tool, 0.14, 0.27, Vector3(0.0, 0.755, 0.0), p["skin"], 8, 4)
	_add_sphere(tool, 0.165, 0.20, Vector3(0.0, 0.84, -0.005), p["steel"], 10, 4)
	_add_cyl(tool, 0.195, 0.215, 0.045, Vector3(0.0, 0.755, 0.0), p["steel_dark"], 10)
	_add_box(tool, Vector3(0.075, 0.12, 0.29), Vector3(0.0, 0.935, -0.01), p["team_light"])
	_add_box(tool, Vector3(0.035, 0.11, 0.03), Vector3(0.0, 0.775, 0.165), p["steel_dark"])
	# Heavy round shield on the left.
	var flat_rot := Vector3(PI * 0.5, 0.0, 0.0)
	_add_cyl(tool, 0.265, 0.265, 0.06, Vector3(-0.285, 0.51, 0.175), p["steel_dark"], 12, flat_rot)
	_add_cyl(tool, 0.232, 0.232, 0.05, Vector3(-0.285, 0.51, 0.192), p["team"], 12, flat_rot)
	_add_box(tool, Vector3(0.055, 0.26, 0.025), Vector3(-0.285, 0.51, 0.22), p["gold"])
	_add_box(tool, Vector3(0.26, 0.055, 0.025), Vector3(-0.285, 0.51, 0.22), p["gold"])
	_add_sphere(tool, 0.07, 0.085, Vector3(-0.285, 0.51, 0.225), p["steel"], 8, 4)
	# Morningstar mace held upright on the right.
	_add_cyl(tool, 0.035, 0.042, 0.92, Vector3(0.295, 0.65, 0.085), p["wood"], 6)
	_add_cyl(tool, 0.078, 0.078, 0.05, Vector3(0.295, 0.40, 0.085), p["gold"], 8)
	_add_cyl(tool, 0.085, 0.095, 0.08, Vector3(0.295, 1.07, 0.085), p["gold"], 8)
	_add_sphere(tool, 0.135, 0.27, Vector3(0.295, 1.18, 0.085), p["steel_dark"], 8, 4)
	for i in 6:
		var a: float = TAU * float(i) / 6.0
		_add_box(tool, Vector3(0.07, 0.10, 0.24), Vector3(0.295 + sin(a) * 0.14, 1.18, 0.085 + cos(a) * 0.14), p["steel"], Vector3(0, a, 0))
	_add_cyl(tool, 0.01, 0.07, 0.16, Vector3(0.295, 1.37, 0.085), p["steel"], 6)

## Royal Ranger: hooded archer with a cape, quiver and a drawn bow + arrow
## held forward (horizontal bow arc so it reads clearly from above).
static func _build_ranger(tool: SurfaceTool, p: Dictionary) -> void:
	for sx: float in [-1.0, 1.0]:
		_add_box(tool, Vector3(0.105, 0.24, 0.12), Vector3(sx * 0.08, 0.12, 0.0), p["leather"])
		_add_box(tool, Vector3(0.12, 0.08, 0.15), Vector3(sx * 0.08, 0.04, 0.025), p["team_dark"])
	_add_box(tool, Vector3(0.32, 0.42, 0.04), Vector3(0.0, 0.48, -0.15), p["team_dark"])
	_add_box(tool, Vector3(0.31, 0.18, 0.23), Vector3(0.0, 0.30, 0.0), p["team"])
	_add_box(tool, Vector3(0.33, 0.055, 0.25), Vector3(0.0, 0.41, 0.0), p["leather"])
	_add_box(tool, Vector3(0.07, 0.07, 0.03), Vector3(0.0, 0.41, 0.14), p["gold"])
	_add_box(tool, Vector3(0.29, 0.24, 0.21), Vector3(0.0, 0.535, 0.0), p["team"])
	_add_sphere(tool, 0.052, 0.104, Vector3(-0.17, 0.60, 0.20), p["skin"], 8, 4)
	_add_sphere(tool, 0.05, 0.10, Vector3(0.16, 0.57, 0.13), p["skin"], 8, 4)
	_beam(tool, Vector3(-0.19, 0.63, 0.02), Vector3(-0.16, 0.60, 0.20), 0.09, 0.10, p["team_dark"])
	_beam(tool, Vector3(0.19, 0.63, 0.02), Vector3(0.16, 0.57, 0.13), 0.09, 0.10, p["team_dark"])
	# Quiver with arrows over the back-right shoulder.
	_add_cyl(tool, 0.065, 0.075, 0.32, Vector3(0.13, 0.60, -0.17), p["wood"], 8)
	_add_cyl(tool, 0.07, 0.07, 0.04, Vector3(0.13, 0.75, -0.17), p["gold"], 8)
	for off in [-0.04, 0.0, 0.04]:
		_add_cyl(tool, 0.018, 0.018, 0.20, Vector3(0.13 + float(off), 0.82, -0.17), p["wood"], 5)
		_add_box(tool, Vector3(0.05, 0.07, 0.03), Vector3(0.13 + float(off), 0.92, -0.17), p["team_light"])
	# Head + pointed hood.
	_add_sphere(tool, 0.132, 0.26, Vector3(0.0, 0.74, 0.01), p["skin"], 8, 4)
	_add_sphere(tool, 0.16, 0.19, Vector3(0.0, 0.81, -0.03), p["team"], 10, 4)
	_add_cyl(tool, 0.02, 0.12, 0.30, Vector3(0.0, 0.97, -0.10), p["team"], 8, Vector3(-0.45, 0, 0))
	_add_box(tool, Vector3(0.20, 0.035, 0.05), Vector3(0.0, 0.80, 0.11), p["team_light"])
	# Horizontal recurve bow held forward + glowing arrow.
	var bow_y := 0.61
	var b0 := Vector3(-0.34, bow_y, 0.10)
	var b1 := Vector3(-0.22, bow_y, 0.27)
	var b2 := Vector3(0.0, bow_y, 0.34)
	var b3 := Vector3(0.22, bow_y, 0.27)
	var b4 := Vector3(0.34, bow_y, 0.10)
	_beam(tool, b0, b1, 0.055, 0.075, p["wood"])
	_beam(tool, b1, b2, 0.055, 0.075, p["wood"])
	_beam(tool, b2, b3, 0.055, 0.075, p["wood"])
	_beam(tool, b3, b4, 0.055, 0.075, p["wood"])
	_add_box(tool, Vector3(0.07, 0.09, 0.08), Vector3(0.0, bow_y, 0.34), p["gold"])
	_add_sphere(tool, 0.035, 0.07, b0, p["gold"], 6, 3)
	_add_sphere(tool, 0.035, 0.07, b4, p["gold"], 6, 3)
	_beam(tool, b0, b4, 0.014, 0.02, p["white"])
	var arrow_rot := Vector3(PI * 0.5, 0.0, 0.0)
	_add_cyl(tool, 0.022, 0.022, 0.84, Vector3(0.0, 0.69, 0.55), p["white"], 6, arrow_rot)
	_add_cyl(tool, 0.0, 0.06, 0.16, Vector3(0.0, 0.69, 1.03), p["gold"], 6, arrow_rot)
	for sx: float in [-1.0, 1.0]:
		_add_box(tool, Vector3(0.10, 0.025, 0.16), Vector3(sx * 0.055, 0.69, 0.20), p["team_light"])

## Crown Knight: full plate + great helm, royal cape, large kite shield with
## gold cross and an upright broadsword with gold guard.
static func _build_knight(tool: SurfaceTool, p: Dictionary) -> void:
	for sx: float in [-1.0, 1.0]:
		_add_box(tool, Vector3(0.12, 0.24, 0.145), Vector3(sx * 0.09, 0.12, 0.0), p["steel_dark"])
		_add_box(tool, Vector3(0.13, 0.085, 0.16), Vector3(sx * 0.09, 0.042, 0.025), p["leather"])
	_add_box(tool, Vector3(0.38, 0.46, 0.045), Vector3(0.0, 0.52, -0.165), p["team"])
	_add_box(tool, Vector3(0.35, 0.18, 0.25), Vector3(0.0, 0.30, 0.0), p["team"])
	_add_box(tool, Vector3(0.33, 0.25, 0.24), Vector3(0.0, 0.54, 0.0), p["team"])
	_add_box(tool, Vector3(0.28, 0.18, 0.04), Vector3(0.0, 0.57, 0.135), p["steel"])
	_add_box(tool, Vector3(0.075, 0.075, 0.025), Vector3(0.0, 0.57, 0.16), p["gold"], Vector3(0, 0, PI * 0.25))
	_add_box(tool, Vector3(0.36, 0.06, 0.26), Vector3(0.0, 0.41, 0.0), p["leather"])
	_add_box(tool, Vector3(0.08, 0.08, 0.03), Vector3(0.0, 0.41, 0.15), p["gold"])
	for sx: float in [-1.0, 1.0]:
		_add_sphere(tool, 0.115, 0.12, Vector3(sx * 0.23, 0.66, 0.0), p["steel"], 8, 4)
		_add_box(tool, Vector3(0.11, 0.21, 0.13), Vector3(sx * 0.23, 0.55, 0.01), p["team_dark"])
		_add_sphere(tool, 0.06, 0.115, Vector3(sx * 0.24, 0.44, 0.05), p["steel_dark"], 8, 4)
	# Great helm with visor slit, gold ridge and tall team plume.
	_add_cyl(tool, 0.14, 0.17, 0.28, Vector3(0.0, 0.80, 0.0), p["steel"], 10)
	_add_sphere(tool, 0.16, 0.18, Vector3(0.0, 0.89, 0.0), p["steel"], 10, 4)
	_add_cyl(tool, 0.175, 0.18, 0.045, Vector3(0.0, 0.76, 0.0), p["gold"], 10)
	_add_box(tool, Vector3(0.21, 0.035, 0.03), Vector3(0.0, 0.845, 0.155), p["steel_dark"])
	_add_box(tool, Vector3(0.035, 0.26, 0.03), Vector3(0.0, 0.83, 0.17), p["gold"])
	_add_box(tool, Vector3(0.075, 0.12, 0.32), Vector3(0.0, 0.985, -0.01), p["team_light"])
	# Kite shield on the left: steel/gold border, team field, gold cross.
	_add_box(tool, Vector3(0.37, 0.30, 0.045), Vector3(-0.285, 0.60, 0.18), p["steel_dark"])
	_add_box(tool, Vector3(0.25, 0.25, 0.045), Vector3(-0.285, 0.44, 0.18), p["steel_dark"], Vector3(0, 0, PI * 0.25))
	_add_box(tool, Vector3(0.31, 0.24, 0.04), Vector3(-0.285, 0.60, 0.205), p["team"])
	_add_box(tool, Vector3(0.20, 0.20, 0.04), Vector3(-0.285, 0.44, 0.205), p["team"], Vector3(0, 0, PI * 0.25))
	_add_box(tool, Vector3(0.045, 0.42, 0.025), Vector3(-0.285, 0.55, 0.23), p["gold"])
	_add_box(tool, Vector3(0.25, 0.045, 0.025), Vector3(-0.285, 0.61, 0.23), p["gold"])
	_add_box(tool, Vector3(0.11, 0.11, 0.03), Vector3(-0.285, 0.63, 0.235), p["gold"], Vector3(0, 0, PI * 0.25))
	# Upright broadsword with gold guard and pommel.
	_add_cyl(tool, 0.008, 0.062, 0.86, Vector3(0.30, 0.98, 0.07), p["steel"], 4)
	_add_box(tool, Vector3(0.30, 0.06, 0.055), Vector3(0.30, 0.53, 0.07), p["gold"])
	_add_cyl(tool, 0.03, 0.035, 0.16, Vector3(0.30, 0.44, 0.07), p["leather"], 6)
	_add_sphere(tool, 0.05, 0.10, Vector3(0.30, 0.35, 0.07), p["gold"], 8, 4)

## Battle Mage: robed caster with a wide-brimmed pointed hat, glowing orb
## staff and a spellbook held at the left side.
static func _build_mage(tool: SurfaceTool, p: Dictionary) -> void:
	for sx: float in [-1.0, 1.0]:
		_add_box(tool, Vector3(0.10, 0.08, 0.15), Vector3(sx * 0.075, 0.04, 0.03), p["leather"])
	_add_box(tool, Vector3(0.34, 0.42, 0.04), Vector3(0.0, 0.48, -0.15), p["team_dark"])
	_add_cyl(tool, 0.20, 0.32, 0.55, Vector3(0.0, 0.33, 0.0), p["team"], 10)
	_add_cyl(tool, 0.315, 0.325, 0.045, Vector3(0.0, 0.085, 0.0), p["gold"], 10)
	_add_cyl(tool, 0.225, 0.235, 0.06, Vector3(0.0, 0.42, 0.0), p["gold"], 10)
	_add_cyl(tool, 0.17, 0.21, 0.26, Vector3(0.0, 0.58, 0.0), p["team"], 10)
	_add_box(tool, Vector3(0.11, 0.22, 0.13), Vector3(-0.21, 0.56, 0.03), p["team_dark"])
	_add_box(tool, Vector3(0.11, 0.22, 0.13), Vector3(0.21, 0.56, 0.04), p["team_dark"])
	_add_sphere(tool, 0.055, 0.11, Vector3(-0.25, 0.46, 0.10), p["skin"], 8, 4)
	_add_sphere(tool, 0.055, 0.11, Vector3(0.26, 0.48, 0.085), p["skin"], 8, 4)
	# Head + wide-brimmed pointed hat with gold band and star.
	_add_sphere(tool, 0.135, 0.26, Vector3(0.0, 0.79, 0.01), p["skin"], 8, 4)
	_add_cyl(tool, 0.25, 0.27, 0.05, Vector3(0.0, 0.905, 0.0), p["team"], 12)
	_add_cyl(tool, 0.015, 0.21, 0.46, Vector3(0.0, 1.13, -0.025), p["team"], 12, Vector3(-0.09, 0, 0))
	_add_cyl(tool, 0.205, 0.215, 0.06, Vector3(0.0, 0.955, -0.012), p["gold"], 12)
	_add_box(tool, Vector3(0.085, 0.085, 0.03), Vector3(0.0, 1.02, 0.18), p["gold"], Vector3(0, 0, PI * 0.25))
	# Staff with glowing orb.
	_add_cyl(tool, 0.028, 0.035, 1.20, Vector3(0.27, 0.64, 0.08), p["wood"], 6)
	_add_cyl(tool, 0.065, 0.075, 0.06, Vector3(0.27, 1.18, 0.08), p["gold"], 8)
	_add_sphere(tool, 0.105, 0.21, Vector3(0.27, 1.34, 0.08), p["team_glow"], 8, 4)
	# Open spellbook held on the left.
	_add_box(tool, Vector3(0.20, 0.045, 0.15), Vector3(-0.27, 0.55, 0.17), p["team_dark"], Vector3(0, 0, 0.25))
	_add_box(tool, Vector3(0.16, 0.035, 0.11), Vector3(-0.27, 0.575, 0.17), p["white"], Vector3(0, 0, 0.25))
	_add_box(tool, Vector3(0.03, 0.05, 0.12), Vector3(-0.27, 0.56, 0.17), p["gold"], Vector3(0, 0, 0.25))

# --- Mesh merge helpers ----------------------------------------------------

static func _append_part(tool: SurfaceTool, mesh: Mesh, xf: Transform3D, color: Color) -> void:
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

static func _add_box(tool: SurfaceTool, size: Vector3, pos: Vector3, color: Color, rot: Vector3 = Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_append_part(tool, mesh, Transform3D(Basis.from_euler(rot), pos), color)

static func _add_cyl(tool: SurfaceTool, top_r: float, bottom_r: float, height: float, pos: Vector3, color: Color, segments: int = 8, rot: Vector3 = Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	_append_part(tool, mesh, Transform3D(Basis.from_euler(rot), pos), color)

static func _add_sphere(tool: SurfaceTool, radius: float, height: float, pos: Vector3, color: Color, segments: int = 8, rings: int = 4) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = rings
	_append_part(tool, mesh, Transform3D(Basis.IDENTITY, pos), color)

static func _beam(tool: SurfaceTool, a: Vector3, b: Vector3, thickness: float, height: float, color: Color) -> void:
	var delta := b - a
	var length := delta.length()
	if length < 0.0001:
		return
	var dir := delta / length
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.98:
		up = Vector3.RIGHT
	var mesh := BoxMesh.new()
	mesh.size = Vector3(thickness, height, length)
	_append_part(tool, mesh, Transform3D(Basis.looking_at(dir, up), (a + b) * 0.5), color)
