extends Node
## Central audio service, registered as the "AudioManager" autoload. Every
## sound in DOMAIN goes through here so mixing and spam control live in one
## place:
##   * Music - play_music(&"menu" | &"gameplay"). The old track fades out
##     completely before the new one fades in, so two background tracks are
##     never audible together. Asking for the track that is already playing
##     is a no-op, so every screen simply declares the track it wants.
##   * UI    - play_ui(&"click"), ... Small voice pool on the UI bus with
##     per-sound cooldowns. The same sound restarts instead of stacking, and
##     hover is muted right after a stronger UI sound.
##   * SFX   - play_sfx(&"combat"), ... Voice pool on the SFX bus with
##     per-sound cooldowns and a per-sound voice limit, so repetitive
##     gameplay events never spam.
##
## Every BaseButton in the game is wired automatically (hover, keyboard
## focus, press) when it enters the tree. A button can change its press
## sound with set_meta("ui_sound", &"confirm"), or silence it with &"" when
## its script plays the result sound itself (e.g. shop buy -> confirm/error).
## set_meta("ui_silent", true) disables hover and press sounds entirely.
##
## Bus volumes and mute are owned by the GameSettings autoload; this script
## only makes sure the buses exist and plays sounds on them.

signal music_changed(track: StringName)

const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"
const BUS_UI := &"UI"
const BUSES: Array[StringName] = [&"Music", &"SFX", &"UI"]

const SILENT_DB := -60.0
const DEFAULT_MUSIC_FADE := 1.2
const SFX_VOICES := 10
const UI_VOICES := 4
## Hover is skipped for this long after any other UI sound (click, open...).
const HOVER_SUPPRESS_MS := 120
## A focus change counts as keyboard/gamepad navigation for this long after
## a ui_* navigation action, so grab_focus() from code stays silent.
const NAV_WINDOW_MS := 250
const NAV_ACTIONS: Array[StringName] = [&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_focus_next", &"ui_focus_prev"]

## Music: file and base level (dB) of each track.
const MUSIC_TRACKS := {
	&"menu": {"path": "res://assets/audio/music/menu_theme.ogg", "db": -6.0},
	&"gameplay": {"path": "res://assets/audio/music/gameplay_theme.ogg", "db": -9.0},
}

## UI sounds: file, level (dB), cooldown (s).
const UI_SOUNDS := {
	&"hover": {"path": "res://assets/audio/ui/hover.ogg", "db": -14.0, "cooldown": 0.05},
	&"click": {"path": "res://assets/audio/ui/click.ogg", "db": -6.0, "cooldown": 0.05},
	&"open": {"path": "res://assets/audio/ui/open.ogg", "db": -6.0, "cooldown": 0.15},
	&"close": {"path": "res://assets/audio/ui/close.ogg", "db": -6.0, "cooldown": 0.15},
	&"select": {"path": "res://assets/audio/ui/select.ogg", "db": -8.0, "cooldown": 0.06},
	&"confirm": {"path": "res://assets/audio/ui/confirm.ogg", "db": -4.0, "cooldown": 0.2},
	&"error": {"path": "res://assets/audio/ui/error.ogg", "db": -6.0, "cooldown": 0.3},
	&"toggle": {"path": "res://assets/audio/ui/toggle.ogg", "db": -8.0, "cooldown": 0.06},
	&"back": {"path": "res://assets/audio/ui/back.ogg", "db": -6.0, "cooldown": 0.12},
}

## Gameplay sounds: file, level (dB), cooldown (s), random pitch spread,
## max simultaneous voices of that sound.
const SFX_SOUNDS := {
	&"dispatch": {"path": "res://assets/audio/sfx/dispatch.ogg", "db": -12.0, "cooldown": 0.10, "pitch": 0.08, "voices": 2},
	&"combat": {"path": "res://assets/audio/sfx/combat.ogg", "db": -16.0, "cooldown": 0.14, "pitch": 0.15, "voices": 2},
	&"capture": {"path": "res://assets/audio/sfx/capture.ogg", "db": -5.0, "cooldown": 0.2, "pitch": 0.05, "voices": 2},
	&"tower_lost": {"path": "res://assets/audio/sfx/tower_lost.ogg", "db": -6.0, "cooldown": 0.3, "pitch": 0.05, "voices": 1},
	&"city_formed": {"path": "res://assets/audio/sfx/city_formed.ogg", "db": -8.0, "cooldown": 0.8, "pitch": 0.0, "voices": 1},
	&"victory": {"path": "res://assets/audio/sfx/victory.ogg", "db": -3.0, "cooldown": 1.0, "pitch": 0.0, "voices": 1},
	&"defeat": {"path": "res://assets/audio/sfx/defeat.ogg", "db": -3.0, "cooldown": 1.0, "pitch": 0.0, "voices": 1},
	&"test": {"path": "res://assets/audio/sfx/test.ogg", "db": -4.0, "cooldown": 0.15, "pitch": 0.05, "voices": 1},
}

var _streams: Dictionary = {}
var _last_played: Dictionary = {}
var _music_players: Array[AudioStreamPlayer] = []
var _music_tweens: Array[Tween] = [null, null]
var _music_index := 0
var _current_track: StringName = &""
var _ui_players: Array[AudioStreamPlayer] = []
var _sfx_players: Array[AudioStreamPlayer] = []
var _last_strong_ui_ms := -100000
var _last_nav_ms := -100000
var _rng := RandomNumberGenerator.new()

func _enter_tree() -> void:
	ensure_buses()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for i in 2:
		_music_players.append(_make_player(BUS_MUSIC, "Music%d" % i))
	for i in UI_VOICES:
		_ui_players.append(_make_player(BUS_UI, "Ui%d" % i))
	for i in SFX_VOICES:
		_sfx_players.append(_make_player(BUS_SFX, "Sfx%d" % i))
	# Warm the cache for the short sounds so the first click never hitches.
	for info in UI_SOUNDS.values():
		_get_stream(String(info["path"]))
	for info in SFX_SOUNDS.values():
		_get_stream(String(info["path"]))
	get_tree().node_added.connect(_on_node_added)

func _input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo():
		for action in NAV_ACTIONS:
			if event.is_action(action):
				_last_nav_ms = Time.get_ticks_msec()
				return

## Stops every voice and drops the stream cache. Call it (and let a frame or
## two pass) before quitting: an Ogg stream that is still playing when the
## engine shuts down leaves playback objects behind, which Godot reports as
## leaked instances at exit.
func shutdown() -> void:
	for tween in _music_tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_music_tweens = [null, null]
	_stop_pool(_music_players)
	_stop_pool(_ui_players)
	_stop_pool(_sfx_players)
	_streams.clear()
	_current_track = &""
	_last_played.clear()

func _exit_tree() -> void:
	shutdown()

func _stop_pool(pool: Array[AudioStreamPlayer]) -> void:
	for player in pool:
		if is_instance_valid(player):
			player.stop()
			player.stream = null

## Creates the Music / SFX / UI buses if default_bus_layout.tres is missing.
static func ensure_buses() -> void:
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")

# --- Music -------------------------------------------------------------------

## Switches background music to `track`. The current track fades out over
## half of `fade`, then the new one fades in over `fade`.
func play_music(track: StringName, fade: float = DEFAULT_MUSIC_FADE) -> void:
	if track == _current_track:
		return
	var info: Dictionary = MUSIC_TRACKS.get(track, {})
	if info.is_empty():
		push_warning("AudioManager: unknown music track '%s'." % track)
		return
	var stream := _get_stream(String(info["path"]))
	if stream == null:
		return
	_enable_loop(stream)
	var fade_time: float = maxf(fade, 0.0)
	var old_index := _music_index
	var old_playing := _music_players[old_index].playing
	_fade_out(old_index, fade_time * 0.5)
	_music_index = 1 - old_index
	_kill_music_tween(_music_index)
	var player := _music_players[_music_index]
	player.stop()
	player.stream = stream
	var target_db: float = float(info.get("db", 0.0))
	_current_track = track
	if fade_time <= 0.0:
		player.volume_db = target_db
		player.play()
	else:
		player.volume_db = SILENT_DB
		var tween := create_tween()
		if old_playing:
			tween.tween_interval(fade_time * 0.5)
		tween.tween_callback(player.play)
		tween.tween_property(player, "volume_db", target_db, fade_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_music_tweens[_music_index] = tween
	music_changed.emit(track)

## Fades out all background music (used before the victory/defeat jingle).
func stop_music(fade: float = DEFAULT_MUSIC_FADE) -> void:
	for i in _music_players.size():
		_fade_out(i, maxf(fade, 0.0))
	if _current_track != &"":
		_current_track = &""
		music_changed.emit(&"")

func get_current_track() -> StringName:
	return _current_track

## Number of music players currently producing sound (0 or 1 once a
## transition has settled; never 2 outside a fade-out tail).
func get_active_music_count() -> int:
	var count := 0
	for p in _music_players:
		if p.playing:
			count += 1
	return count

func _fade_out(index: int, duration: float) -> void:
	_kill_music_tween(index)
	var player := _music_players[index]
	if not player.playing or duration <= 0.0:
		player.stop()
		return
	var tween := create_tween()
	tween.tween_property(player, "volume_db", SILENT_DB, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(player.stop)
	_music_tweens[index] = tween

func _kill_music_tween(index: int) -> void:
	var tween := _music_tweens[index]
	if tween != null and tween.is_valid():
		tween.kill()
	_music_tweens[index] = null

func _enable_loop(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true

# --- UI sounds ---------------------------------------------------------------

func play_ui(sound: StringName) -> void:
	if sound == &"":
		return
	var info: Dictionary = UI_SOUNDS.get(sound, {})
	if info.is_empty():
		push_warning("AudioManager: unknown UI sound '%s'." % sound)
		return
	var now := Time.get_ticks_msec()
	if sound == &"hover" and now - _last_strong_ui_ms < HOVER_SUPPRESS_MS:
		return
	if not _cooldown_ready("ui:" + String(sound), float(info.get("cooldown", 0.05))):
		return
	if sound != &"hover":
		_last_strong_ui_ms = now
		# A real action cuts any trailing hover tick so UI sounds never smear.
		for p in _ui_players:
			if p.playing and p.get_meta(&"sound", &"") == &"hover":
				p.stop()
	_play_on_pool(_ui_players, sound, info, 1)

## Number of UI voices currently playing (optionally only of one sound).
func get_active_ui_count(sound: StringName = &"") -> int:
	return _count_active(_ui_players, sound)

# --- Gameplay sounds -----------------------------------------------------------

func play_sfx(sound: StringName) -> void:
	var info: Dictionary = SFX_SOUNDS.get(sound, {})
	if info.is_empty():
		push_warning("AudioManager: unknown SFX '%s'." % sound)
		return
	if not _cooldown_ready("sfx:" + String(sound), float(info.get("cooldown", 0.1))):
		return
	_play_on_pool(_sfx_players, sound, info, int(info.get("voices", 2)))

func get_active_sfx_count(sound: StringName = &"") -> int:
	return _count_active(_sfx_players, sound)

## Clears every cooldown (used by tests and when a level restarts).
func reset_cooldowns() -> void:
	_last_played.clear()
	_last_strong_ui_ms = -100000

# --- Automatic button wiring ---------------------------------------------------

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		wire_button(node as BaseButton)

## Adds hover / focus / press sounds to a button (done automatically for
## every button entering the tree; safe to call twice).
func wire_button(button: BaseButton) -> void:
	if button.has_meta(&"_audio_wired"):
		return
	button.set_meta(&"_audio_wired", true)
	button.mouse_entered.connect(_on_button_hovered.bind(button))
	button.focus_entered.connect(_on_button_focused.bind(button))
	button.pressed.connect(_on_button_pressed.bind(button))
	if button is OptionButton:
		(button as OptionButton).item_selected.connect(_on_option_selected)

func _on_button_hovered(button: BaseButton) -> void:
	if not is_instance_valid(button) or button.disabled or bool(button.get_meta(&"ui_silent", false)):
		return
	play_ui(&"hover")

func _on_button_focused(button: BaseButton) -> void:
	if not is_instance_valid(button) or button.disabled or bool(button.get_meta(&"ui_silent", false)):
		return
	if Time.get_ticks_msec() - _last_nav_ms > NAV_WINDOW_MS:
		return
	play_ui(&"hover")

func _on_button_pressed(button: BaseButton) -> void:
	if not is_instance_valid(button) or bool(button.get_meta(&"ui_silent", false)):
		return
	var fallback: StringName = &"click"
	if button is CheckButton or button is CheckBox:
		fallback = &"toggle"
	var sound := StringName(button.get_meta(&"ui_sound", fallback))
	play_ui(sound)

func _on_option_selected(_index: int) -> void:
	play_ui(&"select")

# --- Internals -----------------------------------------------------------------

func _make_player(bus: StringName, player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = bus
	add_child(player)
	return player

func _get_stream(path: String) -> AudioStream:
	if _streams.has(path):
		return _streams[path]
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null:
		push_warning("AudioManager: missing audio file '%s'." % path)
	_streams[path] = stream
	return stream

func _cooldown_ready(key: String, cooldown: float) -> bool:
	var now := Time.get_ticks_msec()
	var last: int = int(_last_played.get(key, -1000000))
	if now - last < int(cooldown * 1000.0):
		return false
	_last_played[key] = now
	return true

func _play_on_pool(pool: Array[AudioStreamPlayer], key: StringName, info: Dictionary, max_voices: int) -> void:
	var stream := _get_stream(String(info["path"]))
	if stream == null:
		return
	var same: Array[AudioStreamPlayer] = []
	var free_player: AudioStreamPlayer = null
	var oldest: AudioStreamPlayer = null
	for p in pool:
		if p.playing:
			if p.get_meta(&"sound", &"") == key:
				same.append(p)
			if oldest == null or int(p.get_meta(&"started", 0)) < int(oldest.get_meta(&"started", 0)):
				oldest = p
		elif free_player == null:
			free_player = p
	var player: AudioStreamPlayer = free_player
	if same.size() >= maxi(max_voices, 1):
		# Restart the oldest voice of this sound instead of stacking another.
		player = same[0]
		for p in same:
			if int(p.get_meta(&"started", 0)) < int(player.get_meta(&"started", 0)):
				player = p
	elif player == null:
		player = oldest
	if player == null:
		return
	player.stop()
	player.stream = stream
	player.volume_db = float(info.get("db", 0.0))
	var spread: float = float(info.get("pitch", 0.0))
	player.pitch_scale = 1.0 + _rng.randf_range(-spread, spread) if spread > 0.0 else 1.0
	player.set_meta(&"sound", key)
	player.set_meta(&"started", Time.get_ticks_msec())
	player.play()

func _count_active(pool: Array[AudioStreamPlayer], sound: StringName) -> int:
	var count := 0
	for p in pool:
		if p.playing and (sound == &"" or p.get_meta(&"sound", &"") == sound):
			count += 1
	return count
