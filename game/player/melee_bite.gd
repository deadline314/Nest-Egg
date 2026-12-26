class_name MeleeBite
extends RefCounted
## 刺中之後武器插在誰身上、停在哪裡（NE-677）。只管畫面：有沒有打到、多少傷害照原本的位置算完了才來問這裡。
## 刺中一個人：尖端停在他身體表面往裡面一點。一次刺中兩個人：穿過前一個，停在最後一個身上。

## 招式的 impact_fx 是這一種才會插在身上（砍的刀是劃過去）。
const STYLE := "pierce"
## 尖端進到身體裡多深（世界像素）。
const DEPTH := 7.0
## 被裝甲擋下時只碰到表面。
const DEPTH_BLOCKED := 0.5
## 從握把往後退這麼多開始找身體表面：貼得很近時握把已經在身體的範圍裡。
const LOOK_BACK := 18.0
## 尖端離開身體、或招式結束這麼久之後就不再算插著（秒）。
const LET_GO := 0.12
## 退開的距離每秒收回多少：身體倒下、讓開時武器不會一格彈出去。
const RETURN_SPEED := 320.0
## 最多退武器前段的幾成；貼得更近時剩下的藏在身體後面，手才不會被擠到背後去。
const BACK_MOST := 0.7

## 尖端比原本的位置退多少。
var back := 0.0
## 從握把往尖端多遠開始排到身體後面；INF＝整把都在前面。
var enters := INF
## 從握把往尖端多遠是該停的地方；再過去的不畫（貼得很近、手已經退到底時）。
var stop := INF
## 伸進去的那一截要排在哪一層（最後面那個人的後面）。
var z := 0

var _bodies: Array[Hurtbox] = []
var _depths: PackedFloat32Array = []
var _left := 0.0


## 刺到一個人；blocked＝被他的裝甲擋下。
func take(body: Hurtbox, blocked := false) -> void:
	if body == null:
		return
	if not _bodies.has(body):
		_bodies.append(body)
		_depths.append(0.0)
	_depths[_bodies.find(body)] = DEPTH_BLOCKED if blocked else DEPTH
	_left = LET_GO


## 武器已經往別的方向揮（連段的下一招）：不再算插著，退開的那一段照 RETURN_SPEED 收回來。
func let_go() -> void:
	_bodies.clear()
	_depths.clear()


func clear() -> void:
	_bodies.clear()
	_depths.clear()
	back = 0.0
	enters = INF
	stop = INF


func is_in_body() -> bool:
	return enters < INF


## 每個物理影格判定完之後算一次。grip 是握把、along 是尖端方向、tip 是握把到尖端多長；holding＝這一招還在演。
func tick(delta: float, grip: Vector2, along: Vector2, tip: float, holding: bool) -> void:
	enters = INF
	stop = -INF
	if not _bodies.is_empty():
		if not holding:
			_left -= delta
		if _left <= 0.0:
			_bodies.clear()
			_depths.clear()
	z = 1 << 30
	for i in range(_bodies.size() - 1, -1, -1):
		var found: Variant = _bodies[i]
		if not is_instance_valid(found) or not (found as Hurtbox).enabled:
			_bodies.remove_at(i)
			_depths.remove_at(i)
			continue
		var body: Hurtbox = found
		var at := surface(body, grip, along, tip)
		if at == INF:
			continue
		enters = minf(enters, at)
		stop = maxf(stop, at + _depths[i])
		z = mini(z, _layer_behind(body))
	var wanted := clampf(tip - stop, 0.0, tip * BACK_MOST) if is_in_body() else 0.0
	back = wanted if wanted > back else move_toward(back, wanted, RETURN_SPEED * delta)


## 沿著武器往前，離握把多遠碰到這個身體；碰不到是 INF。
static func surface(body: Hurtbox, grip: Vector2, along: Vector2, tip: float) -> float:
	var from := grip - along * LOOK_BACK
	var motion := along * (LOOK_BACK + tip)
	if body.outline != null:
		var part := body.outline.enter(from, motion, 0.0, true)  # 手和槍擋在前面時不算，刀要刺到身體
		if part < 0.0:
			return INF
		if part > 0.001:
			return part * motion.length() - LOOK_BACK
	# 沒有外形，或是甩開的衣襬、彈袋剛好蓋到手後面、量不出從哪裡進去：照身體的框算
	var entry := body.entry_point(from, along)
	var far := (entry - from).dot(along)
	return far - LOOK_BACK if far <= motion.length() and absf((entry - from).cross(along)) < 1.0 else INF


## 這個人所有零件的後面一層。
static func _layer_behind(body: Hurtbox) -> int:
	var node: Node = body
	var layer := 0
	while node != null:
		if node is CanvasItem:
			layer += (node as CanvasItem).z_index
			if not (node as CanvasItem).z_as_relative:
				break
		node = node.get_parent()
	return maxi(layer + WorldLayers.CHARACTER_MIN_Z - 1, RenderingServer.CANVAS_ITEM_Z_MIN)
