extends CutscenePlayable
## 老K揹著凜走過淹水的街（ST-83）：水越來越深、腳步越來越慢；浪來的時候抓住牆邊的繩子，沒抓就被推回去；
## 走到最後把往下滑的她往上托一次。沒有失敗：時間走完就從這一段開頭再來。
##
## step：id 演員、to 走到哪個舞台 x、depth [起點, 終點] 水深（骨架像素，腰約 30）、clock 開始時剩幾秒、
##       surges 走到哪些 x 會來浪、dark_at 走到哪裡停電（可省略）、
##       text 目標、title 倒數的名稱、prompt 抓繩子的提示、sub 托起來的提示（有寫才有這一下）、steps 路上說的話（say，at＝走到哪個 x 說）。

const FloodWater := preload("res://game/level/environment/flood_water.gd")
const PASSENGER := "res://art/environment/stages/flood_memory_child.png"
## 她在骨架上的寬度與左上角（骨架像素，面向右時）。
const PASSENGER_WIDTH := 18.0
const PASSENGER_AT := Vector2(-21.0, -59.0)
const PASSENGER_Z := 6         ## 在他的外套與頭前面、近側手臂後面：腿跨在他身側，手從外面托住
const BACK_LEAN := 0.15        ## 揹著人，上身往前傾（弧度）；頭抬回來看路
const HEAD_BACK := 0.11
const SLIP := 5.0            ## 她最多往下滑幾個骨架像素

const DRY_SPEED := 25.0      ## 每秒幾個骨架像素；水到腰（DEEP）時剩 DEEP_SPEED
const DEEP_SPEED := 11.0
const DEEP := 32.0
const START_TIME := 0.5      ## 起步與停下的時間：水裡沒辦法說走就走

const CREST_SPEED := 215.0
const CREST_AHEAD := 330.0   ## 浪從前方多遠的地方過來
const HIT_REACH := 20.0
const PUSH := 74.0           ## 沒抓繩子被推回去多遠
const PUSH_TIME := 0.7
const ROPE_AT := Vector2(15.0, -41.0)   ## 抓繩子的手：身前多遠、離地多高（骨架像素；高度是舞台上救生繩的高度）
const BRACE_LEAN := 0.14     ## 抓著繩子頂浪時身體再往前壓多少（弧度）
const HOLD_LEGS := {"back": Vector2(-9.0, -34.0), "front": Vector2(-10.0, -32.0)}   ## 兩手從後面托著她的腿

const HITCH_TIME := 0.9
const CAMERA_LEAD := 70.0
const CAMERA_EASE := 2.6
const CAMERA_RISE := 36.0    ## 水越深鏡頭越往上：腳在水裡，上面看得到當舖的招牌
const OPEN_FADE := 1.4
const LEAVE_FADE := 1.0
const LINE_HOLD := 1.5       ## 一句話出完之後留多久
const RESET_FADE := 0.7
const SCREEN_CENTER := 320.0
const HUD_LEAVES := 470.0     ## 離家門剩這麼遠時目標和倒數收起來，讓出招牌（最後一段才收）
const DAYLIGHT := {"lit": 1.0, "dark": 0.4, "glimmer": 0.6, "flash": 0.95}   ## 水面的白沫跟著四周的光
const GLIMMER_EVERY := Vector2(4.0, 7.0)
const DANGER_SECONDS := 45.0
const AFLOAT_DEPTH := 30.0   ## 舞台檔裡漂著的東西是照這個水深擺的（骨架像素）
const STORM := &"amb_rain_heavy"   ## 整段都是大雨，雨聲裡有屋簷往下瀉的水
const SPLASH_EVERY := 0.62

enum Phase { WALK, PUSHED, HITCH, RESET, LEAVE }

var phase := Phase.WALK
var left := 0.0              ## 剩幾秒
var gripping := false
var _brace := 0.0            ## 0～1，抓著繩子時身體壓下去
var pushes := 0              ## 被推回去幾次（測試與紀錄用）

var _actor: CutsceneActor
var _rain: Node2D
var _camera_y := 0.0
var _hud_leaves := false
var _water: FloodWater
var _passenger: Sprite2D
var _chest_at := Vector2.ZERO   ## 胸口骨頭站著時在骨架座標的位置
var _unit := 1.0             ## 一個骨架像素是幾個舞台像素
var _start := Vector2.ZERO
var _goal_x := 0.0
var _heading := -1
var _speed := 0.0
var _wave := 0               ## 下一個浪是第幾個
var _struck := false         ## 這道浪已經打到他了
var _pushed_for := 0.0
var _hitched := 0.0
var _slip := 0.0
var _dark := false
var _light_shift: Tween
var _glimmer_in := GLIMMER_EVERY.x     ## 停電後離下一次遠處的閃電還有幾秒
var _line := 0
var _line_left := -1.0
var _splash_in := 0.0
var _drift: Array[Node2D] = []
var _hud: Control
var _digits: Label
var _objective: Label
var _prompt: Label
var _shown_second := -1
var _shown_prompt := ""
var _ambience: StringName = &""


static func step_problem(raw: Dictionary) -> String:
	for key: String in ["id", "to", "depth", "clock", "text", "title"]:
		if not raw.has(key):
			return "flood_carry 缺少欄位「%s」" % key
	var depth: Variant = raw["depth"]
	if not depth is Array or depth.size() != 2 or float(depth[0]) < 0.0 or float(depth[1]) > 45.0:
		return "flood_carry 的 depth 要寫 [起點, 終點] 水深"
	if float(raw["clock"]) <= 0.0:
		return "flood_carry 的 clock 要大於 0"
	if not raw.get("surges", []) is Array or (not (raw.get("surges", []) as Array).is_empty() and str(raw.get("prompt", "")).is_empty()):
		return "flood_carry 有浪就要有 prompt（抓繩子的提示）"
	return ""


func begin() -> bool:
	_actor = host.actor_named(StringName(str(step["id"])))
	if _actor == null or _actor.rig == null or not _mount_passenger():
		return false
	var stage := host.stage()
	_unit = absf(_actor.scale.y)
	_start = _actor.position
	_goal_x = float(step["to"])
	_heading = 1 if _goal_x > _start.x else -1
	left = float(step["clock"])
	_actor.face(_heading)
	_carry_her()
	_water = FloodWater.new()
	_water.setup(stage.back, stage.front)
	host.add_child(_water)
	for name in ["umbrellas", "door", "van"]:
		var prop := stage.prop_node(name)
		if prop != null:
			prop.set_meta(&"afloat", prop.position)
			prop.set_meta(&"moored", name == "van")
			_drift.append(prop)
	_rain = stage.prop_node("rain")
	_camera_y = host.cam_pos.y
	_ambience = Ambience.current_zone()
	Ambience.restrict_layers(host, STORM)   # 從圖鑑在別的地圖回看時，那張地圖的雨聲要讓開
	Ambience.set_zone(&"flood_night")
	if step.get("dark", false) == true:
		_go_dark(0.0)
	_build_hud()
	_follow(1.0)
	_flow(0.0)
	host.cover(0.0, OPEN_FADE)   # 水和人都擺好了才亮起來
	return true


func close() -> void:
	Ambience.set_zone(_ambience)
	Ambience.release_layers(host)
	host.hush()
	for node: Node in [_water, _hud, _passenger]:
		if is_instance_valid(node):
			if node == _water:
				_water.close()
			node.queue_free()


func _process(delta: float) -> void:
	advance(delta * host.speed)


## 往前走一小段時間（測試直接呼叫，不用真的等）。
func advance(step_time: float) -> void:
	if finished or phase == Phase.RESET or _water == null:
		return
	if phase != Phase.LEAVE:
		left -= step_time
	if left <= 0.0:
		_start_over()
		return
	match phase:
		Phase.WALK:
			_walk(step_time)
		Phase.PUSHED:
			_be_pushed(step_time)
		Phase.HITCH:
			_hitch(step_time)
	_roll_wave(step_time)
	_flicker_far_sky(step_time)
	_talk(step_time)
	_follow(step_time)
	_flow(step_time)
	_refresh_hud()


## 走到全程的幾成（0～1）。
func progress() -> float:
	return clampf((_actor.position.x - _start.x) / (_goal_x - _start.x), 0.0, 1.0)


## 腳邊的水有幾個骨架像素深。
func depth() -> float:
	return lerpf(float(step["depth"][0]), float(step["depth"][1]), progress())


func wave_near() -> bool:
	return _water.crest_x != INF


func _walk(delta: float) -> void:
	var hold := Input.is_action_pressed(&"interact") or (plays_itself() and wave_near())
	var can_grip := _wave > 0 and wave_near()
	if gripping != (hold and can_grip):
		gripping = hold and can_grip
		_reach_for_rope() if gripping else _carry_her()
	var axis := float(_heading) if plays_itself() else Input.get_axis(&"move_left", &"move_right")
	if gripping or not is_finite(axis):
		axis = 0.0
	var top := lerpf(DRY_SPEED, DEEP_SPEED, clampf(depth() / DEEP, 0.0, 1.0)) * _unit
	# 她滑下來的時候更難走
	top *= 1.0 - 0.18 * _slip
	_speed = move_toward(_speed, axis * top, top * delta / START_TIME)
	var x := _actor.position.x + _speed * delta
	x = clampf(x, minf(_start.x, _goal_x), maxf(_start.x, _goal_x))
	if absf(axis) > 0.1:
		_turn(1 if axis > 0.0 else -1)
	_actor.position.x = x
	var walking := absf(_speed) > 6.0
	_stand(&"walk" if walking else &"idle")
	if walking:
		_slip = minf(1.0, _slip + delta * 0.02)
		_splash_in -= delta
		if _splash_in <= 0.0:
			_splash_in = SPLASH_EVERY
			_water.splash(Vector2(x + _heading * 7.0 * _unit, _water.surface_at(x)), _speed * 0.4, 2)
			Sfx.play(&"step_wet", -6.0, 0.12, 0, 0.8)
	var next: Array = step.get("surges", [])
	if _wave < next.size() and (x - float(next[_wave])) * _heading >= 0.0 and not wave_near():
		_wave += 1
		_water.crest_x = x + _heading * CREST_AHEAD
		_water.crest_power = 1.0
		_struck = false
		if _dark:
			_lightning()
		Sfx.play(&"thunder", -4.0 if _dark else -10.0)
		Sfx.play(&"mat_water", -2.0, 0.1, 0, 0.6)
	if step.has("dark_at") and not _dark and (x - float(step["dark_at"])) * _heading >= 0.0:
		_go_dark(0.25)
	if absf(x - _goal_x) < 1.0 and not wave_near():
		if step.has("sub"):
			phase = Phase.HITCH
			_hitched = 0.0
			_speed = 0.0
			_stand(&"idle")
		elif _line_left < 0.0:
			_leave()


## 浪從前方推過來：抓著繩子就站得住，沒抓就被帶回去。
func _roll_wave(delta: float) -> void:
	if not wave_near():
		return
	_water.crest_x -= _heading * CREST_SPEED * delta
	var gap := (_water.crest_x - _actor.position.x) * _heading
	if not _struck and gap <= HIT_REACH:
		_struck = true
		var at := Vector2(_actor.position.x + _heading * 8.0 * _unit, _water.surface_at(_actor.position.x))
		_water.strike(at, -_heading * 120.0)
		Sfx.play(&"land_wet", 0.0 if not gripping else -4.0, 0.06, 0, 0.75)
		host.shake(2.0 if gripping else 4.0, 0.35)
		if not gripping and phase == Phase.WALK:
			phase = Phase.PUSHED
			_pushed_for = 0.0
			pushes += 1
			_slip = 1.0
			_stand(&"idle")
	elif gap < -CREST_AHEAD * 0.6:
		_water.crest_x = INF
	elif gap < -HIT_REACH * 2.0:
		_water.crest_power = move_toward(_water.crest_power, 0.0, delta * 0.9)


func _be_pushed(delta: float) -> void:
	_pushed_for += delta
	var ease_out := 1.0 - clampf(_pushed_for / PUSH_TIME, 0.0, 1.0)
	var x := _actor.position.x - _heading * PUSH * 2.0 / PUSH_TIME * ease_out * delta
	_actor.position.x = clampf(x, minf(_start.x, _goal_x), maxf(_start.x, _goal_x))
	if _pushed_for >= PUSH_TIME:
		phase = Phase.WALK
		_speed = 0.0


## 停下來把她往上托：按一下，手一沉一提，她回到背上。
func _hitch(delta: float) -> void:
	if _hitched <= 0.0:
		if wave_near() or _line_left >= 0.0:
			return
		if not (Input.is_action_just_pressed(&"interact") or plays_itself()):
			return
		Sfx.play(&"brush_cloth", -10.0)
	_hitched += delta
	var t := clampf(_hitched / HITCH_TIME, 0.0, 1.0)
	# 先沉一點再提上來
	_slip = lerpf(_slip, 1.35, minf(1.0, delta * 14.0)) if t < 0.3 else lerpf(_slip, 0.0, minf(1.0, delta * 9.0))
	if t >= 1.0:
		_water.splash(Vector2(_actor.position.x, _water.surface_at(_actor.position.x)), 30.0, 4)
		_leave()


## 走完了：水還在流、人還在，整個畫面暗下去才算結束。
func _leave() -> void:
	phase = Phase.LEAVE
	_speed = 0.0
	_stand(&"idle")
	await host.cover(1.0, LEAVE_FADE)
	finished = true


func _start_over() -> void:
	phase = Phase.RESET
	host.hush()
	await host.cover(1.0, RESET_FADE)
	if not is_instance_valid(_actor) or host.skipping:
		return
	left = float(step["clock"])
	_actor.position = _start
	_water.crest_x = INF
	_wave = 0
	_line = 0
	_line_left = -1.0
	_speed = 0.0
	_slip = 0.0
	gripping = false
	_turn(_heading)
	_carry_her()
	_follow(1.0)
	_flow(0.0)
	phase = Phase.WALK
	await host.cover(0.0, RESET_FADE)


# --- 人 --------------------------------------------------------------------

func _stand(pose: StringName) -> void:
	if _actor.pose != pose:
		_actor.set_pose(pose)


func _turn(direction: int) -> void:
	if _actor.facing != direction:
		_actor.face(direction)
		if not gripping:
			_carry_her()


func _carry_her() -> void:
	for hand: String in HOLD_LEGS:
		var at: Vector2 = HOLD_LEGS[hand]
		_actor.set_hand_target({"hand": hand, "space": "actor", "to": [at.x * _actor.facing * _unit, at.y * _unit], "time": 0.25})


func _reach_for_rope() -> void:
	_turn(_heading)
	_stand(&"idle")
	if not _actor.set_hand_target({"hand": "front", "space": "actor", "to": [ROPE_AT.x * _heading * _unit, ROPE_AT.y * _unit], "time": 0.16}):
		push_warning("[FloodCarry] %s 的手伸不到繩子" % step["id"])
	Sfx.play(&"brush_cloth", -12.0)


## 她畫在上身後面，掛在胸口的骨頭上，跟著他走路起伏。
func _mount_passenger() -> bool:
	var texture := load(PASSENGER) as Texture2D if ResourceLoader.exists(PASSENGER) else null
	var chest := _actor.rig.bone(&"chest")
	if texture == null or chest == null:
		push_error("[FloodCarry] 揹著的凜放不上去（%s）" % PASSENGER)
		return false
	_passenger = Sprite2D.new()
	_passenger.texture = texture
	_passenger.centered = false
	_passenger.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_passenger.z_index = PASSENGER_Z
	_passenger.scale = Vector2.ONE * PASSENGER_WIDTH / texture.get_width()
	chest.add_child(_passenger)
	_chest_at = _actor.rig.global_transform.affine_inverse() * chest.global_position
	return true


## _slip 讓她慢慢往下滑；位置是骨架座標，換成胸口骨頭底下的位置。
func _seat_passenger() -> void:
	var chest := _actor.rig.bone(&"chest")
	chest.rotation += BACK_LEAN + BRACE_LEAN * _brace
	_actor.rig.bone(&"head").rotation -= HEAD_BACK + BRACE_LEAN * _brace
	_passenger.position = PASSENGER_AT + Vector2(-0.6, SLIP) * _slip - _chest_at


# --- 水與畫面 ---------------------------------------------------------------

func _flow(delta: float) -> void:
	_brace = move_toward(_brace, 1.0 if gripping else 0.0, delta / 0.2)
	_seat_passenger()
	var half := get_viewport().get_visible_rect().size.x * 0.5 / host.cam_zoom + 24.0
	_water.view = Vector2(host.cam_pos.x - half, host.cam_pos.x + half)
	_water.body_x = _actor.position.x
	_water.line_y = _actor.ground_y - depth() * _unit
	_water.advance(delta, host.cam_zoom / get_viewport().get_visible_rect().size.y)
	for prop in _drift:
		if not is_instance_valid(prop):
			continue
		var home: Vector2 = prop.get_meta(&"afloat")
		var moored: bool = prop.get_meta(&"moored")
		if not moored:
			home.x -= _heading * 9.0 * delta
			prop.set_meta(&"afloat", home)
		# 漂著的東西跟著水面：舞台檔的位置是水深 AFLOAT_DEPTH 時的
		var rise := _water.surface_at(home.x + 60.0) - (_actor.ground_y - AFLOAT_DEPTH * _unit)
		prop.position = Vector2(home.x, home.y + rise * (0.35 if moored else 1.0))


func _follow(delta: float) -> void:
	var room := host.stage_rect()
	var half := get_viewport().get_visible_rect().size.x * 0.5 / host.cam_zoom
	var x := clampf(_actor.position.x + _heading * CAMERA_LEAD, room.position.x + half, room.end.x - half)
	host.cam_pos = Vector2(lerpf(host.cam_pos.x, x, 1.0 - exp(-CAMERA_EASE * delta) if delta < 1.0 else 1.0),
			_camera_y - CAMERA_RISE * smoothstep(12.0, 28.0, depth()))
	if _rain != null:
		_rain.position.x = host.cam_pos.x - SCREEN_CENTER   # 雨只有一個畫面寬，跟著鏡頭走


func _go_dark(time: float) -> void:
	_dark = true
	_shift_light("dark", time)
	if time > 0.0:
		Sfx.play(&"power_down", -6.0)


func _shift_light(state: String, time: float) -> void:
	host.stage().set_light_state(state, time)
	if _light_shift != null:
		_light_shift.kill()
	_light_shift = create_tween()
	_light_shift.tween_property(_water, "daylight", float(DAYLIGHT[state]), maxf(time, 0.001))


## 停電以後天上偶爾亮一下，看得到對岸還在；浪來之前那一下最亮。關掉閃光的人不會看到。
func _lightning(state := "flash") -> void:
	if Settings.get_reduce_flashes():
		return
	_glimmer_in = randf_range(GLIMMER_EVERY.x, GLIMMER_EVERY.y)
	_shift_light(state, 0.06)
	await get_tree().create_timer(0.16).timeout
	if _dark and is_instance_valid(host) and host.stage() != null and is_instance_valid(_water):
		_shift_light("dark", 0.7)


func _flicker_far_sky(delta: float) -> void:
	if not _dark or phase == Phase.LEAVE:
		return
	_glimmer_in -= delta
	if _glimmer_in <= 0.0:
		_lightning("glimmer")


# --- 說話與畫面上的字 ---------------------------------------------------------

func _talk(delta: float) -> void:
	if _hud_leaves and absf(float(step["to"]) - _actor.position.x) < HUD_LEAVES:
		_hud_leaves = false
		create_tween().tween_property(_hud, "modulate:a", 0.0, 0.8)
	if _line_left >= 0.0:
		if host.line_done():
			_line_left -= delta
			if _line_left < 0.0:
				host.hush()
		return
	var lines: Array = step.get("steps", [])
	if _line >= lines.size() or phase == Phase.PUSHED:
		return
	var next: Dictionary = lines[_line]
	if (_actor.position.x - float(next.get("at", _start.x))) * _heading >= 0.0:
		_line += 1
		_line_left = LINE_HOLD
		host.speak(next)


func _build_hud() -> void:
	_hud = Control.new()
	_hud_leaves = not step.has("sub")
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var safe := Story.framing.safe_rect()
	_objective = UiKit.heading(str(step["text"]))
	_objective.position = safe.position + Vector2(16.0, 10.0)
	_hud.add_child(_objective)
	var limit := HBoxContainer.new()
	limit.add_theme_constant_override(&"separation", 6)
	limit.position = _objective.position + Vector2(0.0, 19.0)
	limit.add_child(UiKit.label(str(step["title"]), UiKit.FS_BODY, UiStyle.color(&"muted")))
	_digits = UiKit.styled("", &"numeral", UiStyle.color(&"accent"))
	limit.add_child(_digits)
	_hud.add_child(limit)
	_prompt = UiKit.heading("")
	KeyLegend.attach_key(_prompt, &"interact")
	_hud.add_child(_prompt)
	host.add_hud(_hud)
	_refresh_hud()


func _refresh_hud() -> void:
	var second := ceili(left)
	if second != _shown_second:
		_shown_second = second
		_digits.text = "%02d:%02d" % [floori(second / 60.0), second % 60]
		_digits.add_theme_color_override(&"font_color", UiStyle.color(&"danger" if left < DANGER_SECONDS else &"accent"))
	var wanted := ""
	if phase == Phase.HITCH and _hitched <= 0.0 and not wave_near() and _line_left < 0.0:
		wanted = str(step["sub"])
	elif phase == Phase.WALK and wave_near() and not gripping and (_water.crest_x - _actor.position.x) * _heading > HIT_REACH:
		wanted = str(step["prompt"])
	if wanted != _shown_prompt:
		_shown_prompt = wanted
		_prompt.text = "" if wanted.is_empty() else InputBindings.format("{interact} " + wanted)
		_prompt.reset_size()
	if not wanted.is_empty():
		var head := host.to_screen(_actor.position + Vector2(0.0, -70.0 * _unit))
		_prompt.position = Vector2(head.x - _prompt.size.x * 0.5, maxf(Story.framing.safe_rect().position.y + 34.0, head.y - 8.0))
