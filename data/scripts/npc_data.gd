class_name NpcData
extends Resource
## 場景人物定義：站在關卡裡，玩家靠近按互動鍵就會說話。新增人物只需要一份 .tres 與一個地圖字元（LevelData.legend）。
## 台詞放在章節劇本（data/story/*.json，mode 為 dialogue），這裡只決定「什麼時候說哪一段、說完給什麼」。

## 可交談的人物，或由玩家調查的場景目標。調查目標可用固定骨架表現沒有回應的人。
enum Kind { PERSON, OBJECT }

const PERSON_PROMPT := {"zh": "{interact} 和%s說話", "ja": "{interact} %sと話す", "en": "{interact} Talk to %s"}
const OBJECT_PROMPT := {"zh": "{interact} 看一下%s", "ja": "{interact} %sを調べる", "en": "{interact} Look at %s"}
## 附近有敵人在戰鬥時取代交談提示的說明（NE-432）：對人說話和對東西動手各一句。
const COMBAT_PROMPT := {"zh": "有敵人盯著你，打倒或甩掉他們再來聊", "ja": "敵に見つかってる。倒すか、まいてから話そう", "en": "Someone's after you. Beat them or lose them, then come talk"}
const COMBAT_OBJECT_PROMPT := {"zh": "先解決敵人。", "ja": "先に敵を片づける。", "en": "Deal with the enemies first."}

## 站位微調的上限：半格。
const MAX_OFFSET := 8.0

@export var id: StringName = &"npc"
@export var kind: Kind = Kind.PERSON
@export var display_name: String = "路人"
## 講者 id（章節劇本 speakers）：沒有骨架外觀時，用這位講者的頭像做剪影。
@export var speaker: String = ""
## 骨架外觀 id（art/characters/<id>/）。找不到時自動退回頭像剪影。
@export var rig_id: String = ""
## 專門畫的姿勢圖 id（art/figures/<id>/，見 StillFigure）：站姿的零件彎不出來的坐姿用它代替骨架；讀不到時退回 rig_id。
@export var figure: String = ""
## A live room controller must authorize this interaction after validating its state.
@export var start_locked_locally := false
## 站姿（CutsceneActor.POSES 之一），例如受傷的人用 crouch。
@export var pose: StringName = &"idle"
## 換姿勢的條件（ST-21）：pose_before_flag 還沒寫入時用 pose_before，寫入後用 pose。
## 例如守門人停機後先站著，凜扶他坐下（旗標寫入）之後才坐在凳子上；兩個欄位都空白＝一直用 pose。
@export var pose_before_flag: StringName = &""
@export var pose_before: StringName = &""
## 換外觀的條件（ST-97）：rig_before_flag 還沒寫入時用 rig_before，寫入後用 rig_id；進關卡時決定，站在眼前不會突然換掉。
@export var rig_before_flag: StringName = &""
@export var rig_before: String = ""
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
## 談話中這個旗標剛成立時不起身，直接接著談下一段（空白＝不接）；例如剛認識阿梨，坐著就繼續聊。
@export var keep_talking_flag: StringName = &""
## 有自己的位置與事情、不找人說話的路人（NE-568：排隊的人）。沒有可說的話時沒有提示與對話泡泡，也不轉身面向玩家，
## 只做走近的短反應；對話清單可以是空的，也可以等旗標成立後才開口。
@export var bystander := false
## 一直擱著或拿著東西的手（見 NpcHandRest）。
@export var hand_rests: Array[NpcHandRest] = []
## 拿到之後手上才有東西（例如老賈的午飯，NE-588）；空白＝一直都有。拿著的時候不轉身。
@export var hand_rests_flag: StringName = &""
## 手上有東西時改做的循環（例如低頭看碗）；空白＝照 loop。
@export var hand_rests_loop: StringName = &""
## 一直維持的表情（角色外觀 eye_states.expressions 的名稱）；空白＝平常的臉。
@export var expression: StringName = &""
## 身上的光比場景給的亮幾倍（1～1.6）：衣服跟背後的牆太像的人，才不會糊在一起。只調光，不換顏色。
@export var light_gain := 1.0
## 登場前先讓待機動作走幾秒：站在一起的人才不會同一個拍子。
@export var start_phase := 0.0
## 站位微調（像素，半格以內）：人與人的間距不必是整格。
@export var offset_x := 0.0
## 出現條件在玩家眼前成立時，從站位旁幾像素的地方走過來（正＝從右邊），走到了才能說話；0＝原地淡入。
## 用走的人換位置時由下一份資料接著演，所以離開時直接不見，不和下一個自己疊著淡出（NE-570：浴室的老K）。
@export var enter_from_x := 0.0
## 蹲下抱頭時往旁邊讓幾像素（正＝往右）：排隊時和旁邊的人不擠在一起；站起來回到原位。
@export var duck_offset_x := 0.0
## 隔著窗口才看得到的人：窗洞的範圍（以腳底為原點），超出的部分被牆擋住；空的＝整個人都看得到。
@export var window := Rect2()
## 窗口後面的人往上挪幾像素（椅子墊高），露出肩膀和手。
@export var window_rise := 0.0
## 對話清單（見 NpcTalk）。
@export var talks: Array[NpcTalk] = []
## 走近時的短反應（見 NpcReaction，NE-240）：不開口、不鎖操作，初見、回訪、凜死過之後、劇情前後可以不同。
@export var reactions: Array[NpcReaction] = []


## 現在手上該有什麼（還沒拿到就是空的）。
func current_rests(has_flag: Callable) -> Array[NpcHandRest]:
	return hand_rests if hand_rests_flag == &"" or has_flag.call(hand_rests_flag) else ([] as Array[NpcHandRest])


## 手固定在一個位置的人不能轉身；東西跟著掌心走的可以。
func hands_are_fixed(has_flag: Callable) -> bool:
	return current_rests(has_flag).any(func(rest: NpcHandRest) -> bool: return not rest.follows_hand)


func current_loop(has_flag: Callable) -> StringName:
	return hand_rests_loop if hand_rests_loop != &"" and not current_rests(has_flag).is_empty() else loop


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


func combat_prompt_text(language: String = StoryLocale.SOURCE_LANGUAGE) -> String:
	var lines := COMBAT_OBJECT_PROMPT if kind == Kind.OBJECT else COMBAT_PROMPT
	return lines.get(language, lines[StoryLocale.SOURCE_LANGUAGE])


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
	if talks.is_empty() and not bystander:
		problems.append("人物 %s 沒有任何對話" % id)
	if light_gain < 1.0 or light_gain > 1.6:
		problems.append("人物 %s 的 light_gain 要在 1～1.6" % id)
	if facing != -1 and facing != 1:
		problems.append("人物 %s 的面向必須是 -1 或 1" % id)
	if not CutsceneActor.POSES.has(String(pose)):
		problems.append("人物 %s 的站姿「%s」不存在" % [id, pose])
	for named: StringName in [loop, hand_rests_loop]:
		if named != &"" and not NpcAnimator.loop_names().has(String(named)):
			problems.append("人物 %s 的工作循環「%s」不存在（art/rigs/npc_animations.json 的 loops）" % [id, named])
	if loop_scale <= 0.0 or loop_scale > 3.0:
		problems.append("人物 %s 的 loop_scale 必須在 0~3 之間" % id)
	if start_phase < 0.0 or start_phase > CutsceneActor.MAX_PHASE:
		problems.append("人物 %s 的 start_phase 必須在 0~%d 秒之間" % [id, int(CutsceneActor.MAX_PHASE)])
	if absf(duck_offset_x) > MAX_OFFSET:
		problems.append("人物 %s 蹲下時讓開的距離不能超過 %d 像素" % [id, int(MAX_OFFSET)])
	if absf(offset_x) > MAX_OFFSET:
		problems.append("人物 %s 的站位微調不能超過半格（%d 像素），請改地圖上的格子" % [id, int(MAX_OFFSET)])
	var used: Array[StringName] = []
	for rest in hand_rests:
		if rest == null:
			problems.append("人物 %s 的手部清單有空項目" % id)
			continue
		problems.append_array(rest.validate(id))
		if used.has(rest.hand):
			problems.append("人物 %s 的 %s 手登記了兩次" % [id, rest.hand])
		used.append(rest.hand)
		if not bystander and not rest.follows_hand and hand_rests_flag == &"":   # 有旗標的拿到之後才不轉身
			problems.append("人物 %s 的手固定在 %s，但他會轉身面向玩家；要一起設定 bystander" % [id, rest.at])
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


## 依目前的旗標該用哪個外觀（has_flag 是旗標讀取函式，測試可替換）。
func current_rig(has_flag: Callable) -> String:
	if rig_before_flag != &"" and not rig_before.is_empty() and not bool(has_flag.call(rig_before_flag)):
		return rig_before
	return rig_id


## 依目前的旗標該用哪個姿勢（has_flag 是旗標讀取函式，測試可替換）。
func current_pose(has_flag: Callable) -> StringName:
	if pose_before_flag != &"" and pose_before != &"" and not bool(has_flag.call(pose_before_flag)):
		return pose_before
	return pose

