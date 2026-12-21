extends PanelContainer
## Interactive Ironwall tower ability card. Opens above a tapped player tower
## and lets the player buy/upgrade its three ability modes with battle gold
## (wallet coins cover any shortfall). Purely a view: purchases are requested
## through `purchase_requested`, and the level controller (owner of game state)
## calls back with the result.

signal purchase_requested(tower_id: int, ability_id: String)
signal closed

const IronwallAbilities := preload("res://scripts/campaign/ironwall_abilities.gd")
const PANEL_WIDTH := 384.0
const TEXT := Color(0.96, 0.93, 0.86)
const MUTED := Color(0.7, 0.72, 0.76)
const GOLD := Color(1.0, 0.82, 0.4)
const ERROR_COL := Color(1.0, 0.52, 0.44)
const OK_COL := Color(0.72, 0.9, 0.66)
const BG := Color(0.07, 0.08, 0.11, 0.98)
const HINT := "Upgrades use battle gold first, then wallet coins."

var _built := false
var _level_id := 1
var _tower_id := -1
var _title_label: Label
var _subtitle_label: Label
var _gold_label: Label
var _coins_label: Label
var _close_button: Button
var _message_label: Label
var _rows: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 27
	visible = false
	custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	_ensure_built()

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var style := StyleBoxFlat.new()
	style.bg_color = BG
	style.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.78)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 10
	style.shadow_offset = Vector2(0, 5)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)

	_title_label = Label.new()
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_size_override("font_size", 15)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.72))
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_title_label)

	_gold_label = Label.new()
	_gold_label.add_theme_font_size_override("font_size", 11)
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.32))
	_gold_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_gold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_gold_label)

	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 11)
	_coins_label.add_theme_color_override("font_color", Color(0.9, 0.86, 0.72))
	_coins_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_coins_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_coins_label)

	_close_button = Button.new()
	_close_button.text = "X"
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.custom_minimum_size = Vector2(30.0, 28.0)
	_style_button(_close_button, Color(0.34, 0.2, 0.18), 12, 28.0)
	_close_button.pressed.connect(_on_close_pressed)
	header.add_child(_close_button)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 10)
	_subtitle_label.add_theme_color_override("font_color", MUTED)
	_subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_subtitle_label)

	for id in IronwallAbilities.ORDER:
		var ability_id: String = str(id)
		var accent: Color = IronwallAbilities.get_accent(ability_id)
		var row_panel := PanelContainer.new()
		var row_style := StyleBoxFlat.new()
		row_style.bg_color = Color(0.105, 0.115, 0.15, 0.95)
		row_style.border_color = Color(accent.r, accent.g, accent.b, 0.45)
		row_style.set_border_width_all(1)
		row_style.set_corner_radius_all(10)
		row_style.content_margin_left = 9
		row_style.content_margin_right = 9
		row_style.content_margin_top = 6
		row_style.content_margin_bottom = 6
		row_panel.add_theme_stylebox_override("panel", row_style)
		row_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		vbox.add_child(row_panel)

		var row_v := VBoxContainer.new()
		row_v.add_theme_constant_override("separation", 3)
		row_v.mouse_filter = Control.MOUSE_FILTER_STOP
		row_panel.add_child(row_v)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_v.add_child(top)

		var name_label := Label.new()
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", 12)
		name_label.add_theme_color_override("font_color", accent.lightened(0.28))
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(name_label)

		var buy_button := Button.new()
		buy_button.focus_mode = Control.FOCUS_NONE
		buy_button.custom_minimum_size = Vector2(122.0, 32.0)
		_style_button(buy_button, Color(accent.r * 0.62, accent.g * 0.62, accent.b * 0.62), 12, 122.0)
		buy_button.pressed.connect(_on_buy_pressed.bind(ability_id))
		top.add_child(buy_button)

		var desc_label := Label.new()
		desc_label.add_theme_font_size_override("font_size", 10)
		desc_label.add_theme_color_override("font_color", Color(0.8, 0.82, 0.86))
		desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_v.add_child(desc_label)
		_rows[ability_id] = {"name": name_label, "desc": desc_label, "button": buy_button}

	_message_label = Label.new()
	_message_label.add_theme_font_size_override("font_size", 10)
	_message_label.add_theme_color_override("font_color", MUTED)
	_message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message_label.text = Loc.t(HINT)
	vbox.add_child(_message_label)

func _style_button(button: Button, color: Color, font_size: int, min_width: float) -> void:
	button.custom_minimum_size.x = min_width
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_stylebox_override("normal", _button_box(color, 0))
	button.add_theme_stylebox_override("hover", _button_box(color.lightened(0.16), 0))
	button.add_theme_stylebox_override("pressed", _button_box(color.darkened(0.1), 2))
	button.add_theme_stylebox_override("disabled", _button_box(Color(0.26, 0.27, 0.3), 0))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.74, 0.75, 0.8))

func _button_box(color: Color, extra_top: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = color.darkened(0.4)
	box.border_width_bottom = 3
	box.set_corner_radius_all(9)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4 + extra_top
	box.content_margin_bottom = 4
	return box

func show_tower(level_id: int, tower_id: int, title: String, subtitle: String, battle_gold: float, coins: int, anchor: Vector2, tower_screen: Vector2, viewport_size: Vector2, feedback: String = "") -> void:
	_ensure_built()
	_level_id = level_id
	_tower_id = tower_id
	_title_label.text = Loc.t(title)
	_subtitle_label.text = Loc.t(subtitle)
	update_resources(battle_gold, coins)
	_title_label.tooltip_text = title
	var levels: Dictionary = CampaignManager.get_ironwall_tower_abilities(level_id, tower_id)
	for id in IronwallAbilities.ORDER:
		var ability_id: String = str(id)
		if not _rows.has(ability_id):
			continue
		var row: Dictionary = _rows[ability_id]
		var lv: int = int(levels.get(ability_id, 0))
		(row["name"] as Label).text = Loc.t("%s  —  Lv %d / %d" % [IronwallAbilities.display_name(ability_id), lv, IronwallAbilities.MAX_LEVEL])
		(row["desc"] as Label).text = Loc.t(IronwallAbilities.effect_text(ability_id, lv))
		var button: Button = row["button"]
		var cost: int = IronwallAbilities.cost_for_next_level(lv)
		if cost < 0:
			button.text = Loc.t("MAX")
			button.disabled = true
		else:
			button.text = Loc.t(("Buy %d" % cost) if lv == 0 else ("Upgrade %d" % cost))
			button.disabled = false
	if feedback.is_empty():
		_set_message(HINT, MUTED)
	else:
		_set_message(feedback, OK_COL)
	visible = true
	_position_near(anchor, tower_screen, viewport_size)

func update_resources(battle_gold: float, coins: int) -> void:
	if _gold_label != null:
		_gold_label.text = Loc.t("Gold %.1f" % maxf(0.0, battle_gold))
	if _coins_label != null:
		_coins_label.text = Loc.t("Coins %d" % maxi(0, coins))

func show_message(text: String, is_error: bool = false) -> void:
	_set_message(text, ERROR_COL if is_error else MUTED)

func _set_message(text: String, color: Color) -> void:
	if _message_label == null:
		return
	_message_label.text = Loc.t(text)
	_message_label.add_theme_color_override("font_color", color)

func _position_near(anchor: Vector2, tower_screen: Vector2, viewport_size: Vector2) -> void:
	var panel_size := get_combined_minimum_size()
	panel_size.x = maxf(PANEL_WIDTH, panel_size.x)
	size = panel_size
	var max_x: float = maxf(8.0, viewport_size.x - panel_size.x - 8.0)
	var x: float = clampf(anchor.x - panel_size.x * 0.5, 8.0, max_x)
	var y: float = anchor.y - panel_size.y - 12.0
	if y < 94.0:
		y = tower_screen.y + 58.0
	var max_y: float = maxf(8.0, viewport_size.y - panel_size.y - 8.0)
	y = clampf(y, 8.0, max_y)
	position = Vector2(x, y)

func _on_buy_pressed(ability_id: String) -> void:
	purchase_requested.emit(_tower_id, ability_id)

func _on_close_pressed() -> void:
	close()

func close() -> void:
	visible = false
	closed.emit()

func hide_panel() -> void:
	visible = false

func get_tower_id() -> int:
	return _tower_id

func get_ability_button(ability_id: String) -> Button:
	if _rows.has(ability_id):
		return (_rows[ability_id] as Dictionary).get("button", null) as Button
	return null

func get_close_button() -> Button:
	return _close_button

func get_level_id() -> int:
	return _level_id
