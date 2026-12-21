extends Control
## "Welcome back" popup for settled offline income.
##
## Shown only when SettlementManager reports a pending reward > 0. Collect
## asks the manager for the reward; the manager clears the pending amount and
## credits the coins in one atomic save, so pressing the button twice can
## never pay twice. A "Later" button leaves the reward pending for the next
## launch without losing it.

signal closed
signal collected(amount: int)

const Config := preload("res://scripts/settlement/settlement_config.gd")
const UiArt := preload("res://scripts/ui/ui_art.gd")
const GameIcon := preload("res://scripts/ui/game_icon.gd")

const CARD_BG := Color(1.0, 0.95, 0.84)
const CARD_BORDER := Color(0.45, 0.3, 0.16)
const TEXT_DARK := Color(0.3, 0.2, 0.1)
const TEXT_MUTED := Color(0.52, 0.4, 0.27)
const GOLD := Color(0.92, 0.62, 0.16)
const GREEN := Color(0.32, 0.62, 0.28)

var _amount := 0
var _seconds := 0
var _card: PanelContainer
var _collect: Button
var _coin_icon: Control
var _amount_label: Label
var _tween: Tween
var _collected := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_amount = SettlementManager.get_pending_reward()
	_seconds = SettlementManager.get_pending_seconds()
	if _amount <= 0:
		queue_free()
		return
	_build()
	_animate_open()

func get_amount() -> int:
	return _amount

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.08, 0.04, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_card = PanelContainer.new()
	var box := UiArt.panel_style(CARD_BG, CARD_BORDER, 24, 4)
	box.set_content_margin_all(26)
	_card.add_theme_stylebox_override("panel", box)
	_card.custom_minimum_size = Vector2(clampf(get_viewport_rect().size.x - 48.0, 300.0, 470.0), 0)
	_card.resized.connect(_on_card_resized)
	center.add_child(_card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_card.add_child(column)
	var kicker := _label(column, 14, Color(0.6, 0.4, 0.2))
	kicker.text = Loc.t("RIVERBEND")
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title := _label(column, 31, TEXT_DARK)
	title.text = Loc.t("Welcome back!")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var away := _label(column, 16, TEXT_MUTED)
	away.text = Loc.t("Your village was working for %s." % Config.format_duration(_seconds))
	away.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var coin := GameIcon.new()
	coin.custom_minimum_size = Vector2(58, 58)
	row.add_child(coin)
	coin.setup(GameIcon.Kind.COIN, 0, true, true)
	_coin_icon = coin
	_amount_label = _label(row, 42, Color(0.68, 0.42, 0.08))
	_amount_label.text = str(_amount)
	_amount_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var caption := _label(column, 15, TEXT_MUTED)
	caption.text = Loc.t("coins earned while you were away")
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var detail := _label(column, 13, Color(0.58, 0.48, 0.36))
	detail.text = Loc.t("Offline income is capped at %d hours." % int(Config.OFFLINE_CAP_SECONDS / 3600))
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_collect = Button.new()
	_collect.text = Loc.t("Collect %d coins" % _amount)
	_collect.focus_mode = Control.FOCUS_NONE
	_collect.custom_minimum_size = Vector2(260, 56)
	_collect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(_collect, GOLD, 20)
	_collect.set_meta(&"ui_sound", &"")
	_collect.pressed.connect(_on_collect_pressed)
	column.add_child(_collect)
	var later := Button.new()
	later.text = Loc.t("Later")
	later.focus_mode = Control.FOCUS_NONE
	later.custom_minimum_size = Vector2(120, 36)
	later.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UiArt.style_button(later, Color(0.55, 0.45, 0.34), 14)
	later.pressed.connect(_on_later_pressed)
	column.add_child(later)

func _label(parent: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _on_collect_pressed() -> void:
	if _collected:
		return
	_collected = true
	_collect.disabled = true
	var credited := SettlementManager.collect_pending_reward()
	if credited <= 0:
		_finish_close()
		return
	AudioManager.play_ui(&"confirm")
	_coin_effect(credited)
	collected.emit(credited)
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(0.55)
	_tween.tween_property(_card, "modulate:a", 0.0, 0.22)
	_tween.tween_callback(_finish_close)

func _coin_effect(amount: int) -> void:
	if _coin_icon != null:
		_coin_icon.pivot_offset = _coin_icon.size * 0.5
		var pulse := create_tween()
		pulse.tween_property(_coin_icon, "scale", Vector2(1.45, 1.45), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pulse.tween_property(_coin_icon, "scale", Vector2.ONE, 0.24)
	var rect := _card.get_global_rect()
	var floater := Label.new()
	floater.text = "+%d" % amount
	floater.add_theme_font_size_override("font_size", 30)
	floater.add_theme_color_override("font_color", GOLD)
	floater.add_theme_constant_override("outline_size", 6)
	floater.add_theme_color_override("font_outline_color", Color(0.3, 0.18, 0.08, 0.9))
	floater.position = rect.get_center() - Vector2(30, 60)
	floater.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(floater)
	var rise := create_tween().set_parallel(true)
	rise.tween_property(floater, "position:y", floater.position.y - 80.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rise.tween_property(floater, "modulate:a", 0.0, 0.7)
	rise.chain().tween_callback(floater.queue_free)

func _on_later_pressed() -> void:
	AudioManager.play_ui(&"close")
	_finish_close()

func _on_card_resized() -> void:
	_card.pivot_offset = _card.size * 0.5

func _animate_open() -> void:
	_card.modulate.a = 0.0
	_card.scale = Vector2(0.86, 0.86)
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_card, "modulate:a", 1.0, 0.22)
	_tween.tween_property(_card, "scale", Vector2.ONE, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _finish_close() -> void:
	closed.emit()
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	# Esc is a safe "later": the reward stays pending for the next launch.
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not _collected:
			_on_later_pressed()
