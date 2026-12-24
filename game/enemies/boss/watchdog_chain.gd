class_name WatchdogChain
extends Node2D
## 看門狗的鍊子與放低的吊車橫梁（NE-606）：牠從梁上撲過去、再從梁底下鑽回來，鍊子就在梁上繞一圈，走得到的範圍跟著變小；
## 反方向走一趟就鬆開一圈。這裡只算繞了多少、還剩多長，並畫鍊子與橫梁受力；牠要往哪裡走由 Watchdog 決定。
## 繞的方向不拘：從哪一邊開始都算，折回來就是鬆。

## 每多繞或鬆開半圈通知一次；half_turns 是現在繞了幾個半圈。
signal tightened(half_turns: int)
signal slipped(half_turns: int)

## 繞到第幾個半圈就被吊在梁邊動不了。
const CAUGHT := 6
## 要走過這麼多才算進下一個半圈（半圈為 1）：站在梁底下轉身不會來回跳。
const STEP := 0.7
## 算角度時身體的高度（離地）；比梁心低一點，從底下走過去才量得到方向。
const BODY_LIFT := 52.0
const BAND_GAP := 7.0
## 橫梁：每多半圈往下沉多少，受力與鬆開時的彈跳。
const DIP := 0.45
const SPRING := 190.0
const DAMP := 7.0
## 被牠撞開之後整根盪出去：盪多開、多快、多久停，停下來才又站得上去。
const KNOCK := 1.5
const SWING_PULL := 13.0
const SWING_DAMP := 1.25
const SWING_REST := 0.05
const LOOP_FALL := 620.0
const LOOP_TIME := 0.7

var half_turns := 0
## 這一格鍊子拉直了。
var taut := false

var _beam: Node2D
var _beam_home := Vector2.ZERO
var _deck: StaticBody2D
var _swinging := false
var _pivot := Vector2.ZERO
## 橫梁的本體（世界座標）。
var _bar := Rect2()
var _ring := Vector2.ZERO
var _floor_y := 0.0
var _length := 0.0
var _reach := 0.0
var _per_turn := 0.0
var _turned := 0.0
var _angle := 0.0
var _neck := Vector2.ZERO
var _dip := 0.0
var _dip_speed := 0.0
var _tilt := 0.0
var _tilt_speed := 0.0
var _slack := 0.0
var _loops: Array[Dictionary] = []
## 吊住的時候，從橫梁邊緣拉到頸圈的那一段畫在牠前面。
var _front := Node2D.new()


func _init() -> void:
	name = "Chain"
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1
	_front.top_level = true
	_front.z_index = WorldLayers.CHARACTERS_TOP
	_front.draw.connect(_draw_front)
	add_child(_front)


## 找出橫梁。這裡沒有（試招用的空場地）就回傳 false，牠照原本的鍊子打。
func setup(boss: PatternBoss, home: Vector2, hooks: Dictionary) -> bool:
	var id := StringName(str(hooks.get("beam_prop", "")))
	for node: Node in get_tree().get_nodes_in_group(PropNode.GROUP):
		var prop := node as PropNode
		if prop != null and prop.data != null and prop.data.id == id:
			for child in prop.get_children():
				if _beam == null and child is Sprite2D:
					_beam = child  # 只動圖，站得上去的那一面不動：跟著彈會把上面的人漏下去
				elif child is StaticBody2D:
					_deck = child
			var deck := prop.data.platform
			_bar = Rect2(prop.global_position + deck.position, Vector2(deck.size.x, prop.data.size.y - deck.position.y))
			_pivot = Vector2(prop.data.size.x * 0.5, 0.0)
			break
	if _beam == null:
		return false
	global_position = Vector2.ZERO
	_beam_home = _beam.position
	_floor_y = home.y
	_ring = home + Vector2(0.0, -PatternBoss.STAKE_HEIGHT)
	_length = boss.pattern.leash_length
	_reach = _length - absf(home.x - beam_x())
	_per_turn = clampf(float(hooks.get("chain_per_turn", 24.0)), 4.0, _reach / 4.0)
	_angle = _angle_at(home)
	_neck = home
	return true


func beam_x() -> float:
	return _bar.get_center().x


func beam_top() -> float:
	return _bar.position.y


func beam_half() -> float:
	return _bar.size.x * 0.5


## 站在梁的哪一邊（-1 左、1 右）。
func side_of(x: float) -> int:
	return 1 if x >= beam_x() else -1


## 梁心到頸圈最遠多長；還沒碰到梁時從底座算。
func reach(halves := half_turns) -> float:
	return _reach - _per_turn * maxf(0.0, (halves - 1) * 0.5)


## 往 direction 越過橫梁（over＝從上面）之後會變成幾個半圈。
func halves_after(direction: int, over: bool) -> int:
	return absi(roundi((_turned + PI * direction * (1.0 if over else -1.0)) / PI))


## 頸圈在 side 這一邊最遠的 x。
func limit_x(side: int) -> float:
	return beam_x() + side * reach() if half_turns > 0 else _ring.x + side * _length


func is_caught() -> bool:
	return half_turns >= CAUGHT


## 每個物理影格：feet 是腳底、neck 是頸圈。
func track(feet: Vector2, neck: Vector2) -> void:
	_neck = neck
	var angle := _angle_at(feet)
	_turned += angle_difference(_angle, angle)
	_angle = angle
	var halves := absf(_turned) / PI
	if halves >= half_turns + STEP:
		half_turns += 1
		_pull(1.0, feet)
		tightened.emit(half_turns)
	elif halves <= half_turns - STEP:
		half_turns -= 1
		_let_go()
		slipped.emit(half_turns)


## 牠自己甩開一圈（吊著太久沒人打）。
func shake_loose() -> void:
	_turned -= signf(_turned) * TAU
	half_turns = maxi(0, half_turns - 2)
	_let_go()
	slipped.emit(half_turns)


## 被牠用頭撞開：整根往 direction 盪出去，盪完之前站不上去。
func knock(direction: int) -> void:
	_swinging = true
	_tilt_speed = -direction * KNOCK
	if _deck != null:
		_deck.set_deferred(&"collision_layer", 0)
	var at := Vector2(beam_x() - direction * beam_half(), _bar.get_center().y)
	Fx.sparks(at, Palette.WARNING, 12, 190.0, 0.4, Vector2(-direction, -0.6), 1.2, 300.0)
	Fx.dust(_hang() + Vector2(-beam_half(), 6.0), 5, 24.0)
	Fx.dust(_hang() + Vector2(beam_half(), 6.0), 5, 24.0)
	Feel.shake_strength(5.0, 0.3)
	Sfx.play(&"walkway_fall", -2.0)
	Sfx.play(&"chain_wrap", 0.0)


func is_swinging() -> bool:
	return _swinging


## 橫梁掛在天花板上的那一點（世界座標）。
func _hang() -> Vector2:
	return (_beam.get_parent() as Node2D).to_global(_beam_home + _pivot)


## 橫梁不動時的一點，跟著它現在的擺動與下沉移到哪裡。
func _with_beam(point: Vector2) -> Vector2:
	return _hang() + (point - _hang()).rotated(_tilt) + Vector2(0.0, _dip)


## 鍊子扯到底：橫梁往那一邊一沉。
func jerk(feet: Vector2) -> void:
	_pull(0.6, feet)


## 頸圈扯掉：繞在梁上的全部掉下來，之後鍊子直接從底座接到牠胸口的扣環。
func unwind() -> void:
	for i in ceili(half_turns * 0.5):
		_let_go()
	half_turns = 0
	_turned = 0.0
	taut = false


## 第二、三段：兩頭各接在哪裡；dragging＝底座拔起來拖著走。
func tie(ring: Vector2, neck: Vector2, dragging: bool) -> void:
	_ring = ring
	_neck = neck
	if dragging:
		_length = ring.distance_to(neck) + 6.0


## 頸圈整個扯掉之後：鍊子還纏在梁上，另一頭垂下來。
func cut_free() -> void:
	_neck = Vector2(_bar.end.x - 4.0, minf(_floor_y - 6.0, _bar.end.y + 34.0))
	set_physics_process(false)
	if _deck != null:
		_deck.collision_layer = Layers.PLATFORM
	_front.queue_redraw()


func _angle_at(feet: Vector2) -> float:
	return (feet + Vector2(0.0, -BODY_LIFT) - _bar.get_center()).angle()


func _pull(amount: float, feet: Vector2) -> void:
	_dip_speed += 52.0 * amount
	_tilt_speed += 0.3 * amount * side_of(feet.x)
	_slack = 0.0
	Fx.sparks(Vector2(beam_x(), _bar.position.y), Palette.WARNING, 5, 90.0, 0.25, Vector2.UP, 1.2, 300.0)
	Fx.dust(Vector2(beam_x() - beam_half(), _beam.global_position.y + 4.0), 3, 24.0)
	Fx.dust(Vector2(beam_x() + beam_half(), _beam.global_position.y + 4.0), 3, 24.0)
	Sfx.play(&"chain_wrap", 0.0)


## 一圈從梁上滑下來：橫梁彈回去，掉下來的那一圈看得到。
func _let_go() -> void:
	_dip_speed -= 60.0
	_slack = 1.0
	_loops.append({"at": Vector2(beam_x() + 6.0, _bar.get_center().y), "speed": -40.0, "age": 0.0})
	Sfx.play(&"chain_unwrap", 0.0)


func _physics_process(delta: float) -> void:
	if _beam == null:
		return
	_dip_speed += (DIP * half_turns - _dip) * SPRING * delta
	_dip_speed *= exp(-DAMP * delta)
	_dip += _dip_speed * delta
	_tilt_speed += -_tilt * (SWING_PULL if _swinging else SPRING) * delta
	_tilt_speed *= exp(-(SWING_DAMP if _swinging else DAMP) * delta)
	_tilt += _tilt_speed * delta
	if _swinging and absf(_tilt) < SWING_REST and absf(_tilt_speed) < SWING_REST * 4.0:
		_swinging = false
		if _deck != null:
			_deck.collision_layer = Layers.PLATFORM
	_beam.rotation = _tilt
	_beam.position = _beam_home + _pivot - _pivot.rotated(_tilt) + Vector2(0.0, _dip)
	_slack = maxf(0.0, _slack - delta * 1.4)
	for loop in _loops:
		loop["age"] += delta
		loop["speed"] += LOOP_FALL * delta
		var at: Vector2 = loop["at"]
		if at.y >= _floor_y - 5.0 and loop["speed"] > 0.0:
			if loop["speed"] > 90.0:
				Sfx.play(&"chain_unwrap", -4.0)
			loop["speed"] *= -0.25
		loop["at"] = Vector2(at.x + 26.0 * delta, minf(_floor_y - 4.0, at.y + loop["speed"] * delta))
	if not _loops.is_empty() and _loops[0]["age"] > LOOP_TIME + 0.5:
		_loops.remove_at(0)
	queue_redraw()
	_front.queue_redraw()


## 拉直時整條鍊子抖一下：0～1。
func _strain() -> float:
	return 1.0 if taut or is_caught() else 0.0


func _draw() -> void:
	if _beam == null:
		return
	var tint := Color(1.5, 1.05, 0.7) if _strain() > 0.0 else Color.WHITE
	if half_turns == 0:
		_draw_slack(_ring, _neck, _length - _ring.distance_to(_neck), tint)
	else:
		var bands := ceili(half_turns * 0.5)
		var first := Vector2(beam_x() + (bands - 1) * BAND_GAP * 0.5, _bar.end.y + 1.0)
		var last := Vector2(beam_x() - (bands - 1) * BAND_GAP * 0.5, 0.0)
		last.y = _bar.position.y - 1.0 if _neck.y < _bar.get_center().y else _bar.end.y + 1.0
		last = _with_beam(last)
		GearArt.draw_chain(self, _ring, _with_beam(first), 3.0)
		for i in bands:
			var x := first.x - i * BAND_GAP
			GearArt.draw_chain(self, _with_beam(Vector2(x - 1.5, _bar.position.y - 1.5)), _with_beam(Vector2(x + 1.5, _bar.end.y + 1.5)), 0.0)
		if is_caught():
			GearArt.draw_chain(self, last, _edge(), 0.0, tint)
		else:
			_draw_slack(last, _neck, reach() - absf(_neck.x - beam_x()), tint)
	for loop in _loops:
		var fade := clampf((LOOP_TIME + 0.5 - float(loop["age"])) / 0.5, 0.0, 1.0)
		var at: Vector2 = loop["at"]
		var flat := clampf(inverse_lerp(_floor_y - 34.0, _floor_y - 5.0, at.y), 0.0, 1.0)
		var wide := lerpf(4.0, 13.0, flat)
		var tall := lerpf(11.0, 3.0, flat)
		var color := Color(1.0, 1.0, 1.0, fade)
		GearArt.draw_chain(self, at + Vector2(-wide, 0.0), at + Vector2(wide, 0.0), tall, color)
		GearArt.draw_chain(self, at + Vector2(-wide, 0.0), at + Vector2(wide, 0.0), -tall, color)


## 吊住的那一側，橫梁上緣的角。
func _edge() -> Vector2:
	return _with_beam(Vector2(beam_x() + side_of(_neck.x) * (beam_half() - 3.0), _bar.position.y - 1.0))


func _draw_front() -> void:
	if _beam != null and is_caught() and is_physics_processing():
		GearArt.draw_chain(_front, _edge(), _neck + Vector2(0.0, 0.6 * sin(Time.get_ticks_msec() * 0.05)), 0.0, Color(1.5, 1.05, 0.7))


## 沒拉直的那一段往下垂，最多垂到地板。
func _draw_slack(from: Vector2, to: Vector2, spare: float, tint: Color) -> void:
	var room := maxf(0.0, _floor_y - 3.0 - (from.y + to.y) * 0.5)
	GearArt.draw_chain(self, from, to, clampf(maxf(spare, 0.0) * 0.45 + 14.0 * _slack, 0.0, room) if not taut else 0.0, tint)
