extends Control
## Crown Hunt challenge panel opened from the campaign map. Lists the
## crown_NN.tres levels, lets the player pick a difficulty and start a hunt.
## Completion is tracked separately in CampaignManager (extra.crown_hunt) and
## gives no campaign medals/coins.

signal play_requested(level_id: int, difficulty: int)
signal closed

const UiArt := preload("res://scripts/ui/ui_art.gd")
const MapPreview := preload("res://scripts/ui/map_preview.gd")
const GameIcon := preload("res://scripts/ui/game_icon.gd")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")

const CARD_BG := Color(1.0, 0.95, 0.84)
const CARD_BORDER := Color(0.45, 0.3, 0.16)
const TEXT_DARK := Color(0.3, 0.2, 0.1)
const GOLD_TEXT := Color(0.62, 0.42, 0.08)

var _open := false
var _difficulty := 1
var _card: PanelContainer
var _list: VBoxContainer
var _diff_buttons: Dictionary = {}

class CrownIcon extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = minf(size.x, size.y)
		if w <= 0.0:
			return
		var cx: float = size.x * 0.5
		var top: float = size.y * 0.2
		var bottom: float = size.y * 0.78
		var half: float = w * 0.42
		var pts := PackedVector2Array([
			Vector2(cx - half, bottom),
			Vector2(cx - half * 1.05, top + w * 0.06),
			Vector2(cx - half * 0.42, top + w * 0.34),
			Vector2(cx, top - w * 0.02),
			Vector2(cx + half * 0.42, top + w * 0.34),
			Vector2(cx + half * 1.05, top + w * 0.06),
			Vector2(cx + half, bottom)
		])
		draw_colored_polygon(pts, Color(1.0, 0.78, 0.25))
		var outline := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[4], pts[5], pts[6], pts[0]])
		draw_polyline(outline, Color(0.5, 0.32, 0.07), maxf(1.4, w * 0.055), true)
		draw_rect(Rect2(cx - half, bottom, half * 2.0, w * 0.16), Color(0.95, 0.66, 0.14))
		draw_circle(Vector2(cx - half * 1.02, top + w * 0.01), w * 0.065, Color(1.0, 0.92, 0.55))
		draw_circle(Vector2(cx, top - w * 0.06), w * 0.075, Color(1.0, 0.92, 0.55))
		draw_circle(Vector2(cx + half * 1.02, top + w * 0.01), w * 0.065, Color(1.0, 0.92, 0.55))
		draw_circle(Vector2(cx, bottom + w * 0.13), w * 0.07, Color(0.24, 0.62, 1.0))

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()
	CampaignManager.progression_changed.connect(_on_progression_changed)

func is_open() -> bool:
	return _open

func open() -> void:
	_open = true
	visible = true
	_difficulty = DifficultyPresets.clamp_level(CampaignManager.get_difficulty())
	_refresh()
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
	var box := UiArt.panel_style(Color(0.98, 0.92, 0.76, 0.98), CARD_BORDER, 22, 4)
	box.set_content_margin_all(16)
	_card.add_theme_stylebox_override("panel", box)
	_card.custom_minimum_size = Vector2(820, 560)
	center.add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_card.add_child(col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	col.add_child(header)
	var crown_icon := CrownIcon.new()
	crown_icon.custom_minimum_size = Vector2(36, 36)
	crown_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(crown_icon)
	var title := Label.new()
	title.text = "Crown Hunt"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", TEXT_DARK)
	header.add_child(title)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(close, Color(0.8, 0.3, 0.24), 18)
	close.set_meta(&"ui_sound", &"")
	close.pressed.connect(close_panel)
	header.add_child(close)

	var subtitle := Label.new()
	subtitle.text = "Capture the Crown Tower and hold it for the timer to win. Losing all your towers ends the hunt."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.4, 0.29, 0.17))
	col.add_child(subtitle)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 8)
	col.add_child(diff_row)
	var diff_label := Label.new()
	diff_label.text = "DIFFICULTY"
	diff_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	diff_label.add_theme_font_size_override("font_size", 14)
	diff_label.add_theme_color_override("font_color", Color(0.6, 0.4, 0.2))
	diff_row.add_child(diff_label)
	for d in DifficultyPresets.COUNT:
		var b := Button.new()
		b.text = DifficultyPresets.label_for(d)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(108, 38)
		b.set_meta(&"ui_sound", &"select")
		b.pressed.connect(_select_difficulty.bind(d))
		diff_row.add_child(b)
		_diff_buttons[d] = b

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)

func _refresh() -> void:
	if _list == null:
		return
	for d in _diff_buttons:
		var b: Button = _diff_buttons[d]
		var color: Color = UiArt.difficulty_color(int(d)) if int(d) == _difficulty else Color(0.55, 0.42, 0.3)
		UiArt.style_button(b, color, 16)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var levels: Array = CampaignManager.get_crown_level_list()
	if levels.is_empty():
		var empty := Label.new()
		empty.text = "No Crown Hunt levels yet."
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_theme_font_size_override("font_size", 18)
		empty.add_theme_color_override("font_color", TEXT_DARK)
		_list.add_child(empty)
		return
	for level in levels:
		_list.add_child(_make_card(level))
	UiArt.allow_touch_scroll(_list)

func _make_card(level: LevelData) -> Control:
	var panel := PanelContainer.new()
	var box := UiArt.panel_style(CARD_BG, CARD_BORDER, 14, 2)
	box.shadow_size = 0
	box.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", box)
	panel.custom_minimum_size = Vector2(0, 100)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var preview := MapPreview.new()
	preview.custom_minimum_size = Vector2(150, 84)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview.set_layout_path(level.layout_path)
	row.add_child(preview)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	info.add_child(title_row)
	var small_crown := CrownIcon.new()
	small_crown.custom_minimum_size = Vector2(24, 24)
	small_crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(small_crown)
	var title := Label.new()
	title.text = level.get_title()
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", TEXT_DARK)
	title_row.add_child(title)

	var desc := Label.new()
	desc.text = level.description if not level.description.is_empty() else "Capture and hold the Crown Tower."
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.4, 0.29, 0.17))
	info.add_child(desc)

	var hold_seconds: float = level.crown_hold_seconds
	if hold_seconds <= 0.0:
		hold_seconds = 15.0
	var objective := Label.new()
	objective.text = "Hold the Crown Tower for %d seconds" % int(round(hold_seconds))
	objective.add_theme_font_size_override("font_size", 14)
	objective.add_theme_color_override("font_color", GOLD_TEXT)
	info.add_child(objective)

	var cleared: bool = CampaignManager.is_crown_level_completed(level.id, _difficulty)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 5)
	info.add_child(status_row)
	if cleared:
		var check := GameIcon.new()
		check.custom_minimum_size = Vector2(18, 18)
		check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		status_row.add_child(check)
		check.setup(GameIcon.Kind.CHECK, 0, true, false)
		var status := Label.new()
		status.text = "Cleared on %s" % DifficultyPresets.label_for(_difficulty)
		status.add_theme_font_size_override("font_size", 13)
		status.add_theme_color_override("font_color", Color(0.25, 0.55, 0.25))
		status_row.add_child(status)
	else:
		var status := Label.new()
		status.text = "Not cleared on %s" % DifficultyPresets.label_for(_difficulty)
		status.add_theme_font_size_override("font_size", 13)
		status.add_theme_color_override("font_color", Color(0.55, 0.5, 0.45))
		status_row.add_child(status)

	var play := Button.new()
	play.text = "PLAY"
	play.focus_mode = Control.FOCUS_NONE
	play.custom_minimum_size = Vector2(120, 54)
	play.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(play, Color(0.36, 0.7, 0.28), 20)
	play.set_meta(&"ui_sound", &"confirm")
	play.pressed.connect(_on_play_pressed.bind(level.id))
	row.add_child(play)
	return panel

# --- Actions ---------------------------------------------------------------

func _select_difficulty(d: int) -> void:
	_difficulty = DifficultyPresets.clamp_level(d)
	_refresh()

func _on_play_pressed(level_id: int) -> void:
	play_requested.emit(level_id, _difficulty)

func _on_progression_changed() -> void:
	if _open:
		_refresh.call_deferred()

func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			close_panel()
