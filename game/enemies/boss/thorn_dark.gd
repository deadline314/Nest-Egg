class_name ThornDark
extends Node2D
## 棘的第三段（NE-605）：變壓箱燒掉，整個屋頂停電，只有打閃電的時候看得到人。他改用聽的找她：槍聲、跑步聲、東西倒下的聲音都會把他引過去。
## 他母親隔一陣子說一句話，那時候他會停下來聽。這裡管燈、閃電、他聽到了什麼與她什麼時候開口；走過去、抓人由 ThornBoss 做。

const PROFILE := preload("res://data/lighting/roof_dark.tres")
const OVERRIDE := &"thorn_blackout"
## 遠處的閃電最少隔幾秒（只亮天空，人是剪影）。
const FLASH_GAP := 2.5
const FLASH_REACH := 2.6
## 腳步要多大聲、多近他才聽得到；槍聲與倒下的東西整個屋頂都聽得到。
const STEP_LOUD := 0.6
const STEP_EARSHOT := 130.0
## 聽到之後記得多久。
const MEMORY := 8.0
## 他走近的聲音：離鏡頭中央這麼遠就聽不到了。
const EARSHOT := 420.0
## 沒聽到什麼的時候，隔多久往前面摸黑揮一下；她離這麼近他才揮。
const LASH_EVERY := 7.0
const LASH_NEAR := 250.0
## 揮出去落在前面多遠。
const LASH_GUESS := 96.0
## 站裡的喇叭放他點的那首歌：停電就開始循環，打完淡出。
const SONG := &"song_borrowed_umbrella"
const SONG_FADE := 2.0
## 量過：不加的話比雨聲和打鬥小 5 dB，聽不出旋律。
const SONG_LIFT_DB := 5.0

var active := false
## 他以為她在哪裡；沒有線索是 INF。
var heard_x := INF
var loud := false
## 確定她在那裡：用跑的過去。
var hurry := false

var _boss: ThornBoss
var _heard_left := 0.0
var _flash_in := 1.0
var _flash_every := 3.4
var _voice_in := 6.0
var _voice_every := 9.0
var _lash_in := 2.5
var _song: AudioStreamPlayer


func _init() -> void:
	name = "Dark"


func setup(boss: ThornBoss, hooks: Dictionary) -> void:
	_boss = boss
	_flash_every = _seconds(hooks, "dark_flash_every", _flash_every)
	_voice_every = _seconds(hooks, "dark_voice_every", _voice_every)
	EventBus.world_noise.connect(_on_noise)
	EventBus.footfall.connect(_on_step)
	set_physics_process(false)


func _seconds(hooks: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = hooks.get(key)
	if (value is float or value is int) and float(value) > 0.5:
		return float(value)
	push_error("[ThornDark] data/bosses/%s.json 的 hooks.%s 要是大於 0.5 的秒數（目前 %s），改用 %.1f" % [_boss.data.id, key, value, fallback])
	return fallback


func begin() -> void:
	active = true
	if GameState.has_flag(ThornBoss.SONG_FLAG):
		_play_song()
	EventBus.lighting_override_requested.emit(OVERRIDE, PROFILE, 0.35)
	set_physics_process(true)


func _play_song() -> void:
	var takes := Sfx.bank().variants(SONG)
	if takes.is_empty() or not AudioRelease.allows_playback():
		if takes.is_empty():
			push_error("[ThornDark] 音效庫沒有「%s」，屋頂的喇叭不會放歌" % SONG)
		return
	_song = AudioStreamPlayer.new()
	_song.name = "Song"
	_song.stream = takes[0].duplicate()  # 音效庫共用的那一份不循環
	_song.stream.set(&"loop", true)
	_song.bus = Ambience.BUS
	_song.volume_db = Sfx.bank().volume_db(SONG) + SONG_LIFT_DB
	add_child(_song)
	_song.play()
	Sfx.sound_played.emit(SONG)


## 他覺得她在哪裡：聽到的地方，沒聽到就是自己前面。
func guess() -> Vector2:
	return Vector2(heard_x if heard_x != INF else _boss.global_position.x + _boss.facing * LASH_GUESS, _boss.global_position.y)


func lash_due(target: Node2D) -> bool:
	return active and _lash_in <= 0.0 and absf(target.global_position.x - _boss.global_position.x) <= LASH_NEAR


func lashed() -> void:
	_lash_in = LASH_EVERY


## 濕的屋頂上一步一步走過來：鞋踩水，加上鐵的回音，越近越大聲。
func step_sound() -> void:
	var player := _boss.get_tree().get_first_node_in_group(&"player") as Node2D
	var far := absf(player.global_position.x - _boss.global_position.x) if player != null else 0.0
	if far >= EARSHOT:
		return
	var quiet := -16.0 * far / EARSHOT
	Sfx.play(&"land_wet", -2.0 + quiet, 0.1, 1, 0.72)
	Sfx.play(&"step_metal", -5.0 + quiet, 0.08, 1, 0.7)


func finish() -> void:
	if not active:
		return
	active = false
	EventBus.lighting_override_cleared.emit(OVERRIDE, 2.0)
	if _song != null and _song.is_inside_tree():
		var fade := _song.create_tween()
		fade.tween_property(_song, "volume_db", -60.0, SONG_FADE)
		fade.tween_callback(_song.stop)
	set_physics_process(false)


func _exit_tree() -> void:
	finish()


func hear_loud(x: float) -> void:
	_hear(x, true)


func _on_noise(at: Vector2, loudness: float) -> void:
	if active and loudness >= 0.5:
		_hear(at.x, true)


func _on_step(at: Vector2, loudness: float) -> void:
	if active and loudness >= STEP_LOUD and at.distance_to(_boss.global_position) <= STEP_EARSHOT:
		_hear(at.x, false)


func _hear(x: float, shot: bool) -> void:
	heard_x = x
	loud = shot
	hurry = shot
	_heard_left = MEMORY


func forget() -> void:
	heard_x = INF
	loud = false
	hurry = false
	_heard_left = 0.0


## 剛演完一段、她才說過話：下一句隔滿再說。
func hush() -> void:
	_voice_in = _voice_every


## 該停下來聽她說話了；回傳 true 的那一次就是她開口。
func voice_due() -> bool:
	if not active or _voice_in > 0.0:
		return false
	_voice_in = _voice_every
	return true


## 她說一句話；沒有新的話可以說時，只有燈亮一下、低鳴一聲。
func speak(line: StringName) -> void:
	_boss.chair.murmur()
	if line != &"":
		_boss.chair.say(line)


## 拉開關這種悶的聲音：引他過來，但不會打斷他聽母親說話。
func hear_dull(x: float) -> void:
	_hear(x, loud)
	hurry = true


func _physics_process(delta: float) -> void:
	_voice_in = maxf(0.0, _voice_in - delta)
	_lash_in = maxf(0.0, _lash_in - delta)
	if _heard_left > 0.0:
		_heard_left -= delta
		if _heard_left <= 0.0:
			forget()
	_flash_in -= delta
	if _flash_in <= 0.0:
		_flash_in = _flash_every * randf_range(0.75, 1.25)
		var level := _boss.level()
		if level != null:
			level.strike_lightning(LightningBolt.Kind.FAR, FLASH_GAP, FLASH_REACH)
