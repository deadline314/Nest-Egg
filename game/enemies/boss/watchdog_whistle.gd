class_name WatchdogWhistle
extends Node2D
## 守衛桌上的哨子（NE-606 的另一個結局）：牠睡著時拿得到。吹第一次牠會坐下等一會兒，之後再吹就不理了。
## 坐著的時候把旁邊的電源箱關掉，牠就睡著，隔牆照樣打開。哨子留在她身上。

const ITEM := &"ch1_dog_whistle"
const TABLE := &"dock_warehouse__guard_table"
const POWER_BOX := &"dock_warehouse__dog_power_box"
## 在桌面上的位置（桌子左上角起算的比例），圖的底邊貼著桌面。
const ON_TABLE := Vector2(0.62, 0.06)
const TAKE_TIME := 0.5
const CUT_TIME := 1.2
## 拿到之後提示顯示多久；之後不再提醒，還是可以吹。
const PROMPT_TIME := 5.0
const LOUD := 1.5
const SOUND := &"iron_whistle"
const ART := "res://art/props/watchdog/guard_whistle.png"
const SIZE := Vector2(12, 8)
const OVERHEARD := &"ch1_b_vault_guards_dog_asleep"
const OVERHEARD_AFTER := 3.0
const PROMPTS: Dictionary[String, Dictionary] = {
	"take": {"zh": "{interact} 拿起哨子", "ja": "{interact} 笛を取る", "en": "{interact} Take the whistle"},
	"blow": {"zh": "{interact} 吹哨子", "ja": "{interact} 笛を吹く", "en": "{interact} Blow the whistle"},
	"cut": {"zh": "{interact} 關掉電源", "ja": "{interact} 電源を切る", "en": "{interact} Turn off the power"},
}

var taken := false
var blown := false

var _boss: Watchdog
var _picture: Texture2D
var _take: BossHoldPoint
var _cut: BossHoldPoint
var _prompt: WorldPrompt
var _prompt_left := 0.0


## 場景裡沒有守衛桌或電源箱就回傳 false（空場地）。
func setup(boss: Watchdog) -> bool:
	_boss = boss
	var table := PropNode.find(get_tree(), TABLE)
	var box := PropNode.find(get_tree(), POWER_BOX)
	if table == null or box == null:
		return false
	z_index = WorldLayers.CHARACTERS_BOTTOM - 1
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture = LitTextures.load_texture(ART)
	global_position = table.global_position + table.data.size * ON_TABLE
	_take = _point(TAKE_TIME, _text("take"), Vector2(global_position.x, boss.anchor().y))
	_take.completed.connect(_on_taken)
	_cut = _point(CUT_TIME, _text("cut"), Vector2(box.global_position.x + box.data.size.x * 0.5, boss.anchor().y))
	_cut.completed.connect(func() -> void:
		Sfx.play(&"power_down", 0.0)
		_boss.shut_down()
		get_tree().create_timer(OVERHEARD_AFTER, false).timeout.connect(_overhear))
	_prompt = WorldPrompt.new()
	_prompt.text = _text("blow")
	_prompt.once = PROMPTS["blow"]["zh"]
	_prompt.voice = TextTraffic.Voice.KEY_MOVE
	_prompt.top_level = true
	_prompt.radius = 64.0
	_prompt.enabled = false
	add_child(_prompt)
	return true


## 後門裡面的守衛聊到牠：只有這條路聽得到。
func _overhear() -> void:
	Story.play(OVERHEARD)


func _text(id: String) -> String:
	return str(PROMPTS[id].get(Story.language, PROMPTS[id]["zh"]))


func _point(hold: float, prompt: String, at: Vector2) -> BossHoldPoint:
	var point := BossHoldPoint.new()
	point.setup(hold, prompt, "prop")
	point.top_level = true
	add_child(point)
	point.global_position = at
	return point


func restore(p_taken: bool, p_blown: bool) -> void:
	taken = p_taken
	blown = p_blown
	queue_redraw()


func _on_taken() -> void:
	taken = true
	_prompt_left = PROMPT_TIME
	StoryItems.acquire(ITEM)
	Sfx.play(&"pickup", -4.0)
	queue_redraw()


func _physics_process(delta: float) -> void:
	var over := _boss == null or not is_instance_valid(_boss) or _boss.is_dying() or _boss.is_spared()
	_set_open(_take, not over and not taken)
	_set_open(_cut, not over and _boss.is_sitting() and _boss.has_dock())
	var player := get_tree().get_first_node_in_group(&"player") as Player
	var can_blow := not over and taken and not blown and player != null and not player.is_dead()
	if can_blow and _prompt_left > 0.0:
		_prompt_left -= delta
		_prompt.global_position = player.global_position + Vector2(0.0, -40.0)
	_prompt.enabled = can_blow and _prompt_left > 0.0
	if can_blow and _prompt_left < PROMPT_TIME - 0.3 and Input.is_action_just_pressed(&"interact") and not GameplayLock.is_locked() \
			and Story.framing.interaction_prompt_target() == null:
		blown = true
		Sfx.play(SOUND, 0.0)
		EventBus.world_noise.emit(player.global_position, LOUD)
		_boss.sit()


func _set_open(point: BossHoldPoint, open: bool) -> void:
	if point.enabled != open and not (open and point.done):
		point.enabled = open


func _draw() -> void:
	if not taken and _picture != null:
		draw_texture_rect(_picture, Rect2(Vector2(-SIZE.x * 0.5, -SIZE.y), SIZE), false)
