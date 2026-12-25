class_name StageLibrary
extends RefCounted
## 過場場景（舞台）庫：讀取 data/cutscene/stages/<id>.json 並快取。
## 檔案內容：{"layers": [圖層定義…], "camera": {"pos": [x, y], "zoom": 1.0}, "floor": 地面線 y, "floors": [其他地面線 y…]（可選，例如玻璃牆後的室內地面）, "ambient": "#hex"（可選）}

const DIR := "res://data/cutscene/stages"
## 舞台的環境光與主光（NE-503）：和舞台檔分開放，產生器重寫舞台檔時不會蓋掉。舞台檔自己寫了 ambient／lights 就以舞台檔為準。
const LIGHTING_PATH := "res://data/cutscene/stage_lighting.json"
## 主光和畫裡光源的方向差（從演員站的那一帶看過去）最多幾度、顏色（去掉亮度後）最多差多少。
const KEY_SOURCE_MAX_ANGLE := 35.0
const KEY_SOURCE_MAX_CHROMA := 0.18

static var _cache: Dictionary[StringName, Dictionary] = {}
static var _lighting_table: Dictionary = {}
static var _lighting_loaded := false


static func path_of(id: StringName) -> String:
	return "%s/%s.json" % [DIR, id]


static func exists(id: StringName) -> bool:
	return ResourceLoader.exists(path_of(id))


## 所有舞台 id（檢查工具與測試用）。
static func ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for file in DirAccess.get_files_at(DIR):
		if file.ends_with(".json") or file.ends_with(".json.remap"):
			result.append(StringName(file.get_basename().get_basename() if file.ends_with(".remap") else file.get_basename()))
	return result


## 讀取舞台定義；缺檔或格式錯誤回傳空字典並記錄。
static func definition(id: StringName) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var result: Dictionary = {}
	var path := path_of(id)
	var json: JSON = load(path) as JSON if ResourceLoader.exists(path) else null
	if json == null or typeof(json.data) != TYPE_DICTIONARY:
		push_error("[Stage] 無法讀取過場場景：%s" % path)
	else:
		result = json.data
	_cache[id] = result
	return result


## 回傳檢查問題（空代表通過）：圖層種類、必填欄位。
static func validate(id: StringName) -> PackedStringArray:
	var problems := PackedStringArray()
	var def := definition(id)
	if def.is_empty():
		problems.append("過場場景 %s 讀不到" % id)
		return problems
	problems.append_array(lighting_problems(def))
	problems.append_array(light_state_problems(id, def))
	var layers: Variant = def.get("layers", [])
	if typeof(layers) != TYPE_ARRAY or (layers as Array).is_empty():
		problems.append("過場場景 %s 沒有任何圖層" % id)
		return problems
	var index := 0
	var prop_ids := {}
	for layer: Variant in layers:
		index += 1
		if typeof(layer) != TYPE_DICTIONARY:
			problems.append("過場場景 %s 第 %d 層不是物件" % [id, index])
			continue
		var kind := str(layer.get("kind", ""))
		if layer.has("actor_slot"):
			var slot: Variant = layer["actor_slot"]
			if not (slot is int or slot is float) or float(slot) != floorf(float(slot)) or int(slot) < 0 or int(slot) >= WorldLayers.MAX_STAGE_ACTORS or str(layer.get("depth", "back")) == "front":
				problems.append("過場場景 %s 第 %d 層的 actor_slot 必須是 0～%d 的整數，而且不能同時是前景（depth front）" % [id, index, WorldLayers.MAX_STAGE_ACTORS - 1])
		var state_issue := StageLayers.prop_state_problem(layer)
		if not state_issue.is_empty():
			problems.append("過場場景 %s 第 %d 層: %s" % [id, index, state_issue])
		if layer.has("id"):
			var prop_id := str(layer["id"])
			if prop_ids.has(prop_id):
				problems.append("過場場景 %s 有重複物件: %s" % [id, prop_id])
			prop_ids[prop_id] = true
		if not StageLayers.KINDS.has(kind):
			problems.append("過場場景 %s 第 %d 層種類「%s」不存在" % [id, index, kind])
			continue
		for key in StageLayers.KINDS[kind]:
			if not (layer as Dictionary).has(key):
				problems.append("過場場景 %s 第 %d 層（%s）缺少「%s」" % [id, index, kind, key])
		if kind == "sprite" and RigLibrary.texture_size(str(layer.get("path", ""))) == Vector2.ZERO:
			problems.append("過場場景 %s 第 %d 層圖片不存在：%s" % [id, index, layer.get("path", "")])
		if kind == "grain" and str(layer.get("reason", "")).strip_edges().is_empty():
			problems.append("過場場景 %s 第 %d 層是顆粒卻沒寫 reason：一般舞台不加顆粒，回憶或非現實的舞台要寫明理由" % [id, index])
		if kind == "sprite" and life_covers_stage(layer):
			problems.append("過場場景 %s 第 %d 層是整張背景卻開了 life：窗光閃爍會把整張圖切成一格一格忽明忽暗的方塊，life 只能用在窗光等小面積的層" % [id, index])
		var anchor_issue := ScenerySupport.stage_anchor_issue(layer, def)
		if not anchor_issue.is_empty():
			problems.append("過場場景 %s 第 %d 層支撐無效：%s" % [id, index, anchor_issue])
	problems.append_array(_parent_problems(id, layers))
	problems.append_array(depth_problems(id))
	return problems


## 程式畫的形狀（不是光效、不是圖片）。放在演員前面時要寫 traces：描的是畫裡的哪個東西（NE-551，LAYER_ORDER.md §3.4）。
const SHAPE_KINDS: PackedStringArray = ["rect", "poly", "stripes", "skyline", "text", "counter", "dial"]
static var _untraced_logged: Dictionary[StringName, bool] = {}


## 深度宣告的格式問題（NE-551）：blocked＝不能停留的橫向區間 [{x: [左, 右], floor?, keep_clear: body|centre, reason}]。
## 站位有沒有落在區間裡由 CutsceneChecker.staging_problems 檢查。
static func depth_problems(id: StringName) -> PackedStringArray:
	var problems := PackedStringArray()
	var blocked: Variant = definition(id).get("blocked", [])
	if not blocked is Array:
		problems.append("過場場景 %s 的 blocked 必須是陣列" % id)
		return problems
	var index := 0
	for entry: Variant in blocked:
		index += 1
		var where := "過場場景 %s 的 blocked 第 %d 筆" % [id, index]
		if not entry is Dictionary:
			problems.append(where + "不是物件")
			continue
		var x: Variant = entry.get("x")
		if not (x is Array and (x as Array).size() == 2 and (x[0] is float or x[0] is int) and (x[1] is float or x[1] is int) and float(x[0]) < float(x[1])):
			problems.append(where + "的 x 要寫成兩個數字 [左邊界, 右邊界]，而且左邊界要小於右邊界")
		if entry.has("floor") and not (entry["floor"] is float or entry["floor"] is int):
			problems.append(where + "的 floor 必須是數字")
		if not ["body", "centre"].has(str(entry.get("keep_clear", "body"))):
			problems.append(where + "的 keep_clear 只能是 body（身體不能碰到）或 centre（中線不能壓在上面）")
		if str(entry.get("reason", "")).strip_edges().is_empty():
			problems.append(where + "沒寫 reason（為什麼不能站）")
	return problems


## 放在演員前面、卻沒寫 traces 的程式形狀（「第 N 層 kind」）。舊資料照畫，只記錄；數量由 LayerOrderSuite 鎖住不准再增加。
static func untraced_front(id: StringName) -> PackedStringArray:
	var found := PackedStringArray()
	var layers: Variant = definition(id).get("layers", [])
	if not layers is Array:
		return found
	for i in (layers as Array).size():
		var layer: Variant = layers[i]
		if layer is Dictionary and str(layer.get("depth", "back")) == "front" and SHAPE_KINDS.has(str(layer.get("kind", ""))) 				and str(layer.get("traces", "")).strip_edges().is_empty():
			found.append("第 %d 層 %s" % [i + 1, layer.get("kind", "")])
	return found


## 舞台光照表（data/cutscene/stage_lighting.json 的 stages）；讀不到時記錄並回傳空表（演員退回全白，不會崩潰）。
static func lighting_table() -> Dictionary:
	if _lighting_loaded:
		return _lighting_table
	_lighting_loaded = true
	var json: JSON = load(LIGHTING_PATH) as JSON if ResourceLoader.exists(LIGHTING_PATH) else null
	if json == null or not json.data is Dictionary or not (json.data as Dictionary).get("stages") is Dictionary:
		push_error("[Stage] 無法讀取舞台光照表：%s" % LIGHTING_PATH)
		return _lighting_table
	_lighting_table = json.data["stages"]
	return _lighting_table


## 這個舞台實際用的環境光與光源：舞台檔自己寫的優先，其次是光照表。
static func lighting(id: StringName) -> Dictionary:
	var def := definition(id)
	if def.has("ambient") or def.has("lights"):
		return def
	var entry: Variant = lighting_table().get(String(id))
	if not entry is Dictionary:
		return {}
	var result := {}
	if entry.has("ambient"):
		result["ambient"] = entry["ambient"]
	if entry.has("lights"):
		result["lights"] = entry["lights"]
	return result


## 舞台上可以站的那一面的後緣與前緣（光照表的 floor_range: [後緣 y, 前緣 y]）：人的影子只畫在這裡面，不會蓋到牆上或地板的正面。
## 地板夠深的舞台不用寫；寫錯就記錄並當成沒寫。
static func floor_range(id: StringName) -> Vector2:
	var open := Vector2(-INF, INF)
	var entry: Variant = lighting_table().get(String(id))
	if not entry is Dictionary or not entry.has("floor_range"):
		return open
	var range_def: Variant = entry["floor_range"]
	if range_def is Array and range_def.size() == 2 and (range_def[0] is float or range_def[0] is int) and (range_def[1] is float or range_def[1] is int) \
			and float(range_def[0]) < float(range_def[1]):
		return Vector2(float(range_def[0]), float(range_def[1]))
	push_warning("[Stage] %s 的 floor_range 要是 [後緣 y, 前緣 y]，影子改用平常的大小：%s" % [id, range_def])
	return open


## 有演員登場的舞台的光要說得通（NE-503）：有環境光、有一盞標成 key 的主光，主光和畫裡登記的光源（source）同一個方向、同一個顏色。
## focus 是演員站的那一帶（舞台座標），從那裡看主光與光源的方向。回傳空字串代表通過。
static func lighting_consistency_problem(id: StringName, focus: Vector2) -> String:
	var lit := lighting(id)
	if not lit.has("ambient"):
		return "舞台 %s 有演員卻沒有環境光：演員會是全白、像貼上去的（在 %s 登記 ambient）" % [id, LIGHTING_PATH]
	var issues := lighting_problems(lit)
	if not issues.is_empty():
		return "舞台 %s 的光照資料無效：%s" % [id, "; ".join(issues)]
	var key: Dictionary = {}
	for entry: Variant in lit.get("lights", []):
		if entry is Dictionary and entry.get("role", "") == "key":
			key = entry
	if key.is_empty():
		return "舞台 %s 沒有標成 key 的主光" % id
	var entry: Variant = lighting_table().get(String(id), {})
	var source: Variant = (entry as Dictionary).get("source") if entry is Dictionary else lit.get("source")
	if not source is Dictionary or not source.get("pos") is Array or not source.get("color") is String or str(source.get("what", "")).strip_edges().is_empty():
		return "舞台 %s 沒有登記畫裡的主光源（source：pos、color、what）" % id
	var to_key := StageLayers.vec2_of(key["pos"]) - focus
	var to_source := StageLayers.vec2_of(source["pos"]) - focus
	if to_key.length() < 1.0 or to_source.length() < 1.0:
		return "舞台 %s 的主光或光源和演員站的位置重疊，量不出方向" % id
	var angle := rad_to_deg(absf(to_key.angle_to(to_source)))
	if angle > KEY_SOURCE_MAX_ANGLE:
		return "舞台 %s 的主光方向和畫裡的%s差 %.0f 度（上限 %.0f）：角色受光和背景的光源對不上" % [id, source["what"], angle, KEY_SOURCE_MAX_ANGLE]
	var chroma := _chroma(Color(key["color"])).distance_to(_chroma(Color(source["color"])))
	if chroma > KEY_SOURCE_MAX_CHROMA:
		return "舞台 %s 的主光顏色 %s 和畫裡的%s %s 不同（色度差 %.2f，上限 %.2f）" % [id, key["color"], source["what"], source["color"], chroma, KEY_SOURCE_MAX_CHROMA]
	return ""


## 去掉亮度的顏色（各色版除以最大值），比較兩個光的色相與飽和度。
static func _chroma(color: Color) -> Vector3:
	var peak := maxf(maxf(color.r, color.g), maxf(color.b, 0.0001))
	return Vector3(color.r / peak, color.g / peak, color.b / peak)


## Stage lights are explicit, bounded local sources, never inferred from decorative glow.
static func lighting_problems(def: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	if def.has("ambient") and (not def["ambient"] is String or not Color.html_is_valid(def["ambient"]) or Color(def["ambient"]).a != 1.0):
		problems.append("stage ambient must be an opaque HTML color")
	var lights: Variant = def.get("lights", [])
	if not lights is Array or lights.size() > 8:
		problems.append("stage lights must be an array of at most eight local sources")
		return problems
	for i in lights.size():
		var entry: Variant = lights[i]
		if not entry is Dictionary:
			problems.append("stage light %d must be an object" % i)
			continue
		var pos: Variant = entry.get("pos")
		if not pos is Array or pos.size() != 2 or not StageLayers._finite(pos[0]) or not StageLayers._finite(pos[1]) or absf(float(pos[0])) > 8192.0 or absf(float(pos[1])) > 8192.0:
			problems.append("stage light %d pos must contain two finite stage coordinates" % i)
		for key: String in ["radius", "energy"]:
			var limit := 1024.0 if key == "radius" else LightKit.CHARACTER_LIGHT_CAP_MAX
			if not StageLayers._finite(entry.get(key)) or float(entry[key]) <= 0.0 or float(entry[key]) > limit:
				problems.append("stage light %d %s must be finite and within (0, %s]" % [i, key, limit])
		if not entry.get("color") is String or not Color.html_is_valid(entry["color"]) or Color(entry["color"]).a != 1.0:
			problems.append("stage light %d color must be an opaque HTML color" % i)
		if entry.has("role") and not entry["role"] in ["key", "fill", "rim", "practical"]:
			problems.append("stage light %d role must be key, fill, rim or practical" % i)
	return problems


## 燈光狀態（light_states）的資料檢查：環境光是顏色、lights 是每盞光的亮度倍率（0～2，最多跟舞台光一樣多盞）、
## layers 只能指到這個舞台有名字的圖層，不透明度 0～1。
static func light_state_problems(id: StringName, def: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	if not def.has("light_states"):
		return problems
	var states: Variant = def["light_states"]
	if not states is Dictionary or (states as Dictionary).is_empty() or (states as Dictionary).size() > 8:
		problems.append("過場場景 %s 的 light_states 要是 1～8 個具名狀態" % id)
		return problems
	var named := {}
	for layer: Variant in def.get("layers", []):
		if layer is Dictionary and layer.has("id"):
			named[str(layer["id"])] = true
	var light_count := (lighting(id).get("lights", []) as Array).size() if lighting(id).get("lights", []) is Array else 0
	for state: Variant in states:
		var entry: Variant = states[state]
		var where := "過場場景 %s 的燈光狀態「%s」" % [id, state]
		if not entry is Dictionary:
			problems.append(where + "不是物件")
			continue
		if entry.has("ambient") and (not entry["ambient"] is String or not Color.html_is_valid(entry["ambient"])):
			problems.append(where + "的 ambient 不是顏色")
		var lights: Variant = entry.get("lights", [])
		if not lights is Array or (lights as Array).size() > light_count:
			problems.append(where + "的 lights 要是陣列，最多 %d 盞" % light_count)
		else:
			for value: Variant in lights:
				if not StageLayers._finite(value) or float(value) < 0.0 or float(value) > 2.0:
					problems.append(where + "的 lights 倍率要在 0～2")
		var layer_alpha: Variant = entry.get("layers", {})
		if not layer_alpha is Dictionary:
			problems.append(where + "的 layers 要是物件")
			continue
		for layer_id: Variant in layer_alpha:
			if not named.has(str(layer_id)):
				problems.append(where + "指到不存在的圖層「%s」" % layer_id)
			elif not StageLayers._finite(layer_alpha[layer_id]) or float(layer_alpha[layer_id]) < 0.0 or float(layer_alpha[layer_id]) > 1.0:
				problems.append(where + "的圖層「%s」不透明度要在 0～1" % layer_id)
	return problems


static func _parent_problems(id: StringName, layers: Array) -> PackedStringArray:
	var problems := PackedStringArray()
	var named := {}
	var edges := {}
	for layer: Variant in layers:
		if layer is Dictionary and layer.get("id") is String:
			named[layer["id"]] = layer
	for layer: Variant in layers:
		if not layer is Dictionary or not layer.has("parent_prop") or not StageSpriteGeometry.problem(layer).is_empty():
			continue
		if edges.size() >= 8:
			problems.append("stage %s exceeds eight parent-prop links" % id)
			break
		var parent: Dictionary = named.get(layer["parent_prop"], {})
		var point := StageLayers.vec2_of(layer["anchor"])
		var frame := StageSpriteGeometry.source_frame(parent)
		var inside := frame.has_area() and point.x >= frame.position.x and point.y >= frame.position.y and point.x <= frame.end.x and point.y <= frame.end.y
		if parent.get("kind") != "sprite" or not inside:
			problems.append("stage %s prop %s has a missing parent or an anchor outside its source region" % [id, layer["id"]])
		edges[layer["id"]] = layer["parent_prop"]
	for child: String in edges:
		var current := child
		var seen := {}
		while edges.has(current):
			if seen.has(current):
				problems.append("stage %s has a cyclic prop anchor at %s" % [id, child])
				break
			seen[current] = true
			current = edges[current]
	return problems


## 舞台的大小（邏輯像素）。
const STAGE_SIZE := Vector2(640, 360)
## 開了 life 的圖層蓋住舞台面積的比例達到這個值，就是整張背景。
const LIFE_MAX_COVER := 0.9


## 這一層開了 life（窗光閃爍：每 16 像素一格、約兩成的格子忽明忽暗），而且大到蓋住整個舞台：
## 整張背景都會出現一格一格的深色方塊（像破圖）。life 只能用在窗光、信標這類小面積或只在窗戶處有亮度的層。
static func life_covers_stage(layer: Dictionary) -> bool:
	if not bool(layer.get("life", false)):
		return false
	var native := RigLibrary.texture_size(str(layer.get("path", "")))
	if native == Vector2.ZERO:
		return false
	var size := native * StageLayers.sprite_scale_for_width(layer, native.x)
	return size.x * size.y >= STAGE_SIZE.x * STAGE_SIZE.y * LIFE_MAX_COVER


## 建立舞台節點：back／actors／front 三組，由底到頂。
static func build(id: StringName) -> Stage:
	var def := definition(id)
	var stage := Stage.new()
	stage.stage_id = id
	stage.configure_lighting(lighting(id))
	# 前景的程式形狀沒寫 traces（描的是畫裡的什麼）：照畫，記錄一次（NE-551）。
	if not _untraced_logged.has(id):
		_untraced_logged[id] = true
		var untraced := untraced_front(id)
		if not untraced.is_empty():
			push_warning("[Stage] %s：前景的程式形狀沒寫 traces（%s），見 LAYER_ORDER.md §3.4" % [path_of(id), ", ".join(untraced)])
	var layers: Variant = def.get("layers", [])
	if typeof(layers) == TYPE_ARRAY:
		var index := 0
		for layer_def: Variant in layers:
			index += 1
			if typeof(layer_def) != TYPE_DICTIONARY:
				continue
			var anchor_issue := ScenerySupport.stage_anchor_issue(layer_def, def)
			if not anchor_issue.is_empty():
				push_warning("[Stage] %s 第 %d 層支撐無效（%s），已略過" % [id, index, anchor_issue])
				continue
			var node := StageLayers.create(layer_def, "場景 %s 第 %d 層" % [id, index])
			if node != null:
				node.set_meta(&"layer_index", index)  # 舞台檔裡的第幾層（遮擋檢查與錯誤訊息指出位置用）
				stage.add_layer(node)
	stage.resolve_prop_parents()
	var cam: Dictionary = def.get("camera", {})
	stage.default_camera_pos = StageLayers.vec2_of(cam.get("pos"), Stage.CENTER)
	stage.default_camera_zoom = float(cam.get("zoom", 1.0))
	stage.floor_y = float(def.get("floor", NAN))
	stage.floor_range = floor_range(id)
	stage.loop = StringName(str(def.get("loop", "")))
	return stage


## 舞台節點：由後往前 back → actors → front。
class Stage:
	extends Node2D

	const CENTER := Vector2(320, 180)

	var stage_id: StringName = &""
	var default_camera_pos := CENTER
	var default_camera_zoom := 1.0
	## 地面線（演員腳底的舞台 y）；舞台資料的 floor 欄位，沒有登記就是 NAN。坐著的演員站起來時腳要落回這條線。
	var floor_y := NAN
	var floor_range := Vector2(-INF, INF)
	## 這個地方一直有的聲音（data/audio/prop_loops.json 的種類）；舞台資料的 loop 欄位。
	var loop: StringName = &""
	var back := Node2D.new()
	var actors := Node2D.new()
	var front := Node2D.new()
	var _props: Dictionary = {}
	var _held: Array[StagePropHold] = []
	var _ambient: CanvasModulate
	var _local_lights: Array[PointLight2D] = []
	var _ambient_color := Color.WHITE
	var _light_energy: Array[float] = []
	var _light_tween: Tween
	## 遠閃照亮的天空（BG-102）：第一次打閃電時建立，插在天空層後面、遠景之前；沒有天空層的舞台（室內）不亮。
	var _sky_flash: Sprite2D
	var _sky_flash_checked := false

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = 10  # 演員（0）完成 IK 後才跟隨掌心。
		set_process(false)
		# 背景各層排在所有演員零件之下、前景各層排在其上；演員零件的 z 從 -9 到 +7（後側的手腳零件比背景預設的 0 還低）。
		back.z_index = WorldLayers.STAGE_BACK
		front.z_index = WorldLayers.STAGE_FRONT
		add_child(back)
		add_child(actors)
		add_child(front)
		actors.y_sort_enabled = true
		actors.child_entered_tree.connect(_actor_entered)

	func _ready() -> void:
		if loop != &"":
			Ambience.prop_loops.hold(self, loop)
		# A stage shares its owner's independent CanvasLayer, not the gameplay canvas.
		var canvas_layer := get_canvas_layer_node()
		var layer := canvas_layer.layer if canvas_layer != null else 0
		for light: PointLight2D in _local_lights:
			light.range_layer_min = layer
			light.range_layer_max = layer

	func configure_lighting(def: Dictionary) -> void:
		if _ambient != null:
			return  # Immutable stage definition is applied once.
		if not def.has("ambient") and not def.has("lights"):
			return
		var issues := StageLibrary.lighting_problems(def)
		if not issues.is_empty():
			push_warning("[Stage] %s local lighting is invalid, retaining white ambient: %s" % [stage_id, "; ".join(issues)])
			return
		_ambient = CanvasModulate.new()
		_ambient.name = "StageAmbient"
		_ambient_color = Color(def.get("ambient", "#ffffff"))
		_ambient.color = _ambient_color
		add_child(_ambient)
		for entry: Dictionary in def.get("lights", []):
			var light := LightKit.create_point_light(Color(entry["color"]), float(entry["radius"]), float(entry["energy"]), false, false)
			light.position = StageLayers.vec2_of(entry["pos"])
			_local_lights.append(light)
			_light_energy.append(light.energy)
			add_child(light)
		for actor: Node in actors.get_children():
			_apply_actor_lighting(actor)

	## 換燈光狀態（NE-508：拉下斷電桿，吊燈和機器的燈一起熄）：舞台檔 light_states 的一項，time 秒內平順換過去。
	## 環境光變了演員的受光也跟著變；圖層用不透明度開關。沒有這個狀態時回傳 false，什麼都不改。
	func set_light_state(state: String, time: float) -> bool:
		var states: Variant = StageLibrary.definition(stage_id).get("light_states", {})
		if not states is Dictionary or not (states as Dictionary).get(state) is Dictionary:
			return false
		var def: Dictionary = states[state]
		if _light_tween != null and _light_tween.is_valid():
			_light_tween.kill()
		_light_tween = create_tween().set_parallel(true)
		_light_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		var span := maxf(time, 0.001)
		if def.has("ambient") and _ambient != null:
			_light_tween.tween_method(_set_ambient, _ambient_color, Color(def["ambient"]), span)
		var lights: Array = def.get("lights", [])
		for i in mini(lights.size(), _local_lights.size()):
			_light_tween.tween_property(_local_lights[i], "energy", _light_energy[i] * float(lights[i]), span)
		var layers: Dictionary = def.get("layers", {})
		for id: Variant in layers:
			var node := prop_node(str(id))
			if node == null:
				continue
			if float(layers[id]) > 0.0 and not node.visible:
				node.modulate.a = 0.0
				set_prop_visible(str(id), true)
			_light_tween.tween_property(node, "modulate:a", float(layers[id]), span)
		return true

	## 舞台上的滴水落一滴（NE-685）；回傳幾秒後碰到水面，沒有滴水的舞台是 0。
	func drip() -> float:
		for group: Node2D in [back, actors, front]:
			for layer: Node in group.get_children():
				if layer is StageLayers._Drip and (layer as StageLayers._Drip).visible:
					return (layer as StageLayers._Drip).drop()
		return 0.0

	func _set_ambient(color: Color) -> void:
		_ambient_color = color
		_ambient.color = color
		for actor: Node in actors.get_children():
			_apply_actor_lighting(actor)

	func _actor_entered(node: Node) -> void:
		if node is CutsceneActor:
			node.stage_lights = _local_lights
			node.stage_floor = floor_range
			# Production builds the rig before entering; fixtures may set it up later.
			var callback := _actor_visual_entered.bind(node)
			if not node.child_entered_tree.is_connected(callback):
				node.child_entered_tree.connect(callback)
			_apply_actor_lighting(node)

	func _actor_visual_entered(node: Node, actor: CutsceneActor) -> void:
		if node is CharacterRig and actor.get_parent() == actors:
			(node as CharacterRig).set_local_lighting(_ambient_color)

	func _apply_actor_lighting(node: Node) -> void:
		if node is CutsceneActor and node.rig != null:
			node.rig.set_local_lighting(_ambient_color)

	func _exit_tree() -> void:
		for hold: StagePropHold in _held:
			hold.release()
		_held.clear()

	func add_layer(node: Node2D) -> void:
		if node.has_meta(&"prop_id"):
			var id := str(node.get_meta(&"prop_id"))
			if _props.has(id):
				push_error("[Stage] %s duplicate prop: %s" % [stage_id, id])
				node.free()
				return
			_props[id] = node
		if node.has_meta(&"actor_slot"):
			# 夾在演員之間的家具（NE-500）：和演員放在同一層容器，z 用那一組演員的起點，前後由演員的 layer 決定。
			node.z_index = WorldLayers.stage_actor_z(int(node.get_meta(&"actor_slot")))
			actors.add_child(node)
			return
		(front if str(node.get_meta(&"depth", "back")) == "front" else back).add_child(node)

	func set_prop_state(id: String, state: String) -> bool:
		return _props.has(id) and _props[id] is StageLayers._Sprite and _props[id].set_prop_state(state)

	## 分格的狀態播到哪裡（0～1）。
	func show_prop_progress(progress: float, id: String) -> void:
		var node := prop_node(id) as StageLayers._Sprite
		if node != null:
			node.show_progress(progress)
			for hold: StagePropHold in _held:
				if hold.prop_id == id:
					hold.update(self)

	func prop_state(id: String) -> String:
		return _props[id].prop_state() if _props.has(id) and _props[id] is StageLayers._Sprite else ""

	func prop_node(id: String) -> Node2D:
		var node: Node2D = _props.get(id)
		return node if is_instance_valid(node) else null

	func set_prop_visible(id: String, value: bool) -> bool:
		var node := prop_node(id)
		if node == null:
			return false
		if not node.has_meta(&"visible_process_mode"):
			node.set_meta(&"visible_process_mode", node.process_mode)
		node.visible = value
		node.process_mode = node.get_meta(&"visible_process_mode") if value else Node.PROCESS_MODE_DISABLED
		return true

	func initial_props(props: Variant) -> String:
		var issue := CutscenePropAction.initial_problem(props)
		if not issue.is_empty():
			return issue
		# 先驗整批，避免壞掉的最後一筆只留下半套爐火／水壺狀態。
		for id: String in props:
			var node := prop_node(id)
			if node == null:
				return "initial prop is not registered: " + id
			var record: Dictionary = props[id]
			if record.has("pos") and node is StageLayers._Sprite and node.anchored():
				return "initial prop cannot move an anchored child: " + id
			if record.has("state") and (not node is StageLayers._Sprite or not node.supports_prop_state(record["state"])):
				return "initial prop state is unavailable: " + id
		for id: String in props:
			var node := prop_node(id)
			var record: Dictionary = props[id]
			if record.has("state"):
				set_prop_state(id, record["state"])
			if record.has("pos"):
				node.position = StageLayers.vec2_of(record["pos"])
			if record.has("angle"):
				node.rotation = float(record["angle"])
			if record.has("visible"):
				set_prop_visible(id, record["visible"])
		return ""

	## 正拿著這個道具的演員；沒人拿回傳 null。
	func prop_holder(id: String) -> CutsceneActor:
		for hold: StagePropHold in _held:
			if hold.prop_id == id:
				return hold.holder()
		return null

	## 拿著這個道具的是哪一隻手（front／back）；沒人拿回傳空字串。
	func prop_holder_hand(id: String) -> StringName:
		for hold: StagePropHold in _held:
			if hold.prop_id == id:
				return hold._hand
		return &""

	func prop_hold(id: String) -> StagePropHold:
		for hold: StagePropHold in _held:
			if hold.prop_id == id:
				return hold
		return null

	## 手在道具之後又對過一次位（扶著東西、摸自己）：手上的東西當格跟上，不慢一拍。
	func follow_hands() -> void:
		for hold: StagePropHold in _held:
			hold.update(self)

	func prop_held(id: String) -> bool:
		return prop_hold(id) != null

	## 限單階持物 DAG：主手 → 道具 → 空閒第二手。持有手先放下才能改綁持物，
	## 不接受自持回授、互持循環或需要另行排序的多階持物依賴。
	func held_contact_problem(actor: CutsceneActor, hand: StringName, target: Node2D) -> String:
		var owns := false
		for hold: StagePropHold in _held:
			if hold.owns_hand(actor, hand):
				owns = true
				break
		if not owns:
			return ""
		# 持有手不能再追受手臂IK驅動的手/臂，否則會把主手→道具的根重新接回依賴。
		var bone := target.get_parent() as Bone2D if is_instance_valid(target) else null
		if bone != null and (bone.name in HumanoidAnimator.ARM_CHAINS[0] or bone.name in HumanoidAnimator.ARM_CHAINS[1]):
			return "holding hand cannot reach an IK-driven arm or hand part; release its prop first"
		for hold: StagePropHold in _held:
			var held := prop_node(hold.prop_id)
			if held == target or (held != null and held.is_ancestor_of(target)):
				return "holding hand must release its prop before reaching a held prop or its anchored child"
		return ""

	func resolve_prop_parents() -> void:
		var count := 0
		for id: String in _props:
			var child := prop_node(id) as StageLayers._Sprite
			if child == null or not child.has_meta(&"parent_prop"):
				continue
			var parent := prop_node(str(child.get_meta(&"parent_prop"))) as StageLayers._Sprite
			count += 1
			var issue := child.anchor_to(parent, child.get_meta(&"anchor")) if count <= 8 else "stage exceeds eight parent-prop links"
			if not issue.is_empty():
				child.hide()
				child.process_mode = Node.PROCESS_MODE_DISABLED
				push_error("[Stage] %s/%s: %s" % [stage_id, id, issue])

	func hold_prop(id: String, actor: CutsceneActor, hand: StringName, source_point: Vector2, follow_rotation := false, hang := Vector2.INF, in_place := false, over_hand := false) -> String:
		if _held.size() >= 8 or prop_held(id):
			return "prop is already held or the eight-prop hold limit was reached"
		for existing: StagePropHold in _held:
			if existing.owns_hand(actor, hand):
				return "hand is already holding another stage prop"
		var sprite := prop_node(id) as StageLayers._Sprite
		if sprite == null:
			return "held prop must be a named stage sprite"
		if sprite.anchored():
			return "anchored child cannot be independently held"
		var hold := StagePropHold.new()
		var issue := hold.setup(id, sprite, actor, hand, source_point, self, follow_rotation, hang, in_place, over_hand)
		if not issue.is_empty():
			return issue
		_held.append(hold)
		hold.update(self)
		set_process(true)
		return ""

	func release_prop(id: String) -> bool:
		for index in _held.size():
			if _held[index].prop_id == id:
				_held[index].release()
				_held.remove_at(index)
				set_process(not _held.is_empty())
				return true
		return false

	func release_actor_props(actor: CutsceneActor) -> void:
		var index := _held.size() - 1
		while index >= 0:
			if _held[index].owns_actor(actor):
				_held[index].release()
				_held.remove_at(index)
			index -= 1
		set_process(not _held.is_empty())

	func _process(delta: float) -> void:
		var index := _held.size() - 1
		while index >= 0:
			if not _held[index].update(self, delta):
				_held.remove_at(index)
			index -= 1
		set_process(not _held.is_empty())

	## 依鏡頭位置更新各層視差：parallax 1 = 隨舞台、0 = 固定在畫面。
	func apply_parallax(camera_pos: Vector2) -> void:
		var offset := camera_pos - CENTER
		for group: Node2D in [back, front]:
			for layer in group.get_children():
				var node := layer as Node2D
				var p := float(node.get_meta(&"parallax", 1.0))
				if p != 1.0:
					node.position = _home(node) + offset * (1.0 - p)

	func _home(node: Node2D) -> Vector2:
		if not node.has_meta(&"home"):
			node.set_meta(&"home", node.position)
		return node.get_meta(&"home")

	## 舞台的閃電（BG-102）：level 0～1、x 是畫面上亮起的位置。只亮天空層（StageLayers 標成 sky 的層），
	## 遠景與演員畫在它前面，變成背光的剪影；不用全畫面的白色疊層。舞台沒有天空層時什麼都不亮。
	## 插畫裡的窗（window_rain 圖層）窗外跟著亮（BG-108）。
	func set_lightning(level: float, x: float) -> void:
		for layer: Node in back.get_children() + front.get_children():
			if layer is StageLayers._WindowRain:
				(layer as StageLayers._WindowRain).set_flash(clampf(level, 0.0, 1.0) if is_finite(level) else 0.0)
		if not _sky_flash_checked:
			_sky_flash_checked = true
			_sky_flash = _create_sky_flash()
		if _sky_flash == null:
			return
		level = clampf(level, 0.0, 1.0) if is_finite(level) else 0.0
		_sky_flash.visible = level > 0.0
		var material := _sky_flash.material as ShaderMaterial
		material.set_shader_parameter(&"level", level * LevelBackground.SKY_FLASH_PEAK)
		material.set_shader_parameter(&"center", Vector2(clampf(x, 0.0, 1.0), 0.14))

	## 天空亮起的那一層（測試用；沒有天空層或還沒打過閃電時是 null）。
	func sky_flash() -> Sprite2D:
		return _sky_flash

	func _create_sky_flash() -> Sprite2D:
		var after := -1
		for i in back.get_child_count():
			if back.get_child(i).get_meta(&"sky", false):
				after = i
		if after < 0:
			return null
		var sprite := Sprite2D.new()
		sprite.name = "SkyFlash"
		sprite.texture = LevelBackground.white_texture()
		sprite.centered = false
		sprite.position = Vector2(-640.0, -540.0)
		sprite.scale = Vector2(1920.0, 1440.0)
		var material := ShaderMaterial.new()
		material.shader = LevelBackground.SKY_FLASH_SHADER
		material.set_shader_parameter(&"use_texture", 0.0)
		sprite.material = material
		sprite.visible = false
		sprite.set_meta(&"kind", "sky_flash")
		sprite.set_meta(&"parallax", 0.0)
		back.add_child(sprite)
		back.move_child(sprite, after + 1)
		return sprite
