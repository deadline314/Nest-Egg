class_name ThornDisconnect
extends Node2D
## 護欄外的斷線箱與它的鑰匙（NE-560 第 5 步）：鑰匙從棘腰上掉下來後，走過去就撿起；有鑰匙才按得了箱子，
## 按住一段時間斷開他的復原連線。這裡只回報「斷開了」，怎麼結束由 ThornBoss 決定；撿到鑰匙不存檔。

signal opened

const PICK_REACH := Vector2(16.0, 26.0)
const BOX_REACH := Vector2(26.0, 44.0)
const TEXTS := {
	"open": {"zh": "{interact} 按住：斷開棘的復原連線", "en": "{interact} Hold: cut Thorn's revival link", "ja": "{interact} 長押し：棘の復元接続を切る"},
	"on_belt": {"zh": "斷線箱上了鎖，鑰匙掛在守衛長的腰上。", "en": "The cut-off box is locked. The keys hang from the guard captain's belt.", "ja": "切断箱には鍵がかかっている。鍵は守衛長の腰にある。"},
	"on_roof": {"zh": "斷線箱上了鎖，鑰匙掉在屋頂上。", "en": "The cut-off box is locked. The keys fell somewhere on the roof.", "ja": "切断箱には鍵がかかっている。鍵は屋上に落ちている。"},
	"picked": {"zh": "斷線箱的鑰匙", "en": "Keys to the cut-off box", "ja": "切断箱の鍵"},
}

var has_key := false
var box: BossHoldPoint

var _boss: ThornBoss
var _locked: WorldPrompt
var _knocked := false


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
	global_position = Vector2(place.to_global(place.data.size * 0.5).x, _boss.spawn_floor())
	box = BossHoldPoint.new()
	box.setup(float(hooks.get("box_hold", 1.5)), _text("open"), "prop")
	box.reach = BOX_REACH
	box.completed.connect(func() -> void: opened.emit())
	add_child(box)
	_locked = WorldPrompt.new()
	_locked.text = _text("on_belt")
	_locked.radius = 64.0
	_locked.reach_check = _at_box
	_locked.offset = Vector2(0.0, -BOX_REACH.y - 10.0)
	add_child(_locked)
	return true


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
	_locked.text = _text("on_roof")
	var offset := player.global_position - at
	if absf(offset.x) > PICK_REACH.x or absf(offset.y) > PICK_REACH.y:
		return
	has_key = true
	_boss.take_keys()
	_locked.enabled = false
	box.enabled = true
	Sfx.play(&"rattle", -1.0, 0.0, 1, 1.3)
	EventBus.pickup_notice_requested.emit(_text("picked"))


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
