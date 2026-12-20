extends Control
## Shared map screen for the normal Campaign and the separate Crown Hunt
## challenge map: a vertically scrolling low-poly map (campaign_map) with drag
## scrolling + inertia, wheel scrolling, parallax clouds, a top bar with map
## switcher tabs (Campaign / Crown), and the animated level panel. Everything
## is built from CampaignManager's level lists, so new levels need no UI
## changes. Dragging past DRAG_THRESHOLD never selects a level.

const CampaignMap := preload("res://scripts/ui/campaign_map.gd")
const CloudLayer := preload("res://scripts/ui/cloud_layer.gd")
const LevelPanel := preload("res://scripts/ui/level_panel.gd")
const GameIcon := preload("res://scripts/ui/game_icon.gd")
const UiArt := preload("res://scripts/ui/ui_art.gd")
const NavIcon := preload("res://scripts/ui/nav_icon.gd")
const ShopIcon := preload("res://scripts/ui/shop_icon.gd")
const ShopPanel := preload("res://scripts/ui/shop_panel.gd")
const OfflineRewardPopup := preload("res://scripts/settlement/offline_reward_popup.gd")
const SettlementScene := preload("res://scenes/settlement/settlement.tscn")
const MapAdButton := preload("res://scripts/ui/map_ad_button.gd")
const RoyalBuildingsPanel := preload("res://scripts/ui/royal_buildings_panel.gd")
const RoyalBuildingsIcon := preload("res://scripts/ui/royal_buildings_icon.gd")
const LoadingScreen := preload("res://scripts/ui/loading_screen.gd")

const SETTLEMENT_SCENE := "res://scenes/settlement/settlement.tscn"
const LEVEL_SCENE_PATH := "res://scenes/levels/level.tscn"
enum MapMode { CAMPAIGN, CROWN, IRONWALL }
## Minimum time the loading page stays visible so it never flashes abruptly.
const LEVEL_LOAD_MIN_TIME := 0.55
const BAR_HEIGHT := 76.0
const DRAG_THRESHOLD := 12.0
## Fraction of scroll velocity kept after one second of coasting.
const FRICTION := 0.05
const WHEEL_IMPULSE := 1100.0
const MAX_SPEED := 4000.0
## Where the focused level sits on screen (0 = top, 1 = bottom).
const FOCUS_RATIO := 0.58

var _view: Control
var _map: CampaignMap
var _clouds: CloudLayer
var _panel: LevelPanel
var _bg: ColorRect
var _coins: Label
var _gems: Label
var _medals: Label
var _crown_count_label: Label
var _ironwall_count_label: Label
var _village_button: Button
var _shop_button: Button
var _campaign_tab: Button
var _crown_tab: Button
var _ironwall_tab: Button
var _title_label: Label
var _campaign_pills: Array[Control] = []
var _crown_pill: Control
var _ironwall_pill: Control
var _gems_pill: Control
var _toast: Label
var _toast_tween: Tween
## TEMPORARY developer button (debug runs only): toggles unlock-all for testing.
var _dev_button: Button
var _coin_pill: Control
var _shop: ShopPanel
var _royal_button: Button
var _royal_panel: RoyalBuildingsPanel
## Map rewarded-video button (shared by the Campaign and Crown Hunt maps).
var _map_ad_button: MapAdButton
var _map_ad_ready := false
var _map_ad_loading := false
var _map_ad_showing := false
var _map_ad_waiting_reward := false
var _map_ad_pending_show := false
var _map_ad_attempt_seq := 0
var _map_ad_generation := 0
var _map_ad_reward_coins := 0
var _loading_screen: LoadingScreen
var _loading_active := false
var _loading_force_sync := false
var _loading_elapsed := 0.0
var _loading_level_id := 1
var _loading_difficulty := 1
var _loading_mode: int = MapMode.CAMPAIGN
var _loading_resume := true
var _loading_progress: Array = []
var _transition: ColorRect
## All campaign-map widgets live under this container so they can be hidden
## while the village is open (no background redraw, instant return, no rebake).
var _campaign_content: Control
## Village screen shown embedded over the campaign map; cached after first
## visit so round trips are instant instead of reloading both scenes.
var _settlement: Control = null
var _opening_settlement := false
var _map_mode: int = MapMode.CAMPAIGN
var _reveal_started := false
var _reveal_gen := 0
var _transition_tween: Tween

var _scroll := 0.0
var _applied_scroll := -INF
var _velocity := 0.0
var _auto := false
var _auto_target := 0.0
var _pressed := false
var _dragged := false
var _press_pos := Vector2.ZERO
var _last_motion_us := 0
var _touch_index := -1
var _laid_out := false
var _celebration: Dictionary = {}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	_map.celebration_finished.connect(_on_celebration_finished)
	_map.map_ready.connect(_on_map_ready)
	_panel.play_requested.connect(_on_play_requested)
	_panel.restart_requested.connect(_on_restart_requested)
	_panel.closed.connect(_on_overlay_closed)
	_shop.closed.connect(_on_overlay_closed)
	_royal_panel.closed.connect(_on_overlay_closed)
	CampaignManager.progression_changed.connect(_on_progression_changed)
	CampaignManager.wallet_changed.connect(_on_wallet_changed)
	CampaignManager.cosmetics_changed.connect(_on_cosmetics_changed)
	var open_mode: int = MapMode.CAMPAIGN
	if CampaignManager.consume_open_ironwall_panel() or CampaignManager.is_menu_ironwall_map():
		open_mode = MapMode.IRONWALL
	elif CampaignManager.consume_open_crown_panel() or CampaignManager.is_menu_crown_map():
		open_mode = MapMode.CROWN
	_map_mode = open_mode
	if _map_mode == MapMode.IRONWALL:
		CampaignManager.set_menu_ironwall_map(true)
	elif _map_mode == MapMode.CROWN:
		CampaignManager.set_menu_crown_map(true)
	else:
		CampaignManager.set_menu_crown_map(false)
		CampaignManager.set_menu_ironwall_map(false)
	_celebration = {} if _map_mode != MapMode.CAMPAIGN else CampaignManager.consume_celebration()
	_apply_map_mode()
	_update_map_ad_button()
	_connect_map_ad_signals()
	_prepare_map_ad()
	_view.resized.connect(_layout)
	_layout.call_deferred()
	# Keep the transition cover up until the first visible map chunk is baked,
	# then fade in at full frame rate (no slow procedural fallback frames shown).
	_begin_reveal_wait(1.5)
	_maybe_show_offline_reward.call_deferred()
	# The campaign map shares the menu theme; no-op when it is already playing.
	AudioManager.play_music(&"menu")

# --- UI construction -------------------------------------------------------

func _build() -> void:
	_campaign_content = Control.new()
	_campaign_content.name = "CampaignContent"
	_campaign_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_campaign_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_campaign_content)
	_bg = ColorRect.new()
	_bg.color = Color(0.46, 0.72, 0.32)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_campaign_content.add_child(_bg)
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.clip_contents = true
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_view_input)
	_view.mouse_exited.connect(func() -> void: _map.hover_id = -1)
	_campaign_content.add_child(_view)
	_map = CampaignMap.new()
	_view.add_child(_map)
	_clouds = CloudLayer.new()
	_clouds.set_anchors_preset(Control.PRESET_FULL_RECT)
	_campaign_content.add_child(_clouds)
	_build_top_bar()
	_build_map_ad_button()
	_toast = Label.new()
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_top = -96.0
	_toast.offset_bottom = -56.0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 20)
	_toast.add_theme_color_override("font_color", Color.WHITE)
	_toast.add_theme_constant_override("outline_size", 7)
	_toast.add_theme_color_override("font_outline_color", Color(0.25, 0.15, 0.08, 0.9))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.modulate.a = 0.0
	_campaign_content.add_child(_toast)
	_panel = LevelPanel.new()
	_campaign_content.add_child(_panel)
	_shop = ShopPanel.new()
	_campaign_content.add_child(_shop)
	_royal_panel = RoyalBuildingsPanel.new()
	_campaign_content.add_child(_royal_panel)
	_transition = ColorRect.new()
	_transition.color = Color(0.03, 0.06, 0.03)
	_transition.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition.modulate.a = 0.0
	_campaign_content.add_child(_transition)
	# Full-screen loading page shown when Play starts loading the level scene.
	_loading_screen = LoadingScreen.new()
	_loading_screen.name = "LoadingScreen"
	_campaign_content.add_child(_loading_screen)

func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	var box := UiArt.panel_style(Color(0.98, 0.92, 0.76, 0.96), Color(0.45, 0.3, 0.16), 0, 0)
	box.border_width_bottom = 4
	box.set_content_margin_all(10)
	box.content_margin_left = 14
	box.content_margin_right = 14
	bar.add_theme_stylebox_override("panel", box)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size = Vector2(0, BAR_HEIGHT)
	_campaign_content.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	bar.add_child(row)
	var back := Button.new()
	back.text = "< Back"
	back.focus_mode = Control.FOCUS_NONE
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(back, Color(0.8, 0.3, 0.24), 18)
	back.set_meta(&"ui_sound", &"back")
	back.pressed.connect(_on_back_pressed)
	row.add_child(back)
	# TEMPORARY developer testing button; never shown in release exports.
	if OS.is_debug_build():
		_dev_button = Button.new()
		_dev_button.focus_mode = Control.FOCUS_NONE
		_dev_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_dev_button.tooltip_text = "Developer testing: unlock every level and difficulty (temporary, not saved)"
		_dev_button.pressed.connect(_on_dev_unlock_pressed)
		row.add_child(_dev_button)
		_update_dev_button()
	# Map switcher tabs + village button, shown as icon buttons.
	_campaign_tab = Button.new()
	_campaign_tab.focus_mode = Control.FOCUS_NONE
	_campaign_tab.custom_minimum_size = Vector2(58, 46)
	_campaign_tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_campaign_tab.tooltip_text = "Switch to the Campaign map"
	_campaign_tab.set_meta(&"ui_sound", &"select")
	_campaign_tab.pressed.connect(_on_tab_pressed.bind(MapMode.CAMPAIGN))
	_attach_nav_icon(_campaign_tab, NavIcon.Kind.CAMPAIGN)
	row.add_child(_campaign_tab)
	_crown_tab = Button.new()
	_crown_tab.focus_mode = Control.FOCUS_NONE
	_crown_tab.custom_minimum_size = Vector2(58, 46)
	_crown_tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_crown_tab.tooltip_text = "Switch to the Crown Hunt map"
	_crown_tab.set_meta(&"ui_sound", &"select")
	_crown_tab.pressed.connect(_on_tab_pressed.bind(MapMode.CROWN))
	_attach_nav_icon(_crown_tab, NavIcon.Kind.CROWN)
	row.add_child(_crown_tab)
	_ironwall_tab = Button.new()
	_ironwall_tab.focus_mode = Control.FOCUS_NONE
	_ironwall_tab.custom_minimum_size = Vector2(58, 46)
	_ironwall_tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ironwall_tab.tooltip_text = "Switch to the Ironwall Siege map"
	_ironwall_tab.set_meta(&"ui_sound", &"select")
	_ironwall_tab.pressed.connect(_on_tab_pressed.bind(MapMode.IRONWALL))
	_attach_nav_icon(_ironwall_tab, NavIcon.Kind.IRONWALL)
	row.add_child(_ironwall_tab)
	_village_button = Button.new()
	_village_button.focus_mode = Control.FOCUS_NONE
	_village_button.custom_minimum_size = Vector2(58, 46)
	_village_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_village_button.tooltip_text = "Visit Riverbend village and build with your coins"
	UiArt.style_button(_village_button, Color(0.36, 0.66, 0.32), 16)
	# _open_settlement() plays its own confirm sound.
	_village_button.set_meta(&"ui_sound", &"")
	_village_button.pressed.connect(_open_settlement)
	_attach_nav_icon(_village_button, NavIcon.Kind.VILLAGE)
	row.add_child(_village_button)
	_title_label = Label.new()
	_title_label.text = "Campaign"
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 25)
	_title_label.add_theme_color_override("font_color", Color(0.35, 0.22, 0.12))
	row.add_child(_title_label)
	_shop_button = Button.new()
	_shop_button.focus_mode = Control.FOCUS_NONE
	_shop_button.custom_minimum_size = Vector2(58, 46)
	_shop_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_shop_button.tooltip_text = "Buy and equip colors, patterns, towers and troops"
	UiArt.style_button(_shop_button, Color(0.96, 0.62, 0.18), 17)
	var shop_button_icon := ShopIcon.new()
	shop_button_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop_button_icon.offset_left = 8
	shop_button_icon.offset_right = -8
	shop_button_icon.offset_top = 4
	shop_button_icon.offset_bottom = -5
	_shop_button.add_child(shop_button_icon)
	# The shop panel plays its own "open" sound.
	_shop_button.set_meta(&"ui_sound", &"")
	_shop_button.pressed.connect(_on_shop_pressed)
	row.add_child(_shop_button)
	_royal_button = Button.new()
	_royal_button.focus_mode = Control.FOCUS_NONE
	_royal_button.custom_minimum_size = Vector2(58, 46)
	_royal_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_royal_button.tooltip_text = "Royal Buildings: buy and upgrade permanent bonuses"
	UiArt.style_button(_royal_button, Color(0.5, 0.32, 0.62), 16)
	var royal_icon := RoyalBuildingsIcon.new()
	royal_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	royal_icon.offset_left = 6
	royal_icon.offset_right = -6
	royal_icon.offset_top = 3
	royal_icon.offset_bottom = -4
	_royal_button.add_child(royal_icon)
	_royal_button.set_meta(&"ui_sound", &"")
	_royal_button.pressed.connect(_on_royal_pressed)
	row.add_child(_royal_button)
	_medals = _counter(row, GameIcon.Kind.MEDAL, 2)
	_coins = _counter(row, GameIcon.Kind.COIN, 0, "", true)
	_gems = _counter(row, GameIcon.Kind.GEM, 0, "gems")
	_crown_count_label = _counter(row, GameIcon.Kind.CROWN, 0, "crown")
	_ironwall_count_label = _counter(row, GameIcon.Kind.IRONWALL, 0, "ironwall")
	_update_top_bar()

func _build_map_ad_button() -> void:
	_map_ad_button = MapAdButton.new()
	_map_ad_button.name = "MapAdButton"
	_map_ad_button.anchor_left = 0.0
	_map_ad_button.anchor_right = 0.0
	_map_ad_button.anchor_top = 1.0
	_map_ad_button.anchor_bottom = 1.0
	_map_ad_button.offset_left = 18.0
	_map_ad_button.offset_top = -78.0
	_map_ad_button.offset_right = 18.0 + MapAdButton.DESIGN_SIZE.x
	_map_ad_button.offset_bottom = -18.0
	_map_ad_button.tooltip_text = "Watch a video ad to earn coins"
	_map_ad_button.set_meta(&"ui_sound", &"select")
	_map_ad_button.pressed.connect(_on_map_ad_pressed)
	_campaign_content.add_child(_map_ad_button)

func _attach_nav_icon(button: Button, kind: int) -> void:
	var icon := NavIcon.new()
	icon.setup(kind)
	button.add_child(icon)
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 8
	icon.offset_right = -8
	icon.offset_top = 4
	icon.offset_bottom = -5

func _counter(parent: Control, kind: int, tier: int, special_pill: String = "", coin_pill: bool = false) -> Label:
	var pill := PanelContainer.new()
	var box := UiArt.panel_style(Color(0.36, 0.24, 0.14, 0.92), Color(0.25, 0.16, 0.08), 16, 2)
	box.shadow_size = 0
	box.content_margin_left = 8
	box.content_margin_right = 12
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", box)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(pill)
	if special_pill == "crown":
		_crown_pill = pill
		pill.visible = false
	elif special_pill == "ironwall":
		_ironwall_pill = pill
		pill.visible = false
	elif special_pill == "gems":
		_gems_pill = pill
	elif coin_pill:
		# The coin wallet stays visible on every map because the map video ad
		# rewards coins and updates this counter.
		_coin_pill = pill
	else:
		_campaign_pills.append(pill)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	pill.add_child(h)
	var icon := GameIcon.new()
	icon.custom_minimum_size = Vector2(26, 26)
	h.add_child(icon)
	icon.setup(kind, tier, true, false)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	return l

func _apply_map_mode() -> void:
	var levels: Array = CampaignManager.get_level_list()
	if _map_mode == MapMode.CROWN:
		levels = CampaignManager.get_crown_level_list()
	elif _map_mode == MapMode.IRONWALL:
		levels = CampaignManager.get_ironwall_level_list()
	_map.setup(levels, _map_mode)
	_map.hover_id = -1
	_map.hover_settlement = false
	if _map_mode == MapMode.CROWN:
		_bg.color = Color(0.28, 0.19, 0.36)
	elif _map_mode == MapMode.IRONWALL:
		_bg.color = Color(0.22, 0.2, 0.17)
	else:
		_bg.color = Color(0.46, 0.72, 0.32)
	_update_top_bar()
	_update_wallet()

func _update_top_bar() -> void:
	if _title_label == null:
		return
	var is_campaign: bool = _map_mode == MapMode.CAMPAIGN
	var is_crown: bool = _map_mode == MapMode.CROWN
	var is_ironwall: bool = _map_mode == MapMode.IRONWALL
	if is_ironwall:
		_title_label.text = "Ironwall Siege"
	elif is_crown:
		_title_label.text = "Crown Hunt"
	else:
		_title_label.text = "Campaign"
	if _village_button != null:
		_village_button.visible = is_campaign
	if _shop_button != null:
		_shop_button.visible = is_campaign
	if _dev_button != null:
		_dev_button.visible = is_campaign
	for pill in _campaign_pills:
		pill.visible = is_campaign
	if _gems_pill != null:
		_gems_pill.visible = is_campaign or is_ironwall
	if _crown_pill != null:
		_crown_pill.visible = is_crown
	if _ironwall_pill != null:
		_ironwall_pill.visible = is_ironwall
	var inactive_color := Color(0.4, 0.34, 0.27)
	if _campaign_tab != null:
		var camp_color: Color = Color(0.36, 0.66, 0.32) if is_campaign else inactive_color
		UiArt.style_button(_campaign_tab, camp_color, 15)
	if _crown_tab != null:
		var crown_color: Color = Color(0.62, 0.36, 0.78) if is_crown else inactive_color
		UiArt.style_button(_crown_tab, crown_color, 15)
	if _ironwall_tab != null:
		var ironwall_color: Color = Color(0.72, 0.48, 0.22) if is_ironwall else inactive_color
		UiArt.style_button(_ironwall_tab, ironwall_color, 15)

# --- Scrolling -------------------------------------------------------------

func _layout() -> void:
	var vw: float = _view.size.x
	if vw <= 1.0:
		return
	_map.position = Vector2.ZERO
	_map.size = Vector2(vw, _map.content_height())
	if not _laid_out:
		_laid_out = true
		_open_focus()
	_scroll = _clamp(_scroll)
	_apply_scroll()

## Glides to the latest level (or the level just won) when the map opens.
func _open_focus() -> void:
	var focus_id: int
	if _map_mode == MapMode.CROWN:
		focus_id = CampaignManager.get_current_crown_id()
		if focus_id < 1 or CampaignManager.get_crown_level(focus_id) == null:
			focus_id = 1
	elif _map_mode == MapMode.IRONWALL:
		focus_id = CampaignManager.get_current_ironwall_id()
		if focus_id < 1 or CampaignManager.get_ironwall_level(focus_id) == null:
			focus_id = 1
			for iw_level in CampaignManager.get_ironwall_level_list():
				if not CampaignManager.is_ironwall_level_cleared_any(iw_level.id):
					focus_id = iw_level.id
					break
	else:
		focus_id = CampaignManager.get_focus_level_id()
		if not _celebration.is_empty():
			focus_id = int(_celebration.get("level_id", focus_id))
	var target := _target_for(focus_id)
	_scroll = _clamp(target + _view.size.y * 0.35)
	_glide_to(target)
	if _map_mode == MapMode.CAMPAIGN and not _celebration.is_empty():
		get_tree().create_timer(0.5).timeout.connect(_start_celebration)

func _target_for(id: int) -> float:
	return _clamp(_map.node_y(id) - _view.size.y * FOCUS_RATIO)

func _clamp(v: float) -> float:
	var hi: float = _map.content_height() - _view.size.y
	return clampf(v, minf(0.0, hi), hi)

func _glide_to(target: float) -> void:
	_auto = true
	_auto_target = target
	_velocity = 0.0

func _apply_scroll() -> void:
	_applied_scroll = _scroll
	_map.position.y = -_scroll
	_map.set_view(_scroll, _scroll + _view.size.y)
	_clouds.scroll = _scroll

func _process(delta: float) -> void:
	if _loading_active:
		_update_level_loading(delta)
		return
	if not _laid_out:
		return
	if _auto:
		_scroll = lerpf(_scroll, _auto_target, 1.0 - pow(0.002, delta))
		if absf(_scroll - _auto_target) < 0.5:
			_scroll = _auto_target
			_auto = false
	elif not _pressed:
		if absf(_velocity) > 1.0:
			_scroll += _velocity * delta
			_velocity *= pow(FRICTION, delta)
			var c := _clamp(_scroll)
			if c != _scroll:
				_scroll = c
				_velocity = 0.0
		else:
			_velocity = 0.0
	if _applied_scroll != _scroll:
		_apply_scroll()

func _wheel(amount: float) -> void:
	_auto = false
	# Wheel speed follows Settings > Gameplay > Map scroll sensitivity.
	var sensitivity: float = GameSettings.get_map_scroll_sensitivity()
	_velocity = clampf(_velocity + amount * WHEEL_IMPULSE * sensitivity, -MAX_SPEED, MAX_SPEED)

# --- Input -----------------------------------------------------------------

## Raw touch events reach Node._input reliably on Android (touch drags are not
## always delivered as emulated mouse motion to a plain Control's gui_input).
## Handle map panning/clicking for touches that begin below the top bar.
func _input(event: InputEvent) -> void:
	if _loading_active:
		return
	if _settlement != null and _settlement.visible:
		return
	if event is InputEventScreenTouch:
		if _is_overlay_open():
			return
		var touch := event as InputEventScreenTouch
		# Let the floating map ad button handle its own taps instead of
		# treating them as map drag/click input.
		if touch.pressed and _map_ad_button != null and _map_ad_button.visible and _map_ad_button.get_global_rect().has_point(touch.position):
			return
		if touch.pressed:
			if touch.position.y > BAR_HEIGHT:
				_handle_screen_touch(touch)
				get_viewport().set_input_as_handled()
		elif touch.index == _touch_index:
			_handle_screen_touch(touch)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		if _is_overlay_open():
			return
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_handle_screen_drag(drag)
			get_viewport().set_input_as_handled()

func _on_view_input(event: InputEvent) -> void:
	if _loading_active or _is_overlay_open():
		return
	if OS.get_name() == "Android":
		# Touch is handled in _input(); ignore emulated mouse press/motion from
		# touch here so a tap is only processed once. Keep wheel support for an
		# external mouse if one is connected.
		if event is InputEventMouseMotion:
			return
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_wheel(-mb.factor if mb.factor > 0.0 else -1.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_wheel(mb.factor if mb.factor > 0.0 else 1.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressed = true
				_dragged = false
				_press_pos = mb.position
				_auto = false
				_velocity = 0.0
				_last_motion_us = Time.get_ticks_usec()
			elif _pressed:
				_pressed = false
				if _dragged:
					# Finger stopped before release: no coasting.
					if Time.get_ticks_usec() - _last_motion_us > 90000:
						_velocity = 0.0
				else:
					_click(mb.position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _pressed:
			if not _dragged and mm.position.distance_to(_press_pos) > DRAG_THRESHOLD:
				_dragged = true
				_map.hover_id = -1
			if _dragged:
				var now := Time.get_ticks_usec()
				var dt: float = maxf(float(now - _last_motion_us) / 1000000.0, 0.001)
				_last_motion_us = now
				_scroll = _clamp(_scroll - mm.relative.y)
				var inst: float = clampf(-mm.relative.y / dt, -MAX_SPEED, MAX_SPEED)
				_velocity = lerpf(_velocity, inst, 0.35)
		else:
			_update_hover(mm.position)

func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		if _touch_index != -1:
			return
		_touch_index = event.index
		_pressed = true
		_dragged = false
		_press_pos = event.position
		_auto = false
		_velocity = 0.0
		_last_motion_us = Time.get_ticks_usec()
	else:
		if event.index != _touch_index:
			return
		_touch_index = -1
		_pressed = false
		if _dragged:
			# Finger stopped before release: no coasting.
			if Time.get_ticks_usec() - _last_motion_us > 90000:
				_velocity = 0.0
		else:
			_click(event.position)

func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if event.index != _touch_index or not _pressed:
		return
	if not _dragged and event.position.distance_to(_press_pos) > DRAG_THRESHOLD:
		_dragged = true
		_map.hover_id = -1
	if not _dragged:
		return
	var now := Time.get_ticks_usec()
	var dt: float = maxf(float(now - _last_motion_us) / 1000000.0, 0.001)
	_last_motion_us = now
	var dy: float = event.relative.y
	_scroll = _clamp(_scroll - dy)
	var inst: float = clampf(-dy / dt, -MAX_SPEED, MAX_SPEED)
	_velocity = lerpf(_velocity, inst, 0.35)

func _update_hover(view_pos: Vector2) -> void:
	var map_pos := view_pos + Vector2(0.0, _scroll)
	var over_village: bool = _map.settlement_at(map_pos)
	_map.hover_settlement = over_village
	if over_village:
		_map.hover_id = -1
		_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		return
	var id: int = _map.level_at(map_pos)
	_map.hover_id = id
	var clickable: bool = id != -1 and (_map_mode != MapMode.CAMPAIGN or CampaignManager.is_level_unlocked(id))
	_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW

func _click(view_pos: Vector2) -> void:
	var map_pos := view_pos + Vector2(0.0, _scroll)
	if _map.settlement_at(map_pos):
		_open_settlement()
		return
	var id: int = _map.level_at(map_pos)
	if id == -1:
		return
	if _map_mode == MapMode.CROWN:
		var crown_level := CampaignManager.get_crown_level(id)
		if crown_level != null:
			_panel.open(crown_level, true, false)
			_set_overlay_pause()
		return
	if _map_mode == MapMode.IRONWALL:
		var ironwall_level := CampaignManager.get_ironwall_level(id)
		if ironwall_level != null:
			_panel.open(ironwall_level, false, true)
			_set_overlay_pause()
		return
	var level := CampaignManager.get_level(id)
	if level == null:
		return
	if not level.is_playable():
		_map.shake(id)
		AudioManager.play_ui(&"error")
		_show_toast("This land is coming soon!")
		return
	if not CampaignManager.is_level_unlocked(id):
		_map.shake(id)
		AudioManager.play_ui(&"error")
		var index: int = CampaignManager.get_level_index(id)
		var list := CampaignManager.get_level_list()
		if index > 0:
			_show_toast("Win %s to unlock this level" % list[index - 1].get_title())
		else:
			_show_toast("Locked")
		return
	_panel.open(level)
	_set_overlay_pause()

func _unhandled_input(event: InputEvent) -> void:
	if _loading_active:
		return
	if _settlement != null and _settlement.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _royal_panel.is_open():
			_royal_panel.close_panel()
		elif _shop.is_open():
			_shop.close_panel()
		elif _panel.is_open():
			_panel.close_panel()
		elif _map_mode != MapMode.CAMPAIGN:
			_switch_map(MapMode.CAMPAIGN)
		else:
			_on_back_pressed()

# --- Celebration, wallet, navigation ---------------------------------------

func _start_celebration() -> void:
	if _map_mode != MapMode.CAMPAIGN or _celebration.is_empty() or not is_inside_tree():
		return
	_map.play_celebration(_celebration)
	var unlocked_id: int = int(_celebration.get("unlocked_level_id", -1))
	if unlocked_id != -1:
		var toast_text := "New level unlocked!"
		if not bool(_celebration.get("level_newly_opened", true)):
			toast_text = "%s unlocked on Level %d!" % [Difficulty.label_for(int(_celebration.get("unlocked_difficulty", 0))), unlocked_id]
		get_tree().create_timer(CampaignMap.CEL_ROAD_AT).timeout.connect(func() -> void:
			if is_inside_tree():
				_glide_to(_target_for(unlocked_id)))
		get_tree().create_timer(CampaignMap.CEL_UNLOCK_AT).timeout.connect(func() -> void:
			if is_inside_tree():
				_show_toast(toast_text))

func _on_celebration_finished() -> void:
	_celebration = {}
	_map.refresh()

func _is_overlay_open() -> bool:
	return _panel.is_open() or _shop.is_open() or (_royal_panel != null and _royal_panel.is_open())

func _set_overlay_pause() -> void:
	var paused: bool = _is_overlay_open()
	_map.set_paused(paused)
	_clouds.set_paused(paused)

func _on_overlay_closed() -> void:
	_set_overlay_pause()

func _begin_reveal_wait(timeout: float) -> void:
	_reveal_started = false
	_reveal_gen += 1
	var gen := _reveal_gen
	_transition.modulate.a = 1.0
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	get_tree().create_timer(timeout, false).timeout.connect(_on_reveal_timeout.bind(gen))

func _on_reveal_timeout(gen: int) -> void:
	if gen != _reveal_gen:
		return
	_begin_reveal()

func _on_map_ready() -> void:
	_begin_reveal()

func _begin_reveal() -> void:
	if _reveal_started or not is_inside_tree():
		return
	_reveal_started = true
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition_tween = create_tween()
	_transition_tween.tween_property(_transition, "modulate:a", 0.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _on_play_requested(level_id: int, difficulty: int) -> void:
	if _loading_active:
		return
	if _map_mode == MapMode.CROWN:
		if CampaignManager.get_crown_level(level_id) == null:
			return
		_begin_level_loading(level_id, difficulty, MapMode.CROWN, true)
		return
	if _map_mode == MapMode.IRONWALL:
		if CampaignManager.get_ironwall_level(level_id) == null:
			return
		_begin_level_loading(level_id, difficulty, MapMode.IRONWALL, true)
		return
	if not CampaignManager.is_difficulty_unlocked(level_id, difficulty):
		return # Locked levels / difficulties must never start.
	_begin_level_loading(level_id, difficulty, MapMode.CAMPAIGN, false)

## Ironwall "Restart": discard the paused snapshot and load the stage fresh.
func _on_restart_requested(level_id: int, difficulty: int) -> void:
	if _loading_active or _map_mode != MapMode.IRONWALL:
		return
	if CampaignManager.get_ironwall_level(level_id) == null:
		return
	if _panel.is_open():
		_panel.close_panel()
	_begin_level_loading(level_id, difficulty, MapMode.IRONWALL, false)

## Shows the full-screen loading page first, loads the level scene in a
## background thread, then switches scenes so Play never looks frozen.
func _begin_level_loading(level_id: int, difficulty: int, mode: int = MapMode.CAMPAIGN, resume: bool = false) -> void:
	_loading_active = true
	_loading_force_sync = false
	_loading_elapsed = 0.0
	_loading_level_id = level_id
	_loading_difficulty = difficulty
	_loading_mode = mode
	_loading_resume = resume
	_loading_progress = []
	var level_title := ""
	var tag := ""
	if mode == MapMode.CROWN:
		var crown_level = CampaignManager.get_crown_level(level_id)
		level_title = crown_level.get_title() if crown_level != null else "Crown %d" % level_id
		tag = "CROWN %d" % level_id
	elif mode == MapMode.IRONWALL:
		var ironwall_level = CampaignManager.get_ironwall_level(level_id)
		level_title = ironwall_level.get_title() if ironwall_level != null else "Ironwall %d" % level_id
		tag = "IRONWALL %d" % level_id
	else:
		var level = CampaignManager.get_level(level_id)
		level_title = level.get_title() if level != null else "Level %d" % level_id
		tag = "LEVEL %d" % level_id
	var subtitle := "%s  •  %s" % [tag, Difficulty.label_for(difficulty)]
	if mode == MapMode.IRONWALL and resume and CampaignManager.has_ironwall_in_progress(level_id, difficulty):
		subtitle += "  •  Resume"
	_loading_screen.begin_loading(level_title, subtitle)
	AudioManager.play_ui(&"open")
	var err: int = ResourceLoader.load_threaded_request(LEVEL_SCENE_PATH, "PackedScene", true)
	if err != OK:
		# Fall back to the regular synchronous loader; the page still appears.
		_loading_force_sync = true

func _update_level_loading(delta: float) -> void:
	_loading_elapsed += delta
	if _loading_force_sync:
		_loading_screen.set_progress(clampf(_loading_elapsed / LEVEL_LOAD_MIN_TIME, 0.0, 1.0))
		if _loading_elapsed >= LEVEL_LOAD_MIN_TIME:
			_commit_level_loading(null)
		return
	var status: int = ResourceLoader.load_threaded_get_status(LEVEL_SCENE_PATH, _loading_progress)
	var progress: float = 0.0
	if not _loading_progress.is_empty():
		progress = float(_loading_progress[0])
	_loading_screen.set_progress(clampf(progress, 0.0, 1.0))
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		if _loading_elapsed >= LEVEL_LOAD_MIN_TIME:
			var packed = ResourceLoader.load_threaded_get(LEVEL_SCENE_PATH)
			_commit_level_loading(packed as PackedScene if packed is PackedScene else null)
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		if _loading_elapsed >= LEVEL_LOAD_MIN_TIME:
			_commit_level_loading(null)

func _commit_level_loading(packed: PackedScene) -> void:
	if not _loading_active:
		return
	_loading_active = false
	var started: bool
	if _loading_mode == MapMode.CROWN:
		started = CampaignManager.start_crown_level(_loading_level_id, _loading_difficulty, packed)
	elif _loading_mode == MapMode.IRONWALL:
		started = CampaignManager.start_ironwall_level(_loading_level_id, _loading_difficulty, packed, _loading_resume)
	else:
		started = CampaignManager.start_level(_loading_level_id, _loading_difficulty, packed)
	if not started:
		_loading_force_sync = false
		_loading_screen.finish_loading()
		_show_toast("Could not start this level.")

func _on_progression_changed() -> void:
	_map.refresh()
	_update_wallet()
	_update_map_ad_button()

func _on_wallet_changed(_c: int, _g: int) -> void:
	_update_wallet()

func _update_wallet() -> void:
	_coins.text = str(CampaignManager.get_coins())
	_gems.text = str(CampaignManager.get_gems())
	_medals.text = "%d/%d" % [CampaignManager.get_total_medal_count(), CampaignManager.get_max_medal_count()]
	if _crown_count_label != null:
		_crown_count_label.text = "%d/%d" % [CampaignManager.get_crown_cleared_count(), CampaignManager.get_crown_max_clears()]
	if _ironwall_count_label != null:
		_ironwall_count_label.text = "%d/%d" % [CampaignManager.get_ironwall_cleared_count(), CampaignManager.get_ironwall_max_clears()]

func _show_toast(text: String) -> void:
	_toast.text = text
	if _toast_tween != null:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.4)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)

func _on_tab_pressed(mode: int) -> void:
	_switch_map(mode)

func _switch_map(mode: int) -> void:
	if _map_mode == mode or _opening_settlement:
		return
	AudioManager.play_ui(&"select")
	if _panel.is_open():
		_panel.close_panel()
	if _shop.is_open():
		_shop.close_panel()
	if _royal_panel != null and _royal_panel.is_open():
		_royal_panel.close_panel()
	_map_mode = mode
	if mode == MapMode.CROWN:
		CampaignManager.set_menu_crown_map(true)
	elif mode == MapMode.IRONWALL:
		CampaignManager.set_menu_ironwall_map(true)
	else:
		CampaignManager.set_menu_crown_map(false)
		CampaignManager.set_menu_ironwall_map(false)
	_celebration = {}
	_begin_reveal_wait(1.0)
	_apply_map_mode()
	if _laid_out:
		_map.size = Vector2(_view.size.x, _map.content_height())
		_open_focus()
		_apply_scroll()
	_set_overlay_pause()

func _on_shop_pressed() -> void:
	if _panel.is_open():
		_panel.close_panel()
	if _royal_panel != null and _royal_panel.is_open():
		_royal_panel.close_panel()
	_shop.open()
	_set_overlay_pause()

func _on_royal_pressed() -> void:
	if _panel.is_open():
		_panel.close_panel()
	if _shop.is_open():
		_shop.close_panel()
	_royal_panel.open()
	_set_overlay_pause()

## New team color / pattern: rebake the map so the island tower markers and
## current-look colors update too.
func _on_cosmetics_changed() -> void:
	_map.refresh()

# --- Map rewarded video (coins) -------------------------------------------

func _connect_map_ad_signals() -> void:
	_connect_map_ad_signal("initialization_completed", Callable(self, "_on_ads_initialization_completed"))
	_connect_map_ad_signal("ad_loaded", Callable(self, "_on_map_ad_loaded"))
	_connect_map_ad_signal("ad_load_failed", Callable(self, "_on_map_ad_load_failed"))
	_connect_map_ad_signal("ad_opened", Callable(self, "_on_map_ad_opened"))
	_connect_map_ad_signal("ad_closed", Callable(self, "_on_map_ad_closed"))
	_connect_map_ad_signal("reward_earned", Callable(self, "_on_map_ad_reward_earned"))
	_connect_map_ad_signal("ad_show_failed", Callable(self, "_on_map_ad_show_failed"))

func _connect_map_ad_signal(signal_name: String, callable: Callable) -> void:
	if not has_node("/root/RewardedAdsManager"):
		return
	if RewardedAdsManager.has_signal(signal_name) and not RewardedAdsManager.is_connected(signal_name, callable):
		RewardedAdsManager.connect(signal_name, callable)

func _disconnect_map_ad_signals() -> void:
	if not has_node("/root/RewardedAdsManager"):
		return
	var pairs := [
		["initialization_completed", "_on_ads_initialization_completed"],
		["ad_loaded", "_on_map_ad_loaded"],
		["ad_load_failed", "_on_map_ad_load_failed"],
		["ad_opened", "_on_map_ad_opened"],
		["ad_closed", "_on_map_ad_closed"],
		["reward_earned", "_on_map_ad_reward_earned"],
		["ad_show_failed", "_on_map_ad_show_failed"],
	]
	for pair in pairs:
		var signal_name: String = pair[0]
		var callable := Callable(self, pair[1])
		if RewardedAdsManager.has_signal(signal_name) and RewardedAdsManager.is_connected(signal_name, callable):
			RewardedAdsManager.disconnect(signal_name, callable)

func _exit_tree() -> void:
	_map_ad_generation += 1
	_disconnect_map_ad_signals()

func _update_map_ad_button() -> void:
	if _map_ad_button == null:
		return
	_map_ad_reward_coins = CampaignManager.get_map_ad_reward_coins()
	_map_ad_button.tooltip_text = "Watch a video ad to earn +%d coins" % _map_ad_reward_coins
	if not has_node("/root/RewardedAdsManager"):
		_map_ad_button.set_ad_state("Ad unavailable", _map_ad_reward_coins, true)
		return
	if _map_ad_showing or _map_ad_waiting_reward:
		_map_ad_button.set_ad_state("Ad playing...", _map_ad_reward_coins, true)
	elif _map_ad_loading:
		_map_ad_button.set_ad_state("Loading ad...", _map_ad_reward_coins, true)
	else:
		_map_ad_button.set_ad_state("Watch Video", _map_ad_reward_coins, false)

func _prepare_map_ad() -> void:
	_start_map_ad_attempt(false)

## Starts a fresh one-shot rewarded attempt for the map button and preloads.
## The map placement is repeatable: each rewarded view starts a new attempt.
func _start_map_ad_attempt(show_when_ready: bool = false) -> void:
	_map_ad_generation += 1
	_map_ad_attempt_seq += 1
	_map_ad_ready = false
	_map_ad_loading = false
	_map_ad_showing = false
	_map_ad_waiting_reward = false
	_map_ad_pending_show = show_when_ready
	if not has_node("/root/RewardedAdsManager"):
		_update_map_ad_button()
		return
	RewardedAdsManager.begin_stage_attempt("map_coins-%d-%d" % [Time.get_ticks_msec(), _map_ad_attempt_seq])
	_map_ad_loading = true
	_update_map_ad_button()
	RewardedAdsManager.load_rewarded_ad("map_coins")

func _on_map_ad_pressed() -> void:
	if _map_ad_loading or _map_ad_showing or _map_ad_waiting_reward:
		return
	if _map_ad_ready and has_node("/root/RewardedAdsManager") and RewardedAdsManager.is_ad_ready("map_coins"):
		_show_map_ad()
		return
	if not has_node("/root/RewardedAdsManager"):
		_show_toast("Ad unavailable. Please try again later.")
		return
	_start_map_ad_attempt(true)

func _show_map_ad() -> void:
	if not has_node("/root/RewardedAdsManager"):
		return
	if not RewardedAdsManager.is_ad_ready("map_coins"):
		_map_ad_ready = false
		_start_map_ad_attempt(true)
		return
	_map_ad_ready = false
	_map_ad_loading = false
	_map_ad_showing = true
	_map_ad_pending_show = false
	_update_map_ad_button()
	RewardedAdsManager.show_rewarded_ad("map_coins")

func _on_ads_initialization_completed(success: bool, message: String) -> void:
	if success:
		return
	if not (_map_ad_loading or _map_ad_showing or _map_ad_waiting_reward):
		return
	_map_ad_loading = false
	_map_ad_showing = false
	_map_ad_ready = false
	_map_ad_pending_show = false
	_map_ad_waiting_reward = false
	_update_map_ad_button()
	_show_toast(_map_ad_error_text(message))

func _on_map_ad_loaded(_placement: String) -> void:
	_map_ad_loading = false
	_map_ad_ready = true
	if _map_ad_pending_show and not _map_ad_showing and not _map_ad_waiting_reward:
		_map_ad_pending_show = false
		_show_map_ad()
	else:
		_update_map_ad_button()

func _on_map_ad_load_failed(_placement: String, message: String) -> void:
	_map_ad_loading = false
	_map_ad_ready = false
	_map_ad_pending_show = false
	_update_map_ad_button()
	_show_toast(_map_ad_error_text(message))

func _on_map_ad_opened(_placement: String) -> void:
	_map_ad_loading = false
	_map_ad_ready = false
	_map_ad_showing = true
	_map_ad_pending_show = false
	_map_ad_waiting_reward = false
	_update_map_ad_button()

func _on_map_ad_closed(_placement: String) -> void:
	if _map_ad_waiting_reward:
		return
	# Mediation reports completion right before onRewarded; wait briefly so a
	# completed view is rewarded instead of showing the "watch full video" note.
	_map_ad_loading = false
	_map_ad_ready = false
	_map_ad_showing = false
	_map_ad_waiting_reward = true
	_update_map_ad_button()
	_resolve_map_ad_close_after_delay(_map_ad_generation)

func _resolve_map_ad_close_after_delay(gen: int) -> void:
	await get_tree().create_timer(0.8).timeout
	if not is_inside_tree() or gen != _map_ad_generation or not _map_ad_waiting_reward:
		return
	_map_ad_waiting_reward = false
	_map_ad_ready = false
	_update_map_ad_button()
	_show_toast("Watch the full video to earn coins.")

func _on_map_ad_reward_earned(_placement: String) -> void:
	if not _map_ad_showing and not _map_ad_waiting_reward:
		return
	var amount: int = maxi(_map_ad_reward_coins, CampaignManager.get_map_ad_reward_coins())
	_map_ad_loading = false
	_map_ad_showing = false
	_map_ad_ready = false
	_map_ad_waiting_reward = false
	_map_ad_pending_show = false
	if amount > 0:
		CampaignManager.add_coins(amount)
	AudioManager.play_ui(&"confirm")
	_update_map_ad_button()
	_show_toast("+%d coins from video ad!" % amount)

func _on_map_ad_show_failed(_placement: String, message: String) -> void:
	_map_ad_loading = false
	_map_ad_showing = false
	_map_ad_ready = false
	_map_ad_pending_show = false
	_map_ad_waiting_reward = false
	_update_map_ad_button()
	_show_toast(_map_ad_error_text(message))

func _map_ad_error_text(message: String) -> String:
	if OS.is_debug_build() and not message.is_empty():
		return "Ad error: %s" % message
	return "Ad unavailable. Please try again later."

# --- Settlement ------------------------------------------------------------

## Smooth fade-to-black before entering the village. The village is embedded
## over this campaign screen (and cached after the first visit) instead of
## reloading both scenes, so returning to the already-baked map is instant and
## never stalls/rebakes.
func _open_settlement() -> void:
	if _opening_settlement or _map_mode != MapMode.CAMPAIGN:
		return
	_opening_settlement = true
	AudioManager.play_ui(&"confirm")
	if _royal_panel != null and _royal_panel.is_open():
		_royal_panel.close_panel()
	if _shop.is_open():
		_shop.close_panel()
	if _panel.is_open():
		_panel.close_panel()
	var tween := create_tween()
	tween.tween_property(_transition, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(_show_settlement)

func _show_settlement() -> void:
	if not is_inside_tree():
		return
	set_process(false)
	_map.set_paused(true)
	_clouds.set_paused(true)
	_campaign_content.visible = false
	if _settlement == null:
		_settlement = SettlementScene.instantiate() as Control
		_settlement.call("set_embedded", true)
		_settlement.connect("closed", Callable(self, "_on_settlement_closed"))
		add_child(_settlement)
	else:
		_settlement.visible = true
		_settlement.call("resume_embedded")

func _on_settlement_closed() -> void:
	_opening_settlement = false
	if _settlement != null:
		_settlement.visible = false
	_campaign_content.visible = true
	set_process(true)
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition.modulate.a = 1.0
	_set_overlay_pause()
	if _laid_out:
		_layout()
	_transition_tween = create_tween()
	_transition_tween.tween_property(_transition, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

## Fallback welcome-back popup when the game bypasses the main menu (direct
## scene launch or a test). The main menu normally offers it first.
func _maybe_show_offline_reward() -> void:
	if _map_mode != MapMode.CAMPAIGN:
		return
	if not SettlementManager.has_pending_reward():
		return
	if SettlementManager.was_reward_prompted():
		return
	SettlementManager.mark_reward_prompted()
	var popup := OfflineRewardPopup.new()
	_campaign_content.add_child(popup)
	popup.collected.connect(func(amount: int) -> void: _show_toast("Collected %d coins from the village" % amount))

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/main_menu.tscn")

# --- TEMPORARY developer unlock-all (testing only) -------------------------

func _on_dev_unlock_pressed() -> void:
	var on: bool = not CampaignManager.is_dev_unlock_all()
	CampaignManager.set_dev_unlock_all(on)
	_update_dev_button()
	_show_toast("DEV: all levels unlocked" if on else "DEV: normal locks restored")

func _update_dev_button() -> void:
	if _dev_button == null:
		return
	var on: bool = CampaignManager.is_dev_unlock_all()
	_dev_button.text = "DEV: Locks OFF" if on else "DEV: Unlock All"
	UiArt.style_button(_dev_button, Color(0.25, 0.6, 0.3) if on else Color(0.48, 0.32, 0.72), 16)
