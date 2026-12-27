class_name LoadoutTray
extends Node2D
## 拆下來攤在墊布上的「身上的零件」（NE-614）：每一片照 data/ui/loadout_stage.json 的 mat 擺，各有自己的影子。

const UNLIT := 0.72

## 選到的位置；空的＝全部一樣亮。
var focus: StringName = &"":
	set(value):
		focus = value
		queue_redraw()
## 遊戲裡已經有的位置；還沒開放的零件不擺出來。
var shown: Array[StringName] = []:
	set(value):
		shown = value
		queue_redraw()
## 能力盒的燈，現在裝的能力的顏色；透明＝沒裝，不亮。
var lamp := Color.TRANSPARENT:
	set(value):
		lamp = value
		queue_redraw()
var _pieces: Array[Dictionary] = []
var _points: Dictionary[StringName, Vector2] = {}


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var mat: Dictionary = LoadoutStage.data().get("mat", {})
	for slot: String in mat:
		var line: Array = mat[slot]["line"]
		_points[StringName(slot)] = Vector2(line[0], line[1])
		for raw: Dictionary in mat[slot]["pieces"]:
			var art := load(raw["art"]) as Texture2D if ResourceLoader.exists(raw["art"]) else null
			if art == null:
				push_error("[LoadoutTray] data/ui/loadout_stage.json 的 mat.%s 讀不到 %s，這一片不畫" % [slot, raw["art"]])
				continue
			_pieces.append({"slot": StringName(slot), "art": art, "at": Vector2(raw["at"][0], raw["at"][1]),
					"size": art.get_size() * float(raw["wide"]) / art.get_width(), "turn": deg_to_rad(float(raw["turn"])),
					"lamp": raw.get("lamp", [])})


## 名字的線牽到哪裡。
func point(slot: StringName) -> Vector2:
	return _points.get(slot, LoadoutStage.MID)


static func has(slot: StringName) -> bool:
	return LoadoutStage.data().get("mat", {}).has(String(slot))


func _draw() -> void:
	for piece in _pieces:
		if not piece["slot"] in shown:
			continue
		var size: Vector2 = piece["size"]
		var rect := Rect2(-size * 0.5, size)
		for tap in MatShadow.taps():
			draw_set_transform(piece["at"] + Vector2(tap.x, tap.y), piece["turn"])
			draw_texture_rect(piece["art"], rect, false, MatShadow.ink(tap))
		draw_set_transform(piece["at"], piece["turn"])
		var light := 1.0 if focus == &"" or focus == piece["slot"] else UNLIT
		draw_texture_rect(piece["art"], rect, false, Color(light, light, light) * LoadoutGun.LAMP)
		if piece["lamp"].size() == 4 and lamp.a > 0.0:
			_draw_lamp(piece, light)


## 燈條亮起來：玻璃裡是能力的顏色，中間亮一線，邊上漏一點光。
func _draw_lamp(piece: Dictionary, light: float) -> void:
	var to: float = piece["size"].x / piece["art"].get_width()
	var spot: Array = piece["lamp"]
	var glass := Rect2(Vector2(spot[0], spot[1]) * to - piece["size"] * 0.5, Vector2(spot[2] - spot[0], spot[3] - spot[1]) * to)
	for spill in 3:
		draw_rect(glass.grow(1.2 * (spill + 1)), Color(lamp, 0.08 * light))
	draw_rect(glass, Color(lamp.darkened(0.35), 0.9 * light))
	draw_rect(glass.grow_individual(-1.5, -glass.size.y * 0.32, -1.5, -glass.size.y * 0.32), Color(lamp.lightened(0.15), 0.85 * light))
