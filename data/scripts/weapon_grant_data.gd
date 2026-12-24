class_name WeaponGrantData
extends Resource
## 章節武器取得（NE-433）：地圖上一個字元放一處（字元表見 design/22-living-scenes/MAP_GLYPHS.md），
## 在那裡擺一個架子（mount），槍放在架上、旁邊一盞小燈，走近按互動鍵拿起（WeaponGrantStation）。
## 劇情旗標成立前架上沒有槍；拿起後切換過去，並且寫進檢查點的裝備，死亡重來、換區域、讀檔都還在。
## 新增一章的槍只要新增一份資料、在地圖放字元，不改程式。

@export var id: StringName = &""
@export var weapon: WeaponData
## 這個劇情旗標成立後才出現（空白＝一開始就在）。旗標要有人寫（劇情場景或機關），連續性檢查會核對。
@export var requires_flag: StringName = &""
## 第一次拿到這把槍時的一句引導；可用 {動作} 佔位符顯示玩家目前的按鍵。空白＝不提示。
## 暫定字：文字由故事線寫定（2026-11-30 起玩家看得到的文字歸故事線）。
@export var hint: String = ""
@export var localized_hints: Dictionary[String, String] = {}
## 拿起時播的地圖場景（一兩句凜的氣泡，只播一次）；空白或劇本裡沒有這個場景就不播。
@export var pickup_scene: StringName = &""
## 互動提示；空白時用「{interact} 拿起<武器簡稱>」。暫定字，文字由故事線寫定。
@export var prompt: String = ""
@export var localized_prompts: Dictionary[String, String] = {}

@export_group("Display")
## 槍放在哪個擺設上（場景道具資料，例如槍架或置物架）；空白時只放槍與燈。
@export var mount: PropData
## 槍放在離地多高（像素，槍的中心）。
@export var rest_height: float = 24.0
## 槍的中心離架子中線往右幾像素、槍身轉幾度（順時針為正）：對準架子圖上的掛勾或層板（BG-88）。
@export var rest_x: float = 0.0
@export_range(-90.0, 90.0, 0.5) var rest_angle: float = 0.0
## 照在槍上的小燈（貼著槍、範圍小）：遊戲倍率下看得出是一把槍，不過曝。
@export var light_color: Color = Color(1.0, 0.86, 0.62)
@export var light_radius: float = 36.0
@export var light_energy: float = 1.1


const DEFAULT_PROMPT := {"zh": "{interact} 拿起%s", "ja": "{interact} %sを取る", "en": "{interact} Pick up the %s"}


func hint_for(language: String) -> String:
	return StoryLocale.optional_text(localized_hints, language, hint)


func prompt_for(language: String) -> String:
	if not prompt.is_empty():
		return StoryLocale.optional_text(localized_prompts, language, prompt)
	var name := weapon.short_name_for(language) if weapon != null else ""
	return DEFAULT_PROMPT.get(language, DEFAULT_PROMPT[StoryLocale.SOURCE_LANGUAGE]) % name


## 資料問題的清單（空＝沒問題）；每一項都指出是哪一筆資料。
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var where := resource_path if not resource_path.is_empty() else String(id)
	if id == &"":
		problems.append("%s：沒有 id" % where)
	if weapon == null:
		problems.append("%s：沒有指定武器" % where)
	elif weapon.resource_path.is_empty():
		problems.append("%s：武器不是存檔的資源，讀檔時找不回來" % where)
	if not is_finite(rest_height) or rest_height < 0.0:
		problems.append("%s：rest_height 要是不小於 0 的數字" % where)
	if not is_finite(rest_x) or not is_finite(rest_angle):
		problems.append("%s：rest_x、rest_angle 要是數字" % where)
	return problems
