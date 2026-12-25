class_name RenderScale
extends Node
## 關卡的內部解析度（NE-581）：中、低檔把整個關卡（含泛光與後製）畫進一張較小的離屏畫面再放大，
## HUD、選單與世界裡的說明文字仍用原解析度畫，字不會糊。比例是 1 時完全不作用，和直接畫在視窗上一樣。
##
## 做法：離屏畫面和視窗共用同一個 2D 世界，所以關卡的節點、光源與物理都不搬家，get_viewport() 也不變；
## 只是關卡的根節點改在 WORLD_LAYER，視窗不畫這一層。鏡頭每格照抄。
## 舞台過場蓋滿畫面時（UiLayers.HIDES_LEVEL_GROUP），任何檔位都不畫關卡、後製與泛光。
## 暫停中開著選單時（SceneBackdrop 把關卡模糊壓暗當底），小畫面停在最後一張，不必每格重畫。

## 只給離屏畫面看的可見層。
const WORLD_LAYER := 1 << 10
const FULL_MASK := 0xFFFFFFFF
## 離屏畫面看得到的層：影子輪廓以外的全部（輪廓只給 WallShadows 的小圖）。
const WORLD_MASK := FULL_MASK & ~WallShadows.CASTER_LAYER
## 視窗自己看得到的層：再扣掉關卡。
const WINDOW_MASK := WORLD_MASK & ~WORLD_LAYER
## 再大的視窗也不縮到比這更小。
const MIN_SCALE := 0.4
## 泛光補償：強度乘上（1／比例）的這個次方。模糊的範圍是固定的像素數，畫面越小、發光的細線占的像素越少；三檔拍同一個畫面對照過。
const GLOW_COMPENSATION := 1.0
const FAR_AWAY := Transform2D(Vector2.RIGHT, Vector2.DOWN, Vector2(1.0e6, 1.0e6))
## 放大後的畫面墊在視窗最底下。
const PRESENT_LAYER := -1
const PICTURE_SHADER := preload("res://game/level/render_scale_picture.gdshader")

var _root: CanvasItem
var _post: CanvasLayer
var _viewport: SubViewport
var _present: CanvasLayer
var _sharp: CanvasLayer
var _environment: Environment
## 改畫在原解析度的文字節點。
var _items: Array[CanvasItem] = []
## 新加進場景的節點，畫面送出前整理一次（這時候 top_level 才確定設好了）。
var _added: Array[Node] = []
var _scale := 1.0
var _covered := false
var _still := false


## root 是關卡的根節點；post 是關卡的後製層。
func setup(root: CanvasItem, post: CanvasLayer) -> void:
	name = "RenderScale"
	_root = root
	_post = post
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 排在所有人之後：鏡頭與文字這一格的位置都定了才抄。
	process_priority = 1000


func _ready() -> void:
	Settings.display_changed.connect(_apply_quality)
	get_viewport().size_changed.connect(_apply_quality)
	# 過場在這一格的什麼時候開始或結束都可能，等到真的要畫之前才決定，結束的那一格才不會閃黑。
	RenderingServer.frame_pre_draw.connect(_sync_cover)
	_apply_quality()


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_sync_cover)
	_set_covered(false)
	_deactivate()


## 目前的比例（1＝直接畫在視窗上）。
func current_scale() -> float:
	return _scale


## 離屏畫面（測試與量測用）；沒有作用時是 null。
func world_viewport() -> SubViewport:
	return _viewport


## 視窗高 height 像素、最多畫 lines 條線時的比例。
static func scale_for(lines: int, height: float) -> float:
	return 1.0 if lines <= 0 or height <= lines else maxf(lines / height, MIN_SCALE)


## 畫面實際的像素大小（不含視窗比例不合時的黑邊）。
func _screen_size() -> Vector2:
	var window := get_viewport()
	return window.get_visible_rect().size * window.get_final_transform().get_scale().abs()


func _apply_quality() -> void:
	if not is_inside_tree():
		return
	RenderingServer.environment_glow_set_use_bicubic_upscale(LightQuality.smooth_glow())
	_scale = scale_for(LightQuality.render_lines(), _screen_size().y)
	if _scale >= 1.0:
		_deactivate()
	else:
		LightKit.set_glow_gain(pow(1.0 / _scale, GLOW_COMPENSATION))
		if _viewport == null:
			_activate()
		else:
			_sync()
			_refresh_drawing()


func _activate() -> void:
	var window := get_viewport()
	_viewport = SubViewport.new()
	_viewport.name = "World"
	_viewport.use_hdr_2d = window.use_hdr_2d
	_viewport.gui_disable_input = true
	_viewport.handle_input_locally = false
	_viewport.size_2d_override_stretch = true
	_viewport.canvas_cull_mask = WORLD_MASK
	_viewport.canvas_item_default_texture_filter = window.canvas_item_default_texture_filter
	_viewport.world_3d = World3D.new()
	add_child(_viewport)
	_viewport.world_2d = window.find_world_2d()
	_claim(_root)
	if is_instance_valid(_post):
		_post.custom_viewport = _viewport
	_present = CanvasLayer.new()
	_present.name = "Present"
	_present.layer = PRESENT_LAYER
	var picture := TextureRect.new()
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.texture = _viewport.get_texture()
	var opaque := ShaderMaterial.new()
	opaque.shader = PICTURE_SHADER
	picture.material = opaque
	_present.add_child(picture)
	add_child(_present)
	_sharp = CanvasLayer.new()
	_sharp.name = "SharpText"
	_sharp.layer = UiLayers.POST_PROCESS + 1
	add_child(_sharp)
	_added.assign(_root.find_children("*", "CanvasItem", true, false))
	_refresh_drawing()
	get_tree().node_added.connect(_on_node_added)
	_sort_added()
	_sync()


func _deactivate() -> void:
	if _viewport == null:
		return
	var window := get_viewport()
	get_tree().node_added.disconnect(_on_node_added)
	for item in _items:
		if is_instance_valid(item):
			_restore_text(item)
	_items.clear()
	_added.clear()
	LightKit.set_glow_gain(1.0)
	if is_instance_valid(_post):
		_post.custom_viewport = window  # 引擎不接受 null；指回視窗就和沒設一樣
	# 關卡留在 WORLD_LAYER 上沒關係：視窗又看得到全部的層了。
	window.canvas_cull_mask = FULL_MASK
	_move_world(window.canvas_transform)
	var world := window.find_world_3d()
	if _environment != null and world != null and world.environment == null:
		world.environment = _environment
	_environment = null
	for node: Node in [_viewport, _present, _sharp]:
		node.queue_free()
	_viewport = null
	_present = null
	_sharp = null


## 關卡目前是不是整個不畫（測試與量測用）。
func is_covered() -> bool:
	return _covered


## 關卡是不是停在最後一張（測試與量測用）。
func is_still() -> bool:
	return _still


func _sync_cover() -> void:
	_set_covered(get_tree().get_first_node_in_group(UiLayers.HIDES_LEVEL_GROUP) != null)
	var still := get_tree().paused and SceneBackdrop.is_open(get_tree())
	if still != _still:
		_still = still
		_refresh_drawing()
	if _covered and _viewport == null:
		# 鏡頭一動引擎就會把視窗的關卡畫布移回來，所以每一格都移開。
		_move_world(FAR_AWAY)


func _set_covered(covered: bool) -> void:
	if covered == _covered:
		return
	_covered = covered
	LightKit.environment().glow_enabled = not covered
	if is_instance_valid(_post):
		_post.visible = not covered
	if _viewport != null:
		_refresh_drawing()
	elif not covered:
		_move_world(get_viewport().canvas_transform)


## 小畫面要不要每格畫：被蓋住不畫，停住時只補畫一張（改大小或畫質之後也要再叫一次）。
func _refresh_drawing() -> void:
	if _viewport == null:
		return
	var mode := SubViewport.UPDATE_ALWAYS
	if _covered:
		mode = SubViewport.UPDATE_DISABLED
	elif _still:
		mode = SubViewport.UPDATE_ONCE
	_viewport.render_target_update_mode = mode


## 只在繪圖端移動視窗的關卡畫布；節點、鏡頭與座標換算都不受影響。
func _move_world(where: Transform2D) -> void:
	var window := get_viewport()
	RenderingServer.viewport_set_canvas_transform(window.get_viewport_rid(), window.find_world_2d().canvas, where)


func _process(_delta: float) -> void:
	if _viewport == null:
		return
	if not _added.is_empty():
		_sort_added()
	_sync()


func _sync() -> void:
	var window := get_viewport()
	# 前一個關卡離開時會把視窗恢復原狀，所以每一格確認一次。
	if window.canvas_cull_mask != WINDOW_MASK:
		window.canvas_cull_mask = WINDOW_MASK
	# 泛光跟著關卡在小畫面上算；視窗本身不再算一次。
	var world := window.find_world_3d()
	if world != null and world.environment != null:
		_environment = world.environment
		_viewport.world_3d.environment = _environment
		world.environment = null
	var size := Vector2i((_screen_size() * _scale).round()).max(Vector2i(2, 2))
	if _viewport.size != size:
		_viewport.size = size
		_refresh_drawing()
	var area := Vector2i(window.get_visible_rect().size)
	if _viewport.size_2d_override != area:
		_viewport.size_2d_override = area
	if _viewport.canvas_transform != window.canvas_transform:
		_viewport.canvas_transform = window.canvas_transform
	# 不能用 follow_viewport_enabled：那是跟著視窗的關卡畫布走，下面會把它移到遠處，文字會一起不見。
	if _sharp.transform != window.canvas_transform:
		_sharp.transform = window.canvas_transform
	# 視窗不畫關卡，但引擎仍會替視窗把看得到的燈和它們的影子再算一次：只在繪圖端把視窗的關卡畫布移到遠處，燈就都在畫面外。
	_move_world(FAR_AWAY)
	for i in range(_items.size() - 1, -1, -1):
		if not is_instance_valid(_items[i]) or not _items[i].is_inside_tree():
			_items.remove_at(i)
			continue
		var rid := _items[i].get_canvas_item()
		RenderingServer.canvas_item_set_transform(rid, _items[i].get_global_transform())
		RenderingServer.canvas_item_set_visible(rid, _items[i].is_visible_in_tree())


func _on_node_added(node: Node) -> void:
	if node is CanvasItem:
		_added.append(node)


## 說明文字改掛到原解析度那一層（節點留在原來的位置，只換它畫在哪張畫布上）；
## top_level 與掛在一般 Node 底下的東西沒有畫面上的父層，不會跟著關卡的可見層走，要自己標。
func _sort_added() -> void:
	var canvas := _sharp.get_canvas()
	for node: Variant in _added:
		if not is_instance_valid(node) or not (node as Node).is_inside_tree() or not _root.is_ancestor_of(node as Node):
			continue
		var item := node as CanvasItem
		if item is WorldPrompt or item is MapBubbles or item is DamageNumbers:
			RenderingServer.canvas_item_set_parent(item.get_canvas_item(), canvas)
			if not _items.has(item):
				_items.append(item)
		elif (item.top_level or item.get_parent() is not CanvasItem) and item.get_canvas_layer_node() == null:
			_claim(item)
	_added.clear()


static func _claim(item: CanvasItem) -> void:
	item.visibility_layer = item.visibility_layer & ~1 | WORLD_LAYER


func _restore_text(item: CanvasItem) -> void:
	if not item.is_inside_tree():
		return
	var rid := item.get_canvas_item()
	var parent := item.get_parent() as CanvasItem if not item.top_level else null
	RenderingServer.canvas_item_set_parent(rid, parent.get_canvas_item() if parent != null else item.get_canvas())
	RenderingServer.canvas_item_set_transform(rid, item.get_transform())
	RenderingServer.canvas_item_set_visible(rid, item.visible)
