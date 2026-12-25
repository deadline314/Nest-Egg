class_name WalkCycle
extends RefCounted
## 走路的一步（NE-585，純函式，不碰骨架）：腳跟著地 → 踩平 → 腳跟離地、以腳尖蹬 → 前擺。
## 舊的走路腳掌全程放平，腳踝要搆到步幅兩端只能把整個骨盆壓低，所以人物一直屈著兩膝走。
## 人的做法是讓腳掌滾動：前腳用腳跟、後腳用腳尖著地，腳踝被抬高，骨盆就不必下沉。
## 相位 p 是一隻腳自己的週期（0＝腳跟著地，duty＝腳尖離地，之後前擺）。長度單位由呼叫端的 leg（髖到踝）決定。

const DEFAULTS := {"stride": 1.6, "speed_at": 1.55, "stride_exp": 0.5, "stride_range": [0.7, 2.1], "max_speed": 2.9,
	"duty": 0.62, "front": 0.46, "reach": 0.985, "lift": 0.05, "heel": -0.3, "toe_off": 0.6,
	"flat_from": 0.1, "rise_from": 0.42, "toe_until": 0.8, "toe_long": 0.0, "ball": 0.22, "pelvis": 0.035, "shoulder": 0.05, "lean": 0.03, "arm": 0.3, "elbow": 0.22,
	"nod": 0.03, "head_keep": 0.6, "twist": 1.0, "open": 0.6, "carry_stride": 0.2, "carry_swing": 0.07, "carry_elbow": 0.27, "carry_forward": 0.1, "bob": 0.5,
	"brisk": [1.5, 2.6], "brisk_duty": 0.55, "rise_limit": 0.06, "fastest": 2.2}

## 步子在腿長的這兩個倍數之間，蹬地從 toe_off 變成 toe_long（0＝不變）：步子大又不抬腳跟，身體每一步都會往下掉。
const LONG_STEP := Vector2(2.08, 2.32)
const SAG_SAMPLES := 24
const SAG_SPARE := 1.03  # 取樣之間漏掉的一點點

var tune: Dictionary = {}
var duty := 0.62  ## 現在一隻腳踩地多久（週期的比例）；走得快就踩得短
var _sag_stride := -1.0
var _sag_duty := -1.0
var _sag_deepest := 0.0
var _sag_full := 0.0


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
	return leg * maxf(full * lerpf(float(tune["open"]), 1.0, opened), minf(full, float(span[0]))) * (1.0 - float(tune["carry_stride"]) * load)


## 腳踝相對髖關節的位置與腳掌角度：x 前後、y 離地多高（鞋底滾動抬高的也算）、z 腳掌絕對角度（正＝腳尖下壓）。
func foot(p: float, stride_length: float, leg: float, ankle: float) -> Vector3:
	var travel := stride_length * duty
	# 小步慢走時腳掌滾得少、抬得低，不會像在踏樓梯
	var size := clampf(stride_length / (float(tune["stride"]) * leg), 0.4, 1.0)
	var heel := float(tune["heel"]) * size
	var long: float = tune["toe_long"]
	var push: float = tune["toe_off"]
	if long > 0.0:
		push = lerpf(push, long, smoothstep(LONG_STEP.x, LONG_STEP.y, stride_length / leg))
	var toe_off := push * size
	var front := float(tune["front"]) * travel
	if p < duty:
		var angle: float = heel * (1.0 - smoothstep(0.0, float(tune["flat_from"]), p)) + toe_off * _push(p)
		return _rolled(planted(p, stride_length), angle, leg, ankle)
	var t := (p - duty) / (1.0 - duty)
	var from := _rolled(front - travel, toe_off, leg, ankle)
	var to := _rolled(front, heel, leg, ankle)
	# 離地與著地時腳的速度接上踩地段的速度，不會在換腳那一格突然改變方向
	var slope := -travel * (1.0 - duty) / duty
	var x := _hermite(from.x, to.x, slope, t)
	var clear := float(tune["lift"]) * size * leg * sin(PI * pow(t, 0.7))  # 一離地就先把腳尖提起來，再往前送，不會貼著地拖
	return Vector3(x, lerpf(from.y, to.y, smoothstep(0.0, 1.0, t)) + clear, toe_off * (1.0 - smoothstep(0.1, float(tune["toe_until"]), t)) + heel * smoothstep(0.6, 1.0, t))


## 身體在這個相位要下沉多少（p 是前腳的相位）：像鐘擺一樣平順地起伏，任何時候兩隻腳都搆得到地；
## 膝蓋一直留一點彎，身體才不會一高一低。
func sag(p: float, stride_length: float, leg: float, ankle: float) -> float:
	_measure(stride_length, leg, ankle)
	return _sag_deepest * SAG_SPARE * _dip(p)


## 踩穩的那隻腿膝蓋至少彎多少：兩腳張開時身體要降多低，一隻腳站著時就不能比那高出太多（rise_limit，腿長的比例）。
func least_sag(stride_length: float, leg: float, ankle: float) -> float:
	_measure(stride_length, leg, ankle)
	return _sag_full - float(tune["rise_limit"]) * leg


func _measure(stride_length: float, leg: float, ankle: float) -> void:
	if absf(stride_length - _sag_stride) > 0.01 * leg or absf(duty - _sag_duty) > 0.002:
		_sag_stride = stride_length
		_sag_duty = duty
		_sag_deepest = 0.0
		_sag_full = 0.0
		var reach := leg * float(tune["reach"])
		for i in SAG_SAMPLES:  # 左右腳相同，看半個週期就夠
			var at := 0.5 * i / SAG_SAMPLES
			for foot_at: float in [at, at + 0.5]:
				var step := foot(foot_at, stride_length, leg, ankle)
				var need := leg - step.y - sqrt(maxf(0.0, reach * reach - step.x * step.x))
				_sag_full = maxf(_sag_full, need)
				_sag_deepest = maxf(_sag_deepest, need / _dip(at))


## 腳前後張開時最低（1）、一隻腳撐在身體下面時最高（1 - bob）。
func _dip(p: float) -> float:
	return 1.0 - float(tune["bob"]) * (0.5 - 0.5 * cos(TAU * 2.0 * (p - (duty - 0.5) * 0.5)))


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


func _push(p: float) -> float:
	var from := float(tune["rise_from"]) * duty / float(tune["duty"])
	var t := clampf((p - from) / maxf(0.01, duty - from), 0.0, 1.0)
	return t * t * (2.0 - t)


## 腳掌繞著地點（腳跟或腳尖）轉 angle 之後，腳踝在哪裡；flat_x 是放平時的腳踝位置。
func _rolled(flat_x: float, angle: float, leg: float, ankle: float) -> Vector3:
	var pivot := (float(tune["ball"]) if angle > 0.0 else -float(tune["ball"]) * 0.45) * leg
	var arm := Vector2(-pivot, -ankle).rotated(angle)
	return Vector3(flat_x + pivot + arm.x, -arm.y - ankle, angle)


static func _hermite(a: float, b: float, slope: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * a + (t3 - 2.0 * t2 + t) * slope + (3.0 * t2 - 2.0 * t3) * b + (t3 - t2) * slope
