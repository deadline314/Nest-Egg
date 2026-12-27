extends FilmShot
## 上屋頂，鏡 4：襪子放回她手心，她的拇指壓住。同一隻手再伸到她另一邊手上，把鑰匙拿回來。

const LAID := 1.2               ## 襪子放到她手裡；roof.py 對著這幾個時間
const LETS_GO := 1.75
const TOUCH := 3.75             ## 捏到鑰匙圈
const LIFT := 4.2
const SOCK := Vector2(905, 402)      ## 捏著襪口的地方
const RING := Vector2(1262, 501)     ## 鑰匙圈的上緣
const PINCH := Vector2(1682, 446)    ## 手那張圖裡，兩指捏住的那一點
const THUMB_ROOT := Vector2(1420, 350)
const HERS := Vector2(815, 520)      ## 她拇指的根部

var _world: Node2D
var _lap: Sprite2D
var _sock: Sprite2D
var _hers: Sprite2D
var _hand: Sprite2D
var _thumb: Sprite2D
var _keys: Sprite2D


func _build() -> void:
	fade_in = false
	_world = Node2D.new()
	add_child(_world)
	_lap = plate(_world, "roof/lap")
	tune(_lap, {"nudge_count": 4, "nudge_at": [Vector4(1000, 120, 420, 260), Vector4(1210, 640, 80, 80), Vector4(1370, 520, 60, 90), Vector4(1060, 690, 90, 80)]})
	sketch(_world, _paint_shadow)
	_hand = plate(_world, "roof/hand_back", Vector2.ZERO, PINCH)
	_sock = plate(_world, "roof/sock", Vector2(860, 350), Vector2(975, 392))
	tune(_sock, {"nudge_count": 3, "nudge_at": [Vector4(170, 640, 240, 170), Vector4(250, 380, 180, 160), Vector4(110, 200, 90, 110)]})
	_hers = plate(_world, "roof/mum_thumb", Vector2(760, 440), HERS)
	_keys = plate(_world, "roof/keys", Vector2(1160, 480), RING)
	_thumb = plate(_world, "roof/hand_thumb", Vector2(1390, 270), THUMB_ROOT)


func _show(t: float) -> void:
	_world.scale = Vector2.ONE * 1.03
	_world.position = Vector2(-29, -16) + Vector2(1.4 * sin(t * 0.7), 1.2 * sin(t * 0.9))
	var down := smoothstep(-0.7, LAID, t)
	var hang := Vector2(-40.0, -230.0) * (1.0 - down)
	var draws := smoothstep(LETS_GO + 0.5, LETS_GO + 1.9, t)          # 放手以後，她把襪子往自己收一點
	var settle := smoothstep(LETS_GO - 0.05, LETS_GO + 0.3, t)
	var feel := sin(t * 2.4) * smoothstep(LETS_GO + 0.6, LETS_GO + 1.2, t)          # 拇指在補好的地方摸過去
	_sock.position = SOCK + hang + Vector2(-6.0, 7.0) * draws + Vector2(0.0, 5.0) * settle
	_sock.rotation = 0.05 * (1.0 - down) * sin(t * 3.6 + 0.5) + 0.025 * draws
	var swing := (1.0 - down) * 20.0 * sin(t * 3.6 - 0.5)
	tune(_sock, {"nudge_by": [Vector2(swing, 0.0), Vector2(swing * 0.4, 0.0), Vector2(1.5, 2.5) * feel + Vector2(5.0, 3.0) * smoothstep(LAID, LAID + 0.4, t)]})
	_hers.rotation = 0.055 * smoothstep(LAID - 0.1, LAID + 0.45, t) + 0.016 * feel
	_hers.position = HERS + Vector2(3.0, 3.0) * feel + Vector2(-3.0, 3.0) * draws
	_reach(t, hang)
	var closes := smoothstep(LIFT + 0.2, LIFT + 1.4, t)                # 鑰匙拿走，她那隻手輕輕合起來一點
	var breath := sin(t * 1.6)
	tune(_lap, {"nudge_by": [Vector2(0.0, -4.5) * breath, Vector2(-3.0, -11.0) * closes, Vector2(-8.0, 2.0) * closes, Vector2(-7.0, -5.0) * smoothstep(LAID, LAID + 0.6, t)]})


## 他的手：放下襪子、鬆開、抬起來越過去、捏住鑰匙圈、提走。
func _reach(t: float, hang: Vector2) -> void:
	var off := smoothstep(LETS_GO + 0.05, LETS_GO + 0.95, t)
	var over := smoothstep(LETS_GO + 0.55, TOUCH, t)
	var lift := smoothstep(LIFT, seconds + 0.7, t)
	var at := (SOCK + hang).lerp(Vector2(845, 262), off)
	at = at.lerp(RING, over) + Vector2(0.0, -46.0 * sin(PI * over))
	at += Vector2(-250.0, -440.0) * lift
	var angle := lerpf(0.86, 0.56, over) + 0.06 * lift
	var opened := smoothstep(LETS_GO - 0.12, LETS_GO + 0.16, t) * smoothstep(TOUCH + 0.22, TOUCH - 0.02, t)
	_hand.position = at
	_hand.rotation = angle
	_thumb.position = at + (THUMB_ROOT - PINCH).rotated(angle)
	_thumb.rotation = angle - 0.13 * opened
	# 捏著襪子時食指在襪子後面；手離開襪子以後，整隻手從上面越過去。
	var behind := t < LETS_GO + 0.42
	_world.move_child(_hand, _sock.get_index() - (1 if _hand.get_index() < _sock.get_index() else 0) if behind else _keys.get_index() - (1 if _hand.get_index() < _keys.get_index() else 0))
	var free := smoothstep(LIFT, LIFT + 0.4, t)
	_keys.position = RING + Vector2(-250.0, -440.0) * lift + Vector2(0.0, 1.5 * smoothstep(TOUCH, TOUCH + 0.2, t) * (1.0 - free))
	_keys.rotation = 0.05 * free + 0.17 * free * sin((t - LIFT) * 6.5) * exp(-maxf(t - LIFT, 0.0) * 0.45)


## 襪子和手底下淡淡的影子，東西才不像浮著。
func _paint_shadow(canvas: Node2D, t: float) -> void:
	var down := smoothstep(-0.7, LAID, t)
	canvas.draw_set_transform(Vector2(985, 880) + Vector2(-30, 40) * (1.0 - down), 0.35, Vector2(0.62, 1.0))
	glow(canvas, Vector2.ZERO, 330.0, Color(0.01, 0.01, 0.005, 0.55 * down))
	canvas.draw_set_transform(Vector2.ZERO)
	var over := smoothstep(LETS_GO + 0.8, TOUCH, t) * (1.0 - smoothstep(LIFT, LIFT + 1.0, t))
	glow(canvas, Vector2(1090, 560), 300.0, Color(0.01, 0.01, 0.005, 0.45 * over))
