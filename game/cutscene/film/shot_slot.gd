extends FilmShot
## 鏡 5-3：牆上的機器吐出一張收據。付款人那一欄是空的。他的手抖著把它撕下來。

const SLOT := Vector2(958, 512)      ## 紙從這裡出來（s5_slot 的開口中間偏下）
const PRINT := [0.35, 2.7]        ## 第幾秒開始印、印完
const FIT := 0.66
const GRAB := 4.75           ## 等廣播念完才伸手，不會擋到字幕
const PULL := 5.45

var _camera: Node2D
var _paper: Node2D
var _clip: Control
var _hand: Sprite2D


func _build() -> void:
	fade_in = false
	_camera = Node2D.new()
	add_child(_camera)
	plate(_camera, "opening/s5_slot")
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.position = SLOT - Vector2(400, 0)
	_clip.size = Vector2(800, 900)
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camera.add_child(_clip)
	_paper = Node2D.new()
	_paper.scale = Vector2.ONE * FIT
	_clip.add_child(_paper)
	_paper.add_child(ReceiptSlip.new())
	_hand = plate(_camera, "opening/s5_hand", Vector2.ZERO, Vector2(300, 370))   # 食指和中指尖
	tune(_hand, {"nudge_count": 1, "nudge_at": [Vector4(470, 400, 95, 190)]})


## 印表機一行一行走：每一行快快推一下再停。
static func printed(t: float) -> float:
	var along := clampf((t - PRINT[0]) / (PRINT[1] - PRINT[0]), 0.0, 1.0) * 9.0
	return (floorf(along) + smoothstep(0.0, 0.6, along - floorf(along))) / 9.0


func _show(t: float) -> void:
	var zoom := lerpf(1.18, 1.24, smoothstep(0.0, seconds, t))
	_camera.scale = Vector2.ONE * zoom
	_camera.position = (FRAME * 0.5 - Vector2(960, 640) * zoom).clamp(FRAME - FRAME * zoom, Vector2.ZERO)
	var full := ReceiptSlip.PAPER.y * FIT
	var pulled := smoothstep(PULL, PULL + 0.35, t)
	var shake := Vector2(3.2 * sin(t * 47.0), 2.6 * sin(t * 39.0 + 1.0))
	var held := smoothstep(GRAB - 0.05, GRAB + 0.1, t)
	_paper.position = Vector2(400.0, full * (printed(t) - 0.5) + 16.0 * pulled) + shake * held * 0.5 + Vector2(150.0, 700.0) * pulled * pulled
	_paper.rotation = 0.012 * sin(t * 2.2) * printed(t) + 0.12 * pulled
	_paper.modulate = Color(0.86, 0.93, 1.0)
	var reach := smoothstep(GRAB - 0.6, GRAB, t)
	_hand.position = Vector2(962.0, 850.0) + Vector2(460.0, 420.0) * (1.0 - reach) + shake + Vector2(150.0, 700.0) * pulled * pulled
	_hand.scale = Vector2.ONE * 0.72
	tune(_hand, {"tint": Vector3(0.62, 0.72, 0.84), "nudge_by": [Vector2(-30.0, 4.0) * held]})   # 拇指捏過來
