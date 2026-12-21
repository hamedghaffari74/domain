extends Control
## Small animated in-world info tooltip (title + short data lines) that points
## at a tapped tower or Royal Building. Purely a transient overlay: never
## pauses the level or opens a modal card.

const BG := Color(0.075, 0.085, 0.115, 0.97)
const TEXT := Color(0.96, 0.93, 0.84)
const MUTED := Color(0.74, 0.76, 0.8)

var _anchor := Vector2.ZERO
var _title := ""
var _lines: Array = []
var _accent := Color(1.0, 0.8, 0.35)
var _alpha := 0.0
var _lift := 8.0
var _tween: Tween
var _card_rect := Rect2()
var _font: Font = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_font = ThemeDB.fallback_font
	z_index = 25
	Loc.language_changed.connect(_on_language_changed)

func _on_language_changed(_code: String) -> void:
	queue_redraw()

func show_info(anchor: Vector2, title: String, lines: Array, accent: Color) -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	_anchor = anchor
	_title = title
	_lines = lines.duplicate()
	_accent = accent
	visible = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_alpha = 0.0
	_lift = 8.0
	queue_redraw()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_method(_set_alpha, 0.0, 1.0, 0.14)
	_tween.tween_method(_set_lift, 8.0, 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.set_parallel(false)
	_tween.tween_interval(5.2)
	_tween.tween_method(_set_alpha, 1.0, 0.0, 0.38)
	_tween.tween_callback(func() -> void:
		visible = false)

func hide_info() -> void:
	if not visible:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	visible = false
	_alpha = 0.0
	queue_redraw()

func _set_alpha(v: float) -> void:
	_alpha = v
	queue_redraw()

func _set_lift(v: float) -> void:
	_lift = v
	queue_redraw()

func _draw() -> void:
	if _font == null or _title.is_empty():
		return
	var title_size := 15
	var line_size := 12
	var title_text: String = Loc.t(_title)
	var shown_lines: Array = []
	for line in _lines:
		shown_lines.append(Loc.t(str(line)))
	var title_w: float = _font.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	var max_w := title_w
	for line in shown_lines:
		var w: float = _font.get_string_size(str(line), HORIZONTAL_ALIGNMENT_LEFT, -1, line_size).x
		max_w = maxf(max_w, w)
	var pad_x := 12.0
	var card_w: float = clampf(max_w + pad_x * 2.0, 150.0, 336.0)
	var line_count: int = _lines.size()
	var card_h: float = 12.0 + 20.0 + float(line_count) * 17.0 + 10.0
	if line_count > 0:
		card_h += 4.0
	var view := size
	if view.x <= 1.0 or view.y <= 1.0:
		view = get_viewport_rect().size
	var bottom: float = _anchor.y - 10.0 + _lift
	var left: float = clampf(_anchor.x - card_w * 0.5, 6.0, maxf(6.0, view.x - card_w - 6.0))
	var top: float = bottom - card_h
	if top < 6.0:
		top = 6.0
		bottom = top + card_h
	_card_rect = Rect2(left, top, card_w, card_h)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(BG.r, BG.g, BG.b, BG.a * _alpha)
	style.border_color = Color(_accent.r, _accent.g, _accent.b, 0.95 * _alpha)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.shadow_color = Color(0, 0, 0, 0.4 * _alpha)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 4)
	draw_style_box(style, _card_rect)
	# Little pointer toward the tapped object (skipped if clamped far away).
	var gap: float = _anchor.y - _card_rect.end.y
	var px: float = clampf(_anchor.x, _card_rect.position.x + 16.0, _card_rect.end.x - 16.0)
	if gap >= 0.0 and gap <= 34.0:
		var tip := Vector2(_anchor.x, _card_rect.end.y + gap)
		var mid_y: float = minf(tip.y, _card_rect.end.y + 6.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(px - 7.0, _card_rect.end.y - 1.0),
			Vector2(px + 7.0, _card_rect.end.y - 1.0),
			Vector2(px, mid_y),
		]), Color(_accent.r, _accent.g, _accent.b, _alpha))
	else:
		draw_colored_polygon(PackedVector2Array([
			Vector2(px - 6.0, _card_rect.end.y - 1.0),
			Vector2(px + 6.0, _card_rect.end.y - 1.0),
			Vector2(px, _card_rect.end.y + 6.0),
		]), Color(_accent.r, _accent.g, _accent.b, _alpha))
	# Title.
	var title_col := Color(minf(1.0, _accent.r * 1.15 + 0.15), minf(1.0, _accent.g * 1.15 + 0.12), minf(1.0, _accent.b * 1.15 + 0.08), _alpha)
	draw_string(_font, Vector2(_card_rect.position.x + pad_x, _card_rect.position.y + 23.0), title_text, HORIZONTAL_ALIGNMENT_LEFT, card_w - pad_x * 2.0, title_size, title_col)
	var y: float = _card_rect.position.y + 36.0
	if line_count > 0:
		draw_line(Vector2(_card_rect.position.x + pad_x, y), Vector2(_card_rect.end.x - pad_x, y), Color(_accent.r, _accent.g, _accent.b, 0.3 * _alpha), 1.2, true)
		y += 4.0
	for line in shown_lines:
		var text := str(line)
		draw_string(_font, Vector2(_card_rect.position.x + pad_x, y + 13.0), text, HORIZONTAL_ALIGNMENT_LEFT, card_w - pad_x * 2.0, line_size, Color(TEXT.r, TEXT.g, TEXT.b, _alpha))
		y += 17.0
