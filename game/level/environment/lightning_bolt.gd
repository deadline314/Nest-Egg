class_name LightningBolt
extends RefCounted
## 一次閃電的亮度曲線（BG-102，設計見 design/22-living-scenes/WEATHER.md 第 3.5 節）。
## 時間結構：預閃（暗、慢慢亮起，直接接進主閃，不算一個獨立的峰）→ 主閃（100%）→ 0～2 次再閃（一次比一次弱，
## 中間掉回暗處）→ 餘光（平滑退到 0）。整次不超過 MAX_DURATION 秒，所以任一秒最多 3 個峰。
## 「減少閃光」：只有一個峰、REDUCED_PEAK 的亮度、至少 REDUCED_RISE 秒才亮到頂（沒有瞬間跳亮）。
## 每次閃電只在 plan() 時寫進固定大小的陣列，取樣（level_at）不配置任何東西。

enum Kind { FAR, NEAR }

const MAX_DURATION := 0.9
const PRE_TIME := Vector2(0.06, 0.12)
const PRE_PEAK := 0.25
const MAIN_TIME := Vector2(0.05, 0.09)
const RESTRIKE_GAP := Vector2(0.04, 0.08)
const RESTRIKE_TIME := Vector2(0.03, 0.06)
const RESTRIKE_FIRST := Vector2(0.5, 0.7)
const RESTRIKE_DECAY := Vector2(0.6, 0.85)
## 兩次閃之間掉到前一閃的這個比例（眼睛分得出是兩下）。
const DIP := 0.3
const AFTERGLOW_TIME := Vector2(0.25, 0.5)
## 亮起到頂花的時間（每一閃的前段；0 會被看成瞬間跳亮）。
const ATTACK := 0.012
const REDUCED_PEAK := 0.35
const REDUCED_RISE := 0.12
const REDUCED_HOLD := 0.06
const REDUCED_FADE := 0.45
## 距離（公里）：遠閃有 FAR_SILENT_CHANCE 的機會遠到聽不到雷；聲音每公里約 3 秒。
const FAR_HEARD_KM := Vector2(1.35, 4.0)
const FAR_SILENT_KM := Vector2(4.0, 6.0)
const FAR_SILENT_CHANCE := 0.3
const NEAR_KM := Vector2(0.1, 0.5)
const SECONDS_PER_KM := 3.0
const MAX_PULSES := 3

var kind: Kind = Kind.FAR
var reduced := false
## 0～1：越近越亮（遠閃 4 公里外約 0.35）。乘在曲線上的整體強度。
var strength := 1.0
var distance_km := 2.0
## 雷聲在閃電開始後幾秒傳到；負值＝太遠，聽不到。
var thunder_delay := -1.0
## 天空上亮起的位置（0～1，畫面左到右）。
var sky_x := 0.5
var duration := 0.0

var _pre_end := 0.0
var _pulse_start := PackedFloat32Array([0.0, 0.0, 0.0])
var _pulse_end := PackedFloat32Array([0.0, 0.0, 0.0])
var _pulse_peak := PackedFloat32Array([0.0, 0.0, 0.0])
var _pulses := 0
var _glow_start := 0.0


## 依 rng 規劃一次閃電。reduced＝減少閃光（一律當遠閃處理：只亮天空）。
func plan(rng: RandomNumberGenerator, bolt_kind: Kind, reduce_flashes: bool) -> void:
	reduced = reduce_flashes
	kind = Kind.FAR if reduce_flashes else bolt_kind
	sky_x = rng.randf_range(0.15, 0.85)
	if bolt_kind == Kind.NEAR:
		distance_km = rng.randf_range(NEAR_KM.x, NEAR_KM.y)
	elif rng.randf() < FAR_SILENT_CHANCE:
		distance_km = rng.randf_range(FAR_SILENT_KM.x, FAR_SILENT_KM.y)
	else:
		distance_km = rng.randf_range(FAR_HEARD_KM.x, FAR_HEARD_KM.y)
	thunder_delay = distance_km * SECONDS_PER_KM if distance_km < FAR_SILENT_KM.x else -1.0
	strength = clampf(FAR_HEARD_KM.x / distance_km, 0.25, 1.0)
	if reduced:
		_plan_reduced()
		return
	_pre_end = rng.randf_range(PRE_TIME.x, PRE_TIME.y)
	var t := _pre_end
	var peak := 1.0
	var restrikes := rng.randi_range(0, MAX_PULSES - 1)
	_pulses = 1 + restrikes
	for i in _pulses:
		if i > 0:
			t += rng.randf_range(RESTRIKE_GAP.x, RESTRIKE_GAP.y)
			peak = rng.randf_range(RESTRIKE_FIRST.x, RESTRIKE_FIRST.y) if i == 1 else peak * rng.randf_range(RESTRIKE_DECAY.x, RESTRIKE_DECAY.y)
		var length := rng.randf_range(MAIN_TIME.x, MAIN_TIME.y) if i == 0 else rng.randf_range(RESTRIKE_TIME.x, RESTRIKE_TIME.y)
		_pulse_start[i] = t
		_pulse_end[i] = t + length
		_pulse_peak[i] = peak
		t += length
	_glow_start = t
	duration = minf(MAX_DURATION, t + rng.randf_range(AFTERGLOW_TIME.x, AFTERGLOW_TIME.y))


## 指定距離（過場用）：重新算強度與雷聲延遲，曲線不變。
func set_distance(km: float) -> void:
	distance_km = maxf(0.05, km) if is_finite(km) else 2.0
	thunder_delay = distance_km * SECONDS_PER_KM if distance_km < FAR_SILENT_KM.x else -1.0
	strength = clampf(FAR_HEARD_KM.x / distance_km, 0.25, 1.0)


func _plan_reduced() -> void:
	_pre_end = 0.0
	_pulses = 1
	_pulse_start[0] = 0.0
	_pulse_end[0] = REDUCED_RISE + REDUCED_HOLD
	_pulse_peak[0] = REDUCED_PEAK
	_glow_start = _pulse_end[0]
	duration = _glow_start + REDUCED_FADE


## t 秒時的亮度（相對主閃 0～1，還沒乘 strength）。t 超出 0～duration 時是 0。
func level_at(t: float) -> float:
	if t < 0.0 or t >= duration:
		return 0.0
	if reduced:
		if t < REDUCED_RISE:
			return REDUCED_PEAK * smoothstep(0.0, REDUCED_RISE, t)
		if t < _glow_start:
			return REDUCED_PEAK
		return REDUCED_PEAK * _fade((t - _glow_start) / (duration - _glow_start))
	if t < _pre_end:
		# 預閃：慢慢亮到 PRE_PEAK，直接接進主閃（中間不掉下來，所以和主閃算同一個峰）。
		return PRE_PEAK * smoothstep(0.0, _pre_end, t)
	for i in _pulses:
		if t < _pulse_start[i]:
			# 兩閃之間：從前一閃掉到 DIP。
			var previous := _pulse_peak[i - 1]
			return lerpf(previous, previous * DIP, smoothstep(_pulse_end[i - 1], _pulse_start[i], t))
		if t < _pulse_end[i]:
			var from := PRE_PEAK if i == 0 else _pulse_peak[i - 1] * DIP
			return lerpf(from, _pulse_peak[i], minf(1.0, (t - _pulse_start[i]) / ATTACK))
	var last := _pulse_peak[_pulses - 1]
	return last * _fade((t - _glow_start) / maxf(0.001, duration - _glow_start))


## 餘光：先快後慢地退到 0。
static func _fade(u: float) -> float:
	var left := 1.0 - clampf(u, 0.0, 1.0)
	return left * left


func pulse_count() -> int:
	return _pulses
