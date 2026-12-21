extends Control
## Full-screen loading page shown while a level scene loads in the background.
## Reuses the cinematic main-menu backdrop with a centered medallion card,
## level title, difficulty/difficulty line, spinner and progress bar.

const UiArt := preload("res://scripts/ui/ui_art.gd")
const MenuBackground := preload("res://scripts/ui/menu_background.gd")
const LoadingSpinner := preload("res://scripts/ui/loading_spinner.gd")

const CREAM := Color(0.98, 0.94, 0.84)
const GOLD := Color(1.0, 0.82, 0.42)
const MUTED := Color(0.66, 0.68, 0.74)
const CARD_BG := Color(0.065, 0.085, 0.12, 0.94)
const CARD_BORDER := Color(0.82, 0.62, 0.3, 0.88)

var _backdrop: Control
var _spinner: LoadingSpinner
var _kicker: Label
var _level_label: Label
var _sub_label: Label
var _bar: ProgressBar
var _hint: Label
var _fade_tween: Tween
var _showing := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	_build()

func _build() -> void:
	_backdrop = MenuBackground.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	_backdrop.set_process(false)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.025, 0.045, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := PanelContainer.new()
	var style := UiArt.panel_style(CARD_BG, CARD_BORDER, 26, 3)
	style.shadow_size = 18
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_offset = Vector2(0, 8)
	style.content_margin_left = 48
	style.content_margin_right = 48
	style.content_margin_top = 30
	style.content_margin_bottom = 28
	card.add_theme_stylebox_override("panel", style)
	card.custom_minimum_size = Vector2(560, 0)
	center.add_child(card)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)

	_spinner = LoadingSpinner.new()
	_spinner.custom_minimum_size = Vector2(132, 132)
	_spinner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_spinner)

	_kicker = Label.new()
	_kicker.text = Loc.t("ENTERING BATTLE")
	_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kicker.add_theme_font_size_override("font_size", 15)
	_kicker.add_theme_color_override("font_color", GOLD)
	col.add_child(_kicker)

	_level_label = Label.new()
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.add_theme_font_size_override("font_size", 31)
	_level_label.add_theme_color_override("font_color", CREAM)
	col.add_child(_level_label)

	_sub_label = Label.new()
	_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_label.add_theme_font_size_override("font_size", 17)
	_sub_label.add_theme_color_override("font_color", Color(0.84, 0.8, 0.68))
	col.add_child(_sub_label)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 9)
	_bar.min_value = 0.0
	_bar.max_value = 100.0
	_bar.value = 0.0
	_bar.show_percentage = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.16, 0.19, 0.25, 0.95)
	bg.set_corner_radius_all(5)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.96, 0.73, 0.3)
	fill.set_corner_radius_all(5)
	_bar.add_theme_stylebox_override("background", bg)
	_bar.add_theme_stylebox_override("fill", fill)
	col.add_child(_bar)

	_hint = Label.new()
	_hint.text = Loc.t("Preparing the map, towers and armies...")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", MUTED)
	col.add_child(_hint)

func is_showing() -> bool:
	return _showing

func begin_loading(level_title: String, subtitle: String) -> void:
	_level_label.text = Loc.t(level_title)
	_sub_label.text = Loc.t(subtitle)
	_bar.value = 0.0
	_showing = true
	visible = true
	set_process(true)
	_backdrop.set_process(true)
	_spinner.set_active(true)
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	modulate.a = 0.0
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "modulate:a", 1.0, 0.18)

func set_progress(value: float) -> void:
	if _bar != null:
		_bar.value = clampf(value * 100.0, 0.0, 100.0)

func finish_loading() -> void:
	_showing = false
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_spinner.set_active(false)
	_backdrop.set_process(false)
	set_process(false)
	visible = false
	modulate.a = 1.0
