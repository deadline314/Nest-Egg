class_name StruckLook
extends Node2D
## 設施（電話亭、門、路牌、梯子、升降平台、武器架）被子彈或刀打到的樣子（NE-662）：出材質的聲音與碎屑、圖上留痕跡、抖一下。
## 只管看得到和聽得到的，不影響功能；離開這一區就恢復，不存檔。擺設（PropNode）用 PropImpact，這裡給自己畫、自己動的東西。
## 各自特別的反應（話筒晃、燈閃）接 struck 這個訊號。

## at：打在哪裡（世界座標）；along：從哪個方向來。
signal struck(at: Vector2, along: Vector2)

const SHAKE_SECONDS := 0.34
const SHAKE_SPEED := 46.0
## 同一件多久以內只算一下（毫秒）：霰彈的每一顆不會各響一聲。
const AGAIN_MS := 45
const QUIET_DB := -4.0

static var _materials: Dictionary[String, ShaderMaterial] = {}

## 打得到的範圍（主人的座標）。
var area := Rect2()
var kind: StringName = &"metal"
## 抖多遠（世界像素）；只給 shaken 裡的圖。
var push := 1.3
## 往哪個方向抖（升降平台上下頓一下，其他左右）。
var axis := Vector2.RIGHT
## 擋得住子彈的（閘門）：聲音和碎屑由子彈撞到時出，這裡只跟著反應（Projectile 呼叫 react）；刀照常。
var solid := false
## 門開著的時候沒有東西可以打。
var enabled := true
var shaken: Array[Sprite2D] = []
## 每張圖沒抖時的 offset。
var _rest: Array[Vector2] = []

var _art: Sprite2D
var _marks: Array[Vector4] = []
var _ready_at := 0
var _left := 0.0
var _side := 1.0


## art：留痕跡的圖（沒有就只抖、只出聲）；shaken：會抖的圖。
## listens 關掉的（蒸汽閥、輸送帶馬達）自己有受擊框和聲音，被打到時由主人呼叫 react。
static func attach(owner_node: Node2D, p_area: Rect2, p_kind: StringName, art: Sprite2D = null, p_shaken: Array[Sprite2D] = [], listens := true) -> StruckLook:
	var look := StruckLook.new()
	look.name = "StruckLook"
	look.visible = false   # 自己沒有東西要畫
	look.area = p_area
	look.kind = p_kind
	for sprite in p_shaken:
		if sprite != null:
			look.shaken.append(sprite)
			look._rest.append(sprite.offset)
	if art != null and art.texture != null:
		look._art = art
		art.material = _material(p_kind, art.texture.get_width() * art.scale.x, art.texture.get_width())
	owner_node.add_child(look)
	if listens:
		SwayKick.listen(look, p_area)
	return look


func _ready() -> void:
	set_process(false)


## 被子彈或刀打到（SwayKick.touch 呼叫）。
func grazed(at: Vector2, along: Vector2, blade := false) -> void:
	if solid and not blade:
		return
	var now := Time.get_ticks_msec()
	if now < _ready_at or not enabled or not (get_parent() as CanvasItem).is_visible_in_tree():
		return
	_ready_at = now + AGAIN_MS
	HitFeedback.play(kind, at, -along.normalized(), Palette.WHITE, {"quiet_db": QUIET_DB})
	_mark(at, blade)
	react(at, along)


## 抖一下，通知主人。
func react(at: Vector2, along: Vector2) -> void:
	_side = 1.0 if along.x >= 0.0 else -1.0
	if not Settings.get_reduce_ui_motion() and not shaken.is_empty():
		_left = SHAKE_SECONDS
		set_process(true)
	struck.emit(at, along)


func marks() -> int:
	return _marks.size()


func _mark(at: Vector2, blade: bool) -> void:
	if _art == null or _marks.size() >= PropImpact.MARKS_MAX:
		return
	var frame := _art.get_rect()
	var uv := (_art.to_local(at) - frame.position) / frame.size
	if not Rect2(0.0, 0.0, 1.0, 1.0).has_point(uv):
		return
	if _art.flip_h:
		uv.x = 1.0 - uv.x
	var size := _art.texture.get_size() * _art.scale
	for mark in _marks:
		if ((Vector2(mark.x, mark.y) - uv) * size).length() < PropImpact.MARK_APART:
			return
	_marks.append(Vector4(uv.x, uv.y, float(PropImpact.spec(kind).get("hole", 2.0)), PropImpact.SCARS.find(kind) + (PropImpact.BLADE if blade and kind != &"glass" else 0)))
	PropNode.paint_marks(_art, _marks)


## 圖的 offset 只有這裡會動：主人自己擺 position（開門、升降）也不會打架。
func _process(delta: float) -> void:
	_left = maxf(0.0, _left - delta)
	var away := push * _side * (_left / SHAKE_SECONDS) * cos(_left * SHAKE_SPEED)   # 停下來時剛好是 0
	for i in shaken.size():
		if is_instance_valid(shaken[i]):
			shaken[i].offset = _rest[i] + axis * away / shaken[i].scale.abs().max(Vector2(0.001, 0.001))
	if _left <= 0.0:
		set_process(false)


static func _material(kind_id: StringName, width: float, texels: float) -> ShaderMaterial:
	var density := snappedf(texels / maxf(width, 0.01), 0.01)
	var key := "%s@%s" % [kind_id, density]
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = PropNode.BLEND_SHADER
		material.set_shader_parameter(&"density", density)
		material.set_shader_parameter(&"wood_marks", PropNode.WOOD_MARKS)
		if kind_id == &"glass":
			material.set_shader_parameter(&"glass", Vector4(0.0, 0.0, 1.0, 1.0))
		_materials[key] = material
	return _materials[key]
