extends Node
## Bilingual English / Persian text layer.
##
## The UI layout stays left-to-right in every language; only the text itself is
## translated to Persian. English is the default and the saved source language.
## Controls are tracked automatically and their text / tooltip / placeholder are
## re-translated whenever they change, so scripts keep authoring English strings.
## Custom-drawn labels call `Loc.t()` directly.

signal language_changed(code: String)

const EN := "en"
const FA := "fa"
const SAVE_PATH := "user://language.cfg"
const DATA := preload("res://scripts/core/localization_fa.gd")
const SCAN_INTERVAL := 0.08
const CACHE_LIMIT := 800

var language: String = EN
var _exact: Dictionary = {}
var _formats: Array[Dictionary] = []
var _tracked: Array = []
var _cache: Dictionary = {}
var _scan_accum := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for key in DATA.EXACT.keys():
		_exact[_normalize(str(key))] = str(DATA.EXACT[key])
	_build_formats()
	_load_language()
	set_process(language == FA)
	var tree := get_tree()
	if tree != null:
		tree.node_added.connect(_on_node_added)
		call_deferred("_register_existing")

# --- Public API -------------------------------------------------------------

func get_language() -> String:
	return language

func is_fa() -> bool:
	return language == FA

func set_language(code: String) -> void:
	var next: String = FA if code == FA else EN
	if next == language:
		return
	language = next
	_cache.clear()
	_save_language()
	_refresh_all_tracked(language == FA)
	_scan_accum = 0.0
	set_process(language == FA)
	language_changed.emit(language)

func toggle_language() -> void:
	set_language(EN if language == FA else FA)

func t(text: String) -> String:
	if language != FA or text.is_empty():
		return text
	return _translate(text, 0)

func translate(text: String) -> String:
	return t(text)

# --- Translation core --------------------------------------------------------

func _normalize(text: String) -> String:
	if text.find("—") == -1 and text.find("–") == -1 and text.find("’") == -1:
		return text
	return text.replace("—", "-").replace("–", "-").replace("’", "'")

func _translate(text: String, depth: int) -> String:
	if text.is_empty():
		return text
	var norm: String = _normalize(text)
	var cached: Variant = _cache.get(norm, null)
	if cached != null:
		return str(cached)
	var exact_value: Variant = _exact.get(norm, null)
	if exact_value != null:
		var exact_out: String = str(exact_value)
		_cache[norm] = exact_out
		return exact_out
	if not _has_latin_letter(text):
		return text
	if depth < 5:
		for rule in _formats:
			var regex: RegEx = rule["regex"]
			if regex == null:
				continue
			var m: RegExMatch = regex.search(norm)
			if m == null:
				continue
			var out: String = str(rule["fa"])
			var groups: int = m.get_group_count()
			for i in groups:
				var piece: String = m.get_string(i + 1)
				var translated_piece: String = _translate(piece, depth + 1) if not piece.is_empty() else piece
				out = out.replace("{%d}" % (i + 1), translated_piece)
			if _cache.size() >= CACHE_LIMIT:
				_cache.clear()
			_cache[norm] = out
			return out
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
	_cache[norm] = text
	return text

static func _has_latin_letter(text: String) -> bool:
	for i in text.length():
		var c: int = text.unicode_at(i)
		if (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			return true
	return false

func _build_formats() -> void:
	_formats.clear()
	for key in DATA.FORMATS.keys():
		var template: String = _normalize(str(key))
		var fa: String = str(DATA.FORMATS[key])
		var regex: RegEx = _compile_format(template)
		if regex != null:
			_formats.append({"regex": regex, "fa": fa})

func _compile_format(template: String) -> RegEx:
	var pattern := "(?s)^"
	var i := 0
	var n: int = template.length()
	var spec_letters := "sdfxXc"
	while i < n:
		var ch: String = template.substr(i, 1)
		if ch == "%":
			if i + 1 < n and template.substr(i + 1, 1) == "%":
				pattern += "%"
				i += 2
				continue
			var j: int = i + 1
			while j < n:
				var cj: String = template.substr(j, 1)
				if spec_letters.find(cj) != -1:
					break
				if not ((cj >= "0" and cj <= "9") or cj == "+" or cj == "-" or cj == "." or cj == " "):
					break
				j += 1
			if j < n and spec_letters.find(template.substr(j, 1)) != -1:
				var spec: String = template.substr(j, 1)
				match spec:
					"s":
						pattern += "(.*?)"
					"c":
						pattern += "(.)"
					"d":
						pattern += "([+-]?[0-9]+)"
					"f":
						pattern += "([+-]?[0-9]+(?:\\.[0-9]+)?)"
					"x", "X":
						pattern += "([0-9a-fA-F]+)"
					_:
						pattern += "(.*?)"
				i = j + 1
				continue
			pattern += "%"
			i += 1
			continue
		if "\\^$.|?*+()[]{}".find(ch) != -1:
			pattern += "\\" + ch
		elif ch == "\n":
			pattern += "\\n"
		elif ch == "\t":
			pattern += "\\t"
		else:
			pattern += ch
		i += 1
	pattern += "$"
	var re := RegEx.new()
	if re.compile(pattern) != OK:
		push_warning("Loc: could not compile format: %s" % template)
		return null
	return re

# --- Control tracking --------------------------------------------------------

func _register_existing() -> void:
	for node in get_tree().root.find_children("*", "Control", true, false):
		if node is Control:
			_register_control(node as Control)

func _on_node_added(node: Node) -> void:
	if node is Control:
		_register_control(node as Control)

func _register_control(ctrl: Control) -> void:
	if ctrl.has_meta(&"_loc_registered"):
		return
	ctrl.set_meta(&"_loc_registered", true)
	_tracked.append(weakref(ctrl))
	if language == FA:
		_localize_initial.call_deferred(ctrl)

func _localize_initial(ctrl: Control) -> void:
	if not is_instance_valid(ctrl):
		return
	for prop in _props_for(ctrl):
		_apply_capture(ctrl, prop)

func _props_for(ctrl: Control) -> Array:
	var props: Array = []
	if ctrl is Label or ctrl is Button or ctrl is RichTextLabel:
		props.append("text")
	elif ctrl is LineEdit or ctrl is TextEdit:
		props.append("placeholder_text")
	props.append("tooltip_text")
	return props

func _process(delta: float) -> void:
	if language != FA:
		return
	_scan_accum += delta
	if _scan_accum < SCAN_INTERVAL:
		return
	_scan_accum = 0.0
	_scan_tracked()

func _scan_tracked() -> void:
	if _tracked.is_empty():
		return
	var alive: Array = []
	for ref in _tracked:
		var ctrl: Variant = ref.get_ref()
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		alive.append(ref)
		for prop in _props_for(ctrl):
			_sync_prop(ctrl, prop)
	_tracked = alive

func _refresh_all_tracked(to_persian: bool) -> void:
	var alive: Array = []
	for ref in _tracked:
		var ctrl: Variant = ref.get_ref()
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		alive.append(ref)
		for prop in _props_for(ctrl):
			if to_persian:
				_apply_capture(ctrl, prop)
			else:
				_restore_source(ctrl, prop)
	_tracked = alive

func _sync_prop(ctrl: Control, prop: String) -> void:
	var current_v: Variant = ctrl.get(prop)
	if typeof(current_v) != TYPE_STRING:
		return
	var current: String = current_v
	var k_src := "_loc_src_" + prop
	var k_last := "_loc_last_" + prop
	var src: String = str(ctrl.get_meta(k_src, ""))
	var last: String = str(ctrl.get_meta(k_last, ""))
	if current != last:
		src = current
		ctrl.set_meta(k_src, src)
	elif not ctrl.has_meta(k_src):
		src = current
		ctrl.set_meta(k_src, src)
	var out: String = t(src)
	if out != current:
		ctrl.set(prop, out)
	ctrl.set_meta(k_last, out)

func _apply_capture(ctrl: Control, prop: String) -> void:
	var current_v: Variant = ctrl.get(prop)
	if typeof(current_v) != TYPE_STRING:
		return
	var current: String = current_v
	var k_src := "_loc_src_" + prop
	var k_last := "_loc_last_" + prop
	# Never capture our own translated text as an English source if a refresh
	# runs twice; only capture when the field differs from the last output.
	var last: String = str(ctrl.get_meta(k_last, ""))
	if ctrl.has_meta(k_src) and current == last and current != "":
		var existing: String = str(ctrl.get_meta(k_src))
		var existing_out: String = t(existing)
		if existing_out == current:
			return
	ctrl.set_meta(k_src, current)
	var out: String = t(current)
	if out != current:
		ctrl.set(prop, out)
	ctrl.set_meta(k_last, out)

func _restore_source(ctrl: Control, prop: String) -> void:
	var k_src := "_loc_src_" + prop
	var k_last := "_loc_last_" + prop
	if not ctrl.has_meta(k_src):
		return
	var src: String = str(ctrl.get_meta(k_src))
	var current_v: Variant = ctrl.get(prop)
	if typeof(current_v) == TYPE_STRING and str(current_v) != src:
		ctrl.set(prop, src)
	ctrl.set_meta(k_last, src)

# --- Persistence -------------------------------------------------------------

func _load_language() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		var value: String = str(cfg.get_value("general", "language", EN))
		language = FA if value == FA else EN
	else:
		language = EN

func _save_language() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("general", "language", language)
	cfg.save(SAVE_PATH)
