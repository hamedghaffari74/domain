extends Node
## Online 2-player matchmaking + relay client. One button ("Find Match") pairs
## any two searching players through the lightweight Node.js server in
## multiplayer_server/ over WebSocket (ws:// or wss://). The server only pairs
## players and forwards JSON messages; the host phone runs the authoritative
## match and sends snapshots/events to the guest.
##
## Autoload: sits outside campaign/settlement/economy systems so online
## matches never modify single-player progress.

signal connection_changed(connected: bool, message: String)
signal searching(mode: String, map_id: int)
signal match_started(mode: String, map_id: int, host: bool)
signal lobby_error(message: String)
signal peer_left()
signal disconnected(reason: String)
signal network_message(payload: Dictionary)

const CONFIG_PATH := "res://resources/configs/multiplayer_config.tres"
const USER_CONFIG_PATH := "user://multiplayer_config.cfg"
const CONFIG_VERSION := 2
const DEFAULT_SERVER_URL := "ws://192.168.100.72:8765"
const MAP_LAYOUT_PATTERN := "res://resources/levels/mp_map_%02d.tres"
const MAP_NAMES := {
	1: "Twin Fords",
	2: "Crown Duel",
}
const MAP_DESCRIPTIONS := {
	1: "Open crossings with a walled centre. Balanced for duels.",
	2: "Flank lanes around a fortified crown. Balanced for duels.",
}

var _ws: WebSocketPeer = null
var _connected := false
var _connecting := false
var _connect_timeout := 0.0
var _current_url := ""
var _server_url := DEFAULT_SERVER_URL

var _in_match := false
var _is_host := false
var _mode := "conquest"
var _map_id := 1

func _ready() -> void:
	_server_url = _load_initial_url()

func _load_initial_url() -> String:
	# Only honor saves written by the current simplified build; older builds
	# may have stored a mistyped manual server address.
	var cfg := ConfigFile.new()
	if cfg.load(USER_CONFIG_PATH) == OK:
		if int(cfg.get_value("server", "config_version", 0)) == CONFIG_VERSION:
			var saved := str(cfg.get_value("server", "url", "")).strip_edges()
			if not saved.is_empty():
				return saved
	return get_default_server_url()

func get_server_url() -> String:
	return _server_url

func get_default_server_url() -> String:
	if ResourceLoader.exists(CONFIG_PATH):
		var res = load(CONFIG_PATH)
		if res != null and typeof(res.get("server_url")) == TYPE_STRING:
			var configured := str(res.get("server_url")).strip_edges()
			if not configured.is_empty():
				return configured
	return DEFAULT_SERVER_URL

func set_server_url(url: String) -> void:
	var cleaned := url.strip_edges()
	if cleaned.is_empty():
		cleaned = get_default_server_url()
	_server_url = cleaned
	var cfg := ConfigFile.new()
	cfg.set_value("server", "config_version", CONFIG_VERSION)
	cfg.set_value("server", "url", cleaned)
	cfg.save(USER_CONFIG_PATH)

func is_server_connected() -> bool:
	return _connected

func is_connected_to(url: String) -> bool:
	var cleaned := url.strip_edges()
	if cleaned.is_empty():
		cleaned = get_default_server_url()
	return _connected and _current_url == cleaned

func is_connecting() -> bool:
	return _connecting

func is_in_match() -> bool:
	return _in_match

func is_host() -> bool:
	return _is_host

func get_mode() -> String:
	return _mode

func get_map_id() -> int:
	return _map_id

func is_crown_mode() -> bool:
	return _mode == "crown"

func get_map_layout_path() -> String:
	return MAP_LAYOUT_PATTERN % _map_id

func get_map_name(id: int) -> String:
	return str(MAP_NAMES.get(id, "Map %d" % id))

func get_map_description(id: int) -> String:
	return str(MAP_DESCRIPTIONS.get(id, ""))

func connect_to_server(url: String) -> int:
	var cleaned := url.strip_edges()
	if cleaned.is_empty():
		cleaned = get_default_server_url()
	set_server_url(cleaned)
	if _connected and _current_url == cleaned:
		return OK
	_close_socket()
	var peer := WebSocketPeer.new()
	var tls: TLSOptions = null
	if cleaned.begins_with("wss://"):
		tls = TLSOptions.client()
	var err: int = peer.connect_to_url(cleaned, tls)
	if err != OK:
		_connected = false
		_connecting = false
		_current_url = ""
		connection_changed.emit(false, "Could not connect")
		lobby_error.emit("Could not connect to server.")
		return err
	_ws = peer
	_current_url = cleaned
	_connected = false
	_connecting = true
	_connect_timeout = 8.0
	connection_changed.emit(false, "connecting")
	return OK

## Closes the socket without emitting a local disconnected/peer_left event.
func _close_socket() -> void:
	var old := _ws
	_ws = null
	_connected = false
	_connecting = false
	_connect_timeout = 0.0
	_current_url = ""
	if old != null:
		old.disconnect_from_host()

func disconnect_from_server() -> void:
	_close_socket()
	_reset_session()
	connection_changed.emit(false, "")
func leave_match() -> void:
	_close_socket()
	_reset_session()
	connection_changed.emit(false, "")

func _reset_session() -> void:
	_in_match = false
	_is_host = false
	_mode = "conquest"
	_map_id = 1

func _process(delta: float) -> void:
	if _ws == null:
		return
	if _connecting:
		_connect_timeout -= delta
		if _connect_timeout <= 0.0 and _ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
			var was_matching := _in_match
			_close_socket()
			connection_changed.emit(false, "Connection timed out")
			disconnected.emit("Connection timed out")
			if was_matching:
				_in_match = false
				_is_host = false
				peer_left.emit()
			return
	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not _connected:
			_connected = true
			_connecting = false
			connection_changed.emit(true, "")
		while _ws != null and _ws.get_available_packet_count() > 0:
			var text := _ws.get_packet().get_string_from_utf8()
			_handle_server_text(text)
	elif state == WebSocketPeer.STATE_CLOSED:
		var reason := "Connection closed"
		var close_reason := _ws.get_close_reason()
		if not close_reason.is_empty():
			reason = close_reason
		var was_in_match := _in_match
		_ws = null
		_connected = false
		_connecting = false
		_current_url = ""
		connection_changed.emit(false, reason)
		disconnected.emit(reason)
		if was_in_match:
			_reset_session()
			peer_left.emit()

func _send_json(data: Dictionary) -> bool:
	if _ws == null or not _connected:
		return false
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	return _ws.send_text(JSON.stringify(data)) == OK

func find_match(mode: String, map_id: int) -> bool:
	return _send_json({"type": "quick_match", "mode": mode, "map_id": map_id})

func send_relay(payload: Dictionary) -> bool:
	if not _connected:
		return false
	return _send_json({"type": "relay", "payload": payload})

func _handle_server_text(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = parsed
	var kind := str(msg.get("type", ""))
	match kind:
		"queued":
			_mode = str(msg.get("mode", "conquest"))
			_map_id = int(msg.get("map_id", 1))
			searching.emit(_mode, _map_id)
		"match_start":
			_in_match = true
			_is_host = str(msg.get("role", "host")) == "host"
			_mode = str(msg.get("mode", "conquest"))
			_map_id = int(msg.get("map_id", 1))
			match_started.emit(_mode, _map_id, _is_host)
		"error":
			lobby_error.emit(str(msg.get("message", "Server error")))
		"peer_left":
			if _in_match:
				_in_match = false
				_is_host = false
				peer_left.emit()
			else:
				lobby_error.emit("The other player left.")
		"relay":
			var payload_value: Variant = msg.get("payload", {})
			if typeof(payload_value) == TYPE_DICTIONARY:
				network_message.emit(payload_value)
