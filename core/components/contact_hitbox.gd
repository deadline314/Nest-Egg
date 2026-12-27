class_name ContactHitbox
extends Area2D

## 碰到能受傷的目標並送出這一下之後（無論有沒有被擋下來）。
signal struck(hurtbox: Hurtbox)

## 接觸傷害（敵人身體、尖刺、雷射柵欄）。
## 每個物理影格檢查重疊：目標無敵結束後若仍重疊，會再次受傷。

var team: Combat.Team = Combat.Team.ENEMY
var damage: int = 1
var source_id: StringName = &""
var knockback_force: float = 160.0
## 非零時使用固定擊退向量（x 會依目標方向翻轉），例如尖刺固定往上彈。
var knockback_override: Vector2 = Vector2.ZERO
var active: bool = true
## true＝格擋擋不住（例如水裡的電流，NE-400）。
var bypass_guard := false
## true＝這是環境機關造成的傷害（區域挑戰計數用，NE-410）。
var environmental := false
## 選用：回傳 true 的受擊框這一格不受傷（例如敵人還沒發現、蹲在門簾後的玩家，NE-426）。
var spares: Callable
## 同一個目標隔幾秒才再受傷一次；0＝只靠目標自己的無敵時間。敵人沒有無敵時間，留在範圍裡會每一格都扣血（NE-595）。
var repeat_every := 0.0
## 選用：碰到的人整個被撞飛（NE-610）。空的＝只有擊退。
var launch: LaunchData = null
## 選用：碰到之後沾在身上的狀態（NE-641；水裡的電會讓機器抖、冒煙、停住）。
var status: HitStatusData = null

var _shape: RectangleShape2D
var _shape_node: CollisionShape2D
var _clock := 0.0
var _next_hit := {}


func setup(p_team: Combat.Team, p_damage: int, p_source: StringName, size: Vector2, offset := Vector2.ZERO) -> void:
	team = p_team
	damage = p_damage
	source_id = p_source
	collision_layer = 0
	collision_mask = Combat.hurtbox_mask_against(team)
	monitorable = false
	monitoring = true
	_shape = RectangleShape2D.new()
	_shape.size = size
	_shape_node = CollisionShape2D.new()
	_shape_node.shape = _shape
	_shape_node.position = offset
	add_child(_shape_node)


## 改變碰撞範圍（例如火焰隨長度伸縮）。size 與 offset 都是這個節點的本地座標。
func resize(size: Vector2, offset := Vector2.ZERO) -> void:
	if _shape == null:
		return
	_shape.size = size
	_shape_node.position = offset


func _physics_process(delta: float) -> void:
	_clock += delta
	if not active or damage <= 0:
		return
	for area in get_overlapping_areas():
		var hurtbox := area as Hurtbox
		if hurtbox == null or hurtbox.team == team or not hurtbox.can_receive():
			continue
		if spares.is_valid() and spares.call(hurtbox):
			continue
		if repeat_every > 0.0:
			var target := hurtbox.health.get_instance_id()
			if _clock < float(_next_hit.get(target, 0.0)):
				continue
			_next_hit[target] = _clock + repeat_every
		var info := DamageInfo.create(damage, team, source_id)
		info.bypass_guard = bypass_guard
		info.environmental = environmental
		info.launch = launch
		info.status = status
		# 以碰撞形狀中心作為攻擊來源（而非節點原點／腳底），讓格擋方向判定準確。
		var origin := _origin_for(hurtbox)
		var side := signf(hurtbox.global_position.x - origin.x)
		if side == 0.0:
			side = 1.0
		if knockback_override != Vector2.ZERO:
			info.knockback = Vector2(knockback_override.x * side, knockback_override.y)
		else:
			info.knockback = Vector2(side * knockback_force, -knockback_force * 0.6)
		info.origin = origin
		info.attacker = weakref(get_parent())
		hurtbox.receive(info)
		struck.emit(hurtbox)


## 攻擊來源（世界座標）。子類別有多個形狀時覆寫，回傳離目標最近的那個。
func _origin_for(_hurtbox: Hurtbox) -> Vector2:
	return _shape_node.global_position
