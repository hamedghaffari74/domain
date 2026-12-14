extends Control
## Campaign level selection: a vertically scrolling low-poly map (campaign_map)
## with drag scrolling + inertia, wheel scrolling, parallax clouds, a top bar
## (Back, medals, coins, gems) and the animated level panel. Everything is
## built from CampaignManager's level list, so new levels need no UI changes.
## Dragging past DRAG_THRESHOLD never selects a level.

const CampaignMap := preload("res://scripts/ui/campaign_map.gd")
const CloudLayer := preload("res://scripts/ui/cloud_layer.gd")
const LevelPanel := preload("res://scripts/ui/level_panel.gd")
const GameIcon := preload("res://scripts/ui/game_icon.gd")
const UiArt := preload("res://scripts/ui/ui_art.gd")
const ShopPanel := preload("res://scripts/ui/shop_panel.gd")
const OfflineRewardPopup := preload("res://scripts/settlement/offline_reward_popup.gd")

const SETTLEMENT_SCENE := "res://scenes/settlement/settlement.tscn"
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
var _coins: Label
var _gems: Label
var _medals: Label
var _toast: Label
var _toast_tween: Tween
## TEMPORARY developer button (debug runs only): toggles unlock-all for testing.
var _dev_button: Button
var _shop: ShopPanel
var _transition: ColorRect
var _opening_settlement := false

var _scroll := 0.0
var _velocity := 0.0
var _auto := false
var _auto_target := 0.0
var _pressed := false
var _dragged := false
var _press_pos := Vector2.ZERO
var _last_motion_us := 0
var _laid_out := false
var _celebration: Dictionary = {}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	_map.setup(CampaignManager.get_level_list())
	_map.celebration_finished.connect(_on_celebration_finished)
	_panel.play_requested.connect(_on_play_requested)
	CampaignManager.progression_changed.connect(_on_progression_changed)
	CampaignManager.wallet_changed.connect(_on_wallet_changed)
	CampaignManager.cosmetics_changed.connect(_on_cosmetics_changed)
	_celebration = CampaignManager.consume_celebration()
	_update_wallet()
	_view.resized.connect(_layout)
	_layout.call_deferred()
	# Fade in after the village transition (also smooths the return from menus).
	_transition.modulate.a = 1.0
	create_tween().tween_property(_transition, "modulate:a", 0.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_maybe_show_offline_reward.call_deferred()
	# The campaign map shares the menu theme; no-op when it is already playing.
	AudioManager.play_music(&"menu")

# --- UI construction -------------------------------------------------------

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.46, 0.72, 0.32)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.clip_contents = true
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_view_input)
	_view.mouse_exited.connect(func() -> void: _map.hover_id = -1)
	add_child(_view)
	_map = CampaignMap.new()
	_view.add_child(_map)
	_clouds = CloudLayer.new()
	_clouds.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_clouds)
	_build_top_bar()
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
	add_child(_toast)
	_panel = LevelPanel.new()
	add_child(_panel)
	_shop = ShopPanel.new()
	add_child(_shop)
	_transition = ColorRect.new()
	_transition.color = Color(0.03, 0.06, 0.03)
	_transition.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition.modulate.a = 0.0
	add_child(_transition)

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
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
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
	var village := Button.new()
	village.text = "Village"
	village.focus_mode = Control.FOCUS_NONE
	village.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	village.tooltip_text = "Visit Riverbend village and build with your coins"
	UiArt.style_button(village, Color(0.36, 0.66, 0.32), 17)
	# _open_settlement() plays its own confirm sound.
	village.set_meta(&"ui_sound", &"")
	village.pressed.connect(_open_settlement)
	row.add_child(village)
	var title := Label.new()
	title.text = "Campaign"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.35, 0.22, 0.12))
	row.add_child(title)
	var shop := Button.new()
	shop.text = "Shop"
	shop.focus_mode = Control.FOCUS_NONE
	shop.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shop.tooltip_text = "Buy and equip team colors and patterns"
	UiArt.style_button(shop, Color(0.96, 0.62, 0.18), 18)
	# The shop panel plays its own "open" sound.
	shop.set_meta(&"ui_sound", &"")
	shop.pressed.connect(_on_shop_pressed)
	row.add_child(shop)
	_medals = _counter(row, GameIcon.Kind.MEDAL, 2)
	_coins = _counter(row, GameIcon.Kind.COIN, 0)
	_gems = _counter(row, GameIcon.Kind.GEM, 0)

func _counter(parent: Control, kind: int, tier: int) -> Label:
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
	var focus_id: int = CampaignManager.get_focus_level_id()
	if not _celebration.is_empty():
		focus_id = int(_celebration.get("level_id", focus_id))
	var target := _target_for(focus_id)
	_scroll = _clamp(target + _view.size.y * 0.35)
	_glide_to(target)
	if not _celebration.is_empty():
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
	_map.position.y = -_scroll
	_map.set_view(_scroll, _scroll + _view.size.y)
	_clouds.scroll = _scroll

func _process(delta: float) -> void:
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
	_apply_scroll()

func _wheel(amount: float) -> void:
	_auto = false
	# Wheel speed follows Settings > Gameplay > Map scroll sensitivity.
	var sensitivity: float = GameSettings.get_map_scroll_sensitivity()
	_velocity = clampf(_velocity + amount * WHEEL_IMPULSE * sensitivity, -MAX_SPEED, MAX_SPEED)

# --- Input -----------------------------------------------------------------

func _on_view_input(event: InputEvent) -> void:
	if _panel.is_open() or _shop.is_open():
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
	var clickable: bool = id != -1 and CampaignManager.is_level_unlocked(id)
	_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW

func _click(view_pos: Vector2) -> void:
	var map_pos := view_pos + Vector2(0.0, _scroll)
	if _map.settlement_at(map_pos):
		_open_settlement()
		return
	var id: int = _map.level_at(map_pos)
	if id == -1:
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

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _shop.is_open():
			_shop.close_panel()
		elif _panel.is_open():
			_panel.close_panel()
		else:
			_on_back_pressed()

# --- Celebration, wallet, navigation ---------------------------------------

func _start_celebration() -> void:
	if _celebration.is_empty() or not is_inside_tree():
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

func _on_play_requested(level_id: int, difficulty: int) -> void:
	if not CampaignManager.is_difficulty_unlocked(level_id, difficulty):
		return # Locked levels / difficulties must never start.
	CampaignManager.start_level(level_id, difficulty)

func _on_progression_changed() -> void:
	_map.refresh()
	_update_wallet()

func _on_wallet_changed(_c: int, _g: int) -> void:
	_update_wallet()

func _update_wallet() -> void:
	_coins.text = str(CampaignManager.get_coins())
	_gems.text = str(CampaignManager.get_gems())
	_medals.text = "%d/%d" % [CampaignManager.get_total_medal_count(), CampaignManager.get_max_medal_count()]

func _show_toast(text: String) -> void:
	_toast.text = text
	if _toast_tween != null:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.4)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)

func _on_shop_pressed() -> void:
	if _panel.is_open():
		_panel.close_panel()
	_shop.open()

## New team color / pattern: redraw the map in the new look.
func _on_cosmetics_changed() -> void:
	_map.refresh()

# --- Settlement ------------------------------------------------------------

## Smooth fade-to-black before entering the village. The settlement screen
## fades in with a small camera-like zoom, and this map fades in again on
## return, so the two scenes feel like one continuous camera move.
func _open_settlement() -> void:
	if _opening_settlement:
		return
	_opening_settlement = true
	AudioManager.play_ui(&"confirm")
	var tween := create_tween()
	tween.tween_property(_transition, "modulate:a", 1.0, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		get_tree().change_scene_to_file(SETTLEMENT_SCENE))

## Fallback welcome-back popup when the game bypasses the main menu (direct
## scene launch or a test). The main menu normally offers it first.
func _maybe_show_offline_reward() -> void:
	if not SettlementManager.has_pending_reward():
		return
	if SettlementManager.was_reward_prompted():
		return
	SettlementManager.mark_reward_prompted()
	var popup := OfflineRewardPopup.new()
	add_child(popup)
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
