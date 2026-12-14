extends RefCounted
## Campaign save file I/O (JSON in user://).
##
## Writes are crash-safe: new data goes to "<path>.tmp" first, the previous
## save is kept as "<path>.bak", then the temp file replaces the save.
## Loading falls back to the temp file and then the backup if the main file is
## missing or corrupt. This class knows nothing about levels or rewards;
## CampaignManager owns the meaning of the data and its migration.

const CURRENT_VERSION := 2

var path: String = ""

func _init(save_path: String) -> void:
	path = save_path

func load_data() -> Dictionary:
	for candidate: String in [path, path + ".tmp", path + ".bak"]:
		var data := _read_json(candidate)
		if not data.is_empty():
			if candidate != path:
				push_warning("ProgressStore: main save unreadable, using %s" % candidate)
			return data
	return {}

func save_data(data: Dictionary) -> bool:
	data["version"] = CURRENT_VERSION
	var text := JSON.stringify(data, "\t")
	var tmp_path := path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("ProgressStore: cannot write %s (err %d)" % [tmp_path, FileAccess.get_open_error()])
		return false
	file.store_string(text)
	file.close()
	var abs_main := ProjectSettings.globalize_path(path)
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_bak := ProjectSettings.globalize_path(path + ".bak")
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(abs_main, abs_bak)
		DirAccess.remove_absolute(abs_main)
	var err := DirAccess.rename_absolute(abs_tmp, abs_main)
	if err != OK:
		push_warning("ProgressStore: rename failed (err %d), writing directly" % err)
		var direct := FileAccess.open(path, FileAccess.WRITE)
		if direct == null:
			return false
		direct.store_string(text)
		direct.close()
		DirAccess.remove_absolute(abs_tmp)
	return true

## Removes the save, its temp file and its backup (used by tests).
func delete_all() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

func _read_json(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {}
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		push_warning("ProgressStore: %s is not valid JSON" % file_path)
		return {}
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary
