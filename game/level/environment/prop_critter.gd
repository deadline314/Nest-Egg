class_name PropCritter
extends Area2D
## 擺設裡的動物（BG-113）：平常睡著，主角靠近就抬頭看，附近有大聲響（EventBus.world_noise：槍響、爆炸、東西碎掉）就縮進去，
## 安靜下來再探頭、最後睡回去。掛在 PropNode 底下（資料寫了 critter_range 的擺設才有）。
## 三個樣子是同一張畫布的三張圖：本體是睡著，<貼圖>_awake.png 是抬頭，<貼圖>_hide.png 是躲起來。
## 只換圖，不影響任何判定，也不會驚動敵人。靜止時不跑每影格更新；「減少動態」只停呼吸，反應照常（換圖不是晃動）。

enum Mood { SLEEP, ALERT, HIDE }

## 聽得到多遠、多大聲才會縮（和場景人物 NpcAwareness 同一個標準）。
const NOISE_RADIUS := NpcAwareness.NOISE_RADIUS
const NOISE_LOUDNESS := NpcAwareness.STARTLE_LOUDNESS
## 縮著多久才探頭；主角離開後還看多久才睡回去。
const HIDE_SECONDS := 4.0
const LOOK_SECONDS := 2.5

var mood := Mood.SLEEP

var _sprite: Sprite2D
var _faces: Dictionary[int, Texture2D] = {}
var _near := false
var _left := 0.0


## 掛到 prop 底下。sprite 是本體的圖；範圍或貼圖不對就記錄並回傳 null，擺設照常是睡著的樣子。
static func attach(prop: Node2D, sprite: Sprite2D, data: PropData) -> PropCritter:
	var problem := data.critter_problem()
	if not problem.is_empty():
		push_error("[PropCritter] %s 的動物反應有問題，只保留睡著的樣子：%s" % [data.id, problem])
		return null
	var critter := PropCritter.new()
	critter.name = "Critter"
	critter._sprite = sprite
	var pixels := Vector2i(data.size) * PropData.TEXTURE_SCALE
	critter._faces = {
		Mood.SLEEP: sprite.texture,
		Mood.ALERT: LitTextures.load_texture(data.critter_texture("awake"), pixels),
		Mood.HIDE: LitTextures.load_texture(data.critter_texture("hide"), pixels),
	}
	var shape := CircleShape2D.new()
	shape.radius = data.critter_range
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = data.size * 0.5
	critter.add_child(collision)
	prop.add_child(critter)
	return critter


func _init() -> void:
	collision_layer = 0
	collision_mask = Layers.PLAYER
	monitorable = false
	input_pickable = false


func _ready() -> void:
	set_process(false)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	EventBus.world_noise.connect(hear)


func _on_body_entered(_body: Node2D) -> void:
	_near = true
	if mood != Mood.HIDE:
		_show(Mood.ALERT)
		set_process(false)  # 人在旁邊就一直看著


func _on_body_exited(_body: Node2D) -> void:
	_near = false
	if mood == Mood.ALERT:
		_wait(LOOK_SECONDS)


func hear(world_position: Vector2, loudness: float) -> void:
	if loudness < NOISE_LOUDNESS or global_position.distance_to(world_position) > NOISE_RADIUS:
		return
	_show(Mood.HIDE)
	_wait(HIDE_SECONDS)


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	if mood == Mood.HIDE:
		_show(Mood.ALERT)
		if not _near:
			_wait(LOOK_SECONDS)
			return
	else:
		_show(Mood.SLEEP)
	set_process(false)


func _wait(seconds: float) -> void:
	_left = seconds
	set_process(true)


func _show(next: Mood) -> void:
	mood = next
	if is_instance_valid(_sprite):
		_sprite.texture = _faces[next]
