extends Control
## Simplified online 2-player screen: pick Normal/Crown Hunt and one of the two
## maps, then press ONE button ("Find Match"). The game connects to the built-in
## server automatically and pairs you with the next player who also pressed it.
## No server address, room code, or extra steps are shown in the normal flow.
## A small "Change" link at the bottom is there only to point at a different
## server (e.g. a future internet domain) if needed.

const UiArt := preload("res://scripts/ui/ui_art.gd")
const CARD_BG := Color(0.98, 0.92, 0.76, 0.98)
const CARD_BORDER := Color(0.45, 0.3, 0.16)
const TEXT_DARK := Color(0.3, 0.2, 0.1)
const TEXT_BROWN := Color(0.4, 0.29, 0.17)
const HINT_COLOR := Color(0.52, 0.44, 0.36)
const SELECTED_COLOR := Color(0.86, 0.58, 0.2)
const UNSELECTED_COLOR := Color(0.55, 0.42, 0.3)
const ONLINE_COLOR := Color(0.25, 0.55, 0.25)
const OFFLINE_COLOR := Color(0.55, 0.5, 0.45)
const PENDING_COLOR := Color(0.72, 0.5, 0.16)
const ERROR_COLOR := Color(0.75, 0.2, 0.15)

var _card: PanelContainer
var _mode_buttons: Dictionary = {}
var _map_buttons: Dictionary = {}
var _summary_label: Label
var _find_button: Button
var _searching_box: VBoxContainer
var _searching_label: Label
var _waiting_hint: Label
var _message_label: Label
var _status_label: Label
var _server_label: Label
var _server_toggle: Button
var _server_row: HBoxContainer
var _server_edit: LineEdit
var _mode := "conquest"
var _map_id := 1
var _busy := false
var _leaving := false
var _resetting := false
var _searching := false
var _pending_search := false
var _dot_accum := 0.0
var _dot_count := 0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	if MultiplayerManager.is_server_connected() or MultiplayerManager.is_connecting() or MultiplayerManager.is_in_match():
		MultiplayerManager.disconnect_from_server()
	MultiplayerManager.connection_changed.connect(_on_connection_changed)
	MultiplayerManager.searching.connect(_on_searching)
	MultiplayerManager.match_started.connect(_on_match_started)
	MultiplayerManager.lobby_error.connect(_on_lobby_error)
	MultiplayerManager.peer_left.connect(_on_peer_left)
	_refresh_selection()
	_server_label.text = "Server: %s" % MultiplayerManager.get_server_url()
	_set_status("Offline", OFFLINE_COLOR)
	_update_inputs_enabled()
	AudioManager.play_music(&"menu")
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)

func _process(delta: float) -> void:
	if not _searching:
		return
	_dot_accum += delta
	if _dot_accum >= 0.4:
		_dot_accum = 0.0
		_dot_count = (_dot_count + 1) % 4
		_searching_label.text = "Searching for opponent%s" % ".".repeat(_dot_count)

# --- UI construction -------------------------------------------------------

func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_card = PanelContainer.new()
	var box := UiArt.panel_style(CARD_BG, CARD_BORDER, 22, 4)
	box.set_content_margin_all(20)
	_card.add_theme_stylebox_override("panel", box)
	_card.custom_minimum_size = Vector2(760, 0)
	center.add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_card.add_child(col)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	col.add_child(header)
	var title := Label.new()
	title.text = "Two Players"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", TEXT_DARK)
	header.add_child(title)
	var back := Button.new()
	back.text = "Back"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(110, 42)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(back, Color(0.8, 0.3, 0.24), 16)
	back.set_meta(&"ui_sound", &"back")
	back.pressed.connect(_on_back_pressed)
	header.add_child(back)

	var subtitle := Label.new()
	subtitle.text = "Press Find Match and you will be connected with the next player who presses it too."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", TEXT_BROWN)
	col.add_child(subtitle)

	# Mode row
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	col.add_child(mode_row)
	var mode_lbl := _label("MODE", 14, Color(0.6, 0.4, 0.2))
	mode_lbl.custom_minimum_size = Vector2(58, 0)
	mode_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mode_row.add_child(mode_lbl)
	for entry in [["conquest", "Normal"], ["crown", "Crown Hunt"]]:
		var key: String = String(entry[0])
		var b := Button.new()
		b.text = String(entry[1])
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 46)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta(&"ui_sound", &"select")
		b.pressed.connect(_on_mode_pressed.bind(key))
		mode_row.add_child(b)
		_mode_buttons[key] = b

	# Map row
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 8)
	col.add_child(map_row)
	var map_lbl := _label("MAP", 14, Color(0.6, 0.4, 0.2))
	map_lbl.custom_minimum_size = Vector2(58, 0)
	map_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	map_row.add_child(map_lbl)
	for id in [1, 2]:
		var b := Button.new()
		b.text = MultiplayerManager.get_map_name(id)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 46)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = MultiplayerManager.get_map_description(id)
		b.set_meta(&"ui_sound", &"select")
		b.pressed.connect(_on_map_pressed.bind(id))
		map_row.add_child(b)
		_map_buttons[id] = b

	_summary_label = Label.new()
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label.add_theme_font_size_override("font_size", 13)
	_summary_label.add_theme_color_override("font_color", TEXT_BROWN)
	col.add_child(_summary_label)

	# One main action
	var find_wrap := CenterContainer.new()
	col.add_child(find_wrap)
	_find_button = Button.new()
	_find_button.text = "Find Match"
	_find_button.focus_mode = Control.FOCUS_NONE
	_find_button.custom_minimum_size = Vector2(420, 72)
	UiArt.style_button(_find_button, Color(0.36, 0.7, 0.28), 26)
	_find_button.set_meta(&"ui_sound", &"confirm")
	_find_button.pressed.connect(_on_find_pressed)
	find_wrap.add_child(_find_button)

	# Searching state
	_searching_box = VBoxContainer.new()
	_searching_box.add_theme_constant_override("separation", 10)
	_searching_box.visible = false
	col.add_child(_searching_box)
	_searching_label = _label("Searching for opponent...", 24, TEXT_DARK)
	_searching_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_searching_box.add_child(_searching_label)
	_waiting_hint = Label.new()
	_waiting_hint.text = ""
	_waiting_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_waiting_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_hint.add_theme_font_size_override("font_size", 15)
	_waiting_hint.add_theme_color_override("font_color", TEXT_BROWN)
	_searching_box.add_child(_waiting_hint)
	var cancel_wrap := CenterContainer.new()
	_searching_box.add_child(cancel_wrap)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.custom_minimum_size = Vector2(200, 48)
	UiArt.style_button(cancel, Color(0.8, 0.3, 0.24), 18)
	cancel.set_meta(&"ui_sound", &"back")
	cancel.pressed.connect(_on_cancel_waiting)
	cancel_wrap.add_child(cancel)

	_message_label = _label("", 15, ERROR_COLOR)
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.custom_minimum_size = Vector2(0, 24)
	col.add_child(_message_label)

	# Small footer: server info + optional change link (hidden editor).
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	col.add_child(footer)
	_server_label = _label("Server: ...", 12, HINT_COLOR)
	_server_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_server_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_server_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_server_label)
	_status_label = _label("Offline", 12, OFFLINE_COLOR)
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_status_label)
	_server_toggle = Button.new()
	_server_toggle.text = "Change"
	_server_toggle.focus_mode = Control.FOCUS_NONE
	_server_toggle.flat = true
	_server_toggle.add_theme_font_size_override("font_size", 12)
	_server_toggle.add_theme_color_override("font_color", HINT_COLOR)
	_server_toggle.add_theme_color_override("font_hover_color", TEXT_DARK)
	_server_toggle.set_meta(&"ui_sound", &"select")
	_server_toggle.pressed.connect(_on_server_toggle)
	footer.add_child(_server_toggle)

	_server_row = HBoxContainer.new()
	_server_row.add_theme_constant_override("separation", 8)
	_server_row.visible = false
	col.add_child(_server_row)
	_server_edit = LineEdit.new()
	_server_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_server_edit.placeholder_text = "ws://<PC-IP>:8765 or wss://your-domain"
	_server_edit.add_theme_font_size_override("font_size", 14)
	_style_edit(_server_edit)
	_server_row.add_child(_server_edit)
	var save_btn := Button.new()
	save_btn.text = "Save"
	save_btn.focus_mode = Control.FOCUS_NONE
	save_btn.custom_minimum_size = Vector2(74, 38)
	UiArt.style_button(save_btn, Color(0.36, 0.7, 0.28), 14)
	save_btn.set_meta(&"ui_sound", &"confirm")
	save_btn.pressed.connect(_on_server_save)
	_server_row.add_child(save_btn)
	var default_btn := Button.new()
	default_btn.text = "Default"
	default_btn.focus_mode = Control.FOCUS_NONE
	default_btn.custom_minimum_size = Vector2(84, 38)
	UiArt.style_button(default_btn, UNSELECTED_COLOR, 14)
	default_btn.set_meta(&"ui_sound", &"select")
	default_btn.pressed.connect(_on_server_default)
	_server_row.add_child(default_btn)

func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _style_edit(edit: LineEdit) -> void:
	var normal := UiArt.panel_style(Color(0.99, 0.96, 0.88, 1.0), Color(0.55, 0.42, 0.3), 10, 2)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = Color(0.86, 0.58, 0.2)
	focus.border_width_left = 3
	focus.border_width_top = 3
	focus.border_width_right = 3
	focus.border_width_bottom = 3
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", TEXT_DARK)
	edit.add_theme_color_override("font_placeholder_color", Color(0.48, 0.4, 0.32, 0.75))
	edit.add_theme_color_override("caret_color", TEXT_DARK)

func _refresh_selection() -> void:
	for key in _mode_buttons:
		var b: Button = _mode_buttons[key]
		UiArt.style_button(b, SELECTED_COLOR if String(key) == _mode else UNSELECTED_COLOR, 17)
	for key in _map_buttons:
		var b: Button = _map_buttons[key]
		UiArt.style_button(b, SELECTED_COLOR if int(key) == _map_id else UNSELECTED_COLOR, 17)
	var mode_label := "Crown Hunt" if _mode == "crown" else "Normal"
	_summary_label.text = "%s  •  %s — %s" % [
		mode_label, MultiplayerManager.get_map_name(_map_id), MultiplayerManager.get_map_description(_map_id)
	]

func _update_inputs_enabled() -> void:
	var locked := _busy or _searching
	_find_button.disabled = locked
	_server_toggle.disabled = locked
	_server_edit.editable = not locked
	for key in _mode_buttons:
		(_mode_buttons[key] as Button).disabled = locked
	for key in _map_buttons:
		(_map_buttons[key] as Button).disabled = locked

func _set_busy(value: bool) -> void:
	_busy = value
	_update_inputs_enabled()

func _set_status(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", color)

func _show_message(text: String, is_error: bool = true) -> void:
	_message_label.text = text
	_message_label.add_theme_color_override("font_color", ERROR_COLOR if is_error else ONLINE_COLOR)

# --- Selection -------------------------------------------------------------

func _on_mode_pressed(key: String) -> void:
	if _busy or _searching:
		return
	_mode = key if key == "crown" else "conquest"
	_refresh_selection()

func _on_map_pressed(id: int) -> void:
	if _busy or _searching:
		return
	_map_id = 2 if id == 2 else 1
	_refresh_selection()

# --- Find Match ------------------------------------------------------------

func _on_find_pressed() -> void:
	if _busy or _searching or _leaving:
		return
	var url := MultiplayerManager.get_server_url()
	if not url.begins_with("ws://") and not url.begins_with("wss://"):
		_show_message("Server address is invalid. Press Change at the bottom and fix it.", true)
		return
	_show_message("")
	_pending_search = true
	_set_busy(true)
	_set_status("Connecting...", PENDING_COLOR)
	if MultiplayerManager.is_connected_to(url):
		_send_search()
		return
	var err: int = MultiplayerManager.connect_to_server(url)
	if err != OK:
		_pending_search = false
		_set_busy(false)
		if _message_label.text.is_empty():
			_show_message("Could not connect to the game server. Please try again.", true)

func _send_search() -> void:
	_pending_search = false
	if not MultiplayerManager.find_match(_mode, _map_id):
		_set_busy(false)
		_show_message("Could not send the request. Please try again.", true)

# --- MultiplayerManager signals -------------------------------------------

func _on_connection_changed(connected: bool, message: String) -> void:
	if _leaving or _resetting:
		return
	if connected:
		_set_status("Online", ONLINE_COLOR)
		if _pending_search:
			_send_search()
		return
	if message == "connecting":
		_set_status("Connecting...", PENDING_COLOR)
		return
	if message == "":
		_set_status("Offline", OFFLINE_COLOR)
		if not _searching:
			_set_busy(false)
			_pending_search = false
		return
	_set_status("Offline", OFFLINE_COLOR)
	_pending_search = false
	if message == "Connection timed out":
		_show_message("Couldn't reach the game server. Check your connection and try again.", true)
	else:
		_show_message("Connection failed: %s" % message, true)
	if _searching:
		_reset_waiting_ui()
	_set_busy(false)

func _on_searching(mode: String, map_id: int) -> void:
	if _leaving:
		return
	_pending_search = false
	_searching = true
	_busy = false
	_dot_accum = 0.0
	_dot_count = 0
	_show_message("")
	_set_status("Online", ONLINE_COLOR)
	_find_button.visible = false
	_searching_label.text = "Searching for opponent..."
	_searching_box.visible = true
	var mode_label := "Crown Hunt" if mode == "crown" else "Normal"
	_waiting_hint.text = "%s  •  %s\nWaiting for another player to press Find Match.\nThe match starts automatically as soon as they do." % [
		mode_label, MultiplayerManager.get_map_name(map_id)
	]
	_update_inputs_enabled()

func _on_match_started(_mode: String, _map_id: int, _host: bool) -> void:
	if _leaving:
		return
	_leaving = true
	_pending_search = false
	get_tree().change_scene_to_file("res://scenes/levels/level.tscn")

func _on_lobby_error(message: String) -> void:
	if _leaving:
		return
	_pending_search = false
	_show_message(message, true)
	if _searching:
		_reset_waiting_ui()
		_resetting = true
		MultiplayerManager.disconnect_from_server()
		_resetting = false
		_set_status("Offline", OFFLINE_COLOR)
	_set_busy(false)

func _on_peer_left() -> void:
	if _leaving:
		return
	_show_message("The other player left.", true)
	if _searching:
		_reset_waiting_ui()
		_resetting = true
		MultiplayerManager.disconnect_from_server()
		_resetting = false
		_set_status("Offline", OFFLINE_COLOR)
	_set_busy(false)

# --- Cancel / back / hidden server editor ----------------------------------

func _reset_waiting_ui() -> void:
	_searching = false
	_searching_box.visible = false
	_find_button.visible = true
	_update_inputs_enabled()

func _on_cancel_waiting() -> void:
	if _leaving:
		return
	_resetting = true
	_pending_search = false
	_reset_waiting_ui()
	MultiplayerManager.disconnect_from_server()
	_resetting = false
	_set_busy(false)
	_set_status("Offline", OFFLINE_COLOR)
	_show_message("")

func _on_server_toggle() -> void:
	if _busy or _searching:
		return
	_server_row.visible = not _server_row.visible
	if _server_row.visible:
		_server_edit.text = MultiplayerManager.get_server_url()
		_server_edit.grab_focus()

func _on_server_save() -> void:
	var url := _server_edit.text.strip_edges()
	if not url.begins_with("ws://") and not url.begins_with("wss://"):
		_show_message("Server address must start with ws:// or wss://", true)
		return
	MultiplayerManager.set_server_url(url)
	_server_label.text = "Server: %s" % MultiplayerManager.get_server_url()
	_server_row.visible = false
	_show_message("")

func _on_server_default() -> void:
	MultiplayerManager.set_server_url(MultiplayerManager.get_default_server_url())
	_server_label.text = "Server: %s" % MultiplayerManager.get_server_url()
	_server_edit.text = MultiplayerManager.get_server_url()
	_server_row.visible = false
	_show_message("")

func _on_back_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	_resetting = true
	_pending_search = false
	MultiplayerManager.disconnect_from_server()
	_resetting = false
	get_tree().change_scene_to_file("res://scenes/menus/main_menu.tscn")
