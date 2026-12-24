class_name MeleeHitSounds
extends RefCounted
## 近戰命中聲的輕重（BG-112）：依招式資料的 feedback.reaction（light／heavy）選音量、音高與額外的重量層。
## 資料：data/audio/melee_hits.json。沒標 reaction 用 default；不認得的 reaction 記錄一次警告（指出招式與值）並用 default。

const PATH := "res://data/audio/melee_hits.json"

static var _data: Dictionary = {}
static var _loaded := false
static var _reported: Dictionary = {}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var json: JSON = load(PATH) as JSON if ResourceLoader.exists(PATH) else null
	if json == null or typeof(json.data) != TYPE_DICTIONARY or typeof((json.data as Dictionary).get("reactions")) != TYPE_DICTIONARY:
		push_warning("[MeleeHitSounds] 讀不了 %s（需要 reactions 字典），近戰命中聲照舊不分輕重" % PATH)
		_data = {}
		return
	_data = json.data


static func reload() -> void:
	_loaded = false
	_ensure_loaded()


## 招式的輕重設定：{volume_db, pitch, weight, low_layer, music_db, music_time}。label 只用在警告訊息（指出是哪一招）。
static func for_reaction(reaction: String, label := "") -> Dictionary:
	_ensure_loaded()
	var reactions: Dictionary = _data.get("reactions", {})
	var fallback := str(_data.get("default", "light"))
	var key := reaction if not reaction.is_empty() else fallback
	if not reactions.has(key):
		if not reaction.is_empty() and not _reported.has(key):
			_reported[key] = true
			push_warning("[MeleeHitSounds] %s 沒有 reaction「%s」（%s），改用「%s」" % [PATH, key, label, fallback])
		key = fallback
	var entry: Dictionary = reactions.get(key, {})
	return {"volume_db": float(entry.get("volume_db", -3.0)), "pitch": float(entry.get("pitch", 1.0)), "weight": StringName(str(entry.get("weight", ""))),
			"low_layer": bool(entry.get("low_layer", true)), "music_db": float(entry.get("music_db", 0.0)), "music_time": float(entry.get("music_time", 0.0))}


## 播一招的命中聲：招式自己的各層（MeleeMove.hit_layers，低頻層在前）照輕重的音量與音高，重招再疊重量層；同時讓音樂讓開一點。
## position 是打到的點（決定殘響與距離衰減）。
static func play(def: Dictionary, layers: Array[StringName], position: Vector2) -> void:
	var feedback: Variant = def.get("feedback")
	var reaction := str((feedback as Dictionary).get("reaction", "")) if feedback is Dictionary else ""
	var chosen := for_reaction(reaction, str(def.get("id", "")))
	var place := HitSpace.at(position)
	for layer in (layers if chosen["low_layer"] else layers.slice(-1)):
		Sfx.play_named(layer, chosen["volume_db"], chosen["pitch"], place)
	if chosen["weight"] != &"":
		Sfx.play_named(chosen["weight"], chosen["volume_db"], 1.0, place)
	if chosen["music_db"] < 0.0:
		Music.duck(chosen["music_db"], chosen["music_time"])


## 資料檢查：回傳錯誤訊息清單（空 = 沒問題）。
static func validate() -> PackedStringArray:
	_ensure_loaded()
	var errors := PackedStringArray()
	var reactions: Variant = _data.get("reactions")
	if typeof(reactions) != TYPE_DICTIONARY:
		return PackedStringArray(["%s 缺少 reactions" % PATH])
	if not (reactions as Dictionary).has(str(_data.get("default", "light"))):
		errors.append("%s 的 default「%s」不在 reactions 裡" % [PATH, _data.get("default", "light")])
	for key: String in (reactions as Dictionary).keys():
		var entry: Variant = reactions[key]
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append("%s 的 reaction「%s」不是字典" % [PATH, key])
			continue
		if float((entry as Dictionary).get("pitch", 1.0)) <= 0.0:
			errors.append("%s 的 reaction「%s」的 pitch 要大於 0" % [PATH, key])
		if float((entry as Dictionary).get("music_db", 0.0)) > 0.0:
			errors.append("%s 的 reaction「%s」的 music_db 是讓開的量，不能是正的" % [PATH, key])
		var weight := StringName(str((entry as Dictionary).get("weight", "")))
		if weight != &"" and not Sfx.has_named(weight):
			errors.append("%s 的 reaction「%s」的 weight「%s」不是音效或聲音事件" % [PATH, key, weight])
	return errors
