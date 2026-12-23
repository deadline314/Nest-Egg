class_name TextTraffic
extends RefCounted
## 文字的交通管制（NE-491、NE-591）：同一時間最多一則對話加一則提示，而且重要的先出。
## 每一種文字屬於一個種類；種類的先後（order）與哪些可以和對話並存（beside）寫在 data/ui/hud_rules.json 的 text_priority。
## 想出現的來源每一格提出一次要求；有更重要、又不能並存的文字在場時就先不出（還沒出的延後，已經出來的淡掉）。
## 就算兩兩都能並存，畫面上也最多兩種：公告加按鍵提示時又有人講話，按鍵提示先等。
## 同一種類先來的先出，不會兩邊搶著閃動。位置不重疊由 PromptLayout 負責。

## NONE 是讀數（例如倒數），不排隊；其餘的名稱對應資料檔裡的種類（NAMES）。
enum Voice { NONE = 0, BOARD = 1, AMBIENT = 2, ADDRESSED = 3, ANNOUNCE = 4, KEY_MOVE = 5, INTERACTION = 6, CHALLENGE = 7, OBJECT_HINT = 8 }
const NAMES := {
	Voice.ADDRESSED: "speech", Voice.KEY_MOVE: "key_move", Voice.ANNOUNCE: "notice", Voice.INTERACTION: "interaction",
	Voice.CHALLENGE: "challenge", Voice.AMBIENT: "ambient", Voice.OBJECT_HINT: "object_hint", Voice.BOARD: "board",
}
## 跟著物件的提示：同種類之間由 PromptLayout 的名額決定誰展開，這裡不排先後，也不算「有人在講話」。
const PROMPTS: Array[int] = [Voice.KEY_MOVE, Voice.INTERACTION, Voice.OBJECT_HINT]
## 一個來源連續幾格沒有提出要求就視為不要了（容許一格的處理順序差）。
const STALE_FRAMES := 2

## 來源的 instance id -> [種類, 最後一次要求的影格, 第一次要求的影格]
static var _claims: Dictionary[int, PackedInt64Array] = {}


## 這一格想出現；回傳現在可不可以。每一格想出現就要呼叫一次。
static func claim(owner: Object, voice: int) -> bool:
	if owner == null or voice <= Voice.NONE:
		return true
	var id := owner.get_instance_id()
	var frame := Engine.get_process_frames()
	var since := _claims[id][2] if _claims.has(id) and _claims[id][0] == voice else frame
	_claims[id] = PackedInt64Array([voice, frame, since])
	# 通訊不在這裡排隊，但它就是有人在講話。
	var beside := Voice.NONE as int
	if voice != Voice.ADDRESSED and DialogueLayer.radio_visible():
		if not _together(Voice.ADDRESSED, voice):
			return false
		beside = Voice.ADDRESSED
	_drop_stale()
	for other: int in _claims:
		if other == id or not _ahead(other, id):
			continue
		var kind := int(_claims[other][0])
		if not _together(kind, voice) or (beside != Voice.NONE and beside != kind):
			return false
		beside = kind
	return true


## 不出現了（離開範圍、講完、節點離開場景樹）。
static func release(owner: Object) -> void:
	if owner != null:
		_claims.erase(owner.get_instance_id())


## 目前在講話的來源（instance id；跟著物件的提示不算講話）；沒有人要講時是 0。
static func speaker() -> int:
	_drop_stale()
	var best := 0
	for id: int in _claims:
		if not PROMPTS.has(_claims[id][0]) and (best == 0 or _ahead(id, best)):
			best = id
	return best


## 這一種能不能和對話同時在畫面上。
static func beside_speech(voice: int) -> bool:
	return voice == Voice.NONE or _together(Voice.ADDRESSED, voice)


## 測試用：清掉所有要求。
static func reset() -> void:
	_claims.clear()


static func _drop_stale() -> void:
	var frame := Engine.get_process_frames()
	for id: int in _claims.keys():
		if frame - _claims[id][1] > STALE_FRAMES or not is_instance_id_valid(id):
			_claims.erase(id)


## first 是不是排在 second 前面：先比種類，再比誰先來。
static func _ahead(first: int, second: int) -> bool:
	var a := _claims[first]
	var b := _claims[second]
	if a[0] == b[0]:
		return not PROMPTS.has(int(a[0])) and (a[2] < b[2] or (a[2] == b[2] and first < second))
	return HudRules.text_rank(NAMES[int(a[0])]) < HudRules.text_rank(NAMES[int(b[0])])


static func _together(first: int, second: int) -> bool:
	return HudRules.text_beside(NAMES[first], NAMES[second])
