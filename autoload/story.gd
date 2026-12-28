extends Node
## 劇情服務：載入章節劇本（data/story/*.json）、播放過場／通訊對話、記錄本輪已看過的場景。
##   過場（cinematic）：暫停遊戲，一次一段，依序排隊。
##   通訊（radio）：不暫停遊戲，排隊自動播放。
##   對話（dialogue）：場景人物，玩家主動觸發，暫停遊戲逐句推進（見 NpcActor）。
## 場景可以帶 variants，依累計死亡次數改用不同的台詞（見 StoryReactions）；劇本品質檢查見 StoryLint。
## 台詞全部在資料檔，修改不需改程式；死亡重來時已看過的場景不會重播。
## 多章節：chapter_paths() 列出的劇本會合併成同一份講者與場景表（場景 id 全域唯一，慣例以 c2_ 等前綴區分章節），
## 關卡以 LevelData.chapter 指定自己屬於哪一章（章節標題、結尾卡、預告取自該章）。

signal scene_started(scene_id: StringName, mode: StringName)
signal scene_finished(scene_id: StringName)
## 完成或取消的等待接點；取消不觸發 scene_finished，因而不寫完成旗標或發放獎勵。
signal request_settled(request: int, completed: bool)
signal presentation_cancelled(scene_id: StringName, context: Dictionary, reason: StringName, request: int)
## 回看（replay）播完或被中斷。回看不發 scene_started／scene_finished，故事進度不會因為重看而改變。
signal replay_finished(scene_id: StringName)
## Emitted after all cinematic and passive requests have been canceled.
signal presentation_reset(reason: StringName)

## 正式章節：序章與第一章「傘」、第二章「鷺」、第三章「晴岸」。台詞由 tools/story 的產生器輸出，不手改。
const CHAPTER_PATHS: Array[String] = [
	# 序章與第一章「傘」（ST-2、ST-9、ST-16）：劇本由 tools/story/build_ch1_story.py 產生。
	"res://data/story/ch1_kasa.json",
	# 第二章「鷺」（ST-19）：劇本由 tools/story/build_ch2_story.py 產生。
	"res://data/story/ch2_heron.json",
	# 第三章「晴岸」（ST-21）：劇本由 tools/story/build_ch3_story.py 產生。
	"res://data/story/ch3_clearwater.json",
	# 第四章「空殼」的病房路線目前只能在開發版進入。
	"res://data/story/ch4_hollow.json",
	# 第五章「付帳人」從開發版第四章當舖的互動入口接續。
	"res://data/story/ch5_paymaster.json",
	# 第六章「斷錨」由第五章的電話亭聯絡後進入。
	"res://data/story/ch6_unmooring.json",
]
## 作廢的舊故事（舊第一、二章與它們的動畫過場）：只給開發版的舊示範關卡（level_01、level_02）與歷史格式測試。
## 發行版不載入；正式章節不能引用這裡的場景或講者（ST-2）。先讀舊稿，正式章節的同名講者才會覆蓋它。
const LEGACY_CHAPTER_PATHS: Array[String] = [
	"res://data/story/chapter_01.json",
	"res://data/story/chapter_02.json",
	"res://data/story/cutscenes_ch1.json",
	"res://data/story/cutscenes_ch2.json",
]
const DEFAULT_CHAPTER := &"ch1_kasa"
## 故事開始以前，凜已經復原過幾次（PLOT「累計次數」）。
const PRIOR_RESTORATIONS := 9
const MODE_CINEMATIC := &"cinematic"
const MODE_RADIO := &"radio"
## 動畫過場（資料檔以 steps 描述，見 CutscenePlayer）：與過場一樣暫停遊戲並排隊。
const MODE_ANIMATED := &"animated"
const SKIP_THEN_PLAY := "play"
## 場景人物對話（玩家主動觸發）：與過場一樣暫停遊戲、逐句推進，但句數上限較高，且不算「看過就不再播」。
const MODE_DIALOGUE := &"dialogue"
## 地圖上的對話氣泡（見 MapBubbles）：不暫停、不鎖操作，講者頭上冒出短句。沒有氣泡宿主（不在關卡裡）或講者不在地圖上時改用通訊。
const MODE_BUBBLES := &"bubbles"
## 分派：依 routes 的條件挑第一個成立的場景播放（人物或物件的入口），本身沒有台詞、不記觀看。
const MODE_DISPATCH := &"dispatch"
const OFFICE_CHAIN_ORIGINS := {
	"res://data/npcs/ch3_petition_box.tres": [&"ch3_dispatch_petition", &"ch3_t_c18_box"],
	"res://data/npcs/ch3_waiting_bench.tres": [&"ch3_dispatch_bench", &"ch3_t_c20_recorded"],
}
## 對話長度守則（見 design/04-story/STORY.md）：過場每段至多 6 句，通訊每段 1～2 句。
const MAX_CINEMATIC_LINES := 6
const MAX_RADIO_LINES := 2
## 邊走邊聽的通訊（follows，NE-686）不擋路，可以說得長一點。
const MAX_FOLLOWING_LINES := 6
const MAX_DIALOGUE_LINES := 8
## 氣泡守則（見 skill chapter-design）：一段 ≤ 4 句、每句 ≤ 30 字；戰鬥中的 bark ≤ 2 句、每句 ≤ 16 字。
const MAX_BUBBLE_LINES := 4
const MAX_BARK_LINES := 2

## 測試用：過場立即結束（仍會發出開始／結束訊號）。
var auto_skip := false
## 劇本語言（ST-2）：zh（原文）、ja、en。缺譯退回英文再退回中文，見 StoryLocale。
## 預設讀專案設定 nest_egg/story/language 或命令列 --story-language=<代碼>；遊戲中用 set_language 切換。
var language := StoryLocale.SOURCE_LANGUAGE

## 章節 id -> 章節資訊（標題、副標、結尾卡、預告）。
var _chapters: Dictionary[StringName, Dictionary] = {}
var _speakers: Dictionary = {}
var _scenes: Dictionary = {}
var _scene_sources: Dictionary[String, String] = {}
## Main-owned explicit terminal result boundary, never supplied by story data.
var result_completion: Node
## 場景 id -> 所屬章節 id（劇本品質檢查依章節加總）。
var _scene_chapter: Dictionary[String, StringName] = {}
## 死亡畫面的小字（各章節合併）與各章節的重生通訊（章節 id -> 清單），見 StoryReactions。
var _death_notes: Array = []
## 地圖氣泡的宿主（Level 登記，離開關卡時清除）。
var _bubble_host: MapBubbles
var _respawn_scenes: Dictionary = {}
var _death_scenes: Dictionary = {}
var _death_sequences: Dictionary = {}
## 凜知道多少，死亡畫面就變多少（ST-77）：依序排，條件成立的最後一組優先於各章的 death_sequences。
var _restoration_states: Array = []
var _seen: Dictionary[StringName, bool] = {}
var _completed: Dictionary[StringName, bool] = {}
var _cinematic_queue: Array[Dictionary] = []
var _current_cinematic: StringName = &""
var _presentation_context: Dictionary = {}
var _framing_token := 0
var _presentation_generation := 0
var _request_serial := 0
var _current_request := 0
var _finished_request := 0
var _waiters: Dictionary[int, bool] = {}
var _request_results: Dictionary[int, bool] = {}
var passive_completion_gate: Callable
var cinematic_completion_gate: Callable
var _passive_requests: Dictionary[StringName, Array] = {}
## Sanitized origin belongs to its exact passive request, not the active cinematic.
var _passive_contexts: Dictionary[int, Dictionary] = {}
var _bubble_facts_bound := false
var _resetting_presentation := false
## 選項選到的交付在場景播完才生效；取消、死亡或換區時丟棄（場景 id → 物品 id 清單）。
var _pending_transfers: Dictionary[StringName, Array] = {}
## 選項選到的接續場景（場景 id → 目標）；播完才接，取消時丟棄。
var _pending_next: Dictionary[StringName, StringName] = {}
## 段尾結果與章節事實表（見 StoryOutcomes）。
var outcomes := StoryOutcomes.new()
## 章節 → 一般復原時寫入的旗標（restoration_flag）。
var _restoration_flags: Dictionary[StringName, StringName] = {}
## 章節 → 在這一章死過幾次的旗標（restoration_counter）。
var _restoration_counters: Dictionary[StringName, StringName] = {}
## 章節 → {死因開頭: 旗標}：被同一個對手打倒幾次（cause_counters）。
var _cause_counters: Dictionary[StringName, Dictionary] = {}
## 帶情境事實的演出鏈所屬請求；請求結束或取消時清除情境事實。
var _context_request := 0
var framing: CinematicFraming
var _layer: DialogueLayer
var _player: CutscenePlayer
## 正在回看的播放器（ST-16 圖鑑重看）；和正式演出分開，不經過結果、接續與觀看紀錄。
var _replay: CutscenePlayer

class PreparedInstall extends RefCounted:
	var seen: Dictionary[StringName, bool] = {}
	var completed: Dictionary[StringName, bool] = {}


func _install_source() -> Dictionary:
	var waiters: Array = []
	var results: Array = []
	var passive_contexts: Array = []
	for request: int in _passive_contexts:
		passive_contexts.append([request, _passive_contexts[request]])
	for request: int in _waiters:
		waiters.append([request, _waiters[request]])
	for request: int in _request_results:
		results.append([request, _request_results[request]])
	return {"seen": _seen, "completed": _completed, "generation": _presentation_generation,
		"request_serial": _request_serial, "current_request": _current_request, "finished_request": _finished_request,
		"cinematic": String(_current_cinematic), "context": _presentation_context, "queue": _cinematic_queue,
		"waiters": waiters, "results": results, "passive": _passive_requests, "passive_contexts": passive_contexts, "resetting": _resetting_presentation,
		"scenes": _scenes}


## Full restores require the caller to cancel presentation while the old run is intact.
## Story batches only replace progress, retaining current pending/queued reservations.
func prepare_install(raw: Variant, whole_run: bool) -> Dictionary:
	var errors := RunSaveCodec.validate_tree(raw)
	if not errors.is_empty():
		return {"error": errors[0]}
	if not raw is Array or raw.size() > _scenes.size():
		return {"error": "install/story/completed must be a bounded scene list"}
	if whole_run and (_current_cinematic != &"" or _current_request != 0 or _finished_request != 0 or not _cinematic_queue.is_empty() or not _passive_requests.is_empty() or not _passive_contexts.is_empty() or not _waiters.is_empty() or _resetting_presentation):
		return {"error": "install/story/presentation must settle before whole-run preparation"}
	var prepared := PreparedInstall.new()
	if not whole_run:
		prepared.seen = _seen.duplicate()
	for value: Variant in raw:
		if typeof(value) not in [TYPE_STRING, TYPE_STRING_NAME] or not has_scene(StringName(value)) or prepared.completed.has(StringName(value)):
			return {"error": "install/story/completed unknown or repeated scene"}
		prepared.completed[StringName(value)] = true
		prepared.seen[StringName(value)] = true
	if not whole_run:
		for id: StringName in _completed:
			if not prepared.completed.has(id):
				return {"error": "install/story/batch cannot remove completed scenes"}
	return {"data": prepared}


## Never clears requests, callbacks, framing or queues, and emits nothing.
func _install_prepared(prepared: PreparedInstall) -> void:
	_seen = prepared.seen
	_completed = prepared.completed


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	language = _initial_language()
	UiKit.set_font_language(language)
	framing = CinematicFraming.new()
	add_child(framing)
	_layer = DialogueLayer.new()
	add_child(_layer)
	_layer.cinematic_finished.connect(_on_cinematic_finished)
	_layer.radio_finished.connect(_on_passive_finished)
	scene_finished.connect(func(id: StringName) -> void:
		_completed[id] = true
		GameState.request_story_save())
	EventBus.player_died.connect(func(_cause: StringName) -> void: reset_active_presentation(&"death"))
	EventBus.checkpoint_reached.connect(func(_position: Vector2) -> void:
		_refresh_bubble_admission()
		for scene in outcomes.scenes_for_event(&"checkpoint"):
			play(scene))
	load_all()
	if FileAccess.file_exists(GameState.STORY_SAVE_PATH):
		GameState.load_story_progress()
	for problem in validate():
		push_error("[Story] %s" % problem)
	for issue in lint_warnings():
		push_warning("[Story] %s" % StoryLint.format(issue))


func _initial_language() -> String:
	var wanted := Settings.get_story_language()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--story-language="):
			wanted = arg.trim_prefix("--story-language=")
	if not StoryLocale.is_supported(wanted):
		push_warning("[Story] 不支援的劇本語言「%s」，改用中文" % wanted)
		return StoryLocale.SOURCE_LANGUAGE
	return wanted


## 切換劇本語言並重新載入台詞（進度、旗標與看過的場景不變）。不支援的語言回傳 false、維持原語言。
func set_language(code: String) -> bool:
	if not StoryLocale.is_supported(code):
		push_warning("[Story] 不支援的劇本語言「%s」" % code)
		return false
	if code == language:
		return true
	language = code
	UiKit.set_font_language(language)
	load_all()
	return true


## 這份程式要載入的劇本：發行版只有正式章節；開發版先讀舊稿，讓舊示範關卡與歷史測試照常運作。
func chapter_paths() -> Array[String]:
	var paths: Array[String] = []
	if CampaignEdition.current().development:
		paths.append_array(LEGACY_CHAPTER_PATHS)
	paths.append_array(CHAPTER_PATHS)
	return paths


## 載入 chapter_paths() 的所有章節（先清空）。單一章節壞掉只記錄錯誤，不影響其他章節。
func load_all() -> void:
	QuestMapState.invalidate_catalog()
	if preload("res://game/story_result_sources.gd").reload_catalog():
		reset_active_presentation(&"load")
	_chapters.clear()
	_speakers.clear()
	_scenes.clear()
	_scene_sources.clear()
	_scene_chapter.clear()
	_death_notes.clear()
	_respawn_scenes.clear()
	_death_scenes.clear()
	_death_sequences.clear()
	_restoration_states.clear()
	_restoration_flags.clear()
	_restoration_counters.clear()
	_cause_counters.clear()
	outcomes.clear()
	GameState.flag_defaults.clear()
	GameState.register_flag_defaults(EnemyEntrance.flag_defaults(), EnemyEntrance.DIR)
	GameState.register_flag_defaults(Unlocks.flag_defaults(), Unlocks.PATH)
	GameState.register_flag_defaults(BossBeat.flag_defaults(), BossPattern.DIR.get_base_dir())
	GameState.register_flag_defaults(AreaFilm.flag_defaults(), AreaFilm.DIR)
	GameState.register_flag_defaults(StreetAct.flag_defaults(), StreetAct.DIR)
	for path in chapter_paths():
		load_chapter(path)


## 讀取一份章節劇本並合併進講者與場景表。講者 id 相同時後讀的覆蓋前者；場景 id 重複時略過後者並記錄錯誤。
func load_chapter(path: String) -> bool:
	var json: JSON = load(path) as JSON if ResourceLoader.exists(path) else null
	if json == null or typeof(json.data) != TYPE_DICTIONARY:
		push_error("[Story] 無法讀取劇本：%s" % path)
		return false
	var data: Dictionary = json.data
	data = _localized(data, path)
	if data.has("flag_defaults"):
		GameState.register_flag_defaults(data["flag_defaults"], path)
	var info: Dictionary = data.get("chapter", {})
	# 沒有 chapter 區塊的檔案只提供場景，並以 for_chapter 指定所屬章節（不覆蓋章節資訊）。
	var chapter_id := StringName(str(info.get("id", data.get("for_chapter", path.get_file().get_basename()))))
	if data.has("chapter") or not data.has("for_chapter"):
		_chapters[chapter_id] = info
		if info.has("end_title") or info.has("credits_scene"):
			GameState.register_flag_defaults({ChapterCard.SEEN % chapter_id: false}, path)   # 沒登記的話，播過章末畫面以後每個結果都存不進去
	var speakers: Variant = data.get("speakers", {})
	if typeof(speakers) == TYPE_DICTIONARY:
		_speakers.merge(speakers, true)
	var scenes: Variant = data.get("scenes", {})
	if typeof(scenes) == TYPE_DICTIONARY:
		for scene_id: String in scenes.keys():
			if _scenes.has(scene_id):
				push_error("[Story] 場景 id「%s」重複（%s），已略過後者" % [scene_id, path])
				continue
			_scenes[scene_id] = scenes[scene_id]
			_scene_sources[scene_id] = path
			_scene_chapter[scene_id] = chapter_id
	var notes: Variant = data.get("death_notes", [])
	if typeof(notes) == TYPE_ARRAY:
		_death_notes.append_array(notes)
	elif data.has("death_notes"):
		push_error("[Story] %s 的 death_notes 必須是陣列" % path)
	if data.has("respawn_scenes"):
		_respawn_scenes[chapter_id] = data["respawn_scenes"]
	if data.has("death_scenes"):
		_death_scenes[chapter_id] = data["death_scenes"]
	if data.has("death_sequences"):
		_death_sequences[chapter_id] = data["death_sequences"]
	if data.get("restoration_states") is Array:
		_restoration_states.append_array(data["restoration_states"])
	elif data.has("restoration_states"):
		push_error("[Story] %s 的 restoration_states 必須是陣列" % path)
	outcomes.merge_chapter(data, path)
	if data.get("restoration_flag") is String:
		_restoration_flags[chapter_id] = StringName(data["restoration_flag"])
	if data.get("restoration_counter") is String:
		_restoration_counters[chapter_id] = StringName(data["restoration_counter"])
	if data.get("cause_counters") is Dictionary:
		_cause_counters[chapter_id] = data["cause_counters"]
	elif data.has("cause_counters"):
		push_error("[Story] %s 的 cause_counters 必須是 {死因開頭: 旗標}" % path)
	return true


## 宣告三語的章節（chapter.languages）先檢查缺譯；選了中文以外的語言時，換成譯文（缺譯退回英文再退回中文）並記錄位置。
func _localized(data: Dictionary, path: String) -> Dictionary:
	var info: Variant = data.get("chapter", {})
	if info is Dictionary and Array((info as Dictionary).get("languages", [])).size() > 1:
		var missing := StoryLocale.audit(data)
		if not missing.is_empty():
			push_warning("[Story] %s" % StoryLocale.report(path, missing, "缺譯"))
	if language == StoryLocale.SOURCE_LANGUAGE:
		return data
	var copy := data.duplicate(true)
	var fallback := StoryLocale.localize(copy, language)
	if not fallback.is_empty() and info is Dictionary and Array((info as Dictionary).get("languages", [])).has(language):
		push_warning("[Story] %s" % StoryLocale.report(path, fallback, "沒有%s譯文" % language))
	return copy


## 一般死亡後要從已登記的電話亭醒來（不是初次建檔的診間）時，寫下章節的「在亭子復原過」旗標。
## 由真正的死亡流程呼叫；不從死亡次數猜測。
func note_ordinary_restoration(chapter: StringName) -> void:
	var flag: StringName = _restoration_flags.get(chapter, &"")
	if flag != &"" and not GameState.has_flag(flag):
		GameState.set_flag(flag)


## 章節資訊。chapter 留空代表預設章節（第一章）。找不到時回傳空字典。
func chapter_info(chapter: StringName = DEFAULT_CHAPTER) -> Dictionary:
	if not _chapters.has(chapter):
		push_warning("[Story] 找不到章節：%s" % chapter)
		return {}
	return _chapters[chapter]


func chapter_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id in _chapters:
		ids.append(id)
	return ids


## 場景結束時套用結果：set_flags（旗標名稱清單，出入口的 requires_flag 與之後的劇情分支都看它）與
## transfer_items（交出原件；場景本身或玩家選到的選項宣告）。交付前先確認全部原件仍在手上，
## 任一件不在就整段結果不生效並記錄場景與物品，避免「旗標說交了、盤還在身上」的半套狀態。
## results（見 StoryOutcomes）與 set_flags／transfer_items 一起預檢、一起生效。回傳 {ok, failure_scene}：
## 交易被拒絕時改接 on_failure 指定的場景（例如現金不足），整段結果不生效。
func result_publication_active() -> bool:
	return is_instance_valid(result_completion) and result_completion.publishing()


func _apply_scene_results(id: StringName) -> Dictionary:
	if result_publication_active():
		return {"ok": false, "failure_scene": ""}
	var pending: Array = _pending_transfers.get(id, [])
	_pending_transfers.erase(id)
	var scene: Variant = _scenes.get(String(id), null)
	if typeof(scene) != TYPE_DICTIONARY:
		return {"ok": true, "failure_scene": ""}
	var transfers := StoryRules.transfer_ids(scene)
	for item: Variant in pending:
		if not transfers.has(StringName(item)):
			transfers.append(StringName(item))
	var checked := outcomes.preflight(id, scene, transfers)
	if not checked["ok"]:
		if str(checked["failure_scene"]).is_empty():
			push_error("[Story] %s：%s，這段結果（旗標、交付與交易）未生效" % [checked["where"], checked["reason"]])
		return checked
	if not outcomes.commit(id, scene, transfers):
		return {"ok": false, "failure_scene": ""}
	return {"ok": true, "failure_scene": ""}


## 舊名稱：既有呼叫端與測試沿用，行為同 _apply_scene_results。
func _apply_scene_flags(id: StringName) -> void:
	_apply_scene_results(id)


## 場景宣告的交付原件是否都還在手上（沒有宣告時為 true）。
func can_transfer_for(id: StringName) -> bool:
	for item in StoryRules.transfer_ids(_scenes.get(String(id), {})):
		if not StoryItems.holds(item):
			return false
	return true


## 劇情條件讀取的事實（StoryRules.holds 的預設來源）。
func fact(kind: StringName, id: StringName) -> Variant:
	match kind:
		&"flag":
			return outcomes.flag_value(id)
		&"held":
			return StoryItems.holds(id)
		&"receipt":
			return outcomes.receipt_recorded(id)
		&"account":
			return outcomes.account_state(id)
	return null


## 場景的前置條件（when）是否成立；沒有條件時為 true。
func scene_available(id: StringName) -> bool:
	var scene: Dictionary = _scenes.get(String(id), {})
	return not scene.has("when") or StoryRules.holds(scene["when"])


## 分派場景目前會播哪一段（依 routes 順序第一個成立的）；不是分派場景時回傳自己，沒有可播的回傳空。
func resolve_dispatch(id: StringName, source_read := Callable()) -> StringName:
	if source_read.is_valid() and not source_read.call(id):
		return &""
	var scene: Dictionary = _scenes.get(String(id), {})
	if str(scene.get("mode", "")) != String(MODE_DISPATCH):
		return id if has_scene(id) else &""
	var routes: Variant = scene.get("routes", [])
	if routes is Array:
		if source_read.is_valid():
			if not source_read.call(id, routes.size()):
				return &""
			# Include ineligible and lower-priority candidates. A change to
			# their source must be caught even if selection would stay equal.
			for route: Variant in routes:
				if route is Dictionary and not source_read.call(StringName(str(route.get("target", "")))):
					return &""
		for route: Variant in routes:
			if not route is Dictionary:
				continue
			var target := StringName(str((route as Dictionary).get("target", "")))
			if target != &"" and has_scene(target) and str((_scenes[String(target)] as Dictionary).get("mode", "")) != String(MODE_DISPATCH) \
					and StoryRules.holds(route.get("when", {})) and scene_available(target) and can_transfer_for(target):
				return target
	return &""


## 檢查劇本是否符合守則，回傳問題清單（空代表沒問題）：講者存在且有頭像、過場／通訊的句數、每句有文字。
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var authored_chapters: Dictionary[String, Dictionary] = {}
	for speaker_id: String in _speakers.keys():
		var portrait := str((_speakers[speaker_id] as Dictionary).get("portrait", ""))
		if portrait.is_empty() or not ResourceLoader.exists(portrait):
			problems.append("講者 %s 的頭像不存在：%s" % [speaker_id, portrait])
	for scene_id: String in _scenes.keys():
		var scene: Dictionary = _scenes[scene_id]
		var mode := str(scene.get("mode", "radio"))
		if scene.has("dismissible") and (typeof(scene["dismissible"]) != TYPE_BOOL or (scene["dismissible"] and not _can_dismiss_radio(scene))):
			problems.append("場景 %s 的 dismissible 只支援不凍結、沒有結果與後續場景的通訊" % scene_id)
		if scene.has("follows") and (scene["follows"] != true or mode != String(MODE_RADIO) or ["freeze", "results", "set_flags", "then"].any(func(key: String) -> bool: return scene.has(key))):
			problems.append("場景 %s 的 follows 只支援不凍結、沒有結果與後續場景的通訊" % scene_id)
		if scene.has("map_interaction"):
			if typeof(scene["map_interaction"]) != TYPE_BOOL:
				problems.append("場景 %s 的 map_interaction 必須是布林值" % scene_id)
			elif scene["map_interaction"] and mode != String(MODE_DIALOGUE):
				problems.append("場景 %s 的 map_interaction 只支援地圖 dialogue" % scene_id)
		if scene.has("set_flags") and (typeof(scene["set_flags"]) != TYPE_ARRAY or (scene["set_flags"] as Array).any(func(f: Variant) -> bool: return str(f).is_empty())):
			problems.append("場景 %s 的 set_flags 必須是非空的旗標名稱清單" % scene_id)
		problems.append_array(StoryRules.validate_transfers("場景 %s" % scene_id, scene))
		problems.append_array(outcomes.validate_scene(scene_id, scene, has_scene))
		problems.append_array(_validate_targets(scene_id, scene))
		if mode == String(MODE_DISPATCH):
			continue
		if scene.has("title") and (mode != String(MODE_ANIMATED) or bool(scene.get("overlay", false)) or offers_choice(scene)):
			problems.append("場景 %s 有圖鑑名稱（title），但不是沒有選擇的舞台過場，不能回看" % scene_id)
		if scene.has("transfer_items") and mode not in [String(MODE_CINEMATIC), String(MODE_ANIMATED), String(MODE_DIALOGUE)]:
			problems.append("場景 %s（%s）不能交出原件：只有可取消回撤的過場與對話可以交付" % [scene_id, mode])
		if mode == String(MODE_ANIMATED):
			problems.append_array(CutsceneChecker.validate(scene_id, _authored_scene(scene_id, scene, authored_chapters), _speakers))
			continue
		var lines: Array = scene.get("lines", [])
		var limit := _line_limit(mode, scene)
		problems.append_array(StoryReactions.validate_variants(scene_id, scene, limit, _speakers))
		# 進到某個地方只記一件事、沒有人說話的場景：要寫明 results，漏寫台詞的照樣報錯。
		if lines.is_empty() and mode == String(MODE_BUBBLES) and not StoryOutcomes.operations(scene).is_empty():
			continue
		if lines.is_empty():
			problems.append("場景 %s 沒有任何台詞" % scene_id)
		elif lines.size() > limit:
			problems.append("場景 %s（%s）有 %d 句，上限 %d 句" % [scene_id, mode, lines.size(), limit])
		for entry: Variant in lines:
			if typeof(entry) != TYPE_DICTIONARY:
				problems.append("場景 %s 有一句不是物件" % scene_id)
				continue
			if not _speakers.has(str(entry.get("speaker", ""))):
				problems.append("場景 %s 的講者「%s」未定義" % [scene_id, entry.get("speaker", "")])
			if str(entry.get("text", "")).is_empty():
				problems.append("場景 %s 有一句沒有文字" % scene_id)
			if mode == String(MODE_BUBBLES):
				var cap := StoryLint.bubble_limit(bool(scene.get("bark", false)), language)
				if str(entry.get("text", "")).length() > cap:
					problems.append("場景 %s（氣泡%s）的句子超過 %d 字：%s" % [scene_id, "，戰鬥短句" if bool(scene.get("bark", false)) else "", cap, entry.get("text", "")])
	for scene_id: String in _scenes.keys():
		problems.append_array(_validate_chain(scene_id, _scenes[scene_id]))
	problems.append_array(outcomes.validate(has_scene))
	for chapter_id: StringName in _respawn_scenes:
		problems.append_array(StoryReactions.validate_respawns(String(chapter_id), _respawn_scenes[chapter_id], has_scene))
	for chapter_id: StringName in _death_scenes:
		problems.append_array(StoryReactions.validate_death_scenes(String(chapter_id), _death_scenes[chapter_id], has_scene, _scene_set_flags))
	for chapter_id: Variant in _death_sequences:
		problems.append_array(validate_death_sequences(str(chapter_id), _death_sequences[chapter_id]))
	problems.append_array(validate_restoration_states(_restoration_states))
	if not _death_notes.is_empty():
		problems.append_array(StoryReactions.validate_notes("（全部）", _death_notes))
	for issue in StoryLint.errors_of(lint()):
		problems.append(StoryLint.format(issue))
	return problems


## 動畫的台詞長度和節奏預算以作者的原文估算。只在這次驗證中保留章節快取。
func _authored_scene(scene_id: String, scene: Dictionary, chapters: Dictionary[String, Dictionary]) -> Dictionary:
	if language == StoryLocale.SOURCE_LANGUAGE:
		return scene
	var path := _scene_sources.get(scene_id, "") as String
	if path.is_empty():
		return scene
	if not chapters.has(path):
		var source := load(path) as JSON if ResourceLoader.exists(path) else null
		var authored_scenes: Variant = source.data.get("scenes", {}) if source != null and source.data is Dictionary else {}
		chapters[path] = authored_scenes if authored_scenes is Dictionary else {}
	var original: Variant = chapters[path].get(scene_id)
	return original if original is Dictionary else scene


## 分派路線、選項接續（target）與條件（when）都要指向存在的場景、格式正確。
func _validate_targets(scene_id: String, scene: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	if str(scene.get("mode", "")) == String(MODE_DISPATCH):
		var routes: Variant = scene.get("routes", [])
		if not routes is Array or (routes as Array).is_empty():
			problems.append("分派場景 %s 需要非空的 routes" % scene_id)
			return problems
		for i in (routes as Array).size():
			var route: Variant = routes[i]
			var target := str((route as Dictionary).get("target", "")) if route is Dictionary else ""
			if not _scenes.has(target) or str((_scenes[target] as Dictionary).get("mode", "")) == String(MODE_DISPATCH):
				problems.append("分派場景 %s 的 routes[%d] 指向不存在或另一個分派場景：%s" % [scene_id, i, target])
			elif not StoryConditionTree.validate((route as Dictionary).get("when", {}), outcomes.transactions)["valid"]:
				problems.append("分派場景 %s 的 routes[%d] 條件無效" % [scene_id, i])
		return problems
	for entry in StoryRules.entries(scene.get("steps", [])):
		if entry.has("target") and not _scenes.has(str(entry["target"])):
			problems.append("場景 %s 的選項 %s 接續不存在的場景：%s" % [scene_id, entry.get("id", ""), entry["target"]])
		if entry.has("when"):
			var condition := StoryConditionTree.validate(entry["when"], outcomes.transactions)
			if not condition["valid"]:
				problems.append("場景 %s 的選項或分支 %s 條件無效：%s" % [scene_id, entry.get("id", ""), condition["error"]])
	return problems


## 接續場景（then）：只能接在過場／動畫過場之後，目標必須存在，且不能形成迴圈。
func _validate_chain(scene_id: String, scene: Variant) -> PackedStringArray:
	var problems := PackedStringArray()
	if scene is Dictionary and scene.has("cancel_on_skip") and not _can_cancel_on_skip(scene):
		problems.append("場景 %s 的 cancel_on_skip 需要沒有接續或選擇的動畫收尾" % scene_id)
	if scene is Dictionary and scene.has("skip_then"):
		var skip_config: Variant = scene["skip_then"]
		if skip_config is String:
			if not _plays_next_after_skip(scene) or not scene.has("then"):
				problems.append("場景 %s 的 skip_then 只能是 true 或「%s」，而且要有接續的場景" % [scene_id, SKIP_THEN_PLAY])
		elif not skip_config is bool or (skip_config and _skip_tail_target(scene_id, scene) == &""):
			problems.append("場景 %s 的 skip_then 需要同一劇本內沒有選擇、只有旗標結果的最後一段" % scene_id)
	if typeof(scene) != TYPE_DICTIONARY or not (scene as Dictionary).has("then"):
		return problems
	var mode := str((scene as Dictionary).get("mode", "radio"))
	var family := _chain_family(mode)
	var first := str((scene as Dictionary)["then"])
	if family == "":
		problems.append("場景 %s（%s）不能設定 then" % [scene_id, mode])
		return problems
	if family == "passive" and _scenes.has(first) and _chain_family(str((_scenes[first] as Dictionary).get("mode", "radio"))) != "passive":
		problems.append("場景 %s（%s）不能設定 then 接到「%s」：通訊與氣泡只能接通訊或氣泡" % [scene_id, mode, first])
		return problems
	var seen: Dictionary = {scene_id: true}
	var next := first
	while next != "":
		if not _scenes.has(next):
			problems.append("場景 %s 的接續場景「%s」不存在" % [scene_id, next])
			break
		if seen.has(next):
			problems.append("場景 %s 的接續形成迴圈（%s）" % [scene_id, next])
			break
		var next_mode := str((_scenes[next] as Dictionary).get("mode", "radio"))
		# 接到分派：依當下進度挑下一段（例如依昨晚的選擇換一句反應）；每條路線都要接得上，接續從那裡由各段自己檢查。
		if next_mode == String(MODE_DISPATCH) and family == "presentation":
			for route: Variant in (_scenes[next] as Dictionary).get("routes", []):
				var target := str((route as Dictionary).get("target", "")) if route is Dictionary else ""
				if not _scenes.has(target) or _chain_family(str((_scenes[target] as Dictionary).get("mode", "radio"))) != family:
					problems.append("場景 %s 接到分派「%s」，但路線「%s」不是過場、動畫過場或對話" % [scene_id, next, target])
			break
		if _chain_family(next_mode) != family:
			problems.append("場景 %s 的接續場景「%s」是 %s，%s" % [scene_id, next, next_mode, "只能接過場、動畫過場或對話" if family == "presentation" else "只能接通訊或氣泡"])
		seen[next] = true
		next = str((_scenes[next] as Dictionary).get("then", ""))
	return problems


## 接續只在同一類演出之間：過場／動畫過場／對話接成同一段鎖操作的演出；通訊／氣泡各自排隊、不鎖操作。
static func _chain_family(mode: String) -> String:
	if mode in [String(MODE_CINEMATIC), String(MODE_ANIMATED), String(MODE_DIALOGUE)]:
		return "presentation"
	if mode in [String(MODE_RADIO), String(MODE_BUBBLES)]:
		return "passive"
	return ""


## 劇本品質檢查（文本風格指南的自動檢查，見 StoryLint）：掃描所有場景台詞與章節卡文字，回傳錯誤與警告。
func lint() -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	for chapter_id in _chapters:
		issues.append_array(StoryLint.check_chapter(String(chapter_id), text_units(chapter_id), _speakers, language))
	return issues


func lint_warnings() -> Array[Dictionary]:
	return StoryLint.warnings_of(lint())


## 某一章所有要檢查的文本單元：每個場景的台詞，加上章節卡文字。動畫場景取其中的 say 與 narrate 步驟。
func text_units(chapter_id: StringName) -> Array[Dictionary]:
	var units: Array[Dictionary] = []
	for scene_id: String in _scenes.keys():
		if _scene_chapter.get(scene_id, &"") != chapter_id:
			continue
		var text_lines := _scene_text_lines(_scenes[scene_id])
		for line: Dictionary in text_lines:
			line["mode"] = str(_scenes[scene_id].get("mode", "text"))
			line["bark"] = bool(_scenes[scene_id].get("bark", false))
		units.append({"id": scene_id, "lines": text_lines})
		for variant in StoryReactions.variants_of(_scenes[scene_id]):
			units.append({"id": "%s（死亡 %d 次起）" % [scene_id, StoryReactions.threshold(variant)], "lines": variant["lines"]})
	var card: Array = []
	var info: Dictionary = _chapters.get(chapter_id, {})
	for key in ["title", "subtitle", "end_title", "teaser"]:
		if info.has(key):
			card.append({"speaker": "", "text": str(info[key]), "kind": "label"})
	units.append({"id": "%s 章節卡" % chapter_id, "lines": card})
	return units


func _scene_text_lines(scene: Variant) -> Array:
	if typeof(scene) != TYPE_DICTIONARY:
		return []
	var result: Array = []
	if str((scene as Dictionary).get("mode", "radio")) == String(MODE_ANIMATED):
		var steps: Variant = (scene as Dictionary).get("steps", [])
		if typeof(steps) != TYPE_ARRAY:
			return result
		for step: Variant in StoryRules.entries(steps):
			if typeof(step) != TYPE_DICTIONARY:
				continue
			match str(step.get("do", "")):
				"choice":
					for option: Variant in step.get("options", []):
						if option is Dictionary:
							result.append({"speaker": "rin", "text": str(option.get("text", ""))})
				"say":
					result.append({"speaker": str(step.get("speaker", "")), "text": str(step.get("text", ""))})
				"narrate":
					var narration: Variant = step.get("lines", [])
					if typeof(narration) == TYPE_ARRAY:
						for text: Variant in narration:
							result.append({"speaker": "system", "text": str(text)})
		return result
	var lines: Variant = (scene as Dictionary).get("lines", [])
	if typeof(lines) == TYPE_ARRAY:
		for line: Variant in lines:
			result.append(line.duplicate() if line is Dictionary else line)
	return result


func _line_limit(mode: String, scene: Dictionary = {}) -> int:
	match mode:
		String(MODE_BUBBLES):
			return MAX_BARK_LINES if bool(scene.get("bark", false)) else MAX_BUBBLE_LINES
		String(MODE_CINEMATIC):
			return MAX_CINEMATIC_LINES
		String(MODE_DIALOGUE):
			return MAX_DIALOGUE_LINES
	return MAX_FOLLOWING_LINES if _is_following(scene) else MAX_RADIO_LINES


func has_scene(id: StringName) -> bool:
	return _scenes.has(String(id))


## 看完這一場要付多少信用點；不扣款或沒有這一場是 0。
func price_of(id: StringName) -> int:
	return outcomes.price_of(_scenes.get(String(id), {}))


func scene_ids() -> Array:
	return _scenes.keys()


## 劇情資料的唯讀檢視（連續性檢查用，見 ContinuityAudit）：場景表、各章節的重生場景表與死亡場景表。不要修改回傳的內容。
func audit_data() -> Dictionary:
	return {"scenes": _scenes, "respawn": _respawn_scenes, "death": _death_scenes}


## 場景的台詞。分派入口回傳所有路線段落的台詞（整條人物線完整走一遍的份量，節奏估計用）；動畫段落取其中的 say。
func scene_lines(id: StringName) -> Array:
	var scene: Dictionary = _scenes.get(String(id), {})
	if str(scene.get("mode", "")) != String(MODE_DISPATCH):
		return scene.get("lines", [])
	var result: Array = []
	for route: Variant in scene.get("routes", []):
		var target: Dictionary = _scenes.get(str((route as Dictionary).get("target", "")) if route is Dictionary else "", {})
		if target.has("lines"):
			result.append_array(target["lines"])
		else:
			for step in StoryRules.entries(target.get("steps", [])):
				if step.get("do") == "say":
					result.append(step)
	return result


## 場景現在要念的台詞：累計死亡達到某個變化的門檻就改用那一組，否則用正常台詞。deaths < 0 代表用本輪的累計死亡。
func lines_for(id: StringName, deaths := -1) -> Array:
	var scene: Variant = _scenes.get(String(id), null)
	if typeof(scene) != TYPE_DICTIONARY:
		return []
	var variant := StoryReactions.variant_lines(scene, GameState.deaths if deaths < 0 else deaths)
	if not variant.is_empty():
		return variant
	var base: Variant = (scene as Dictionary).get("lines", [])
	return base if typeof(base) == TYPE_ARRAY else []


## lines_for 的結果換成顯示資料（名字、顏色、頭像，{death_time} 已填入）。
func resolved_lines(id: StringName, deaths := -1) -> Array[Dictionary]:
	return _resolve_lines(lines_for(id, deaths), id)


## 死亡畫面的小字：累計死亡達到次數後才有，沒有回傳空字串。
func death_note(deaths := -1) -> String:
	return StoryReactions.pick_note(_death_notes, GameState.deaths if deaths < 0 else deaths)


## 某章節在累計死亡 deaths 次時，重生後要播的通訊。
func respawn_scene_ids(chapter: StringName, deaths := -1) -> Array[StringName]:
	var ids: Array[StringName] = []
	var entries: Variant = _respawn_scenes.get(chapter, [])
	if typeof(entries) != TYPE_ARRAY:
		return ids
	for entry in _respawns_now(entries, deaths):
		ids.append(StringName(str(entry["scene"])))
	return ids


## 現在該播的重生通訊：寫了 counter 的看那個旗標的次數，寫了 when 的還要條件成立。
func _respawns_now(entries: Array, deaths: int) -> Array[Dictionary]:
	return StoryReactions.eligible_respawns(entries, GameState.deaths if deaths < 0 else deaths,
			func(counter: String) -> int: return int(GameState.get_flag(StringName(counter), 0)), StoryRules.holds)


## 這個章節在這次死亡（死因 cause）後、重生前要播的特殊過場（例如第一次死亡的診間）；沒有符合的回傳空字典。
## 條件、旗標與演出選項的寫法見 StoryReactions。
func death_scene_entry(chapter: StringName, cause: StringName, deaths := -1) -> Dictionary:
	return StoryReactions.pick_death_scene(_death_scenes.get(chapter, []), GameState.deaths if deaths < 0 else deaths, cause, GameState.has_flag)


## 場景結束時會寫入的旗標清單（資料檢查用）。
func _scene_set_flags(id: StringName) -> Array:
	var scene: Variant = _scenes.get(String(id), {})
	var flags: Variant = (scene as Dictionary).get("set_flags", []) if typeof(scene) == TYPE_DICTIONARY else []
	var result: Array = []
	if typeof(flags) == TYPE_ARRAY:
		for flag: Variant in flags:
			result.append(str(flag))
	if typeof(scene) == TYPE_DICTIONARY:
		for op in StoryOutcomes.operations(scene):
			var value: Variant = op.get("value", true)
			if str(op.get("kind", "")) == "flag" and value is bool and value:
				result.append(str(op.get("id", "")))
	return result


## 死亡重生後播出該章節的反應通訊（repeat 的每次重生都播，其餘一輪只播一次）。回傳開始播的場景數。
func play_respawn_reactions(chapter: StringName, deaths := -1) -> int:
	var started := 0
	var entries: Variant = _respawn_scenes.get(chapter, [])
	if typeof(entries) != TYPE_ARRAY:
		return started
	for entry in _respawns_now(entries, deaths):
		if play(StringName(str(entry["scene"])), not bool(entry.get("repeat", false))):
			started += 1
	return started


## mood：這一句用哪張臉（ST-95，劇本每句的 mood：relaxed 放鬆、troubled 難受），沒寫就是平常那張。
func speaker(id: String, mood := "") -> Dictionary:
	var info: Dictionary = _speakers.get(id, {"name": id, "color": "#ffffff", "portrait": ""})
	if mood.is_empty():
		return info
	info = info.duplicate()
	info["portrait"] = portrait_for(str(info.get("portrait", "")), mood)
	return info


## 換臉的圖放在原本那張旁邊，檔名加 _<mood>（rin.png → rin_relaxed.png）；沒有那張就用原本的，每張只記一次。
static func portrait_for(portrait: String, mood: String) -> String:
	var face := "%s_%s.%s" % [portrait.get_basename(), mood, portrait.get_extension()]
	if portrait.is_empty():
		return ""
	if ResourceLoader.exists(face):
		return face
	if not _missing_faces.has(face):
		_missing_faces[face] = true
		push_warning("[Story] 沒有 %s，這幾句用 %s" % [face, portrait])
	return portrait


static var _missing_faces: Dictionary[String, bool] = {}


func speaker_ids() -> Array:
	return _speakers.keys()


func was_seen(id: StringName) -> bool:
	return _seen.has(id)


## 新的一輪遊戲開始時清除觀看紀錄。
func reset_progress() -> void:
	reset_active_presentation(&"new_run")
	_seen.clear()
	_completed.clear()
	_cinematic_queue.clear()


func is_cinematic_active() -> bool:
	return _current_cinematic != &""


## 回看（ST-16）：圖鑑重看已經看過的舞台過場。只播畫面與台詞，不寫旗標、不發結果、不接下一段、不記觀看、不存檔。
## 有選擇的場景不能回看（選擇會改進度），疊在地圖上的對話也不算過場。
func can_replay(id: StringName) -> bool:
	var scene: Dictionary = _scenes.get(String(id), {})
	if scene.is_empty() or str(scene.get("mode", "")) != String(MODE_ANIMATED) or bool(scene.get("overlay", false)) or offers_choice(scene):
		return false
	if not _completed.has(id):
		return false
	var steps: Variant = scene.get("steps", [])
	return steps is Array and (steps as Array).any(func(step: Variant) -> bool: return step is Dictionary and str((step as Dictionary).get("do", "")) in ["scene", "film"])


## 圖鑑可以列出的回看項目：劇本給了 title（圖鑑上的名稱）、而且本輪看過的過場。
## 依章節的載入順序，同一章再依劇本的 gallery_order（故事先後）。每項 {id, chapter, title}。
func replayable_scenes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var chapters := chapter_ids()
	for id: String in _scenes:
		var scene: Dictionary = _scenes[id]
		var title := str(scene.get("title", ""))
		if not title.is_empty() and can_replay(StringName(id)):
			var chapter: StringName = _scene_chapter.get(id, &"")
			var order: Variant = scene.get("gallery_order", 0)
			out.append({"id": StringName(id), "chapter": chapter, "title": title,
					"_sort": chapters.find(chapter) * 1000 + (int(order) if order is int or order is float else 0)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["_sort"]) < int(b["_sort"]))
	for entry in out:
		entry.erase("_sort")
	return out


func is_replaying() -> bool:
	return is_instance_valid(_replay)


func is_replay_player(player: CutscenePlayer) -> bool:
	return player == _replay and is_instance_valid(_replay)


## 開始回看；不能回看、正式演出進行中或已經在回看時回傳 false。播完或被中斷時發 replay_finished。
func replay(id: StringName) -> bool:
	if not can_replay(id) or is_cinematic_active() or is_replaying():
		return false
	_replay = CutscenePlayer.new()
	add_child(_replay)
	_replay.finished.connect(func(_finished: StringName) -> void:
		_replay = null
		replay_finished.emit(id))
	_replay.play(id, _scenes[String(id)])
	return true


## 結束回看（離開圖鑑、回主選單）。播放器走正常的收尾，釋放操作鎖與畫幅。
func stop_replay() -> void:
	if is_replaying():
		_replay.skip()


## 可保存的入隊來源，不包含畫幅位置、Node、token 或 Tween。
static func presentation_context(raw: Dictionary) -> Dictionary:
	var source := str(raw.get("framing_source", ""))
	if source not in ["person", "object", "entry"]:
		return {}
	var result := {"framing_source": source, "source_id": str(raw.get("source_id", ""))}
	var index: Variant = raw.get("talk_index")
	if source in ["person", "object"] and raw.has("talk_index") and not (typeof(index) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(index)) and float(index) == floorf(float(index)) and index >= 0 and index < 256):
		return {}
	if source in ["person", "object"] and typeof(index) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(index)) and float(index) == floorf(float(index)) and index >= 0 and index < 256:
		result["talk_index"] = int(index)
	return result


func current_presentation_context() -> Dictionary:
	return _presentation_context.duplicate(true)


## Lookup does not authenticate an NPC; Main still verifies the original live
## actor/spawn/talk. Passive radios must not borrow another cinematic's origin.
func presentation_context_for_request(id: StringName, request: int) -> Dictionary:
	if _current_cinematic == id and _current_request == request:
		return _presentation_context.duplicate(true)
	if (_passive_requests.get(id, []) as Array).has(request):
		return (_passive_contexts.get(request, {}) as Dictionary).duplicate(true)
	return {}


## runtime 關聯用，不能存檔；讀檔重新入隊會得到新handle。
func current_presentation_request() -> int:
	return _current_request


## 非同步初始化期間辨識整體中止；與單次入隊 request 不同，重設後舊等待不可啟動演出。
func presentation_generation() -> int:
	return _presentation_generation


func finished_presentation_request() -> int:
	return _finished_request


## 續玩只接受原 talk 可到達的 then／選項目標；分派仍依還原後的事實選取。
## 不讀取結果、不重新套用選項，且限制探索大小，避免循環或損壞資料無限展開。
## 取件與記錄會切換分派。當次後續仍需對上已完成的原段落和實際物件。
func is_npc_presentation(data: NpcData, index: int, segment: StringName, source_read := Callable()) -> bool:
	if data == null or index < 0 or index >= data.talks.size():
		return false
	var entry := data.talks[index].scene
	if is_chained_scene(resolve_dispatch(entry, source_read), segment, source_read):
		return true
	if _completed.has(segment) or not scene_available(segment):
		return false
	if preload("res://game/story_result_sources.gd").pending_terminal(data.resource_path, entry, String(segment), _scenes, _scene_sources, _completed):
		return true
	var origin: Array = OFFICE_CHAIN_ORIGINS.get(data.resource_path, [])
	if origin.is_empty() or origin[0] != entry or not _completed.has(origin[1]):
		return false
	if source_read.is_valid() and not source_read.call(StringName(origin[1])):
		return false
	var office_story := "res://data/story/ch3_clearwater.json"
	return _scene_sources.get(String(origin[1])) == office_story and _scene_sources.get(String(segment)) == office_story \
			and is_chained_scene(origin[1], segment, source_read)


func is_chained_scene(origin: StringName, segment: StringName, source_read := Callable()) -> bool:
	var visited: Dictionary[StringName, bool] = {}
	var pending: Array[StringName] = [origin]
	while not pending.is_empty() and visited.size() < 64:
		origin = pending.pop_back()
		if not has_scene(origin) or visited.has(origin):
			continue
		visited[origin] = true
		if source_read.is_valid() and not source_read.call(origin):
			return false
		if origin == segment:
			return true
		var scene: Dictionary = _scenes[String(origin)]
		if str(scene.get("mode", "")) == String(MODE_DISPATCH):
			pending.append(resolve_dispatch(origin, source_read))
		else:
			pending.append(StringName(str(scene.get("then", ""))))
			# Authored transaction failures are real outgoing presentation edges.
			var failures: Variant = scene.get("on_failure", {})
			if failures is Dictionary:
				for target: Variant in failures.values():
					if typeof(target) in [TYPE_STRING, TYPE_STRING_NAME]:
						pending.append(StringName(target))
					if pending.size() > 256:
						return false
			for step: Dictionary in StoryRules.entries(scene.get("steps", [])):
				if step.get("do") != "choice":
					continue
				var options: Variant = step.get("options", [])
				if not options is Array:
					continue
				for option: Variant in options:
					if option is Dictionary:
						pending.append(StringName(str(option.get("target", ""))))
					if pending.size() > 256:
						return false
	return false


## 節奏估計用（PacingEstimate.along_path）：場景的台詞行數、實際模式與宣告的電影秒數。
func pacing_info(id: StringName) -> Dictionary:
	var scene: Dictionary = _scenes.get(String(id), {})
	return {"lines": scene_lines(id).size(), "mode": scene_mode(id), "budget": float(scene.get("budget", 0.0))}


func scene_mode(id: StringName) -> StringName:
	var mode := StringName(str((_scenes.get(String(id), {}) as Dictionary).get("mode", "radio")))
	if mode == MODE_DISPATCH:
		var target := resolve_dispatch(id)
		return scene_mode(target) if target != &"" else MODE_DISPATCH
	return mode


## Authored map dialogue can holster without pretending to be an NPC request.
func uses_map_interaction(id: StringName) -> bool:
	var scene: Dictionary = _scenes.get(String(id), {})
	var declared: Variant = scene.get("map_interaction", false)
	return typeof(declared) == TYPE_BOOL and declared and str(scene.get("mode", "")) == String(MODE_DIALOGUE)


## 對外 scene_started 的 dialogue→cinematic 別名是存檔契約；資格判斷必須讀實際資料模式。
func uses_cinematic_framing(id: StringName, context: Dictionary = {}) -> bool:
	var mode := scene_mode(id)
	if mode == MODE_DIALOGUE:
		return str(context.get("framing_source", "")) == "person"
	if mode == MODE_CINEMATIC:
		return true
	return mode == MODE_ANIMATED and not bool((_scenes.get(String(id), {}) as Dictionary).get("overlay", false))


## 只有真地圖的實體道具演出需要新關卡先建立碰撞／接地快取。
func uses_world_actions(id: StringName) -> bool:
	var scene: Dictionary = _scenes.get(String(id), {})
	if scene.get("mode") != String(MODE_ANIMATED) or not bool(scene.get("overlay", false)):
		return false
	for step: Dictionary in StoryRules.entries(scene.get("steps", [])):
		if step.get("do") == "world_action":
			return true
	return false


## 換區、死亡、新局或讀檔時中止演出。不當作看完，不套用跳過預設選項或完成旗標。
func reset_active_presentation(reason: StringName = &"leave") -> void:
	if result_publication_active():
		reset_active_presentation.call_deferred(reason)
		return
	if _resetting_presentation:
		return
	_resetting_presentation = true
	_presentation_generation += 1
	var interrupted := _current_cinematic
	var interrupted_request := _current_request
	if interrupted != &"":
		presentation_cancelled.emit(interrupted, current_presentation_context(), reason, interrupted_request)
	_current_cinematic = &""
	_current_request = 0
	_presentation_context = {}
	if is_instance_valid(_player):
		_player.cancel()
		_player = null
	if is_instance_valid(_layer):
		_layer.cancel_cinematic()
	if is_instance_valid(framing):
		framing.reset()
	_framing_token = 0
	var pending := _cinematic_queue
	_cinematic_queue = []
	_pending_transfers.clear()
	_pending_next.clear()
	outcomes.context_facts.clear()
	_context_request = 0
	if interrupted != &"":
		if not _completed.has(interrupted):
			_seen.erase(interrupted)
		_complete_request(interrupted_request, false)
	for queued in pending:
		if not _completed.has(queued.id):
			_seen.erase(queued.id)
		_complete_request(queued.request, false)
	# 走進下一區：邊走邊聽的通訊接著說（follows，NE-686），其他通訊照常取消。
	var kept: Array[StringName] = []
	var kept_contexts := {}
	for id: StringName in _passive_requests.keys():
		if reason == &"route" and _follows(id):
			kept.append(id)
			for request in _passive_requests[id]:
				if _passive_contexts.has(request):
					kept_contexts[request] = _passive_contexts[request]
			continue
		if not _completed.has(id):
			_seen.erase(id)
		var requests: Array = _passive_requests[id]
		for request in requests:
			_complete_request(request, false)
		_passive_requests.erase(id)
	_passive_contexts.assign(kept_contexts)
	if is_instance_valid(_layer):
		_layer.cancel_radio(kept)
	_resetting_presentation = false
	presentation_reset.emit(reason)


## 邊走邊聽的通訊：不凍結、沒有結果，換區不斷，跟人面對面說話時收掉。
func _follows(id: StringName) -> bool:
	return _is_following(_scenes.get(String(id), {}))


static func _is_following(scene: Dictionary) -> bool:
	return scene.get("follows", false) == true


## 走過觸發點時條件還沒成立、之後要補播的通訊。
func waits_to_follow(id: StringName) -> bool:
	return _follows(id) and not _seen.has(id) and not scene_available(id)


## 說話的東西壞了：還沒說完的通訊直接收掉（見 DialogueLayer.cut_radio）。
func cut_radio() -> void:
	if is_instance_valid(_layer):
		_layer.cut_radio()


## 播放場景。once = true 時同一輪只播一次。回傳是否有開始（或排入佇列）。
## 登記或清除氣泡宿主（Level 進入關卡時登記自己的 MapBubbles；宿主離開場景樹時自動清除）。
func set_bubble_host(host: MapBubbles) -> void:
	if is_instance_valid(_bubble_host):
		if _bubble_host.scene_finished.is_connected(_on_bubbles_finished):
			_bubble_host.scene_finished.disconnect(_on_bubbles_finished)
		if _bubble_host.scene_cancelled.is_connected(_on_bubbles_cancelled):
			_bubble_host.scene_cancelled.disconnect(_on_bubbles_cancelled)
	_bubble_host = host
	if host != null:
		_bind_bubble_facts()
		host.scene_finished.connect(_on_bubbles_finished)
		host.scene_cancelled.connect(_on_bubbles_cancelled)
		host.tree_exiting.connect(func() -> void:
			if _bubble_host == host:
				_bubble_host = null
				reset_active_presentation(&"route"), CONNECT_ONE_SHOT)  # 舊的那一區收掉；邊走邊聽的留著


## 玩家不想聽完：收掉這幾個場景的氣泡，等它們的人立刻往下走。
func drop_bubbles(ids: Array) -> void:
	if is_instance_valid(_bubble_host):
		_bubble_host.drop(ids)


## Story precedes item/progression autoload readiness. Bind once on the first
## real host, after all owners exist, rather than querying during silent install.
func _bind_bubble_facts() -> void:
	if _bubble_facts_bound:
		return
	_bubble_facts_bound = true
	GameState.flag_changed.connect(func(_id: StringName, _value: Variant) -> void: _refresh_bubble_admission())
	Progression.story_transaction_committed.connect(func(_id: StringName) -> void: _refresh_bubble_admission())
	StoryItems.acquired.connect(_on_bubble_item_fact)
	StoryItems.transferred.connect(_on_bubble_item_fact)


func _on_bubble_item_fact(_item: StoryItemData) -> void:
	_refresh_bubble_admission()


func _bubble_request_available(id: StringName, request: int) -> bool:
	# A naturally completed request may still be inside its host's callback.
	# Standalone hosts and already-retired handles retain their original owner.
	if request == 0 or not (_passive_requests.get(id, []) as Array).has(request):
		return true
	return scene_available(id)


## 地圖上還有字幕在顯示或排隊。
func bubbles_showing() -> bool:
	return is_instance_valid(_bubble_host) and _bubble_host.is_busy()


func _refresh_bubble_admission() -> void:
	if is_instance_valid(_bubble_host) and not _bubble_host.is_queued_for_deletion() and _bubble_host.is_busy():
		_bubble_host.cancel_unavailable(_bubble_request_available)


func _on_bubbles_finished(id: StringName) -> void:
	_on_passive_finished(id)


func _on_bubbles_cancelled(id: StringName, request: int) -> void:
	if request == 0:
		return # A standalone host has no Story producer authority.
	var requests: Array = _passive_requests.get(id, [])
	var index := requests.find(request)
	if index < 0:
		return # Retired host/request cannot cancel a newer same-id presentation.
	requests.remove_at(index)
	if requests.is_empty():
		_passive_requests.erase(id)
		if not _completed.has(id):
			_seen.erase(id)
	_complete_request(request, false)


func _on_passive_finished(id: StringName, expected_request := 0) -> void:
	var requests: Array = _passive_requests.get(id, [])
	if requests.is_empty():
		return  # 已取消或舊宿主的延遲回呼，不再寫完成旗標。
	if expected_request != 0 and int(requests[0]) != expected_request:
		return  # auto-skip 舊請求的延遲回呼不能完成取消後新入隊的同名場景。
	var guarded: Dictionary = result_completion.complete(id, int(requests[0])) if is_instance_valid(result_completion) else {}
	if not guarded.get("handled", false):
		guarded = passive_completion_gate.call(id, int(requests[0])) if passive_completion_gate.is_valid() else {}
	if guarded.get("handled", false) and not guarded.get("ready", false):
		return
	var context := presentation_context_for_request(id,int(requests[0]))
	var request := int(requests.pop_front())
	if requests.is_empty():
		_passive_requests.erase(id)
	var applied := {"ok": true, "failure_scene": ""} if guarded.get("handled", false) else _apply_scene_results(id)
	var source_completed := bool(guarded.get("source_completed", applied["ok"]))
	var guarded_fallback := not source_completed and guarded.has("next_scene")
	var chained := false
	if guarded_fallback:
		_pending_next.erase(id)
		chained = _queue_dynamic_scene(StringName(guarded["next_scene"]), request, context)
	_finished_request = request
	if guarded.get("terminal_batch", false):
		result_completion.publish()
	_signal_source_result(id, context, request, source_completed)
	_finished_request = 0
	if not chained:
		_complete_request(request, source_completed)
	if guarded.get("terminal_batch", false):
		result_completion.finish()
	if guarded_fallback:
		_start_queued_cinematic()
		return
	var next := StringName(str(applied["failure_scene"])) if not applied["ok"] else StringName(str((_scenes.get(String(id), {}) as Dictionary).get("then", "")))
	if next != &"" and has_scene(next):
		play(next, applied["ok"], context)


func play(id: StringName, once := true, context: Dictionary = {}) -> bool:
	return _enqueue_request(id, once, context) != 0


func _can_dismiss_radio(scene: Dictionary) -> bool:
	if scene.get("mode") != "radio" or typeof(scene.get("dismissible")) != TYPE_BOOL or not scene["dismissible"]:
		return false
	for key in ["freeze", "results", "set_flags", "transfer_items", "then", "completion_policy"]:
		if scene.has(key):
			return false
	return true


func _enqueue_request(id: StringName, once: bool, context: Dictionary, waiting := false, owns_context := false) -> int:
	if result_publication_active():
		return 0
	if id == &"" or not has_scene(id):
		if id != &"":
			push_warning("[Story] 找不到劇情場景：%s" % id)
		return 0
	if str((_scenes[String(id)] as Dictionary).get("mode", "")) == String(MODE_DISPATCH):
		var target := resolve_dispatch(id)
		return 0 if target == &"" else _enqueue_request(target, false, context, waiting, owns_context)
	if once and _seen.has(id):
		return 0
	if not scene_available(id):
		return 0
	if not can_transfer_for(id):
		push_warning("[Story] 場景 %s 要交出的原件不在手上，未開始播放" % id)
		return 0
	_request_serial += 1
	var request := _request_serial
	if owns_context:
		_context_request = request
	if waiting:
		_waiters[request] = true
	_seen[id] = true
	var scene: Dictionary = _scenes[String(id)]
	var mode := StringName(str(scene.get("mode", "radio")))
	if mode == MODE_CINEMATIC or mode == MODE_ANIMATED or mode == MODE_DIALOGUE:
		if is_cinematic_active():
			_cinematic_queue.append({"id": id, "context": presentation_context(context), "request": request})
		else:
			_start_cinematic(id, context, request)
	else:
		if not _passive_requests.has(id):
			_passive_requests[id] = []
		_passive_requests[id].append(request)
		_passive_contexts[request] = presentation_context(context)
		if mode != MODE_BUBBLES or not _play_bubbles(id, request):
			scene_started.emit(id, MODE_RADIO)
			# 重要通訊凍結世界等確認；自動略過（測試）時照一般通訊播，不卡住流程。
			_layer.enqueue_radio(id, resolved_lines(id), mode == MODE_RADIO and bool(scene.get("freeze", false)) and not auto_skip, _can_dismiss_radio(scene))
	return request


## 氣泡場景：有宿主、講者全都在地圖上才用氣泡；測試的 auto_skip 立即結束。回傳 false 代表改用通訊。
func _play_bubbles(id: StringName, request: int) -> bool:
	var lines := resolved_lines(id)
	if auto_skip:
		scene_started.emit(id, MODE_BUBBLES)
		_on_passive_finished.call_deferred(id, request)
		return true
	if not is_instance_valid(_bubble_host) or not _bubble_host.can_show_all(lines):
		return false
	scene_started.emit(id, MODE_BUBBLES)
	_bubble_host.show_lines(id, lines, request)
	return true


## 播放並等待該場景結束，包含接在後面的 then 場景（場景不存在，或 once 為 true 且已看過時立即返回）。
func play_and_wait(id: StringName, once := true, context: Dictionary = {}) -> bool:
	return await _wait_for_request(_enqueue_request(id,once,context,true))


## A live owner supplies transient context, never world flags or save data.
## Reject concurrent ownership; bind the lease before any scene-start callback.
func play_contextual_and_wait(id: StringName, names: Array[StringName], context: Dictionary = {}) -> bool:
	if names.is_empty() or names.size() > 8 or is_cinematic_active() or is_replaying() or result_publication_active() or not _cinematic_queue.is_empty() or _context_request != 0 or not outcomes.context_facts.is_empty():
		return false
	if not has_scene(id) or str((_scenes[String(id)] as Dictionary).get("mode","")) not in [String(MODE_ANIMATED),String(MODE_CINEMATIC),String(MODE_DIALOGUE)]:
		return false
	var providers := outcomes.runtime_facts.values()
	for name: StringName in names:
		if not providers.has("context:" + String(name)):
			return false
	for name: StringName in names:
		outcomes.context_facts[String(name)] = true
	var request := _enqueue_request(id,false,context,true,true)
	if request == 0:
		outcomes.context_facts.clear()
	return await _wait_for_request(request)


func _wait_for_request(request: int) -> bool:
	if request == 0:
		return false
	while not _request_results.has(request):
		await request_settled
	var completed := _request_results[request]
	_request_results.erase(request)
	_waiters.erase(request)
	return completed


func _complete_request(request: int, completed: bool) -> void:
	if request == 0:
		return
	_passive_contexts.erase(request)
	if request == _context_request:
		outcomes.context_facts.clear()
		_context_request = 0
	if _waiters.has(request):
		_request_results[request] = completed
	request_settled.emit(request, completed)


## 跳過目前的過場（與按 Esc 相同）。
func skip_cinematic() -> void:
	if not is_cinematic_active():
		return
	if is_instance_valid(_player) and _player.is_running():
		_player.skip()
	else:
		_layer.finish_cinematic()


## 略過這一場是離開（什麼都不算）還是跳過（照看完算）。skip_once_seen 的場景第一次要看完，看過一次以後（跨輪）可以跳過。
func cancels_on_skip(id: StringName) -> bool:
	var scene: Dictionary = _scenes.get(String(id), {})
	return _can_cancel_on_skip(scene) and not (scene.get("skip_once_seen", false) == true and WatchedScenes.has(id))


func _can_cancel_on_skip(scene: Dictionary) -> bool:
	var policy: Variant = scene.get("cancel_on_skip", false)
	return policy is bool and policy and scene.get("mode") == String(MODE_ANIMATED) \
			and not scene.has("then") and not offers_choice(scene)


## 演過一次的場景再來一次時，拿掉標了 first_time 的步驟（ST-97：凜只問一次他的褲管）。只有演出步驟會標，不影響結果與選項。
static func without_first_time(scene: Dictionary) -> Dictionary:
	var steps: Variant = scene.get("steps", [])
	if not steps is Array:
		return scene
	var again := scene.duplicate()
	again["steps"] = (steps as Array).filter(func(step: Variant) -> bool: return not (step is Dictionary and step.get("first_time") == true))
	return again


func _start_cinematic(id: StringName, context: Dictionary = {}, request := 0, skip_tail := false) -> void:
	_presentation_generation += 1
	_current_cinematic = id
	_current_request = request
	_presentation_context = presentation_context(context)
	var scene: Dictionary = _scenes.get(String(id), {})
	var animated := str(scene.get("mode", "")) == String(MODE_ANIMATED)
	var facts: Variant = scene.get("context_facts", [])
	if facts is Array and not (facts as Array).is_empty():
		for key: Variant in facts:
			outcomes.context_facts[str(key)] = true
		_context_request = request
	if _presentation_context.get("framing_source") == "person" and _passive_requests.keys().any(_follows):
		cut_radio()
	scene_started.emit(id, MODE_ANIMATED if animated else MODE_CINEMATIC)
	# 「略過過場動畫」只略過看的部分：要玩家做決定的場景照常播，不然預設選項會讓出門、交付這類決定永遠選不到。
	if skip_tail or auto_skip or (Settings.get_skip_cutscenes() and not cancels_on_skip(id) and not offers_choice(scene)):
		_retry_auto_skip_choices(id, request, _presentation_generation)
		return
	if not animated and uses_cinematic_framing(id, _presentation_context):
		_framing_token = framing.acquire(self)
	elif not uses_cinematic_framing(id, _presentation_context):
		framing.clear_preview()
	if animated:
		_player = CutscenePlayer.new()
		add_child(_player)
		_player.finished.connect(_on_cinematic_finished)
		_player.play(id, without_first_time(scene) if _completed.has(id) else scene)
		return
	_layer.start_cinematic(id, resolved_lines(id))


func _finish_auto_skip(id: StringName, generation: int) -> void:
	if generation == _presentation_generation:
		_on_cinematic_finished(id)


func _retry_auto_skip_choices(id: StringName, request: int, generation: int) -> void:
	if generation != _presentation_generation or id != _current_cinematic or request != _current_request:
		return
	var retry := _retry_auto_skip_choices.bind(id, request, generation)
	if apply_default_choices(_scenes.get(String(id), {}), retry):
		_finish_auto_skip.call_deferred(id, generation)


func _on_cinematic_finished(id: StringName, expected_request := 0) -> void:
	if _current_cinematic != id or (expected_request != 0 and expected_request != _current_request):
		return
	if is_instance_valid(_player) and _player.scene_id == id and _player.user_skipped and cancels_on_skip(id):
		_cancel_skipped_cinematic(id)
		return
	if is_instance_valid(_player) and not _player.user_skipped and _scenes.get(String(id), {}).get("skip_once_seen", false) == true:
		WatchedScenes.mark(id)
	var guarded: Dictionary = result_completion.complete(id, _current_request) if is_instance_valid(result_completion) else {}
	if not guarded.get("handled", false):
		guarded = cinematic_completion_gate.call(id, _current_request) if cinematic_completion_gate.is_valid() else {}
	if guarded.get("handled", false) and not guarded.get("ready", false):
		return
	_current_cinematic = &""
	var completed_request := _current_request
	_current_request = 0
	framing.release(_framing_token)
	_framing_token = 0
	var applied := {"ok": true, "failure_scene": ""} if guarded.get("handled", false) else _apply_scene_results(id)
	var source_completed := bool(guarded.get("source_completed", applied["ok"]))
	var context := _presentation_context
	var chosen: StringName = _pending_next.get(id, &"")
	_pending_next.erase(id)
	var chained := false
	if guarded.has("next_scene"):
		# A durable owner resolved this continuation, including an intentional
		# empty target. A freed skipped player must not resurrect its authored then.
		chained = _queue_dynamic_scene(StringName(guarded["next_scene"]), completed_request, context)
	elif not applied["ok"]:
		chained = _queue_dynamic_scene(StringName(str(applied["failure_scene"])), completed_request, context)
	elif chosen != &"":
		chained = _queue_dynamic_scene(chosen, completed_request, context)
	else:
		chained = _queue_chained_scene(id, completed_request)
	_presentation_context = {}
	_finished_request = completed_request
	if guarded.get("terminal_batch", false):
		result_completion.publish()
	_signal_source_result(id, context, completed_request, source_completed)
	_finished_request = 0
	if not chained:
		_complete_request(completed_request, source_completed)
	if guarded.get("terminal_batch", false):
		result_completion.finish()
	_start_queued_cinematic()


## A refusal retires the source presentation without publishing its story effects.
## A chained fallback can still settle the original interaction as a whole.
func _signal_source_result(id: StringName, context: Dictionary, request: int, completed: bool) -> void:
	if completed:
		scene_finished.emit(id)
		return
	if not _completed.has(id) and not _passive_requests.has(id):
		_seen.erase(id)
	presentation_cancelled.emit(id, context, &"result_refused", request)


## Leave an authored choice without applying its default or retiring unrelated presentations.
func cancel_active_choice(player: CutscenePlayer) -> void:
	if player != _player or player.scene_id != _current_cinematic or not player.choice_active() or choice_save_pending():
		return
	_player = null
	player.cancel()
	_cancel_skipped_cinematic(player.scene_id)


func _cancel_skipped_cinematic(id: StringName) -> void:
	var request := _current_request
	presentation_cancelled.emit(id, current_presentation_context(), &"skip", request)
	_current_cinematic = &""
	_current_request = 0
	_presentation_context = {}
	framing.release(_framing_token)
	_framing_token = 0
	_pending_transfers.erase(id)
	_pending_next.erase(id)
	if not _completed.has(id):
		_seen.erase(id)
	_complete_request(request, false)
	_start_queued_cinematic()


func _start_queued_cinematic() -> void:
	if _current_cinematic == &"" and not _cinematic_queue.is_empty():
		var queued: Dictionary = _cinematic_queue.pop_front()
		_start_cinematic(queued.id, queued.context, queued.request, queued.get("skip_tail", false))


## 選項或交易失敗指定的接續場景：不論是否看過都接著播（可回到上一個選擇），條件不成立時不接。
func _queue_dynamic_scene(next: StringName, request: int, context: Dictionary) -> bool:
	if next == &"" or not has_scene(next):
		return false
	var target := resolve_dispatch(next)
	if target == &"" or not scene_available(target) or not can_transfer_for(target):
		return false
	_seen[target] = true
	_cinematic_queue.push_front({"id": target, "context": context.duplicate(true), "request": request})
	return true


## 按 Esc 略過一段之後，接續的段落還播不播：
## 1. 資料寫明 skip_then="play" 就播（NE-571：跌倒可以略過，之後的對答照樣聽得到）。
## 2. 後面還有問題等玩家回答，或這一段已經扣款、寫旗標而後面還有結果沒寫完，也照播；否則主線接不回來 (第二章阿梨的四十塊)。
## 其餘單純一串演出，按一次就整串略過；還沒寫下結果的，下次互動從頭再播。
func _plays_next_after_skip(scene: Dictionary) -> bool:
	if scene.get("mode") != String(MODE_ANIMATED):
		return false
	var config: Variant = scene.get("skip_then", false)
	if config is String:
		return config == SKIP_THEN_PLAY
	if config is bool and config:
		return false  # 明示的收尾由 _skip_tail_target 處理
	var committed := not StoryOutcomes.operations(scene).is_empty()
	var visited: Dictionary[StringName, bool] = {}
	var next := StringName(str(scene.get("then", "")))
	while next != &"" and not visited.has(next):
		visited[next] = true
		var target: Dictionary = _scenes.get(String(resolve_dispatch(next)), {})
		if offers_choice(target) or (committed and not StoryOutcomes.operations(target).is_empty()):
			return true
		next = StringName(str(target.get("then", "")))
	return false


## 明示略過可跨過同一門檻下、沒有獨立結果或世界動作的一段演出。
func _skip_tail_target(id: String, scene: Dictionary) -> StringName:
	if scene.get("mode") != String(MODE_ANIMATED) or offers_choice(scene):
		return &""
	var next := str(scene.get("then", ""))
	var tail: Dictionary = _scenes.get(next, {})
	if tail.has("then"):
		if tail.get("skip_then", false) != true or _scene_sources.get(next) != _scene_sources.get(id) \
				or tail.has("cancel_on_skip") or not _can_replay_chain_middle(scene, tail):
			return &""
		var middle_steps: Variant = tail.get("steps", [])
		if not middle_steps is Array or CutsceneChecker._expanded_steps(middle_steps).any(func(step: Variant) -> bool:
			return not step is Dictionary or step.get("do") == "world_action"):
			return &""
		next = str(tail["then"])
		tail = _scenes.get(next, {})
	if tail.get("mode") != String(MODE_ANIMATED) or _scene_sources.get(next) != _scene_sources.get(id) \
			or tail.has("then") or tail.has("transfer_items") or tail.has("on_failure") or _can_cancel_on_skip(tail) \
			or offers_choice(tail):
		return &""
	var results := StoryOutcomes.operations(tail)
	if results.is_empty() or not results.all(func(op: Dictionary) -> bool: return op.get("kind") == "flag"):
		return &""
	return StringName(next)


## 結束後接著播 then。Esc 略過後，只完成明示的旗標收尾；skip_then 是「play」的照常播下一段。
## then 是分派時改依當下進度挑段落。
func _queue_chained_scene(id: StringName, request: int) -> bool:
	var scene: Dictionary = _scenes.get(String(id), {})
	var next := StringName(str(scene.get("then", "")))
	if next == &"" or not has_scene(next):
		return false
	var skipped := is_instance_valid(_player) and _player.user_skipped and not _plays_next_after_skip(scene)
	if skipped:
		var finish_tail: Variant = scene.get("skip_then", false)
		if not finish_tail is bool or not finish_tail:
			return false
		next = _skip_tail_target(String(id), scene)
		if next == &"":
			return false
	# 接到分派時依當下進度挑段落（和選項接續一樣，可以回到看過的中樞，例如客人名單）。
	var target: Dictionary = _scenes[String(next)]
	if target.get("mode") == String(MODE_DISPATCH):
		return _queue_dynamic_scene(next, request, _presentation_context)
	if (_seen.has(next) and (skipped or not (_can_replay_chain_middle(scene, target) or _asks_again(target)))) or not scene_available(next):
		return false
	_seen[next] = true
	_cinematic_queue.push_front({"id": next, "context": _presentation_context.duplicate(true),
			"request": request, "skip_tail": skipped})
	return true


## 問到一半先退出的問題：條件還成立就代表還沒有答案，再談一次要再問 (第一章阿梨的點餐選「先不點」，之後得問得到)。
func _asks_again(target: Dictionary) -> bool:
	return target.has("when") and offers_choice(target)


## 三段共用尚未完成的條件時，允許重看無結果的中段，讓舊存檔也能接到原本的收尾。
func _can_replay_chain_middle(origin: Dictionary, middle: Dictionary) -> bool:
	var condition: Variant = middle.get("when", {})
	if middle.get("mode") != String(MODE_ANIMATED) or not condition is Dictionary or condition.is_empty() or origin.get("when") != condition:
		return false
	var pending: Variant = condition.get("not", {})
	if not pending is Dictionary or not pending.has("flag") or pending.get("equals", true) != true:
		return false
	var tail: Dictionary = _scenes.get(str(middle.get("then", "")), {})
	return tail.get("mode") == String(MODE_ANIMATED) and tail.get("when") == condition and not tail.has("then") \
			and not offers_choice(middle) and not middle.has("results") and not middle.has("set_flags") \
			and not middle.has("transfer_items") and not middle.has("completion_policy") and not middle.has("on_failure") \
			and not middle.has("context_facts") and StoryOutcomes.operations(tail).any(func(op: Dictionary) -> bool:
				return op.get("kind") == "flag" and op.get("id") == pending["flag"] and op.get("value", true) == true)


## 場景所在的劇本檔名（不含副檔名，例如 ch1_kasa）：配音清單與真人語音的資料夾都用它。
func voice_source(id: StringName) -> String:
	return str(_scene_sources.get(String(id), "")).get_file().get_basename()


## 把台詞的講者 id 換成顯示資料（名字、顏色、頭像），填入 {death_time}，帶上顯示前的沉默秒數 delay。
## 說話聲用的資訊（design/23-dialogue-voice）：chapter（劇本檔名）、vo（音檔名）、tone（語氣）、formal（系統的聲音）。
func _resolve_lines(raw: Variant, scene_id: StringName = &"") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if typeof(raw) != TYPE_ARRAY:
		return result
	for entry: Variant in raw:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var info := speaker(str(entry.get("speaker", "")), str(entry.get("mood", "")))
		var resolved := {
			"speaker": str(entry.get("speaker", "")),
			"name": str(info.get("name", "")),
			"color": Color(str(info.get("color", "#ffffff"))),
			"portrait": str(info.get("portrait", "")),
			"text": StoryReactions.fill_placeholders(str(entry.get("text", "")), _death_clock()),
			"formal": bool(info.get("formal", false)),
		}
		if scene_id != &"":
			var source := voice_source(scene_id)
			var voice := VoiceLines.entry(source, String(scene_id), str(entry.get("text", "")))
			resolved["chapter"] = source
			if not voice.is_empty():
				resolved["vo"] = voice["audio"]
				resolved["tone"] = voice["tone"]
		var delay := StoryReactions.line_delay(entry)
		if delay > 0.0:
			resolved["delay"] = delay
		result.append(resolved)
	return result


## {death_time} 要填的世界時間：剛剛死亡的時間；還沒死過就用現在的。
func _death_clock() -> String:
	return GameState.last_death_clock if not GameState.last_death_clock.is_empty() else GameState.world_clock_text()


func progress_snapshot() -> Array:
	return _completed.keys()


func restore_progress(raw: Variant, where := "story/seen", cancel_presentation := true) -> void:
	if cancel_presentation:
		reset_active_presentation(&"load")
	_seen.clear()
	_completed.clear()
	if not raw is Array:
		push_warning("[Story] %s 不是清單，退回空觀看紀錄" % where)
		return
	for entry: Variant in raw:
		var id := StringName(str(entry))
		if has_scene(id):
			_seen[id] = true
			_completed[id] = true
		else:
			push_warning("[Story] %s/%s 場景不存在，已略過" % [where, id])


func apply_choice(option: Dictionary, retry: Callable = Callable()) -> bool:
	if result_publication_active():
		return false
	if is_instance_valid(result_completion):
		var guarded: Dictionary = result_completion.choose(option, retry)
		if guarded.get("handled", false):
			return guarded.get("accepted", false)
	var flags: Variant = option.get("set_flags", {})
	for flag: Variant in StoryRules.flag_names(flags):
		GameState.set_flag(StringName(str(flag)), flags[flag] if flags is Dictionary else true)
	var target := StringName(str(option.get("target", "")))
	if target != &"" and _current_cinematic != &"":
		_pending_next[_current_cinematic] = target
	var transfers := StoryRules.transfer_ids(option)
	if transfers.is_empty():
		return true
	if _current_cinematic == &"":
		push_warning("[Story] 選項 %s 要交出原件，但沒有進行中的場景可以承接，已忽略" % option.get("id", ""))
		return true
	var queued: Array = _pending_transfers.get(_current_cinematic, [])
	queued.append_array(transfers)
	_pending_transfers[_current_cinematic] = queued
	return true


func choice_save_pending() -> bool:
	return is_instance_valid(result_completion) and result_completion.choice_pending()


## Skip uses explicit defaults, so gates cannot depend on an unanswered question.
## 場景裡有沒有要玩家做的選擇（含分支裡的選擇）。
func offers_choice(scene: Dictionary) -> bool:
	return _steps_offer_choice(scene.get("steps", []))


func _steps_offer_choice(raw: Variant) -> bool:
	if not raw is Array:
		return false
	for step: Variant in raw:
		if not step is Dictionary:
			continue
		if step.get("do") == "choice":
			return true
		if step.get("do") == "branch" and (_steps_offer_choice(step.get("steps", [])) or _steps_offer_choice(step.get("else_steps", []))):
			return true
	return false


func apply_default_choices(scene: Dictionary, retry: Callable = Callable()) -> bool:
	return _resolve_skipped_steps(scene.get("steps", []), retry)


func _resolve_skipped_steps(raw: Variant, retry: Callable = Callable()) -> bool:
	if not raw is Array:
		return true
	for step: Variant in raw:
		if not step is Dictionary:
			continue
		if step.get("do") == "choice":
			var option := StoryRules.default_option(step, StoryRules.options(step, GameState.has_flag, StoryItems.owns))
			if not apply_choice(option, retry) or not _resolve_skipped_steps(option.get("steps", []), retry):
				return false
		elif step.get("do") == "branch":
			if not _resolve_skipped_steps(step.get("steps", []) if StoryRules.eligible(step, GameState.has_flag, StoryItems.owns) else step.get("else_steps", []), retry):
				return false
	return true


func death_sequence(chapter: StringName, count := -1) -> Dictionary:
	var state := restoration_state()
	if not state.is_empty():
		return _pick_sequence(state["sequences"], int(GameState.get_flag(StringName(str(state["counter"])), 0)) if count < 0 else count)
	return _pick_sequence(_death_sequences.get(chapter, []), GameState.deaths if count < 0 else count)


## 現在適用的復原狀態；都不成立時是空字典。
func restoration_state() -> Dictionary:
	for i in range(_restoration_states.size() - 1, -1, -1):
		var state: Variant = _restoration_states[i]
		if state is Dictionary and state.get("sequences") is Array and state.has("counter") and StoryRules.holds(state.get("when", {})):
			return state
	return {}


## 每次死亡記一次：這一章死了幾次（章節有登記才記），以及進入目前的狀態以後死了幾次（話越說越少要靠它，不能用總次數）。
func count_restoration(chapter: StringName = &"", cause: StringName = &"") -> void:
	_add_one(_restoration_counters.get(chapter, &""))
	var causes: Dictionary = _cause_counters.get(chapter, {})
	for prefix: Variant in causes:
		if String(cause).begins_with(str(prefix)):
			_add_one(StringName(str(causes[prefix])))
	var state := restoration_state()
	if not state.is_empty():
		_add_one(StringName(str(state["counter"])))


func _add_one(counter: StringName) -> void:
	if counter != &"":
		GameState.set_flag(counter, GameState.get_flag(counter, 0) + 1)   # 不轉整數：型別要和章節檔的預設值一樣，還原時才不會當成損毀
		outcomes.refresh_derived()   # 筆記本寫了幾行是從次數推得的


## 原帳上的累計：故事開始前的次數加上這一輪的（PLOT「累計次數」）。
func restoration_total() -> int:
	return PRIOR_RESTORATIONS + GameState.deaths


func _pick_sequence(raw: Variant, actual: int) -> Dictionary:
	var result := {}
	var threshold := -1
	if not raw is Array:
		return result
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var minimum_raw: Variant = entry.get("min_deaths", 1)
		if not (minimum_raw is int or minimum_raw is float):
			continue
		var minimum := int(minimum_raw)
		if minimum <= actual and minimum >= threshold:
			result = entry
			threshold = minimum
	return result


func validate_restoration_states(raw: Array) -> PackedStringArray:
	var problems := PackedStringArray()
	for i in raw.size():
		var state: Variant = raw[i]
		var where := "restoration_states/%d" % i
		if not state is Dictionary or str(state.get("counter", "")).is_empty() or not state.get("sequences") is Array:
			problems.append("%s 必須有 counter 與 sequences" % where)
			continue
		var condition := StoryConditionTree.validate(state.get("when", {}), outcomes.transactions)
		if not condition["valid"]:
			problems.append("%s/when 無效" % where)
		problems.append_array(validate_death_sequences(where, state["sequences"]))
	return problems


func validate_death_sequences(chapter: String, raw: Variant) -> PackedStringArray:
	var problems := PackedStringArray()
	if not raw is Array:
		return PackedStringArray(["章節 %s 的 death_sequences 必須是清單" % chapter])
	for i in raw.size():
		var entry: Variant = raw[i]
		var where := "章節 %s/death_sequences/%d" % [chapter, i]
		if not entry is Dictionary or not entry.get("steps") is Array:
			problems.append("%s 必須是有 steps 清單的物件" % where)
			continue
		var steps: Array = entry.steps
		var record: Variant = entry.get("record", "")
		if not record is String or not (record.is_empty() or record in RestorationRecord.KINDS):
			problems.append("%s/record 未知種類 %s" % [where, record])
		# 直接顯示的畫面最多一句，也可以沒有話。
		if bool(entry.get("instant", false)):
			if steps.size() > 1:
				problems.append("%s/steps 直接顯示時最多一句" % where)
		elif steps.is_empty() or steps.size() > 8:
			problems.append("%s/steps 必須有 1 到 8 步" % where)
		for j in steps.size():
			var step: Variant = steps[j]
			if not step is Dictionary:
				problems.append("%s/steps/%d 不是物件" % [where, j])
				continue
			var kind := str(step.get("kind", "line"))
			if not kind in ["line", "status", "card"]:
				problems.append("%s/steps/%d 未知種類 %s" % [where, j, kind])
			if kind != "card" and str(step.get("text", "")).strip_edges().is_empty():
				problems.append("%s/steps/%d 缺少文字" % [where, j])
			if kind == "line" and not _speakers.has(str(step.get("speaker", ""))):
				problems.append("%s/steps/%d 講者未定義" % [where, j])
			var seconds: Variant = step.get("time", 0.6)
			if not (seconds is int or seconds is float) or float(seconds) < 0.0 or float(seconds) > 3.0:
				problems.append("%s/steps/%d/time 必須在 0 到 3 秒" % [where, j])
	return problems
