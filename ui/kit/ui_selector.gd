class_name UiSelector
extends Control
## 選到哪一項（NE-611、NE-639）：左邊一條細的紅紫線跟著焦點滑過去，沒有底、沒有框；滑桿與勾選框是整列下緣一條。
## 只負責畫：慢的是這條線，不是操作。fx.on 是 0 時不建立，由主題的反白塊負責。
##   UiSelector.attach(page, 1)：page 裡取得焦點的按鈕；1 是線排在第幾個子節點（內容要在它後面）。

const MARGIN := 12.0
## 有這個 meta 的按鈕後面是圖（世界地圖上的地方），整塊蓋上去會看不見：只畫下緣的亮線。
const UNDERLINE_ONLY := &"underline_only"
const BAR := preload("res://ui/kit/ui_bar.gdshader")
const THICK := 1.4
## 左邊那條線上下各縮多少（列高的比例）；卡片整張一樣高。
const INSET := 0.2

var _bar := ColorRect.new()
var _target: Control
var _clip: ScrollContainer
var _from := Rect2()
var _rect := Rect2()
var _age := 10.0
## 滑桿與勾選框左邊是名稱、右邊是圖示：線畫在整列下緣。
var _underline := false


static func attach(page: Control, index := 0) -> UiSelector:
	if not UiFx.on():
		return null
	var selector := UiSelector.new()
	page.add_child(selector._bar)
	page.move_child(selector._bar, index)
	page.add_child(selector)
	return selector


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.visible = false
	var material := ShaderMaterial.new()
	material.shader = BAR
	UiStyle.apply_glow(material)
	material.set_shader_parameter(&"margin", MARGIN)
	_bar.material = material


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	var target := _current()
	if target != _target:
		_take(target)
	if _target == null:
		_bar.visible = false
		return
	_age += delta
	var goal := get_global_transform().affine_inverse() * _area_of(_target)
	if _clip != null:
		goal = goal.intersection(get_global_transform().affine_inverse() * _clip.get_global_rect())
	var inset := 0.0 if _target is UiCard else INSET
	goal = Rect2(goal.position.x, goal.end.y + 1.0, goal.size.x, THICK) if _underline \
			else goal.grow_individual(0, -goal.size.y * inset, THICK - goal.size.x, -goal.size.y * inset)
	var calm := UiFx.calm()
	var slide := 1.0 if calm else clampf(_age / UiFx.seconds("slide"), 0.0, 1.0)
	# 前進的那一邊先到、後面那一邊跟上，看起來是滑過去而不是跳過去。
	var lead := 1.0 - pow(1.0 - slide, 3.0)
	var tail := slide * slide * (3.0 - 2.0 * slide)
	var down := goal.position.y >= _from.position.y
	var right := goal.position.x >= _from.position.x
	var start := Vector2(lerpf(_from.position.x, goal.position.x, tail if right else lead), lerpf(_from.position.y, goal.position.y, tail if down else lead))
	var end := Vector2(lerpf(_from.end.x, goal.end.x, lead if right else tail), lerpf(_from.end.y, goal.end.y, lead if down else tail))
	_rect = Rect2(start, end - start)
	_place(_bar, _rect)
	var flowing := UiFx.flowing()
	var material := _bar.material as ShaderMaterial
	material.set_shader_parameter(&"flow", UiFx.seconds("flow") if flowing else 0.0)
	material.set_shader_parameter(&"sheen", 0.05 if flowing else 0.0)
	_bar.modulate.a = clampf(_age / UiFx.FADE, 0.0, 1.0) if calm else 1.0


func _current() -> Control:
	var found := get_viewport().gui_get_focus_owner()
	if found == null or not found.is_visible_in_tree() or not get_parent().is_ancestor_of(found):
		return null
	if not found is Button and not found is Slider:
		return null
	return found


func _take(target: Control) -> void:
	var first := _target == null
	_target = target
	if target == null:
		return
	_underline = _is_control(target)
	_clip = null
	var above := target.get_parent()
	while above != get_parent() and _clip == null:
		_clip = above as ScrollContainer
		above = above.get_parent()
	if target is Button and not _underline:
		# 線由這裡畫，按鈕自己的拿掉，留白不變。
		for state: StringName in [&"focus", &"hover", &"hover_pressed"]:
			if not target.has_theme_stylebox_override(state):
				target.add_theme_stylebox_override(state, UiStyle.empty_box(UiTheme.ROW_PADDING))
	_from = _rect
	if first:  # 第一次出現：從那一列的中間長出來
		_from = get_global_transform().affine_inverse() * _area_of(target)
		_from = Rect2(_from.position + Vector2(0.0, _from.size.y * 0.5), Vector2(THICK, 0.0))
	_age = 0.0


static func _is_control(target: Control) -> bool:
	return target is Slider or target is CheckBox or target is CheckButton or target.has_meta(UNDERLINE_ONLY)


## 滑桿連同左邊的名稱算一整列。
static func _area_of(target: Control) -> Rect2:
	var row := target.get_parent() as HBoxContainer if target is Slider else null
	return (row if row != null else target).get_global_rect()


static func _place(piece: ColorRect, area: Rect2) -> void:
	piece.visible = area.has_area()
	piece.position = area.position - Vector2(MARGIN, MARGIN)
	piece.size = area.size + Vector2(MARGIN, MARGIN) * 2.0
	(piece.material as ShaderMaterial).set_shader_parameter(&"extent", piece.size)
