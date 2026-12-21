extends Node3D
## Shared gameplay controller for EVERY campaign level.
##
## There is a single level scene (scenes/levels/level.tscn). What makes one
## level different from another is only its LevelLayout resource
## (resources/levels/level_XX.tres): map size, tower list, optional balance
## override, tutorial flag and scenery seed. CampaignManager tells this
## controller which level is being played.
##
## HUD, tutorial and result screen are separate scenes instanced under UI,
## so their look is edited once for all levels. Game rules stay in the
## systems; this script only wires them together and translates player
## input into the same dispatch command the AI uses.

const TowerData := preload("res://scripts/towers/tower_data.gd")
const TowerViewScene := preload("res://scenes/towers/tower.tscn")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")
const EnemyAIScript := preload("res://scripts/ai/enemy_ai.gd")
const LevelLayoutScript := preload("res://scripts/levels/level_layout.gd")
const RoyalBuildings := preload("res://scripts/campaign/royal_buildings.gd")
const IronwallAbilities := preload("res://scripts/campaign/ironwall_abilities.gd")
const TowerAbilityPanelScript := preload("res://scripts/ui/tower_ability_panel.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")
## Every AI-controlled faction. ENEMY2 only appears in levels 7+; the two
## enemies are hostile to the player and to each other (free-for-all).
const ENEMY_OWNERS: Array[int] = [TowerData.Owner.ENEMY, TowerData.Owner.ENEMY2]

## Used when the scene is run directly from the editor (F6) or the campaign
## has no layout for the current level id.
const FALLBACK_LAYOUT_PATH := "res://resources/levels/level_01.tres"

@onready var _board: Node3D = $MapBoard
@onready var _camera: Camera3D = $MapCamera
@onready var _tower_manager: Node = $TowerManager
@onready var _army_manager: Node = $ArmyManager
@onready var _territory: Node3D = $Territory
@onready var _city: Node3D = $Buildings
@onready var _scenery: Node3D = $Scenery
@onready var _ai: Node = $EnemyAI
@onready var _tower_root: Node3D = $Towers
@onready var _hud: Control = $UI/HUD
@onready var _tutorial: Control = $UI/Tutorial
@onready var _result_screen: Control = $UI/ResultScreen

var _layout: Resource
var _level_id := 1
var _tower_views: Dictionary = {}
var _drag_source := -1
var _drag_target := -1
var _game_over := false
var _player_captures := 0
var _difficulty: int = DifficultyPresets.Level.NORMAL
var _enemy_production_multiplier := 1.0
var _current_player_production_rate := 1.0
## One AI controller per enemy faction present in the layout.
var _ais: Array = []
## True when the layout starts with two enemy factions (levels 7+).
var _multi_enemy := false
## Crown Hunt state (only used when the layout objective is CROWN_HUNT).
var _crown_mode := false
var _crown_tower_id := -1
var _crown_hold_seconds := 15.0
var _crown_hold_time := 0.0
var _crown_hud_accum := 0.0
## Single-player: which owner currently holds the crown (timer resets when it
## changes; both the player and the AI can win by filling the timer).
var _crown_single_holder: int = TowerData.Owner.NEUTRAL
## Ironwall Siege state (only used by IRONWALL_SIEGE layouts).
var _ironwall_mode := false
var _citadel_tower_id := -1
var _camp_tower_id := -1
var _citadel_hold_seconds := 9.0
var _player_hold_time := 0.0
var _enemy_hold_time := 0.0
var _ironwall_hud_accum := 0.0
var _snapshot_accum := 0.0
var _ironwall_layer_names: Array = []
var _restoring_snapshot := false
var _ad_in_progress := false
const IRONWALL_SNAPSHOT_INTERVAL := 2.5
## Ironwall Siege Royal Buildings keep their standard scaling now that tower
## capacity/production defaults match other modes: Citadel adds +1 storage per
## level and Ballista strikes for its level in soldiers. Vault / War Drum /
## Signal Spire remain reclaimable battlefield relics.
const IRONWALL_CITADEL_CAPACITY_PER_LEVEL := 1
const IRONWALL_BALLISTA_DAMAGE_PER_LEVEL := 1
const IRONWALL_DRUM_PRODUCTION_BONUS := 0.5
const IRONWALL_SIGNAL_MARCH_BONUS := 0.5
const IRONWALL_VAULT_CAPACITY_MULT := 2.0
## Ironwall maps are tall and carry a top HUD margin; opening 15% closer keeps
## the whole tower layout readable on phones while still fitting top-to-bottom.
const IRONWALL_START_ZOOM := 1.15
const MAP_PAN_THRESHOLD := 7.0
const MAP_TAP_MAX_DISTANCE := 18.0
var _press_screen_pos := Vector2.ZERO
var _left_press_active := false
var _panning := false
var _pan_button := 0
var _pan_grab_world := Vector2.ZERO
var _touch_points: Dictionary = {}
var _multi_touch := false
var _pinch_last_dist := 0.0
var _pinch_last_mid := Vector2.ZERO
## Ironwall per-tower abilities (Arrow Volley / Reinforce / Capacity), the
## battle-gold economy and enemy AI ability spending.
var _tower_abilities: Dictionary = {}
var _ability_timer: Timer = null
var _ability_panel: PanelContainer = null
var _ability_tower_id := -1
var _ability_arrow_budget := 0
var _ability_text_budget := 0
var _hud_dirty := false
var _hud_flush_accum := 0.0
## Ironwall battle gold economy: player earns gold from owned Gold Mines and
## falls back to wallet coins for ability purchases. Each AI faction (ENEMY and
## ENEMY2) keeps its own battle-gold pool and upgrades only its own towers.
const AI_ABILITY_PURCHASE_INTERVAL := 1.0
const REINFORCE_PENDING_CAP := 32
var _player_gold := 0.0
var _ai_golds: Dictionary = {}
var _enemy_tower_abilities: Dictionary = {}
var _ai_ability_accum := 0.0
## Rewarded-ad attempt state (local defense-in-depth). Source of truth for
## "one reward per attempt" is RewardedAdsManager, but we also guard locally.
var _ad_attempt_id := ""
var _ad_reward_applied := false
## Audio bookkeeping only (never read by game rules): last known owner per
## tower and the player's city count, used to pick capture / lost / city
## sounds, plus the frame of the last capture sound so the combat hit that
## TowerManager emits right after a capture does not double it.
var _known_owners: Dictionary = {}
var _player_city_count := 0
var _capture_sound_frame := -1

# --- Online 1v1 state (host-authoritative, relayed by MultiplayerManager) ---
const MP_SNAPSHOT_INTERVAL := 0.1
var _mp_active := false
var _mp_host := false
var _mp_local_owner: int = TowerData.Owner.PLAYER
var _mp_remote_owner: int = TowerData.Owner.ENEMY
var _mp_map_id := 1
var _mp_mode := "conquest"
var _mp_snapshot_accum := 0.0
var _mp_peer_gone_handled := false
var _mp_crown_last_owner := -1
var _production_rates: Dictionary = {}
## Royal Buildings: Ballista strike damage at level start and its timer.
var _royal_strike_level := 0
var _royal_strike_timer: Timer = null

func _ready() -> void:
	_mp_active = has_node("/root/MultiplayerManager") and MultiplayerManager.is_in_match()
	if _mp_active:
		_mp_host = MultiplayerManager.is_host()
		_mp_map_id = MultiplayerManager.get_map_id()
		_mp_mode = MultiplayerManager.get_mode()
		_mp_local_owner = TowerData.Owner.PLAYER if _mp_host else TowerData.Owner.ENEMY
		_mp_remote_owner = TowerData.Owner.ENEMY if _mp_host else TowerData.Owner.PLAYER
	_layout = _load_layout()
	_apply_layout()
	_army_manager.setup(_tower_manager)
	_refresh_player_march_speed()
	if _mp_active:
		_setup_multiplayer_scene()
	else:
		_setup_ais()
	var towers: Array = _tower_manager.get_towers()
	_territory.build(towers)
	_spawn_tower_views()
	_city.build(_territory, towers, _royal_city_types(), _ironwall_mode, _tower_manager.get_walls())
	_scenery.build(_territory, towers)

	_tower_manager.soldier_count_changed.connect(_on_soldier_count_changed)
	_tower_manager.capacity_changed.connect(_on_capacity_changed)
	_tower_manager.tower_captured.connect(_on_tower_captured)
	_tower_manager.combat_occurred.connect(_on_combat_occurred)
	_territory.territory_updated.connect(_on_territory_updated)

	_hud.back_pressed.connect(_on_back_pressed)
	_hud.ad_reward_pressed.connect(_on_ad_reward_pressed)
	_hud.zoom_in_pressed.connect(_on_zoom_in_pressed)
	_hud.zoom_out_pressed.connect(_on_zoom_out_pressed)
	_hud.zoom_reset_pressed.connect(_on_zoom_reset_pressed)
	_camera.zoom_changed.connect(_on_camera_zoom_changed)
	_on_camera_zoom_changed(_camera.get_zoom(), _camera.get_min_zoom(), _camera.get_max_zoom())
	_result_screen.retry_pressed.connect(_on_retry_pressed)
	_result_screen.campaign_pressed.connect(_on_back_pressed)
	_tutorial.highlight_requested.connect(_on_tutorial_highlight)
	if _mp_active:
		_hud.set_ad_button_state("", true, false)
		_setup_multiplayer_hooks()
	else:
		_setup_rewarded_ads()

	for tower in towers:
		_known_owners[tower.id] = tower.owner_type
	_player_city_count = int(_territory.get_owner_city_count(_local_owner_type()))
	AudioManager.play_music(&"gameplay")

	_apply_difficulty()
	_setup_royal_buildings()
	if _ironwall_mode and not _mp_active:
		_restore_ironwall_snapshot_if_any()
	_recalculate_capacities()
	_update_hud()
	_setup_crown_hunt()
	if _crown_mode and not _mp_active:
		_hud.set_back_label("Crown Hunt")
	if _ironwall_mode and not _mp_active:
		_setup_ironwall_siege()
		_hud.set_back_label("Ironwall Siege")
	if _layout.show_tutorial:
		_tutorial.begin(CampaignManager.get_tutorial_step(), CampaignManager.is_tutorial_skipped())

## The scene's EnemyAI plays ENEMY. If the layout also has ENEMY2 towers a
## second controller is created for that faction with the same rules.
func _setup_ais() -> void:
	_ai.owner_id = TowerData.Owner.ENEMY
	_ais = [_ai]
	_multi_enemy = false
	for tower in _tower_manager.get_towers():
		if tower.owner_type == TowerData.Owner.ENEMY2:
			_multi_enemy = true
			break
	if _multi_enemy:
		var ai2: Node = EnemyAIScript.new()
		ai2.name = "EnemyAI2"
		ai2.owner_id = TowerData.Owner.ENEMY2
		add_child(ai2)
		_ais.append(ai2)
	for ai in _ais:
		ai.setup(_tower_manager)
	_army_manager.set_ai_faction_count(maxi(1, _ais.size()))

func _setup_multiplayer_scene() -> void:
	# Two human players only: no AI, no local production/combat on the guest.
	_ais = []
	_multi_enemy = false
	_army_manager.set_multiplayer_mode(true)
	_ai.process_mode = Node.PROCESS_MODE_DISABLED
	if not _mp_host:
		_tower_manager.set_production_enabled(false)
		_army_manager.set_visual_only(true)

func _setup_multiplayer_hooks() -> void:
	MultiplayerManager.network_message.connect(_on_mp_network_message)
	MultiplayerManager.peer_left.connect(_on_mp_peer_left)
	MultiplayerManager.disconnected.connect(_on_mp_disconnected)
	if _mp_host:
		_tower_manager.dispatch_requested.connect(_on_mp_dispatch_requested)

func _mp_disconnect_hooks() -> void:
	if has_node("/root/MultiplayerManager"):
		_disconnect_mp_signal("network_message", Callable(self, "_on_mp_network_message"))
		_disconnect_mp_signal("peer_left", Callable(self, "_on_mp_peer_left"))
		_disconnect_mp_signal("disconnected", Callable(self, "_on_mp_disconnected"))
	if _tower_manager != null and is_instance_valid(_tower_manager):
		var cb := Callable(self, "_on_mp_dispatch_requested")
		if _tower_manager.dispatch_requested.is_connected(cb):
			_tower_manager.dispatch_requested.disconnect(cb)

func _disconnect_mp_signal(signal_name: String, callable: Callable) -> void:
	if MultiplayerManager.has_signal(signal_name) and MultiplayerManager.is_connected(signal_name, callable):
		MultiplayerManager.disconnect(signal_name, callable)

func _local_owner_type() -> int:
	return _mp_local_owner if _mp_active else TowerData.Owner.PLAYER

# --- Level data ----------------------------------------------------------

func _load_layout() -> Resource:
	_crown_mode = false
	_ironwall_mode = false
	if _mp_active:
		_level_id = _mp_map_id
		var mp_path: String = MultiplayerManager.get_map_layout_path()
		var mp_layout: Resource = load(mp_path)
		if mp_layout == null:
			push_error("Level: could not load multiplayer map %s" % mp_path)
			mp_layout = load(FALLBACK_LAYOUT_PATH)
		_crown_mode = _mp_mode == "crown" and _is_crown_layout(mp_layout)
		return mp_layout
	if CampaignManager.is_ironwall_mode():
		_level_id = CampaignManager.get_current_ironwall_id()
		var path: String = FALLBACK_LAYOUT_PATH
		var ironwall_level = CampaignManager.get_ironwall_level(_level_id)
		if ironwall_level != null and not ironwall_level.layout_path.is_empty():
			path = ironwall_level.layout_path
		var ironwall_layout: Resource = load(path)
		if ironwall_layout == null:
			push_error("Level: could not load Ironwall Siege layout %s, falling back to Level 1" % path)
			_level_id = 1
			ironwall_layout = load(FALLBACK_LAYOUT_PATH)
		_ironwall_mode = _is_ironwall_layout(ironwall_layout)
		return ironwall_layout
	if CampaignManager.is_crown_mode():
		_level_id = CampaignManager.get_current_crown_id()
		var path: String = FALLBACK_LAYOUT_PATH
		var crown_level = CampaignManager.get_crown_level(_level_id)
		if crown_level != null and not crown_level.layout_path.is_empty():
			path = crown_level.layout_path
		var crown_layout: Resource = load(path)
		if crown_layout == null:
			push_error("Level: could not load Crown Hunt layout %s, falling back to Level 1" % path)
			_level_id = 1
			crown_layout = load(FALLBACK_LAYOUT_PATH)
		_crown_mode = _is_crown_layout(crown_layout)
		return crown_layout
	_level_id = CampaignManager.get_current_level_id()
	var path: String = FALLBACK_LAYOUT_PATH
	var level = CampaignManager.get_level(_level_id)
	if level != null and not level.layout_path.is_empty():
		path = level.layout_path
	else:
		_level_id = 1
	var layout: Resource = load(path)
	if layout == null and path != FALLBACK_LAYOUT_PATH:
		push_error("Level: could not load layout %s, falling back to Level 1" % path)
		_level_id = 1
		layout = load(FALLBACK_LAYOUT_PATH)
	_crown_mode = _is_crown_layout(layout)
	_ironwall_mode = _is_ironwall_layout(layout)
	return layout

func _is_crown_layout(layout: Resource) -> bool:
	if layout == null or not layout.has_method("is_crown_hunt"):
		return false
	return bool(layout.call("is_crown_hunt"))

func _is_ironwall_layout(layout: Resource) -> bool:
	if layout == null or not layout.has_method("is_ironwall_siege"):
		return false
	return bool(layout.call("is_ironwall_siege"))

## Pushes the layout into every system that depends on the map: board,
## camera framing, territory bounds, scenery, and the tower list.
func _apply_layout() -> void:
	var map_size: Vector2 = _layout.map_size
	_board.build(map_size, _ironwall_mode, _layout)
	# Ironwall Siege maps are taller; give the top HUD layer tracker its own
	# water margin so the enemy Citadel and rear gate keep stay visible.
	var camera_size: Vector2 = map_size + Vector2.ONE
	var camera_center := Vector2.ZERO
	if _ironwall_mode:
		var top_margin: float = 5.5 + maxf(0.0, map_size.y - 32.0) * 0.27
		camera_size.y += top_margin
		camera_center = Vector2(0.0, -top_margin * 0.5)
	var start_zoom: float = IRONWALL_START_ZOOM if _ironwall_mode else 1.0
	var zoom_value: Variant = _layout.get("map_camera_zoom")
	if typeof(zoom_value) == TYPE_FLOAT or typeof(zoom_value) == TYPE_INT:
		if float(zoom_value) > 0.0:
			start_zoom = float(zoom_value)
	_camera.configure(camera_size, camera_center, start_zoom)
	_territory.map_half_width = map_size.x * 0.5
	_territory.map_half_depth = map_size.y * 0.5
	_scenery.configure(map_size * 0.5 - Vector2(0.5, 0.5), int(_layout.scenery_seed), int(_layout.scenery_count), _layout)
	_tower_manager.load_layout(_layout)
	_army_manager.configure_from_config(_tower_manager.config)
	_board.build_walls(_tower_manager.get_walls())

func _spawn_tower_views() -> void:
	for data in _tower_manager.get_towers():
		var view := TowerViewScene.instantiate()
		_tower_root.add_child(view)
		view.setup(data)
		_tower_views[data.id] = view

# --- Player input: drag from owned tower to any other tower -------------

func _handle_map_tap(screen_position: Vector2) -> void:
	_hide_tower_ability_panel()
	var tower_id := _tower_at_screen(screen_position)
	if tower_id != -1:
		var tapped = _tower_manager.get_tower(tower_id)
		if _is_tower_abilities_enabled() and tapped != null and tapped.owner_type == TowerData.Owner.PLAYER:
			_show_tower_ability_panel(tower_id)
		else:
			_show_tower_tooltip(tower_id)
		return
	var heroes: Array = _city.get_royal_showcase_buildings()
	var best_entry: Dictionary = {}
	var best_dist := INF
	for entry in heroes:
		var wp: Vector3 = entry["world_position"]
		var center_screen := _camera.unproject_position(wp + Vector3(0.0, 0.9, 0.0))
		var d: float = center_screen.distance_to(screen_position)
		var unit: float = _camera.unproject_position(wp + Vector3(1.0, 0.9, 0.0)).distance_to(center_screen)
		var hit_r: float = maxf(34.0, unit * float(entry.get("radius", 1.3)) * 1.15)
		if d <= hit_r and d < best_dist:
			best_dist = d
			best_entry = entry
	if not best_entry.is_empty():
		_show_royal_building_tooltip(best_entry)
		return
	_hud.hide_map_tooltip()

func _show_tower_tooltip(tower_id: int) -> void:
	var tower = _tower_manager.get_tower(tower_id)
	if tower == null:
		return
	var role: int = int(tower.role)
	var owner_type: int = int(tower.owner_type)
	var title := _tower_role_title(role)
	if owner_type == TowerData.Owner.PLAYER:
		title += " — Yours"
	elif owner_type == TowerData.Owner.NEUTRAL:
		title += " — Neutral"
	elif owner_type == TowerData.Owner.ENEMY2:
		title += " — Rival"
	else:
		title += " — Enemy"
	var lines: Array = []
	lines.append("Soldiers: %d / %d" % [int(tower.soldier_count), int(tower.max_capacity)])
	if owner_type == TowerData.Owner.PLAYER:
		lines.append("Production: %.2f soldiers/s" % float(tower.production_rate))
	var accent: Color = TeamColors.for_owner(owner_type)
	match role:
		TowerData.Role.GATE:
			var layer_name := "Wall"
			if tower.layer_index >= 1 and tower.layer_index <= _ironwall_layer_names.size():
				layer_name = str(_ironwall_layer_names[tower.layer_index - 1])
			lines.append("%s gate keep" % layer_name)
			lines.append("Capture to open this wall layer")
			accent = Color(0.92, 0.72, 0.36)
		TowerData.Role.WALL_TOWER:
			lines.append("Flank tower — gives territory & production")
			accent = Color(0.78, 0.7, 0.55)
		TowerData.Role.VAULT:
			lines.append("Royal Vault Relic: ALL tower capacity x2")
			if owner_type == TowerData.Owner.PLAYER:
				lines.append("ACTIVE: capacity x%d" % int(round(_ironwall_capacity_multiplier())))
			else:
				lines.append("Capture this tower to claim it")
			accent = Color(1.0, 0.82, 0.35)
		TowerData.Role.DRUM:
			lines.append("War Drum Relic: ALL production +50%")
			if owner_type == TowerData.Owner.PLAYER:
				lines.append("ACTIVE: production x%.1f" % _ironwall_production_multiplier())
			else:
				lines.append("Capture this tower to claim it")
			accent = Color(1.0, 0.52, 0.32)
		TowerData.Role.SIGNAL:
			lines.append("Signal Spire Relic: ALL march speed +50%")
			if owner_type == TowerData.Owner.PLAYER:
				lines.append("ACTIVE: march speed x%.1f" % _ironwall_march_multiplier())
			else:
				lines.append("Capture this tower to claim it")
			accent = Color(0.48, 0.84, 1.0)
		TowerData.Role.GOLD_MINE:
			lines.append("Gold Mine: +%.1f gold/s (0.1 per soldier)" % _tower_gold_income(tower))
			if owner_type == TowerData.Owner.NEUTRAL:
				lines.append("Capture this mine to earn battle gold")
			elif owner_type == TowerData.Owner.PLAYER:
				lines.append("Tap to buy/upgrade tower abilities")
			else:
				lines.append("Enemy earns gold from this mine")
			accent = Color(1.0, 0.82, 0.3)
		TowerData.Role.CITADEL:
			if owner_type == TowerData.Owner.PLAYER:
				lines.append("HOLD for %d seconds to win!" % int(round(_citadel_hold_seconds)))
			else:
				lines.append("Capture and hold for %d seconds to win" % int(round(_citadel_hold_seconds)))
		TowerData.Role.CAMP:
			lines.append("Defend your Camp Keep!")
			if ENEMY_OWNERS.has(owner_type):
				lines.append("ENEMY HOLDING IT — recapture now!")
			else:
				lines.append("If the enemy holds it %d seconds you lose" % int(round(_citadel_hold_seconds)))
		TowerData.Role.WAR_CAMP:
			lines.append("Rival Warlord's seat")
			if owner_type == TowerData.Owner.PLAYER:
				lines.append("Captured rival stronghold")
			else:
				lines.append("Capture to break the rival's siege")
			accent = Color(0.76, 0.52, 1.0)
		_:
			if owner_type == TowerData.Owner.PLAYER:
				lines.append("Royal Barracks bonus: production +%d%%" % (RoyalBuildings.PERCENT_PER_LEVEL * CampaignManager.get_royal_building_level(RoyalBuildings.ID_BARRACKS)))
			else:
				lines.append("Watchtower")
	var anchor := _camera.unproject_position(tower.world_position + Vector3(0.0, 5.0, 0.0))
	_hud.show_map_tooltip(anchor, title, lines, accent)

func _tower_role_title(role: int) -> String:
	match role:
		TowerData.Role.GATE:
			return "Gate Keep"
		TowerData.Role.WALL_TOWER:
			return "Flank Tower"
		TowerData.Role.VAULT:
			return "Royal Vault Relic"
		TowerData.Role.DRUM:
			return "War Drum Relic"
		TowerData.Role.SIGNAL:
			return "Signal Spire Relic"
		TowerData.Role.GOLD_MINE:
			return "Gold Mine"
		TowerData.Role.CITADEL:
			return "Enemy Citadel"
		TowerData.Role.CAMP:
			return "Camp Keep"
		TowerData.Role.WAR_CAMP:
			return "Rival War Camp"
	return "Watchtower"

func _show_royal_building_tooltip(entry: Dictionary) -> void:
	var id: String = str(entry.get("id", ""))
	var lvl: int = CampaignManager.get_royal_building_level(id)
	var lines: Array = []
	match id:
		RoyalBuildings.ID_BARRACKS:
			lines.append("Level %d — Production +%d%%" % [lvl, RoyalBuildings.PERCENT_PER_LEVEL * lvl])
			lines.append("Current rate: %.2f soldiers/s per tower" % _current_player_production_rate)
		RoyalBuildings.ID_BALLISTA:
			lines.append("Level %d — Strikes every %ds" % [lvl, int(RoyalBuildings.STRIKE_INTERVAL)])
			lines.append("Damage: %d soldiers per strike" % (lvl * IRONWALL_BALLISTA_DAMAGE_PER_LEVEL))
			lines.append("Targets the strongest hostile / neutral tower")
		RoyalBuildings.ID_MINT:
			lines.append("Level %d — Village income +%d%%" % [lvl, RoyalBuildings.PERCENT_PER_LEVEL * lvl])
			lines.append("Ironwall victory coins +%d%%" % (RoyalBuildings.PERCENT_PER_LEVEL * lvl))
		RoyalBuildings.ID_WORKSHOP:
			lines.append("Level %d — March speed +%d%%" % [lvl, RoyalBuildings.PERCENT_PER_LEVEL * lvl])
			lines.append("Current march multiplier: x%.2f" % _army_manager.player_speed_multiplier)
		RoyalBuildings.ID_CITADEL:
			lines.append("Level %d — Tower capacity +%d" % [lvl, lvl * IRONWALL_CITADEL_CAPACITY_PER_LEVEL])
			lines.append("Current base tower capacity: %d" % _tower_manager.get_owner_capacity(TowerData.Owner.PLAYER))
		_:
			lines.append(RoyalBuildings.effect_text(id, lvl))
	var wp: Vector3 = entry.get("world_position", Vector3.ZERO)
	var anchor := _camera.unproject_position(wp + Vector3(0.0, float(entry.get("height", 2.5)), 0.0))
	_hud.show_map_tooltip(anchor, "%s — Lv %d" % [RoyalBuildings.display_name(id), lvl], lines, RoyalBuildings.get_accent(id))

# --- Ironwall tower abilities (Arrow Volley / Reinforce / Capacity) -------

func _is_tower_abilities_enabled() -> bool:
	return _ironwall_mode and not _mp_active

func _setup_ironwall_tower_abilities() -> void:
	if not _is_tower_abilities_enabled():
		return
	_tower_abilities.clear()
	_ai_ability_accum = 0.0
	for tower in _tower_manager.get_towers():
		_tower_abilities[int(tower.id)] = CampaignManager.get_ironwall_tower_abilities(_level_id, int(tower.id))
		_apply_tower_ability_visual(int(tower.id))
	if _ability_timer == null:
		_ability_timer = Timer.new()
		_ability_timer.name = "TowerAbilityTimer"
		_ability_timer.wait_time = IronwallAbilities.TICK_INTERVAL
		_ability_timer.autostart = true
		add_child(_ability_timer)
		_ability_timer.timeout.connect(_on_tower_ability_tick)
	if _ability_panel == null:
		_ability_panel = TowerAbilityPanelScript.new()
		_ability_panel.name = "TowerAbilityPanel"
		_hud.add_child(_ability_panel)
		_ability_panel.purchase_requested.connect(_on_tower_ability_purchase)
		_ability_panel.closed.connect(_hide_tower_ability_panel)

## Shows ability badges for towers owned by either side (player upgrades are
## persisted per stage/tower; enemy upgrades live in the battle state).
func _apply_tower_ability_visual(tower_id: int) -> void:
	var tower = _tower_manager.get_tower(tower_id)
	if tower == null:
		return
	var levels: Dictionary = {}
	if _is_tower_abilities_enabled():
		if tower.owner_type == TowerData.Owner.PLAYER:
			levels = _tower_abilities.get(tower_id, {})
		elif ENEMY_OWNERS.has(int(tower.owner_type)):
			levels = _enemy_ability_levels(tower_id)
	var volley: int = int(levels.get(IronwallAbilities.ID_VOLLY, 0))
	var reinforce: int = int(levels.get(IronwallAbilities.ID_REINFORCE, 0))
	var capacity: int = int(levels.get(IronwallAbilities.ID_CAPACITY, 0))
	var view = _tower_views.get(tower_id, null)
	if view != null and view.has_method("set_ability_levels"):
		view.set_ability_levels(volley, reinforce, capacity)

func _show_tower_ability_panel(tower_id: int, feedback: String = "") -> void:
	if not _is_tower_abilities_enabled() or _ability_panel == null:
		return
	var tower = _tower_manager.get_tower(tower_id)
	if tower == null or tower.owner_type != TowerData.Owner.PLAYER:
		_hide_tower_ability_panel()
		return
	_hide_tower_ability_panel()
	_ability_tower_id = tower_id
	_hud.hide_map_tooltip()
	var view = _tower_views.get(tower_id, null)
	if view != null:
		view.set_highlight(true, Color(1.0, 0.86, 0.38))
	var anchor: Vector2 = _camera.unproject_position(tower.world_position + Vector3(0.0, 5.0, 0.0))
	var tower_screen: Vector2 = _camera.unproject_position(tower.world_position + Vector3(0.0, 0.9, 0.0))
	var title := "%s — Yours" % _tower_role_title(int(tower.role))
	var subtitle := "Garrison %d / %d   •   %.2f/s" % [int(tower.soldier_count), int(tower.max_capacity), float(tower.production_rate)]
	if int(tower.role) == TowerData.Role.GOLD_MINE:
		subtitle += "   •   +%.1f gold/s" % _tower_gold_income(tower)
	_ability_panel.call("show_tower", _level_id, tower_id, title, subtitle, _player_gold, CampaignManager.get_coins(), anchor, tower_screen, get_viewport().get_visible_rect().size, feedback)

func _hide_tower_ability_panel() -> void:
	if _ability_tower_id != -1:
		var view = _tower_views.get(_ability_tower_id, null)
		if view != null and _drag_source != _ability_tower_id:
			view.set_highlight(false)
		_ability_tower_id = -1
	if _ability_panel != null:
		_ability_panel.call("hide_panel")

func _on_tower_ability_purchase(tower_id: int, ability_id: String) -> void:
	if not _is_tower_abilities_enabled() or _game_over:
		return
	var tower = _tower_manager.get_tower(tower_id)
	if tower == null or tower.owner_type != TowerData.Owner.PLAYER:
		_hide_tower_ability_panel()
		return
	var result: Dictionary = CampaignManager.purchase_ironwall_tower_ability_with_resources(_level_id, tower_id, ability_id, _player_gold)
	if bool(result.get("ok", false)):
		_player_gold = maxf(0.0, float(result.get("battle_gold", _player_gold)))
		_tower_abilities[tower_id] = CampaignManager.get_ironwall_tower_abilities(_level_id, tower_id)
		_apply_tower_ability_visual(tower_id)
		if ability_id == IronwallAbilities.ID_CAPACITY:
			_recalculate_capacities()
		_hud_dirty = true
		_update_ironwall_hud()
		AudioManager.play_ui(&"confirm")
		var lvl: int = int(result.get("level", 1))
		var ability_name: String = IronwallAbilities.display_name(ability_id)
		_show_tower_ability_panel(tower_id, "%s is now Lv %d / %d" % [ability_name, lvl, IronwallAbilities.MAX_LEVEL])
		_spawn_floating_text(tower.world_position + Vector3(0.0, 4.4, 0.0), "%s Lv %d" % [ability_name, lvl], IronwallAbilities.get_accent(ability_id), 0.0052)
	else:
		AudioManager.play_ui(&"error")
		if _ability_panel != null and _ability_panel.visible:
			var reason: String = str(result.get("reason", "invalid"))
			if reason == "coins":
				_ability_panel.call("show_message", "Not enough battle gold or coins (cost %d)." % int(result.get("cost", 0)), true)
			elif reason == "max":
				_ability_panel.call("show_message", "Already at max level.", true)
			else:
				_ability_panel.call("show_message", "Cannot upgrade this tower.", true)

func _on_tower_ability_tick() -> void:
	if _game_over or _mp_active or not _ironwall_mode:
		return
	# Visual effects are budgeted per tick so many upgraded towers cannot
	# create a huge burst of arrows/labels on a weak phone. Damage still
	# applies for every arrow regardless of the visual budget.
	_ability_arrow_budget = 36
	_ability_text_budget = 20
	for tower in _tower_manager.get_towers():
		var owner_type: int = int(tower.owner_type)
		var levels: Dictionary = {}
		if owner_type == TowerData.Owner.PLAYER:
			levels = _tower_abilities.get(int(tower.id), {})
		elif ENEMY_OWNERS.has(owner_type):
			levels = _enemy_ability_levels(int(tower.id))
		else:
			continue
		if tower.soldier_count <= 0:
			continue
		var volley: int = int(levels.get(IronwallAbilities.ID_VOLLY, 0))
		if volley > 0:
			_fire_tower_ability_volley(tower, volley, owner_type)
		var reinforce: int = int(levels.get(IronwallAbilities.ID_REINFORCE, 0))
		if reinforce > 0:
			_fire_tower_ability_reinforce(tower, reinforce, owner_type)

func _fire_tower_ability_volley(source, level: int, source_owner: int) -> void:
	var arrows: int = IronwallAbilities.arrows_for_level(level)
	if arrows <= 0:
		return
	var targets: Array = []
	for tower in _tower_manager.get_towers():
		if int(tower.owner_type) != source_owner and int(tower.soldier_count) > 0:
			targets.append(tower)
	if targets.is_empty():
		return
	targets.sort_custom(func(a, b) -> bool:
		if int(a.soldier_count) == int(b.soldier_count):
			return int(a.id) < int(b.id)
		return int(a.soldier_count) > int(b.soldier_count)
	)
	var any_hit := false
	var accent: Color = IronwallAbilities.get_accent(IronwallAbilities.ID_VOLLY)
	for i in arrows:
		var target = targets[i % targets.size()]
		if int(target.soldier_count) <= 0:
			continue
		var spread: float = 0.0
		if arrows > 1:
			spread = lerpf(-0.5, 0.5, float(i) / float(arrows - 1)) * 0.9
		var from_pos: Vector3 = source.world_position + Vector3(spread, 4.25, 0.0)
		var to_pos: Vector3 = target.world_position + Vector3(0.0, 2.55, 0.0)
		_spawn_ability_arrow(from_pos, to_pos, i, accent)
		var killed: int = int(_tower_manager.damage_tower(int(target.id), IronwallAbilities.ARROW_DAMAGE))
		if killed > 0:
			any_hit = true
			var view = _tower_views.get(int(target.id), null)
			if view != null and view.has_method("flash_combat"):
				view.flash_combat()
			if _ability_text_budget > 0:
				_ability_text_budget -= 1
				_spawn_floating_text(target.world_position + Vector3(0.0, 2.75, 0.0), "-%d" % killed, Color(1.0, 0.72, 0.32), 0.0052)
	if any_hit:
		AudioManager.play_sfx(&"combat")

func _fire_tower_ability_reinforce(source, level: int, source_owner: int) -> void:
	var count: int = IronwallAbilities.troops_for_level(level)
	if count <= 0:
		return
	# Bound pending free Reinforce queues so automatic streams never create an
	# unbounded backlog behind the active-soldier caps.
	var free_pending: int = int(_army_manager.get_free_queued_soldier_count())
	if free_pending + count > REINFORCE_PENDING_CAP:
		return
	var target = _find_reinforce_target(source, source_owner)
	if target == null:
		return
	_army_manager.queue_free_dispatch(int(source.id), int(target.id), source_owner, count)
	var accent: Color = IronwallAbilities.get_accent(IronwallAbilities.ID_REINFORCE)
	if source_owner != TowerData.Owner.PLAYER:
		accent = Color(1.0, 0.46, 0.36)
	_spawn_ability_arrow(source.world_position + Vector3(0.0, 4.0, 0.0), target.world_position + Vector3(0.0, 2.4, 0.0), 0, accent)

## Weakest reachable friendly tower other than source (ties -> nearest).
## Prefers towers below capacity, but falls back to the weakest reachable
## friendly tower even when full so a bought Reinforce always visibly sends
## free troops instead of silently idling on a saturated garrison.
func _find_reinforce_target(source, source_owner: int):
	var best = null
	var best_count := 999999999
	var best_dist := INF
	var fallback = null
	var fallback_count := 999999999
	var fallback_dist := INF
	for tower in _tower_manager.get_towers():
		if int(tower.id) == int(source.id) or int(tower.owner_type) != source_owner:
			continue
		if _tower_manager.is_route_blocked(source.world_position, tower.world_position):
			continue
		var count: int = int(tower.soldier_count)
		var dist: float = source.world_position.distance_to(tower.world_position)
		if count < fallback_count or (count == fallback_count and dist < fallback_dist):
			fallback = tower
			fallback_count = count
			fallback_dist = dist
		if int(tower.max_capacity) > 0 and count >= int(tower.max_capacity):
			continue
		if count < best_count or (count == best_count and dist < best_dist):
			best = tower
			best_count = count
			best_dist = dist
	return best if best != null else fallback

## Gold Mine income: every stationed soldier in an owned Gold Mine yields
## 0.1 battle gold per second to that tower's owner.
func _tower_gold_income(tower) -> float:
	if tower == null or int(tower.role) != TowerData.Role.GOLD_MINE:
		return 0.0
	return maxf(0.0, float(tower.soldier_count)) * IronwallAbilities.GOLD_PER_SOLDIER_PER_SECOND

func _owner_gold_income(owner_type: int) -> float:
	var total := 0.0
	if _tower_manager == null:
		return total
	for tower in _tower_manager.get_towers():
		if int(tower.owner_type) == owner_type:
			total += _tower_gold_income(tower)
	return total

func _player_gold_income() -> float:
	return _owner_gold_income(TowerData.Owner.PLAYER)

## Sum for every AI faction, or one owner when `owner_type` is passed.
func _enemy_gold_income(owner_type: int = -1) -> float:
	if ENEMY_OWNERS.has(owner_type):
		return _owner_gold_income(owner_type)
	var total := 0.0
	for owner in ENEMY_OWNERS:
		total += _owner_gold_income(owner)
	return total

func _get_ai_gold(owner_type: int) -> float:
	return maxf(0.0, float(_ai_golds.get(owner_type, 0.0)))

func _enemy_ability_levels(tower_id: int) -> Dictionary:
	var out := {"volley": 0, "reinforce": 0, "capacity": 0}
	var value: Variant = _enemy_tower_abilities.get(tower_id, null)
	if value == null:
		value = _enemy_tower_abilities.get(str(tower_id), null)
	if typeof(value) != TYPE_DICTIONARY:
		return out
	var entry: Dictionary = value
	for id in IronwallAbilities.ORDER:
		var ability_id: String = str(id)
		out[ability_id] = clampi(int(entry.get(ability_id, 0)), 0, IronwallAbilities.MAX_LEVEL)
	return out

## Battle gold accrues continuously for the player and for each AI faction from
## the Gold Mines that faction owns. Each AI then spends its own gold on its
## own towers' abilities.
func _tick_ironwall_economy(delta: float) -> void:
	if _game_over or _mp_active or not _ironwall_mode:
		return
	_player_gold += _player_gold_income() * delta
	for owner in ENEMY_OWNERS:
		_ai_golds[owner] = _get_ai_gold(owner) + _owner_gold_income(owner) * delta
	_ai_ability_accum += delta
	if _ai_ability_accum >= AI_ABILITY_PURCHASE_INTERVAL:
		_ai_ability_accum = 0.0
		for owner in ENEMY_OWNERS:
			for _i in range(3):
				if not _try_enemy_ability_purchase(owner):
					break

func _ai_upgrade_score(tower, ability_id: String, current_level: int) -> float:
	var role: int = int(tower.role)
	var score := 0.0
	if ability_id == IronwallAbilities.ID_CAPACITY:
		# Upgrade the AI's own Gold Mine first: more storage = more gold/s.
		score = 600.0 if role == TowerData.Role.GOLD_MINE else 55.0
		score -= float(current_level) * 40.0
	elif ability_id == IronwallAbilities.ID_VOLLY:
		if role == TowerData.Role.GOLD_MINE:
			score = 45.0
		elif role == TowerData.Role.CITADEL:
			score = 250.0
		else:
			score = 220.0
		score -= float(current_level) * 25.0
		if role != TowerData.Role.GOLD_MINE and int(tower.layer_index) > 0:
			score += float(maxi(0, 5 - int(tower.layer_index))) * 12.0
	else:
		if role == TowerData.Role.GOLD_MINE:
			score = 65.0
		elif role == TowerData.Role.CITADEL:
			score = 110.0
		else:
			score = 170.0
		score -= float(current_level) * 25.0
	return score

## Buys/upgrades one affordable ability on a tower owned by `owner_type` using
## that AI faction's own battle gold. Returns true when a purchase was made.
func _try_enemy_ability_purchase(owner_type: int) -> bool:
	if _game_over or not _ironwall_mode or _mp_active or _tower_manager == null:
		return false
	var gold_available: float = _get_ai_gold(owner_type)
	if gold_available <= 0.0:
		return false
	var best_tower = null
	var best_ability := ""
	var best_level := 0
	var best_cost := 0
	var best_score := -INF
	for tower in _tower_manager.get_towers():
		if int(tower.owner_type) != owner_type:
			continue
		var levels: Dictionary = _enemy_ability_levels(int(tower.id))
		for id in IronwallAbilities.ORDER:
			var ability_id: String = str(id)
			var lv: int = int(levels.get(ability_id, 0))
			var cost: int = IronwallAbilities.cost_for_next_level(lv)
			if cost < 0 or gold_available + 0.0001 < float(cost):
				continue
			var score: float = _ai_upgrade_score(tower, ability_id, lv)
			if score > best_score:
				best_score = score
				best_tower = tower
				best_ability = ability_id
				best_level = lv
				best_cost = cost
	if best_tower == null:
		return false
	_ai_golds[owner_type] = maxf(0.0, gold_available - float(best_cost))
	var levels: Dictionary = _enemy_ability_levels(int(best_tower.id))
	levels[best_ability] = best_level + 1
	_enemy_tower_abilities[int(best_tower.id)] = levels
	_apply_tower_ability_visual(int(best_tower.id))
	if best_ability == IronwallAbilities.ID_CAPACITY:
		_recalculate_capacities()
	var prefix := "Rival" if owner_type == TowerData.Owner.ENEMY2 else "Enemy"
	_spawn_floating_text(best_tower.world_position + Vector3(0.0, 4.4, 0.0), "%s %s Lv %d" % [Loc.t(prefix), Loc.t(IronwallAbilities.display_name(best_ability)), best_level + 1], IronwallAbilities.get_accent(best_ability), 0.0046)
	return true

func _spawn_ability_arrow(from_pos: Vector3, to_pos: Vector3, index: int, color: Color) -> void:
	if _ability_arrow_budget <= 0:
		return
	if get_tree().get_nodes_in_group("ability_arrows").size() >= 48:
		return
	_ability_arrow_budget -= 1
	var dir: Vector3 = to_pos - from_pos
	var length: float = dir.length()
	if length < 0.05:
		return
	var root := Node3D.new()
	root.name = "AbilityArrow"
	root.add_to_group("ability_arrows")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.lightened(0.12)
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.2
	var shaft_mesh := BoxMesh.new()
	shaft_mesh.size = Vector3(0.16, 0.16, 0.86)
	var shaft := MeshInstance3D.new()
	shaft.mesh = shaft_mesh
	shaft.material_override = mat
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shaft)
	var head_mesh := CylinderMesh.new()
	head_mesh.top_radius = 0.015
	head_mesh.bottom_radius = 0.22
	head_mesh.height = 0.36
	head_mesh.radial_segments = 6
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.material_override = mat
	head.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	head.position = Vector3(0.0, 0.0, -0.58)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(head)
	root.transform = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), from_pos)
	add_child(root)
	var duration: float = clampf(length / 42.0, 0.18, 0.42)
	var delay: float = float(index) * 0.035
	var tween := create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_property(root, "position", to_pos, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(root.queue_free)

func _unhandled_input(event: InputEvent) -> void:
	if _game_over:
		return
	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
		return
	if event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
		return
	if event is InputEventMagnifyGesture:
		_hide_tower_ability_panel()
		_camera.zoom_at_screen((event as InputEventMagnifyGesture).factor, event.position)
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
		return
	if event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)

## Mouse / trackpad map controls (also fed by emulated mouse events from a
## single finger on touch screens):
##   wheel                -> zoom around the cursor
##   drag empty ground    -> pan the map
##   right / middle drag  -> pan even when starting on a tower
##   drag owned tower     -> unchanged army dispatch; a short tap shows info
func _handle_mouse_button(event: InputEventMouseButton) -> void:
	var pos: Vector2 = event.position
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if event.pressed and not _multi_touch:
				_hide_tower_ability_panel()
				_camera.zoom_wheel(1.0, pos)
			return
		MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed and not _multi_touch:
				_hide_tower_ability_panel()
				_camera.zoom_wheel(-1.0, pos)
			return
		MOUSE_BUTTON_LEFT:
			if _multi_touch:
				return
			if event.pressed:
				_left_press_active = true
				_press_screen_pos = pos
				_drag_source = -1
				_drag_target = -1
				_panning = false
				_pan_button = MOUSE_BUTTON_LEFT
				_hud.hide_map_tooltip()
				_hide_tower_ability_panel()
				_begin_drag(pos)
			else:
				if not _left_press_active:
					return
				_left_press_active = false
				var was_panning: bool = _panning
				var was_tower_drag: bool = _drag_source != -1
				_panning = false
				_pan_button = 0
				var tap_dist: float = _press_screen_pos.distance_to(pos)
				if was_tower_drag:
					_end_drag(pos)
					if _ironwall_mode and tap_dist <= MAP_TAP_MAX_DISTANCE:
						_handle_map_tap(pos)
				elif not was_panning and tap_dist <= MAP_TAP_MAX_DISTANCE:
					if _ironwall_mode:
						_handle_map_tap(pos)
				elif not was_panning:
					_hud.hide_map_tooltip()
			return
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if _multi_touch:
				return
			if event.pressed:
				_cancel_dispatch_drag()
				_left_press_active = false
				_panning = true
				_pan_button = event.button_index
				_pan_grab_world = _camera.ground_at_screen(pos)
				_hud.hide_map_tooltip()
				_hide_tower_ability_panel()
			elif _panning and _pan_button == event.button_index:
				_panning = false
				_pan_button = 0

func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _multi_touch:
		return
	if _panning:
		_camera.pan_ground_to_screen(_pan_grab_world, event.position)
		_hud.hide_map_tooltip()
		return
	if _left_press_active and _drag_source == -1:
		if event.position.distance_to(_press_screen_pos) >= MAP_PAN_THRESHOLD:
			_panning = true
			_pan_button = MOUSE_BUTTON_LEFT
			_pan_grab_world = _camera.ground_at_screen(_press_screen_pos)
			_camera.pan_ground_to_screen(_pan_grab_world, event.position)
			_hud.hide_map_tooltip()
		return
	if _drag_source != -1:
		_update_drag_hover(event.position)

## Touch gestures: a single finger keeps using the emulated mouse path above
## (tap tooltips, army drags, panning from empty ground). Two fingers switch
## to pinch zoom + drag panning and cancel any army drag / mouse pan in flight.
func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_touch_points[event.index] = event.position
		if _touch_points.size() >= 2:
			if not _multi_touch:
				_multi_touch = true
				_cancel_dispatch_drag()
				_left_press_active = false
				_panning = false
				_pan_button = 0
				_hud.hide_map_tooltip()
				_hide_tower_ability_panel()
			_reset_pinch_metrics()
	else:
		_touch_points.erase(event.index)
		if _touch_points.size() < 2:
			_pinch_last_dist = 0.0
		if _touch_points.is_empty():
			_multi_touch = false
			_pinch_last_dist = 0.0

func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	_touch_points[event.index] = event.position
	if _touch_points.size() < 2:
		return
	var pair := _pinch_pair()
	if pair.size() < 2:
		return
	var a: Vector2 = pair[0]
	var b: Vector2 = pair[1]
	var mid: Vector2 = (a + b) * 0.5
	var dist: float = maxf(1.0, a.distance_to(b))
	if _pinch_last_dist <= 0.0:
		_pinch_last_dist = dist
		_pinch_last_mid = mid
		return
	var moved := false
	if mid.distance_squared_to(_pinch_last_mid) > 0.01:
		var grab_world: Vector2 = _camera.ground_at_screen(_pinch_last_mid)
		_camera.pan_ground_to_screen(grab_world, mid)
		moved = true
	var factor: float = dist / _pinch_last_dist
	if absf(factor - 1.0) > 0.0005:
		_camera.zoom_at_screen(factor, mid)
		moved = true
	if moved:
		_hud.hide_map_tooltip()
	_pinch_last_dist = dist
	_pinch_last_mid = mid

func _reset_pinch_metrics() -> void:
	_pinch_last_dist = 0.0
	_pinch_last_mid = Vector2.ZERO
	var pair := _pinch_pair()
	if pair.size() < 2:
		return
	var a: Vector2 = pair[0]
	var b: Vector2 = pair[1]
	_pinch_last_mid = (a + b) * 0.5
	_pinch_last_dist = maxf(1.0, a.distance_to(b))

func _pinch_pair() -> Array:
	var points: Array = []
	for idx in _touch_points.keys():
		points.append(_touch_points[idx])
		if points.size() == 2:
			break
	return points

func _cancel_dispatch_drag() -> void:
	if _drag_source == -1:
		return
	var source_view = _tower_views.get(_drag_source, null)
	if source_view != null:
		source_view.set_highlight(false)
	_clear_target_highlight()
	_drag_source = -1
	_drag_target = -1

func _on_zoom_in_pressed() -> void:
	if not _game_over and _camera.zoom_in():
		AudioManager.play_ui(&"select")

func _on_zoom_out_pressed() -> void:
	if not _game_over and _camera.zoom_out():
		AudioManager.play_ui(&"select")

func _on_zoom_reset_pressed() -> void:
	if not _game_over:
		_camera.reset_view()
		AudioManager.play_ui(&"select")

func _on_camera_zoom_changed(zoom_value: float, min_zoom: float, max_zoom: float) -> void:
	_hud.set_zoom_state(zoom_value, min_zoom, max_zoom)
	_hud.hide_map_tooltip()
	_hide_tower_ability_panel()

func _begin_drag(screen_position: Vector2) -> void:
	var tower_id := _tower_at_screen(screen_position)
	if tower_id == -1:
		return
	var tower = _tower_manager.get_tower(tower_id)
	if tower == null or tower.owner_type != _local_owner_type():
		return
	if tower.soldier_count < 2:
		return
	_drag_source = tower_id
	_drag_target = -1
	var view = _tower_views.get(tower_id, null)
	if view != null:
		view.set_highlight(true, Color(1.0, 0.9, 0.4))
	_update_drag_hover(screen_position)

func _update_drag_hover(screen_position: Vector2) -> void:
	var tower_id := _tower_at_screen(screen_position)
	if tower_id == _drag_target:
		return
	_clear_target_highlight()
	_drag_target = tower_id
	if _drag_target != -1 and _drag_target != _drag_source:
		var view = _tower_views.get(_drag_target, null)
		if view != null:
			view.set_highlight(true, Color(1.0, 0.75, 0.3))

func _end_drag(screen_position: Vector2) -> void:
	if _drag_source == -1:
		return
	_update_drag_hover(screen_position)
	var source_id := _drag_source
	var target_id := _drag_target
	_clear_target_highlight()
	var source_view = _tower_views.get(source_id, null)
	if source_view != null:
		source_view.set_highlight(false)
	_drag_source = -1
	_drag_target = -1
	if target_id == -1 or target_id == source_id:
		return
	var source = _tower_manager.get_tower(source_id)
	var target = _tower_manager.get_tower(target_id)
	if source == null or target == null:
		return
	if _tower_manager.is_route_blocked(source.world_position, target.world_position):
		AudioManager.play_ui(&"error")
		if _ironwall_mode:
			_hud.show_ad_notice("A wall blocks the route. Capture a gate tower first!", true)
		return
	if _mp_active:
		if _game_over:
			return
		if _mp_host:
			if _tower_manager.request_dispatch(source_id, target_id):
				AudioManager.play_sfx(&"dispatch")
		else:
			# Guest sends its order to the host; the host validates it and
			# broadcasts the real dispatch back as a visual event.
			if _tower_manager.get_dispatch_count(source.soldier_count) >= 1:
				MultiplayerManager.send_relay({
					"type": "cmd_dispatch",
					"source_id": source_id,
					"target_id": target_id,
				})
				AudioManager.play_sfx(&"dispatch")
		return
	if _tower_manager.request_dispatch(source_id, target_id):
		AudioManager.play_sfx(&"dispatch")
		_tutorial.notify_event("dispatch")

func _clear_target_highlight() -> void:
	if _drag_target != -1 and _drag_target != _drag_source:
		var previous = _tower_views.get(_drag_target, null)
		if previous != null:
			previous.set_highlight(false)

## Finds the tower under a screen position using a ray against the plane at
## tower body height, then a radius check in world space.
func _tower_at_screen(screen_position: Vector2) -> int:
	var origin := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	var hit = Plane(Vector3.UP, 0.9).intersects_ray(origin, direction)
	if hit == null:
		return -1
	var best_id := -1
	var best_distance := 2.4
	for tower in _tower_manager.get_towers():
		var delta := Vector2(hit.x - tower.world_position.x, hit.z - tower.world_position.z)
		var distance := delta.length()
		if distance < best_distance:
			best_distance = distance
			best_id = tower.id
	return best_id

# --- Game state reactions ------------------------------------------------

func _on_soldier_count_changed(tower_id: int, new_count: int) -> void:
	var view = _tower_views.get(tower_id, null)
	if view != null:
		view.update_soldier_count(new_count)
	# Smooth production can fire many count changes per second; the HUD stats
	# card refreshes at most 10x/s from _process instead of on every tick.
	_hud_dirty = true

func _on_capacity_changed(_tower_id: int, _new_capacity: int) -> void:
	_hud_dirty = true

func _flush_hud_throttled(delta: float) -> void:
	if not _hud_dirty:
		return
	_hud_flush_accum += delta
	if _hud_flush_accum >= 0.1:
		_hud_flush_accum = 0.0
		_hud_dirty = false
		_update_hud()

func _on_combat_occurred(tower_id: int) -> void:
	var view = _tower_views.get(tower_id, null)
	if view != null:
		view.flash_combat()
	# AudioManager rate-limits this (cooldown + voice cap) for big battles.
	if not _game_over and Engine.get_process_frames() != _capture_sound_frame:
		AudioManager.play_sfx(&"combat")

func _on_tower_captured(tower_id: int, new_owner: int) -> void:
	var previous_owner: int = int(_known_owners.get(tower_id, -1))
	_known_owners[tower_id] = new_owner
	if not _game_over:
		if new_owner == TowerData.Owner.PLAYER:
			AudioManager.play_sfx(&"capture")
			_capture_sound_frame = Engine.get_process_frames()
		elif previous_owner == TowerData.Owner.PLAYER:
			AudioManager.play_sfx(&"tower_lost")
			_capture_sound_frame = Engine.get_process_frames()
	_territory.apply_owner(tower_id, new_owner)
	# apply_owner rebuilds the loop graph and emits territory_updated, which
	# recalculates capacity/production, rebuilds cities, and refreshes HUD.
	var view = _tower_views.get(tower_id, null)
	if view != null:
		view.update_ownership(new_owner, true)
	if _ironwall_mode and not _mp_active:
		_apply_tower_ability_visual(tower_id)
		if _ability_tower_id == tower_id and new_owner != TowerData.Owner.PLAYER:
			_hide_tower_ability_panel()
	if new_owner == TowerData.Owner.PLAYER:
		_player_captures += 1
		_tutorial.notify_event("capture")
	var captured_tower = _tower_manager.get_tower(tower_id)
	if _ironwall_mode and captured_tower != null and _is_relic_role(int(captured_tower.role)):
		if new_owner == TowerData.Owner.PLAYER and previous_owner != TowerData.Owner.PLAYER:
			_announce_relic_capture(captured_tower)
		elif previous_owner == TowerData.Owner.PLAYER and new_owner != TowerData.Owner.PLAYER:
			_spawn_floating_text(captured_tower.world_position + Vector3(0.0, 4.3, 0.0), "Relic lost!", Color(1.0, 0.45, 0.38))
			_update_ironwall_royal_bar(["relic_%d" % int(captured_tower.role)])
		_refresh_player_march_speed()
	if _crown_mode and tower_id == _crown_tower_id:
		_crown_hold_time = 0.0
		if _mp_active:
			_mp_crown_last_owner = new_owner
		else:
			_crown_single_holder = new_owner
		_update_crown_hud()
	if _ironwall_mode:
		if tower_id == _citadel_tower_id and new_owner != TowerData.Owner.PLAYER:
			_player_hold_time = 0.0
		if tower_id == _camp_tower_id and not ENEMY_OWNERS.has(new_owner):
			_enemy_hold_time = 0.0
		_update_ironwall_hud()
	_check_game_over()
	_update_hud()

func _on_territory_updated() -> void:
	if _restoring_snapshot:
		return
	_recalculate_capacities()
	_refresh_player_march_speed()
	var towers: Array = _tower_manager.get_towers()
	_city.build(_territory, towers, _royal_city_types(), _ironwall_mode, _tower_manager.get_walls())
	_scenery.build(_territory, towers)
	var cities: int = int(_territory.get_owner_city_count(_local_owner_type()))
	if cities > _player_city_count and not _game_over:
		AudioManager.play_sfx(&"city_formed")
		if _ironwall_mode:
			var center: Vector2 = _city.get_royal_showcase_center()
			if center != Vector2.INF:
				_spawn_floating_text(Vector3(center.x, 4.2, center.y), "Royal City founded!", Color(1.0, 0.86, 0.38))
			_update_ironwall_royal_bar(CampaignManager.get_owned_royal_building_ids())
	elif _ironwall_mode:
		_update_ironwall_royal_bar()
	_player_city_count = cities
	_update_hud()

## Reads the difficulty chosen on the campaign screen and applies it to the
## enemy side only: starting soldiers, production multiplier, and AI preset.
func _apply_difficulty() -> void:
	if _mp_active:
		# Online 1v1 uses the layout's symmetric starting soldiers for both sides.
		_difficulty = DifficultyPresets.Level.NORMAL
		_enemy_production_multiplier = 1.0
		_hud.set_difficulty("Online")
		return
	_difficulty = CampaignManager.get_difficulty()
	var preset: Dictionary = DifficultyPresets.get_preset(_difficulty)
	_enemy_production_multiplier = float(preset["enemy_production_multiplier"])
	var enemy_start: int = int(preset["enemy_start_soldiers"])
	for tower in _tower_manager.get_towers():
		if ENEMY_OWNERS.has(tower.owner_type):
			tower.soldier_count = enemy_start
			var view = _tower_views.get(tower.id, null)
			if view != null:
				view.update_soldier_count(tower.soldier_count)
			tower.production_rate = float(_tower_manager.config.production_rate) * _enemy_production_multiplier
	for ai in _ais:
		ai.apply_difficulty(_difficulty)
	_hud.set_difficulty(str(preset["label"]))

func _recalculate_capacities() -> void:
	var base: int = _tower_manager.config.base_capacity
	var area_per_bonus: float = _tower_manager.config.area_per_capacity_bonus
	var bonus: int = _tower_manager.config.capacity_bonus
	var player_area: float = _territory.get_owner_area(TowerData.Owner.PLAYER)
	var player_bonus := int(floor(player_area / area_per_bonus)) * bonus
	if not _mp_active:
		# Royal Citadel: standard +1 garrison capacity per level.
		player_bonus += _royal_capacity_bonus()
	var player_capacity: int = base + player_bonus
	if _ironwall_mode:
		# Capturing the Royal Vault relic doubles every owned tower's base capacity.
		player_capacity = int(round(float(player_capacity) * _ironwall_capacity_multiplier()))
	_tower_manager.set_owner_capacity(TowerData.Owner.PLAYER, player_capacity, _capacity_ability_extras(TowerData.Owner.PLAYER))
	var enemy_areas: Dictionary = {}
	for enemy_owner in ENEMY_OWNERS:
		var enemy_area: float = _territory.get_owner_area(enemy_owner)
		enemy_areas[enemy_owner] = enemy_area
		var enemy_bonus := int(floor(enemy_area / area_per_bonus)) * bonus
		var enemy_extras: Dictionary = _capacity_ability_extras(enemy_owner) if _ironwall_mode else {}
		_tower_manager.set_owner_capacity(enemy_owner, base + enemy_bonus, enemy_extras)
	_recalculate_production_rates(player_area, enemy_areas)

## Per-tower Capacity ability bonuses for towers currently owned by `owner`.
func _capacity_ability_extras(owner_type: int) -> Dictionary:
	var extras := {}
	if not _ironwall_mode or _mp_active or _tower_manager == null:
		return extras
	for tower in _tower_manager.get_towers():
		if int(tower.owner_type) != owner_type:
			continue
		var ability_id: String = IronwallAbilities.ID_CAPACITY
		var levels: Dictionary = {}
		if owner_type == TowerData.Owner.PLAYER:
			levels = _tower_abilities.get(int(tower.id), {})
		elif ENEMY_OWNERS.has(owner_type):
			levels = _enemy_ability_levels(int(tower.id))
		else:
			continue
		var lv: int = int(levels.get(ability_id, 0))
		if lv > 0:
			extras[int(tower.id)] = IronwallAbilities.capacity_bonus_for_level(lv)
	return extras

## Territory-based production progression (grows far slower than capacity):
## rate = base_rate + floor(area / area_per_production_bonus) * production_bonus.
## The enemy's difficulty multiplier is kept as a separate factor on top.
func _recalculate_production_rates(player_area: float, enemy_areas: Dictionary) -> void:
	var base_rate: float = _tower_manager.config.production_rate
	var area_per_bonus: float = _tower_manager.config.area_per_production_bonus
	var bonus: float = _tower_manager.config.production_bonus
	var player_rate: float = base_rate + float(floor(player_area / area_per_bonus)) * bonus
	if not _mp_active:
		# Royal Barracks: faster soldier production for the player only.
		player_rate *= CampaignManager.get_royal_production_multiplier()
		if _ironwall_mode:
			# War Drum relic: +50% production per captured drum tower.
			player_rate *= _ironwall_production_multiplier()
	_current_player_production_rate = player_rate
	_production_rates[TowerData.Owner.PLAYER] = player_rate
	_tower_manager.set_owner_production_rate(TowerData.Owner.PLAYER, player_rate)
	for enemy_owner in enemy_areas.keys():
		var enemy_area: float = float(enemy_areas[enemy_owner])
		var enemy_rate: float = (base_rate + float(floor(enemy_area / area_per_bonus)) * bonus) * _enemy_production_multiplier
		_production_rates[int(enemy_owner)] = enemy_rate
		_tower_manager.set_owner_production_rate(int(enemy_owner), enemy_rate)

func _update_hud() -> void:
	_hud_dirty = false
	_hud_flush_accum = 0.0
	var local_owner: int = _local_owner_type()
	var player_area: float = _territory.get_owner_area(local_owner)
	var total_area: float = _territory.get_total_area()
	var percent := 0.0
	if total_area > 0.0:
		percent = player_area / total_area * 100.0
	_hud.update_stats({
		"percent": percent,
		"area": player_area,
		"cities": _territory.get_owner_city_count(local_owner),
		"soldiers": _tower_manager.get_total_soldiers(local_owner),
		"towers_owned": _tower_manager.get_owned_tower_count(local_owner),
		"tower_total": _tower_manager.get_tower_count(),
		"capacity": _tower_manager.get_owner_capacity(local_owner),
		"production": float(_production_rates.get(local_owner, _current_player_production_rate)),
		"population": _territory.get_owner_population(local_owner),
	})

# --- Royal Buildings (permanent bonuses) ----------------------------------

func _royal_city_types() -> Array:
	if _mp_active:
		return []
	return CampaignManager.get_owned_royal_building_ids()

## Royal Citadel storage bonus: +1 per level in every mode now; individual
## towers can be pushed higher with the gold-bought Capacity ability.
func _royal_capacity_bonus() -> int:
	var bonus: int = CampaignManager.get_royal_capacity_bonus()
	if _ironwall_mode:
		bonus *= IRONWALL_CITADEL_CAPACITY_PER_LEVEL
	return bonus

## --- Ironwall relic tower buffs (player ownership only) -------------------
func _is_relic_role(role: int) -> bool:
	return role == TowerData.Role.VAULT or role == TowerData.Role.DRUM or role == TowerData.Role.SIGNAL

func _ironwall_relic_counts() -> Dictionary:
	var counts := {"vault": 0, "drum": 0, "signal": 0}
	if not _ironwall_mode or _tower_manager == null:
		return counts
	for tower in _tower_manager.get_towers():
		if tower.owner_type != TowerData.Owner.PLAYER:
			continue
		match int(tower.role):
			TowerData.Role.VAULT:
				counts["vault"] = int(counts["vault"]) + 1
			TowerData.Role.DRUM:
				counts["drum"] = int(counts["drum"]) + 1
			TowerData.Role.SIGNAL:
				counts["signal"] = int(counts["signal"]) + 1
	return counts

func _ironwall_capacity_multiplier() -> float:
	var count: int = int(_ironwall_relic_counts().get("vault", 0))
	return pow(IRONWALL_VAULT_CAPACITY_MULT, float(count))

func _ironwall_production_multiplier() -> float:
	var count: int = int(_ironwall_relic_counts().get("drum", 0))
	return 1.0 + IRONWALL_DRUM_PRODUCTION_BONUS * float(count)

func _ironwall_march_multiplier() -> float:
	var count: int = int(_ironwall_relic_counts().get("signal", 0))
	return 1.0 + IRONWALL_SIGNAL_MARCH_BONUS * float(count)

func _refresh_player_march_speed() -> void:
	if _army_manager == null:
		return
	var mult := 1.0
	if not _mp_active:
		mult = CampaignManager.get_royal_march_speed_multiplier()
		if _ironwall_mode:
			mult *= _ironwall_march_multiplier()
	_army_manager.player_speed_multiplier = mult

func _ironwall_royal_building_entries() -> Array:
	var entries: Array = []
	for id in RoyalBuildings.ORDER:
		var lvl: int = CampaignManager.get_royal_building_level(str(id))
		var owned: bool = lvl > 0
		var text := "Not built"
		if owned:
			match str(id):
				RoyalBuildings.ID_BARRACKS:
					text = "Prod +%d%%" % (RoyalBuildings.PERCENT_PER_LEVEL * lvl)
				RoyalBuildings.ID_BALLISTA:
					text = "Strike %d" % (lvl * IRONWALL_BALLISTA_DAMAGE_PER_LEVEL)
				RoyalBuildings.ID_MINT:
					text = "Coins +%d%%" % (RoyalBuildings.PERCENT_PER_LEVEL * lvl)
				RoyalBuildings.ID_WORKSHOP:
					text = "March +%d%%" % (RoyalBuildings.PERCENT_PER_LEVEL * lvl)
				RoyalBuildings.ID_CITADEL:
					text = "Cap +%d" % (lvl * IRONWALL_CITADEL_CAPACITY_PER_LEVEL)
		entries.append({
			"id": str(id),
			"owned": owned,
			"text": text,
			"accent": RoyalBuildings.get_accent(str(id)),
		})
	return entries

func _ironwall_relic_entries() -> Array:
	var counts := _ironwall_relic_counts()
	var vault_count: int = int(counts.get("vault", 0))
	var drum_count: int = int(counts.get("drum", 0))
	var signal_count: int = int(counts.get("signal", 0))
	return [
		{
			"role": TowerData.Role.VAULT,
			"active": vault_count > 0,
			"text": "Vault: Cap x%d" % int(round(pow(IRONWALL_VAULT_CAPACITY_MULT, float(vault_count)))) if vault_count > 0 else "Vault: not found",
			"color": Color(1.0, 0.82, 0.35),
		},
		{
			"role": TowerData.Role.DRUM,
			"active": drum_count > 0,
			"text": "Drum: Prod +%d%%" % int(round(IRONWALL_DRUM_PRODUCTION_BONUS * 100.0 * float(drum_count))) if drum_count > 0 else "Drum: not found",
			"color": Color(1.0, 0.5, 0.32),
		},
		{
			"role": TowerData.Role.SIGNAL,
			"active": signal_count > 0,
			"text": "Signal: March +%d%%" % int(round(IRONWALL_SIGNAL_MARCH_BONUS * 100.0 * float(signal_count))) if signal_count > 0 else "Signal: not found",
			"color": Color(0.45, 0.82, 1.0),
		},
	]

func _update_ironwall_royal_bar(pulse_ids: Array = []) -> void:
	if not _ironwall_mode:
		return
	_hud.update_ironwall_royal_bar(_ironwall_royal_building_entries(), _ironwall_relic_entries(), pulse_ids)

func _announce_relic_capture(tower) -> void:
	var role: int = int(tower.role)
	var label := "Relic claimed!"
	var color := Color(1.0, 0.85, 0.4)
	match role:
		TowerData.Role.VAULT:
			label = "VAULT! Capacity x2"
			color = Color(1.0, 0.84, 0.36)
		TowerData.Role.DRUM:
			label = "DRUM! Production +50%"
			color = Color(1.0, 0.52, 0.3)
		TowerData.Role.SIGNAL:
			label = "SIGNAL! March +50%"
			color = Color(0.48, 0.86, 1.0)
	_spawn_floating_text(tower.world_position + Vector3(0.0, 4.4, 0.0), label, color, 0.0058)
	AudioManager.play_sfx(&"city_formed")
	_update_ironwall_royal_bar(["relic_%d" % role])

func _setup_royal_buildings() -> void:
	_royal_strike_level = 0
	if _mp_active:
		return
	_royal_strike_level = CampaignManager.get_royal_strike_damage()
	if _royal_strike_level > 0:
		_royal_strike_timer = Timer.new()
		_royal_strike_timer.name = "RoyalStrikeTimer"
		_royal_strike_timer.wait_time = RoyalBuildings.STRIKE_INTERVAL
		_royal_strike_timer.autostart = true
		add_child(_royal_strike_timer)
		_royal_strike_timer.timeout.connect(_on_royal_strike)

## Royal Ballista Keep: every few seconds a bolt removes level soldiers in
## campaign stages (10x level in Ironwall Siege) from the strongest hostile /
## neutral fortress tower and shows a "-N" popup.
func _on_royal_strike() -> void:
	if _game_over or _mp_active or _royal_strike_level <= 0:
		return
	var amount: int = _royal_strike_level * (IRONWALL_BALLISTA_DAMAGE_PER_LEVEL if _ironwall_mode else 1)
	var result: Dictionary = _tower_manager.strike_enemy_soldiers(TowerData.Owner.PLAYER, amount, _ironwall_mode)
	var killed: int = int(result.get("killed", 0))
	if killed <= 0:
		return
	var tower_id: int = int(result.get("tower_id", -1))
	var tower = _tower_manager.get_tower(tower_id)
	if tower == null:
		return
	var view = _tower_views.get(tower_id, null)
	if view != null and view.has_method("flash_combat"):
		view.flash_combat()
	if _ironwall_mode:
		_spawn_ballista_bolt(tower.world_position)
	_spawn_floating_text(tower.world_position + Vector3(0.0, 2.75, 0.0), "-%d" % killed, Color(1.0, 0.86, 0.34))
	AudioManager.play_sfx(&"combat")
	_update_hud()

func _spawn_ballista_bolt(target_pos: Vector3) -> void:
	var from_pos := Vector3.ZERO
	var found := false
	var showcase: Array = _city.get_royal_showcase_buildings()
	for entry in showcase:
		if str(entry.get("id", "")) == RoyalBuildings.ID_BALLISTA:
			from_pos = (entry["world_position"] as Vector3) + Vector3(0.0, 2.3, 0.0)
			found = true
			break
	if not found:
		var best_dist := INF
		for tower in _tower_manager.get_towers():
			if tower.owner_type != TowerData.Owner.PLAYER:
				continue
			var d: float = tower.world_position.distance_to(target_pos)
			if d < best_dist:
				best_dist = d
				from_pos = tower.world_position + Vector3(0.0, 4.8, 0.0)
				found = true
	if not found:
		return
	var to_pos := target_pos + Vector3(0.0, 2.4, 0.0)
	var dir := to_pos - from_pos
	var length := dir.length()
	if length < 0.05:
		return
	var bolt := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.16, clampf(length * 0.12, 0.8, 2.0))
	bolt.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.36)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.6, 0.16)
	mat.emission_energy_multiplier = 2.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt.material_override = mat
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.transform = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), from_pos)
	add_child(bolt)
	var tween := create_tween()
	tween.tween_property(bolt, "position", to_pos, clampf(length / 28.0, 0.22, 0.55)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(bolt.queue_free)

func _spawn_floating_text(world_pos: Vector3, text: String, color: Color, pixel_size := 0.009) -> void:
	var label := Label3D.new()
	label.text = Loc.t(text)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 128
	label.pixel_size = pixel_size
	label.outline_size = 30
	label.outline_modulate = Color(0.18, 0.07, 0.02, 1.0)
	label.modulate = color
	label.no_depth_test = true
	label.position = world_pos
	add_child(label)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", world_pos.y + 1.15, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.9)
	tween.chain().tween_callback(label.queue_free)

# --- Online 1v1 relay protocol --------------------------------------------

func _mp_check_host_game_over() -> void:
	if not _mp_host or _game_over:
		return
	var host_count: int = _tower_manager.get_owned_tower_count(TowerData.Owner.PLAYER)
	var guest_count: int = _tower_manager.get_owned_tower_count(TowerData.Owner.ENEMY)
	if host_count == 0:
		_mp_finish(TowerData.Owner.ENEMY, "elimination")
	elif guest_count == 0:
		_mp_finish(TowerData.Owner.PLAYER, "elimination")

func _mp_finish(winner: int, reason: String) -> void:
	if _game_over:
		return
	_game_over = true
	_drag_source = -1
	_drag_target = -1
	if _mp_host:
		MultiplayerManager.send_relay({"type": "game_over", "winner": winner, "reason": reason})
	AudioManager.stop_music(0.8)
	var local_won: bool = winner == _mp_local_owner
	AudioManager.play_sfx(&"victory" if local_won else &"defeat")
	var mode_name := "Crown Hunt" if _mp_mode == "crown" else "Normal"
	var subtitle := "%s  •  %s" % [MultiplayerManager.get_map_name(_mp_map_id), mode_name]
	var message := ""
	if reason == "crown":
		if local_won:
			message = "You held the crown for %d seconds." % int(round(_crown_hold_seconds))
		else:
			message = "Your opponent held the crown for %d seconds." % int(round(_crown_hold_seconds))
	else:
		if local_won:
			message = "You captured all enemy towers."
		else:
			message = "Your opponent captured all of your towers."
	if not _mp_host:
		message += "\nHost can start a rematch."
	_result_screen.show_online_result(
		"VICTORY" if local_won else "DEFEAT",
		subtitle,
		message,
		Color(1.0, 0.86, 0.35) if local_won else Color(0.95, 0.45, 0.4),
		_mp_host
	)

func _mp_end_due_peer(reason: String) -> void:
	if _mp_peer_gone_handled:
		return
	_mp_peer_gone_handled = true
	_game_over = true
	_drag_source = -1
	_drag_target = -1
	AudioManager.stop_music(0.8)
	_result_screen.show_online_result(
		"MATCH ENDED",
		"Opponent disconnected",
		reason,
		Color(1.0, 0.8, 0.4),
		false
	)

func _on_mp_peer_left() -> void:
	if not _mp_active:
		return
	_mp_end_due_peer("The other player left the match.")

func _on_mp_disconnected(reason: String) -> void:
	if not _mp_active:
		return
	_mp_end_due_peer("Connection lost: %s" % reason)

func _on_mp_dispatch_requested(source_id: int, target_id: int, owner_type: int, count: int) -> void:
	if not _mp_active or not _mp_host:
		return
	MultiplayerManager.send_relay({
		"type": "dispatch",
		"source_id": source_id,
		"target_id": target_id,
		"owner_type": owner_type,
		"count": count,
	})

func _on_mp_network_message(payload: Dictionary) -> void:
	if not _mp_active:
		return
	var kind := str(payload.get("type", ""))
	if _mp_host:
		if kind == "cmd_dispatch" and not _game_over:
			_mp_handle_remote_dispatch(payload)
		return
	match kind:
		"snapshot":
			if not _game_over:
				_mp_apply_snapshot(payload)
		"dispatch":
			if not _game_over:
				_mp_apply_remote_dispatch_visual(payload)
		"game_over":
			if not _game_over:
				_mp_finish(int(payload.get("winner", TowerData.Owner.PLAYER)), str(payload.get("reason", "elimination")))
		"rematch_start":
			_mp_reload_scene()

func _mp_handle_remote_dispatch(payload: Dictionary) -> void:
	var source_id := int(payload.get("source_id", -1))
	var target_id := int(payload.get("target_id", -1))
	var source = _tower_manager.get_tower(source_id)
	if source == null or source.owner_type != _mp_remote_owner:
		return
	if target_id == source_id:
		return
	_tower_manager.request_dispatch(source_id, target_id)

func _mp_apply_remote_dispatch_visual(payload: Dictionary) -> void:
	var count := int(payload.get("count", 0))
	if count <= 0:
		return
	_army_manager.queue_visual_dispatch(
		int(payload.get("source_id", -1)),
		int(payload.get("target_id", -1)),
		int(payload.get("owner_type", 0)),
		count
	)

func _mp_apply_snapshot(payload: Dictionary) -> void:
	if _game_over:
		return
	var towers_value: Variant = payload.get("towers", [])
	if typeof(towers_value) != TYPE_ARRAY:
		return
	for entry in towers_value:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var tower = _tower_manager.get_tower(int(entry.get("id", -1)))
		if tower == null:
			continue
		var new_owner := int(entry.get("owner", tower.owner_type))
		if tower.owner_type != new_owner:
			var previous_owner: int = int(tower.owner_type)
			tower.owner_type = new_owner
			_known_owners[tower.id] = new_owner
			_territory.apply_owner(tower.id, new_owner)
			var owner_view = _tower_views.get(tower.id, null)
			if owner_view != null:
				owner_view.update_ownership(new_owner, true)
			if not _game_over:
				if new_owner == _mp_local_owner:
					AudioManager.play_sfx(&"capture")
					_capture_sound_frame = Engine.get_process_frames()
				elif previous_owner == _mp_local_owner:
					AudioManager.play_sfx(&"tower_lost")
					_capture_sound_frame = Engine.get_process_frames()
		var new_soldiers := int(entry.get("soldiers", tower.soldier_count))
		if tower.soldier_count != new_soldiers:
			tower.soldier_count = new_soldiers
			var count_view = _tower_views.get(tower.id, null)
			if count_view != null:
				count_view.update_soldier_count(new_soldiers)
	if _crown_mode:
		_crown_hold_time = float(payload.get("crown_time", 0.0))
		_update_crown_hud()
	_update_hud()

func _mp_reload_scene() -> void:
	if not _mp_active:
		return
	get_tree().reload_current_scene()

# --- Crown Hunt -----------------------------------------------------------

func _setup_crown_hunt() -> void:
	if not _crown_mode:
		set_process(_mp_active and _mp_host)
		return
	var crown = _tower_manager.get_tower(int(_layout.get("crown_tower_id")))
	if crown == null:
		push_error("Level: Crown Hunt layout has no valid crown tower")
		_crown_mode = false
		set_process(_mp_active and _mp_host)
		return
	_crown_tower_id = crown.id
	_crown_hold_seconds = maxf(1.0, float(_layout.get("crown_hold_seconds")))
	_crown_hold_time = 0.0
	_crown_hud_accum = 0.0
	_crown_single_holder = crown.owner_type
	_mp_crown_last_owner = crown.owner_type
	for ai in _ais:
		ai.priority_tower_id = _crown_tower_id
	_hud.show_crown_hunt(_crown_hold_seconds)
	for tower_id in _tower_views:
		if int(tower_id) == _crown_tower_id:
			var view = _tower_views[tower_id]
			if view != null and view.has_method("set_crown"):
				view.set_crown(true)
	_update_crown_hud()
	set_process(_mp_host if _mp_active else true)

func _process(delta: float) -> void:
	if not get_tree().paused:
		_flush_hud_throttled(delta)
	if _mp_active:
		if _game_over or not _mp_host:
			return
		_mp_host_process(delta)
		return
	if _ironwall_mode:
		if _game_over or get_tree().paused:
			return
		_process_ironwall(delta)
		return
	if not _crown_mode or _game_over:
		return
	var crown = _tower_manager.get_tower(_crown_tower_id)
	if crown == null:
		return
	var owner_type: int = crown.owner_type
	var player_holds: bool = owner_type == TowerData.Owner.PLAYER
	var enemy_holds: bool = owner_type == TowerData.Owner.ENEMY or owner_type == TowerData.Owner.ENEMY2
	if player_holds or enemy_holds:
		# Either side can win by holding the crown; a change of holder resets
		# the shared countdown.
		if owner_type != _crown_single_holder:
			_crown_hold_time = 0.0
			_crown_single_holder = owner_type
		_crown_hold_time = minf(_crown_hold_time + delta, _crown_hold_seconds)
	else:
		_crown_hold_time = 0.0
		_crown_single_holder = TowerData.Owner.NEUTRAL
	_crown_hud_accum += delta
	if _crown_hud_accum >= 0.1 or _crown_hold_time >= _crown_hold_seconds:
		_crown_hud_accum = 0.0
		_update_crown_hud()
	if _crown_hold_time >= _crown_hold_seconds:
		if _crown_single_holder == TowerData.Owner.PLAYER:
			_show_result(true)
		else:
			_show_result(false, "The enemy held the Crown Tower for %d seconds. The crown is lost." % int(round(_crown_hold_seconds)))

# --- Ironwall Siege ------------------------------------------------------

func _setup_ironwall_siege() -> void:
	if not _ironwall_mode:
		return
	_citadel_tower_id = int(_layout.get("citadel_tower_id"))
	_camp_tower_id = int(_layout.get("camp_tower_id"))
	_citadel_hold_seconds = maxf(1.0, float(_layout.get("citadel_hold_seconds")))
	var citadel = _tower_manager.get_tower(_citadel_tower_id)
	var camp = _tower_manager.get_tower(_camp_tower_id)
	if citadel == null or camp == null:
		push_error("Level: Ironwall Siege layout has no valid Citadel/Camp towers")
		_ironwall_mode = false
		set_process(_mp_active and _mp_host)
		return
	# Wall layer names + count for the HUD tracker and AI planner.
	var layer_count := 0
	for wall in _tower_manager.get_walls():
		if wall != null:
			layer_count = maxi(layer_count, int(wall.get("layer_index")))
	for tower in _tower_manager.get_towers():
		if int(tower.role) == TowerData.Role.GATE:
			layer_count = maxi(layer_count, int(tower.layer_index))
	layer_count = maxi(layer_count, 1)
	_ironwall_layer_names = []
	var names_value: Variant = _layout.get("siege_layer_names")
	for i in range(1, layer_count + 1):
		var layer_name := _default_ironwall_layer_name(i, layer_count)
		if typeof(names_value) == TYPE_PACKED_STRING_ARRAY:
			var names: PackedStringArray = names_value
			if names.size() >= i and not names[i - 1].is_empty():
				layer_name = names[i - 1]
		elif typeof(names_value) == TYPE_ARRAY:
			var names_arr: Array = names_value
			if names_arr.size() >= i and str(names_arr[i - 1]) != "":
				layer_name = str(names_arr[i - 1])
		_ironwall_layer_names.append(layer_name)
	# HUD objective card + markers.
	_hud.show_ironwall_siege(_ironwall_layer_names, _citadel_hold_seconds, _multi_enemy)
	_hud.show_ironwall_royal_bar()
	_update_ironwall_royal_bar()
	for tower_id in _tower_views:
		var view = _tower_views[tower_id]
		if view == null or not view.has_method("set_crown"):
			continue
		if int(tower_id) == _citadel_tower_id:
			view.set_crown(true, Color(1.0, 0.76, 0.3))
		elif int(tower_id) == _camp_tower_id:
			view.set_crown(true, Color(0.55, 0.78, 1.0))
		else:
			var crown_tower = _tower_manager.get_tower(int(tower_id))
			if crown_tower != null and int(crown_tower.role) == TowerData.Role.WAR_CAMP:
				view.set_crown(true, Color(0.78, 0.52, 1.0))
	# Give every AI the same home layer as its base so the breach planner
	# walks walls from its side toward the enemy Camp.
	var max_layer := 0
	for tower in _tower_manager.get_towers():
		max_layer = maxi(max_layer, int(tower.layer_index))
	for ai in _ais:
		if ai.has_method("setup_siege"):
			ai.setup_siege(max_layer)
	_setup_ironwall_tower_abilities()
	# Apply persisted/restored Capacity abilities now that ability tables are
	# loaded (the earlier capacity pass ran while abilities were still empty).
	_recalculate_capacities()
	_update_ironwall_hud()
	set_process(true)

static func _default_ironwall_layer_name(index: int, count: int) -> String:
	if index == 1:
		return "Outer Wall"
	if index == count:
		return "Inner Wall"
	if count == 3:
		return "Middle Wall"
	return "Wall %d" % index

func _process_ironwall(delta: float) -> void:
	var citadel = _tower_manager.get_tower(_citadel_tower_id)
	var camp = _tower_manager.get_tower(_camp_tower_id)
	if citadel == null or camp == null:
		return
	_tick_ironwall_economy(delta)
	if citadel.owner_type == TowerData.Owner.PLAYER:
		_player_hold_time = minf(_player_hold_time + delta, _citadel_hold_seconds)
	else:
		_player_hold_time = 0.0
	if ENEMY_OWNERS.has(camp.owner_type):
		_enemy_hold_time = minf(_enemy_hold_time + delta, _citadel_hold_seconds)
	else:
		_enemy_hold_time = 0.0
	_ironwall_hud_accum += delta
	if _ironwall_hud_accum >= 0.1 or _player_hold_time >= _citadel_hold_seconds or _enemy_hold_time >= _citadel_hold_seconds:
		_ironwall_hud_accum = 0.0
		_update_ironwall_hud()
	if _enemy_hold_time >= _citadel_hold_seconds:
		_show_result(false, "The enemy captured your Camp Keep and held it for %d seconds." % int(round(_citadel_hold_seconds)))
		return
	if _player_hold_time >= _citadel_hold_seconds:
		_show_result(true)
		return
	_snapshot_accum += delta
	if _snapshot_accum >= IRONWALL_SNAPSHOT_INTERVAL:
		_snapshot_accum = 0.0
		_save_ironwall_snapshot()

func _update_ironwall_hud() -> void:
	if not _ironwall_mode:
		return
	var citadel = _tower_manager.get_tower(_citadel_tower_id)
	var camp = _tower_manager.get_tower(_camp_tower_id)
	var states: Array = []
	for layer in range(1, _ironwall_layer_names.size() + 1):
		# Bitmask per layer: 1 player, 2 ENEMY, 4 rival ENEMY2.
		var state := 0
		for tower in _tower_manager.get_towers():
			if int(tower.role) != TowerData.Role.GATE or int(tower.layer_index) != layer:
				continue
			match int(tower.owner_type):
				TowerData.Owner.PLAYER:
					state |= 1
				TowerData.Owner.ENEMY:
					state |= 2
				TowerData.Owner.ENEMY2:
					state |= 4
		states.append(state)
	var status := "Capture a gate keep"
	var color := Color(1.0, 0.9, 0.65)
	var held := 0.0
	if _enemy_hold_time > 0.0 and camp != null and ENEMY_OWNERS.has(camp.owner_type):
		status = "Camp Keep falling!"
		color = Color(1.0, 0.5, 0.42)
		held = _enemy_hold_time
	elif _player_hold_time > 0.0 and citadel != null and citadel.owner_type == TowerData.Owner.PLAYER:
		status = "Holding the Citadel!"
		color = Color(1.0, 0.84, 0.36)
		held = _player_hold_time
	elif citadel != null and citadel.owner_type == TowerData.Owner.PLAYER:
		status = "Hold the Citadel!"
		color = Color(1.0, 0.84, 0.36)
	elif citadel != null and ENEMY_OWNERS.has(citadel.owner_type):
		status = "Take the Citadel"
	elif citadel != null:
		status = "Capture the Citadel"
	_hud.set_ironwall_state(status, held, _citadel_hold_seconds, color, states)
	_hud.set_ironwall_gold(_player_gold, _player_gold_income())
	if _ability_panel != null and _ability_panel.visible:
		_ability_panel.call("update_resources", _player_gold, CampaignManager.get_coins())

func _build_ironwall_snapshot() -> Dictionary:
	var tower_states: Array = []
	for tower in _tower_manager.get_towers():
		tower_states.append({
			"id": int(tower.id),
			"owner": int(tower.owner_type),
			"soldiers": int(tower.soldier_count),
			"accum": float(tower.production_accum),
		})
	return {
		"version": 3,
		"layout_version": _current_layout_version(),
		"level_id": _level_id,
		"difficulty": _difficulty,
		"towers": tower_states,
		"armies": _army_manager.get_snapshot(),
		"player_hold": _player_hold_time,
		"enemy_hold": _enemy_hold_time,
		"ad_reward_applied": _ad_reward_applied,
		"player_gold": _player_gold,
		"ai_golds": _snapshot_ai_golds(),
		"enemy_abilities": _snapshot_enemy_abilities(),
	}

func _snapshot_ai_golds() -> Dictionary:
	var out := {}
	for owner in ENEMY_OWNERS:
		out[str(owner)] = _get_ai_gold(owner)
	return out

func _snapshot_enemy_abilities() -> Dictionary:
	var out := {}
	for key in _enemy_tower_abilities.keys():
		var tower_id: int = int(str(key))
		if tower_id <= 0:
			continue
		out[str(tower_id)] = _enemy_ability_levels(tower_id)
	return out

func _restore_enemy_ability_table(value: Variant) -> Dictionary:
	var out := {}
	if typeof(value) != TYPE_DICTIONARY:
		return out
	var source: Dictionary = value
	for key in source.keys():
		var tower_id: int = int(str(key))
		if tower_id <= 0:
			continue
		var entry_value: Variant = source[key]
		if typeof(entry_value) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = entry_value
		var levels := {"volley": 0, "reinforce": 0, "capacity": 0}
		for id in IronwallAbilities.ORDER:
			var ability_id: String = str(id)
			levels[ability_id] = clampi(int(entry.get(ability_id, 0)), 0, IronwallAbilities.MAX_LEVEL)
		out[tower_id] = levels
	return out

func _save_ironwall_snapshot() -> void:
	if not _ironwall_mode or _mp_active or _game_over or _restoring_snapshot:
		return
	if _tower_manager == null or _tower_manager.get_tower_count() <= 0:
		return
	CampaignManager.set_ironwall_in_progress(_level_id, _difficulty, _build_ironwall_snapshot())

func _clear_ironwall_snapshot() -> void:
	if not _ironwall_mode or _mp_active:
		return
	CampaignManager.clear_ironwall_in_progress(_level_id, _difficulty)

func _current_layout_version() -> int:
	var value: Variant = _layout.get("layout_version") if _layout != null else 1
	if typeof(value) == TYPE_INT:
		return int(value)
	return 1

func _restore_ironwall_snapshot_if_any() -> void:
	var snapshot: Dictionary = CampaignManager.get_ironwall_in_progress(_level_id, _difficulty)
	if snapshot.is_empty():
		return
	var snapshot_layout_version: int = int(snapshot.get("layout_version", 1))
	if snapshot_layout_version != _current_layout_version():
		# Layout family changed (e.g. old rectangular Ironwall save): discard
		# the stale battle so towers are never restored onto wrong new towers.
		CampaignManager.clear_ironwall_in_progress(_level_id, _difficulty, false)
		return
	var towers_value: Variant = snapshot.get("towers", [])
	if typeof(towers_value) != TYPE_ARRAY or (towers_value as Array).is_empty():
		return
	_restoring_snapshot = true
	_citadel_hold_seconds = maxf(1.0, float(_layout.get("citadel_hold_seconds")))
	for item in (towers_value as Array):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = item
		var tower = _tower_manager.get_tower(int(entry.get("id", -1)))
		if tower == null:
			continue
		var new_owner: int = int(entry.get("owner", tower.owner_type))
		tower.owner_type = new_owner
		tower.soldier_count = maxi(0, int(entry.get("soldiers", tower.soldier_count)))
		tower.production_accum = float(entry.get("accum", 0.0))
		var view = _tower_views.get(tower.id, null)
		if view != null:
			view.update_ownership(new_owner, false)
			view.update_soldier_count(tower.soldier_count)
		_known_owners[tower.id] = new_owner
	_territory.build(_tower_manager.get_towers())
	_player_hold_time = clampf(float(snapshot.get("player_hold", 0.0)), 0.0, _citadel_hold_seconds)
	_enemy_hold_time = clampf(float(snapshot.get("enemy_hold", 0.0)), 0.0, _citadel_hold_seconds)
	var ad_value: Variant = snapshot.get("ad_reward_applied", false)
	_ad_reward_applied = _as_bool_value(ad_value)
	var armies_value: Variant = snapshot.get("armies", {})
	if typeof(armies_value) == TYPE_DICTIONARY:
		_army_manager.restore_snapshot(armies_value)
	_player_gold = maxf(0.0, float(snapshot.get("player_gold", 0.0)))
	_ai_golds = {}
	var ai_golds_value: Variant = snapshot.get("ai_golds", null)
	if typeof(ai_golds_value) == TYPE_DICTIONARY:
		var ai_golds_dict: Dictionary = ai_golds_value
		for key in ai_golds_dict.keys():
			var owner_id: int = int(str(key))
			if ENEMY_OWNERS.has(owner_id):
				_ai_golds[owner_id] = maxf(0.0, float(ai_golds_dict[key]))
	else:
		# v2 snapshots kept a single enemy pool (used by ENEMY).
		_ai_golds[TowerData.Owner.ENEMY] = maxf(0.0, float(snapshot.get("enemy_gold", 0.0)))
	_enemy_tower_abilities = _restore_enemy_ability_table(snapshot.get("enemy_abilities", {}))
	_city.build(_territory, _tower_manager.get_towers(), _royal_city_types(), _ironwall_mode, _tower_manager.get_walls())
	_scenery.build(_territory, _tower_manager.get_towers())
	_player_city_count = int(_territory.get_owner_city_count(_local_owner_type()))
	_refresh_player_march_speed()
	_snapshot_accum = 0.0
	_restoring_snapshot = false
	if _ad_reward_applied:
		_refresh_ad_button()

static func _as_bool_value(value: Variant) -> bool:
	match typeof(value):
		TYPE_BOOL:
			return value
		TYPE_INT, TYPE_FLOAT:
			return int(value) != 0
	return false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if _ironwall_mode and not _mp_active and not _game_over and not _ad_in_progress:
			_save_ironwall_snapshot()
			get_tree().paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		if _ironwall_mode and not _mp_active:
			if get_tree().paused:
				get_tree().paused = false
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _ironwall_mode and not _mp_active and not _game_over:
			_save_ironwall_snapshot()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _ironwall_mode and not _mp_active and not _game_over:
			_on_back_pressed()

func _mp_host_process(delta: float) -> void:
	if _crown_mode:
		var crown = _tower_manager.get_tower(_crown_tower_id)
		var owner_type: int = crown.owner_type if crown != null else TowerData.Owner.NEUTRAL
		if owner_type == TowerData.Owner.PLAYER or owner_type == TowerData.Owner.ENEMY:
			if _mp_crown_last_owner != owner_type:
				_crown_hold_time = 0.0
				_mp_crown_last_owner = owner_type
			_crown_hold_time = minf(_crown_hold_time + delta, _crown_hold_seconds)
			_crown_hud_accum += delta
			if _crown_hud_accum >= 0.1 or _crown_hold_time >= _crown_hold_seconds:
				_crown_hud_accum = 0.0
				_update_crown_hud()
			if _crown_hold_time >= _crown_hold_seconds:
				_mp_finish(owner_type, "crown")
				return
		else:
			_crown_hold_time = 0.0
			_mp_crown_last_owner = TowerData.Owner.NEUTRAL
			_crown_hud_accum += delta
			if _crown_hud_accum >= 0.1:
				_crown_hud_accum = 0.0
				_update_crown_hud()
	_mp_snapshot_accum += delta
	if _mp_snapshot_accum >= MP_SNAPSHOT_INTERVAL:
		_mp_snapshot_accum = 0.0
		_send_mp_snapshot()

func _send_mp_snapshot() -> void:
	if not _mp_active or not _mp_host:
		return
	var tower_data: Array = []
	for tower in _tower_manager.get_towers():
		tower_data.append({
			"id": tower.id,
			"owner": tower.owner_type,
			"soldiers": tower.soldier_count,
		})
	MultiplayerManager.send_relay({
		"type": "snapshot",
		"towers": tower_data,
		"crown_time": _crown_hold_time,
	})

func _update_crown_hud() -> void:
	if not _crown_mode:
		return
	var crown = _tower_manager.get_tower(_crown_tower_id)
	var owner_type: int = TowerData.Owner.NEUTRAL
	if crown != null:
		owner_type = crown.owner_type
	var status := "Crown is neutral"
	var color := Color(1.0, 0.9, 0.65)
	if _mp_active:
		if owner_type == _mp_local_owner:
			status = "You hold the crown"
			color = Color(0.62, 0.88, 1.0)
		elif owner_type == _mp_remote_owner:
			status = "Opponent holds the crown"
			color = Color(1.0, 0.55, 0.45)
	else:
		if owner_type == TowerData.Owner.PLAYER:
			status = "You hold the crown"
			color = Color(0.62, 0.88, 1.0)
		elif owner_type == TowerData.Owner.ENEMY or owner_type == TowerData.Owner.ENEMY2:
			status = "Enemy holds the crown"
			color = Color(1.0, 0.55, 0.45)
	_hud.set_crown_state(status, _crown_hold_time, _crown_hold_seconds, color)

func _check_game_over() -> void:
	if _game_over:
		return
	if _mp_active:
		if _mp_host:
			_mp_check_host_game_over()
		return
	if _crown_mode:
		if _tower_manager.get_owned_tower_count(TowerData.Owner.PLAYER) == 0:
			_show_result(false)
		return
	if _ironwall_mode:
		if _tower_manager.get_owned_tower_count(TowerData.Owner.PLAYER) == 0:
			_show_result(false, "Your army was wiped out and your Camp Keep fell.")
		return
	var total: int = _tower_manager.get_tower_count()
	if _tower_manager.get_owned_tower_count(TowerData.Owner.PLAYER) == total:
		_show_result(true)
		return
	# Defeat: the enemy factions together hold every tower (identical to the
	# old rule on single-enemy levels 1-6). With two enemies (levels 7+) the
	# player also loses as soon as they hold no tower at all, so they never
	# wait while the two enemies fight over the remaining towers.
	var enemy_total := 0
	for enemy_owner in ENEMY_OWNERS:
		enemy_total += int(_tower_manager.get_owned_tower_count(enemy_owner))
	if enemy_total == total:
		_show_result(false)
	elif _multi_enemy and _tower_manager.get_owned_tower_count(TowerData.Owner.PLAYER) == 0:
		_show_result(false)

func _show_result(victory: bool, crown_defeat_reason: String = "") -> void:
	_game_over = true
	if _royal_strike_timer != null:
		_royal_strike_timer.stop()
	if _ability_timer != null:
		_ability_timer.stop()
	_hide_tower_ability_panel()
	# Music fades out under the result jingle; Retry restarts the gameplay
	# track and Continue/Back return to the menu track.
	AudioManager.stop_music(0.8)
	AudioManager.play_sfx(&"victory" if victory else &"defeat")
	_drag_source = -1
	_drag_target = -1
	if _ironwall_mode and not _mp_active:
		_clear_ironwall_snapshot()
		if victory:
			var ironwall_result: Dictionary = CampaignManager.record_ironwall_victory(_level_id, _difficulty)
			var ironwall_title := "Ironwall %d" % _level_id
			var ironwall_level = CampaignManager.get_ironwall_level(_level_id)
			if ironwall_level != null:
				ironwall_title = ironwall_level.get_title()
			var ironwall_message := "You captured the Citadel and held it for %d seconds." % int(round(_citadel_hold_seconds))
			if not bool(ironwall_result.get("first_clear", true)):
				ironwall_message += "\nStage cleared again."
			_result_screen.show_ironwall_victory(ironwall_title, ironwall_result, ironwall_message)
		else:
			var ironwall_defeat := crown_defeat_reason
			if ironwall_defeat.is_empty():
				ironwall_defeat = "Your Camp Keep fell and the enemy held the Citadel."
			_result_screen.show_ironwall_defeat(ironwall_defeat)
		return
	if _crown_mode:
		if victory:
			var crown_result: Dictionary = CampaignManager.record_crown_victory(_level_id, _difficulty)
			var crown_title := "Crown %d" % _level_id
			var crown_level = CampaignManager.get_crown_level(_level_id)
			if crown_level != null:
				crown_title = crown_level.get_title()
			var crown_message := "You held the Crown Tower for %d seconds." % int(round(_crown_hold_seconds))
			if not bool(crown_result.get("first_clear", true)):
				crown_message += "\nCrown secured again."
			_result_screen.show_crown_result(true, crown_title, crown_message)
		else:
			var defeat_message := crown_defeat_reason
			if defeat_message.is_empty():
				defeat_message = "You lost all of your towers. The crown slipped away."
			_result_screen.show_crown_result(false, "", defeat_message)
		return
	if victory:
		# The only place a victory is recorded: marks just this level and the
		# difficulty of this run, awards its medal, pays its reward once and
		# saves immediately. Defeat and quitting never reach this.
		var result: Dictionary = CampaignManager.record_victory(_level_id, _difficulty)
		var title: String = "Level %d" % _level_id
		var level = CampaignManager.get_level(_level_id)
		if level != null:
			title = level.get_title()
		var message := "You captured every tower."
		var unlocked_id: int = int(result.get("unlocked_level_id", -1))
		if unlocked_id != -1:
			var unlocked_d: int = int(result.get("unlocked_difficulty", _difficulty))
			message += "\nLevel %d (%s) has been unlocked." % [unlocked_id, DifficultyPresets.label_for(unlocked_d)]
		elif CampaignManager.get_next_level_id(_level_id) == -1:
			message += "\nCampaign complete!"
		_result_screen.show_victory(title, result, message)
	else:
		var defeat_text := "The enemy captured every tower."
		if _multi_enemy:
			defeat_text = "You lost all of your towers."
		_result_screen.show_result(false, defeat_text)

func _on_tutorial_highlight(kind: String, tower_id: int) -> void:
	if kind == "player_tower":
		_pulse_tower_highlight(tower_id)
	elif kind == "capacity":
		_hud.pulse_capacity()

func _pulse_tower_highlight(tower_id: int) -> void:
	var view = _tower_views.get(tower_id, null)
	if view == null:
		return
	view.set_highlight(true, Color(1.0, 0.9, 0.4))
	await get_tree().create_timer(5.0).timeout
	if tower_id != _drag_source and tower_id != _drag_target:
		view.set_highlight(false)

# --- Rewarded ads (Tapsell Mediation, one per stage attempt) -------------

func _setup_rewarded_ads() -> void:
	_ad_attempt_id = "%s-%s-%d" % [str(_level_id), str(Time.get_ticks_msec()), randi()]
	_ad_reward_applied = false
	if not has_node("/root/RewardedAdsManager"):
		_hud.set_ad_button_state("Watch Video — +10 Soldiers to Every Owned Tower", true, false)
		return
	RewardedAdsManager.begin_stage_attempt(_ad_attempt_id)
	_connect_rewarded_ads_signals()
	_refresh_ad_button()
	if not RewardedAdsManager.has_claimed_reward_this_attempt():
		RewardedAdsManager.load_rewarded_ad("level_bonus")

func _connect_rewarded_ads_signals() -> void:
	_connect_ads_signal("initialization_completed", Callable(self, "_on_ads_initialization_completed"))
	_connect_ads_signal("ad_loaded", Callable(self, "_on_ad_loaded"))
	_connect_ads_signal("ad_load_failed", Callable(self, "_on_ad_load_failed"))
	_connect_ads_signal("ad_opened", Callable(self, "_on_ad_opened"))
	_connect_ads_signal("ad_closed", Callable(self, "_on_ad_closed"))
	_connect_ads_signal("reward_earned", Callable(self, "_on_reward_earned"))
	_connect_ads_signal("ad_show_failed", Callable(self, "_on_ad_show_failed"))

func _connect_ads_signal(signal_name: String, callable: Callable) -> void:
	if not RewardedAdsManager.has_signal(signal_name):
		return
	if not RewardedAdsManager.is_connected(signal_name, callable):
		RewardedAdsManager.connect(signal_name, callable)

func _disconnect_rewarded_ads_signals() -> void:
	_disconnect_ads_signal("initialization_completed", Callable(self, "_on_ads_initialization_completed"))
	_disconnect_ads_signal("ad_loaded", Callable(self, "_on_ad_loaded"))
	_disconnect_ads_signal("ad_load_failed", Callable(self, "_on_ad_load_failed"))
	_disconnect_ads_signal("ad_opened", Callable(self, "_on_ad_opened"))
	_disconnect_ads_signal("ad_closed", Callable(self, "_on_ad_closed"))
	_disconnect_ads_signal("reward_earned", Callable(self, "_on_reward_earned"))
	_disconnect_ads_signal("ad_show_failed", Callable(self, "_on_ad_show_failed"))

func _disconnect_ads_signal(signal_name: String, callable: Callable) -> void:
	if RewardedAdsManager.has_signal(signal_name) and RewardedAdsManager.is_connected(signal_name, callable):
		RewardedAdsManager.disconnect(signal_name, callable)

func _refresh_ad_button() -> void:
	if _ad_reward_applied or RewardedAdsManager.has_claimed_reward_this_attempt():
		_hud.set_ad_button_state("Reward claimed", true, false)
		return
	_hud.set_ad_button_state("Watch Video — +10 Soldiers to Every Owned Tower", false, true)

func _is_active_combat() -> bool:
	# "Active combat" means soldiers are currently moving/being dispatched.
	return _army_manager.get_active_soldier_count() > 0 or _army_manager.get_queued_soldier_count() > 0

func _on_ad_reward_pressed() -> void:
	if _mp_active or _game_over or _ad_reward_applied:
		return
	if not RewardedAdsManager.can_claim_reward_this_attempt():
		_hud.show_ad_notice("Ad reward already used for this attempt.", true)
		_refresh_ad_button()
		return
	if _is_active_combat():
		_hud.show_ad_notice("Wait for active combat to finish before watching.", true)
		return
	if not RewardedAdsManager.is_ad_ready("level_bonus"):
		_hud.show_ad_notice("Ad is not ready yet. Please try again.", true)
		RewardedAdsManager.load_rewarded_ad("level_bonus")
		return
	_hud.set_ad_button_state("Loading ad...", true, true)
	_ad_in_progress = true
	RewardedAdsManager.show_rewarded_ad("level_bonus")

func _on_ads_initialization_completed(success: bool, message: String) -> void:
	if success:
		return
	_ad_in_progress = false
	if _ad_reward_applied or _game_over:
		return
	var text := "Ad unavailable. Please try again later."
	if OS.is_debug_build() and not message.is_empty():
		text = "Ad error: %s" % message
	_hud.show_ad_notice(text, true)

func _on_ad_loaded(_placement: String) -> void:
	if not _ad_reward_applied and not _game_over:
		_refresh_ad_button()

func _on_ad_load_failed(_placement: String, message: String) -> void:
	if not _ad_reward_applied and not _game_over:
		_refresh_ad_button()
		if OS.is_debug_build() and not message.is_empty():
			_hud.show_ad_notice("Ad error: %s" % message, true)

func _on_ad_opened(_placement: String) -> void:
	# Ad is showing; keep button disabled to prevent double taps.
	_hud.set_ad_button_state("Ad playing...", true, true)

func _on_ad_closed(_placement: String) -> void:
	_ad_in_progress = false
	if _ad_reward_applied or RewardedAdsManager.has_claimed_reward_this_attempt():
		_hud.set_ad_button_state("Reward claimed", true, false)
		return
	_refresh_ad_button()
	# No reward on close-only. Preload for no-op is pointless because one-per-attempt.

func _on_ad_show_failed(_placement: String, message: String) -> void:
	_ad_in_progress = false
	if _ad_reward_applied or RewardedAdsManager.has_claimed_reward_this_attempt():
		_refresh_ad_button()
		return
	var text := "Ad unavailable. Please try again later."
	if OS.is_debug_build() and not message.is_empty():
		text = "Ad error: %s" % message
	_hud.show_ad_notice(text, true)
	_refresh_ad_button()
	RewardedAdsManager.load_rewarded_ad("level_bonus")

func _on_reward_earned(_placement: String) -> void:
	# Grant ONLY on verified rewarded callback (RewardedAdsManager emits this
	# only after provider reward). Local guard prevents duplicate application.
	_ad_in_progress = false
	if _mp_active or _ad_reward_applied:
		return
	if _game_over:
		return
	_ad_reward_applied = true
	var affected: int = _tower_manager.add_soldiers_to_owner(TowerData.Owner.PLAYER, 10)
	_update_hud()
	_hud.show_ad_notice("+10 soldiers added to %d player towers." % affected, false)
	_hud.set_ad_button_state("Reward claimed", true, false)
	# One successful ad per attempt: do not load/show again.

func _exit_tree() -> void:
	if _ironwall_mode and not _mp_active and not _game_over and not _restoring_snapshot:
		_save_ironwall_snapshot()
	if _mp_active:
		_mp_disconnect_hooks()
	_disconnect_rewarded_ads_signals()

# --- UI buttons ----------------------------------------------------------

func _on_back_pressed() -> void:
	if _mp_active:
		_mp_peer_gone_handled = true
		MultiplayerManager.leave_match()
		get_tree().change_scene_to_file("res://scenes/menus/main_menu.tscn")
		return
	if _ironwall_mode:
		_save_ironwall_snapshot()
		CampaignManager.request_open_ironwall_panel()
		get_tree().change_scene_to_file("res://scenes/menus/campaign_select.tscn")
		return
	if _crown_mode:
		CampaignManager.request_open_crown_panel()
	get_tree().change_scene_to_file("res://scenes/menus/campaign_select.tscn")

func _on_retry_pressed() -> void:
	if _mp_active:
		if _mp_host:
			MultiplayerManager.send_relay({"type": "rematch_start"})
			get_tree().reload_current_scene()
		return
	if _ironwall_mode:
		_clear_ironwall_snapshot()
	get_tree().reload_current_scene()
