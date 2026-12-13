extends Control
## Campaign level-selection screen. Builds its button list from
## CampaignManager's level list at runtime, so adding a level never
## requires touching this script (Phase 1 requirement 12).

const LevelButtonScene := preload("res://scenes/menus/level_button.tscn")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")

@onready var level_grid: GridContainer = $MarginContainer/VBoxContainer/ScrollContainer/LevelGrid
@onready var back_button: Button = $MarginContainer/VBoxContainer/BackButton
@onready var status_label: Label = $MarginContainer/VBoxContainer/StatusLabel
@onready var difficulty_option: OptionButton = $MarginContainer/VBoxContainer/DifficultyRow/DifficultyOption

func _ready() -> void:
	back_button.pressed.connect(_on_back_pressed)
	_populate_difficulties()
	CampaignManager.progression_changed.connect(_populate_levels)
	_populate_levels()

func _populate_difficulties() -> void:
	difficulty_option.clear()
	for level in [DifficultyPresets.Level.EASY, DifficultyPresets.Level.NORMAL, DifficultyPresets.Level.HARD]:
		difficulty_option.add_item(DifficultyPresets.label_for(level), level)
	difficulty_option.select(CampaignManager.get_difficulty())
	difficulty_option.item_selected.connect(_on_difficulty_selected)

func _on_difficulty_selected(index: int) -> void:
	CampaignManager.set_difficulty(difficulty_option.get_item_id(index))

func _populate_levels() -> void:
	for child in level_grid.get_children():
		child.queue_free()
	for level in CampaignManager.get_level_list():
		var btn := LevelButtonScene.instantiate()
		level_grid.add_child(btn)
		var unlocked := CampaignManager.is_level_unlocked(level.id)
		btn.setup(level.id, level.display_name, unlocked)
		btn.level_selected.connect(_on_level_selected)

func _on_level_selected(level_id: int) -> void:
	if not CampaignManager.is_level_unlocked(level_id):
		return # Locked levels must not be playable.
	var level := CampaignManager.get_level(level_id)
	if level == null or level.scene_path.is_empty():
		status_label.text = "%s is not available yet." % level.display_name if level != null else "This level is not available yet."
		return
	CampaignManager.start_level(level_id)

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/main_menu.tscn")
