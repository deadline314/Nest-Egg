class_name WeatherAudio
extends Node
## 天氣的聲音（BG-106，設計見 design/22-living-scenes/WEATHER.md 第 3.6 節）：跟著雨勢、遮蔽與風，不跟光影區段。
##   雨聲三層：小雨、中雨、大雨的迴圈依雨勢交叉淡入淡出（暴雨時大雨疊在中雨上）
##   遮蔽（看主角站的位置，0.5 秒內轉換）：
##     屋頂下（室內）：雨聲只剩低頻（低通約 800 Hz）、小 8 dB，加一層雨打在屋頂上的悶聲；
##       靠近從室內往外看的窗（WindowRain）時再疊一層雨打在玻璃上的聲音（不經過低通，離窗越近越大，BG-108）
##     棚下、傘下：雨聲略悶（低通 3000 Hz）、多一層雨打在棚頂或傘面上的密集聲
##   風聲：音量跟著風與陣風
##   區域分段（第二章攤道漲水）：stage_layers 指定屋頂層與雨棚層的額外音量（0～1），之後由水位段數設定
## 雨的三層與風走一條自己的匯流排（送到環境音匯流排，所以設定選單的「環境音」照樣有效），低通加在這條上；
## 屋頂層、雨棚層與窗層直接走環境音匯流排。原本依光影區段播的雨聲與風聲（Ambience 的 amb_rain 等）在天氣接手時讓位。
## 過場用 Ambience.restrict_layers 只留某一個環境音時，天氣的聲音全部靜音。
## 暫停時音量停在原處（和其他環境音一樣繼續播）。

const BUS := &"WeatherRain"
const PARENT_BUS := &"Ambience"
## 天氣接手的環境音（Ambience 不再依光影區段播它們）。
const OWNED: PackedStringArray = ["amb_rain", "amb_rain_light", "amb_rain_heavy", "amb_wind"]
## 每一層：音效 id、基準音量（dB，和既有環境音對齊：原本的中雨在 -8）、走哪條匯流排。
const LAYERS := {
	&"light": {"sound": &"amb_rain_light", "db": -8.0, "rain_bus": true},
	&"medium": {"sound": &"amb_rain", "db": -8.0, "rain_bus": true},
	&"heavy": {"sound": &"amb_rain_heavy", "db": -10.0, "rain_bus": true},
	&"wind": {"sound": &"amb_wind", "db": -10.0, "rain_bus": true},
	&"roof": {"sound": &"amb_rain_roof", "db": -9.0, "rain_bus": false},
	&"canopy": {"sound": &"amb_rain_canopy", "db": 0.0, "rain_bus": false},
	&"window": {"sound": &"amb_rain_window", "db": -6.0, "rain_bus": false},
}
const SILENT_DB := -60.0
## 遮蔽的轉換時間（秒）、各狀態的低通頻率（Hz）與雨聲衰減（dB）。
const COVER_TIME := 0.5
const OPEN_CUTOFF := 20000.0
const SHELTER_CUTOFF := 3000.0
const INDOOR_CUTOFF := 800.0
const SHELTER_DROP := -2.0
const INDOOR_DROP := -8.0
## 室內時屋頂層的音量（0～1）。
const INDOOR_ROOF := 0.7
## 風聲：風（含陣風）多大時音量到滿。
const FULL_WIND := 0.35

enum Cover { OPEN, SHELTER, INDOOR }

var rain: RainLayer
## 區域分段額外加上的屋頂層、雨棚層音量（0～1）；第二章攤道漲水時由水位段數設定。
var stage_roof := 0.0
var stage_canopy := 0.0

var _players := {}
var _weights := {}
var _cover: Cover = Cover.OPEN
## 遮蔽的平滑值：0＝露天、1＝完全遮蔽；分別給棚下與室內。
var _shelter_mix := 0.0
var _indoor_mix := 0.0
var _log_cutoff := log(OPEN_CUTOFF)
var _drop_db := 0.0
var _filter: AudioEffectLowPassFilter
var _bus_index := -1


func _ready() -> void:
	name = "WeatherAudio"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus()
	for key: StringName in LAYERS:
		var layer: Dictionary = LAYERS[key]
		var player := AudioStreamPlayer.new()
		player.name = String(key).capitalize()
		player.bus = BUS if bool(layer["rain_bus"]) else PARENT_BUS
		player.volume_db = SILENT_DB
		var variants := Sfx.bank().variants(layer["sound"])
		if variants.is_empty():
			AudioData.report("weather:" + String(layer["sound"]), "[WeatherAudio] 天氣的環境音「%s」在音效庫沒有可用的檔案，這一層無聲" % layer["sound"])
		else:
			player.stream = CrossfadePlayer._prepared(variants[0], true)
		add_child(player)
		_players[key] = player
		_weights[key] = 0.0
	Ambience.set_weather_owned(OWNED)


func _exit_tree() -> void:
	Ambience.set_weather_owned(PackedStringArray())


## 天氣的雨聲匯流排：送到環境音匯流排，上面一個低通濾波器（只建立一次，之後沿用）。
func _ensure_bus() -> void:
	_bus_index = AudioServer.get_bus_index(BUS)
	if _bus_index < 0:
		AudioServer.add_bus()
		_bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus_index, BUS)
		AudioServer.set_bus_send(_bus_index, PARENT_BUS)
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = OPEN_CUTOFF
		AudioServer.add_bus_effect(_bus_index, filter)
	_filter = AudioServer.get_bus_effect(_bus_index, 0) as AudioEffectLowPassFilter


## 每影格由雨呼叫：amount 是當下雨勢，wind 是當下的風（含陣風），listener 是主角的位置。
func update(delta: float, amount: float, wind: float, listener: Vector2, has_listener: bool) -> void:
	_cover = cover_at(listener) if has_listener else Cover.OPEN
	var step := delta / COVER_TIME
	_shelter_mix = move_toward(_shelter_mix, 1.0 if _cover == Cover.SHELTER else 0.0, step)
	_indoor_mix = move_toward(_indoor_mix, 1.0 if _cover == Cover.INDOOR else 0.0, step)
	var muted := not Ambience.enabled or Ambience.restricted_sound() != &""
	var a := clampf(amount, 0.0, 1.0)
	var presence := minf(1.0, a / 0.3) if a > 0.0 else 0.0
	_weights[&"light"] = presence * (1.0 - smoothstep(0.3, 0.6, a))
	_weights[&"medium"] = smoothstep(0.25, 0.55, a)
	_weights[&"heavy"] = smoothstep(0.6, 0.95, a)
	_weights[&"wind"] = clampf(absf(wind) / FULL_WIND, 0.0, 1.3) if a > 0.0 or absf(wind) > 0.0 else 0.0
	_weights[&"roof"] = maxf(stage_roof, _indoor_mix * INDOOR_ROOF) * presence
	_weights[&"canopy"] = maxf(stage_canopy, _shelter_mix) * presence
	_weights[&"window"] = _indoor_mix * presence * (WindowRain.nearness(listener) if has_listener else 0.0)
	for key: StringName in _players:
		var player: AudioStreamPlayer = _players[key]
		if player.stream == null:
			continue
		var weight: float = 0.0 if muted else _weights[key]
		var target := SILENT_DB if weight <= 0.001 else float(LAYERS[key]["db"]) + Sfx.bank().volume_db(LAYERS[key]["sound"]) + linear_to_db(weight)
		player.volume_db = target
		if weight > 0.001 and not player.playing:
			player.play(randf() * maxf(0.0, player.stream.get_length() - 1.0))
			Ambience.layer_started.emit(LAYERS[key]["sound"])  # 聲音實驗室依這個訊號記錄響了哪些環境音
		elif weight <= 0.001 and player.playing:
			player.stop()
	# 低通與衰減：露天 → 棚下 → 室內。
	# 頻率在對數上往目標移（耳朵聽到的變化比較平均），任何兩種遮蔽之間都是單調變化，不會先變亮再變悶。
	var target_cut := OPEN_CUTOFF if _cover == Cover.OPEN else (SHELTER_CUTOFF if _cover == Cover.SHELTER else INDOOR_CUTOFF)
	_log_cutoff = move_toward(_log_cutoff, log(target_cut), delta * (log(OPEN_CUTOFF) - log(INDOOR_CUTOFF)) / COVER_TIME)
	var target_drop := 0.0 if _cover == Cover.OPEN else (SHELTER_DROP if _cover == Cover.SHELTER else INDOOR_DROP)
	_drop_db = move_toward(_drop_db, target_drop, delta * absf(INDOOR_DROP) / COVER_TIME)
	if _filter != null:
		_filter.cutoff_hz = exp(_log_cutoff)
	AudioServer.set_bus_volume_db(_bus_index, _drop_db)


## 主角在哪裡：頭上有屋頂（地形）＝室內，頭上有擋雨面（棚子、傘）＝棚下，其他＝露天。
func cover_at(point: Vector2) -> Cover:
	if rain == null:
		return Cover.OPEN
	var head := point.y - RainLayer.HEAD_HEIGHT
	if rain._surface_at(point.x) < head:
		return Cover.INDOOR
	if RainShelter.roof_above(point.x, head) < INF:
		return Cover.SHELTER
	return Cover.OPEN


func cover() -> Cover:
	return _cover


## 某一層目前的音量權重（0～1，測試用）。
func weight(layer: StringName) -> float:
	return float(_weights.get(layer, 0.0))


func player(layer: StringName) -> AudioStreamPlayer:
	return _players.get(layer)


func cutoff_hz() -> float:
	return _filter.cutoff_hz if _filter != null else OPEN_CUTOFF


func bus_drop_db() -> float:
	return AudioServer.get_bus_volume_db(_bus_index)


## 雷聲要不要悶掉（主角在室內）。
func indoors() -> bool:
	return _cover == Cover.INDOOR
