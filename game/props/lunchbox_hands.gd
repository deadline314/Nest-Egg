class_name LunchboxHands
extends Node2D
## 凜手上的鐵便當盒（NE-614）：放到桌上，或一手拿著、另一手用指節敲三下。演完自己收掉。
## 別的東西要放到別的地方，先改 art、wide、sound；投進投入口用 post_into（第四章的單子投進回收櫃）。

signal knocked
signal put_down
## 站直了；有人接著說話的話，說完才把槍拿回來。
signal stood

const ART := preload("res://art/environment/scene_props/clinic/clinic__lunchbox.png")
## 盒子在世界裡多寬（像素）。
const WIDE := 13.0
const HOLD: StringName = &"front"
const FIST: StringName = &"back"
const OUT_SECONDS := 0.22
const KNOCKS: Array[float] = [0.3, 0.46, 0.62]
const KNOCK_SECONDS := 0.92
const PUT_SECONDS := 0.7
const LEAVE_SECONDS := 0.4
## 拿在胸前：離肩膀多遠（以手臂長為 1）。
const CHEST := Vector2(0.7, 0.62)
## 桌面只到大腿：上身往前彎、膝蓋跟著彎，手才放得到。
const STOOP := 0.5
const SINK := 7.0
const BEND := 0.5
const HEAD_DOWN := 0.22
## 要放的地方比腳底高這麼多就不用彎腰。
const STAND_UP := 24.0
## 站在離桌上那個位置多遠，手剛好放得到；先走過去再放。
const PUT_FROM := 13.0
const WALK_MAX := 0.9
## 投進投入口：先拿到口的上面，再往下放；整張放完要多久。
const POST_SECONDS := 1.15
const POST_ABOVE := 0.5
## 手捏在紙的上緣往下多少。
const PINCH := 1.5
## 敲之前指節離盒蓋多高。
const RAISE := 6.0

var art: Texture2D = ART
var wide := WIDE
## 站的位置差這麼多以內就不再挪步。
var slack := 1.5
var stand_off := PUT_FROM
## 紙捏在指尖：沿著手指的方向離掌心多遠。盒子托在掌心就是 0。
var pinch := 0.0
var takes := PUT_SECONDS
## 不是敲，是捏著紙寫字：另一手的指尖在紙上來回，寫幾行。
var writes := 0
var line_sound := &"pencil_rub"
## 正在投進投入口：_desk 是口的下緣中點，紙低於這條線的部分已經在裡面。
var _slot := false
var sound := &"guard_bowl_down"
var _player: Player
## 要放在哪裡（盒底中點）；INF 是拿著敲。
var _desk := Vector2.INF
var _time := 0.0
## 正在走過去多久了；負的是到了。
var _walk := -1.0
## 面向哪一邊放。太靠近時要先退後，退的時候臉會轉過去，到了再轉回來。
var _side := 1
var _hits := 0
var _box: Sprite2D
var _placed := false
var _stood := false


static func box_sprite(of: Texture2D = ART, width := WIDE) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = of
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.scale = Vector2.ONE * width / of.get_width()
	sprite.offset = Vector2(0.0, -of.get_height() * 0.5)   # 原點在盒底中間
	return sprite


func configure(player: Player, desk := Vector2.INF) -> void:
	_player = player
	_desk = desk


## 一手捏著紙的上緣，從投入口往下放進去。
func post_into(player: Player, lip: Vector2) -> void:
	configure(player, lip)
	_slot = true
	takes = POST_SECONDS
	slack = 4.0
	stand_off = 6.0   # 再遠手就搆不到投入口的下緣


func _ready() -> void:
	process_priority = 60
	process_physics_priority = 60   # 排在骨架之後
	z_as_relative = false
	z_index = WorldLayers.ABOVE_CHARACTERS
	if _desk.is_finite():
		_side = 1 if _desk.x >= _player.global_position.x else -1
		_player.facing = _side
		_walk = 0.0
	_player.aim_dir = Vector2(_player.facing, 0.0)
	_player.set_avoidance_held(_walk < 0.0)
	_player.cart_drive = 0.0   # 手上有事的時候，旁邊的東西不跳提示
	_player.set_noncombat_room(true)
	_box = box_sprite(art, wide)
	add_child(_box)
	_box.visible = _walk < 0.0
	_pose()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or _player.is_dead():
		queue_free()
		return
	if _walk >= 0.0:
		_approach(delta)
		return
	_time += delta
	if _desk.is_finite():
		if not _placed and _time >= takes:
			_placed = true
			Sfx.play(sound, -6.0)
			_box.hide()
			put_down.emit()
		if _time >= takes + LEAVE_SECONDS:
			if not _stood:
				_stood = true
				stood.emit()
			elif not Story.is_cinematic_active():
				queue_free()
			return
	else:
		while _hits < KNOCKS.size() and _time >= KNOCKS[_hits]:
			_hits += 1
			if writes > 0:
				Sfx.play(line_sound, -12.0, 0.08)
			else:
				Sfx.play(&"mat_metal", -2.0, 0.0, 0, 1.4 + 0.06 * _hits)
			knocked.emit()
		if _time >= KNOCK_SECONDS:
			queue_free()
			return
	_pose()


func _approach(delta: float) -> void:
	_walk += delta
	var off := _desk.x - _side * stand_off - _player.global_position.x
	_player.cart_drive = 0.0 if absf(off) < slack else clampf(off / 14.0, -0.5, 0.5)
	if (absf(off) < slack and absf(_player.velocity.x) < 8.0) or _walk > WALK_MAX:
		_walk = -1.0
		_player.cart_drive = 0.0
		_player.facing = _side
		_player.aim_dir = Vector2(_side, 0.0)
		_player.set_avoidance_held(true)
		_box.show()


func _exit_tree() -> void:
	if is_instance_valid(_player):
		_player.cart_drive = NAN
		_player.set_avoidance_held(false)
		_player.set_noncombat_room(false)


func _pose() -> void:
	var rig: CharacterRig = (_player._visual as PlayerVisual).rig
	if rig == null or not rig.has_bone(&"arm_front_upper"):
		_box.global_position = _desk if _desk.is_finite() else _player.global_position + Vector2(_player.facing * 12.0, -34.0)
		return
	var side := float(_player.facing)
	var shoulder := rig.bone(&"arm_front_upper").global_position
	var arm := (rig.rest(&"arm_front_lower").length() + rig.rest(&"hand_front").length()) * rig.body_scale()
	var chest := shoulder + Vector2(CHEST.x * side, CHEST.y) * arm
	var tilt := 0.1 if not _desk.is_finite() else -1.6 if _desk.y < shoulder.y else 0.25   # 比肩膀高的，手掌跟著往上
	var half := Vector2(-side * wide * 0.2, 0.0) - Vector2(side, tilt).normalized() * pinch   # 手掌托在盒底
	if _slot:
		_post(rig, side, chest)
		return
	if _desk.is_finite():
		var weight := 1.0 - smoothstep(0.0, 1.0, clampf((_time - takes) / LEAVE_SECONDS, 0.0, 1.0))
		var down := smoothstep(0.0, 1.0, minf(_time / takes, 1.0)) * weight
		var low := 1.0 if _desk.y > _player.global_position.y - STAND_UP else 0.0
		rig.bow(STOOP * down * low, HEAD_DOWN * down, SINK * down * low)
		var goal := chest.lerp(_desk + half, smoothstep(0.0, 1.0, clampf(_time / takes, 0.0, 1.0)))
		rig.place_hand(HOLD, goal, Vector2(side, tilt).angle(), weight * smoothstep(0.0, OUT_SECONDS, _time), null, BEND)
		_box.global_position = rig.hand_contact_global(HOLD) - half
		# 另一隻手扶著盒子的另一頭；還搆不到的時候先伸到底，不會跳進跳出。
		var far := rig.bone(&"arm_back_upper").global_position
		var reach := _box.global_position + Vector2(side * wide * 0.2, 0.0) - far
		rig.place_hand(FIST, far + reach.limit_length(arm), Vector2(side, tilt).angle(), weight * smoothstep(0.0, OUT_SECONDS, _time))
		return
	var held := smoothstep(0.0, OUT_SECONDS, _time) * (1.0 - smoothstep(KNOCK_SECONDS - 0.2, KNOCK_SECONDS, _time))
	rig.place_hand(HOLD, chest, Vector2(side, 0.1).angle(), held)
	_box.global_position = rig.hand_contact_global(HOLD) - half
	if writes > 0:
		var tall := wide * art.get_height() / art.get_width()
		var going := clampf((_time - OUT_SECONDS) / (KNOCK_SECONDS - OUT_SECONDS - 0.2), 0.0, 0.999) * writes
		var tip := _box.global_position + Vector2((fposmod(going, 1.0) - 0.4) * wide * side, tall * (floorf(going) / writes - 0.8))
		rig.bow(0.0, HEAD_DOWN * held)
		rig.place_hand(FIST, tip + Vector2(-side * 3.0, -1.0), Vector2(side, 0.35).angle(), held)
		return
	var gap := RAISE
	for hit in KNOCKS:
		gap = minf(gap, absf(_time - hit) / 0.08 * RAISE)
	var lid := _box.global_position + Vector2(0.0, -WIDE * ART.get_height() / ART.get_width() - gap)
	rig.place_hand(FIST, lid, Vector2(side * 0.6, 1.0).angle(), held)


func _post(rig: CharacterRig, side: float, chest: Vector2) -> void:
	var weight := (1.0 - smoothstep(0.0, 1.0, clampf((_time - takes) / LEAVE_SECONDS, 0.0, 1.0))) * smoothstep(0.0, OUT_SECONDS, _time)
	var tall := wide * art.get_height() / art.get_width()
	var over := smoothstep(0.0, 1.0, clampf(_time / (takes * POST_ABOVE), 0.0, 1.0))
	var into := smoothstep(0.0, 1.0, clampf((_time / takes - POST_ABOVE) / (1.0 - POST_ABOVE), 0.0, 1.0))
	rig.bow(0.0, HEAD_DOWN * weight * over)
	var goal := chest.lerp(_desk + Vector2(0.0, PINCH - tall), over) + Vector2(0.0, tall * into)
	rig.place_hand(HOLD, goal, Vector2(side, 0.35).angle(), weight, null, BEND)
	# 畫到投入口的下緣為止，下面的已經在櫃子裡。
	var top := rig.hand_contact_global(HOLD) - Vector2(0.0, PINCH)
	var shown := clampf(_desk.y - top.y, 0.0, tall) / tall if into > 0.0 else 1.0
	_box.region_enabled = true
	_box.region_rect = Rect2(0.0, 0.0, art.get_width(), art.get_height() * shown)
	_box.offset = Vector2(0.0, art.get_height() * shown * 0.5)
	_box.global_position = top
