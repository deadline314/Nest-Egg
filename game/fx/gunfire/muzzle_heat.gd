class_name MuzzleHeat
extends RefCounted
## 槍管的熱度（NE-579）：連射累積，停火後槍口飄出幾縷煙再慢慢涼掉。拿槍的人每格呼叫 tick，每發呼叫 add。

const FULL := 1.0
## 停火多久開始冒煙、熱度低於多少就不冒、每縷的間隔、每秒涼掉多少。
const DELAY := 0.16
const SMOKING := 0.3
const WISP_EVERY := 0.2
const COOLING := 0.34

var level := 0.0
var _idle := 0.0
var _next_wisp := 0.0


func add(amount: float) -> void:
	level = minf(FULL, level + amount)
	_idle = 0.0
	_next_wisp = 0.0


## 回傳這一格要不要冒一縷煙；熱度涼完以後不再做任何事。
func tick(delta: float) -> bool:
	if level <= 0.0:
		return false
	_idle += delta
	if _idle < DELAY:
		return false
	level = maxf(0.0, level - COOLING * delta)
	_next_wisp -= delta
	if level < SMOKING or _next_wisp > 0.0:
		return false
	_next_wisp = WISP_EVERY
	return true


func reset() -> void:
	level = 0.0
