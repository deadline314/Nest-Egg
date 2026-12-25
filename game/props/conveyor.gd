class_name Conveyor
extends Node2D
## 輸送帶（NE-401）：站在帶面上的人（玩家與敵人都一樣）每一個物理影格被往帶子的方向推一段（用 move_and_collide，
## 撞到牆就停，不會穿牆）；跳起來就不受影響。右端的馬達被玩家的子彈、近戰或爆炸打中時，帶子反轉。
## 帶面、滾筒跟著方向轉，馬達會抖；反轉時先煞停再反跑。原點在輸送帶左端的地面上；方向跟著檢查點保存。

signal reversed(conveyor: Conveyor)

const GROUP := &"conveyors"
const BELT_HEIGHT := 4.0
## 帶面上方多高以內的腳底算「站在帶子上」。
const STAND_BAND := 6.0
const ART := "res://art/props/conveyor/%s.png"
## 圖片一個像素等於幾個世界像素。
const SCALE := 0.11
## 圖片裡輪軸與燈的位置（圖片像素）。
const TAIL_DRUM := Vector2(61.0, 38.0)
const HEAD_DRUM := Vector2(94.0, 37.0)
const SPAN_ROLLERS: Array[Vector2] = [Vector2(88.0, 33.0), Vector2(265.0, 33.0)]
const MOTOR_LAMP := Vector2(242.0, 88.0)
## 鐵樑那張圖的上緣高度：膠帶的近側邊緣剛好落在這條線上。
const BEAM_TOP := -1.4
const HEAD_OVERHANG := 4.0
const BELT_INSET := 5.0
const PIT_COLOR := Color("0b0c0f")
const MOTOR_SIZE := Vector2(30.0, 18.0)
const MOTOR_SHAKE := 0.2
## 反轉時從全速到反向全速要幾秒。
const TURN_TIME := 0.35
const LAMP_FORWARD := Color(0.35, 0.95, 1.0)
const LAMP_BACK := Color(1.0, 0.55, 0.2)
## 玩家離帶子兩端多遠以內顯示提示（像素）。
const PROMPT_MARGIN := 48.0
## 夾在帶子上的東西從底下繞回來要走多遠（像素）：不到兩秒就再出現。
const UNDER := 90.0

var data: ConveyorData
var cell := Vector2i.ZERO
## 目前的速度（像素／秒）；反轉時變號。
var speed := 0.0
var length := 256.0
var health: HealthComponent
var hurtbox: Hurtbox
var _look: StruckLook

## 夾在帶子上的東西離左端多遠；超過長度的那一段是從帶子底下繞回去。
var _cargo_at := 0.0
var _cargo: CollectiblePickup
## 帶子現在真正跑多快：反轉後往 speed 靠過去。
var _pace := 0.0
var _scroll := 0.0
var _shake := 0.0
var _belt: Sprite2D
var _motor: Node2D
var _shell: Sprite2D
var _lamp: Node2D
var _wheels: Array[Sprite2D] = []
var _cooldown := 0.0
var _flipped := false
var _sensor: Area2D
var _prompt: WorldPrompt
var _on_screen := true
var _half_tile := 0.0
var _player_ref := PlayerRef.new()


func configure(p_data: ConveyorData, p_cell: Vector2i, tile_size: int) -> void:
	data = p_data
	cell = p_cell
	length = float(data.length_tiles * tile_size)
	speed = data.speed
	_pace = speed
	_half_tile = tile_size * 0.5


func _ready() -> void:
	if data == null:
		push_error("[Conveyor] 未指定 ConveyorData，已移除。")
		queue_free()
		return
	add_to_group(GROUP)
	add_to_group(WorldState.GROUP)
	position.x -= _half_tile  # 關卡把生成物放在格子中央；帶子從格子左緣開始
	if data.cargo != &"":
		_cargo_at = length * 0.2  # 進門時已經走了一段，要跑才追得上
		_find_cargo.call_deferred()  # 等這一區的東西都放好
	_build_picture()
	# 只用來找出帶面上方的人；不擋任何東西。
	_sensor = Area2D.new()
	_sensor.collision_layer = 0
	_sensor.collision_mask = Layers.PLAYER | Layers.ENEMY
	_sensor.monitorable = false
	var band := RectangleShape2D.new()
	band.size = Vector2(length, STAND_BAND * 2.0)
	var band_node := CollisionShape2D.new()
	band_node.shape = band
	band_node.position = Vector2(length * 0.5, -STAND_BAND)
	_sensor.add_child(band_node)
	add_child(_sensor)
	health = HealthComponent.new()
	add_child(health)
	health.setup(1000, 0.0)
	health.damaged.connect(_on_motor_hit)
	hurtbox = Hurtbox.new()
	add_child(hurtbox)
	hurtbox.setup(Combat.Team.ENEMY, health, MOTOR_SIZE, motor_center() - global_position)
	hurtbox.hit_material = &"metal"
	_look = StruckLook.attach(self, Rect2(length + 1.0, -MOTOR_SIZE.y, MOTOR_SIZE.x, MOTOR_SIZE.y), &"metal", null, [_shell], false)
	var hint := data.hint_for(Story.language)
	if not hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = hint
		_prompt.once = data.hint
		_prompt.reach_check = _prompt_in_reach
		_prompt.position = Vector2(length, 0.0)
		_prompt.offset = Vector2(0.0, -MOTOR_SIZE.y - 18.0)
		add_child(_prompt)
	var notifier := VisibleOnScreenNotifier2D.new()
	notifier.rect = Rect2(Vector2(0.0, -MOTOR_SIZE.y - 4.0), Vector2(length + MOTOR_SIZE.x, MOTOR_SIZE.y + 8.0))
	notifier.screen_entered.connect(func() -> void: _on_screen = true)
	notifier.screen_exited.connect(func() -> void: _on_screen = false)
	add_child(notifier)
	Ambience.prop_loops.add(self, &"conveyor", Vector2(length * 0.5, 0.0))


## 提示在玩家走近或站上帶子時出現（帶子很長，只看離馬達多遠會在最需要的時候看不到）。
func _prompt_in_reach() -> bool:
	var player := _player_ref.get_player(get_tree())
	if player == null:
		return false
	var at := player.global_position - global_position
	return at.x > -PROMPT_MARGIN and at.x < length + PROMPT_MARGIN and absf(at.y) < PROMPT_MARGIN


## 馬達（右端）的世界座標中心。
func motor_center() -> Vector2:
	return global_position + Vector2(length + MOTOR_SIZE.x * 0.5, -MOTOR_SIZE.y * 0.5)


## 帶面在世界座標的範圍。
func belt_rect() -> Rect2:
	return Rect2(global_position + Vector2(0.0, -BELT_HEIGHT), Vector2(length, BELT_HEIGHT))


func is_reversed() -> bool:
	return _flipped


func _on_motor_hit(info: DamageInfo) -> void:
	_look.react(info.origin, motor_center() - info.origin)   # 剛反轉過、還不能再轉的時候也看得出打到了
	health.heal(1000)  # 馬達不會壞，只看有沒有被打到
	reverse()


## 反轉帶子。冷卻中不做事；回傳有沒有反轉。
func reverse() -> bool:
	if _cooldown > 0.0:
		return false
	_cooldown = data.reverse_cooldown
	_flipped = not _flipped
	speed = -data.speed if _flipped else data.speed
	Fx.sparks(motor_center(), Palette.WARNING, 6, 120.0, 0.3)
	Sfx.play(&"conveyor_reverse", -4.0)
	reversed.emit(self)
	_lamp.queue_redraw()
	return true


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_pace = move_toward(_pace, speed, absf(data.speed) * 2.0 / TURN_TIME * delta)
	var push := Vector2(_pace * delta, 0.0)
	_carry_cargo(delta)
	for body in _sensor.get_overlapping_bodies():
		var mover := body as CharacterBody2D
		if mover == null or not mover.is_on_floor():
			continue
		var feet := mover.global_position
		if feet.x < global_position.x or feet.x > global_position.x + length or feet.y < global_position.y - STAND_BAND:
			continue
		mover.move_and_collide(push)


## 帶子帶著夾在上面的東西走；在底下的那一段看不到、也撿不到。撿走之後帶子空著轉。
func _carry_cargo(delta: float) -> void:
	if not is_instance_valid(_cargo) or _cargo.is_queued_for_deletion():
		return
	_cargo_at = fposmod(_cargo_at + _pace * delta, length + UNDER)
	_cargo.global_position = global_position + Vector2(minf(_cargo_at, length), -BELT_HEIGHT)
	_cargo.visible = _cargo_at <= length
	_cargo.monitoring = _cargo.visible


func _find_cargo() -> void:
	for node in get_parent().get_children():
		if node is CollectiblePickup and (node as CollectiblePickup).item.id == data.cargo:
			_cargo = node


func _process(delta: float) -> void:
	if not _on_screen or Settings.get_reduce_ui_motion():
		return
	_scroll = fposmod(_scroll + _pace * delta, _belt.texture.get_width() * SCALE)
	_belt.region_rect.position.x = -_scroll / SCALE
	for wheel in _wheels:
		wheel.rotation += _pace * delta / (wheel.texture.get_width() * SCALE * 0.5)
	_shake += delta * 90.0
	_motor.position.y = sin(_shake) * MOTOR_SHAKE * absf(_pace / data.speed)


## 圖由 art_src/props/conveyor/cut.py 切好：鐵樑嵌在地面裡，膠帶略高於地面，滾筒跟著帶子轉。
func _build_picture() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var tail_art := _art("tail")
	var span_art := _art("span")
	var head_art := _art("head")
	var motor_art := _art("motor")
	var belt_art := _art("belt")
	var ends := (tail_art.get_width() + head_art.get_width()) * SCALE
	var spans := maxi(1, roundi((length + HEAD_OVERHANG - ends) / (span_art.get_width() * SCALE)))
	var stretch := (length + HEAD_OVERHANG - ends) / (spans * span_art.get_width() * SCALE)
	var pit := ColorRect.new()  # 帶子底下是空的坑
	pit.color = PIT_COLOR
	pit.position = Vector2(2.0, BEAM_TOP)
	pit.size = Vector2(length, (tail_art.get_height() - 6.0) * SCALE)
	pit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pit)
	var middle := _picture(span_art, Vector2(tail_art.get_width() * SCALE, BEAM_TOP))
	middle.region_enabled = true
	middle.region_rect = Rect2(0.0, 0.0, span_art.get_width() * spans, span_art.get_height())
	middle.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	middle.scale.x *= stretch
	_picture(tail_art, Vector2(0.0, BEAM_TOP))
	var head := _picture(head_art, Vector2(length + HEAD_OVERHANG - head_art.get_width() * SCALE, BEAM_TOP))
	for i in spans:
		for at in SPAN_ROLLERS:
			_wheel(_art("roller"), middle.position + Vector2((i * span_art.get_width() + at.x) * stretch, at.y) * SCALE)
	_wheel(_art("drum"), Vector2(TAIL_DRUM.x * SCALE, BEAM_TOP + TAIL_DRUM.y * SCALE))
	_wheel(_art("drum"), head.position + HEAD_DRUM * SCALE)
	_belt = _picture(belt_art, Vector2(BELT_INSET, BEAM_TOP - (belt_art.get_height() - 5.0) * SCALE))
	_belt.region_enabled = true
	_belt.region_rect = Rect2(0.0, 0.0, (length - BELT_INSET * 2.0) / SCALE, belt_art.get_height())
	_belt.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_motor = Node2D.new()
	add_child(_motor)
	_shell = _picture(motor_art, Vector2(length + 1.0, -MOTOR_SIZE.y), _motor)
	_shell.scale = MOTOR_SIZE / motor_art.get_size()
	_lamp = Node2D.new()
	_lamp.position = _shell.position + MOTOR_LAMP * _shell.scale
	_lamp.draw.connect(_draw_lamp)
	_motor.add_child(_lamp)


## 方向燈：青色＝原方向、橘色＝反轉中；中間亮、外圈淡，不是一塊平的圓。
func _draw_lamp() -> void:
	var colour := LAMP_BACK if _flipped else LAMP_FORWARD
	_lamp.draw_circle(Vector2.ZERO, 3.0, Color(colour, 0.16))
	_lamp.draw_circle(Vector2.ZERO, 1.5, Color(colour, 0.75))
	_lamp.draw_circle(Vector2(-0.2, -0.2), 0.7, LightKit.glow(colour, 1.4))


static func _art(piece: String) -> Texture2D:
	return LitTextures.load_texture(ART % piece, Vector2i(32, 32))


func _picture(texture: Texture2D, at: Vector2, parent: Node = self) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.position = at
	sprite.scale = Vector2(SCALE, SCALE)
	parent.add_child(sprite)
	return sprite


func _wheel(texture: Texture2D, center: Vector2) -> void:
	var sprite := _picture(texture, center)
	sprite.centered = true
	sprite.rotation = center.x  # 每個滾筒的刻痕朝不同方向
	_wheels.append(sprite)


# 檢查點狀態（WorldState）：方向。
func state_key() -> String:
	return "conveyor@%d,%d" % [cell.x, cell.y]


func capture_state() -> Variant:
	return _flipped


func restore_state(saved: Variant) -> void:
	if saved is bool and saved != _flipped:
		_flipped = saved
		speed = -data.speed if _flipped else data.speed
		_pace = speed
		if _lamp != null:
			_lamp.queue_redraw()
