class_name WatchdogEars
extends Node
## 看門狗的耳朵（NE-606 第二段）：感測器被扯掉之後牠看不到，只認最後聽到的那一聲。
## 跑步、重重落地、開槍、東西倒下來都算；蹲著走沒有聲音。聽到之後要做什麼由 Watchdog 決定。

## 腳步與落地要多大聲（和棘的第三段同一個標準）；其他聲響至少多大聲。
const STEP_LOUD := 0.6
const NOISE_LOUD := 0.4
## 記得多久。
const MEMORY := 4.0
const LANDING_LOUD := 0.8
const LAND_CHECK := 0.08

var active := false
var at := Vector2.INF
## 這一聲是牠的背後傳來的時候，耳朵先轉的方向（-1、0、1）。
var fresh := false

var _boss: Node2D
var _left := 0.0
var _landed_for := 1.0


func setup(boss: Node2D) -> void:
	_boss = boss
	EventBus.world_noise.connect(func(where: Vector2, loudness: float) -> void: hear(where, loudness, NOISE_LOUD))
	EventBus.footfall.connect(func(where: Vector2, loudness: float) -> void: hear(where, loudness, STEP_LOUD))


func hear(where: Vector2, loudness: float, enough := 0.0) -> void:
	if not active or loudness < enough:
		return
	at = where
	fresh = true
	_left = MEMORY


func forget() -> void:
	at = Vector2.INF
	fresh = false
	_left = 0.0


func has_clue() -> bool:
	return at.is_finite()


## 每個物理影格：忘記舊的，聽她落地。
func tick(delta: float, player: Player) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			forget()
	if player == null:
		return
	if not player.is_on_floor():
		_landed_for = 0.0
		return
	# 落地的那一下按著蹲就沒有聲音：過一小段再看她有沒有蹲。
	if _landed_for < LAND_CHECK and _landed_for + delta >= LAND_CHECK and not player.is_crouching:
		hear(player.global_position, LANDING_LOUD)
	_landed_for += delta
