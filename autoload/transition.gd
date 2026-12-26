extends Node
## 畫面轉場服務：任何畫面都可以「蓋住 → 換內容 → 揭開」。
## 用法：await Transition.play(Transition.Kind.SCAN, func() -> void: _swap_screen())
## 轉場期間遊戲暫停、輸入鎖定；按任意鍵可加速。同時只會有一個轉場，重複呼叫時直接執行內容切換。
## 無頭模式（測試）預設瞬間完成；測試轉場本身時把 instant 設為 false。

enum Kind { FADE, FADE_WHITE, IRIS, SCAN, GLITCH, ELEVATOR, BLINDS, REWIND, LINE }

## 轉場的用途（NE-426）：遊戲流程只用這三種，同一件事永遠是同一種轉場。
## WORLD＝在世界裡換地方（區域之間、讀取、換章、到結算），很短的黑色淡出，玩家幾乎不會注意到；
## SYSTEM＝選單與系統畫面之間（主選單、開始、繼續），青色掃描線；RETRY＝死亡重來：NEST 回溯（NE-472），
## 畫面褪成冷色、幾條錄影帶追蹤線往上捲、暗部從下往上蓋住，沒有色塊與閃光。
## PHONE＝從一座電話亭撥到另一座 (NE-646)：話筒裡的雜訊蓋滿畫面，蓋住的時候也一直在動，不會停在黑畫面。
## 其餘種類只留給過場資料裡有意義的時刻（例如真的在搭電梯）。
const WORLD := Kind.FADE
const SYSTEM := Kind.SCAN
const RETRY := Kind.REWIND
const PHONE := Kind.LINE

signal covered
signal finished

const LAYER := UiLayers.TRANSITION
## 各轉場「蓋住」或「揭開」單程的預設秒數。死亡重來（GLITCH）總長 0.7 秒；世界裡換地方（FADE）單程 0.3 秒（同類遊戲房間之間的淡出約在這個長度）。
const DEFAULT_TIME: Dictionary[int, float] = {
	Kind.FADE: 0.3, Kind.FADE_WHITE: 0.35, Kind.IRIS: 0.5, Kind.SCAN: 0.5,
	Kind.GLITCH: 0.35, Kind.ELEVATOR: 0.7, Kind.BLINDS: 0.45, Kind.REWIND: 0.28,
	Kind.LINE: 0.3,
}
const SKIP_SPEED := 4.0
const CAPTION_FADE := 0.15
## 等待用的字（沒有指定停留時間的）：蓋住超過這麼久才出現；很快就好的換場不閃一下字。
const CAPTION_AFTER := 0.5
## 出現了就至少亮這麼久（含淡入），才讀得到，不是閃一下。
const CAPTION_STAY := 0.4

var instant: bool = false
var _layer: CanvasLayer
var _rect: ColorRect
var _caption: Label
var _caption_tween: Tween
var _caption_since := 0
var _material: ShaderMaterial
var _active := false
var _speed := 1.0
## 完全蓋住時還要繼續動的轉場 (LINE)：蓋住之後過了多久 (秒)。
var _covered_time := 0.0
var _lock_token := 0
## abort 後舊的 await 不能繼續改畫面或結束新轉場。
var _generation := 0
var _owner: WeakRef


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	instant = DisplayServer.get_name() == "headless"
	_layer = CanvasLayer.new()
	_layer.layer = LAYER
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)
	var shader := load("res://ui/transition/transition.gdshader") as Shader
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_rect.visible = false
	if shader != null:
		_material = ShaderMaterial.new()
		_material.shader = shader
		_rect.material = _material
	else:
		push_error("[Transition] 找不到轉場 shader，改用單色淡入淡出。")
		_rect.color = Color.BLACK
	_layer.add_child(_rect)
	# 蓋住時的一行字（回溯編號、讀取說明）用畫面標題的字體（NE-422 的字體階層）。
	_caption = UiKit.styled("", &"title", UiStyle.color(&"ink"), HORIZONTAL_ALIGNMENT_CENTER)
	_caption.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.modulate.a = 0.0
	_rect.add_child(_caption)
	set_process_input(false)
	set_process(false)


## 以名稱（fade、iris、scan…）取得轉場種類；不存在回傳 -1（資料檔指定轉場時用）。
static func kind_from_name(kind_name: String) -> int:
	var index := Kind.keys().find(kind_name.to_upper())
	return index if index < 0 else Kind.values()[index]


func is_active() -> bool:
	return _active


## 換畫面（載入）的轉場正蓋著；過場自己叫的那種不算。
func covers_loading() -> bool:
	return _active and _owner == null


## 蓋住 → 執行 on_covered（換畫面）→ 揭開。on_covered 可以是會 await 的函式。
## center 是光圈中心（0 到 1 的螢幕比例）；caption 在完全蓋住時顯示一行字，揭開之前先淡掉。
## 有 hold（這行字要讓人讀到）就馬上出現；沒有就是等待用的字，等超過 CAPTION_AFTER 才出現。
func play(kind: Kind, on_covered: Callable, duration := -1.0, center := Vector2(0.5, 0.5),
		caption := "", hold := 0.0) -> void:
	if instant or _active or not is_inside_tree():
		await _run(on_covered)
		return
	kind = _resolve_kind(kind)
	var half: float = duration if duration > 0.0 else _default_time(kind)
	_begin()
	var generation := _generation
	await _sweep(kind, half, center, true)
	if generation != _generation:
		return
	_show_caption(caption, 0.0 if hold > 0.0 else CAPTION_AFTER)
	covered.emit()
	if generation != _generation:
		return
	await _run(on_covered)
	if generation != _generation:
		return
	# 換畫面時關卡可能解除暫停；揭開前再鎖一次，揭開完才還原。
	GameplayLock.maintain_pause()
	if hold > 0.0:
		await _wait(hold)
		if generation != _generation:
			return
	await _fade_caption()
	if generation != _generation:
		return
	await _sweep(kind, half, center, false)
	if generation != _generation:
		return
	_end()


## 只蓋住（例如演出開頭）；之後用 reveal 揭開。
func cover(kind: Kind, duration := -1.0, center := Vector2(0.5, 0.5), caption := "", owner: Node = null) -> void:
	if instant or _active or not is_inside_tree():
		return
	kind = _resolve_kind(kind)
	_begin(owner)
	var generation := _generation
	await _sweep(kind, duration if duration > 0.0 else _default_time(kind), center, true)
	if generation != _generation:
		return
	_show_caption(caption, CAPTION_AFTER)
	covered.emit()
	# 蓋住期間維持 _active，直到 reveal。


func reveal(kind: Kind, duration := -1.0, center := Vector2(0.5, 0.5)) -> void:
	if not _active:
		return
	kind = _resolve_kind(kind)
	var generation := _generation
	await _fade_caption()
	if generation != _generation:
		return
	await _sweep(kind, duration if duration > 0.0 else _default_time(kind), center, false)
	if generation != _generation:
		return
	_end()


## 立刻清掉轉場（場景被強制替換、或測試收尾時用）。
func abort() -> void:
	if not _active:
		return
	_end()


## 演出被跳過或刪除時，只能清掉它自己啟動的 cover；不干涉外層換畫面。
func abort_owned(owner: Node) -> void:
	if _owner != null and _owner.get_ref() == owner:
		abort()


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		if event.is_pressed():
			_speed = SKIP_SPEED
	get_viewport().set_input_as_handled()


func _begin(owner: Node = null) -> void:
	_generation += 1
	_owner = weakref(owner) if owner != null else null
	_active = true
	_speed = 1.0
	_lock_token = GameplayLock.acquire(self)
	_rect.visible = true
	set_process_input(true)
	_set_progress(0.0, 0.0)


func _end() -> void:
	_generation += 1
	_owner = null
	_active = false
	_rect.visible = false
	_show_caption("", 0.0)
	set_process_input(false)
	set_process(false)
	GameplayLock.release(_lock_token)
	_lock_token = 0
	finished.emit()


## 只有蓋住還要動的轉場 (LINE) 會開：換地方要讀檔時，雜訊不會停住。
func _process(delta: float) -> void:
	_covered_time += delta
	_set_progress(1.0, _covered_time)


func _run(callback: Callable) -> void:
	if callback.is_valid():
		await callback.call()


## 減少閃光：雜訊與閃白降級成淡入淡出。
func _resolve_kind(kind: Kind) -> Kind:
	if Settings.get_reduce_flashes() and (kind == Kind.GLITCH or kind == Kind.FADE_WHITE):
		return Kind.FADE
	# 回溯的追蹤線會捲動：「減少動態」時改成淡出。
	if Settings.get_reduce_ui_motion() and kind == Kind.REWIND:
		return Kind.FADE
	return kind


func _sweep(kind: Kind, seconds: float, center: Vector2, closing: bool) -> void:
	var generation := _generation
	set_process(false)
	_configure(kind, center, closing)
	var from := 0.0 if closing else 1.0
	var to := 1.0 if closing else 0.0
	var elapsed := 0.0
	var total := maxf(seconds, 0.01)
	while elapsed < total:
		var delta := get_process_delta_time() * _speed
		elapsed += delta
		var t := clampf(elapsed / total, 0.0, 1.0)
		_set_progress(lerpf(from, to, _ease(t)), elapsed)
		await get_tree().process_frame
		if not is_inside_tree() or generation != _generation:
			return
	_set_progress(to, elapsed)
	_covered_time = elapsed
	set_process(closing and kind == Kind.LINE)


func _wait(seconds: float) -> void:
	var generation := _generation
	var left := seconds
	while left > 0.0 and is_inside_tree() and generation == _generation:
		left -= get_process_delta_time() * _speed
		await get_tree().process_frame


static func _default_time(kind: Kind) -> float:
	return DEFAULT_TIME.get(kind, 0.5)


static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


func _configure(kind: Kind, center: Vector2, closing: bool) -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"kind", int(kind))
	_material.set_shader_parameter(&"center", center)
	_material.set_shader_parameter(&"flip", 0.0 if closing else 1.0)
	_material.set_shader_parameter(&"seed", randf() * 10.0)
	var tint := Color.WHITE if kind == Kind.FADE_WHITE else Color.BLACK
	_material.set_shader_parameter(&"tint", tint)
	_material.set_shader_parameter(&"accent", UiStyle.color(&"accent"))
	# 減少閃光或減少動態時，話筒雜訊換成幾乎不動、明暗差很小的細點。
	_material.set_shader_parameter(&"calm", 1.0 if Settings.get_reduce_flashes() or Settings.get_reduce_ui_motion() else 0.0)
	var size := _rect.get_viewport_rect().size
	_material.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))


func _set_progress(progress: float, time_s: float) -> void:
	if _material != null:
		_material.set_shader_parameter(&"progress", progress)
		_material.set_shader_parameter(&"time_s", time_s)
	else:
		_rect.color = Color(0, 0, 0, progress)


func _show_caption(text: String, after: float) -> void:
	if _caption_tween != null:
		_caption_tween.kill()
	_caption.modulate.a = 0.0
	_caption.text = text
	if text.is_empty():
		return
	_caption_tween = create_tween()
	_caption_tween.tween_interval(after)
	_caption_tween.tween_callback(func() -> void: _caption_since = Time.get_ticks_msec())
	_caption_tween.tween_property(_caption, "modulate:a", 1.0, CAPTION_FADE)


## 揭開之前先把字淡掉，畫面打開時不會還疊著字。還沒出現就不用等。
func _fade_caption() -> void:
	var generation := _generation
	if _caption.modulate.a > 0.0:
		await _wait(CAPTION_STAY - (Time.get_ticks_msec() - _caption_since) / 1000.0)
		if generation != _generation:
			return
	if _caption_tween != null:
		_caption_tween.kill()
	while _caption.modulate.a > 0.0 and is_inside_tree() and generation == _generation:
		_caption.modulate.a = move_toward(_caption.modulate.a, 0.0, get_process_delta_time() * _speed / CAPTION_FADE)
		await get_tree().process_frame
