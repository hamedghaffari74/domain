extends Control
## Royal Buildings overlay: a pretty scrollable list of the five permanent
## buildings. The player buys each with coins and upgrades it from level 1 to
## 10; the list uses illustrated emblems (not 3D models) and shows current /
## next bonuses. Owned buildings are raised randomly inside the player's
## connected territory during levels (see city_builder.gd).

signal closed

const UiArt := preload("res://scripts/ui/ui_art.gd")
const GameIcon := preload("res://scripts/ui/game_icon.gd")
const RoyalBuildings := preload("res://scripts/campaign/royal_buildings.gd")
const RoyalBuildingIcon := preload("res://scripts/ui/royal_building_icon.gd")
const RoyalBuildingsIcon := preload("res://scripts/ui/royal_buildings_icon.gd")

const CARD_BG := Color(1.0, 0.95, 0.84)
const CARD_BORDER := Color(0.45, 0.3, 0.16)
const TEXT_DARK := Color(0.3, 0.2, 0.1)
const TEXT_MUTED := Color(0.55, 0.42, 0.28)
const BUY_GREEN := Color(0.36, 0.68, 0.3)
const UPGRADE_ORANGE := Color(0.94, 0.58, 0.18)
const MAX_GREY := Color(0.47, 0.45, 0.42)

var _open := false
var _card: PanelContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _coins: Label
var _message: Label
var _last_scroll_msec: int = -10000

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()
	CampaignManager.wallet_changed.connect(_on_wallet_changed)
	CampaignManager.royal_buildings_changed.connect(_on_royal_buildings_changed)

func is_open() -> bool:
	return _open

func open() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_open = true
	visible = true
	_update_layout()
	_message.text = ""
	_last_scroll_msec = -10000
	_refresh()
	_scroll.scroll_vertical = 0
	AudioManager.play_ui(&"open")
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)

func close_panel() -> void:
	if not _open:
		return
	_open = false
	visible = false
	AudioManager.play_ui(&"close")
	closed.emit()

# --- UI construction -------------------------------------------------------

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.58)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_card = PanelContainer.new()
	var card_box := UiArt.panel_style(Color(0.98, 0.92, 0.76, 0.99), CARD_BORDER, 22, 4)
	card_box.set_content_margin_all(16)
	_card.add_theme_stylebox_override("panel", card_box)
	center.add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 9)
	_card.add_child(col)

	# Header: castle emblem, title, dev helper, coin pill, close.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	col.add_child(header)
	var emblem := RoyalBuildingsIcon.new()
	emblem.custom_minimum_size = Vector2(56, 52)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(emblem)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", -1)
	header.add_child(titles)
	var title := Label.new()
	title.text = "Royal Buildings"
	title.add_theme_font_size_override("font_size", 27)
	title.add_theme_color_override("font_color", TEXT_DARK)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	titles.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Permanent bonuses for every battle"
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", TEXT_MUTED)
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	titles.add_child(subtitle)
	if OS.is_debug_build():
		var dev := Button.new()
		dev.text = "DEV +1000"
		dev.focus_mode = Control.FOCUS_NONE
		dev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dev.tooltip_text = "Developer testing: add 1000 coins"
		UiArt.style_button(dev, Color(0.48, 0.32, 0.72), 14)
		dev.pressed.connect(_on_dev_coins_pressed)
		header.add_child(dev)
	header.add_child(_coin_pill())
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(close, Color(0.8, 0.3, 0.24), 18)
	close.set_meta(&"ui_sound", &"")
	close.pressed.connect(close_panel)
	header.add_child(close)

	var hint := Label.new()
	hint.text = "Connected towers raise your owned buildings inside the land. More enclosed area builds more of them."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", TEXT_MUTED)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(hint)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_scroll.get_v_scroll_bar().value_changed.connect(_on_scroll_value_changed)
	col.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_list)

	_message = Label.new()
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", 17)
	_message.add_theme_color_override("font_color", TEXT_DARK)
	_message.custom_minimum_size = Vector2(0, 22)
	col.add_child(_message)

func _coin_pill() -> Control:
	var pill := PanelContainer.new()
	var box := UiArt.panel_style(Color(0.36, 0.24, 0.14, 0.92), Color(0.25, 0.16, 0.08), 16, 2)
	box.shadow_size = 0
	box.content_margin_left = 8
	box.content_margin_right = 12
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", box)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	pill.add_child(h)
	var icon := GameIcon.new()
	icon.custom_minimum_size = Vector2(26, 26)
	h.add_child(icon)
	icon.setup(GameIcon.Kind.COIN, 0, true, false)
	_coins = Label.new()
	_coins.add_theme_font_size_override("font_size", 18)
	_coins.add_theme_color_override("font_color", Color.WHITE)
	_coins.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(_coins)
	return pill

func _make_card(id: String) -> Control:
	var accent: Color = RoyalBuildings.get_accent(id)
	var level: int = CampaignManager.get_royal_building_level(id)
	var maxed: bool = level >= RoyalBuildings.MAX_LEVEL
	var cost: int = CampaignManager.get_royal_building_cost(id)
	var panel := PanelContainer.new()
	var box := UiArt.panel_style(CARD_BG, accent.darkened(0.12), 15, 3)
	box.shadow_size = 2
	box.shadow_offset = Vector2(0, 2)
	box.set_content_margin_all(9)
	panel.add_theme_stylebox_override("panel", box)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var icon := RoyalBuildingIcon.new()
	icon.custom_minimum_size = Vector2(114, 88)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.setup(id)
	row.add_child(icon)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 2)
	row.add_child(mid)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	mid.add_child(head)
	var name_label := Label.new()
	name_label.text = RoyalBuildings.display_name(id)
	name_label.add_theme_font_size_override("font_size", 21)
	name_label.add_theme_color_override("font_color", TEXT_DARK)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var level_label := Label.new()
	level_label.text = "Not owned" if level <= 0 else "Lv %d / %d" % [level, RoyalBuildings.MAX_LEVEL]
	level_label.add_theme_font_size_override("font_size", 15)
	level_label.add_theme_color_override("font_color", accent.darkened(0.25) if level > 0 else TEXT_MUTED)
	level_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(level_label)

	var tagline := Label.new()
	tagline.text = "%s — %s" % [RoyalBuildings.get_tagline(id), RoyalBuildings.get_description(id)]
	tagline.add_theme_font_size_override("font_size", 13)
	tagline.add_theme_color_override("font_color", TEXT_MUTED)
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(tagline)

	var effect_label := Label.new()
	effect_label.add_theme_font_size_override("font_size", 15)
	if level > 0:
		effect_label.text = "Current: %s" % RoyalBuildings.effect_text(id, level)
		effect_label.add_theme_color_override("font_color", accent.darkened(0.35))
	else:
		effect_label.text = "Level 1: %s" % RoyalBuildings.effect_text(id, 1)
		effect_label.add_theme_color_override("font_color", TEXT_DARK)
	mid.add_child(effect_label)

	if level > 0 and level < RoyalBuildings.MAX_LEVEL:
		var next_label := Label.new()
		next_label.text = "Next Lv %d: %s" % [level + 1, RoyalBuildings.effect_text(id, level + 1)]
		next_label.add_theme_font_size_override("font_size", 13)
		next_label.add_theme_color_override("font_color", TEXT_MUTED)
		mid.add_child(next_label)
	# Level pips (1..10).
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 3)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(pips)
	for i in RoyalBuildings.MAX_LEVEL:
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(17, 6)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pip_style := StyleBoxFlat.new()
		pip_style.bg_color = accent if i < level else Color(0.8, 0.74, 0.62)
		pip_style.set_corner_radius_all(3)
		pip.add_theme_stylebox_override("panel", pip_style)
		pips.add_child(pip)

	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 5)
	right.custom_minimum_size = Vector2(150, 0)
	row.add_child(right)
	if not maxed:
		var cost_row := HBoxContainer.new()
		cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
		cost_row.add_theme_constant_override("separation", 5)
		cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		right.add_child(cost_row)
		var coin := GameIcon.new()
		coin.custom_minimum_size = Vector2(20, 20)
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_row.add_child(coin)
		coin.setup(GameIcon.Kind.COIN, 0, true, false)
		var cost_label := Label.new()
		cost_label.text = str(cost)
		cost_label.add_theme_font_size_override("font_size", 17)
		cost_label.add_theme_color_override("font_color", TEXT_DARK)
		cost_row.add_child(cost_label)
	var action := Button.new()
	action.focus_mode = Control.FOCUS_NONE
	action.custom_minimum_size = Vector2(140, 42)
	if maxed:
		action.text = "MAX"
		action.disabled = true
		UiArt.style_button(action, MAX_GREY, 17)
		action.add_theme_stylebox_override("disabled", action.get_theme_stylebox("normal"))
	elif level <= 0:
		action.text = "Buy"
		UiArt.style_button(action, BUY_GREEN, 18)
		action.set_meta(&"ui_sound", &"")
		action.pressed.connect(_on_action_pressed.bind(id))
	else:
		action.text = "Upgrade"
		UiArt.style_button(action, UPGRADE_ORANGE, 18)
		action.set_meta(&"ui_sound", &"")
		action.pressed.connect(_on_action_pressed.bind(id))
	right.add_child(action)
	return panel

# --- Refresh -----------------------------------------------------------------

func _refresh() -> void:
	if _list == null:
		return
	_update_coins()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for id in RoyalBuildings.ORDER:
		_list.add_child(_make_card(id))
	UiArt.allow_touch_scroll(_list)

func _update_layout() -> void:
	if _card == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	_card.custom_minimum_size = Vector2(
		minf(940.0, maxf(680.0, vp.x - 48.0)),
		minf(620.0, maxf(440.0, vp.y - 24.0))
	)

func _on_scroll_value_changed(_value: float) -> void:
	_last_scroll_msec = Time.get_ticks_msec()

func _was_recently_scrolled() -> bool:
	return Time.get_ticks_msec() - _last_scroll_msec < 220

func _update_coins() -> void:
	if _coins != null:
		_coins.text = str(CampaignManager.get_coins())

func _show_message(text: String, good: bool) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", Color(0.2, 0.55, 0.25) if good else Color(0.75, 0.2, 0.15))

# --- Actions -----------------------------------------------------------------

func _on_action_pressed(id: String) -> void:
	if _was_recently_scrolled():
		return
	var building_name: String = RoyalBuildings.display_name(id)
	var result: Dictionary = CampaignManager.purchase_royal_building(id)
	if bool(result.get("ok", false)):
		AudioManager.play_ui(&"confirm")
		var level: int = int(result.get("level", 1))
		if bool(result.get("upgraded", false)):
			_show_message("Upgraded %s to level %d!" % [building_name, level], true)
		else:
			_show_message("Built %s! It can now appear inside your land." % building_name, true)
	else:
		var reason: String = str(result.get("reason", ""))
		AudioManager.play_ui(&"error")
		if reason == "coins":
			_show_message("Not enough coins: %s needs %d" % [building_name, int(result.get("cost", 0))], false)
		elif reason == "max":
			_show_message("%s is already max level" % building_name, false)
		else:
			_show_message("Could not buy %s" % building_name, false)

func _on_dev_coins_pressed() -> void:
	CampaignManager.dev_add_coins(1000)
	_show_message("DEV: +1000 coins", true)

func _on_wallet_changed(_c: int, _g: int) -> void:
	_update_coins()

func _on_royal_buildings_changed() -> void:
	if _open:
		_refresh.call_deferred()

func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			close_panel()
