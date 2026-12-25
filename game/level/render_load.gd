class_name RenderLoad
extends RefCounted
## 算出目前畫面「會決定顯示卡時間的東西」有多少（NE-581）：不需要顯示卡，無頭的自動測試也能算，拿來擋效能退步。
## 上限在 data/release/render_budget.json；實際的顯示卡時間用 tools/render_cost_probe.tscn --check 在有顯示卡的機器上量。

const VIEW_MARGIN := 32.0
const BUDGET_PATH := "res://data/release/render_budget.json"
const TIER_KEYS: Dictionary[int, String] = {LightQuality.Tier.LOW: "low", LightQuality.Tier.MEDIUM: "medium", LightQuality.Tier.HIGH: "high"}

static var _reads_screen: Dictionary[Shader, bool] = {}


## 每一檔的上限：{ "high": { "load": {...}, "gpu": {...} }, ... }。檔案壞掉時記錯誤並回傳空的。
static func budgets() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUDGET_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[RenderLoad] 讀不到效能上限：%s" % BUDGET_PATH)
		return {}
	return parsed


static func tier_budget(tier: int, part: String) -> Dictionary:
	var entry: Variant = budgets().get(TIER_KEYS.get(tier, ""), {})
	var found: Variant = (entry as Dictionary).get(part, {}) if typeof(entry) == TYPE_DICTIONARY else {}
	return found if typeof(found) == TYPE_DICTIONARY else {}


## 目前鏡頭看到的畫面：
##   lights／shadow_lights  亮著的點光源、其中會投影的
##   light_screens          所有燈照到的面積加起來是幾個畫面（最貴的一項）
##   screen_readers         讀取目前畫面的著色器有幾個在用（每個都要整張複製或重取樣）
##   offscreen_lines        關卡離屏畫面的線數（0＝直接畫在視窗上）
##   drawn_items            會畫東西的節點數（骨頭、碰撞框、射線、遮光板不畫，不算）
static func measure(level: Node) -> Dictionary:
	var viewport := level.get_viewport()
	var view := viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()
	var result := {"lights": 0, "shadow_lights": 0, "light_screens": 0.0, "screen_readers": 0, "offscreen_lines": 0, "drawn_items": 0}
	var stack: Array[Node] = [level]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if (node is CanvasItem and not (node as CanvasItem).visible) or (node is CanvasLayer and not (node as CanvasLayer).visible):
			continue
		stack.append_array(node.get_children())
		if node is PointLight2D:
			_add_light(node as PointLight2D, view, result)
		elif node is RenderScale and (node as RenderScale).world_viewport() != null:
			result["offscreen_lines"] = (node as RenderScale).world_viewport().size.y
		elif node is CanvasItem and not (node is Bone2D or node is CollisionShape2D or node is RayCast2D or node is LightOccluder2D):
			result["drawn_items"] += 1
			var material := (node as CanvasItem).material as ShaderMaterial
			if material != null and reads_screen(material.shader):
				result["screen_readers"] += 1
	result["light_screens"] = snappedf(result["light_screens"], 0.01)
	return result


## 東西（原點往四周 reach 像素）碰不碰得到畫面：看不到的就不必每格重畫，留一段邊所以走進畫面以前就恢復。
static func in_view(item: CanvasItem, reach: float) -> bool:
	var here := item.get_global_transform_with_canvas()
	return item.get_viewport_rect().grow((reach + VIEW_MARGIN) * here.get_scale().y).has_point(here.origin)


static func _add_light(light: PointLight2D, view: Rect2, result: Dictionary) -> void:
	if not light.enabled or light.energy <= 0.0:
		return
	var half := Vector2.ONE * light.texture_scale * LightKit.TEXTURE_SIZE * 0.5
	var shared := view.intersection(Rect2(light.global_position - half, half * 2.0))
	if not shared.has_area():
		return
	result["lights"] += 1
	result["light_screens"] += shared.get_area() / view.get_area()
	if light.shadow_enabled:
		result["shadow_lights"] += 1


static func reads_screen(shader: Shader) -> bool:
	if shader == null:
		return false
	if not _reads_screen.has(shader):
		_reads_screen[shader] = shader.code.contains("hint_screen_texture") and not shader.code.contains("#define NO_REFLECTION")
	return _reads_screen[shader]


## 超過上限的項目，每項一句話；沒有超過就是空的。上限裡有、實際沒有的項目也算錯（名字打錯時不會默默通過）。
static func over_budget(actual: Dictionary, limits: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	for key: String in limits:
		if not actual.has(key):
			problems.append("沒有量到 %s" % key)
		elif float(actual[key]) > float(limits[key]):
			problems.append("%s 是 %s，超過上限 %s" % [key, actual[key], limits[key]])
	return problems
