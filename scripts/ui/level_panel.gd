extends Control
## Animated level info panel shown when a level is picked on the campaign
## map. Shows title, mini map preview, description and three difficulty
## cards (badge, name, reward, completion, medal) plus a Play button.
## Replaces the old difficulty dropdown. Built entirely in code.

signal play_requested(level_id: int, difficulty: int)
signal closed

const UiArt := preload("res://scripts/ui/ui_art.gd")
const GameIcon := preload("res://scripts/ui/game_icon.gd")
const MapPreview := preload("res://scripts/ui/map_preview.gd")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")

const CARD_BG := Color(1.0, 0.95, 0.84)
const CARD_BORDER := Color(0.45, 0.3, 0.16)
const TEXT_DARK := Color(0.3, 0.2, 0.1)

var _level: LevelData
var _difficulty := 1
var _crown_mode := false
var _dim: ColorRect
var _card: PanelContainer
var _title: Label
var _subtitle: Label
var _preview: MapPreview
var _desc: Label
var _cards: Array[Button] = []
var _play: Button
var _tween: Tween

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()

func is_open() -> bool:
	return visible

func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.08, 0.1, 0.05, 0.55)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_card = PanelContainer.new()
	var box := UiArt.panel_style(CARD_BG, CARD_BORDER, 22, 4)
	box.set_content_margin_all(18)
	_card.add_theme_stylebox_override("panel", box)
	_card.custom_minimum_size = Vector2(500, 0)
	_card.resized.connect(_on_card_resized)
	center.add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_card.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	_subtitle = _label(titles, 15, Color(0.6, 0.4, 0.2))
	_title = _label(titles, 28, TEXT_DARK)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(48, 44)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(close, Color(0.8, 0.3, 0.24), 18)
	# close_panel() plays the "close" sound itself (also for dim click / Esc).
	close.set_meta(&"ui_sound", &"")
	close.pressed.connect(close_panel)
	head.add_child(close)
	_preview = MapPreview.new()
	_preview.custom_minimum_size = Vector2(0, 150)
	col.add_child(_preview)
	_desc = _label(col, 16, Color(0.38, 0.27, 0.16))
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var pick := _label(col, 15, Color(0.6, 0.4, 0.2))
	pick.text = "CHOOSE DIFFICULTY"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	for d in DifficultyPresets.COUNT:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(146, 176)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.set_meta(&"ui_sound", &"select")
		btn.pressed.connect(_select.bind(d))
		row.add_child(btn)
		_cards.append(btn)
	_play = Button.new()
	_play.text = "PLAY"
	_play.focus_mode = Control.FOCUS_NONE
	_play.custom_minimum_size = Vector2(240, 60)
	_play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(_play, Color(0.36, 0.7, 0.28), 26)
	_play.set_meta(&"ui_sound", &"confirm")
	_play.pressed.connect(_on_play)
	col.add_child(_play)

func _label(parent: Control, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _icon(parent: Control, kind: int, tier: int, earned: bool, sz: float, animated: bool = false) -> Control:
	var icon := GameIcon.new()
	icon.custom_minimum_size = Vector2(sz, sz)
	parent.add_child(icon)
	icon.setup(kind, tier, earned, animated)
	return icon

func _hbox(parent: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 4)
	parent.add_child(h)
	return h

## Opens the panel for a level (must be unlocked and playable). In crown_mode
## every difficulty is open immediately, completion is tracked by Crown Hunt
## and no campaign coins/gems/medals are shown.
func open(level: LevelData, crown_mode: bool = false) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_level = level
	_crown_mode = crown_mode
	if _crown_mode:
		_difficulty = DifficultyPresets.clamp_level(CampaignManager.get_difficulty())
	else:
		# Default to the last used difficulty if it is open here, otherwise the
		# first open one (per-difficulty unlock rule).
		_difficulty = CampaignManager.get_unlocked_difficulty(level.id, CampaignManager.get_difficulty())
		if _difficulty < 0:
			_difficulty = DifficultyPresets.Level.EASY
	_subtitle.text = ("CROWN %d" % level.id) if _crown_mode else ("LEVEL %d" % level.id)
	_title.text = level.get_title()
	var desc_text: String = level.description
	if desc_text.is_empty():
		desc_text = "Capture and hold the Crown Tower." if _crown_mode else "Capture every tower to win."
	if _crown_mode:
		var hold_seconds: float = level.crown_hold_seconds
		if hold_seconds <= 0.0:
			hold_seconds = 15.0
		desc_text += "\nHold the Crown Tower for %d seconds to win." % int(round(hold_seconds))
	_desc.text = desc_text
	_preview.set_layout_path(level.layout_path)
	for d in _cards.size():
		_fill_card(_cards[d], d)
	_style_cards()
	visible = true
	AudioManager.play_ui(&"open")
	_animate(true)

func close_panel() -> void:
	if not visible:
		return
	AudioManager.play_ui(&"close")
	_animate(false)

func _fill_card(btn: Button, d: int) -> void:
	for child in btn.get_children():
		child.queue_free()
	var locked: bool = (not _crown_mode) and (not CampaignManager.is_difficulty_unlocked(_level.id, d))
	btn.disabled = locked
	var done: bool
	if _crown_mode:
		done = CampaignManager.is_crown_level_completed(_level.id, d)
	else:
		done = CampaignManager.is_difficulty_completed(_level.id, d)
	var medal: bool = (not _crown_mode) and CampaignManager.has_medal(_level.id, d)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 6
	v.offset_top = 8
	v.offset_right = -6
	v.offset_bottom = -8
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	btn.add_child(v)
	if locked:
		_fill_locked_card(v, d)
		return
	var top := _hbox(v)
	top.add_theme_constant_override("separation", 8)
	_icon(top, GameIcon.Kind.DIFFICULTY, d, true, 36)
	if _crown_mode:
		_icon(top, GameIcon.Kind.CROWN, d, done, 36)
	else:
		_icon(top, GameIcon.Kind.MEDAL, d, medal, 36, medal)
	var title_lbl := _label(v, 19, UiArt.difficulty_color(d).darkened(0.35))
	title_lbl.text = DifficultyPresets.label_for(d)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _crown_mode:
		var hold_lbl := _label(v, 15, TEXT_DARK)
		hold_lbl.text = "Hold the crown"
		hold_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var status := _hbox(v)
		if done:
			_icon(status, GameIcon.Kind.CHECK, 0, true, 18)
			_label(status, 14, Color(0.25, 0.55, 0.25)).text = "Cleared"
		else:
			_label(status, 14, Color(0.5, 0.45, 0.4)).text = "Not cleared"
		var crown_lbl := _label(v, 13, UiArt.medal_color(d).darkened(0.4) if done else Color(0.55, 0.52, 0.5))
		crown_lbl.text = "Crown secured" if done else "Crown unclaimed"
		crown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	var claimed: bool = CampaignManager.is_reward_claimed(_level.id, d)
	var reward: Dictionary = CampaignManager.get_reward(_level.id, d)
	var rewards := _hbox(v)
	_icon(rewards, GameIcon.Kind.COIN, 0, true, 20)
	_label(rewards, 16, TEXT_DARK).text = "+%d" % int(reward["coins"])
	if int(reward["gems"]) > 0:
		_icon(rewards, GameIcon.Kind.GEM, 0, true, 20)
		_label(rewards, 16, TEXT_DARK).text = "+%d" % int(reward["gems"])
	if claimed:
		rewards.modulate.a = 0.45
	var status := _hbox(v)
	if done:
		_icon(status, GameIcon.Kind.CHECK, 0, true, 18)
		_label(status, 14, Color(0.25, 0.55, 0.25)).text = "Completed" + (" - claimed" if claimed else "")
	else:
		_label(status, 14, Color(0.5, 0.45, 0.4)).text = "Not cleared"
	var medal_lbl := _label(v, 13, UiArt.medal_color(d).darkened(0.4) if medal else Color(0.55, 0.52, 0.5))
	medal_lbl.text = "%s medal" % DifficultyPresets.medal_for(d)
	medal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

## Locked difficulty card: grey badge with a lock and a hint naming the
## previous level that has to be won on this same difficulty.
func _fill_locked_card(v: VBoxContainer, d: int) -> void:
	var top := _hbox(v)
	top.add_theme_constant_override("separation", 8)
	var badge := _icon(top, GameIcon.Kind.DIFFICULTY, d, false, 36)
	var lock := GameIcon.new()
	lock.set_anchors_preset(Control.PRESET_FULL_RECT)
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(lock)
	lock.setup(GameIcon.Kind.LOCK, 0, true, false)
	_icon(top, GameIcon.Kind.MEDAL, d, false, 36)
	var title_lbl := _label(v, 19, Color(0.45, 0.44, 0.44))
	title_lbl.text = DifficultyPresets.label_for(d)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var status := _hbox(v)
	_label(status, 14, Color(0.5, 0.45, 0.4)).text = "Locked"
	var prev_title := "the previous level"
	var index: int = CampaignManager.get_level_index(_level.id)
	if index > 0:
		prev_title = CampaignManager.get_level_list()[index - 1].get_title()
	var hint := _label(v, 13, Color(0.55, 0.42, 0.3))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "Win %s on %s to unlock" % [prev_title, DifficultyPresets.label_for(d)]

func _style_cards() -> void:
	for d in _cards.size():
		var selected: bool = d == _difficulty
		var bg: Color = Color(1, 1, 1) if selected else CARD_BG.darkened(0.05)
		var border: Color = UiArt.difficulty_color(d) if selected else Color(0.75, 0.62, 0.44)
		var box := UiArt.panel_style(bg, border, 16, 5 if selected else 3)
		box.shadow_size = 6 if selected else 2
		box.set_content_margin_all(4)
		var hover := box.duplicate() as StyleBoxFlat
		hover.bg_color = bg.lightened(0.3)
		for state in ["normal", "pressed", "focus", "disabled"]:
			_cards[d].add_theme_stylebox_override(state, box)
		_cards[d].add_theme_stylebox_override("hover", hover)
		_cards[d].pivot_offset = _cards[d].size * 0.5
		_cards[d].scale = Vector2(1.04, 1.04) if selected else Vector2.ONE
		_cards[d].modulate = Color(1, 1, 1, 0.72) if _cards[d].disabled else Color.WHITE

func _select(d: int) -> void:
	_difficulty = d
	_style_cards()
	var t := create_tween()
	t.tween_property(_cards[d], "scale", Vector2(1.1, 1.1), 0.08)
	t.tween_property(_cards[d], "scale", Vector2(1.04, 1.04), 0.12)

func _on_play() -> void:
	if _level == null:
		return
	if _crown_mode:
		play_requested.emit(_level.id, _difficulty)
		return
	if CampaignManager.is_difficulty_unlocked(_level.id, _difficulty):
		play_requested.emit(_level.id, _difficulty)

func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		close_panel()

func _on_card_resized() -> void:
	_card.pivot_offset = _card.size * 0.5

func _animate(opening: bool) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	if opening:
		_dim.modulate.a = 0.0
		_card.modulate.a = 0.0
		_card.scale = Vector2(0.8, 0.8)
		_tween.tween_property(_dim, "modulate:a", 1.0, 0.2)
		_tween.tween_property(_card, "modulate:a", 1.0, 0.18)
		_tween.tween_property(_card, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_tween.tween_property(_dim, "modulate:a", 0.0, 0.16)
		_tween.tween_property(_card, "modulate:a", 0.0, 0.16)
		_tween.tween_property(_card, "scale", Vector2(0.85, 0.85), 0.16)
		_tween.chain().tween_callback(_finish_close)

func _finish_close() -> void:
	visible = false
	closed.emit()
