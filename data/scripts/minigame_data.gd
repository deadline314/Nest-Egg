class_name MinigameData
extends Resource
## 穿插在章節裡的小遊戲（NE-562，設計見 design/24-minigames/DESIGN.md）：地圖上一個東西按互動鍵開始，
## 世界停住、玩完回到原地。寫在關卡圖例裡（MinigameStation 生成）；新增一關只寫一份資料。
## game 決定玩法（MinigameStation.SCREENS 登記的畫面），rounds 是每一回合的資料，內容由那種玩法自己檢查（validate_round）。
## 玩完才寫結果（每一種玩法自己決定寫哪些旗標）；中途離開什麼都不寫，可以重來。

@export var id: StringName = &""
## 玩法：appraisal（鑑定）……見 MinigameStation.SCREENS。
@export var game: StringName = &""
@export var title := ""
@export var localized_titles: Dictionary[String, String] = {}
## 走近時的世界提示，例如「{interact} 顧櫃台」。
@export var prompt := ""
@export var localized_prompts: Dictionary[String, String] = {}
## 每一回合的資料。文字欄位可以是字串或 {"zh": …, "ja": …, "en": …}。
@export var rounds: Array[Dictionary] = []
## 這個旗標成立才出現；空白代表一開始就在。
@export var requires_flag: StringName = &""
## 這個旗標成立就收起來（例如那個早上已經過去）；空白代表不收。
@export var unless_flag: StringName = &""
## 第一次打開前播的劇情（例如老 K 交代規矩）；播過就不再播。空白代表直接打開。
@export var intro_scene: StringName = &""
## 玩完後依序試播的劇情；每一段自己的條件（讀結果旗標）決定播不播。
@export var after_scenes: Array[StringName] = []
## 玩完一次後還能不能再玩。
@export var replayable := false
## 觸發點的外觀（擺在地上的東西）；空的就只有提示，搭在旁邊既有的擺設上。
@export var mount: PropData
## 互動範圍（像素，以觸發點底邊中點為準）與提示的高度。
@export var reach := Vector2(28.0, 48.0)
@export var prompt_height := 44.0


func title_for(language: String) -> String:
	return StoryLocale.optional_text(localized_titles, language, title)


func prompt_for(language: String) -> String:
	return StoryLocale.optional_text(localized_prompts, language, prompt)


## 玩過的旗標（存在劇情旗標裡，換區域、死亡、讀檔都記得）。
func done_flag() -> StringName:
	return StringName("minigame_%s_done" % id)


## 回合資料裡的文字：字串原樣回傳；{"zh": …, "ja": …, "en": …} 依語言取，缺的退回中文。
static func text(value: Variant, language: String) -> String:
	if value is Dictionary:
		var table := value as Dictionary
		var source := str(table.get("zh", ""))
		var translated := str(table.get(language, ""))
		return translated if not translated.strip_edges().is_empty() else source
	return str(value) if value != null else ""


## 資料檢查的小工具：文字欄位（字串或三語字典，中文不能空、日英要有）。where 是「第 N 回合的哪一欄」。
static func check_text(value: Variant, where: String, problems: PackedStringArray) -> void:
	if value is Dictionary:
		for language in ["zh", "ja", "en"]:
			if str((value as Dictionary).get(language, "")).strip_edges().is_empty():
				problems.append("%s 缺少 %s" % [where, language])
	else:
		problems.append("%s 要寫成中日英三語（{\"zh\", \"ja\", \"en\"}）" % where)


## 資料不合理的地方（每一項都指出是哪一份小遊戲、哪一欄或第幾回合）；空的代表可以玩。
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var name := String(id) if id != &"" else "(沒有 id)"
	if id == &"":
		problems.append("小遊戲缺少 id")
	if not MinigameStation.SCREENS.has(game):
		problems.append("小遊戲 %s 的玩法 %s 沒有登記（可用：%s）" % [name, game, ", ".join(MinigameStation.SCREENS.keys())])
	for scene in [intro_scene] + Array(after_scenes):
		if scene != &"" and not Story.has_scene(scene):
			problems.append("小遊戲 %s 指到不存在的劇情場景 %s" % [name, scene])
	for field: Array in [[title, localized_titles, "標題"], [prompt, localized_prompts, "互動提示"]]:
		if str(field[0]).strip_edges().is_empty():
			problems.append("小遊戲 %s 缺少%s" % [name, field[2]])
			continue
		for language in ["ja", "en"]:
			if str((field[1] as Dictionary).get(language, "")).strip_edges().is_empty():
				problems.append("小遊戲 %s 的%s缺少 %s 譯文" % [name, field[2], language])
	if rounds.is_empty():
		problems.append("小遊戲 %s 沒有任何回合" % name)
	var screen: Script = MinigameStation.SCREENS.get(game)
	if screen != null:
		for i in rounds.size():
			for problem: String in screen.call(&"validate_round", rounds[i]):
				problems.append("小遊戲 %s 第 %d 回合：%s" % [name, i + 1, problem])
	return problems
