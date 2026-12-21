extends Control
## Full-screen settings overlay used by the main menu.
##
## Three tabs share one card:
##   * Audio    - master/music/SFX/UI sliders with live % labels, Mute All and
##                a Test SFX button. Changes reach the AudioServer instantly;
##                the config file is written on a short debounce while
##                dragging and on close.
##   * Display  - resolution, fullscreen and VSync, committed together with
##                Apply (GameSettings.set_display). Disabled on headless,
##                mobile and web builds, where the OS owns the window.
##   * Gameplay - show tooltips and campaign-map scroll sensitivity.
##
## "Reset to Default" restores the open tab's section. Back / Esc / clicking
## the dim closes the panel and emits `closed`.

signal closed

const UiArt := preload("res://scripts/ui/ui_art.gd")

const TAB_AUDIO := &"audio"
const TAB_DISPLAY := &"display"
const TAB_GAMEPLAY := &"gameplay"
const TAB_ORDER: Array[StringName] = [TAB_AUDIO, TAB_DISPLAY, TAB_GAMEPLAY]
const TAB_TITLES := {
	TAB_AUDIO: "Audio",
	TAB_DISPLAY: "Display",
	TAB_GAMEPLAY: "Gameplay",
}

const AUDIO_ROWS: Array[Dictionary] = [
	{"key": "master", "label": "Master", "tip": "Overall volume of the whole game."},
	{"key": "music", "label": "Music", "tip": "Background music volume."},
	{"key": "sfx", "label": "SFX", "tip": "Gameplay sounds: battles, captures and results."},
	{"key": "ui", "label": "UI", "tip": "Interface sounds: clicks, hovers and menus."},
]

const GOLD := Color(0.95, 0.78, 0.42)
const TEXT_COLOR := Color(0.92, 0.91, 0.87)
const MUTED := Color(0.60, 0.66, 0.74)
const GOOD := Color(0.64, 0.86, 0.55)
const CARD_BG := Color(0.055, 0.070, 0.095, 0.985)
const BODY_BG := Color(0.030, 0.042, 0.058, 0.90)

var _dim: ColorRect
var _margin: MarginContainer
var _center: CenterContainer
var _card: PanelContainer
var _toast: Label
var _back_button: Button
var _reset_button: Button
var _tween: Tween
var _page_tween: Tween
var _toast_tween: Tween
var _save_timer: Timer
var _open := false
var _syncing := false
var _active_tab: StringName = TAB_AUDIO

var _pages: Dictionary = {}
var _tab_buttons: Dictionary = {}

var _audio_sliders: Dictionary = {}
var _audio_values: Dictionary = {}
var _mute_toggle: CheckButton

var _res_option: OptionButton
var _resolutions: Array[Vector2i] = []
var _fullscreen_toggle: CheckButton
var _vsync_toggle: CheckButton
var _apply_button: Button
var _display_note: Label

var _tooltips_toggle: CheckButton
var _scroll_slider: HSlider
var _scroll_value: Label
var _lang_en_button: Button
var _lang_fa_button: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()
	_refresh_language_buttons()
	Loc.language_changed.connect(_on_language_changed)
	get_viewport().size_changed.connect(_apply_layout)
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.4
	_save_timer.timeout.connect(_flush_save)
	add_child(_save_timer)
	GameSettings.settings_reset.connect(_on_settings_reset)

# --- Public API ------------------------------------------------------------------

func is_open() -> bool:
	return _open

func open(tab: StringName = &"") -> void:
	if _open:
		if tab != &"" and _pages.has(tab):
			_select_tab(tab)
		return
	if tab != &"" and _pages.has(tab):
		_active_tab = tab
	_refresh_all()
	_select_tab(_active_tab, false)
	visible = true
	_open = true
	_apply_layout()
	modulate.a = 0.0
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	AudioManager.play_ui(&"open")
	var focus_button: Button = _tab_buttons.get(_active_tab)
	if focus_button != null:
		focus_button.grab_focus()

func close() -> void:
	if not _open:
		return
	_open = false
	_flush_save()
	AudioManager.play_ui(&"close")
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_finish_close)

func _finish_close() -> void:
	visible = false
	modulate.a = 1.0
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not _open or not event.is_action_pressed("ui_cancel"):
		return
	# An open OptionButton popup handles Esc itself.
	if _res_option != null and _res_option.get_popup().visible:
		return
	get_viewport().set_input_as_handled()
	close()

# --- UI construction ---------------------------------------------------------------

func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.012, 0.018, 0.028, 0.76)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_theme_constant_override("margin_left", 16)
	_margin.add_theme_constant_override("margin_top", 16)
	_margin.add_theme_constant_override("margin_right", 16)
	_margin.add_theme_constant_override("margin_bottom", 16)
	add_child(_margin)

	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(_center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(860.0, 596.0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", _card_style())
	_center.add_child(_card)

	var outer := MarginContainer.new()
	outer.add_theme_constant_override("margin_left", 26)
	outer.add_theme_constant_override("margin_top", 20)
	outer.add_theme_constant_override("margin_right", 26)
	outer.add_theme_constant_override("margin_bottom", 20)
	_card.add_child(outer)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	outer.add_child(column)

	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 2)
	var title := _make_label("SETTINGS", 30, TEXT_COLOR)
	header.add_child(title)
	header.add_child(_make_label("Audio, display and gameplay options", 14, MUTED))
	column.add_child(header)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	column.add_child(tabs)
	for id in TAB_ORDER:
		var button := Button.new()
		button.text = String(TAB_TITLES[id])
		button.custom_minimum_size = Vector2(150.0, 44.0)
		button.focus_mode = Control.FOCUS_ALL
		button.set_meta(&"ui_sound", &"select")
		button.pressed.connect(_on_tab_pressed.bind(id))
		UiArt.style_button(button, Color(0.20, 0.24, 0.31), 16)
		UiArt.focus_ring(button, GOLD, 12)
		UiArt.animate_hover(button, 1.02)
		tabs.add_child(button)
		_tab_buttons[id] = button

	var body := PanelContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size = Vector2(0.0, 330.0)
	body.add_theme_stylebox_override("panel", _body_style())
	column.add_child(body)

	var body_margin := MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 18)
	body_margin.add_theme_constant_override("margin_top", 16)
	body_margin.add_theme_constant_override("margin_right", 18)
	body_margin.add_theme_constant_override("margin_bottom", 16)
	body.add_child(body_margin)

	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_child(stack)

	for id in TAB_ORDER:
		var page := VBoxContainer.new()
		page.name = String(id).capitalize()
		page.set_anchors_preset(Control.PRESET_FULL_RECT)
		page.add_theme_constant_override("separation", 12)
		page.visible = false
		stack.add_child(page)
		_pages[id] = page

	var audio_page: VBoxContainer = _pages[TAB_AUDIO]
	var display_page: VBoxContainer = _pages[TAB_DISPLAY]
	var gameplay_page: VBoxContainer = _pages[TAB_GAMEPLAY]
	_build_audio_page(audio_page)
	_build_display_page(display_page)
	_build_gameplay_page(gameplay_page)

	_toast = _make_label("", 14, GOOD)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.custom_minimum_size = Vector2(0.0, 20.0)
	_toast.modulate.a = 0.0
	column.add_child(_toast)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	column.add_child(footer)

	_reset_button = _action_button("Reset to Default", Color(0.34, 0.30, 0.24), 15)
	_reset_button.custom_minimum_size = Vector2(190.0, 46.0)
	_reset_button.tooltip_text = "Restore the defaults of the open tab."
	_reset_button.pressed.connect(_on_reset_pressed)
	footer.add_child(_reset_button)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	_back_button = _action_button("Back", Color(0.72, 0.54, 0.20), 17)
	_back_button.custom_minimum_size = Vector2(150.0, 46.0)
	_back_button.set_meta(&"ui_sound", &"back")
	_back_button.tooltip_text = "Return to the main menu (Esc)."
	_back_button.pressed.connect(close)
	footer.add_child(_back_button)

func _apply_layout() -> void:
	if _card == null:
		return
	# Re-assert the full-rect anchors every time the panel opens. This keeps
	# the dark backdrop and centered card correct even when the root was
	# hidden while the window/aspect changed.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _dim != null:
		_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _margin != null:
		_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _center != null:
		_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vp: Vector2 = get_viewport_rect().size
	_card.custom_minimum_size = Vector2(
		minf(860.0, maxf(520.0, vp.x - 32.0)),
		minf(596.0, maxf(420.0, vp.y - 28.0))
	)

func _build_audio_page(page: VBoxContainer) -> void:
	page.add_child(_caption("MIXER"))
	for row in AUDIO_ROWS:
		var key := String(row["key"])
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		var name_label := _make_label(String(row["label"]), 17, TEXT_COLOR)
		name_label.custom_minimum_size = Vector2(110.0, 0.0)
		name_label.tooltip_text = String(row["tip"])
		line.add_child(name_label)
		var slider := _make_slider(0.0, 100.0, 1.0)
		slider.tooltip_text = String(row["tip"])
		slider.value_changed.connect(_on_volume_changed.bind(key))
		line.add_child(slider)
		var percent := _make_label("100%", 16, GOLD)
		percent.custom_minimum_size = Vector2(58.0, 0.0)
		percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(percent)
		page.add_child(line)
		_audio_sliders[key] = slider
		_audio_values[key] = percent

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0.0, 4.0)
	page.add_child(gap)

	_mute_toggle = _make_check("Mute all sound")
	_mute_toggle.tooltip_text = "Silences music, effects and interface sounds. Volume levels are kept."
	_mute_toggle.toggled.connect(_on_mute_toggled)
	page.add_child(_mute_toggle)

	var test_row := HBoxContainer.new()
	test_row.add_theme_constant_override("separation", 12)
	page.add_child(test_row)
	var test := _action_button("Test SFX", Color(0.25, 0.55, 0.60), 15)
	test.custom_minimum_size = Vector2(150.0, 40.0)
	test.set_meta(&"ui_sound", &"")
	test.tooltip_text = "Play a gameplay sound through the SFX volume."
	test.pressed.connect(_on_test_sfx)
	test_row.add_child(test)
	var hint := _make_label("Plays on the SFX bus, so you can hear that level on its own.", 13, MUTED)
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test_row.add_child(hint)

func _build_display_page(page: VBoxContainer) -> void:
	_display_note = _make_label("", 14, MUTED)
	_display_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_display_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(_display_note)

	page.add_child(_caption("WINDOW"))
	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 14)
	page.add_child(res_row)
	var res_label := _make_label("Resolution", 17, TEXT_COLOR)
	res_label.custom_minimum_size = Vector2(140.0, 0.0)
	res_row.add_child(res_label)
	_res_option = OptionButton.new()
	_res_option.custom_minimum_size = Vector2(240.0, 44.0)
	_res_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_option.focus_mode = Control.FOCUS_ALL
	_res_option.set_meta(&"ui_sound", &"")
	_res_option.tooltip_text = "Window size when the game is not fullscreen."
	UiArt.style_button(_res_option, Color(0.27, 0.32, 0.40), 15)
	UiArt.focus_ring(_res_option, GOLD, 12)
	UiArt.animate_hover(_res_option, 1.01)
	res_row.add_child(_res_option)

	_fullscreen_toggle = _make_check("Fullscreen")
	_fullscreen_toggle.tooltip_text = "Use the whole screen instead of a window."
	_fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	page.add_child(_fullscreen_toggle)

	_vsync_toggle = _make_check("VSync")
	_vsync_toggle.tooltip_text = "Sync to the screen refresh rate to avoid tearing."
	page.add_child(_vsync_toggle)

	var apply_row := HBoxContainer.new()
	apply_row.add_theme_constant_override("separation", 14)
	page.add_child(apply_row)
	_apply_button = _action_button("Apply", Color(0.36, 0.70, 0.28), 17)
	_apply_button.custom_minimum_size = Vector2(150.0, 44.0)
	_apply_button.set_meta(&"ui_sound", &"confirm")
	_apply_button.pressed.connect(_on_apply_display)
	apply_row.add_child(_apply_button)
	var apply_hint := _make_label("The window changes when you press Apply.", 13, MUTED)
	apply_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	apply_row.add_child(apply_hint)

func _build_gameplay_page(page: VBoxContainer) -> void:
	page.add_child(_caption("INTERFACE"))
	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 10)
	page.add_child(lang_row)
	var lang_label := _make_label("Language", 17, TEXT_COLOR)
	lang_label.custom_minimum_size = Vector2(160.0, 0.0)
	lang_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lang_label.tooltip_text = "Select the language of the game."
	lang_row.add_child(lang_label)
	_lang_en_button = _action_button("English", Color(0.20, 0.24, 0.31), 15)
	_lang_en_button.custom_minimum_size = Vector2(120.0, 40.0)
	_lang_en_button.tooltip_text = "Select the language of the game."
	_lang_en_button.set_meta(&"ui_sound", &"select")
	_lang_en_button.pressed.connect(_on_language_pressed.bind(Loc.EN))
	lang_row.add_child(_lang_en_button)
	_lang_fa_button = _action_button("فارسی", Color(0.20, 0.24, 0.31), 15)
	_lang_fa_button.custom_minimum_size = Vector2(120.0, 40.0)
	_lang_fa_button.tooltip_text = "Select the language of the game."
	_lang_fa_button.set_meta(&"ui_sound", &"select")
	_lang_fa_button.pressed.connect(_on_language_pressed.bind(Loc.FA))
	lang_row.add_child(_lang_fa_button)
	_tooltips_toggle = _make_check("Show tooltips")
	_tooltips_toggle.tooltip_text = "Show hover hints on buttons, levels and menu items."
	_tooltips_toggle.toggled.connect(_on_tooltips_toggled)
	page.add_child(_tooltips_toggle)

	page.add_child(_caption("CAMPAIGN MAP"))
	var scroll_row := HBoxContainer.new()
	scroll_row.add_theme_constant_override("separation", 14)
	page.add_child(scroll_row)
	var scroll_label := _make_label("Scroll sensitivity", 17, TEXT_COLOR)
	scroll_label.custom_minimum_size = Vector2(160.0, 0.0)
	scroll_label.tooltip_text = "How fast the mouse wheel moves the campaign map."
	scroll_row.add_child(scroll_label)
	_scroll_slider = _make_slider(float(GameSettings.SENSITIVITY_MIN * 100.0), float(GameSettings.SENSITIVITY_MAX * 100.0), 5.0)
	_scroll_slider.tooltip_text = "How fast the mouse wheel moves the campaign map."
	_scroll_slider.value_changed.connect(_on_scroll_changed)
	scroll_row.add_child(_scroll_slider)
	_scroll_value = _make_label("1.00x", 16, GOLD)
	_scroll_value.custom_minimum_size = Vector2(64.0, 0.0)
	_scroll_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scroll_row.add_child(_scroll_value)

	var scroll_hint := _make_label("Mouse wheel speed on the campaign map. Dragging the map is not affected.", 13, MUTED)
	scroll_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(scroll_hint)

	var camera_note := _make_label("The battle camera frames each level automatically, so there is no camera sensitivity setting.", 13, MUTED)
	camera_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	camera_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(camera_note)

# --- Small UI helpers ---------------------------------------------------------------

func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _caption(text: String) -> Label:
	var label := _make_label(text, 12, MUTED)
	label.add_theme_constant_override("outline_size", 0)
	return label

func _make_check(text: String) -> CheckButton:
	var check := CheckButton.new()
	check.text = text
	check.focus_mode = Control.FOCUS_ALL
	check.add_theme_font_size_override("font_size", 16)
	check.add_theme_color_override("font_color", TEXT_COLOR)
	check.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.86))
	check.add_theme_color_override("font_pressed_color", TEXT_COLOR)
	check.add_theme_color_override("font_focus_color", TEXT_COLOR)
	check.add_theme_constant_override("outline_size", 3)
	check.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
	return check

func _action_button(text: String, color: Color, font_size: int) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	UiArt.style_button(button, color, font_size)
	UiArt.focus_ring(button, GOLD, 12)
	UiArt.animate_hover(button, 1.02)
	return button

func _make_slider(minimum: float, maximum: float, step: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0.0, 28.0)
	slider.focus_mode = Control.FOCUS_ALL
	_style_slider(slider)
	return slider

func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.045, 0.056, 0.072)
	track.border_color = Color(1, 1, 1, 0.08)
	track.set_border_width_all(1)
	track.set_corner_radius_all(4)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	slider.add_theme_stylebox_override("slider", track)

	var fill := StyleBoxFlat.new()
	fill.bg_color = GOLD
	fill.set_corner_radius_all(4)
	fill.content_margin_top = 3.0
	fill.content_margin_bottom = 3.0
	slider.add_theme_stylebox_override("grabber_area", fill)

	var fill_hover := StyleBoxFlat.new()
	fill_hover.bg_color = GOLD.lightened(0.18)
	fill_hover.set_corner_radius_all(4)
	fill_hover.content_margin_top = 3.0
	fill_hover.content_margin_bottom = 3.0
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hover)

func _card_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = CARD_BG
	box.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.55)
	box.set_border_width_all(2)
	box.set_corner_radius_all(18)
	box.shadow_color = Color(0, 0, 0, 0.55)
	box.shadow_size = 26
	box.shadow_offset = Vector2(0, 10)
	return box

func _body_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = BODY_BG
	box.border_color = Color(1, 1, 1, 0.06)
	box.set_border_width_all(1)
	box.set_corner_radius_all(12)
	return box

# --- Tabs --------------------------------------------------------------------------

func _on_tab_pressed(tab: StringName) -> void:
	_select_tab(tab)

func _select_tab(tab: StringName, animate: bool = true) -> void:
	if not _pages.has(tab):
		return
	_active_tab = tab
	for key in _pages.keys():
		var page: Control = _pages[key]
		page.visible = key == tab
	for key in _tab_buttons.keys():
		var button: Button = _tab_buttons[key]
		_style_tab(button, key == tab)
	# Keyboard focus follows the open tab, including programmatic changes.
	if _open:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner != null and _tab_buttons.values().has(focus_owner):
			var active_button: Button = _tab_buttons[tab]
			active_button.grab_focus()
	if animate and _open:
		var current: Control = _pages[tab]
		current.modulate.a = 0.0
		if _page_tween != null and _page_tween.is_valid():
			_page_tween.kill()
		_page_tween = create_tween()
		_page_tween.tween_property(current, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _style_tab(button: Button, active: bool) -> void:
	var color := Color(0.72, 0.54, 0.20) if active else Color(0.20, 0.24, 0.31)
	UiArt.style_button(button, color, 16)
	UiArt.focus_ring(button, GOLD, 12)

# --- Audio ---------------------------------------------------------------------------

func _on_volume_changed(value: float, key: String) -> void:
	if _syncing:
		return
	var percent: Label = _audio_values[key]
	percent.text = "%d%%" % int(roundf(value))
	GameSettings.set_value("audio", key, value / 100.0, false)
	_queue_save()

func _on_mute_toggled(pressed: bool) -> void:
	if _syncing:
		return
	GameSettings.set_muted(pressed)

func _on_test_sfx() -> void:
	AudioManager.play_sfx(&"test")

func _refresh_audio() -> void:
	_syncing = true
	for key in _audio_sliders.keys():
		var slider: HSlider = _audio_sliders[key]
		var percent: Label = _audio_values[key]
		var linear: float = GameSettings.get_volume(String(key))
		slider.set_value_no_signal(roundf(linear * 100.0))
		percent.text = "%d%%" % int(roundf(linear * 100.0))
	_mute_toggle.set_pressed_no_signal(GameSettings.is_muted())
	_syncing = false

# --- Display --------------------------------------------------------------------------

func _on_fullscreen_toggled(_pressed: bool) -> void:
	_update_resolution_enabled()

func _on_apply_display() -> void:
	if _res_option.item_count == 0 or not GameSettings.is_display_configurable():
		return
	var index := clampi(_res_option.selected, 0, _resolutions.size() - 1)
	GameSettings.set_display(_fullscreen_toggle.button_pressed, _resolutions[index], _vsync_toggle.button_pressed)
	_refresh_display()
	_show_toast("Display settings applied.")

func _update_resolution_enabled() -> void:
	if _res_option == null:
		return
	_res_option.disabled = _fullscreen_toggle.button_pressed or not GameSettings.is_display_configurable()

func _refresh_display() -> void:
	_syncing = true
	_resolutions = GameSettings.get_available_resolutions()
	_res_option.clear()
	for resolution in _resolutions:
		_res_option.add_item("%d x %d" % [resolution.x, resolution.y])
	var saved: Vector2i = GameSettings.get_value("display", "resolution")
	var selected := 0
	for i in _resolutions.size():
		if _resolutions[i] == saved:
			selected = i
			break
	if _res_option.item_count > 0:
		_res_option.select(selected)
	_fullscreen_toggle.set_pressed_no_signal(bool(GameSettings.get_value("display", "fullscreen")))
	_vsync_toggle.set_pressed_no_signal(bool(GameSettings.get_value("display", "vsync")))
	var configurable := GameSettings.is_display_configurable()
	_fullscreen_toggle.disabled = not configurable
	_vsync_toggle.disabled = not configurable
	_apply_button.disabled = not configurable
	_display_note.text = "" if configurable else "This device manages the window and display mode; these options are disabled."
	_display_note.visible = not configurable
	_update_resolution_enabled()
	_syncing = false

# --- Language -----------------------------------------------------------------------

func _on_language_pressed(code: String) -> void:
	if Loc.get_language() == code:
		return
	Loc.set_language(code)
	_refresh_language_buttons()

func _on_language_changed(_code: String) -> void:
	_refresh_language_buttons()

func _refresh_language_buttons() -> void:
	if _lang_en_button == null or _lang_fa_button == null:
		return
	var active := Color(0.72, 0.54, 0.20)
	var inactive := Color(0.20, 0.24, 0.31)
	var current: String = Loc.get_language()
	UiArt.style_button(_lang_en_button, active if current == Loc.EN else inactive, 15)
	UiArt.style_button(_lang_fa_button, active if current == Loc.FA else inactive, 15)

# --- Gameplay -------------------------------------------------------------------------

func _on_tooltips_toggled(pressed: bool) -> void:
	if _syncing:
		return
	GameSettings.set_value("gameplay", "show_tooltips", pressed)

func _on_scroll_changed(value: float) -> void:
	if _syncing:
		return
	var multiplier := value / 100.0
	_scroll_value.text = "%.2fx" % multiplier
	GameSettings.set_value("gameplay", "map_scroll_sensitivity", multiplier, false)
	_queue_save()

func _refresh_gameplay() -> void:
	_syncing = true
	_tooltips_toggle.set_pressed_no_signal(GameSettings.show_tooltips())
	var sensitivity := GameSettings.get_map_scroll_sensitivity()
	_scroll_slider.set_value_no_signal(roundf(sensitivity * 100.0))
	_scroll_value.text = "%.2fx" % sensitivity
	_syncing = false

# --- Reset, save, refresh ---------------------------------------------------------------

func _on_reset_pressed() -> void:
	GameSettings.reset_to_defaults(String(_active_tab))
	_refresh_all()
	_show_toast("%s settings restored to defaults." % String(TAB_TITLES[_active_tab]))

func _on_settings_reset(_section: String) -> void:
	if _open:
		_refresh_all()

func _refresh_all() -> void:
	_refresh_audio()
	_refresh_display()
	_refresh_gameplay()
	_refresh_language_buttons()

func _queue_save() -> void:
	if _save_timer != null:
		_save_timer.start()

func _flush_save() -> void:
	if _save_timer != null and _save_timer.time_left > 0.0:
		_save_timer.stop()
	GameSettings.save_settings()

func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.5)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5).set_trans(Tween.TRANS_SINE)

func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			close()
