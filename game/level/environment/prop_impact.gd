class_name PropImpact
extends Area2D
## 擺設打起來會怎樣（BG-146，規則見 design/27-one-loop/DESIGN.md 第 6 節）：全遊戲共用這一套，物件的資料只寫是哪幾種（PropData.impacts），
## 每一種的次數、聲音、範圍、碎塊寫在 data/environment/prop_impacts.json。
##   light 打得壞，那一塊真的變暗，沒察覺的敵人看不遠；bell 會響，附近沒察覺的敵人走過去看；power 冒火花，電會傳到附近的水裡；
##   puddle 會導電的積水；water 水管打破漏水，地上積成一灘；steam 噴一陣蒸汽，擋視線也擋子彈，站進去會燙；hang 射斷掉下來砸人；
##   glass、wood、box、paper、metal、stone 掉碎塊、破一個洞，碎的留在地上。軟的東西由 SwayKick 負責（sway、nudge）。
## 只給子彈飛過、近戰揮過、爆炸震到時查詢，不擋子彈、不擋人；沒被打到時不跑每影格更新。
## 敵人的子彈只會打出碎塊，不會替玩家打壞燈或引爆機關。壞掉的（light、hang、破洞）跟著 WorldState 存下來。

const TABLE_PATH := "res://data/environment/prop_impacts.json"
const GROUP := &"prop_impact"
## 只掉碎塊的幾種：敵人的子彈也打得到。
const CHIPS: Array[StringName] = [&"glass", &"wood", &"box", &"paper", &"metal", &"stone"]
## 同時有別種反應的擺設（有燈的攤車），子彈離燈這麼近才算打中燈。
const LIGHT_REACH := 13.0
## 掉在地上的碎片最多幾塊。
const LITTER_MAX := 8
const FALL_GRAVITY := 1300.0
const FALL_REACH := 480.0
## 比寬高這麼多倍的東西落地後會倒下來，不會直直立著。
const TOPPLE_RATIO := 1.3
const TOPPLE_SECONDS := 0.28
const CONDUCT_DELAY := 0.35
const CHIP_GAP_MS := 70

static var _table: Dictionary = {}
static var _loaded := false
static var _probe: PhysicsShapeQueryParameters2D

var data: PropData
var _prop: PropNode
var _kinds: Array[StringName] = []
var _hits := 0
var _broken: Dictionary[StringName, bool] = {}
var _ready_at: Dictionary[StringName, int] = {}
## 碎塊聲與碎塊：一發子彈穿過一排擺設時不會全部一起響。
static var _chip_ready_at := 0
var _litter: Array[Dictionary] = []
var _pile: Sprite2D
var _hole := Vector2(0.5, 0.5)


## 一種反應的設定；沒有這一種回傳空的並記錄。
static func spec(kind: StringName) -> Dictionary:
	if not _loaded:
		_loaded = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE_PATH))
		_table = parsed if parsed is Dictionary else {}
		if _table.is_empty():
			push_error("[PropImpact] 讀不到 %s，擺設打了不會有反應" % TABLE_PATH)
	var kinds: Dictionary = _table.get("kinds", {})
	return kinds.get(String(kind), {})


## 資料哪裡不對；沒問題回傳空字串。
static func problem(prop: PropData) -> String:
	for kind in prop.impacts:
		if spec(StringName(kind)).is_empty():
			return "%s 沒有「%s」這種反應" % [TABLE_PATH, kind]
	return ""


static func attach(prop: PropNode) -> PropImpact:
	var issue := problem(prop.data)
	if not issue.is_empty():
		push_error("[PropImpact] 擺設 %s：%s，打了不會有反應" % [prop.data.id, issue])
		return null
	var node := PropImpact.new()
	node.name = "PropImpact"
	node.data = prop.data
	node._prop = prop
	for kind in prop.data.impacts:
		node._kinds.append(StringName(kind))
	var shape := RectangleShape2D.new()
	shape.size = prop.data.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = prop.data.size * 0.5
	node.add_child(collision)
	prop.add_child(node)
	return node


func _init() -> void:
	collision_layer = Layers.SWAYING
	collision_mask = 0
	monitoring = false
	input_pickable = false


func _ready() -> void:
	add_to_group(GROUP)   # 爆炸對整個群組呼叫 blast
	add_to_group(WorldState.GROUP)
	if _kinds.has(&"puddle"):
		var water := LiveWater.new()
		water.position = Vector2(data.size.x * 0.5, data.size.y * 0.6)
		add_child(water)
		water.setup(data.size.x * 0.86, int(spec(&"puddle").get("damage", 2)), &"live_cable")


func _exit_tree() -> void:
	Lamp.clear_dark(self)


# --- 被打到 ---------------------------------------------------------------

## 近戰揮過的範圍（世界座標的矩形，中心與大小）：裡面的擺設都被打到。
static func swept(space: PhysicsDirectSpaceState2D, center: Vector2, size: Vector2, along: Vector2) -> void:
	if _probe == null:
		_probe = PhysicsShapeQueryParameters2D.new()
		_probe.shape = RectangleShape2D.new()
		_probe.collision_mask = Layers.SWAYING
		_probe.collide_with_areas = true
		_probe.collide_with_bodies = false
	(_probe.shape as RectangleShape2D).size = size
	_probe.transform = Transform2D(0.0, center)
	# 同一件擺設可能同時有「會晃」與「打得壞」兩個範圍，只算一次。
	var touched: Array[Node] = []
	for hit in space.intersect_shape(_probe, 12):
		var area := hit["collider"] as Node
		if area != null and not touched.has(area.get_parent()):
			touched.append(area.get_parent())
			SwayKick.touch(area, center, along, true, true)


## 爆炸：範圍內的擺設都算被打到。
func blast(world_position: Vector2, radius: float) -> void:
	var center := _prop.to_global(data.size * 0.5)
	if world_position.distance_to(center) <= radius + data.size.length() * 0.35:
		struck(center, center - world_position, true, true)


## 打在 at（世界座標），來的方向 along。wide：近戰與爆炸，整件都算打到；子彈要離燈夠近才算打中燈。
func struck(at: Vector2, along: Vector2, by_player := true, wide := false) -> void:
	along = along.normalized() if along.length_squared() > 0.0001 else Vector2.RIGHT
	if not CHIPS.any(func(kind: StringName) -> bool: return _kinds.has(kind)) and not by_player:
		return
	_hits += 1
	for kind in _kinds:
		if not by_player and not CHIPS.has(kind):
			continue
		match kind:
			&"light":
				if wide or _kinds.size() == 1 or _passes(at, along, light_point(), LIGHT_REACH):
					_put_out(true)
			&"bell": _ring()
			&"power": _short(light_point() if data.light_radius > 0.0 else at)
			&"water": _leak(at)
			&"steam": _vent(at)
			&"hang": _drop(along)
			&"puddle": pass
			_: _chip(kind, at, along)


## 發光的位置（世界座標）；沒有光源的擺設用正中間。
func light_point() -> Vector2:
	var offset := data.light_offset if data.light_radius > 0.0 else data.size * 0.5
	if _prop.flip:
		offset.x = data.size.x - offset.x
	return _prop.to_global(offset)


func is_broken(kind: StringName) -> bool:
	return _broken.get(kind, false)


static func _passes(from: Vector2, along: Vector2, point: Vector2, reach: float) -> bool:
	return absf((point - from).cross(along)) <= reach


## 這一種現在能不能再發生一次（資料的 cooldown 秒）；可以就開始計時。
func _take(kind: StringName) -> bool:
	var now := Time.get_ticks_msec()
	if now < int(_ready_at.get(kind, 0)):
		return false
	_ready_at[kind] = now + int(float(spec(kind).get("cooldown", 0.0)) * 1000.0)
	return true


func _sound(kind: StringName, field := "sound") -> void:
	var s := spec(kind)
	if s.has(field):
		Sfx.play(StringName(str(s[field])), float(s.get("volume", -6.0)))


# --- 會亮的、會響的 -------------------------------------------------------

func _put_out(with_effects: bool) -> void:
	if is_broken(&"light"):
		return
	_broken[&"light"] = true
	_prop.put_out()
	var at := light_point()
	Lamp.add_dark(self, at, maxf(data.light_radius, 60.0))
	if not with_effects:
		return
	var s := spec(&"light")
	Fx.sparks(at, data.light_color.lightened(0.3), 6, 120.0, 0.35)
	_throw(&"glass", at, Vector2.DOWN, 5)
	_sound(&"light")
	EventBus.world_noise.emit(at, float(s.get("noise", 0.4)))
	_call_enemies(at, s)


func _ring() -> void:
	if not _take(&"bell"):
		return
	_sound(&"bell")
	_shake()
	EventBus.world_noise.emit(global_position, float(spec(&"bell").get("noise", 1.0)))
	_call_enemies(_prop.to_global(data.size * 0.5), spec(&"bell"))


## 附近還沒發現主角的敵人走過來看。
func _call_enemies(at: Vector2, s: Dictionary) -> void:
	var reach := float(s.get("lure_radius", 0.0))
	if reach <= 0.0:
		return
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy != null and absf(enemy.global_position.x - at.x) <= reach and absf(enemy.global_position.y - at.y) <= float(s.get("lure_height", 120.0)):
			enemy.lure_to(at, float(s.get("lure_seconds", 3.0)))


func _shake() -> void:
	if Settings.get_reduce_ui_motion():
		return
	var home := _prop.position
	var tween := create_tween()
	for step: float in [1.6, -1.2, 0.8, -0.4, 0.0]:
		tween.tween_property(_prop, ^"position:x", home.x + step, 0.05)


# --- 通電的、漏水的、噴蒸汽的 --------------------------------------------

func _short(at: Vector2) -> void:
	if not _take(&"power"):
		return
	var s := spec(&"power")
	Fx.sparks(at, LiveWater.LIVE_COLOR, 9, 160.0, 0.45)
	Fx.lightning(at, LiveWater.LIVE_COLOR, 3, 22.0, 0.2)
	_sound(&"power")
	EventBus.world_noise.emit(at, float(s.get("noise", 0.5)))
	if data.light_radius > 0.0:
		_put_out(false)
	for node in WaterSurfaces.all():
		var water := node as LiveWater
		if water == null or water.state != LiveWater.State.CALM or water.global_position.y < at.y - 24.0:
			continue
		var span := water.water_span()
		var near := Vector2(clampf(at.x, span.x, span.y), water.surface_y())
		if near.distance_to(at) > float(s.get("reach", 150.0)):
			continue
		Fx.arc(at, near, LiveWater.LIVE_COLOR, 0.25, 1.6, 0.18)
		water.warn()
		var tween := water.create_tween()
		tween.tween_interval(CONDUCT_DELAY)
		tween.tween_callback(water.go_live.bind(float(s.get("seconds", 2.4))))


func _leak(at: Vector2) -> void:
	for other: Node2D in get_tree().get_nodes_in_group(PipeLeak.GROUP):
		if other.global_position.distance_to(at) < PipeLeak.APART:
			return
	if not _take(&"water"):
		return
	var s := spec(&"water")
	var floor_y := Fx.floor_y_below(at, FALL_REACH)
	if not is_finite(floor_y):
		return
	_sound(&"water")
	EventBus.world_noise.emit(at, float(s.get("noise", 0.4)))
	var leak := PipeLeak.new()
	leak.position = Vector2(at.x, at.y)
	leak.setup(floor_y - at.y, float(s.get("width", 84.0)), float(s.get("seconds", 14.0)), int(s.get("damage", 2)))
	Fx.add_world_node(leak)


func _vent(at: Vector2) -> void:
	if not _take(&"steam"):
		return
	var s := spec(&"steam")
	if data.steam:
		at = _prop.steam_world_position()
	_sound(&"steam")
	EventBus.world_noise.emit(at, float(s.get("noise", 0.7)))
	var burst := SteamBurst.new()
	burst.position = at
	burst.setup(Vector2(float(s.get("width", 34.0)), float(s.get("height", 74.0))), float(s.get("seconds", 3.2)), int(s.get("damage", 1)))
	Fx.add_world_node(burst)


# --- 吊著的 ---------------------------------------------------------------

func _drop(along: Vector2) -> void:
	if is_broken(&"hang"):
		return
	_broken[&"hang"] = true
	_sound(&"hang")
	Fx.sparks(_prop.to_global(Vector2(data.size.x * 0.5, 2.0)), Palette.WARNING, 5, 110.0, 0.3)
	var drop := _drop_height()
	if drop <= 0.0:
		return
	_prop.hang_loose()
	var from := _prop.position
	var seconds := sqrt(2.0 * drop / FALL_GRAVITY)
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(func(t: float) -> void: _prop.position.y = from.y + 0.5 * FALL_GRAVITY * t * t, 0.0, seconds, seconds)
	tween.tween_callback(_landed)
	if _topples():
		var side := 1.0 if along.x >= 0.0 else -1.0
		tween.tween_method(_lean.bind(_prop.position + Vector2(0.0, drop), side), 0.0, 1.0, TOPPLE_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(func() -> void: Sfx.play(&"chain_unwrap" if data.id.contains("chain") else &"mat_metal", -6.0))


func _drop_height() -> float:
	var foot := _prop.to_global(Vector2(data.size.x * 0.5, data.size.y))
	var floor_y := Fx.floor_y_below(foot, FALL_REACH)
	return floor_y - foot.y if is_finite(floor_y) else 0.0


func _topples() -> bool:
	return data.size.y > data.size.x * TOPPLE_RATIO


## 以底邊中點為軸倒下，倒平時剛好躺在地面上。
func _lean(amount: float, stood: Vector2, side: float) -> void:
	var foot := Vector2(data.size.x * 0.5, data.size.y)
	var angle := amount * PI * 0.5 * side
	_prop.rotation = angle
	_prop.position = stood + foot - Vector2(0.0, data.size.x * 0.5 * amount) - foot.rotated(angle)


func _landed() -> void:
	var s := spec(&"hang")
	var at := _prop.to_global(Vector2(data.size.x * 0.5, data.size.y))
	var hit := Explosion.new()
	hit.radius = maxf(data.size.x * 0.5 + 8.0, float(s.get("radius", 26.0)))
	hit.damage = int(s.get("damage", 3))
	hit.team = Combat.Team.PLAYER
	hit.source_id = &"suspended_crate"
	hit.environmental = true
	hit.position = at + Vector2(0.0, -18.0)
	Fx.add_world_node(hit)
	Fx.dust(at, 5, maxf(data.size.x, 24.0))
	_sound(&"hang", "land_sound")
	EventBus.world_noise.emit(at, float(s.get("noise", 0.9)))
	_call_enemies(at, s)


# --- 玻璃、木板、紙箱、紙、鐵皮 --------------------------------------------

func _chip(kind: StringName, at: Vector2, along: Vector2) -> void:
	var s := spec(kind)
	if Time.get_ticks_msec() >= _chip_ready_at:
		_chip_ready_at = Time.get_ticks_msec() + CHIP_GAP_MS
		_sound(kind)
		_throw(kind, at + along * 6.0, along, int(s.get("chips", 3)))
	var grow := float(s.get("hole", 0.0))
	if grow <= 0.0:
		return
	if not is_broken(kind):
		# 第一個洞的位置：子彈穿進去的地方，往裡面收，不貼著邊。
		var local := _prop.to_local(at + along * data.size.x * 0.3) / data.size
		_hole = local.clamp(Vector2(0.22, 0.2), Vector2(0.78, 0.8))
	_broken[kind] = true
	_open_hole(minf(grow * (1.0 + 0.45 * mini(_hits - 1, 4)), minf(data.size.x, data.size.y) * 0.3))
	if _hits == int(s.get("hits", 3)):
		_sound(kind, "break_sound")
		EventBus.world_noise.emit(at, float(s.get("noise", 0.5)))
		_throw(kind, at, along, 4)
		_show_pile(kind)
	_drop_litter(kind, at, along)


func _open_hole(radius: float) -> void:
	var uv := Vector2(1.0 - _hole.x, _hole.y) if _prop.flip else _hole
	_prop.open_hole(Vector3(uv.x, uv.y, radius))


func _throw(kind: StringName, at: Vector2, along: Vector2, count: int) -> void:
	if Settings.get_reduce_ui_motion():
		return
	var pool := DebrisPool.near(_prop)
	var floor_y := Fx.floor_y_below(at, FALL_REACH)
	if pool == null or not is_finite(floor_y):
		return
	var colors := _colors(kind)
	for i in count:
		pool.spawn(at, Vector2(along.x * randf_range(20.0, 90.0) + randf_range(-30.0, 30.0), randf_range(-110.0, -30.0)), floor_y, randf_range(1.8, 4.2), colors[i % colors.size()])


func _colors(kind: StringName) -> Array[Color]:
	var out: Array[Color] = []
	for text: Variant in spec(kind).get("colors", []):
		out.append(Color.from_string(str(text), Color.GRAY))
	return out if not out.is_empty() else [Color(0.5, 0.52, 0.56)]


## 留在地上的碎片：畫在擺設腳邊，不會淡掉。
func _drop_litter(kind: StringName, at: Vector2, along: Vector2) -> void:
	if _litter.size() >= LITTER_MAX:
		return
	var floor_y := Fx.floor_y_below(at, FALL_REACH)
	if not is_finite(floor_y):
		return
	var colors := _colors(kind)
	for i in 2:
		_litter.append({"at": Vector2(at.x + along.x * randf_range(4.0, 26.0) + randf_range(-8.0, 8.0), floor_y - 0.8), "size": randf_range(2.0, 4.5), "color": colors[i % colors.size()]})
	queue_redraw()


## 打到破的那一下，腳邊留下一堆（碎木板、碎玻璃、壓扁的紙箱）；沒有寫 pile 的只留小碎片。
func _show_pile(kind: StringName) -> void:
	var id := str(spec(kind).get("pile", ""))
	if id.is_empty() or _pile != null:
		return
	var floor_y := Fx.floor_y_below(_prop.to_global(data.size * Vector2(0.5, 0.5)), FALL_REACH)
	var pile := PropLibrary.find_in(StringName(id), PackedStringArray(["res://data/environment/scene_props/common"]))
	if pile == null or not is_finite(floor_y):
		return
	_pile = Sprite2D.new()
	_pile.texture = RigLibrary.optional_texture(pile.texture)
	if _pile.texture == null:
		return
	_pile.centered = false
	var width := minf(pile.size.x, data.size.x * 0.8)
	_pile.scale = Vector2.ONE * width / _pile.texture.get_width()
	_pile.position = to_local(Vector2(_prop.to_global(data.size * 0.5).x - width * 0.5, floor_y - _pile.texture.get_height() * _pile.scale.y + 0.6))
	_pile.modulate = Color(0.78, 0.8, 0.86)
	add_child(_pile)


func _draw() -> void:
	for piece in _litter:
		var p := to_local(piece["at"])
		var s: float = piece["size"]
		var c: Color = piece["color"]
		draw_colored_polygon(PackedVector2Array([p + Vector2(-s, 0.8), p + Vector2(-s * 0.3, -s * 0.45), p + Vector2(s * 0.7, -s * 0.25), p + Vector2(s, 0.8)]), c)
		draw_line(p + Vector2(-s * 0.3, -s * 0.45), p + Vector2(s * 0.7, -s * 0.25), c.lightened(0.25), 0.7)


# --- 存檔（WorldState）------------------------------------------------------

func state_key() -> String:
	return "impact:%s@%d,%d" % [data.id, roundi(_prop.home.x), roundi(_prop.home.y)]


func capture_state() -> Variant:
	var names := PackedStringArray()
	for kind: StringName in _broken:
		names.append(String(kind))
	return ",".join(names)


func restore_state(saved: Variant) -> void:
	for part in str(saved).split(",", false):
		var kind := StringName(part)
		if not _kinds.has(kind) or is_broken(kind):
			continue
		match kind:
			&"light": _put_out(false)
			&"hang": _lie_down.call_deferred()
			_:
				_broken[kind] = true
				_hits = maxi(_hits, 3)
				_show_pile(kind)
				_open_hole(minf(float(spec(kind).get("hole", 0.0)) * 1.9, minf(data.size.x, data.size.y) * 0.3))


func _lie_down() -> void:
	_broken[&"hang"] = true
	var drop := _drop_height()
	if drop <= 0.0:
		return
	_prop.hang_loose()
	_prop.position.y += drop
	if _topples():
		_lean(1.0, _prop.position, 1.0)

