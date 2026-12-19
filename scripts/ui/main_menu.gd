extends Control
## Main menu - the game's entry point (run/main_scene).
##
## Cinematic title screen with a code-drawn background (menu_background.gd),
## an animated crest, and the Play / Settings / Exit buttons. Settings opens
## as a full-screen overlay (settings_panel.gd); Esc or Back closes it.
## Play fades to the campaign map and Exit fades to black before quitting.
## Music is owned by AudioManager, so this screen just declares its track.

const SettingsPanelScript := preload("res://scripts/ui/settings_panel.gd")
const OfflineRewardPopup := preload("res://scripts/settlement/offline_reward_popup.gd")
const UiArt := preload("res://scripts/ui/ui_art.gd")
const CAMPAIGN_SCENE := "res://scenes/menus/campaign_select.tscn"
const MULTIPLAYER_SCENE := "res://scenes/menus/multiplayer_lobby.tscn"
const GOLD := Color(0.95, 0.78, 0.42)
const CREAM := Color(0.95, 0.92, 0.85)
const HOVER_TEXT := Color(1.0, 0.94, 0.78)

@onready var _column: VBoxContainer = %Column
@onready var _play_button: Button = %PlayButton
@onready var _multiplayer_button: Button = %MultiplayerButton
@onready var _settings_button: Button = %SettingsButton
@onready var _exit_button: Button = %ExitButton
@onready var _settings_panel: SettingsPanelScript = %SettingsPanel
@onready var _fade: ColorRect = %Fade

var _buttons: Array[Button] = []
var _leaving := false
var _fade_tween: Tween

func _ready() -> void:
	_buttons = [_play_button, _multiplayer_button, _settings_button, _exit_button]
	for button in _buttons:
		_style_menu_button(button, button == _play_button)
	_play_button.pressed.connect(_on_play_pressed)
	_multiplayer_button.pressed.connect(_on_multiplayer_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_exit_button.pressed.connect(_on_exit_pressed)
	# The settings overlay plays its own open sound; Play, Two Players and Exit confirm.
	_settings_button.set_meta(&"ui_sound", &"")
	_play_button.set_meta(&"ui_sound", &"confirm")
	_multiplayer_button.set_meta(&"ui_sound", &"confirm")
	_exit_button.set_meta(&"ui_sound", &"back")
	_settings_panel.closed.connect(_on_settings_closed)
	AudioManager.play_music(&"menu")
	_play_button.grab_focus()
	_play_intro()
	_maybe_show_offline_reward.call_deferred()

func is_settings_open() -> bool:
	return _settings_panel.is_open()

# --- Menu buttons ------------------------------------------------------------------

func _style_menu_button(button: Button, primary: bool) -> void:
	var base := Color(0.35, 0.27, 0.13, 0.96) if primary else Color(0.075, 0.095, 0.13, 0.84)
	var border := Color(GOLD.r, GOLD.g, GOLD.b, 0.50) if primary else Color(1, 1, 1, 0.13)
	button.add_theme_stylebox_override("normal", _menu_box(base, border, 1, 0))
	button.add_theme_stylebox_override("hover", _menu_box(base.lightened(0.16), Color(GOLD.r, GOLD.g, GOLD.b, 0.85), 1, 1))
	button.add_theme_stylebox_override("pressed", _menu_box(base.darkened(0.12), GOLD, 1, 3))
	button.add_theme_stylebox_override("disabled", _menu_box(Color(0.16, 0.17, 0.19, 0.8), Color(1, 1, 1, 0.08), 1, 0))
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", CREAM)
	button.add_theme_color_override("font_hover_color", HOVER_TEXT)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_focus_color", CREAM)
	button.add_theme_color_override("font_disabled_color", Color(0.7, 0.7, 0.72))
	button.add_theme_constant_override("outline_size", 4)
	button.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.45))
	UiArt.focus_ring(button, GOLD, 10)
	UiArt.animate_hover(button, 1.015)

func _menu_box(bg: Color, border: Color, depth: int, top_shift: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = 1
	box.border_width_right = 1
	box.border_width_top = 1
	box.border_width_bottom = 1 + depth
	box.set_corner_radius_all(10)
	box.content_margin_left = 26.0
	box.content_margin_right = 26.0
	box.content_margin_top = 13.0 + float(top_shift)
	box.content_margin_bottom = 13.0
	box.shadow_color = Color(0, 0, 0, 0.38)
	box.shadow_size = 7
	box.shadow_offset = Vector2(0, 4)
	return box

# --- Intro and transitions ------------------------------------------------------------

func _play_intro() -> void:
	_fade.color.a = 1.0
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 0.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_column.modulate.a = 0.0
	var column_tween := create_tween()
	column_tween.tween_property(_column, "modulate:a", 1.0, 0.5).set_delay(0.05)
	for i in _buttons.size():
		var button := _buttons[i]
		button.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_property(button, "modulate:a", 1.0, 0.28).set_delay(0.30 + 0.07 * float(i))

func _fade_to(scene_path: String) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 1.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_fade_tween.tween_callback(_change_scene.bind(scene_path))

func _change_scene(scene_path: String) -> void:
	var err := get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_error("MainMenu: could not open %s (error %d)." % [scene_path, err])

func _on_play_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	_fade_to(CAMPAIGN_SCENE)

func _on_multiplayer_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	_fade_to(MULTIPLAYER_SCENE)

func _on_exit_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 1.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_fade_tween.tween_callback(_quit)

func _quit() -> void:
	# Stop audio first and let the mixer release the playbacks, otherwise the
	# Ogg stream that is still playing would be reported as leaked on exit.
	AudioManager.shutdown()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit()

# --- Settings overlay -------------------------------------------------------------------

func _on_settings_pressed() -> void:
	if _leaving:
		return
	# The overlay owns focus while open; the menu buttons stay visible behind it.
	for button in _buttons:
		button.focus_mode = Control.FOCUS_NONE
	_settings_panel.open()

func _on_settings_closed() -> void:
	for button in _buttons:
		button.focus_mode = Control.FOCUS_ALL
	_settings_button.grab_focus()

# --- Offline settlement reward -------------------------------------------------------

## The village earns coins while the game is closed. SettlementManager has
## already computed and saved the pending amount before this scene starts; the
## popup only collects it. Offered once per app run, after the intro fade.
func _maybe_show_offline_reward() -> void:
	if not SettlementManager.has_pending_reward():
		return
	if SettlementManager.was_reward_prompted():
		return
	SettlementManager.mark_reward_prompted()
	await get_tree().create_timer(0.55).timeout
	if not is_inside_tree() or _leaving:
		return
	if not SettlementManager.has_pending_reward():
		return
	for button in _buttons:
		button.focus_mode = Control.FOCUS_NONE
	var popup := OfflineRewardPopup.new()
	add_child(popup)
	popup.closed.connect(_on_reward_popup_closed)

func _on_reward_popup_closed() -> void:
	if not is_inside_tree():
		return
	for button in _buttons:
		button.focus_mode = Control.FOCUS_ALL
	_play_button.grab_focus()
