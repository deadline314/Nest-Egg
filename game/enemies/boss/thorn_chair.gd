class_name ThornChair
extends Node2D
## 棘身後那張椅子的三盞小燈（NE-560 第 6 步、NE-567）：嵌在椅子中柱控制箱的小面板裡。
## 母親每被讀一次，玻璃罩亮一下、低鳴一聲，光從她頭邊沿著椅背與電線流進控制箱，那一盞才滅。
## 罩頂那盞黃燈照著她（ST-99）：屋頂停電時跟著變暗，她開口、被讀的時候才亮一下。
## 她說的話也從這裡出來（voice）：椅子不在畫面裡時，話從靠近她的那一邊傳來。找不到椅子時燈不畫、話不說，其餘照常。

const LAMPS := 3
## 椅子的圖上（像素）：面板裡第一盞燈的中心與往下的間隔、亮起來多大，和光從頭架走到控制箱的路線。沒亮的燈畫在椅子的圖上。
const ART := Vector2(452.0, 829.0)  ## 這些座標照原圖的大小算；匯入時圖會縮小
const FIRST_LAMP := Vector2(250.0, 702.0)
const LAMP_GAP := 15.5
const LAMP_SIZE := 3.4
const WAY: Array[Vector2] = [Vector2(396.0, 300.0), Vector2(406.0, 380.0), Vector2(399.0, 434.0), Vector2(384.0, 510.0), Vector2(366.0, 590.0),
		Vector2(352.0, 652.0), Vector2(334.0, 692.0), Vector2(310.0, 712.0), Vector2(286.0, 717.0), Vector2(262.0, 717.0)]
const PULSE := 46.0  ## 流過去的那一段光有多長（圖上的像素）
const READ_TIME := 1.6
## 光在 READ_TIME 的第幾成出發、第幾成到；到了那一盞才滅。
const FLOW := Vector2(0.15, 0.75)
const LIT := Color(0.55, 0.95, 0.9)
const BRIGHT := 0.75
const DARK_TIME := 0.8
## 屋頂停電以後罩子裡的燈剩幾成：看得到她，但照不到外面。
const MAINS_OUT := 0.3
## 她在劇本裡的講者代號；聲音離畫面邊緣至少這麼遠。
const SPEAKER := &"thorn_mother"
const VOICE_EDGE := 24.0
## 坐著的時候嘴巴離腳多高。
const HEAD := Vector2(-4.0, -40.0)

var lit := LAMPS
var voice: Node2D
var care: ThornCare

var _chair: PropNode
var _reading := 0.0
var _murmur := false
var _mains := 1.0  ## 罩子裡的燈現在有幾成亮
var _mains_to := 1.0
var _power := 1.0  ## 椅子還有沒有電：罩子沉下去時三盞一起暗掉
var _way := PackedVector2Array()  ## WAY 換成椅子的大小


func _init() -> void:
	name = "Chair"
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1


func _ready() -> void:
	set_process(false)  # 放進 _init 沒有用：加進場景樹時引擎會再打開


func setup(boss_id: StringName, hooks: Dictionary) -> bool:
	var prop_id := StringName(str(hooks.get("chair_prop", "")))
	for node: Node in get_tree().get_nodes_in_group(PropNode.GROUP):
		var prop := node as PropNode
		if prop.data != null and prop.data.id == prop_id:
			_chair = prop
	if _chair == null:
		push_warning("[ThornChair] 這裡沒有 data/bosses/%s.json 的 hooks.chair_prop「%s」，不畫椅子的三盞燈" % [boss_id, prop_id])  # 試招用的空場地
		return false
	LightKit.mark_emissive(self)
	global_position = _chair.to_global(_on_chair(FIRST_LAMP))
	for point in WAY:
		_way.append(to_local(_chair.to_global(_on_chair(point))))
	voice = Node2D.new()
	voice.set_meta(MapBubbles.LISTENED, true)
	voice.set_meta(MapBubbles.VOICE_OF, SPEAKER)
	voice.add_to_group(MapBubbles.VOICES)
	add_child(voice)
	return true


## 她坐在裡面；among 是角色們的父節點，outcome 是這一場以前怎麼結束的（還沒打完是空的）。
func seat_her(among: Node, hooks: Dictionary, outcome: StringName) -> void:
	care = ThornCare.new()
	add_child(care)
	care.sinking.connect(set_process.bind(true))
	care.setup(_chair, among, hooks, outcome)
	if care.mother == null:
		_power = 0.0


func _on_chair(pixel: Vector2) -> Vector2:
	return pixel * _chair.data.size / ART


## 現在亮著的燈有幾盞；沒電就是 0。
func lamps_on() -> int:
	return lit if _power > 0.0 else 0


## 她說一句話。椅子不在就不說。
func say(scene: StringName) -> bool:
	if _chair == null:
		return false
	_place_voice()
	set_process(true)
	return Story.play(scene, false)


## 她的臉在哪裡；沒有椅子是 INF。
func seat_point() -> Vector2:
	if _chair == null:
		return Vector2.INF
	return care.mother.global_position + HEAD if care != null and is_instance_valid(care.mother) else global_position


func _place_voice() -> void:
	var from := seat_point()
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()
	voice.global_position = Vector2(clampf(from.x, view.position.x + VOICE_EDGE, view.end.x - VOICE_EDGE), clampf(from.y, view.position.y, view.end.y))
	voice.set_meta(MapBubbles.VOICE_SIDE, int(signf(from.x - voice.global_position.x)))


## 屋頂停電、來電：罩子裡的燈跟著暗下去、亮回來。
func set_mains(on: bool) -> void:
	_mains_to = 1.0 if on else MAINS_OUT
	set_process(_chair != null)


## 讀走一格：玻璃罩亮一下再暗回來，光流到控制箱，最下面還亮著的那一盞滅掉。
func read_once() -> void:
	lit = maxi(0, lit - 1)
	_murmur = false
	if _chair == null:
		return
	_reading = READ_TIME
	Sfx.play(&"power_down", -3.0, 0.0, 1, 0.8)
	if care != null:
		care.forget()
	set_process(true)


## 她在停電時開口：玻璃罩亮一下。燈一盞都不少。
func murmur() -> void:
	if _chair == null:
		return
	_reading = READ_TIME
	_murmur = true
	Sfx.play(&"lamp_buzz", -4.0, 0.0, 0, 0.8)
	set_process(true)


func _process(delta: float) -> void:
	_place_voice()  # 讀過一次之後她隨時會開口，位置一直跟著鏡頭
	if care != null and care.is_sinking() and _power > 0.0:
		_power = maxf(0.0, _power - delta / DARK_TIME)
		queue_redraw()
	if _reading <= 0.0 and _mains == _mains_to:
		return
	_mains = move_toward(_mains, _mains_to, delta / DARK_TIME)
	_reading = maxf(0.0, _reading - delta)
	_chair.supply = _mains * (1.0 + 0.7 * sin(PI * _reading / READ_TIME))
	if care != null:
		care.light_glass(_chair.supply)
	queue_redraw()


func _draw() -> void:
	if _chair == null:
		return
	var unit := _on_chair(Vector2.ONE)
	var went := 1.0 - _reading / READ_TIME
	var taking := _reading > 0.0 and not _murmur
	for i in LAMPS:
		var level := _power if i < lit else 0.0
		if i == lit and taking:
			level = 1.0 - smoothstep(FLOW.y, FLOW.y + 0.15, went)
		if level > 0.0:
			draw_circle(Vector2(0.0, i * LAMP_GAP) * unit, LAMP_SIZE * unit.x, Color(LightKit.glow(LIT, BRIGHT), level))
	if taking:
		_draw_flow(unit.x, smoothstep(FLOW.x, FLOW.y, went))


## 一小段光沿著椅背與電線往下走，頭亮尾淡。
func _draw_flow(unit: float, share: float) -> void:
	if share <= 0.0 or share >= 1.0:
		return
	var total := 0.0
	for i in range(1, _way.size()):
		total += _way[i].distance_to(_way[i - 1])
	var head := total * share
	var walked := 0.0
	for i in range(1, _way.size()):
		var length := _way[i].distance_to(_way[i - 1])
		var from := maxf(walked, head - PULSE * unit)
		var to := minf(walked + length, head)
		if to > from:
			var tail := 1.0 - (head - (from + to) * 0.5) / (PULSE * unit)
			draw_line(_way[i - 1].lerp(_way[i], (from - walked) / length), _way[i - 1].lerp(_way[i], (to - walked) / length),
					Color(LightKit.glow(LIT, BRIGHT), tail), 0.7, true)
		walked += length
