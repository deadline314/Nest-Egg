class_name NpcData
extends Resource
## 場景人物定義：站在關卡裡，玩家靠近按互動鍵就會說話。新增人物只需要一份 .tres 與一個地圖字元（LevelData.legend）。
## 台詞放在章節劇本（data/story/*.json，mode 為 dialogue），這裡只決定「什麼時候說哪一段、說完給什麼」。

## 可交談的人物，或由玩家調查的場景目標。調查目標可用固定骨架表現沒有回應的人。
enum Kind { PERSON, OBJECT }

const PERSON_PROMPT := {"zh": "{interact} 和%s說話", "ja": "{interact} %sと話す", "en": "{interact} Talk to %s"}
const OBJECT_PROMPT := {"zh": "{interact} 看一下%s", "ja": "{interact} %sを調べる", "en": "{interact} Inspect %s"}
## 附近有敵人在戰鬥時取代交談提示的說明（NE-432）：人物與調查點共用。
const COMBAT_PROMPT := {"zh": "有敵人盯著你，打倒或甩掉他們再來聊", "ja": "敵に見つかってる。倒すか振り切ってから話そう", "en": "Someone's onto you. Beat them or shake them off, then talk"}

@export var id: StringName = &"npc"
@export var kind: Kind = Kind.PERSON
@export var display_name: String = "路人"
## 講者 id（章節劇本 speakers）：沒有骨架外觀時，用這位講者的頭像做剪影。
@export var speaker: String = ""
## 骨架外觀 id（art/characters/<id>/）。找不到時自動退回頭像剪影。
@export var rig_id: String = ""
## A live room controller must authorize this interaction after validating its state.
@export var start_locked_locally := false
## 站姿（CutsceneActor.POSES 之一），例如受傷的人用 crouch。
@export var pose: StringName = &"idle"
## 換姿勢的條件（ST-21）：pose_before_flag 還沒寫入時用 pose_before，寫入後用 pose。
## 例如守門人停機後先站著，凜扶他坐下（旗標寫入）之後才坐在凳子上；兩個欄位都空白＝一直用 pose。
@export var pose_before_flag: StringName = &""
@export var pose_before: StringName = &""
## 專屬工作循環（art/rigs/npc_animations.json 的 loops，例如 stir、hammer、tablet；空白＝只有待機呼吸）與幅度倍率。
@export var loop: StringName = &""
@export var loop_scale: float = 1.0
## 固定工位的工作循環在招呼玩家或轉頭回應聲音時暫停。
@export var pause_work_near_player := false
## 原本面向（-1 左、1 右）；玩家靠近時會轉向玩家。
@export var facing: int = -1
## 互動提示（一句重點，可用 {interact}）；空白時用「{interact} 和<名字>說話」。
@export var prompt: String = ""
@export var localized_prompts: Dictionary[String, String] = {}
## 出現條件：這個旗標成立才在地圖上出現（空白＝不限）；例如阿梨下班後才在門外麵攤。
@export var spawn_requires_flag: StringName = &""
## 消失條件：這個旗標成立就不在地圖上（空白＝不限）；例如阿梨收店後館內就沒有她。
@export var spawn_unless_flag: StringName = &""
## 對話清單（見 NpcTalk）。
@export var talks: Array[NpcTalk] = []
## 走近時的短反應（見 NpcReaction，NE-240）：不開口、不鎖操作，初見、回訪、凜死過之後、劇情前後可以不同。
@export var reactions: Array[NpcReaction] = []


## 依劇情旗標決定現在是否在地圖上；flag_reader 預設讀本輪旗標。
func should_spawn(flag_reader: Callable = Callable()) -> bool:
	var reader := flag_reader if flag_reader.is_valid() else GameState.has_flag
	if spawn_requires_flag != &"" and not bool(reader.call(spawn_requires_flag)):
		return false
	return spawn_unless_flag == &"" or not bool(reader.call(spawn_unless_flag))


func prompt_text(language: String = StoryLocale.SOURCE_LANGUAGE) -> String:
	if not prompt.is_empty():
		return StoryLocale.optional_text(localized_prompts, language, prompt)
	var templates := OBJECT_PROMPT if kind == Kind.OBJECT else PERSON_PROMPT
	return templates.get(language, templates[StoryLocale.SOURCE_LANGUAGE]) % display_name


static func combat_prompt_text(language: String = StoryLocale.SOURCE_LANGUAGE) -> String:
	return COMBAT_PROMPT.get(language, COMBAT_PROMPT[StoryLocale.SOURCE_LANGUAGE])


## 依已談過的次數與劇情進度挑出這次要說的一段（符合條件的最後一段）。回傳在 talks 中的位置，沒有可用的回傳 -1。
## seen_scene：回傳某個劇情場景本輪是否播過；deaths：本輪累計死亡次數（人物對死亡的反應，見 NpcTalk.min_deaths）。
func pick_talk(talk_count: int, seen_scene: Callable, deaths := 0, flag_reader: Callable = Callable(), item_reader: Callable = Callable(), custody_reader: Callable = Callable()) -> int:
	var picked := -1
	for index in talks.size():
		var talk := talks[index]
		if talk == null or talk.min_talks > talk_count or talk.min_deaths > deaths:
			continue
		if talk.after_scene != &"" and not bool(seen_scene.call(talk.after_scene)):
			continue
		if talk.once and bool(seen_scene.call(talk.scene)):
			continue
		if talk.requires_flag != &"" and (not flag_reader.is_valid() or not bool(flag_reader.call(talk.requires_flag))):
			continue
		if talk.unless_flag != &"" and flag_reader.is_valid() and bool(flag_reader.call(talk.unless_flag)):
			continue
		if talk.requires_item != &"" and (not item_reader.is_valid() or not bool(item_reader.call(talk.requires_item))):
			continue
		var custody := talk.custody_conditions()
		if not custody.is_empty() and not StoryRules.custody_allows(custody, custody_reader):
			continue
		picked = index
	return picked


## 挑出這次走近要做的反應（符合條件的最後一個；once 的反應做過就跳過，done 是做過的位置）。沒有可用的回傳 -1。
func pick_reaction(talk_count: int, seen_scene: Callable, deaths := 0, flag_reader: Callable = Callable(), item_reader: Callable = Callable(), done: Dictionary = {}) -> int:
	var picked := -1
	for index in reactions.size():
		var reaction := reactions[index]
		if reaction == null or (reaction.once and done.has(index)):
			continue
		if reaction.matches(talk_count, seen_scene, deaths, flag_reader, item_reader):
			picked = index
	return picked


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("場景人物缺少 id")
	if display_name.is_empty():
		problems.append("人物 %s 缺少名稱" % id)
	if talks.is_empty():
		problems.append("人物 %s 沒有任何對話" % id)
	if facing != -1 and facing != 1:
		problems.append("人物 %s 的面向必須是 -1 或 1" % id)
	if not CutsceneActor.POSES.has(String(pose)):
		problems.append("人物 %s 的站姿「%s」不存在" % [id, pose])
	if loop != &"" and not NpcAnimator.loop_names().has(String(loop)):
		problems.append("人物 %s 的工作循環「%s」不存在（art/rigs/npc_animations.json 的 loops）" % [id, loop])
	if loop_scale <= 0.0 or loop_scale > 3.0:
		problems.append("人物 %s 的 loop_scale 必須在 0~3 之間" % id)
	var gestures: Variant = RigLibrary.load_json(NpcAnimator.DATA_PATH).get("gestures", {})
	for reaction in reactions:
		if reaction == null:
			problems.append("人物 %s 的反應清單有空項目" % id)
		else:
			problems.append_array(reaction.validate(id, gestures if typeof(gestures) == TYPE_DICTIONARY else {}))
	for talk in talks:
		if talk == null:
			problems.append("人物 %s 的對話清單有空項目" % id)
		else:
			problems.append_array(talk.validate(id))
	return problems


## 依目前的旗標該用哪個姿勢（has_flag 是旗標讀取函式，測試可替換）。
func current_pose(has_flag: Callable) -> StringName:
	if pose_before_flag != &"" and pose_before != &"" and not bool(has_flag.call(pose_before_flag)):
		return pose_before
	return pose

