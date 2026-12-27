class_name FactoryArms
extends Node2D
## 舊廠天花板上的機械臂（NE-638）：前後兩排掛在天花板的軌道上，平常收著，檢驗頭跟著走過去的人轉，聽到槍聲會縮一下。
## 進場短片照秒數推它（show_at）：先全部垂著，燈亮到哪裡就醒到哪裡，然後一起轉頭掃描她，掃完一起低頭。
## 資料：{span [欄, 欄] 從哪裡掛到哪裡, step 隔幾欄一支, rail 軌道在第幾列, ceiling 天花板在第幾列（軌道從那裡吊下來）, wake [秒, 秒] 燈從左亮到右, look 一起轉頭,
##   scan [秒, 秒] 掃描, bow 一起低頭, near [秒, 秒] 離她最近的一支湊過來看, hunters 還會抓人的那幾支（FactoryHunter）}

const ART := "res://art/environment/scene_props/film/factory_arm.png"
const TILE := 16.0
const PIXELS := 5.0
## 每件在圖上的位置與關節（遊戲單位）。
const PARTS := {
	"slide": [Rect2(0, 0, 29, 15), Vector2(14, 9)],
	"upper": [Rect2(36, 0, 15, 50), Vector2(42, 6)],
	"fore": [Rect2(57, 0, 12, 44), Vector2(62, 5)],
	"head": [Rect2(75, 0, 18, 27), Vector2(84, 4)],
}
const UPPER := 38.0
const FORE := 34.0
const LENS := 14.0
const NEAR_SIZE := 1.25
const FAR_SIZE := 0.92                              ## 後排比較遠
const FAR_TINT := Color(0.5, 0.52, 0.56)
const LAMP_GAP := 26.0                              ## 離燈多近就不掛
const BAY := 6                                     ## 幾支一組，畫面外的整組不算
const LIMP := Vector3(0.05, -0.04, 0.12)
const TUCKED := Vector3(-1.15, 1.25, 0.1)           ## 底下是高架走道，收高一點不擋人
const LOOSE := Vector3(-0.34, 0.4, 0.1)             ## 底下是空的，垂得低一點，走在地上也看得到頭
const HEADROOM := 10                                ## 軌道到地面少於幾列就算高架走道
const HANGER := 88.0                                ## 軌道隔多遠一根吊桿
const SLIDE := 46.0                                 ## 沿軌道每秒滑多遠
const STIFF := 70.0                                 ## 關節多有力
const DAMP := 9.5
const REACH := 190.0                                ## 平常多近才會看她
const HEAR := 420.0
const IDLE_EYE := Color(1.0, 0.62, 0.24)
const SCAN_EYE := Color(0.78, 0.95, 1.0)
const LAMP_FADE := 0.7
const BEAMS := 5
const REST_TINT := Color(0.44, 0.45, 0.5)            ## 有會抓人的手臂時，其他的停著、關燈、暗下來
const AWAY := 470.0                                 ## 短片演完，多的手臂在畫面外直接拿掉
const HOIST := Vector2(-70.0, 46.0)                 ## 在畫面裡的收進天花板：收到多高、每秒多快
const FACE := 34.0                                  ## 她的臉離腳底多高

var _spec: Dictionary
var _arms: Array[Dictionary] = []
var _bays: Array[Dictionary] = []
var _lamps: Array[Lamp] = []
var _texture: Texture2D
var _filming := false
## 這一關還有會抓人的手臂：其他的是擺設。
var _retired := false
var _time := 0.0
var _beam: Node2D
var _light: PointLight2D


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "arms 要是物件"
	for key: String in ["span", "wake", "scan", "near"]:
		if not raw.get(key) is Array or not AreaFilm._numbers(raw[key], 2) or raw[key][0] >= raw[key][1]:
			return "arms 的 %s 要是由小到大的兩個數字" % key
	for key: String in ["step", "rail", "ceiling", "look", "bow"]:
		if not raw.get(key) is float or float(raw[key]) <= 0.0:
			return "arms 要有 %s（大於 0 的數字）" % key
	for i in (raw.get("hunters", []) as Array).size():
		var wrong := FactoryHunter.problem_in(raw["hunters"][i])
		if wrong != "":
			return "arms 的 hunters 第 %d 支 %s" % [i + 1, wrong]
	return ""


## 這一關只有一組；短片和平常用的是同一組。
static func install(level: Level, spec: Dictionary) -> FactoryArms:
	var there := level.get_node_or_null(^"FactoryArms") as FactoryArms
	if there != null:
		return there
	var arms := FactoryArms.new()
	arms.name = "FactoryArms"
	arms._spec = spec
	for node in level.find_children("*", "Lamp", true, false):
		arms._lamps.append(node as Lamp)
	level.add_child(arms)
	return arms


func _ready() -> void:
	z_as_relative = false
	z_index = WorldLayers.PROPS   # 比窗和柱子晚加進關卡，所以在它們前面
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_texture = LitTextures.load_texture(ART)
	_retired = not (_spec.get("hunters", []) as Array).is_empty()
	var top := float(_spec["rail"]) * TILE
	for row: float in [FAR_SIZE, NEAR_SIZE]:   # 後排整排先畫，燈才不會透過前排亮出來
		var arms: Array[Dictionary] = []
		var x := float(_spec["span"][0]) + (float(_spec["step"]) * 0.5 if row == FAR_SIZE else 0.0)
		while x <= float(_spec["span"][1]):
			var at := Vector2(x * TILE, top + (6.0 if row == FAR_SIZE else 0.0))
			x += float(_spec["step"])
			if row == FAR_SIZE or not _lamps.any(func(lamp: Lamp) -> bool: return absf(lamp.position.x - at.x) < LAMP_GAP):
				arms.append({"at": at, "size": row, "home": at.x, "calm": TUCKED if _walkway_below(at) else LOOSE, "pose": TUCKED, "speed": Vector3.ZERO, "eye": 0.35, "own": sin(at.x * 7.3) * 0.5 + 0.5, "spare": _retired and arms.size() % 2 == 1, "gone": false, "top": at.y, "tint": REST_TINT if _retired else Color.WHITE})
		_arms.append_array(arms)
		var first := _bays.size()
		for i in range(0, arms.size(), BAY):
			_add_bay(arms.slice(i, i + BAY))
		_bays[first]["left"] = float(_spec["span"][0]) * TILE - 36.0   # 軌道從頭到尾，不停在最後一支手臂
		_bays[-1]["right"] = float(_spec["span"][1]) * TILE + 36.0
	_beam = Node2D.new()
	_beam.z_as_relative = false
	_beam.z_index = WorldLayers.ABOVE_CHARACTERS
	_beam.material = LightKit.additive_emissive_material()
	_beam.draw.connect(_draw_beams)
	add_child(_beam)
	_light = LightKit.create_point_light(SCAN_EYE, 90.0, 0.0, false, false)
	add_child(_light)
	for spec: Dictionary in _spec.get("hunters", []):
		var hunter := FactoryHunter.new()
		hunter.setup(get_parent() as Level, spec, float(_spec["rail"]))
		add_child(hunter)
	EventBus.player_shot.connect(_flinch)
	rest()


func is_filming() -> bool:
	return _filming


func _walkway_below(at: Vector2) -> bool:
	var layout := (get_parent() as Level)._layout
	var row := int(at.y / TILE) + 1
	return layout.floor_below(int(at.x / TILE), row) < (row + HEADROOM) * TILE


func _add_bay(arms: Array[Dictionary]) -> void:
	var left := INF
	var right := -INF
	for arm in arms:
		left = minf(left, arm["at"].x)
		right = maxf(right, arm["at"].x)
	var body := Node2D.new()
	var eyes := Node2D.new()
	eyes.material = LightKit.additive_emissive_material()
	var screen := VisibleOnScreenNotifier2D.new()
	screen.rect = Rect2(left - 90.0, float(_spec["rail"]) * TILE - 4.0, right - left + 180.0, 150.0)
	for node: Node in [body, eyes, screen]:
		add_child(node)
	var bay := {"arms": arms, "body": body, "eyes": eyes, "screen": screen, "left": left - 36.0, "right": right + 36.0}
	body.draw.connect(_draw_bay.bind(bay))
	eyes.draw.connect(_draw_eyes.bind(bay))
	_bays.append(bay)


func _player() -> Node2D:
	return get_tree().get_first_node_in_group(&"player") as Node2D


## 平常的樣子：手臂收著、燈全亮。
func rest() -> void:
	_filming = false
	for lamp in _lamps:
		if is_instance_valid(lamp):
			lamp.dimmer = 1.0
	_light.energy = 0.0
	_beam.visible = false
	_clear_spares()


## 多的手臂只在短片裡：看不到的直接拿掉，看得到的慢慢收進天花板。
func _clear_spares() -> void:
	var player := _player()
	for arm in _arms:
		arm["gone"] = arm["gone"] or arm["spare"] and (player == null or absf(arm["home"] - player.global_position.x) > AWAY)


func show_at(time: float, delta: float) -> void:
	if not _filming:
		_filming = true
		_beam.visible = true
		for arm in _arms:
			arm["pose"] = LIMP * (0.6 + float(arm["own"]) * 0.8)
			arm["gone"] = false
			arm["at"].y = arm["top"]
			arm["tint"] = Color.WHITE
	_time = time
	for lamp in _lamps:
		lamp.dimmer = smoothstep(0.0, LAMP_FADE, time - _wakes(lamp.position.x))
	for bay in _bays:
		_move(bay, delta)
	_light.energy = 0.45 * _scanning()
	var player := _player()
	if player != null:
		_light.position = player.global_position - Vector2(0.0, _scan_height())
	_beam.queue_redraw()


## 那個位置的燈第幾秒亮。
func _wakes(x: float) -> float:
	return remap(x, float(_spec["span"][0]) * TILE, float(_spec["span"][1]) * TILE, float(_spec["wake"][0]), float(_spec["wake"][1]))


func _scanning() -> float:
	var scan: Array = _spec["scan"]
	return smoothstep(0.0, 0.15, _time - float(scan[0])) * (1.0 - smoothstep(0.0, 0.12, _time - float(scan[1])))


## 掃描的光現在照到離腳底多高：從腳掃到頭，再掃下來。
func _scan_height() -> float:
	var scan: Array = _spec["scan"]
	return 4.0 + 40.0 * sin(clampf(inverse_lerp(float(scan[0]), float(scan[1]), _time), 0.0, 1.0) * PI)


func _physics_process(delta: float) -> void:
	if _filming:
		return
	for bay in _bays:
		if (bay["screen"] as VisibleOnScreenNotifier2D).is_on_screen():
			_move(bay, delta)


func _move(bay: Dictionary, delta: float) -> void:
	var player := _player()
	var step := minf(delta, 1.0 / 30.0)
	if _retired and not _filming:
		_clear_spares()
		for arm: Dictionary in bay["arms"]:
			if arm["spare"] and not arm["gone"]:
				arm["at"].y = move_toward(arm["at"].y, HOIST.x, HOIST.y * step)
				arm["gone"] = arm["at"].y == HOIST.x
	for arm: Dictionary in bay["arms"]:
		var rail_x: float = arm["home"]
		if _filming and player != null and _time > float(_spec["near"][0]) and _time < float(_spec["near"][1]) and arm == _closest(player.global_position.x):
			rail_x = player.global_position.x + 34.0   # 沿著軌道滑到她面前
		arm["slide"] = move_toward(float(arm.get("slide", 0.0)), clampf((rail_x - arm["at"].x) * 3.0, -SLIDE, SLIDE), 160.0 * step)
		arm["at"].x += float(arm["slide"]) * step
		var goal := _film_pose(arm, player) if _filming else _idle_pose(arm, player)
		var pose: Vector3 = arm["pose"]
		var speed: Vector3 = arm["speed"]
		speed += ((goal - pose) * STIFF * (0.8 + 0.4 * float(arm["own"])) - speed * DAMP) * step
		arm["speed"] = speed
		arm["pose"] = pose + speed * step
	(bay["body"] as Node2D).queue_redraw()
	(bay["eyes"] as Node2D).queue_redraw()


func _idle_pose(arm: Dictionary, player: Node2D) -> Vector3:
	var pose: Vector3 = arm["calm"] + Vector3(0.1, -0.12, 0.0) * float(arm["own"])
	if _retired:
		arm["eye"] = move_toward(arm["eye"], 0.0, 0.02)
		arm["tint"] = (arm["tint"] as Color).lerp(REST_TINT, 0.03)
		return pose
	arm["eye"] = move_toward(arm["eye"], 0.35, 0.02)
	if player != null and absf(player.global_position.x - arm["at"].x) < REACH:
		pose.z = _aim(arm, player.global_position - Vector2(0.0, FACE), 1.3)
		arm["eye"] = move_toward(arm["eye"], 0.6, 0.04)
	return pose


func _film_pose(arm: Dictionary, player: Node2D) -> Vector3:
	var late := float(arm["own"]) * 0.16   # 每一支差一點點，才不像同一張圖
	var woke := _time - _wakes(arm["at"].x) - 0.25 - late
	if woke < 0.0:
		arm["eye"] = 0.0
		return LIMP * (0.6 + float(arm["own"]) * 0.8)
	arm["eye"] = move_toward(arm["eye"], 0.5, 0.05)
	if _time < float(_spec["look"]) + late or player == null:
		return Vector3(-0.75, 0.75, 0.0) + Vector3(-0.1, 0.1, 0.35 * sin(woke * 2.2)) * float(arm["own"])
	var face := player.global_position - Vector2(0.0, FACE)
	var side := signf(face.x - arm["at"].x)
	if _time > float(_spec["bow"]) + late * 0.4:
		if arm == _closest(face.x) and _time > float(_spec["near"][0]):
			if _time < float(_spec["near"][1]):
				arm["eye"] = 0.8
				return Vector3(side * 0.12, side * 0.22, _aim(arm, face, 1.6) + 0.22 * sin(maxf(0.0, _time - float(_spec["near"][0]) - 1.2) * 3.4))
			return _idle_pose(arm, player)
		if _time > float(_spec["near"][1]) + late * 2.0:
			return _idle_pose(arm, player)
		return Vector3(-0.35, 0.3, 0.0)
	arm["eye"] = 1.0
	if arm["calm"] == TUCKED:   # 走道上有門，抬高一點才不會伸到門後面
		return Vector3(-side * 0.95, side * 1.4, _aim(arm, face, 1.7))
	return Vector3(-side * 0.55, side * 0.95, _aim(arm, face, 1.7))


## 離她最近的一支前排手臂。
func _closest(x: float) -> Dictionary:
	var best := {}
	for arm in _arms:
		if arm["size"] == NEAR_SIZE and (best.is_empty() or absf(arm["home"] - x - 70.0) < absf(best["home"] - x - 70.0)):
			best = arm
	return best


func _aim(arm: Dictionary, target: Vector2, most: float) -> float:
	var to := target - _wrist(arm)
	return clampf(atan2(to.x, to.y), -most, most)


func _elbow(arm: Dictionary) -> Vector2:
	return arm["at"] + Vector2(0.0, 9.0 * arm["size"]) + _along(arm["pose"].x) * UPPER * float(arm["size"])


func _wrist(arm: Dictionary) -> Vector2:
	return _elbow(arm) + _along(arm["pose"].y) * FORE * float(arm["size"])


static func _along(angle: float) -> Vector2:
	return Vector2(sin(angle), cos(angle))


## 槍聲：附近的手臂縮一下，又慢慢放回來。
func _flinch(muzzle: Vector2) -> void:
	if _filming:
		return
	for arm in _arms:
		var near := 1.0 - absf(arm["at"].x - muzzle.x) / HEAR
		if near > 0.0:
			arm["speed"] += Vector3(-2.2, 3.4, signf(arm["at"].x - muzzle.x) * 5.0) * near


func _draw_bay(bay: Dictionary) -> void:
	var on: Node2D = bay["body"]
	var top := float(_spec["rail"]) * TILE
	var left := float(bay["left"])
	var wide := float(bay["right"]) - left
	var far: bool = bay["arms"][0]["size"] == FAR_SIZE
	if far:
		var roof := float(_spec["ceiling"]) * TILE
		on.draw_rect(Rect2(left, top + 4.0, wide, 3.0), Color(0.1, 0.11, 0.12))
		on.draw_rect(Rect2(left, top + 4.0, wide, 1.0), Color(0.24, 0.26, 0.28))
		var x := ceilf(left / HANGER) * HANGER
		while x < left + wide:
			on.draw_rect(Rect2(x, roof, 3.0, top + 4.0 - roof), Color(0.13, 0.14, 0.16))
			on.draw_rect(Rect2(x, roof, 1.0, top + 4.0 - roof), Color(0.3, 0.32, 0.34))
			on.draw_rect(Rect2(x - 3.0, top - 2.0, 9.0, 3.0), Color(0.2, 0.21, 0.23))
			x += HANGER
	else:
		on.draw_rect(Rect2(left, top - 1.0, wide, 4.0), Color(0.16, 0.17, 0.19))
		on.draw_rect(Rect2(left, top + 2.0, wide, 1.0), Color(0.38, 0.4, 0.42))
	for arm: Dictionary in bay["arms"]:
		if arm["gone"]:
			continue
		var tint: Color = arm["tint"] * (FAR_TINT if far else Color.WHITE)
		var pose: Vector3 = arm["pose"]
		_part(on, "upper", arm["at"] + Vector2(0.0, 9.0 * arm["size"]), pose.x, arm["size"], tint)
		_part(on, "slide", arm["at"] + Vector2(0.0, 9.0 * arm["size"]), 0.0, arm["size"], tint)
		_part(on, "head", _wrist(arm), pose.z, arm["size"], tint)
		_part(on, "fore", _elbow(arm), pose.y, arm["size"], tint)


func _part(on: Node2D, part: String, at: Vector2, angle: float, size: float, tint: Color) -> void:
	var from: Rect2 = PARTS[part][0]
	on.draw_set_transform(at, -angle, Vector2.ONE * size)
	on.draw_texture_rect_region(_texture, Rect2(from.position - PARTS[part][1], from.size), Rect2(from.position * PIXELS, from.size * PIXELS), tint)


func _lens(arm: Dictionary) -> Vector2:
	return _wrist(arm) + _along(arm["pose"].z) * LENS * float(arm["size"])


func _draw_eyes(bay: Dictionary) -> void:
	var on: Node2D = bay["eyes"]
	for arm: Dictionary in bay["arms"]:
		var eye := float(arm["eye"])
		if eye <= 0.0 or arm["gone"]:
			continue
		var color := IDLE_EYE.lerp(SCAN_EYE, smoothstep(0.7, 1.0, eye))
		var dim := 0.55 if arm["size"] == FAR_SIZE else 1.0
		var at := _lens(arm)
		on.draw_texture_rect(LightKit.soft_texture(), Rect2(at - Vector2.ONE * 7.0, Vector2.ONE * 14.0), false, Color(color, 0.32 * eye * dim))
		on.draw_texture_rect(LightKit.soft_texture(), Rect2(at - Vector2.ONE * 2.2, Vector2.ONE * 4.4), false, Color(color, eye * dim))


func _draw_beams() -> void:
	var strength := _scanning()
	var player := _player()
	if strength <= 0.0 or player == null:
		return
	var hit := player.global_position - Vector2(0.0, _scan_height())
	var sorted := _arms.filter(func(arm: Dictionary) -> bool: return arm["size"] == NEAR_SIZE)
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a["at"].x - hit.x) < absf(b["at"].x - hit.x))
	for arm: Dictionary in sorted.slice(0, BEAMS):
		var from := _lens(arm)
		var across := (hit - from).normalized().orthogonal()
		for wide: float in [3.0, 6.0, 9.0]:   # 疊三層，中間亮、兩邊淡掉
			_beam.draw_polygon(PackedVector2Array([from, hit + across * wide, hit - across * wide]), PackedColorArray([Color(SCAN_EYE, 0.07 * strength), Color(SCAN_EYE, 0.03 * strength), Color(SCAN_EYE, 0.03 * strength)]))
	_beam.draw_texture_rect(LightKit.soft_texture(), Rect2(hit - Vector2(16.0, 2.0), Vector2(32.0, 4.0)), false, Color(SCAN_EYE, 0.6 * strength))
