extends Control
## Shop overlay on the campaign map: buy and equip team colors (solid and
## two-tone, 100 coins), simple patterns (more expensive), tower models
## (1000 coins, player towers only) and troop skins for the moving soldiers
## with coins.
## Built entirely in code. All state goes through CampaignManager
## (buy_cosmetic / equip_cosmetic); the catalog is scripts/campaign/cosmetics.gd.

signal closed

const UiArt := preload("res://scripts/ui/ui_art.gd")
const GameIcon := preload("res://scripts/ui/game_icon.gd")
const ShopIcon := preload("res://scripts/ui/shop_icon.gd")
const Cosmetics := preload("res://scripts/campaign/cosmetics.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")
const CosmeticSwatch := preload("res://scripts/ui/cosmetic_swatch.gd")

const CARD_BG := Color(1.0, 0.95, 0.84)
const CARD_BORDER := Color(0.45, 0.3, 0.16)
const TEXT_DARK := Color(0.3, 0.2, 0.1)
const EQUIPPED_COLOR := Color(0.32, 0.7, 0.36)
const TABS := [["color", "Colors"], ["two_tone", "Two-Tone"], ["pattern", "Patterns"], ["tower", "Towers"], ["unit", "Troops"]]

var _tab: String = "color"
var _card: PanelContainer
var _scroll: ScrollContainer
var _grid: GridContainer
var _coins: Label
var _message: Label
var _preview: CosmeticSwatch
var _preview_label: Label
var _tab_buttons: Dictionary = {}
var _open: bool = false
var _last_scroll_msec: int = -10000

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()
	CampaignManager.wallet_changed.connect(_on_wallet_changed)
	CampaignManager.cosmetics_changed.connect(_on_cosmetics_changed)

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
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiArt.panel_style(Color(0.98, 0.92, 0.76, 0.98), CARD_BORDER))
	_card.custom_minimum_size = Vector2(800, 600)
	center.add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_card.add_child(col)
	# Header: market-stall icon (instead of the word "Shop"), (debug) coins
	# helper, coin pill, close.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	col.add_child(header)
	var header_left := HBoxContainer.new()
	header_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_left.alignment = BoxContainer.ALIGNMENT_BEGIN
	header.add_child(header_left)
	var shop_badge := ShopIcon.new()
	shop_badge.custom_minimum_size = Vector2(58, 52)
	shop_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_left.add_child(shop_badge)
	# TEMPORARY developer helper; never shown in release exports.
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
	# close_panel() plays the "close" sound itself.
	close.set_meta(&"ui_sound", &"")
	close.pressed.connect(close_panel)
	header.add_child(close)
	# Current look preview.
	var look := HBoxContainer.new()
	look.add_theme_constant_override("separation", 10)
	col.add_child(look)
	_preview = CosmeticSwatch.new()
	_preview.custom_minimum_size = Vector2(48, 48)
	look.add_child(_preview)
	_preview_label = Label.new()
	_preview_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_preview_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preview_label.add_theme_font_size_override("font_size", 18)
	_preview_label.add_theme_color_override("font_color", TEXT_DARK)
	look.add_child(_preview_label)
	# Tabs.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	col.add_child(tabs)
	for t in TABS:
		var key: String = String(t[0])
		var b := Button.new()
		b.text = String(t[1])
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta(&"ui_sound", &"select")
		b.pressed.connect(_select_tab.bind(key))
		tabs.add_child(b)
		_tab_buttons[key] = b
	# Item grid.
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_scroll.get_v_scroll_bar().value_changed.connect(_on_scroll_value_changed)
	col.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_scroll.add_child(_grid)
	_message = Label.new()
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", 18)
	_message.add_theme_color_override("font_color", TEXT_DARK)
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

func _make_card(item: Dictionary) -> Control:
	var id: String = String(item["id"])
	var equipped: bool = CampaignManager.is_cosmetic_equipped(id)
	var owned: bool = CampaignManager.is_cosmetic_owned(id)
	var panel := PanelContainer.new()
	var box := UiArt.panel_style(CARD_BG, EQUIPPED_COLOR if equipped else CARD_BORDER, 12, 4 if equipped else 2)
	box.shadow_size = 0
	box.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", box)
	panel.custom_minimum_size = Vector2(130, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)
	var swatch := CosmeticSwatch.new()
	var item_type: String = String(item.get("type", ""))
	var tall_preview: bool = item_type == Cosmetics.TYPE_TOWER or item_type == Cosmetics.TYPE_UNIT
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.custom_minimum_size = Vector2(0, 84 if tall_preview else 56)
	v.add_child(swatch)
	swatch.set_look(TeamColors.player_primary, TeamColors.player_secondary, TeamColors.player_two_tone)
	swatch.setup(item)
	var label := Label.new()
	label.text = String(item["name"])
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", TEXT_DARK)
	v.add_child(label)
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	if equipped:
		button.text = "Equipped"
		UiArt.style_button(button, EQUIPPED_COLOR, 14)
		button.add_theme_stylebox_override("disabled", button.get_theme_stylebox("normal"))
		button.disabled = true
	elif owned:
		button.text = "Equip"
		UiArt.style_button(button, Color(0.25, 0.55, 0.6), 14)
		button.set_meta(&"ui_sound", &"select")
		button.pressed.connect(_on_equip_pressed.bind(id))
	else:
		button.text = "Buy %d" % CampaignManager.get_cosmetic_price(id)
		UiArt.style_button(button, Color(0.96, 0.62, 0.18), 14)
		# _on_buy_pressed() plays confirm or error depending on the result.
		button.set_meta(&"ui_sound", &"")
		button.pressed.connect(_on_buy_pressed.bind(id))
	v.add_child(button)
	return panel

# --- Refresh -----------------------------------------------------------------

func _refresh() -> void:
	if _grid == null:
		return
	_update_coins()
	for key in _tab_buttons:
		var b: Button = _tab_buttons[key]
		UiArt.style_button(b, Color(0.96, 0.62, 0.18) if String(key) == _tab else Color(0.55, 0.42, 0.3), 16)
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for item in Cosmetics.items_of_type(_tab):
		_grid.add_child(_make_card(item))
	# Touch drags starting on any card/button must bubble to the ScrollContainer.
	UiArt.allow_touch_scroll(_grid)
	_update_preview()

func _update_layout() -> void:
	if _card == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	_card.custom_minimum_size = Vector2(
		minf(820.0, maxf(620.0, vp.x - 40.0)),
		minf(600.0, maxf(420.0, vp.y - 32.0))
	)

func _on_scroll_value_changed(_value: float) -> void:
	_last_scroll_msec = Time.get_ticks_msec()

func _was_recently_scrolled() -> bool:
	return Time.get_ticks_msec() - _last_scroll_msec < 220

func _update_coins() -> void:
	if _coins != null:
		_coins.text = str(CampaignManager.get_coins())

func _update_preview() -> void:
	var color_id: String = CampaignManager.get_equipped_color_id()
	var pattern_id: String = CampaignManager.get_equipped_pattern_id()
	var color_item: Dictionary = Cosmetics.get_item(color_id)
	var pattern_item: Dictionary = Cosmetics.get_item(pattern_id)
	var tower_item: Dictionary = Cosmetics.get_item(CampaignManager.get_equipped_tower_id())
	var unit_item: Dictionary = Cosmetics.get_item(CampaignManager.get_equipped_unit_id())
	_preview.set_look(TeamColors.player_primary, TeamColors.player_secondary, TeamColors.player_two_tone)
	if _tab == Cosmetics.TYPE_TOWER and not tower_item.is_empty():
		_preview.setup(tower_item)
	elif _tab == Cosmetics.TYPE_UNIT and not unit_item.is_empty():
		_preview.setup(unit_item)
	else:
		_preview.setup(pattern_item if pattern_id != Cosmetics.DEFAULT_PATTERN else color_item)
	_preview_label.text = "Your look: %s + %s  |  Tower: %s  |  Troops: %s" % [String(color_item.get("name", "?")), String(pattern_item.get("name", "Plain")), String(tower_item.get("name", "Classic Tower")), String(unit_item.get("name", "Footman"))]

func _show_message(text: String, good: bool) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", Color(0.2, 0.55, 0.25) if good else Color(0.75, 0.2, 0.15))

# --- Actions -------------------------------------------------------------------

func _select_tab(key: String) -> void:
	_tab = key
	_message.text = ""
	_refresh()
	if _scroll != null:
		_scroll.scroll_vertical = 0
	_last_scroll_msec = -10000

func _on_buy_pressed(id: String) -> void:
	if _was_recently_scrolled():
		return
	var result: Dictionary = CampaignManager.buy_cosmetic(id)
	var item_name: String = String(Cosmetics.get_item(id).get("name", id))
	if bool(result.get("ok", false)):
		AudioManager.play_ui(&"confirm")
		_show_message("Bought and equipped %s!" % item_name, true)
	elif String(result.get("reason", "")) == "coins":
		AudioManager.play_ui(&"error")
		_show_message("Not enough coins: %s costs %d" % [item_name, CampaignManager.get_cosmetic_price(id)], false)
	elif String(result.get("reason", "")) == "owned":
		AudioManager.play_ui(&"error")
		_show_message("You already own %s" % item_name, false)
	else:
		AudioManager.play_ui(&"error")

func _on_equip_pressed(id: String) -> void:
	if _was_recently_scrolled():
		return
	if CampaignManager.equip_cosmetic(id):
		_show_message("Equipped %s" % String(Cosmetics.get_item(id).get("name", id)), true)

func _on_dev_coins_pressed() -> void:
	CampaignManager.dev_add_coins(1000)
	_show_message("DEV: +1000 coins", true)

func _on_wallet_changed(_c: int, _g: int) -> void:
	_update_coins()

## Rebuilt deferred: the pressed card button must not be freed mid-signal.
func _on_cosmetics_changed() -> void:
	if _open:
		_refresh.call_deferred()

func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			close_panel()
