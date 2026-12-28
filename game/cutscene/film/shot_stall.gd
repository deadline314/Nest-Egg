extends FilmShot
## 鏡 6 開頭：幾分鐘後，同一個人在麵攤講剛才摔下去的事。從攤子裡面往外看，兩個人並排坐在同一盞燈泡下。
## 分三層：窗外的街、雨、攤子和兩個人；會變的臉各是一塊疊在原位的圖。以下座標都是原稿的（寬 1792）。

const PICTURE := FRAME.x / 1792.0
const BULB := Vector2(938, 78)
const LIGHT := Vector4(938, 330, 780, 470)      ## 燈照得到的範圍
const BOWLS := [Vector2(690, 690), Vector2(1015, 690)]
## 會動的地方：中心 xy、半徑 xy。年輕人的頭、攤開的手；老先生的下巴、麵、肩膀；燈泡。
const PARTS := [Vector4(1190, 300, 230, 250), Vector4(1105, 620, 150, 100), Vector4(655, 540, 78, 46), Vector4(662, 622, 48, 80), Vector4(470, 520, 330, 300), Vector4(938, 78, 80, 100)]
const PUFFS := 34
## 誰在講話：[開始, 結束, 一個字一個嘴型]（秒，對著 opening.json 的中文字幕）。O 張開、R 噘圓、S 微開、- 停頓閉上。
const TALKER_SPEAKS := [[0.7, 4.0, "RORRSSRRROOOSS--SSOSRSROOS"], [7.0, 8.6, "ROSO-SOROSOSSS"]]
const GUEST_SPEAKS := [[4.8, 6.4, "OSSOSOOSOSO"]]
const SHAPES := {"O": "open", "R": "round", "S": "small", "G": "grin"}
const LAUGHS := [[4.14, 4.75], [8.75, 12.0]]
const GRIN := 0.16                              ## 笑出來之前先咧嘴，笑完也先收成咧嘴
const SWALLOW := [[4.5, 4.58]]                  ## 開口之前先把麵吞下去
const TURN := 4.38                              ## 老先生放下麵，轉過去看他
const HE_MOUTH := Vector2(1083, 394)
const GUEST_MOUTH := Vector2(607, 521)
## 疊在底圖上的臉：[圖, 左上角]。
const FACES := {
	&"shut": ["opening/s6_shut", Vector2(1060, 350)],
	&"laugh": ["opening/s6_laugh", Vector2(1010, 120)],
	&"ask": ["opening/s6_ask", Vector2(340, 340)],
}

var _camera: Node2D
var _street: Sprite2D
var _layers: Array[Sprite2D] = []
var _origins: Array[Vector2] = []
var _faces: Dictionary[StringName, Sprite2D] = {}
var _glow: Sprite2D


func _build() -> void:
	_camera = Node2D.new()
	add_child(_camera)
	_street = plate(_camera, "opening/s6_street")
	tune(_street, {"water": Vector2(480, 600), "water_sway": 3.0})
	sketch(_camera, func(canvas: Node2D, t: float) -> void:
		rain(canvas, t, 210, 0.15, Color(0.50, 0.64, 0.88, 0.34), 20, [[BULB, 330.0, Color(1.0, 0.78, 0.48)]]))
	_layer("opening/s6_front", Vector2.ZERO)
	for id: StringName in FACES:
		_faces[id] = _layer(FACES[id][0], FACES[id][1])
	for shape: String in ["small", "open", "round", "grin"]:
		_faces[StringName("he_" + shape)] = _layer("opening/s6_he_" + shape, HE_MOUTH)
	for shape: String in ["small", "open", "round"]:
		_faces[StringName("guest_" + shape)] = _layer("opening/s6_guest_" + shape, GUEST_MOUTH)
	_glow = lamp(_camera, BULB, Vector2(760, 560), Color(1.0, 0.62, 0.28))
	sketch(_camera, _paint_steam)


func _layer(file: String, origin: Vector2) -> Sprite2D:
	var sprite := plate(_camera, file, origin)
	tune(sprite, {"nudge_count": PARTS.size(), "nudge_at": PARTS.map(func(part: Vector4) -> Vector4: return part - Vector4(origin.x, origin.y, 0, 0))})
	_layers.append(sprite)
	_origins.append(origin)
	return sprite


## 這一刻是哪個嘴型（SHAPES 的值）；閉著是空字串。
static func mouth(t: float, speaks: Array) -> String:
	for line: Array in speaks:
		if t >= line[0] and t < line[1]:
			var letters: String = line[2]
			return SHAPES.get(letters[int((t - line[0]) / (line[1] - line[0]) * letters.length())], "")
	return ""


## 在這幾段時間裡是 1，頭尾用 ease 秒淡進淡出。
static func during(t: float, spans: Array, ease_time: float) -> float:
	var most := 0.0
	for span: Array in spans:
		most = maxf(most, smoothstep(span[0] - ease_time, span[0], t) * smoothstep(span[1] + ease_time, span[1], t))
	return most


func _show(t: float) -> void:
	var zoom := lerpf(1.0, 1.06, smoothstep(0.0, seconds, t)) * PICTURE
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - Vector2(910, 400) * zoom).clamp(FRAME - Vector2(1792, 1024) * zoom, Vector2.ZERO)
	var telling := during(t, TALKER_SPEAKS, 0.35)
	var laugh := during(t, LAUGHS, 0.12)
	var asked := 1.0 if t >= TURN else 0.0
	var beat := sin(t * 5.2) * sin(t * 1.7 + 0.6)
	var swing := sin(t * 1.5)
	var shake := absf(sin(t * 14.0)) * laugh
	var by := [
		Vector2(2.5 * sin(t * 1.9) - 2.0 * telling, 3.0 * beat * telling - 3.0 * shake),
		Vector2(3.0 * sin(t * 2.6), -10.0 * beat) * telling + Vector2(0.0, 1.5 * sin(t * 1.3) - 2.0 * shake),
		Vector2(0.5, 3.0) * maxf(0.0, sin(t * 6.4)) * (1.0 - smoothstep(TURN - 0.3, TURN, t)) - Vector2(0.0, 4.0) * during(t, SWALLOW, 0.09),
		Vector2(0.8 * sin(t * 2.2), -13.0 * smoothstep(0.0, TURN, t)) * (1.0 - asked),
		Vector2(0.0, 1.8 * sin(t * 1.5)),
		Vector2(2.4 * swing, 0.0)]
	tune(_street, {"clock": t})
	var flicker := 1.0 + 0.02 * sin(t * 11.0) * sin(t * 3.1)
	_glow.modulate.a = 0.035 * flicker
	_glow.position = BULB + Vector2(2.4 * swing, 0.0)
	for i in _layers.size():
		tune(_layers[i], {"clock": t, "nudge_by": by, "tint": Vector3.ONE * 0.97 * flicker, "lit_color": Vector3(1.07, 1.05, 1.02) * flicker,
			"lit": LIGHT + Vector4(34.0 * swing - _origins[i].x, -_origins[i].y, 0, 0)})
	var he := mouth(t, TALKER_SPEAKS)
	var laughing := false
	for span: Array in LAUGHS:
		if t >= span[0] and t < span[1]:
			laughing = t >= span[0] + GRIN and t < span[1] - GRIN
			he = "" if laughing else "grin"
	var guest := mouth(t, GUEST_SPEAKS)
	_faces[&"shut"].visible = not laughing
	_faces[&"laugh"].visible = laughing
	_faces[&"ask"].visible = t >= TURN
	for shape: String in ["small", "open", "round", "grin"]:
		_faces[StringName("he_" + shape)].visible = he == shape
		if shape != "grin":
			_faces[StringName("guest_" + shape)].visible = guest == shape


## 兩碗麵的熱氣：一團一團往上飄、散開、淡掉。
func _paint_steam(canvas: Node2D, t: float) -> void:
	for bowl in BOWLS.size():
		for i in PUFFS:
			var turn := t / 3.1 + float(i) / PUFFS + bowl * 0.37
			var age := fposmod(turn, 1.0)
			var salt := i * 7 + int(floorf(turn)) * 31 + bowl * 500
			var at: Vector2 = BOWLS[bowl] + Vector2(lerpf(-66.0, 66.0, pick(salt, 1)) * (1.0 - 0.5 * age), -190.0 * age)
			at.x += 15.0 * sin(age * 6.0 + bowl + t * 0.6) * age
			glow(canvas, at, lerpf(16.0, 44.0, age), Color(0.96, 0.87, 0.76, 0.034 * sin(PI * minf(age * 1.2, 1.0))))
