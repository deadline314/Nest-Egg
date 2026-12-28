class_name GunSwap
extends Sprite2D
## 手上的槍換零件（NE-641）：一次換一個位置，零件從槍上退下來、收到腰側，新的從腰側拿出來裝上去。
## 數值和槍口早就換好了，這裡只有樣子；開槍、換彈、換武器時由外面叫 finish()，直接是裝好的樣子。

const WAIST := Vector2(6.0, 11.0)  # 零件收到哪裡：握把前面、下面多少像素，不隨槍口轉
const IN_HAND := Vector2(0.3, 0.55)  # 離開多遠時零件從順著槍走變成拿在手裡走
const TO_WAIST := Vector2(0.35, 1.0)  # 離開多遠時開始往腰側、到腰側
const HAND_NEAREST := 8.0  # 手最多退到握把前面這裡：槍托在肩膀旁邊，手再往後，手肘會頂出背後、蓋在頭髮上
## 要放低的位置（槍托）：槍先放下，手張開伸過去、握住，零件才會動；裝到底以後手鬆開回護木，槍舉回來。都是秒數。
const LOWER := 0.3
const REACH := 0.24
const GRIP := 0.14
const REACH_FROM := 0.55  # 槍降到幾成時手才離開護木
const CLOSED := 0.35  # GRIP 過了幾成手指已經合上
const BEHIND := 0.72  # 離開多遠時零件和手在身體後面
const JOLT := Vector2(1.8, 0.05)  # 推到底、拔出來時槍身頓一下：往前幾像素、槍口歪多少
const BEHIND_BODY := -14  # 槍在第 7 層、後手在 -6：收到腰後時比手和身體都低
const HAND_ON := 0.14  # 手花多少時間從護木到零件、再回護木

var low := Vector3.ZERO  ## 換這個位置時槍放低到哪裡；零是不用放低
var lowered := 0.0  ## 現在放低幾成
var jolt := 0.0  ## 槍身正在頓：1 是剛推到底，負的是剛拔出來
var _reach := 0.0  # 手從護木到零件走了幾成
var _held := 0.0  # 握住零件幾成；滿了才拆得動
var _waist := WAIST
var _gun: Dictionary = {}
var _want: Dictionary[StringName, StringName] = {}
var _on: Dictionary[StringName, StringName] = {}
var _swap: PartSwap
var _body: Sprite2D
var _scale := 1.0
var _grip := Vector2.ZERO
var _drawn: Array[StringName] = []  # [位置, 舊的, 新的, 現在畫的]
var _home := Vector2.ZERO
var _raising := false  # 裝好了，槍正要舉回來
var _fresh := false  # 剛換了一張圖，還沒放到定位


func _init() -> void:
	centered = false
	hide()


## gun 是全部裝好的樣子（GunArt.dressed）；before、now 是裝著哪些。沒有要演的就回傳 false。
func begin(gun: Dictionary, before: Array[StringName], now: Array[StringName], body: Sprite2D, surface: Material) -> bool:
	if _swap == null:
		_on = _by_slot(before)
	_gun = gun
	_want = _by_slot(now)
	_body = body
	material = surface
	_scale = body.scale.x
	_grip = RigLibrary.vec2(gun["grip"])
	if get_parent() != body:  # 掛在槍身底下，拿在手裡時才能畫到槍後面
		if get_parent() != null:
			get_parent().remove_child(self)
		body.add_child(self)
	_drawn.clear()
	if _swap != null:
		_swap.to(_want[_swap.slot])
		if _swap.is_moving():
			_raising = false
		elif not _raising:  # 還沒開始拆就換回來：這個位置已經好了
			_on[_swap.slot] = _want[_swap.slot]
			_next()
			if _swap == null:
				hide()
	else:
		_next()
	if _swap != null:
		_show()
		reset_physics_interpolation()
	return _swap != null


func is_moving() -> bool:
	return _swap != null


func finish() -> void:
	if _swap == null:
		return
	_swap = null
	lowered = 0.0
	_reach = 0.0
	_held = 0.0
	jolt = 0.0
	_raising = false
	_on = _want.duplicate()
	hide()
	_body.texture = _gun["body"]


## 換好幾個位置時越排越快。回傳這一步剛好拆下來或裝到底。
func tick(delta: float) -> PartSwap.Beat:
	if _swap == null:
		return PartSwap.Beat.NONE
	var waiting := 1
	for slot in _want:
		if slot != _swap.slot and _want[slot] != _on[slot]:
			waiting += 1
	jolt = move_toward(jolt * exp(-9.0 * delta), 0.0, delta)
	if low != Vector3.ZERO and not _take_hold(delta * waiting):
		return PartSwap.Beat.NONE
	var beat := _swap.tick(delta * waiting)
	if beat != PartSwap.Beat.NONE:
		jolt = 1.0 if beat == PartSwap.Beat.SEATED else 0.0
	if beat == PartSwap.Beat.SEATED:
		_on[_swap.slot] = _swap.shown()
		if low != Vector3.ZERO:
			_raising = true
		else:
			_go_on()
	return beat


## 槍放低、手過去握住：都好了才回傳 true。裝好後倒著來。
func _take_hold(delta: float) -> bool:
	if not _raising:
		lowered = move_toward(lowered, 1.0, delta / LOWER)
		if lowered >= REACH_FROM:
			_reach = move_toward(_reach, 1.0, delta / REACH)
		if _reach >= 1.0 and lowered >= 1.0:
			_held = move_toward(_held, 1.0, delta / GRIP)
		return _held >= 1.0
	_held = move_toward(_held, 0.0, delta / GRIP)
	if _held <= 0.0:
		_reach = move_toward(_reach, 0.0, delta / REACH)
		if _reach < 0.5:
			lowered = move_toward(lowered, 0.0, delta / LOWER)
	if lowered <= 0.0 and _reach <= 0.0:
		_raising = false
		_go_on()
	return false


## 手離開護木幾成（0～1）。
func hand_away() -> float:
	if _swap == null:
		return 0.0
	return smoothstep(0.0, 1.0, _reach) if low != Vector3.ZERO else smoothstep(0.0, HAND_ON, _swap.progress()) * (1.0 - smoothstep(1.0 - HAND_ON, 1.0, _swap.progress()))


## 手張著：正要去拿，或剛放開。
func hand_open() -> bool:
	return _swap != null and low != Vector3.ZERO and _reach > 0.12 and _held < CLOSED


## 後手要畫在零件前面：握著零件、還沒收到身體後面。
func hand_over() -> bool:
	return _swap != null and low != Vector3.ZERO and _held >= CLOSED and not _is_behind()


func _is_behind() -> bool:
	return low != Vector3.ZERO and _swap.away() > BEHIND


## 這個位置好了，換下一個；沒有了就是裝好的樣子。
func _go_on() -> void:
	_next()
	if _swap == null:
		hide()
		_body.texture = _gun["body"]


## 骨架動完之後放零件；hand 是後手現在握著的那一點（槍的座標，像素）。
func place(hand_at: Vector2) -> void:
	if _swap == null:
		return
	_show()
	var held := smoothstep(IN_HAND.x, IN_HAND.y, _swap.away()) if low == Vector3.ZERO else float(_held >= 1.0 and not _raising)
	position += (hand_at - _home - _carried()) * held / _scale
	show_behind_parent = held > 0.0
	z_index = BEHIND_BODY if _is_behind() else 0
	visible = not _is_behind()  # 收在腰後時整個看不到，長的零件才不會從腿前面露出一角
	if _fresh:
		_fresh = false
		reset_physics_interpolation()  # 放到定位才重設，不從上一個零件的位置滑過來


## 手離開護木多少、要到哪裡（相對握把，像素）。
func hand(foregrip: Vector2) -> Vector2:
	if _swap == null:
		return Vector2.ZERO
	var on := hand_away()
	var to := _home + _carried()
	return (Vector2(to.x if low != Vector3.ZERO else maxf(to.x, HAND_NEAREST), to.y) - foregrip) * on


func _by_slot(parts: Array[StringName]) -> Dictionary[StringName, StringName]:
	var result: Dictionary[StringName, StringName] = {}
	for slot in PartData.GUN_SLOTS:
		result[slot] = &""
	for id in parts:
		var part := PartCatalog.find(id)
		if part != null:
			result[part.slot] = id
	return result


func _next() -> void:
	_swap = null
	for slot in _want:
		if _want[slot] == _on[slot]:
			continue
		if (_gun.get("swap", {}) as Dictionary).has(String(slot)):
			_swap = PartSwap.new(slot, _on[slot])
			var hands := PartSwap.hands_of(slot)
			_swap.time = float(hands.get("time", PartSwap.TIME))
			var at: Array = hands.get("gun", [0, 0, 0])
			low = Vector3(at[0], at[1], at[2])
			_waist = RigLibrary.vec2(hands.get("waist", [WAIST.x, WAIST.y]))
			_swap.to(_want[slot])
			return
		_on[slot] = _want[slot]


func _show() -> void:
	var id := _swap.shown()
	var key: Array[StringName] = [_swap.slot, _on[_swap.slot], _want[_swap.slot], id]
	if key != _drawn:
		_drawn = key
		_redress(id)
	var size := texture.get_size() if texture != null else Vector2.ZERO
	position = (_home + _carried()) / _scale - size * 0.5 * Vector2(1.0, _swap.squash())
	scale.y = _swap.squash()
	modulate = Color(_body.self_modulate, _swap.alpha() if low == Vector3.ZERO else 1.0)


## 換一張：手上這一塊，和少了這一塊的槍身。
func _redress(id: StringName) -> void:
	var others: Array[StringName] = []
	for slot in _on:
		if slot != _swap.slot and _on[slot] != &"":
			others.append(_on[slot])
	var beside := id if id != &"" else _want[_swap.slot] if _want[_swap.slot] != &"" else _on[_swap.slot]
	var open := GunArt.opened(_gun, others, _swap.slot, beside)
	if open != null:
		_body.texture = open
	var piece := GunArt.loose(_gun, _swap.slot, id)
	visible = not piece.is_empty()
	texture = piece.get("texture")
	if visible:
		_home = (piece["at"] + texture.get_size() * 0.5 - _grip) * _scale
		_fresh = true


## 零件離開原位多少：先沿著裝的方向退開，再收到腰側。
func _carried() -> Vector2:
	var away := _swap.away()
	var size := texture.get_size() * _scale if texture != null else Vector2.ZERO
	var down := (get_parent() as Node2D).global_transform.affine_inverse().basis_xform(Vector2.DOWN).normalized() if is_inside_tree() else Vector2.DOWN
	var waist := down * _waist.y + down.rotated(-PI * 0.5) * _waist.x
	return _swap.offset(size).lerp(waist - _home, smoothstep(TO_WAIST.x, TO_WAIST.y, away))
