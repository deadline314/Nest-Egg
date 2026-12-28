extends "res://game/cutscene/film/names_shot.gd"
## 天光，鏡 5 後段：同一隻手轉開窗把，把窗往外推。窗簾被風吹起來，光進來。

const TURNS := 0.55
const OPENS := 1.55              ## 窗開；skylight.py 對著這個時間
const RESTS := 2.55
const WIDE := 0.92               ## 推開的角度
const HINGE := 125.0
const SASH := Vector2(693.0, 1024.0)
const HANDLE := Vector2(755.0, 492.0)
const EYES := 470.0
const FAR := 1900.0

var _sash: Texture2D
var _hand: Sprite2D
var _curtain: Sprite2D


func _init() -> void:
	fade_in = false
	fade_out = false


func _build() -> void:
	var sky := plate(world, "sky/cloud", Vector2(-420, -60))
	sky.modulate = Color(1.12, 1.10, 1.04)
	_sash = load_art("sky/pane_sash")
	sketch(world, _paint_sash)
	plate(world, "sky/pane_wall", Vector2(816, 0))
	glowing_sketch(world, _paint_light)
	_hand = plate(world, "sky/pane_hand", Vector2(731, 407), HANDLE)
	_curtain = plate(world, "sky/pane_curtain")
	tune(_curtain, {"nudge_count": 3, "nudge_at": [Vector4(170, 760, 190, 330), Vector4(190, 380, 150, 240), Vector4(150, 1000, 220, 240)]})


static func swing(t: float) -> float:
	var push := clampf((t - OPENS + 0.12) / (RESTS - OPENS + 0.12), 0.0, 1.0)
	return WIDE * (1.0 - pow(1.0 - push, 2.6)) - 0.02 * exp(-maxf(t - RESTS, 0.0) * 3.0) * sin(maxf(t - RESTS, 0.0) * 7.0)


## 窗扇上的一點推開之後在哪裡。
static func on_sash(at: Vector2, angle: float) -> Vector2:
	var size := deep(at.x - HINGE, angle)
	return Vector2(HINGE + (at.x - HINGE) * cos(angle) * size, EYES + (at.y - EYES) * size)


static func deep(across: float, angle: float) -> float:
	return FAR / (FAR + across * sin(angle))


func _show(t: float) -> void:
	aim(Vector2(lerpf(790.0, 760.0, smoothstep(0.8, seconds, t)), 500.0), lerpf(1.30, 1.22, smoothstep(0.0, seconds, t)))
	var angle := swing(t)
	_hand.position = on_sash(HANDLE, angle)
	_hand.scale = Vector2.ONE * deep(HANDLE.x - HINGE, angle)
	# 先壓下窗把，手腕跟著轉，再推
	_hand.rotation = -0.05 + 0.13 * smoothstep(TURNS, TURNS + 0.45, t) - 0.05 * smoothstep(OPENS, RESTS, t)
	var wind := smoothstep(OPENS + 0.05, OPENS + 0.7, t)
	var gust := sin(t * 3.1) * 0.35 + sin(t * 5.3 + 1.0) * 0.15
	tune(_curtain, {"nudge_by": [Vector2(52.0 + 46.0 * gust, -10.0) * wind, Vector2(20.0 + 26.0 * sin(t * 3.1 - 0.8), 0.0) * wind, Vector2(74.0 + 60.0 * sin(t * 3.1 + 0.5), -16.0) * wind]})


func _paint_sash(canvas: Node2D, t: float) -> void:
	var angle := swing(t)
	var shade := lerpf(1.0, 0.86, angle / WIDE)
	turned(canvas, _sash, func(at: Vector2) -> Vector2: return on_sash(at + Vector2(HINGE, 0.0), angle), Color(shade, shade, shade))


## 從窗縫進來的光：先一條，再整面牆亮起來。
func _paint_light(canvas: Node2D, t: float) -> void:
	var open := swing(t) / WIDE
	if open <= 0.0:
		return
	var edge := on_sash(Vector2(HINGE + SASH.x, 480.0), swing(t)).x
	glow(canvas, Vector2(lerpf(816.0, (edge + 816.0) * 0.5, open), 440.0), 260.0 + 620.0 * open, Color(1.0, 0.95, 0.82, 0.10 + 0.24 * open))
	# 牆上斜斜的一片光
	var reach := 900.0 * open
	var points := PackedVector2Array([Vector2(890, 120), Vector2(890 + reach, 330), Vector2(890 + reach, 1090), Vector2(890, 830)])
	canvas.draw_polygon(points, PackedColorArray([Color(1.0, 0.93, 0.76, 0.20 * open), Color(1.0, 0.93, 0.76, 0.0), Color(1.0, 0.93, 0.76, 0.0), Color(1.0, 0.93, 0.76, 0.20 * open)]))
