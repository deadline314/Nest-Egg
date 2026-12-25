class_name HudYield
extends RefCounted
## 有人走到數字後面時，那一塊變淡（NE-670）。比的是畫面上實際的位置，鏡頭怎麼動都準。
## 進去要碰到那一塊，出來要離開一段距離，而且至少淡一小段時間：在邊緣來回走也不會一直閃。
## 敵人名單隔一陣子才重抓，每影格只比矩形，不配置記憶體。

const FADED := 0.3
## 紅色警示（快沒血、快沒子彈、頭目快死）最多淡到這裡。
const FADED_WARNING := 0.65
const LEAVE_MARGIN := 14.0
const HOLD := 0.35
const FADE_SPEED := 5.0
const ROSTER_SECONDS := 0.25
## 立繪比碰撞框寬，手和槍會伸出去。
const REACH := 8.0


## 一塊會讓位的數字。
class Zone:
	var rect := Rect2()
	var warning := false
	var alpha := 1.0
	var covered := false
	var _hold := 0.0

	func update(delta: float, touched: bool, near: bool) -> void:
		if touched:
			covered = true
			_hold = HOLD
		elif covered and not near:
			_hold -= delta
			covered = _hold > 0.0
		var target := 1.0 if not covered else FADED_WARNING if warning else FADED
		alpha = target if Settings.get_reduce_ui_motion() else move_toward(alpha, target, delta * FADE_SPEED)


var vitals := Zone.new()
var weapon := Zone.new()
var boss := Zone.new()
var _zones: Array[Zone] = [vitals, weapon, boss]
var _enemies: Array[Enemy] = []
var _roster_left := 0.0


func update(delta: float, player: Player, canvas: Transform2D) -> void:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	_roster_left -= delta
	if _roster_left <= 0.0:
		_roster_left = ROSTER_SECONDS
		_enemies.clear()
		for node in player.get_tree().get_nodes_in_group(&"enemies"):
			if node is Enemy:
				_enemies.append(node)
	var hero := Rect2() if player.is_dead() else _on_screen(player.global_position, Player.BODY_SIZE, canvas)
	for zone in _zones:
		var touched := false
		var near := false
		if zone.rect.has_area():
			var wide := zone.rect.grow(LEAVE_MARGIN)
			touched = zone.rect.intersects(hero)
			near = wide.intersects(hero)
			for enemy in _enemies:
				if touched:
					break
				if is_instance_valid(enemy) and enemy.is_engaged():
					var body := _on_screen(enemy.global_position, enemy.data.body_size, canvas)
					touched = zone.rect.intersects(body)
					near = near or wide.intersects(body)
		zone.update(delta, touched, near)


## 腳底在 feet、大小 body 的人在畫面上的範圍。
static func _on_screen(feet: Vector2, body: Vector2, canvas: Transform2D) -> Rect2:
	return canvas * Rect2(feet - Vector2(body.x * 0.5 + REACH, body.y), Vector2(body.x + REACH * 2.0, body.y))
