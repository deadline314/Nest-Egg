class_name GunSwap
extends Sprite2D
## 手上的槍換零件（NE-641）：一次換一個位置，零件從槍上退下來、收到腰側，新的從腰側拿出來裝上去。
## 數值和槍口早就換好了，這裡只有樣子；開槍、換彈、換武器時由外面叫 finish()，直接是裝好的樣子。

const WAIST := Vector2(6.0, 11.0)  # 零件收到哪裡：握把前面、下面多少像素，不隨槍口轉
const IN_HAND := Vector2(0.3, 0.55)  # 離開多遠時零件從順著槍走變成拿在手裡走
const TO_WAIST := Vector2(0.35, 1.0)  # 離開多遠時開始往腰側、到腰側
const HAND_NEAREST := 8.0  # 手最多退到握把前面這裡：槍托在肩膀旁邊，手再往後，手肘會頂出背後、蓋在頭髮上
const HAND_ON := 0.14  # 手花多少時間從護木到零件、再回護木

var _gun: Dictionary = {}
var _want: Dictionary[StringName, StringName] = {}
var _on: Dictionary[StringName, StringName] = {}
var _swap: PartSwap
var _body: Sprite2D
var _scale := 1.0
var _grip := Vector2.ZERO
var _drawn: Array[StringName] = []  # [位置, 舊的, 新的, 現在畫的]
var _home := Vector2.ZERO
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
	var beat := _swap.tick(delta * waiting)
	if beat == PartSwap.Beat.SEATED:
		_on[_swap.slot] = _swap.shown()
		_next()
		if _swap == null:
			hide()
			_body.texture = _gun["body"]
			return beat
	return beat


## 骨架動完之後放零件；hand 是後手現在握著的那一點（槍的座標，像素）。
func place(hand_at: Vector2) -> void:
	if _swap == null:
		return
	_show()
	var held := smoothstep(IN_HAND.x, IN_HAND.y, _swap.away())
	position += (hand_at - _home - _carried()) * held / _scale
	show_behind_parent = held > 0.0
	if _fresh:
		_fresh = false
		reset_physics_interpolation()  # 放到定位才重設，不從上一個零件的位置滑過來


## 手離開護木多少、要到哪裡（相對握把，像素）。
func hand(foregrip: Vector2) -> Vector2:
	if _swap == null:
		return Vector2.ZERO
	var on := smoothstep(0.0, HAND_ON, _swap.progress()) * (1.0 - smoothstep(1.0 - HAND_ON, 1.0, _swap.progress()))
	var to := _home + _carried()
	return (Vector2(maxf(to.x, HAND_NEAREST), to.y) - foregrip) * on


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
	modulate = Color(_body.self_modulate, _swap.alpha())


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
	var waist := down * WAIST.y + down.rotated(-PI * 0.5) * WAIST.x
	return _swap.offset(size).lerp(waist - _home, smoothstep(TO_WAIST.x, TO_WAIST.y, away))
