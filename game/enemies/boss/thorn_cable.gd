class_name ThornCable
extends Node2D
## 棘桿尾的接地銅纜與纜頭的夾子（NE-560）：召雷時夾在線圈塔的端子上（打得掉），甩纜時在頭上轉兩圈再拋出去。
## 這裡只管纜頭在哪裡、銅纜怎麼垂、畫成什麼樣子；什麼時候夾、什麼時候甩由 ThornStorm 與 ThornWhip 決定。
## 電弧與火花走 Fx 的物件池，線的頂點是固定長度的陣列。

signal broken
## 卡在排水孔裡的纜頭被打飛，落回他腳邊了。
signal came_back

enum State { STOWED, HAND, FLYING, BITING, LOOSE, REELING, SPINNING, LYING, STUCK, FLUNG }

## 銅纜畫出來的粗細（像素）。
const THICKNESS := 2.4
const LIVE_COLOR := Color(0.62, 0.86, 1.0)
## 夾子可以打的橙光：和胸口弱點同一個意思，比預警黃更偏橙，紅圈亮著時也分得出來。
const CLAMP_GLOW := Color(1.15, 0.56, 0.16)
const POINTS := 20
const CLAMP_SIZE := Vector2(18.0, 18.0)
## 收回銅纜的速度（像素／秒）。
const REEL_SPEED := 170.0
## 攤在地上時離他腳邊多遠開始貼地。
const SLOPE := 22.0
const FLUNG_TIME := 0.26

var state: State = State.STOWED
## 夾在哪一側的端子：-1 左、1 右。
var side := 1
## 纜頭的位置（世界座標）。
var at := Vector2.ZERO
var hurtbox: Hurtbox
var health: HealthComponent
var points := PackedVector2Array()
## 銅纜帶電：沿線跑一個亮點，貼地的那一段偶爾冒小電弧。
var live := false

var _boss: ThornBoss
var _velocity := Vector2.ZERO
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _arch := 14.0
var _shake := 0.0
var _anim := 0.0
var _pulse_run := -1.0
var _arc_in := 0.0
## 還要多久才開始收。
var _reel_in := 0.0
## 甩纜時整條線從手上出去；夾端子時從桿尾出去。
var _held := false
var _flung := 0.0
var _ray := PhysicsRayQueryParameters2D.new()
## 夾子的橙光與線上的亮點要在所有人前面。
var _front: Node2D
var _fx: TelegraphFx


func _init() -> void:
	name = "Cable"
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1
	points.resize(POINTS)


## 夾子的耐久寫在頭目資料的 hooks.clamp_health；缺漏時記錯誤並用 9。
func setup(boss: ThornBoss, hooks: Dictionary) -> void:
	_boss = boss
	global_position = Vector2.ZERO
	health = HealthComponent.new()
	add_child(health)
	var durability := int(hooks.get("clamp_health", 0)) if hooks.get("clamp_health") is float or hooks.get("clamp_health") is int else 0
	if durability <= 0:
		push_error("[ThornCable] data/bosses/%s.json 的 hooks.clamp_health 要是大於 0 的整數（目前 %s），改用 9" % [boss.data.id, hooks.get("clamp_health")])
		durability = 9
	health.setup(durability, 0.0)
	hurtbox = Hurtbox.new()
	add_child(hurtbox)
	hurtbox.setup(Combat.Team.ENEMY, health, CLAMP_SIZE)
	hurtbox.hit_material = &"metal"
	hurtbox.enabled = false
	hurtbox.hit_received.connect(_on_hit)
	health.died.connect(func(_info: DamageInfo) -> void: _break_off())
	_front = Node2D.new()
	_front.z_index = WorldLayers.ABOVE_CHARACTERS - z_index
	_front.material = TelegraphFx.shared_material()
	_front.light_mask = 0
	_front.draw.connect(_draw_front)
	add_child(_front)


func is_out() -> bool:
	return state != State.STOWED


## 夾子回到手上，損傷不留到下一次。held：線從手上出去（甩纜）而不是桿尾。
func take(held := false) -> void:
	state = State.HAND
	health.setup(health.max_health, 0.0)
	live = false
	_held = held
	_reel_in = 0.0
	_pulse_run = -1.0
	at = _boss.hand_point()


## 從手上拋向 to；之後由 fly 給進度，arch 是中途抬多高。
func throw(to: Vector2, arch: float) -> void:
	state = State.FLYING
	_from = at
	_to = to
	_arch = arch


func fly(t: float) -> void:
	var step := clampf(t, 0.0, 1.0)
	at = _from.lerp(_to, step) + Vector2(0.0, -_arch * sin(step * PI))


## 咬上端子，開始可以打。
func bite(terminal: Vector2) -> void:
	state = State.BITING
	at = terminal
	hurtbox.global_position = at
	hurtbox.enabled = true
	Sfx.play(&"latch_bolt", 2.0, 0.0, 1, 1.15)
	Fx.sparks(at, Palette.WARNING, 4, 110.0, 0.25)


## 在頭上轉：turns 是轉到第幾圈，radius 是圈的大小（側面看是壓扁的）。
func spin(turns: float, radius: Vector2) -> void:
	state = State.SPINNING
	at = _boss.hand_point() + Vector2(0.0, -5.0) + Vector2.from_angle(turns * TAU + PI * 0.5) * radius


## 落在地上：整條線貼著地面躺好，躺到收回為止。
func lie(point: Vector2) -> void:
	state = State.LYING
	at = point
	_lay_down()


## 纜頭卡在排水孔裡：打得到，一打就整條彈回他腳邊。
func stick() -> void:
	state = State.STUCK
	live = true
	hurtbox.global_position = at
	hurtbox.enabled = true
	Sfx.play(&"latch_bolt", -1.0, 0.0, 1, 0.75)


## 纜頭飛回他腳邊。
func fling() -> void:
	state = State.FLUNG
	hurtbox.enabled = false
	live = true
	_flung = 0.0
	_from = at
	Fx.sparks(at, LIVE_COLOR, 8, 200.0, 0.3, Vector2.UP, 1.6)
	Sfx.play(&"cable_cut", 0.0, 0.03, 2)


## 主雷沿著線跑一趟，從桿子到夾子。
func run_pulse() -> void:
	_pulse_run = 0.0


## 亮點還在線上跑。
func is_pulsing() -> bool:
	return _pulse_run >= 0.0


## delay：先讓電沿著線跑完再收。
func reel(delay := 0.0) -> void:
	hurtbox.enabled = false
	live = false
	_reel_in = delay
	if state != State.STOWED and delay <= 0.0:
		state = State.REELING


func _on_hit(_info: DamageInfo) -> void:
	_shake = 1.0
	Fx.sparks(at, Palette.WARNING, 3, 130.0, 0.2)
	if state == State.STUCK:
		fling()


func _break_off() -> void:
	if state != State.BITING:
		return
	state = State.LOOSE
	hurtbox.enabled = false
	_velocity = Vector2(side * 60.0, -150.0)
	Fx.sparks(at, Palette.WARNING, 8, 200.0, 0.35)
	Sfx.play(&"cable_cut", 0.0, 0.03, 2)
	Feel.shake_strength(2.5, 0.12)
	broken.emit()


## 從纜頭往回算，線貼著地面的那一段（世界座標的左右界與地面高度）；沒有就只有纜頭附近。
func ground_run() -> Rect2:
	var left := at.x - 14.0
	var right := at.x + 14.0
	for i in range(POINTS - 1, -1, -1):
		if absf(points[i].y - at.y) > 5.0:
			break
		left = minf(left, points[i].x)
		right = maxf(right, points[i].x)
	return Rect2(left, at.y - LiveWater.SHOCK_HEIGHT, right - left, LiveWater.SHOCK_HEIGHT + 2.0)


## 躺在地上的線：每個頂點貼著它下面最上層的地面（跨過屋脊時線搭在屋脊上），離手近的一小段斜斜下來。
func _lay_down() -> void:
	var hand := _boss.hand_point()
	var space := get_world_2d().direct_space_state
	var direction := signf(at.x - hand.x)
	for i in POINTS:
		var x := lerpf(hand.x, at.x, float(i) / (POINTS - 1))
		_ray.from = Vector2(x, minf(at.y, _boss.global_position.y) - 44.0)
		_ray.to = _ray.from + Vector2(0.0, 160.0)
		_ray.collision_mask = Layers.WORLD
		var hit := space.intersect_ray(_ray)
		var ground: float = (hit["position"] as Vector2).y - 1.0 if not hit.is_empty() else at.y
		if at.y < _boss.global_position.y - 40.0:
			# 打上側道：線從手斜斜拉上去，只有最後一段躺在走道上。
			points[i] = Vector2(x, lerpf(hand.y, at.y, clampf((x - hand.x) * direction / maxf(1.0, absf(at.x - hand.x) - 26.0), 0.0, 1.0)))
			continue
		var sloped := lerpf(hand.y, minf(ground, at.y), clampf((x - hand.x) * direction / SLOPE, 0.0, 1.0))
		points[i] = Vector2(x, minf(ground, sloped))
	points[POINTS - 1] = at


func _process(delta: float) -> void:
	if _boss == null:
		return
	_anim += delta
	_shake = move_toward(_shake, 0.0, delta * 6.0)
	if _pulse_run >= 0.0:
		_pulse_run += delta / 0.2
		if _pulse_run >= 1.0:
			_pulse_run = -1.0
	if _reel_in > 0.0:
		_reel_in -= delta
		if _reel_in <= 0.0:
			reel()
	_move(delta)
	if state == State.STOWED:
		visible = false
		return
	visible = true
	if state != State.LYING and state != State.STUCK:
		_hang()
	elif live:
		_crackle(delta)
	queue_redraw()
	_front.queue_redraw()


func _move(delta: float) -> void:
	match state:
		State.STOWED:
			at = _boss.cable_root()
		State.HAND:
			at = _boss.hand_point()
		State.REELING:
			var home := _boss.hand_point() if _held else _boss.cable_root()
			at = at.move_toward(home, REEL_SPEED * delta)
			if at.distance_to(home) < 3.0:
				state = State.STOWED
				_held = false
		State.FLUNG:
			_flung = minf(1.0, _flung + delta / FLUNG_TIME)
			at = _from.lerp(_boss.global_position + Vector2(0.0, -4.0), _flung) + Vector2(0.0, -20.0 * sin(_flung * PI))
			if _flung >= 1.0:
				live = false
				state = State.LOOSE
				_velocity = Vector2.ZERO
				came_back.emit()
		State.LOOSE:
			var floor_y := _boss.spawn_floor() - 3.0
			if at.y < floor_y or _velocity.y < 0.0:
				_velocity.y += 700.0 * delta
				at += _velocity * delta
				if at.y >= floor_y:
					at.y = floor_y
					_velocity = Vector2.ZERO
					Sfx.play(&"land_metal", -4.0, 0.05, 0, 1.4)


## 帶電的線貼地的那一段：每隔一小段時間一道小電弧。
func _crackle(delta: float) -> void:
	_arc_in -= delta
	if _arc_in > 0.0:
		return
	_arc_in = LiveWater.ARC_EVERY * (2.5 if Settings.get_reduce_flashes() else 1.4)
	var run := ground_run()
	var x := randf_range(run.position.x, maxf(run.position.x, run.end.x - 14.0))
	Fx.arc(Vector2(x, at.y - 1.0), Vector2(minf(run.end.x, x + randf_range(9.0, 18.0)), at.y - 1.0), LIVE_COLOR, 0.12, 1.1, 0.35, 0)


## 垂著的線：從桿尾（甩纜時從手）到纜頭；離得越遠垂得越少，掉下來時整條攤在地上。
func _hang() -> void:
	var from := _boss.hand_point() if _held else _boss.cable_root()
	var reach := absf(at.x - from.x)
	var sag := clampf(22.0 - reach * 0.16, 4.0, 18.0) if state != State.SPINNING else 0.0
	var floor_y := (_boss.spawn_floor() if state in [State.LOOSE, State.BITING] else _boss.global_position.y) - 1.0
	for i in POINTS:
		var t := float(i) / (POINTS - 1)
		var point := from.lerp(at, t) + Vector2(0.0, sag * 4.0 * t * (1.0 - t))
		if state == State.LOOSE:
			point.y = minf(floor_y, point.y + 10.0 * sin(t * PI))
		points[i] = Vector2(point.x, minf(point.y, floor_y))


func _draw() -> void:
	GearArt.draw_cable(self, &"copper_cable", points, THICKNESS)
	_draw_clamp()


## 夾子：上下兩片帶齒的鉗口、後面兩根把手與彈簧。損傷越多鉗口張得越開。
func _draw_clamp() -> void:
	var facing := float(side)
	var wear := 1.0 - float(health.current) / maxf(1.0, health.max_health)
	var open := 0.16 + 0.34 * wear if state == State.BITING else 0.5
	var angle := 0.0
	match state:
		State.BITING, State.HAND:
			angle = PI if facing > 0.0 else 0.0
		State.FLYING, State.FLUNG:
			angle = _anim * 9.0 if at != _to or state == State.FLUNG else (PI if facing > 0.0 else 0.0)
		State.SPINNING:
			angle = (at - _boss.hand_point()).angle()
		State.LYING, State.STUCK:
			angle = 0.0 if at.x >= _boss.global_position.x else PI
	var center := at + (Vector2(facing * 4.0, sin(_anim * 70.0) * _shake * 1.2) if state == State.BITING or state == State.HAND else Vector2.ZERO)
	for jaw: float in [-1.0, 1.0]:
		GearArt.draw(self, &"clamp_jaw", center, angle + jaw * open * 0.5, jaw > 0.0)


func _draw_front() -> void:
	if _pulse_run >= 0.0:
		_draw_bead(_pulse_run)
	elif live:
		_draw_bead(fposmod(_anim * 3.2, 1.0))


## 夾子咬著而且打得斷：接點過熱發紅、往外跳電。
func _physics_process(_delta: float) -> void:
	if state not in [State.BITING, State.STUCK] or not hurtbox.enabled:
		return
	if _fx == null:
		_fx = TelegraphFx.attach(self)
	var joint := at + Vector2(side * 2.0, 0.0)
	var pulse := 0.5 + 0.5 * sin(_anim * 9.0)
	_fx.charge(joint, 0.45 + 0.25 * pulse, CLAMP_GLOW, 9.0)
	_fx.arc(joint + Vector2(-7.0, 4.0), joint + Vector2(7.0, -5.0), 0.4 + 0.3 * pulse, CLAMP_GLOW, 6.0)


## 電順著銅纜竄過去的那一小段。
func _draw_bead(t: float) -> void:
	var head := clampi(int(t * (POINTS - 1)), 1, POINTS - 1)
	for i in range(maxi(1, head - 2), head + 1):
		TelegraphFx.paint_arc(_front, points[i - 1], points[i], 0.9, LIVE_COLOR, 5.0)
