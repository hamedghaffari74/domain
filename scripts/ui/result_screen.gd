extends ColorRect
## Victory/defeat overlay shared by every level. The level controller calls
## show_result(); the buttons are reported back through signals.

signal retry_pressed
signal campaign_pressed

const TeamColors := preload("res://scripts/core/team_colors.gd")

@onready var _title: Label = $CenterContainer/VBox/TitleLabel
@onready var _message: Label = $CenterContainer/VBox/MessageLabel
@onready var _retry_button: Button = $CenterContainer/VBox/RetryButton
@onready var _campaign_button: Button = $CenterContainer/VBox/CampaignButton

func _ready() -> void:
	hide()
	_retry_button.pressed.connect(_on_retry_button_pressed)
	_campaign_button.pressed.connect(_on_campaign_button_pressed)

func show_result(victory: bool, message: String) -> void:
	if victory:
		_title.text = "VICTORY"
		_title.modulate = TeamColors.PLAYER.lightened(0.2)
	else:
		_title.text = "DEFEAT"
		_title.modulate = TeamColors.ENEMY.lightened(0.3)
	_message.text = message
	show()

func _on_retry_button_pressed() -> void:
	retry_pressed.emit()

func _on_campaign_button_pressed() -> void:
	campaign_pressed.emit()
