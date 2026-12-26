class_name PortalData
extends Resource
## 出入口：把一個區域（關卡）連到另一個區域。在關卡 legend 把字元對應到它，就會在地圖上放一扇門。
## 只放資料就能新增連接：目標區域與目標出入口用路徑和 id 指定，不需要改程式。
## 目標區域留空時是擺設或播放現地回放；兩種都不參與地圖路由。

const DEFAULT_LOCKED_TEXT := "這扇門打不開。"
const DEFAULT_PROMPTS := {"zh": "{interact} 進入", "en": "{interact} Enter", "ja": "{interact} 入る"}
const DEFAULT_LOCKS := {"zh": DEFAULT_LOCKED_TEXT, "en": "This door won't open.", "ja": "この扉は開かない。"}

enum Mode {
	## 走近按互動鍵才進入（室內的門、梯子）。
	INTERACT,
	## 走進去就切換（地圖邊緣的出口）。
	WALK,
}

## 在同一個區域內唯一；其他區域用 target_portal 指向它。
@export var id: StringName = &""
## 目標區域的 LevelData（.tres 路徑）；空白＝鎖死的門。
@export_file("*.tres") var target_level: String = ""
## 目標區域裡的出入口 id；玩家會出現在那個出入口。空白時出現在目標區域的起點 P。
@export var target_portal: StringName = &""
## A local presentation. It never declares a destination or a map edge.
@export_file("*.tscn") var local_replay: String = ""
@export var mode: Mode = Mode.INTERACT
## 互動提示（可用 {interact} 佔位符）；空白時用預設。一句話講重點，例如「{interact} 回家」。
@export var prompt: String = ""
@export var localized_prompts: Dictionary[String, String] = {}
## 明確指定穿過本門後必然播放的目標區域intro；僅預告，不改通行／觸發語義。
@export var cinematic_preview_scene: StringName = &""
## 需要的旗標（GameState.set_flag）；空白＝一直可以通行。
@export var requires_flag: StringName = &""
## 第一次走這扇門時，推開門先播的一段（播完才換區）；看過就不再播。
@export var farewell_scene: StringName = &""
## 旗標成立以前這個出入口不存在：沒有提示、不能互動、地圖不標（NE-572：登記過的電話亭才有的線路）。
@export var hidden_until_open := false
## 這個機關頻道開著時門是鎖上的（頭目戰關門，NE-560）；空白＝不受影響。
@export var shut_channel: StringName = &""
## 鎖住（缺旗標、沒有目標或被 shut_channel 關上）時顯示的提示。
@export var locked_text: String = DEFAULT_LOCKED_TEXT
@export var localized_locked_text: Dictionary[String, String] = {}
## 外觀：門的寬高（像素）與發光顏色的種類（door：暖色門框；ladder：梯子；road：街口，沒有門框；hidden：什麼都不畫，互動範圍落在擺設本身的門上，例如屋頂的樓梯間）。
@export var width: int = 24
@export var height: int = 44
@export_enum("door", "ladder", "road", "hidden") var style: String = "door"
## 這一扇門的外觀（data/environment/door_looks.json 的 looks id）；空白＝依區域（DoorLooks.for_area）。
## 寫錯的 id 會記錄位置並退回區域的外觀（NE-462：帳房的家屬出口是過場舞台上那扇加鍊子的鐵柵門）。
@export var look: StringName = &""
## 同一扇門後來通往別的地方（NE-570：第六章起，街道與後巷的當舖門通往夜裡的當舖）：later_flag 成立後整扇門改用 later 的內容
## （目的地、鎖與提示），later 的 id 要和這一扇相同，自己不能再有 later。門在進區時就選定，所以 later_flag 要在別的區域寫入。
@export var later_flag: StringName = &""
@export var later: PortalData


## 依旗標決定現在是哪一份內容。flags 是本輪旗標（GameState.world_flags）。
func current(flags: Dictionary = GameState.world_flags) -> PortalData:
	var key := String(later_flag)
	return later if later != null and flags.get(key, GameState.flag_defaults.get(key, false)) else self


## 這扇門一輪裡可能的每一份內容，給檢查用：每個目的地都要存在、走得回來。
func versions() -> Array[PortalData]:
	var result: Array[PortalData] = [self]
	if later != null:
		result.append(later)
	return result


func is_locked_door() -> bool:
	return target_level.is_empty()


## Both the map and the live portal ask the same condition. Story values can be scalar.
func can_travel(flag_value: Variant) -> bool:
	return not is_locked_door() and (requires_flag == &"" or (true if flag_value else false))


func can_replay_locally(flag: bool) -> bool:
	return not local_replay.is_empty() and mode == Mode.INTERACT and target_level.is_empty() and target_portal == &"" \
			and cinematic_preview_scene == &"" and (requires_flag == &"" or flag)


func default_prompt(language := StoryLocale.SOURCE_LANGUAGE) -> String:
	var source: String = DEFAULT_PROMPTS.get(language, DEFAULT_PROMPTS[StoryLocale.SOURCE_LANGUAGE]) if prompt.is_empty() else prompt
	return StoryLocale.optional_text(localized_prompts, language, source)


func locked_text_for(language: String) -> String:
	var source: String = DEFAULT_LOCKS.get(language, DEFAULT_LOCKED_TEXT) if locked_text == DEFAULT_LOCKED_TEXT else locked_text
	return StoryLocale.optional_text(localized_locked_text, language, source)


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("出入口缺少 id")
	if not local_replay.is_empty():
		if mode != Mode.INTERACT or not target_level.is_empty() or target_portal != &"" or cinematic_preview_scene != &"":
			problems.append("出入口 %s 的現地回放不能同時切區、預告過場或自動觸發" % id)
		if not ResourceLoader.exists(local_replay, "PackedScene"):
			problems.append("出入口 %s 的現地回放不存在：%s" % [id, local_replay])
	elif target_level.is_empty():
		if locked_text.is_empty():
			problems.append("出入口 %s 沒有目標區域，也沒有鎖住的提示文字" % id)
	elif not ResourceLoader.exists(target_level):
		problems.append("出入口 %s 的目標區域不存在：%s" % [id, target_level])
	if (later == null) != (later_flag == &""):
		problems.append("出入口 %s 的 later 與 later_flag 要一起寫" % id)
	elif later != null:
		if later.id != id or later.later != null:
			problems.append("出入口 %s 的 later 要用同一個 id，而且不能再換一次" % id)
		else:
			problems.append_array(later.validate())
	if width < 8 or height < 8:
		problems.append("出入口 %s 的尺寸太小（%dx%d）" % [id, width, height])
	return problems
