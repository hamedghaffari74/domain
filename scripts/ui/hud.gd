extends Control
## In-level HUD shared by every level: territory card (top-left), army card
## (bottom-left), economy card (bottom-right) and the Campaign button.
##
## Instanced into scenes/levels/level.tscn. Its look comes from
## resources/ui/game_theme.tres, so restyling the HUD for all levels means
## editing scenes/ui/hud.tscn or the theme once. The level controller only
## pushes numbers in through update_stats(); this script holds no game state.

signal back_pressed
signal ad_reward_pressed
signal zoom_in_pressed
signal zoom_out_pressed
signal zoom_reset_pressed

const TeamColors := preload("res://scripts/core/team_colors.gd")
const RoyalBuildings := preload("res://scripts/campaign/royal_buildings.gd")
const RoyalBuildingIcon := preload("res://scripts/ui/royal_building_icon.gd")
const MapTooltip := preload("res://scripts/ui/map_tooltip.gd")
const ZoomButton := preload("res://scripts/ui/zoom_button.gd")

@onready var _area_value_label: Label = $TerritoryCard/VBox/AreaRow/AreaValueLabel
@onready var _area_detail_label: Label = $TerritoryCard/VBox/AreaRow/AreaDetailLabel
@onready var _cities_label: Label = $TerritoryCard/VBox/AreaRow/CitiesLabel
@onready var _territory_bar: ProgressBar = $TerritoryCard/VBox/TerritoryBar
@onready var _soldiers_value_label: Label = $ArmyCard/Row/Soldiers/SoldiersValueLabel
@onready var _towers_value_label: Label = $ArmyCard/Row/Towers/TowersValueLabel
@onready var _capacity_value_label: Label = $ArmyCard/Row/Capacity/CapacityValueLabel
@onready var _production_value_label: Label = $EconomyCard/Row/Production/ProductionValueLabel
@onready var _population_value_label: Label = $EconomyCard/Row/Population/PopulationValueLabel
@onready var _difficulty_value_label: Label = $EconomyCard/Row/Difficulty/DifficultyValueLabel
@onready var _back_button: Button = $BackButton
@onready var _ad_button: Button = $AdButton
@onready var _ad_notice_label: Label = $AdNoticeLabel
@onready var _crown_card: PanelContainer = $CrownCard
@onready var _crown_status_label: Label = $CrownCard/VBox/CrownStatus
@onready var _crown_time_label: Label = $CrownCard/VBox/HeaderRow/CrownTimeLabel
@onready var _crown_progress: ProgressBar = $CrownCard/VBox/CrownProgress
@onready var _ironwall_card: PanelContainer = $IronwallCard
@onready var _ironwall_title_label: Label = $IronwallCard/VBox/HeaderRow/IronwallTitle
@onready var _ironwall_time_label: Label = $IronwallCard/VBox/HeaderRow/IronwallTimeLabel
@onready var _ironwall_gold_label: Label = $IronwallCard/VBox/HeaderRow/IronwallGold
@onready var _ironwall_layer_row: HBoxContainer = $IronwallCard/VBox/LayerRow
@onready var _ironwall_status_label: Label = $IronwallCard/VBox/HeaderRow/IronwallStatus
@onready var _ironwall_progress: ProgressBar = $IronwallCard/VBox/IronwallProgress
@onready var _royal_toggle: Button = $RoyalBonusToggle
@onready var _royal_bonus_card: PanelContainer = $RoyalBonusCard
@onready var _royal_row: VBoxContainer = $RoyalBonusCard/VBox/RoyalRow
@onready var _relic_row: VBoxContainer = $RoyalBonusCard/VBox/RelicRow
@onready var _zoom_controls: VBoxContainer = $ZoomControls

var _ironwall_chips: Array[Dictionary] = []
var _ironwall_layer_cache: Array = []
var _ironwall_bar_style: StyleBoxFlat = null
var _royal_pill_nodes: Array[Dictionary] = []
var _relic_pill_nodes: Array[Dictionary] = []
var _map_tooltip: Control = null
var _zoom_in_button: Button = null
var _zoom_out_button: Button = null
var _zoom_reset_button: Button = null
var _zoom_label: Label = null

func _ready() -> void:
	_back_button.pressed.connect(_on_back_button_pressed)
	_back_button.set_meta(&"ui_sound", &"back")
	_ad_button.pressed.connect(_on_ad_button_pressed)
	_ad_button.text = ""
	_ad_notice_label.visible = false
	_crown_card.visible = false
	_ironwall_card.visible = false
	_royal_toggle.visible = false
	_royal_bonus_card.visible = false
	_style_royal_toggle()
	_royal_toggle.toggled.connect(_on_royal_bonus_toggled)
	_tint_territory_bar()
	_tint_crown_bar()
	_tint_ironwall_bar(Color(1.0, 0.82, 0.32))
	_map_tooltip = MapTooltip.new()
	_map_tooltip.name = "MapTooltip"
	add_child(_map_tooltip)
	_build_zoom_controls()

## Map zoom buttons (+ / - / reset) shared by every level and mode. They sit
## in the open right-hand margin below the rewarded-ad button.
func _build_zoom_controls() -> void:
	if _zoom_controls == null:
		return
	for child in _zoom_controls.get_children():
		child.queue_free()
	var accent := Color(0.86, 0.68, 0.38)
	_zoom_in_button = _make_zoom_button("ZoomInButton", ZoomButton.Kind.ZOOM_IN, "Zoom in", accent, zoom_in_pressed)
	_zoom_out_button = _make_zoom_button("ZoomOutButton", ZoomButton.Kind.ZOOM_OUT, "Zoom out", accent, zoom_out_pressed)
	_zoom_reset_button = _make_zoom_button("ZoomResetButton", ZoomButton.Kind.RESET, "Reset zoom (overview)", accent, zoom_reset_pressed)
	_zoom_label = Label.new()
	_zoom_label.name = "ZoomPercent"
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_label.add_theme_font_size_override("font_size", 10)
	_zoom_label.add_theme_color_override("font_color", Color(0.86, 0.84, 0.76))
	_zoom_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	_zoom_label.add_theme_constant_override("outline_size", 3)
	_zoom_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zoom_label.text = "100%"
	_zoom_controls.add_child(_zoom_label)

func _make_zoom_button(node_name: String, kind: int, tip: String, accent: Color, sig: Signal) -> Button:
	var button: Button = ZoomButton.new()
	button.name = node_name
	button.call("setup", kind, accent)
	button.tooltip_text = Loc.t(tip)
	button.set_meta(&"ui_sound", &"select")
	button.pressed.connect(func() -> void: sig.emit())
	_zoom_controls.add_child(button)
	return button

## Updates the zoom buttons + percentage readout (overview = 100%).
func set_zoom_state(zoom: float, min_zoom: float, max_zoom: float) -> void:
	if _zoom_label != null:
		_zoom_label.text = Loc.t("%d%%" % int(round(zoom * 100.0)))
	if _zoom_in_button != null:
		var can_zoom_in: bool = zoom < max_zoom - 0.001
		_zoom_in_button.disabled = not can_zoom_in
		_zoom_in_button.modulate = Color.WHITE if can_zoom_in else Color(1.0, 1.0, 1.0, 0.8)
		_zoom_in_button.queue_redraw()
	if _zoom_out_button != null:
		var can_zoom_out: bool = zoom > min_zoom + 0.001
		_zoom_out_button.disabled = not can_zoom_out
		_zoom_out_button.modulate = Color.WHITE if can_zoom_out else Color(1.0, 1.0, 1.0, 0.8)
		_zoom_out_button.queue_redraw()
	if _zoom_reset_button != null:
		_zoom_reset_button.queue_redraw()

## The territory bar shows the player's share, so it uses the player's team
## color from TeamColors instead of a color baked into the theme.
func _tint_territory_bar() -> void:
	var fill := _territory_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill == null:
		return
	var tinted := fill.duplicate() as StyleBoxFlat
	tinted.bg_color = TeamColors.player_primary
	_territory_bar.add_theme_stylebox_override("fill", tinted)

func _tint_crown_bar() -> void:
	var fill := _crown_progress.get_theme_stylebox("fill") as StyleBoxFlat
	if fill == null:
		return
	var tinted := fill.duplicate() as StyleBoxFlat
	tinted.bg_color = Color(1.0, 0.82, 0.32)
	_crown_progress.add_theme_stylebox_override("fill", tinted)

func _tint_ironwall_bar(color: Color) -> void:
	if _ironwall_progress == null:
		return
	var fill := _ironwall_progress.get_theme_stylebox("fill") as StyleBoxFlat
	if fill == null:
		return
	if _ironwall_bar_style == null:
		_ironwall_bar_style = fill.duplicate() as StyleBoxFlat
	_ironwall_bar_style.bg_color = color
	_ironwall_progress.add_theme_stylebox_override("fill", _ironwall_bar_style)

## Ironwall Siege: live battle-gold readout in the objective card header.
func set_ironwall_gold(gold: float, rate: float) -> void:
	if _ironwall_gold_label != null:
		_ironwall_gold_label.text = Loc.t("Gold %.1f (+%.1f/s)" % [maxf(0.0, gold), maxf(0.0, rate)])

## Ironwall Siege: reveal the wall-layer tracker card and build one chip per
## wall layer (from the player side to the enemy Citadel). `three_way` adds the
## 3-WAY badge label for the ENEMY + ENEMY2 circular/triangular stages.
func show_ironwall_siege(layer_names: Array, hold_seconds: float, three_way: bool = false) -> void:
	_ironwall_card.visible = true
	if _ironwall_title_label != null:
		_ironwall_title_label.text = Loc.t("3-WAY IRONWALL" if three_way else "IRONWALL SIEGE")
	_ironwall_chips.clear()
	_ironwall_layer_cache = []
	for child in _ironwall_layer_row.get_children():
		child.queue_free()
	for i in layer_names.size():
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size = Vector2(0, 23)
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(8)
		style.set_border_width_all(1)
		style.border_width_bottom = 2
		style.content_margin_left = 6
		style.content_margin_right = 6
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		chip.add_theme_stylebox_override("panel", style)
		var label := Label.new()
		label.text = Loc.t(str(layer_names[i]))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 11)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(label)
		_ironwall_layer_row.add_child(chip)
		_ironwall_chips.append({"panel": chip, "style": style, "label": label})
	_ironwall_progress.max_value = maxf(1.0, hold_seconds)
	_ironwall_progress.value = 0.0
	_ironwall_time_label.text = Loc.t("0.0 / %.0fs" % hold_seconds)
	_ironwall_status_label.text = Loc.t("Capture a gate keep")
	_ironwall_status_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.65))
	_tint_ironwall_bar(Color(1.0, 0.82, 0.32))

## Ironwall Siege state: hold timer/status + per-layer chips.
## layer_states: per-layer bitmask — 1 player, 2 ENEMY, 4 rival ENEMY2
## (e.g. 0 neutral, 3 player+enemy, 5 enemy+rival, 7 all three).
func set_ironwall_state(status: String, held: float, total: float, color: Color, layer_states: Array) -> void:
	_ironwall_status_label.text = Loc.t(status)
	_ironwall_status_label.add_theme_color_override("font_color", color)
	_ironwall_time_label.text = Loc.t("%.1f / %.0fs" % [held, total])
	_ironwall_progress.max_value = maxf(1.0, total)
	_ironwall_progress.value = held
	_tint_ironwall_bar(color)
	if layer_states == _ironwall_layer_cache:
		return
	_ironwall_layer_cache = layer_states.duplicate()
	var player_col := TeamColors.for_owner(1)
	var enemy_col := TeamColors.for_owner(2)
	var rival_col := TeamColors.for_owner(3)
	for i in mini(_ironwall_chips.size(), layer_states.size()):
		var state: int = int(layer_states[i])
		var chip: Dictionary = _ironwall_chips[i]
		var style: StyleBoxFlat = chip["style"]
		var label: Label = chip["label"]
		var fill := Color(0.19, 0.2, 0.23, 0.94)
		var edge := Color(0.44, 0.45, 0.48, 0.9)
		var text_col := Color(0.78, 0.79, 0.82)
		match state:
			1:
				fill = player_col
				edge = player_col.lightened(0.22)
				text_col = Color(1.0, 0.96, 0.88)
			2:
				fill = enemy_col
				edge = enemy_col.lightened(0.25)
				text_col = Color(1.0, 0.96, 0.92)
			4:
				fill = rival_col
				edge = rival_col.lightened(0.28)
				text_col = Color(1.0, 0.95, 1.0)
			3:
				fill = Color(0.82, 0.56, 0.22)
				edge = Color(1.0, 0.8, 0.36)
				text_col = Color(1.0, 0.95, 0.82)
			5:
				fill = enemy_col.lerp(rival_col, 0.5)
				edge = fill.lightened(0.3)
				text_col = Color(1.0, 0.95, 1.0)
			6:
				fill = player_col.lerp(rival_col, 0.5)
				edge = fill.lightened(0.3)
				text_col = Color(1.0, 0.95, 0.96)
			7:
				fill = Color(0.62, 0.46, 0.42)
				edge = Color(1.0, 0.9, 0.72)
				text_col = Color(1.0, 0.97, 0.9)
		if state != 0:
			style.bg_color = Color(fill.r * 0.42, fill.g * 0.42, fill.b * 0.42, 0.96)
			style.border_color = edge
			label.add_theme_color_override("font_color", text_col)
		else:
			style.bg_color = fill
			style.border_color = edge
			label.add_theme_color_override("font_color", text_col)
		chip["panel"].queue_redraw()

## Ironwall Siege: show the collapsed Royal Bonus button in the empty strip
## under the territory card. The full five-building + three-relic list opens
## only when tapped, so the HUD never permanently covers courtyard towers.
func show_ironwall_royal_bar() -> void:
	_royal_toggle.visible = true
	_royal_toggle.set_pressed_no_signal(false)
	_royal_bonus_card.visible = false

func update_ironwall_royal_bar(buildings: Array, relics: Array, pulse_ids: Array = []) -> void:
	_royal_toggle.visible = true
	if _royal_pill_nodes.size() != buildings.size():
		for child in _royal_row.get_children():
			child.queue_free()
		_royal_pill_nodes.clear()
		for entry in buildings:
			var e: Dictionary = entry
			var id: String = str(e.get("id", ""))
			var accent: Color = e.get("accent", Color(0.8, 0.6, 0.3))
			var pill := PanelContainer.new()
			pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pill.custom_minimum_size = Vector2(0, 30)
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0.075, 0.085, 0.115, 0.95)
			style.border_color = Color(accent.r, accent.g, accent.b, 0.62)
			style.set_border_width_all(1)
			style.border_width_bottom = 2
			style.set_corner_radius_all(9)
			style.content_margin_left = 2
			style.content_margin_right = 4
			style.content_margin_top = 2
			style.content_margin_bottom = 2
			pill.add_theme_stylebox_override("panel", style)
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 2)
			hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pill.add_child(hb)
			var icon := RoyalBuildingIcon.new()
			icon.custom_minimum_size = Vector2(22, 22)
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			icon.setup(id)
			hb.add_child(icon)
			var label := Label.new()
			label.add_theme_font_size_override("font_size", 10)
			label.add_theme_color_override("font_color", Color(0.96, 0.94, 0.86))
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_child(label)
			_royal_row.add_child(pill)
			_royal_pill_nodes.append({"id": id, "panel": pill, "style": style, "label": label, "icon": icon})
	if _relic_pill_nodes.size() != relics.size():
		for child in _relic_row.get_children():
			child.queue_free()
		_relic_pill_nodes.clear()
		for entry in relics:
			var e2: Dictionary = entry
			var accent2: Color = e2.get("color", Color(0.8, 0.6, 0.3))
			var chip := PanelContainer.new()
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var style2 := StyleBoxFlat.new()
			style2.bg_color = Color(0.075, 0.085, 0.115, 0.9)
			style2.border_color = Color(accent2.r, accent2.g, accent2.b, 0.4)
			style2.set_border_width_all(1)
			style2.set_corner_radius_all(7)
			style2.content_margin_left = 4
			style2.content_margin_right = 4
			style2.content_margin_top = 1
			style2.content_margin_bottom = 1
			chip.add_theme_stylebox_override("panel", style2)
			var label2 := Label.new()
			label2.add_theme_font_size_override("font_size", 10)
			label2.add_theme_color_override("font_color", Color(0.82, 0.82, 0.84))
			label2.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.add_child(label2)
			_relic_row.add_child(chip)
			_relic_pill_nodes.append({"role": int(e2.get("role", 0)), "panel": chip, "style": style2, "label": label2})
	for i in mini(_royal_pill_nodes.size(), buildings.size()):
		var entry2: Dictionary = buildings[i]
		var node: Dictionary = _royal_pill_nodes[i]
		var id2: String = str(entry2.get("id", ""))
		var owned: bool = bool(entry2.get("owned", false))
		var accent3: Color = entry2.get("accent", Color(0.8, 0.6, 0.3))
		var style3: StyleBoxFlat = node["style"]
		var label3: Label = node["label"]
		var icon3: Control = node["icon"]
		label3.text = Loc.t(str(entry2.get("text", "")))
		style3.border_color = Color(accent3.r, accent3.g, accent3.b, 0.75 if owned else 0.25)
		style3.bg_color = Color(0.075, 0.085, 0.115, 0.95) if owned else Color(0.07, 0.075, 0.09, 0.72)
		label3.add_theme_color_override("font_color", Color(0.97, 0.95, 0.87) if owned else Color(0.55, 0.56, 0.6))
		icon3.modulate = Color.WHITE if owned else Color(0.55, 0.56, 0.6, 0.7)
		(node["panel"] as Control).queue_redraw()
		if pulse_ids.has(id2) and owned:
			_pulse_pill(node["panel"] as Control)
	for i in mini(_relic_pill_nodes.size(), relics.size()):
		var entry3: Dictionary = relics[i]
		var node2: Dictionary = _relic_pill_nodes[i]
		var active: bool = bool(entry3.get("active", false))
		var accent4: Color = entry3.get("color", Color(0.8, 0.6, 0.3))
		var style4: StyleBoxFlat = node2["style"]
		var label4: Label = node2["label"]
		label4.text = Loc.t(str(entry3.get("text", "")))
		style4.bg_color = Color(accent4.r * 0.26, accent4.g * 0.24, accent4.b * 0.26, 0.96) if active else Color(0.07, 0.075, 0.09, 0.72)
		style4.border_color = Color(accent4.r, accent4.g, accent4.b, 0.85 if active else 0.28)
		label4.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86) if active else Color(0.56, 0.58, 0.62))
		(node2["panel"] as Control).queue_redraw()
		if active and pulse_ids.has("relic_%d" % int(entry3.get("role", 0))):
			_pulse_pill(node2["panel"] as Control)
	if not pulse_ids.is_empty() and not _royal_bonus_card.visible:
		_pulse_royal_toggle()

func _style_royal_toggle() -> void:
	_royal_toggle.focus_mode = Control.FOCUS_NONE
	_royal_toggle.add_theme_font_size_override("font_size", 12)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_royal_toggle.add_theme_color_override(key, Color(0.97, 0.94, 0.85))
	_royal_toggle.add_theme_stylebox_override("normal", _royal_toggle_box(Color(0.085, 0.095, 0.125, 0.94), 0.62, 0))
	_royal_toggle.add_theme_stylebox_override("hover", _royal_toggle_box(Color(0.14, 0.15, 0.19, 0.97), 0.9, 0))
	_royal_toggle.add_theme_stylebox_override("pressed", _royal_toggle_box(Color(0.3, 0.22, 0.1, 0.97), 0.95, 2))
	_royal_toggle.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _royal_toggle_box(bg: Color, border_alpha: float, extra_top: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = Color(0.9, 0.72, 0.4, border_alpha)
	box.set_border_width_all(1)
	box.border_width_bottom = 2
	box.set_corner_radius_all(10)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 4 + extra_top
	box.content_margin_bottom = 4
	box.shadow_color = Color(0, 0, 0, 0.28)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 2)
	return box

func _on_royal_bonus_toggled(toggled_on: bool) -> void:
	_royal_bonus_card.visible = toggled_on
	AudioManager.play_ui(&"select")

func _pulse_royal_toggle() -> void:
	_royal_toggle.pivot_offset = _royal_toggle.size * 0.5
	var t := create_tween()
	t.tween_property(_royal_toggle, "scale", Vector2(1.1, 1.1), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_royal_toggle, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _pulse_pill(panel: Control) -> void:
	panel.pivot_offset = panel.size * 0.5
	var t := create_tween()
	t.tween_property(panel, "scale", Vector2(1.14, 1.14), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func show_map_tooltip(anchor: Vector2, title: String, lines: Array, accent: Color) -> void:
	if _map_tooltip != null:
		_map_tooltip.call("show_info", anchor, title, lines, accent)

func hide_map_tooltip() -> void:
	if _map_tooltip != null:
		_map_tooltip.call("hide_info")

func update_stats(stats: Dictionary) -> void:
	var percent: float = stats.get("percent", 0.0)
	var cities: int = stats.get("cities", 0)
	_area_value_label.text = Loc.t("%.0f%%" % percent)
	_area_detail_label.text = Loc.t("%.0f area" % float(stats.get("area", 0.0)))
	_territory_bar.value = percent
	_cities_label.text = Loc.t("%d %s" % [cities, "city" if cities == 1 else "cities"])
	_soldiers_value_label.text = "%d" % int(stats.get("soldiers", 0))
	_towers_value_label.text = "%d / %d" % [int(stats.get("towers_owned", 0)), int(stats.get("tower_total", 0))]
	_capacity_value_label.text = "%d" % int(stats.get("capacity", 0))
	_production_value_label.text = Loc.t("%.2f/s" % float(stats.get("production", 0.0)))
	_population_value_label.text = "%d" % int(stats.get("population", 0))

func set_difficulty(label_text: String) -> void:
	_difficulty_value_label.text = Loc.t(label_text)

## Back button label: "Campaign" normally, "Crown Hunt" in Crown Hunt stages.
func set_back_label(text: String) -> void:
	_back_button.text = Loc.t(text)

## Crown Hunt: reveal the crown objective card and initialise its timer.
func show_crown_hunt(hold_seconds: float) -> void:
	_crown_card.visible = true
	_crown_progress.max_value = maxf(1.0, hold_seconds)
	_crown_progress.value = 0.0
	_crown_time_label.text = Loc.t("0.0 / %.0fs" % hold_seconds)
	_crown_status_label.text = Loc.t("Crown is neutral")
	_crown_status_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.65))

## Crown Hunt: update who holds the crown and how long they have held it.
func set_crown_state(status: String, held: float, total: float, color: Color) -> void:
	_crown_status_label.text = Loc.t(status)
	_crown_status_label.add_theme_color_override("font_color", color)
	_crown_time_label.text = Loc.t("%.1f / %.0fs" % [held, total])
	_crown_progress.max_value = maxf(1.0, total)
	_crown_progress.value = held

## Brief gold pulse on the capacity value (used by the tutorial).
func pulse_capacity() -> void:
	var tween := create_tween()
	tween.tween_property(_capacity_value_label, "modulate", Color(1.0, 0.88, 0.4), 0.25)
	tween.tween_property(_capacity_value_label, "modulate", Color.WHITE, 0.9)

func _on_back_button_pressed() -> void:
	back_pressed.emit()

func _on_ad_button_pressed() -> void:
	ad_reward_pressed.emit()

func set_ad_button_state(text: String, disabled: bool, visible_state: bool = true) -> void:
	# The button is icon-only; keep the descriptive text as a tooltip/accessibility hint.
	_ad_button.text = ""
	_ad_button.tooltip_text = Loc.t(text)
	_ad_button.disabled = disabled
	_ad_button.visible = visible_state
	_ad_button.queue_redraw()

func show_ad_notice(text: String, is_error: bool = false) -> void:
	_ad_notice_label.text = Loc.t(text)
	_ad_notice_label.modulate = Color(1.0, 0.55, 0.45) if is_error else Color(0.75, 1.0, 0.72)
	_ad_notice_label.visible = true
	var tween := create_tween()
	tween.tween_interval(2.8)
	tween.tween_property(_ad_notice_label, "modulate:a", 0.0, 0.4)
	tween.finished.connect(func():
		_ad_notice_label.visible = false
		_ad_notice_label.modulate.a = 1.0
	)
