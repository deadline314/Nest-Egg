class_name RainShelter
extends Node2D
## 擋雨（BG-104，設計見 design/22-living-scenes/WEATHER.md 第 3.3 節）：掛在任何東西上的一段水平擋雨面。
## 節點的位置是擋雨面頂邊的中點，width 是寬度；頂邊以下到地面都不落雨，雨停在頂邊上、在頂邊上濺起水花。
## 邊緣會滴水：EDGE＝沿著前緣一排不規則的水滴（棚子、屋簷），RIM＝只在左右兩端（手上撐開的傘），NONE＝不滴（機器頂、亭子頂）。
## drip_drop 是滴水點在頂邊以下多少像素（棚子的下緣、傘緣）。
##
## 掛法：
##   - 場景擺設：在 data/environment/rain_shelters.json 依擺設 id 寫擋雨面（相對擺設大小的比例），PropNode 生成時自動掛上
##   - 道具、角色手上的傘、過場道具：直接 RainShelter.new()，設 width、drip_mode、drip_drop，加成那個東西的子節點
## 所有擋雨面登記在 active()（固定上限 MAX_ACTIVE，超過的記錄一次並忽略），雨、水花、滴水都從這裡讀，不每影格配置。

enum DripMode { NONE, EDGE, RIM }

const DATA_PATH := "res://data/environment/rain_shelters.json"
const MAX_ACTIVE := 64

## 擋雨面寬度（像素）。
@export var width := 32.0
@export var drip_mode: DripMode = DripMode.EDGE
## 滴水點在頂邊以下多少像素。
@export var drip_drop := 4.0

static var _active: Array[RainShelter] = []
static var _overflow_reported := false
static var _table: Dictionary = {}
static var _table_loaded := false


func _enter_tree() -> void:
	if _active.size() >= MAX_ACTIVE:
		if not _overflow_reported:
			_overflow_reported = true
			push_warning("[RainShelter] 同時超過 %d 個擋雨面，%s 不擋雨" % [MAX_ACTIVE, get_path()])
		return
	_active.append(self)


func _exit_tree() -> void:
	_active.erase(self)


## 目前在場景裡的擋雨面（唯讀，不要修改陣列）。
static func active() -> Array[RainShelter]:
	return _active


## 擋雨面的世界座標：x＝左端、y＝右端、z＝頂邊的 y。
func span() -> Vector3:
	var top := global_position
	var half := width * 0.5 * absf(global_scale.x)
	return Vector3(top.x - half, top.x + half, top.y)


func covers(x: float, y: float) -> bool:
	var s := span()
	return x >= s.x and x <= s.y and y >= s.z


## (x, y) 這一點頭上最近的擋雨面頂邊；沒有被擋回傳 INF。
static func roof_above(x: float, y: float) -> float:
	var best := INF
	for shelter in _active:
		var s := shelter.span()
		if x >= s.x and x <= s.y and s.z <= y and s.z < best:
			best = s.z
	return best


## x 這一欄最上面的擋雨面頂邊（雨從天上落下先碰到的）；沒有回傳 INF。
static func top_at(x: float) -> float:
	var best := INF
	for shelter in _active:
		var s := shelter.span()
		if x >= s.x and x <= s.y:
			best = minf(best, s.z)
	return best


## 場景擺設生成時呼叫：資料表裡有這個擺設就掛上擋雨面（位置跟著擺設的大小與左右翻轉）。
static func attach_to_prop(prop: Node2D, prop_id: StringName, size: Vector2, flipped: bool) -> RainShelter:
	var entry: Variant = table().get(String(prop_id))
	if entry == null:
		return null
	var e: Dictionary = entry
	var x0: float = e["x"][0]
	var x1: float = e["x"][1]
	if flipped:
		var t := x0
		x0 = 1.0 - x1
		x1 = 1.0 - t
	var shelter := RainShelter.new()
	shelter.name = "RainShelter"
	shelter.width = (x1 - x0) * size.x
	shelter.position = Vector2((x0 + x1) * 0.5 * size.x, float(e["top"]) * size.y)
	if e["drip"] == null:
		shelter.drip_mode = DripMode.NONE
	else:
		shelter.drip_mode = DripMode.EDGE
		shelter.drip_drop = maxf(0.0, (float(e["drip"]) - float(e["top"])) * size.y)
	prop.add_child(shelter)
	return shelter


## 擺設 id → {"x": [左, 右], "top": 頂邊, "drip": 滴水邊或 null}（都是相對擺設大小的 0～1 比例）。
## 資料寫錯時記錄是哪一項並略過那個擺設（它照舊不擋雨）。
static func table() -> Dictionary:
	if _table_loaded:
		return _table
	_table_loaded = true
	var raw: Variant = null
	if FileAccess.file_exists(DATA_PATH):
		raw = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	use_table(raw, DATA_PATH)
	return _table


## 換成另一份資料（測試用；壞資料走同一條路）。
static func use_table(raw: Variant, source := "data") -> void:
	_table_loaded = true
	_table.clear()
	if not raw is Dictionary or not (raw as Dictionary).get("props") is Dictionary:
		push_error("[RainShelter] %s 必須是 {\"props\": {擺設 id: {...}}}，所有擺設不擋雨" % source)
		return
	var props: Dictionary = raw["props"]
	for id: Variant in props:
		var problem := _problem(props[id])
		if not problem.is_empty():
			push_error("[RainShelter] %s 的擺設 %s：%s，這個擺設不擋雨" % [source, id, problem])
			continue
		_table[str(id)] = props[id]


static func _problem(entry: Variant) -> String:
	if not entry is Dictionary:
		return "這一筆擋雨資料不是物件，要寫成包含 x、top 與 drip 三個欄位的物件"
	var e: Dictionary = entry
	var x: Variant = e.get("x")
	if not x is Array or (x as Array).size() != 2 or not _unit(x[0]) or not _unit(x[1]) or float(x[0]) >= float(x[1]):
		return "擋雨面的範圍 x 要寫成兩個 0 到 1 之間的數，而且左邊要小於右邊，現在寫的是 %s" % [x]
	if not _unit(e.get("top")):
		return "擋雨面的頂邊 top 要寫成 0 到 1 之間的數，現在寫的是 %s" % [e.get("top")]
	var drip: Variant = e.get("drip", null)
	if drip != null and (not _unit(drip) or float(drip) < float(e["top"])):
		return "滴水邊 drip 要寫 null，或寫成不小於頂邊、不大於 1 的數，現在寫的是 %s" % [drip]
	if not e.has("drip"):
		return "這一筆擋雨資料缺少滴水邊 drip，不滴水的擺設要寫 null"
	return ""


static func _unit(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value) >= 0.0 and float(value) <= 1.0
