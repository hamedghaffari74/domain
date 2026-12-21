extends Control
## Contextual tutorial overlay for Level 1. Non-modal: it never pauses the
## game or blocks the map, so an active battle is not interrupted. Steps
## advance on player action (Next) or on gameplay events (first dispatch,
## captures), completed steps are persisted through CampaignManager, and
## the whole tutorial can be skipped permanently.

signal highlight_requested(kind: String, tower_id: int)
signal finished

const STEPS := [
	"Welcome! Your red towers produce soldiers automatically.",
	"Drag from one of your towers to a gray tower to send your soldiers.",
	"Defeat the defenders to capture the tower.",
	"Captured towers produce soldiers for you.",
	"3+ towers of your color in a closed loop claim the land inside.",
	"A closed loop becomes a city; bigger cities raise capacity and production.",
]

@onready var _panel: PanelContainer = $TutorialPanel
@onready var _message_label: Label = $TutorialPanel/VBox/MessageLabel
@onready var _next_button: Button = $TutorialPanel/VBox/Buttons/NextButton
@onready var _skip_button: Button = $TutorialPanel/VBox/Buttons/SkipButton

var _step := 0
var _active := false
var _captures := 0
var _dispatch_seen := false

func _ready() -> void:
	_next_button.pressed.connect(_on_next_pressed)
	_skip_button.pressed.connect(_on_skip_pressed)
	hide()

func begin(step: int, skipped: bool) -> void:
	if skipped or step >= STEPS.size():
		_active = false
		hide()
		return
	_active = true
	_step = max(step, 0)
	if _condition_met(_step):
		_show_step()
	else:
		hide()

## Gameplay events from the level controller: "dispatch", "capture".
func notify_event(event_name: String) -> void:
	match event_name:
		"dispatch":
			_dispatch_seen = true
		"capture":
			_captures += 1
	if not _active or visible:
		return
	if _step < STEPS.size() and _condition_met(_step):
		_show_step()

func is_active() -> bool:
	return _active

func _condition_met(step: int) -> bool:
	match step:
		0, 1:
			return true
		2:
			return _dispatch_seen
		3, 4:
			return _captures >= 1
		5:
			return _captures >= 2
		_:
			return false

func _show_step() -> void:
	if not _active:
		return
	if _step >= STEPS.size():
		_finish()
		return
	show()
	_message_label.text = Loc.t(STEPS[_step])
	_next_button.text = Loc.t("Got it" if _step >= STEPS.size() - 1 else "Next")
	CampaignManager.set_tutorial_step(_step)
	if _step == 0:
		highlight_requested.emit("player_tower", 1)
	elif _step == 5:
		highlight_requested.emit("capacity", -1)

func _on_next_pressed() -> void:
	if not _active:
		return
	_step += 1
	CampaignManager.set_tutorial_step(_step)
	if _step >= STEPS.size():
		_finish()
		return
	if _condition_met(_step):
		_show_step()
	else:
		hide()

func _on_skip_pressed() -> void:
	CampaignManager.skip_tutorial()
	_active = false
	hide()
	finished.emit()

func _finish() -> void:
	_active = false
	CampaignManager.set_tutorial_step(STEPS.size())
	hide()
	finished.emit()
