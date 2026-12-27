class_name SwayKick
extends Area2D
## 會搖的擺設被帶動（BG-64）：玩家或敵人穿過、附近有爆炸時，往受力方向多擺一下再回彈停下。
## 掛在 PropNode 底下（只有資料裡 sway > 0 的擺設才有）。原本的風吹由搖動著色器負責，這裡只多加一段位移
## （著色器的每實體參數 kick），所以同設定的擺設仍共用同一份材質。
## 用有阻尼的彈簧回彈；靜止時不跑每影格更新。擺設沒有碰撞形狀以外的作用：不擋子彈、不影響任何判定。
## 子彈從前面飛過也會帶動它（BG-124，graze），子彈本身不受影響。
## 「減少動態」開啟時不加這段位移。
## 玩家穿過時依擺設的材質響一聲碰觸聲（BG-125，PropBrushSounds）；敵人與爆炸不出聲。

const GROUP := &"sway_kick"
const KICK_PARAM := &"kick"
## 彈簧：回彈的快慢（每秒弧度）與阻尼比（小於 1 會來回擺幾下再停）。
const FREQUENCY := 9.0
const DAMPING := 0.28
## 角色以這個速度（像素／秒）穿過時給滿一次推力；走路大約三分之一、衝刺超過就夾在上限。
const FULL_SPEED := 420.0
## 上下碰到時，垂直速度算多少（跳起來碰到頭上的燈串也會盪，但比穿過去小）。
const VERTICAL_SHARE := 0.5
## 滿推力時擺動端的位移，是擺設本身風吹幅度的幾倍；以及位移的像素上限與下限（風吹很小的擺設也看得出被碰到）。
const PUSH_SCALE := 4.5
const MIN_PUSH := 3.0
const MAX_OFFSET := 12.0
## 爆炸的影響範圍是爆炸半徑的幾倍，以及滿強度時是幾倍的滿推力。
const BLAST_REACH := 3.0
const BLAST_SCALE := 1.6
## 一發子彈飛過給幾倍的滿推力。
const SHOT_PUSH := 0.45
## 吊著的整件晃，同一發要盪得更開才看得出來。
const SHOT_PUSH_HUNG := 0.9
## 子彈一格裡最多看幾個範圍。
const SHOT_THROUGH := 6
## 位移與速度都小於這個值就算停下。
const REST_OFFSET := 0.05
const REST_SPEED := 1.0
## 整件吊著晃（swing）：重力加速度（世界像素／秒²，58 像素＝1.7 公尺）、阻尼比、最多擺幾弧度、滿推力擺幾弧度。
const SWING_GRAVITY := 334.0
const SWING_DAMPING := 0.075
const SWING_MAX := 0.55
const SWING_PUSH := 0.5

static var _shot_ray: PhysicsRayQueryParameters2D

var _frequency := FREQUENCY
var _damping := DAMPING
var _limit := MAX_OFFSET
## 整件繞著掛點轉的擺設（swing_from）；空的＝只有圖在搖。
var _hung: Node2D
var _pivot := Vector2.ZERO
var _length := 1.0

var _targets: Array[CanvasItem] = []
var _push := MIN_PUSH
var _offset := 0.0
var _velocity := 0.0
## 碰觸聲的聲音事件（空＝不出聲）與下一次可以再響的時間（毫秒）。
var _brush_event: StringName = &""
var _brush_ready_at := 0


## 掛到會搖的擺設上。targets 是套了搖動材質的圖（本體與自發光層），area 是擺設的範圍（本地座標），
## amplitude 是擺設資料的風吹幅度；prop_id 決定碰觸聲的材質（空＝不出聲）。資料不合理時不建立並回傳 null，擺設照常只有風吹。
static func attach(prop: Node2D, targets: Array[CanvasItem], area: Rect2, amplitude: float, prop_id: StringName = &"") -> SwayKick:
	if prop == null or targets.is_empty() or not is_finite(amplitude) or amplitude <= 0.0 \
			or not area.size.is_finite() or area.size.x <= 0.0 or area.size.y <= 0.0:
		push_warning("[SwayKick] %s 的搖動資料無效，只保留原本的風吹" % (prop.name if prop != null else &"（沒有擺設）"))
		return null
	var kick := SwayKick.new()
	kick.name = "SwayKick"
	kick._targets = targets
	kick._push = clampf(amplitude * PUSH_SCALE, MIN_PUSH, MAX_OFFSET)
	if not prop_id.is_empty():
		kick._brush_event = PropBrushSounds.event_for(prop_id)
	var shape := RectangleShape2D.new()
	shape.size = area.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = area.get_center()
	kick.add_child(collision)
	prop.add_child(kick)
	return kick


## 改成整件繞著掛點晃：長度決定快慢（越長越慢），燈和影子跟著走。
func swing_from(prop: Node2D, pivot: Vector2, length: float) -> void:
	_hung = prop
	_pivot = pivot
	_length = maxf(length, 6.0)
	_frequency = sqrt(SWING_GRAVITY / _length)
	_damping = SWING_DAMPING
	_limit = _length * SWING_MAX
	_push = _length * SWING_PUSH


func _init() -> void:
	collision_layer = Layers.SWAYING
	collision_mask = Layers.PLAYER | Layers.ENEMY
	monitorable = false
	input_pickable = false


func _ready() -> void:
	add_to_group(GROUP)
	set_process(false)  # 靜止時不處理；被推到才開始（進場時引擎會自動開啟，所以在這裡關）
	body_entered.connect(_on_body_entered)


## 目前多擺出去的位移（像素；測試與量測用）。
func offset() -> float:
	return _offset


func is_resting() -> bool:
	return not is_processing()


func _on_body_entered(body: Node2D) -> void:
	var mover := body as CharacterBody2D
	if mover == null:
		return
	var speed := mover.velocity.x
	if absf(speed) < absf(mover.velocity.y) * VERTICAL_SHARE:
		# 直直往上跳起來或落下來碰到：往離開碰撞處的那一邊盪（BG-113）。
		speed = absf(mover.velocity.y) * VERTICAL_SHARE * (1.0 if global_position.x + _center().x >= mover.global_position.x else -1.0)
	if mover.collision_layer & Layers.PLAYER:
		brush(speed / FULL_SPEED)
	push(speed / FULL_SPEED)


## 玩家穿過的碰觸聲：太輕不響，同一件擺設冷卻時間內不連響。回傳有沒有出聲（測試用）。
func brush(strength: float) -> bool:
	if _brush_event.is_empty():
		return false
	var volume := PropBrushSounds.volume_for(strength)
	var now := Time.get_ticks_msec()
	if is_nan(volume) or now < _brush_ready_at:
		return false
	_brush_ready_at = now + PropBrushSounds.cooldown_ms()
	Sfx.play_event(_brush_event, {"volume_db": volume})
	return true


## 這件擺設的碰觸聲事件（空＝不出聲；測試用）。
func brush_event() -> StringName:
	return _brush_event


## 給一次推力：strength 是滿推力的倍數，正值往右。連續觸發會疊加，但位移永遠夾在上限內。
## at_x：從哪裡推的（貼圖 0～1）；一排衣服只有那一件動得多，-1＝整件一起。
func push(strength: float, at_x := -1.0) -> void:
	if not is_finite(strength) or is_zero_approx(strength) or Settings.get_reduce_ui_motion():
		return
	# 推力換成初速：無阻尼時位移的峰值會剛好是 strength × _push。
	_velocity = clampf(_velocity + strength * _push * _frequency, -_limit * _frequency, _limit * _frequency)
	if _hung == null:
		for target in _targets:
			target.set_instance_shader_parameter(&"kick_x", at_x)
	set_process(true)


## 子彈這一格從 from 飛到 to：碰到會晃的擺設就推它一下。射線從擺設裡面出發時不算，所以一發子彈穿過一件只推一次。
## muzzle：剛離開槍口的那一格，人就站在那件東西前面也算打到，但只有樣子的反應（和敵人的子彈一樣）。
## 打中的點還在 to 前面的，這一格不算，回傳給子彈飛到那裡再算：[touch 的五個參數, …]。
static func graze(space: PhysicsDirectSpaceState2D, from: Vector2, to: Vector2, by_player := true, muzzle := false, point_blank := false) -> Array[Array]:
	var later: Array[Array] = []
	if from.is_equal_approx(to):
		return later
	if _shot_ray == null:
		_shot_ray = PhysicsRayQueryParameters2D.new()
		_shot_ray.collision_mask = Layers.SWAYING
		_shot_ray.collide_with_areas = true
		_shot_ray.collide_with_bodies = false
	_shot_ray.hit_from_inside = muzzle
	_shot_ray.from = from
	_shot_ray.to = to
	# 擺設會前後疊（燈籠掛在攤車前面），一條線上的都算；同一件有兩個範圍，只算一次。
	var passed: Array[RID] = []
	var touched: Array[Node] = []
	for i in SHOT_THROUGH:
		_shot_ray.exclude = passed
		var hit := space.intersect_ray(_shot_ray)
		if hit.is_empty():
			break
		passed.append(hit["rid"])
		var area := hit["collider"] as Node2D
		if area == null or touched.has(area.get_parent()):
			continue
		touched.append(area.get_parent())
		var inside := muzzle and from.is_equal_approx(hit["position"])
		var at := PropImpact.landing(area, hit["position"], to - from, by_player)
		if not at.is_finite():
			continue
		if (at - to).dot(to - from) > 0.0:
			later.append([area, at, to - from, by_player and not inside, false])
		else:
			touch(area, at, to - from, by_player and not inside, false, point_blank)
	return later


## 一件擺設被打到（子彈、近戰）：會晃的晃一下，有反應的照資料反應（PropImpact）。兩個元件範圍相同，碰到哪一個都算同一件。
static func touch(area: Node, at: Vector2, along: Vector2, by_player: bool, wide: bool, point_blank := false) -> void:
	if area == null or area.get_parent() == null:
		return
	var prop := area.get_parent()
	var kick := area as SwayKick if area is SwayKick else prop.get_node_or_null(^"SwayKick") as SwayKick
	if kick != null:
		var strength := (SHOT_PUSH if kick._hung == null else SHOT_PUSH_HUNG) * (1.0 if along.x >= 0.0 else -1.0)
		kick.brush(strength)
		kick.push(strength, clampf(area.to_local(at).x / maxf((kick.get_child(0) as CollisionShape2D).position.x * 2.0, 1.0), 0.0, 1.0) if kick._hung == null else -1.0)
	var impact := area as PropImpact if area is PropImpact else prop.get_node_or_null(^"PropImpact") as PropImpact
	if impact != null:
		impact.struck(at, along, by_player, wide, wide, point_blank)  # 會碰到整件的只有近戰；爆炸走 PropImpact.blast
	if prop.has_method(&"grazed"):
		prop.call(&"grazed", at, along, wide)


## 自己畫、自己動的機關（門簾、走道、收音機）用：子彈飛過、近戰揮過 area 時呼叫它的 grazed(at, along, blade)。不擋子彈。
static func listen(owner_node: Node2D, area: Rect2) -> void:
	var shape := RectangleShape2D.new()
	shape.size = area.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = area.get_center()
	var listener := Area2D.new()
	listener.name = "HitArea"
	listener.collision_layer = Layers.SWAYING
	listener.collision_mask = 0
	listener.monitoring = false
	listener.input_pickable = false
	listener.visible = false   # 沒有東西要畫，不佔繪製數量；碰撞照常
	listener.add_child(collision)
	owner_node.add_child(listener)


## 爆炸（Fx.explosion 對整個群組呼叫）：範圍內的擺設往遠離爆炸的方向擺，越近越大。
func blast(world_position: Vector2, radius: float) -> void:
	var reach := radius * BLAST_REACH
	if reach <= 0.0:
		return
	var away := global_position + _center() - world_position
	var distance := away.length()
	if distance >= reach:
		return
	var direction := signf(away.x) if absf(away.x) > 1.0 else 1.0
	push(direction * BLAST_SCALE * (1.0 - distance / reach))


func _center() -> Vector2:
	var collision := get_child(0) as CollisionShape2D if get_child_count() > 0 else null
	return collision.position if collision != null else Vector2.ZERO


func _process(delta: float) -> void:
	# 有阻尼的彈簧（半隱式積分，影格時間再長也不會發散）。
	var step := minf(delta, 1.0 / 30.0)
	_velocity += (-_frequency * _frequency * _offset - 2.0 * _damping * _frequency * _velocity) * step
	_offset = clampf(_offset + _velocity * step, -_limit, _limit)
	if absf(_offset) < REST_OFFSET and absf(_velocity) < REST_SPEED:
		_offset = 0.0
		_velocity = 0.0
		set_process(false)
	_apply()


func _apply() -> void:
	if _hung != null:
		_hung.rotation = -_offset / _length
		if _hung is PropNode:   # 別的（掛鎖）原點就在掛點上，只要轉
			_hung.position = (_hung as PropNode).home + _pivot - _pivot.rotated(_hung.rotation)
		return
	for target in _targets:
		if is_instance_valid(target):
			target.set_instance_shader_parameter(KICK_PARAM, _offset)
