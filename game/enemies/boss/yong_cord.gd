class_name YongCord
extends Node2D
## 阿勇背後那條線（NE-650）：從背上的電池拖在地上，接到牆邊的箱子，再接到小薇床底下那台終端。整場都看得到。
## 終端平常是暗的；換到第三段時電沿著線跑過去，它自己亮起來。線拔掉以後從他背上鬆開、掉在地上，終端的燈從急著閃慢成一亮一暗。
## 什麼時候跑、亮、掉由 YongBoss 決定。

const THICKNESS := 1.7
## 字出在講話的東西上面 MapBubbles.HEAD_HEIGHT，螢幕沒有人那麼高，往下移這麼多。
const VOICE_BELOW := Vector2(0.0, 30.0)
const TINT := Color(0.62, 0.58, 0.62)
const LIVE_COLOR := Color(0.5, 1.0, 0.65)
## 插在背上的哪裡（胸口骨頭的座標）、離地多高算躺在地上、離他多遠開始貼地。
const SOCKET := Vector2(-7.5, -5.0)
const LYING := 0.8
const SLOPE := 24.0
const RISE_POINTS := 8
const LIE_POINTS := 12
## 演出裡他走路時，每走幾像素線就在地上拖一聲。
const DRAG_STEP := 24.0
## 握在手裡時：掌心離手腕多遠、從背上到手裡用幾個點、握住要幾秒。
const PALM_AT := Vector2(5.0, 1.0)
const GRIP_POINTS := 3
const GRIP_TIME := 0.12
## 亮著的一小段有多長（全長的幾成）、亮起來之後多快閃一次（秒）、暗的時候剩多少。
const BEAD := 0.05
const BLINK := 0.42
const BLINK_LOW := 0.35
## 線拔掉以後：一亮一暗要幾秒、花幾秒慢下來、暗的時候剩多少。
const BREATH := 2.8
const CALM_TIME := 1.6
const BREATH_LOW := 0.18
## 線頭掉到地上要幾秒、彈起來幾像素、落在背後多遠的地方。
const FALL_TIME := 0.42
const FALL_BOUNCE := 3.0
const FALL_BACK := 9.0
## 螢幕上的灰：貼圖多大、什麼顏色、手掌一次擦掉多寬（貼圖像素）。
const DUST_SIZE := Vector2i(58, 34)
const DUST_COLOR := Color(0.27, 0.245, 0.21)
const DUST_ALPHA := 0.78
const PALM := 11.0
## 終端畫面在擺設上的範圍（寬高的幾成）、畫面照出來的光、心跳線一趟幾秒。
const SCREEN := Rect2(0.1, 0.035, 0.75, 0.22)
const SCREEN_LIGHT_RADIUS := 92.0
const SCREEN_LIGHT_ENERGY := 0.95
const SWEEP := 1.1
## 一拍心跳：畫面寬度的幾成、往上幾成。
const HEARTBEAT: Array[Vector2] = [
	Vector2(0.0, 0.0), Vector2(0.3, 0.0), Vector2(0.36, 0.12), Vector2(0.42, 0.0), Vector2(0.47, -0.12), Vector2(0.52, 0.42),
	Vector2(0.58, -0.28), Vector2(0.63, 0.0), Vector2(0.73, 0.14), Vector2(0.8, 0.0), Vector2(1.0, 0.0),
]

var awake := false
## 線還插在他背上。
var attached := true

var _boss: YongBoss
var _box_x := 0.0
var _floor_y := 0.0
var _screen: PropNode
var _points := PackedVector2Array()
var _pulse := -1.0
var _tween: Tween
var _time := 0.0
var _drag_x := INF
var _front: Node2D
var _face: Node2D
var _light: PointLight2D
var _trace := PackedVector2Array()
var _calm := 0.0
var _beat := 0.0
var _loose_from := Vector2.ZERO
var _fallen := 0.0
var _hand: Node2D
var _grip := 0.0
var _dust: Image
var _dust_shown: ImageTexture


func setup(boss: YongBoss, box_x: float, floor_y: float, screen: PropNode) -> void:
	_boss = boss
	_box_x = box_x
	_floor_y = floor_y
	_screen = screen
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1
	_points.resize(RISE_POINTS + LIE_POINTS + 1)
	_front = Node2D.new()
	_front.material = TelegraphFx.shared_material()
	_front.light_mask = 0
	_front.draw.connect(_draw_pulse)
	add_child(_front)
	if screen != null:
		screen.supply = 0.0
		_settle_dust()
		_face = Node2D.new()
		LightKit.mark_emissive(_face)
		_face.draw.connect(_draw_screen)
		add_child(_face)
		_light = LightKit.create_point_light(LIVE_COLOR, SCREEN_LIGHT_RADIUS, 0.0)
		_light.enabled = false
		add_child(_light)
		_light.global_position = terminal_at()
		var voice := Node2D.new()  # 小薇從終端說話：字出在螢幕上面
		voice.set_meta(MapBubbles.LISTENED, true)
		voice.set_meta(MapBubbles.VOICE_NAMED, true)
		voice.set_meta(MapBubbles.VOICE_OF, "xiaowei")
		voice.set_meta(MapBubbles.VOICE_CARRIED, true)  # 她本人在樓上
		voice.add_to_group(MapBubbles.VOICES)
		add_child(voice)
		voice.global_position = terminal_at() + VOICE_BELOW
	else:
		push_warning("[YongCord] 房間裡沒有 data/bosses/yong.json hooks.terminal 的擺設，線只接到箱子，看不到終端亮")


## 終端的畫面在哪裡；沒有擺就用箱子的位置。
func terminal_at() -> Vector2:
	return _screen.to_global(_screen.data.size * SCREEN.get_center()) if is_instance_valid(_screen) else Vector2(_box_x, _floor_y - 30.0)


## 電從他背上一路跑到終端。
func run_pulse(seconds: float) -> void:
	_stop_pulse()
	_pulse = 0.0
	_tween = create_tween()
	_tween.tween_property(self, ^"_pulse", 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_stop_pulse)


func wake() -> void:
	_stop_pulse()
	awake = true
	_time = 0.0
	_beat = 0.0


## 線從他背上鬆開，掉在地上。shown＝false 是重試時接著打：早就掉在那裡了。
func unplug(shown := true) -> void:
	if not attached:
		return
	_loose_from = _socket()
	attached = false
	_stop_pulse()
	if shown:
		create_tween().tween_property(self, ^"_fallen", 1.0, FALL_TIME)
	else:
		_fallen = 1.0


## 他把線抓在手裡：從背上先到手，再垂到地上。hand 是 null 就放開。每一格都要叫。
func held_by(hand: Node2D, delta: float) -> void:
	if hand != null:
		_hand = hand
	_grip = move_toward(_grip, 1.0 if hand != null and attached else 0.0, delta / GRIP_TIME)


## 終端不再催他：急著閃慢慢變成一亮一暗。
func calm(shown := true) -> void:
	if shown:
		create_tween().tween_property(self, ^"_calm", 1.0, CALM_TIME).set_trans(Tween.TRANS_SINE)
	else:
		_calm = 1.0


## 螢幕上的一點（寬高的幾成）在世界的哪裡。
func screen_point(at: Vector2) -> Vector2:
	return _screen.to_global(_screen.data.size * (SCREEN.position + SCREEN.size * at)) if is_instance_valid(_screen) else Vector2.INF


## 手掌蓋著的地方，灰被擦掉；邊緣留一點。
func wipe(at: Vector2) -> void:
	if _dust == null or not is_instance_valid(_screen):
		return
	var spot := (_screen.to_local(at) / _screen.data.size - SCREEN.position) / SCREEN.size * Vector2(DUST_SIZE)
	for y in range(maxi(0, floori(spot.y - PALM)), mini(DUST_SIZE.y, ceili(spot.y + PALM))):
		for x in range(maxi(0, floori(spot.x - PALM)), mini(DUST_SIZE.x, ceili(spot.x + PALM))):
			var left := smoothstep(PALM * 0.7, PALM, Vector2(x, y).distance_to(spot))
			var speck := _dust.get_pixel(x, y)
			if speck.a > left * DUST_ALPHA:
				_dust.set_pixel(x, y, Color(speck, left * DUST_ALPHA))
	_dust_shown.update(_dust)


func _settle_dust() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 651
	noise.frequency = 0.09
	_dust = Image.create_empty(DUST_SIZE.x, DUST_SIZE.y, false, Image.FORMAT_RGBA8)
	for y in DUST_SIZE.y:
		for x in DUST_SIZE.x:
			_dust.set_pixel(x, y, Color(DUST_COLOR, DUST_ALPHA * clampf(0.75 + 0.45 * noise.get_noise_2d(x, y), 0.0, 1.0)))
	_dust_shown = ImageTexture.create_from_image(_dust)


func _stop_pulse() -> void:
	if _tween != null:
		_tween.kill()
	_pulse = -1.0


func _physics_process(delta: float) -> void:
	if _boss == null or not is_instance_valid(_boss):
		return
	_time += delta
	_beat = fposmod(_beat + delta / lerpf(BLINK, BREATH, _calm), 1.0)
	if awake and is_instance_valid(_screen):
		var hurried := 0.8 if LampFlicker.reduced() else (1.0 if _beat < 0.55 else BLINK_LOW)
		_screen.supply = lerpf(hurried, lerpf(BREATH_LOW, 1.0, 0.5 + 0.5 * cos(_beat * TAU)), _calm)
		_light.enabled = true
		_light.energy = SCREEN_LIGHT_ENERGY * _screen.supply
		_face.queue_redraw()
	_drag()
	_lay()
	queue_redraw()
	_front.queue_redraw()


## 他在演出裡走動時，線跟著在木地板上拖。
func _drag() -> void:
	if not attached or _boss.beat() == null:
		_drag_x = INF
	elif not is_finite(_drag_x) or absf(_boss.global_position.x - _drag_x) > DRAG_STEP * 3.0:  # 剛開始，或趁鏡頭不在時換了位置
		_drag_x = _boss.global_position.x
	elif absf(_boss.global_position.x - _drag_x) >= DRAG_STEP:
		_drag_x = _boss.global_position.x
		Sfx.play(&"yong_cord_drag", 0.0 if awake else -1.0, 0.03, 1)


func _socket() -> Vector2:
	var chest := _boss.anchor_node(&"chest")
	return chest.to_global(SOCKET) if chest != null else _boss.global_position + Vector2(-_boss.facing * 7.0, -36.0)


## 鬆開的線頭：直直掉下去，在地上彈一下。
func _loose_end(ground: float) -> Vector2:
	var drop := minf(_fallen / 0.7, 1.0)
	var bounce := sin(clampf((_fallen - 0.7) / 0.3, 0.0, 1.0) * PI) * FALL_BOUNCE
	return Vector2(_loose_from.x - signf(_box_x - _loose_from.x) * FALL_BACK * _fallen, lerpf(_loose_from.y, ground, drop * drop) - bounce)


## 從背上垂到地面，再沿著地面到箱子腳邊、到終端底下。
func _lay() -> void:
	var ground := _floor_y - LYING
	var back := _socket() if attached else _loose_end(ground)
	var touch := Vector2(back.x + clampf(_box_x - back.x, -SLOPE, SLOPE), ground)
	var under := Vector2(lerpf(back.x, touch.x, 0.2), ground)
	for i in RISE_POINTS:
		var t := float(i) / (RISE_POINTS - 1)
		_points[i] = back.lerp(under, t).lerp(under.lerp(touch, t), t)
	if _grip > 0.0 and is_instance_valid(_hand):
		_through_hand(back, touch)
	var last := terminal_at().x
	for i in range(1, LIE_POINTS + 1):
		_points[RISE_POINTS - 1 + i] = Vector2(lerpf(touch.x, _box_x, float(i) / LIE_POINTS), ground)
	_points[-1] = Vector2(last, ground)


func _through_hand(back: Vector2, touch: Vector2) -> void:
	var palm := _hand.to_global(PALM_AT)
	var under := Vector2(lerpf(palm.x, touch.x, 0.2), touch.y)
	for i in RISE_POINTS:
		var to := back.lerp(palm, float(i) / GRIP_POINTS)
		if i > GRIP_POINTS:
			var t := float(i - GRIP_POINTS) / (RISE_POINTS - 1 - GRIP_POINTS)
			to = palm.lerp(under, t).lerp(under.lerp(touch, t), t)
		_points[i] = _points[i].lerp(to, _grip)


func _draw() -> void:
	if _boss == null:
		return
	GearArt.draw_cable(self, &"copper_cable", _points, THICKNESS, TINT)


## 亮著的終端：底色與一條跑過去的心跳線。
func _draw_screen() -> void:
	if not awake or not is_instance_valid(_screen):
		return
	var area := Rect2(_screen.to_global(_screen.data.size * SCREEN.position), _screen.data.size * SCREEN.size)
	var strength := _screen.supply
	_face.draw_rect(area, Color(LIVE_COLOR, 0.22 * strength))
	var head := fposmod(_time, SWEEP) / SWEEP
	_trace.clear()
	for i in HEARTBEAT.size():
		var point := HEARTBEAT[i]
		if point.x > head:
			if i > 0:
				var before := HEARTBEAT[i - 1]
				point = before.lerp(point, (head - before.x) / (point.x - before.x))
				_trace.append(area.position + area.size * Vector2(point.x, 0.55 - point.y))
			break
		_trace.append(area.position + area.size * Vector2(point.x, 0.55 - point.y))
	if _trace.size() > 1:
		_face.draw_polyline(_trace, Color(LIVE_COLOR, 0.5 + 0.5 * strength), 0.7)
	_face.draw_texture_rect(_dust_shown, area, false)


func _draw_pulse() -> void:
	if _boss != null and _boss.battery_lit():
		var lamp := _boss.battery_at()
		_front.draw_circle(lamp, 2.2, Color(LIVE_COLOR, 0.22))
		_front.draw_circle(lamp, 0.7, LIVE_COLOR)
	if _pulse < 0.0:
		return
	var total := 0.0
	for i in range(1, _points.size()):
		total += _points[i - 1].distance_to(_points[i])
	var from := (_pulse - BEAD) * total
	var to := _pulse * total
	var walked := 0.0
	for i in range(1, _points.size()):
		var span := _points[i - 1].distance_to(_points[i])
		var a := clampf((from - walked) / maxf(span, 0.01), 0.0, 1.0)
		var b := clampf((to - walked) / maxf(span, 0.01), 0.0, 1.0)
		if b > a:
			TelegraphFx.paint_arc(_front, _points[i - 1].lerp(_points[i], a), _points[i - 1].lerp(_points[i], b), 0.8, LIVE_COLOR, 4.0)
		walked += span
