class_name ThornGuards
extends Node2D
## 棘叫上來的保全（NE-560 第 4 步）：樓梯口的燈、兩名保全隔一段時間從女兒牆外爬上來，與他們各走哪條路進場。
## 什麼時候叫由 ThornBoss 決定；爬與走是保全自己的動作（grunt.gd 的進場路線）。

const TILE := 16.0
const KINDS: Array[StringName] = [&"climb", &"over", &"stair", &"walk", &"hop"]
const LAMP_COLOR := Color(1.0, 0.78, 0.46)
## 到場的保全站在離玩家多遠的地方開槍；多久更新一次玩家的位置。
const STAND_OFF := 100.0
const LOOK_EVERY := 0.5
## 最後一名上來之後，燈再亮多久。
const LAMP_REST := 3.0

var _boss: ThornBoss
var _routes: Array[Array] = []
var _next := 0
var _wait := -1.0
var _gap := 1.2
var _look_in := 0.0
var _lamp_left := 0.0
var _bright := 0.0
var _light: PointLight2D
var _textures: Array[Texture2D] = []


func _init() -> void:
	name = "Guards"
	top_level = true
	z_index = WorldLayers.PROPS + 1
	LightKit.mark_emissive(self)


## 找到樓梯、讀好路線才叫得到人；少了哪一項就記是哪個欄位並回傳 false：這一場照打，只是沒有人上來。
func setup(boss: ThornBoss, hooks: Dictionary, floor_y: float) -> bool:
	_boss = boss
	var where := "data/bosses/%s.json 的 hooks" % boss.data.id
	if boss.data.summon == null:
		push_error("[ThornGuards] data/enemies/%s.tres 沒有 summon，沒有人上來" % boss.data.id)
		return false
	var prop_id := StringName(str(hooks.get("guard_prop", "")))
	var stairs: PropNode = null
	for node: Node in get_tree().get_nodes_in_group(PropNode.GROUP):
		if (node as PropNode).data != null and (node as PropNode).data.id == prop_id:
			stairs = node
	if stairs == null:
		push_warning("[ThornGuards] 這裡沒有 %s.guard_prop「%s」，沒有人上來" % [where, prop_id])  # 試招用的空場地
		return false
	var lamp: Variant = hooks.get("guard_lamp")
	if _is_numbers(lamp, 2):
		global_position = stairs.to_global(Vector2(float(lamp[0]), float(lamp[1])))
	else:
		push_error("[ThornGuards] %s.guard_lamp 要是樓梯圖上的 [x, y]（目前 %s），燈放在樓梯頂的中間" % [where, lamp])
		global_position = stairs.to_global(Vector2(stairs.data.size.x * 0.5, 0.0))
	var routes: Variant = hooks.get("guard_routes")
	for route: Variant in routes if routes is Array else []:
		var legs := _read_route(route, floor_y)
		if legs.is_empty():
			push_error("[ThornGuards] %s.guard_routes 的 %s 不是一段一段的 [欄, 離屋頂多高, %s]，略過這一名" % [where, route, "｜".join(KINDS)])
		else:
			_routes.append(legs)
	if _routes.is_empty():
		push_error("[ThornGuards] %s.guard_routes 沒有能走的路線（目前 %s），沒有人上來" % [where, routes])
		return false
	_light = LightKit.create_point_light(LAMP_COLOR, 74.0, 0.0, false, false)
	_light.enabled = false
	add_child(_light)
	_warm_up(boss.data.summon.rig_skin, _textures, get_tree())
	return true


## 保全的貼圖分幾格先讀好，第一名爬上來的那一刻不會頓一下。
## 不綁在這個節點上：讀到一半關卡就結束時照樣走完，綁著的話會永遠停在半路，關遊戲時當掉。
static func _warm_up(skin: String, into: Array[Texture2D], tree: SceneTree) -> void:
	into.append_array(await RigLibrary.prepare_skin_textures(skin, func() -> void: await tree.process_frame))


static func _is_numbers(value: Variant, count: int) -> bool:
	if not (value is Array) or (value as Array).size() < count:
		return false
	for i in count:
		if not (value[i] is float or value[i] is int):
			return false
	return true


## 第一段的 kind 是出發點，之後每一段是「怎麼走到這裡」。
static func _read_route(source: Variant, floor_y: float) -> Array[Dictionary]:
	var legs: Array[Dictionary] = []
	for leg: Variant in source if source is Array else []:
		if not _is_numbers(leg, 2) or (leg as Array).size() != 3 or not KINDS.has(StringName(str(leg[2]))):
			return []
		legs.append({"to": Vector2(float(leg[0]) * TILE, floor_y - float(leg[1])), "kind": StringName(str(leg[2]))})
	if legs.size() < 2:
		legs.clear()
	return legs


## 他按住領口：樓梯口的燈亮起來。
func light_up() -> void:
	_lamp_left = INF


## 話說完了：第一名馬上開始爬，其餘每隔 gap 秒一名。
func send(gap: float) -> void:
	_gap = maxf(0.2, gap)
	_next = 0
	_wait = 0.0


func is_sending() -> bool:
	return _wait >= 0.0


## 這一場結束：還沒爬上來的不來了，燈熄掉。
func stop() -> void:
	_wait = -1.0
	_lamp_left = 0.0


func _physics_process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_EVERY
		_boss.point_guards(STAND_OFF, LOOK_EVERY * 3.0)
	if _wait < 0.0:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_boss.add_guard(_routes[_next])
	_next += 1
	_wait = _gap
	if _next >= _routes.size():
		_wait = -1.0
		_lamp_left = LAMP_REST


func _process(delta: float) -> void:
	if _light == null:
		return
	_lamp_left -= delta
	var bright := move_toward(_bright, 1.0 if _lamp_left > 0.0 else 0.0, delta / 0.25)
	if bright == _bright and bright == 0.0 and not _light.enabled:
		return
	_bright = bright
	_light.enabled = _bright > 0.0
	_light.energy = 0.95 * _bright
	queue_redraw()


## 鎖在扶手頂端的防水燈：弧形的罩子、一圈護網，亮起來時裡面是暖的。
func _draw() -> void:
	draw_line(Vector2(0.0, 6.0), Vector2(0.0, 1.5), Color(0.16, 0.18, 0.23), 1.6)
	draw_circle(Vector2(0.0, -1.0), 3.0, Color(0.2, 0.22, 0.28).lerp(LightKit.glow(LAMP_COLOR, 1.25), _bright))
	draw_line(Vector2(0.0, -4.0), Vector2(0.0, 2.0), Color(0.1, 0.11, 0.15), 0.5)
	draw_arc(Vector2(0.0, -2.6), 2.9, 0.35, PI - 0.35, 8, Color(0.1, 0.11, 0.15), 0.5)
	draw_arc(Vector2(0.0, -1.0), 3.3, PI, TAU, 10, Color(0.3, 0.33, 0.4), 1.1)
