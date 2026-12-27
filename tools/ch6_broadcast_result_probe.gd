extends "res://tools/ch6_lamp_control_probe.gd"
## NE-568, ST-99: the names film in the yard and the plaza after it, through Main, one test save per outcome.
## Prepares its own save with the roof already resolved (NE-567 is the only writer of that flag).
## --mode=write, then --mode=continue in a second process with the same --save-dir. --keep-line picks the full broadcast.

const ROOF := &"ch6_roof_resolved"
const SETTLED := &"ch6_broadcast_settled"
const COMPLETE := &"ch6_broadcast_complete"
const WOMAN := &"ch6_queue_nurse"
const BOARD_OBJECT := &"ch6_plaza_board"
const SHEET_OBJECT := &"ch6_plaza_sheet"
const WOMAN_SCENE := "ch6_t_broadcast_result_queue"
const START := Vector2(700, 320)
const OVERPASS := "res://data/levels/ch6_broadcast_overpass.tres"

var _keep := false
var _outcome := ""


func _ready() -> void:
	_keep = OS.get_cmdline_user_args().has("--keep-line")
	_outcome = "complete" if _keep else "interrupted"
	super._ready()


func _write() -> void:
	GameState.start_new_run(GameState.difficulties[1])
	for flag: StringName in [REQUESTED, APPROACHED, GAUGE, DIVERTED, DRAINED, POWERED, MET, TRIAL, DECIDED, ROOF]:
		GameState.set_flag(flag)
	GameState.set_flag(RELAYED, not _keep)
	StoryItems.acquire(ORIGINAL)
	var store := _main.get("_run_store") as RunSaveStore
	var fixture := RunSnapshot.capture(PLAZA, {"position": [START.x, START.y], "health": 4, "world": {}, "loadout": {}})
	_check(store.write(fixture, true), "prepared a test save on the plaza with the roof resolved")
	if not await _resume_to(PLAZA):
		return
	await _look("before")
	await _service(BOARD_OBJECT)
	await _service(SHEET_OBJECT)
	_check(_played.has("ch6_t_board_waiting") and _played.has("ch6_t_sheet_waiting"), "before the announcement the board waits and the sheet only explains the columns")
	var woman := _object(WOMAN)
	_check(woman != null and woman.is_silent(), "the woman in line cannot be asked before the announcement")
	var scene := "ch6_t_names" if _keep else "ch6_t_names_cut"
	if not await _portal(&"plaza_overpass", OVERPASS) or not await _portal(&"overpass_relay", YARD):
		return
	await _drive([], func() -> bool: return GameState.has_flag(SETTLED))
	await _settle(12)
	var saved: Dictionary = store.read()["story"]["flags"]
	_check(saved.get(String(SETTLED)) == true and saved.get(String(COMPLETE)) == _keep, "both halves of the result are saved together")
	_check(_played.count(scene) == 1, "the film plays once")
	if not await _portal(&"relay_overpass", OVERPASS) or not await _portal(&"overpass_plaza", PLAZA):
		return
	woman = _object(WOMAN)
	_check(_object(&"ch6_queue_hawker").is_present() != _keep, "the vendor has left the line only if his wife was named")
	await _after()
	_check(StoryItems.holds(ORIGINAL), "the original ledger stays in Rin's bag")
	_check(not woman.is_silent(), "the woman can be asked now")
	await _service(WOMAN)
	_check(_played.has(WOMAN_SCENE) and woman._actor.pose == woman.data.pose, "she answers, then goes on waiting as before")
	_check_audit()


func _continue() -> void:
	if not await _resume_to(PLAZA):
		return
	_check(GameState.has_flag(SETTLED) and GameState.has_flag(COMPLETE) == _keep, "a cold load keeps the result")
	_check(_played.is_empty(), "nothing replays by itself: %s" % [_played])
	await _after()
	_check(StoryItems.holds(ORIGINAL), "the original ledger is still in Rin's bag")


## 結算之後：再接喇叭只是重聽，廣播牌與公共稿只有播出去的頁。
func _after() -> void:
	var before := _result_snapshot((_main.get("_run_store") as RunSaveStore).read())
	await _look("after")
	await _service(INTERCOM)
	await _service(BOARD_OBJECT)
	await _service(SHEET_OBJECT)
	var other := "interrupted" if _keep else "complete"
	_check(_played.has("ch6_t_broadcast_result_%s_again" % _outcome) and _played.has("ch6_t_board_" + _outcome)
			and _played.has("ch6_t_sheet_" + _outcome), "speaker, board and sheet all tell the same outcome")
	_check(_played.filter(func(id: String) -> bool: return id.contains("_" + other)).is_empty(), "nothing of the other outcome plays")
	var shown := {}
	for prop: PropNode in get_tree().get_nodes_in_group(PropNode.GROUP):
		if _level.is_ancestor_of(prop) and String(prop.data.id).contains("__screen_"):
			shown[String(prop.data.id).get_slice("__screen_", 1)] = prop.visible
	_check(shown == {"panes": true, "page_1": true, "pages_2_3": _keep}, "the board in the plaza lights only the aired pages: %s" % shown)
	_check(_result_snapshot((_main.get("_run_store") as RunSaveStore).read()) == before, "listening again changes nothing that is saved")


## 有畫面時拍下廣場上的廣播牌。
func _look(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_level.player.global_position = Vector2(930, 320)
	await get_tree().create_timer(4.5, true, false, true).timeout
	var image := preload("res://tools/viewport_capture.gd").image(get_viewport())
	_check(image.save_png(_out_dir.path_join("plaza-%s-%s.png" % [_outcome, name])) == OK, "captured the board: " + name)
