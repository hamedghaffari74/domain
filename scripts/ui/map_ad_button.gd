extends Button
## Floating campaign/crown map button for the rewarded coin video. Drawn in
## code like the HUD ad button: a video screen with a play icon, a caption
## ("Watch Video" / "Loading ad..." / "Ad playing...") and a coin badge with the
## current progress-scaled reward amount.

const UiArt := preload("res://scripts/ui/ui_art.gd")
const DESIGN_SIZE := Vector2(288.0, 60.0)

var _caption := "Watch Video"
var _reward_coins := 0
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
	custom_minimum_size = DESIGN_SIZE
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
	_base_style.corner_radius_top_left = 19
	_base_style.corner_radius_top_right = 19
	_base_style.corner_radius_bottom_right = 19
	_base_style.corner_radius_bottom_left = 19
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
	_inner_border_style.corner_radius_top_left = 16
	_inner_border_style.corner_radius_top_right = 16
	_inner_border_style.corner_radius_bottom_right = 16
	_inner_border_style.corner_radius_bottom_left = 16

	_screen_style = StyleBoxFlat.new()
	_screen_style.bg_color = Color("#081c33")
	_screen_style.border_color = Color("#63d2ff")
	_screen_style.border_width_left = 2
	_screen_style.border_width_top = 2
	_screen_style.border_width_right = 2
	_screen_style.border_width_bottom = 2
	_screen_style.corner_radius_top_left = 8
	_screen_style.corner_radius_top_right = 8
	_screen_style.corner_radius_bottom_right = 8
	_screen_style.corner_radius_bottom_left = 8

	_hover_style = StyleBoxFlat.new()
	_hover_style.bg_color = Color(1.0, 1.0, 1.0, 0.10)
	_hover_style.corner_radius_top_left = 19
	_hover_style.corner_radius_top_right = 19
	_hover_style.corner_radius_bottom_right = 19
	_hover_style.corner_radius_bottom_left = 19

	_disabled_style = StyleBoxFlat.new()
	_disabled_style.bg_color = Color(0.0, 0.0, 0.0, 0.42)
	_disabled_style.corner_radius_top_left = 19
	_disabled_style.corner_radius_top_right = 19
	_disabled_style.corner_radius_bottom_right = 19
	_disabled_style.corner_radius_bottom_left = 19

	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	resized.connect(queue_redraw)
	Loc.language_changed.connect(_on_language_changed)

func _on_language_changed(_code: String) -> void:
	queue_redraw()

func set_ad_state(caption_text: String, reward_coins: int, is_disabled: bool) -> void:
	_caption = caption_text
	_reward_coins = maxi(0, reward_coins)
	if disabled != is_disabled:
		disabled = is_disabled
	mouse_default_cursor_shape = Control.CURSOR_ARROW if is_disabled else Control.CURSOR_POINTING_HAND
	queue_redraw()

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
	var w: float = size.x
	var h: float = size.y
	if w <= 8.0 or h <= 8.0:
		return
	var offset := Vector2.ZERO
	if _pressed_down and not disabled:
		offset = Vector2(1.0, 1.0)
	draw_set_transform(offset, 0.0, Vector2.ONE)

	var plate := Rect2(4.0, 3.0, w - 8.0, h - 8.0)
	draw_style_box(_base_style, plate)
	draw_style_box(_inner_border_style, plate.grow(-3.0))

	# Video screen on the left with a play triangle and a small sparkle.
	var screen_rect := Rect2(15.0, (h - 38.0) * 0.5, 48.0, 38.0)
	draw_style_box(_screen_style, screen_rect)
	draw_line(screen_rect.position + Vector2(6, 5), screen_rect.position + Vector2(19, 5), Color(1.0, 1.0, 1.0, 0.30), 2.0, true)
	var center := screen_rect.position + Vector2(24.0, 19.0)
	var play_shadow := PackedVector2Array([center + Vector2(-4.5, -8.5), center + Vector2(-4.5, 10.5), center + Vector2(10.5, 1.5)])
	draw_colored_polygon(play_shadow, Color(0.0, 0.0, 0.0, 0.35))
	var play_points := PackedVector2Array([center + Vector2(-6.0, -10.0), center + Vector2(-6.0, 9.0), center + Vector2(9.0, 0.0)])
	draw_colored_polygon(play_points, Color.WHITE)

	var font: Font = ThemeDB.fallback_font
	if font == null:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	var amount_text := "+%d" % _reward_coins
	var amount_font_size := 17
	var amount_size := font.get_string_size(amount_text, HORIZONTAL_ALIGNMENT_LEFT, -1, amount_font_size)
	var text_right: float = w - 14.0
	var amount_x: float = text_right - amount_size.x
	var coin_radius := 15.0
	var coin_cx: float = amount_x - 9.0 - coin_radius
	var coin_center := Vector2(coin_cx, h * 0.5)
	UiArt.draw_coin(self, coin_center, coin_radius)

	var caption_text: String = Loc.t(_caption)
	var caption_x := 74.0
	var caption_width: float = maxf(24.0, coin_cx - coin_radius - 8.0 - caption_x)
	var caption_font_size := 17
	var caption_y: float = h * 0.5 + 6.0
	var caption_color := Color.WHITE if not disabled else Color(0.78, 0.82, 0.88)
	draw_string(font, Vector2(caption_x + 1.0, caption_y + 1.0), caption_text, HORIZONTAL_ALIGNMENT_LEFT, caption_width, caption_font_size, Color(0.0, 0.0, 0.0, 0.45))
	draw_string(font, Vector2(caption_x, caption_y), caption_text, HORIZONTAL_ALIGNMENT_LEFT, caption_width, caption_font_size, caption_color)

	var amount_y: float = h * 0.5 + 6.0
	draw_string(font, Vector2(amount_x + 1.0, amount_y + 1.0), amount_text, HORIZONTAL_ALIGNMENT_LEFT, -1, amount_font_size, Color(0.0, 0.0, 0.0, 0.5))
	draw_string(font, Vector2(amount_x, amount_y), amount_text, HORIZONTAL_ALIGNMENT_LEFT, -1, amount_font_size, Color("#ffe38a"))

	if _hovered and not disabled:
		draw_style_box(_hover_style, plate)
	if disabled:
		draw_style_box(_disabled_style, plate)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
