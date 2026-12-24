class_name JanusEngine
extends Node
## 守門人那台門架一直在響的兩個聲音（NE-640）：柴油引擎、輪子在軌道上滾。
## 登場時燈還沒亮就先聽到；開起來轉速往上、輪子跟著車速變大聲；斷電時轉速往下掉到停。遠近依離鏡頭多遠。

const ENGINE := &"amb_generator"
const WHEELS := &"prop_loop_conveyor"
const ENGINE_DB := -1.0
const WHEELS_DB := -3.0
## 停著打的時候引擎退到後面，不蓋過出招的提示音。
const IDLE := 0.42
const RANGE := 620.0
## 這個車速（像素／秒）輪子聲就全開。
const FULL_SPEED := 70.0
const RISE := 1.1
const FALL := 0.7
const SILENT := 0.01

var _engine: AudioStreamPlayer
var _wheels: AudioStreamPlayer
var _power := 0.0
var _load := 0.0
var _rolling := 0.0


func _ready() -> void:
	name = "Engine"
	_engine = _loop(ENGINE)
	_wheels = _loop(WHEELS)


## on：引擎有沒有在轉；up：登場時從遠處開上來的音量（0～1），平常用 IDLE；speed：現在的車速。
func tick(delta: float, on: bool, up: float, speed: float, near: float) -> void:
	var pace := clampf(absf(speed) / FULL_SPEED, 0.0, 1.0)
	_power = move_toward(_power, maxf(up, pace) if on else 0.0, delta * (RISE if on else FALL))
	_load = lerpf(_load, pace, minf(1.0, delta * 4.0))
	_rolling = move_toward(_rolling, sqrt(pace), delta * 5.0)
	_play(_engine, _power * near, ENGINE_DB, 0.45 + 0.27 * minf(1.0, _power * 1.6) + 0.22 * _load)
	_play(_wheels, _rolling * near, WHEELS_DB, 0.5 + 0.3 * _load)


func _play(player: AudioStreamPlayer, level: float, db: float, pitch: float) -> void:
	if player == null:
		return
	if level <= SILENT:
		player.stop()
		return
	player.volume_db = db + linear_to_db(level)
	player.pitch_scale = pitch
	if not player.playing and AudioRelease.allows_playback():
		player.play()


func _loop(sound: StringName) -> AudioStreamPlayer:
	var variants := Sfx.bank().variants(sound)
	if variants.is_empty():
		push_error("[JanusEngine] 音效庫沒有「%s」，門架少一個聲音" % sound)
		return null
	var stream: AudioStream = variants[0]
	if &"loop" in stream:
		stream = stream.duplicate()
		stream.set(&"loop", true)
	var player := AudioStreamPlayer.new()
	player.bus = Sfx.BUS
	player.stream = stream
	add_child(player)
	return player
