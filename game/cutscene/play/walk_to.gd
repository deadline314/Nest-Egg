extends CutscenePlayable
## 玩家自己走一段、到了按一下（NE-685）。沒有失敗、不計時；走到定點附近出現提示，按下去才接著演。
##
## step：id 演員、to 走到哪個舞台 x、range [最左, 最右] 能走的範圍、text 目標、
##       prompt 到了以後按鍵做的事（不寫＝走到就接下去）、
##       hear 走動時聲音的遠近 {x: 聲音從哪裡來, near, far: 走到旁邊和離開 reach 以外的音量, reach}（可省略；用在滴水）。

const SPEED := 62.0          ## 每秒幾個舞台像素 ÷ 演員縮放：在家裡慢慢走
const START_TIME := 0.18
const CLOSE := 22.0          ## 離定點這麼近就可以按
const CAMERA_EASE := 3.0
const PROMPT_UP := 66.0

var _actor: CutsceneActor
var _unit := 1.0
var _speed := 0.0
var _hud := Control.new()
var _prompt: Label
var _shown := false


static func step_problem(raw: Dictionary) -> String:
	for key: String in ["id", "to", "range", "text"]:
		if not raw.has(key):
			return "walk_to 缺少欄位「%s」" % key
	var room: Variant = raw["range"]
	if not room is Array or room.size() != 2 or float(room[0]) >= float(room[1]) or clampf(float(raw["to"]), room[0], room[1]) != float(raw["to"]):
		return "walk_to 的 range 要寫 [最左, 最右]，to 要在裡面"
	if raw.has("hear") and not (raw["hear"] is Dictionary and (raw["hear"] as Dictionary).has_all(["x", "near", "far", "reach"])):
		return "walk_to 的 hear 要有 x、near、far、reach"
	return ""


func begin() -> bool:
	_actor = host.actor_named(StringName(str(step["id"])))
	if _actor == null:
		return false
	_unit = absf(_actor.scale.y)
	add_objective(_hud, str(step["text"]))
	_prompt = add_prompt(_hud)
	host.add_hud(_hud)
	return true


func close() -> void:
	if is_instance_valid(_actor) and _actor.pose == &"walk":
		_actor.set_pose(&"idle")
	if is_instance_valid(_hud):
		_hud.queue_free()


func _process(delta: float) -> void:
	advance(delta * host.speed)


## 往前走一小段時間（測試直接呼叫）。
func advance(delta: float) -> void:
	if finished:
		return
	var gap := float(step["to"]) - _actor.position.x
	var axis := Input.get_axis(&"move_left", &"move_right")
	if plays_itself():
		axis = signf(gap) if absf(gap) > 2.0 else 0.0
	_speed = move_toward(_speed, axis * SPEED * _unit, SPEED * _unit * delta / START_TIME)
	_actor.position.x = clampf(_actor.position.x + _speed * delta, float(step["range"][0]), float(step["range"][1]))
	if absf(axis) > 0.1 and _actor.facing != int(signf(axis)):
		_actor.face(int(signf(axis)))
	var pose := &"walk" if absf(_speed) > 8.0 else &"idle"
	if _actor.pose != pose:
		_actor.set_pose(pose)
	_follow(delta)
	_hear()
	var there := absf(float(step["to"]) - _actor.position.x) <= CLOSE
	if step.has("prompt"):
		if there != _shown:
			_shown = there
			write_prompt(_prompt, str(step["prompt"]) if there else "")
		if there:
			hold_prompt_over(_prompt, _actor.position, PROMPT_UP * _unit)
		finished = there and (Input.is_action_just_pressed(&"interact") or (plays_itself() and axis == 0.0))
	else:
		finished = there


func _follow(delta: float) -> void:
	var room := host.stage_rect()
	var half := get_viewport().get_visible_rect().size.x * 0.5 / host.cam_zoom
	var x := clampf(_actor.position.x, room.position.x + half, room.end.x - half)
	host.cam_pos.x = lerpf(host.cam_pos.x, x, 1.0 - exp(-CAMERA_EASE * delta))


func _hear() -> void:
	if step.has("hear"):
		var hear: Dictionary = step["hear"]
		var away := clampf(absf(_actor.position.x - float(hear["x"])) / float(hear["reach"]), 0.0, 1.0)
		host.set_drip_volume(lerpf(float(hear["near"]), float(hear["far"]), away))
