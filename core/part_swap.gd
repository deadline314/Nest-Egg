class_name PartSwap
extends RefCounted
## 換一個零件的動作：舊的拆下來、新的裝上去（NE-641）。只算「現在畫哪一個、離開多遠」，手上的槍和選單各自去畫，兩邊才是同一套。
## 每個位置一個，中途再換就從眼前這一個現在的位置接下去，不用等。怎麼拆裝寫在 data/weapon_art/part_moves.json。

enum Beat { NONE, OFF, SEATED }

const DATA := "res://data/weapon_art/part_moves.json"
const TIME := 0.6
const OUT := 0.42  # 拆下來佔多少，其餘是裝上去
const FADE := 0.72  # 離開到這裡開始淡掉
const FALLBACK := {"from": [-1, 0], "reach": 0.6, "seat": 0.5, "seat_time": 0.4}

static var _data: Dictionary = {}

var slot: StringName
var time := TIME  ## 整個幾秒；手上的槍有的位置要慢一點（hands）
var _was: StringName
var _now: StringName
var _at := 1.0


func _init(at_slot: StringName, fitted: StringName = &"") -> void:
	slot = at_slot
	_was = fitted
	_now = fitted


## 換成 id（空的＝原本的零件）。
func to(id: StringName) -> void:
	if id == _now:
		return
	if _at >= 1.0:
		_was = _now
		_at = 0.0
	elif _at >= OUT:  # 正在裝的那個從現在的位置退出去
		_was = _now
		_at = OUT * (1.0 - _in())
	elif id == _was:  # 拆到一半又要裝回去
		_at = lerpf(OUT, 1.0, 1.0 - _at / OUT)
	_now = id


func finish() -> void:
	_at = 1.0


func is_moving() -> bool:
	return _at < 1.0


## 回傳這一步剛好拆下來（OFF）或裝到底（SEATED），放聲音用。
func tick(delta: float) -> Beat:
	if _at >= 1.0:
		return Beat.NONE
	var before := _at
	_at = minf(1.0, _at + delta / time)
	if _at >= 1.0:
		return Beat.SEATED
	return Beat.OFF if before < OUT and _at >= OUT else Beat.NONE


## 現在畫哪一個零件（空的＝原本的）。
func shown() -> StringName:
	return _was if _at < OUT else _now


## 整個動作做到哪裡（0～1）。
func progress() -> float:
	return _at


## 離開多遠：0 是裝好，1 是最遠。拆和裝是同一條線倒過來走。
func away() -> float:
	var into := 1.0 - _at / OUT if _at < OUT else _in()
	var move := move_of(slot, shown())
	var seat: float = move["seat"]
	var seating := 1.0 - float(move["seat_time"])
	if into < seating:
		return lerpf(1.0, seat, smoothstep(0.0, 1.0, into / seating))
	var pushed := (into - seating) / (1.0 - seating)
	return seat * (1.0 - (pushed if move.has("turns") else pushed * pushed))  # 旋的速度固定，其他的越推越快


## 從裝好的位置移開多少；size 是零件的大小，單位隨畫的人。
func offset(size: Vector2) -> Vector2:
	var move := move_of(slot, shown())
	var from := RigLibrary.vec2(move["from"])
	return from * (absf(from.dot(size)) * float(move["reach"]) * away())


## 旋的時候上下壓扁一點，看得出在轉；其他的一直是 1。以零件的中線為準。
func squash() -> float:
	var move := move_of(slot, shown())
	if not move.has("turns"):
		return 1.0
	var left := minf(1.0, away() / float(move["seat"]))
	return lerpf(1.0, absf(cos(left * float(move["turns"]) * TAU * 0.5)), 1.0 - float(move.get("round", 1.0)))


func alpha() -> float:
	return 1.0 - smoothstep(FADE, 1.0, away())


func _in() -> float:
	return clampf((_at - OUT) / (1.0 - OUT), 0.0, 1.0)


## 這個零件怎麼裝；資料有問題就記錄一次，用直直滑進去的那種。
static func move_of(at_slot: StringName, id: StringName) -> Dictionary:
	if _data.is_empty():
		_data = RigLibrary.load_json(DATA)
		_data["ready"] = true
	var name: Variant = (_data.get("parts", {}) as Dictionary).get(String(id), (_data.get("slots", {}) as Dictionary).get(String(at_slot), ""))
	var move: Variant = (_data.get("moves", {}) as Dictionary).get(name)
	if move is Dictionary and problem(move).is_empty():
		return move
	RigLibrary.report_once("part_moves:%s/%s" % [at_slot, id], "[PartSwap] %s：位置「%s」零件「%s」的動作「%s」%s，改用直接滑進去。" % [DATA, at_slot, id, name, problem(move) if move is Dictionary else "不存在"])
	return FALLBACK


## 手上換這個位置時的時間，和槍先放低到哪裡（沒寫就不放低）。
static func hands_of(at_slot: StringName) -> Dictionary:
	move_of(at_slot, &"")
	return (_data.get("hands", {}) as Dictionary).get(String(at_slot), {})


static func problem(move: Dictionary) -> String:
	var from: Variant = move.get("from")
	if not from is Array or from.size() != 2 or not RigLibrary.vec2(from).is_normalized():
		return "的 from 要是長度 1 的方向"
	for key: String in ["reach", "seat", "seat_time"]:
		var value: Variant = move.get(key)
		if not (value is float or value is int) or value <= 0.0 or key != "reach" and value >= 1.0:
			return "的 %s 要大於 0%s" % [key, "" if key == "reach" else "、小於 1"]
	return ""
