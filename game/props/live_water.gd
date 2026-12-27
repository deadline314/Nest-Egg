class_name LiveWater
extends Node2D
## 一灘會通電的積水：平靜 → 預警（水面閃動，敵人開始避開）→ 通電（站在水裡的人不分敵我觸電，跳起來就不會，格擋擋不住）→ 平靜。
## 什麼時候預警、通多久由使用它的東西決定：斷電纜（NE-400）與第六章廣播站屋頂（NE-560）。
## 原點在水面中央的地面上；觸電範圍和畫出來的水面一樣寬。

enum State { CALM, WARNING, LIVE }

## 通電時沿水面放電弧的間隔（秒），以及水面的高度（觸電範圍只在腳底附近，跳起來就碰不到）。
const ARC_EVERY := 0.07
const WATER_HEIGHT := 3.0
const SHOCK_HEIGHT := 7.0
## 站在通電的水裡，每隔幾秒被電一下。
const SHOCK_EVERY := 0.5
## 被水電到的機器抖幾秒、停幾秒動不了。
const JOLT_SECONDS := 0.65
const JOLT_STOP := 0.6
## 外殼絕緣、站在通電的水裡也沒事的受擊框所在的群組。
const INSULATED := &"insulated"
const WATER_COLOR := Color(0.32, 0.5, 0.62, 0.7)
const LIVE_COLOR := Color(0.55, 0.9, 1.0)
## 大片的水面看得進去多深；離水邊多近開始變薄變淡（往兩側攤開，不是一刀切齊）。
const DEPTH := 8.0
const SHORE := 26.0
## 水面沿著寬度切成幾段。
const STEPS := 24

var state: State = State.CALM
var width := 0.0
## 水面下還有多深（池子，NE-706）：泡在水裡的都會觸電。水由擁有它的東西畫（PumpSump），這裡只管觸電與水面的電弧。0＝地上的積水。
var depth := 0.0
## 選用：有東西把電帶進水裡時（絕緣巡檢器拖著的探頭）交給池子的主人照它的步調通電；沒有就當場通電。
var short_circuit: Callable
var hit_players: ContactHitbox
var hit_enemies: ContactHitbox
## 大片的水面：畫出清楚的水線、看得進去的水色與漂動的倒影，不靠光暈暗示範圍。
var open_surface := false
## 一整片水的其中一格：兩端不收成弧、也不自己抖，和隔壁那格接得起來。
var square_ends := false
## 接成一片時，[左, 右] 隔壁那格沒有通電（或沒有隔壁）：亮光在那一側的 END_FADE 像素內淡回平靜的水色，不會切成一塊長方形。
var dim_ends: Array[bool] = [false, false]
const END_FADE := 16.0
## 還沒通電時水面有多不安（0～1）：兩端的水邊抖得多厲害。
var unrest := 0.0

var _left := 0.0
var _arc_in := 0.0
var _time := 0.0
var _edge := PackedVector2Array()
var _fill := PackedVector2Array()
var _shade := PackedColorArray()
var _faces := PackedInt32Array()
var _ripple := PackedVector2Array()
var _rim := PackedColorArray()
var _ripple_shade := PackedColorArray()


## spares：回傳 true 的受擊框不受傷（例如穿絕緣靴的人）；沒寫的話，INSULATED 群組裡的機器不怕水裡的電。
func setup(p_width: float, damage: int, source: StringName, spares := Callable()) -> void:
	_ripple.resize(9)
	_ripple_shade.resize(9)
	width = p_width
	hit_players = _make_shock(Combat.Team.ENEMY, damage, source, spares)
	hit_enemies = _make_shock(Combat.Team.PLAYER, damage, source, spares)
	hit_enemies.status = HitStatusData.new()
	hit_enemies.status.kind = HitStatusData.Kind.SHOCK
	hit_enemies.status.seconds = JOLT_SECONDS
	hit_enemies.status.stop_time = JOLT_STOP


func _make_shock(team: Combat.Team, damage: int, source: StringName, spares: Callable) -> ContactHitbox:
	var box := ContactHitbox.new()
	add_child(box)
	box.setup(team, damage, source, Vector2(width, SHOCK_HEIGHT), Vector2(0.0, -SHOCK_HEIGHT * 0.5))
	box.knockback_override = Vector2(40.0, -160.0)
	box.bypass_guard = true  # 水裡的電流擋不住
	box.environmental = true
	box.repeat_every = SHOCK_EVERY
	box.active = false
	box.spares = spares if spares.is_valid() else _is_insulated
	return box


static func _is_insulated(hurtbox: Hurtbox) -> bool:
	return (hurtbox.main if hurtbox.main != null else hurtbox).is_in_group(INSULATED)


## 池子的水位變了：水面多寬、還有多深。
func reshape(p_width: float, p_depth: float) -> void:
	width = p_width
	depth = p_depth
	if state != State.CALM:
		HazardZones.register(self, rect().grow_individual(0.0, 0.0, 0.0, 2.0))
	for box: ContactHitbox in [hit_players, hit_enemies]:
		box.resize(Vector2(width, depth), Vector2(0.0, depth * 0.5))


## 觸電範圍在世界座標的矩形（測試與量測用）。
func rect() -> Rect2:
	if depth > 0.0:
		return Rect2(global_position + Vector2(-width * 0.5, 0.0), Vector2(width, depth))
	return Rect2(global_position + Vector2(-width * 0.5, -SHOCK_HEIGHT), Vector2(width, SHOCK_HEIGHT))


## 水面的左右範圍與高度（子彈打到時濺水花）。
func water_span() -> Vector2:
	return Vector2(global_position.x - width * 0.5, global_position.x + width * 0.5)


func surface_y() -> float:
	return global_position.y


func is_live() -> bool:
	return state == State.LIVE


## 預警一開始就讓敵人知道別踩進來（NE-408）；腳底剛好在水面上，所以範圍往下多留一點。
func warn() -> void:
	state = State.WARNING
	HazardZones.register(self, rect().grow_individual(0.0, 0.0, 0.0, 2.0))


func go_live(seconds: float) -> void:
	state = State.LIVE
	_left = seconds
	_arc_in = 0.0
	hit_players.active = true
	hit_enemies.active = true


## 帶電的東西碰到水。
func touch_live(seconds: float) -> void:
	if short_circuit.is_valid():
		short_circuit.call()
		return
	warn()
	go_live(seconds)


func calm() -> void:
	state = State.CALM
	unrest = 0.0
	hit_players.active = false
	hit_enemies.active = false
	HazardZones.unregister(self)
	queue_redraw()


func _enter_tree() -> void:
	WaterSurfaces.add(self)


func _exit_tree() -> void:
	WaterSurfaces.remove(self)
	HazardZones.unregister(self)


func _process(delta: float) -> void:
	_time += delta
	if state == State.LIVE:
		_left -= delta
		_arc_in -= delta
		if _arc_in <= 0.0:
			_arc_in = ARC_EVERY * (2.5 if Settings.get_reduce_flashes() else 1.0)
			var half := width * 0.5
			var x := randf_range(-half, half - 16.0)
			Fx.arc(global_position + Vector2(x, -1.0), global_position + Vector2(x + randf_range(10.0, 26.0), -1.0), LIVE_COLOR, 0.12, 1.2, 0.3, 0)
		if _left <= 0.0:
			calm()
	if state != State.CALM or open_surface:
		queue_redraw()


func _draw() -> void:
	if depth > 0.0:
		return
	var half := width * 0.5
	var water := WATER_COLOR
	if state == State.LIVE:
		var pulse := 0.5 if Settings.get_reduce_flashes() else 0.5 + 0.5 * sin(_time * 40.0)
		water = WATER_COLOR.lerp(Color(LIVE_COLOR, 0.8), 0.35 + 0.35 * pulse)
	elif state == State.WARNING:
		water = WATER_COLOR.lerp(Color(LIVE_COLOR, 0.7), 0.25 + 0.25 * sin(_time * 25.0))
	if open_surface:
		_draw_open_surface(half, water)
		return
	draw_texture_rect(LightKit.soft_texture(), Rect2(-half * 1.08, -WATER_HEIGHT * 1.4, half * 2.16, WATER_HEIGHT * 2.8), false, water)
	draw_line(Vector2(-half * 0.85, -WATER_HEIGHT * 0.6), Vector2(half * 0.85, -WATER_HEIGHT * 0.6), Color(0.8, 0.95, 1.0, 0.3), 1.0)  # 水面反光


## 積在凹處的一片水：地面那條亮邊在這裡斷開，換成一條水線，下面看得進去一點，有慢慢漂的倒影；快通電時兩端的水線先抖。
func _draw_open_surface(half: float, water: Color) -> void:
	var live := state == State.LIVE
	var shore := SHORE if state == State.CALM else SHORE * 0.25   # 會電人的時候，水邊要看得準
	var calm_flashes := Settings.get_reduce_flashes()
	_edge.resize(STEPS + 1)
	_fill.resize((STEPS + 1) * 2)
	_shade.resize((STEPS + 1) * 2)
	_rim.resize(STEPS + 1)
	if _faces.is_empty():   # 上下兩排點逐格接成三角形；交給引擎自己切會切出長條，兩側淡出就歪一邊
		for i in STEPS:
			_faces.append_array([i, i + 1, STEPS + 1 + i, i + 1, STEPS + 2 + i, STEPS + 1 + i])
	var rim := Color(0.74, 0.92, 1.0, 0.75 if state == State.CALM and unrest <= 0.0 else 0.95)
	var top := Color(water, 0.95).darkened(0.0 if live else 0.25)
	for i in STEPS + 1:
		var x := lerpf(-half, half, float(i) / STEPS)
		var from_end := 0.0 if square_ends else half - absf(x)
		var shiver := unrest * maxf(0.0, 1.0 - from_end / 30.0) * sin(_time * 38.0 + x * 1.7) * 1.6
		if live:
			shiver = sin(_time * 46.0 + x * 0.9) * (0.3 if calm_flashes else 0.9)
		_edge[i] = Vector2(x, -0.6 - absf(shiver))
		_fill[i] = _edge[i]
		var thin := 1.0 if square_ends else smoothstep(0.0, minf(shore, half), from_end)
		var shade := top
		if square_ends and live:
			var lit := minf(smoothstep(0.0, END_FADE, x + half) if dim_ends[0] else 1.0, smoothstep(0.0, END_FADE, half - x) if dim_ends[1] else 1.0)
			shade = Color(WATER_COLOR, 0.95).darkened(0.25).lerp(top, lit)
		_shade[i] = Color(shade, shade.a * thin)
		# 底下：中間深、往兩側攤薄，越往下越看不清。
		_fill[STEPS + 1 + i] = Vector2(x, 0.6 + DEPTH * (0.8 if square_ends else thin))
		_shade[STEPS + 1 + i] = Color(shade.darkened(0.45), (0.0 if square_ends else 0.35) * thin)
		_rim[i] = Color(rim, rim.a * thin)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _faces, _fill, _shade)
	for row in 3:
		var y := 2.4 + row * 2.3
		var reach := half * (0.82 - row * 0.2)
		var drift := sin(_time * 0.8 + row * 1.9) * 5.0
		for i in 9:
			_ripple[i] = Vector2(drift + lerpf(-reach, reach, i / 8.0), y + sin(_time * 1.6 + i * 1.3 + row * 2.0) * 0.25)   # 幾乎是平的一線：起伏大了會像畫在地面側邊的波浪符號
			_ripple_shade[i] = Color(0.7, 0.88, 1.0, ((0.42 if live else 0.26) - row * 0.07) * (1.0 - pow(absf(i - 4) / 4.0, 2.0)))
		draw_polyline_colors(_ripple, _ripple_shade, 0.8)
	draw_polyline_colors(_edge, _rim, 1.0)
