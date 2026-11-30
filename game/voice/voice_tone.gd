class_name VoiceTone
extends RefCounted
## 一句台詞的語氣（design/23-dialogue-voice/DESIGN.md §3）：情緒、強度、音量、速度、句型、註。
## 這組欄位同時是給配音員的標記與電子音／文字節奏的參數。正式的推定在 tools/story/vo_script.py
## （產生 data/voice/lines/<章>.json）；這裡的 infer 只在台詞不在清單裡（剛改字、還沒重產）時補位。

const EMOTIONS: PackedStringArray = ["neutral", "warm", "tease", "angry", "sad", "afraid", "surprised", "tense", "tired", "cold"]
const VOLUMES: PackedStringArray = ["whisper", "soft", "normal", "loud", "shout"]
const PACES: PackedStringArray = ["slow", "normal", "fast"]
const CONTOURS: PackedStringArray = ["statement", "question", "rhetorical", "exclaim", "trailing", "cut"]

## 情緒對聲音的影響：[音高偏移（半音）, 起伏倍率, 音量（dB）, 速度倍率, 隨機倍率]，強度 2 時的值。
const EMOTION_EFFECT := {
	"neutral": [0.0, 1.0, 0.0, 1.0, 1.0],
	"warm": [0.8, 1.15, 0.0, 1.0, 1.0],
	"tease": [1.0, 1.25, 0.5, 1.05, 1.1],
	"angry": [1.5, 1.3, 2.5, 1.12, 1.2],
	"sad": [-1.5, 0.6, -2.0, 0.85, 0.9],
	"afraid": [1.8, 0.9, -1.0, 1.15, 1.7],
	"surprised": [2.5, 1.4, 1.5, 1.05, 1.1],
	"tense": [1.0, 0.85, 0.5, 1.12, 1.2],
	"tired": [-1.2, 0.5, -1.5, 0.82, 0.8],
	"cold": [-0.8, 0.5, -0.5, 0.95, 0.6],
}
## 音量：[dB, 音高偏移, 文字速度倍率]。
const VOLUME_EFFECT := {
	"whisper": [-9.0, -1.0, 0.8], "soft": [-4.0, -0.5, 0.92], "normal": [0.0, 0.0, 1.0],
	"loud": [3.0, 1.0, 1.08], "shout": [6.0, 2.5, 1.2],
}
const PACE_EFFECT := {"slow": 0.75, "normal": 1.0, "fast": 1.35}

var emotion := "neutral"
var intensity := 2
var volume := "normal"
var pace := "normal"
var contour := "statement"
var note := ""


static func from_dict(data: Variant, where := "") -> VoiceTone:
	var t := VoiceTone.new()
	if not data is Dictionary:
		return t
	var errors := validate(data, where)
	for message in errors:
		push_error("[Voice] " + message)
	var d := data as Dictionary
	if EMOTIONS.has(str(d.get("emotion", ""))):
		t.emotion = str(d["emotion"])
	if d.get("intensity") is float or d.get("intensity") is int:
		t.intensity = clampi(int(d["intensity"]), 1, 3)
	if VOLUMES.has(str(d.get("volume", ""))):
		t.volume = str(d["volume"])
	if PACES.has(str(d.get("pace", ""))):
		t.pace = str(d["pace"])
	if CONTOURS.has(str(d.get("contour", ""))):
		t.contour = str(d["contour"])
	t.note = str(d.get("note", ""))
	return t


## 欄位值合法嗎；回傳錯誤訊息（空＝合法）。
static func validate(d: Dictionary, where := "") -> PackedStringArray:
	var errors := PackedStringArray()
	var checks := {"emotion": EMOTIONS, "volume": VOLUMES, "pace": PACES, "contour": CONTOURS}
	for key: Variant in d:
		var name := str(key)
		if checks.has(name):
			if not (checks[name] as PackedStringArray).has(str(d[key])):
				errors.append("%s 的語氣「%s」值「%s」不認得（可用：%s）" % [where, name, d[key], ", ".join(checks[name])])
		elif name == "intensity":
			if not (d[key] is float or d[key] is int) or int(d[key]) < 1 or int(d[key]) > 3:
				errors.append("%s 的語氣強度「%s」要是 1～3" % [where, d[key]])
		elif not name in ["note", "text", "source"]:
			errors.append("%s 的語氣有不認得的欄位「%s」" % [where, name])
	return errors


## 台詞不在清單裡時，從標點與過場的說話風格補一個推定值。
static func infer(text: String, style := "") -> VoiceTone:
	var t := VoiceTone.new()
	var tail := text.strip_edges()
	while not tail.is_empty() and "」』）)\"'".contains(tail[-1]):
		tail = tail.left(-1)
	if tail.ends_with("……") or tail.ends_with("...") or tail.ends_with("…"):
		t.contour = "trailing"
	elif tail.ends_with("——") or tail.ends_with("—"):
		t.contour = "cut"
	elif tail.ends_with("？") or tail.ends_with("?"):
		t.contour = "question"
	elif tail.ends_with("！") or tail.ends_with("!"):
		t.contour = "exclaim"
		t.volume = "loud"
	if style == "whisper":
		t.volume = "whisper"
	elif style == "shout":
		t.volume = "shout"
	return t


## 強度換成倍率（1 輕、2 中、3 強）。
func strength() -> float:
	return [0.5, 1.0, 1.5][clampi(intensity, 1, 3) - 1]


func effect(index: int) -> float:
	var e: Array = EMOTION_EFFECT.get(emotion, EMOTION_EFFECT["neutral"])
	var neutral: Array = EMOTION_EFFECT["neutral"]
	return lerpf(float(neutral[index]), float(e[index]), strength())


func pitch_offset() -> float:
	return effect(0) + float((VOLUME_EFFECT[volume] as Array)[1])


func range_scale() -> float:
	return maxf(0.2, effect(1))


func gain_db() -> float:
	return effect(2) + float((VOLUME_EFFECT[volume] as Array)[0])


## 文字與聲音的速度倍率（情緒、音量、速度合起來）。
func speed() -> float:
	return effect(3) * float((VOLUME_EFFECT[volume] as Array)[2]) * float(PACE_EFFECT[pace])


func jitter_scale() -> float:
	return effect(4)


func to_dict() -> Dictionary:
	return {"emotion": emotion, "intensity": intensity, "volume": volume, "pace": pace, "contour": contour, "note": note}
