class_name CutsceneFoley
extends RefCounted
## 過場演員的小動作聲（BG-133）：拿起、放下道具依物品的材質配一聲，坐下、蹲下、躺下與起身配一聲衣物摩擦。
## 資料：data/audio/cutscene_foley.json（道具 id 或名稱片段 → 種類 → 聲音與音量）。不在表上的道具不發聲，新道具不用改程式。

const PATH := "res://data/audio/cutscene_foley.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		reload_data()
	return _data


static func reload_data() -> void:
	var root := AudioData.read_root(PATH, "CutsceneFoley", PackedStringArray(["kinds", "props", "body"]))
	_data = root if not root.is_empty() else {"kinds": {}, "keywords": [], "props": {}, "body": {}}


## 道具的種類（空字串＝不發聲）。
static func kind_for(prop_id: String) -> String:
	var d := data()
	var props: Dictionary = d.get("props", {})
	var kind := str(props.get(prop_id, ""))
	if kind.is_empty():
		kind = AudioData.keyword_kind(prop_id, d.get("keywords", []))
	return kind if (d.get("kinds", {}) as Dictionary).has(kind) else ""


## 拿起或放下 prop_id 時播一聲；表上沒有的道具不播。回傳播了哪個聲音（測試用）。
static func play_prop(prop_id: String) -> StringName:
	var kind := kind_for(prop_id)
	if kind.is_empty():
		return &""
	return _play(data()["kinds"][kind])


## 姿勢從站著變成貼近地面（坐、跪、蹲、躺），或反過來時播一聲衣物摩擦。
static func play_pose(from: StringName, to: StringName) -> StringName:
	var body: Dictionary = data().get("body", {})
	var low: Array = body.get("low_poses", [])
	if low.has(String(from)) == low.has(String(to)):
		return &""
	return _play(body)


static func _play(entry: Dictionary) -> StringName:
	var sound := StringName(str(entry.get("sound", "")))
	Sfx.play(sound, float(entry.get("volume_db", -10.0)), 0.08)
	return sound


## 資料檢查：每一種的聲音都在音效庫裡，關鍵字與指定都指到存在的種類。
static func validate(has_sound: Callable) -> PackedStringArray:
	var errors := PackedStringArray()
	var d := data()
	var kinds: Dictionary = d.get("kinds", {})
	for entry: Variant in kinds.values() + [d.get("body", {})]:
		if typeof(entry) != TYPE_DICTIONARY or not has_sound.call(StringName(str((entry as Dictionary).get("sound", "")))):
			errors.append("%s 的 %s 的聲音不在音效庫裡" % [PATH, entry])
	for pair: Variant in d.get("keywords", []):
		if typeof(pair) != TYPE_ARRAY or pair.size() != 2 or not kinds.has(str(pair[1])):
			errors.append("%s 的關鍵字 %s 沒有對到存在的種類" % [PATH, pair])
	for key: String in (d.get("props", {}) as Dictionary).keys():
		var kind := str(d["props"][key])
		if kind != "none" and not kinds.has(kind):
			errors.append("%s 的道具「%s」對到不存在的種類「%s」" % [PATH, key, kind])
	return errors
