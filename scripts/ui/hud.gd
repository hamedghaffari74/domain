extends Control
## In-level HUD shared by every level: territory card (top-left), army card
## (bottom-left), economy card (bottom-right) and the Campaign button.
##
## Instanced into scenes/levels/level.tscn. Its look comes from
## resources/ui/game_theme.tres, so restyling the HUD for all levels means
## editing scenes/ui/hud.tscn or the theme once. The level controller only
## pushes numbers in through update_stats(); this script holds no game state.

signal back_pressed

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

func _ready() -> void:
	_back_button.pressed.connect(_on_back_button_pressed)
	_back_button.set_meta(&"ui_sound", &"back")
	_tint_territory_bar()

## The territory bar shows the player's share, so it uses the player's team
## color from TeamColors instead of a color baked into the theme.
func _tint_territory_bar() -> void:
	var fill := _territory_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill == null:
		return
	var tinted := fill.duplicate() as StyleBoxFlat
	tinted.bg_color = TeamColors.player_primary
	_territory_bar.add_theme_stylebox_override("fill", tinted)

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

## Brief gold pulse on the capacity value (used by the tutorial).
func pulse_capacity() -> void:
	var tween := create_tween()
	tween.tween_property(_capacity_value_label, "modulate", Color(1.0, 0.88, 0.4), 0.25)
	tween.tween_property(_capacity_value_label, "modulate", Color.WHITE, 0.9)

func _on_back_button_pressed() -> void:
	back_pressed.emit()
