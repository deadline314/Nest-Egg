extends FilmShot
## 洪水那一夜，鏡 8：三天後的早上，從她的位置看出去。剛睜開眼看不清楚，老K聽到聲音轉過頭，叫她先吃飯。

const SPEAKS := [[3.8, 5.9], [7.2, 8.9]]        ## 對著 flood.json 的字幕
const TURN := 2.6                              ## 轉頭的時間
const FOCUS := Vector2(960, 380)
const NECK := Vector2(876, 206)
const HIP := Vector2(800, 1080)
const EYE := Vector4(161, 121, 17, 8)           ## 眼皮（頭那張圖的座標）
const FAR_EYE := Vector4(214, 138, 14, 8)
const LIDS := Vector2(136, 104)                 ## 眼皮那張圖在頭上的位置
const CHIN := Vector4(180, 214, 40, 26)
const CURTAIN := Vector4(150, 330, 74, 250)
const LID := Vector4(552, 436, 74, 26)
const POT := Vector2(500, 446)
const SUN := Color(1.0, 0.90, 0.66)

var _world: Node2D
var _room: Sprite2D
var _man: Sprite2D
var _head: Sprite2D
var _lids: Sprite2D                             ## 閉上的眼皮，眨眼最深的那幾格才出現
var _table: Sprite2D
var _away: Texture2D
var _turned: Texture2D
var _open: Texture2D


func _build() -> void:
	_world = Node2D.new()
	add_child(_world)
	_room = plate(_world, "flood/kitchen", Vector2.ZERO, FOCUS)
	tune(_room, {"nudge_count": 2, "nudge_at": [CURTAIN, LID]})
	glowing_sketch(_world, _paint_steam)
	_table = plate(_world, "flood/kitchen_table", Vector2(930, 600), FOCUS)
	_man = plate(_world, "flood/kitchen_man", Vector2(570, 130), HIP)
	tune(_man, {"nudge_count": 2, "nudge_at": [Vector4(190, 230, 230, 240), Vector4(360, 660, 70, 130)]})
	_head = plate(_man, "flood/kitchen_away", Vector2(750, 0), NECK)
	_head.position = NECK - HIP
	tune(_head, {"nudge_count": 3, "nudge_at": [EYE, FAR_EYE, CHIN]})
	_lids = plate(_head, "flood/kitchen_lids", Vector2(750, 0) + LIDS, NECK)
	_lids.position = Vector2.ZERO
	_away = _head.texture
	_turned = load_art("flood/kitchen_turned")
	_open = load_art("flood/kitchen_talk")
	glowing_sketch(_world, _paint_sun)


func _show(t: float) -> void:
	var push := smoothstep(0.0, seconds, t)
	_world.scale = Vector2.ONE * lerpf(1.025, 1.075, push)
	_world.position = FRAME * 0.5 - Vector2(950, 484).lerp(Vector2(902, 450), push) * _world.scale
	_room.position = FOCUS + Vector2(4.0 - 8.0 * push, 0.0)
	_table.position = FOCUS + Vector2(-3.0 + 7.0 * push, 2.0 * push)
	_table.scale = Vector2.ONE * (1.0 + 0.008 * push)

	# 剛醒來，過一下才看得清楚。
	var bleary := 14.0 * smoothstep(2.0, 0.3, t)
	var day := Vector3(0.90, 0.88, 0.82)
	tune(_room, {"soft": bleary, "tint": day, "nudge_by": [Vector2(20.0 * curtain(t), 0.0), Vector2(0.0, -2.6 * absf(sin(t * 19.0)) * maxf(sin(t * 2.1), 0.0))]})
	tune(_table, {"soft": bleary, "tint": day})

	var breath := sin(t * 1.9)
	var around := smoothstep(TURN, TURN + 0.5, t)
	_man.position = HIP + Vector2(3.0 * around, 0.0)
	_man.rotation = 0.0035 * sin(t * 0.8) + 0.007 * around
	tune(_man, {"soft": bleary, "tint": day, "nudge_by": [Vector2(4.0 * around, -3.0 * breath), Vector2(3.0 * sin(t * 1.3) + 5.0 * around, 0.0)]})
	_turn_head(t, bleary, day, breath)


## 轉頭：先往前縮一下，中間最快的那一格換成轉過來的臉，再多轉一點點回來。
func _turn_head(t: float, bleary: float, day: Vector3, breath: float) -> void:
	const SWAP := 0.17
	var since := t - TURN
	var says := mouth(t)
	_head.texture = _away if since < SWAP else (_open if says > 0.45 else _turned)
	var squeeze := 0.0
	var lean := 0.0
	if since < SWAP:
		squeeze = smoothstep(0.0, SWAP, since)
		lean = 7.0 * squeeze
	else:
		squeeze = exp(-(since - SWAP) * 11.0) * cos((since - SWAP) * 13.0)
		lean = -9.0 * squeeze
	_head.scale = Vector2(1.0 - 0.09 * squeeze, 1.0 - 0.012 * absf(squeeze))
	_head.position = NECK - HIP + Vector2(lean, -2.2 * breath + 3.0 * absf(squeeze))
	_head.rotation = 0.012 * sin(t * 1.0) + 0.05 * smoothstep(6.7, 7.2, t) * smoothstep(9.6, 8.8, t) - 0.02 * says * 0.5
	var shut := maxf(blink(t, 3.2), maxf(blink(t, 6.4), blink(t, 9.5))) if since > SWAP else 0.0
	tune(_head, {"soft": bleary, "tint": day, "nudge_by": [Vector2(0.0, 7.0) * minf(shut, 0.5), Vector2(0.0, 6.0) * minf(shut, 0.5), Vector2(-0.5, 2.0) * says]})
	_lids.visible = shut > 0.5
	tune(_lids, {"soft": bleary, "tint": day})


## 窗簾被風帶起來多少（-1～1）；光跟著它一起擺。
static func curtain(t: float) -> float:
	return 0.65 * sin(t * 1.0) + 0.35 * sin(t * 1.9 + 0.8)


static func mouth(t: float) -> float:
	for span: Array in SPEAKS:
		if t >= span[0] and t <= span[1]:
			return absf(sin(t * 11.0 + 1.5 * sin(t * 3.7)))
	return 0.0


## 鍋子冒的熱氣：一團一團往上，越高越散。
func _paint_steam(canvas: Node2D, t: float) -> void:
	for i in 11:
		var turn := t * 0.23 + i / 11.0
		var age := fposmod(turn, 1.0)
		var side := pick(i + int(floorf(turn)) * 17, 5) - 0.5
		var at := POT + Vector2(side * 34.0 + 26.0 * sin(age * 5.0 + i) * age + 30.0 * age, -230.0 * age)
		glow(canvas, at, lerpf(16.0, 74.0, age), Color(1.0, 0.97, 0.88, 0.075 * sin(sqrt(age) * PI)))


## 窗戶照進來的光，和光裡慢慢飄的灰塵。
func _paint_sun(canvas: Node2D, t: float) -> void:
	var open := curtain(t)
	beam(canvas, Vector2(-120, 60), 0.42 + 0.018 * open, 1700.0, 0.20 + 0.03 * open, Color(SUN, 0.050 + 0.014 * open))
	beam(canvas, Vector2(-120, 300), 0.40 + 0.026 * open, 1500.0, 0.12 + 0.02 * open, Color(SUN, 0.034 + 0.011 * open))
	glow(canvas, Vector2(1240 + 36.0 * open, 470), 430.0 + 30.0 * open, Color(SUN, 0.030 + 0.010 * open))      # 照到對面木牆的那一塊
	for i in 34:
		var along := fposmod(pick(i, 21) + t * lerpf(0.006, 0.018, pick(i, 22)), 1.0)
		var at := Vector2(-60, 90).lerp(Vector2(1450, 780), along) + Vector2(24.0 * sin(t * 0.6 + i), (pick(i, 23) - 0.5) * 420.0 * (0.35 + along) + 16.0 * sin(t * 0.43 + i * 2.0))
		canvas.draw_circle(at, lerpf(0.9, 2.2, pick(i, 24)), Color(SUN, 0.16 * sin(along * PI) * (0.6 + 0.4 * sin(t * 1.4 + i))), true, -1.0, true)
