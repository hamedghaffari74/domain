extends Button
## Compact icon button used by the in-level map zoom controls. Icons are drawn
## in code (no image assets / font glyph dependencies): plus, minus and a
## fit-to-map reset frame.

enum Kind { ZOOM_IN, ZOOM_OUT, RESET }

var kind: int = Kind.ZOOM_IN
var accent: Color = Color(0.86, 0.68, 0.38)
var _icon_color: Color = Color(0.96, 0.93, 0.84)

func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(46.0, 44.0)
	_apply_styles()

func setup(p_kind: int, p_accent: Color = Color(0.86, 0.68, 0.38)) -> void:
	kind = p_kind
	accent = p_accent
	_icon_color = Color(0.96, 0.93, 0.84)
	_apply_styles()
	queue_redraw()

func _apply_styles() -> void:
	add_theme_stylebox_override("normal", _make_box(Color(0.085, 0.095, 0.125, 0.93), accent, 0.62, 3))
	add_theme_stylebox_override("hover", _make_box(Color(0.145, 0.155, 0.195, 0.97), accent.lightened(0.22), 0.9, 3))
	add_theme_stylebox_override("pressed", _make_box(Color(0.06, 0.07, 0.095, 0.97), accent, 0.95, 1))
	add_theme_stylebox_override("disabled", _make_box(Color(0.075, 0.082, 0.105, 0.58), accent, 0.24, 2))
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _make_box(bg: Color, border: Color, border_alpha: float, depth: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = Color(border.r, border.g, border.b, border_alpha)
	box.set_border_width_all(1)
	box.border_width_bottom = depth
	box.set_corner_radius_all(12)
	box.content_margin_left = 0
	box.content_margin_right = 0
	box.content_margin_top = 0
	box.content_margin_bottom = 0
	box.shadow_color = Color(0, 0, 0, 0.28)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 2)
	return box

func _draw() -> void:
	var c := size * 0.5
	var col := _icon_color if not disabled else Color(0.68, 0.69, 0.72, 0.5)
	var shadow := Color(0, 0, 0, 0.35 if not disabled else 0.15)
	match kind:
		Kind.ZOOM_IN:
			_stroke(c + Vector2(-8.0, 0.0), c + Vector2(8.0, 0.0), col, shadow)
			_stroke(c + Vector2(0.0, -8.0), c + Vector2(0.0, 8.0), col, shadow)
		Kind.ZOOM_OUT:
			_stroke(c + Vector2(-8.0, 0.0), c + Vector2(8.0, 0.0), col, shadow)
		_:
			# Four corner brackets around a centre dot: fit/reset view.
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var corner: Vector2 = c + Vector2(sx * 8.5, sy * 8.5)
					_stroke(corner, corner - Vector2(sx * 6.0, 0.0), col, shadow, 2.6)
					_stroke(corner, corner - Vector2(0.0, sy * 6.0), col, shadow, 2.6)
			draw_circle(c + Vector2(0.0, 1.0), 2.4, shadow)
			draw_circle(c, 2.2, col)

func _stroke(a: Vector2, b: Vector2, col: Color, shadow: Color, width: float = 3.2) -> void:
	draw_line(a + Vector2(0.0, 1.5), b + Vector2(0.0, 1.5), shadow, width, true)
	draw_line(a, b, col, width, true)
