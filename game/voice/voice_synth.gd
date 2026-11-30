class_name VoiceSynth
extends RefCounted
## 說話聲的合成（design/23-dialogue-voice/DESIGN.md §1.2、§2.4）：共振峰合成。
## 聲源（聲帶的脈衝，加氣聲）經過三個共振峰濾波器做出母音，母音從中性滑向目標（模仿嘴形移動），
## 前面可以接子音（爆破、摩擦、鼻音），音高照四種聲調輪廓走；再依機器感做量化與環形調變。
## 一個講者算一組 VARIANTS 個「音節」，之後播放只改音高與音量。純函式、不碰場景樹，可以在背景執行緒跑。

const MIX_RATE := 22050
const VARIANTS := 16
## 有聲部分對齊的 RMS（dBFS）：比音效的目標低，陪襯文字、不壓過戰鬥。
const TARGET_RMS_DB := -24.0
const PEAK := 0.89
## 成年男性的母音共振峰（Hz，Peterson & Barney 的平均）與頻寬：a e i o u ə。
const VOWELS := [
	[730.0, 1090.0, 2440.0], [530.0, 1840.0, 2480.0], [270.0, 2290.0, 3010.0],
	[570.0, 840.0, 2410.0], [300.0, 870.0, 2240.0], [500.0, 1500.0, 2500.0],
]
const NEUTRAL := 5
const BANDWIDTH := [80.0, 110.0, 160.0]
const FORMANT_GAIN := [1.0, 0.55, 0.3]
## 子音起頭：0 沒有、1 爆破、2 摩擦、3 鼻音。
const ONSET_TIME := [0.0, 0.018, 0.045, 0.035]
## 聲調輪廓（音節內的音高倍率：開頭、中間、結尾）：平、升、降升、降。
const RING_HZ := 560.0
const TONES := [[1.0, 0.995, 0.985], [0.95, 1.0, 1.06], [0.99, 0.93, 1.0], [1.07, 1.0, 0.93]]


## 第 i 個音節用哪個母音、子音、聲調（固定表：16 個組合分散開）。
static func variant_spec(i: int) -> Vector3i:
	return Vector3i(i % 6, (i * 3 + i / 4) % 4, (i * 5 + i / 3) % 4)


## 整組音節。whisper：沒有聲帶振動、只有氣聲（低語用）。
static func render_bank(profile: VoiceProfile, whisper := false) -> Array[AudioStreamWAV]:
	var bank: Array[AudioStreamWAV] = []
	var count := VARIANTS if not whisper else VARIANTS / 2
	for i in count:
		bank.append(to_stream(render(profile, variant_spec(i), whisper, 1013 + i * 7919)))
	return bank


static func to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	return stream


## 一個音節的取樣（-1～1）。spec = (母音, 子音, 聲調)。
static func render(p: VoiceProfile, spec: Vector3i, whisper := false, seed := 1) -> PackedFloat32Array:
	var sr := float(MIX_RATE)
	var onset := spec.y
	var onset_time: float = ONSET_TIME[onset]
	var length := int((p.syllable + onset_time) * sr)
	var out := PackedFloat32Array()
	out.resize(length)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var target: Array = VOWELS[spec.x]
	var neutral: Array = VOWELS[NEUTRAL]
	var tone: Array = TONES[spec.z]
	# 起伏小的人（播報、機器）聲調也平。
	var tone_depth := clampf(p.range_st / 6.0, 0.0, 1.0) * (1.0 - p.machine)
	var voiced_gain := 0.0 if whisper else 1.0 - p.breath * 0.55
	var breath_gain := 0.9 if whisper else p.breath * 0.7
	var tilt := 0.18 + 0.62 * p.bright
	var hold := 1 + int(p.machine * 4.0)
	var levels := pow(2.0, lerpf(14.0, 5.0, p.machine))
	var ring_mix := clampf((p.machine - 0.2) * 0.9, 0.0, 0.6)
	var square_mix := clampf(p.machine * 1.2 - 0.3, 0.0, 0.8)
	var phase := 0.0
	var ring_phase := 0.0
	var src := 0.0
	var prev_noise := 0.0
	# 三個共振峰濾波器的狀態與係數（拆成純量，內圈不碰陣列）。
	var ya1 := 0.0; var ya2 := 0.0; var yb1 := 0.0; var yb2 := 0.0; var yc1 := 0.0; var yc2 := 0.0
	var a1 := 0.0; var a2 := 0.0; var ag := 0.0
	var b1 := 0.0; var b2 := 0.0; var bg := 0.0
	var k1 := 0.0; var k2 := 0.0; var kg := 0.0
	var fric_y1 := 0.0
	var fric_y2 := 0.0
	var fric_f := (4600.0 if spec.x % 2 == 0 else 2900.0) * p.formant
	var fr := exp(-PI * 900.0 / sr)
	var fric_c1 := 2.0 * fr * cos(TAU * minf(fric_f, sr * 0.45) / sr)
	var fric_c2 := fr * fr
	var drift := 0.0
	var held := 0.0
	var onset_n := int(onset_time * sr)
	var body_n := maxi(1, length - onset_n)
	var coef := PackedFloat32Array([0, 0, 0])
	for n in length:
		var body_t := clampf(float(n - onset_n) / float(body_n), 0.0, 1.0)
		# 每 32 個取樣更新一次共振峰（母音從中性滑到目標，結尾稍微放鬆）。
		if n % 32 == 0:
			var move := smoothstep(0.0, 0.3, body_t) * (1.0 - 0.25 * smoothstep(0.7, 1.0, body_t))
			var nasal := onset == 3 and n < onset_n
			for k in 3:
				var f := lerpf(float(neutral[k]), float(target[k]), move) * p.formant
				var bw: float = BANDWIDTH[k] * (1.0 + p.breath * 0.6)
				if nasal and k == 0:
					f = 260.0 * p.formant
					bw = 100.0
				_coef(minf(f, sr * 0.45), bw, float(FORMANT_GAIN[k]) * (0.15 if nasal and k > 0 else 1.0), coef)
				if k == 0:
					a1 = coef[0]; a2 = coef[1]; ag = coef[2]
				elif k == 1:
					b1 = coef[0]; b2 = coef[1]; bg = coef[2]
				else:
					k1 = coef[0]; k2 = coef[1]; kg = coef[2]
		# 音高：聲調輪廓（深度依講者）加一點緩慢的不穩。
		var contour := _contour(tone, body_t)
		var f0 := p.f0 * (1.0 + (contour - 1.0) * tone_depth)
		if p.machine < 0.5:
			drift = clampf(drift + rng.randf_range(-0.0006, 0.0006) * (1.0 + p.jitter), -0.012, 0.012)
			f0 *= 1.0 + drift
		phase += f0 / sr
		phase -= floorf(phase)
		var raw := lerpf(2.0 * phase - 1.0, 1.0 if phase < 0.5 else -1.0, square_mix)
		src += tilt * (raw - src)
		var noise := rng.randf_range(-1.0, 1.0)
		var voicing := voiced_gain
		var aspiration := breath_gain
		var burst := 0.0
		if n < onset_n:
			if onset == 1:
				# 爆破：前 6 毫秒一陣高頻的氣，之後短暫的閉塞。
				burst = (noise - prev_noise) * 0.9 if n < int(0.006 * sr) else 0.0
				voicing = 0.0
				aspiration = 0.0
			elif onset == 2:
				# 摩擦：「ㄙ／ㄕ」一類的嘶聲漸強後交給母音。
				var a := float(n) / float(onset_n)
				var fy := (1.0 - fr) * noise + fric_c1 * fric_y1 - fric_c2 * fric_y2
				fric_y2 = fric_y1
				fric_y1 = fy
				burst = fy * 2.2 * sin(PI * a)
				voicing *= smoothstep(0.6, 1.0, a) * 0.6
			else:
				voicing *= 0.55
		prev_noise = noise
		var excite := src * voicing + noise * aspiration
		var ya := ag * excite + a1 * ya1 - a2 * ya2
		ya2 = ya1; ya1 = ya
		var yb := bg * excite + b1 * yb1 - b2 * yb2
		yb2 = yb1; yb1 = yb
		var yc := kg * excite + k1 * yc1 - k2 * yc2
		yc2 = yc1; yc1 = yc
		var s := burst + ya + yb + yc
		# 機器感：環形調變（金屬感）、取樣保持與量化（數位感）。
		if ring_mix > 0.0:
			# 固定頻率（和音高不成整數比）的環形調變：金屬感，又不會把聽到的音高拉低八度。
			ring_phase += RING_HZ / sr
			s *= 1.0 - ring_mix + ring_mix * sin(TAU * ring_phase)
		if n % hold == 0:
			held = s
		out[n] = roundf(held * levels) / levels
	_envelope(out, onset_n)
	_normalize(out)
	return out


## 二階共振濾波器的係數：[2r·cos, r², 增益]。
static func _coef(f: float, bw: float, gain: float, out: PackedFloat32Array) -> void:
	var r := exp(-PI * bw / float(MIX_RATE))
	out[0] = 2.0 * r * cos(TAU * f / float(MIX_RATE))
	out[1] = r * r
	out[2] = (1.0 - r) * gain


static func _contour(tone: Array, t: float) -> float:
	return lerpf(float(tone[0]), float(tone[1]), t * 2.0) if t < 0.5 else lerpf(float(tone[1]), float(tone[2]), (t - 0.5) * 2.0)


## 起音 6 毫秒、結尾 35% 餘弦收掉（播放時被下一個音節接上也不會爆音）。
static func _envelope(out: PackedFloat32Array, start: int) -> void:
	var n := out.size()
	var attack := int(0.006 * MIX_RATE)
	var release_from := int(n * 0.65)
	for i in n:
		var e := 1.0
		if i < attack:
			e = float(i) / float(attack)
		if i >= release_from:
			e *= 0.5 + 0.5 * cos(PI * float(i - release_from) / float(maxi(1, n - release_from)))
		out[i] *= e


static func _normalize(out: PackedFloat32Array) -> void:
	var sum := 0.0
	var peak := 0.0
	for v in out:
		sum += v * v
		peak = maxf(peak, absf(v))
	if sum <= 0.0:
		return
	var rms := sqrt(sum / float(out.size()))
	var gain := db_to_linear(TARGET_RMS_DB) / rms
	if peak * gain > PEAK:
		gain = PEAK / peak
	for i in out.size():
		out[i] *= gain


## 整組的 RMS（dBFS，測試與實驗室用）。
static func rms_db(samples: PackedFloat32Array) -> float:
	var sum := 0.0
	for v in samples:
		sum += v * v
	return linear_to_db(sqrt(sum / maxf(1.0, float(samples.size()))))
