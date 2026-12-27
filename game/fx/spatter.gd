class_name Spatter
extends Node2D
## 打中敵人時噴出來的血、油或體液（NE-691）：順著子彈穿出去、順著刀甩出去，落在地上和牆上留一小片，慢慢乾掉。
## 火花、布屑、護甲刮痕、刀痕各有自己的特效，這裡只管液體。每種敵人流什麼在 data/feel/spatter.json。
## 一個節點、固定數量：滿了蓋掉最舊的，不生成節點。飛的在人前面，落下的那一片畫在牆和地上、所有人後面。

const PATH := "res://data/feel/spatter.json"
const COLORS: Array[String] = ["color", "dry", "shine"]
const DROPS := 80
const STAINS := 48
const GRAVITY := 760.0
const DRAG := 1.6
const LIFE := 1.1
## 輕、中、重、打死：噴幾滴、最快多快。
const COUNT: Array[int] = [3, 5, 8, 11]
const SPEED: Array[float] = [150.0, 190.0, 240.0, 260.0]
## 同一個人這麼短的時間內只噴一次（霰彈一次好幾顆）。
const REST_MSEC := 60
## 護甲還在的時候打不出血：生命剩這麼多以下才算打穿。
const ARMOR_HOLDS := 0.5
const BODY_DEPTH := 60.0
## 刀甩出去的那一道有多彎（弧度），子彈穿出去散得多開。
const SLASH_ARC := 0.75
const BULLET_CONE := 0.3
const TAIL_TIME := 0.026
const TAIL_MOST := 6.0
## 最細、最粗的一滴（半徑）；細過 LEAVES_MARK 的落地就不見。
const DROP_SIZE := Vector2(0.28, 0.8)
const LEAVES_MARK := 0.45
## 另一邊就是地板（趴著的動物）：改從中彈的地方往上濺回來，剩多少力道。
const BACK := 0.6
## 貼在面上的那一片：半寬、往面裡多厚、多久乾掉（秒）、最後幾秒淡掉。
const STAIN_HALF := Vector2(1.3, 3.4)
const STAIN_DEPTH := 1.5
const DRY_TIME := 4.0
const FADE_TIME := 2.5
const RUN_TIME := 1.6
const RUN_LENGTH := 7.0
const REDRAW_EVERY := 0.1

static var _data: Dictionary = {}
## fluids 的顏色先轉好，畫的時候不解析文字。
static var _fluids: Dictionary = {}
static var _last: Dictionary[int, int] = {}

## 飛的：位置、速度、剩幾秒、多粗、飛了多遠、哪一種。
var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _life := PackedFloat32Array()
var _size := PackedFloat32Array()
## 已經飛了多遠：尾巴不能比這還長。
var _flown := PackedFloat32Array()
var _fluid: Array[Dictionary] = []
var _next := 0
## 落下的那一層；每一片是 {at, along, half, age, fluid, seed, wall}。
var _floor: Node2D
var _stains: Array[Dictionary] = []
var _ray := PhysicsRayQueryParameters2D.new()
var _redraw_in := 0.0


func _init() -> void:
	_pos.resize(DROPS)
	_vel.resize(DROPS)
	_life.resize(DROPS)
	_size.resize(DROPS)
	_flown.resize(DROPS)
	_fluid.resize(DROPS)
	_ray.collision_mask = Layers.SOLID


func _ready() -> void:
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unlit
	z_index = 5
	_floor = Node2D.new()
	_floor.material = unlit
	_floor.z_as_relative = false
	_floor.z_index = WorldLayers.TERRAIN + 1
	_floor.draw.connect(_draw_stains)
	add_child(_floor)
	set_process(false)


static func data() -> Dictionary:
	if _data.is_empty():
		_data = RigLibrary.load_json(PATH)
		for id: String in _data.get("fluids", {}):
			var fluid: Dictionary = (_data["fluids"][id] as Dictionary).duplicate()
			for key in COLORS:
				fluid[key] = Color.from_string(str(fluid.get(key, "")), Color.DIM_GRAY)
			_fluids[id] = fluid
	return _data


## 這個敵人這根骨頭裡流的是什麼；空字串＝沒有東西會流出來。
static func fluid_of(enemy: EnemyData, bone := &"") -> String:
	var listed: Dictionary = data().get("enemies", {})
	var own: Variant = listed.get(String(enemy.id), listed.get(enemy.rig_skin))
	if own == null:
		return str((data().get("by_material", {}) as Dictionary).get(String(enemy.hit_material), ""))
	if own is Dictionary:
		for start: String in (own as Dictionary).get("bones", {}):
			if String(bone).begins_with(start):
				return str(own["bones"][start])
		return str((own as Dictionary).get("default", ""))
	return str(own)


## 這個敵人這裡被砍開會流什麼（傷口用）；護甲還沒打穿、裡面沒有東西就是空的。
static func leaks(enemy: Enemy, bone: StringName, surface: StringName) -> Dictionary:
	if surface == &"armor" and enemy.health.ratio() > ARMOR_HOLDS:
		return {}
	return _fluids.get(fluid_of(enemy.data, bone), {})


## 護甲已經打穿、裡面會流血：打中的聲音底下多一層肉（材質的 sound_opened）。跟設定的「血」無關。
static func opened(enemy: Enemy, bone: StringName, surface: StringName) -> bool:
	return enemy != null and surface == &"armor" and bool(leaks(enemy, bone, surface).get("gore", false))


## 從傷口滴下來的一滴：一定夠大，落地留得下痕跡。
func drip(at: Vector2, velocity: Vector2, fluid: Dictionary) -> void:
	_throw(at, velocity, fluid)
	_size[posmod(_next - 1, DROPS)] = randf_range(LEAVES_MARK, lerpf(LEAVES_MARK, DROP_SIZE.y, 0.5))


## 傷口冒出來的那一小團霧是什麼顏色：和裡面流的一樣。
static func color_in(enemy: Enemy, bone: StringName) -> Color:
	var fluid: Dictionary = _fluids.get(fluid_of(enemy.data, bone), {}) if enemy != null else {}
	return fluid.get("color", HitFeedback.BLOOD)


## 資料檢查：回傳錯誤訊息清單（空 = 沒問題）。
static func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var fluids: Dictionary = data().get("fluids", {})
	if fluids.is_empty():
		errors.append("%s 沒有 fluids" % PATH)
	for id: String in fluids:
		for key in COLORS:
			if not Color.html_is_valid(str(fluids[id].get(key, ""))):
				errors.append("%s 的 fluids.%s.%s 不是顏色" % [PATH, id, key])
		if float(fluids[id].get("stays", 0.0)) <= FADE_TIME:
			errors.append("%s 的 fluids.%s.stays 要大於 %s 秒" % [PATH, id, FADE_TIME])
	var used: Array = (data().get("by_material", {}) as Dictionary).values()
	for own: Variant in (data().get("enemies", {}) as Dictionary).values():
		used.append_array((own["bones"] as Dictionary).values() + [own["default"]] if own is Dictionary else [own])
	for fluid: Variant in used:
		if str(fluid) != "" and not fluids.has(str(fluid)):
			errors.append("%s 用了 fluids 沒有的「%s」" % [PATH, fluid])
	return errors


## 敵人挨了一下。strength：0 輕、1 站不穩、2 重、3 打死；surface 是打在什麼材質上（護甲沒打穿就只有火花）。
static func hit(enemy: Enemy, info: DamageInfo, strength: int, surface: StringName) -> void:
	var field := Fx.spatter()
	if field == null or not info.contact_point.is_finite() or info.knockback == Vector2.ZERO:
		return
	var fluid: Dictionary = _fluids.get(fluid_of(enemy.data, info.bone), {})
	if fluid.is_empty() or (fluid.get("gore", false) and not Settings.get_blood()):
		return
	if surface == &"armor" and strength < 2 and not info.weak_hit and enemy.health.ratio() > ARMOR_HOLDS:
		return
	var now := GameClock.msec()
	if strength < 3 and now - int(_last.get(enemy.get_instance_id(), -REST_MSEC)) < REST_MSEC:
		return
	if _last.size() > DROPS:
		_last.clear()
	_last[enemy.get_instance_id()] = now
	var amount := Settings.get_feel_scale("particles") * (0.5 if LightQuality.tier() == LightQuality.Tier.LOW else 1.0)
	var count := ceili(COUNT[strength] * amount)
	var way := info.knockback.normalized()
	if info.is_projectile:
		field._burst_out(info.contact_point, _exit(enemy, info.contact_point, way), way, count, SPEED[strength], fluid)
	elif info.swing != 0.0:
		field._slash(info.contact_point, Vector2(signf(way.x) * 0.8, info.swing * 0.6).normalized(), signf(info.swing) * signf(way.x), count, SPEED[strength], fluid)
	else:
		field._burst(info.contact_point, Vector2(-way.x, -0.35).normalized(), ceili(count * 0.6), SPEED[strength] * 0.6, fluid)


## 子彈從身體另一邊的哪裡出來。
static func _exit(enemy: Enemy, at: Vector2, way: Vector2) -> Vector2:
	if enemy.hurtbox.outline == null:
		return at + way * enemy.data.body_size.x * 0.5
	var back := enemy.hurtbox.outline.enter(at + way * BODY_DEPTH, -way * BODY_DEPTH, 0.0, true)
	return at + way * BODY_DEPTH * (1.0 - back) if back >= 0.0 else at


## 從身體另一邊噴出去；那裡已經是牆就從牆面出來，是地板就從中彈的地方濺回來。
func _burst_out(from: Vector2, at: Vector2, way: Vector2, count: int, speed: float, fluid: Dictionary) -> void:
	_ray.from = from
	_ray.to = at + way
	var struck := get_world_2d().direct_space_state.intersect_ray(_ray) if from != at else {}
	if not struck.is_empty() and struck["normal"] != Vector2.ZERO:
		var normal: Vector2 = struck["normal"]
		at = struck["position"] + normal
		if normal.y < -0.5:
			at = from
			way = Vector2(-way.x * 0.7, -0.7).normalized()
			speed *= BACK
	_burst(at, way, count, speed, fluid)


## 順著 way 噴一小束。
func _burst(at: Vector2, way: Vector2, count: int, speed: float, fluid: Dictionary) -> void:
	for i in count:
		_throw(at, way.rotated(randf_range(-BULLET_CONE, BULLET_CONE)) * speed * randf_range(0.35, 1.0) + Vector2(0.0, -25.0), fluid)


## 順著刀甩出一道弧：大致排成一線，但快慢、粗細、間隔都不一樣。
func _slash(at: Vector2, way: Vector2, side: float, count: int, speed: float, fluid: Dictionary) -> void:
	for i in count:
		var along := pow(randf(), 0.7)
		var turn := lerpf(-SLASH_ARC, SLASH_ARC * 0.3, along) + randf_range(-0.12, 0.12)
		_throw(at + way * randf() * 5.0, way.rotated(turn * side) * speed * lerpf(0.4, 1.0, along) * randf_range(0.7, 1.15), fluid)


func _throw(at: Vector2, velocity: Vector2, fluid: Dictionary) -> void:
	_pos[_next] = at
	_vel[_next] = velocity
	_life[_next] = LIFE * randf_range(0.7, 1.0)
	_size[_next] = lerpf(DROP_SIZE.x, DROP_SIZE.y, pow(randf(), 1.6)) * float(fluid.get("size", 1.0))  # 細的多、粗的少
	_flown[_next] = 0.0
	_fluid[_next] = fluid
	_next = (_next + 1) % DROPS
	set_process(true)
	queue_redraw()


## 診斷：還在飛的、留在地上和牆上的。
func flying() -> int:
	var count := 0
	for left in _life:
		count += 1 if left > 0.0 else 0
	return count


func stains() -> Array[Dictionary]:
	return _stains


func _process(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	var busy := false
	for i in DROPS:
		if _life[i] <= 0.0:
			continue
		busy = true
		_life[i] -= delta
		_vel[i] = Vector2(_vel[i].x, _vel[i].y + GRAVITY * delta) * maxf(0.0, 1.0 - DRAG * delta)
		_ray.from = _pos[i]
		_ray.to = _pos[i] + _vel[i] * delta
		var struck := space.intersect_ray(_ray)
		if struck.is_empty():
			_pos[i] = _ray.to
			_flown[i] += _vel[i].length() * delta
			continue
		_life[i] = 0.0
		if _size[i] >= LEAVES_MARK:
			_land(space, struck, _size[i], _fluid[i])
	if busy:
		queue_redraw()
	for stain in _stains:
		stain["age"] += delta
	while not _stains.is_empty() and _stains[0]["age"] >= float(_stains[0]["fluid"]["stays"]):
		_stains.pop_front()
		_redraw_in = 0.0
	_redraw_in -= delta
	if _redraw_in <= 0.0:
		_redraw_in = REDRAW_EVERY
		_floor.queue_redraw()
	if not busy and _stains.is_empty():
		_floor.queue_redraw()
		set_process(false)


## 落在面上：順著那個面攤開，兩頭都要有東西托著，不伸出平台邊。會動的東西（門、車、升降台）上不留。
func _land(space: PhysicsDirectSpaceState2D, struck: Dictionary, size: float, fluid: Dictionary) -> void:
	if struck["collider"] is AnimatableBody2D or struck["collider"] is CharacterBody2D or struck["collider"] is RigidBody2D:
		return
	var at: Vector2 = struck["position"]
	var normal: Vector2 = struck["normal"]
	if normal == Vector2.ZERO:
		return
	var along := normal.orthogonal()
	var half := lerpf(STAIN_HALF.x, STAIN_HALF.y, clampf(inverse_lerp(LEAVES_MARK, DROP_SIZE.y, size), 0.0, 1.0)) * randf_range(0.8, 1.2)
	var reach := PackedFloat32Array([half, half])
	for side in 2:
		while reach[side] > 0.4 and not _held(space, at + along * reach[side] * (1.0 if side == 0 else -1.0), normal):
			reach[side] -= 0.6
	half = (reach[0] + reach[1]) * 0.5
	if half < 0.6:
		return
	if _stains.size() >= STAINS:
		_stains.pop_front()
	_stains.append({"at": at + along * (reach[0] - reach[1]) * 0.5, "along": along, "normal": normal, "half": half, "age": 0.0, "fluid": fluid, "seed": randf(), "wall": absf(normal.x) > 0.8})
	_redraw_in = 0.0


func _held(space: PhysicsDirectSpaceState2D, at: Vector2, normal: Vector2) -> bool:
	_ray.from = at + normal * 1.5
	_ray.to = at - normal * 1.5
	return not space.intersect_ray(_ray).is_empty()


func _draw() -> void:
	var shade := GunFx.ambient_shade()
	for i in DROPS:
		if _life[i] <= 0.0:
			continue
		var half := _size[i]
		var tail := _pos[i] - (_vel[i] * TAIL_TIME).limit_length(minf(TAIL_MOST, _flown[i]))
		var side := (_pos[i] - tail).orthogonal().normalized() * half
		var color := Color((_fluid[i]["color"] as Color) * shade, 1.0)
		if side != Vector2.ZERO:
			draw_primitive([tail, _pos[i] + side, _pos[i] - side], [color, color, color], [])
		draw_circle(_pos[i], half, color, true, -1.0, true)
		if half > 0.55:
			draw_circle(_pos[i] - Vector2(half, half) * 0.35, half * 0.3, Color((_fluid[i]["shine"] as Color) * shade, 0.9))


func _draw_stains() -> void:
	var shade := maxf(0.55, GunFx.ambient_shade())
	for stain in _stains:
		var fluid: Dictionary = stain["fluid"]
		var age: float = stain["age"]
		var wet := 1.0 - clampf(age / DRY_TIME, 0.0, 1.0)
		var fade := clampf((float(fluid["stays"]) - age) / FADE_TIME, 0.0, 1.0)
		var color := Color((fluid["dry"] as Color).lerp((fluid["color"] as Color), wet) * shade, 0.92 * fade)
		var along: Vector2 = stain["along"]
		var into: Vector2 = -stain["normal"]
		var half: float = stain["half"]
		var at: Vector2 = stain["at"]
		var odd: float = stain["seed"]
		var edge := PackedVector2Array([at - along * half - into * 0.2, at + along * half - into * 0.2])
		for k in 5:
			var t := lerpf(0.8, -0.8, k / 4.0)
			edge.append(at + along * half * t + into * STAIN_DEPTH * (0.45 + 0.75 * fposmod(sin((k + 1) * 12.9 + odd * 40.0) * 43.7, 1.0)))
		_floor.draw_colored_polygon(edge, color)
		if stain["wall"]:
			_run_down(at + into * 0.5, half, odd, age, float(fluid["stick"]), color)
		if wet > 0.0:
			_floor.draw_line(at - along * half * 0.5 - into * 0.1, at + along * half * 0.15 - into * 0.1, Color((fluid["shine"] as Color) * shade, 0.55 * wet * fade), 0.4)


## 牆上的往下流一條，流一會兒就停。
func _run_down(from: Vector2, half: float, odd: float, age: float, stick: float, color: Color) -> void:
	var down := half + RUN_LENGTH * stick * (0.4 + 0.6 * odd) * (1.0 - pow(1.0 - clampf(age / RUN_TIME, 0.0, 1.0), 2.0))
	var end := from + Vector2(0.0, down)
	_floor.draw_primitive([from + Vector2(-0.7, 0.0), from + Vector2(0.7, 0.0), end + Vector2(0.4, 0.0), end + Vector2(-0.4, 0.0)], [color, color, color, color], [])
	_floor.draw_circle(end, 0.6, color, true, -1.0, true)
