extends "res://game/enemies/slasher.gd"
## 收帳人·督察（第一章街道與金庫的小頭目，NE-561）：遠的時候跟打手一樣撲斬；玩家貼在他身邊時多一招打手沒有的「揪領子」。
## 揪領子：站定、後仰、前手張開舉到肩高（預兆 grab_telegraph 秒，腳前地上亮出一小段弧形範圍，鑰匙串一響），
##         接著往前一抓；抓到就把人拖到面前，再一把推開（grab_damage，格擋擋不住）。
## 應對（和撲斬不同）：往後退出那段範圍、衝刺穿過或拉開（衝刺無敵抓不到）、預兆中打他的頭打斷；格擋與原地跳都沒用。
## 抓空會有一段收招硬直，是輸出的空檔。
## 數值在 EnemyData.behavior_params：grab_range 多近才會出這招、grab_reach 前手抓多遠、grab_height 抓得到多高、
## grab_telegraph 預兆秒數、grab_damage、grab_cooldown、grab_pull_speed 拖過來的速度、grab_hold 最長拖幾秒、
## grab_shove 推開的力道 [水平, 垂直]、grab_source 死因（敗北卡）。

const DEFAULTS := {
	"grab_range": 52.0, "grab_reach": 46.0, "grab_height": 64.0, "grab_telegraph": 0.7, "grab_damage": 2,
	"grab_cooldown": 2.2, "grab_pull_speed": 240.0, "grab_hold": 0.4, "grab_shove": [260.0, -120.0],
	"grab_source": "ch1_inspector_grab",
}
## 抓的判定只開這麼久；抓的瞬間往前跨一小步。
const GRAB_ACTIVE := 0.14
const GRAB_STEP := 90.0
## 拖到這麼近就推開。
const HOLD_CLOSE := 24.0
const SHOVE_TIME := 0.22
## 預兆最後這段比例不再轉向。
const GRAB_LOCK := 0.6
## 被打到失衡之後：站穩這麼久就還手，不再等整段收招與冷卻。
const RETORT_TIME := 0.25

var _grab_cooldown := 0.0
var _held: Player
## 要推開的人：離開 grab_hold 時會先放手（_release），推開那一下另外記著。
var _shove_target: Player
## 這次收招是被打退的，不是自己出完招。
var _retort := false


func _setup_states() -> void:
	super._setup_states()
	fsm.add(&"grab_windup", _grab_windup_tick, _grab_windup_enter)
	fsm.add(&"grab", _grab_tick, _grab_enter)
	fsm.add(&"grab_hold", _grab_hold_tick, Callable(), _release)
	fsm.add(&"shove", _shove_tick, _shove_enter)


func _param(key: String) -> Variant:
	return data.behavior_params.get(key, DEFAULTS[key])


func _exit_tree() -> void:
	_release()
	super._exit_tree()


func _on_stunned() -> void:
	_retort = true
	_cooldown = 0.0
	_grab_cooldown = 0.0
	if fsm.is_in(&"grab_windup") or fsm.is_in(&"grab") or fsm.is_in(&"grab_hold"):
		_release()
		fsm.transition(&"recover")
		return
	super._on_stunned()


## 揪領子的冷卻一直算，不因為他正在挨打或收招就停下來。
func _physics_process(delta: float) -> void:
	_grab_cooldown = maxf(0.0, _grab_cooldown - delta)
	super._physics_process(delta)


func _recover_tick(delta: float) -> void:
	if _retort and fsm.time_in_state >= RETORT_TIME:
		_face_target()
		fsm.transition(&"patrol")
		return
	super._recover_tick(delta)


func _patrol_tick(delta: float) -> void:
	_retort = false
	if _grab_cooldown <= 0.0 and _target_in_grab_range() and _token_free():
		fsm.transition(&"grab_windup")
		return
	super._patrol_tick(delta)


func _target_in_grab_range() -> bool:
	var target := _target()
	if target == null:
		return false
	var offset := target.global_position - global_position
	return absf(offset.x) <= float(_param("grab_range")) and absf(offset.y) < 24.0


## 預兆中頭部中彈就縮手，這招取消（高韌性的他平常不會被子彈打退）。
func _on_damaged(info: DamageInfo) -> void:
	super._on_damaged(info)
	if fsm.is_in(&"grab_windup") and info.part == &"head" and not is_dying():
		Fx.sparks(_center() + Vector2(0, -data.body_size.y * 0.3), Palette.WARNING, 6, 120.0, 0.2, Vector2(-facing, -0.6))
		fsm.transition(&"recover")


func _grab_windup_enter() -> void:
	velocity.x = 0.0
	_face_target()
	_start_telegraph(float(_param("grab_telegraph")))
	Sfx.play(&"rattle", -4.0, 0.1)


func _grab_windup_tick(_delta: float) -> void:
	velocity.x = 0.0
	if fsm.time_in_state < float(_param("grab_telegraph")) * GRAB_LOCK:
		_face_target()
	if not is_telegraphing():
		fsm.transition(&"grab")


func _grab_enter() -> void:
	velocity.x = facing * GRAB_STEP
	Sfx.play(&"melee_swing", -4.0, 0.1)


func _grab_tick(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
	var player := _player_in_grab()
	if player != null:
		_held = player
		player.begin_pull(self, float(_param("grab_pull_speed")), float(_param("grab_hold")))
		Sfx.play(&"melee_hit", -2.0)
		fsm.transition(&"grab_hold")
		return
	if fsm.time_in_state >= GRAB_ACTIVE:
		_cooldown = _scaled_cooldown(data.attack_cooldown)
		_grab_cooldown = float(_param("grab_cooldown"))
		fsm.transition(&"recover")


## 前手抓得到的玩家：在前方 grab_reach、離腳底 grab_height 以內，而且這一下能受傷（衝刺無敵就抓不到）。
func _player_in_grab() -> Player:
	var player := _target() as Player
	if player == null or player.is_dead() or not player.hurtbox.can_receive(_grab_info(player)):
		return null
	var dx := (player.global_position.x - global_position.x) * facing
	var lift := global_position.y - player.global_position.y
	if dx < -4.0 or dx > data.body_size.x * 0.5 + float(_param("grab_reach")) or lift > float(_param("grab_height")) or lift < -16.0:
		return null
	return player


func _grab_info(player: Node2D) -> DamageInfo:
	var shove: Array = _param("grab_shove")
	var side := signf(player.global_position.x - global_position.x)
	var info := DamageInfo.create(int(_param("grab_damage")), Combat.Team.ENEMY, StringName(str(_param("grab_source"))),
			Vector2((side if side != 0.0 else float(facing)) * float(shove[0]), float(shove[1])))
	info.bypass_guard = true
	info.origin = _center()
	info.attacker = weakref(self)
	return info


func _grab_hold_tick(_delta: float) -> void:
	velocity.x = 0.0
	if _held == null or not is_instance_valid(_held) or _held.is_dead():
		_release()
		fsm.transition(&"recover")
		return
	# 衝刺掙脫（拉扯被解除）就放手。
	if not _held.is_pulled() and absf(_held.global_position.x - global_position.x) > HOLD_CLOSE:
		_release()
		fsm.transition(&"recover")
		return
	if absf(_held.global_position.x - global_position.x) <= HOLD_CLOSE or not _held.is_pulled():
		_shove_target = _held
		fsm.transition(&"shove")


func _shove_enter() -> void:
	var player := _shove_target
	_shove_target = null
	velocity.x = 0.0
	if player != null and is_instance_valid(player) and not player.is_dead():
		player.hurtbox.receive(_grab_info(player))
		Fx.impact(player.global_position + Vector2(0, -22), Vector2(facing, -0.3), Palette.DANGER, 8)
		Sfx.play(&"melee_hit_heavy", -2.0)
		Feel.shake_strength(3.0, 0.18)
	_cooldown = _scaled_cooldown(data.attack_cooldown)
	_grab_cooldown = float(_param("grab_cooldown"))


func _shove_tick(_delta: float) -> void:
	velocity.x = 0.0
	if fsm.time_in_state >= SHOVE_TIME:
		fsm.transition(&"recover")


func _release() -> void:
	if _held != null and is_instance_valid(_held):
		_held.end_pull()
	_held = null


## 揪領子的預兆：腳前地上一段弧形（抓得到的範圍），越接近出手越亮；張開的前手亮一圈。
func _show_telegraph() -> void:
	super._show_telegraph()
	if not fsm.is_in(&"grab_windup"):
		return
	# 要抓人：手上的電擊爪亮起來，腳前會被抓到的地面先震起塵土。
	var t := clampf(fsm.time_in_state / maxf(0.01, float(_param("grab_telegraph"))), 0.0, 1.0)
	var near := data.body_size.x * 0.5
	telegraph_fx().ground(global_position + Vector2(facing * near, 0), global_position + Vector2(facing * (near + float(_param("grab_reach"))), 0), 0.25 + 0.75 * t, Palette.WARNING)
	var hand := anchor_node(&"hand_front")
	if hand != null:
		telegraph_fx().charge(hand.global_position, t, Palette.CYAN, 9.0)
		telegraph_fx().arc(hand.global_position + Vector2(-5, -5), hand.global_position + Vector2(6, 4), t, Palette.CYAN, 6.0)
