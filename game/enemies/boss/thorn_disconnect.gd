class_name ThornDisconnect
extends Node2D
## 護欄外的斷線箱與它的鑰匙（NE-560 第 5 步）：鑰匙從棘腰上掉下來後，走過去就撿起；有鑰匙才按得了箱子，
## 按住一段時間拉下一個開關，全部拉下就斷開他的復原連線。這裡只回報「斷開了」，怎麼結束由 ThornBoss 決定；撿到鑰匙不存檔。

signal opened

const PICK_REACH := Vector2(16.0, 26.0)
const LAMP := Color(1.0, 0.72, 0.36)
const BOX_REACH := Vector2(26.0, 44.0)
const TEXTS := {
	"open": {"zh": "{interact} 打開斷線箱", "en": "{interact} Open the disconnect box", "ja": "{interact} 切断箱を開ける"},
	"shut": {"zh": "斷線箱上了鎖。", "en": "The disconnect box is locked.", "ja": "切断箱には鍵がかかっている。"},
}

var has_key := false
var box: BossHoldPoint

var _boss: ThornBoss
var _place: PropNode
var _locked: WorldPrompt
## 屋頂停電了：箱子不再冒火花，手伸得進去。
var _dead := false
## 箱子裡有幾個開關、拉下幾個了：拉下的不會彈回去，所以可以先讓開再回來。
var levers := 3
var pulled := 0
var _lamps: Node2D


func _init() -> void:
	name = "Disconnect"
	top_level = true


## 找不到箱子就記錯誤：這一場照打，只是少了不打到底的那條路。
func setup(boss: ThornBoss, hooks: Dictionary) -> bool:
	_boss = boss
	var prop_id := StringName(str(hooks.get("box_prop", "")))
	var place: PropNode = null
	for node: Node in get_tree().get_nodes_in_group(PropNode.GROUP):
		if (node as PropNode).data != null and (node as PropNode).data.id == prop_id:
			place = node
	if place == null:
		push_warning("[ThornDisconnect] 這裡沒有 data/bosses/%s.json 的 hooks.box_prop「%s」，不能用斷線結束這一場" % [boss.data.id, prop_id])  # 試招用的空場地
		return false
	_place = place
	global_position = Vector2(place.to_global(place.data.size * 0.5).x, _boss.spawn_floor())
	box = BossHoldPoint.new()
	box.setup(float(hooks.get("box_hold", 1.5)), _text("open"), "prop")
	box.reach = BOX_REACH
	box.completed.connect(_on_held)
	add_child(box)
	var count: Variant = hooks.get("box_levers", levers)
	levers = clampi(int(count), 1, 6) if count is float or count is int else levers
	_lamps = Node2D.new()
	LightKit.mark_emissive(_lamps)
	_lamps.position = Vector2(0.0, -place.data.size.y - 5.0)
	_lamps.draw.connect(_draw_lamps)
	add_child(_lamps)
	_locked = WorldPrompt.new()
	_locked.text = _text("shut")
	_locked.radius = 64.0
	_locked.reach_check = _at_box
	_locked.offset = Vector2(0.0, -BOX_REACH.y - 10.0)
	add_child(_locked)
	return true


func set_dead(dead: bool) -> void:
	_dead = dead
	if is_instance_valid(_place):
		_place.supply = 0.0 if dead else 1.0
	_lamps.queue_redraw()


## 箱蓋上一個開關一盞小燈，拉下就滅；停電之後，這是屋頂那一頭唯一亮著的東西。
func _draw_lamps() -> void:
	for i in levers:
		var at := Vector2((i - (levers - 1) * 0.5) * 6.0, 0.0)
		_lamps.draw_circle(at, 2.1, Color(0.05, 0.06, 0.08))
		_lamps.draw_circle(at, 1.3, LightKit.glow(LAMP, 1.35) if _dead and i >= pulled else Color(0.2, 0.17, 0.14))


## 屋頂還有電的時候箱子裡都是火花，手伸進去只會被電開。
func _on_held() -> void:
	if _dead:
		pulled += 1
		Sfx.play(&"latch_bolt", 1.0, 0.0, 1, 0.7)
		Feel.shake_strength(1.6, 0.1)
		_lamps.queue_redraw()
		if pulled >= levers:
			opened.emit()
			return
	box.done = false
	box.enabled = true
	if _dead:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Player
	Fx.lightning(global_position + Vector2(0.0, -24.0), ThornStorm.BOLT_COLOR, 6, 34.0, 0.25)
	Sfx.play(&"arc_discharge", 0.0, 0.03, 2)
	Feel.shake_strength(3.0, 0.15)
	if player != null:
		player.hurtbox.receive(DamageInfo.create(1, Combat.Team.ENEMY, ThornWater.SOURCE, Vector2(-160.0, -60.0)))


## 這一場結束：箱子不再出提示。
func close() -> void:
	if box != null:
		box.enabled = false
		_locked.enabled = false


func _physics_process(_delta: float) -> void:
	if box == null or not _boss.is_fighting():
		return
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player == null or player.is_dead():
		return
	if not has_key:
		_look_for_keys(player)
	if _dead and box.progress() > 0.0:
		_boss.dark.hear_dull(player.global_position.x)  # 拉開關的聲音他聽得到
	if has_key or not _at_box() or GameplayLock.is_locked():
		return
	# 沒有鑰匙：鎖打不開，箱門響一聲，提示晃一下。
	if Input.is_action_just_pressed(&"interact"):
		Sfx.play(&"latch_bolt", -6.0, 0.0, 1, 0.8)
		_locked.reject()


func _look_for_keys(player: Player) -> void:
	var at := _boss.dropped_keys()
	if at == Vector2.INF:
		return
	var offset := player.global_position - at
	if absf(offset.x) > PICK_REACH.x or absf(offset.y) > PICK_REACH.y:
		return
	has_key = true
	_boss.take_keys()
	_locked.enabled = false
	box.enabled = true
	Sfx.play(&"rattle", -1.0, 0.0, 1, 1.3)


func _at_box() -> bool:
	var player := get_tree().get_first_node_in_group(&"player") as Player if is_inside_tree() else null
	if player == null:
		return false
	var offset := player.global_position - global_position
	return absf(offset.x) <= BOX_REACH.x and absf(offset.y) <= BOX_REACH.y


static func _text(key: String) -> String:
	var copy: Dictionary = TEXTS[key]
	var translations: Dictionary[String, String] = {"en": copy["en"], "ja": copy["ja"]}
	return StoryLocale.optional_text(translations, Story.language, copy["zh"])
