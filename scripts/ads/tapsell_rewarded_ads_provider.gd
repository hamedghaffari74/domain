extends RefCounted
## Android bridge to the native Tapsell Plus plugin (Godot 4 Android Plugin v2).
## Emits normalized signals consumed by RewardedAdsManager.

signal initialized(success: bool, message: String)
signal ad_loaded(placement: String)
signal ad_load_failed(placement: String, message: String)
signal ad_opened(placement: String)
signal ad_closed(placement: String)
signal reward_earned(placement: String)
signal ad_show_failed(placement: String, message: String)

const PLUGIN_NAME := "TapsellRewarded"

var _config
var _plugin: Object = null
var _ad_id: String = ""
var _loading := false
var _ready := false

func setup(config) -> void:
	_config = config

func initialize() -> void:
	if not Engine.has_singleton(PLUGIN_NAME):
		initialized.emit(false, "plugin_not_found")
		return
	_plugin = Engine.get_singleton(PLUGIN_NAME)
	_connect_signal("initialization_result", Callable(self, "_on_initialization_result"))
	_connect_signal("rewarded_loaded", Callable(self, "_on_rewarded_loaded"))
	_connect_signal("rewarded_load_failed", Callable(self, "_on_rewarded_load_failed"))
	_connect_signal("rewarded_opened", Callable(self, "_on_rewarded_opened"))
	_connect_signal("rewarded_closed", Callable(self, "_on_rewarded_closed"))
	_connect_signal("rewarded_rewarded", Callable(self, "_on_rewarded_rewarded"))
	_connect_signal("rewarded_show_failed", Callable(self, "_on_rewarded_show_failed"))
	var app_key := ""
	var zone_id := ""
	if _config != null:
		app_key = str(_config.tapsell_app_key)
		zone_id = str(_config.rewarded_zone_id)
	var init_method := _find_method(["initialize"])
	if not init_method.is_empty():
		_plugin.call(init_method, app_key, zone_id)
	else:
		var methods := _method_names()
		print("[Ads] TapsellRewarded methods: ", methods)
		initialized.emit(false, "missing_initialize_method %s" % str(methods))

func _connect_signal(signal_name: String, callable: Callable) -> void:
	if _plugin == null:
		return
	if _plugin.has_signal(signal_name) and not _plugin.is_connected(signal_name, callable):
		_plugin.connect(signal_name, callable)

## Android plugin v2 singletons are JNISingleton objects: their Java methods
## are NOT reported by Object.has_method() (that only sees ClassDB/native
## methods). JNISingleton exposes has_java_method(name) for this lookup and
## call() dispatches to the wrapped Java plugin. Older/other bridges may use
## has_method, so support both.
func _has_plugin_method(method_name: String) -> bool:
	if _plugin == null:
		return false
	if _plugin.has_method("has_java_method"):
		return bool(_plugin.call("has_java_method", method_name))
	return _plugin.has_method(method_name)

## Resolve the real registered name (camelCase or snake_case alias).
func _find_method(candidates: Array) -> String:
	for candidate in candidates:
		var method_name := str(candidate)
		if _has_plugin_method(method_name):
			return method_name
	return ""

## Short list of our known plugin API methods currently registered (for
## diagnostics only; avoids printing every built-in Object method).
func _method_names() -> Array:
	var names: Array = []
	for method_name in [
		"initialize", "loadRewarded", "load_rewarded", "load_rewarded_ad",
		"showRewarded", "show_rewarded", "show_rewarded_ad",
		"isRewardedReady", "is_rewarded_ready",
	]:
		if _has_plugin_method(method_name):
			names.append(method_name)
	return names

func is_ad_ready(_placement: String = "default") -> bool:
	return _ready and not _ad_id.is_empty() and not _loading

func load_rewarded_ad(placement: String = "default") -> void:
	if _plugin == null:
		ad_load_failed.emit(placement, "plugin_not_found")
		return
	if _loading:
		return
	var zone_id := ""
	if _config != null:
		zone_id = str(_config.rewarded_zone_id)
	if zone_id.is_empty():
		ad_load_failed.emit(placement, "missing_zone_id")
		return
	_loading = true
	_ready = false
	_ad_id = ""
	var load_method := _find_method(["loadRewarded", "load_rewarded", "load_rewarded_ad", "loadRewardedAd"])
	if not load_method.is_empty():
		_plugin.call(load_method, zone_id)
	else:
		_loading = false
		var methods := _method_names()
		print("[Ads] TapsellRewarded methods: ", methods)
		ad_load_failed.emit(placement, "missing_load_method %s" % str(methods))

func show_rewarded_ad(placement: String = "default") -> void:
	if _plugin == null:
		ad_show_failed.emit(placement, "plugin_not_found")
		return
	if not is_ad_ready(placement):
		ad_show_failed.emit(placement, "not_ready")
		return
	var zone_id := ""
	if _config != null:
		zone_id = str(_config.rewarded_zone_id)
	var showing_id := _ad_id
	_ready = false
	_ad_id = ""
	var show_method := _find_method(["showRewarded", "show_rewarded", "show_rewarded_ad", "showRewardedAd"])
	if not show_method.is_empty():
		_plugin.call(show_method, zone_id, showing_id)
	else:
		var methods := _method_names()
		print("[Ads] TapsellRewarded methods: ", methods)
		ad_show_failed.emit(placement, "missing_show_method %s" % str(methods))

func _on_initialization_result(success: bool, message: String) -> void:
	initialized.emit(success, message)

func _on_rewarded_loaded(_zone_id: String, ad_id: String) -> void:
	_loading = false
	_ready = true
	_ad_id = str(ad_id)
	ad_loaded.emit("default")

func _on_rewarded_load_failed(_zone_id: String, message: String) -> void:
	_loading = false
	_ready = false
	_ad_id = ""
	ad_load_failed.emit("default", str(message))

func _on_rewarded_opened(_zone_id: String, _ad_id: String) -> void:
	ad_opened.emit("default")

func _on_rewarded_closed(_zone_id: String, _completion_state: String) -> void:
	_ready = false
	ad_closed.emit("default")

func _on_rewarded_rewarded(_zone_id: String, _ad_id: String) -> void:
	reward_earned.emit("default")

func _on_rewarded_show_failed(_zone_id: String, message: String) -> void:
	_ready = false
	_ad_id = ""
	ad_show_failed.emit("default", str(message))
