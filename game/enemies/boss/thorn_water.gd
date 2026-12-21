class_name ThornWater
extends Node2D
## 廣播站屋頂的積水（NE-560 第 3 步）：主雷從銅纜進了屋頂，一道電沿著地面跑到每一灘水，水面才通電。
## 夾子夾著、主雷快到的時候，水邊先不安地抖；夾子一掉就靜下來。電從哪裡來、往哪裡去都看得到。
## 水面與觸電規則是斷電纜那一套（LiveWater），不分敵我；棘穿橡膠靴，踩在裡面沒事。

const TILE := 16.0
## 電在地面上跑多快（像素／秒），與每隔多久畫一小段電弧。
const RUN_SPEED := 560.0
const RUN_STEP := 0.035
const SOURCE := &"thorn_water"

var pools: Array[LiveWater] = []

var _boss: ThornBoss
var _live_seconds := 1.2
## 每一灘水的電跑到哪裡（世界座標 x）；INF＝沒有在跑。
var _runs := PackedFloat32Array()
var _from := Vector2.ZERO
var _step_left := 0.0
var _delay := 0.0
var _ray := PhysicsRayQueryParameters2D.new()


func _init() -> void:
	name = "Water"
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1


## hooks.water_tiles 是一灘一灘水的 [左欄, 右欄]。寫錯的那一灘記錯誤後略過，這一場照打，只是那裡不通電。
func setup(boss: ThornBoss, hooks: Dictionary, floor_y: float) -> void:
	_boss = boss
	global_position = Vector2.ZERO
	var spans: Variant = hooks.get("water_tiles")
	var where := "data/bosses/%s.json 的 hooks.water_tiles" % boss.data.id
	if not (spans is Array) or (spans as Array).is_empty():
		push_error("[ThornWater] %s 要是一灘一灘水的 [左欄, 右欄]（目前 %s），積水不會通電" % [where, spans])
		return
	var seconds: Variant = hooks.get("water_live")
	if (seconds is float or seconds is int) and float(seconds) > 0.0:
		_live_seconds = float(seconds)
	else:
		push_error("[ThornWater] data/bosses/%s.json 的 hooks.water_live 要是大於 0 的秒數（目前 %s），改用 %.1f" % [boss.data.id, seconds, _live_seconds])
	var damage := maxi(1, int(hooks.get("water_damage", 2)) if hooks.get("water_damage") is float or hooks.get("water_damage") is int else 2)
	for span: Variant in spans:
		if not (span is Array and (span as Array).size() == 2 and (span[0] is float or span[0] is int) and (span[1] is float or span[1] is int) and float(span[0]) <= float(span[1])):
			push_error("[ThornWater] %s 的 %s 不是由小到大的兩個欄號，略過這一灘" % [where, span])
			continue
		var left := float(span[0]) * TILE
		var right := (float(span[1]) + 1.0) * TILE
		var pool := LiveWater.new()
		pool.open_surface = true
		add_child(pool)
		pool.global_position = Vector2((left + right) * 0.5, floor_y)
		pool.setup(right - left, damage, SOURCE, _spares)
		pools.append(pool)
		_runs.append(INF)


func _spares(hurtbox: Hurtbox) -> bool:
	return _boss.is_ancestor_of(hurtbox)


func is_live() -> bool:
	for pool in pools:
		if pool.is_live():
			return true
	return false


## 主雷進了屋頂：從夾子下面的地面開始跑，跑到哪一灘水，那一灘就通電。delay 是電沿著銅纜跑的時間。
func ground(from: Vector2, delay: float) -> void:
	_from = Vector2(from.x, _boss.global_position.y)
	_delay = delay
	_step_left = 0.0
	for i in pools.size():
		_runs[i] = from.x
		pools[i].warn()


## 倒下或這一場結束：還沒跑到的不再通電。
func stop() -> void:
	for i in pools.size():
		_runs[i] = INF
		if not pools[i].is_live():
			pools[i].calm()


func _process(delta: float) -> void:
	if _boss == null or pools.is_empty():
		return
	var unrest := 0.0
	if _boss.storm != null and _boss.storm.is_calling() and _boss.storm.holds():
		unrest = clampf(1.0 - _boss.storm.main_in() / 1.2, 0.0, 1.0) if _boss.storm.lit_rings() > 0 else 0.0
	for i in pools.size():
		if pools[i].state != LiveWater.State.LIVE:
			pools[i].unrest = 1.0 if _runs[i] != INF else move_toward(pools[i].unrest, unrest, delta * 5.0)
	if _delay > 0.0:
		_delay -= delta
		if _delay <= 0.0:
			Fx.arc(_from + Vector2(0.0, -40.0), _from, LiveWater.LIVE_COLOR, 0.14, 1.3, 0.2, 0)
		return
	_step_left -= delta
	var draw_step := _step_left <= 0.0
	if draw_step:
		_step_left = RUN_STEP
	for i in pools.size():
		if _runs[i] != INF:
			_run(i, delta, draw_step)


func _run(index: int, delta: float, draw_step: bool) -> void:
	var pool := pools[index]
	var half := pool.width * 0.5
	var goal := clampf(_from.x, pool.global_position.x - half, pool.global_position.x + half)
	var x := move_toward(_runs[index], goal, RUN_SPEED * delta)
	_runs[index] = x
	if absf(x - goal) < 1.0:
		_runs[index] = INF
		pool.go_live(_live_seconds)
		Fx.flash_light(pool.global_position + Vector2(0.0, -8.0), LiveWater.LIVE_COLOR, minf(110.0, pool.width * 0.8), 0.3 if Settings.get_reduce_flashes() else 0.7, _live_seconds, _live_seconds * 0.6)
		Sfx.play(&"zap", -1.0)
		return
	for other in index:
		draw_step = draw_step and absf(_runs[other] - x) > 1.0  # 往同一邊跑的電疊在一起時只畫一道
	if draw_step:
		var back := x - signf(goal - _from.x) * 15.0
		Fx.arc(Vector2(back, _surface(back) - 1.0), Vector2(x, _surface(x) - 1.0), LiveWater.LIVE_COLOR, 0.1, 1.1, 0.3, 0)


func _surface(x: float) -> float:
	_ray.from = Vector2(x, _from.y - 60.0)
	_ray.to = Vector2(x, _from.y + 8.0)
	_ray.collision_mask = Layers.WORLD
	var hit := get_world_2d().direct_space_state.intersect_ray(_ray)
	return (hit["position"] as Vector2).y if not hit.is_empty() else _from.y
