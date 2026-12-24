class_name ThornWater
extends Node2D
## 廣播站屋頂的積水（NE-560；NE-605）。第一段：雷從銅纜進了屋頂，一道電沿著地面跑到每一灘水，水面才通電，跑過去的那道電自己也會電人（跳過去就沒事）。
## 第二段：他把銅纜接到變壓箱，中段整片淹水，一格一格通電（surge）。電從哪裡來、往哪裡去都看得到。
## 水面與觸電規則是斷電纜那一套（LiveWater），不分敵我；棘的橡膠靴還在的時候，踩在裡面沒事。

const TILE := 16.0
## 電在地面上跑多快（像素／秒），與每隔多久畫一小段電弧。
const RUN_SPEED := 300.0
## 跑過去的那道電前後多寬會電到人。
const RUN_HALF := 9.0
## 淹水之後一格多寬（欄）、隔壁那格晚多久亮、亮之前預警多久。
const CELL := 3
const CELL_GAP := 0.16
const CELL_WARN := 0.6
const FLOOD_TIME := 1.4
const RUN_STEP := 0.035
const SOURCE := &"thorn_water"

var pools: Array[LiveWater] = []

var _boss: ThornBoss
var _live_seconds := 1.2
var _cell_live := 0.9
## 每一灘水的電跑到哪裡（世界座標 x）；INF＝沒有在跑。
var _runs := PackedFloat32Array()
var _from := Vector2.ZERO
var _step_left := 0.0
var _delay := 0.0
var _ray := PhysicsRayQueryParameters2D.new()
## 淹水之後的格子；每一格還要多久開始預警、多久通電（INF＝沒有排到）。
var cells: Array[LiveWater] = []
var _cell_in := PackedFloat32Array()
var _flooded := false
## 鋼的側道：接上變壓箱時跟著帶電（乾的木踏板不會）。還沒帶電的倒數、帶電還剩多久。
var _deck := Rect2()
var _deck_in := INF
var _deck_live := 0.0
var _deck_arc := 0.0
var _flood := 0.0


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
		pools.append(_make_pool(float(span[0]) * TILE, (float(span[1]) + 1.0) * TILE, floor_y, damage))
		_runs.append(INF)
	var flood: Variant = hooks.get("flood_tiles")
	if not (flood is Array and (flood as Array).size() == 2 and (flood[0] is float or flood[0] is int) and (flood[1] is float or flood[1] is int) and float(flood[0]) < float(flood[1])):
		push_error("[ThornWater] data/bosses/%s.json 的 hooks.flood_tiles 要是由小到大的兩個欄號（目前 %s），第二段只有原本的積水會通電" % [boss.data.id, flood])
		return
	var deck: Variant = hooks.get("deck_tiles")
	if deck is Array and (deck as Array).size() == 3:
		_deck = Rect2(float(deck[0]) * TILE, float(deck[2]) * TILE - 26.0, (float(deck[1]) - float(deck[0]) + 1.0) * TILE, 28.0)
	for tile in range(int(flood[0]), int(flood[1]) + 1, CELL):
		var cell := _make_pool(tile * TILE, minf(tile + CELL, float(flood[1]) + 1.0) * TILE, floor_y, damage)
		cell.square_ends = true
		cell.modulate.a = 0.0
		cells.append(cell)
		_cell_in.append(INF)


func _make_pool(left: float, right: float, floor_y: float, damage: int) -> LiveWater:
	var pool := LiveWater.new()
	pool.open_surface = true
	add_child(pool)
	pool.global_position = Vector2((left + right) * 0.5, floor_y)
	pool.setup(right - left, damage, SOURCE, _spares)
	return pool


func _spares(hurtbox: Hurtbox) -> bool:
	return _boss.is_ancestor_of(hurtbox) and not _boss.is_part_broken(&"boots")


func is_live() -> bool:
	return pools.any(_lit) or cells.any(_lit)


func _lit(pool: LiveWater) -> bool:
	return pool.is_live()


## 這個位置（腳底的 x）現在或馬上會通電。
func is_dangerous(x: float) -> bool:
	for cell in cells:
		if cell.state != LiveWater.State.CALM and absf(x - cell.global_position.x) <= cell.width * 0.5 + 6.0:
			return true
	return false


## 站在這個 x 上現在就會觸電。
func is_live_at(x: float) -> bool:
	return cells.any(func(cell: LiveWater) -> bool: return cell.is_live() and absf(x - cell.global_position.x) <= cell.width * 0.5)


## 地面上跑的那道電碰到這個 x 了。
func run_touches(x: float) -> bool:
	for run in _runs:
		if run != INF and _delay <= 0.0 and absf(run - x) <= RUN_HALF:
			return true
	return false


## 第二段：中段整片積水。
func flood() -> void:
	_flooded = true


## 從 from_x 那一格開始，一格一格往外通電。
func surge(from_x: float) -> void:
	if not _flooded or cells.is_empty():
		return
	for i in cells.size():
		if cells[i].state == LiveWater.State.CALM:
			_cell_in[i] = absf(cells[i].global_position.x - from_x) / (CELL * TILE) * CELL_GAP + CELL_WARN
	_deck_in = CELL_WARN + CELL_GAP * 2.0


## 只讓 x 附近的水面通電（換階段的演出）。
func spark_near(x: float, reach: float) -> void:
	for cell in cells:
		if absf(cell.global_position.x - x) <= reach:
			cell.go_live(_cell_live)
			Fx.flash_light(cell.global_position + Vector2(0.0, -8.0), LiveWater.LIVE_COLOR, 60.0, 0.2 if Settings.get_reduce_flashes() else 0.5, _cell_live, _cell_live * 0.6)
	Sfx.play(&"short_circuit", -4.0)


func is_deck_live() -> bool:
	return _deck_live > 0.0


## 側道先零星冒火花，接著整條帶電。
func _tick_deck(delta: float) -> void:
	_deck_live = maxf(0.0, _deck_live - delta)
	if _deck_in != INF:
		_deck_in -= delta
		if _deck_in <= 0.0:
			_deck_in = INF
			_deck_live = _cell_live
			Sfx.play(&"short_circuit", -8.0, 0.06)
	if _deck.size.x <= 0.0 or (_deck_in == INF and _deck_live <= 0.0):
		return
	_deck_arc -= delta
	if _deck_arc <= 0.0:
		_deck_arc = (0.05 if _deck_live > 0.0 else 0.13) * (2.5 if Settings.get_reduce_flashes() else 1.0)
		var at := Vector2(randf_range(_deck.position.x, _deck.end.x - 22.0), _deck.end.y - 3.0)
		if _deck_live > 0.0:
			Fx.arc(at, at + Vector2(randf_range(12.0, 22.0), randf_range(-3.0, 2.0)), LiveWater.LIVE_COLOR, 0.12, 1.3, 0.35, 0)
		else:
			Fx.sparks(at, LiveWater.LIVE_COLOR, 2, 80.0, 0.2, Vector2.UP, 1.2)
	if _deck_live > 0.0:
		_boss.shock_on_deck(_deck)


func is_surging() -> bool:
	for left in _cell_in:
		if left != INF:
			return true
	return cells.any(_lit)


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
	for i in cells.size():
		_cell_in[i] = INF
		if not cells[i].is_live():
			cells[i].calm()


## 停電：水裡不會再有電。
func drain() -> void:
	stop()
	_deck_in = INF
	_deck_live = 0.0
	for pool in pools + cells:
		pool.calm()


func _process(delta: float) -> void:
	if _boss == null or pools.is_empty():
		return
	_tick_cells(delta)
	_tick_deck(delta)
	var unrest := 0.0
	if _boss.storm != null and _boss.storm.is_calling() and _boss.storm.holds():
		unrest = clampf(1.0 - _boss.storm.strike_in() / 1.2, 0.0, 1.0)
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


## 淹水時水面慢慢漲滿；排到的那一格先抖、再亮。
func _tick_cells(delta: float) -> void:
	if _flooded and _flood < 1.0:
		_flood = minf(1.0, _flood + delta / FLOOD_TIME)
		for cell in cells:
			cell.modulate.a = _flood
		for pool in pools:
			if pool.global_position.x > cells[0].global_position.x - cells[0].width and not pool.is_live():
				pool.visible = _flood < 1.0
	for i in cells.size():
		cells[i].dim_ends[0] = i == 0 or not cells[i - 1].is_live()
		cells[i].dim_ends[1] = i == cells.size() - 1 or not cells[i + 1].is_live()
		if _cell_in[i] == INF:
			continue
		_cell_in[i] -= delta
		if cells[i].state == LiveWater.State.CALM and _cell_in[i] <= CELL_WARN:
			cells[i].warn()
		cells[i].unrest = clampf(1.0 - _cell_in[i] / CELL_WARN, 0.0, 1.0)
		if _cell_in[i] <= 0.0:
			_cell_in[i] = INF
			cells[i].go_live(_cell_live)
			Sfx.play(&"short_circuit", -10.0, 0.06)
			Fx.flash_light(cells[i].global_position + Vector2(0.0, -8.0), LiveWater.LIVE_COLOR, 60.0, 0.2 if Settings.get_reduce_flashes() else 0.5, _cell_live, _cell_live * 0.6)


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
		Sfx.play(&"short_circuit", -4.0)
		return
	for other in index:
		draw_step = draw_step and absf(_runs[other] - x) > 1.0  # 往同一邊跑的電疊在一起時只畫一道
	if draw_step:
		var back := x - signf(goal - _from.x) * 15.0
		Fx.sparks(Vector2(x, _surface(x) - 1.0), LiveWater.LIVE_COLOR, 1, 90.0, 0.18, Vector2.UP, 1.0)
		Fx.arc(Vector2(back, _surface(back) - 1.0), Vector2(x, _surface(x) - 1.0), LiveWater.LIVE_COLOR, 0.1, 1.1, 0.3, 0)


func _surface(x: float) -> float:
	_ray.from = Vector2(x, _from.y - 60.0)
	_ray.to = Vector2(x, _from.y + 8.0)
	_ray.collision_mask = Layers.WORLD
	var hit := get_world_2d().direct_space_state.intersect_ray(_ray)
	return (hit["position"] as Vector2).y if not hit.is_empty() else _from.y
