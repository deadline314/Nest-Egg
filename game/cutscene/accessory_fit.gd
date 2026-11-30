class_name AccessoryFit
extends RefCounted
## 穿戴配件（槍套、圍裙、票箱）在各種過場姿勢下要貼在身上（NE-531）。
## 規則在 data/cutscene/accessory_hosts.json：配件外框至少有 overlap 比例落在宿主零件（可多個）的外框聯集裡。
## 坐、蹲、跪會換大腿貼圖或折彎骨頭，配件跟著骨頭卻可能離開身體；這裡量實際擺出來的骨架。

const PATH := "res://data/cutscene/accessory_hosts.json"

static var _table: Dictionary = {}
static var _loaded := false


static func table() -> Dictionary:
	if not _loaded:
		_loaded = true
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		if raw is Dictionary and raw.get("accessories") is Dictionary:
			_table = raw
		else:
			push_error("[AccessoryFit] %s 讀不到 accessories，配件不檢查" % PATH)
	return _table


static func poses() -> PackedStringArray:
	return PackedStringArray(table().get("poses", ["idle"]))


static func accessories(kind: String) -> Dictionary:
	var found: Variant = (table().get("accessories", {}) as Dictionary).get(kind, {})
	return found if found is Dictionary else {}


## 擺好姿勢的演員每個配件的問題（空陣列＝都貼在身上）。
static func problems(actor: CutsceneActor, kind: String, holder: Node2D) -> PackedStringArray:
	var result := PackedStringArray()
	if actor == null or actor.rig == null:
		return result
	var rules := accessories(kind)
	for accessory: String in rules:
		var rule: Dictionary = rules[accessory]
		var piece := _box(actor, [accessory], holder)
		if not piece.has_area():
			continue
		var host := _box(actor, rule.get("hosts", []), holder)
		var need := float(rule.get("overlap", 0.5))
		var ratio := piece.intersection(host).get_area() / piece.get_area() if host.has_area() else 0.0
		if ratio < need:
			result.append("%s 的「%s」只有 %.0f%% 貼在 %s 上（至少 %.0f%%）" % [kind, accessory, ratio * 100.0, "、".join(PackedStringArray(rule.get("hosts", []))), need * 100.0])
	return result


## 名稱完全相符、看得到的零件在 holder 座標的外框聯集。
static func _box(actor: CutsceneActor, names: Array, holder: Node2D) -> Rect2:
	var parts: Variant = actor.rig.get("_parts")
	var box := Rect2()
	var first := true
	for base: Variant in parts if parts is Array else []:
		if not base is Node2D or not names.has(String((base as Node2D).name)):
			continue
		# 坐、蹲、跪會把大腿換成姿勢專用的零件（基本零件藏起來），量的是畫面上實際顯示的那一個。
		var part := actor.rig.shown_part(base as Node2D) as Node2D
		if part != null and part.is_visible_in_tree():
			for point in CutsceneSeat._points(part, holder):
				box = Rect2(point, Vector2.ZERO) if first else box.expand(point)
				first = false
	return box
