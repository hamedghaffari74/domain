extends Node
## Persistent player settings, registered as the "GameSettings" autoload.
## Stored in user://settings.cfg (ConfigFile) and applied at startup, so
## audio levels, window mode, resolution, VSync and gameplay options survive
## restarts. Nothing here touches campaign progress (that is ProgressStore).
##
##   * Audio values apply to the AudioServer buses immediately.
##   * Display values are applied by apply_display_settings() (the settings
##     screen batches them behind its Apply button).
##   * Gameplay: show_tooltips hides/restores every Control tooltip in the
##     game; map_scroll_sensitivity scales mouse-wheel scrolling on the
##     campaign map.
## Every change emits setting_changed so open screens can refresh.

signal setting_changed(section: String, key: String, value: Variant)
signal settings_reset(section: String)

const AudioManagerScript := preload("res://scripts/audio/audio_manager.gd")

const SAVE_PATH := "user://settings.cfg"
const AUDIO_BUSES := {"master": &"Master", "music": &"Music", "sfx": &"SFX", "ui": &"UI"}
const DEFAULT_RESOLUTION := Vector2i(1152, 648)
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1152, 648), Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]
const SENSITIVITY_MIN := 0.25
const SENSITIVITY_MAX := 2.0

const DEFAULTS := {
	"audio": {"master": 0.8, "music": 0.6, "sfx": 0.8, "ui": 0.7, "mute_all": false},
	"display": {"fullscreen": false, "resolution": Vector2i(1152, 648), "vsync": true},
	"gameplay": {"show_tooltips": true, "map_scroll_sensitivity": 1.0},
}

## Tests may point this somewhere else before calling load_settings().
var save_path := SAVE_PATH
var _values: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioManagerScript.ensure_buses()
	load_settings()
	apply_audio_settings()
	apply_display_settings()
	get_tree().node_added.connect(_on_node_added)

# --- Access ------------------------------------------------------------------

func get_value(section: String, key: String) -> Variant:
	var sec: Dictionary = _values.get(section, {})
	if sec.has(key):
		return sec[key]
	return _default(section, key)

## Stores a value (sanitized), applies it where it applies immediately,
## emits setting_changed and saves unless `persist` is false.
func set_value(section: String, key: String, value: Variant, persist: bool = true) -> void:
	if not DEFAULTS.has(section) or not (DEFAULTS[section] as Dictionary).has(key):
		push_warning("GameSettings: unknown setting %s/%s." % [section, key])
		return
	var clean: Variant = _sanitize(section, key, value)
	if not _values.has(section):
		_values[section] = {}
	var sec: Dictionary = _values[section]
	if sec.has(key) and sec[key] == clean:
		return
	sec[key] = clean
	match section:
		"audio":
			apply_audio_settings()
		"gameplay":
			if key == "show_tooltips":
				_apply_tooltips()
	setting_changed.emit(section, key, clean)
	if persist:
		save_settings()

func get_volume(bus_key: String) -> float:
	return float(get_value("audio", bus_key))

func set_volume(bus_key: String, linear: float) -> void:
	set_value("audio", bus_key, linear)

func is_muted() -> bool:
	return bool(get_value("audio", "mute_all"))

func set_muted(muted: bool) -> void:
	set_value("audio", "mute_all", muted)

func show_tooltips() -> bool:
	return bool(get_value("gameplay", "show_tooltips"))

func get_map_scroll_sensitivity() -> float:
	return float(get_value("gameplay", "map_scroll_sensitivity"))

## Restores defaults for one section ("audio", "display", "gameplay") or for
## everything when `section` is empty, applies them and saves.
func reset_to_defaults(section: String = "") -> void:
	var sections: Array = DEFAULTS.keys() if section == "" else [section]
	for s in sections:
		if not DEFAULTS.has(s):
			continue
		_values[s] = (DEFAULTS[s] as Dictionary).duplicate(true)
	if section == "" or section == "audio":
		apply_audio_settings()
	if section == "" or section == "display":
		apply_display_settings()
	if section == "" or section == "gameplay":
		_apply_tooltips()
	save_settings()
	settings_reset.emit(section)

# --- Persistence ---------------------------------------------------------------

func load_settings() -> void:
	_values = {}
	for s in DEFAULTS.keys():
		_values[s] = (DEFAULTS[s] as Dictionary).duplicate(true)
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(save_path):
		return
	var err := cfg.load(save_path)
	if err != OK:
		push_warning("GameSettings: could not read %s (error %d); using defaults." % [save_path, err])
		return
	for s in DEFAULTS.keys():
		var sec: Dictionary = _values[s]
		for key in (DEFAULTS[s] as Dictionary).keys():
			if cfg.has_section_key(s, key):
				sec[key] = _sanitize(s, key, cfg.get_value(s, key))

func save_settings() -> bool:
	var cfg := ConfigFile.new()
	for s in _values.keys():
		var sec: Dictionary = _values[s]
		for key in sec.keys():
			cfg.set_value(s, key, sec[key])
	var err := cfg.save(save_path)
	if err != OK:
		push_warning("GameSettings: could not save %s (error %d)." % [save_path, err])
		return false
	return true

# --- Audio ---------------------------------------------------------------------

func apply_audio_settings() -> void:
	var mute_all := is_muted()
	for key in AUDIO_BUSES.keys():
		var idx := AudioServer.get_bus_index(AUDIO_BUSES[key])
		if idx < 0:
			continue
		var linear: float = float(get_value("audio", key))
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
		AudioServer.set_bus_mute(idx, linear <= 0.001 or (key == "master" and mute_all))

# --- Display -------------------------------------------------------------------

## False on headless/mobile/web builds where the window cannot be resized.
func is_display_configurable() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return not (OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web"))

## Window sizes that fit the current screen (always includes the saved one).
func get_available_resolutions() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var limit := Vector2i(100000, 100000)
	if is_display_configurable():
		limit = DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	for r in RESOLUTIONS:
		if r.x <= limit.x and r.y <= limit.y:
			result.append(r)
	if result.is_empty():
		result.append(DEFAULT_RESOLUTION)
	var saved: Vector2i = get_value("display", "resolution")
	if not result.has(saved):
		result.append(saved)
		result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x * a.y < b.x * b.y)
	return result

## Stores the three display options together, applies them and saves.
func set_display(fullscreen: bool, resolution: Vector2i, vsync: bool) -> void:
	set_value("display", "fullscreen", fullscreen, false)
	set_value("display", "resolution", resolution, false)
	set_value("display", "vsync", vsync, false)
	apply_display_settings()
	save_settings()

func apply_display_settings() -> void:
	if not is_display_configurable():
		return
	var vsync: bool = bool(get_value("display", "vsync"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if bool(get_value("display", "fullscreen")):
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_MAXIMIZED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var size: Vector2i = get_value("display", "resolution")
	size = Vector2i(mini(size.x, usable.size.x), mini(size.y, usable.size.y))
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)

# --- Tooltips ------------------------------------------------------------------

func _on_node_added(node: Node) -> void:
	if node is Control:
		_register_tooltip.call_deferred(node)

## Remembers a control's tooltip (set by its screen script) so it can be
## hidden and restored when the player toggles tooltips.
func _register_tooltip(node: Node) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var control := node as Control
	if control == null or control.has_meta(&"_tooltip_text") or control.tooltip_text == "":
		return
	control.set_meta(&"_tooltip_text", control.tooltip_text)
	if not show_tooltips():
		control.tooltip_text = ""

func _apply_tooltips() -> void:
	if not is_inside_tree():
		return
	var visible_tips := show_tooltips()
	for node in get_tree().root.find_children("*", "Control", true, false):
		var control := node as Control
		if control.has_meta(&"_tooltip_text"):
			control.tooltip_text = String(control.get_meta(&"_tooltip_text")) if visible_tips else ""

# --- Internals -----------------------------------------------------------------

func _default(section: String, key: String) -> Variant:
	var sec: Dictionary = DEFAULTS.get(section, {})
	return sec.get(key)

func _sanitize(section: String, key: String, value: Variant) -> Variant:
	var fallback: Variant = _default(section, key)
	if fallback is bool:
		return bool(value) if (value is bool or value is int) else fallback
	if fallback is Vector2i:
		if value is Vector2i:
			var v: Vector2i = value
			return Vector2i(clampi(v.x, 640, 7680), clampi(v.y, 360, 4320))
		return fallback
	if fallback is float:
		if not (value is float or value is int):
			return fallback
		if key == "map_scroll_sensitivity":
			return clampf(float(value), SENSITIVITY_MIN, SENSITIVITY_MAX)
		return clampf(float(value), 0.0, 1.0)
	return value
