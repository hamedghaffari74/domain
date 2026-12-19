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

func _ready() -> void:
	_back_button.pressed.connect(_on_back_button_pressed)
	_back_button.set_meta(&"ui_sound", &"back")
	_ad_button.pressed.connect(_on_ad_button_pressed)
	_ad_button.text = ""
	_ad_notice_label.visible = false
	_crown_card.visible = false
	_tint_territory_bar()
	_tint_crown_bar()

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
