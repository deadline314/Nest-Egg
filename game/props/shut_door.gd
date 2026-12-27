class_name ShutDoor
extends Node2D
## 不通往別區的門（BG-165）：靠近就能試。鎖著的拉兩下、出聲，用一句話說被什麼鎖著；掛鎖打斷之後拉得開，裡面是一小間。
## 掛在門的擺設（PropNode）底下，原點是擺設底邊的中點（互動照這一點算遠近）。門的樣子寫在 data/environment/shut_doors.json 的 looks（用擺設 id 找），
## 哪一扇怎麼鎖、裡面有什麼寫在 places（「區域@欄」）；沒寫的就是從裡面鎖著。資料或圖缺了就記錄並保持原本的擺設。

const PATH := "res://data/environment/shut_doors.json"
const REACH := Vector2(26.0, 24.0)
const LIFT_SECONDS := 0.85
## 捲門拉不動時往上抖多少（像素）。
const JERK := 1.6
const SPILL := Color("c9d6e6")
const SPILL_ENERGY := 1.5
const LOCKED_NOISE := 0.35
const ANSWER_SECONDS := 2.2
## 手舉到這麼高就換成往上推，門片自己捲完（離地像素）。
const HAND_TOP := 56.0

static var _data: Dictionary = {}

var opened := false
var _key := ""
var _look: Dictionary = {}
var _place: Dictionary = {}
var _prop: PropNode
var _opening := Rect2()
var _curtain: Sprite2D
var _lock: DoorLock
var _prompt: WorldPrompt
var _lift := 0.0
var _pull := 0.0
var _act: DoorAct


static func table() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		if not parsed is Dictionary or not (parsed as Dictionary).get("looks") is Dictionary or not (parsed as Dictionary).get("places") is Dictionary:
			push_error("[ShutDoor] 讀不到或格式錯誤：%s，鎖著的門只剩背景。" % PATH)
			parsed = {"looks": {}, "places": {}, "text": {}}
		_data = parsed
	return _data


## 這件擺設是門就掛上去；不是門回傳 null。
static func attach(prop: PropNode, key: String) -> ShutDoor:
	var look: Variant = table()["looks"].get(String(prop.data.id))
	if not look is Dictionary:
		return null
	for part: String in ["frame", "curtain", "inside"]:
		if RigLibrary.optional_texture(str(look.get(part, ""))) == null:
			push_error("[ShutDoor] %s 的門「%s」找不到 %s 的圖：%s" % [PATH, prop.data.id, part, look.get(part, "")])
			return null
	var door := ShutDoor.new()
	door.name = "ShutDoor"
	door._prop = prop
	door._key = key
	door._look = look
	door._place = table()["places"].get(key, {})
	prop.add_child(door)
	return door


func _ready() -> void:
	var size := _prop.data.size
	var part: Array = _look["opening"]
	position = Vector2(size.x * 0.5, size.y)
	_opening = Rect2(Vector2(part[0], part[1]) * size - position, Vector2(part[2] - part[0], part[3] - part[1]) * size)
	var frame := LitTextures.load_texture(str(_look["frame"]))   # 門洞挖空的那一張
	_prop._sprite.texture = frame
	_prop._sprite.scale = _prop._scale_for(frame)
	show_behind_parent = true
	z_index = -1   # 在門框那張圖的後面
	LightKit.mark_emissive(_sprite(str(_look["inside"]), "Inside", _opening))
	_curtain = _sprite(str(_look["curtain"]), "Curtain", _opening)
	_curtain.region_enabled = true
	if str(_place.get("lock", "")) == "padlock":
		_lock = DoorLock.new()
		_lock.position = _at("lock_at")
		_lock.set_meta(&"floor_y", _prop.global_position.y + size.y)
		_lock.z_index = 2
		add_child(_lock)
	_prompt = WorldPrompt.new()
	_prompt.text = _text("prompt")
	_prompt.offset = Vector2(0.0, -size.y - 8.0)
	_prompt.reach_check = interaction_available
	_prompt.interaction_owner = self
	add_child(_prompt)
	# 巷子裡的光從斜上方落在捲筒箱和門框上緣：暗處也看得出這裡是一道捲門。
	var spill := LightKit.create_point_light(SPILL, size.x * 0.75, float(_look.get("spill", SPILL_ENERGY)), false)
	spill.position = Vector2(size.x * 0.2, -size.y - 7.0)
	add_child(spill)
	Story.framing.register_target(self)
	add_to_group(WorldState.GROUP)
	_show()


func _sprite(path: String, node_name: String, rect: Rect2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = node_name
	sprite.texture = LitTextures.load_texture(path)
	sprite.centered = false
	sprite.position = rect.position
	sprite.scale = rect.size / sprite.texture.get_size()
	add_child(sprite)
	return sprite


func _at(field: String) -> Vector2:
	var point: Array = _look[field]
	return Vector2(point[0], point[1]) * _prop.data.size - position


## 這扇門自己的字，沒寫就用 shut_doors.json 共用的。
func _text(kind: String) -> String:
	var own: Variant = _place.get(kind, (table()["text"] as Dictionary).get(kind, {}))
	return str((own as Dictionary).get(Story.language, (own as Dictionary).get(StoryLocale.SOURCE_LANGUAGE, "")))


func is_locked() -> bool:
	return _lock == null or not _lock.broken


func interaction_available() -> bool:
	if opened or is_instance_valid(_act):
		return false
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if not DoorAct.can_act(player):
		return false
	var off := player.global_position - global_position
	return absf(off.x) <= _opening.size.x * 0.5 + REACH.x and absf(off.y) <= REACH.y


func preview_available() -> bool:
	return false


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed(&"interact") and not get_tree().paused and interaction_available() and Story.framing.is_interaction_target(self):
		use(get_tree().get_first_node_in_group(&"player") as Player)


## 她伸手試這扇門。
func use(player: Player) -> void:
	_act = DoorAct.start(self, player, not is_locked(), _refuse if is_locked() else _opened)


func _refuse() -> void:
	Sfx.play(&"shutter_chained" if _lock != null else &"shutter_held", -7.0, 0.04)
	EventBus.world_noise.emit(global_position + _opening.get_center(), LOCKED_NOISE)
	_prompt.answer(_text("padlock" if _lock != null else "inside"), ANSWER_SECONDS)


func _opened() -> void:
	opened = true
	_lift = 1.0
	_show()
	var total := int(_place.get("credits", 0))
	if total > 0:
		var pickup := CreditPickup.new()
		pickup.value = total
		Pickup.toss(_prop.get_parent(), pickup, to_global(Vector2(_opening.get_center().x, _opening.end.y - 14.0)), 6.0)


# --- DoorAct 問的 --------------------------------------------------------

func act_grip() -> Vector2:
	var at := _at("grip")
	at.y = maxf(at.y - _opening.size.y * _lift - _pull * JERK, -HAND_TOP)
	return to_global(at)


func act_side() -> int:
	return int(_look.get("side", 1))


func act_seconds() -> float:
	return LIFT_SECONDS


## 先用力抬起來，過了頭頂捲軸就自己收。
func act_work(t: float) -> void:
	if _lift == 0.0 and t > 0.0:
		Sfx.play(&"shutter_roll", -3.0, 0.04)
	_lift = t * t * (3.0 - 2.0 * t)
	_show()


func act_pull(amount: float) -> void:
	if _lock != null and absf(amount) > 0.5:
		_lock.tug(amount * 0.35)
	_pull = maxf(amount, 0.0)
	_show()


## 裡面只是一小間，不走進去。
func act_through() -> Vector2:
	return Vector2(2.0, 0.0)


func act_cancel() -> void:
	_lift = 0.0
	_pull = 0.0
	_show()


func _show() -> void:
	var up := _lift * (_opening.size.y - 3.0) + _pull * JERK   # 最底下那根橫桿留在外面
	var texel := _curtain.texture.get_size().y / _opening.size.y
	_curtain.region_rect = Rect2(0.0, up * texel, _curtain.texture.get_size().x, (_opening.size.y - up) * texel)


# --- 存檔 ----------------------------------------------------------------

func state_key() -> String:
	return "shut_door:" + _key


func capture_state() -> Variant:
	return 2 if opened else (1 if _lock != null and _lock.broken else 0)


func restore_state(state: Variant) -> void:
	if int(state) >= 1 and _lock != null:
		_lock.snap(true)
	opened = int(state) >= 2
	_lift = 1.0 if opened else 0.0
	_show()
