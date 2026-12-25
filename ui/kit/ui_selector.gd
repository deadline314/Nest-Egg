class_name UiSelector
extends Control
## 選取列（NE-611）：一條漸層底跟著目前選到的那一列滑過去，字被掃描線刷出來；確認時沿著邊緣跳一次電弧。
## 只負責畫：選到誰由焦點或 pick 決定，慢的是這條底，不是操作。fx.on 是 0 時不建立，由主題的反白塊負責。
##   UiSelector.attach(page, 1)：page 裡取得焦點的按鈕；1 是底色排在第幾個子節點（內容要在它後面）。

const MARGIN := 12.0
## 有這個 meta 的按鈕後面是圖（世界地圖上的地方），整塊蓋上去會看不見：只畫下緣的亮線。
const UNDERLINE_ONLY := &"underline_only"
const BAR := preload("res://ui/kit/ui_bar.gdshader")

## 不看焦點時由呼叫端回傳目前選到的控制項（背包的清單列）。
var pick := Callable()

var _bar := ColorRect.new()
var _curtain := ColorRect.new()
var _target: Control
var _clip: ScrollContainer
var _from := Rect2()
var _rect := Rect2()
var _age := 10.0
var _pulse := 1.0
## 滑桿與勾選框自己有亮色的圖示，蓋上漸層會看不見：只在整列下緣畫一條亮線。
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
	z_index = 1
	for piece: ColorRect in [_bar, _curtain]:
		piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
		piece.visible = false
		var material := ShaderMaterial.new()
		material.shader = BAR
		UiStyle.apply_glow(material)
		material.set_shader_parameter(&"margin", MARGIN)
		material.set_shader_parameter(&"chroma", UiStyle.value("fx", "chroma"))
		material.set_shader_parameter(&"brackets", UiStyle.value("fx", "brackets"))
		piece.material = material
	add_child(_curtain)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _enter_tree() -> void:
	UiCue.connect_listener(_on_cue)


func _exit_tree() -> void:
	UiCue.disconnect_listener(_on_cue)


func _process(delta: float) -> void:
	var target := _current()
	if target != _target:
		_take(target)
	if _target == null:
		_bar.visible = false
		_curtain.visible = false
		return
	_age += delta
	var goal := get_global_transform().affine_inverse() * _area_of(_target)
	if _clip != null:
		goal = goal.intersection(get_global_transform().affine_inverse() * _clip.get_global_rect())
	if _underline:
		goal = Rect2(goal.position.x, goal.end.y + 1.0, goal.size.x, 2.0)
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
	var reveal := 1.0 if calm else clampf((_age - UiFx.seconds("slide") * 0.4) / UiFx.seconds("reveal"), 0.0, 1.0)
	_place(_bar, _rect)
	var flowing := UiFx.flowing()
	for piece: ColorRect in [_bar, _curtain]:
		(piece.material as ShaderMaterial).set_shader_parameter(&"flow", UiFx.seconds("flow") if flowing else 0.0)
	_bar.modulate.a = clampf(_age / UiFx.FADE, 0.0, 1.0) if calm else 1.0
	(_bar.material as ShaderMaterial).set_shader_parameter(&"sheen", 0.05 if flowing else 0.0)
	(_bar.material as ShaderMaterial).set_shader_parameter(&"lock_in", 1.0 if calm else clampf(_age / 0.3, 0.0, 1.0))
	_curtain.visible = reveal < 1.0 and not _underline and _rect.has_area()
	if _curtain.visible:
		_place(_curtain, _rect)
		(_curtain.material as ShaderMaterial).set_shader_parameter(&"cover_from", reveal)
	if _pulse < 1.0:
		_pulse = minf(1.0, _pulse + delta / UiFx.seconds("pulse"))
		queue_redraw()


func _current() -> Control:
	var found: Control = pick.call() if pick.is_valid() else get_viewport().gui_get_focus_owner()
	if found == null or not found.is_visible_in_tree() or not get_parent().is_ancestor_of(found):
		return null
	if not pick.is_valid() and (not found is Button and not found is Slider):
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
		# 底由這裡畫，按鈕自己的反白塊拿掉，留白不變。
		for state: StringName in [&"focus", &"hover", &"hover_pressed"]:
			if not target.has_theme_stylebox_override(state):
				target.add_theme_stylebox_override(state, UiStyle.empty_box(UiTheme.ROW_PADDING))
	if target is UiCard and not (target as UiCard).pressed.is_connected(spark):
		(target as UiCard).pressed.connect(spark)
	_from = _rect
	if first:
		_from = get_global_transform().affine_inverse() * _area_of(target)
		_from.size.x = 0.0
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


func _on_cue(cue: StringName, _source: Node) -> void:
	if cue == &"ui_confirm" and _target != null and _target.is_visible_in_tree():
		spark()


## 確認：邊緣一次短電弧，背景走線往外送一圈脈衝。
func spark() -> void:
	if UiFx.calm():
		return
	_pulse = 0.0
	UiFx.pulse(_rect.get_center() / size)


func _draw() -> void:
	if _pulse >= 1.0:
		return
	var tint := UiStyle.color(&"spark")
	var head := lerpf(-0.1, 1.25, _pulse) * _rect.size.x
	for side: float in [-1.0, 1.0]:
		var y := _rect.position.y if side < 0.0 else _rect.end.y
		var points := PackedVector2Array()
		var x := maxf(0.0, head - 70.0)
		while x < minf(head, _rect.size.x):
			points.append(Vector2(_rect.position.x + x, y + randf_range(-3.5, 3.5) + side * 2.0))
			x += randf_range(4.0, 9.0)
		if points.size() > 1:
			draw_polyline(points, Color(tint, 0.35 * (1.0 - _pulse)), 3.0)
			draw_polyline(points, Color(tint, 1.0 - _pulse * 0.6), 1.0)
