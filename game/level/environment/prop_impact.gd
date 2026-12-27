class_name PropImpact
extends Area2D
## 擺設打起來會怎樣（BG-146，規則見 design/27-one-loop/DESIGN.md 第 6 節）：全遊戲共用這一套，物件的資料只寫是哪幾種（PropData.impacts），
## 每一種的次數、聲音、範圍、碎塊寫在 data/environment/prop_impacts.json。
##   light 打得壞，那一塊真的變暗，沒察覺的敵人看不遠；bell 會響，附近沒察覺的敵人走過去看；power 冒火花，電會傳到附近的水裡；
##   puddle 會導電的積水；water 水管打破漏水，地上積成一灘；steam 噴一陣蒸汽，擋視線也擋子彈，站進去會燙；hang 射斷掉下來砸人；
##   glass、wood、box、paper、metal、stone、sand（沙包漏沙）掉碎塊、留下洞或裂紋，碎的留在地上。軟的東西由 SwayKick 負責（sway、nudge）。
##   只改樣子、不影響打鬥的（BG-151）：arc 露在外面的電，平常偶爾跳到旁邊的金屬，跳的那一刻照亮四周；cloth 打到的地方凹一下彈回來；
##   swing 吊著的整件晃，燈跟著晃；screen 打到哪一台就花掉哪一台，再打就黑了；
##   paper 飛起一兩張紙；plant 掉幾片葉子；liquid、oil 濺出來、從洞裡流一小段；vapor 冒一口熱氣（不燙人，燙人的是 steam）；hot 火星跳一下、火光晃一下；
##   loose 小東西跳一下，大架子掉幾件小的；surge 有電的冒一點火花、暗一下再亮。平常自己動由 PropLife 一次挑一件（stir）。
## 只給子彈飛過、近戰揮過、爆炸震到時查詢，不擋子彈、不擋人；沒被打到時不跑每影格更新。
## 敵人的子彈只會打出碎塊，不會替玩家打壞燈或引爆機關。壞掉的（light、hang、破洞）跟著 WorldState 存下來。

const TABLE_PATH := "res://data/environment/prop_impacts.json"
const GROUP := &"prop_impact"
const PropFall := preload("res://game/level/environment/prop_fall.gd")
## 平常會自己動的（資料有 idle），PropLife 從這裡挑。
const LIVELY := &"prop_lively"
## 不影響打鬥、每一張地圖都有的幾種；其他的要地圖開了 scenery_reacts 才有。
const LIVING: Array[StringName] = [&"arc", &"cloth", &"swing", &"screen", &"glass", &"vapor", &"hot", &"loose", &"liquid", &"oil", &"plant", &"surge"]
## 敵人的子彈也打得到的幾種。
const HARMLESS: Array[StringName] = [&"glass", &"wood", &"box", &"paper", &"metal", &"stone", &"brick", &"tile", &"sand", &"arc", &"cloth", &"swing", &"screen",
	&"puddle", &"vapor", &"hot", &"loose", &"liquid", &"oil", &"plant", &"surge"]
## 一件最多留下幾個痕跡。離舊的這麼近就算打在同一個上，它的裂痕或掉漆變大一點，中間的洞不變大，疊在一起才不會連成一片黑。
const MARKS_MAX := 6
const MARK_APART := 2.4
const CRACK_APART := 7.0
const MARK_GROWS := 1.45
## 痕跡的樣子依材質（順序和 prop_blend.gdshaderinc 的 prop_mark 一致）；近戰砍的加 BLADE，是一道刀痕。
const SCARS: Array[StringName] = [&"glass", &"wood", &"metal", &"cloth", &"box", &"stone", &"paper", &"sand", &"brick", &"tile"]
const BLADE := 10
## 近距離霰彈打爛的一大塊（PAINTED 才有）；完好的木箱上本來就有的舊裂痕；薄木板順著木紋裂開；木板的邊掉一小截。
const SNAPPED := 20
const OLD_CRACK := 30
const SPLIT := 40
const BITE := 50
const PAINTED: Array[StringName] = [&"wood", &"box", &"stone", &"brick", &"tile"]
## 打在離邊這麼近的地方，木板的邊才會掉一截（世界像素）。
const BITE_REACH := 4
## 同一發霰彈的好幾顆只打斷一次（毫秒）。
const SNAP_AGAIN := 120
## 每一種擺設哪裡是實心的（tools/assets/prop_survey.py 從圖產生，一格一個世界像素；前一半是輪廓，後一半再扣掉畫成黑色的縫）：
## 子彈、刀只打得到輪廓（NE-662），痕跡只留在後一半。
const SHAPES_PATH := "res://data/environment/prop_shapes.json"
## 打在空的地方時，離實心的地方超過這麼遠就不留痕跡。
const SOLID_REACH := 5.0
## 電弧：顏色、跳回自己身上的比例、兩下之間隔幾秒。
const ARC_COLOR := Color(0.62, 0.8, 1.0)
const ARC_HOME := 0.55
const ARC_AGAIN := 0.09
## 被打到以後暗多久、多久才恢復；刀離帶電的地方多遠以內電會跳上去（像素）。
const ARC_DARK := 0.5
const ARC_BACK := 0.7
const BLADE_REACH := 36.0
const BLADE_AGAIN := 0.035
## 同時有別種反應的擺設（有燈的攤車），子彈離燈這麼近才算打中燈。
const LIGHT_REACH := 13.0
## 掉在地上的碎片最多幾塊。
const LITTER_MAX := 8
## 比這個大的擺設不會整件跳起來，只從上面掉幾件小東西。
const HOP_MAX := Vector2(44.0, 44.0)
## 打破的容器多久滴一下（秒）。
const LEAK_GAP := 0.03
const FALL_GRAVITY := 1300.0
const FALL_REACH := 480.0
## 比寬高這麼多倍的東西落地後會倒下來，不會直直立著。
const TOPPLE_RATIO := 1.3
const TOPPLE_SECONDS := 0.28
const CONDUCT_DELAY := 0.35
const CHIP_GAP_MS := 70
## 電弧會跳過去的東西。
const CONDUCTS: Array[String] = ["metal", "arc", "power"]

static var _table: Dictionary = {}
static var _loaded := false
static var _shapes: Dictionary = {}
static var _grids: Dictionary[StringName, Shape] = {}
static var _probe: PhysicsShapeQueryParameters2D

var data: PropData
## 會被人搬起來、倒下或換成壞掉的圖：只掉會消失的碎片，不留洞也不在腳邊留東西（會跟著飛走）。
var carried := false
var _prop: PropNode
var _kinds: Array[StringName] = []
var _hits := 0
var _broken: Dictionary[StringName, bool] = {}
var _ready_at: Dictionary[StringName, int] = {}
## 碎塊聲與碎塊：一發子彈穿過一排擺設時不會全部一起響。
static var _chip_ready_at := 0
var _litter: Array[Dictionary] = []
var _pile: Sprite2D
## 每個痕跡：xy 貼圖上的位置（0～1），z 大小（世界像素），w 樣子（SCARS 的第幾種，刀痕加 BLADE）。
var _marks: Array[Vector4] = []
var _stir_at := 0
var _snapped_at := -SNAP_AGAIN
## 每一台螢幕被打了幾下。
var _screen_hits := PackedInt32Array()
var _dead_screens := 0
var _effect: Tween
var _hop: Tween
## 打久了會倒、會掉的（PropFall）；還沒被打過就沒有。
var _fall: PropFall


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


## 這件櫃子的抽屜（PropDrawers）；沒有就是空的。
static func drawers_of(id: StringName) -> Dictionary:
	spec(&"tip")  # 確定表讀進來了
	return (_table.get("drawers", {}) as Dictionary).get(String(id), {})


## 資料哪裡不對；沒問題回傳空字串。
static func problem(prop: PropData) -> String:
	for kind in prop.impacts:
		if spec(StringName(kind)).is_empty():
			return "%s 沒有「%s」這種反應" % [TABLE_PATH, kind]
	return ""


## all：地圖開了 scenery_reacts；沒開的只有不影響打鬥的那幾種。
static func attach(prop: PropNode, all := true) -> PropImpact:
	var issue := problem(prop.data)
	if not issue.is_empty():
		push_error("[PropImpact] 擺設 %s：%s，打了不會有反應" % [prop.data.id, issue])
		return null
	var node := PropImpact.new()
	node.name = "PropImpact"
	node.data = prop.data
	node._prop = prop
	for kind in prop.data.impacts:
		if all or LIVING.has(StringName(kind)):
			node._kinds.append(StringName(kind))
	if node._kinds.is_empty():
		node.free()
		return null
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
	if _kinds.any(func(kind: StringName) -> bool: return spec(kind).has("idle")):
		add_to_group(LIVELY)
	_screen_hits.resize(maxi(data.screens.size(), 1))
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
			var at := _nearest_in(area.get_parent() as PropNode, center, size)
			if at.is_finite():
				SwayKick.touch(area, at, along, true, true)


## 爆炸：範圍內的擺設都算被打到。
func blast(world_position: Vector2, radius: float) -> void:
	var center := _prop.to_global(data.size * 0.5)
	if world_position.distance_to(center) <= radius + data.size.length() * 0.35:
		struck(center, center - world_position, true, true)


## 這一點（貼圖上的位置）是不是實心的；沒有輪廓資料的當成整塊都是。gapless：畫成黑色的縫與空隙也不算。
static func is_solid(id: StringName, uv: Vector2, gapless := false) -> bool:
	var shape := _shape_of(id)
	return shape.bits.is_empty() or shape.at(Vector2i(uv * Vector2(shape.size)), gapless)


## 一種擺設的輪廓：一個位元一格。
class Shape:
	var size := Vector2i.ONE
	var bits := PackedByteArray()

	func at(cell: Vector2i, gapless: bool) -> bool:
		cell = cell.clamp(Vector2i.ZERO, size - Vector2i.ONE)
		var i := cell.y * size.x + cell.x + (size.x * size.y if gapless else 0)
		return bits[i >> 3] >> (7 - (i & 7)) & 1 == 1


static func _shape_of(id: StringName) -> Shape:
	if _grids.has(id):
		return _grids[id]
	if _shapes.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SHAPES_PATH))
		_shapes = parsed if parsed is Dictionary else {"": ""}
		if _shapes.size() < 2:
			push_error("[PropImpact] 讀不到 %s，擺設改用整個方框判定" % SHAPES_PATH)
	var shape := Shape.new()
	_grids[id] = shape
	if not _shapes.has(String(id)):
		return shape
	var text := str(_shapes[String(id)]).split(":")
	var sides := text[0].split(",")
	if text.size() == 2 and sides.size() == 2:
		shape.size = Vector2i(int(sides[0]), int(sides[1]))
		shape.bits = text[1].hex_decode()
	if shape.size.x < 1 or shape.size.y < 1 or shape.bits.size() * 8 < shape.size.x * shape.size.y * 2:
		push_error("[PropImpact] %s 裡 %s 的輪廓壞了，改用整個方框判定（重跑 tools/assets/prop_survey.py --table）" % [SHAPES_PATH, id])
		shape.bits = PackedByteArray()
	return shape


## 揮過的範圍裡，這件擺設離中心最近的實心的一點；範圍裡只有空的地方就是 INF。不是擺設的（門簾、走道）就是中心。
static func _nearest_in(prop: PropNode, center: Vector2, size: Vector2) -> Vector2:
	if prop == null or prop.data == null:
		return center
	var middle := prop.to_local(center)
	var area := (prop.get_global_transform().affine_inverse() * Rect2(center - size * 0.5, size)).intersection(Rect2(Vector2.ZERO, prop.data.size))
	var best := Vector2.INF
	for y in range(ceili(area.position.y), floori(area.end.y) + 1, 2):
		for x in range(ceili(area.position.x), floori(area.end.x) + 1, 2):
			var at := Vector2(x, y)
			if at.distance_squared_to(middle) < best.distance_squared_to(middle) and _solid_here(prop, at):
				best = at
	return prop.to_global(best) if best.is_finite() else best


## local：擺設自己的座標（世界像素，左上角是 0）；鏡像的也對得上。
static func _solid_here(prop: PropNode, local: Vector2) -> bool:
	var uv := (local / prop.data.size).clamp(Vector2.ZERO, Vector2.ONE)
	return is_solid(prop.data.id, Vector2(1.0 - uv.x, uv.y) if prop.flip else uv)


## 打在 at（世界座標），來的方向 along。wide：近戰與爆炸，整件都算打到；子彈要離燈夠近才算打中燈。
## blade：近戰砍的，留下的是一道刀痕，不是彈孔；爆炸不留彈孔，只震裂玻璃。
func struck(at: Vector2, along: Vector2, by_player := true, wide := false, blade := false, point_blank := false) -> void:
	if not is_visible_in_tree():
		return   # 換成另一件、或劇情還沒擺出來的，打不到
	along = along.normalized() if along.length_squared() > 0.0001 else Vector2.RIGHT
	if not HARMLESS.any(func(kind: StringName) -> bool: return _kinds.has(kind)) and not by_player:
		return
	_hits += 1
	var scar := _scar_kind(_on_picture(at))
	if not scar.is_empty() and (blade or not wide or scar == &"glass"):
		_mark(at, scar, blade, Rect2(0.0, 0.0, 1.0, 1.0), point_blank)
	for kind in _kinds:
		if not by_player and not HARMLESS.has(kind):
			continue
		match kind:
			&"light":
				var reach := data.size.y * 0.3 if _kinds.has(&"swing") else LIGHT_REACH # 吊著的燈：打到掛鉤那頭只會晃
				if wide or _kinds.size() == 1 or _passes(at, along, light_point(), reach):
					_put_out(true)
				elif not is_broken(&"light"):
					_prop.flutter(0.4, 0.45)  # 打在旁邊：接觸不良，暗一下再亮
			&"bell": _ring()
			&"power": _short(light_point() if data.light_radius > 0.0 else at)
			&"water": _leak(at)
			&"steam": _vent(at)
			&"hang": _drop(along)
			&"tip", &"unhook": _falling(kind).push(at, along, float(spec(kind).get("heavy", 4)) if wide or blade else 1.0)
			&"puddle":
				if _take(&"puddle"):
					_sound(&"puddle")
					_splash(&"puddle", Vector2(at.x, _prop.global_position.y + data.size.y * 0.5), Vector2.ZERO, int(spec(&"puddle").get("chips", 4)))
			&"arc":
				if _discharge(true):
					shed(_prop, _prop.to_global(data.arc_from * data.size) if not wide else at.clamp(_prop.global_position, _prop.global_position + data.size), along)
					_prop.go_dark(ARC_DARK, ARC_BACK)
					_stir_at = Time.get_ticks_msec() + int((ARC_DARK + ARC_BACK) * 1000.0)
			&"cloth": _dent(at, along, blade)
			&"swing": _creak()
			&"screen": _scramble(at)
			&"vapor": _puff(at)
			&"hot": _stoke(at)
			&"loose": _rattle(at, along)
			&"liquid", &"oil": _spill(kind, at, along)
			&"plant": _shed(at, along)
			&"surge": _surge(at)
			&"glass":
				if _kinds.size() == 1 or data.glass_region.has_point(_on_picture(at)):
					_chip(kind, at, along)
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

## 不是被打壞的：自己沒電、賣完了。
func go_dark() -> void:
	_put_out(false)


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
		if water.short_circuit.is_valid():
			water.touch_live(0.0)   # 大水池有自己的預警時間，不能用小水窪的
			continue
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
	var at := _prop.to_global(Vector2(data.size.x * 0.5, data.size.y))
	Fx.dust(at, 5, maxf(data.size.x, 24.0))
	_crush(&"hang", at, maxf(data.size.x * 0.5 + 8.0, float(spec(&"hang").get("radius", 26.0))))


## 重物砸在地上：砸到的敵人受傷，出聲，附近的人會來看。
func _crush(kind: StringName, at: Vector2, radius: float) -> void:
	var s := spec(kind)
	var hit := Explosion.new()
	hit.radius = radius
	hit.damage = int(s.get("damage", 3))
	hit.team = Combat.Team.PLAYER
	hit.source_id = &"suspended_crate"
	hit.environmental = true
	hit.position = at + Vector2(0.0, -18.0)
	Fx.add_world_node(hit)
	_sound(kind, "land_sound")
	EventBus.world_noise.emit(at, float(s.get("noise", 0.9)))
	_call_enemies(at, s)


func _falling(kind: StringName) -> PropFall:
	if _fall == null:
		_fall = PropFall.new()
		_fall.setup(self, _prop, kind)
		add_child(_fall)
	return _fall


## PropFall 說它倒在地上了：會亮的熄掉，砸到的受傷。
func fell(kind: StringName, at: Vector2, radius: float) -> void:
	if _kinds.has(&"light"):
		_put_out(true)
	_crush(kind, at, radius)


## 旁邊有重物落地：近的小東西跳一下。
func jolt(from: Vector2, reach: float) -> void:
	var center := _prop.to_global(data.size * 0.5)
	if _kinds.has(&"loose") and center.distance_to(from) <= reach:
		_rattle(center, center - from)


func on_screen(at: Vector2, reach: float) -> bool:
	var camera := get_viewport().get_camera_2d()
	return camera != null and camera.get_screen_center_position().distance_to(at) <= reach


# --- 玻璃、木板、紙箱、紙、鐵皮 --------------------------------------------

func _chip(kind: StringName, at: Vector2, along: Vector2) -> void:
	var s := spec(kind)
	if Time.get_ticks_msec() >= _chip_ready_at:
		_chip_ready_at = Time.get_ticks_msec() + CHIP_GAP_MS
		_sound(kind)
		_throw(kind, at + along * 6.0, along, int(s.get("chips", 3)))
	if float(s.get("hole", 0.0)) <= 0.0 or carried:
		return
	_broken[kind] = true
	if _hits == int(s.get("hits", 3)):
		_sound(kind, "break_sound")
		EventBus.world_noise.emit(at, float(s.get("noise", 0.5)))
		_throw(kind, at, along, 4)
		_show_pile(kind)
	if bool(s.get("litter", true)):
		_drop_litter(kind, at, along)


## 打在這裡留下哪一種痕跡：玻璃的範圍裡是裂紋，螢幕與布各自留（_scramble、_dent），其他是資料裡的第一種材質。
func _scar_kind(uv: Vector2) -> StringName:
	if carried:
		return &""
	if _kinds.has(&"glass") and data.glass_region.has_point(uv):
		return &"glass"
	for region: Rect2 in data.scar_regions:
		if region.has_point(uv) and not data.scar_regions[region].is_empty():
			return data.scar_regions[region]
	for kind in _kinds:
		if kind == &"cloth":
			return &""  # 布排在前面：這件主要是布，破洞由 _dent 留
		if kind != &"glass" and SCARS.has(kind) and float(spec(kind).get("hole", 0.0)) > 0.0:
			return kind
	return &""


## 在 at 留下一個痕跡；和舊的是同一個地方、或已經滿了，就讓最近的那個變大一點。
## within：痕跡一定落在這一塊的中間（衣服、螢幕、玻璃），不會打在旁邊的空隙或機殼上；打在空的地方就移到旁邊實心的，太遠就不留。
func _mark(at: Vector2, kind: StringName, blade := false, within := Rect2(0.0, 0.0, 1.0, 1.0), point_blank := false) -> void:
	if kind == &"glass" and within.size.x >= 1.0:
		within = data.glass_region
	var edge := (within.size * 0.28).min(Vector2(8.0, 8.0) / data.size)
	var middle := within.grow_individual(-edge.x, -edge.y, -edge.x, -edge.y) if within.size.x < 1.0 else within
	var uv := _on_picture(at).clamp(middle.position, middle.end).clamp(Vector2(0.06, 0.06), Vector2(0.94, 0.94))
	if kind != &"glass":
		uv = _nearest_solid(uv, not _kinds.has(&"screen"))  # 關著的螢幕本來就是黑的，不是縫
		if not uv.is_finite():
			return
		if within.size.x >= 1.0 and not data.scar_regions.is_empty():
			kind = _scar_kind(uv)  # 移到旁邊以後可能是另一種材質（箱子的縫移到棧板上）
	var style := SCARS.find(kind) + (BLADE if blade and kind != &"glass" else 0)
	var turned := 0.0
	if point_blank and PAINTED.has(kind) and not blade:
		if Time.get_ticks_msec() - _snapped_at < SNAP_AGAIN:
			return
		_snapped_at = Time.get_ticks_msec()
		style += SNAPPED
		if kind == &"wood":
			var bite := _edge_near(uv)
			style += (BITE if bite.is_finite() else SPLIT) - SNAPPED
			if bite.is_finite():
				uv = Vector2(bite.x, bite.y)
				turned = bite.z
	var radius := minf(float(spec(&"screen" if _kinds.has(&"screen") else kind).get("hole", 1.5)), minf(data.size.x, data.size.y) * 0.3)
	var nearest := -1
	var gap := INF
	for i in _marks.size():
		var away := ((Vector2(_marks[i].x, _marks[i].y) - uv) * data.size).length()
		if away < gap:
			gap = away
			nearest = i
	if nearest >= 0 and style >= SNAPPED and (gap < MARK_APART or _marks.size() >= MARKS_MAX):
		_marks[nearest] = Vector4(uv.x, uv.y, radius, style + turned)  # 整塊打斷，原本的小洞就在裡面
	elif nearest >= 0 and (gap < (CRACK_APART if kind == &"glass" else MARK_APART) or _marks.size() >= MARKS_MAX):
		_marks[nearest].z = minf(_marks[nearest].z * 1.15, _mark_limit(roundi(_marks[nearest].w)))
	else:
		_marks.append(Vector4(uv.x, uv.y, radius, style + turned))
	_prop.show_marks(_marks)


## 旁邊有沒有平直的邊可以掉一截：xy 是邊上那一點（貼圖位置），z 是那一邊朝哪裡（圈數，0 上緣、正負四分之一是右緣與左緣）；沒有就是 INF。
func _edge_near(uv: Vector2) -> Vector3:
	for side: Array in [[Vector2.UP, 0.0], [Vector2.RIGHT, 0.2499], [Vector2.LEFT, -0.2499]]:
		var out: Vector2 = side[0]
		for step in range(1, BITE_REACH + 1):
			if _solid_at(uv, out * step):
				continue
			var along := out.orthogonal() * 2.0
			var straight := _solid_at(uv, out * (step - 1) + along) and _solid_at(uv, out * (step - 1) - along) \
					and not _solid_at(uv, out * (step + 1) + along) and not _solid_at(uv, out * (step + 1) - along)
			if straight:
				var edge := uv + out * (step - 0.5) / data.size
				return Vector3(edge.x, edge.y, side[1])
			break
	return Vector3.INF


func _solid_at(uv: Vector2, away: Vector2) -> bool:
	var at := uv + away / data.size
	return Rect2(0.0, 0.0, 1.0, 1.0).has_point(at) and is_solid(data.id, at)


## 這一種痕跡最大到多大（世界像素）。
func _mark_limit(style: int) -> float:
	var kind := SCARS[clampi(style % BLADE, 0, SCARS.size() - 1)]
	var hole := float(spec(&"screen" if _kinds.has(&"screen") else kind).get("hole", 1.5))
	return minf(hole * (2.0 if kind == &"glass" else MARK_GROWS), minf(data.size.x, data.size.y) * 0.3)


## 離 uv 最近、實心的一點；附近都是空的回傳 INF。
func _nearest_solid(uv: Vector2, gapless: bool) -> Vector2:
	if _takes_mark(uv, gapless):
		return uv
	for reach: float in [1.7, 3.3, SOLID_REACH]:
		for i in 8:
			var at := uv + Vector2.from_angle(TAU * i / 8.0) * reach / data.size
			if Rect2(0.0, 0.0, 1.0, 1.0).has_point(at) and _takes_mark(at, gapless):
				return at
	return Vector2.INF


## 這一點留得住痕跡：實心，而且不在標成空白的縫裡（scar_regions 的材質寫空字串）。
func _takes_mark(uv: Vector2, gapless: bool) -> bool:
	for region: Rect2 in data.scar_regions:
		if data.scar_regions[region].is_empty() and region.has_point(uv):
			return false
	return is_solid(data.id, uv, gapless)


## 世界座標換成貼圖上的位置（0～1），鏡像的擺設也對得上。
func _on_picture(at: Vector2) -> Vector2:
	var uv := _prop.to_local(at) / data.size
	return Vector2(1.0 - uv.x, uv.y) if _prop.flip else uv


## 子彈從邊邊飛進來，實際打在這件東西的哪裡：準星指著它就是準星底下那一點，不然是路徑上靠中間的某一點。整條路都從空的地方穿過去就是 INF，沒打到。
static func landing(area: Node2D, entry: Vector2, along: Vector2, by_player: bool) -> Vector2:
	var owner_node: Node = area.get_parent() if area != null else null
	var prop := owner_node as PropNode
	var facility := owner_node as StruckLook
	if (facility == null and (prop == null or prop.data == null)) or along.is_zero_approx():
		return entry
	var place := owner_node as Node2D
	var box := facility.area if facility != null else Rect2(Vector2.ZERO, prop.data.size)
	var dir := along.normalized()
	# 還要飛多遠才離開這件東西。
	var local := place.to_local(entry)
	var toward := place.to_local(entry + dir) - local
	var across := INF
	for axis in 2:
		if absf(toward[axis]) > 0.01:
			across = minf(across, maxf(((box.end[axis] if toward[axis] > 0.0 else box.position[axis]) - local[axis]) / toward[axis], 0.0))
	var inside := randf_range(0.2, 0.75) * across
	var aimed := aimed_point(area) if by_player else Vector2.INF
	if aimed.is_finite() and box.has_point(place.to_local(aimed)):
		inside = (aimed - entry).dot(dir)
	# 那一點是空的（攤車的棚子和檯面之間）：沿著彈道找最近的實心。
	var best := INF
	for step in ceili(across) + 1:
		var far := minf(step, across)
		if absf(far - inside) < absf(best - inside) and (facility != null or _solid_here(prop, local + toward * far)):
			best = far
	return entry + dir * best if is_finite(best) else Vector2.INF


## 滑鼠準星指著的那一點。手把的準星固定在人前方，只代表方向，不是指著的那一點，所以是 INF。
static func aimed_point(near: Node) -> Vector2:
	var player := near.get_tree().get_first_node_in_group(&"player") as Player
	return player.aim_point if player != null and not AimInput.uses_gamepad(player) else Vector2.INF


# --- 電弧、布、吊著的、螢幕（只改樣子，BG-151） ------------------------------

## PropLife 問：現在看得到、也隔夠久了嗎。
func can_stir(view: Rect2) -> bool:
	return Time.get_ticks_msec() >= _stir_at and _prop.supply > 0.0 and _prop.is_visible_in_tree() and view.intersects(Rect2(_prop.global_position, data.size))


## 平常自己動一下。
func stir() -> void:
	for kind in _kinds:
		var idle: Array = spec(kind).get("idle", [])
		if idle.size() != 2:
			continue
		_stir_at = Time.get_ticks_msec() + int(randf_range(float(idle[0]), float(idle[1])) * 1000.0)
		match kind:
			&"arc": _discharge(false)
			&"hot": _prop.flutter(randf_range(0.12, 0.25), randf_range(0.6, 1.1))
			&"swing": _sway_kick().push(randf_range(0.12, 0.24) * (1.0 if randf() < 0.5 else -1.0))
			&"screen":
				var screen := randi() % _screen_hits.size()
				if _dead_screens >> screen & 1 == 0:
					_play_glitch(screen, [[0.7, 0.05], [0.0, 0.12]])


## 跳一次電。平常多半跳回自己身上，偶爾跳到旁邊的金屬；被打到就提早放電，一定往旁邊跳。有沒有真的跳。
func _discharge(struck_now: bool) -> bool:
	if _prop.supply <= 0.0 or (struck_now and not _take(&"arc")):
		return false  # 停電了就沒有電可以跳
	var s := spec(&"arc")
	var tip := _prop.to_global(data.arc_from * data.size)
	Sfx.play_named(StringName(str(s.get("sound", "zap"))), float(s.get("volume", -8.0)) if struck_now else _faint(tip, float(s.get("idle_volume", -20.0))))
	var next := _jump(tip, struck_now or randf() > ARC_HOME, 1.0)
	if Settings.get_reduce_flashes():
		return true
	# 真的電弧會在同一條路附近再打一兩下，每一下形狀都不同；光只在第一下亮，畫面才不會連閃。
	var tween := create_tween()
	for i in 2 if struck_now else 1:
		tween.tween_interval(ARC_AGAIN * randf_range(0.7, 1.5))
		tween.tween_callback(strike.bind(tip, next, 0.0))
	return true


func _jump(tip: Vector2, outward: bool, strength: float) -> Vector2:
	var to := _nearest_metal(tip) if outward else Vector2.INF
	if not to.is_finite():
		to = _own_metal(tip)
	_strike_lit(tip, to, strength)
	return to


func _own_metal(tip: Vector2) -> Vector2:
	return down_the_pole(tip) if data.arc_to.is_empty() else _prop.to_global(data.arc_to[randi() % data.arc_to.size()] * data.size)


## 快要放電了：在自己身上小小跳一下，由召雷的人愈叫愈密。這麼密的時候不打光，免得整片畫面跟著閃。
func crackle() -> void:
	var tip := _prop.to_global(data.arc_from * data.size)
	Fx.arc(tip, _own_metal(tip), ARC_COLOR, 0.1, 2.0, 0.2, 2)


func _strike_lit(tip: Vector2, to: Vector2, strength: float) -> void:
	strength *= data.arc_light
	strike(tip, to, strength)
	_prop.lit_by_arc(strength)


## 沿著自己的桿子往下一小段。
static func down_the_pole(tip: Vector2) -> Vector2:
	return tip + Vector2(randf_range(-5.0, 5.0), randf_range(11.0, 22.0))


## 帶電的東西被打到：火花往打的方向噴；近戰的話，刀掃過旁邊的那幾格電跳到刀上、順著刀跑到柄。棘的天線也用這個。
## 判定比刀先到，所以要等刀過來才跳；減少閃光時電弧會停在原地慢慢退，刀早就走了，所以不跳。
static func shed(from: Node2D, at: Vector2, along: Vector2) -> void:
	Fx.sparks(at, ARC_COLOR, 7, 190.0, 0.4, along, 0.7)
	var player := from.get_tree().get_first_node_in_group(&"player") as Player
	if player == null or Settings.get_reduce_flashes():
		return
	_onto_blade(player, at)
	var tween := player.create_tween()
	for i in 3:
		tween.tween_interval(BLADE_AGAIN)
		tween.tween_callback(_onto_blade.bind(player, at))


static func _onto_blade(player: Player, at: Vector2) -> void:
	var blade: PackedVector2Array = player._visual.swinging_blade()
	if blade.is_empty():
		return
	var near := Geometry2D.get_closest_point_to_segment(at, blade[0], blade[1])
	# 最近的是柄那一頭，表示刀還沒掃過來或已經過去，電會畫在她身上。
	if near.distance_to(at) > BLADE_REACH or near.is_equal_approx(blade[1]):
		return
	Fx.arc(at, near, ARC_COLOR, 0.07, 1.2, 0.2, 1)
	Fx.arc(near, blade[1], ARC_COLOR, 0.07, 0.9, 0.12, 0)


## 一下電弧，照亮四周（strength 是 0 就不照）；棘的天線也用這個。
static func strike(from: Vector2, to: Vector2, strength: float) -> void:
	var s := spec(&"arc")
	Fx.arc(from, to, ARC_COLOR, 0.1, 1.2, 0.16, 1)
	Fx.arc(from, from + Vector2.from_angle(randf_range(-2.6, -0.5)) * randf_range(6.0, 12.0), ARC_COLOR, 0.07, 0.9, 0.2, 0)
	if from.distance_to(to) > 24.0:
		Fx.sparks(to, ARC_COLOR, 3, 90.0, 0.25, (from - to).normalized() + Vector2.UP * 0.5, 1.6)
	if strength <= 0.0:
		return
	var soft := 0.4 if Settings.get_reduce_flashes() else 1.0
	Fx.flash_light(from.lerp(to, 0.35), ARC_COLOR, float(s.get("light_radius", 90.0)), float(s.get("light", 1.0)) * strength * soft, 0.24)


## 夠近的另一件金屬或通電的擺設上，離尖端最近的一點。
func _nearest_metal(from: Vector2) -> Vector2:
	var best := Vector2.INF
	var reach := float(spec(&"arc").get("reach", 80.0))
	for node in get_tree().get_nodes_in_group(PropNode.GROUP):
		var other := node as PropNode
		if other == null or other == _prop or not other.is_visible_in_tree() or not CONDUCTS.any(func(kind: String) -> bool: return other.data.impacts.has(kind)):
			continue
		var body := Rect2(other.global_position, other.data.size)
		# 圖的邊緣多半是空的，往裡面收一點才打在東西上。
		var at := from.clamp(body.position + body.size * Vector2(0.4, 0.06), body.position + body.size * Vector2(0.6, 0.94)) + Vector2(0.0, randf_range(-6.0, 8.0))
		if from.distance_to(at) < minf(reach, from.distance_to(best) if best.is_finite() else INF):
			best = at
	return best


## 平常的聲音離主角越遠越小。
func _faint(at: Vector2, volume: float) -> float:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	return volume - (at.distance_to(player.global_position) / 24.0 if player != null else 0.0)


func _sway_kick() -> SwayKick:
	return _prop.get_node_or_null(^"SwayKick") as SwayKick


## 布：打到的地方往子彈的方向凹，彈回來，留下一個小破洞。整塊晃動由 SwayKick 負責。
func _dent(at: Vector2, along: Vector2, blade := false) -> void:
	var s := spec(&"cloth")
	_sound(&"cloth")
	_broken[&"cloth"] = true
	if _kinds[0] == &"cloth" or data.sway_parts.size() > 0:
		_mark(at, &"cloth", blade, _garment_at(at))
	if Settings.get_reduce_ui_motion():
		return
	var uv := _on_picture(at)
	var push := Vector2(along.x * (-1.0 if _prop.flip else 1.0), along.y) * float(s.get("dent", 5.0))
	_restart_effect()
	_effect.tween_method(func(amount: float) -> void: _prop.dent(uv, push * amount), 0.0, 1.0, 0.05).set_ease(Tween.EASE_OUT)
	_effect.tween_method(func(amount: float) -> void: _prop.dent(uv, push * amount), 1.0, 0.0, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## 打到哪一件衣服；整塊布沒有分件就是整張圖。
func _garment_at(at: Vector2) -> Rect2:
	var x := _on_picture(at).x
	var best := Rect2(0.0, 0.0, 1.0, 1.0)
	var gap := INF
	for part in data.sway_parts:
		var away := absf(part.get_center().x - x)
		if away < gap:
			gap = away
			best = part
	return best


func _creak() -> void:
	if not _take(&"swing"):
		return
	_sound(&"swing")
	if data.light_radius > 0.0:
		_prop.flutter(0.55, 0.45)


## 螢幕：打到的那一台花掉、黑一下再亮，玻璃裂開；再打就不亮了，那一台的光也跟著少掉。
func _scramble(at: Vector2) -> void:
	var screen := _screen_at(at)
	if _dead_screens >> screen & 1:
		return
	var s := spec(&"screen")
	_screen_hits[screen] += 1
	_broken[&"screen"] = true
	_mark(at, &"glass", false, data.screens[screen] if not data.screens.is_empty() else Rect2(0.0, 0.0, 1.0, 1.0))
	if _screen_hits[screen] < int(s.get("hits", 2)):
		_sound(&"screen")
		_play_glitch(screen, [[1.0, 0.04], [0.8, 0.26], [-1.0, 0.02], [-1.0, 0.14], [0.6, 0.02], [0.0, 0.3]])
		_prop.flutter(0.4, 0.5)
		return
	_sound(&"screen", "break_sound")
	Fx.sparks(at, ARC_COLOR, 6, 120.0, 0.3)
	Fx.flash_light(at, ARC_COLOR, 60.0, 0.8, 0.14)
	_throw(&"glass", at, Vector2.DOWN, 4)
	_kill_screen(screen)


func _kill_screen(screen: int) -> void:
	_dead_screens |= 1 << screen
	_prop.lit_share = 1.0 - float(_count_dead()) / _screen_hits.size()
	if _effect != null:
		_effect.kill()
	_prop.show_screens(-1, 0.0, _dead_screens)


func _count_dead() -> int:
	var count := 0
	for i in _screen_hits.size():
		count += _dead_screens >> i & 1
	return count


## 打到哪一台：在裡面的那一台，都不在就最近的。
func _screen_at(at: Vector2) -> int:
	var uv := _on_picture(at)
	var best := 0
	var gap := INF
	for i in data.screens.size():
		var away := ((uv - uv.clamp(data.screens[i].position, data.screens[i].end)) * data.size).length_squared()
		if away < gap:
			gap = away
			best = i
	return best


## steps：[多花, 幾秒]，一段接一段。
func _play_glitch(screen: int, steps: Array) -> void:
	_restart_effect()
	var from := 0.0
	for step: Array in steps:
		_effect.tween_method(func(amount: float) -> void: _prop.show_screens(screen, amount, _dead_screens), from, float(step[0]), float(step[1]))
		from = float(step[0])


# --- 冒熱氣的、裝了水的、鬆動的、植物、有電的（只改樣子，BG-151） ----------------

## 熱氣一口一口冒出來，不擋視線也不燙人。
func _puff(at: Vector2) -> void:
	if not _take(&"vapor"):
		return
	_sound(&"vapor")
	var from := at
	if data.steam:
		from = _prop.steam_world_position()
	elif not data.steam_wisps.is_empty():
		var uv := data.steam_wisps[0]
		from = _prop.to_global(Vector2(1.0 - uv.x if _prop.flip else uv.x, uv.y) * data.size)
	var tween := create_tween()
	for i in int(spec(&"vapor").get("puffs", 4)):
		tween.tween_callback(func() -> void: Fx.steam(from + Vector2(randf_range(-3.0, 3.0), 0.0)))
		tween.tween_interval(0.09)


## 爐火被震一下：幾顆火星、火光暗一下再旺起來。
func _stoke(at: Vector2) -> void:
	if not _take(&"hot"):
		return
	var from := light_point() if data.light_radius > 0.0 else at
	Fx.embers(from, Color(1.0, 0.55, 0.22), int(spec(&"hot").get("chips", 5)), 55.0, 0.7, 3.0)
	if not is_broken(&"light"):
		_prop.flutter(0.45, 0.6)


## 有電的東西：打到的地方冒一點火花，自己暗一下再亮。
func _surge(at: Vector2) -> void:
	if _prop.supply <= 0.0 or not _take(&"surge"):
		return
	_sound(&"surge")
	Fx.sparks(at, ARC_COLOR, int(spec(&"surge").get("chips", 4)), 95.0, 0.24)
	_prop.flutter(0.55, 0.5)


## 裝著液體的：濺出幾滴，再從洞裡流一小段就停。
func _spill(kind: StringName, at: Vector2, along: Vector2) -> void:
	if not _take(kind):
		return
	var s := spec(kind)
	_sound(kind)
	_splash(kind, at, -along, int(s.get("chips", 4)))
	if Settings.get_reduce_ui_motion():
		return
	var hole := _prop.to_local(at)
	var tween := create_tween()
	for i in int(s.get("leak", 7)):
		tween.tween_interval(LEAK_GAP)
		tween.tween_callback(func() -> void: _drop_liquid(kind, _prop.to_global(hole), Vector2(-along.x * randf_range(12.0, 18.0) * (1.0 - float(i) / float(s.get("leak", 7))), 16.0)))


func _splash(kind: StringName, at: Vector2, back: Vector2, count: int) -> void:
	for i in count:
		_drop_liquid(kind, at, Vector2(back.x * randf_range(15.0, 60.0) + randf_range(-32.0, 32.0), randf_range(-95.0, -40.0)))


func _drop_liquid(kind: StringName, at: Vector2, velocity: Vector2) -> void:
	var pool := DebrisPool.near(_prop)
	var floor_y := Fx.floor_y_below(at + Vector2.UP * 4.0, FALL_REACH)
	if pool != null and is_finite(floor_y) and not Settings.get_reduce_ui_motion():
		var colors := _colors(kind)
		pool.spawn(at, velocity, floor_y, randf_range(0.35, 0.65), colors[randi() % colors.size()], DebrisPool.Look.DROP)


## 小東西整件跳一下、歪一下再站好；大架子和貨架不動，從上面掉下一兩件小的。
func _rattle(at: Vector2, along: Vector2) -> void:
	if carried or not _take(&"loose"):
		return
	_sound(&"loose")
	if data.size.x > HOP_MAX.x or data.size.y > HOP_MAX.y or not _prop.standing:
		_throw(&"loose", at, along, 2)
		return
	if Settings.get_reduce_ui_motion() or (_hop != null and _hop.is_running()):
		return
	var rest := _prop.position
	var foot := Vector2(data.size.x * 0.5, data.size.y)
	var side := 1.0 if along.x >= 0.0 else -1.0
	var high := float(spec(&"loose").get("hop", 2.6))
	_hop = create_tween()
	_hop.tween_method(func(t: float) -> void:
		# 跳一大下、落地再小彈一下；兩下之間都踩回地面。
		var air := sin(PI * t / 0.62) if t < 0.62 else 0.28 * sin(PI * (t - 0.62) / 0.38)
		var angle := side * 0.07 * sin(PI * t * 1.6) * (1.0 - t)
		_prop.rotation = angle
		_prop.position = rest + foot - foot.rotated(angle) - Vector2(0.0, absf(air) * high)
	, 0.0, 1.0, 0.3)
	_hop.tween_callback(func() -> void:
		_prop.rotation = 0.0
		_prop.position = rest)


## 植物掉幾片葉子。
func _shed(at: Vector2, along: Vector2) -> void:
	if not _take(&"plant"):
		return
	_sound(&"plant")
	_flutter_down(&"plant", at, along, int(spec(&"plant").get("chips", 3)), DebrisPool.Look.LEAF, Vector2(3.4, 5.0))


## 輕的東西飛起來再飄下來（紙、葉子）。
func _flutter_down(kind: StringName, at: Vector2, along: Vector2, count: int, look: DebrisPool.Look, sizes: Vector2) -> void:
	var pool := DebrisPool.near(_prop)
	var floor_y := Fx.floor_y_below(at, FALL_REACH)
	if pool == null or not is_finite(floor_y) or Settings.get_reduce_ui_motion():
		return
	var colors := _colors(kind)
	for i in count:
		pool.spawn(at + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 2.0)), Vector2(along.x * randf_range(30.0, 80.0), randf_range(-120.0, -60.0)), floor_y,
			randf_range(sizes.x, sizes.y), colors[i % colors.size()], look)


## 櫃子倒在地上：幾張紙飛起來再飄下來。
func scatter_papers(at: Vector2, along: Vector2) -> void:
	_sound(&"paper")
	_flutter_down(&"paper", at, along, 4, DebrisPool.Look.SHEET, Vector2(3.4, 4.8))


func _restart_effect() -> void:
	if _effect != null:
		_effect.kill()
	_effect = create_tween()


func _throw(kind: StringName, at: Vector2, along: Vector2, count: int) -> void:
	if kind == &"metal":
		Fx.sparks(at, Color(1.0, 0.72, 0.4), count, 110.0, 0.2, -along + Vector2.UP * 0.4, 1.4)  # 鐵不會掉塊，只冒火花
		return
	if kind == &"paper":
		_flutter_down(kind, at, along, mini(count, 2), DebrisPool.Look.SHEET, Vector2(3.0, 4.2))
		return
	if Settings.get_reduce_ui_motion():
		return
	var pool := DebrisPool.near(_prop)
	var floor_y := Fx.floor_y_below(at, FALL_REACH)
	if pool == null or not is_finite(floor_y):
		return
	var colors := _colors(kind)
	for i in count:
		pool.spawn(at, Vector2(along.x * randf_range(20.0, 90.0) + randf_range(-30.0, 30.0), randf_range(-110.0, -30.0)), floor_y, randf_range(1.8, 4.2), colors[i % colors.size()], DebrisPool.look_of(kind))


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
		_litter.append({"at": Vector2(at.x + along.x * randf_range(4.0, 26.0) + randf_range(-8.0, 8.0), floor_y), "size": randf_range(1.2, 3.0), "color": colors[i % colors.size()].darkened(0.2), "kind": Crumbs.of(kind), "which": randi() % 16})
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
		Crumbs.draw(self, piece["kind"], piece["which"], to_local(piece["at"]), piece["size"], piece["color"])


# --- 存檔（WorldState）------------------------------------------------------

func state_key() -> String:
	var at := _prop.global_position if _prop.get_parent() is PropReaction else _prop.home   # 換上的那一件的 home 是相對位置
	return "impact:%s@%d,%d" % [data.id, roundi(at.x), roundi(at.y)]


func capture_state() -> Variant:
	var names := PackedStringArray()
	for kind: StringName in _broken:
		names.append(String(kind))
	if _fall != null and not _fall.saved().is_empty():
		names.append(_fall.saved())
	var marks := PackedStringArray()
	for mark in _marks:
		marks.append("%.3f %.3f %.2f %d" % [mark.x, mark.y, mark.z, roundi(mark.w)])
	return "%s|%s|%d" % [",".join(names), ",".join(marks), _dead_screens]


func restore_state(saved: Variant) -> void:
	# 舊存檔只有種類，沒有痕跡的位置。
	var fields := str(saved).split("|")
	if fields.size() == 3:
		for text in fields[1].split(",", false):
			var mark := text.split_floats(" ")
			if mark.size() < 3 or _marks.size() >= MARKS_MAX:
				continue
			var at := Vector2(clampf(mark[0], 0.0, 1.0), clampf(mark[1], 0.0, 1.0))
			# 以前的存檔沒有寫是哪一種，照打在哪裡判斷。
			var style := int(mark[3]) if mark.size() > 3 else maxi(SCARS.find(_scar_kind(at)), 0)
			if SCARS.size() > style % BLADE and style >= 0:
				_marks.append(Vector4(at.x, at.y, clampf(mark[2], 0.5, _mark_limit(style)), style))
		_prop.show_marks(_marks)
		for screen in _screen_hits.size():
			if fields[2].to_int() >> screen & 1:
				_kill_screen(screen)
	for part in fields[0].split(",", false):
		var kind := StringName(part.get_slice(":", 0))
		if not _kinds.has(kind) or is_broken(kind):
			continue
		match kind:
			&"light": _put_out(false)
			&"hang": _lie_down.call_deferred()
			&"tip", &"unhook": _falling(kind).restore.call_deferred(part.get_slice(":", 1).to_int())
			_:
				_broken[kind] = true
				_hits = maxi(_hits, 3)
				_show_pile(kind)
				if fields.size() == 1 and SCARS.has(kind) and float(spec(kind).get("hole", 0.0)) > 0.0:
					_mark(_prop.to_global(data.size * 0.5), kind)


func _lie_down() -> void:
	_broken[&"hang"] = true
	var drop := _drop_height()
	if drop <= 0.0:
		return
	_prop.hang_loose()
	_prop.position.y += drop
	if _topples():
		_lean(1.0, _prop.position, 1.0)

