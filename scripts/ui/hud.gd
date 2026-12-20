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

const TeamColors := preload("res://scripts/core/team_colors.gd")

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
@onready var _ironwall_time_label: Label = $IronwallCard/VBox/HeaderRow/IronwallTimeLabel
@onready var _ironwall_layer_row: HBoxContainer = $IronwallCard/VBox/LayerRow
@onready var _ironwall_status_label: Label = $IronwallCard/VBox/HeaderRow/IronwallStatus
@onready var _ironwall_progress: ProgressBar = $IronwallCard/VBox/IronwallProgress

var _ironwall_chips: Array[Dictionary] = []
var _ironwall_layer_cache: Array = []
var _ironwall_bar_style: StyleBoxFlat = null

func _ready() -> void:
	_back_button.pressed.connect(_on_back_button_pressed)
	_back_button.set_meta(&"ui_sound", &"back")
	_ad_button.pressed.connect(_on_ad_button_pressed)
	_ad_button.text = ""
	_ad_notice_label.visible = false
	_crown_card.visible = false
	_ironwall_card.visible = false
	_tint_territory_bar()
	_tint_crown_bar()
	_tint_ironwall_bar(Color(1.0, 0.82, 0.32))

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

## Ironwall Siege: reveal the wall-layer tracker card and build one chip per
## wall layer (from the player side to the enemy Citadel).
func show_ironwall_siege(layer_names: Array, hold_seconds: float) -> void:
	_ironwall_card.visible = true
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
		label.text = str(layer_names[i])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 11)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(label)
		_ironwall_layer_row.add_child(chip)
		_ironwall_chips.append({"panel": chip, "style": style, "label": label})
	_ironwall_progress.max_value = maxf(1.0, hold_seconds)
	_ironwall_progress.value = 0.0
	_ironwall_time_label.text = "0.0 / %.0fs" % hold_seconds
	_ironwall_status_label.text = "Capture a gate keep"
	_ironwall_status_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.65))
	_tint_ironwall_bar(Color(1.0, 0.82, 0.32))

## Ironwall Siege state: hold timer/status + per-layer chips.
## layer_states: Array of int per layer: 0 neutral, 1 player only, 2 enemy only,
## 3 contested (both sides hold a gate in that layer).
func set_ironwall_state(status: String, held: float, total: float, color: Color, layer_states: Array) -> void:
	_ironwall_status_label.text = status
	_ironwall_status_label.add_theme_color_override("font_color", color)
	_ironwall_time_label.text = "%.1f / %.0fs" % [held, total]
	_ironwall_progress.max_value = maxf(1.0, total)
	_ironwall_progress.value = held
	_tint_ironwall_bar(color)
	if layer_states == _ironwall_layer_cache:
		return
	_ironwall_layer_cache = layer_states.duplicate()
	var player_col := TeamColors.for_owner(1)
	var enemy_col := TeamColors.for_owner(2)
	for i in mini(_ironwall_chips.size(), layer_states.size()):
		var state: int = int(layer_states[i])
		var chip: Dictionary = _ironwall_chips[i]
		var style: StyleBoxFlat = chip["style"]
		var label: Label = chip["label"]
		match state:
			1:
				style.bg_color = Color(player_col.r * 0.42, player_col.g * 0.42, player_col.b * 0.42, 0.96)
				style.border_color = player_col.lightened(0.22)
				label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88))
			2:
				style.bg_color = Color(enemy_col.r * 0.42, enemy_col.g * 0.42, enemy_col.b * 0.42, 0.96)
				style.border_color = enemy_col.lightened(0.25)
				label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.92))
			3:
				style.bg_color = Color(0.34, 0.27, 0.13, 0.96)
				style.border_color = Color(1.0, 0.8, 0.36)
				label.add_theme_color_override("font_color", Color(1.0, 0.93, 0.7))
			_:
				style.bg_color = Color(0.19, 0.2, 0.23, 0.94)
				style.border_color = Color(0.44, 0.45, 0.48, 0.9)
				label.add_theme_color_override("font_color", Color(0.78, 0.79, 0.82))
		chip["panel"].queue_redraw()

func update_stats(stats: Dictionary) -> void:
	var percent: float = stats.get("percent", 0.0)
	var cities: int = stats.get("cities", 0)
	_area_value_label.text = "%.0f%%" % percent
	_area_detail_label.text = "%.0f area" % float(stats.get("area", 0.0))
	_territory_bar.value = percent
	_cities_label.text = "%d %s" % [cities, "city" if cities == 1 else "cities"]
	_soldiers_value_label.text = "%d" % int(stats.get("soldiers", 0))
	_towers_value_label.text = "%d / %d" % [int(stats.get("towers_owned", 0)), int(stats.get("tower_total", 0))]
	_capacity_value_label.text = "%d" % int(stats.get("capacity", 0))
	_production_value_label.text = "%.2f/s" % float(stats.get("production", 0.0))
	_population_value_label.text = "%d" % int(stats.get("population", 0))

func set_difficulty(label_text: String) -> void:
	_difficulty_value_label.text = label_text

## Back button label: "Campaign" normally, "Crown Hunt" in Crown Hunt stages.
func set_back_label(text: String) -> void:
	_back_button.text = text

## Crown Hunt: reveal the crown objective card and initialise its timer.
func show_crown_hunt(hold_seconds: float) -> void:
	_crown_card.visible = true
	_crown_progress.max_value = maxf(1.0, hold_seconds)
	_crown_progress.value = 0.0
	_crown_time_label.text = "0.0 / %.0fs" % hold_seconds
	_crown_status_label.text = "Crown is neutral"
	_crown_status_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.65))

## Crown Hunt: update who holds the crown and how long they have held it.
func set_crown_state(status: String, held: float, total: float, color: Color) -> void:
	_crown_status_label.text = status
	_crown_status_label.add_theme_color_override("font_color", color)
	_crown_time_label.text = "%.1f / %.0fs" % [held, total]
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
	_ad_button.tooltip_text = text
	_ad_button.disabled = disabled
	_ad_button.visible = visible_state
	_ad_button.queue_redraw()

func show_ad_notice(text: String, is_error: bool = false) -> void:
	_ad_notice_label.text = text
	_ad_notice_label.modulate = Color(1.0, 0.55, 0.45) if is_error else Color(0.75, 1.0, 0.72)
	_ad_notice_label.visible = true
	var tween := create_tween()
	tween.tween_interval(2.8)
	tween.tween_property(_ad_notice_label, "modulate:a", 0.0, 0.4)
	tween.finished.connect(func():
		_ad_notice_label.visible = false
		_ad_notice_label.modulate.a = 1.0
	)
