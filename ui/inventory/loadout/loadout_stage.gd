class_name LoadoutStage
extends Control
## 三層選單的舞台（NE-639、NE-665）：凜和手上那把武器放在同一個世界裡，只有一個鏡頭在動。
## 第一層看到她整個人，第二層推到武器（拆開），第三層再推到選的那個位置。「減少動態」時改成淡入。
## 名字與連線由頁面畫；這裡回答每個位置現在在畫面上的哪裡。

const DATA := "res://data/ui/loadout_stage.json"
const MOVE := 0.34
const FADE := 0.14
## 鏡頭跟著舉高的手往上帶、再回來的快慢；帶到 LOOK_UP_FULL（邏輯像素）時跟著身體的線全淡掉。
const LOOK_UP_SPEED := 3.0
const LOOK_BACK_SPEED := 6.0
const LOOK_UP_FULL := 24.0
const MID := Vector2(320, 180)
## 第一層：凜的腳底在哪、骨架一單位多大（身高約 1.45 個畫面）、武器放在哪。
const FEET := Vector2(300, 530)
const BODY_UNIT := 9.0
## 畫她的那一塊要放得下抬起來的手和甩開的馬尾，不然會被直直切掉。
const PORTRAIT := Vector2(440, 360)
const PORTRAIT_AHEAD := 30.0  # 手伸向她面對的那一邊，多留一點
const GUN_AT := Vector2(118, 200)
const GUN_BOX := Vector2(168, 54)
const GUN_TILT := deg_to_rad(-7.0)
## 第二層：武器放在哪、放多大。
const APART_AT := Vector2(352, 176)
const APART_BOX := Vector2(456, 128)
## 攤在櫃台的墊布上（NE-614）。
const MAT_AT := Vector2(330, 210)
const MAT_BOX := Vector2(398, 118)
## 第三層：選到的那一塊放在哪；武器一個像素幾個畫面單位（長的零件退遠一點，整塊放得進清單左邊）；身上放大幾倍。
const CLOSE_AT := Vector2(246, 124)
const CLOSE_WIDTH := 290.0
const CLOSE_FAR := 0.3
## 身上的位置放在哪；各自的左右位置寫在資料的 close_x，左下的說明和右邊的清單才不會壓在她身上。
const CLOSE_BODY_AT := Vector2(270, 148)
const CLOSE_GUN := 0.5
const CLOSE_BODY := 1.85
const RIM_BODY := 0.0035
const DIMMED := Color(0.8, 0.79, 0.84)

enum Shot { WHOLE, APART, CLOSE }

## 鏡頭：世界的 at 這一點放在畫面正中，放大幾倍、轉多少。
class View:
	var at := MID
	var zoom := 1.0
	var angle := 0.0

	func _init(point := MID, on_screen := MID, p_zoom := 1.0, p_angle := 0.0) -> void:
		zoom = p_zoom
		angle = p_angle
		at = point - (on_screen - MID).rotated(-angle) / zoom

	func transform() -> Transform2D:
		return Transform2D(angle, Vector2.ONE * zoom, 0.0, MID) * Transform2D(0.0, -at)

static var _data: Dictionary = {}

var gun := LoadoutGun.new()
var shot := Shot.WHOLE
## 在當舖櫃台的墊布上：她不出現，武器躺著。
var on_mat := false:
	set(value):
		on_mat = value
		gun.laid = value
		if value and _tray == null:
			_tray = LoadoutTray.new()
			_world.add_child(_tray)
## 第三層看的是身上的位置還是武器的位置。
var _on_body := false
var _forge: LoadoutForge
var _slot: StringName = &""

var _tray: LoadoutTray  # 墊布上「身上的零件」，只有櫃台才有
var _portrait := HdPortrait.new()
var _world := Node2D.new()
var _behind := Control.new()  # 畫在她後面的連線
var _from := View.new()
var _to := View.new()
var _now := View.new()
var _done := 1.0
var _look_up := 0.0
var _body_rim := ShaderMaterial.new()
var _figure_alpha := 1.0
var _gun_alpha := 1.0


static func data() -> Dictionary:
	if _data.is_empty():
		_data = RigLibrary.load_json(DATA)
	return _data


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	add_child(_behind)
	_portrait.size = PORTRAIT
	add_child(_portrait)
	add_child(_world)
	_world.add_child(gun)
	_body_rim.shader = LoadoutGun.RIM
	_body_rim.set_shader_parameter(&"lit", UiStyle.color(&"glow_a"))
	_body_rim.set_shader_parameter(&"shaded", UiStyle.color(&"glow_c"))
	_body_rim.set_shader_parameter(&"strength", 0.8)
	_portrait.modulate = DIMMED


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait.set_picture_material(_body_rim)
	_apply()


## 連線要畫在她後面時掛在這裡。
func behind() -> Control:
	return _behind


func portrait() -> HdPortrait:
	return _portrait


## 回傳樣子有沒有換。
func show_weapon(weapon: WeaponData) -> bool:
	var changed := gun.show_weapon(weapon, data().get("weapons", {}).get(LoadoutGun.look_of(weapon), {}))
	var fit := minf(GUN_BOX.x / gun.size().x, GUN_BOX.y / (gun.size().y * 0.8))
	gun.transform = Transform2D(GUN_TILT, Vector2.ONE * fit, 0.0, GUN_AT) * Transform2D(0.0, -gun.size() * 0.5)
	return changed


## 重鑄（NE-655）：整把合起來放在中間，演完才叫 done；中途用 skip_forge 跳到結果。
func reforge(weapon: WeaponData, done: Callable) -> void:
	gun.open(false, true)
	_on_body = false
	_go(Shot.CLOSE, View.new(gun.transform * (gun.size() * 0.5), MID, APART_BOX.x / gun.size().x / gun.scale.x, -GUN_TILT), false)
	_forge = LoadoutForge.new(gun)
	_forge.reshaped.connect(show_weapon.bind(weapon))
	_forge.finished.connect(func() -> void:
		_forge = null
		done.call())
	gun.add_child(_forge)


func is_forging() -> bool:
	return _forge != null


func skip_forge() -> bool:
	if _forge == null:
		return false
	_forge.skip()
	return true


func whole(at_once := false) -> void:
	_slot = &""
	_on_body = false
	_go(Shot.WHOLE, View.new(), at_once)


func apart(at_once := false) -> void:
	_slot = &""
	_on_body = false
	var box := MAT_BOX if on_mat else APART_BOX
	var fit := minf(box.x / gun.size().x, box.y / gun.size().y)
	_go(Shot.APART, View.new(gun.transform * (gun.size() * 0.5), MAT_AT if on_mat else APART_AT, fit / gun.scale.x, -GUN_TILT), at_once)


func close_gun(slot: StringName, at_once := false) -> void:
	_slot = slot
	_on_body = false
	gun.open(false, at_once)  # 靠近時整把合起來，換的零件才真的裝到槍上
	var piece := gun.piece(slot)
	var zoom := clampf(CLOSE_WIDTH / piece.size.x, CLOSE_FAR, CLOSE_GUN)
	_go(Shot.CLOSE, View.new(gun.transform * piece.get_center(), CLOSE_AT, zoom / gun.scale.x), at_once)


func close_body(slot: StringName, at_once := false) -> void:
	_slot = slot
	_on_body = true
	if on_mat:
		_go(Shot.CLOSE, View.new(), at_once)
		return
	var x := float(data().get("body", {}).get(String(slot), {}).get("close_x", CLOSE_BODY_AT.x))
	_go(Shot.CLOSE, View.new(_now.transform().affine_inverse() * body_point(slot), Vector2(x, CLOSE_BODY_AT.y), CLOSE_BODY), at_once)


## 她把手舉過頭時鏡頭往上帶了多少（0～1）；跟著身體的線這時候淡掉。
func looking_up() -> float:
	return clampf(_look_up / LOOK_UP_FULL, 0.0, 1.0)


## 墊布上「身上的零件」擺哪幾個位置、能力盒的燈亮什麼顏色。
func lay_body(shown: Array[StringName], lamp: Color) -> void:
	_tray.shown = shown
	_tray.lamp = lamp


## 看向身上的一個位置：需要時轉過來，做那個位置的小動作。空的＝回到平常。
func look_at_body(slot: StringName) -> void:
	if on_mat:
		_tray.focus = slot
		return
	var spot: Dictionary = data().get("body", {}).get(String(slot), {})
	_portrait.face(int(spot.get("facing", 1)))
	_portrait.hold_gesture(StringName(str(spot.get("gesture", ""))))


func body_point(slot: StringName) -> Vector2:
	if on_mat:
		return _world.transform * _tray.point(slot)
	var spot: Dictionary = data().get("body", {}).get(String(slot), {})
	if spot.is_empty():
		return MID
	var at: Array = spot["at"] if _portrait.wears_coat() else spot.get("at_bare", spot["at"])
	return _portrait.position + _portrait.bone_point(_bone(str(spot["bone"])), Vector2(at[0], at[1]))


## 拿槍的右手。
func hand_point() -> Vector2:
	return _portrait.position + _portrait.bone_point(_bone("hand_front"), Vector2(2.2, 0.5))


func is_hand_hidden() -> bool:
	return _portrait.facing != 1


## 骨架的 front 是靠近鏡頭的那隻手：面向右是右手，轉過來就是左手。資料一律照面向右寫。
func _bone(bone: String) -> StringName:
	if _portrait.facing != 1 and (bone.begins_with("arm_") or bone.begins_with("hand_")):
		bone = bone.replace("_front", "_back") if bone.contains("_front") else bone.replace("_back", "_front")
	return StringName(bone)


## 這個位置現在被她的身體擋住：連線要從後面過。
func is_hidden(slot: StringName) -> bool:
	var spot: Dictionary = data().get("body", {}).get(String(slot), {})
	return bool(spot.get("behind", false)) or String(_bone(str(spot.get("bone", "")))).begins_with("arm_back") or slot == &"left_arm" and _portrait.is_turning()


func gun_point(slot: StringName) -> Vector2:
	return _world.transform * gun.transform * gun.anchor(slot)


## 武器在畫面上的範圍（滑鼠點它用）。
func gun_center() -> Vector2:
	return _world.transform * gun.transform * (gun.size() * 0.5)


## 鏡頭走了幾成；名字在快到時才淡入。
func arrival() -> float:
	return _done


func _go(to_shot: Shot, view: View, at_once: bool) -> void:
	shot = to_shot
	gun.open(shot == Shot.APART, at_once)
	_from = _now
	_to = view
	_done = 0.0
	if at_once or Settings.get_reduce_ui_motion():
		_done = 1.0
		if not at_once:
			modulate.a = 0.0
			create_tween().tween_property(self, "modulate:a", 1.0, FADE)
	_apply()


func _process(delta: float) -> void:
	_done = minf(1.0, _done + delta / MOVE)
	var lift := float(data().get("look_up", {}).get(String(_portrait.fidget()), 0.0)) if shot == Shot.WHOLE else 0.0
	_look_up += (lift - _look_up) * (1.0 - exp(-delta * (LOOK_UP_SPEED if lift > 0.0 else LOOK_BACK_SPEED)))
	_apply()


## 倍率照比例走、位置跟著倍率走，看起來就是朝那一點直直推過去。
func _apply() -> void:
	var done := smoothstep(0.0, 1.0, _done)
	_now = View.new()
	_now.zoom = _from.zoom * pow(_to.zoom / _from.zoom, done)
	_now.angle = lerp_angle(_from.angle, _to.angle, done)
	var share := done
	if not is_equal_approx(_from.zoom, _to.zoom):
		share = (1.0 / _from.zoom - 1.0 / _now.zoom) / (1.0 / _from.zoom - 1.0 / _to.zoom)
	_now.at = _from.at.lerp(_to.at, share)
	var camera := _now.transform()
	_world.transform = camera.translated(Vector2(0.0, _forge.jolt())) if _forge != null else camera
	# 看武器時她退出畫面；看她時武器淡掉。
	_figure_alpha = move_toward(_figure_alpha, 1.0 if shot == Shot.WHOLE or _on_body else 0.0, 0.12)
	_gun_alpha = move_toward(_gun_alpha, 0.0 if shot == Shot.CLOSE and _on_body else 1.0, 0.12)
	if on_mat:
		_gun_alpha = 1.0
		_tray.visible = shot == Shot.WHOLE or _on_body
		gun.visible = not _tray.visible
	_world.modulate.a = _gun_alpha
	_portrait.modulate.a = _figure_alpha
	_portrait.visible = _figure_alpha > 0.0 and not on_mat
	var feet := camera * FEET + Vector2(0.0, _look_up)
	_portrait.position.x = clampf((camera * Vector2(FEET.x, 200.0)).x - PORTRAIT.x * 0.5 + PORTRAIT_AHEAD * _portrait.facing, 0.0, MID.x * 2.0 - PORTRAIT.x)
	if _portrait.is_node_ready():
		_portrait.frame(feet - _portrait.position, BODY_UNIT * _now.zoom, _now.angle)
	_body_rim.set_shader_parameter(&"side", Vector2(-1.0, -0.25) * RIM_BODY * 360.0 * maxf(1.0, get_viewport_transform().get_scale().x if is_inside_tree() else 1.0))
	var rim := gun.material as ShaderMaterial
	rim.set_shader_parameter(&"side", Vector2(0.0, -3.0))
	rim.set_shader_parameter(&"strength", clampf((_now.zoom - 2.5) / 3.0, 0.0, 0.85) if not _on_body and not on_mat else 0.0)
