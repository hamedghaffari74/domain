extends Button
## Custom-drawn rewarded-ad HUD button. Replaces the long text label with a
## compact icon that conveys: watch a video -> +10 soldiers to every owned tower.

const DESIGN_SIZE := 96.0

var _base_style: StyleBoxFlat
var _inner_border_style: StyleBoxFlat
var _screen_style: StyleBoxFlat
var _hover_style: StyleBoxFlat
var _disabled_style: StyleBoxFlat
var _hovered := false
var _pressed_down := false

func _ready() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if text.is_empty():
		text = ""
	# Suppress the default Button theme drawing; everything is drawn in _draw().
	for state_name in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state_name, StyleBoxEmpty.new())

	_base_style = StyleBoxFlat.new()
	_base_style.bg_color = Color("#103f73")
	_base_style.border_color = Color("#f7c948")
	_base_style.border_width_left = 3
	_base_style.border_width_top = 3
	_base_style.border_width_right = 3
	_base_style.border_width_bottom = 3
	_base_style.corner_radius_top_left = 20
	_base_style.corner_radius_top_right = 20
	_base_style.corner_radius_bottom_right = 20
	_base_style.corner_radius_bottom_left = 20
	_base_style.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	_base_style.shadow_size = 5
	_base_style.shadow_offset = Vector2(0, 3)

	_inner_border_style = StyleBoxFlat.new()
	_inner_border_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	_inner_border_style.border_color = Color(1.0, 0.88, 0.48, 0.30)
	_inner_border_style.border_width_left = 1
	_inner_border_style.border_width_top = 1
	_inner_border_style.border_width_right = 1
	_inner_border_style.border_width_bottom = 1
	_inner_border_style.corner_radius_top_left = 17
	_inner_border_style.corner_radius_top_right = 17
	_inner_border_style.corner_radius_bottom_right = 17
	_inner_border_style.corner_radius_bottom_left = 17

	_screen_style = StyleBoxFlat.new()
	_screen_style.bg_color = Color("#081c33")
	_screen_style.border_color = Color("#63d2ff")
	_screen_style.border_width_left = 2
	_screen_style.border_width_top = 2
	_screen_style.border_width_right = 2
	_screen_style.border_width_bottom = 2
	_screen_style.corner_radius_top_left = 10
	_screen_style.corner_radius_top_right = 10
	_screen_style.corner_radius_bottom_right = 10
	_screen_style.corner_radius_bottom_left = 10

	_hover_style = StyleBoxFlat.new()
	_hover_style.bg_color = Color(1.0, 1.0, 1.0, 0.10)
	_hover_style.corner_radius_top_left = 20
	_hover_style.corner_radius_top_right = 20
	_hover_style.corner_radius_bottom_right = 20
	_hover_style.corner_radius_bottom_left = 20

	_disabled_style = StyleBoxFlat.new()
	_disabled_style.bg_color = Color(0.0, 0.0, 0.0, 0.48)
	_disabled_style.corner_radius_top_left = 20
	_disabled_style.corner_radius_top_right = 20
	_disabled_style.corner_radius_bottom_right = 20
	_disabled_style.corner_radius_bottom_left = 20

	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	resized.connect(queue_redraw)

func _on_button_down() -> void:
	_pressed_down = true
	queue_redraw()

func _on_button_up() -> void:
	_pressed_down = false
	queue_redraw()

func _on_mouse_entered() -> void:
	_hovered = true
	queue_redraw()

func _on_mouse_exited() -> void:
	_hovered = false
	_pressed_down = false
	queue_redraw()

func _draw() -> void:
	var scale_factor: float = minf(size.x, size.y) / DESIGN_SIZE
	if scale_factor <= 0.0:
		return
	var offset := Vector2.ZERO
	if _pressed_down and not disabled:
		offset = Vector2(1.0, 1.0)
	draw_set_transform(offset, 0.0, Vector2(scale_factor, scale_factor))

	# Button plate.
	draw_style_box(_base_style, Rect2(4, 4, 88, 88))
	draw_style_box(_inner_border_style, Rect2(7.5, 7.5, 81, 81))

	# Video screen + play triangle.
	draw_style_box(_screen_style, Rect2(15, 13, 66, 40))
	draw_line(Vector2(21, 18), Vector2(37, 18), Color(1.0, 1.0, 1.0, 0.30), 2.0, true)
	var play_shadow := PackedVector2Array([Vector2(42.5, 24.5), Vector2(42.5, 44.5), Vector2(60.5, 34.5)])
	draw_colored_polygon(play_shadow, Color(0.0, 0.0, 0.0, 0.35))
	var play_points := PackedVector2Array([Vector2(41, 23), Vector2(41, 43), Vector2(59, 33)])
	draw_colored_polygon(play_points, Color("#ffffff"))

	# Sparkle at top-right of the screen (reward hint).
	var sparkle := PackedVector2Array([
		Vector2(79, 11.5), Vector2(80.6, 16.4), Vector2(85.5, 18),
		Vector2(80.6, 19.6), Vector2(79, 24.5), Vector2(77.4, 19.6),
		Vector2(72.5, 18), Vector2(77.4, 16.4)
	])
	draw_colored_polygon(sparkle, Color(1.0, 0.90, 0.48, 0.95))

	# Castle tower (owned tower) at bottom-left.
	draw_rect(Rect2(15, 84, 31, 4), Color(0.0, 0.0, 0.0, 0.30), true)
	# Body.
	draw_rect(Rect2(18, 67, 24, 19), Color("#c9ced6"), true)
	draw_rect(Rect2(18, 67, 24, 19), Color("#5b6674"), false, 1.4, true)
	# Top band.
	draw_rect(Rect2(16, 61, 28, 7), Color("#dfe3e9"), true)
	draw_rect(Rect2(16, 61, 28, 7), Color("#5b6674"), false, 1.4, true)
	# Merlons.
	for mx in [16.0, 26.5, 37.0]:
		draw_rect(Rect2(mx, 56, 6.5, 6), Color("#dfe3e9"), true)
		draw_rect(Rect2(mx, 56, 6.5, 6), Color("#5b6674"), false, 1.2, true)
	# Blue shield with a tiny gold crown mark.
	var shield := PackedVector2Array([
		Vector2(25.5, 70.5), Vector2(34.5, 70.5), Vector2(34.5, 77.0),
		Vector2(30.0, 81.0), Vector2(25.5, 77.0)
	])
	draw_colored_polygon(shield, Color("#2f7fd6"))
	var shield_outline := PackedVector2Array([
		Vector2(25.5, 70.5), Vector2(34.5, 70.5), Vector2(34.5, 77.0),
		Vector2(30.0, 81.0), Vector2(25.5, 77.0), Vector2(25.5, 70.5)
	])
	draw_polyline(shield_outline, Color("#f7c948"), 1.3, true)
	draw_line(Vector2(28, 74.5), Vector2(30, 72), Color("#ffd965"), 1.4, true)
	draw_line(Vector2(30, 72), Vector2(32, 74.5), Color("#ffd965"), 1.4, true)
	draw_line(Vector2(28, 75), Vector2(32, 75), Color("#ffd965"), 1.3, true)

	# Gold +10 reward badge at bottom-right.
	draw_circle(Vector2(70, 72), 18.5, Color(0.0, 0.0, 0.0, 0.35))
	draw_circle(Vector2(70, 70), 18.0, Color("#f2b632"))
	draw_circle(Vector2(70, 70), 14.5, Color("#ffd965"))
	draw_arc(Vector2(70, 70), 17.8, 0.0, TAU, 40, Color("#8a5a11"), 1.4, true)
	draw_arc(Vector2(70, 70), 13.2, -2.5, -0.7, 16, Color(1.0, 1.0, 1.0, 0.55), 1.2, true)

	var font: Font = ThemeDB.fallback_font
	if font != null:
		var label := "+10"
		var font_size := 15
		var text_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var text_pos := Vector2(70.0 - text_size.x * 0.5, 70.0 + text_size.y * 0.28)
		draw_string(font, text_pos + Vector2(0, 1.4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0, 0.95, 0.75, 0.7))
		draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#4a2c00"))

	# Hover/pressed/disabled overlays.
	if _hovered and not disabled:
		draw_style_box(_hover_style, Rect2(4, 4, 88, 88))
	if disabled:
		draw_style_box(_disabled_style, Rect2(4, 4, 88, 88))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
