extends StrikeEnemy
## 押運手（第二章市集，NE-266）：收帳人的押車小弟，拿短棍貼地突進。
## 行為：看到玩家就靠近，在一段距離外壓低身子蓄力（地上畫出突進的判定範圍、棍頭發紅），然後往前衝一段並揮棍。
## 應對：判定在腰到胸的高度，跳起來越過或衝刺（無敵）穿過；撲空後收招很長，是輸出空檔。數值都在 EnemyData.strike。
## 短棍貼圖由 EnemyData.behavior_params 指定，故障時保留原本的輪廓與攻擊預兆。

const BATON_LENGTH := 16.0
const BATON_RECT := Rect2(-4.0, -2.0, 20.0, 4.0)  ## 握點在原點，尾端從拳頭後面露出一點
## 突進時離玩家多近就停（像素，從身體前緣算）。
const STOP_GAP := 10.0

var _baton_texture: Texture2D
var cart: HandCart
var _cart_tried := false
var _fist_landed := false
var _disarmed := false  ## 棍子被打掉了（NE-649）：撿不回來


func _setup_states() -> void:
	super._setup_states()
	var baton_art: Variant = data.behavior_params.get("baton_art", "")
	if baton_art is String and baton_art.begins_with("res://"):
		_baton_texture = RigLibrary.optional_texture(baton_art)
	if _baton_texture == null and (not baton_art is String or not baton_art.is_empty()):
		RigLibrary.report_once("escort-baton:%s" % data.id,
				"[EscortBaton] %s behavior_params.baton_art 讀不到貼圖 %s，使用線段備援。" % [data.resource_path, str(baton_art)])


## 站上地面之後把推車停在旁邊；增援跑進來的沒有推車。
func _physics_process(delta: float) -> void:
	if not _cart_tried and is_on_floor() and (entrance == null or not entrance.brings_cart()):
		_cart_tried = true
		_park_cart()
	super(delta)


func _park_cart() -> void:
	if not data.behavior_params.has("cart") or is_engaged() or get_parent() == null:
		return
	var parked := HandCart.park(self)
	if parked != null:
		take_cart(parked)
		get_parent().add_child(parked)
		if _disarmed and _wear != null:
			PartReaction.start(self, _wear.already_broken(&"baton_hand").merged({"resumed": true}), DamageInfo.new())


## 這一輛是他的：煞車斷了他會去追，車滑出去不撞他。
func take_cart(his: HandCart) -> void:
	_cart_tried = true
	cart = his
	cart.spare(hurtbox)
	cart.released.connect(_on_cart_released)


func _on_cart_released(info: DamageInfo) -> void:
	if entrance != null:
		entrance.interrupt()  # 演到一半車被打走：不演了，去追車
	if _dying or reaction != null or not is_on_floor() or _flight.active:
		return
	PartReaction.start(self, (data.behavior_params["cart"] as Dictionary).merged({"cart": cart}), info)


## 棍子從手上飛出去；之後空手打，搆不遠也衝不遠。
func lose_baton(way: float) -> void:
	if _disarmed:
		return
	if _baton_texture != null and rig != null:
		var angle := _hand_dir().angle()
		var art := Transform2D(angle, BATON_RECT.size / _baton_texture.get_size(), 0.0, to_global(_hand_point()))
		var baton := RigDebris.spawn(_baton_texture, art, BATON_RECT.position * _baton_texture.get_size() / BATON_RECT.size, Vector2(way * 110.0, -190.0))
		if baton != null:
			baton.lie_flat(true)
			if not Fx.add_world_node(baton):
				baton.cancel()
	_go_bare_handed()
	Fx.sparks(to_global(_hand_point()), Palette.WARNING, 4, 130.0, 0.2)
	Sfx.play(&"mat_metal", -6.0, 0.08)


func _go_bare_handed() -> void:
	_disarmed = true
	spec = spec.merged(data.behavior_params.get("bare_hands", {}), true)
	if contact != null:
		contact.active = false  # 手上沒東西，擦身而過不會受傷


## 空手的時候比較不敢上前：bare_hands.rest 是兩次出手之間久幾倍。
func _scaled_cooldown(base: float) -> float:
	return super(base) * float(spec.get("rest", 1.0))


## 棍子沒了是 1；連車也沒了是 2。
func habit() -> int:
	if not _disarmed:
		return 0
	return 1 if is_instance_valid(cart) and not cart.rolling and not cart.broken else 2


func restore_habit(habit: int) -> void:
	_go_bare_handed()
	if _wear != null:
		_wear.already_broken(&"baton_hand")
	_cart_tried = habit > 1


func _strike_enter() -> void:
	super._strike_enter()
	_fist_landed = false
	Fx.dust(global_position, 6, 80.0)
	Sfx.play(&"dash", -8.0)


## 突進只到貼近玩家為止，不衝進玩家身上（身體接觸不是這一招的判定）。
func _strike_tick(delta: float) -> void:
	super._strike_tick(delta)
	# 拳頭短，起步的時候還搆不到：衝過去的途中碰到才算（bare_hands.hits 是 0，不在起步那一刻判定）。
	if _disarmed and not _fist_landed and fsm.is_in(&"strike"):
		_fist_landed = _strike_pass()
	var target := _target()
	if target != null and fsm.is_in(&"strike") and signf(target.global_position.x - global_position.x) == float(facing) \
			and absf(target.global_position.x - global_position.x) <= data.body_size.x * 0.5 + STOP_GAP:
		velocity.x = 0.0


func _rig_state(input: RigInput) -> void:
	super._rig_state(input)
	input.crouching = fsm.is_in(&"windup") or entrance != null and entrance.pose() == &"ch2_escort.windup"


## 登場示範的那一下和打人的時候一樣揚起塵土。
func _act_out(pose: StringName, t: float, _delta: float) -> void:
	if pose == &"ch2_escort.strike" and t < get_physics_process_delta_time():
		Fx.dust(global_position, 6, 80.0)


## 短棍：前手握著，蓄力時棍頭發紅、突進時拉一道殘影。
func _draw_held(on: CanvasItem) -> void:
	if _disarmed:
		return
	var from := _hand_point()
	var dir := _blade_carry(_hand_dir())
	var tip := from + dir * BATON_LENGTH
	if _baton_texture != null:
		on.draw_set_transform(from, dir.angle())
		on.draw_texture_rect(_baton_texture, BATON_RECT, false)
		on.draw_set_transform(Vector2.ZERO)
	else:
		on.draw_line(from, tip, Color(0.12, 0.12, 0.14), 3.0)
		on.draw_line(from, tip, Color(0.55, 0.56, 0.6), 1.0)


func _weapon_tip() -> Vector2:
	return _hand_point() if _disarmed else _hand_point() + _blade_carry(_hand_dir()) * BATON_LENGTH
