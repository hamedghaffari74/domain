extends Button
## A single level entry in the campaign select screen. Purely visual +
## input; it has no knowledge of save data or scene paths — it just
## reports which level id was clicked.

signal level_selected(level_id: int)

var level_id: int = -1

const COLOR_UNLOCKED := Color(0.78, 0.18, 0.18) # red identity color
const COLOR_LOCKED := Color(0.35, 0.35, 0.38)

func _ready() -> void:
	pressed.connect(_on_pressed)

func setup(id: int, display_name: String, unlocked: bool) -> void:
	level_id = id
	text = display_name if unlocked else "%s\n[locked]" % display_name
	disabled = not unlocked # Locked levels must not be playable.
	modulate = COLOR_UNLOCKED if unlocked else COLOR_LOCKED
	focus_mode = Control.FOCUS_ALL if unlocked else Control.FOCUS_NONE

func _on_pressed() -> void:
	level_selected.emit(level_id)
