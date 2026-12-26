class_name MeleeGuard
extends RefCounted
## 用手上的近戰武器格擋時的動作：架起、頂著、被震退、完美格擋的反擊、放下。只決定畫面演到哪裡；
## 擋不擋得住、扣多少、窗口多長都照 Player 的格擋。招式組的 guard 就是一條動作（路徑、姿勢與招式同一種格式），進度分成固定的四段：
##   0～RAISED 架起、RAISED～STRUCK 被震一下再頂回來、STRUCK～COUNTER 反擊、COUNTER～1 放下。
## 三個分界點的姿勢都是架好的樣子，所以隨時可以從一段換到另一段。

const RAISED := 0.2
const STRUCK := 0.4
const COUNTER := 0.7
## 反擊時刀切過去的那一段：guard 寫了 heat（秒）的武器在這裡留刀光。
const CUT := Vector2(0.46, 0.62)
## 沒寫 times 時每一段幾秒：架起、被震、反擊、放下。
const TIMES: Array[float] = [0.09, 0.2, 0.32, 0.16]

enum Part { OFF, RAISE, HOLD, STRUCK, COUNTER, LOWER }

var move: Dictionary = {}
var progress := -1.0
var part := Part.OFF
## 剛換段：畫面要從現在的位置接過去，不是跳過去。MeleeFlow 接完才清掉（擋住的那一刻在兩次畫面更新之間）。
var jumped := false

var _until := 0.0
## 手上這把武器的格擋動作；反擊換成別種演法時 move 會不一樣。
var _own: Dictionary = {}
var _speed := 0.0


func is_shown() -> bool:
	return part != Part.OFF


## 每個物理格一次。def 是手上武器的格擋動作（空的＝這把不用武器擋）；busy 是正在出招。
func tick(delta: float, holding: bool, busy: bool, def: Dictionary) -> void:
	if busy or def.is_empty() or (is_shown() and not is_same(def, _own)):
		clear()
		return
	if is_shown():
		progress = move_toward(progress, _until, _speed * delta)
		if progress == _until and part != Part.HOLD:
			if part == Part.LOWER:
				clear()
			else:
				part = Part.HOLD
				progress = RAISED
				_until = RAISED
	if holding and (part == Part.OFF or part == Part.LOWER):
		move = def
		_own = def
		_play(Part.RAISE, 0.0, RAISED, 0)
	elif not holding and (part == Part.HOLD or part == Part.RAISE):
		_play(Part.LOWER, COUNTER, 1.0, 3)


func struck() -> void:
	if is_shown():
		_play(Part.STRUCK, RAISED, STRUCK, 1)


## other：這次的反擊換成別的姿勢與路徑（鞭子捲到人）；空的＝照原本的。
func counter(other: Dictionary = {}) -> void:
	if is_shown():
		if not other.is_empty():
			move = _own.merged(other, true)
		_play(Part.COUNTER, STRUCK, COUNTER, 2)


func clear() -> void:
	part = Part.OFF
	progress = -1.0
	jumped = false
	move = {}
	_own = {}


func _play(next: Part, from: float, to: float, index: int) -> void:
	part = next
	progress = from
	_until = to
	var times: Array = move.get("times", TIMES)
	_speed = (to - from) / maxf(0.02, float(times[index]))
	jumped = true
