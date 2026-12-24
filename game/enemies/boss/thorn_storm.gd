class_name ThornStorm
extends Node2D
## 棘召雷時在屋頂上的東西（NE-560；NE-605 改成搶高低）：拋到線圈塔端子上的夾子、桿頂越來越亮的電暈、落下來的那一道雷，
## 以及跟著變暗的探照燈、往上升的低鳴與掉在地上的鑰匙。雷只打最高的東西：他的桿子、立起來的天線、探照燈，或是跳得太高的人。
## 什麼時候召、打中之後怎麼樣，由 ThornBoss 決定，這裡只通知。整場共用這一個節點，電弧與閃光走 Fx 的物件池。

## 雷打下來了。target：mast（他的桿子）、antenna（index 是第幾支）、lamp、player。
signal struck(target: StringName, index: int, point: Vector2)

## 雷從多高的地方下來。
const SKY := 230.0
const HEAD_HEIGHT := 46.0
const BOLT_COLOR := Color(0.62, 0.86, 1.0)
## 拋出的時間點（佔預兆的比例）：手擺到前面時離手，到 BITE 時咬上端子。
const RELEASE := 0.45
const BITE := 0.8
const HUM := &"amb_generator"
const HUM_DB := -13.0

## 桿尾的銅纜與夾子；和甩纜共用同一條。
var cable: ThornCable
## 雷會找上的天線；資料沒寫就沒有。
var antennas: ThornAntennas
## 鑰匙掉在地上的位置；還在他身上時是 Vector2.INF。
var keys_at := Vector2.INF
## 被撿走了：地上不再畫。
var keys_taken := false
## 沒有人召的雷：桿子斷了之後，雷自己找最高的東西打。
var wild := false
## 停電：探照燈全滅，召雷也不會再亮回來。
var blackout := false:
	set(on):
		blackout = on
		_dead_lamps.clear()
## 停電時一盞一盞熄：已經熄掉的探照燈。
var _dead_lamps: Array[PropNode] = []

var _boss: ThornBoss
var _coil: PropNode
var _lamps: Array[PropNode] = []
var _terminals: PackedVector2Array = [Vector2.ZERO, Vector2.ZERO]
var _lamp_low := 0.4
var _dim := 0.0
var _dimming := false

var _seconds := 2.0
var _time := -1.0
var _done := true
var _throw_t := 0.0
var _anim := 0.0
## 線圈塔下一次跳電還有幾秒：召雷時從一秒兩下愈跳愈密。
var _crackle := 0.0
const CRACKLE := Vector2(0.55, 0.1)
## 減少閃光時不變密，固定隔這麼久慢慢亮一次。
const CALM_CRACKLE := 1.1
var _keys_velocity := Vector2.ZERO
var _keys_falling := false

var _fx: TelegraphFx
var _ray := PhysicsRayQueryParameters2D.new()
## 不受光的那一層：鑰匙的反光。
var _glow: Node2D
var _hum: AudioStreamPlayer


func _init() -> void:
	name = "Storm"
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1


## 找出線圈塔、兩側的端子與探照燈。少了線圈塔或端子就記錄是哪個欄位並回傳 false：這一場照打，只是他不召雷。
func setup(boss: ThornBoss, p_cable: ThornCable, hooks: Dictionary) -> bool:
	_boss = boss
	cable = p_cable
	global_position = Vector2.ZERO
	var file := "data/bosses/%s.json" % boss.data.id
	_glow = Node2D.new()
	LightKit.mark_emissive(_glow)
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	_build_hum()
	var coil_id := StringName(str(hooks.get("coil_prop", "")))
	var lamp_id := StringName(str(hooks.get("lamp_prop", "")))
	for node: Node in get_tree().get_nodes_in_group(PropNode.GROUP):
		var prop := node as PropNode
		if prop == null or prop.data == null:
			continue
		if prop.data.id == coil_id:
			_coil = prop
		elif prop.data.id == lamp_id:
			_lamps.append(prop)
	if _coil == null and _lamps.is_empty():
		push_warning("[ThornStorm] 這裡沒有「%s」也沒有「%s」，不是他的屋頂，他不召雷" % [coil_id, lamp_id])  # 試招用的空場地
		return false
	if _lamps.is_empty():
		push_error("[ThornStorm] %s 的 hooks.lamp_prop「%s」在這一區找不到，召雷時沒有燈會變暗" % [file, lamp_id])
	if _coil == null:
		push_error("[ThornStorm] %s 的 hooks.coil_prop「%s」在這一區找不到，他不召雷" % [file, coil_id])
		return false
	var points: Variant = hooks.get("terminals")
	for i in 2:
		var point: Variant = points[i] if points is Array and (points as Array).size() == 2 else null
		if not (point is Array and (point as Array).size() == 2 and (point[0] is float or point[0] is int) and (point[1] is float or point[1] is int)):
			push_error("[ThornStorm] %s 的 hooks.terminals 要是左右兩個 [x, y]（目前 %s），他不召雷" % [file, points])
			return false
		_terminals[i] = _coil.to_global(Vector2(float(point[0]), float(point[1])))
	return true


func _build_hum() -> void:
	var variants := Sfx.bank().variants(HUM)
	if variants.is_empty():
		push_error("[ThornStorm] 音效庫沒有「%s」，召雷時沒有往上升的低鳴" % HUM)
		return
	var stream: AudioStream = variants[0]
	if &"loop" in stream:
		stream = stream.duplicate()
		stream.set(&"loop", true)
	_hum = AudioStreamPlayer.new()
	_hum.bus = Sfx.BUS
	_hum.stream = stream
	add_child(_hum)


func coil_x() -> float:
	return (_terminals[0].x + _terminals[1].x) * 0.5


func terminal(side: int) -> Vector2:
	return _terminals[0 if side < 0 else 1]


func is_calling() -> bool:
	return not _done


## 離雷打下來還有幾秒（沒有在召雷是 0）。
func strike_in() -> float:
	return maxf(0.0, _seconds - _time) if is_calling() and _time >= 0.0 else 0.0


## 屋頂上現在最高的東西：[種類, 第幾支天線, 頂端]。高的就是會被打的，誰也不例外。
func highest() -> Array:
	var best: Array = [&"lamp", -1, Vector2(coil_x(), _boss.global_position.y)]
	if not _boss.is_part_broken(&"mast"):
		best = [&"mast", -1, _boss.mast_tip()]
	for lamp in _lamps:
		if not is_instance_valid(lamp):
			continue
		var top := lamp.to_global(Vector2(lamp.data.size.x * 0.5, 0.0))
		if top.y < (best[2] as Vector2).y:
			best = [&"lamp", -1, top]
	if antennas != null:
		for i in antennas.count():
			if antennas.tip(i).y < (best[2] as Vector2).y:
				best = [&"antenna", i, antennas.tip(i)]
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player != null and not player.is_dead():
		var head := player.global_position + Vector2(0.0, -HEAD_HEIGHT)
		if head.y < (best[2] as Vector2).y:
			best = [&"player", -1, head]
	return best


# ---------------------------------------------------------------------------
# 一次召雷
# ---------------------------------------------------------------------------

## 預兆開始：夾子在手上，燈開始變暗。side 是要夾的那一側端子。
func begin(side: int) -> void:
	cable.side = side
	cable.take()
	_throw_t = 0.0
	_dimming = true
	_done = false
	_time = -1.0


## 預兆的進度 0～1：手擺到前面時離手，飛過線圈塔前面，咬上另一側的端子。
func throw_progress(t: float) -> void:
	_throw_t = clampf(t, 0.0, 1.0)
	if cable.state == ThornCable.State.HAND and _throw_t >= RELEASE:
		cable.throw(terminal(cable.side), 14.0)
		Sfx.play(&"melee_swing", -8.0, 0.05, 0, 0.8)
	if cable.state == ThornCable.State.FLYING:
		cable.fly(inverse_lerp(RELEASE, BITE, _throw_t))
		if _throw_t >= BITE:
			cable.bite(terminal(cable.side))


## 舉起手：seconds 秒後雷打在那時候最高的東西上。
func call_down(seconds: float) -> void:
	_seconds = maxf(0.3, seconds)
	_time = 0.0


## 沒有人指揮的雷：不亮銅纜、不暗燈，只看得到最高的東西頂端越來越亮。
func fall_by_itself(seconds: float) -> void:
	wild = true
	_done = false
	call_down(seconds)


## 這個位置最上面的地面。
func _surface(x: float, near_y: float) -> Vector2:
	_ray.from = Vector2(x, _boss.global_position.y - SKY)
	_ray.to = _ray.from + Vector2(0.0, SKY * 2.0)
	_ray.collision_mask = Layers.SOLID
	var hit := get_world_2d().direct_space_state.intersect_ray(_ray)
	return hit["position"] if not hit.is_empty() else Vector2(x, near_y)


## 召雷中由頭目每物理影格呼叫。
func advance(delta: float) -> void:
	if _done or _time < 0.0:
		return
	_time += delta
	if _time >= _seconds:
		_strike()


func _strike() -> void:
	var found := highest()
	var point: Vector2 = found[2]
	_done = true
	_dimming = false
	if not wild:
		cable.hurtbox.enabled = false
	bolt(point)
	Feel.shake_strength(4.0, 0.22)
	if found[0] == &"mast" and holds():
		cable.run_pulse()
	struck.emit(found[0], found[1], point)
	wild = false


## 一道雷從天上打到 point。
func bolt(point: Vector2) -> void:
	if Settings.get_reduce_flashes():
		Fx.arc(point + Vector2(8.0, -SKY), point, Color(BOLT_COLOR, 0.6), 0.25, 2.0, 0.02, 0)
	else:
		Fx.arc(point + Vector2(14.0, -SKY), point, BOLT_COLOR, 0.18, 2.4, 0.05, 1)
		Fx.flash_light(point, BOLT_COLOR, 110.0, 0.8, 0.2)
	Fx.sparks(point, Color(0.8, 0.92, 1.0), 6, 170.0, 0.3, Vector2.UP, 2.4)


## 收掉這一次（收招、被打斷、倒下都會走到這裡）：燈亮回來，雷不再下來。
func finish(reel_delay := 0.0) -> void:
	_dimming = false
	wild = false
	_done = true
	_time = -1.0
	cable.reel(reel_delay)


## 夾子還夾著：雷打在桿子上會從銅纜進屋頂。
func holds() -> bool:
	return cable.state == ThornCable.State.BITING


## 鑰匙從腰上掉下來，之後留在地上。
## 躺在地上、撿得到的鑰匙在哪；還沒掉、還在半空或已經撿走是 INF。
func keys_on_ground() -> Vector2:
	return Vector2.INF if keys_taken or _keys_falling else keys_at


func drop_keys(from: Vector2) -> void:
	if keys_at != Vector2.INF:
		return
	keys_at = from
	_keys_velocity = Vector2(-_boss.facing * 34.0, -90.0)
	_keys_falling = true


# ---------------------------------------------------------------------------
# 每影格的樣子
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _boss == null:
		return
	_anim += delta
	_dim = move_toward(_dim, 1.0 if _dimming else 0.0, delta / (1.6 if _dimming else 0.7))
	for lamp in _lamps:
		if is_instance_valid(lamp):
			lamp.supply = 0.0 if lamp in _dead_lamps else _lamp_supply()
	if is_instance_valid(_coil):
		_coil.supply = 0.0 if blackout else 1.0 + 0.7 * _dim
	_crackle_coil(delta)
	_update_hum()
	_move_keys(delta)
	queue_redraw()
	_glow.queue_redraw()


## 還亮著的探照燈裡離 x 最遠的那一盞熄掉；回傳它在哪裡，全熄了就是 INF。
func cut_farthest_lamp(x: float) -> Vector2:
	var farthest: PropNode = null
	for lamp in _lamps:
		if is_instance_valid(lamp) and not lamp in _dead_lamps and (farthest == null or absf(lamp.global_position.x - x) > absf(farthest.global_position.x - x)):
			farthest = lamp
	if farthest == null:
		return Vector2.INF
	_dead_lamps.append(farthest)
	return farthest.to_global(farthest.data.size * Vector2(0.5, 0.1))


func _crackle_coil(delta: float) -> void:
	if not _dimming or blackout or not is_instance_valid(_coil):
		return
	_crackle -= delta
	if _crackle > 0.0:
		return
	var urge := clampf(_time / _seconds, 0.0, 1.0) if _time >= 0.0 else 0.0
	_crackle = CALM_CRACKLE if Settings.get_reduce_flashes() else lerpf(CRACKLE.x, CRACKLE.y, urge) * randf_range(0.7, 1.3)
	var impact := _coil.get_node_or_null(^"PropImpact") as PropImpact
	if impact != null:
		impact.crackle()


func _lamp_supply() -> float:
	return 0.0 if blackout else lerpf(1.0, _lamp_low, _dim)


func _update_hum() -> void:
	if _hum == null:
		return
	var level := _dim if Sfx.enabled else 0.0
	if level <= 0.02:
		if _hum.playing:
			_hum.stop()
		return
	_hum.volume_db = HUM_DB + linear_to_db(level)
	var rise := clampf(_time / _seconds, 0.0, 1.0) if _time >= 0.0 and not _done else 0.0
	_hum.pitch_scale = 0.8 + 0.25 * _dim + 0.75 * rise
	if not _hum.playing:
		_hum.play()


func _move_keys(delta: float) -> void:
	if not _keys_falling:
		return
	_keys_velocity.y += 600.0 * delta
	keys_at += _keys_velocity * delta
	var ground := _surface(keys_at.x, _boss.global_position.y).y
	if ground < keys_at.y - 24.0:
		ground = _boss.global_position.y  # 上面是側道：掉在他腳邊的屋頂上
	if keys_at.y >= ground - 2.0:
		keys_at.y = ground - 2.0
		_keys_falling = false
		Sfx.play(&"rattle", -2.0, 0.0, 1, 1.2)


# ---------------------------------------------------------------------------
# 畫
# ---------------------------------------------------------------------------

func _draw() -> void:
	if _boss == null:
		return
	if _coil != null:
		for i in 2:
			_draw_terminal(_terminals[i], -1.0 if i == 0 else 1.0)
	if keys_at != Vector2.INF and not keys_taken:
		_draw_keys()


## 線圈塔底盤兩側的接線端子：一截瓷礙子接一根銅柱。
func _draw_terminal(at: Vector2, side: float) -> void:
	GearArt.draw(self, &"insulator", at, 0.0 if side > 0.0 else PI, side < 0.0)


## 鑰匙圈與三把長短不同的鑰匙，攤在地上。
func _draw_keys() -> void:
	GearArt.draw(self, &"key_ring", keys_at, 0.0)


func _draw_glow() -> void:
	if keys_at != Vector2.INF and not keys_taken and not _keys_falling:
		var glint := pow(maxf(0.0, sin(_anim * 2.6)), 10.0)
		var size := Vector2(9.0, 9.0) * (0.6 + 0.4 * glint)
		_glow.draw_texture_rect(LightKit.soft_texture(), Rect2(keys_at + Vector2(-1.4, -2.6) - size * 0.5, size), false, Color(1.0, 0.93, 0.75, 0.25 + 0.75 * glint))


## 還沒落下的雷：現在最高的那個尖端上冒出電暈，越接近落下越亮、細的電往天上爬。最高的東西一換，光就跟著換地方。
func _physics_process(_delta: float) -> void:
	if _boss == null or blackout or not _boss.shows_the_highest():
		return
	if _fx == null:
		_fx = TelegraphFx.attach(self)
	var tip: Vector2 = highest()[2]
	var t := clampf(_time / _seconds, 0.0, 1.0) if is_calling() and _time >= 0.0 else 0.0
	_fx.charge(tip, 0.25 + 0.1 * sin(_anim * 7.0) + 0.6 * t, BOLT_COLOR, 6.0 + 8.0 * t)
	if t <= 0.0:
		return
	for side: float in [-1.0, 1.0]:
		_fx.arc(tip, tip + Vector2(side * (4.0 + 7.0 * t), -8.0 - 26.0 * t), 0.35 + 0.6 * t, BOLT_COLOR, 6.0)


func _exit_tree() -> void:
	for lamp in _lamps:
		if is_instance_valid(lamp):
			lamp.supply = 1.0
	if is_instance_valid(_coil):
		_coil.supply = 1.0
