class_name ThornChair
extends Node2D
## 棘身後那張椅子的三盞小燈（NE-560 第 6 步）：母親每被讀一次就滅一盞，玻璃罩亮一下、低鳴一聲。
## 她說的話也從這裡出來（voice）：椅子不在畫面裡時，話從靠近她的那一邊傳來。找不到椅子時燈不畫、話不說，其餘照常。

const LAMPS := 3
const GAP := 7.0
const DROP := 7.0
const READ_TIME := 1.4
const LIT := Color(0.55, 0.95, 0.9)
const OFF := Color(0.16, 0.2, 0.22)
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
	global_position = _chair.to_global(Vector2(_chair.data.size.x * 0.5, _chair.data.size.y + DROP))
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
	care.setup(_chair, among, hooks, outcome)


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


## 讀走一格：玻璃罩亮一下再暗回來，最右邊那一盞閃兩下熄掉。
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
	if _reading <= 0.0:
		return
	_reading = maxf(0.0, _reading - delta)
	_chair.supply = 1.0 + 0.7 * sin(PI * _reading / READ_TIME)
	queue_redraw()


func _draw() -> void:
	if _chair == null:
		return
	for i in LAMPS:
		var at := Vector2((i - (LAMPS - 1) * 0.5) * GAP, 0.0)
		var on := i < lit
		if i == lit and _reading > 0.0 and not _murmur:
			var t := 1.0 - _reading / READ_TIME
			on = t < 0.25 or (t > 0.35 and t < 0.45 and not Settings.get_reduce_flashes())
		draw_circle(at, 2.4, Color(0.05, 0.07, 0.09))
		draw_circle(at, 1.5, LightKit.glow(LIT, 1.3) if on else OFF)
