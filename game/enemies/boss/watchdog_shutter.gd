class_name WatchdogShutter
extends Node2D
## 天車吊到一半的鐵捲門（NE-606 第三段），掛在綠貨櫃左邊：看門狗的鍊子剛好搆不到，跳過貨櫃就在底下。
## 只剩兩個鉤子掛著，兩個都射斷就砸下來。砸到看門狗就把牠壓在底下；
## 太早射斷只是躺在地上，拉旁邊的吊鍊就收得回去，再來一次。原點在門正下方的地面。
## 牠把底座拔起來那一震，最下面的鋼條先掉下來，把門下的空油桶砸扁（ST-98）：油桶留在那裡，看得出下面會被壓到。

signal fell
signal hook_cut(index: int)
signal raised

enum State { HANGING, FALLING, DOWN, RISING }

const GROUP := &"watchdog_shutters"
const ART := "res://art/props/watchdog/shutter_%s.png"
const DRUM_ART := "res://art/props/watchdog/drum%s.png"
## 躺平的兩片：撕裂的那一頭佔幾像素（沒壓到東西時不裂開，只取完整的部分）。
const TORN_END := 120.0
const SIZE := Vector2(104, 46)
## 門片下緣離地多高（掛著時）；她第一次走到底下時先滑下來一截。
const HANG := 112.0
const SLIP := 12.0
const SLIP_NEAR := 70.0
## 底座拔起來的那一震，門片再掉這麼多，屋頂的縫漏進外面的光。
const SAG := 14.0
const LEAK_COLOR := Color(0.62, 0.78, 0.95)
## 照在兩個鉤子上的冷光：這扇門只剩兩個鉤子，之後從暗處也認得出來。
const HOOK_LIGHT_AT := 46.0
const HOOK_LIGHT_REACH := 96.0
const HOOK_LIGHT := 1.0
const LEAK := 0.7
const DRUM_AT := 0.0
const DRUM_TALL := 36.0
const DRUM_LIT := Color(1.7, 1.7, 1.75)   # 門縫的冷光照在上面：壓扁以後在霧裡也看得出形狀
## 鋼條：先鬆開右邊、垂下來，再整條掉；砸到桶子以後斜靠在上面。
const BAR_HANGS := 0.24
const BAR_DROOP := 0.3
const BAR_RESTS := 0.24
const BAR_REST_AT := Vector2(0.0, -13.5)
const BAR_FLAT_AT := Vector2(0.0, -4.0)
const CRUSH_TIME := 0.09
## 門片被震過之後慢慢晃：晃多開（像素）、多快、多久停；鬆了以後一直留一點點。
const ROCK := 4.0
const ROCK_SPEED := 4.6
const ROCK_STOPS := 0.42
const ROCK_LEFT := 0.14
## 一條鏈子由上到下：鎖鏈、橘色扣環（射得斷的那一環）、勾住門片的吊鉤。
const HOOK_SCALE := 0.75
const SHACKLE_SCALE := 0.85
const SHACKLE_ROOM := 9.0
const CEILING := 192.0
const HOOK_HEALTH := 1
## 滑下來那一聲多響：不到看門狗會醒的程度，她可以從底下走過去偷哨子。
const SLIP_NOISE := 0.3
## 掛著時地上的影子：看得出它會砸在哪裡（和吊掛貨箱同一種畫法）。
const SHADOW_ALPHA := 0.46
const HOOK_AT := 40.0
const HOOK_BOX := Vector2(18, 20)
## 掉下來要 0.45 秒：和 shutter_fall 砸到地的那一刻對齊。
const FALL_GRAVITY := 930.0
## 掛著時貼在牆上，路過的東西都在它前面；砸下來才蓋住底下的人。
const HANGING_Z := WorldLayers.TERRAIN + 1
const LIE := 6.0
const RISE_TIME := 1.1
## 倒平之後看得到多厚；壓在牠身上時中間裂開多寬（背上的電源從這裡露出來）。
const FLAT := 11.0
const GAP := 26.0

var state := State.HANGING
var _lift := HANG
var _speed := 0.0
var _slipped := false
var _sagged := false
var _leak: LightShaft
var _swing := 0.0
var _rock := 0.0
var _rock_time := 0.0
## 油桶與鋼條貼在地上，門片砸下來的時候不跟著換到前面去。
var _ground: Node2D
var _drum: Texture2D
var _drum_stands: Node2D
var _strip: Node2D
var _drum_crushed: Texture2D
var _loose: Texture2D
var _bar: Texture2D
## 鋼條鬆脫之後幾秒；-1 是還在門上。
var _bar_time := -1.0
var _bar_from := 0.0
var _crushed_for := -1.0
var _hooks: Array[Hurtbox] = []
var _cut := [false, false]
var _shackles: Array[ReleaseShackle] = []
var _hook_art: Texture2D
var _pull: BossHoldPoint
var _whole: Texture2D
var _halves: Array[Texture2D] = []
## 壓在什麼上面（離地多高）、隆起的地方在哪裡（本地 x）。
var _rest := LIE
var _hump := 0.0


func _init() -> void:
	name = "Shutter"
	add_to_group(GROUP)
	z_index = HANGING_Z


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_whole = LitTextures.load_texture(ART % "hanging")
	_loose = LitTextures.load_texture(ART % "loose")
	_bar = LitTextures.load_texture(ART % "bar")
	_drum = LitTextures.load_texture(DRUM_ART % "")
	_drum_crushed = LitTextures.load_texture(DRUM_ART % "_crushed")
	_ground = Node2D.new()
	_ground.z_as_relative = false
	_ground.z_index = HANGING_Z
	_ground.draw.connect(_draw_ground)
	add_child(_ground)
	_drum_stands = Node2D.new()
	_drum_stands.draw.connect(_draw_drum)
	_drum_stands.add_to_group(AreaFilm.PUT_AWAY)
	_ground.add_child(_drum_stands)
	_strip = Node2D.new()
	_strip.draw.connect(_draw_strip)
	_ground.add_child(_strip)
	_halves = [LitTextures.load_texture(ART % "flat_left"), LitTextures.load_texture(ART % "flat_right")]
	_hook_art = LitTextures.load_texture(SuspendedLoad.CHAIN_TEXTURE)
	for i in 2:
		var shackle := ReleaseShackle.new()
		shackle.scale = Vector2.ONE / ReleaseShackle.DENSITY * SHACKLE_SCALE
		add_child(shackle)
		_shackles.append(shackle)
		var health := HealthComponent.new()
		add_child(health)
		health.setup(HOOK_HEALTH, 0.0)
		health.floor_health = HOOK_HEALTH   # 鏈子還沒被震鬆：打得到、會晃，還打不斷
		var hook := Hurtbox.new()
		add_child(hook)
		hook.setup(Combat.Team.ENEMY, health, HOOK_BOX)
		hook.hit_material = &"metal"
		health.damaged.connect(func(_info: DamageInfo) -> void: _shake_door())
		health.died.connect(func(_info: DamageInfo) -> void: _cut_hook(i))
		_hooks.append(hook)
	_pull = BossHoldPoint.new()
	_pull.setup(0.8, "", "none")
	_pull.position = Vector2(-SIZE.x * 0.5 - 10.0, 0.0)
	_pull.completed.connect(_raise)
	add_child(_pull)
	_place()


func half_width() -> float:
	return SIZE.x * 0.5


func is_hanging() -> bool:
	return state == State.HANGING


func hook_point(index: int) -> Vector2:
	return _hooks[index].global_position


func is_cut(index: int) -> bool:
	return _cut[index]


## 她走到底下：門自己滑下來一截卡住。只有第一次。
func slip(quietly := false) -> void:
	if _slipped or state != State.HANGING:
		return
	_slipped = true
	_lift = _hung()
	_place()
	if quietly:
		return
	_shake_door()
	Fx.dust(global_position + Vector2(0.0, -CEILING + 8.0), 8, 50.0)
	Sfx.play(&"shutter_slip", 0.0)
	EventBus.world_noise.emit(global_position + Vector2(0.0, -_lift), SLIP_NOISE)


## 掛著時門片下緣離地多高。
func _hung() -> float:
	return HANG - SLIP - (SAG if _sagged else 0.0)


## 屋頂的縫先漏進外面的光：看得到那扇門只剩兩個鉤子。
func let_light_in(quietly := false) -> void:
	if _leak != null:
		return
	_leak = LightShaft.new()
	_leak.position = Vector2(-SIZE.x * 0.2, -CEILING + 4.0)
	_leak.direction = Vector2(0.42, 1.0).normalized()
	_leak.length = CEILING * 1.1
	_leak.source_half_width = SIZE.x * 0.34
	_leak.half_width = SIZE.x * 0.62
	_leak.halo_radius = 0.0
	_leak.crisp = false
	_leak.color = LEAK_COLOR
	_leak.floor_y = global_position.y
	_leak.intensity = LEAK
	add_child(_leak)
	var light := LightKit.create_point_light(LEAK_COLOR, HOOK_LIGHT_REACH, HOOK_LIGHT, false, false)
	light.position = Vector2(0.0, -CEILING + HOOK_LIGHT_AT)
	add_child(light)
	if quietly:
		return
	_leak.intensity = 0.0
	light.energy = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(_leak, "intensity", LEAK, 0.25)
	tween.tween_property(light, "energy", HOOK_LIGHT, 0.25)


## 遠處那一震傳過來：門猛地滑下一截，最下面的鋼條鬆脫，砸在油桶上。quietly＝已經發生過了。
func sag(quietly := false) -> void:
	if _sagged or state != State.HANGING:
		return
	let_light_in(quietly)
	_slipped = true
	_bar_from = -_lift - 3.0 + SAG
	_sagged = true
	for hook in _hooks:
		hook.health.floor_health = 0
	_lift = _hung()
	_place()
	if quietly:
		_bar_time = INF
		_crushed_for = INF
		_redraw_ground()
		return
	_bar_time = 0.0
	_shake_door()
	Fx.dust(global_position + Vector2(0.0, -CEILING + 8.0), 14, 60.0)
	Feel.shake(3.0, 0.25, Vector2.ZERO, global_position)
	Sfx.play(&"shutter_slip", 0.0)


## 很久沒有人動它：自己晃一下、響一聲。
func stir() -> void:
	if state != State.HANGING:
		return
	_shake_door()
	Fx.dust(global_position + Vector2(0.0, -CEILING + 8.0), 5, 30.0)
	creak()


func creak() -> void:
	Sfx.play(&"walkway_creak", 0.0)


func _shake_door() -> void:
	_swing = 1.0
	_rock = 1.0
	_rock_time = 0.0


func has_crushed_drum() -> bool:
	return _crushed_for >= 0.0


func _drop_bar(delta: float) -> void:
	if _bar_time < 0.0 or _crushed_for > CRUSH_TIME:
		return
	_bar_time += delta
	if _crushed_for >= 0.0:
		_crushed_for += delta
	elif _bar_place().y >= _bar_hits():
		_crushed_for = 0.0
		var top := global_position + Vector2(DRUM_AT, -DRUM_TALL)
		Fx.sparks(top, Palette.WARNING, 8, 150.0, 0.3, Vector2.UP, 1.3, 300.0)
		Fx.dust(global_position + Vector2(DRUM_AT, 0.0), 12, 90.0)
		Feel.shake(5.0, 0.25, Vector2.ZERO, global_position)
		Sfx.play(&"can_crush", 3.0, 0.0, 1, 0.5)
		Sfx.play(&"load_land", -2.0, 0.0, 1)
	_redraw_ground()


## 鋼條碰到桶口時，它的中心多高。
func _bar_hits() -> float:
	return -DRUM_TALL - 2.0 - DRUM_AT * tan(BAR_DROOP)


## 鋼條的中心（本地座標）與角度。
func _bar_place() -> Vector2:
	var hung := Vector2(0.0, _bar_from + sin(_bar_angle()) * SIZE.x * 0.5)
	if _crushed_for >= 0.0:
		return Vector2(0.0, _bar_hits()).lerp(BAR_REST_AT, clampf(_crushed_for / CRUSH_TIME, 0.0, 1.0))
	var falling := maxf(0.0, _bar_time - BAR_HANGS)
	return hung + Vector2(0.0, 0.5 * FALL_GRAVITY * falling * falling)


func _bar_angle() -> float:
	if _crushed_for >= 0.0:
		return lerpf(BAR_DROOP, BAR_RESTS, clampf(_crushed_for / CRUSH_TIME, 0.0, 1.0))
	return BAR_DROOP * ease(clampf(_bar_time / BAR_HANGS, 0.0, 1.0), 2.0)


## 地上的影子、油桶和掉下來的鋼條。
func _redraw_ground() -> void:
	for piece: Node2D in [_ground, _drum_stands, _strip]:
		piece.queue_redraw()


func _draw_ground() -> void:
	if state != State.DOWN:
		var low := clampf(1.0 - _lift / HANG, 0.0, 1.0)
		var wide := SIZE.x * lerpf(1.15, 1.0, low)
		_ground.draw_texture_rect(LightKit.soft_texture(), Rect2(-wide * 0.5, -3.0, wide, 8.0), false, Color(0.0, 0.0, 0.0, SHADOW_ALPHA * (1.0 + low)))


func _draw_drum() -> void:
	var scale_by := DRUM_TALL / _drum.get_height()
	var squeezed := clampf(_crushed_for / CRUSH_TIME, 0.0, 1.0) if _crushed_for >= 0.0 else 0.0
	var picture := _drum_crushed if squeezed >= 1.0 else _drum
	var size := picture.get_size() * scale_by
	if squeezed < 1.0:
		size = size.lerp(_drum_crushed.get_size() * scale_by, squeezed)
	_drum_stands.draw_texture_rect(picture, Rect2(Vector2(DRUM_AT - size.x * 0.5, -size.y), size), false, DRUM_LIT)


func _draw_strip() -> void:
	if _bar_time < 0.0:
		return
	var covered := state == State.DOWN
	_strip.draw_set_transform(BAR_FLAT_AT if covered else _bar_place(), 0.0 if covered else _bar_angle())
	var bar := _bar.get_size() * SIZE.x / _bar.get_width()
	_strip.draw_texture_rect(_bar, Rect2(-bar * 0.5, bar), false)
	_strip.draw_set_transform(Vector2.ZERO)


## 牠一步一步跑近：掛著的門片抖一下，近了才掉灰。
func tremble(strength: float) -> void:
	if state != State.HANGING:
		return
	_swing = maxf(_swing, strength * 0.7)
	if strength > 0.4:
		Fx.dust(global_position + Vector2(randf_range(-HOOK_AT, HOOK_AT), -_lift), 2, 14.0)


func _cut_hook(index: int) -> void:
	_cut[index] = true
	_shackles[index].snap_off()
	Sfx.play(&"chain_snap", -3.0)
	_shake_door()
	_hooks[index].set_deferred(&"monitorable", false)
	if _cut[0] and _cut[1] and state == State.HANGING:
		state = State.FALLING
		z_index = WorldLayers.CHARACTERS_TOP
		_speed = 0.0
		Sfx.play(&"shutter_fall", 0.0)
	hook_cut.emit(index)


## 落在 height 高的東西上（壓住牠時由 Watchdog 給）。
func rest_on(height: float, at_x: float) -> void:
	_rest = height
	_hump = clampf(at_x - global_position.x, -SIZE.x * 0.5, SIZE.x * 0.5)


func _raise() -> void:
	if state != State.DOWN:
		return
	state = State.RISING
	Sfx.play(&"shutter_roll", 0.0)


func _hang_again() -> void:
	state = State.HANGING
	z_index = HANGING_Z
	_rest = LIE
	_hump = 0.0
	_lift = _hung()
	_cut = [false, false]
	for i in 2:
		_shackles[i].show()
	for hook in _hooks:
		hook.health.is_dead = false
		hook.health.heal(HOOK_HEALTH)
		hook.set_deferred(&"monitorable", true)
	_redraw_ground()
	raised.emit()


func _physics_process(delta: float) -> void:
	_swing = maxf(0.0, _swing - delta * 1.8)
	_rock = maxf(ROCK_LEFT if _sagged else 0.0, _rock - delta * ROCK_STOPS)
	_rock_time += delta
	_drop_bar(delta)
	if not _slipped and state == State.HANGING:
		var player := get_tree().get_first_node_in_group(&"player") as Player
		if player != null and absf(player.global_position.x - global_position.x) < SLIP_NEAR:
			slip()
	match state:
		State.FALLING:
			_speed += FALL_GRAVITY * delta
			_lift -= _speed * delta
			if _lift <= _rest or _lift <= LIE:
				_lift = maxf(LIE, _rest)
				state = State.DOWN
				_pull.done = false
				_pull.enabled = true
				Feel.shake_strength(7.0, 0.35)
				Fx.dust(global_position + Vector2(-SIZE.x * 0.4, 0.0), 12, 130.0)
				Fx.dust(global_position + Vector2(SIZE.x * 0.4, 0.0), 12, 130.0)
				EventBus.world_noise.emit(global_position, 2.0)
				_redraw_ground()
				fell.emit()
		State.RISING:
			_lift = move_toward(_lift, _hung(), (HANG - LIE) / RISE_TIME * delta)
			if _lift >= _hung():
				_hang_again()
	_place()
	queue_redraw()


## 被牠從底下頂開：落回地上。
func shove_off() -> void:
	_rest = LIE
	_hump = 0.0
	_lift = LIE
	_swing = 1.0
	_pull.done = false
	_pull.enabled = true


## 有東西壓著的時候先不能收。
func hold(on: bool) -> void:
	_pull.enabled = not on and state == State.DOWN


func _place() -> void:
	for i in 2:
		_hooks[i].position = Vector2(HOOK_AT * (1.0 if i == 1 else -1.0), -_lift - SIZE.y - _hook_tall() - SHACKLE_ROOM * 0.5)


## 少一個鉤子就往那一邊斜。
func _tilt() -> float:
	var lean := 0.0
	if state == State.HANGING and _cut[0] != _cut[1]:
		lean = -0.16 if _cut[0] else 0.16
	return lean + 0.03 * _swing * sin(Time.get_ticks_msec() * 0.03)


func _hook_tall() -> float:
	return (SuspendedLoad.HOOK_PIXELS - SuspendedLoad.HOOK_THROAT_UP) * HOOK_SCALE


## 吊鉤勾在門片的孔上；和倉庫裡吊木箱的是同一種。
func _draw_hook(eye: Vector2) -> void:
	var texels := _hook_art.get_size()
	var size := Vector2(SuspendedLoad.CHAIN_WIDTH, SuspendedLoad.HOOK_PIXELS) * HOOK_SCALE
	draw_texture_rect_region(_hook_art, Rect2(eye + Vector2(-size.x * 0.5, -_hook_tall()), size), Rect2(0.0, texels.y * SuspendedLoad.HOOK_FROM, texels.x, texels.y * (1.0 - SuspendedLoad.HOOK_FROM)))


func _draw() -> void:
	var hanging := state == State.HANGING or state == State.RISING
	var middle := Vector2(ROCK * _rock * sin(_rock_time * ROCK_SPEED) if hanging else 0.0, -_lift - SIZE.y * 0.5)
	var angle := _tilt()
	for i in 2:
		var side := 1.0 if i == 1 else -1.0
		var top := Vector2(HOOK_AT * side, -CEILING)
		var eye := middle + Vector2(HOOK_AT * side, -SIZE.y * 0.5 + 2.0).rotated(angle)
		var ring := eye + Vector2(0.0, -_hook_tall() - SHACKLE_ROOM * 0.5)
		var broken: bool = _cut[i] or not hanging
		GearArt.draw_chain(self, top, top + Vector2(2.0 * sin(Time.get_ticks_msec() * 0.004 + i), 44.0) if broken else ring + Vector2(0.0, -SHACKLE_ROOM * 0.4), 0.0)
		_shackles[i].position = ring
	var flat := clampf(1.0 - _lift / HANG, 0.0, 1.0) if state != State.HANGING else 0.0
	if flat < 0.75:
		var size := Vector2(SIZE.x, lerpf(SIZE.y, FLAT, flat))
		draw_set_transform(middle, angle)
		draw_texture_rect(_whole if _bar_time < 0.0 else _loose, Rect2(-size * 0.5, size), false)
		if hanging:   # 鉤子從門片前面勾進孔裡
			_draw_hook(Vector2(-HOOK_AT, -SIZE.y * 0.5 + 2.0))
			_draw_hook(Vector2(HOOK_AT, -SIZE.y * 0.5 + 2.0))
		draw_set_transform(Vector2.ZERO)
		return
	# 倒平了，看到的是它的厚度：從隆起的地方折成兩片搭下來，中間裂開。
	for side: float in [-1.0, 1.0]:
		var crest := Vector2(_hump + side * GAP * (0.5 if _rest > LIE else 0.0), -_lift - FLAT * 0.5)
		var end := Vector2(_hump + side * SIZE.x * 0.5, -minf(_lift, LIE) - 2.0)
		draw_set_transform((crest + end) * 0.5, (end - crest).angle() if side > 0.0 else (crest - end).angle())
		var piece := Vector2(crest.distance_to(end) + 1.0, FLAT)
		var picture := _halves[1 if side > 0.0 else 0]
		var part := Rect2(Vector2.ZERO, picture.get_size())
		if _rest <= LIE:
			part.size.x -= TORN_END
			part.position.x = TORN_END if side > 0.0 else 0.0
		draw_texture_rect_region(picture, Rect2(-piece * 0.5, piece), part)
	draw_set_transform(Vector2.ZERO)
