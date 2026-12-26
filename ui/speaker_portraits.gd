class_name SpeakerPortraits
extends Control
## 對話的頭像（ST-95）：凜固定在左邊，其他人在右邊、圖左右翻過來，所以兩邊面對面。原圖一律朝右。
## 凜不在場的對話，第一個開口的人坐左邊。
## 說過話的人留在畫面上，沒在講的暗下來；右邊最多坐兩個人，第三個人開口就換掉最久沒講話的。
## 同一個人換一張臉用淡入淡出，不移動。文字要讓開多少由 insets() 回答。

const HERO := "rin"
const RIGHT_SEATS := 2
## 右邊坐兩個人時，後面那個往左露出多少。
const SEAT_STEP := 32.0
const GAP := 12.0
const FADE := 0.12
const QUIET := Color(0.4, 0.4, 0.46)
## 說話時下巴會動（NE-696）：每張臉的嘴在哪裡寫在資料裡，沒登記的不動。
const TALK_SHADER := preload("res://ui/portrait_talk.gdshader")
const MOUTHS_PATH := "res://data/ui/portrait_mouths.json"
const MOUTH_ART_SIZE := 256.0
## 嘴從閉到全開要幾秒。
const MOUTH_TIME := 0.07

static var _mouths: Dictionary = {}

## 正在說話的聲音；嘴跟著它動。
var speech: LineSpeech
var _open := 0.0
var _talking := ""

var face_size := 56.0
var _left := HERO
## 坐左邊的人這段會開口：還沒出現就先把位子留著，文字才不會在他開口時跳開。
var _left_speaks := false
## 誰說過話，最久沒講的在前面。
var _order: Array[String] = []
var _faces: Dictionary[String, TextureRect] = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 這段對話會開口的人（照順序）；決定誰坐左邊。上一段的人離開。
func set_cast(ids: Array[String]) -> void:
	clear()
	_left = HERO if ids.has(HERO) or ids.size() < 2 else ids[0]
	_left_speaks = ids.has(_left)


## 換人說話。沒有頭像的（旁白、廣播）傳 null：大家都暗著，不多一張空框。
func show_speaker(who: String, texture: Texture2D) -> void:
	if who != _talking:
		_set_open(0.0)
	_talking = who if texture != null else ""
	if texture != null:
		_order.erase(who)
		_order.append(who)
		var face: TextureRect = _faces.get(who)
		if face == null:
			face = _make(texture, who != _left)
			face.modulate = Color(QUIET, 0.0)
			_faces[who] = face
		elif face.texture != texture:
			_cross_fade(face, texture)
		move_child(face, -1)
		_let_go_of_the_quietest()
	for id in _faces:
		_ease(_faces[id], Color.WHITE if id == who and texture != null else QUIET)
	_place()


## 一段台詞或過場步驟裡開口的人，照第一次出現的順序；選項裡的也算。
static func cast_of(steps: Array) -> Array[String]:
	var found: Array[String] = []
	for step: Variant in steps:
		if not step is Dictionary:
			continue
		var who := str(step.get("speaker", ""))
		if not who.is_empty() and not found.has(who):
			found.append(who)
		for option: Variant in step.get("options", []):
			if option is Dictionary and option.get("steps") is Array:
				for id in cast_of(option["steps"]):
					if not found.has(id):
						found.append(id)
	return found


func clear() -> void:
	for id in _faces:
		_faces[id].queue_free()
	_faces.clear()
	_order.clear()
	_talking = ""
	_open = 0.0


## 這個人坐在右邊（名字跟著靠右）。
func is_right(who: String) -> bool:
	return who != _left and _faces.has(who)


func face(who: String) -> TextureRect:
	return _faces.get(who)


## 左右兩邊各被頭像占掉多寬（含間隔）。
func insets() -> Vector2:
	var right := _right_side().size()
	return Vector2(face_size + GAP if _left_speaks or _faces.has(_left) else 0.0, face_size + GAP + SEAT_STEP * (right - 1) if right > 0 else 0.0)


func set_box(rect: Rect2, face_px: float) -> void:
	position = rect.position
	size = rect.size
	face_size = face_px
	_place()


func _right_side() -> Array[String]:
	return _order.filter(func(id: String) -> bool: return id != _left)


func _place() -> void:
	if _faces.has(_left):
		_faces[_left].position = Vector2.ZERO
		_faces[_left].size = Vector2(face_size, face_size)
	# 座位照來的先後排（字典的順序），換人講話時不會互換位置。
	var seat := 0
	for id in _faces:
		if id != _left:
			_faces[id].position = Vector2(size.x - face_size - SEAT_STEP * seat, 0.0)
			_faces[id].size = Vector2(face_size, face_size)
			seat += 1


func _let_go_of_the_quietest() -> void:
	var right := _right_side()
	while right.size() > RIGHT_SEATS:
		var gone: String = right.pop_front()
		_order.erase(gone)
		_faces[gone].queue_free()
		_faces.erase(gone)


func _make(texture: Texture2D, mirrored: bool) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.flip_h = mirrored
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit_mouth(rect)
	add_child(rect)
	return rect


## 新的臉直接換上，舊的臉疊在上面淡掉：輪廓一樣，中間不會透出背景。
func _cross_fade(face_rect: TextureRect, texture: Texture2D) -> void:
	for old in face_rect.get_children():
		old.queue_free()
	if is_inside_tree() and not Settings.get_reduce_ui_motion():
		var old := _make(face_rect.texture, face_rect.flip_h)
		old.reparent(face_rect, false)
		old.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var fade := old.create_tween()
		fade.tween_property(old, "modulate:a", 0.0, FADE)
		fade.tween_callback(old.queue_free)
	face_rect.texture = texture
	_fit_mouth(face_rect)


func _process(delta: float) -> void:
	var wanted := speech.mouth() if speech != null and not Settings.get_reduce_ui_motion() else 0.0
	if wanted != _open:
		_set_open(move_toward(_open, wanted, delta / MOUTH_TIME))


func _set_open(amount: float) -> void:
	_open = amount
	var speaker: TextureRect = _faces.get(_talking)
	var talk := speaker.material as ShaderMaterial if speaker != null else null
	if talk != null:
		talk.set_shader_parameter(&"open", amount * float(speaker.get_meta(&"mouth_open")))


## 換上這張臉的嘴；沒登記的跟著上層的材質畫，嘴不動。
func _fit_mouth(face_rect: TextureRect) -> void:
	var mouth: Dictionary = mouths().get(face_rect.texture.resource_path.get_file().get_basename(), {})
	face_rect.use_parent_material = mouth.is_empty()
	if mouth.is_empty():
		face_rect.material = null
		return
	var talk := ShaderMaterial.new()
	talk.shader = TALK_SHADER
	talk.set_shader_parameter(&"corner", Vector2(mouth["corner"][0], mouth["corner"][1]) / MOUTH_ART_SIZE)
	talk.set_shader_parameter(&"front", Vector2(mouth["front"][0], mouth["front"][1]) / MOUTH_ART_SIZE)
	talk.set_shader_parameter(&"bow", float(mouth.get("bow", 0.0)) / MOUTH_ART_SIZE)
	talk.set_shader_parameter(&"chin", float(mouth["chin"]) / MOUTH_ART_SIZE)
	talk.set_shader_parameter(&"drape", float(mouth.get("drape", 0.0)))
	face_rect.set_meta(&"mouth_open", float(mouth["open"]) / MOUTH_ART_SIZE)
	face_rect.material = talk


## 每張頭像的嘴。欄位不對的那張不動，並指出是哪一張。
static func mouths() -> Dictionary:
	if not _mouths.is_empty():
		return _mouths
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MOUTHS_PATH))
	if not data is Dictionary:
		push_error("[SpeakerPortraits] 讀不到 %s，頭像的嘴不會動" % MOUTHS_PATH)
		data = {}
	for id: String in data:
		if id == "_":
			continue
		var mouth: Variant = data[id]
		var fits: bool = mouth is Dictionary and mouth.get("chin") is float and mouth.get("open") is float
		for key: String in ["corner", "front"]:
			fits = fits and mouth.get(key) is Array and (mouth[key] as Array).size() == 2
		if fits and mouth["corner"][0] != mouth["front"][0]:
			_mouths[id] = mouth
		else:
			push_error("[SpeakerPortraits] %s 的「%s」要有 corner、front、chin、open" % [MOUTHS_PATH, id])
	_mouths["_"] = {}   # 讀過了
	return _mouths


func _ease(face_rect: TextureRect, target: Color) -> void:
	if not is_inside_tree() or Settings.get_reduce_ui_motion():
		face_rect.modulate = target
		return
	if face_rect.modulate != target:
		face_rect.create_tween().tween_property(face_rect, "modulate", target, FADE)
