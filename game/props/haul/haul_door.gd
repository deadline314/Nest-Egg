class_name HaulDoor
extends Node2D
## 老鬼進出的門（NE-559）：平常關著；燈籠的光先從門縫漏出來，他出來時才整扇打開。只給他用，凜進不去。
## 門框與門板和地圖上其他的門同一組圖（DoorLooks）。原點是門檻中間。

const LOOK := "wood"
const SIZE := Vector2(40.0, 76.0)
const WORN := Color(0.72, 0.74, 0.78)
const LIGHT := Color(0.5, 0.26, 0.09)
const SWING := 5.0
const AJAR := 0.3

## 0 關著、AJAR 開一條縫、1 全開。
var goal := 0.0
var glow := 0.0:
	set(value):
		if not is_equal_approx(glow, value):
			glow = value
			queue_redraw()

var _open := 0.0
var _look := {}


func _ready() -> void:
	_look = DoorLooks.look(LOOK)
	z_index = WorldLayers.ENTITY_BEHIND - 1


func _process(delta: float) -> void:
	if is_equal_approx(_open, goal):
		return
	_open = move_toward(_open, goal, delta * SWING)
	queue_redraw()


func _draw() -> void:
	if _look.is_empty():
		return
	var area := Rect2(Vector2(-SIZE.x * 0.5, -SIZE.y), SIZE)
	var hole: Rect2 = _look["opening"]
	hole = Rect2(area.position + hole.position * SIZE, hole.size * SIZE)
	draw_texture_rect(_look["frame"], area, false, WORN)
	if _open > 0.0 and glow > 0.0:
		var lit := Color(LIGHT, 0.85 * glow)
		draw_polygon(PackedVector2Array([hole.position, Vector2(hole.end.x, hole.position.y), hole.end, Vector2(hole.position.x, hole.end.y)]),
			PackedColorArray([Color(lit, lit.a * 0.35), Color(lit, lit.a * 0.35), lit, lit]))
	draw_texture_rect(_look["leaf"], Rect2(hole.position, Vector2(hole.size.x * lerpf(1.0, 0.16, _open), hole.size.y)), false, WORN.darkened(_open * 0.35))
