class_name LineDelivery
extends RefCounted
## 一句話怎麼說（design/23-dialogue-voice/DESIGN.md §4.2）：每個字什麼時候出現、哪些字要響、每個音節的音高與音量。
## 開口時算一次（一次配置），之後文字與聲音都只讀這份表；兩者共用同一個時鐘，所以永遠同步。

## 每秒幾個字（一般速度、講者速度 1、語氣一般）：中文、日文、英文。英文字母數約是中文字數的 2.6 倍，三種語言整句的時間接近。
const CPS := {"zh": 24.0, "ja": 30.0, "en": 60.0}
## 各種地方的速度倍率與停頓倍率。
const KIND_SPEED := {&"dialogue": 1.0, &"radio": 1.15, &"bubble": 1.3, &"bark": 1.7}
const KIND_PAUSE := {&"dialogue": 1.0, &"radio": 1.0, &"bubble": 0.8, &"bark": 0.5}
## 設定的文字速度：慢、一般、快、立即。
const SETTING_SPEED: PackedFloat32Array = [0.7, 1.0, 1.6, 1.0]
const SPEED_INSTANT := 3
const SHORT_PAUSE := "，、；：,;:"
const LONG_PAUSE := "。！？!?"
const SHORT_PAUSE_TIME := 0.12
const LONG_PAUSE_TIME := 0.28
## 「…」每個 0.2 秒（「……」0.4 秒）；「—」每個 0.1 秒。
const ELLIPSIS_TIME := 0.2
const DASH_TIME := 0.1
const SENTENCE_END := "。！？!?…"
const SMALL_KANA := "ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮー"
const LATIN_VOWELS := "aeiouyAEIOUY"
## 不是字的那些位置在 pitch 表裡的值。
const SILENT := -1000.0

var text := ""
## 每個字開始出現的時間（秒）。
var times := PackedFloat32Array()
## 每個字的音節：要響的字是音高偏移（半音），不響的是 SILENT。
var pitch := PackedFloat32Array()
## 每個要響的字的音量（dB）與用哪一個音節。
var gain := PackedFloat32Array()
var variant := PackedInt32Array()
## 最後一個字開始出現的時間。
var duration := 0.0
## 每個音節之間至少隔多久（秒）：太密時跳過一些字，接近真人每秒 6～9 個音節。
var min_gap := 0.08


static func build(p_text: String, language: String, profile: VoiceProfile, tone: VoiceTone, kind: StringName, setting_speed := 1) -> LineDelivery:
	var d := LineDelivery.new()
	d.text = p_text
	var n := p_text.length()
	d.times.resize(n)
	d.pitch.resize(n)
	d.gain.resize(n)
	d.variant.resize(n)
	var rate := profile.rate if profile != null else 1.0
	var speed := float(CPS.get(language, CPS["zh"])) * rate * tone.speed() * float(KIND_SPEED.get(kind, 1.0)) \
			* SETTING_SPEED[clampi(setting_speed, 0, SETTING_SPEED.size() - 1)]
	var pause_scale := float(KIND_PAUSE.get(kind, 1.0)) / sqrt(maxf(0.3, tone.speed() * rate))
	var step := 1.0 / maxf(1.0, speed)
	var last_visible := n - 1
	while last_visible >= 0 and (SENTENCE_END + SHORT_PAUSE + "—」』）)\"' \n").contains(p_text[last_visible]):
		last_visible -= 1
	var t := 0.0
	for i in n:
		var c := p_text[i]
		d.times[i] = t
		d.pitch[i] = SILENT
		if c == "\n":
			continue
		t += step * (0.5 if _is_punct(c) else 1.0)
		# 句末（最後一個字之後）的標點不停：下一句什麼時候開始由外面決定。
		if i < last_visible:
			t += _pause_after(p_text, i) * pause_scale
	d.duration = d.times[n - 1] if n > 0 else 0.0
	if profile != null:
		d._plan_voice(language, profile, tone)
		d.min_gap = maxf(profile.syllable * 0.78, 0.06) / maxf(0.6, tone.speed())
	return d


static func _is_punct(c: String) -> bool:
	return (SHORT_PAUSE + LONG_PAUSE + "…—「」『』（）()\"'.- ").contains(c)


static func _pause_after(s: String, i: int) -> float:
	var c := s[i]
	if c == "…":
		return ELLIPSIS_TIME
	if c == "—":
		return DASH_TIME
	if SHORT_PAUSE.contains(c):
		# 英文的「,」後面要接空白才算停頓（數字裡的「1,000」不停）。
		return SHORT_PAUSE_TIME if c.unicode_at(0) > 127 or (i + 1 < s.length() and s[i + 1] == " ") else 0.0
	if LONG_PAUSE.contains(c):
		return LONG_PAUSE_TIME
	if c == "." and i + 1 < s.length() and s[i + 1] == " ":
		return LONG_PAUSE_TIME
	return 0.0


## 這個位置的字要不要響：中日韓的字與假名一字一音（小假名、長音不響），英文在每個母音群的開頭響，數字一個一音。
static func is_syllable(s: String, i: int) -> bool:
	var code := s.unicode_at(i)
	if (code >= 0x3400 and code <= 0x9FFF) or (code >= 0xF900 and code <= 0xFAFF) or code >= 0x20000 or (code >= 0xAC00 and code <= 0xD7AF):
		return true
	if code >= 0x3040 and code <= 0x30FF:
		return not SMALL_KANA.contains(s[i])
	if code >= 0x30 and code <= 0x39:
		return true
	if LATIN_VOWELS.contains(s[i]):
		return i == 0 or not LATIN_VOWELS.contains(s[i - 1])
	return false


func _plan_voice(language: String, profile: VoiceProfile, tone: VoiceTone) -> void:
	var range_eff := profile.range_st * tone.range_scale()
	var jitter := profile.jitter * tone.jitter_scale()
	var seed := VoiceProfile.hash_of(text)
	var n := text.length()
	var start := 0
	while start < n:
		# 一個句子：到句末標點（含）為止。
		var end := start
		while end < n and not SENTENCE_END.contains(text[end]):
			end += 1
		while end < n and (SENTENCE_END + "」』）)\"'").contains(text[end]):
			end += 1
		var syllables: Array[int] = []
		for i in range(start, end):
			if is_syllable(text, i):
				syllables.append(i)
		var last_sentence := end >= n or text.substr(end).strip_edges().is_empty()
		var shape := tone.contour if last_sentence else _sentence_shape(text.substr(start, end - start))
		_plan_sentence(syllables, shape, range_eff, jitter, seed, profile, tone)
		start = maxi(end, start + 1)


static func _sentence_shape(sentence: String) -> String:
	var tail := sentence.strip_edges()
	if tail.ends_with("？") or tail.ends_with("?"):
		return "question"
	if tail.ends_with("！") or tail.ends_with("!"):
		return "exclaim"
	return "statement"


func _plan_sentence(syllables: Array[int], shape: String, range_eff: float, jitter: float, seed: int, profile: VoiceProfile, tone: VoiceTone) -> void:
	var count := syllables.size()
	var base_gain := profile.volume_db + tone.gain_db()
	var offset := tone.pitch_offset() + (1.0 if shape == "exclaim" else 0.0)
	for k in count:
		var i := syllables[k]
		var pos := float(k) / float(maxi(1, count - 1))
		# 自然的下傾：句首高、往後慢慢落。
		var st := range_eff * (0.3 - 0.55 * pos) + offset
		var g := base_gain
		if k == 0:
			st += range_eff * 0.2
			g += 1.5 + (2.0 if shape == "exclaim" else 0.0)
		var from_end := count - 1 - k
		match shape:
			"question":
				if from_end == 1:
					st += 2.0
				elif from_end == 0:
					st += 4.0
			"rhetorical":
				if from_end == 0:
					st -= 1.0
			"trailing":
				if from_end <= 1:
					st -= 1.5
					g -= 3.0
			"statement", "exclaim":
				if from_end == 0:
					match profile.ending:
						"rise": st += 1.5
						"fall": st -= range_eff * 0.35
		var h := VoiceProfile.hash_of(str(seed + i))
		st += (float(h % 2001) / 1000.0 - 1.0) * jitter
		pitch[i] = st
		gain[i] = g
		variant[i] = VoiceProfile.hash_of(text[i] + (text[i - 1] if i > 0 and text.unicode_at(i) < 128 else "")) % VoiceSynth.VARIANTS


## 換成真人語音的長度：整句的出現時間拉到音檔長度的 85%，各字的相對節奏不變。
func fit_to(audio_seconds: float) -> void:
	if duration <= 0.0 or audio_seconds <= 0.0:
		return
	var factor := audio_seconds * 0.85 / duration
	for i in times.size():
		times[i] *= factor
	duration *= factor
