extends RefCounted
## Editor/PC mock for rewarded ads. Never used in production Android builds.

signal initialized(success: bool, message: String)
signal ad_loaded(placement: String)
signal ad_load_failed(placement: String, message: String)
signal ad_opened(placement: String)
signal ad_closed(placement: String)
signal reward_earned(placement: String)
signal ad_show_failed(placement: String, message: String)

var _config
var _ready := false
var _loading := false
var _loaded := false

func setup(config) -> void:
	_config = config

func initialize() -> void:
	_ready = true
	initialized.emit(true, "mock")

func is_ad_ready(_placement: String = "default") -> bool:
	return _ready and _loaded and not _loading

func load_rewarded_ad(placement: String = "default") -> void:
	if not _ready:
		initialized.emit(false, "mock_not_initialized")
		ad_load_failed.emit(placement, "not_initialized")
		return
	if _loading:
		return
	_loading = true
	_loaded = false
	var tree := Engine.get_main_loop() as SceneTree
	var delay := 0.6
	if _config != null:
		delay = float(_config.mock_load_delay_sec)
	if tree != null and delay > 0.0:
		await tree.create_timer(delay).timeout
	_loading = false
	_loaded = true
	ad_loaded.emit(placement)

func show_rewarded_ad(placement: String = "default") -> void:
	if not is_ad_ready(placement):
		ad_show_failed.emit(placement, "not_ready")
		return
	_loaded = false
	ad_opened.emit(placement)
	var tree := Engine.get_main_loop() as SceneTree
	var delay := 1.0
	var reward_success := true
	if _config != null:
		delay = float(_config.mock_show_delay_sec)
		reward_success = bool(_config.mock_reward_success)
	if tree != null and delay > 0.0:
		await tree.create_timer(delay).timeout
	if reward_success:
		reward_earned.emit(placement)
		ad_closed.emit(placement)
	else:
		ad_closed.emit(placement)
