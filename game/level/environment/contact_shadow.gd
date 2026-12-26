class_name ContactShadow
extends Node2D
## 角色腳下的影子（BG-29、BG-141）：往下找實際的支撐面（地面或單向平台），影子畫在那個面上。
##   踩在地上：每隻鞋底各一小片最深的影子（跟著骨架的腳走，抬起的那隻腳就淡掉；兩腳之間透得出地面，看得出哪隻腳踩著），加上整個身體的一片淡影，
##             再從腳邊往背光的那一側拖出一道，靠腳硬、越遠越淡。
##   離地：    影子留在底下的地面，越高越散越淡，但一直看得到自己會落在哪裡；MAX_DROP 以內沒有支撐面就不畫，不會浮在坑洞上，也不會穿到下一層。
##   台階：    每一階畫在自己的高度，剛好畫到那一階的邊；懸空的那一側不畫。
## 燈的方向來自場景燈、槍燈與開槍爆炸的閃光（LightKit.FLASH_LIGHTS）：燈滅了、被打壞了或被牆擋住，拖出去的那道就跟著消失。
## 站著不動時不重新打射線、不重畫；沒有每影格配置。原點要放在角色的腳底。

## 橫向取樣的射線數（奇數，中間一支在正下方），以及往背光側多探幾支（那一側有沒有地面、有沒有台階）。
const SAMPLES := 5
const LEAN_SAMPLES := 3
## 跨步時腳會超出身體的寬度：身體兩側各多探一支，離身體邊緣這麼遠（像素）。
const STRIDE := 16.0
## 往下找支撐面的最遠距離（像素）：大約是主角跳躍的最高點再多一點。
const MAX_DROP := 150.0
## 射線起點在腳底上方多少，避免起點卡在地面裡。
const PROBE_LIFT := 6.0
## 相鄰取樣的落點高度差在這個範圍內算同一個面；再低一階（不超過 STEP_DROP）的面也有影子，畫在它自己的高度。
const SURFACE_TOLERANCE := 5.0
const STEP_DROP := 20.0
## 腳底離支撐面不超過這麼多（像素）才算踩著。
const STANDING := 1.0
## 倒在地上的身體、站著時身體的淡影、腳底的深影與拖出去那一道的不透明度；沒有腳的生物（四足、機械）中間那一片用 BASE_ALPHA。
const BODY_ALPHA := 0.6
const STANDING_ALPHA := 0.36
const BASE_ALPHA := 0.94
const LEAN_ALPHA := 0.74
## 離地最高時，影子比踩在地上寬多少；離地後還留多少深淺（最後一段才淡到沒有，走出 MAX_DROP 時不會突然消失）。
const HEIGHT_SPREAD := 1.4
const AIR_ALPHA := 0.75
const FADE_FROM := 0.85
## 體型超過這個半寬（像素）的角色，腳底的深影跟著變寬，最多到 MAX_BULK 倍；整個身體的淡影也深一點。
const NORMAL_HALF_WIDTH := 10.0
const MAX_BULK := 1.8
const BULK_ALPHA := 0.5
## 一隻鞋底深影的半寬（像素）：比鞋子長一點點，兩腳靠近時也不會連成一條。過場的地板有透視，用 ShadowPaint.FOOT_HALF。
const FOOT_HALF := 9.0
## 找一階的邊在哪裡時對分幾次（最寬 STRIDE 像素，六次之後誤差不到半像素）。
const EDGE_STEPS := 6
const MAX_HEIGHT := ShadowPaint.HEIGHT
const SURFACE_LIP := ShadowPaint.LIP
## 深色核心占整個影子寬度的比例（沒有腳的生物）。
const CORE_WIDTH := 0.7
## 腳印比這還寬就是倒在地上：整個身體貼著地面，不分兩隻腳。
const LYING_HALF_WIDTH := 32.0
## 離地多高時腳底的深影與拖出去的那道完全消失（像素）。
const LIFT_FADE := 26.0
## 多久重新找一次照著自己的燈（秒）；所有影子共用同一份燈的清單。
const LIGHT_REFRESH := 0.15
const LIGHT_LIST_REFRESH := 0.3
## 換到另一盞燈時，影子的長度每秒最多變多少像素、深淺每秒最多變多少：連續移過去，不跳。
const LEAN_SPEED := 260.0
const LEAN_FADE_SPEED := 6.0
## 站著不動時多久重新確認一次腳下的地面（地板會被炸掉、平台會收起來）。
const PROBE_REFRESH := 0.25
const REDRAW_EPSILON := 0.25
## 比這更陡（弧度）的是牆角，不是能躺影子的坡。
const STEEPEST := 0.7
## 骨架是生成之後才掛上去的：找幾次都沒有就當作沒有腳。
const RIG_TRIES := 8

## 腳印的半寬（像素）。姿勢改變（倒地、四足）時由擁有者調整。
var half_width := 10.0:
	set(value):
		half_width = maxf(2.0, value)
		_place_rays()

var _slope := 0.0  ## 腳下的坡面有多斜（弧度）；0＝平地
var _rays: Array[RayCast2D] = []
var _stride_rays: Array[RayCast2D] = []
var _lean_rays: Array[RayCast2D] = []
var _edge_ray: RayCast2D
## 每一支身體射線打到的高度（本地 y；INF＝沒打到）。
var _hits := PackedFloat32Array()
## 影子的左右邊界與支撐面高度（本地座標）、目前的強度（0＝不畫）。
var _left := 0.0
var _right := 0.0
var _surface := 0.0
var _strength := 0.0
## 往背光側拖出去的長度（像素，左負右正）與深淺，以及要過去的目標。
var _shift := 0.0
var _shift_alpha := 0.0
var _lean_target := Vector2.ZERO
var _light_timer := 0.0
var _probe_timer := 0.0
var _probed_at := Vector2(INF, INF)
var _probed_lean := 0.0
## 腳下的支撐面，每筆（左、右、高度）；由左到右。
var _spans := PackedVector3Array()
var _feet := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var _drawn_feet := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var _has_feet := false
var _rig: CharacterRig
var _rig_tries := 0
var _light_query: PhysicsRayQueryParameters2D

static var _lights: Array[PointLight2D] = []
static var _lights_frame := -1
## 這一個物理格最亮的閃光；沒有就是 null。
static var _flash: PointLight2D
static var _flash_frame := -1


## 在 body（原點在腳底的角色）底下建立影子；body 是碰撞體時射線會略過它自己。
static func attach(body: Node2D, footprint_half_width: float) -> ContactShadow:
	var shadow := ContactShadow.new()
	shadow.name = "ContactShadow"
	shadow.half_width = footprint_half_width
	body.add_child(shadow)
	# 站在地上、有接觸陰影的角色，也會依光源在背後的牆上投影（WallShadows）。
	body.add_to_group(WallShadows.CASTER_GROUP)
	return shadow


func _ready() -> void:
	# 畫在地形之上、所有角色零件之下。
	z_as_relative = false
	z_index = WorldLayers.ENTITY_BEHIND
	var owner_body := get_parent() as CollisionObject2D
	_hits.resize(SAMPLES)
	for i in SAMPLES + 2 + LEAN_SAMPLES + 1:
		var ray := RayCast2D.new()
		ray.collision_mask = Layers.SOLID
		ray.hit_from_inside = false
		ray.enabled = false  # 只在位置變了才打（_probe），不讓引擎每格都算
		ray.target_position = Vector2(0.0, MAX_DROP + PROBE_LIFT)
		if owner_body != null:
			ray.add_exception(owner_body)
		add_child(ray)
		if i == SAMPLES + 2 + LEAN_SAMPLES:
			_edge_ray = ray
		else:
			(_rays if i < SAMPLES else (_stride_rays if i < SAMPLES + 2 else _lean_rays)).append(ray)
	_place_rays()
	_light_query = PhysicsRayQueryParameters2D.new()
	_light_query.collision_mask = Layers.WORLD
	_light_timer = randf() * LIGHT_REFRESH
	_probe_timer = randf() * PROBE_REFRESH


func _place_rays() -> void:
	for i in _rays.size():
		var offset := lerpf(-half_width, half_width, float(i) / float(SAMPLES - 1))
		_rays[i].position = Vector2(offset, -PROBE_LIFT)
	_probed_at = Vector2(INF, INF)


## 身體取樣範圍的邊（最外側那支射線再半格）。
func _edge() -> float:
	return half_width * (1.0 + 1.0 / float(SAMPLES - 1))


## 目前有沒有畫出陰影（測試與量測用）。
func is_cast() -> bool:
	return _strength > 0.0


## 腳下那片影子在世界座標的範圍，不含往背光側拖出去的部分（沒有影子時是空的）。
func world_rect() -> Rect2:
	if _strength <= 0.0:
		return Rect2()
	return Rect2(to_global(Vector2(_left, _surface - SURFACE_LIP)), Vector2(_right - _left, MAX_HEIGHT))


func _physics_process(delta: float) -> void:
	_light_timer -= delta
	_probe_timer -= delta
	if _light_timer <= 0.0:
		_light_timer = LIGHT_REFRESH
		_lean_target = _scene_lean()
		_find_rig()
	_follow_lights(delta)
	var moved := absf(global_position.x - _probed_at.x) + absf(global_position.y - _probed_at.y) > 0.5 or absf(_shift - _probed_lean) > 4.0
	var changed := false
	if moved or _probe_timer <= 0.0 or delta == 0.0:
		changed = _probe()
	_has_feet = _strength > 0.0 and half_width < LYING_HALF_WIDTH and ShadowPaint.feet_of(_rig if is_instance_valid(_rig) else null, self, _feet)
	if _has_feet:
		for i in _feet.size():
			if absf(_feet[i].x - _drawn_feet[i].x) > REDRAW_EPSILON or absf(_feet[i].y - _drawn_feet[i].y) > 0.5:
				changed = true
	if changed:
		queue_redraw()


## 往目標的長度與深淺移過去；閃光比場景燈亮的那幾格直接照閃光的方向。
func _follow_lights(delta: float) -> void:
	var target := _lean_target
	var snap := delta == 0.0
	var flash := _brightest_flash()
	if flash != null:
		var burst := ShadowPaint.lean(flash.global_position, flash.texture_scale * LightKit.TEXTURE_SIZE * 0.5, flash.energy, global_position)
		if burst.y > target.y:
			target = burst
			snap = true
	var length := target.x if snap else move_toward(_shift, target.x if target.y > 0.0 else _shift, LEAN_SPEED * delta)
	var depth := target.y if snap else move_toward(_shift_alpha, target.y, LEAN_FADE_SPEED * delta)
	if depth <= 0.0:
		length = 0.0
	if absf(length - _shift) > REDRAW_EPSILON or absf(depth - _shift_alpha) > 0.01 or (length == 0.0) != (_shift == 0.0):
		_shift = length
		_shift_alpha = depth
		queue_redraw()


## 重新找腳下的地面。數值有變才回傳 true。
func _probe() -> bool:
	_probe_timer = PROBE_REFRESH
	_probed_at = global_position
	_probed_lean = _shift
	# 踩著的時候，最高的那個落點就是腳下的支撐面；高度相近的相鄰取樣組成支撐範圍。
	# 離地時以身體正下方為準：跳過平台旁邊時，擦到平台邊的那支射線不會把整片影子搶過去。
	_lie_on_slope()
	var surface := INF
	for i in _rays.size():
		_hits[i] = _hit(_rays[i])
		surface = minf(surface, _hits[i])
	var middle := _hits[SAMPLES / 2]
	if surface > STANDING and middle != INF:
		surface = middle
		for i in _rays.size():
			_hits[i] = _under_platform(_rays[i].position.x, _hits[i], surface)
	_spans.clear()
	if surface == INF:
		var was_cast := _strength > 0.0
		_strength = 0.0
		return was_cast
	var step := half_width * 2.0 / float(SAMPLES - 1)
	var left := INF
	var right := -INF
	for i in _rays.size():
		var y := _hits[i]
		if y - surface > STEP_DROP:
			continue
		var x := _rays[i].position.x
		var from := x - step * 0.5
		var to := x + step * 0.5
		# 旁邊那支打到別的高度（或沒打到）：這一面到哪裡為止要找準，影子才不會超出邊緣塗到牆上。
		if i > 0 and absf(_hits[i - 1] - y) > 0.5:
			from = _edge_between(x, x - step, y)
		if i < _rays.size() - 1 and absf(_hits[i + 1] - y) > 0.5:
			to = _edge_between(x, x + step, y)
		_add_span(from, to, y)
		if absf(y - surface) <= SURFACE_TOLERANCE:
			left = minf(left, from)
			right = maxf(right, to)
	var height := clampf(surface / MAX_DROP, 0.0, 1.0)
	# 越高越散；懸空的那一側（邊上的射線沒打到地）不往外散。
	var spread := (right - left) * 0.5 * (lerpf(1.0, HEIGHT_SPREAD, height) - 1.0)
	if left < -half_width:
		left -= spread
	if right > half_width:
		right += spread
	var reach_left := _probe_side(_stride_rays[0], surface, -half_width, -_edge(), -_edge() - STRIDE)
	var reach_right := _probe_side(_stride_rays[1], surface, half_width, _edge(), _edge() + STRIDE)
	if (_shift > 0.0 and reach_right) or (_shift < 0.0 and reach_left):
		_probe_lean(surface)
	var strength := air_strength(height)
	var changed := absf(left - _left) > REDRAW_EPSILON or absf(right - _right) > REDRAW_EPSILON or absf(surface - _surface) > REDRAW_EPSILON \
			or absf(strength - _strength) > 0.01 or _spans.size() > 1 or _shift != 0.0
	_left = left
	_right = right
	_surface = surface
	_strength = strength
	return changed


## 腳下是斜坡（BG-164）：整片影子連同取樣一起轉到跟坡面平行，後面的算法不用知道有斜坡。
func _lie_on_slope() -> void:
	var angle := _slant(_rays[SAMPLES / 2])
	if angle == 0.0:   # 斜面剛好碰到裡面那格實心的角時，中間那支會說是平的：兩旁都斜才算斜
		var left := _slant(_rays[SAMPLES / 2 - 1])
		if left != 0.0 and is_equal_approx(left, _slant(_rays[SAMPLES / 2 + 1])):
			angle = left
	if angle != 0.0 or _slope != 0.0:
		global_rotation = angle
	_slope = angle


## 這支射線打到的面有多斜（弧度）；平的、太陡的或沒打到是 0。
func _slant(ray: RayCast2D) -> float:
	ray.force_raycast_update()
	return _tilt(ray)


func _tilt(ray: RayCast2D) -> float:
	var angle := ray.get_collision_normal().angle() + PI * 0.5 if ray.is_colliding() else 0.0
	return angle if absf(angle) > 0.02 and absf(angle) < STEEPEST else 0.0


## 背光那一側的地面：一支一支往外探，遇到缺口、牆或太高的落差就停，影子不會拖到半空中。
func _probe_lean(surface: float) -> void:
	var side := signf(_shift)
	var from := _edge() + STRIDE
	var step := (absf(_shift) - STRIDE) / float(LEAN_SAMPLES)
	if step <= 0.0 or surface > LIFT_FADE:
		return
	for i in LEAN_SAMPLES:
		var near := side * (from + step * i)
		if not _probe_side(_lean_rays[i], surface, near, near, side * (from + step * (i + 1))):
			return


## 這支射線打到的高度（本地 y）；沒打到是 INF。旁邊那一面和腳下的斜度不同（樓梯口、坡頂）也算沒打到：
## 影子是一段一段平的，畫過去會變成懸在樓梯上的黑方塊。
func _hit(ray: RayCast2D) -> float:
	ray.force_raycast_update()
	if not ray.is_colliding():
		return INF
	var y := to_local(ray.get_collision_point()).y
	return y if absf(y) <= 0.5 or absf(_tilt(ray) - _slope) < 0.02 else INF


## 離地時旁邊上方有平台（落點 y 比 surface 高）：地面在平台底下還有延續的話，影子照樣鋪過去，不在平台邊切出一條直線。
func _under_platform(x: float, y: float, surface: float) -> float:
	if surface <= STANDING or y >= surface - SURFACE_TOLERANCE:
		return y
	_edge_ray.position = Vector2(x, surface - PROBE_LIFT)
	return surface if absf(_hit(_edge_ray) - surface) <= 0.5 else y


## 高度 y 的這一面從 on（確定還在面上）往 off（已經不在）走，走到哪裡為止。
func _edge_between(on: float, off: float, y: float) -> float:
	for i in EDGE_STEPS:
		var middle := (on + off) * 0.5
		_edge_ray.position = Vector2(middle, -PROBE_LIFT)
		if absf(_hit(_edge_ray) - y) <= 0.5:
			on = middle
		else:
			off = middle
	return on


## 從 near 到 far 這一段（往左或往右）有沒有接得上的地面；有就記進 _spans。known 是確定還在旁邊那一面上的位置：
## 那一面在半路就結束時，旁邊那段剛好畫到它的邊。
func _probe_side(ray: RayCast2D, surface: float, known: float, near: float, far: float) -> bool:
	var beside := 0 if far < near else _spans.size() - 1
	if _spans.is_empty() or (far < near and _spans[0].x > near + 0.1) or (far > near and _spans[beside].y < near - 0.1):
		return false
	ray.position = Vector2(far, -PROBE_LIFT)
	var y := _under_platform(far, _hit(ray), surface)
	var from := near
	if absf(y - _spans[beside].z) > 0.5:
		from = _edge_between(known, far, _spans[beside].z)
		if far < near:
			_spans[beside].x = from
		else:
			_spans[beside].y = from
	if absf(y - _spans[beside].z) > STEP_DROP or y < surface - SURFACE_TOLERANCE:
		return false
	_add_span(minf(from, far), maxf(from, far), y)
	return true


## 離地 height（0＝踩著、1＝MAX_DROP）時影子還剩多少（0～1）：跳起來也看得到自己會落在哪裡。
static func air_strength(height: float) -> float:
	return lerpf(1.0, AIR_ALPHA, minf(height / 0.4, 1.0)) * (1.0 - smoothstep(FADE_FROM, 1.0, height))


## 體型比一般人寬多少（1～MAX_BULK）。
func _bulk() -> float:
	return clampf(half_width / NORMAL_HALF_WIDTH, 1.0, MAX_BULK)


## 加一段支撐面；高度和旁邊那段一樣就併起來。
func _add_span(from: float, to: float, y: float) -> void:
	var count := _spans.size()
	if count > 0 and from < _spans[0].x:
		if absf(_spans[0].z - y) < 0.5:
			_spans[0].x = from
		else:
			_spans.insert(0, Vector3(from, to, y))
	elif count > 0 and absf(_spans[count - 1].z - y) < 0.5 and from <= _spans[count - 1].y + 0.1:
		_spans[count - 1].y = to
	else:
		_spans.append(Vector3(from, to, y))


## 照著自己最亮的那盞場景燈或槍燈把影子拖向哪裡；中間隔著牆或樓板的燈不算。
func _scene_lean() -> Vector2:
	var frame := Engine.get_physics_frames()
	if frame - _lights_frame > int(LIGHT_LIST_REFRESH * Engine.physics_ticks_per_second) or _lights_frame < 0:
		_lights_frame = frame
		_lights.clear()
		for node: Node in get_tree().get_nodes_in_group(LightKit.SCENE_LIGHTS):
			var light := node as PointLight2D
			if light != null:
				_lights.append(light)
	var best := Vector2.ZERO
	var chosen: PointLight2D = null
	for light in _lights:
		if not is_instance_valid(light) or not light.enabled or not light.visible or get_parent().is_ancestor_of(light):
			continue
		var pull := ShadowPaint.lean(light.global_position, light.texture_scale * LightKit.TEXTURE_SIZE * 0.5, light.energy, global_position)
		if pull.y > best.y:
			best = pull
			chosen = light
	if chosen == null or not is_inside_tree():
		return Vector2.ZERO
	_light_query.from = global_position + Vector2(0.0, -half_width * 2.0)
	_light_query.to = chosen.global_position
	var hit := get_world_2d().direct_space_state.intersect_ray(_light_query)
	# 燈嵌在天花板或牆裡時，打到的就是燈旁邊那塊實心。
	if not hit.is_empty() and (hit["position"] as Vector2).distance_to(chosen.global_position) > 24.0:
		return Vector2.ZERO
	return best


func _brightest_flash() -> PointLight2D:
	var frame := Engine.get_physics_frames()
	if frame != _flash_frame:
		_flash_frame = frame
		_flash = LightKit.brightest_flash(get_tree())
	return _flash if is_instance_valid(_flash) else null


func _find_rig() -> void:
	if is_instance_valid(_rig) or _rig_tries >= RIG_TRIES:
		return
	_rig_tries += 1
	for node: Node in get_parent().find_children("*", "Node2D", true, false):
		if node is CharacterRig:
			_rig = node
			_rig_tries = 0
			return


func _draw() -> void:
	if _strength <= 0.0 or _right - _left < 1.0:
		return
	for i in _feet.size():
		_drawn_feet[i] = _feet[i]
	var grounded := clampf(1.0 - _surface / LIFT_FADE, 0.0, 1.0)
	# 影子的大小只看身體與高度；地面不夠寬的地方由 _spans 截掉，不會把整片影子壓扁在平台的一角。
	var half := _edge() * lerpf(1.0, HEIGHT_SPREAD, clampf(_surface / MAX_DROP, 0.0, 1.0))
	if _shift != 0.0 and grounded > 0.0:
		ShadowPaint.streak(self, 0.0, signf(_shift) * half + _shift, _spans, LEAN_ALPHA * _shift_alpha * grounded)
	var bulk := _bulk() if _has_feet else 1.0
	var body_alpha := lerpf(STANDING_ALPHA, BULK_ALPHA, (bulk - 1.0) / (MAX_BULK - 1.0))
	ShadowPaint.patch(self, -half, half, _spans, lerpf(BASE_ALPHA, body_alpha, grounded if _has_feet else 0.0) * _strength)
	if _has_feet:
		var foot_half := FOOT_HALF * bulk
		for foot in _feet:
			ShadowPaint.sole(self, foot.x - foot_half, foot.x + foot_half, _spans,
					BASE_ALPHA * grounded * ShadowPaint.foot_weight(foot.y))
	elif grounded > 0.0:
		ShadowPaint.patch(self, -half * CORE_WIDTH, half * CORE_WIDTH, _spans, BASE_ALPHA * grounded)
