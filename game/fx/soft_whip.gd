class_name SoftWhip
extends RefCounted
## 永遠是軟的鞭身（NE-276）：一串節點，用 Verlet 積分加距離限制模擬，從拿出來到收起來只有這一種狀態。
##
## 握把那一端釘在握把的出線口，靠近握把的一小段順著握把的方向出去；其餘的節點受重力、阻力、相鄰節距離與三點材料彎曲的限制。
## 出招不換模擬方式：呼叫端給一個「鞭梢的目標點」與拉力（0～1），鞭梢與它前面兩節被有限地拉過去，
## 整條鞭身由繩子自己帶動——所以看得到彎從握把往鞭梢傳，鞭梢到位後帶著慣性落下。沒有任何一格是排出來的。
## 鞭身的長度可以連續變化（單分子線從握把放出、收回）；呼叫端讓它比要打的距離長一點，到位時中段仍有弧度。
## 參考：GDNative Ropesim 的「把手」（只控制繩子的一部分，其餘照樣模擬）；Indiana Jones and the Great Circle 的鞭子
## （模擬與動畫一起用）。整理在 design/14-combat-variety/MELEE_MODULE.md。
## 節點陣列預先配置，每影格不產生新物件。

const NODES := 20
const FREE_ITERATIONS := 2
const PULLED_ITERATIONS := 4
## 三點材料彎曲的自然頻率；臨界阻尼使用既有 Verlet 前後位置。
const BEND_HERTZ := 6.0
const BEND_PROJECTION_DAMPING := 0.85
const SUBSTEPS := 2
const GRAVITY := 460.0
## 每秒保留的速度比例（空氣阻力）：越小越快靜下來。被拉著甩的時候阻力小，放開之後阻力大（收招後不會甩著繞好幾圈）。
const KEEP_PER_SECOND := 0.12
const KEEP_PER_SECOND_FREE := 0.001
## 出線口那一小段順著握把方向的程度（0～1）。
const HANDLE_STIFFNESS := 0.6
## 放線與收線的速度（像素／秒）。
const REEL_OUT := 900.0
const REEL_IN := 150.0
## 鞭梢前面幾節跟著被拉（越靠握把拉得越少）。
const PULL_FALLOFF: PackedFloat32Array = [1.0, 0.5, 0.2]
## 握把到鞭梢的直線距離最多是鞭身長度的幾成：被拉緊時線會再放出來一點，所以鞭身永遠留著弧度、不會繃成一把尺。
const MAX_TAUT := 0.965
## 線最多放到呼叫端要求長度的幾倍。
const MAX_PAYOUT := 1.2
## 相鄰兩節一左一右都折超過這麼多就算鋸齒，每個子步拉回多少（再多就連甩出去的 S 形波也拉平了）。
const KINK_TURN := 0.2
const KINK_EASE := 0.6
const ZIGZAG_TURN := 0.4
const ROOT_WIDTH := 0.95
const TIP_WIDTH := 0.5  ## 再細就不到一個螢幕像素，線會斷
const INK := Color(0.05, 0.03, 0.08, 0.4)
const INK_WIDTH := 0.4  # 描邊比鞭身寬多少（兩側合計）
## 轉圈格擋時留下的殘影：前幾格的鞭身各畫一次，越舊越淡，看起來才是一圈而不是一條彎線。
const GHOSTS := 5
const GHOST_ALPHA := 0.3
const BODY_DARKEN := 0.45  # 鞭身比武器色暗多少，只讓中間那條細線亮

## 節點不會低於這條線（世界座標 y）：鞭子拖在地上，不鑽進地板。
## 直線距離最多是鞭長的幾成；捲住東西往回拉時繃得更直（MeleeHeld）。
var max_taut := MAX_TAUT
var floor_y := INF

var _pos := PackedVector2Array()
var _prev := PackedVector2Array()
## 上一個物理影格結束時的位置（畫的時候插補用）。
var _shown_from := PackedVector2Array()
var _prediction := PackedVector2Array()
## step 內是每個三點彎曲約束的子步累積修正量；draw 會完整重寫為畫布座標。
var _points := PackedVector2Array()
var _length := 0.0
var _laid := false
var _ghosts: Array[PackedVector2Array] = []
var _ghost_next := 0
var _ghost_count := 0


func _init() -> void:
	_pos.resize(NODES)
	_prev.resize(NODES)
	_shown_from.resize(NODES)
	_prediction.resize(NODES)
	_points.resize(NODES)
	for i in GHOSTS:
		var ghost := PackedVector2Array()
		ghost.resize(NODES)
		_ghosts.append(ghost)


func is_laid() -> bool:
	return _laid


## 收起來（換掉武器）：下次拿出來重新垂好，不從舊位置彈過來。
func clear() -> void:
	_laid = false
	_ghost_count = 0


## 每個物理影格在 step 之前呼叫：spinning 時記下現在的樣子當殘影，停下來就一格少一條。
func smear(spinning: bool) -> void:
	if not spinning or not _laid:
		_ghost_count = maxi(0, _ghost_count - 1)
		return
	for i in NODES:
		_ghosts[_ghost_next][i] = _pos[i]
	_ghost_next = (_ghost_next + 1) % GHOSTS
	_ghost_count = mini(_ghost_count + 1, GHOSTS)


func length() -> float:
	return _length


func tip() -> Vector2:
	return _pos[NODES - 1]


func node(index: int) -> Vector2:
	return _pos[clampi(index, 0, NODES - 1)]


## 握把到鞭梢的直線距離 ÷ 鞭身長度：1.0 就是一把尺。
func straightness() -> float:
	return _pos[0].distance_to(_pos[NODES - 1]) / maxf(0.001, _length)


## 鞭身折成鋸齒的地方有幾處：相鄰兩個彎都很急、方向又相反（0 就是順的）。
func zigzags() -> int:
	var count := 0
	var last := 0.0
	for i in range(1, NODES - 1):
		var turn := (_pos[i] - _pos[i - 1]).angle_to(_pos[i + 1] - _pos[i])
		if absf(turn) > ZIGZAG_TURN and absf(last) > ZIGZAG_TURN and signf(turn) != signf(last):
			count += 1
		last = turn
	return count


## 每個物理影格呼叫一次。root 出線口（世界座標）、handle_dir 握把的方向、length_target 鞭身現在該多長、
## tip_target 與 pull 是鞭梢的目標點與拉力（pull 為 0 就是完全自由）。
func step(delta: float, root: Vector2, handle_dir: Vector2, length_target: float, tip_target: Vector2, pull: float, drag := 0.0) -> void:
	if not _laid:
		_lay(root, length_target)
	for i in NODES:
		_shown_from[i] = _pos[i]
	_length = move_toward(_length, length_target, delta * (REEL_OUT if length_target > _length else REEL_IN))
	var segment := _length / float(NODES - 1)
	var dt := delta / float(SUBSTEPS)
	var gravity_step := Vector2(0.0, GRAVITY * dt * dt)
	var pulled := pull > 0.0
	var keep := pow(KEEP_PER_SECOND if pulled else KEEP_PER_SECOND_FREE, dt) * (1.0 - drag)  # drag：甩直之後吃掉慣性，鞭身停在打到的地方
	var bend := not pulled and dt > 0.0
	var iterations := PULLED_ITERATIONS if pulled else FREE_ITERATIONS
	var frequency_step := TAU * BEND_HERTZ * dt
	var damping := 2.0 / frequency_step if bend else 0.0
	var softness := 1.0 / (frequency_step * frequency_step) if bend else 0.0
	for sub in SUBSTEPS:
		for i in range(1, NODES):
			var here := _pos[i]
			_pos[i] = here + (here - _prev[i]) * keep + gravity_step
			_prev[i] = here
			if bend:
				_prediction[i] = _pos[i]
		_prev[0] = _pos[0]
		_pos[0] = root
		# 出線口那一節順著握把出去（線是從握把裡放出來的，不會一出來就折）。
		_pos[1] = _pos[1].lerp(root + handle_dir * segment, HANDLE_STIFFNESS)
		if pulled:
			for k in PULL_FALLOFF.size():
				var index := NODES - 1 - k
				var goal := tip_target + (root - tip_target).normalized() * segment * float(k)
				_pos[index] = _pos[index].lerp(goal, clampf(pull * PULL_FALLOFF[k], 0.0, 0.9))
		# 被拉緊了：線再放出來一點（放到上限還是太緊，就把鞭梢往回收），鞭身保有弧度。
		var chord := _pos[0].distance_to(_pos[NODES - 1])
		if chord > _length * max_taut:
			_length = minf(chord / max_taut, maxf(_length, length_target * MAX_PAYOUT))
			segment = _length / float(NODES - 1)
		# 累積量只在當前子步有效，重用既有繪圖緩衝，不增加持續狀態。
		if bend:
			_points.fill(Vector2.ZERO)
		for iteration in iterations:
			# 端點距離上限和材料／段長一起求解，避免最後孤立壓短末節。
			var cap_chord := _pos[0].distance_to(_pos[NODES - 1])
			if cap_chord > _length * max_taut:
				_pos[NODES - 1] = _pos[0] + (_pos[NODES - 1] - _pos[0]) * (_length * max_taut / cap_chord)
			# 拉力保持起甩的傳波，放手後由材料彎曲約束卸掉摺角。
			if bend:
				_solve_bend(damping, softness)
			_pos[0] = root
			for i in range(1, NODES):
				var a := _pos[i - 1]
				var b := _pos[i]
				var gap := b - a
				var distance := gap.length()
				if distance < 0.0001:
					continue
				var fix := gap * ((distance - segment) / distance)
				if i == 1:
					_pos[i] = b - fix
				else:
					var half_fix := fix * 0.5
					_pos[i - 1] = a + half_fix
					_pos[i] = b - half_fix
			for i in range(1, NODES):
				if _pos[i].y > floor_y:
					_pos[i].y = floor_y
		# 被拉著時沒有材料彎曲，線突然放長會折成鋸齒：把來回折的地方拉直；同一個方向的彎（甩出去的波）不動。
		if pulled:
			var last := 0.0
			for i in range(1, NODES - 1):
				var turn := (_pos[i] - _pos[i - 1]).cross(_pos[i + 1] - _pos[i]) / (segment * segment)
				if turn * last < 0.0 and minf(absf(turn), absf(last)) > KINK_TURN:
					_pos[i] = _pos[i].lerp((_pos[i - 1] + _pos[i + 1]) * 0.5, KINK_EASE)
				last = turn
		# 有目標時先從鞭梢往握把修一遍（鞭梢盡量留在被拉到的地方），
		if pulled:
			for i in range(NODES - 2, 0, -1):
				var toward := _pos[i + 1]
				var back := _pos[i] - toward
				var span := back.length()
				if span > segment and span > 0.0001:
					_pos[i] = toward + back * (segment / span)
		# 最後從握把往鞭梢逐節把距離修到剛好一節：鞭身不會被拉長。
		for i in range(1, NODES):
			var from := _pos[i - 1]
			var gap := _pos[i] - from
			var distance := gap.length()
			if distance > segment and distance > 0.0001:
				_pos[i] = from + gap * (segment / distance)
		# 位置修正只少量回饋到速度，讓鬆弛的鞭身靜置後不再彈跳。
		if bend:
			for i in range(1, NODES):
				_prev[i] += (_pos[i] - _prediction[i]) * BEND_PROJECTION_DAMPING


## 三點高度的 XPBD 臨界阻尼投影；累積修正避免迭代次數改變材料硬度。
func _solve_bend(damping: float, softness: float) -> void:
	var denominator := 1.0 + damping + softness
	for j in range(1, NODES - 1):
		var a := _pos[j - 1]
		var b := _pos[j]
		var c := _pos[j + 1]
		var height := b - (a + c) * 0.5
		var old_height := _prev[j] - (_prev[j - 1] + _prev[j + 1]) * 0.5
		var weight := 0.0 if j == 1 else 1.0
		var inverse_mass := 1.25 + weight * 0.25
		var impulse := -(height + _points[j] * (inverse_mass * softness) + (height - old_height) * damping) / (inverse_mass * denominator)
		_points[j] += impulse
		_pos[j - 1] = a - impulse * (weight * 0.5)
		_pos[j] = b + impulse
		_pos[j + 1] = c - impulse * 0.5


## 畫在 CanvasItem 上（節點是世界座標，to_local 把它換到畫布自己的座標）：淡淡的深色邊、壓暗的鞭身由粗到細、中間一條亮線。
func draw(canvas: CanvasItem, to_local: Transform2D, tint: Color, glow: float, fraction := 1.0) -> void:
	if not _laid:
		return
	if fraction >= 1.0:
		# 命中頓幀時已經畫到這一步的終點；恢復後從這裡接著走，不退回上一步的位置。
		for i in NODES:
			_shown_from[i] = _pos[i]
	for i in NODES:
		_points[i] = to_local * _shown_from[i].lerp(_pos[i], fraction)
	var body := LightKit.glow(tint.darkened(BODY_DARKEN), glow)
	if _ghost_count > 0:
		canvas.draw_set_transform_matrix(to_local)
		for age in _ghost_count:
			var ghost := _ghosts[posmod(_ghost_next - 1 - age, GHOSTS)]
			canvas.draw_polyline(ghost, Color(tint, GHOST_ALPHA * (1.0 - float(age) / float(GHOSTS))), ROOT_WIDTH)
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	# 芯只比鞭身亮一點：鞭身會甩過頭頂，芯太白會被算成頭髮過曝。
	var core := LightKit.glow(tint.lerp(Color.WHITE, 0.3), glow)
	for i in range(1, NODES):
		var t := float(i) / float(NODES - 1)
		var width := lerpf(ROOT_WIDTH, TIP_WIDTH, t)
		canvas.draw_line(_points[i - 1], _points[i], INK, width + INK_WIDTH)
	for i in range(1, NODES):
		var t := float(i) / float(NODES - 1)
		var width := lerpf(ROOT_WIDTH, TIP_WIDTH, t)
		canvas.draw_line(_points[i - 1], _points[i], body, width)
		canvas.draw_line(_points[i - 1], _points[i], core, maxf(TIP_WIDTH, width * 0.35))


## 第一次拿出來：從出線口垂直垂下（太長的部分攤在地上）。
func _lay(root: Vector2, rope_length: float) -> void:
	_length = rope_length
	var segment := _length / float(NODES - 1)
	for i in NODES:
		var y := minf(root.y + segment * float(i), floor_y)
		_pos[i] = Vector2(root.x + (0.02 * float(i) if y >= floor_y else 0.0), y)
		_prev[i] = _pos[i]
	_laid = true
