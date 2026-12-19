extends Node
## Central rewarded-ads manager (autoload). Owns provider selection, loading,
## showing, per-attempt limit, and reward validation. Gameplay systems apply
## the actual reward only when reward_earned is emitted.

signal initialization_completed(success: bool, message: String)
signal ad_loaded(placement: String)
signal ad_load_failed(placement: String, message: String)
signal ad_opened(placement: String)
signal ad_closed(placement: String)
signal reward_earned(placement: String)
signal ad_show_failed(placement: String, message: String)

const AdsConfigScript := preload("res://scripts/ads/ads_config.gd")
const MockProviderScript := preload("res://scripts/ads/mock_rewarded_ads_provider.gd")
const TapsellProviderScript := preload("res://scripts/ads/tapsell_rewarded_ads_provider.gd")
const CONFIG_PATH := "res://resources/ads/ads_config.tres"
const LOCAL_CONFIG_PATH := "res://resources/ads/ads_config.local.tres"
const USER_CONFIG_PATH := "user://ads_config.local.tres"

var _config: AdsConfigScript
var _provider = null
var _initialized := false
var _initializing := false
var _showing := false
var _awaiting_reward_after_close := false
var _last_close_msec := 0
var _reward_granted_for_current_show := false
var _attempt_id: String = ""
var _attempt_reward_claimed := false
var _current_placement: String = "default"
var _pending_load := false
var _pending_placement: String = "default"
var _auto_retry_count := 0

func _ready() -> void:
	_config = _load_config()
	_provider = _select_provider()
	_provider.setup(_config)
	_connect_provider()
	_initialize_provider()

func _load_config() -> AdsConfigScript:
	# Prefer local config so real keys are not committed.
	# user:// is outside the project (safe). res:// local is included in the
	# exported APK for local device testing and must stay gitignored.
	if ResourceLoader.exists(USER_CONFIG_PATH):
		var loaded_user = load(USER_CONFIG_PATH)
		if loaded_user is AdsConfigScript:
			return loaded_user
	if ResourceLoader.exists(LOCAL_CONFIG_PATH):
		var loaded_local = load(LOCAL_CONFIG_PATH)
		if loaded_local is AdsConfigScript:
			return loaded_local
	if ResourceLoader.exists(CONFIG_PATH):
		var loaded = load(CONFIG_PATH)
		if loaded is AdsConfigScript:
			return loaded
	return AdsConfigScript.new()

func _select_provider():
	var use_mock := false
	if _config != null and _config.use_mock_in_editor:
		use_mock = OS.has_feature("editor") or OS.get_name() != "Android"
	# On Android always use the native provider. If the plugin is missing we
	# surface an explicit error instead of faking a successful ad.
	if use_mock:
		return MockProviderScript.new()
	return TapsellProviderScript.new()

func _connect_provider() -> void:
	_provider.initialized.connect(_on_initialized)
	_provider.ad_loaded.connect(_on_ad_loaded)
	_provider.ad_load_failed.connect(_on_ad_load_failed)
	_provider.ad_opened.connect(_on_ad_opened)
	_provider.ad_closed.connect(_on_ad_closed)
	_provider.reward_earned.connect(_on_reward_earned)
	_provider.ad_show_failed.connect(_on_ad_show_failed)

func _initialize_provider() -> void:
	if _initialized or _initializing:
		return
	if _config != null and not _config.enabled and not (OS.has_feature("editor") or OS.get_name() != "Android"):
		initialization_completed.emit(false, "disabled")
		return
	_initializing = true
	_provider.initialize()

func initialize() -> void:
	_initialize_provider()

func begin_stage_attempt(attempt_id: String) -> void:
	_attempt_id = attempt_id
	_attempt_reward_claimed = false
	_showing = false
	_awaiting_reward_after_close = false
	_reward_granted_for_current_show = false
	_current_placement = "default"
	_pending_load = false
	_pending_placement = "default"
	_auto_retry_count = 0

func end_stage_attempt() -> void:
	_showing = false
	_awaiting_reward_after_close = false
	_reward_granted_for_current_show = false
	_current_placement = "default"
	_pending_load = false

func can_claim_reward_this_attempt() -> bool:
	return not _attempt_id.is_empty() and not _attempt_reward_claimed

func has_claimed_reward_this_attempt() -> bool:
	return _attempt_reward_claimed

func is_ad_ready(placement: String = "default") -> bool:
	if not _initialized or _provider == null:
		return false
	if not can_claim_reward_this_attempt():
		return false
	return _provider.is_ad_ready(placement)

func load_rewarded_ad(placement: String = "default") -> void:
	if not can_claim_reward_this_attempt():
		ad_load_failed.emit(placement, "attempt_reward_already_claimed")
		return
	if not _initialized:
		# Queue the load; it runs automatically after initialization.
		_pending_load = true
		_pending_placement = placement
		if not _initializing:
			_initialize_provider()
		return
	if _showing:
		return
	_pending_load = false
	# A fresh manual/load request gets the full automatic retry budget again.
	_auto_retry_count = 0
	_provider.load_rewarded_ad(placement)

func show_rewarded_ad(placement: String = "default") -> void:
	if not _initialized:
		ad_show_failed.emit(placement, "not_initialized")
		return
	if not can_claim_reward_this_attempt():
		ad_show_failed.emit(placement, "attempt_reward_already_claimed")
		return
	if _showing:
		ad_show_failed.emit(placement, "already_showing")
		return
	if not _provider.is_ad_ready(placement):
		ad_show_failed.emit(placement, "not_ready")
		return
	_showing = true
	_awaiting_reward_after_close = false
	_reward_granted_for_current_show = false
	_current_placement = placement
	_pending_load = false
	_provider.show_rewarded_ad(placement)

func _on_initialized(success: bool, message: String) -> void:
	_initializing = false
	_initialized = success
	initialization_completed.emit(success, message)
	print("[Ads] initialization: ", success, " ", message)
	if not success:
		return
	if not can_claim_reward_this_attempt():
		return
	var placement := _pending_placement if _pending_load else "default"
	_schedule_preload(placement, 1.2)

func _schedule_preload(placement: String, delay: float) -> void:
	if not can_claim_reward_this_attempt():
		return
	await get_tree().create_timer(delay).timeout
	if not is_inside_tree():
		return
	if not _initialized or not can_claim_reward_this_attempt() or _showing:
		return
	_pending_load = false
	_provider.load_rewarded_ad(placement)

func _on_ad_loaded(placement: String) -> void:
	print("[Ads] loaded: ", placement)
	_auto_retry_count = 0
	ad_loaded.emit(placement)

func _on_ad_load_failed(placement: String, message: String) -> void:
	print("[Ads] load failed: ", placement, " ", message)
	ad_load_failed.emit(placement, message)
	# A couple of automatic retries help when the SDK is still warming up.
	if can_claim_reward_this_attempt() and not _showing and _auto_retry_count < 2:
		_auto_retry_count += 1
		_schedule_preload(placement, 4.0)

func _on_ad_opened(placement: String) -> void:
	print("[Ads] opened: ", placement)
	ad_opened.emit(placement)

func _on_ad_closed(placement: String) -> void:
	print("[Ads] closed: ", placement)
	_showing = false
	_last_close_msec = Time.get_ticks_msec()
	if not _reward_granted_for_current_show:
		_awaiting_reward_after_close = true
	ad_closed.emit(placement)

func _on_reward_earned(placement: String) -> void:
	# Reward is granted ONLY on this verified callback path.
	var recent_close := _awaiting_reward_after_close and (Time.get_ticks_msec() - _last_close_msec) <= 5000
	if not _showing and not recent_close:
		return
	if _reward_granted_for_current_show:
		return
	if not can_claim_reward_this_attempt():
		return
	_reward_granted_for_current_show = true
	_attempt_reward_claimed = true
	_showing = false
	_awaiting_reward_after_close = false
	print("[Ads] reward earned: ", placement)
	reward_earned.emit(placement)

func _on_ad_show_failed(placement: String, message: String) -> void:
	print("[Ads] show failed: ", placement, " ", message)
	_showing = false
	_awaiting_reward_after_close = false
	_reward_granted_for_current_show = false
	ad_show_failed.emit(placement, message)
