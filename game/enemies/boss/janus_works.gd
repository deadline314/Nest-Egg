class_name JanusWorks
extends Node
## 守門人那台門架的重量（NE-640）：起步煞車的前後晃、輪子空轉、排煙、油壓洩氣、天花板落灰，還有打壞的地方接著漏油冒火花。
## 只管看起來怎麼動，不碰出招的時間與判定。登場時照 data/entrances/janus.json 的 machine 段：
##   dark [暗下來的秒數, 燈光回來的秒數]、engine [引擎開始聽得到, 最大聲]、lamps [前燈, 後燈]、bar 橫桿砸下來、thuds [[秒, 多重], …]

const DARK := &"janus_wake"
const DARK_PROFILE := preload("res://data/lighting/blackout.tres")
## 車身的彈簧（每秒幾次、阻尼）；速度每變一點推它多少，一次最多算 PITCH_JOLT；最多晃這麼多弧度。
const PITCH_HZ := 1.5
const PITCH_DAMP := 0.28
const PITCH_PUSH := 0.0065
const PITCH_JOLT := 80.0
const PITCH_MAX := 0.05
const MOVING := 14.0
## 比這還快就是被直接擺過去，不是在開。
const TELEPORT := 500.0
## 每秒減速超過這麼多就是在煞車：輪子鎖住、刮著軌道。
const BRAKING := 170.0
## 起步時輪子先空轉；空轉和煞車時一路刮出火花。
const SLIP_TIME := 0.34
const SCRAPE_TAIL := 0.14
const SLIP_SPIN := 13.0
## 打起來之後底盤的燈退到後面：貼著地面太亮會和掃描光混在一起。
const FIGHT_LAMPS := 0.45
const CEILING := 170.0
const GRIT := Color(0.55, 0.54, 0.5)
const DUST_CLOUD := Color(0.6, 0.58, 0.55, 0.45)
## 後柱底下那塊散熱柵：柴油煙從這裡往後冒。
const EXHAUST_AT := Vector2(-33.0, -28.0)
const EXHAUST_EVERY := 1.9
const EXHAUST_DRIVING := 0.11
## 比牆亮的暖灰：和牆一樣深的煙疊上去看不見。
const EXHAUST_TINT := Color(0.6, 0.55, 0.49, 0.42)
const EXHAUST_SIZE := 15.0
## 登場時橫桿等自己的燈亮了才抬。
const BAR_UP_AT := 2.1
## 登場：整間的燈一下子斷掉；機器自己的燈亮之前融在黑裡，亮了以後這麼久才整台看得清楚。
const CUT := 0.12
const UNSEEN := 0.02
const REVEAL := 0.7
## 前柱旁邊那根油壓桿的上端：橫桿一動，氣從這裡洩。
const RAM_AT := Vector2(36.0, -30.0)
const RAM_LEAK_EVERY := 6.0
## 漏油與火花：一次只有一處，輪流。
const LEAK_EVERY := 0.45
const SPARK := Color("ffb45a")
## 螺栓一掉，油先噴這麼久（秒），之後才慢慢滴。
const SPURT_TIME := 0.7
const SPURT_EVERY := 0.05
## 只剩一根螺栓時盾架歪著，上下都刮著柱子。
const GRIND_EVERY := 0.06

var engine := JanusEngine.new()

var _boss: JanusBoss
var _gantry: JanusGantry
var _speed := 0.0
var _tilt_speed := 0.0
var _slip := 0.0
var _scrape := 0.0
var _scrape_side := 1.0
var _exhaust := 0.4
var _ram_leak := 3.0
var _leak := 0.0
var _turn := 0
var _was_lift := 0.0
var _spurt := 0.0
var _spurt_from := 0
var _grind := 0.0
var _grind_lift := 0.0
var _was_powered := true
var _last_x := 0.0
var _dark := false
var _thud := 0


func setup(boss: JanusBoss) -> void:
	_boss = boss
	_gantry = boss.gantry
	name = "Works"
	_last_x = boss.global_position.x
	add_child(engine)


func _exit_tree() -> void:
	_lights_back(0.4)


## 登場演到第幾秒；不在登場是 -1。
func _stage_time() -> float:
	var entrance := _boss.entrance
	return entrance.time if entrance != null and entrance.playing else -1.0


func _script() -> Dictionary:
	return _boss.entrance.spec.get("machine", {}) if _boss.entrance != null else {}


## 登場時橫桿先抬著，到時間才砸下來。
func holds_bar_up() -> bool:
	var at := _stage_time()
	return at >= BAR_UP_AT and at < float(_script().get("bar", 0.0))


func tick(delta: float) -> void:
	var at := _stage_time()
	if at >= 0.0:
		_act(at)
	elif _boss.is_awake():
		_boss.modulate = Color.WHITE
		_lights_back(0.8)
		for i in 2:
			_gantry.lamps[i] = move_toward(_gantry.lamps[i], FIGHT_LAMPS, delta * 1.5)
	elif _boss.entrance != null and _boss.entrance.time <= 0.0:  # 還沒登場：熄著燈
		_gantry.lamps.fill(0.0)
	_roll(delta)
	engine.tick(delta, _gantry.powered and (at >= 0.0 or _boss.is_awake()), _loudness(at), _speed, PropLoops.nearness_to_camera(_boss, JanusEngine.RANGE))
	_hydraulics()
	if _gantry.powered and (_boss.is_awake() or at >= 0.0) and _boss.modulate.r > 0.5:
		_breathe(delta)
	_leaks(delta)
	_grinding(delta)
	if _was_powered and not _gantry.powered:
		Fx.steam_jet(_at(RAM_AT))
	_was_powered = _gantry.powered


func _loudness(at: float) -> float:
	var script := _script()
	if at < 0.0 or script.is_empty():
		return JanusEngine.IDLE
	return smoothstep(float(script["engine"][0]), float(script["engine"][1]), at)


## 登場：先暗、先震、先落灰，燈一盞一盞亮，開過來煞住，燈光才回來。
func _act(at: float) -> void:
	var script := _script()
	if script.is_empty():
		return
	var dark: Array = script["dark"]
	if at >= float(dark[1]):
		_lights_back(1.4)
	elif not _dark and at >= float(dark[0]):
		_dark = true
		EventBus.lighting_override_requested.emit(DARK, DARK_PROFILE, CUT)
	var lamps: Array = script["lamps"]
	var seen := smoothstep(CUT, 0.0, at) + smoothstep(0.0, REVEAL, at - float(lamps[0]))
	_boss.modulate = Color.WHITE * lerpf(UNSEEN, 1.0, minf(1.0, seen))
	_boss.modulate.a = 1.0
	for i in 2:
		var on := at - float(lamps[i])
		var was := _gantry.lamps[i]
		_gantry.lamps[i] = 0.0 if on < 0.0 else 1.0 if on > 0.34 or on < 0.07 else 0.12  # 亮一下、暗一下、才亮穩
		if was <= 0.0 and on >= 0.0 and on < 0.34:
			Sfx.play(&"switch", -2.0)
	var thuds: Array = script["thuds"]
	while _thud < thuds.size() and at >= float(thuds[_thud][0]):
		if at - float(thuds[_thud][0]) < 0.3:
			_quake(float(thuds[_thud][1]))
		_thud += 1


func _lights_back(fade: float) -> void:
	if _dark:
		_dark = false
		EventBus.lighting_override_cleared.emit(DARK, fade)


## 地面震一下，天花板落灰：一處在她頭上附近，一處在機器上方。
func _quake(amount: float) -> void:
	Feel.shake(1.4 * amount, 0.28, Vector2.ZERO, _boss.global_position)
	_gantry.shake = maxf(_gantry.shake, 0.7 * amount)
	Sfx.play(&"load_land", -13.0 + 3.0 * amount)
	var target := _boss._target()
	var spots: Array[float] = [_boss.global_position.x - _boss.facing * 6.0]
	if target != null:
		spots.append(lerpf(target.global_position.x, _boss.global_position.x, 0.35))
	# 天花板常在鏡頭上緣外面：從看得到的地方開始落。
	var top := _boss.global_position.y - CEILING
	var camera := _boss.get_viewport().get_camera_2d()
	if camera != null:
		top = maxf(top, camera.get_screen_center_position().y - _boss.get_viewport_rect().size.y * 0.5 / camera.zoom.y - 6.0)
	for x in spots:
		_ceiling_dust(Vector2(x, top), 5 + int(amount * 3.0))
		Fx.shards(Vector2(x, top), GRIT, 3 + int(amount * 2.0), 24.0, 1.1, 2.2)


## 一道往下掉的灰，愈掉愈散。
func _ceiling_dust(at: Vector2, amount: int) -> void:
	var field := Fx.sprites()
	if field == null:
		return
	var tone := SpriteField.premultiplied(Color(0.62, 0.62, 0.6) * maxf(0.8, GunFx.ambient_shade()), 0.5)
	for i in Fx.particles(amount):
		field.emit(&"smoke", at + Vector2(randf_range(-7.0, 7.0), randf_range(-4.0, 10.0)), Vector2(randf_range(-5.0, 5.0), randf_range(30.0, 80.0)), randf_range(1.0, 1.7),
				randf_range(5.0, 8.0), randf_range(16.0, 26.0), tone, Color(0.0, 0.0, 0.0, 0.0), randf() * TAU, 0.3, 70.0, 0.6)


## 輪子、車身的慣性：起步先空轉、車頭翹起；煞車整個往前沉再彈回來。
func _roll(delta: float) -> void:
	var x := _boss.global_position.x
	var speed := (x - _last_x) / maxf(delta, 0.0001) * _boss.facing
	_last_x = x
	if absf(speed) > TELEPORT:
		return
	var jolt := clampf(speed - _speed, -PITCH_JOLT, PITCH_JOLT)
	if absf(speed) > MOVING and absf(_speed) <= MOVING:
		_slip = SLIP_TIME
		_scrape = SLIP_TIME
		_scrape_side = -signf(speed)
		_exhaust = 0.0
	elif absf(speed) < absf(_speed) and absf(jolt) > BRAKING * delta:
		_scrape = SCRAPE_TAIL
		_scrape_side = signf(_speed)
	if absf(speed) <= MOVING and absf(_speed) > MOVING:
		for along in JanusGantry.WHEELS:
			_kick_up(along, 60.0, 10.0)
		_gantry.shake = maxf(_gantry.shake, 0.8)
		Feel.shake(1.6, 0.2, Vector2.ZERO, _boss.global_position)
	if _scrape > 0.0:
		_scrape -= delta
		_wheel_sparks()
	_speed = speed
	_slip = maxf(0.0, _slip - delta)
	_gantry.wheel_turn += speed * delta / JanusGantry.WHEEL_RADIUS + (SLIP_SPIN * delta * signf(speed) if _slip > 0.0 else 0.0)
	var k := pow(TAU * PITCH_HZ, 2.0)
	_tilt_speed += (-k * _gantry.pitch - 2.0 * PITCH_DAMP * TAU * PITCH_HZ * _tilt_speed) * delta - jolt * PITCH_PUSH
	_gantry.pitch = clampf(_gantry.pitch + _tilt_speed * delta, -PITCH_MAX, PITCH_MAX)


## 前後兩顆輪子刮著軌道，火花往外側貼著地噴。
func _wheel_sparks() -> void:
	for i: int in [0, 3]:
		Fx.sparks(_ground(JanusGantry.WHEELS[i]) + Vector2(0.0, -1.0), SPARK, 2, 190.0, 0.38, Vector2(_scrape_side * _boss.facing, -0.3), 0.45, 420.0)


## 重的東西落到地上或急停：貼地滑開的薄塵，加一團慢慢捲起來的灰。
func _kick_up(along: float, speed: float, size: float) -> void:
	Fx.dust(_ground(along), 6, speed)
	Fx.smoke(_ground(along) + Vector2(0.0, -3.0), 4, size, 1.0, size, DUST_CLOUD)


func _ground(along: float) -> Vector2:
	return _boss.global_position + Vector2(along * _boss.facing, 0.0)


## 橫桿抬起、放下之前油壓都先洩氣；盾架落到底，地面震一下帶起灰。
func _hydraulics() -> void:
	var lift := _gantry.lift
	if lift > 0.0 and _was_lift <= 0.0 or lift < 1.0 and _was_lift >= 1.0:
		for i in 2:
			Fx.steam_jet(_at(RAM_AT))
		_gantry.shake = maxf(_gantry.shake, 0.6)
	elif lift <= 0.0 and _was_lift > 0.0:
		Feel.shake(1.8, 0.2, Vector2.ZERO, _boss.global_position)
		_gantry.shake = maxf(_gantry.shake, 1.2)
		if not _gantry.shield_down:
			for along: float in [28.0, 41.0, 56.0]:
				_kick_up(along, 90.0, 15.0)
	_was_lift = lift


## 平常不動也看得出是機器在撐：排煙、油壓桿漏一點氣。開著的時候煙冒得密，停著就稀。
func _breathe(delta: float) -> void:
	_exhaust -= delta
	if _exhaust <= 0.0:
		var driving := absf(_speed) > MOVING
		_exhaust = (EXHAUST_DRIVING if driving else EXHAUST_EVERY) * randf_range(0.8, 1.25)
		Fx.smoke(_at(EXHAUST_AT), 4 if driving else 2, 3.0, 1.6 if driving else 1.2, EXHAUST_SIZE if driving else EXHAUST_SIZE * 0.6, EXHAUST_TINT)
	_ram_leak -= delta
	if _ram_leak <= 0.0:
		_ram_leak = RAM_LEAK_EVERY * randf_range(0.8, 1.3)
		Fx.steam(_at(RAM_AT))


## 螺栓剛掉：油壓把油噴出來。
func spurt(index: int) -> void:
	_spurt = SPURT_TIME
	_spurt_from = index


## 盾架歪了：每次上下都刮著前柱，掉下鐵屑和一點火花。
func _grinding(delta: float) -> void:
	_grind -= delta
	if _gantry.bolts != 1 or _gantry.shield_down or _grind > 0.0 or _gantry.lift == _grind_lift:
		return
	_grind = GRIND_EVERY
	_grind_lift = _gantry.lift
	var at := _at(Vector2(36.0, -46.0 - JanusGantry.LIFT * _gantry.lift * 0.5))
	Fx.sparks(at, SPARK, 2, 80.0, 0.3, Vector2(_boss.facing * 0.5, 1.0), 0.7, 520.0)
	Fx.shards(at, JanusGantry.STEEL, 1, 30.0, 0.6, 1.4)


## 打壞的地方接著漏，一次一處：螺栓孔滴油、維修蓋後面的齒輪冒火花、橫桿的斷口漏油、扯斷的線打火。
func _leaks(delta: float) -> void:
	if not _gantry.powered:
		return
	_leak -= delta
	if _spurt > 0.0:
		_spurt -= delta
		if _leak > 0.0:
			return
		_leak = SPURT_EVERY
		Fx.oil(_at(JanusGantry.bolt_at(_spurt_from)), 2, Vector2(-150.0 * _spurt / SPURT_TIME * _boss.facing, -40.0))
		return
	if _leak > 0.0:
		return
	_leak = LEAK_EVERY * randf_range(0.7, 1.5)
	var sources: Array[Callable] = []
	if _gantry.bolts < 2:
		sources.append(func() -> void: Fx.oil(_at(JanusGantry.bolt_at(0)), 3, Vector2(-46.0 * _boss.facing, -20.0)))
	if _gantry.hatch_gone:
		sources.append(func() -> void: Fx.sparks(_at(Vector2(-28.0, -49.0)), SPARK, 4, 90.0, 0.3, Vector2(-_boss.facing, 0.2), 0.9, 420.0))
	if _gantry.comm_gone:
		sources.append(func() -> void: Fx.sparks(_at(JanusGantry.COMM_AT + Vector2(0.0, 6.0)), SPARK, 2, 45.0, 0.25, Vector2.DOWN, 1.4, 420.0))
	if _gantry.bar_gone:
		sources.append(func() -> void: Fx.oil(_at(JanusGantry.BAR_PIVOT), 3, Vector2(30.0 * _boss.facing, 0.0)))
	if _gantry.scanner_gone:
		sources.append(func() -> void: Fx.sparks(_at(_gantry.arm_point(0.0)), SPARK, 2, 60.0, 0.25, Vector2.DOWN, 0.8, 420.0))
	if sources.is_empty():
		return
	_turn += 1
	sources[_turn % sources.size()].call()
	if randf() < 0.4:
		_leak += 0.8


func _at(local: Vector2) -> Vector2:
	return _boss.global_position + _gantry.mirror(local)
