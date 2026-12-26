class_name LineSpeech
extends Node
## 一個「正在說話的人」（design/23-dialogue-voice/DESIGN.md §2.4、§4.2）：對話框、通訊框、過場對話框各一個，氣泡每個同時在講的人一個。
## 擁有一份 LineDelivery（文字與聲音共用的時鐘）與自己的幾個播放器；兩個人同時說話不互相蓋掉。
## 用法：begin() 開口、每格 tick(delta)（文字的出現也讀 clock）、finish() 讓整句立刻出現並停聲、stop() 收掉。
## 呼叫端某一格沒有 tick（暫停、被蓋住），聲音就停在那裡；再 tick 時接著說。

const BUS := &"Voice"
const RADIO_BUS := &"VoiceRadio"
const PLAYERS := 3
## 停聲的淡出（秒），不爆音。
const STOP_FADE := 0.03
## 字淡入的時間（秒）：文字元件用它算每個字的透明度。
const FADE_TIME := 0.14
const HISS_DB := -34.0
const MOUTH_BEAT := 0.11
const MOUTH_SHAPES: PackedFloat32Array = [0.9, 0.35, 0.7, 0.15, 1.0, 0.5, 0.25]

## 這一句說完（最後一個字出現）時發出一次。
signal delivered

var delivery: LineDelivery
var profile: VoiceProfile
var tone: VoiceTone
var clock := 0.0
## 「文字速度：立即」：字一開始就全部出現，聲音照常說完。
var instant_text := false
var radio := false
## 這個人整體再小幾 dB（路人閒聊）。
var extra_gain_db := 0.0

var _players: Array[AudioStreamPlayer] = []
var _vo: AudioStreamPlayer
var _hiss: AudioStreamPlayer
var _next_player := 0
var _next_char := 0
var _last_syllable := -INF
var _ticked_frame := -1
## 停聲淡出的結束時間（毫秒，實際時間；畫面多快都一樣）。0＝沒有在淡出。
var _fade_until := 0
var _speaking := false
var _whisper := false
var _vo_active := false
var _done_sent := false

static var _hiss_stream: AudioStreamWAV
static var _click_stream: AudioStreamWAV


func _exit_tree() -> void:
	VoiceBank.reap(true)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	for i in PLAYERS:
		var player := AudioStreamPlayer.new()
		player.bus = BUS
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_players.append(player)
	_vo = AudioStreamPlayer.new()
	_vo.bus = BUS
	_vo.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_vo)
	_hiss = AudioStreamPlayer.new()
	_hiss.bus = RADIO_BUS
	_hiss.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_hiss)


## 開口。speaker 是講者 id；opts：language、formal、radio（走耳機濾波）、vo（真人語音的 AudioStream）、setting_speed。
func begin(text: String, speaker: String, p_tone: VoiceTone, kind: StringName, opts := {}) -> void:
	_silence_now()
	tone = p_tone if p_tone != null else VoiceTone.infer(text)
	profile = VoiceProfile.for_speaker(speaker, bool(opts.get("formal", false)))
	var setting := int(opts.get("setting_speed", Settings.get_text_speed()))
	instant_text = setting == LineDelivery.SPEED_INSTANT
	delivery = LineDelivery.build(text, str(opts.get("language", Story.language)), profile, tone, kind, setting)
	radio = bool(opts.get("radio", false)) or (profile != null and profile.channel == "radio")
	clock = 0.0
	extra_gain_db = 0.0
	_next_char = 0
	_last_syllable = -INF
	_fade_until = 0
	_done_sent = false
	_whisper = tone.volume == "whisper"
	_vo_active = false
	var vo: AudioStream = opts.get("vo") as AudioStream
	if vo != null and Settings.get_volume(BUS) > 0.001:
		delivery.fit_to(vo.get_length())
		_vo.stream = vo
		_vo.bus = RADIO_BUS if radio else BUS
		_vo.volume_db = 0.0
		_vo.play()
		_vo_active = true
	elif profile != null:
		VoiceBank.warm(profile, _whisper)
	_speaking = profile != null or _vo_active
	for player in _players:
		player.bus = RADIO_BUS if radio else BUS
	if radio and _speaking:
		_start_radio_bed()
	_ticked_frame = Engine.get_process_frames()


## 開口說一句台詞（Story.resolved_lines 的一筆或過場的 say 步驟）：speaker、text，可有 chapter、vo（音檔名）、tone、style、formal。
func say(line: Dictionary, kind: StringName, through_radio := false) -> void:
	var tone_info := VoiceLines.tone_of(line, str(line.get("style", "")))
	var opts := {"radio": through_radio, "formal": bool(line.get("formal", false)),
		"vo": VoiceLines.vo_stream(str(line.get("chapter", "")), str(line.get("vo", "")))}
	begin(str(line.get("text", "")), str(line.get("speaker", "")), tone_info, kind, opts)


## 往前推一格。回傳現在的時鐘（秒）。
func tick(delta: float) -> float:
	if delivery == null:
		return clock
	_ticked_frame = Engine.get_process_frames()
	if _vo_active and _vo.stream_paused:
		_vo.stream_paused = false
	clock += delta
	if _speaking and not _vo_active:
		_play_due()
	if not _done_sent and clock >= delivery.duration:
		_done_sent = true
		if not _vo_active:
			_end_radio_bed()
		delivered.emit()
	return clock


## 字全部出現了沒有（含最後一個字淡入完）。
func is_text_complete() -> bool:
	return delivery == null or instant_text or clock >= delivery.duration + FADE_TIME


## 整句立刻出現、聲音停（玩家按鍵）。
func finish() -> void:
	if delivery != null:
		clock = maxf(clock, delivery.duration + FADE_TIME)
		_next_char = delivery.text.length()
		_done_sent = true
	_silence()


## 收掉：聲音淡出、清掉這一句。
func stop() -> void:
	_silence()
	delivery = null


## 已經出現（開始淡入）的字數。
func revealed_count() -> int:
	if delivery == null or instant_text:
		return 0 if delivery == null else delivery.text.length()
	var count := delivery.times.size()
	# 時間表是遞增的：二分搜尋。
	var lo := 0
	var hi := count
	while lo < hi:
		var mid := (lo + hi) >> 1
		if delivery.times[mid] <= clock:
			lo = mid + 1
		else:
			hi = mid
	return lo


## 嘴現在該張多開（0～1，NE-696）：說到要出聲的字就張開，停頓、說完、沒有人推進時閉著。
## 字太密時每 MOUTH_BEAT 秒換一次開口的大小，不會每個字都開合。
func mouth() -> float:
	if delivery == null or clock >= delivery.duration + MOUTH_BEAT or _ticked_frame < Engine.get_process_frames() - 1:
		return 0.0
	var now := delivery.times.bsearch(floorf(clock / MOUTH_BEAT) * MOUTH_BEAT, false) - 1
	if now < 0 or delivery.pitch[now] <= LineDelivery.SILENT + 1.0:
		return 0.0
	return MOUTH_SHAPES[now % MOUTH_SHAPES.size()]


func is_speaking() -> bool:
	if _vo_active and _vo.playing:
		return true
	for player in _players:
		if player.playing:
			return true
	return false


func _play_due() -> void:
	var n := delivery.text.length()
	while _next_char < n and delivery.times[_next_char] <= clock:
		var i := _next_char
		_next_char += 1
		if delivery.pitch[i] <= LineDelivery.SILENT + 1.0 or clock - _last_syllable < delivery.min_gap:
			continue
		# 太晚的字（這一格跳過了好幾個）只響最後一個，不一次全部擠出來。
		if _next_char < n and delivery.times[_next_char] <= clock and delivery.pitch[_next_char] > LineDelivery.SILENT + 1.0:
			continue
		_play_syllable(i)


func _play_syllable(i: int) -> void:
	var bank := VoiceBank.get_bank(profile, _whisper)
	if bank.is_empty():
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = bank[delivery.variant[i] % bank.size()]
	player.pitch_scale = clampf(pow(2.0, delivery.pitch[i] / 12.0), 0.5, 2.0)
	player.volume_db = delivery.gain[i] + extra_gain_db
	player.play()
	_last_syllable = clock


func _process(_delta: float) -> void:
	# 這一格呼叫端沒有推進（暫停、被蓋住、過場結束）：聲音停在這裡，不自己說下去。
	if _speaking and _ticked_frame < Engine.get_process_frames() - 1:
		if _vo_active and _vo.playing and not _vo.stream_paused:
			_vo.stream_paused = true
		for player in _players:
			if player.playing:
				player.stop()
		if _hiss.playing:
			_hiss.stop()
	if _fade_until > 0:
		var left := float(_fade_until - Time.get_ticks_msec()) / 1000.0
		var level := linear_to_db(maxf(0.001, left / STOP_FADE))
		for player in _players:
			player.volume_db = minf(player.volume_db, level)
		_vo.volume_db = minf(_vo.volume_db, level)
		_hiss.volume_db = minf(_hiss.volume_db, HISS_DB + level)
		if left <= 0.0:
			_silence_now()


func _silence() -> void:
	_speaking = false
	if is_speaking() or _hiss.playing:
		_fade_until = Time.get_ticks_msec() + int(STOP_FADE * 1000.0)
		if radio:
			_click()


func _silence_now() -> void:
	_fade_until = 0
	_speaking = false
	_vo_active = false
	for player in _players:
		player.stop()
	_vo.stop()
	_vo.stream_paused = false
	_hiss.stop()


func _start_radio_bed() -> void:
	if _hiss_stream == null:
		_build_radio_streams()
	_hiss.stream = _hiss_stream
	_hiss.volume_db = HISS_DB
	_hiss.play()
	_click()


func _end_radio_bed() -> void:
	if _hiss.playing:
		_hiss.stop()
		_click()


## 開關麥的「喀」：用一個空著的播放器。
func _click() -> void:
	if _click_stream == null:
		_build_radio_streams()
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = _click_stream
	player.pitch_scale = 1.0
	player.volume_db = -14.0
	player.bus = RADIO_BUS
	player.play()


## 耳機的底噪（一秒的迴圈）與開關麥聲，程式產生、整個遊戲共用一份。
static func _build_radio_streams() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var hiss := PackedFloat32Array()
	hiss.resize(VoiceSynth.MIX_RATE)
	var lp := 0.0
	for i in hiss.size():
		lp += 0.35 * (rng.randf_range(-1.0, 1.0) - lp)
		# 偶爾的細小劈啪（訊號不穩）。
		hiss[i] = lp * 0.5 + (rng.randf_range(-0.6, 0.6) if rng.randf() < 0.0015 else 0.0)
	_hiss_stream = VoiceSynth.to_stream(hiss)
	_hiss_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_hiss_stream.loop_end = hiss.size()
	var click := PackedFloat32Array()
	click.resize(int(0.035 * VoiceSynth.MIX_RATE))
	for i in click.size():
		var e := exp(-float(i) / 90.0)
		click[i] = rng.randf_range(-1.0, 1.0) * e * 0.7 + sin(float(i) * 0.9) * e * 0.3
	_click_stream = VoiceSynth.to_stream(click)


## 說話聲的匯流排：Voice（設定裡的音量）與耳機濾波的 VoiceRadio（送到 Voice）。
static func ensure_buses() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var voice := AudioServer.bus_count - 1
		AudioServer.set_bus_name(voice, BUS)
		AudioServer.set_bus_send(voice, &"Master")
	if AudioServer.get_bus_index(RADIO_BUS) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, RADIO_BUS)
	AudioServer.set_bus_send(index, BUS)
	var high := AudioEffectHighPassFilter.new()
	high.cutoff_hz = 350.0
	high.db = AudioEffectFilter.FILTER_24DB
	AudioServer.add_bus_effect(index, high)
	var low := AudioEffectLowPassFilter.new()
	low.cutoff_hz = 3200.0
	low.db = AudioEffectFilter.FILTER_24DB
	AudioServer.add_bus_effect(index, low)
	var drive := AudioEffectDistortion.new()
	drive.mode = AudioEffectDistortion.MODE_OVERDRIVE
	drive.drive = 0.22
	drive.post_gain = -2.0
	AudioServer.add_bus_effect(index, drive)
	var squash := AudioEffectCompressor.new()
	squash.threshold = -18.0
	squash.ratio = 4.0
	AudioServer.add_bus_effect(index, squash)
