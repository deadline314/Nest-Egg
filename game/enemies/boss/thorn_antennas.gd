class_name ThornAntennas
extends Node2D
## 屋頂的伸縮天線（NE-605）：平常縮著，打中卡榫就彈上去，立著的時候再打一下會縮回去。雷只找最高的東西，所以哪一支立著很重要。
## 這裡只管高低、卡榫與畫面；雷打在誰身上由 ThornStorm 算，他要不要去把它踢倒由 ThornBoss 決定。
## 貼圖沿用避雷針桿：下半截當套管，上半截收在套管裡。

signal changed(index: int, raised: bool)

const TILE := 16.0
const ART := preload("res://art/environment/scene_props/broadcast_roof/broadcast_roof__lightning_mast.png")
## 貼圖裡套管從哪一列開始（像素），與畫到世界裡的倍率。
const SLEEVE_FROM := 742.0
## 貼圖最下面那段彎勾不畫。
const SLEEVE_TO := 964.0
const SCALE := 0.2
## 縮到底時桿頂還露出套管多少（世界像素）。
const SPARE := 22.0
const LATCH := Vector2(13.0, 13.0)
const RISE_TIME := 0.32
const FALL_TIME := 0.22
const LATCH_GLOW := Color(1.15, 0.56, 0.16)
## 立著的那支招電：桿身上隔幾秒自己跳一下，只是看的（BG-151）。
const CRACKLE := Vector2(1.3, 3.4)
## 縮著的只有尖端偶爾跳一小下；被打到以後靜幾秒。
const IDLE_CRACKLE := Vector2(3.0, 8.0)
const QUIET := 1.4

var _feet := PackedVector2Array()
var _raised: Array[bool] = []
var _extend := PackedFloat32Array()
var _shake := PackedFloat32Array()
var _crackle := PackedFloat32Array()
var _latches: Array[Hurtbox] = []
var _anim := 0.0
## 屋頂還有電（ThornBoss 停電時關掉）。
var live := true
var _fx: TelegraphFx


func _init() -> void:
	name = "Antennas"
	top_level = true
	z_index = WorldLayers.CHARACTERS_BOTTOM - 2


## hooks.antenna_tiles 是每一支站在哪一欄。寫錯就記錯誤，這一場照打，只是沒有天線可以搶。
func setup(boss: ThornBoss, hooks: Dictionary, floor_y: float) -> void:
	global_position = Vector2.ZERO
	var tiles: Variant = hooks.get("antenna_tiles")
	if not (tiles is Array) or not (tiles as Array).all(func(tile: Variant) -> bool: return tile is float or tile is int):
		push_error("[ThornAntennas] data/bosses/%s.json 的 hooks.antenna_tiles 要是一串欄號（目前 %s），屋頂上沒有天線" % [boss.data.id, tiles])
		return
	for tile: Variant in tiles:
		var index := _feet.size()
		_feet.append(Vector2((float(tile) + 0.5) * TILE, floor_y))
		_raised.append(false)
		_extend.append(0.0)
		_shake.append(0.0)
		_crackle.append(randf_range(CRACKLE.x, CRACKLE.y))
		var own := HealthComponent.new()
		add_child(own)
		own.setup(1000, 0.0)
		own.floor_health = 1
		own.damaged.connect(func(info: DamageInfo) -> void:
			own.heal(own.max_health)
			if info.environmental:   # 旁邊排氣口的蒸汽會一直燙到卡榫，天線會自己升升降降
				return
			PropImpact.shed(self, latch_point(index), info.knockback.normalized() if info.knockback != Vector2.ZERO else Vector2.UP)
			_crackle[index] = QUIET
			set_raised(index, not _raised[index]))
		var latch := Hurtbox.new()
		add_child(latch)
		latch.setup(Combat.Team.ENEMY, own, LATCH)
		latch.hit_material = &"metal"
		latch.global_position = latch_point(index)
		_latches.append(latch)


func count() -> int:
	return _feet.size()


func foot(index: int) -> Vector2:
	return _feet[index]


func is_raised(index: int) -> bool:
	return _raised[index]


func any_raised() -> int:
	return _raised.find(true)


func tip(index: int) -> Vector2:
	return _feet[index] - Vector2(0.0, _sleeve() + SPARE + (_shaft() - SPARE) * _extend[index])


## 天線全部伸出來時最高到哪裡。
func highest_reach() -> float:
	var top := INF
	for foot_at in _feet:
		top = minf(top, foot_at.y - _sleeve() - _shaft())
	return top


func latch_point(index: int) -> Vector2:
	return _feet[index] - Vector2(0.0, _sleeve() - 5.0)


func _sleeve() -> float:
	return (SLEEVE_TO - SLEEVE_FROM) * SCALE


func _shaft() -> float:
	return SLEEVE_FROM * SCALE


## 彈上去或縮回去；打中卡榫、他踢一腳、被雷劈過都走這裡。
func set_raised(index: int, raised: bool) -> void:
	if _raised[index] == raised:
		return
	_raised[index] = raised
	_shake[index] = 1.0
	Fx.sparks(latch_point(index), Palette.WARNING, 5, 150.0, 0.25)
	Sfx.play(&"latch_bolt", 1.0, 0.0, 1, 1.25 if raised else 0.8)
	Sfx.play(&"dash" if raised else &"land_metal", -7.0, 0.0, 0, 1.5 if raised else 0.9)
	EventBus.world_noise.emit(latch_point(index), 1.0)
	changed.emit(index, raised)


func _process(delta: float) -> void:
	_anim += delta
	for i in _feet.size():
		var goal := 1.0 if _raised[i] else 0.0
		if not is_equal_approx(_extend[i], goal):
			_extend[i] = move_toward(_extend[i], goal, delta / (RISE_TIME if _raised[i] else FALL_TIME))
			if is_equal_approx(_extend[i], goal):
				_shake[i] = 1.0
				Sfx.play(&"parry" if _raised[i] else &"land_metal", -6.0, 0.0, 0, 0.8)
		_shake[i] = move_toward(_shake[i], 0.0, delta * 2.2)
		if live and is_equal_approx(_extend[i], goal):
			_crackle[i] -= delta
			if _crackle[i] <= 0.0:
				var gap := CRACKLE if _raised[i] else IDLE_CRACKLE
				_crackle[i] = randf_range(gap.x, gap.y)
				var at := tip(i).lerp(latch_point(i), randf() * 0.8) if _raised[i] else tip(i)   # 立著的尖端常在畫面外
				PropImpact.strike(at, PropImpact.down_the_pole(at), 0.6 if _raised[i] else 0.35)
	queue_redraw()


func _draw() -> void:
	var width := float(ART.get_width())
	for i in _feet.size():
		var sway := sin(_anim * 34.0) * _shake[i] * 0.02 + sin(_anim * 1.7 + i * 2.1) * 0.004
		draw_set_transform(_feet[i], sway, Vector2(SCALE * 1.3, SCALE))
		var shown := SPARE / SCALE + (SLEEVE_FROM - SPARE / SCALE) * _extend[i]
		var top := -(SLEEVE_TO - SLEEVE_FROM) - shown
		draw_texture_rect_region(ART, Rect2(-width * 0.5, top, width, shown), Rect2(0.0, 0.0, width, shown))
		# 套管比裡面的桿子粗一圈，看得出是一節套一節。
		draw_set_transform(_feet[i], sway * 0.4, Vector2(SCALE * 1.75, SCALE))
		draw_texture_rect_region(ART, Rect2(-width * 0.5, SLEEVE_FROM - SLEEVE_TO, width, SLEEVE_TO - SLEEVE_FROM), Rect2(0.0, SLEEVE_FROM, width, SLEEVE_TO - SLEEVE_FROM))
	draw_set_transform(Vector2.ZERO)


## 卡榫鬆了，風一吹就晃，偶爾反一下光。
func _physics_process(_delta: float) -> void:
	for i in _latches.size():
		var wink := sin(_anim * 1.3 + i * 2.1)
		if _latches[i].enabled and wink > 0.94:
			if _fx == null:
				_fx = TelegraphFx.attach(self)
			_fx.glint(latch_point(i), (wink - 0.94) / 0.06, LATCH_GLOW, 9.0)
