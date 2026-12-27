class_name MeleeMark
extends Node2D
## 近戰武器在身上留下的傷口（NE-679）：cut 一道長的切口、dots 兩個小的刺口、welt 一條彎的鞭痕；
## through 是長的切口，碎屑再從背後噴出去；dust 不留傷口，只有錘下去往兩邊擠出來的灰。武器資料的 mark 決定用哪一種。
## 布料裂開、兩邊翻起來、裡面暗紅；血從傷口滲出來、往下流兩三道、在衣服上暈開，走動時滴在地上，大約兩秒走完，之後一直留著。
## 護甲和機器是裂開的外殼，流的是 Spatter 說的油；只有會燒的武器（資料的 mark_hot）砍金屬，邊才燒紅一下。設定關掉血就只剩裂口。
## 傷口的每個點記在自己那根骨頭上，身體彎的時候跟著彎；和身體用同一種打光、同一層，前面的手和槍會擋住它。臉上不畫。

const KINDS: PackedStringArray = ["cut", "dots", "welt", "through", "dust"]
## 每種傷口多長、張開多寬（半寬）、中間往旁邊彎幾像素、流多少。
const SHAPES := {
	"cut": {"long": 11.0, "half": 0.95, "bow": 0.7, "flow": 1.0},
	"through": {"long": 14.0, "half": 0.85, "bow": 0.4, "flow": 1.1},
	"dots": {"long": 3.4, "half": 0.5, "bow": 0.0, "flow": 0.7},
	"welt": {"long": 12.0, "half": 0.5, "bow": 1.8, "flow": 0.4},
}
## 傷口不開在這些地方：臉上不畫，頭盔和手太小放不下。
const SWEPT_PAST: Array[String] = ["head", "neck", "hand", "foot"]
const SHORTEST := 3.0
const BEHIND := 5.0  ## 上半身的傷口最多過胸口中線幾像素：再過去是背包和氣瓶
## 找位置時順著刀往前後試幾像素、上下試幾像素。
const DEPTHS: Array[float] = [0.0, 4.0, -4.0, 8.0, -8.0, 12.0, -12.0]
const RISES: Array[float] = [0.0, -4.0, 4.0, 9.0]
const MOST := 10  ## 全場最多幾處，超過就收掉最舊的
const BODY_DEPTH := 44.0  ## 找背後的出口時最多往前走幾像素
const STEPS := 9
const SLIM := 0.085  ## 半寬最多是長度的幾成：短的傷口也要細，不然像嘴巴
## 時間（秒）：裂開、裡面濕掉、開始往下流、流到底、衣服暈開、乾掉。
const OPEN := 0.1
const WET := Vector2(0.12, 0.6)
const RUN_FROM := 0.55
const RUN_APART := 0.28
const RUN_TIME := 1.1
const SOAK := Vector2(0.6, 2.4)
const DRY := Vector2(5.0, 12.0)
const SETTLED := 12.5
const RUN_LONG := 20.0
const RUN_STEP := 2.5
## 第幾道血要流多兇才有。
const RUN_NEEDS: Array[float] = [0.0, 0.55, 0.95]
## 滴在地上：走幾像素滴一滴（流得少、流得多），站著不動也當成走這麼快，滴幾秒。
const DRIP_EVERY := Vector2(30.0, 12.0)
const DRIP_STILL := 9.0
const DRIP_FROM := 1.7
const DRIP_FOR := 9.0
const HOT_TIME := 0.9
const HOT := Color(1.3, 0.46, 0.13)
const COOL := Color(0.42, 0.05, 0.03)

static var _alive: Array[MeleeMark] = []

var _enemy: Enemy
var _bone: StringName
var _shape: Dictionary
var _metal := false
var _bare := false
var _hot := false
var _cloth := Color.GRAY
var _fluid: Dictionary = {}
## 每一道：{ends: 三個點、runs: 往下流的路（每條一串點）}；點是 [骨頭, 在那根骨頭上的座標]。
var _slits: Array[Dictionary] = []
var _soak: Array = []
var _soak_middle: Array = []
var _rough := PackedFloat32Array()
var _planned := false
var _still := false  ## 整個傷口都在同一根骨頭上：畫好之後不用每一格重畫
var _time := 0.0
var _flow := 0.0
var _bled := true
var _walked := 0.0
var _last_x := 0.0
var _ember: Node2D


## at 是碰到身體的點，along 是傷口的方向（刀怎麼揮），travel 是揮過去的方向；surface 是打在什麼材質上。
static func leave(kind: String, enemy: Enemy, at: Vector2, along: Vector2, travel: Vector2, surface: StringName, color: Color, cloth: Color, hot := false) -> void:
	var body: Array[PackedVector2Array] = enemy.edges()
	match kind:
		"through":
			var exit := at + travel * reach(body, at, travel, BODY_DEPTH)
			HitFeedback.spill(surface, exit, travel, 5, cloth)
			if HitFeedback.throws_sparks(surface):
				Fx.sparks(exit, color, 2, 300.0, 0.18, travel, 0.5, 120.0)
		"dust":
			for side: float in [-1.0, 1.0]:
				HitFeedback.spill(surface, at, travel.orthogonal() * side - travel * 0.35, 2, cloth)
			return
	if enemy.rig == null or enemy.hurtbox.outline == null:
		return
	var struck := enemy.hurtbox.outline.bone_at(at)
	var core := enemy._center()
	if enemy.rig.has_bone(&"chest") and enemy.rig.has_bone(&"head"):  # 上半身的骨頭從腰開始、頭從脖子開始：胸口在中間
		core = enemy.rig.bone(&"chest").global_position.lerp(enemy.rig.bone(&"head").global_position, 0.5)
	var upper := _too_small(struck) or String(struck).begins_with("arm") or struck == &"chest"
	if upper:  # 砍到上半身：留在刀接著掃過的胸口或手臂，高度跟著碰到的地方，但不到頭上
		at = Vector2(core.x, clampf(at.y, core.y - 4.0, core.y + 5.0))
	var place := _find_room(enemy.hurtbox.outline.faces(), at, along.normalized(), travel, float(SHAPES[kind]["long"]), 0.0 if upper else INF)
	if place.is_empty() or not enemy.rig.has_bone(place["bone"]):
		return
	var bone: StringName = place["bone"]
	if bone != struck:
		surface = HitSurface.on_bone(enemy, bone)
	at = place["at"]
	var mark := MeleeMark.new()
	mark._enemy = enemy
	mark._bone = bone
	mark._shape = SHAPES[kind]
	mark._metal = surface != HitFeedback.CLOTH and surface != &"flesh"
	mark._bare = surface == &"flesh"
	mark._hot = hot and mark._metal
	mark._cloth = enemy.hurtbox.outline.skin_at(at, bone).get("color", cloth)
	mark._fluid = Spatter.leaks(enemy, bone, surface)
	for i in 48:
		mark._rough.append(randf_range(-1.0, 1.0))
	mark._cut(kind, place)
	var host := enemy.rig.bone(bone)
	mark.z_index = place["layer"]
	host.add_child(mark)
	enemy.rig.bind_attachment(mark)
	mark._settle()
	_alive = _alive.filter(func(old: Variant) -> bool: return is_instance_valid(old) and not (old as Node).is_queued_for_deletion())
	_alive.append(mark)
	if _alive.size() > MOST:
		var oldest: MeleeMark = _alive.pop_front()
		if is_instance_valid(oldest._enemy) and oldest._enemy.rig != null:
			oldest._enemy.rig.unbind_attachment(oldest)
		oldest.queue_free()


## 從 at 沿著 dir 走，走到身體外面為止有多遠。
static func reach(body: Array[PackedVector2Array], at: Vector2, dir: Vector2, most: float) -> float:
	var inside := 0.0
	var step := 1.0
	while step <= most:
		if _inside(body, at + dir * step):
			inside = step
		elif step - inside > 3.0:
			break
		step += 1.0
	return inside


static func _inside(body: Array[PackedVector2Array], point: Vector2) -> bool:
	return body.any(func(shape: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(point, shape))


## 傷口開在哪裡：刀掃過的路上，畫在最前面、放得下這道傷口、下面又有地方流血的那一片。先碰到的常是手臂或背包邊緣，胸口又被前手擋住，
## 照碰到的那一點畫就看不見。回傳 {bone, layer, at, way, back, ahead}；放不下最短的一道是空的。
static func _find_room(faces: Array[Dictionary], at: Vector2, along: Vector2, travel: Vector2, long: float, deepest: float) -> Dictionary:
	var best := {}
	var score := -INF
	for way: Vector2 in [along, (along + travel).normalized()]:
		for deep in DEPTHS:
			if deep > deepest:  # 不到背後去：那裡是背包和氣瓶
				continue
			for rise in RISES:
				var point := at + travel * deep + Vector2(0.0, rise)
				var top := _on_top(faces, point)
				if top < 0 or _too_small(faces[top]["bone"]):
					continue
				var back := _room(faces, top, point, -way, long * 0.5)
				var ahead := _room(faces, top, point, way, minf(long - back, (deepest + BEHIND - deep) / maxf(way.dot(travel), 0.2)))
				if back + ahead < SHORTEST:
					continue
				var below := 0.0
				while below < RUN_LONG * 0.6 and _on_top(faces, point + Vector2(0.0, below + 2.0)) >= 0:
					below += 2.0
				var bone := String(faces[top]["bone"])
				var suits := 4.0 if bone == "arm_front_upper" else -6.0 if bone.ends_with("_lower") else 0.0  # 上臂一直看得到；前臂和小腿太細，血沒地方流
				var worth := minf(back + ahead, 9.0) + suits + below * 0.4 - 0.3 * (absf(deep) + absf(rise))
				if worth > score + 0.01:
					score = worth
					best = {"bone": faces[top]["bone"], "layer": faces[top]["layer"], "at": point, "way": way, "back": back, "ahead": ahead}
	return best


static func _too_small(bone: StringName) -> bool:
	return SWEPT_PAST.any(func(start: String) -> bool: return String(bone).begins_with(start))


## 這一點上畫在最前面的是第幾片，沒有是 -1。
static func _on_top(faces: Array[Dictionary], point: Vector2) -> int:
	for i in faces.size():
		if (faces[i]["box"] as Rect2).has_point(point) and _inside(faces[i]["shapes"], point):
			return i
	return -1


## 從 point 往 way 走多遠還在同一片上、沒有被別片擋住。
static func _room(faces: Array[Dictionary], top: int, point: Vector2, way: Vector2, most: float) -> float:
	var far := 0.0
	while far + 1.5 <= most and _on_top(faces, point + way * (far + 1.5)) == top:
		far += 1.5
	return far


## 決定傷口的形狀：照揮刀的方向，不超出那一片。
func _cut(kind: String, place: Dictionary) -> void:
	var at: Vector2 = place["at"]
	var way: Vector2 = place["way"]
	if kind == "dots":
		var long: float = _shape["long"]
		for middle: Vector2 in [at - way * 0.3 + way.orthogonal() * 1.9, at + way * 0.5 - way.orthogonal() * 1.9]:
			var slant := way.orthogonal().rotated(0.35 + 0.3 * _rough[_slits.size()])
			_add(middle - slant * long * 0.5, middle + slant * long * 0.5)
	else:
		_add(at - way * float(place["back"]), at + way * float(place["ahead"]))


func _add(from: Vector2, to: Vector2) -> void:
	var middle := (from + to) * 0.5 + from.direction_to(to).orthogonal() * float(_shape["bow"])
	var wide := minf(float(_shape["half"]), from.distance_to(to) * SLIM) * (0.65 if _metal else 1.0)
	_slits.append({"half": wide, "ends": [_bound(from), _bound(middle), _bound(to)], "runs": []})


## 血要往哪裡流：挨打的晃動過了才決定，不然手一抬，血痕就跟傷口錯開。手腳上只流在同一段，關節一彎才不會滑到外面；軀幹整塊都可以。
func _plan_flow() -> void:
	_planned = true
	var limb: Array[Dictionary] = []
	var on_body := _limb(_bone) == "body"
	for face in _enemy.hurtbox.outline.faces():
		if face["bone"] == _bone or (on_body and _limb(face["bone"]) == "body"):
			limb.append(face)
	for slit in _slits:
		var ends: Array = slit["ends"]
		var from := _place(ends[0])
		var to := _place(ends[2])
		var starts: Array[float] = [0.78, 0.14, 0.46]
		for i in clampi(int(from.distance_to(to) / 1.8), 1, starts.size()):
			slit["runs"].append(_run(limb, _curve(from, _place(ends[1]), to, clampf(starts[i] + _rough[i] * 0.06, 0.1, 0.92)), i * 7))
	_plan_soak(limb)
	_still = true
	for slit in _slits:
		for line: Array in slit["runs"]:
			_still = _still and line.all(func(point: Array) -> bool: return point[0] == get_parent())


## 一道血走的路：直直往下；流到手臂或衣服的邊，就沿著邊往低的那一頭流，再沒有路就停在那裡滴。
func _run(limb: Array[Dictionary], at: Vector2, pick: int) -> Array:
	var line := [_bound(at)]
	var turns: Array[float] = [0.0, 0.5, -0.5, 1.0, -1.0, 1.35, -1.35]
	for step in int(RUN_LONG / RUN_STEP):
		var way := Vector2(_rough[(pick + step / 2) % 48] * 0.35, 1.0).normalized()
		var top := -1
		for turn in turns:
			top = _on_top(limb, at + way.rotated(turn) * (RUN_STEP + 0.6))
			if top >= 0:
				at += way.rotated(turn) * RUN_STEP
				if turn != 0.0:
					turns = [0.0, turn, turn * 1.3]  # 選了一頭就不再回頭
				break
		if top < 0:
			break
		line.append(_bound(at, limb[top]["bone"]))
	return line


## 衣服會濕掉的那一塊：繞著傷口、往下多一點，不超出那隻手腳或軀幹。
func _plan_soak(limb: Array[Dictionary]) -> void:
	var from := _place(_slits[0]["ends"][0])
	var to := _place(_slits[-1]["ends"][2])
	var middle := (from + to) * 0.5 + Vector2(0.0, 0.6)
	var along := (to - from) * 0.42
	_soak_middle = _bound(middle)
	for i in 18:
		var way := Vector2.from_angle(TAU * i / 18.0)
		var out := along * way.x + Vector2(way.x * 1.6, way.y * (4.6 if way.y > 0.0 else 2.0)) * (1.0 + 0.28 * _rough[i + 20])
		var far := 0.0
		while far < 1.0 and _on_top(limb, middle + out * (far + 0.12)) >= 0:
			far += 0.12
		_soak.append(_bound(middle + out * minf(far, 1.0)))


static func _limb(bone: StringName) -> String:
	var name := String(bone).trim_suffix("_upper").trim_suffix("_lower").replace("hand", "arm").replace("foot", "leg")
	return name if name.begins_with("arm") or name.begins_with("leg") else "body"


## 世界座標的點記到骨頭上：沒說是哪一根就是傷口自己那根。
func _bound(point: Vector2, on: StringName = &"") -> Array:
	var bone := _enemy.rig.bone(on if on != &"" else _bone)
	return [bone, bone.global_transform.affine_inverse() * point]


static func _place(point: Array) -> Vector2:
	return (point[0] as Node2D).global_transform * (point[1] as Vector2)


func _here(point: Array) -> Vector2:
	return point[1] if point[0] == get_parent() else get_parent().global_transform.affine_inverse() * _place(point)


func _settle() -> void:
	_last_x = _enemy.global_position.x
	_flow = _wanted_flow()
	_bled = _bleeds()
	if _hot:
		_ember = Node2D.new()
		_ember.material = LightKit.emissive_material()
		_ember.draw.connect(_draw_ember)
		add_child(_ember)


## 流得多兇：血量愈低、身上傷口愈多就愈兇。
func _wanted_flow() -> float:
	var others := -1
	for mark in _alive:
		others += 1 if is_instance_valid(mark) and mark._enemy == _enemy else 0
	return clampf(0.65 + 0.5 * (1.0 - _enemy.health.ratio()) + 0.12 * maxi(others, 0), 0.65, 1.3) * float(_shape["flow"])


func _bleeds() -> bool:
	return not _fluid.is_empty() and (not _fluid.get("gore", false) or Settings.get_blood())


func _process(delta: float) -> void:
	_time += delta
	if not _planned and _time > RUN_FROM:
		_plan_flow()
	var bleeds := _bleeds()
	var flow := move_toward(_flow, _wanted_flow(), delta * 0.6)
	if _time < SETTLED or not _still or flow != _flow or bleeds != _bled:
		queue_redraw()
	_flow = flow
	_bled = bleeds
	if _ember != null:
		_ember.queue_redraw()
		_ember.visible = _time < HOT_TIME
	var x := _enemy.global_position.x
	if bleeds and _time > DRIP_FROM and _time < DRIP_FROM + DRIP_FOR and not _enemy.is_dying():
		_walked += absf(x - _last_x) + DRIP_STILL * delta
		if _walked > lerpf(DRIP_EVERY.x, DRIP_EVERY.y, clampf(_flow, 0.0, 1.0)):
			_walked = 0.0
			Fx.spatter().drip(_lowest(), Vector2((x - _last_x) / maxf(delta, 0.001) * 0.5, 0.0), _fluid)
	_last_x = x


## 流得最低的那一點：血從那裡滴下去。
func _lowest() -> Vector2:
	if not _planned:
		return global_position
	var run: Array = _slits[0]["runs"][0]
	return _place(run[roundi((run.size() - 1) * minf(_flow, 1.0))])


func _draw() -> void:
	var wet := 1.0 - smoothstep(DRY.x, DRY.y, _time)
	if _planned and _bled and not _metal and not _bare:
		_draw_soak()
	for i in _slits.size():
		var ends: Array = _slits[i]["ends"]
		var a := _here(ends[0])
		var b := _here(ends[1])
		var c := _here(ends[2])
		if _bled:
			_draw_runs(_slits[i]["runs"], wet)
		var gap: float = float(_slits[i]["half"]) * ease(clampf(_time / OPEN, 0.0, 1.0), 0.5)
		var edges := _edges(a, b, c, gap, i * 11)
		_draw_lips(edges, gap, i * 11)
		_fill(edges[0] + _turned(edges[1]), _cloth.darkened(0.8) if not _bled else _dark(_fluid["dry"], 0.4))
		if _bled:
			_draw_inside(edges, _slits[i]["half"], wet)
		elif not _metal:
			_draw_lining(edges, i * 11)


## 裂口的上緣和下緣：兩頭尖、中間寬，邊是毛的。
func _edges(a: Vector2, b: Vector2, c: Vector2, half: float, pick: int) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
	var side := a.direction_to(c).orthogonal()
	if side.dot(_down()) > 0.0:
		side = -side
	for i in STEPS:
		var t := float(i) / (STEPS - 1)
		var wide := half * pow(sin(PI * t), 0.65)
		for edge in 2:
			var jag := 1.0 + (0.55 if _metal else 0.25) * _rough[(pick + i * 2 + edge) % 48]
			result[edge].append(_curve(a, b, c, t) + side * wide * jag * (1.0 if edge == 0 else -1.0))
	return result


## 翻起來的邊。布：幾片小三角往外翻，上面那邊看到背光的裡層，下面那邊接到光；金屬：露出底下的亮邊，兩頭再裂出去一小條。
func _draw_lips(edges: Array[PackedVector2Array], half: float, pick: int) -> void:
	var rim := _cloth.lightened(0.45) if _metal else _cloth.lightened(0.22)
	for edge in 2:
		var line := edges[edge]
		var out := (line[STEPS / 2] - edges[1 - edge][STEPS / 2]).normalized()
		var lip := PackedVector2Array()
		for i in STEPS:
			var t := float(i) / (STEPS - 1)
			var turned := 0.35 if _metal else 0.55 + (0.75 * maxf(0.0, _rough[(pick + i * 3 + edge * 5) % 48]) if i % 2 == edge else 0.0)
			lip.append(line[i] + out * turned * half * 1.15 * sin(PI * t))
		if not _metal:
			_fill(_moved(line, out * 0.1 + _down() * 0.45) + _turned(_moved(lip, _down() * 0.5)), Color(0.0, 0.0, 0.0, 0.4))
		_fill(line + _turned(lip), _cloth.darkened(0.42) if edge == 0 else rim)
		draw_polyline(lip.slice(1, STEPS - 1), Color(rim if edge == 0 else _cloth.darkened(0.6), 0.9), 0.22, true)
	if _metal:
		for end: int in [0, STEPS - 1]:
			var way := (edges[0][end] - edges[0][STEPS / 2]).normalized().rotated(0.5 * signf(_rough[pick + end]))
			draw_line(edges[0][end], edges[0][end] + way * (1.6 + _rough[pick + 1] * 0.5), Color(0.03, 0.03, 0.035, 0.9), 0.3, true)


## 不流血時裡面是衣服的裡層：下半接到一點光，幾根斷掉的線從上緣垂下來。
func _draw_lining(edges: Array[PackedVector2Array], pick: int) -> void:
	var lining := PackedVector2Array()
	for i in STEPS:
		lining.append(edges[1][i].lerp(edges[0][i], 0.45 + 0.15 * _rough[(pick + i) % 48]))
	_fill(edges[1] + _turned(lining), _cloth.darkened(0.62))
	for i: int in [2, 4, 5]:
		draw_line(edges[0][i], edges[0][i].lerp(edges[1][i], 0.65 + 0.2 * _rough[pick + i]) + _down() * 0.3, _cloth.darkened(0.25), 0.2, true)


## 裡面濕掉：血先積在下緣，鼓起來再往下流。
func _draw_inside(edges: Array[PackedVector2Array], half: float, wet: float) -> void:
	var full := smoothstep(WET.x, WET.y, _time)
	if full <= 0.0:
		return
	var color := _dark((_fluid["dry"] as Color).lerp(_fluid["color"], wet), 0.62)
	var pool := PackedVector2Array()
	for i in STEPS:
		pool.append(edges[1][i].lerp(edges[0][i], 0.62 * full))
	_fill(edges[1] + _turned(pool), color)
	for i: int in [2, 4, 6]:
		var swell := 0.55 * full * half * (0.8 + 0.3 * _rough[i])
		draw_circle(edges[1][i] + _down() * swell * 0.3, swell, color, true, -1.0, true)
	if wet > 0.05:
		draw_line(edges[1][3].lerp(edges[0][3], 0.25), edges[1][5].lerp(edges[0][5], 0.3), Color(_fluid["shine"] as Color, 0.7 * wet * full), 0.25, true)


## 往下流的兩三道：一道比一道晚，走走停停，最下面是一滴。
func _draw_runs(runs: Array, wet: float) -> void:
	var color := _dark((_fluid["dry"] as Color).lerp(_fluid["color"], wet), 0.52)
	for i in runs.size():
		var strong := smoothstep(RUN_NEEDS[i], RUN_NEEDS[i] + 0.15, _flow) if i > 0 else 1.0
		var gone := clampf((_time - RUN_FROM - RUN_APART * i) / RUN_TIME, 0.0, 1.0)
		gone = (1.0 - (1.0 - gone) * (1.0 - gone)) + 0.05 * sin(gone * TAU * 2.0) * (1.0 - gone)
		var path: Array = runs[i]
		var far := (path.size() - 1) * minf(1.0, gone * strong * _flow * (1.0 - 0.22 * i))
		if far < 0.15:
			continue
		var line := PackedVector2Array()
		for k in int(far) + 1:
			line.append(_here(path[k]))
		var next := mini(int(far) + 1, path.size() - 1)
		line.append(_here(path[int(far)]).lerp(_here(path[next]), fposmod(far, 1.0)) if fposmod(far, 1.0) > 0.01 else line[-1] + _down() * 0.05)
		var thick := 0.34 - 0.06 * i
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for k in line.size():
			var side := _down().orthogonal() * thick * lerpf(1.0, 0.5, float(k) / line.size()) * (1.0 + 0.35 * _rough[(k * 5 + i * 9) % 48])
			left.append(line[k] + side)
			right.append(line[k] - side)
		_fill(left + _turned(right), color)
		draw_circle(line[-1], thick * 1.15, color, true, -1.0, true)
		if wet > 0.05:
			draw_circle(line[-1] - _down() * 0.15 - _down().orthogonal() * 0.12, thick * 0.35, Color(_fluid["shine"] as Color, 0.75 * wet), true, -1.0, true)


## 衣服暈開：外圈淡、裡圈深，慢慢長大。
func _draw_soak() -> void:
	var grown := smoothstep(SOAK.x, SOAK.y, _time) * clampf(0.45 + 0.6 * _flow, 0.0, 1.0)
	if grown < 0.05:
		return
	var middle := _here(_soak_middle)
	var color := _dark(_fluid["dry"], 0.75).lerp(_dark(_cloth, 0.3), 0.3)
	for ring: Array in [[1.0, 0.55], [0.8, 0.5]]:
		var shape := PackedVector2Array()
		for i in _soak.size():
			shape.append(middle.lerp(_here(_soak[i]), grown * float(ring[0]) * (1.0 + (0.1 * _rough[i + 3] if float(ring[0]) < 1.0 else 0.0))))
		_fill(shape, Color(color, float(ring[1])))


## 傷口裡的血比飛出去的那幾滴暗得多：厚、又背光。
static func _dark(color: Color, by: float) -> Color:
	return Color(color.r * by, color.g * by, color.b * by, 1.0)


## 剛切開的金屬邊是燙的，很快變暗；細細的，斷成幾截，不是一圈亮框。
func _draw_ember() -> void:
	var heat := clampf(1.0 - _time / HOT_TIME, 0.0, 1.0)
	for i in _slits.size():
		var ends: Array = _slits[i]["ends"]
		for line in _edges(_here(ends[0]), _here(ends[1]), _here(ends[2]), _slits[i]["half"], i * 11):
			for k in line.size() - 1:
				if _rough[(k * 3 + i * 7) % 48] > 0.0:
					_ember.draw_line(line[k], line[k + 1], Color(COOL.lerp(HOT, heat * heat), minf(1.0, heat * 2.5)), 0.12 + 0.1 * heat, true)


## 這根骨頭上「往下」是哪邊。
func _down() -> Vector2:
	return (get_parent() as Node2D).global_transform.affine_inverse().basis_xform(Vector2.DOWN).normalized()


static func _curve(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


static func _turned(line: PackedVector2Array) -> PackedVector2Array:
	var back := line.duplicate()
	back.reverse()
	return back


static func _moved(line: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	return Transform2D(0.0, by) * line


func _fill(points: PackedVector2Array, color: Color) -> void:
	var colors: PackedColorArray = [color]
	if not Geometry2D.triangulate_polygon(points).is_empty():
		draw_polygon(points, colors)


## 診斷：裂口現在的外框（世界座標）。
func opening() -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for i in _slits.size():
		var ends: Array = _slits[i]["ends"]
		var edges := _edges(_here(ends[0]), _here(ends[1]), _here(ends[2]), _slits[i]["half"], i * 11)
		result.append((get_parent() as Node2D).global_transform * (edges[0] + edges[1]))
	return result
