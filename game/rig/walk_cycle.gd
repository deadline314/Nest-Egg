class_name WalkCycle
extends RefCounted
## 走路的一步（NE-585，純函式，不碰骨架）：腳跟著地 → 踩平 → 腳跟離地、以腳尖蹬 → 前擺。
## 舊的走路腳掌全程放平，腳踝要搆到步幅兩端只能把整個骨盆壓低，所以人物一直屈著兩膝走。
## 人的做法是讓腳掌滾動：前腳用腳跟、後腳用腳尖著地，腳踝被抬高，骨盆就不必下沉。
## 骨盆在腳正好踩在身體下面的那一刻最高，支撐腿幾乎打直（膝蓋彎 10～16 度，待看 76）。最高點放晚了，或怕搆不到地就把人壓低，
## 兩腳併攏時兩個膝蓋會同時彎著，看起來像蹲一下再甩出去。身體夠高的時候後腳可以早一點踮起來，後腿伸直往後，不會縮回來停住。
## 相位 p 是一隻腳自己的週期（0＝腳跟著地，duty＝腳尖離地，之後前擺）。長度單位由呼叫端的 leg（髖到踝）決定。

const DEFAULTS := {"stride": 1.6, "speed_at": 1.55, "stride_exp": 0.5, "stride_range": [0.7, 2.1], "max_speed": 2.9,
	"duty": 0.6, "front": 0.42, "reach": 0.996, "lift": 0.035, "heel": -0.35, "toe_off": 0.6, "push_from": 0.4, "push_time": 0.18,
	"flat_from": 0.1, "toe_until": 0.4, "toe_long": 0.0, "ball": 0.22, "pelvis": 0.05, "shoulder": 0.05, "counter": 0.02, "yaw": 0.0, "lean": 0.03, "arm": 0.34, "elbow": 0.28, "even": 0.0,
	"nod": 0.03, "head_keep": 0.6, "head_late": 0.7, "twist": 1.8, "open": 0.6, "carry_stride": 0.2, "carry_swing": 0.07, "carry_elbow": 0.27, "carry_forward": 0.1, "bob": 0.9,
	"far_front": [0.05, 0.2], "far_back": [0.0, 0.0], "back_stride": 0.72, "back_heel": -0.08, "back_toe": 0.3,
	"crest": 0.0, "land_reach": 0.8,
	"brisk": [1.5, 2.6], "brisk_duty": 0.55, "fastest": 2.2}

## counter：胸往骨盆的反方向帶多少弧度，比骨盆晚一點（0＝胸只抵銷骨盆，自己不轉）；yaw：肩膀往前腳的反方向轉多少弧度（主角與敵人慢走時）。
## land_reach：往前走時前腳伸到著地的速度，是整段前擺平均速度的幾成；太小腳會在空中停著等地面過來，太大膝蓋來不及打直。
## crest：身體在兩腳換邊以外的時間多待在高處（0＝平均起伏）；踩著的那條腿才會一路接近打直。
## far_front／far_back：遠側的手擺到最前面、最後面時，肩膀往前送多少（腰到頸根的比例）、上臂再往前多少弧度。
## 往前擺看得到整段前臂，往後擺整隻藏在身體後面（NE-530）。

## 步子在腿長的這兩個倍數之間，蹬地從 toe_off 變成 toe_long（0＝不變）：步子大又不抬腳跟，身體每一步都會往下掉。
const LONG_STEP := Vector2(2.08, 2.32)
## 前擺接上踩地段兩端的速度，各取幾成：離地時的前後與高度、著地前的前後
const LEAVE_SPEED := Vector2(0.8, 0.7)
const LAND_SPEED := 0.8
const EDGE := 0.0001
const SAG_SAMPLES := 24
const SAG_SPARE := 1.03  # 取樣之間漏掉的一點點

var tune: Dictionary = {}
var duty := 0.62  ## 現在一隻腳踩地多久（週期的比例）；走得快就踩得短
var back := 0.0  ## 有幾成是倒退著走（0～1）：步子小，腳尖先點地再放平，腳離地時幾乎不翹腳尖（待看 49）
var _sag_back := -1.0
var _sag_stride := -1.0
var _sag_duty := -1.0
var _sag_deepest := 0.0


func setup(skin_id: String) -> void:
	var source := SoftBody.tuning("walk", skin_id)
	for key: String in DEFAULTS:
		tune[key] = SoftBody.numbers(source, key, DEFAULTS[key], "walk", skin_id) if DEFAULTS[key] is Array else SoftBody.number(source, key, DEFAULTS[key], "walk", skin_id)
	tune["duty"] = clampf(tune["duty"], 0.52, 0.8)
	duty = tune["duty"]


## 這個速度算走路（超過就交給小跑）。speed 與 leg 用同一個長度單位。
func is_walk(speed: float, leg: float) -> bool:
	return absf(speed) <= float(tune["max_speed"]) * leg


## 照速度決定每隻腳踩地多久。人走快時換腳更密、每隻腳踩地的時間更短，前後腳不會張得更開；
## 只把步子放大的話腿搆不到地，骨盆每一步都要掉下去再彈回來。
func set_pace(speed: float, leg: float) -> void:
	var span: Array = tune["brisk"]
	var brisk := smoothstep(float(span[0]), float(span[1]), absf(speed) / maxf(0.01, leg))
	duty = lerpf(float(tune["duty"]), minf(float(tune["duty"]), float(tune["brisk_duty"])), brisk)


## 一個週期（左右各一步）走多遠：走得越快步子越大，慢慢走是小步，不是慢動作的大步。
## load 是手上東西的重量（0～1）：提著重物的人步子小、踏得密。opened 是起步時步子張開了多少（0～1），本來就小的步子不再縮。
func stride(speed: float, leg: float, load := 0.0, opened := 1.0) -> float:
	var span: Array = tune["stride_range"]
	var ratio := absf(speed) / maxf(0.01, float(tune["speed_at"]) * leg)
	var full := clampf(float(tune["stride"]) * pow(ratio, float(tune["stride_exp"])), float(span[0]), float(span[1]))
	full *= lerpf(1.0, float(tune["back_stride"]), back)
	return leg * maxf(full * lerpf(float(tune["open"]), 1.0, opened), minf(full, float(span[0]))) * (1.0 - float(tune["carry_stride"]) * load)


## 小步慢走時腳掌滾得少、抬得低，不會像在踏樓梯；上身點頭的幅度也照這個比例（0.4～1）。
func roll(stride_length: float, leg: float) -> float:
	return clampf(stride_length / (float(tune["stride"]) * leg), 0.4, 1.0)


## 腳踝相對髖關節的位置與腳掌角度：x 前後、y 離地多高（鞋底滾動抬高的也算）、z 腳掌絕對角度（正＝腳尖下壓）。
func foot(p: float, stride_length: float, leg: float, ankle: float) -> Vector3:
	var size := roll(stride_length, leg)
	var heel := lerpf(float(tune["heel"]), float(tune["back_heel"]), back) * size
	var long: float = tune["toe_long"]
	var push: float = tune["toe_off"]
	if long > 0.0:
		push = lerpf(push, long, smoothstep(LONG_STEP.x, LONG_STEP.y, stride_length / leg))
	var toe_off := lerpf(push, float(tune["back_toe"]), back) * size
	if p < duty:
		return _standing(p, stride_length, heel, toe_off, leg, ankle)
	var span := 1.0 - duty
	var t := (p - duty) / span
	var from := _standing(duty, stride_length, heel, toe_off, leg, ankle)
	var to := _standing(0.0, stride_length, heel, toe_off, leg, ankle)
	# 離地與著地時腳的速度接上踩地段的速度，不會在換腳那一格突然改變方向
	var leaving := (from - _standing(duty - EDGE, stride_length, heel, toe_off, leg, ankle)) * span / EDGE
	var landing := (_standing(EDGE, stride_length, heel, toe_off, leg, ankle) - to) * span / EDGE
	var x := _hermite(from.x, to.x, leaving.x * LEAVE_SPEED.x, lerpf((to.x - from.x) * float(tune["land_reach"]), landing.x * LAND_SPEED, back), t)
	var arch := 4.0 * t * (1.0 - t)
	var y := _hermite(from.y, to.y, leaving.y * LEAVE_SPEED.y, landing.y, t) + 0.5 * float(tune["lift"]) * size * leg * arch * arch
	return Vector3(x, y, toe_off * (1.0 - smoothstep(0.0, float(tune["toe_until"]), t)) + heel * smoothstep(0.55, 1.0, t))


## 踩著的腳：腳跟著地後放平，最後以腳尖蹬。放平是一著地最快、越來越慢；從零開始加速的話，腳會先停住、再往前滑一點、再停。
func _standing(p: float, stride_length: float, heel: float, toe_off: float, leg: float, ankle: float) -> Vector3:
	return _rolled(planted(p, stride_length), heel * pow(maxf(0.0, 1.0 - p / float(tune["flat_from"])), 2.0) + toe_off * _push(p), leg, ankle)


## 身體在這個相位要下沉多少（p 是前腳的相位）：像鐘擺一樣平順地起伏，任何時候兩隻腳都搆得到地；
## 膝蓋一直留一點彎，身體才不會一高一低。
func sag(p: float, stride_length: float, leg: float, ankle: float) -> float:
	_measure(stride_length, leg, ankle)
	return leg * (1.0 - float(tune["reach"])) + _sag_deepest * SAG_SPARE * _dip(p)


func _measure(stride_length: float, leg: float, ankle: float) -> void:
	if absf(stride_length - _sag_stride) > 0.01 * leg or absf(duty - _sag_duty) > 0.002 or absf(back - _sag_back) > 0.01:
		_sag_stride = stride_length
		_sag_duty = duty
		_sag_back = back
		_sag_deepest = 0.0
		var reach := leg * float(tune["reach"])
		for i in SAG_SAMPLES:  # 左右腳相同，看半個週期就夠
			var at := 0.5 * i / SAG_SAMPLES
			for foot_at: float in [at, at + 0.5]:
				var step := foot(foot_at, stride_length, leg, ankle)
				var need := reach - step.y - sqrt(maxf(0.0, reach * reach - step.x * step.x))
				_sag_deepest = maxf(_sag_deepest, need / _dip(at))


## 腳前後張開時最低（1）、踩著的腳正好在髖關節下面時最高（1 - bob）。踩地不到一半（兩腳會同時離地）時膝蓋一直彎著，幾乎不起伏。
func _dip(p: float) -> float:
	var low := 0.5 + 0.5 * cos(TAU * 2.0 * (p + 0.25 - float(tune["front"]) * duty))
	return 1.0 - float(tune["bob"]) * clampf((duty - 0.38) / 0.14, 0.15, 1.0) * (1.0 - pow(low, 1.0 + float(tune["crest"])))


## 腳尖踩在原地、腳跟抬起 angle（正＝腳尖下壓）時腳踝的位置：x、離地高度、腳掌角度。
func on_toe(flat_x: float, angle: float, leg: float, ankle: float) -> Vector3:
	return _rolled(flat_x, angle, leg, ankle)


## 腳踝不動、腳掌轉 angle 時，鞋底最低的地方（腳尖或腳跟）比放平時低多少。
func sole_drop(angle: float, leg: float, ankle: float) -> float:
	var ball := float(tune["ball"]) * leg
	return maxf(Vector2(ball, ankle).rotated(angle).y, Vector2(-0.45 * ball, ankle).rotated(angle).y) - ankle


## 踩著的腳放平時在髖關節前方多遠（p 在踩地段）。
func planted(p: float, stride_length: float) -> float:
	return stride_length * duty * (float(tune["front"]) - p / duty)


## push_from 最晚從哪裡開始踮腳跟、push_time 至少佔步伐週期多少（對側腳在 0.5 著地）。
func _push(p: float) -> float:
	var from := minf(float(tune["push_from"]), duty - float(tune["push_time"]))
	var t := clampf((p - from) / (duty - from), 0.0, 1.0)
	return t * t


## 腳掌繞著地點（腳跟或腳尖）轉 angle 之後，腳踝在哪裡；flat_x 是放平時的腳踝位置。
func _rolled(flat_x: float, angle: float, leg: float, ankle: float) -> Vector3:
	var pivot := (float(tune["ball"]) if angle > 0.0 else -float(tune["ball"]) * 0.45) * leg
	var arm := Vector2(-pivot, -ankle).rotated(angle)
	return Vector3(flat_x + pivot + arm.x, -arm.y - ankle, angle)


static func _hermite(a: float, b: float, from_slope: float, to_slope: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * a + (t3 - 2.0 * t2 + t) * from_slope + (3.0 * t2 - 2.0 * t3) * b + (t3 - t2) * to_slope
