class_name PropHandling
extends RefCounted
## 過場道具的拿法（NE-531）：撐開的傘不能橫躺或斜插，要握在傘桿上，傘面在拿傘的人頭頂上方。
## 規則在 data/cutscene/prop_handling.json，依貼圖檔名比對；新增道具只加資料。
## 靜態部分（角度、握點）由 CutsceneChecker.validate 檢查；播放中的部分（傘面對頭頂）由 held_problem 量實際畫面。

const PATH := "res://data/cutscene/prop_handling.json"
## 傘緣最低可以到頭頂往下頭高的這個比例（約到耳朵上緣）：側面看頭在傘下；再低就是傘面蓋住臉。
const RIM_DROP := 0.3
## 握點離軀幹外框至少這麼多才算露在身體外（舞台像素）。
const HIDDEN_MARGIN := 1.5

static var _rules: Dictionary = {}
static var _sizes: Dictionary = {}
static var _loaded := false
static var _opaque: Dictionary[String, Vector2] = {}


static func rules() -> Dictionary:
	if not _loaded:
		_loaded = true
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		if raw is Dictionary and raw.get("rules") is Dictionary:
			_rules = raw["rules"]
			_sizes = raw.get("held_sizes", {}) if raw.get("held_sizes") is Dictionary else {}
		else:
			push_error("[PropHandling] %s 讀不到 rules，道具拿法不檢查" % PATH)
	return _rules


## 舞台圖層的拿法規則（貼圖檔名以規則的鍵結尾，例如 ch2_medic_transport__broken_umbrella.png）；沒有規則回傳空字典。
static func rule(layer: Dictionary) -> Dictionary:
	var file := str(layer.get("path", "")).get_file()
	if file.is_empty():
		return {}
	for key: String in rules():
		if file.ends_with(key) and rules()[key] is Dictionary:
			return rules()[key]
	return {}


## 撐開的傘擋雨的範圍（BG-107）：規則的 rain_shelter 是 [{"x": [左, 右], "top": 頂邊, "drip_drop": 傘緣在頂邊下多少}]（原始貼圖像素），
## 破掉的地方不列。舞台上用到這張圖的圖層（插畫裡的、演員手上的）都掛上擋雨面：下面不落雨、傘緣兩端滴水。寫錯的項目記錄並略過。
static func rain_shelters(layer: Dictionary) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var raw: Variant = rule(layer).get("rain_shelter")
	if raw == null:
		return found
	for entry: Variant in raw if raw is Array else [raw]:
		var span: Variant = entry.get("x") if entry is Dictionary else null
		if not span is Array or (span as Array).size() != 2 or not StageLayers._finite(span[0]) or not StageLayers._finite(span[1]) \
				or float(span[0]) >= float(span[1]) or not StageLayers._finite(entry.get("top")) or not StageLayers._finite(entry.get("drip_drop", 0.0)):
			push_error("[PropHandling] %s 的「%s」rain_shelter 要寫 {\"x\": [左, 右], \"top\": 頂邊, \"drip_drop\": 數字}，現在是 %s，這一段不擋雨" % [PATH, str(layer.get("path", "")).get_file(), entry])
			continue
		found.append({"x0": float(span[0]), "x1": float(span[1]), "top": float(entry["top"]), "drip_drop": float(entry.get("drip_drop", 0.0))})
	return found


## 傘轉了 angle 弧度（舞台座標，0＝直立）是否太斜：撐開的傘面要朝上，收起的傘垂著或斜靠也不能橫躺。
static func angle_problem(layer: Dictionary, angle: float) -> String:
	var found := rule(layer)
	if found.is_empty() or not found.has("max_tilt"):
		return ""
	var limit := float(found.get("max_tilt", 0.35))
	var tilt := absf(wrapf(angle, -PI, PI))
	if tilt > limit:
		return "%s的傘「%s」斜了 %.0f 度（上限 %.0f 度）：不能橫躺或斜插" % ["撐開" if str(found.get("kind", "")) == "open_umbrella" else "收起", layer.get("id", ""), rad_to_deg(tilt), rad_to_deg(limit)]
	return ""


## 拿傘的握點（原始貼圖像素）是否在傘桿上。
static func grip_problem(layer: Dictionary, point: Vector2) -> String:
	var found := rule(layer)
	var shaft: Variant = found.get("shaft")
	if not shaft is Array or (shaft as Array).size() != 4:
		return ""
	var rect := Rect2(float(shaft[0]), float(shaft[1]), float(shaft[2]) - float(shaft[0]), float(shaft[3]) - float(shaft[1]))
	if not rect.has_point(point):
		return "「%s」的握點 (%.1f, %.1f) 不在傘桿或傘身上（傘桿 x %.0f～%.0f、y %.0f～%.0f）" % [layer.get("id", ""), point.x, point.y, rect.position.x, rect.end.x, rect.position.y, rect.end.y]
	return ""


## 播放中、被演員拿著的傘：傘面要在拿傘的人頭頂上方、蓋住頭，且不能斜。holder 是演員所在的座標系。
static func held_problem(layer: Dictionary, sprite: Node2D, actor: CutsceneActor, holder: Node2D) -> String:
	var found := rule(layer)
	if found.is_empty() or sprite == null or actor == null or actor.rig == null or not sprite.is_visible_in_tree():
		return ""
	var issue := angle_problem(layer, sprite.global_rotation)
	if not issue.is_empty() or str(found.get("kind", "")) != "open_umbrella":
		return issue
	var head := head_span(actor, holder)
	if not head.has_area():
		return ""
	var rim_raw: Array = found.get("canopy_rim", [0.0, 0.0])
	var rim := StagePropBinding.new(sprite, Vector2(float(rim_raw[0]), float(rim_raw[1]))).stage_point(holder)
	var name := str(layer.get("id", ""))
	var lowest := head.position.y + head.size.y * RIM_DROP
	if rim.y > lowest and actor.rig.turn_width >= 1.0:  # 轉身那幾格手收到胸口，傘跟著低一下，不算
		return "「%s」的傘緣在 y=%.1f，%s 的頭頂在 y=%.1f（傘緣最低到 y=%.1f）：傘面蓋住臉" % [name, rim.y, actor.name, head.position.y, lowest]
	var half := float(found.get("canopy_half_width", 0.0)) * absf(sprite.global_scale.x) * 0.6
	var center := head.get_center().x
	if half > 0.0 and absf(rim.x - center) > half:
		return "「%s」的傘面中心在 x=%.1f，%s 的頭在 x=%.1f：傘沒有撐在頭上" % [name, rim.x, actor.name, center]
	return ""


## 遠側的手（back）畫在身體後面：握點落在自己軀幹的外框裡，手就被身體整個擋住，看不出有人拿著（NE-531／NE-503）。
## 近側的手畫在身體前面，不受影響。回傳空字串代表看得到。
static func hand_hidden_problem(name: String, actor: CutsceneActor, hand: StringName, holder: Node2D) -> String:
	if hand != &"back" or actor == null or actor.rig == null:
		return ""
	var body := body_span(actor, holder)
	if not body.has_area():
		return ""
	var contact := holder.to_local(actor.hand_contact_global(&"back"))
	if body.grow(-HIDDEN_MARGIN).has_point(contact):
		return "「%s」握在 %s 遠側的手，握點 (%.1f, %.1f) 在自己的軀幹 x %.1f～%.1f 裡面：手被身體擋住，看不出有人拿著；握點往前移到身體外" % [name, actor.actor_id, contact.x, contact.y, body.position.x, body.end.x]
	return ""


## 演員軀幹（torso、chest、jacket、pelvis 開頭、不含衣襬與領口的可見零件）在 holder 座標的外框；手垂在腰側時擋住它的是骨盆與外套。
static func body_span(actor: CutsceneActor, holder: Node2D) -> Rect2:
	var parts: Variant = actor.rig.get("_parts")
	var box := Rect2()
	var first := true
	for part: Variant in parts if parts is Array else []:
		if not part is Node2D or not (part as Node2D).is_visible_in_tree():
			continue
		var part_name := String((part as Node2D).name)
		if not (part_name.begins_with("torso") or part_name.begins_with("chest") or part_name.begins_with("jacket") or part_name.begins_with("pelvis")) or part_name.contains("hem") or part_name.contains("collar"):
			continue
		for point in CutsceneSeat._points(part as Node2D, holder):
			box = Rect2(point, Vector2.ZERO) if first else box.expand(point)
			first = false
	return box


## 演員頭部（名稱含 head 的可見零件）在 holder 座標的外框。
static func head_span(actor: CutsceneActor, holder: Node2D) -> Rect2:
	var parts: Variant = actor.rig.get("_parts")
	var box := Rect2()
	var first := true
	for part: Variant in parts if parts is Array else []:
		if part is Node2D and (part as Node2D).is_visible_in_tree() and String((part as Node2D).name).begins_with("head"):
			for point in CutsceneSeat._points(part as Node2D, holder):
				box = Rect2(point, Vector2.ZERO) if first else box.expand(point)
				first = false
	return box


## 一段過場裡每一件被拿起來的道具和拿它的人的比例（NE-503）。只在測試裡跑：要讀貼圖像素，不放進載入時的檢查。
static func size_problems(scene_id: String, scene: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	var stage := {}
	var heights: Dictionary[String, float] = {}
	var index := 0
	for raw: Variant in CutsceneChecker._expanded_steps(scene.get("steps", [])):
		index += 1
		if not raw is Dictionary:
			continue
		match str(raw.get("do", "")):
			"scene":
				stage = StageLibrary.definition(StringName(str(raw.get("id", ""))))
				heights.clear()
			"actor":
				heights[str(raw.get("id", ""))] = RigLibrary.standing_height(str(raw.get("kind", ""))) * float(raw.get("scale", 2.0))
			"prop_hold":
				for layer: Variant in stage.get("layers", []):
					if layer is Dictionary and layer.get("id", "") == raw.get("id"):
						var issue := size_problem(layer, heights.get(str(raw.get("actor", "")), 0.0))
						if not issue.is_empty():
							problems.append("動畫場景 %s 第 %d 步，%s 拿的道具：%s" % [scene_id, index, raw.get("actor", ""), issue])
	return problems


## 手上道具看得見的長邊要落在它那一類的範圍（角色身高 H 的倍數，data/cutscene/prop_handling.json 的 held_sizes）。
static func size_problem(layer: Dictionary, actor_height: float) -> String:
	rules()
	var id := str(layer.get("id", ""))
	var kind := str(_sizes.get("props", {}).get(id, ""))
	var limits: Variant = _sizes.get("kinds", {}).get(kind)
	if not limits is Array or (limits as Array).size() != 2:
		return "「%s」沒有在 %s 的 held_sizes 登記種類，大小沒辦法檢查" % [id, PATH]
	if actor_height <= 0.0:
		return "「%s」的持有人沒有骨架身高" % id
	var visible := opaque_size(layer) * float(layer.get("scale", 1.0))
	if visible == Vector2.ZERO:
		return "「%s」的貼圖讀不到或整張透明（%s）" % [id, layer.get("path", "")]
	var ratio := maxf(visible.x, visible.y) / actor_height
	if ratio < float(limits[0]) or ratio > float(limits[1]):
		return "「%s」長 %.3fH，%s應該在 %.2f～%.2fH（拿的人身高 %.0f）" % [id, ratio, kind, limits[0], limits[1], actor_height]
	return ""


## 圖層貼圖裡不透明部分的大小（原始貼圖像素，已扣掉 region 以外與透明邊）。
static func opaque_size(layer: Dictionary) -> Vector2:
	var path := str(layer.get("path", ""))
	var key := "%s|%s" % [path, layer.get("region", "")]
	if _opaque.has(key):
		return _opaque[key]
	var texture := load(path) as Texture2D if ResourceLoader.exists(path) else null
	var image := texture.get_image() if texture != null else null
	if image == null:
		return Vector2.ZERO
	if image.is_compressed():
		image.decompress()
	var ratio := float(layer.get("source_width", image.get_width())) / float(image.get_width())
	var region := StageLayers.rect_of(layer.get("region"), Rect2(Vector2.ZERO, Vector2(image.get_size()) * ratio))
	var part := image.get_region(Rect2i(Rect2(region.position / ratio, region.size / ratio)))
	var found := Vector2(part.get_used_rect().size) * ratio
	_opaque[key] = found
	return found
