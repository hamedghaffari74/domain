extends RefCounted
## Shared vector art and UI styles drawn in code. The project ships no image
## assets, so medals, coins, gems, difficulty badges, locks and checkmarks
## are painted with CanvasItem draw calls. The static helpers take the
## CanvasItem to draw on, so the campaign map, the level panel and the
## victory screen all share one look. Call them only from inside _draw().

## Medal colors by difficulty: Easy Bronze, Normal Silver, Hard Gold.
const MEDAL_COLORS := [Color(0.82, 0.52, 0.27), Color(0.80, 0.83, 0.88), Color(1.0, 0.79, 0.22)]
## Difficulty identity colors: Easy green, Normal amber, Hard red.
const DIFFICULTY_COLORS := [Color(0.38, 0.74, 0.32), Color(0.96, 0.62, 0.18), Color(0.86, 0.22, 0.22)]
const COIN_COLOR := Color(1.0, 0.78, 0.2)
const GEM_COLOR := Color(0.36, 0.84, 0.96)
const LOCKED_COLOR := Color(0.42, 0.44, 0.48)

static func medal_color(tier: int) -> Color:
	return MEDAL_COLORS[clampi(tier, 0, 2)]

static func difficulty_color(level: int) -> Color:
	return DIFFICULTY_COLORS[clampi(level, 0, 2)]

static func star_points(center: Vector2, outer: float, inner: float, points: int = 5, rotation: float = -PI * 0.5) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in points * 2:
		var radius := outer if i % 2 == 0 else inner
		var angle := rotation + PI * float(i) / float(points)
		result.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return result

## Medal with optional ribbon tails. Unearned = translucent grey silhouette.
## time > 0 adds the pulsing glow and sparkle of an earned medal.
static func draw_medal(ci: CanvasItem, c: Vector2, r: float, tier: int, earned: bool, time: float = 0.0, ribbon: bool = true) -> void:
	var base: Color = medal_color(tier) if earned else Color(0.5, 0.52, 0.56, 0.5)
	if ribbon:
		var ribbon_color: Color = difficulty_color(tier).darkened(0.1) if earned else Color(0.45, 0.47, 0.5, 0.4)
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.62, r * 0.2), c + Vector2(-r * 0.05, r * 0.45), c + Vector2(-r * 0.3, r * 1.55), c + Vector2(-r * 0.55, r * 1.3), c + Vector2(-r * 0.85, r * 1.45)]), ribbon_color)
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.62, r * 0.2), c + Vector2(r * 0.85, r * 1.45), c + Vector2(r * 0.55, r * 1.3), c + Vector2(r * 0.3, r * 1.55), c + Vector2(r * 0.05, r * 0.45)]), ribbon_color.darkened(0.12))
	if earned and time > 0.0:
		var pulse := 0.5 + 0.5 * sin(time * 3.0 + float(tier))
		ci.draw_circle(c, r * (1.18 + 0.06 * pulse), Color(base.r, base.g, base.b, 0.16 + 0.14 * pulse))
	ci.draw_circle(c + Vector2(0, r * 0.1), r, Color(0, 0, 0, 0.28 if earned else 0.12))
	ci.draw_circle(c, r, base.darkened(0.38))
	ci.draw_circle(c, r * 0.8, base)
	ci.draw_arc(c, r * 0.66, PI * 1.1, PI * 1.9, 12, base.lightened(0.45), maxf(1.0, r * 0.1), true)
	var star_color: Color = base.lightened(0.3) if earned else Color(0.64, 0.66, 0.7, 0.5)
	ci.draw_colored_polygon(star_points(c + Vector2(0, r * 0.05), r * 0.46, r * 0.2), base.darkened(0.25))
	ci.draw_colored_polygon(star_points(c, r * 0.46, r * 0.2), star_color)
	if earned and time > 0.0:
		var s := (0.5 + 0.5 * sin(time * 2.2 + float(tier) * 1.7)) * r * 0.34
		if s > 1.0:
			ci.draw_colored_polygon(star_points(c + Vector2(r * 0.55, -r * 0.6), s, s * 0.25, 4, 0.0), Color(1, 1, 1, 0.9))

## Small crown icon used for Crown Hunt map marks and counters.
## earned = false draws a muted grey silhouette.
static func draw_crown(ci: CanvasItem, c: Vector2, r: float, color: Color = Color(1.0, 0.78, 0.25), earned: bool = true) -> void:
	var base: Color = color if earned else Color(0.55, 0.56, 0.62, 0.55)
	var outline_col: Color = base.darkened(0.42)
	var half := r * 0.95
	var top := c.y - r * 0.5
	var bottom := c.y + r * 0.32
	var pts := PackedVector2Array([
		Vector2(c.x - half, bottom),
		Vector2(c.x - half * 1.04, top),
		Vector2(c.x - half * 0.42, c.y - r * 0.08),
		Vector2(c.x, top - r * 0.26),
		Vector2(c.x + half * 0.42, c.y - r * 0.08),
		Vector2(c.x + half * 1.04, top),
		Vector2(c.x + half, bottom),
	])
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(p + Vector2(0.0, r * 0.14))
	ci.draw_colored_polygon(shadow, Color(0, 0, 0, 0.25))
	ci.draw_colored_polygon(pts, base)
	var closed := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[4], pts[5], pts[6], pts[0]])
	ci.draw_polyline(closed, outline_col, maxf(1.2, r * 0.14), true)
	ci.draw_rect(Rect2(c.x - half, bottom, half * 2.0, r * 0.3), outline_col)
	var gem_color: Color = base.lightened(0.45) if earned else Color(0.72, 0.74, 0.78, 0.6)
	ci.draw_circle(Vector2(c.x - half * 1.02, top), r * 0.14, gem_color)
	ci.draw_circle(Vector2(c.x, top - r * 0.24), r * 0.16, gem_color)
	ci.draw_circle(Vector2(c.x + half * 1.02, top), r * 0.14, gem_color)
	ci.draw_circle(Vector2(c.x, bottom + r * 0.16), r * 0.1, gem_color)

## Ironwall Siege emblem: bronze/steel shield with a dark portcullis gate.
static func draw_ironwall_shield(ci: CanvasItem, c: Vector2, r: float, color: Color = Color(0.86, 0.66, 0.34), earned: bool = true) -> void:
	var base: Color = color if earned else Color(0.56, 0.57, 0.62, 0.55)
	var shield := PackedVector2Array([
		c + Vector2(-r * 0.86, -r * 0.92),
		c + Vector2(r * 0.86, -r * 0.92),
		c + Vector2(r * 0.86, -r * 0.05),
		c + Vector2(0.0, r * 0.98),
		c + Vector2(-r * 0.86, -r * 0.05),
	])
	var shadow := PackedVector2Array()
	var inner := PackedVector2Array()
	for p in shield:
		shadow.append(p + Vector2(0.0, r * 0.13))
		inner.append(c + (p - c) * 0.82)
	ci.draw_colored_polygon(shadow, Color(0, 0, 0, 0.28))
	ci.draw_colored_polygon(shield, base.darkened(0.42))
	ci.draw_colored_polygon(inner, base)
	# Crenellated crown edge along the top.
	var top_y := c.y - r * 0.92
	for i in 3:
		var bx: float = c.x + (float(i) - 1.0) * r * 0.42 - r * 0.14
		ci.draw_rect(Rect2(bx, top_y - r * 0.18, r * 0.28, r * 0.24), base.darkened(0.32))
	# Portcullis / gate: dark iron arch with bronze bars.
	var iron := Color(0.18, 0.2, 0.23, 0.95) if earned else Color(0.32, 0.33, 0.37, 0.8)
	var gate_w := r * 0.72
	var gate_h := r * 0.86
	var gate_x := c.x - gate_w * 0.5
	var gate_y := c.y - r * 0.32
	ci.draw_rect(Rect2(gate_x, gate_y, gate_w, gate_h), iron)
	ci.draw_circle(Vector2(c.x, gate_y), gate_w * 0.5, iron)
	var bar_col: Color = base.lightened(0.25) if earned else Color(0.66, 0.68, 0.72, 0.55)
	for i in 3:
		var lx: float = gate_x + gate_w * (0.2 + 0.3 * float(i))
		ci.draw_line(Vector2(lx, gate_y - gate_w * 0.3), Vector2(lx, gate_y + gate_h), bar_col, maxf(1.1, r * 0.09), true)
	for j in 2:
		var ly: float = gate_y + gate_h * (0.36 + 0.34 * float(j))
		ci.draw_line(Vector2(gate_x, ly), Vector2(gate_x + gate_w, ly), bar_col, maxf(1.1, r * 0.09), true)
	ci.draw_polyline(PackedVector2Array([shield[0], shield[1], shield[2], shield[3], shield[4], shield[0]]), base.darkened(0.5), maxf(1.3, r * 0.14), true)

static func draw_coin(ci: CanvasItem, c: Vector2, r: float) -> void:
	ci.draw_circle(c + Vector2(0, r * 0.12), r, Color(0, 0, 0, 0.25))
	ci.draw_circle(c, r, COIN_COLOR.darkened(0.32))
	ci.draw_circle(c, r * 0.8, COIN_COLOR)
	ci.draw_arc(c, r * 0.52, 0.0, TAU, 20, COIN_COLOR.darkened(0.18), maxf(1.0, r * 0.12), true)
	ci.draw_arc(c, r * 0.66, PI * 1.15, PI * 1.75, 10, Color(1, 1, 0.85, 0.9), maxf(1.0, r * 0.1), true)

static func draw_gem(ci: CanvasItem, c: Vector2, r: float) -> void:
	var outline := PackedVector2Array([c + Vector2(-r * 0.9, -r * 0.25), c + Vector2(-r * 0.45, -r * 0.8), c + Vector2(r * 0.45, -r * 0.8), c + Vector2(r * 0.9, -r * 0.25), c + Vector2(0, r * 0.95)])
	var shadow := PackedVector2Array()
	for p in outline:
		shadow.append(p + Vector2(0, r * 0.12))
	ci.draw_colored_polygon(shadow, Color(0, 0, 0, 0.25))
	ci.draw_colored_polygon(outline, GEM_COLOR.darkened(0.2))
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.9, -r * 0.25), c + Vector2(-r * 0.45, -r * 0.8), c + Vector2(r * 0.45, -r * 0.8), c + Vector2(r * 0.9, -r * 0.25)]), GEM_COLOR.lightened(0.25))
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.35, -r * 0.25), c + Vector2(r * 0.35, -r * 0.25), c + Vector2(0, r * 0.95)]), GEM_COLOR)

## Shield with 1-3 chevrons (Easy / Normal / Hard).
static func draw_difficulty_badge(ci: CanvasItem, c: Vector2, r: float, level: int, active: bool = true) -> void:
	var color: Color = difficulty_color(level) if active else LOCKED_COLOR
	var shield := PackedVector2Array([c + Vector2(-r * 0.85, -r * 0.9), c + Vector2(r * 0.85, -r * 0.9), c + Vector2(r * 0.85, -r * 0.1), c + Vector2(0, r * 0.95), c + Vector2(-r * 0.85, -r * 0.1)])
	var shadow := PackedVector2Array()
	var inner := PackedVector2Array()
	for p in shield:
		shadow.append(p + Vector2(0, r * 0.1))
		inner.append(c + (p - c) * 0.8)
	ci.draw_colored_polygon(shadow, Color(0, 0, 0, 0.28))
	ci.draw_colored_polygon(shield, color.darkened(0.35))
	ci.draw_colored_polygon(inner, color)
	var count := clampi(level, 0, 2) + 1
	for i in count:
		var y := c.y + (float(i) - float(count - 1) * 0.5) * r * 0.32 - r * 0.05
		ci.draw_polyline(PackedVector2Array([Vector2(c.x - r * 0.4, y + r * 0.12), Vector2(c.x, y - r * 0.13), Vector2(c.x + r * 0.4, y + r * 0.12)]), Color(1, 1, 1, 0.95), maxf(1.5, r * 0.15), true)

static func draw_lock(ci: CanvasItem, c: Vector2, r: float, color: Color = Color(0.93, 0.93, 0.96)) -> void:
	ci.draw_arc(c + Vector2(0, -r * 0.15), r * 0.42, PI, TAU, 12, color, maxf(2.0, r * 0.18), true)
	ci.draw_rect(Rect2(c + Vector2(-r * 0.62, -r * 0.15), Vector2(r * 1.24, r * 0.95)), color)
	ci.draw_circle(c + Vector2(0, r * 0.25), r * 0.14, Color(0.22, 0.22, 0.26))

static func draw_check(ci: CanvasItem, c: Vector2, r: float, color: Color = Color(0.32, 0.78, 0.36)) -> void:
	ci.draw_circle(c, r, color.darkened(0.35))
	ci.draw_circle(c, r * 0.82, color)
	ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.42, 0), c + Vector2(-r * 0.1, r * 0.32), c + Vector2(r * 0.45, -r * 0.3)]), Color.WHITE, maxf(1.5, r * 0.22), true)

## Text centered on a point, with an optional dark outline.
static func draw_text_centered(ci: CanvasItem, font: Font, center: Vector2, text: String, font_size: int, color: Color, outline: int = 0, outline_color: Color = Color(0, 0, 0, 0.6)) -> void:
	var width := 640.0
	var shown: String = Loc.t(text)
	var pos := Vector2(center.x - width * 0.5, center.y + float(font_size) * 0.36)
	if outline > 0:
		ci.draw_string_outline(font, pos, shown, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, outline, outline_color)
	ci.draw_string(font, pos, shown, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)

# --- Styles ----------------------------------------------------------------

static func panel_style(bg: Color, border: Color, radius: int = 18, border_width: int = 3) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 12
	box.shadow_offset = Vector2(0, 6)
	box.set_content_margin_all(22)
	return box

## Chunky game button: colored face with a darker bottom edge that sinks
## when pressed.
static func style_button(button: Button, color: Color, font_size: int = 18) -> void:
	button.add_theme_stylebox_override("normal", _button_box(color, 5, 0))
	button.add_theme_stylebox_override("hover", _button_box(color.lightened(0.14), 5, 0))
	button.add_theme_stylebox_override("pressed", _button_box(color.darkened(0.08), 1, 4))
	button.add_theme_stylebox_override("disabled", _button_box(Color(0.42, 0.43, 0.46), 5, 0))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", font_size)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.85, 0.85, 0.88))
	button.add_theme_constant_override("outline_size", 4)
	button.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))

static func _button_box(color: Color, depth: int, top_shift: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = color.darkened(0.42)
	box.border_width_bottom = depth
	box.set_corner_radius_all(12)
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 10 + top_shift
	box.content_margin_bottom = 10
	box.shadow_color = Color(0, 0, 0, 0.25)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 2)
	return box

## Adds a visible keyboard focus ring on top of style_button()'s invisible
## focus style (style_button clears it to keep the chunky game buttons clean).
static func focus_ring(button: Button, color: Color, radius: int = 12) -> void:
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(0, 0, 0, 0)
	ring.border_color = color
	ring.set_border_width_all(2)
	ring.set_corner_radius_all(radius)
	ring.expand_margin_left = 3.0
	ring.expand_margin_top = 3.0
	ring.expand_margin_right = 3.0
	ring.expand_margin_bottom = 3.0
	button.add_theme_stylebox_override("focus", ring)

## Subtle scale-up on hover, shared by the menu and settings buttons so both
## screens feel the same. The tween lives in the button's metadata; safe to
## call once per button.
static func animate_hover(button: BaseButton, amount: float = 1.02) -> void:
	if button.has_meta(&"_hover_scale"):
		return
	button.set_meta(&"_hover_scale", amount)
	button.mouse_entered.connect(_hover_in.bind(button))
	button.mouse_exited.connect(_hover_out.bind(button))
	button.resized.connect(_hover_bounds.bind(button))
	_hover_bounds(button)

static func _hover_bounds(button: BaseButton) -> void:
	if is_instance_valid(button):
		button.pivot_offset = button.size * 0.5

static func _stop_hover_tween(button: BaseButton) -> void:
	var old: Tween = null
	if button.has_meta(&"_hover_tween"):
		var stored: Variant = button.get_meta(&"_hover_tween")
		if stored is Tween:
			old = stored as Tween
	if old != null and old.is_valid():
		old.kill()

## Lets touch drags that start on cards/buttons inside a ScrollContainer bubble
## up to the ScrollContainer instead of being swallowed by mouse_filter=STOP.
## Labels and other IGNORE controls stay transparent to input.
static func allow_touch_scroll(node: Node) -> void:
	if node == null or node is ScrollContainer:
		return
	if node is Control:
		var control := node as Control
		if control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			control.mouse_filter = Control.MOUSE_FILTER_PASS
	for child in node.get_children():
		allow_touch_scroll(child)

static func _hover_in(button: BaseButton) -> void:
	if not is_instance_valid(button) or button.disabled:
		return
	_stop_hover_tween(button)
	var target: float = float(button.get_meta(&"_hover_scale", 1.02))
	var tween := button.create_tween()
	tween.tween_property(button, ^"scale", Vector2.ONE * target, 0.09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	button.set_meta(&"_hover_tween", tween)

static func _hover_out(button: BaseButton) -> void:
	if not is_instance_valid(button):
		return
	_stop_hover_tween(button)
	var tween := button.create_tween()
	tween.tween_property(button, ^"scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	button.set_meta(&"_hover_tween", tween)
