extends Node2D
## 櫃子倒下時滑出來的抽屜（NE-662）：面板和卷宗是櫃子自己的圖，抽屜口、側板和撒在地上的紙另外畫（tools/assets/cabinet_drawers.py）。
## 位置與滑多遠寫在 prop_impacts.json 的 drawers；沒寫的櫃子沒有抽屜。

## 倒到這個程度抽屜才開始滑（0＝站著，1＝躺平）。
const SLIDES_FROM := 0.3
## 影子比面板再低多少（世界像素）。
const SHADOW := 0.4
## 面板朝下的那一邊最多低多少：再低就穿過地面了。面板往前垂下來，看起來變窄，露出來的是抽屜的側板。
const DROOP := 1.0

var _prop: PropNode
var _entry: Dictionary
var _side := 1.0
var _art: Texture2D
## 圖上的位置照原圖的大小寫；匯入時縮小過的，取圖的地方跟著縮。
var _shrunk := 1.0
## 每個抽屜：[整個會動的, 側板, 滑多遠, 轉幾度, 影子]
var _drawers: Array[Array] = []


## 沒有寫抽屜、或圖讀不到就回傳 null，照原本那樣倒。
static func attach(prop: PropNode, entry: Dictionary, side: float) -> Node2D:
	if entry.is_empty():
		return null
	var art := RigLibrary.optional_texture(str(entry.get("picture", "")))
	if art == null:
		push_error("[PropDrawers] %s 讀不到 %s，倒下時抽屜不會滑出來" % [prop.data.id, entry.get("picture", "")])
		return null
	var node := new()
	node.name = "PropDrawers"
	node._prop = prop
	node._entry = entry
	node._side = -side if prop.flip else side
	node._art = art
	prop.add_child(node)
	return node


func _ready() -> void:
	var body := _prop._sprite
	var full := Vector2(_entry["size"][0], _entry["size"][1])
	_shrunk = body.texture.get_width() / full.x
	scale = body.scale.abs() * _shrunk * Vector2(-1.0 if _prop.flip else 1.0, 1.0)
	position.x = _prop.data.size.x if _prop.flip else 0.0
	add_child(_piece(_art, Rect2(Vector2.ZERO, full), Vector2.ZERO))
	for part: Dictionary in _entry["parts"]:
		var front := _rect(part["front"])
		var files := _rect(part["files"])
		var mover := Node2D.new()
		mover.position = front.get_center()
		var plate := _piece(_art, Rect2(full.x, front.position.y, float(_entry["side_width"]), front.size.y), Vector2.ZERO)
		var shadow := _piece(body.texture, front, front.position - mover.position, _shrunk)
		shadow.self_modulate = Color(0.0, 0.0, 0.0, 0.6)
		mover.add_child(shadow)
		for piece: Rect2 in [files, front]:
			var sprite := _piece(body.texture, piece, piece.position - mover.position, _shrunk)
			sprite.material = body.material  # 同一張圖的同一塊，彈孔也跟著走
			for parameter in PropNode.MARK_PARAMS:
				var mark: Variant = body.get_instance_shader_parameter(parameter)
				if mark != null:
					sprite.set_instance_shader_parameter(parameter, mark)
			mover.add_child(sprite)
		add_child(plate)
		add_child(mover)
		_drawers.append([mover, plate, float(part["slide"]) / absf(scale.x), deg_to_rad(float(part["turn"])), shadow, front])
	slide(0.0)


## leaned：倒了多少（0～1）。抽屜往地面那一邊滑，越後面滑越快。
func slide(leaned: float) -> void:
	var out := pow(clampf(inverse_lerp(SLIDES_FROM, 1.0, leaned), 0.0, 1.0), 1.6)
	for drawer in _drawers:
		var mover: Node2D = drawer[0]
		var plate: Sprite2D = drawer[1]
		var front: Rect2 = drawer[5]
		var far: float = drawer[2] * out
		var low := minf(far, DROOP / absf(scale.x))
		mover.position = front.get_center() + Vector2(_side * (far + low) * 0.5, 0.0)
		mover.scale.x = 1.0 - (far - low) / front.size.x
		mover.rotation = float(drawer[3]) * out
		(drawer[4] as Node2D).position = -front.size * 0.5 + Vector2(_side * SHADOW * out / absf(scale.x), 0.0)
		# 側板從抽屜口接到面板的後緣；多伸進去一點，面板轉的時候不會露出縫。
		plate.visible = far > 0.5
		plate.scale = Vector2(-_side * (far + 5.0) / float(_entry["side_width"]), 1.0)
		plate.position = Vector2((front.position.x if _side > 0.0 else front.end.x) + _side * (far + 5.0), front.position.y)


## 撒在地上的紙：櫃頂那一頭，貼著地面。floor_at 是倒下那一邊的底角（世界座標）。
func spill(floor_at: Vector2, world_side: float) -> void:
	var papers: Dictionary = _entry.get("papers", {})
	if papers.is_empty():
		return
	var box := _rect(papers["rect"])
	var sprite := _piece(_art, box, Vector2.ZERO)
	add_child(sprite)
	var middle := floor_at.x + world_side * _prop.data.size.y * float(papers["along"])
	var flat := Transform2D(0.0, Vector2.ONE * absf(scale.x), 0.0, Vector2(middle, floor_at.y + 0.4) - Vector2(box.size.x * 0.5, box.size.y) * absf(scale.x))
	sprite.transform = get_global_transform().affine_inverse() * flat  # 櫃子倒了、鏡像了，紙還是平貼地面


static func _rect(numbers: Array) -> Rect2:
	return Rect2(numbers[0], numbers[1], numbers[2], numbers[3])


func _piece(from: Texture2D, region: Rect2, at: Vector2, shrunk := 1.0) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = from
	sprite.centered = false
	sprite.region_enabled = true
	sprite.region_rect = Rect2(region.position * shrunk, region.size * shrunk)
	sprite.scale = Vector2.ONE / shrunk
	sprite.position = at
	return sprite
