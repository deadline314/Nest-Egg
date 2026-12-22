class_name NamedWatch
extends Node
## 「不被記名」（NE-583）：聯絡員在市集入口講完電話就記一筆，之後帳房門口照筆數多幾個人等著。
## 資料在 data/named_watch/<章>.json；關卡不在資料裡就不建立。缺檔或寫錯時記錄位置，關卡照常進行。

const PATH := "res://data/named_watch/ch2.json"

var _spec: Dictionary = {}
var _level: Level
var _said := false


static func attach(level: Level) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var problem := check(parsed)
	if problem != "":
		push_error("[NamedWatch] %s/%s，這一章不記名。" % [PATH, problem])
		return
	var spec: Dictionary = parsed
	if String(level.data.id) not in [spec["report"]["level"], spec["door"]["level"]]:
		return
	var watch := NamedWatch.new()
	watch.name = "NamedWatch"
	watch._spec = spec
	watch._level = level
	level.add_child(watch)


## 第一個寫錯的地方；沒有就是空字串。
static func check(spec: Variant) -> String:
	if not spec is Dictionary:
		return "要是物件"
	for key: String in ["report", "door"]:
		if not spec.get(key) is Dictionary or not spec[key].get("level") is String:
			return key + "/level 要是關卡 id"
	if not spec.get("flags") is Array or spec["flags"].is_empty():
		return "flags 要列出每一筆的旗標"
	for list: String in ["calls", "scenes"]:
		if not spec["report"].get(list) is Array or spec["report"][list].size() != spec["flags"].size():
			return "report/%s 要和 flags 一樣多" % list
	var door: Dictionary = spec["door"]
	if not door.get("at") is Array or door["at"].size() != spec["flags"].size() or not door["at"].all(func(at: Variant) -> bool: return at is Array and at.size() == 2):
		return "door/at 要和 flags 一樣多，每個是 [欄, 列]"
	if not door.get("enemy") is String or not ResourceLoader.exists(door["enemy"]):
		return "door/enemy 找不到這個敵人"
	return "" if door.get("x") is float else "door/x 要是數字"


## 被記了幾筆。
func named() -> int:
	return _spec["flags"].filter(func(flag: String) -> bool: return GameState.has_flag(StringName(flag))).size()


func _ready() -> void:
	if String(_level.data.id) == _spec["report"]["level"]:
		# 由左到右一個人對一筆：報過的人讀檔或重生之後不再打第二次，門口的人數才不會變。
		var callers := get_tree().get_nodes_in_group(&"enemies").filter(func(enemy: Node) -> bool: return enemy.has_signal(&"reported") and _level.is_ancestor_of(enemy))
		callers.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.position.x < b.position.x)
		for i in mini(callers.size(), _spec["flags"].size()):
			var flag := StringName(str(_spec["flags"][i]))
			if GameState.has_flag(flag):
				callers[i].set(&"calls_made", int(callers[i].call(&"_param", "max_calls")))
				continue
			callers[i].connect(&"calling", _on_calling)
			callers[i].connect(&"cut_off", _say.bind(str(_spec["report"].get("cut", ""))))
			callers[i].connect(&"reported", _on_reported.bind(flag))
		set_physics_process(false)
		return
	var door: Dictionary = _spec["door"]
	if GameState.has_flag(StringName(str(door.get("until", "")))):
		set_physics_process(false)
		return
	for i in named():
		_level.place_enemy(load(door["enemy"]) as EnemyData, Vector2(door["at"][i][0] + 0.5, door["at"][i][1]))


func _physics_process(_delta: float) -> void:
	if _said or not is_instance_valid(_level.player) or _level.player.global_position.x < float(_spec["door"]["x"]) * _level.tile_size():
		return
	_said = true
	set_physics_process(false)
	Story.play(StringName(str(_spec["door"]["named" if named() > 0 else "quiet"])))


func _on_calling() -> void:
	_say(_spec["report"]["calls"][mini(named(), _spec["flags"].size() - 1)])


## 電話的事一句接一句，只留最新的：前一句收掉，不讓「喂，帳房嗎」在掛斷之後才冒出來。
func _say(id: String) -> void:
	var report: Dictionary = _spec["report"]
	_level.bubbles().drop(report["calls"] + [str(report.get("cut", "")), str(report.get("hint", ""))])
	Story.play(StringName(id), false)


func _on_reported(flag: StringName) -> void:
	if GameState.has_flag(flag):
		return
	GameState.set_flag(flag, true)
	_say(_spec["report"]["scenes"][named() - 1])
