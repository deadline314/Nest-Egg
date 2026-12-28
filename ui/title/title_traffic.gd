class_name TitleTraffic
extends Node2D
## 主選單天上經過的船（NE-674）：大貨船慢慢橫過裂縫、把天光擋住；巡邏艇從樓縫進出，探照燈掃過屋頂。
## 每次的方向、高度、大小、快慢都不一樣；一次只有一艘。位置的單位是場景（640×360）。

signal freighter_near
signal beam_near

const MASKS := preload("res://art/title/masks.png")
const CRAFT := preload("res://ui/title/title_craft.gdshader")
const BEAM := preload("res://ui/title/title_beam.gdshader")
const SHIPS := {
	&"freighter": ["res://art/title/freighter.png", "res://art/title/freighter_b.png"],
	&"patrol": ["res://art/title/patrol.png"],
}
const ART_PIXELS := 3.0
## 裂縫最亮的那一段（場景 x）。
const CRACK := Vector2(299.0, 341.0)
const FREIGHTER_SPEED := Vector2(38.0, 46.0)
const PATROL_TIME := Vector2(6.6, 8.0)
const LAMP_AT := Vector2(-26.0, 22.0)  ## 探照燈在巡邏艇圖上的位置（場景單位，從圖中心算、朝左時）
const ROOF_Y := 287.0

## 船擋住多少天光（0～1）。
var shade := 0.0
## 探照燈照在屋頂的哪裡、多亮。
var beam_x := -100.0
var beam_power := 0.0
var rin_x := 336.7
var kind := &""
## 指定下一艘；空的就隨機挑。
var next := &""
var wait := 14.0
var every := Vector2(40.0, 70.0)
var engine := TitleEngine.new()
## 船的圖 → 引擎聲（TitleEngine.start）；沒寫的船沒有聲音。
var engines := {}

var _last := &""
var _ship := Sprite2D.new()
var _lights := Node2D.new()
var _beam := Polygon2D.new()
var _craft := ShaderMaterial.new()
var _lamp := ShaderMaterial.new()
var _way := -1
var _time := 0.0
var _length := 0.0
var _speed := 40.0
var _duration := 7.0
var _told := false
var _out := false  ## 巡邏艇這次是從裂縫裡飛出來
var _height := 0.0


func _ready() -> void:
	_craft.shader = CRAFT
	_craft.set_shader_parameter(&"masks", MASKS)
	_ship.material = _craft
	_ship.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ship.visible = false
	add_child(_ship)
	_lights.draw.connect(_draw_lights)
	_ship.add_child(_lights)
	_lamp.shader = BEAM
	_beam.material = _lamp
	_beam.uv = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	_beam.texture = PlaceholderTexture2D.new()
	_beam.visible = false
	add_child(_beam)
	add_child(engine)


func step(delta: float, day: float) -> void:
	_craft.set_shader_parameter(&"day", day)
	if kind == &"":
		wait -= delta
		shade = move_toward(shade, 0.0, delta * 0.4)
		if wait <= 0.0:
			launch(next if next != &"" else (&"patrol" if _last == &"freighter" or (_last == &"" and randf() < 0.35) else (&"freighter" if randf() < 0.6 else &"patrol")))
		return
	_time += delta
	if kind == &"freighter":
		_step_freighter(delta)
	else:
		_step_patrol(delta)
	_lights.queue_redraw()


func launch(id: StringName) -> void:
	next = &""
	var files: Array = SHIPS.get(id, [])
	var path := str(files.pick_random()) if not files.is_empty() else ""
	if not ResourceLoader.exists(path):
		push_error("[TitleTraffic] 找不到船的圖 %s，這次沒有船經過" % path)
		_done()
		return
	kind = id
	_last = id
	_time = 0.0
	_told = false
	_ship.texture = load(path)
	_ship.visible = true
	var sounds: Variant = engines.get(path.get_file(), {})
	engine.start(sounds if sounds is Dictionary else {})
	_way = -1 if randf() < 0.6 else 1
	if id == &"freighter":
		var grow := randf_range(0.94, 1.1)
		_ship.scale = Vector2(-_way * grow, grow) / ART_PIXELS
		_length = _ship.texture.get_width() / ART_PIXELS * grow
		_speed = randf_range(FREIGHTER_SPEED.x, FREIGHTER_SPEED.y)
		_height = randf_range(36.0, 46.0)
		_ship.position = Vector2(_start_x(), _height)
		_craft.set_shader_parameter(&"behind", 0.0)
	else:
		_out = randf() < 0.4
		_way = 1 if _out else -1
		_ship.scale = Vector2(-_way, 1.0) / ART_PIXELS
		_duration = randf_range(PATROL_TIME.x, PATROL_TIME.y)
		_height = randf_range(-14.0, 22.0)
		_craft.set_shader_parameter(&"behind", 1.0)
		_step_patrol(0.0)


## 船整個關掉（減少動態）：飛到一半的那艘也不見。
func clear() -> void:
	if kind != &"":
		_done()
	shade = 0.0


func _start_x() -> float:
	return -_length * 0.5 - 6.0 if _way > 0 else 640.0 + _length * 0.5 + 6.0


## 船停下來或被關掉：畫面和引擎聲一起沒有。
func _done() -> void:
	kind = &""
	engine.hush()
	_ship.visible = false
	_beam.visible = false
	beam_power = 0.0
	wait = randf_range(every.x, every.y)


func _step_freighter(_delta: float) -> void:
	_ship.position = Vector2(_start_x() + _way * _speed * _time, _height + sin(_time * 0.35) * 1.2)
	var left := _ship.position.x - _length * 0.5 + 14.0
	var right := _ship.position.x + _length * 0.5 - 14.0
	var covered := clampf((minf(right, CRACK.y) - maxf(left, CRACK.x)) / (CRACK.y - CRACK.x), 0.0, 1.0)
	shade = smoothstep(0.0, 1.0, covered)
	# 引擎聲在船身中間：正對畫面中間最大，整艘出畫面前就淡完
	engine.follow(_ship.position.x, pow(cos(PI * 0.5 * clampf(absf(_ship.position.x - 320.0) / (300.0 + _length * 0.5), 0.0, 1.0)), 1.5))
	# 船頭快到裂縫時凜就抬頭了
	var nose := right if _way > 0 else left
	if not _told and (nose - CRACK.x + 70.0) * _way > 0.0 and (_way > 0 or nose < CRACK.y + 70.0):
		_told = true
		freighter_near.emit()
	if (_way > 0 and left > 660.0) or (_way < 0 and right < -20.0):
		_done()


## 從右上角進來、往裂縫飛、越飛越小，最後鑽進左邊那片樓後面；_out 時倒過來走。
func _step_patrol(_delta: float) -> void:
	var u := clampf(_time / _duration, 0.0, 1.0)
	var along := 1.0 - u if _out else u
	along = lerpf(along, smoothstep(0.0, 1.0, along), 0.35)
	var from := Vector2(712.0, 96.0 + _height)
	var bend := Vector2(470.0, 176.0 + _height)
	var to := Vector2(300.0, 190.0 + _height * 0.4)
	var where := from.lerp(bend, along).lerp(bend.lerp(to, along), along)
	where.y += sin(_time * 2.1) * 0.8
	var size := lerpf(0.86, 0.34, along)
	_ship.position = where
	_ship.scale = Vector2(-_way * size, size) / ART_PIXELS
	_ship.rotation = 0.05 * _way * (1.0 - along)
	engine.follow(where.x, smoothstep(0.0, 0.22, along) * pow(clampf((0.94 - along) / 0.72, 0.0, 1.0), 1.3))
	# 探照燈：先從右邊掃進來，經過凜，再往左；鑽進樓縫前關掉
	var lamp := where + Vector2(LAMP_AT.x * -_way, LAMP_AT.y) * size
	beam_power = smoothstep(0.06, 0.16, along) * smoothstep(0.86, 0.74, along)
	var sweep := smoothstep(0.1, 0.8, along)
	beam_x = lerpf(590.0, 246.0, sweep) + sin(_time * 1.3) * 7.0
	var foot := Vector2(beam_x, ROOF_Y)
	var side := (foot - lamp).orthogonal().normalized()
	_beam.visible = beam_power > 0.001
	_beam.polygon = PackedVector2Array([lamp + side * 1.4, lamp - side * 1.4, foot - Vector2(24.0, 0.0), foot + Vector2(24.0, 0.0)] if side.x > 0.0 else
			[lamp - side * 1.4, lamp + side * 1.4, foot - Vector2(24.0, 0.0), foot + Vector2(24.0, 0.0)])
	_lamp.set_shader_parameter(&"power", beam_power)
	if not _told and beam_power > 0.4 and absf(beam_x - rin_x) < 62.0:
		_told = true
		beam_near.emit()
	if u >= 1.0:
		_done()


## 航行燈：船頭紅、船尾白，各閃各的。座標是船的圖（像素，圖中心是原點）。
func _draw_lights() -> void:
	if kind == &"freighter":
		var red := pow(maxf(0.0, sin(_time * 2.4)), 14.0)
		var white := pow(maxf(0.0, sin(_time * 1.7 + 1.0)), 20.0)
		_lights.draw_circle(Vector2(-918, 38), 5.0, Color(0.85, 0.16, 0.12, 0.35 + 0.6 * red))
		_lights.draw_circle(Vector2(-918, 38), 17.0, Color(0.85, 0.16, 0.12, 0.14 * red))
		_lights.draw_circle(Vector2(930, -20), 4.0, Color(0.9, 0.92, 0.84, 0.25 + 0.7 * white))
		_lights.draw_circle(Vector2(930, -20), 16.0, Color(0.9, 0.92, 0.84, 0.14 * white))
	elif kind == &"patrol":
		var blink := 1.0 if fmod(_time, 0.62) < 0.1 else 0.0
		_lights.draw_circle(Vector2(146, -58), 4.0, Color(0.9, 0.2, 0.15, 0.3 + 0.7 * blink))
		_lights.draw_circle(Vector2(146, -58), 15.0, Color(0.9, 0.2, 0.15, 0.2 * blink))
