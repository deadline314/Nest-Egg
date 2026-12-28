class_name TitleEngine
extends Node2D
## 主選單經過的船的引擎聲（NE-674）：兩圈真的引擎錄音跟著船左右移動。far 是遠遠就聽得到的低轟隆，
## near 只在靠近時浮出來，所以遠的時候聽起來是悶的。每次的音高、起點和近的那一圈多大聲都不一樣。
## 哪艘船用哪組聲音在 data/ui/title_scene.json 的 traffic.engines；跟著設定的「環境音」。

const SCREEN := Vector2(40.0, 600.0)  ## 聲音最左、最右到哪裡（場景 x）；再出去就停在邊上
const SILENT := 0.004

## 離開主選單時淡到 0。
var loudness := 1.0

var _far := AudioStreamPlayer2D.new()
var _near := AudioStreamPlayer2D.new()
var _db := {}


func _ready() -> void:
	for player: AudioStreamPlayer2D in [_far, _near]:
		player.bus = Ambience.BUS
		player.attenuation = 0.01   # 大小由 follow 給，這裡只要左右
		player.max_distance = 1.0e6
		add_child(player)


## engine：{far, near 音效名稱, db 整體音量}。空的就沒有聲音。
func start(engine: Dictionary) -> void:
	hush()
	if engine.is_empty() or not Sfx.enabled:
		return
	var pitch := randf_range(0.93, 1.07)
	for part: Array in [[_far, "far", 0.0], [_near, "near", randf_range(-2.5, 0.0)]]:
		var id := StringName(str(engine.get(part[1], "")))
		var found := Sfx.bank().variants(id)
		if found.is_empty():
			AudioData.report("title_engine:" + String(id), "[TitleEngine] 音效庫沒有「%s」，這艘船少一層引擎聲" % id)
			continue
		var stream: AudioStream = found[0]
		if &"loop" in stream:
			stream = stream.duplicate()
			stream.set(&"loop", true)
		var player: AudioStreamPlayer2D = part[0]
		player.stream = stream
		player.pitch_scale = pitch
		_db[player] = float(engine.get("db", 0.0)) + float(part[2]) + Sfx.bank().volume_db(id)


## near：船離得多近（0 聽不到～1 最近）；x：船在場景的哪裡。
func follow(x: float, near: float) -> void:
	position.x = clampf(x, SCREEN.x, SCREEN.y)
	for player: AudioStreamPlayer2D in _db:
		var gain := loudness * (near * near if player == _near else pow(near, 0.8))
		if gain <= SILENT:
			player.stop()
			continue
		player.volume_db = float(_db[player]) + linear_to_db(gain)
		if not player.playing:
			player.play(randf() * player.stream.get_length())


func hush() -> void:
	_far.stop()
	_near.stop()
	_db.clear()


func is_heard() -> bool:
	return _far.playing or _near.playing
