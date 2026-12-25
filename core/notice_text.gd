class_name NoticeText
extends RefCounted
## 遊戲跳出來的通用短句（NE-684）：撿到東西、信用點增減、頭目警告、存檔狀況、換彈提示。繁中、日文、英文放在一起，
## 發通知的地方只寫是哪一句。只屬於一個機關或角色的句子留在它自己的資料裡。

const COPY: Dictionary[StringName, Array] = {
	&"reload": ["換彈", "リロード", "Reload"],
	&"blocked": ["擋", "防", "Block"],
	&"clock": ["%d 點 %d 分", "%d時%d分", "%d:%02d"],
	&"got": ["取得 %s", "%sを手に入れた", "Picked up %s"],
	&"got_recording": ["取得錄音：%s（本章 %d／%d）", "録音を手に入れた：%s（この章 %d/%d）", "Picked up a recording: %s (%d/%d in this chapter)"],
	&"got_document": ["取得文件：%s（本章 %d／%d）", "文書を手に入れた：%s（この章 %d/%d）", "Picked up a document: %s (%d/%d in this chapter)"],
	&"credits_up": ["信用點 +%d", "クレジット +%d", "Credits +%d"],
	&"credits_down": ["信用點 -%d", "クレジット -%d", "Credits -%d"],
	&"boss": ["警告：偵測到大型目標", "警告：大型の標的を検知", "Warning: large target detected"],
	&"run_not_saved": ["新遊戲還沒存到，原本的存檔還在。", "新しいゲームはまだ保存できていませんが、元のセーブは残っています。",
			"The new game hasn't saved yet, but your old save is still there."],
	&"not_built": ["這條路通往%s，目前還沒做到。", "この道は%sへ続きますが、まだ作られていません。", "This leads to %s, which isn't in the game yet."],
	&"item_back": ["已依故事進度補回「%s」。", "進行に合わせて「%s」が戻りました。", "%s is back in your bag."],
	&"area_gone_checkpoint": ["存檔所在區域已不存在，改從復原點繼續。", "セーブしたエリアがなくなったため、チェックポイントから続けます。",
			"The area you saved in is gone. You're continuing from your checkpoint."],
	&"area_gone_start": ["存檔所在區域已不存在，改從本版本起點繼續。", "セーブしたエリアがなくなったため、このバージョンの最初から続けます。",
			"The area you saved in is gone. You're continuing from the start of this version."],
	&"map_changed": ["地圖更新了，從這一區的入口繼續，東西都還在。", "マップが更新されたので、このエリアの入口から続けます。持ち物はそのままです。",
			"The map has changed, so you're starting from this area's entrance. You still have everything."],
}
## 通知分類看的字（見 Hud）：任何一種語言的「取得」與「警告」都認得。「取得」要在句首，「已取得的東西還在」不算撿到。
const ITEM_STARTS: PackedStringArray = ["取得", "撿到", "Picked up"]
const ITEM_WORDS: PackedStringArray = ["手に入れた", "＋"]
const WARNING_WORDS: PackedStringArray = ["警告", "危險", "危険", "失敗", "Warning"]


static func of(key: StringName) -> String:
	if not COPY.has(key):
		push_error("[NoticeText] 沒有「%s」這一句" % key)
		return ""
	var row: Array = COPY[key]
	return row[maxi(0, ["zh", "ja", "en"].find(Story.language))]


## 「信用點 +30」這種撿到錢的句子。
static func is_credits_up(text: String) -> bool:
	return text.contains(of(&"credits_up").trim_suffix("%d"))


static func is_item(text: String) -> bool:
	if is_credits_up(text):
		return true
	for word in ITEM_STARTS:
		if text.begins_with(word):
			return true
	return _has_any(text, ITEM_WORDS)


static func is_warning(text: String) -> bool:
	return _has_any(text, WARNING_WORDS)


static func _has_any(text: String, words: PackedStringArray) -> bool:
	for word in words:
		if text.contains(word):
			return true
	return false
