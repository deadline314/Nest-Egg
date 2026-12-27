class_name FactoryHunter
extends Node2D
## 舊廠還在運作的手臂（NE-707）：沿天花板的軌道在自己的一段來回照。燈是橘的在找；照到的人在動，燈轉白、跟著走，
## WARN 秒後往下抓。站著不動、離開燈、或頭上有走道擋著，就抓不到。
## 抓到敵人送進沖壓機（press），沒有沖壓機就丟到旁邊；抓到她送回她走進來的那一邊丟下（扣 1），按互動鍵提早掙脫不扣血。
## 前臂的油管鼓起來在滴油，打破就不動了：滑到 park 那一欄卡住，橫著的前臂可以踩（step 是踏面在第幾列）。離開再進來是修好的。
## 資料：{span [欄, 欄] 在哪一段找, eye 平常燈在第幾列, press 沖壓機的擺設在第幾欄（可省略）, park, step}

const TILE := 16.0
const SIZE := FactoryArms.NEAR_SIZE
const ART := "res://art/environment/scene_props/film/factory_arm_hunter.png"
## 每件在圖上的位置與關節（遊戲單位）；爪子和油管比裝飾用的手臂寬。
const PARTS := {
	"slide": [Rect2(0, 0, 29, 15), Vector2(14, 9)],
	"upper": [Rect2(36, 0, 15, 50), Vector2(42, 6)],
	"fore": [Rect2(57, 0, 15, 44), Vector2(62, 5)],
	"head": [Rect2(72, 0, 24, 34), Vector2(84, 4)],
}
const DRIP := 0.9                            ## 油管隔多久滴一滴
const RAIL_DROP := 9.0                       ## 這條軌道比前排低一點，手臂才在它們前面
const HALF := 22.0                          ## 燈照到的範圍（離中心）
const SWEEP := 78.0
const FOLLOW := 66.0
const HAUL := 175.0
const STRIKE := 1000.0
const WARN := 0.7
const STILL := 0.22                         ## 停下來多久，燈就放過她
const STARE := 1.1                          ## 照到不動的人看多久
const SPARE := 2.4                          ## 看完、放下之後多久不理同一個人
const MOVES := 16.0                         ## 快過這個速度算在動
const CATCH := Vector2(20.0, 34.0)
const NEAR := 560.0                         ## 離她多近才開始動
const LIFT := 13.7                          ## 吊著走的時候腳在第幾列以上
const GRIP := {true: 80.0, false: 80.0}     ## 夾著的時候燈離腳底多高：她、敵人（爪子夾住舉高的手，臉看得到）
const VIEW := Vector2(110.0, 24.0)           ## 吊著她的時候鏡頭往外、往下多看多少：看得到要被丟去哪裡
const VIEW_FADE := 1.8
const MOVED := 48.0                         ## 夾著的人一格之內離開這麼遠：是別的東西把他帶走的
const SHOW_NEAR := 30.0 * TILE               ## 她離多近，第一次抓敵人才帶鏡頭
const HAUL_HER := 110.0                      ## 吊著她走慢一點，鏡頭才跟得上
const CHEST := 36.0
const HOSE := 5
const SOURCE := &"factory_arm"
const WAVE := {"zh": "{interact} 掙脫", "en": "{interact} Break free", "ja": "{interact} 振りほどく"}
const SEEK_LIGHT := Color(1.0, 0.6, 0.22)
const LOCK_LIGHT := Color(0.86, 0.96, 1.0)

enum State { SEARCH, LOCK, STRIKE, LIFT, HAUL, FEED, BACK, BROKEN }

var state := State.SEARCH
var claw := Vector2.ZERO
var held: Node2D
## 夾到的時候手在胸口，往上提才滑到 GRIP：腳不會被壓進地板。
var _grip := CHEST

var _spec: Dictionary
var _level: Level
var _rail := 0.0
var _span := Vector2.ZERO
var _eye := 0.0
var _way := 1.0
var _time := 0.0
var _clock := 0.0
var _still := 0.0
var _stare := 0.0
var _target: Node2D
var _mark := Vector2.ZERO
var _spared := {}
var _side := -1.0
var _bright := 0.0
var _press: FactoryPress
var _hose: Hurtbox
var _step: CollisionShape2D
var _light: PointLight2D
var _beam: Node2D
var _front: Node2D
var _prompt: WorldPrompt
var _texture: Texture2D
var _lean := 0.0
var _droop := 0.0
var _view := 0.0
var _view_rect := Rect2()
## 這次進來已經帶鏡頭看過牠抓敵人了。
var _shown := false
var _showing := false


## 這一關的油管打斷以後，垂下來的手臂可以站的格子（場景檢查用）。
static func steps_in(level_id: StringName) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var file := "%s/%s.json" % [AreaFilm.DIR, level_id]
	if not FileAccess.file_exists(file):
		return cells
	for hunter: Dictionary in AreaFilm.read(file).get("arms", {}).get("hunters", []):
		for x in range(floori(float(hunter["park"])), floori(float(hunter["park"]) + FactoryArms.FORE * SIZE / TILE) + 1):
			cells.append(Vector2i(x, floori(float(hunter["step"])) - 1))
	return cells


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary or not raw.get("span") is Array or not AreaFilm._numbers(raw["span"], 2) or raw["span"][0] >= raw["span"][1]:
		return "span 要是由小到大的兩個數字"
	for key: String in ["eye", "park", "step"]:
		if not raw.get(key) is float:
			return "%s 要是數字" % key
	return "" if raw.get("press", 0.0) is float else "press 要是數字"


func setup(level: Level, spec: Dictionary, rail: float) -> void:
	_level = level
	_spec = spec
	_rail = rail * TILE + RAIL_DROP
	_span = Vector2(spec["span"][0], spec["span"][1]) * TILE
	_eye = float(spec["eye"]) * TILE
	claw = Vector2(_span.y, _eye)
	_way = -1.0


func _ready() -> void:
	process_physics_priority = 10   # 在被抓的人自己動完之後才把他拉回手上
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_texture = LitTextures.load_texture(ART)
	_beam = _layer(WorldLayers.ABOVE_CHARACTERS, _draw_beam)
	_beam.material = LightKit.additive_emissive_material()
	_front = _layer(WorldLayers.ABOVE_CHARACTERS, _draw_front)
	_light = LightKit.create_point_light(SEEK_LIGHT, 74.0, 0.8, false, false)
	add_child(_light)
	var health := HealthComponent.new()
	add_child(health)
	health.setup(HOSE, 0.0)
	health.died.connect(func(_info: DamageInfo) -> void: _break())
	_hose = Hurtbox.new()
	add_child(_hose)
	_hose.setup(Combat.Team.ENEMY, health, Vector2(20.0, 30.0))
	_hose.hit_material = &"metal"
	var body := StaticBody2D.new()
	body.collision_layer = Layers.PLATFORM
	body.collision_mask = 0
	add_child(body)
	var plank := RectangleShape2D.new()
	plank.size = Vector2(FactoryArms.FORE * SIZE + 12.0, 6.0)
	_step = CollisionShape2D.new()
	_step.shape = plank
	_step.one_way_collision = true
	_step.disabled = true
	body.add_child(_step)
	_prompt = WorldPrompt.new()
	_prompt.text = str(WAVE.get(Story.language, WAVE["zh"]))
	_prompt.voice = TextTraffic.Voice.KEY_MOVE
	_prompt.reach_check = func() -> bool: return held is Player
	add_child(_prompt)
	if _spec.has("press"):
		_press = FactoryPress.take_over(_level, float(_spec["press"]))


func _layer(z: int, paint: Callable) -> Node2D:
	var node := Node2D.new()
	node.z_as_relative = false
	node.z_index = z
	node.draw.connect(paint)
	add_child(node)
	return node


func _physics_process(delta: float) -> void:
	var player := _level.player
	if player == null or (get_parent() as FactoryArms).is_filming() or absf(player.global_position.x - clampf(player.global_position.x, _span.x, _span.y)) > NEAR:
		if held != null:   # 人已經不在這裡了，不能一直吊著
			_let_go()
			_go(State.BACK)
		_light.enabled = false
		_beam.visible = false
		_look(delta)
		return
	_light.enabled = state != State.BROKEN
	_beam.visible = _light.enabled
	_clock += delta
	_time += delta
	if not held is Player:
		_side = -1.0 if player.global_position.x < _span.x else 1.0 if player.global_position.x > _span.y else _side
	if held != null and (not _can_hold(held) or held.global_position.distance_to(claw + Vector2(0.0, _grip)) > MOVED):   # 開門、過場把人帶走了
		_let_go()
		_go(State.BACK)
	match state:
		State.SEARCH: _search(delta)
		State.LOCK: _lock(delta)
		State.STRIKE: _strike(delta)
		State.LIFT: _lift(delta)
		State.HAUL: _haul(delta)
		State.FEED: _feed(delta)
		State.BACK: _back(delta)
		State.BROKEN: _hang(delta)
	if held != null:
		_carry()
	_look(delta)
	if state != State.BROKEN and fmod(_clock, DRIP) < delta:
		Fx.oil(_hose.position + Vector2(8.0, 6.0), 1)
	_bright = move_toward(_bright, 1.0 if state in [State.LOCK, State.STRIKE] or held != null else 0.0, delta * 9.0)
	var ground := _ground(_lamp_x())
	_light.position = Vector2(_lamp_x(), minf(ground - 26.0, claw.y + 90.0)) if held == null else claw + Vector2(0.0, 20.0)   # 夾著人的時候照在他身上
	_light.color = SEEK_LIGHT.lerp(LOCK_LIGHT, _bright)
	_light.energy = 0.75 + 0.45 * _bright
	_hose.position = (_elbow() + _wrist()) * 0.5
	_prompt.position = claw + Vector2(0.0, -6.0)
	queue_redraw()
	_beam.queue_redraw()
	_front.queue_redraw()


func _go(next: State) -> void:
	state = next
	_time = 0.0


func _search(delta: float) -> void:
	_lean = move_toward(_lean, 0.12 * _way, delta)
	claw.y = move_toward(claw.y, _eye, 90.0 * delta)
	var seen: Node2D = null
	for body in _people():
		if not _lit(body, HALF) or float(_spared.get(body.get_instance_id(), 0.0)) > _clock:
			continue
		if _moving(body):
			_target = body
			_still = 0.0
			_stare = 0.0
			_go(State.LOCK)
			Sfx.play(&"gate_scan_aim", -4.0)
			return
		seen = body
	if seen != null:
		_stare += delta
		if _stare >= STARE:
			_spare(seen)
			_stare = 0.0
		return
	claw.x += _way * SWEEP * delta
	if claw.x <= _span.x or claw.x >= _span.y:
		claw.x = clampf(claw.x, _span.x, _span.y)
		_way = 1.0 if claw.x <= _span.x else -1.0


func _lock(delta: float) -> void:
	if not is_instance_valid(_target) or not _can_hold(_target) or not _lit(_target, HALF + 8.0):
		_go(State.SEARCH)
		return
	_lean = move_toward(_lean, 0.0, delta)
	claw.x = clampf(move_toward(claw.x, _target.global_position.x, FOLLOW * delta), _span.x, _span.y)
	_still = 0.0 if _moving(_target) else _still + delta
	if _still >= STILL:
		_go(State.SEARCH)
	elif _time >= WARN:
		_mark = _chest(_target)
		_go(State.STRIKE)
		Sfx.play(&"gate_bar_down", -2.0)


func _strike(delta: float) -> void:
	claw = claw.move_toward(_mark, STRIKE * delta)
	if claw != _mark:
		return
	var off := (_chest(_target) - claw).abs() if is_instance_valid(_target) and _can_hold(_target) else Vector2.INF
	if off.x > CATCH.x or off.y > CATCH.y:
		Sfx.play(&"gate_clamp_shut", -8.0, 0.1)
		Fx.dust(Vector2(claw.x, _ground(claw.x)), 4, 50.0)
		_go(State.BACK)
		return
	held = _target
	_grip = held.global_position.y - claw.y
	Sfx.play(&"gate_clamp_shut", -1.0)
	Fx.sparks(claw, Palette.WHITE, 5, 90.0, 0.2, Vector2.UP)
	_go(State.LIFT)
	if held is Player:
		var from := Vector2(minf(claw.x, _drop_x()), LIFT * TILE - GRIP[true] - VIEW.y)
		_view_rect = Rect2(from.x - VIEW.x, from.y, absf(claw.x - _drop_x()) + VIEW.x * 2.0, _ground(_drop_x()) + VIEW.y - from.y)
	elif not _shown and _press != null and absf(claw.x - _level.player.global_position.x) < SHOW_NEAR:   # 第一次：她和被抓的人都在畫面裡
		var her := _level.player.global_position
		var left := minf(_press.middle.x, her.x) - VIEW.x * 0.5
		var top := LIFT * TILE - GRIP[false] - VIEW.y
		_view_rect = Rect2(left, top, maxf(claw.x, her.x) + VIEW.x * 0.5 - left, maxf(her.y, claw.y) + VIEW.y - top)
		_shown = true
		_showing = true


## 先往上提，再沿軌道走。
func _lift(delta: float) -> void:
	var rise := claw.y - move_toward(claw.y, _carry_height(), 190.0 * delta)
	claw.y -= rise
	_grip = move_toward(_grip, GRIP[held is Player], rise)
	if held is Player and _wants_out():
		_drop_her(false)
	elif claw.y <= _carry_height():
		_go(State.HAUL)


func _haul(delta: float) -> void:
	var her := held is Player
	var to := _drop_x() if her else _press.middle.x if _press != null else (_span.x if claw.x - _span.x < _span.y - claw.x else _span.y)
	claw.x = move_toward(claw.x, to, (HAUL_HER if her else HAUL) * delta)
	if her and _wants_out():
		_drop_her(false)
	elif claw.x == to:
		if her:
			_drop_her(true)
		elif _press != null:
			_go(State.FEED)
		else:
			var enemy := held as Enemy
			_let_go()
			enemy.thrown(LaunchData.new(), signf(to - (_span.x + _span.y) * 0.5))
			_go(State.BACK)


## 她走進來的那一邊，燈照不到的地方。
func _drop_x() -> float:
	return _span.x - TILE if _side < 0.0 else _span.y + TILE


## 吊著她的時候鏡頭拉到看得見落點；放下之後慢慢還給她。
func _look(delta: float) -> void:
	_showing = _showing and state in [State.LIFT, State.HAUL, State.FEED]
	var goal := 1.0 if held is Player or _showing else 0.0
	if _view <= 0.0 and goal <= 0.0:
		return
	_view = move_toward(_view, goal, VIEW_FADE * delta)
	_level.camera.glance_at(_view_rect, smoothstep(0.0, 1.0, _view))


func _feed(delta: float) -> void:
	claw.y = move_toward(claw.y, _press.middle.y - GRIP[false], 150.0 * delta)
	if claw.y == _press.middle.y - GRIP[false]:
		var enemy := held as Enemy
		_let_go()
		_press.slam(enemy)
		_go(State.BACK)


## 收回去：先抬高，再回自己那一段。
func _back(delta: float) -> void:
	claw.y = move_toward(claw.y, _eye, 210.0 * delta)
	if claw.y <= _eye + 24.0:
		claw.x = move_toward(claw.x, clampf(claw.x, _span.x, _span.y), HAUL * delta)
		if claw.x == clampf(claw.x, _span.x, _span.y) and _time > 0.5:
			_go(State.SEARCH)


func _hang(delta: float) -> void:
	var park := Vector2(float(_spec["park"]), float(_spec["step"])) * TILE
	_droop = move_toward(_droop, 1.0, delta * 1.6)
	claw.x = move_toward(claw.x, park.x, 70.0 * delta)
	claw.y = move_toward(claw.y, park.y, 120.0 * delta)
	if claw == park and _step.disabled:
		_step.set_deferred(&"disabled", false)
		_step.position = park + Vector2(FactoryArms.FORE * SIZE * 0.5, 3.0)
		Sfx.play(&"gate_clamp_shut", -6.0, 0.1)
	if fmod(_time, 1.3) < delta:
		Fx.sparks(_elbow(), SEEK_LIGHT, 3, 60.0, 0.25, Vector2.DOWN)


func _break() -> void:
	if state == State.BROKEN:
		return
	if held is Player:
		_drop_her(false)
	_let_go()
	_go(State.BROKEN)
	_hose.enabled = false
	Fx.sparks(_hose.position, SEEK_LIGHT, 10, 130.0, 0.35, Vector2.DOWN)
	Fx.smoke(_hose.position, 4, 8.0, 0.7, 12.0, Color(0.3, 0.3, 0.32, 0.5))
	Sfx.play(&"gate_bar_up", -2.0)


func _wants_out() -> bool:
	return _clock > 0.0 and Input.is_action_just_pressed(&"interact")


func _drop_her(thrown: bool) -> void:
	var player := held as Player
	_let_go()
	_spare(player)
	if thrown:
		var info := DamageInfo.create(1, Combat.Team.ENEMY, SOURCE, Vector2(_side * 60.0, 0.0))
		info.origin = claw
		info.bypass_guard = true
		player.hurtbox.receive(info)
		player.velocity = Vector2(_side * 30.0, -60.0)   # 落在燈照不到的地方，不丟到別層去
	_go(State.BACK)


func _spare(body: Node2D) -> void:
	_spared[body.get_instance_id()] = _clock + SPARE


func _let_go() -> void:
	if held is Enemy and is_instance_valid(held):
		(held as Enemy).hang(false)
	elif held is Player:
		(held as Player).stagger(0.0)
		(held as Player).hanging = false
	held = null


func _carry() -> void:
	var feet := claw + Vector2(0.0, _grip)
	if held is Player:
		(held as Player).stagger(0.2)
		(held as Player).hanging = true
	else:
		(held as Enemy).hang(true)
	held.global_position = feet
	held.set(&"velocity", Vector2.ZERO)


## 這一段裡的人：她，和提得動的敵人。
func _people() -> Array[Node2D]:
	var found: Array[Node2D] = []
	if _can_hold(_level.player):
		found.append(_level.player)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is Enemy and _can_hold(node):
			found.append(node)
	return found


func _can_hold(body: Node2D) -> bool:
	if not is_instance_valid(body):
		return false
	if body is Player:
		var player := body as Player
		return not player.is_dead() and not GameplayLock.is_locked() and not player.is_watching() and player.state in [Player.State.NORMAL, Player.State.DASH, Player.State.STAGGERED]
	var enemy := body as Enemy
	return not enemy.is_dying() and LaunchedBody.can_throw(enemy.data) and enemy.data.uses_gravity and enemy.data.body_size.y >= 30.0


func _moving(body: Node2D) -> bool:
	return (body.get(&"velocity") as Vector2).length() > MOVES


## 燈照得到：在光裡，而且頭上沒有走道擋著。
func _lit(body: Node2D, half: float) -> bool:
	if absf(body.global_position.x - _lamp_x()) > half:
		return false
	return _ground(body.global_position.x) >= body.global_position.y - 40.0


func _ground(x: float) -> float:
	return _level._layout.floor_below(int(x / TILE), int(_rail / TILE) + 2)


func _chest(body: Node2D) -> Vector2:
	return body.global_position - Vector2(0.0, CHEST)


func _carry_height() -> float:
	return LIFT * TILE - GRIP[held is Player]


func _lamp_x() -> float:
	return claw.x + tan(_lean) * maxf(0.0, _ground(claw.x) - claw.y)


# --- 關節 -----------------------------------------------------------------

func _wrist() -> Vector2:
	return claw - FactoryArms._along(_lean) * FactoryArms.LENS * SIZE if state != State.BROKEN else _elbow() + FactoryArms._along(lerpf(0.4, PI * 0.5, _droop)) * FactoryArms.FORE * SIZE


## 肩膀：平常掛在軌道底下，搆不到的時候吊桿往下伸。
func _shoulder() -> Vector2:
	var reach := (FactoryArms.UPPER + FactoryArms.FORE) * SIZE * 0.96
	if state == State.BROKEN:
		return Vector2(claw.x - 4.0, maxf(_rail, claw.y - FactoryArms.UPPER * SIZE))
	var wrist := _wrist()
	return Vector2(wrist.x - 22.0, maxf(_rail, wrist.y - sqrt(reach * reach - 22.0 * 22.0)))


func _elbow() -> Vector2:
	var from := _shoulder()
	if state == State.BROKEN:
		return from + FactoryArms._along(0.08) * FactoryArms.UPPER * SIZE
	var to := _wrist() - from
	var a := FactoryArms.UPPER * SIZE
	var b := FactoryArms.FORE * SIZE
	var far := clampf(to.length(), absf(a - b) + 1.0, a + b - 0.5)
	var bend := acos(clampf((a * a + far * far - b * b) / (2.0 * a * far), -1.0, 1.0))
	return from + to.normalized().rotated(bend) * a


func _draw() -> void:
	var from := _shoulder()
	var elbow := _elbow()
	var wrist := _wrist()
	var top := Vector2(from.x, _rail)
	if from.y > _rail + 1.0:   # 伸出來的吊桿：外管、內管
		var middle := lerpf(_rail, from.y, 0.5)
		draw_rect(Rect2(top.x - 5.0, _rail, 10.0, middle - _rail + 4.0), Color(0.17, 0.18, 0.2))
		draw_rect(Rect2(top.x - 5.0, _rail, 2.0, middle - _rail + 4.0), Color(0.42, 0.45, 0.47))
		draw_rect(Rect2(top.x - 3.0, middle, 6.0, from.y - middle), Color(0.3, 0.32, 0.34))
		draw_rect(Rect2(top.x - 3.0, middle, 1.5, from.y - middle), Color(0.6, 0.64, 0.66))
	_part(self, "upper", from, _angle(from, elbow))
	_part(self, "slide", top, 0.0)
	if held == null and state != State.STRIKE:
		_part(self, "head", wrist, _lean if state != State.BROKEN else 0.15)
	_part(self, "fore", elbow, _angle(elbow, wrist))


## 夾著人的時候，頭畫在人前面。
func _draw_front() -> void:
	if held != null or state == State.STRIKE:
		_part(_front, "head", _wrist(), _lean)


static func _angle(from: Vector2, to: Vector2) -> float:
	return atan2(to.x - from.x, to.y - from.y)


func _part(on: Node2D, part: String, at: Vector2, angle: float) -> void:
	var from: Rect2 = PARTS[part][0]
	on.draw_set_transform(at, -angle, Vector2.ONE * SIZE)
	on.draw_texture_rect_region(_texture, Rect2(from.position - PARTS[part][1], from.size), Rect2(from.position * FactoryArms.PIXELS, from.size * FactoryArms.PIXELS))
	on.draw_set_transform(Vector2.ZERO)


func _draw_beam() -> void:
	var color := SEEK_LIGHT.lerp(LOCK_LIGHT, _bright)
	var soft := LightKit.soft_texture()
	_beam.draw_texture_rect(soft, Rect2(claw - Vector2.ONE * 9.0, Vector2.ONE * 18.0), false, Color(color, 0.5))
	_beam.draw_texture_rect(soft, Rect2(claw - Vector2.ONE * 3.0, Vector2.ONE * 6.0), false, color)
	if state != State.SEARCH and state != State.LOCK:
		return
	var foot := Vector2(_lamp_x(), _ground(_lamp_x()))
	var core := Color(color, 0.13 + 0.14 * _bright)
	var faint := Color(color, 0.05 + 0.07 * _bright)
	var none := Color(color, 0.0)
	for side: float in [-1.0, 1.0]:   # 中間亮，往兩邊淡到沒有
		_beam.draw_polygon(PackedVector2Array([claw, claw + Vector2(side * 5.0, 0.0), foot + Vector2(side * (HALF + 8.0), 0.0), foot]), PackedColorArray([core, none, none, faint]))
	_beam.draw_texture_rect(soft, Rect2(foot - Vector2(HALF + 10.0, 5.0), Vector2((HALF + 10.0) * 2.0, 10.0)), false, Color(color, 0.4 + 0.3 * _bright))
