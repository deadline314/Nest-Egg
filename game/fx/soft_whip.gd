class_name SoftWhip
extends RefCounted
## 永遠是軟的鞭身（NE-276）：一串節點，用 Verlet 積分加距離限制模擬，從拿出來到收起來只有這一種狀態。
##
## 握把那一端釘在握把的出線口，靠近握把的一小段順著握把的方向出去；其餘的節點受重力、阻力、相鄰節距離與三點材料彎曲的限制。
## 出招不換模擬方式：呼叫端給一個「鞭梢的目標點」與拉力（0～1），鞭梢與它前面兩節被有限地拉過去，
## 整條鞭身由繩子自己帶動——所以看得到彎從握把往鞭梢傳，鞭梢到位後帶著慣性落下。沒有任何一格是排出來的。
## 鞭身的長度是固定的（NE-653）：只有拿出來的那一下從握把放出來；打得到多遠靠踏步、伸手和把鞭子甩直，不靠放線。
## 模擬的節點不直接拿來畫：每一步把整條的走向磨順、照固定的節距重新排一次（_shape_up），所以每一格都等長、沒有尖角，
## 離握把越近越順著握把的方向。判定、鞭梢、畫面用的都是排好的這一條。
## 參考：GDNative Ropesim 的「把手」（只控制繩子的一部分，其餘照樣模擬）；Indiana Jones and the Great Circle 的鞭子
## （模擬與動畫一起用）。整理在 design/14-combat-variety/MELEE_MODULE.md。
## 節點陣列預先配置，每影格不產生新物件。

const NODES := 28
const FREE_ITERATIONS := 2
const PULLED_ITERATIONS := 4
## 三點材料彎曲的自然頻率；臨界阻尼使用既有 Verlet 前後位置。
const BEND_HERTZ := 6.0
const BEND_PROJECTION_DAMPING := 0.85
const SUBSTEPS := 2
const GRAVITY := 800.0
## 每秒保留的速度比例（空氣阻力）：越小越快靜下來。被拉著甩的時候阻力小，放開之後阻力大（收招後不會甩著繞好幾圈）。
const KEEP_PER_SECOND := 0.12
const KEEP_PER_SECOND_FREE := 0.001
## 從出線口數起，每一節順著握把方向的程度（0～1）：根部硬、越往鞭梢越軟。
const HANDLE_GRIP: PackedFloat32Array = [0.92, 0.74, 0.54, 0.36, 0.22, 0.12, 0.05]
## 拿出來時從握把放線的速度（像素／秒）與一開始露出來的長度。
const REEL_OUT := 260.0
const LAID_LENGTH := 10.0
## 鞭梢前面幾節跟著被拉（越靠握把拉得越少）。
const PULL_FALLOFF: PackedFloat32Array = [1.0, 0.5, 0.2]
## 握把到鞭梢的直線距離最多是鞭身長度的幾成。
const MAX_TAUT := 0.985
## 走向磨順幾次；碰到地面時照這個半徑彎過去，不折一個角。
const SMOOTHING := 4
const FLOOR_BEND := 11.0
const FLOOR_ROOM := 0.4
const ON_FLOOR := 1.0
const FOLD := 2.4  # 轉這麼多就是躺在地上往回疊（往鏡頭那邊繞過來），不算尖角
const SAG := 0.12
const SLACKEST := 1.0  # 目標近的時候彎度最多放大幾倍來縮短距離
const EITHER_WAY := 1.6  # 轉超過這麼多才算「折回頭」
const LOOSE_TURN := 0.5  # 沒在甩的時候每一節一格最多轉幾弧度
const FLIPS := 2  # 躺在地上的一格最多幾節翻到另一邊
const LYING := 2.0  # 兩端離地都在這麼多像素以內的那一節就是躺著
const TURNED := 0.8  # 躺著的那一節要往反方向伸到一節的這個比例，才算真的翻面
const PIN_NEAR := 0.6
## 每一步模擬的節點往排好的樣子靠近多少：繩子自己就不會留著折痕。
const SETTLE := 0.25
const TIGHTEST := 0.36  # 相鄰兩節最多彎幾弧度：再小的圈看起來像打結
const FLOOR_KEEP := 0.7  # 拖在地上的部分每個子步保留多少橫向速度
## 每一節之間畫的時候再細分幾段；邊緣淡出的寬度（約 1080p 的一個像素），斜線才沒有鋸齒。
const CURVE_STEPS := 4
const FEATHER := 0.3
## 相鄰兩節一左一右都折超過這麼多就算鋸齒，每個子步拉回多少（再多就連甩出去的 S 形波也拉平了）。
const KINK_TURN := 0.2
const KINK_EASE := 0.6
const SHARP_FROM := 0.12
const SHARPEST := 1.8
const ZIGZAG_TURN := 0.4
const ROOT_WIDTH := 0.95
const TIP_WIDTH := 0.4
const INK := Color(0.05, 0.03, 0.08, 0.4)
const INK_WIDTH := 0.4  # 描邊比鞭身寬多少（兩側合計）
## 轉圈格擋時留下的殘影：前幾格的鞭身各畫一次，越舊越淡，看起來才是一圈而不是一條彎線。
const GHOSTS := 5
const GHOST_ALPHA := 0.3
const BODY_DARKEN := 0.45  # 鞭身比武器色暗多少，只讓中間那條細線亮

## 節點不會低於這條線（世界座標 y）：鞭子拖在地上，不鑽進地板。
var floor_y := INF

var _pos := PackedVector2Array()
var _prev := PackedVector2Array()
## 上一個物理影格結束時的位置（畫的時候插補用）。
var _shown_from := PackedVector2Array()
var _prediction := PackedVector2Array()
## step 內是每個三點彎曲約束的子步累積修正量；draw 會完整重寫為畫布座標。
var _points := PackedVector2Array()
## 排好的鞭身：每一節的走向（累加，不繞回）、節點，以及上一格的走向與根部（畫的時候插補用）。
var _angles := PackedFloat32Array()
var _shape := PackedVector2Array()
var _angles_from := PackedFloat32Array()
var _segment_from := 0.0
var _lying := PackedFloat32Array()
## 捲住東西時，釘在那裡的是第幾個節點（後面的是垂下來的尾巴）；沒有捲住是最後一個。
var _held := NODES - 1
var _curve := PackedVector2Array()
var _strip := PackedVector2Array()
var _tints := PackedColorArray()
var _faces := PackedInt32Array()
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
	_shape.resize(NODES)
	_angles.resize(NODES - 1)
	_angles_from.resize(NODES - 1)
	_lying.resize(NODES - 1)
	var rows := (NODES - 1) * CURVE_STEPS + 1
	_curve.resize(rows)
	_strip.resize(rows * 4)
	_tints.resize(rows * 4)
	for row in rows - 1:
		for lane in 3:
			var at := row * 4 + lane
			_faces.append_array([at, at + 1, at + 4, at + 1, at + 5, at + 4])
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
		_ghosts[_ghost_next][i] = _shape[i]
	_ghost_next = (_ghost_next + 1) % GHOSTS
	_ghost_count = mini(_ghost_count + 1, GHOSTS)


func length() -> float:
	return _length


func tip() -> Vector2:
	return _shape[NODES - 1]


func node(index: int) -> Vector2:
	return _shape[clampi(index, 0, NODES - 1)]


## 捲住的地方離手太遠，繩子拉直了也不夠長。
func falls_short(of: Vector2) -> bool:
	return _pos[0].distance_to(of) > _length * float(_held) / float(NODES - 1) * 0.99


## 捲住東西的那一點；沒有捲住就是鞭梢。
func held_point() -> Vector2:
	return _shape[_held]


## 最急的一個彎是附近幾個彎平均的幾倍；差不多直的地方不算（NE-653：不能有尖角）。
func sharpest() -> float:
	var worst := 0.0
	for i in range(1, NODES - 1):
		var turn := absf(_angles[i] - _angles[i - 1])
		if turn >= SHARP_FROM and turn < FOLD:
			worst = maxf(worst, _sharpness(i))
	return worst


## 握把到鞭梢的直線距離 ÷ 鞭身長度：1.0 就是一把尺。
func straightness() -> float:
	return _shape[0].distance_to(_shape[NODES - 1]) / maxf(0.001, _length)


## 鞭身折成鋸齒的地方有幾處：相鄰兩個彎都很急、方向又相反（0 就是順的）。
func zigzags() -> int:
	var count := 0
	var last := 0.0
	for i in range(1, NODES - 1):
		var turn := (_shape[i] - _shape[i - 1]).angle_to(_shape[i + 1] - _shape[i])
		if absf(turn) > ZIGZAG_TURN and absf(last) > ZIGZAG_TURN and signf(turn) != signf(last):
			count += 1
		last = turn
	return count


## 每個物理影格呼叫一次。root 出線口（世界座標）、handle_dir 握把的方向、full_length 整條鞭子多長、
## tip_target 與 pull 是鞭梢的目標點與拉力（pull 為 0 就是完全自由）。
## wrapped：鞭子捲在 tip_target 上。只用得到夠長的那一段，剩下的是捲完垂下來的尾巴。
func step(delta: float, root: Vector2, handle_dir: Vector2, full_length: float, tip_target: Vector2, pull: float, drag := 0.0, wrapped := false) -> void:
	if not _laid:
		_lay(root, minf(LAID_LENGTH, full_length), handle_dir)
	_shown_from[0] = _shape[0]
	_segment_from = _length / float(NODES - 1)
	for i in NODES - 1:
		_angles_from[i] = _angles[i]
	_length = minf(full_length, _length + delta * REEL_OUT)
	_held = NODES - 1
	if wrapped:
		_held = clampi(ceili(root.distance_to(tip_target) / (MAX_TAUT * _length) * float(NODES - 1)), HANDLE_GRIP.size(), NODES - 1)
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
			var speed := (here - _prev[i]) * keep
			if here.y >= floor_y - 0.05:
				speed.x *= FLOOR_KEEP
			_pos[i] = here + speed + gravity_step
			_prev[i] = here
			if bend:
				_prediction[i] = _pos[i]
		_prev[0] = _pos[0]
		_pos[0] = root
		# 靠近出線口的幾節順著握把出去，越遠越自由。
		for i in range(1, HANDLE_GRIP.size() + 1):
			_pos[i] = _pos[i].lerp(_pos[i - 1] + handle_dir * segment, HANDLE_GRIP[i - 1] * 0.7)
		if pulled:
			for k in PULL_FALLOFF.size():
				var index := _held - k
				var goal := tip_target + (root - tip_target).normalized() * segment * float(k)
				_pos[index] = _pos[index].lerp(goal, clampf(pull * PULL_FALLOFF[k], 0.0, 0.9))
		# 累積量只在當前子步有效，重用既有繪圖緩衝，不增加持續狀態。
		if bend:
			_points.fill(Vector2.ZERO)
		for iteration in iterations:
			# 端點距離上限和材料／段長一起求解，避免最後孤立壓短末節。
			var cap_chord := _pos[0].distance_to(_pos[NODES - 1])
			if cap_chord > _length * MAX_TAUT:
				_pos[NODES - 1] = _pos[0] + (_pos[NODES - 1] - _pos[0]) * (_length * MAX_TAUT / cap_chord)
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
			for i in range(_held - 1, 0, -1):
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
	_shape_up(handle_dir, tip_target if wrapped else _pos[NODES - 1], pulled, wrapped)
	for i in range(1, NODES):
		var shift := (_shape[i] - _pos[i]) * SETTLE
		_pos[i] += shift
		_prev[i] += shift


## 把模擬完的節點排成要畫的那一條：走向磨順、釘住的那一點對準 goal、碰到地面順著彎過去；每一節一樣長。
func _shape_up(handle_dir: Vector2, goal: Vector2, pulled: bool, pinned: bool) -> void:
	var last := NODES - 2
	var edge := _pos[1] - _pos[0]
	_angles[0] = edge.angle() if edge.length_squared() > 0.0001 else handle_dir.angle()
	_angles[0] = _angles_from[0] + wrapf(_angles[0] - _angles_from[0], -PI, PI)
	for i in range(1, NODES - 1):
		var next := _pos[i + 1] - _pos[i]
		var turn := edge.angle_to(next) if next.length_squared() > 0.0001 else 0.0
		_angles[i] = _wind(i, _angles[i - 1], turn)
		if pulled and not pinned and absf(turn) > EITHER_WAY:  # 疊著的地方被甩開：往不會繞成圈的那一邊攤
			var other := _angles[i - 1] + turn - signf(turn) * TAU
			_angles[i] = _angles[i - 1] + turn
			if absf(other - _angles[0]) < absf(_angles[i] - _angles[0]):
				_angles[i] = other
		edge = next if next.length_squared() > 0.0001 else edge
	var handle := _angles[0] + wrapf(handle_dir.angle() - _angles[0], -PI, PI)
	for i in HANDLE_GRIP.size():
		_angles[i] = lerpf(_angles[i], handle, HANDLE_GRIP[i])
	for pass_index in SMOOTHING:
		var before := _angles[0]
		for i in range(1, last):
			var here := _angles[i]
			_angles[i] = (before + here * 2.0 + _angles[i + 1]) * 0.25
			before = here
		_angles[last] = (before + _angles[last]) * 0.5
	if not pulled:
		for i in NODES - 1:
			_angles[i] = clampf(_angles[i], _angles_from[i] - LOOSE_TURN, _angles_from[i] + LOOSE_TURN)
	_find_lying(pulled)
	if pulled:
		_reach(goal, pinned)
	if pinned:
		_hang_tail()
	_lay_on_floor(pulled)
	if not pinned:
		return
	# 捲住東西的時候那一點不能鬆脫：貼地、展平把它推開了就再對準；還對不上（原本纏成一團）就改成兩點之間一條垂下的弧。
	for attempt in 4:
		if _shape[_held].distance_to(goal) < PIN_NEAR:
			return
		if attempt == 2:
			_angles.fill((goal - _pos[0]).angle())
		_reach(goal, true)
		_hang_tail()
		_lay_on_floor(pulled)
	if _shape[_held].distance_to(goal) >= PIN_NEAR:  # 最後差的那一點直接對準，不再管貼地
		_reach(goal, true)
		_place()


## 第 i 節從 last 轉 turn 之後的走向。幾乎整個折回頭時往哪邊彎都說得通，沿用上一格彎的那一邊，不然會每格左右翻。
func _wind(i: int, last: float, turn: float) -> float:
	var other := turn - signf(turn) * TAU
	if absf(turn) > EITHER_WAY and absf(last + other - _angles_from[i]) < absf(last + turn - _angles_from[i]):
		return last + other
	return last + turn


## 哪幾節躺在地上、往哪邊（1 右、-1 左、0 沒躺著）。擠成一團的地方方向只是雜訊，沿用上一格，不然鞭梢會在地上左右跳。
func _find_lying(pulled: bool) -> void:
	var segment := _length / float(NODES - 1)
	var flips := FLIPS
	for i in range(NODES - 2, -1, -1):  # 從鞭梢開始翻，折回的地方一節一節往前挪
		if pulled or minf(_pos[i].y, _pos[i + 1].y) < floor_y - LYING:
			_lying[i] = 0.0
			continue
		var along := _pos[i + 1].x - _pos[i].x
		var before := cos(_angles_from[i])
		_lying[i] = signf(before) if absf(along) < segment * TURNED and absf(before) > 0.7 else (1.0 if along >= 0.0 else -1.0)
		if absf(before) > 0.7 and _lying[i] * before < 0.0:
			flips -= 1
			if flips < 0:
				_lying[i] = signf(before)


## 讓釘住的那一點落在 goal 上：整條一起彎多一點或少一點來湊距離，再慢慢轉過去（握把那端幾乎不動）。
func _reach(goal: Vector2, pinned: bool) -> void:
	var way := goal - _pos[0]
	var far := minf(way.length() / (_length / float(NODES - 1)), _held * (0.999 if pinned else MAX_TAUT))  # 捲著人被扯到底就是一直線，不能鬆脫
	if far < 1.0:
		return
	for attempt in 3:
		var chord := _chord(1.0, 0.0).angle()
		# 差不多直的時候沒有彎可以放大，給一點往下垂的弧度。
		var sag := SAG * (1.0 if cos(chord) >= 0.0 else -1.0)
		var low := 0.0
		var high := 4.0
		if _chord(1.0, sag).length() > far:
			if not pinned:
				high = SLACKEST  # 目標比較近就讓它鬆著，不為了湊距離捲成一圈
			low = 1.0
		else:
			high = 1.0
		for halving in 9:
			var middle := (low + high) * 0.5
			if _chord(middle, sag).length() > far:
				low = middle
			else:
				high = middle
		var bend := (low + high) * 0.5
		for i in NODES - 1:
			var t := float(i) / float(_held)
			_angles[i] = chord + (_angles[i] - chord + sag * (1.0 - 2.0 * minf(t, 1.0))) * bend
		var turn := _chord(1.0, 0.0).angle_to(way)
		for i in NODES - 1:
			_angles[i] += turn * smoothstep(-0.05, 0.35, float(i) / float(_held))


## 捲完剩下的那一截順著捲住的地方垂下來。
func _hang_tail() -> void:
	for i in range(_held, NODES - 1):
		var last := _angles[i - 1]
		_angles[i] = last + clampf(wrapf(PI * 0.5 - last, -PI, PI), -TIGHTEST, TIGHTEST) * minf(1.0, (i - _held + 1) * 0.4)


## 把每一節相對於「握把到釘住那一點」的偏角乘上 bend、再加上垂下的弧度，這一段的起點到終點是多少節（向量）。
func _chord(bend: float, sag: float) -> Vector2:
	var middle := 0.0
	if bend != 1.0 or sag != 0.0:
		middle = _chord(1.0, 0.0).angle()
	var total := Vector2.ZERO
	for i in _held:
		total += Vector2.from_angle(middle + (_angles[i] - middle + sag * (1.0 - 2.0 * float(i) / float(_held))) * bend)
	return total


## 由根部往外排出節點。往下走的那幾節照離地的高度慢慢放平，剛好貼著地面；躺在地上的部分可以往回疊；正被甩的時候（pulled）改從上面繞一個彎。
func _lay_on_floor(pulled: bool) -> void:
	var segment := _length / float(NODES - 1)
	var last := _angles[0]
	_shape[0] = _pos[0]
	for i in NODES - 1:
		var angle := _angles[i]
		var side := 1.0 if cos(last) >= 0.0 else -1.0
		var height := maxf(0.0, floor_y - FLOOR_ROOM - _shape[i].y)
		if _lying[i] != 0.0:
			if height < ON_FLOOR:  # 躺著的那幾節就是平的；往回疊的話一律往下折
				last = _wind(i, last, wrapf((0.0 if _lying[i] > 0.0 else PI) - last, -PI, PI))
				_angles[i] = last
				_shape[i + 1] = _shape[i] + Vector2.from_angle(last) * segment
				continue
			if absf(cos(last)) < 0.3:
				side = _lying[i]
			angle = PI * 0.5  # 模擬裡已經躺平、畫的這條還沒到地面：先往下走完
		if i > 0 and _lying[i - 1] != 0.0:
			angle = _wind(i, last, wrapf(angle - last, -PI, PI))
		var steepest := minf(maxf(0.0, acos(clampf(1.0 - height / FLOOR_BEND, 0.0, 1.0)) - segment * 0.5 / FLOOR_BEND), asin(minf(1.0, height / segment)))
		if height < ON_FLOOR and absf(sin(last)) < 0.1 and cos(angle) * side < 0.0 and (angle - last) * side > 0.0:
			_angles[i] = last + PI * side  # 已經躺在地上：側面看就是沿著地面往回疊
			last = _angles[i]
			_shape[i + 1] = _shape[i] + Vector2.from_angle(last) * segment
			continue
		angle = last + clampf(angle - last, -TIGHTEST, TIGHTEST)
		if height < FLOOR_BEND and sin(angle) > sin(steepest):
			angle = last + wrapf((steepest if side > 0.0 else PI - steepest) - last, -PI, PI)
		_angles[i] = angle
		last = angle
		_shape[i + 1] = _shape[i] + Vector2.from_angle(angle) * segment
	_ease_corners()


## 貼地、折回頭的地方可能只剩一節在彎：把那一個彎分給前後兩節，直到不比附近急太多。
func _ease_corners() -> void:
	for attempt in 12:
		var eased := false
		for i in range(1, NODES - 1):
			var turn := _angles[i] - _angles[i - 1]
			if absf(turn) >= SHARP_FROM and absf(turn) < FOLD and _sharpness(i) > SHARPEST:
				_angles[i - 1] += turn * 0.12
				_angles[i] -= turn * 0.12
				eased = true
		if not eased:
			break
	_place()


## 照走向把節點排出來。
func _place() -> void:
	var segment := _length / float(NODES - 1)
	for i in NODES - 1:
		_shape[i + 1] = _shape[i] + Vector2.from_angle(_angles[i]) * segment


## 第 i 個彎是附近幾個彎平均的幾倍。
func _sharpness(i: int) -> float:
	var around := 0.0
	var from := maxi(1, i - 2)
	var to := mini(NODES - 2, i + 2)
	for j in range(from, to + 1):
		var turn := absf(_angles[j] - _angles[j - 1])
		around += turn if turn < FOLD else 0.0
	return absf(_angles[i] - _angles[i - 1]) * (to - from + 1) / maxf(around, 0.0001)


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


## 兩格之間的那一條（世界座標），放進 _points。插補的是走向，不是位置：位置直接插補的話，甩得快的時候整條會變短。
## 有任何一節轉得太多就整條直接到新的位置：只有幾節跳過去的話，接起來會折一下、鑽到地面下。
func between(fraction: float) -> PackedVector2Array:
	var spun := roundf((_angles_from[0] - _angles[0]) / TAU) * TAU
	var share := fraction
	for i in NODES - 1:
		if absf(_angles_from[i] - spun - _angles[i]) > FOLD:
			share = 1.0
			break
	var segment := lerpf(_segment_from, _length / float(NODES - 1), share)
	_points[0] = _shown_from[0].lerp(_shape[0], fraction)
	for i in NODES - 1:
		var at := _points[i] + Vector2.from_angle(lerpf(_angles_from[i] - spun, _angles[i], share)) * segment
		at.y = minf(at.y, maxf(floor_y, _points[i].y))
		_points[i + 1] = at
	return _points


## 畫在 CanvasItem 上（節點是世界座標，to_local 把它換到畫布自己的座標）：淡淡的深色邊、壓暗的鞭身由粗到細、中間一條亮線。
func draw(canvas: CanvasItem, to_local: Transform2D, tint: Color, glow: float, fraction := 1.0) -> void:
	if not _laid:
		return
	if fraction >= 1.0:
		# 命中頓幀時已經畫到這一步的終點；恢復後從這裡接著走，不退回上一步的位置。
		_shown_from[0] = _shape[0]
		_segment_from = _length / float(NODES - 1)
		for i in NODES - 1:
			_angles_from[i] = _angles[i]
	between(fraction)
	for i in NODES:
		_points[i] = to_local * _points[i]
	var body := LightKit.glow(tint.darkened(BODY_DARKEN), glow)
	if _ghost_count > 0:
		canvas.draw_set_transform_matrix(to_local)
		for age in _ghost_count:
			var ghost := _ghosts[posmod(_ghost_next - 1 - age, GHOSTS)]
			canvas.draw_polyline(ghost, Color(tint, GHOST_ALPHA * (1.0 - float(age) / float(GHOSTS))), ROOT_WIDTH)
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	for i in NODES - 1:
		var from := _points[maxi(i - 1, 0)]
		var to := _points[mini(i + 2, NODES - 1)]
		for k in CURVE_STEPS:
			_curve[i * CURVE_STEPS + k] = _points[i].cubic_interpolate(_points[i + 1], from, to, float(k) / CURVE_STEPS)
	_curve[_curve.size() - 1] = _points[NODES - 1]
	_draw_strip(canvas, 1.0, INK_WIDTH, INK)
	_draw_strip(canvas, 1.0, 0.0, body)
	# 芯只比鞭身亮一點：鞭身會甩過頭頂，芯太白會被算成頭髮過曝。
	_draw_strip(canvas, 0.35, 0.0, LightKit.glow(tint.lerp(Color.WHITE, 0.3), glow))


## 沿著曲線畫一條由粗到細的帶子，兩側淡出。
func _draw_strip(canvas: CanvasItem, share: float, extra: float, color: Color) -> void:
	var clear_color := Color(color, 0.0)
	var rows := _curve.size()
	for row in rows:
		var along := _curve[mini(row + 1, rows - 1)] - _curve[maxi(row - 1, 0)]
		var out := along.normalized().orthogonal()
		var half := (lerpf(ROOT_WIDTH, TIP_WIDTH, float(row) / float(rows - 1)) * share + extra) * 0.5
		var inner := maxf(half - FEATHER * 0.5, 0.02)
		var at := row * 4
		_strip[at] = _curve[row] - out * (inner + FEATHER)
		_strip[at + 1] = _curve[row] - out * inner
		_strip[at + 2] = _curve[row] + out * inner
		_strip[at + 3] = _curve[row] + out * (inner + FEATHER)
		_tints[at] = clear_color
		_tints[at + 1] = color
		_tints[at + 2] = color
		_tints[at + 3] = clear_color
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _faces, _strip, _tints)


## 第一次拿出來：只露出一小截，其餘的從握把放出來。
func _lay(root: Vector2, rope_length: float, handle_dir: Vector2) -> void:
	_length = rope_length
	for i in NODES:
		_pos[i] = root + handle_dir * _length * float(i) / float(NODES - 1)
		_prev[i] = _pos[i]
		_shape[i] = _pos[i]
	_angles.fill(handle_dir.angle())
	_laid = true
