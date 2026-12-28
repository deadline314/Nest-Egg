class_name LevelCamera
extends Camera2D
## 平台射擊遊戲鏡頭（依業界常見做法）：
##   - 前瞻：鏡頭偏向角色面向，讓玩家看得到前方敵人
##   - 打鬥：設定打開時改看主角與對手的中間（NE-669，預設關）
##   - 垂直死區：空中小跳躍不晃鏡頭，落地或離開死區才跟隨
##   - trauma 震動：強度平方衰減 + 噪聲，比純隨機震動自然
##   - 射擊後座：方向性位移，快速回彈

## 構圖數值（倍率、前瞻、瞄準偏移、垂直偏移、死區、下落預視）在 data/feel/camera.json（CameraTuning），改數字不用改程式。
## 倍率越大視野越小，前瞻與瞄準偏移要一起調，讓面向的前方仍看得到 300 世界像素以上（敵人多半在 240～300 開始攻擊）。
const MAX_SHAKE_PX := 12.0
const SHAKE_ROTATION_PER_PX := 0.0014
const MAX_SHAKES := 8
## 震動來源超過這段距離（像素）後開始衰減，最遠剩 25%。
const SHAKE_FALLOFF_START := 240.0
const SHAKE_FALLOFF_RANGE := 640.0
const DIRECTIONAL_FREQUENCY := 16.0
const KICK_RECOVERY := 16.0
const MAX_KICK := 8.0
## 前瞻翻轉至少保有的橫移速度（世界像素／秒）：主角跑得再快，鏡頭也會慢慢轉到前方。
const MIN_OFFSET_SPEED := 40.0
## 背後威脅與高處的敵人每隔幾秒重新找一次（不每影格走訪敵人）。
const REAR_SCAN_INTERVAL := 0.15
## 邊緣往下看：站著不動的速度門檻、往面向探多遠算「在邊緣」、落差至少多深、落點下方多留的邊距（世界像素）。
const LEDGE_STILL_SPEED := 8.0
const LEDGE_REACH := 14.0
const LEDGE_MIN_DROP := 24.0
const LEDGE_MARGIN := 12.0
## 背後的敵人和主角高度差超過這個值就不算（在別層樓）。
const REAR_SCAN_HEIGHT := 160.0
## 有人在後面追時拉遠到這個倍率；追的人在這麼近以內就留在畫面裡，前瞻讓給他。
const CHASE_SCALE := 0.8
const CHASE_WATCH := 190.0
## 看不看得到對手，從腳底往上這麼高的地方量。
const CHEST_HEIGHT := 28.0
## 已經在打的對手多退這麼遠才不算，站在距離邊緣時鏡頭不會來回切。
const FIGHT_LEAVE_EXTRA := 40.0
## 和對手站在同一層時，準星打在身上本來就會稍微朝下；瞄得比這還斜才算要看下面（aim_dir.y，開始算、完全算）。
const FIGHT_AIM_DOWN := Vector2(0.6, 0.9)
## 主角頭頂到腳底（46）加上畫面上緣血條的高度與鏡頭追上跳躍的延遲（世界像素）。
const HEAD_ROOM := 76.0
## 打鬥時二段跳更快，鏡頭追得更慢，再多讓一點。
const FIGHT_HEAD_ROOM := 88.0
const MAX_LEAN := 64.0
const LEAN_SPEED := 3.5
const LEAN_KEEP := 48.0
const RESTRAINED_VIEW_MARGIN := 80.0
const RESTRAINED_MAX_LOOK_REDUCTION := 38.0
const RESTRAINED_THREAT_RANGE := 300.0

## 目前用的構圖數值；換一組（例如依情境）直接指定即可，下一個物理影格生效。
## 演出拉遠視野：最多拉到平常的幾倍，與平滑速度。
const MIN_VIEW_SCALE := 0.4
const MAX_VIEW_SCALE := 4.0
const VIEW_SCALE_SPEED := 4.0
## 頭目要玩家看到多高的地方時（PatternBoss.view_ceiling），最多拉遠到這個倍率；主角腳下留這麼多。
const CEILING_MIN_SCALE := 0.7
const CEILING_FOOT := 16.0

var tuning: CameraTuning = CameraTuning.profile()
var _shake_reader := Callable()
var _zoom_reader := Callable()
var target: Node2D

## 進行中的震動：[峰值像素, 總秒數, 剩餘秒數, 方向]。
var _shakes: Array[Array] = []
## 縮放脈衝：[幅度, 總秒數, 剩餘秒數]。
var _pulse: Array = []
var _aim_look := Vector2.ZERO
var _kick := Vector2.ZERO
var _look := 0.0
var _fall_look := 0.0
## 掉到原本站的地方下面時，鏡頭往下提前多少（BG-162）：補回跟隨的延遲，落地前就看得到落點。在原地跳不會有。
var _fall_lead := 0.0
var _anchor_y := 0.0
## 背後交戰中的敵人要留在畫面裡所需的距離（世界像素，0＝背後沒有威脅）。
var _rear_room := 0.0
## 正在追她、但不是敵人的那個人（後巷的老鬼）；null＝沒有人在追。
var chaser: Node2D
var _restrained_view := Vector2.ZERO
var _engaged_nearby := false
## 打鬥的構圖：剩幾秒（0＝不在打）、鏡頭該離主角多遠（往對手那邊）。
var _fight_left := 0.0
var _fight_look := 0.0
## 最近的對手在主角的左邊或右邊多遠。
var _fight_nearest := 0.0
## 腳下是實心地面時鏡頭往上抬、少看地底（BG-162；打鬥從 NE-669 起就這樣）：目標與目前值。
var _rise_goal := 0.0
var _rise := 0.0
var _under_feet := PhysicsPointQueryParameters2D.new()
## 畫面裡有敵人站在較高處時鏡頭要上抬的量（世界像素）：目標與目前值。
var _lift_goal := 0.0
var _lift := 0.0
## 站在落差邊緣時往下看的量（_peek 平滑追 _peek_goal）與已經站定多久。
var _peek_goal := 0.0
## 頭目站在比主角低的地方時，鏡頭至少要往下看的量（_floor_look 平滑追 _floor_goal）；負值＝還可以往上抬這麼多。
var _floor_goal := 0.0
var _floor_look := 0.0
## 要看得到的最高處（INF＝沒有）、這一刻往那個構圖靠了多少（0..1）。
var _ceiling := INF
var _ceiling_center := 0.0
var _ceiling_scale := 1.0
var _ceiling_blend := 0.0
var _peek := 0.0
var _still_time := 0.0
var _ledge_ray := PhysicsRayQueryParameters2D.new()
var _rear_scan_left := 0.0
var _noise := FastNoiseLite.new()
var _noise_time := 0.0
var _presentation_owner: WeakRef
## 往新敵人那邊偏一點（NE-577）：玩家照常操作，鏡頭仍跟著人。
var _lean_goal := 0.0
var _lean := 0.0
var _presentation_point := Vector2.ZERO
## 演出時的視野倍率（1＝平常；小於 1 拉遠）。_view_scale 平滑追著它，演出結束再平滑回到 1。
var _presentation_scale := 1.0
var _view_scale := 1.0
var _presentation_mode: ProcessMode
## 進場短片（NE-638）自己算每一格的位置與倍率，不再追趕平滑。
var _driven := false
## 第一次進小區時拉遠看全貌（NE-638）：0 平常～1 整區；人照常走。
var _glance := 0.0
var _glance_rect := Rect2()


## Keep simulation at its existing physics rate and smooth only the player and
## their camera. Other objects retain their current render/update policies.
func follow_player(player: Player) -> void:
	var tree := player.get_tree()
	if not tree.is_physics_interpolation_enabled():
		tree.root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		tree.set_physics_interpolation_enabled(true)
	target = player
	player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON


func _init() -> void:
	# Publish the interpolated canvas before screen-space HUD and text use it.
	process_priority = -10
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS


func _ready() -> void:
	zoom = Vector2.ONE * tuning.zoom
	position_smoothing_enabled = true
	position_smoothing_speed = tuning.smoothing_speed
	limit_smoothed = true
	ignore_rotation = false
	_noise.frequency = 0.15
	EventBus.screen_shake.connect(_on_screen_shake)
	EventBus.camera_kick.connect(_on_camera_kick)
	EventBus.camera_zoom_pulse.connect(_on_zoom_pulse)
	_ledge_ray.collision_mask = Layers.SOLID
	_under_feet.collision_mask = Layers.WORLD
	_shake_reader = func() -> float: return snappedf(offset.length(), 0.1)
	_zoom_reader = func() -> float: return snappedf(zoom.x, 0.001)
	Feel.register_counter("camera_shake_px", _shake_reader)
	Feel.register_counter("camera_zoom", _zoom_reader)
	make_current()


func _exit_tree() -> void:
	# 診斷面板還會讀這兩個計數，鏡頭離開後不能留下指向自己的讀取函式。
	Feel.unregister_counter("camera_shake_px", _shake_reader)
	Feel.unregister_counter("camera_zoom", _zoom_reader)


func set_bounds(bounds: Rect2) -> void:
	limit_left = int(bounds.position.x)
	limit_top = int(bounds.position.y)
	limit_right = int(bounds.end.x)
	limit_bottom = int(bounds.end.y)


func set_restrained_view(columns: Vector2i, tile: int, layout_width: int, resource_path: String) -> void:
	_restrained_view = Vector2.ZERO
	if columns == Vector2i.ZERO:
		return
	if columns.x < 0 or columns.y <= columns.x or columns.y > layout_width or tile <= 0:
		push_warning("[LevelCamera] %s/restrained_view_columns: invalid interval %s" % [resource_path, columns])
		return
	_restrained_view = Vector2(columns) * tile


## 鎖住左界（頭目戰），鏡頭平滑推進。
func lock_left(x: float) -> void:
	limit_left = int(x)


## 立即跳到目標位置（重生時避免鏡頭從遠處滑過來）。
func snap_to_target() -> void:
	if not is_instance_valid(target):
		return
	_anchor_y = target.global_position.y
	_scan_ground()
	_scan_threats()
	_lift = _lift_goal
	_peek_goal = 0.0
	_peek = 0.0
	_still_time = 0.0
	_rear_scan_left = REAR_SCAN_INTERVAL
	_look = _fight_look if _in_fight() else _facing() * _look_goal()
	_rise = _rise_goal
	_fall_look = 0.0
	_fall_lead = 0.0
	global_position = _desired_position()
	target.reset_physics_interpolation()
	# With interpolation active, reset_smoothing alone can reuse the last
	# rendered camera position. Rebuild both samples from the destination first.
	var smoothing := position_smoothing_enabled
	position_smoothing_enabled = false
	reset_physics_interpolation()
	reset_smoothing()
	position_smoothing_enabled = smoothing
	# A resumed conversation may pause before the next physics camera callback.
	# Publish the snapped view now so its background is already the current area.
	force_update_scroll()


func _physics_process(delta: float) -> void:
	if _presentation_owner != null:
		var owner: Object = _presentation_owner.get_ref()
		if is_instance_valid(owner) and _driven:
			global_position = _presentation_point
			_view_scale = _presentation_scale
			_frame_presentation(delta)
			return
		if is_instance_valid(owner):
			global_position = global_position.lerp(_presentation_point, 1.0 - exp(-6.0 * maxf(0.0, delta)))
			_view_scale = lerpf(_view_scale, _presentation_scale, 1.0 - exp(-VIEW_SCALE_SPEED * maxf(0.0, delta)))
			_frame_presentation(delta)
			return
		_release_presentation_focus()
	if is_instance_valid(target):
		# 站定才算時間；一動就收回往下看的量（邊跑邊過平台邊緣時鏡頭不會上下晃）。
		if _is_grounded() and absf(_target_velocity_x()) < LEDGE_STILL_SPEED:
			_still_time += delta
		else:
			_still_time = 0.0
			_peek_goal = 0.0
		_fight_left = maxf(0.0, _fight_left - delta)
		_rear_scan_left -= delta
		if _rear_scan_left <= 0.0:
			_rear_scan_left = REAR_SCAN_INTERVAL
			_scan_ground()
			_scan_threats()
			_scan_ledge()
		_lift = lerpf(_lift, _lift_goal, minf(1.0, tuning.fall_look_speed * delta))
		_rise = lerpf(_rise, _rise_goal, minf(1.0, tuning.fight_look_speed * delta))
		_peek = lerpf(_peek, _peek_goal, minf(1.0, tuning.fall_look_speed * delta))
		_floor_look = lerpf(_floor_look, _floor_goal, minf(1.0, tuning.fall_look_speed * delta))
		var y := target.global_position.y
		_fall_lead = 0.0
		if _is_grounded():
			_anchor_y = y
		elif y > _anchor_y + tuning.deadzone_down:
			_anchor_y = y - tuning.deadzone_down
			_fall_lead = maxf(0.0, _target_velocity_y()) * tuning.fall_lead
		elif y < _anchor_y - tuning.deadzone_up:
			_anchor_y = y + tuning.deadzone_up
		# 轉向時前瞻與瞄準偏移翻到另一邊；鏡頭跟隨目標的總橫移速度（主角移動＋偏移變化）有上限，
		# 主角邊跑邊轉身時偏移讓出跑速那部分，站著轉身仍然很快，拉近後不會一下子甩過去。
		var old_look := _look
		var old_aim_x := _aim_look.x
		var next_look := lerpf(_look, _fight_look, minf(1.0, tuning.fight_look_speed * delta)) if _in_fight() \
				else lerpf(_look, _facing() * _look_goal(), minf(1.0, tuning.look_ahead_speed * delta))
		_update_aim_look(delta)
		var change := (next_look - old_look) + (_aim_look.x - old_aim_x)
		var speed := _target_velocity_x()
		var budget := maxf(MIN_OFFSET_SPEED, tuning.pan_max_speed - absf(speed)) * delta
		# 邊打邊跑遠時，偏移往對手那邊等於鏡頭跟得慢一點，不會甩；跟不上的話對手會跑出畫面。
		if _in_fight() and change * speed < 0.0:
			budget = tuning.pan_max_speed * delta
		if absf(change) > budget:
			var k := budget / absf(change)
			next_look = old_look + (next_look - old_look) * k
			_aim_look.x = old_aim_x + (_aim_look.x - old_aim_x) * k
		_look = next_look
		_update_fall_look(delta)
		_lean = lerpf(_lean, 0.0 if _in_fight() else _lean_goal, 1.0 - exp(-LEAN_SPEED * delta))
		_update_ceiling(delta)
		global_position = _desired_position().lerp(_center_to_show(_glance_rect), _glance)
	_kick = _kick.lerp(Vector2.ZERO, minf(1.0, KICK_RECOVERY * delta))
	_noise_time += delta * 60.0
	var shake_offset := _shake_offset(delta)
	# 震動與後座以 shake_reference_zoom 調過；換算成目前倍率，畫面上的晃動幅度不因拉近而變大。
	var screen_scale := tuning.shake_reference_zoom / tuning.zoom
	offset = (_kick + shake_offset) * screen_scale
	rotation = SHAKE_ROTATION_PER_PX * shake_offset.length() * _noise.get_noise_2d(_noise_time, 100.0) * 2.0
	position_smoothing_speed = tuning.smoothing_speed
	_view_scale = lerpf(_view_scale, _ceiling_scale if _ceiling != INF else _chase_scale(), 1.0 - exp(-VIEW_SCALE_SPEED * maxf(0.0, delta)))
	zoom = Vector2.ONE * tuning.zoom * lerpf(_view_scale, scale_to_show(_glance_rect), _glance) * (1.0 + _pulse_amount(delta))


func _frame_presentation(delta: float) -> void:
	zoom = Vector2.ONE * tuning.zoom * _view_scale
	_noise_time += delta * 60.0
	offset = _shake_offset(delta) * tuning.shake_reference_zoom / tuning.zoom
	force_update_scroll()


## A temporary presentation owns only camera framing; gameplay, zoom and tuning
## stay with their existing owners. Another caller cannot release this scope.
## view_scale < 1 pulls the view out for the presentation (e.g. a switch showing what it opened far away), > 1 moves in;
## it eases in and, after release, eases back to the normal zoom.
func acquire_presentation_focus(owner: Object, point: Vector2, view_scale := 1.0) -> bool:
	if not is_instance_valid(owner) or not point.is_finite() or (_presentation_owner != null and is_instance_valid(_presentation_owner.get_ref())):
		return false
	_presentation_owner = weakref(owner)
	_presentation_point = point
	_presentation_scale = clampf(view_scale, MIN_VIEW_SCALE, MAX_VIEW_SCALE) if is_finite(view_scale) else 1.0
	_presentation_mode = process_mode
	process_mode = Node.PROCESS_MODE_ALWAYS
	return true


func move_presentation_focus(owner: Object, point: Vector2, view_scale := 1.0) -> void:
	if _presentation_owner != null and _presentation_owner.get_ref() == owner and point.is_finite():
		_presentation_point = point
		_presentation_scale = clampf(view_scale, MIN_VIEW_SCALE, MAX_VIEW_SCALE)


## 短片每一格都給位置：鏡頭照走，不自己平滑。
func drive_presentation(owner: Object, point: Vector2, view_scale: float) -> void:
	if _presentation_owner == null or _presentation_owner.get_ref() != owner:
		return
	move_presentation_focus(owner, point, view_scale)
	_driven = true
	position_smoothing_enabled = false


## 現在還給玩家的話鏡頭會停在哪裡（關卡邊界內）：短片的頭尾接這一點，交還時不跳。
func rest_point() -> Vector2:
	var half := get_viewport_rect().size * 0.5 / tuning.zoom
	var low := Vector2(limit_left, limit_top) + half
	var high := Vector2(limit_right, limit_bottom) - half
	return _desired_position().clamp(low, low.max(high)) if is_instance_valid(target) else global_position


## 要看到整塊 rect 得拉到幾倍（1＝平常），不會拉到關卡外面。
func scale_to_show(rect: Rect2) -> float:
	if not rect.has_area():
		return 1.0
	var view := get_viewport_rect().size / tuning.zoom
	var world := Vector2(limit_right - limit_left, limit_bottom - limit_top)
	var fit := minf(view.x / rect.size.x, view.y / rect.size.y)
	return clampf(maxf(fit, maxf(view.x / world.x, view.y / world.y)), MIN_VIEW_SCALE, 1.0)


## 整塊放得下就看正中間；放不下的方向跟著人，不把她擠出畫面。
func _center_to_show(rect: Rect2) -> Vector2:
	var spare := (rect.size - get_viewport_rect().size / tuning.zoom / scale_to_show(rect)).max(Vector2.ZERO) * 0.5
	return target.global_position.clamp(rect.get_center() - spare, rect.get_center() + spare)


func glance_at(rect: Rect2, amount: float) -> void:
	_glance_rect = rect
	_glance = clampf(amount, 0.0, 1.0)


func lean_toward(offset_x: float) -> void:
	_lean_goal = clampf(offset_x, -MAX_LEAN, MAX_LEAN)


## 演出期間鏡頭該對準哪裡：x 在畫面正中，站在 floor_y 的人腳底留在對話框之上。
func dialogue_point(x: float, floor_y: float) -> Vector2:
	var feet_y := CutsceneChecker.FEET_MAX_SCREEN_Y - 4.0
	return Vector2(x, floor_y - (feet_y - get_viewport_rect().size.y * 0.5) / zoom.y)


## 鏡頭被帶去看別的地方，而 point 不在畫面裡。
func is_looking_away_from(point: Vector2) -> bool:
	return _presentation_owner != null and not get_viewport_rect().has_point(get_viewport().get_canvas_transform() * point)


func release_presentation_focus(owner: Object) -> void:
	if _presentation_owner != null and _presentation_owner.get_ref() == owner:
		_release_presentation_focus()


func _release_presentation_focus() -> void:
	_presentation_owner = null
	if _driven:
		_driven = false
		position_smoothing_enabled = true
	process_mode = _presentation_mode


func _desired_position() -> Vector2:
	# 往下看的三個來源（瞄準下方、站在邊緣、下落）加起來有上限；往上瞄不受影響。
	var look := minf(maxf(_aim_look.y, 0.0) + _peek + _fall_look, tuning.down_look_max) + minf(_aim_look.y, 0.0)
	# 頭目的腳底至少要看得到，往上瞄也一樣；但不能把主角自己推出去：跳起來時先讓出頭頂到畫面上緣（含血條）的位置。
	var head_room := target.global_position.y - (_anchor_y + tuning.vertical_offset - get_viewport_rect().size.y * 0.5 / tuning.zoom) - HEAD_ROOM
	# 打鬥時跳過對手頭頂往下開槍，也先讓出頭頂的位置。
	if _in_fight():
		look = minf(look, maxf(0.0, head_room + HEAD_ROOM - FIGHT_HEAD_ROOM))
	look = maxf(look, minf(_floor_look, minf(head_room, tuning.down_look_max)))
	# 往新敵人偏的量不能把主角自己擠出畫面。
	var ahead := _look + _aim_look.x
	var room := get_viewport_rect().size.x * 0.5 / tuning.zoom - LEAN_KEEP
	var lean := clampf(_lean, minf(0.0, -room - ahead), maxf(0.0, room - ahead))
	# 要往下看的時候讓出上抬量；上層有敵人時兩種上抬取大的，不相加。
	var raised := maxf(_lift, _rise - maxf(0.0, look))
	var y := lerpf(_anchor_y + _fall_lead + tuning.vertical_offset + look - raised, _ceiling_center, _ceiling_blend)
	return Vector2(target.global_position.x + ahead + lean + _retreat_follow_x(), y)


## 從要看到的最高處到主角腳下都放進畫面：先算要拉多遠，再把那一段放在正中間。
func _update_ceiling(delta: float) -> void:
	if _ceiling != INF:
		var height := get_viewport_rect().size.y / tuning.zoom
		_ceiling_scale = clampf(height / maxf(1.0, _anchor_y + CEILING_FOOT - _ceiling), CEILING_MIN_SCALE, 1.0)
		_ceiling_center = _anchor_y + CEILING_FOOT - height * 0.5 / _ceiling_scale
	_ceiling_blend = lerpf(_ceiling_blend, 1.0 if _ceiling != INF else 0.0, 1.0 - exp(-VIEW_SCALE_SPEED * delta))


## 速度除以平滑速率是鏡頭追蹤的位移延遲。後退時補回一部分，讓落點較早入鏡。
func _retreat_follow_x() -> float:
	var player := target as Player
	if not position_smoothing_enabled or player == null:
		return 0.0
	var velocity_x := player.velocity.x
	if velocity_x * player.facing >= 0.0:
		return 0.0
	# A dash keeps moving after its direction button is released.
	if player.state == Player.State.DASH:
		return clampf(velocity_x / tuning.smoothing_speed, -tuning.retreat_dash_look_max, tuning.retreat_dash_look_max)
	if player.state != Player.State.NORMAL or tuning.retreat_look_max <= 0.0 \
			or velocity_x * Input.get_axis(&"move_left", &"move_right") <= 0.0:
		return 0.0
	return clampf(velocity_x / tuning.smoothing_speed, -tuning.retreat_look_max, tuning.retreat_look_max)


## 腳底下方目前看得到多少（世界像素，鏡頭停穩、沒有往下看時）。
func below_visible() -> float:
	return get_viewport_rect().size.y * 0.5 / tuning.zoom + tuning.vertical_offset


## 站在落差邊緣、面向落差停住一下：往下看到落點（NE-256）。腳前就是地面、底下沒有地面（掉出地圖的坑）都不看。
func _scan_ledge() -> void:
	_peek_goal = 0.0
	if tuning.ledge_peek_max <= 0.0 or _still_time < tuning.ledge_peek_delay or not is_instance_valid(target) or not is_inside_tree():
		return
	var seen_below := below_visible()
	_ledge_ray.from = target.global_position + Vector2(_facing() * LEDGE_REACH, -4.0)
	_ledge_ray.to = _ledge_ray.from + Vector2(0.0, seen_below + tuning.ledge_peek_max + LEDGE_MARGIN + 4.0)
	var hit := get_world_2d().direct_space_state.intersect_ray(_ledge_ray)
	if hit.is_empty():
		return
	var drop: float = (hit["position"] as Vector2).y - target.global_position.y
	if drop < LEDGE_MIN_DROP:
		return
	var needed := drop + LEDGE_MARGIN - seen_below
	# 往下看的量先抵掉上抬量，差一點點看不到時要多看一些才夠。
	_peek_goal = clampf(maxf(needed, (needed + _rise_goal) * 0.5), 0.0, tuning.ledge_peek_max)


## 腳下是實心地面才上抬；站在架子上、下面是空的，就維持看得到下面。跳起來時不變，鏡頭不會跟著上下晃。
func _scan_ground() -> void:
	if not _is_grounded() or not is_inside_tree():
		return
	_under_feet.position = target.global_position + Vector2(0.0, below_visible() * 0.5)
	_rise_goal = 0.0 if get_world_2d().direct_space_state.intersect_point(_under_feet, 1).is_empty() else tuning.flat_rise


## 關卡鏡頭的基礎倍率（工具與探針用，和遊戲中的鏡頭一致）。
static func base_zoom() -> float:
	return CameraTuning.profile().zoom


## 前瞻的目標距離：平常是 look_ahead；背後有交戰中的敵人時縮小，讓牠和一點邊距留在畫面裡。
func _look_goal() -> float:
	if target is Player and (target as Player).turned_away:
		return 0.0
	if _rear_room <= 0.0:
		return maxf(0.0, tuning.look_ahead - _restrained_look())
	var aim_forward := maxf(0.0, _aim_look.x * _facing())
	return clampf(_rear_forward_room() - aim_forward, 0.0, tuning.look_ahead)


func _in_fight() -> bool:
	return _fight_left > 0.0


## 朝下的準星是不是還落在最近的對手身上：對手貼得很近時角度很陡，那不是要看下面。
func _aims_at_nearest(aim: Vector2) -> bool:
	return aim.x * _fight_nearest > 0.0 and aim.y * absf(_fight_nearest) <= absf(aim.x) * CHEST_HEIGHT


## 主角與對手的中間（NE-669）：offsets 是交戰中的對手離主角多遠（右邊為正），drop 是最低的那個比主角低多少。
## 從近的開始收，收到兩端放不進畫面為止；對手太遠時偏移有上限，主角不會被推出去。
func _frame_fight(offsets: Array[float], drop: float) -> void:
	var player := target as Player
	if offsets.is_empty() or not Settings.get_fight_camera() or not HudRules.in_combat() or (player != null and is_instance_valid(player.mounted_vehicle)):
		return
	offsets.sort_custom(func(a: float, b: float) -> bool: return absf(a) < absf(b))
	_fight_nearest = offsets[0]
	var span := get_viewport_rect().size.x / tuning.zoom - tuning.fight_margin * 2.0
	var left := 0.0
	var right := 0.0
	for i in offsets.size():
		var wider := maxf(right, offsets[i]) - minf(left, offsets[i])
		if i == 0 or wider <= span:
			left = minf(left, offsets[i])
			right = maxf(right, offsets[i])
	var farthest := tuning.look_ahead + tuning.aim_look
	_fight_look = clampf((left + right) * 0.5, -farthest, farthest)
	_fight_left = tuning.fight_hold
	_rise_goal = tuning.flat_rise if drop <= 0.0 else clampf(below_visible() - drop - tuning.below_margin, 0.0, tuning.flat_rise)


func _restrained_look() -> float:
	if _restrained_view == Vector2.ZERO or _engaged_nearby or not is_instance_valid(target) or Settings.get_reduce_ui_motion():
		return 0.0
	var x := target.global_position.x
	var distance_from_edge := minf(x - _restrained_view.x, _restrained_view.y - x)
	return RESTRAINED_MAX_LOOK_REDUCTION * smoothstep(0.0, RESTRAINED_VIEW_MARGIN, distance_from_edge)


func _rear_forward_room() -> float:
	return maxf(0.0, get_viewport_rect().size.x * 0.5 / (tuning.zoom * _chase_scale()) - _rear_room)


func _chase_scale() -> float:
	return CHASE_SCALE if is_instance_valid(chaser) else 1.0


## 一次走訪敵人，更新這些構圖需求：
##   _rear_room——背後 rear_watch_range 內、同一層、正在交戰的敵人要留在畫面裡所需看到的距離；
##   _lift_goal——畫面左右範圍內、站在較高處（above_watch_range 以內）的敵人，頭頂要留在畫面裡所需的上抬量（上限 above_max_lift）；
##   _floor_goal——主角站在高處時，醒著的頭目腳下的地面加 below_margin 要留在畫面裡：地上的預兆看不到就不公平（NE-560）。頭目或主角跳在空中時維持原本的量。
func _scan_threats() -> void:
	_rear_room = 0.0
	_lift_goal = 0.0
	_engaged_nearby = false
	_ceiling = INF
	var opponents: Array[float] = []
	var opponent_drop := 0.0
	var fight_range := tuning.fight_range + (FIGHT_LEAVE_EXTRA if _in_fight() and tuning.fight_range > 0.0 else 0.0)
	# 沒有這種頭目時，等於往上瞄到底也不受限。
	var floor_goal := -0.5 * tuning.aim_look
	if not is_instance_valid(target) or not is_inside_tree():
		return
	var facing := _facing()
	var origin := target.global_position
	var view := get_viewport_rect().size * 0.5 / tuning.zoom
	# 鏡頭停穩時腳底上方看得到的高度。
	var above_visible := view.y - tuning.vertical_offset
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dying():
			continue
		var delta := enemy.global_position - origin
		if (tuning.rear_watch_range > 0.0 or _restrained_view != Vector2.ZERO) and enemy.is_engaged() and absf(delta.y) <= REAR_SCAN_HEIGHT:
			if _restrained_view != Vector2.ZERO and absf(delta.x) <= RESTRAINED_THREAT_RANGE:
				_engaged_nearby = true
			var behind := -delta.x * facing
			if behind > 0.0 and behind <= tuning.rear_watch_range:
				_rear_room = maxf(_rear_room, behind + tuning.rear_margin)
		if absf(delta.x) <= fight_range and absf(delta.y) <= REAR_SCAN_HEIGHT and enemy.is_engaged() and not _behind_floor(enemy, delta.y):
			opponents.append(delta.x)
			opponent_drop = maxf(opponent_drop, enemy.global_position.y - _anchor_y)
		var rise := -delta.y
		if tuning.above_max_lift > 0.0 and rise > 0.0 and rise <= tuning.above_watch_range and absf(delta.x) <= view.x + tuning.look_ahead:
			var height := enemy.data.body_size.y if enemy.data != null else 0.0
			_lift_goal = maxf(_lift_goal, rise + height + tuning.above_margin - above_visible)
		var boss := enemy as PatternBoss
		if boss != null and boss.is_awake():
			_ceiling = minf(_ceiling, boss.view_ceiling())
		if tuning.below_watch_range > 0.0 and boss != null and boss.is_awake() and absf(delta.x) <= view.x + tuning.look_ahead:
			var drop := boss.global_position.y - _anchor_y
			if not boss.is_on_floor() or not _is_grounded():
				floor_goal = maxf(floor_goal, _floor_goal)
			elif drop > 0.0 and drop <= tuning.below_watch_range:
				floor_goal = maxf(floor_goal, drop + tuning.below_margin - below_visible())
	if is_instance_valid(chaser) and chaser.is_visible_in_tree():
		var gap := (origin.x - chaser.global_position.x) * facing
		if gap > 0.0 and gap <= CHASE_WATCH and absf(chaser.global_position.y - origin.y) <= REAR_SCAN_HEIGHT:
			_rear_room = maxf(_rear_room, gap + tuning.rear_margin)
	_lift_goal = clampf(_lift_goal, 0.0, tuning.above_max_lift)
	_floor_goal = floor_goal
	_frame_fight(opponents, opponent_drop)


## 不在同一層、中間又隔著地板或天花板的對手（例如地下道裡聽到聲音的人）看不到，不算這場打鬥。
func _behind_floor(enemy: Enemy, height: float) -> bool:
	if absf(height) < LEDGE_MIN_DROP or enemy is PatternBoss:
		return false
	var chest := Vector2(0.0, -CHEST_HEIGHT)
	var query := PhysicsRayQueryParameters2D.create(enemy.global_position + chest, target.global_position + chest, Layers.WORLD)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _target_velocity_x() -> float:
	var body := target as CharacterBody2D
	return body.velocity.x if body != null else 0.0


func _target_velocity_y() -> float:
	var body := target as CharacterBody2D
	return body.velocity.y if body != null else 0.0


func _facing() -> float:
	var player := target as Player
	if player == null:
		return 1.0
	return float(player.shouldered if player.shouldered != 0 else player.facing)   # 被扛著走時看的是走的方向


func _is_grounded() -> bool:
	var player := target as Player
	if player != null and is_instance_valid(player.mounted_vehicle):
		return player.mounted_vehicle.is_on_floor()
	var body := target as CharacterBody2D
	return body.is_on_floor() if body != null else true


## 把進行中的震動加總成鏡頭位移：每個震動從峰值像素隨剩餘時間平方衰減，持續秒數真的生效；
## 有方向的震動沿方向來回衰減（加一點雜訊），沒有方向的用雜訊；總量有上限。
func _shake_offset(delta: float) -> Vector2:
	var total := Vector2.ZERO
	var noise := Vector2(_noise.get_noise_2d(_noise_time, 0.0), _noise.get_noise_2d(0.0, _noise_time)) * 2.0
	for i in range(_shakes.size() - 1, -1, -1):
		var entry := _shakes[i]
		entry[2] = float(entry[2]) - delta
		if float(entry[2]) <= 0.0:
			_shakes.remove_at(i)
			continue
		var k := float(entry[2]) / float(entry[1])
		var amplitude := float(entry[0]) * k * k
		var direction: Vector2 = entry[3]
		if direction == Vector2.ZERO:
			total += noise * amplitude
		else:
			total += direction * sin(float(entry[2]) * TAU * DIRECTIONAL_FREQUENCY) * amplitude + noise * amplitude * 0.25
	return total.limit_length(MAX_SHAKE_PX)


func _shake_magnitude(delta: float) -> float:
	return _shake_offset(delta).length()


func _on_screen_shake(px: float, duration: float, direction: Vector2, origin: Vector2) -> void:
	if origin != Vector2.INF:
		var falloff := clampf(1.0 - (origin.distance_to(global_position) - SHAKE_FALLOFF_START) / SHAKE_FALLOFF_RANGE, 0.25, 1.0)
		px *= falloff
	if _shakes.size() >= MAX_SHAKES:
		_shakes.remove_at(0)
	_shakes.append([px, duration, duration, direction.normalized()])


func _on_zoom_pulse(amount: float, duration: float) -> void:
	if duration > 0.0:
		_pulse = [amount, duration, duration]


## 縮放脈衝：先拉近再回復（正弦一個半週期）。
func _pulse_amount(delta: float) -> float:
	if _pulse.is_empty():
		return 0.0
	_pulse[2] = float(_pulse[2]) - delta
	if float(_pulse[2]) <= 0.0:
		_pulse = []
		return 0.0
	return float(_pulse[0]) * sin(PI * (1.0 - float(_pulse[2]) / float(_pulse[1])))


## 鏡頭往準星方向偏移一點；暫時不能瞄準（講電話、死亡）時固定不動。
func _update_aim_look(delta: float) -> void:
	var player := target as Player
	var goal := Vector2.ZERO
	if player != null and not player.is_dead() and not player.is_on_phone():
		# 往上瞄維持一半的偏移；往下瞄用 aim_look_down，才看得到落差底下。
		var vertical := player.aim_dir.y * tuning.aim_look_down if player.aim_dir.y > 0.0 else player.aim_dir.y * 0.5 * tuning.aim_look
		if vertical > 0.0 and _in_fight() and tuning.flat_rise > 0.0:
			var same_floor := _rise_goal / tuning.flat_rise
			var down := 0.0 if _aims_at_nearest(player.aim_dir) else smoothstep(FIGHT_AIM_DOWN.x, FIGHT_AIM_DOWN.y, player.aim_dir.y)
			vertical *= lerpf(1.0, down, same_floor)
		goal = Vector2(0.0 if _in_fight() else player.aim_dir.x * tuning.aim_look, vertical)
		if _rear_room > 0.0:
			var facing := float(player.facing)
			goal.x = facing * minf(goal.x * facing, _rear_forward_room())
		_aim_look = _aim_look.lerp(goal, minf(1.0, tuning.aim_look_speed * delta))


## 下落時鏡頭往下看（視野拉近後腳下的空間變少）；落地或上升時平滑回到原位。
func _update_fall_look(delta: float) -> void:
	var body := target as CharacterBody2D
	var fall_speed := body.velocity.y if body != null and not _is_grounded() else 0.0
	var goal := clampf((fall_speed - tuning.fall_look_from) * tuning.fall_look_gain, 0.0, tuning.fall_look_max)
	_fall_look = lerpf(_fall_look, goal, minf(1.0, tuning.fall_look_speed * delta))


func _on_camera_kick(kick_offset: Vector2) -> void:
	_kick = (_kick + kick_offset).limit_length(MAX_KICK)
