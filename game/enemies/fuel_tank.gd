class_name FuelTank
extends Node2D
## 敵人背後的燃料罐（火焰兵）：有自己的生命與受擊範圍（貼著罐子的輪廓），被打中夠多次就爆炸。
## 子彈和刀要從背後來才打得到；從正面來的，只有先穿過身體的子彈算。爆炸不分方向。
## 爆炸同時傷害敵人（含背著它的火焰兵與旁邊的燃料罐、油桶）與玩家，規格取自 ProjectileSpec：
## explosion_radius = 半徑，explosion_damage = 對敵人的傷害，damage = 對玩家的傷害，source_id = 敗北圖鑑死因。
## 原點在罐子中心；由持有者每影格呼叫 follow() 擺到背後（面向相反側）。

signal exploded(tank: FuelTank)

const SIZE := Vector2(10, 24)
## 罐身是一條兩頭圓的管子：中心到兩頭圓心多遠、多粗；REACH 是子彈開始細算的範圍。
const HALF_LENGTH := 8.4
const HALF_WIDTH := 4.5
const REACH := Rect2(-22.0, -18.0, 44.0, 36.0)
const FLASH_TIME := 0.1
const EXPLOSION_DELAY := 0.1
## 罐子往背上靠、跟著前傾的身體斜一點。
const TOWARD_BACK := 9.0
const LEAN := 0.16

var health: HealthComponent
var hurtbox: Hurtbox
var spec: ProjectileSpec
var is_exploded := false

var _fx: TelegraphFx
var _fire: FireFx
var _flash := 0.0
var _time := randf() * TAU
var _facing := 1
## 罐子畫在哪裡、朝哪一邊（轉身途中跟著身體繞過去）。
var _drawn_x := TOWARD_BACK
var _drawn_facing := 1


## hits：能承受幾次攻擊；blast：爆炸規格（缺少時只會消失，不爆炸，並記錄錯誤）。
func setup(hits: int, blast: ProjectileSpec) -> void:
	spec = blast
	if blast == null:
		push_error("[FuelTank] 沒有爆炸規格（EnemyData.projectile），燃料罐被打爆時不會爆炸。")
	health = HealthComponent.new()
	add_child(health)
	health.setup(maxi(1, hits), 0.0)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	hurtbox = Hurtbox.new()
	add_child(hurtbox)
	hurtbox.setup(Combat.Team.ENEMY, health, SIZE, Vector2.ZERO)
	hurtbox.guard = _meet
	var outline := BodyOutline.new()
	outline.add_strand(_barrel)
	hurtbox.use_outline(outline, REACH)


## 罐身的中線（世界座標），和畫出來的同一個位置、同一個角度。
func _barrel(out: PackedVector2Array) -> float:
	var along := Vector2.from_angle(_angle()) * HALF_LENGTH
	out.append(to_global(Vector2(_drawn_x, 0.0) - along))
	out.append(to_global(Vector2(_drawn_x, 0.0) + along))
	return HALF_WIDTH


func _angle() -> float:
	return -PI * 0.5 + _drawn_facing * LEAN


## 從 from 往 motion 走會不會穿過罐子。
func is_crossed(from: Vector2, motion: Vector2) -> bool:
	return hurtbox.outline.enter(from, motion) >= 0.0


## 從正面來的打不到，除非先穿過了身體。專打部位的長彈只會把罐子打破、噴氣，不會一發就炸（NE-648）。
func _meet(info: DamageInfo) -> Hurtbox.Guard:
	var aimed := info.is_projectile or info.get_attacker() != null
	if aimed and info.knockback.x * _facing < 0.0 and not info.went_through:
		return Hurtbox.Guard.MISS
	if info.breaks_parts and health.current > 1:
		info.amount = mini(info.amount, health.current - 1)
	return Hurtbox.Guard.NONE


func _process(delta: float) -> void:
	_time += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
	queue_redraw()


## 擺到持有者背後：facing 是持有者面向（1 右、-1 左）。turned＝畫面上的身體轉了幾成（-1 還朝原本那邊、1 轉完），罐子跟著身體繞過去。
func follow(facing: int, offset: Vector2, turned := 1.0) -> void:
	_facing = facing
	position = Vector2(-facing * offset.x, offset.y)
	var x := facing * (offset.x - (offset.x - TOWARD_BACK) * turned)
	if x != _drawn_x:
		_drawn_x = x
		_drawn_facing = facing if turned >= 0.0 else -facing
		hurtbox.resize(SIZE, Vector2(x, 0.0))
		queue_redraw()


func world_center() -> Vector2:
	return to_global(Vector2(_drawn_x, 0.0))


func _on_damaged(_info: DamageInfo) -> void:
	_flash = FLASH_TIME
	Fx.impact(world_center(), Vector2(-_facing, -0.3), Palette.WARNING, 5)
	Sfx.play(&"hit", -6.0)


func _on_died(_info: DamageInfo) -> void:
	if is_exploded:
		return
	is_exploded = true
	hurtbox.enabled = false
	_explode.call_deferred()


func _explode() -> void:
	if not is_inside_tree():
		return
	var center := world_center()
	visible = false
	Fx.burst(center, Palette.WARNING, 24, 170.0, 0.5)
	exploded.emit(self)
	if spec == null:
		return
	# 爆炸比破壞慢一點點，旁邊的燃料罐與油桶才會一顆接一顆炸。
	await get_tree().create_timer(EXPLOSION_DELAY, false).timeout
	if not is_inside_tree():
		return
	Fx.explosion(center, spec.explosion_radius, spec.explosion_damage, Combat.Team.PLAYER, spec.source_id, Palette.WARNING)
	Fx.explosion(center, spec.explosion_radius, spec.damage, Combat.Team.ENEMY, spec.source_id, Palette.WARNING)
	Fx.spill_fire(center, spec.explosion_radius)


func _draw() -> void:
	if is_exploded:
		return
	var tint := Color.WHITE.lerp(Color(2.2, 2.0, 1.8), _flash / FLASH_TIME)
	# 直立背在背上，管線在上面、壓力表朝外。
	GearArt.draw(self, &"tank", Vector2(_drawn_x, 0.0), _angle(), _drawn_facing > 0, tint)


## 壓力表自己會亮，暗處也看得到「這是燃料罐」；受損後閃得更急、帶紅，破口往外噴火。
func _physics_process(_delta: float) -> void:
	if is_exploded or not visible:
		return
	if _fx == null:
		_fx = TelegraphFx.attach(self)
	var hurt := health != null and health.current < health.max_health
	var pulse := 0.6 + 0.4 * sin(_time * (14.0 if hurt else 4.0))
	_fx.charge(to_global(Vector2(_drawn_x - _drawn_facing, -5.0)), pulse * 0.6, Palette.DANGER if hurt else Palette.WARNING, 4.0)
	if hurt:
		var leak := Vector2(_drawn_x - _drawn_facing * 3.0, 3.0 + sin(_time * 20.0))
		if _fire == null:
			_fire = FireFx.attach(self)
		_fire.flare(to_global(leak), to_global(leak + Vector2(-_drawn_facing * 11.0, -5.0)), 0.7, 4.0)
