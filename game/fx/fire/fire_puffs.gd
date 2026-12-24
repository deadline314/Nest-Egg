class_name FirePuffs
extends FireFx
## 火的一種畫法（NE-601）：翻滾的火團。每一團自己飛、自己滾、自己熄，碰到人、牆、地會滑開往外捲，熄了變成黑煙往上飄。
## 火團怎麼翻是先用流體算好的六種連續圖（art_src/vfx/fire/puffs.py）；整批火團是一個 MultiMesh，色階一層畫一次，
## 所以團和團疊在一起是一整片火，輪廓只在最外面。全部畫在主角後面，臉和衣服不會被蓋住。

const SHEET_PATH := "res://art/vfx/fire/fire_puffs.png"
const SHADER := preload("res://game/fx/fire/fire_puffs.gdshader")
const VARIANTS := 6
const FRAMES := 16
const MAX_PUFFS := 96
const STRIDE := 12
## 由下往上每一層：顏色、門檻、快燒完時多燒掉多少、不透明度；前面 SMOKE_LAYERS 層是煙。
const LAYERS: Array[Array] = [
	[Color(0.022, 0.02, 0.022), 0.14, 0.0, 0.62], [Color(0.008, 0.007, 0.009), 0.34, 0.0, 0.6],
	[Color(0.33, 0.06, 0.03), 0.12, 0.3, 1.0], [Color(0.80, 0.21, 0.05), 0.24, 0.3, 1.0], [Color(1.0, 0.48, 0.11), 0.43, 0.4, 1.0], [Color(1.0, 0.78, 0.34), 0.7, 0.4, 1.0],
]
const SMOKE_LAYERS := 2
## 爆炸的火團不和別團連成一片：最後一層一團一團疊上去，每團自己有暗邊與亮的裡側。
const LUMP := VARIANTS * 2
const LIGHT_COLOR := Color(1.0, 0.5, 0.16)
## 半徑到這麼大，火團才用全速散開（油桶、燃料罐）。
const FULL_BLAST := 62.0
## 每一檔畫質：多久噴一團、火團放大多少（團少的時候補滿）、變成煙的機會倍率。
const BUDGET: Dictionary[int, Vector3] = {
	LightQuality.Tier.LOW: Vector3(0.03, 1.22, 0.5), LightQuality.Tier.MEDIUM: Vector3(0.021, 1.08, 0.8), LightQuality.Tier.HIGH: Vector3(0.016, 1.0, 1.0),
}
const DRAG := 3.4
## 噴流出口快、很快慢下來；碰到東西之後改用一般的阻力。JET_LIFT 也用來認出還沒碰到東西的火。
const JET_DRAG := 8.0
const JET_LIFT := 2.0
const JET_LIFE := Vector2(0.4, 0.56)
const BUOYANCY := 170.0
## 火飛到人和地板要這麼久：噴夠久了地上才積油。
const SOAK_TIME := 0.35
const POOL_TIME := 1.8
const POOL_HALF := 15.0
const MAX_POOLS := 4
## 比這個窄的是幾點餘火：火團少、也矮，滿了就不加，不會把真正的油火擠掉。
const POOL_FULL := 8.0
## 撞牆後往兩側滑開的比例、往上的機會、往外捲的力道（弧度／秒）。
const WALL_SPREAD := 0.62
const WALL_UP := 0.68
const WALL_CURL := 6.5
const WALL_PUSH := 150.0
## 撞牆後往兩側滑開至少這麼快：噴得弱的火一路往上浮，推得太輕就沒有一團會往下攤。
const WALL_SLIDE := 48.0
## 人的手腳：[頭, 尾, 半徑, 會不會冒火苗]；頭只擋火，不冒火。
const LIMBS: Array[Array] = [
	[&"head", &"head", 5.5, false], [&"hip", &"chest", 5.0, true], [&"chest", &"neck", 5.0, false],
	[&"leg_back_upper", &"leg_back_lower", 3.2, true], [&"leg_back_lower", &"foot_back", 2.4, true],
	[&"leg_front_upper", &"leg_front_lower", 3.4, true], [&"leg_front_lower", &"foot_front", 2.5, true],
	[&"arm_front_upper", &"arm_front_lower", 2.2, true], [&"arm_front_lower", &"hand_front", 1.8, true],
	[&"arm_back_upper", &"arm_back_lower", 2.2, true], [&"arm_back_lower", &"hand_back", 1.8, true],
]
const FLOOR_CHECK := 0.1

enum Kind { JET, SMALL, SMOKE }

static var _materials: Array[ShaderMaterial] = []
static var _loaded := false

var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()  # 0＝沒有在用
var _size := PackedVector2Array()  # 剛噴出、燒完時的大小
var _turn := PackedVector2Array()  # 角度、轉速
var _curl := PackedFloat32Array()  # 撞牆後往外捲
var _lift := PackedFloat32Array()
var _soot := PackedFloat32Array()  # 熄了變成煙的機會
var _look := PackedInt32Array()    # 第幾種，後半是上下翻的
var _kind := PackedByteArray()
var _dim := PackedFloat32Array()   # 火有多暗：爆炸的火團各不相同，才不會連成一整片白
var _ground := PackedFloat32Array()
var _next := 0
var _alive := 0

var _buffer := PackedFloat32Array()
var _mesh: MultiMesh
var _lump_layer: MultiMeshInstance2D
var _lumps := 0
var _due := 0.0
var _due_body := 0.0
var _due_flare := 0.0
var _soak := 0.0
var _floor_left := 0.0
var _floor_near := INF
var _floor_far := INF
var _heads := PackedVector2Array()
var _tails := PackedVector2Array()
var _odd := false
## 地上的油火：[中心, 半寬, 還剩幾秒, 全部幾秒, 下一團還要多久]
var _pools: Array[Array] = []
var _light: PointLight2D


func _init() -> void:
	super._init()
	z_index = WorldLayers.PLAYER_Z + WorldLayers.CHARACTER_MIN_Z - 1
	_pos.resize(MAX_PUFFS)
	_vel.resize(MAX_PUFFS)
	_age.resize(MAX_PUFFS)
	_life.resize(MAX_PUFFS)
	_size.resize(MAX_PUFFS)
	_turn.resize(MAX_PUFFS)
	_curl.resize(MAX_PUFFS)
	_lift.resize(MAX_PUFFS)
	_soot.resize(MAX_PUFFS)
	_look.resize(MAX_PUFFS)
	_kind.resize(MAX_PUFFS)
	_dim.resize(MAX_PUFFS)
	_ground.resize(MAX_PUFFS)
	_buffer.resize(MAX_PUFFS * STRIDE)


func _ready() -> void:
	_ensure_loaded()
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_2D
	_mesh.use_custom_data = true
	_mesh.mesh = RainLayer.unit_quad()
	_mesh.instance_count = MAX_PUFFS
	_mesh.visible_instance_count = 0
	for material_of_layer in _materials:
		var layer := MultiMeshInstance2D.new()
		layer.multimesh = _mesh
		layer.material = material_of_layer
		layer.light_mask = 0
		add_child(layer)
		RenderingServer.canvas_item_set_custom_rect(layer.get_canvas_item(), true, Rect2(-1.0e6, -1.0e6, 2.0e6, 2.0e6))
		_lump_layer = layer  # 最後加的那一層
	visible = false
	set_physics_process(false)


## 圖遺失時記錄一次、改用預設的白圖：火變成一塊一塊的色塊，會燒到人的地方不能看不見。
static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var sheet := load(SHEET_PATH) as Texture2D if ResourceLoader.exists(SHEET_PATH) else null
	if sheet == null:
		push_error("[FirePuffs] 火團的連續圖遺失：%s；改畫色塊" % SHEET_PATH)
	for i in LAYERS.size() + 1:
		var spec := LAYERS[mini(i, LAYERS.size() - 1)]
		var layer := ShaderMaterial.new()
		layer.shader = SHADER
		layer.set_shader_parameter(&"sheet", sheet)
		var tone: Color = spec[0]
		layer.set_shader_parameter(&"tone", Vector3(tone.r, tone.g, tone.b))
		layer.set_shader_parameter(&"cut", spec[1])
		layer.set_shader_parameter(&"age_cut", spec[2])
		layer.set_shader_parameter(&"opacity", spec[3])
		layer.set_shader_parameter(&"smoke", i < SMOKE_LAYERS)
		layer.set_shader_parameter(&"lump", i == LAYERS.size())
		_materials.append(layer)


func flare(from: Vector2, to: Vector2, amount: float, half := 4.0) -> void:
	set_physics_process(true)
	if _due_flare > 0.0:
		return
	var along := to - from
	var life := randf_range(0.26, 0.38)
	_puff(Kind.SMALL, from, along.rotated(randf_range(-0.2, 0.2)) * DRAG * 0.9 / (1.0 - exp(-DRAG * life)), life, Vector2(half * 1.3, half * 3.2) * lerpf(0.6, 1.0, amount), 0.5, 0.1, INF, along.angle())


func pool(at: Vector2, half: float, seconds: float, delay := 0.0) -> void:
	for spot in _pools:
		if (spot[0] as Vector2).distance_to(at) < half + float(spot[1]):  # 同一灘：續燒，不疊第二層
			spot[2] = maxf(spot[2], seconds)
			spot[3] = maxf(spot[3], seconds)
			return
	if _pools.size() >= MAX_POOLS:
		if half < POOL_FULL:
			return
		_pools.remove_at(0)
	_pools.append([at, half, seconds + delay, seconds + delay, delay])
	set_physics_process(true)


func gust(from: Vector2, direction: Vector2, reach: float, spread: float, count: int, size: float, stop := INF, floor_y := INF) -> bool:
	var budget := BUDGET[LightQuality.tier()]
	if LightQuality.tier() == LightQuality.Tier.LOW:
		count = ceili(count * 0.6)
	for i in count:
		var lean := lerpf(-spread, spread, (i + randf()) / count)
		var dir := direction.rotated(lean)
		var life := randf_range(0.2, 0.34)
		# 中間噴得遠、兩側短；前方有牆就停在牆前，靠浮力往上捲。每一團停在不同的深度，近的小、遠的大，火才從槍口一路連出去。
		var depth := fposmod(i * 0.618, 1.0)
		var far := reach * lerpf(0.08, 1.0, depth) * (1.0 - 0.45 * absf(lean) / maxf(spread, 0.01))
		var to := size * lerpf(0.55, 1.25, depth) * randf_range(0.9, 1.1) * budget.y
		far = clampf(far, 0.0, maxf(0.0, stop - to * 0.45))
		_puff(Kind.SMALL, from + dir * 2.0, dir * far * JET_DRAG / (1.0 - exp(-JET_DRAG * life)), life, Vector2(size * 0.35, to), JET_LIFT, 0.3, floor_y, dir.angle(), 0.5 * depth + randf_range(0.0, 0.2))  # 越外面越暗紅，才看得出一團一團
	return true


func burst(at: Vector2, radius: float, floor_y := INF) -> bool:
	var grounded := floor_y < INF
	var budget := BUDGET[LightQuality.tier()]
	var tight := clampf(radius / FULL_BLAST, 0.5, 1.0)  # 小爆炸的火團要擠在一起，散太開就只剩幾塊各飄各的
	var ground := floor_y if grounded else Fx.floor_y_below(at, radius * 2.5)  # 在空中炸開，往下的火也只能落到地面
	var count := roundi(clampf(radius * 0.36, 15.0, 22.0) * (0.65 if LightQuality.tier() == LightQuality.Tier.LOW else 1.0))
	var outer := count - roundi(count * 0.42)
	for i in count:
		var middle := i >= outer  # 四成留在中間，散開後底下才不會空一塊；後畫，亮的疊在暗的上面。小一點，才不會一大團光滑的蓋住其他的
		var share := (float(i - outer) if middle else float(i)) + randf_range(-0.2, 1.2)
		var angle := (-PI if grounded else 0.0) + (PI if grounded else TAU) * share / float(count - outer if middle else outer)
		var out := Vector2.from_angle(angle)
		var speed := radius * tight * (randf_range(0.6, 1.6) if middle else randf_range(1.9, 4.6))
		_puff(Kind.SMALL, at + out * radius * randf_range(0.05, 0.25), out * speed, randf_range(0.42, 0.72), Vector2(0.42, 0.75) * radius * (randf_range(0.55, 0.9) if middle else randf_range(0.65, 1.25)) * budget.y,
				0.7 * tight, 0.6 * tight, ground, angle, randf_range(0.0, 0.3) if middle else randf_range(0.42, 0.85), true)
	return true


func is_burning() -> bool:
	return _fed or _alive > 0 or not _pools.is_empty() or _cling > 0.0


func tip() -> float:
	var far := 0.0
	for i in MAX_PUFFS:
		if _life[i] > 0.0 and _kind[i] == Kind.JET:
			far = maxf(far, (_pos[i] - _from).dot(_dir))
	return far


func _puff(kind: Kind, at: Vector2, velocity: Vector2, life: float, size: Vector2, lift: float, soot: float, ground: float, lean: float, dim := 0.0, lump := false) -> void:
	var i := _next
	_next = (_next + 1) % MAX_PUFFS
	_kind[i] = kind
	_dim[i] = dim
	_pos[i] = at
	_vel[i] = velocity
	_age[i] = 0.0
	_life[i] = life
	_size[i] = size
	_lift[i] = lift
	_soot[i] = soot
	_ground[i] = ground
	_curl[i] = 0.0
	_turn[i] = Vector2(lean, randf_range(-3.0, 3.0))
	_look[i] = randi() % (VARIANTS * 2) + (LUMP if lump else 0)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_time += delta
	var budget := BUDGET[LightQuality.tier()]
	var limbs := _find_limbs()
	if _fed:
		_feed_jet(delta, budget)
	else:
		_soak = 0.0
	if _cling > 0.0:
		_feed_body(delta, budget, limbs)
	_feed_pools(delta, budget)
	_due_flare = budget.x * 2.4 if _due_flare <= 0.0 else _due_flare - delta
	_odd = not _odd
	_alive = 0
	_lumps = 0
	for i in MAX_PUFFS:
		if _life[i] > 0.0:
			_step(i, delta, limbs, budget.z)
	_mesh.visible_instance_count = _alive
	if _alive > 0:
		_mesh.buffer = _buffer
	visible = _alive > 0
	_lump_layer.visible = _lumps > 0  # 沒有爆炸就不多畫一層
	_shine()
	_cling = 0.0
	_cling_rig = null
	_fed = false
	if not is_burning() and _due_flare <= 0.0:
		set_physics_process(false)


func _feed_jet(delta: float, budget: Vector3) -> void:
	var power := clampf(_aim / FULL_REACH, 0.0, 1.0)
	_floor_left -= delta
	if _floor_left <= 0.0:  # 腳下與火的盡頭各量一次地面，中間以一半為界：火會從平台邊緣掉下去，不會浮在空中攤開
		_floor_left = FLOOR_CHECK
		_floor_near = Fx.floor_y_below(_from, 90.0)
		_floor_far = Fx.floor_y_below(_far_end(), 90.0)
	_due -= delta
	while _due <= 0.0:
		_due += budget.x
		var life := randf_range(JET_LIFE.x, JET_LIFE.y) * lerpf(0.45, 1.0, power)
		var sway := 0.05 * sin(_time * 17.0) + 0.04 * sin(_time * 29.0 + 1.0) + randf_range(-0.05, 0.05)
		var speed := _aim * randf_range(0.8, 0.95) * JET_DRAG / (1.0 - exp(-JET_DRAG * life))
		_puff(Kind.JET, _from + _dir * randf_range(1.0, 5.0), _dir.rotated(sway) * speed, life, Vector2(7.0, randf_range(20.0, 31.0) * budget.y) * lerpf(0.4, 1.0, power),
				JET_LIFT, 0.4, INF, _dir.angle())
	_soak = _soak + delta if _reach > FULL_REACH * 0.8 else 0.0
	if _soak > SOAK_TIME and _floor_far < INF:
		Fx.burn_ground(Vector2(_far_end().x, _floor_far), POOL_HALF, POOL_TIME)


func _far_end() -> Vector2:
	return _from + _dir * maxf(0.0, minf(_reach * 0.9, minf(_stop, _wall) - POOL_HALF - 1.0))  # 離牆一灘火的距離：地上的火不伸進牆裡，也不會從牆裡面往下量


## 沿著身體後面的輪廓冒小火苗，由下往上；往身體動的反方向斜。
func _feed_body(delta: float, budget: Vector3, limbs: int) -> void:
	_due_body -= delta
	if _due_body > 0.0:
		return
	_due_body = budget.x * 1.3
	var at := _cling_bounds.position + _cling_bounds.size * Vector2(randf_range(0.2, 0.8), randf_range(0.35, 0.95))
	if limbs > 0:
		var k := randi_range(1, limbs - 1)
		if LIMBS[k][3]:
			var along := _tails[k] - _heads[k]
			at = _heads[k] + along * randf() + along.orthogonal().normalized() * float(LIMBS[k][2]) * (1.0 if randf() < 0.5 else -1.0)
	_puff(Kind.SMALL, at, Vector2(randf_range(-8.0, 8.0), -24.0) + _cling_drift * 0.45, randf_range(0.26, 0.42), Vector2(6.0, 13.0) * lerpf(0.55, 1.0, _cling), 0.8, 0.14, INF, -PI * 0.5, randf_range(0.0, 0.4))


func _feed_pools(delta: float, budget: Vector3) -> void:
	for k in range(_pools.size() - 1, -1, -1):
		var spot := _pools[k]
		spot[2] = float(spot[2]) - delta
		if float(spot[2]) <= 0.0:
			_pools.remove_at(k)
			continue
		spot[4] = float(spot[4]) - delta
		if float(spot[4]) > 0.0:
			continue
		var left := sqrt(float(spot[2]) / float(spot[3]))
		var full := minf(1.0, float(spot[1]) / POOL_FULL)
		spot[4] = budget.x * 1.6 / (left * full)
		var centre: Vector2 = spot[0]
		_puff(Kind.SMALL, centre + Vector2(randf_range(-1.0, 1.0) * float(spot[1]) * left, -2.0), Vector2(randf_range(-10.0, 10.0), -14.0), randf_range(0.3, 0.48),
				Vector2(7.0, 14.0) * lerpf(0.5, 1.0, left) * lerpf(0.35, 1.0, full), 0.4, 0.2, centre.y, -PI * 0.5, randf_range(0.0, 0.35))


## 現在的手腳在哪裡；回傳有幾段，沒有骨架是 0。
func _find_limbs() -> int:
	if _cling <= 0.0 or not is_instance_valid(_cling_rig) or not _cling_rig.is_valid():
		return 0
	_heads.resize(LIMBS.size())
	_tails.resize(LIMBS.size())
	for k in LIMBS.size():
		if not _cling_rig.has_bone(LIMBS[k][0]) or not _cling_rig.has_bone(LIMBS[k][1]):
			return 0
		_heads[k] = _cling_rig.bone(LIMBS[k][0]).global_position
		_tails[k] = _cling_rig.bone(LIMBS[k][1]).global_position
	_tails[0].y -= 6.0  # 頭的骨頭在下巴，往上到頭頂
	return LIMBS.size()


func _step(i: int, delta: float, limbs: int, soot: float) -> void:
	var age := _age[i] + delta
	var life := _life[i]
	if age >= life:
		if _kind[i] == Kind.SMOKE or randf() >= _soot[i] * soot:
			_life[i] = 0.0
			return
		_to_smoke(i)
		age = 0.0
		life = _life[i]
	var go := _vel[i] * exp(-(JET_DRAG if _lift[i] == JET_LIFT else DRAG) * delta)
	go.y -= BUOYANCY * _lift[i] * delta
	if _curl[i] != 0.0:
		go = go.rotated(_curl[i] * delta)
		_curl[i] = move_toward(_curl[i], 0.0, WALL_CURL * 1.6 * delta)
	var at := _pos[i] + go * delta
	var u := age / life
	var size := lerpf(_size[i].x, _size[i].y, 1.0 - exp(-3.0 * u))
	var room := size * 0.3
	var ground := _ground[i]
	if _kind[i] == Kind.JET:
		var along := (at - _from).dot(_dir)
		ground = _floor_near if along < _reach * 0.5 else _floor_far
		var over := along + size * 0.42 - _wall
		if over > 0.0:
			at -= _dir * over
			var into := go.dot(_dir)
			if into > 0.0:
				go -= _dir * maxf(0.0, into - WALL_PUSH)  # 太近時衝得太猛，會捲回噴火的人臉上
				into = minf(into, WALL_PUSH)
				# 往上或往下滑開，越滑越往外捲，捲回來的火離開牆面。
				var slide := Vector2.UP if randf() < WALL_UP else Vector2.DOWN
				go = -_dir * into * 0.1 + slide * maxf(WALL_SLIDE, maxf(0.0, go.dot(slide)) + into * WALL_SPREAD)
				_curl[i] = signf(slide.cross(-_dir)) * WALL_CURL
				_life[i] = minf(life, age + 0.34)
				_lift[i] = 1.0
		if limbs > 0 and (i % 2 == 0) == _odd:  # 一半一格輪流算
			for k in limbs:
				var near := Geometry2D.get_closest_point_to_segment(at, _heads[k], _tails[k])
				var away := at - near
				var gap := float(LIMBS[k][2]) + room - away.length()
				if gap <= 0.0 or away.length_squared() < 0.0001:
					continue
				var normal := away.normalized()
				var into := minf(0.0, go.dot(normal))
				var tangent := normal.orthogonal()
				if tangent.y > 0.0 and randf() < 0.7:
					tangent = -tangent
				go += -normal * into + tangent * absf(into) * 0.42
				at += normal * minf(gap, 3.0)
				_life[i] = minf(_life[i], age + 0.22)  # 碰到人的火比較快燒完、也升得慢，不會竄成比人還高的一大片
				_lift[i] = 0.45
	elif _kind[i] == Kind.SMOKE:  # 煙也不穿牆
		at -= _dir * maxf(0.0, (at - _from).dot(_dir) + size * 0.42 - _wall)
	if at.y > ground - room * 1.2:
		at.y = ground - room * 1.2
		go = Vector2(go.x + signf(go.x) * absf(go.y) * 0.5, minf(0.0, -absf(go.y) * 0.1))
	_age[i] = age
	_vel[i] = go
	_pos[i] = at
	_turn[i].x += _turn[i].y * delta
	_write(i, u, size * 1.5)


## 熄了：同一團接著變成黑煙，慢慢變大往上飄。
func _to_smoke(i: int) -> void:
	var size := lerpf(_size[i].x, _size[i].y, 0.95)
	_kind[i] = Kind.SMOKE
	_life[i] = randf_range(0.7, 1.15)
	_size[i] = Vector2(size, size * 1.55)
	_lift[i] = 0.42
	_curl[i] = 0.0
	_turn[i].y *= 0.35


func _write(i: int, u: float, size: float) -> void:
	var at := _pos[i]
	var x := Vector2.from_angle(_turn[i].x) * size
	var y := x.orthogonal() * (-1.0 if _look[i] % LUMP < VARIANTS else 1.0)  # orthogonal 是逆時針，所以沒有翻的要取負
	var origin := at - (x + y) * 0.5
	var smoke := _kind[i] == Kind.SMOKE
	var n := _alive * STRIDE
	_buffer[n] = x.x
	_buffer[n + 1] = y.x
	_buffer[n + 3] = origin.x
	_buffer[n + 4] = x.y
	_buffer[n + 5] = y.y
	_buffer[n + 7] = origin.y
	var lump := _look[i] >= LUMP
	_buffer[n + 8] = float(mini(FRAMES - 1, int((0.45 + 0.35 * u if smoke else lerpf(0.2, 1.0, u) if lump else u) * FRAMES)))  # 連續圖的頭幾張還是一塊實心，爆炸從捲起來之後播
	_buffer[n + 9] = float(_look[i] % VARIANTS + (VARIANTS if lump else 0))
	_buffer[n + 10] = u
	_buffer[n + 11] = 1.0 if smoke else _dim[i]
	_lumps += int(lump)
	_alive += 1


## 地上和身上的火照亮周圍：放低一點，只照到朝著火的那一側。噴射的火光由擁有者自己開。
func _shine() -> void:
	var want := 0.0
	var at := Vector2.ZERO
	if not _pools.is_empty():
		var spot: Array = _pools[-1]
		want = 0.9 * sqrt(float(spot[2]) / float(spot[3]))
		at = (spot[0] as Vector2) + Vector2(0.0, -10.0)
	elif _cling > 0.0:
		want = 0.6 * _cling
		at = _cling_bounds.get_center() + Vector2(0.0, _cling_bounds.size.y * 0.25)
	if want <= 0.0:
		if _light != null:
			_light.enabled = false
		return
	if _light == null:
		_light = LightKit.create_point_light(LIGHT_COLOR, 80.0, 0.0, false, false)
		_light.height = 34.0
		add_child(_light)
	_light.enabled = true
	_light.global_position = at
	_light.energy = want * (1.0 + 0.16 * Settings.flash_scale() * (sin(_time * 31.0) * sin(_time * 13.0 + 1.0) + 0.6 * sin(_time * 47.0)))
