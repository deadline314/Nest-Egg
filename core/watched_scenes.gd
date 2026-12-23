class_name WatchedScenes
extends RefCounted
## 哪些「第一次一定要看」的過場已經完整看過（跨輪保存，ST-83）。
## 只記場景 id：重玩章節時同一場可以整段跳過；劇情進度仍由本輪的旗標決定，這裡壞掉或不見只是要再看一次。

const SECTION := "watched"

static var path := "user://watched_scenes.cfg"   ## 測試換成自己的檔案
static var _seen: Dictionary[String, bool] = {}
static var _loaded := ""


static func has(id: StringName) -> bool:
	_load()
	return _seen.has(String(id))


static func mark(id: StringName) -> void:
	_load()
	if _seen.has(String(id)):
		return
	_seen[String(id)] = true
	var config := ConfigFile.new()
	for name in _seen:
		config.set_value(SECTION, name, true)
	var error := config.save(path)
	if error != OK:
		push_warning("[WatchedScenes] %s 寫不進去（%s），下一輪要再看一次" % [path, error_string(error)])


static func _load() -> void:
	if _loaded == path:
		return
	_loaded = path
	_seen.clear()
	var config := ConfigFile.new()
	var error := config.load(path)
	if error == ERR_FILE_NOT_FOUND:
		return
	if error != OK:
		push_warning("[WatchedScenes] %s 讀不出來（%s），當作都沒看過" % [path, error_string(error)])
		return
	if config.has_section(SECTION):
		for name in config.get_section_keys(SECTION):
			_seen[name] = true
