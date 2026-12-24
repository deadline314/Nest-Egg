class_name TapeRecorder
extends Throwable
## 帶在身上的紅色錄音機（NE-612）：放在腳邊或丟出去，一落地就播孩子那句問題，附近的人會走過去看。
## 走過去按互動收回身上，可以一直用；敵人打不壞它。播放與叫人的規則和場景裡的收音機共用（DecoyRadio.call_enemies）。

signal stowed

const DATA := "res://data/props/ch1_recorder.tres"
const CALL := "res://data/props/ch1_recorder_call.tres"
## 播放時卡帶窗照到的一小圈地面。
const LAMP_RADIUS := 54.0
const LAMP_ENERGY := 0.9
const SPEAKER := &"tape_kid"
const LINE := &"ch1_b_rec_decoy"
## 氣泡的錨點以人的腳底計算：往下移，字才會貼著機身上面。
const VOICE_DROP := 30.0
const BORROWED_HINT := {"zh": "{interact} 拿起錄音機", "ja": "{interact} ラジカセを持つ", "en": "{interact} Pick up the cassette player"}

## 別人借走的（當掉以後在守衛桌上那台）：拿得起來、丟得出去，但不收進身上。
var borrowed := false

var _call: DecoyRadioData
var _body: RecorderBody
var _lamp: PointLight2D
var _left := 0.0
var _call_in := 0.0


func _ready() -> void:
	configure(load(DATA) as ThrowableData)
	_call = load(CALL) as DecoyRadioData
	if borrowed:
		pickup_hint = String(BORROWED_HINT.get(Story.language, BORROWED_HINT["zh"]))
	super._ready()
	_body = RecorderBody.new()
	_body.width = data.size.x
	_body.lit = true
	add_child(_body)
	_lamp = LightKit.create_point_light(Color(1.0, 0.7, 0.4), LAMP_RADIUS, LAMP_ENERGY, false)
	_lamp.position.y = -data.size.y
	_lamp.enabled = false
	add_child(_lamp)
	var voice := Node2D.new()
	voice.position.y = VOICE_DROP
	voice.set_meta(MapBubbles.VOICE_OF, SPEAKER)
	voice.add_to_group(MapBubbles.VOICES)
	add_child(voice)


func is_playing() -> bool:
	return _left > 0.0


## 按互動鍵收回身上，不舉起來。
func stow() -> bool:
	if borrowed:
		return false
	if state == State.GONE:
		return true
	state = State.GONE
	_stop()
	Sfx.play(&"equip_heavy", -10.0)
	stowed.emit()
	queue_free()
	return true


func pick_up(carrier: PlayerCarry = null) -> void:
	_stop()
	super.pick_up(carrier)


## 播那一句，叫附近的人過來。
func ask() -> void:
	_left = _call.play_seconds
	_call_in = 0.0
	_body.spin = 0.9
	_lamp.enabled = true
	_body.press(&"play", 1.0)
	Sfx.play(&"latch_bolt", -10.0)
	Story.drop_bubbles([LINE])
	Story.play(LINE, false)


func _to_rest() -> void:
	super._to_rest()
	if touched:
		ask()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _left <= 0.0:
		return
	_left -= delta
	_call_in -= delta
	if _call_in <= 0.0:
		_call_in = DecoyRadio.CALL_EVERY
		DecoyRadio.call_enemies(self, _call, maxf(_left, 0.0) + _call.linger_seconds)
	if _left <= 0.0:
		_stop()


func _stop() -> void:
	_left = 0.0
	if _body != null:
		_body.spin = 0.0
		_lamp.enabled = false
		_body.press(&"play", 0.0)
