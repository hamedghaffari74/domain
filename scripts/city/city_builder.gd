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
## nodes, which keeps weak mobile GPUs smooth. Everything is deterministic
## (seeded by region tower ids); decorative only: no collision, no economy.
##
## Animation: when a city forms (capture/merge), its buildings grow up out of
## the ground in a staggered wave from the city centre; when a city breaks or
## changes owner, its old buildings shrink back into the ground. Unchanged
## cities keep their original MultiMesh batches and are not animated at all,
## so the steady-state cost stays identical to the static version. Only the
## transforms of the involved MultiMesh chunks are touched while animating.

const TowerData := preload("res://scripts/towers/tower_data.gd")
## Team tint colors come from the shared palette.
const TeamColors := preload("res://scripts/core/team_colors.gd")
const RoyalBuildings := preload("res://scripts/campaign/royal_buildings.gd")
const RoyalShowcase := preload("res://scripts/city/royal_showcase.gd")
## Ironwall Siege: only the player's largest enclosed region with at least this
## area becomes the animated Royal City showcase (all owned Royal Buildings).
const ROYAL_CITY_MIN_AREA := 30.0
const ROYAL_SLOT_ORDER := ["citadel", "mint", "workshop", "barracks", "ballista"]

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
## Royal Buildings (permanent upgrades; appear inside the player's territory).
const TYPE_SPECIAL_BARRACKS := 7
const TYPE_SPECIAL_BALLISTA := 8
const TYPE_SPECIAL_MINT := 9
const TYPE_SPECIAL_WORKSHOP := 10
const TYPE_SPECIAL_CITADEL := 11

const BUILDING_SCALE := 1.5
const MIN_BUILDING_DISTANCE := 2.1
const MIN_TOWER_DISTANCE := 2.4
const EDGE_MARGIN := 1.25
## Approximate footprint radius of each building type at root scale 1.0
## (indexed by TYPE_*); used for adaptive placement in tiny/thin territories.
const FOOT_RADIUS := [1.20, 1.20, 2.15, 1.30, 2.20, 0.80, 1.00, 2.00, 1.90, 2.00, 2.10, 2.25]
const FOOT_SCALE_VARIATION_MAX := 1.12
## Smallest building root scale, used for degenerate sliver territories so a
## valid enclosed region always shows at least one miniature building.
const MIN_BUILD_SCALE := 0.035
## Building rise/fall animation timing (seconds).
const GROW_DURATION := 0.46
const FADE_DURATION := 0.26
const WAVE_DELAY_PER_UNIT := 0.055
const MAX_WAVE_DELAY := 0.34
const MIN_ANIM_SCALE := 0.0001

# Shared meshes built once in _ready(), reused by every building instance.
var _meshes: Dictionary = {}
# Shared materials: [owner][role] -> StandardMaterial3D.
var _materials: Dictionary = {}
var _region_building_counts: Dictionary = {}
# Current building descriptors (deterministic layout per region).
var _buildings: Array[Dictionary] = []
# Buildings whose region vanished/changed owner and are shrinking away.
var _fading: Array[Dictionary] = []
# Key "owner|role" -> { "node": MultiMeshInstance3D, "mm": MultiMesh }.
var _batch_nodes: Dictionary = {}
var _animating := false
# Ironwall Siege Royal City showcase (animated hero buildings).
var _showcase_root: Node3D
var _showcase_buildings: Array[Dictionary] = []
var _showcase_key := ""
var _showcase_center := Vector2.INF

func _ready() -> void:
	_build_shared_meshes()
	_build_shared_materials()
	_showcase_root = Node3D.new()
	_showcase_root.name = "RoyalShowcaseRoot"
	add_child(_showcase_root)
	set_process(false)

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

	# Royal Buildings: colourful landmark parts (still batched in MultiMesh).
	_meshes["sp_wall_long"] = _box(Vector3(1.9, 0.62, 1.0) * BUILDING_SCALE)
	_meshes["sp_timber_wall"] = _box(Vector3(1.75, 0.58, 0.95) * BUILDING_SCALE)
	_meshes["sp_roof_red"] = _prism(Vector3(2.08, 0.6, 1.16) * BUILDING_SCALE, 0.55)
	_meshes["sp_roof_purple"] = _prism(Vector3(2.08, 0.6, 1.16) * BUILDING_SCALE, 0.55)
	_meshes["sp_roof_orange"] = _prism(Vector3(1.95, 0.6, 1.12) * BUILDING_SCALE, 0.55)
	_meshes["sp_roof_slate"] = _prism(Vector3(0.72, 0.5, 0.78) * BUILDING_SCALE, 0.48)
	_meshes["sp_banner_pole"] = _box(Vector3(0.05, 1.1, 0.05) * BUILDING_SCALE)
	_meshes["sp_banner_flag"] = _box(Vector3(0.42, 0.26, 0.04) * BUILDING_SCALE)
	_meshes["sp_keep_wall"] = _box(Vector3(0.85, 1.35, 0.85) * BUILDING_SCALE)
	_meshes["sp_crenel"] = _box(Vector3(0.2, 0.18, 0.2) * BUILDING_SCALE)
	_meshes["sp_ballista_post"] = _box(Vector3(0.12, 0.5, 0.12) * BUILDING_SCALE)
	_meshes["sp_ballista_arm"] = _box(Vector3(1.2, 0.1, 0.09) * BUILDING_SCALE)
	_meshes["sp_bolt"] = _box(Vector3(0.08, 0.08, 1.0) * BUILDING_SCALE)
	_meshes["sp_pillar_gold"] = _cylinder(0.12 * BUILDING_SCALE, 0.15 * BUILDING_SCALE, 0.78 * BUILDING_SCALE, 8)
	_meshes["sp_mint_base"] = _box(Vector3(1.95, 0.26, 1.15) * BUILDING_SCALE)
	_meshes["sp_dome_gold"] = _sphere(0.38 * BUILDING_SCALE)
	_meshes["sp_coin_gold"] = _cylinder(0.15 * BUILDING_SCALE, 0.15 * BUILDING_SCALE, 0.07 * BUILDING_SCALE, 8)
	_meshes["sp_wheel_iron"] = _cylinder(0.34 * BUILDING_SCALE, 0.34 * BUILDING_SCALE, 0.1 * BUILDING_SCALE, 10)
	_meshes["sp_anvil_iron"] = _box(Vector3(0.36, 0.2, 0.24) * BUILDING_SCALE)
	_meshes["sp_citadel_wall"] = _box(Vector3(1.9, 0.95, 0.95) * BUILDING_SCALE)
	_meshes["sp_tower_tall"] = _box(Vector3(0.55, 1.55, 0.6) * BUILDING_SCALE)
	_meshes["sp_gate_wood"] = _box(Vector3(0.42, 0.55, 0.08) * BUILDING_SCALE)
	_meshes["sp_sword_steel"] = _box(Vector3(0.07, 0.62, 0.05) * BUILDING_SCALE)

	# Map-wide scenery (trees / rocks), shared meshes too.
	_meshes["tree_trunk"] = _cylinder(0.07, 0.1, 0.45, 5)
	_meshes["tree_crown_1"] = _cone(0.34, 0.6)
	_meshes["tree_crown_2"] = _cone(0.26, 0.45)
	_meshes["rock"] = _sphere(0.24)

func _build_shared_materials() -> void:
	for owner_type in [TowerData.Owner.PLAYER, TowerData.Owner.ENEMY, TowerData.Owner.ENEMY2, TowerData.Owner.NEUTRAL]:
		var entry: Dictionary = {}
		for role in ["wall_wood", "wall_stone", "hall_wall", "tower_wall", "roof_house", "roof_hall", "roof_tower", "market_awning", "market_base", "market_post", "door", "window", "chimney", "farm_soil", "farm_crop_row", "farm_fence_post", "well_base", "well_roof", "well_post", "windmill_tower", "windmill_roof", "windmill_blade", "windmill_hub", "barrel", "crate", "sp_wall_long", "sp_timber_wall", "sp_roof_red", "sp_roof_purple", "sp_roof_orange", "sp_roof_slate", "sp_banner_pole", "sp_banner_flag", "sp_keep_wall", "sp_crenel", "sp_ballista_post", "sp_ballista_arm", "sp_bolt", "sp_pillar_gold", "sp_mint_base", "sp_dome_gold", "sp_coin_gold", "sp_wheel_iron", "sp_anvil_iron", "sp_citadel_wall", "sp_tower_tall", "sp_gate_wood", "sp_sword_steel"]:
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
		"sp_wall_long":
			return WALL_PLASTER
		"sp_timber_wall":
			return WALL_WOOD.lightened(0.05)
		"sp_roof_red":
			return Color(0.72, 0.2, 0.18)
		"sp_roof_purple":
			return Color(0.45, 0.28, 0.62)
		"sp_roof_orange":
			return Color(0.86, 0.48, 0.18)
		"sp_roof_slate":
			return Color(0.24, 0.34, 0.5)
		"sp_banner_pole":
			return WOOD_DARK
		"sp_banner_flag":
			return Color(0.24, 0.5, 0.9)
		"sp_keep_wall":
			return Color(0.66, 0.67, 0.7)
		"sp_crenel":
			return Color(0.74, 0.75, 0.78)
		"sp_ballista_post":
			return WOOD_DARK
		"sp_ballista_arm":
			return Color(0.55, 0.36, 0.2)
		"sp_bolt":
			return Color(0.98, 0.8, 0.3)
		"sp_pillar_gold":
			return Color(0.95, 0.76, 0.3)
		"sp_mint_base":
			return Color(0.78, 0.74, 0.66)
		"sp_dome_gold":
			return Color(1.0, 0.78, 0.25)
		"sp_coin_gold":
			return Color(1.0, 0.84, 0.32)
		"sp_wheel_iron":
			return Color(0.28, 0.24, 0.2)
		"sp_anvil_iron":
			return Color(0.25, 0.27, 0.3)
		"sp_citadel_wall":
			return Color(0.62, 0.64, 0.68)
		"sp_tower_tall":
			return Color(0.68, 0.7, 0.74)
		"sp_gate_wood":
			return Color(0.32, 0.2, 0.12)
		"sp_sword_steel":
			return Color(0.82, 0.85, 0.9)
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

## Animated city update from the current territory regions. Unchanged cities
## stay static; newly formed / captured cities grow building-by-building in a
## wave from the city centre, while cities that disappear shrink back into the
## ground instead of popping away in a single frame.
func build(territory, towers: Array, special_types: Array = [], ironwall_mode: bool = false, wall_segments: Array = []) -> void:
	_region_building_counts.clear()
	var owned_special: Array = []
	for id in special_types:
		var sid := str(id)
		if RoyalBuildings.has_id(sid) and not owned_special.has(sid):
			owned_special.append(sid)
	var all_points: Array = []
	for tower in towers:
		all_points.append(Vector2(tower.world_position.x, tower.world_position.z))

	if ironwall_mode:
		# Ironwall cities are not random house clusters: the largest captured
		# player courtyard grows a polished Royal City with every owned Royal
		# Building as an animated landmark (no filler houses).
		_buildings = []
		_fading.clear()
		_animating = false
		set_process(false)
		_build_ironwall_showcase(territory, owned_special, all_points, wall_segments)
		_flush_batches()
		return
	_clear_showcase()

	var old_by_key: Dictionary = {}
	for old_building in _buildings:
		old_by_key[str(old_building["key"])] = old_building

	var new_buildings: Array[Dictionary] = []
	var new_keys: Dictionary = {}
	for region in territory.get_regions():
		var owner_type: int = int(region["owner"])
		var region_id: int = int(region["id"])
		var polygon: PackedVector2Array = region["polygon"]
		if polygon.size() < 3:
			_region_building_counts[region_id] = 0
			continue
		var fit: Dictionary = _polygon_fit(polygon)
		var rkey: String = _region_key(owner_type, region["tower_ids"])
		var centroid: Vector2 = region["centroid"]
		var placed_list: Array[Dictionary] = _place_region_buildings(region, fit, all_points, rkey, owned_special)
		for idx in placed_list.size():
			var b: Dictionary = placed_list[idx]
			var key: String = str(b["key"])
			new_keys[key] = true
			if old_by_key.has(key):
				var existing: Dictionary = old_by_key[key]
				# Reuse placement and let any in-progress animation continue.
				existing["parts"] = b["parts"]
				existing["ground"] = b["ground"]
				existing["owner"] = owner_type
				new_buildings.append(existing)
			else:
				var ground: Vector3 = b["ground"]
				var dist: float = Vector2(ground.x - centroid.x, ground.z - centroid.y).length()
				b["state"] = "growing"
				b["elapsed"] = 0.0
				b["delay"] = 0.05 + clampf(dist * WAVE_DELAY_PER_UNIT, 0.0, MAX_WAVE_DELAY) + float(idx % 3) * 0.03
				b["duration"] = GROW_DURATION
				b["scale"] = MIN_ANIM_SCALE
				b["slots"] = []
				new_buildings.append(b)
		_region_building_counts[region_id] = placed_list.size()

	# Buildings whose city broke/merged/changed owner fade out smoothly.
	for old_building in _buildings:
		if new_keys.has(str(old_building["key"])):
			continue
		old_building["state"] = "fading"
		old_building["fade"] = 0.0
		old_building["start_scale"] = maxf(float(old_building.get("scale", 1.0)), 0.02)
		if not old_building.has("slots"):
			old_building["slots"] = []
		_fading.append(old_building)

	_buildings = new_buildings
	_flush_batches()

	_animating = false
	for b in _buildings:
		if str(b.get("state", "static")) == "growing":
			_animating = true
			break
	if not _fading.is_empty():
		_animating = true
	set_process(_animating)

func _process(delta: float) -> void:
	if not _animating:
		set_process(false)
		return
	var still := false
	for b in _buildings:
		if str(b.get("state", "static")) != "growing":
			continue
		b["elapsed"] = float(b["elapsed"]) + delta
		var t: float = clampf((float(b["elapsed"]) - float(b.get("delay", 0.0))) / maxf(float(b.get("duration", GROW_DURATION)), 0.001), 0.0, 1.0)
		if t >= 1.0:
			b["state"] = "static"
			b["scale"] = 1.0
			_apply_building_scale(b, 1.0)
		else:
			var s: float = maxf(MIN_ANIM_SCALE, _ease_out_back(t))
			b["scale"] = s
			_apply_building_scale(b, s)
			still = true
	if not _fading.is_empty():
		var i: int = _fading.size() - 1
		while i >= 0:
			var fb: Dictionary = _fading[i]
			fb["fade"] = float(fb.get("fade", 0.0)) + delta / FADE_DURATION
			var ft: float = clampf(float(fb["fade"]), 0.0, 1.0)
			var inv: float = 1.0 - ft
			var fs: float = maxf(MIN_ANIM_SCALE, float(fb.get("start_scale", 1.0)) * inv * inv)
			fb["scale"] = fs
			_apply_building_scale(fb, fs)
			if ft >= 1.0:
				_fading.remove_at(i)
			else:
				still = true
			i -= 1
	if not still:
		_animating = false
		set_process(false)

# --- Ironwall Royal City showcase -----------------------------------------

func _build_ironwall_showcase(territory, owned_special: Array, all_points: Array, wall_segments: Array = []) -> void:
	for region in territory.get_regions():
		_region_building_counts[int(region["id"])] = 0
	if owned_special.is_empty():
		_clear_showcase()
		return
	var best_region: Dictionary = {}
	var best_area := 0.0
	for region in territory.get_regions():
		if int(region["owner"]) != TowerData.Owner.PLAYER:
			continue
		var polygon_c: PackedVector2Array = region["polygon"]
		if polygon_c.size() < 3:
			continue
		var area: float = float(region.get("area", 0.0))
		if area >= ROYAL_CITY_MIN_AREA and area > best_area:
			best_area = area
			best_region = region
	if best_region.is_empty():
		_clear_showcase()
		return
	var key := "%s|%s" % [str(best_region.get("key", "")), ",".join(owned_special)]
	_showcase_center = Vector2(best_region.get("centroid", Vector2.ZERO))
	if key == _showcase_key and _showcase_root.get_child_count() > 0:
		_region_building_counts[int(best_region["id"])] = _showcase_buildings.size()
		return
	_clear_showcase()
	_showcase_key = key
	var polygon: PackedVector2Array = best_region["polygon"]
	var fit: Dictionary = _polygon_fit(polygon)
	var fit_center: Vector2 = fit.get("center", best_region.get("centroid", Vector2.ZERO))
	var inradius: float = float(fit.get("inradius", 2.5))
	var ordered: Array = []
	for slot_id in ROYAL_SLOT_ORDER:
		if owned_special.has(str(slot_id)):
			ordered.append(str(slot_id))
	for id in owned_special:
		if not ordered.has(str(id)):
			ordered.append(str(id))
	var count := ordered.size()
	var wall_list: Array = []
	var wall_z_lines: Array = []
	for wall in wall_segments:
		if wall == null:
			continue
		var wa: Vector2 = wall.get("start")
		var wb: Vector2 = wall.get("end")
		wall_list.append([wa, wb])
		if absf(wa.y - wb.y) < 0.05:
			wall_z_lines.append(wa.y)
	wall_z_lines.sort()
	var z_lines: Array = []
	for zl in wall_z_lines:
		if z_lines.is_empty() or absf(float(zl) - float(z_lines[z_lines.size() - 1])) > 0.1:
			z_lines.append(zl)
	# Royal Cities live in courtyards BETWEEN walls (behind the outer wall),
	# never in the outer border strip behind the player's camp.
	var candidates: Array = _royal_city_candidates(polygon, fit_center, z_lines)
	var base_scale := clampf(inradius / 4.2, 0.32, 1.2)
	var chosen_scale := 0.0
	var chosen_center := Vector2.INF
	var positions: Array = []
	for attempt in 11:
		var s: float = base_scale * (1.0 - 0.068 * float(attempt))
		if s < 0.3:
			break
		var foot_r: float = 1.58 * s
		var ring_r: float = foot_r * 1.72
		var rx: float = ring_r * 1.32
		var rz: float = ring_r * 0.86
		var offs: Array = []
		for i in count:
			var angle: float = -PI * 0.5 + TAU * float(i) / float(count)
			offs.append(Vector2(cos(angle) * rx, sin(angle) * rz))
		var best_cand := Vector2.INF
		var best_score := -INF
		for cand in candidates:
			var c: Vector2 = cand
			var valid := true
			var min_clear := INF
			for off in offs:
				var p: Vector2 = c + (off as Vector2)
				if not _inside_with_margin(polygon, p, maxf(0.2, foot_r * 0.55)):
					valid = false
					break
				if not wall_list.is_empty():
					var wd: float = _wall_clearance(p, wall_list)
					if wd < foot_r + 0.62:
						valid = false
						break
					min_clear = minf(min_clear, wd)
				var td: float = _nearest_distance(p, all_points)
				if td < foot_r + 1.35:
					valid = false
					break
				min_clear = minf(min_clear, td)
			if not valid:
				continue
			var edge_clear: float = _distance_to_polygon_edges(polygon, c)
			var score: float = minf(min_clear, edge_clear) - c.distance_to(fit_center) * 0.015
			if score > best_score:
				best_score = score
				best_cand = c
		if best_cand != Vector2.INF:
			chosen_scale = s
			chosen_center = best_cand
			for off in offs:
				positions.append(best_cand + (off as Vector2))
			break
	if positions.size() != count:
		chosen_scale = minf(base_scale, 0.42)
		chosen_center = fit_center
		var foot_r2: float = 1.58 * chosen_scale
		for i in count:
			var angle2: float = -PI * 0.5 + TAU * float(i) / float(count)
			positions.append(fit_center + Vector2(cos(angle2) * foot_r2 * 1.4, sin(angle2) * foot_r2 * 1.4))
	_showcase_center = chosen_center
	# Paved plaza under the whole Royal City (kept inside the nearest walls).
	var plaza := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	var wall_dist_center: float = inradius
	if not wall_list.is_empty():
		wall_dist_center = _wall_clearance(chosen_center, wall_list)
	var plaza_r: float = clampf(minf(inradius * 0.92, wall_dist_center - 0.35), 1.3, 8.5)
	disc.top_radius = plaza_r
	disc.bottom_radius = plaza_r + 0.12
	disc.height = 0.06
	disc.radial_segments = 24
	plaza.mesh = disc
	var plaza_mat := StandardMaterial3D.new()
	plaza_mat.albedo_color = Color(0.4, 0.36, 0.3)
	plaza_mat.roughness = 0.95
	plaza.material_override = plaza_mat
	plaza.position = Vector3(chosen_center.x, 0.035, chosen_center.y)
	plaza.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_showcase_root.add_child(plaza)
	for i in count:
		var id: String = str(ordered[i])
		var lvl: int = CampaignManager.get_royal_building_level(id)
		var factor := 1.0
		if id == RoyalBuildings.ID_CITADEL:
			factor = 1.1
		elif id == RoyalBuildings.ID_BARRACKS or id == RoyalBuildings.ID_WORKSHOP:
			factor = 0.95
		var node: Node3D = RoyalShowcase.new()
		_showcase_root.add_child(node)
		var pos: Vector2 = positions[i]
		node.call("setup", id, lvl, chosen_scale * factor, 0.08 + float(i) * 0.11, Vector3(pos.x, 0.0, pos.y))
		_showcase_buildings.append({
			"id": id,
			"level": lvl,
			"world_position": Vector3(pos.x, 0.0, pos.y),
			"radius": 1.65 * chosen_scale * factor,
			"height": 3.4 * chosen_scale * factor,
			"node": node,
		})
	_region_building_counts[int(best_region["id"])] = _showcase_buildings.size()

func _royal_city_candidates(polygon: PackedVector2Array, fit_center: Vector2, wall_z_lines: Array = []) -> Array:
	var out: Array = []
	var z_min := -INF
	var z_max := INF
	if wall_z_lines.size() >= 2:
		var sorted_z: Array = wall_z_lines.duplicate()
		sorted_z.sort()
		z_min = float(sorted_z[0]) + 0.35
		z_max = float(sorted_z[sorted_z.size() - 1]) - 0.35
	if fit_center.y >= z_min and fit_center.y <= z_max:
		out.append(fit_center)
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for p in polygon:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	var steps := 17
	for gy in steps:
		var ty: float = float(gy) / float(steps - 1)
		for gx in steps:
			var tx: float = float(gx) / float(steps - 1)
			var gp := Vector2(lerpf(min_x, max_x, tx), lerpf(min_y, max_y, ty))
			if gp.y < z_min or gp.y > z_max:
				continue
			if _point_in_polygon(polygon, gp):
				out.append(gp)
	return out

func _wall_clearance(point: Vector2, wall_list: Array) -> float:
	var best := INF
	for pair in wall_list:
		var seg: Array = pair
		best = minf(best, _point_segment_distance(point, seg[0] as Vector2, seg[1] as Vector2))
	return best

func _clear_showcase() -> void:
	if _showcase_root != null:
		for child in _showcase_root.get_children():
			_showcase_root.remove_child(child)
			child.queue_free()
	_showcase_buildings.clear()
	_showcase_key = ""
	_showcase_center = Vector2.INF

func get_royal_showcase_buildings() -> Array[Dictionary]:
	return _showcase_buildings.duplicate()

func get_royal_showcase_center() -> Vector2:
	return _showcase_center

func _region_key(owner_type: int, tower_ids: Array) -> String:
	var ids: Array = tower_ids.duplicate()
	ids.sort()
	return "%d:%s" % [owner_type, str(ids)]

func _target_building_count(population: int) -> int:
	return int(clampf(roundf(float(population) / 9.0), 3.0, 30.0))

func _place_region_buildings(region: Dictionary, fit: Dictionary, all_points: Array, rkey: String, special_types: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var polygon: PackedVector2Array = region["polygon"]
	if polygon.size() < 3:
		return out
	var owner_type: int = int(region["owner"])
	var population: int = int(region["population"])
	var inradius: float = float(fit.get("inradius", 0.0))
	var rng := RandomNumberGenerator.new()
	# Seed from the region's own tower ids (sorted) so a city's layout stays
	# identical across rebuilds as long as its loop is unchanged, even when
	# other regions appear or disappear elsewhere on the map.
	var seed_ids: Array = region["tower_ids"].duplicate()
	seed_ids.sort()
	var seed_value := 421
	for tower_id in seed_ids:
		seed_value = seed_value * 31 + int(tower_id) * 7919
	rng.seed = seed_value

	# Adapt building size to the region's inscribed circle. Normal cities keep
	# full scale; thin/narrow triangles get miniature buildings instead of none.
	var base_size: float = clampf(inradius / 2.6, 0.22, 1.0)
	var fit_cap: float = (inradius * 0.94) / (float(FOOT_RADIUS[TYPE_WOOD_HOUSE]) * FOOT_SCALE_VARIATION_MAX)
	var size_mul: float = clampf(minf(base_size, fit_cap), MIN_BUILD_SCALE, 1.0)
	var placed: Array = []
	# Royal Buildings: owned ones rise randomly near the middle of player land,
	# more of them when the enclosed territory is larger.
	if owner_type == TowerData.Owner.PLAYER and not special_types.is_empty():
		_place_special_buildings(out, placed, region, fit, all_points, owner_type, size_mul, rkey, rng, special_types)

	var count: int = _target_building_count(population)
	var normal_start: int = out.size()
	var attempts := 0
	var max_attempts: int = maxi(320, count * 130)
	var town_hall_placed := false
	var windmill_placed := false
	var market_placed := false
	while out.size() - normal_start < count and attempts < max_attempts:
		attempts += 1
		var point := _random_point_in_polygon(rng, polygon)
		if point == Vector2.INF:
			continue
		var building_type: int = _choose_type(rng, population, town_hall_placed, windmill_placed, market_placed, inradius, size_mul)
		var foot_r: float = float(FOOT_RADIUS[building_type]) * size_mul * FOOT_SCALE_VARIATION_MAX
		var edge_margin: float = maxf(maxf(EDGE_MARGIN * size_mul, 0.01), foot_r)
		if not _inside_with_margin(polygon, point, edge_margin):
			continue
		var compact_tower_clear: float = foot_r * 0.9 + 0.4 * size_mul + 0.12
		var tower_clear: float = lerpf(compact_tower_clear, MIN_TOWER_DISTANCE, smoothstep(0.55, 1.0, size_mul))
		if _too_close_to_any(point, all_points, tower_clear):
			continue
		# Wider structures need more empty ground around them.
		var clearance: float = maxf(_clearance_for_type(building_type) * size_mul, foot_r * 0.8)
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
		out.append(_make_building(rkey, out.size(), owner_type, point, building_type, rng, size_mul))

	# Deterministic grid fill for small/thin regions where random sampling only
	# found part of the expected houses.
	if out.size() - normal_start < count:
		_grid_fill_buildings(out, placed, normal_start + count, polygon, all_points, owner_type, size_mul, rkey, rng, normal_start)

	# Guaranteed fallback for degenerate slivers: always place at least one
	# miniature hut so a valid enclosed region never looks city-less.
	if out.is_empty():
		_fallback_single_building(out, polygon, fit, all_points, owner_type, size_mul, rkey, rng)
	return out

## Places up to 8 owned Royal Buildings near the middle of a player region.
## The count grows with the enclosed area; types are chosen randomly from the
## ones the player has bought.
func _place_special_buildings(out: Array[Dictionary], placed: Array, region: Dictionary, fit: Dictionary, all_points: Array, owner_type: int, size_mul: float, rkey: String, rng: RandomNumberGenerator, special_types: Array) -> void:
	var polygon: PackedVector2Array = region["polygon"]
	var area: float = float(region.get("area", 0.0))
	var target: int = clampi(int(round(area / 80.0)), 1, 8)
	var center: Vector2 = fit.get("center", region.get("centroid", Vector2.ZERO))
	var placed_any := false
	for _slot in target:
		var id: String = str(special_types[rng.randi_range(0, special_types.size() - 1)])
		var btype: int = _special_type_for_id(id)
		if btype < 0:
			continue
		var foot_r: float = float(FOOT_RADIUS[btype]) * size_mul * FOOT_SCALE_VARIATION_MAX
		var edge_margin: float = maxf(maxf(EDGE_MARGIN * size_mul, 0.01), foot_r)
		var compact_tower_clear: float = foot_r * 0.9 + 0.4 * size_mul + 0.12
		var tower_clear: float = lerpf(compact_tower_clear, MIN_TOWER_DISTANCE, smoothstep(0.55, 1.0, size_mul))
		var clearance: float = maxf(_clearance_for_type(btype) * size_mul, foot_r * 0.85)
		var best_pt := Vector2.INF
		var best_score := -INF
		for _attempt in 240:
			var point := _random_point_in_polygon(rng, polygon)
			if point == Vector2.INF:
				continue
			if not _inside_with_margin(polygon, point, edge_margin):
				continue
			if _too_close_to_any(point, all_points, tower_clear):
				continue
			if _too_close_to_any(point, placed, clearance):
				continue
			# Prefer the middle of the enclosed land, with a little seeded
			# jitter so multiple specials do not stack on the same spot.
			var score: float = -point.distance_to(center) + rng.randf() * 0.7
			if score > best_score:
				best_score = score
				best_pt = point
		if best_pt == Vector2.INF:
			if not placed_any:
				_fallback_special_building(out, placed, polygon, fit, all_points, owner_type, btype, size_mul, rkey, rng)
				placed_any = true
			continue
		placed.append(best_pt)
		out.append(_make_building(rkey, out.size(), owner_type, best_pt, btype, rng, size_mul))
		placed_any = true

func _special_type_for_id(id: String) -> int:
	match id:
		RoyalBuildings.ID_BARRACKS:
			return TYPE_SPECIAL_BARRACKS
		RoyalBuildings.ID_BALLISTA:
			return TYPE_SPECIAL_BALLISTA
		RoyalBuildings.ID_MINT:
			return TYPE_SPECIAL_MINT
		RoyalBuildings.ID_WORKSHOP:
			return TYPE_SPECIAL_WORKSHOP
		RoyalBuildings.ID_CITADEL:
			return TYPE_SPECIAL_CITADEL
	return -1

## Tight/sliver-region fallback so a purchased Royal Building still appears
## (shrunk to fit) when no normal-size spot can be found.
func _fallback_special_building(out: Array[Dictionary], placed: Array, polygon: PackedVector2Array, fit: Dictionary, all_points: Array, owner_type: int, btype: int, size_mul: float, rkey: String, rng: RandomNumberGenerator) -> void:
	var best_pt: Vector2 = fit.get("center", Vector2.ZERO)
	var best_score := -INF
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for p in polygon:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	var steps := 29
	for gy in steps:
		var ty: float = float(gy) / float(steps - 1)
		for gx in steps:
			var tx: float = float(gx) / float(steps - 1)
			var gp := Vector2(lerpf(min_x, max_x, tx), lerpf(min_y, max_y, ty))
			if not _point_in_polygon(polygon, gp):
				continue
			var ed: float = _distance_to_polygon_edges(polygon, gp)
			var td: float = _nearest_distance(gp, all_points)
			var pd: float = _nearest_distance(gp, placed)
			var score: float = minf(minf(ed, td * 0.6), pd * 0.8)
			if score > best_score:
				best_score = score
				best_pt = gp
	var foot_r: float = float(FOOT_RADIUS[btype]) * FOOT_SCALE_VARIATION_MAX
	var fb_scale: float = minf(size_mul, maxf(MIN_BUILD_SCALE, (maxf(best_score, 0.0) * 0.9) / foot_r))
	placed.append(best_pt)
	out.append(_make_building(rkey, out.size(), owner_type, best_pt, btype, rng, fb_scale))

func _grid_fill_buildings(out: Array[Dictionary], placed: Array, count: int, polygon: PackedVector2Array, all_points: Array, owner_type: int, size_mul: float, rkey: String, rng: RandomNumberGenerator, type_offset: int = 0) -> void:
	if placed.size() >= count:
		return
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for p in polygon:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	var candidates: Array = []
	var steps := 25
	for gy in steps:
		var ty: float = float(gy) / float(steps - 1)
		for gx in steps:
			var tx: float = float(gx) / float(steps - 1)
			var gp := Vector2(lerpf(min_x, max_x, tx), lerpf(min_y, max_y, ty))
			if not _point_in_polygon(polygon, gp):
				continue
			candidates.append({"point": gp, "edge": _distance_to_polygon_edges(polygon, gp)})
	if candidates.is_empty():
		return
	var type_cycle := [TYPE_WOOD_HOUSE, TYPE_STONE_HOUSE, TYPE_WOOD_HOUSE, TYPE_WELL]
	while out.size() < count:
		var wanted_type: int = int(type_cycle[maxi(out.size() - type_offset, 0) % type_cycle.size()])
		var try_types: Array = [wanted_type]
		if wanted_type != TYPE_WOOD_HOUSE:
			try_types.append(TYPE_WOOD_HOUSE)
		var placed_ok := false
		for try_type in try_types:
			var foot_r: float = float(FOOT_RADIUS[int(try_type)]) * size_mul * FOOT_SCALE_VARIATION_MAX
			var edge_margin: float = maxf(maxf(EDGE_MARGIN * size_mul, 0.01), foot_r)
			var compact_tower_clear: float = foot_r * 0.9 + 0.4 * size_mul + 0.12
			var tower_clear: float = lerpf(compact_tower_clear, MIN_TOWER_DISTANCE, smoothstep(0.55, 1.0, size_mul))
			var clearance: float = maxf(_clearance_for_type(int(try_type)) * size_mul, foot_r * 0.8)
			var best_pt := Vector2.INF
			var best_score := -INF
			for cand in candidates:
				var gp: Vector2 = cand["point"]
				var ed: float = float(cand["edge"])
				if ed < edge_margin:
					continue
				if _too_close_to_any(gp, all_points, tower_clear):
					continue
				if _too_close_to_any(gp, placed, clearance):
					continue
				var spacing: float = _nearest_distance(gp, placed)
				if spacing == INF:
					spacing = 0.0
				var score: float = spacing + ed * 0.5
				if score > best_score:
					best_score = score
					best_pt = gp
			if best_pt != Vector2.INF:
				placed.append(best_pt)
				out.append(_make_building(rkey, out.size(), owner_type, best_pt, int(try_type), rng, size_mul))
				placed_ok = true
				break
		if not placed_ok:
			break

func _fallback_single_building(out: Array[Dictionary], polygon: PackedVector2Array, fit: Dictionary, all_points: Array, owner_type: int, size_mul: float, rkey: String, rng: RandomNumberGenerator) -> void:
	var best_pt: Vector2 = fit.get("center", Vector2.ZERO)
	var best_score := -INF
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for p in polygon:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	var steps := 29
	for gy in steps:
		var ty: float = float(gy) / float(steps - 1)
		for gx in steps:
			var tx: float = float(gx) / float(steps - 1)
			var gp := Vector2(lerpf(min_x, max_x, tx), lerpf(min_y, max_y, ty))
			if not _point_in_polygon(polygon, gp):
				continue
			var ed: float = _distance_to_polygon_edges(polygon, gp)
			var td: float = _nearest_distance(gp, all_points)
			var score: float = minf(ed, td * 0.6)
			if score > best_score:
				best_score = score
				best_pt = gp
	var fb_type := TYPE_WOOD_HOUSE
	var foot_r: float = float(FOOT_RADIUS[fb_type]) * FOOT_SCALE_VARIATION_MAX
	var fb_scale: float = minf(size_mul, maxf(MIN_BUILD_SCALE, (maxf(best_score, 0.0) * 0.95) / foot_r))
	out.append(_make_building(rkey, out.size(), owner_type, best_pt, fb_type, rng, fb_scale))

func _make_building(rkey: String, index: int, owner_type: int, point: Vector2, building_type: int, rng: RandomNumberGenerator, size_mul: float) -> Dictionary:
	var parts: Array = []
	_add_building(point, rng, building_type, owner_type, size_mul, parts)
	return {
		"key": "%s#%d" % [rkey, index],
		"owner": owner_type,
		"ground": Vector3(point.x, 0.0, point.y),
		"parts": parts,
		"state": "static",
		"elapsed": 0.0,
		"delay": 0.0,
		"duration": GROW_DURATION,
		"scale": 1.0,
		"slots": [],
		"fade": 0.0,
		"start_scale": 1.0,
	}

func _polygon_fit(polygon: PackedVector2Array) -> Dictionary:
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	var center := Vector2.ZERO
	for p in polygon:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
		center += p
	center /= float(maxi(polygon.size(), 1))
	var best_point := center
	var best_dist := -1.0
	if _point_in_polygon(polygon, center):
		best_dist = _distance_to_polygon_edges(polygon, center)
		best_point = center
	var steps := 19
	for gy in steps:
		var ty: float = float(gy) / float(steps - 1)
		for gx in steps:
			var tx: float = float(gx) / float(steps - 1)
			var gp := Vector2(lerpf(min_x, max_x, tx), lerpf(min_y, max_y, ty))
			if not _point_in_polygon(polygon, gp):
				continue
			var d: float = _distance_to_polygon_edges(polygon, gp)
			if d > best_dist:
				best_dist = d
				best_point = gp
	var fit_rng := RandomNumberGenerator.new()
	fit_rng.seed = 20260614 + polygon.size() * 977 + int(absf(min_x * 13.0 + min_y * 7.0 + max_x * 3.0))
	for _i in 80:
		var rp := _random_point_in_polygon(fit_rng, polygon)
		if rp == Vector2.INF:
			continue
		var rd: float = _distance_to_polygon_edges(polygon, rp)
		if rd > best_dist:
			best_dist = rd
			best_point = rp
	if best_dist < 0.0:
		best_dist = 0.0
		best_point = center
	return {"center": best_point, "inradius": best_dist}

func _distance_to_polygon_edges(polygon: PackedVector2Array, point: Vector2) -> float:
	var count := polygon.size()
	var best := INF
	for i in count:
		var d := _point_segment_distance(point, polygon[i], polygon[(i + 1) % count])
		if d < best:
			best = d
	return best

func _nearest_distance(point: Vector2, points: Array) -> float:
	var best := INF
	for other in points:
		var d := point.distance_to(other as Vector2)
		if d < best:
			best = d
	return best

func _flush_batches() -> void:
	for child in get_children():
		if child == _showcase_root:
			continue
		remove_child(child)
		child.queue_free()
	_batch_nodes.clear()
	for b in _buildings:
		if not b.has("slots"):
			b["slots"] = []
		(b["slots"] as Array).clear()
	for b in _fading:
		if not b.has("slots"):
			b["slots"] = []
		(b["slots"] as Array).clear()
	var grouped: Dictionary = {}
	_append_building_parts(grouped, _buildings)
	_append_building_parts(grouped, _fading)
	for key in grouped.keys():
		var entry: Dictionary = grouped[key]
		var items: Array = entry["items"]
		if items.is_empty():
			continue
		var owner_type: int = int(entry["owner"])
		var role: String = str(entry["role"])
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = false
		multimesh.use_custom_data = false
		multimesh.mesh = _meshes[role]
		multimesh.instance_count = items.size()
		var instance := MultiMeshInstance3D.new()
		instance.name = "CityParts_%d_%s" % [owner_type, role]
		instance.multimesh = multimesh
		instance.material_override = (_materials[owner_type] as Dictionary)[role]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		_batch_nodes[key] = {"node": instance, "mm": multimesh}
		for i in items.size():
			var item: Dictionary = items[i]
			var b: Dictionary = item["building"]
			var base_xf: Transform3D = item["base"]
			(b["slots"] as Array).append({"key": key, "index": i, "base": base_xf})
			var s: float = _current_building_scale(b)
			multimesh.set_instance_transform(i, _scaled_part_xform(base_xf, b["ground"], s))

func _append_building_parts(grouped: Dictionary, list: Array) -> void:
	for b in list:
		var owner_type: int = int(b["owner"])
		for part in b["parts"]:
			var role: String = str(part["role"])
			var key := "%d|%s" % [owner_type, role]
			if not grouped.has(key):
				grouped[key] = {"owner": owner_type, "role": role, "items": []}
			(grouped[key] as Dictionary)["items"].append({"building": b, "base": part["xform"]})

func _scaled_part_xform(base_xf: Transform3D, ground: Vector3, s: float) -> Transform3D:
	var scaled := maxf(s, MIN_ANIM_SCALE)
	var new_origin: Vector3 = ground + (base_xf.origin - ground) * scaled
	var new_basis: Basis = base_xf.basis.scaled(Vector3.ONE * scaled)
	return Transform3D(new_basis, new_origin)

func _current_building_scale(b: Dictionary) -> float:
	var state: String = str(b.get("state", "static"))
	if state == "growing":
		var t: float = clampf((float(b.get("elapsed", 0.0)) - float(b.get("delay", 0.0))) / maxf(float(b.get("duration", GROW_DURATION)), 0.001), 0.0, 1.0)
		if t <= 0.0:
			return MIN_ANIM_SCALE
		return maxf(MIN_ANIM_SCALE, _ease_out_back(t))
	if state == "fading":
		var inv: float = 1.0 - clampf(float(b.get("fade", 0.0)), 0.0, 1.0)
		return maxf(MIN_ANIM_SCALE, float(b.get("start_scale", 1.0)) * inv * inv)
	return 1.0

func _apply_building_scale(b: Dictionary, s: float) -> void:
	if not b.has("slots"):
		return
	var ground: Vector3 = b["ground"]
	for slot in b["slots"]:
		var key: String = str(slot["key"])
		if not _batch_nodes.has(key):
			continue
		var mm: MultiMesh = _batch_nodes[key]["mm"]
		var base_xf: Transform3D = slot["base"]
		mm.set_instance_transform(int(slot["index"]), _scaled_part_xform(base_xf, ground, s))

static func _ease_out_back(t: float) -> float:
	var u: float = t - 1.0
	return 1.0 + 2.2 * u * u * u + 1.2 * u * u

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
		TYPE_SPECIAL_BARRACKS:
			return 3.3
		TYPE_SPECIAL_BALLISTA:
			return 2.7
		TYPE_SPECIAL_MINT:
			return 3.4
		TYPE_SPECIAL_WORKSHOP:
			return 3.1
		TYPE_SPECIAL_CITADEL:
			return 3.6
		_:
			return MIN_BUILDING_DISTANCE

func _choose_type(rng: RandomNumberGenerator, population: int, town_hall: bool, windmill: bool, market: bool, inradius: float = 999.0, size_mul: float = 1.0) -> int:
	# Cramped/thin regions prefer compact houses and wells so the expected
	# number of buildings actually fits inside the enclosed land.
	if inradius < 1.75 or size_mul < 0.62:
		var compact_roll := rng.randf()
		if compact_roll < 0.55:
			return TYPE_WOOD_HOUSE
		if compact_roll < 0.82:
			return TYPE_STONE_HOUSE
		return TYPE_WELL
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

func _add_building(point: Vector2, rng: RandomNumberGenerator, building_type: int, owner_type: int, size_mul: float, parts: Array) -> void:
	var rotation_y: float = float(rng.randi_range(0, 3)) * (PI * 0.5)
	var root_basis: Basis = Basis(Vector3.UP, rotation_y).scaled(Vector3.ONE * maxf(size_mul, MIN_BUILD_SCALE))
	var root := Transform3D(root_basis, Vector3(point.x, 0.0, point.y))
	var scale_variation: float = rng.randf_range(0.9, 1.12)

	match building_type:
		TYPE_WOOD_HOUSE:
			var wall_h := 0.72 * BUILDING_SCALE
			_add_part(root, "wall_wood", Vector3(0, wall_h * 0.5, 0), scale_variation, parts)
			_add_part(root, "roof_house", Vector3(0, wall_h + 0.62 * BUILDING_SCALE * 0.5, 0), scale_variation, parts)
			_add_door_and_windows(root, Vector3(1.0, 0, 0), wall_h, 0.72, parts)
			if rng.randf() < 0.35:
				_add_part(root, "chimney", Vector3(0.3, wall_h + 0.3, -0.2), 1.0, parts)
		TYPE_STONE_HOUSE:
			var wall_h := 0.66 * BUILDING_SCALE
			_add_part(root, "wall_stone", Vector3(0, wall_h * 0.5, 0), scale_variation, parts)
			_add_part(root, "roof_house", Vector3(0, wall_h + 0.62 * BUILDING_SCALE * 0.5, 0), scale_variation, parts)
			_add_door_and_windows(root, Vector3(1.0, 0, 0), wall_h, 0.74, parts)
		TYPE_TOWN_HALL:
			var wall_h := 0.9 * BUILDING_SCALE
			_add_part(root, "hall_wall", Vector3(0, wall_h * 0.5, 0), 1.0, parts)
			_add_part(root, "roof_hall", Vector3(0, wall_h + 0.85 * BUILDING_SCALE * 0.5, 0), 1.0, parts)
			_add_part(root, "tower_wall", Vector3(1.15, 1.3 * BUILDING_SCALE * 0.5, 1.15), 0.85, parts)
			_add_part(root, "roof_tower", Vector3(1.15, 1.3 * BUILDING_SCALE * 0.85 + 0.9 * BUILDING_SCALE * 0.5, 1.15), 0.85, parts)
			_add_door_and_windows(root, Vector3(1.0, 0, 0), wall_h, 1.2, parts)
		TYPE_MARKET:
			var base_h := 0.18 * BUILDING_SCALE
			var post_h := 1.0 * BUILDING_SCALE
			_add_part(root, "market_base", Vector3(0, base_h * 0.5, 0), 1.0, parts)
			for corner in [Vector3(-0.48, 0, -0.38), Vector3(0.48, 0, -0.38), Vector3(-0.48, 0, 0.38), Vector3(0.48, 0, 0.38)]:
				_add_part(root, "market_post", Vector3(corner.x * BUILDING_SCALE, post_h * 0.5, corner.z * BUILDING_SCALE), 1.0, parts)
			_add_part(root, "market_awning", Vector3(0, post_h + 0.24 * BUILDING_SCALE * 0.5, 0), 1.0, parts)
			if rng.randf() < 0.6:
				_add_part(root, "barrel", Vector3(-0.25, 0.13 * BUILDING_SCALE, 0.15), 1.0, parts)
		TYPE_FARM:
			_add_part(root, "farm_soil", Vector3(0, 0.076, 0), 1.0, parts)
			for row in 4:
				var x := (-0.6 + row * 0.4) * BUILDING_SCALE
				for patch in 3:
					var z := (-0.6 + patch * 0.6) * BUILDING_SCALE
					_add_part(root, "farm_crop_row", Vector3(x, 0.2, z), 1.0, parts)
			for corner in [Vector3(-1.4, 0, -1.1), Vector3(1.4, 0, -1.1), Vector3(-1.4, 0, 1.1), Vector3(1.4, 0, 1.1)]:
				_add_part(root, "farm_fence_post", Vector3(corner.x, 0.19, corner.z), 1.0, parts)
		TYPE_WELL:
			var base_h := 0.36 * BUILDING_SCALE
			var post_h := 0.7 * BUILDING_SCALE
			_add_part(root, "well_base", Vector3(0, base_h * 0.5, 0), 1.0, parts)
			_add_part(root, "well_post", Vector3(0.3 * BUILDING_SCALE, post_h * 0.5, 0), 1.0, parts)
			_add_part(root, "well_post", Vector3(-0.3 * BUILDING_SCALE, post_h * 0.5, 0), 1.0, parts)
			_add_part(root, "well_roof", Vector3(0, post_h + 0.3 * BUILDING_SCALE * 0.5, 0), 1.0, parts)
		TYPE_WINDMILL:
			var tower_h := 1.3 * BUILDING_SCALE
			_add_part(root, "windmill_tower", Vector3(0, tower_h * 0.5, 0), 1.0, parts)
			_add_part(root, "windmill_roof", Vector3(0, tower_h + 0.55 * BUILDING_SCALE * 0.5, 0), 1.0, parts)
			_add_windmill_blades(root, tower_h, parts)
		TYPE_SPECIAL_BARRACKS:
			_add_barracks_model(root, rng, parts)
		TYPE_SPECIAL_BALLISTA:
			_add_ballista_keep_model(root, rng, parts)
		TYPE_SPECIAL_MINT:
			_add_royal_mint_model(root, rng, parts)
		TYPE_SPECIAL_WORKSHOP:
			_add_siege_workshop_model(root, rng, parts)
		TYPE_SPECIAL_CITADEL:
			_add_citadel_model(root, rng, parts)

# --- Royal Building models --------------------------------------------------

func _add_barracks_model(root: Transform3D, rng: RandomNumberGenerator, parts: Array) -> void:
	var bs := BUILDING_SCALE
	var wall_h := 0.62 * bs
	_add_part(root, "sp_wall_long", Vector3(0, wall_h * 0.5, 0), 1.0, parts)
	_add_part(root, "sp_roof_red", Vector3(0, wall_h + 0.55 * bs * 0.5, 0), 1.0, parts)
	_add_door_and_windows(root, Vector3(0, 0, 1), wall_h, 0.51 * bs, parts)
	for side in [-1.0, 1.0]:
		_add_part(root, "sp_banner_pole", Vector3(side * 0.92 * bs, 0.72 * bs, 0.46 * bs), 1.0, parts)
		_add_part(root, "sp_banner_flag", Vector3(side * 1.12 * bs, 1.13 * bs, 0.46 * bs), 1.0, parts)
		_add_rotated_part(root, "sp_sword_steel", Vector3(side * 0.62 * bs, 0.42 * bs, 0.62 * bs), Vector3(0.0, 0.0, side * 0.55), 1.0, parts)
		_add_rotated_part(root, "sp_sword_steel", Vector3(side * 0.62 * bs, 0.42 * bs, 0.62 * bs), Vector3(0.0, 0.0, side * -0.55), 1.0, parts)
	if rng.randf() < 0.6:
		_add_part(root, "crate", Vector3(-0.55 * bs, 0.12 * bs, -0.58 * bs), 1.0, parts)

func _add_ballista_keep_model(root: Transform3D, rng: RandomNumberGenerator, parts: Array) -> void:
	var bs := BUILDING_SCALE
	var wall_h := 1.35 * bs
	_add_part(root, "sp_keep_wall", Vector3(0, wall_h * 0.5, 0), 1.0, parts)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_part(root, "sp_crenel", Vector3(sx * 0.31 * bs, wall_h + 0.06 * bs, sz * 0.31 * bs), 1.0, parts)
	_add_part(root, "door", Vector3(0, 0.21 * bs, 0.43 * bs), 1.0, parts)
	_add_part(root, "window", Vector3(0, 0.8 * bs, 0.43 * bs), 1.0, parts)
	_add_part(root, "sp_ballista_post", Vector3(0, wall_h + 0.25 * bs, 0), 1.0, parts)
	_add_rotated_part(root, "sp_ballista_arm", Vector3(0, wall_h + 0.5 * bs, 0), Vector3(0.0, 0.5, 0.0), 1.0, parts)
	_add_rotated_part(root, "sp_ballista_arm", Vector3(0, wall_h + 0.5 * bs, 0), Vector3(0.0, -0.5, 0.0), 1.0, parts)
	_add_part(root, "sp_bolt", Vector3(0, wall_h + 0.5 * bs, 0.35 * bs), 1.0, parts)
	_add_part(root, "sp_banner_pole", Vector3(0.56 * bs, 0.85 * bs, 0.0), 1.0, parts)
	_add_part(root, "sp_banner_flag", Vector3(0.77 * bs, 1.28 * bs, 0.0), 1.0, parts)
	if rng.randf() < 0.5:
		_add_part(root, "barrel", Vector3(-0.5 * bs, 0.13 * bs, 0.55 * bs), 1.0, parts)

func _add_royal_mint_model(root: Transform3D, rng: RandomNumberGenerator, parts: Array) -> void:
	var bs := BUILDING_SCALE
	var base_h := 0.26 * bs
	var wall_h := 0.62 * bs
	_add_part(root, "sp_mint_base", Vector3(0, base_h * 0.5, 0), 1.0, parts)
	_add_part(root, "sp_wall_long", Vector3(0, base_h + wall_h * 0.5, 0), 1.0, parts)
	for i in 4:
		var px: float = (-0.72 + float(i) * 0.48) * bs
		_add_part(root, "sp_pillar_gold", Vector3(px, base_h + 0.39 * bs, 0.53 * bs), 1.0, parts)
	_add_part(root, "sp_roof_purple", Vector3(0, base_h + wall_h + 0.55 * bs * 0.5, 0), 1.0, parts)
	_add_part(root, "sp_dome_gold", Vector3(0, base_h + wall_h + 0.55 * bs + 0.18 * bs, 0), 1.0, parts)
	_add_rotated_part(root, "sp_coin_gold", Vector3(0, base_h + wall_h * 0.58, 0.52 * bs), Vector3(PI * 0.5, 0.0, 0.0), 2.2, parts)
	for side in [-1.0, 1.0]:
		_add_part(root, "sp_coin_gold", Vector3(side * 0.8 * bs, base_h + 0.035 * bs, 0.55 * bs), 1.0, parts)
		_add_part(root, "sp_coin_gold", Vector3(side * 0.8 * bs, base_h + 0.105 * bs, 0.55 * bs), 1.0, parts)
		_add_part(root, "sp_coin_gold", Vector3(side * 0.8 * bs, base_h + 0.175 * bs, 0.55 * bs), 1.0, parts)
	if rng.randf() < 0.5:
		_add_part(root, "crate", Vector3(-0.74 * bs, 0.12 * bs, -0.52 * bs), 1.0, parts)

func _add_siege_workshop_model(root: Transform3D, rng: RandomNumberGenerator, parts: Array) -> void:
	var bs := BUILDING_SCALE
	var wall_h := 0.58 * bs
	_add_part(root, "sp_timber_wall", Vector3(0, wall_h * 0.5, 0), 1.0, parts)
	_add_part(root, "sp_roof_orange", Vector3(0, wall_h + 0.55 * bs * 0.5, 0), 1.0, parts)
	_add_door_and_windows(root, Vector3(0, 0, 1), wall_h, 0.47 * bs, parts)
	for side in [-1.0, 1.0]:
		_add_rotated_part(root, "sp_wheel_iron", Vector3(side * 0.94 * bs, 0.48 * bs, 0.0), Vector3(0.0, 0.0, PI * 0.5), 1.0, parts)
	_add_part(root, "chimney", Vector3(0.55 * bs, wall_h + 0.3 * bs, -0.25 * bs), 1.0, parts)
	_add_part(root, "sp_anvil_iron", Vector3(-0.38 * bs, 0.1 * bs, 0.74 * bs), 1.0, parts)
	_add_part(root, "crate", Vector3(-0.78 * bs, 0.12 * bs, 0.62 * bs), 1.0, parts)
	_add_part(root, "barrel", Vector3(0.78 * bs, 0.13 * bs, 0.64 * bs), 1.0, parts)
	if rng.randf() < 0.5:
		_add_rotated_part(root, "sp_ballista_arm", Vector3(0.7 * bs, 0.82 * bs, 0.3 * bs), Vector3(0.0, 0.4, 0.55), 1.0, parts)

func _add_citadel_model(root: Transform3D, rng: RandomNumberGenerator, parts: Array) -> void:
	var bs := BUILDING_SCALE
	var wall_h := 0.95 * bs
	var tower_h := 1.55 * bs
	_add_part(root, "sp_citadel_wall", Vector3(0, wall_h * 0.5, 0), 1.0, parts)
	_add_part(root, "sp_gate_wood", Vector3(0, 0.32 * bs, 0.485 * bs), 1.0, parts)
	for side in [-1.0, 1.0]:
		_add_part(root, "sp_tower_tall", Vector3(side * 0.68 * bs, tower_h * 0.5, 0.0), 1.0, parts)
		_add_part(root, "sp_roof_slate", Vector3(side * 0.68 * bs, tower_h + 0.24 * bs, 0.0), 1.0, parts)
		_add_part(root, "sp_banner_pole", Vector3(side * 0.28 * bs, wall_h + 0.42 * bs, 0.36 * bs), 1.0, parts)
		_add_part(root, "sp_banner_flag", Vector3(side * 0.28 * bs + side * 0.2 * bs, wall_h + 0.82 * bs, 0.36 * bs), 1.0, parts)
	if rng.randf() < 0.6:
		_add_part(root, "sp_crenel", Vector3(0.0, wall_h + 0.06 * bs, 0.36 * bs), 1.0, parts)

func _add_rotated_part(root: Transform3D, role: String, offset: Vector3, rotation: Vector3, scale_factor: float, parts: Array) -> void:
	var basis := Basis.from_euler(rotation).scaled(Vector3.ONE * scale_factor)
	_record_part(role, root * Transform3D(basis, offset), parts)

func _add_part(root: Transform3D, role: String, offset: Vector3, scale_factor: float, parts: Array) -> void:
	_record_part(role, root * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_factor), offset), parts)

func _record_part(role: String, xform: Transform3D, parts: Array) -> void:
	parts.append({"role": role, "xform": xform})

func _add_door_and_windows(root: Transform3D, forward: Vector3, wall_height: float, wall_offset: float, parts: Array) -> void:
	var offset := forward * wall_offset
	_add_part(root, "door", Vector3(offset.x, 0.42 * BUILDING_SCALE * 0.5, offset.z), 1.0, parts)
	var side := Vector3(forward.z, 0, -forward.x) * 0.32
	_add_part(root, "window", Vector3(offset.x + side.x, wall_height * 0.62, offset.z + side.z), 1.0, parts)
	_add_part(root, "window", Vector3(offset.x - side.x, wall_height * 0.62, offset.z - side.z), 1.0, parts)

func _add_windmill_blades(root: Transform3D, tower_h: float, parts: Array) -> void:
	var hub_pos := Vector3(0, tower_h * 0.78, 0.42 * BUILDING_SCALE)
	var hub_base := root * Transform3D(Basis.IDENTITY, hub_pos)
	_record_part("windmill_hub", hub_base * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), parts)
	for i in 4:
		var arm := hub_base * Transform3D(Basis(Vector3.BACK, i * PI * 0.5), Vector3.ZERO)
		_record_part("windmill_blade", arm * Transform3D(Basis.IDENTITY, Vector3(0, 0.42 * BUILDING_SCALE, 0)), parts)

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
