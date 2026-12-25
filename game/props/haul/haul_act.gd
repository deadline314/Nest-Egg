class_name HaulAct
extends Node
## 老鬼換段時的短演出（NE-559，design/15-combat-feel/BOSS_BEATS.md 第 2 節）：凜跑進下一段，他沒有追。
##   door  他看著她，收起傘，從旁邊的門走進去；下一段的門口先亮起橘黃的光。
##   coat  他在底下的陽台把外套脫下來披在欄杆上，捲起袖子；路上的燈由遠到近熄掉。
## 演的時候凜站著看，不會受傷；按跳過就直接變成演完的樣子。位置寫在 data/encounters/ch5_haul.json 每一段的 act。

signal ended

const LENGTHS := {"door": 7.6, "coat": 8.6}
const WALK_OFF := 1.3
const SAFE_TAIL := 0.8
## 這幾秒他只站著看她。
const WATCHES_FROM := 0.9
const UMBRELLA_DOWN := 2.5
const TURNS_AWAY := 3.1
const LIGHT_FROM := 5.0
const LIGHT_SECONDS := 1.0

var haul: HaulEncounter
var spec: Dictionary
var time := 0.0

var _kind := ""
var _done := {}
var _camera: LevelCamera
var _keys: Array = []   ## [秒, 鏡頭中心, 倍率]
var _walk_from := 0.0
var _hint: CanvasLayer


static func problem(raw: Variant) -> String:
	if not raw is Dictionary or not LENGTHS.has(raw.get("kind")):
		return "kind 要是 door 或 coat"
	for key: String in ["at", "next"] + (["near", "door"] if raw["kind"] == "door" else ["rail", "lamps"]):
		if not raw.has(key):
			return "少了 %s" % key
	return ""


static func play(on: HaulEncounter, part: Dictionary) -> HaulAct:
	var act := HaulAct.new()
	act.name = "Act"
	act.haul = on
	act.spec = part
	act._kind = part["kind"]
	on.add_child(act)
	act._begin()
	return act


func _begin() -> void:
	EventBus.cinematic_started.connect(finish)
	var porter := haul.porter
	haul.player.set_watching(true, porter.actor)
	haul.player.health.grant_invulnerability(SAFE_TAIL, false)
	porter.reachable(false)
	porter.walking(false)
	var at: Array = spec["at"]
	var before: Vector2
	if _kind == "door":
		var column := haul._col(haul._x())
		if porter.shown < 1.0 or absf(porter.actor.position.y - float(at[1]) * HaulEncounter.TILE) > 2.0 or column < int(spec["near"][0]) or column > int(spec["near"][1]):
			_stand_him(at)
			porter.show_body(0.0)
		haul._look(1)
		porter.take(&"over", 0.3)
	else:
		_stand_him(at)
		haul._look(-1)
		porter.show_body(1.0)
		porter.show_lantern(1.0)
		porter.take(&"undress", 0.0)
	_camera = get_viewport().get_camera_2d() as LevelCamera
	if _camera != null:
		before = _camera.get_screen_center_position()
		if not _camera.acquire_presentation_focus(self, before):
			_camera = null
	_keys = _camera_keys(before)
	_hint = CanvasLayer.new()
	_hint.layer = UiLayers.HUD
	_hint.add_child(SkipHint.make())
	add_child(_hint)


func _stand_him(at: Array) -> void:
	haul.porter.visible = true
	haul._place(haul._px(float(at[0])), int(at[1]))


func _camera_keys(hers: Vector2) -> Array:
	var him := haul.porter.actor.position
	if _kind == "door":
		var next: Dictionary = spec["next"]
		var light := Vector2(haul._px(float(next["x"])) - 40.0, float(next["row"]) * HaulEncounter.TILE - 62.0)
		var both := Vector2((him.x + haul.player.global_position.x) * 0.5, him.y - 52.0)
		return [[0.0, hers, 1.0], [1.0, both, 1.35], [LIGHT_FROM - 0.7, both, 1.35], [LIGHT_FROM + 0.3, light, 1.2], [6.4, light, 1.2], [7.6, hers, 1.0]]
	var near := him + Vector2(-8.0, -44.0)
	return [[0.0, hers, 1.0], [1.4, near, 1.6], [5.1, near, 1.6], [7.7, hers, 1.0], [8.6, hers, 1.0]]


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		finish()


func _physics_process(delta: float) -> void:
	time += delta
	haul.player.health.grant_invulnerability(SAFE_TAIL, false)
	if _kind == "door":
		_walk_off(delta)
	else:
		_shed_coat()
	_aim_camera()
	if time >= float(LENGTHS[_kind]):
		finish()


## 時間到了才做一次。
func _once(at: float, id: String) -> bool:
	if time < at or _done.has(id):
		return false
	_done[id] = true
	return true


func _walk_off(delta: float) -> void:
	var porter := haul.porter
	if porter.shown < 1.0 and time < TURNS_AWAY:
		porter.show_body(minf(1.0, porter.shown + delta * 2.0))
		porter.show_lantern(porter.shown)
	if _once(WATCHES_FROM, "lower_arms"):
		haul._look(1)
	if _once(UMBRELLA_DOWN, "umbrella") and porter.umbrella_whole:
		porter.take(&"stand", 0.4)
	var door := haul._px(float(spec["door"]))
	if _once(TURNS_AWAY, "turn"):
		_walk_from = absf(door - haul._x())
		haul._look(1 if door > haul._x() else -1)
		haul.door_opens = door
		Sfx.play(&"door_steel_open", -8.0)
	if time > TURNS_AWAY and porter.visible:
		if not haul._walk(door, maxf(30.0, _walk_from / WALK_OFF), delta):
			porter.show_body(porter.shown - delta * 2.4)
			porter.show_lantern(porter.shown)
			if porter.shown <= 0.0:
				haul._vanish()
				haul.door_opens = INF
				Sfx.play(&"door_steel_close", -10.0)
	if time > LIGHT_FROM:
		haul._shine_for(spec["next"], minf(1.0, (time - LIGHT_FROM) / LIGHT_SECONDS))


func _shed_coat() -> void:
	var porter := haul.porter
	if _once(2.0, "shed"):
		porter.wear_coat(false)
		porter.take(&"shed", 0.18)
		Sfx.play(&"coat_wet_off")
	if _once(2.7, "hang"):
		porter.take(&"hang", 0.45)
	if _once(3.25, "on_rail"):
		haul.show_rail_coat(true)
		porter.take(&"cuff", 0.35)
		Sfx.play(&"brush_cloth", -4.0)
	for i in 2:
		if _once(3.95 + i * 0.62, "up%d" % i):
			porter.take(&"sleeve", 0.3)
			Sfx.play(&"brush_cloth", -10.0)
		if i == 0 and _once(4.3, "down"):
			porter.take(&"cuff", 0.22)
	var lamps: Array = spec["lamps"]
	for i in lamps.size():
		if _once(5.35 + i * 0.75, "lamp%d" % i):
			haul.cut_lamp(int(lamps[i]))
			Sfx.play(&"roof_lamp_out", -6.0)
	if time > LIGHT_FROM:   # 鏡頭往回走時會經過
		haul._shine_for(spec["next"], minf(1.0, (time - LIGHT_FROM) / LIGHT_SECONDS))
	if time > 5.35:   # 燈跟著滅，陽台上也只剩輪廓，然後沒有人
		porter.show_body(1.0 - (time - 5.35) / 0.8)
		porter.show_lantern(porter.shown)


func _aim_camera() -> void:
	if _camera == null:
		return
	var before: Array = _keys[0]
	for key: Array in _keys:
		if time < float(key[0]):
			var t := smoothstep(float(before[0]), float(key[0]), time)
			_camera.move_presentation_focus(self, (before[1] as Vector2).lerp(key[1], t), lerpf(before[2], key[2], t))
			return
		before = key
	_camera.move_presentation_focus(self, before[1], before[2])


## 演完或跳過：場上變成演完的樣子，控制權與鏡頭還回去。
func finish() -> void:
	if is_queued_for_deletion():
		return
	_release()
	haul.settle_act(spec)
	queue_free()
	ended.emit()


func _release() -> void:
	set_physics_process(false)
	set_process_input(false)
	if is_instance_valid(_camera):
		_camera.release_presentation_focus(self)
	_camera = null
	if is_instance_valid(haul.player):
		haul.player.set_watching(false)


func _exit_tree() -> void:
	_release()
