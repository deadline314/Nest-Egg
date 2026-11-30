class_name WeatherLights
extends RefCounted
## 天氣用的場景光（BG-105）：畫面附近亮著的場景光源（燈、霓虹與會發光的擺設，LightKit.SCENE_LIGHTS），
## 給濕地面的倒影與「燈下的雨絲亮一點」用。每 REFRESH 秒重找一次光源節點，每影格只讀它們目前的位置、顏色、亮度，
## 寫進固定大小的陣列（MAX 盞），交給著色器。同一影格多次呼叫只算一次。

const MAX := 12
const REFRESH := 0.25
## 畫面外多遠的光源還算（像素）：燈在畫面外，它的倒影與照亮的雨可能在畫面內。
const REACH := 160.0

## 每一盞：x、y、半徑、亮度（能量 × 是否開著）；顏色（alpha 放發光體的寬度，像素：招牌、燈箱這種面光源的倒影要和它一樣寬，
## 一般的燈是 0，倒影用預設的細寬度）。只讀前 count 個。
static var positions := PackedVector4Array()
static var colors := PackedColorArray()
static var count := 0

static var _lights: Array[Node] = []
static var _next_refresh := 0.0
static var _frame := -1


## 依目前的鏡頭範圍更新清單；回傳亮著、在畫面附近的光源數。
static func update(tree: SceneTree, view: Rect2) -> int:
	var frame := Engine.get_process_frames()
	if frame == _frame:
		return count
	_frame = frame
	if positions.size() != MAX:
		positions.resize(MAX)
		colors.resize(MAX)
	var now := Time.get_ticks_msec() * 0.001
	if now >= _next_refresh:
		_next_refresh = now + REFRESH
		_lights.clear()
		if tree != null:
			_lights = tree.get_nodes_in_group(LightKit.SCENE_LIGHTS)
	count = 0
	var reach := view.grow(REACH)
	for node in _lights:
		if not is_instance_valid(node):
			continue
		var light := node as PointLight2D
		if light == null or not light.enabled or not light.is_visible_in_tree() or light.energy <= 0.01:
			continue
		var at := light.global_position
		if not reach.has_point(at):
			continue
		var radius := light.texture_scale * (float(light.texture.get_width()) * 0.5 if light.texture != null else 64.0)
		positions[count] = Vector4(at.x, at.y, radius, light.energy)
		colors[count] = Color(light.color, source_width(light))
		count += 1
		if count >= MAX:
			break
	return count


## 給測試：清掉快取（換關卡時節點已經不在了）。
static func reset() -> void:
	_lights.clear()
	_next_refresh = 0.0
	_frame = -1
	count = 0


## 發光體本身的寬度（像素）：掛在擺設上的光（直式招牌、燈箱、販賣機）用擺設的寬度，霓虹招牌用招牌的寬度，其他（燈）是 0。
static func source_width(light: PointLight2D) -> float:
	var owner := light.get_parent()
	if owner is PropNode and (owner as PropNode).data != null:
		return (owner as PropNode).data.size.x
	if owner is NeonSign:
		return (owner as NeonSign)._size.x
	return 0.0
