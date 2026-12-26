extends Node
## 打擊感與特效服務（全域單例）：
##   - hitstop：頓幀，強化命中重量感
##   - shake / kick：鏡頭震動（trauma 模型）與方向性後座
##   - impact / burst / casing / dust：粒子（單節點粒子場，零節點生成）
##   - flash_light：短暫光源（固定數量光源池，循環使用）
##   - explosion：範圍傷害 + 視覺
## 所有效果在沒有綁定關卡時都會安全地不做事。

## 全域頓幀的預算：單次上限、以及任一 1 秒內累計上限（秒），避免連續命中變成卡頓。
const HITSTOP_MAX := 0.2
const HITSTOP_WINDOW := 1.0
const HITSTOP_WINDOW_BUDGET := 0.4
## 半徑小於這個值的爆炸用小爆炸音效（頭目死亡時連環的小爆、油桶以外的小型爆炸）。
const SMALL_EXPLOSION_RADIUS := 40.0
## 凍結中參與者的微抖幅度（像素），避免看起來像當機。
const FREEZE_JITTER := 1.0
const FREEZE_JITTER_TIME := 0.14  # 幾秒抖完
## 慢動作只允許這些情境；同一種慢動作之間有冷卻（秒）。
const SLOWMO_WHITELIST: PackedStringArray = ["boss_death", "finisher", "clear_out"]
const SLOWMO_COOLDOWN := 6.0
const LIGHT_POOL_SIZE := 10
## 有貼圖的特效（槍口火焰、煙、彈殼、碎塊）與牆上彈痕的容量；滿了蓋掉最舊的。
const SPRITE_CAPACITY := 256
const MARK_CAPACITY := 96
## 特效克制係數：粒子數量、閃光與衝擊波的整體強度。想整體加強或減弱特效，只動這幾個數字（1.0＝原本設計的量）。
const PARTICLE_SCALE := 0.5
const FLARE_SCALE := 0.7
## 身上帶電：每個物理格冒一道電弧的機會（強度 1 時）。
const SHOCK_RATE := 0.22
const SHOCK_COLOR := Color(0.56, 0.77, 1.0)
## 同一瞬間、這個距離內的命中閃光只畫一個（像素）。
const FLARE_MERGE := 40.0
const SHOCK_PUFFS := 12
## 爆炸的時間（秒）：白熱核心一瞬、火球撐住再退場、濃煙留到最後；照亮四周的光跟火球一樣久。
const BLAST_CORE_TIME := 0.05
const BLAST_FIRE_TIME := 0.46
## 爆炸中心離地面不到「半徑 × 這個倍率」就算貼地。
const BLAST_GROUND_REACH := 0.75
const BLAST_SMOKE_TIME := 1.1
const BLAST_SMOKE := Color(0.95, 0.86, 0.8)
## 剛炸開時火光照亮煙的縫隙：一層暖光蓋住整團，很快就退。
const BLAST_HEAT := Color(1.0, 0.36, 0.08)
const BLAST_HEAT_TIME := 0.2
## 火燒掉煙團壽命的幾成就熄。
const BLAST_BURN := 0.42
## 炸飛的碎塊。
const BLAST_DEBRIS := {"color": "#4a4642", "speed": 330.0, "size": 5.6, "flat": 0.4}  # flat：撕開的鐵皮是扁的，不然疊在火上像一個個方孔
## 爆炸的光：照到半徑的幾倍遠、顏色往紅偏多少。
const BLAST_LIGHT_REACH := 5.0
const BLAST_LIGHT_WARMTH := 0.3
const BLAST_LIGHT_ENERGY := 2.0
const BLAST_DUST_SHADE := 0.6
const DUST_COLOR := Color(0.62, 0.62, 0.64)
const CLOTH_TEAR_COLOR := Color(0.24, 0.27, 0.32, 0.9)
const OIL_COLOR := Color(0.055, 0.045, 0.035, 0.95)
## 特效的 HDR 亮度上限（同 LightKit.HDR_PEAK_MAX，LightKit.glow 本身就會夾住）：測試（FxUpgradesSuite）會掃描程式裡寫死的倍率，
## 並對每個光影設定檢查泛光超出量在預算內。Fx.hdr() 只是讓呼叫端更明白「這裡有上限」。
const HDR_PEAK_MAX := LightKit.HDR_PEAK_MAX

var _container: Node2D
var _glow: ParticleField  # 疊加（發光）層
var _soft: ParticleField  # 一般混合層（煙、灰塵、碎片）
var _arcs: ArcField
var _sprites: SpriteField
var _marks: SpriteField
var _spatter: Spatter
var _numbers: DamageNumbers
var _bore: WallBore
var _fire: FireFx  # 不屬於任何人的火：炸開的火球、地上的油火
var _last_blast_msec := -1000
var _last_blast_position := Vector2.INF
var _lights: Array[PointLight2D] = []
var _flare_at := Vector2.INF
var _flare_frame := -10
var _light_tweens: Array[Tween] = []
var _next_light := 0
var _floor_query := PhysicsRayQueryParameters2D.new()
var _hitstop_log: Array[Vector2] = []  # [發生時間（毫秒）, 秒數]
var _slowmo_until_msec := 0
var _slowmo_ready_msec := 0
## 局部頓幀中的節點 → [結束時間（毫秒）, 原本的 process_mode]。
var _frozen: Dictionary = {}
## A local pause stops scripts, never removes an actor or its inherited hurtboxes from physics.
## Counts handle overlapping ancestor/child pauses without restoring a collision mode too early.
var _freeze_collision_owners: Dictionary = {}
var _collision_space_holds: Dictionary = {}


## 夾在上限內的 HDR 發光色（intensity 超過 HDR_PEAK_MAX 時以上限計）。
func hdr(color: Color, intensity: float) -> Color:
	return LightKit.glow(color, minf(intensity, HDR_PEAK_MAX))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_floor_query.collision_mask = Layers.SOLID
	EventBus.hit_confirmed.connect(_on_hit_confirmed)


## 由關卡呼叫：特效要放在哪個節點下。
func bind_container(container: Node2D) -> void:
	_container = container
	_numbers = DamageNumbers.new()
	container.add_child(_numbers)
	_soft = ParticleField.new()
	_soft.additive = false
	_soft.z_index = 4
	container.add_child(_soft)
	_marks = SpriteField.new(MARK_CAPACITY, true)
	_marks.z_as_relative = false
	_marks.z_index = WorldLayers.TERRAIN + 1  # 彈痕在牆面上、所有角色後面
	container.add_child(_marks)
	_bore = WallBore.new()
	_bore.z_as_relative = false
	_bore.z_index = WorldLayers.TERRAIN + 1
	container.add_child(_bore)
	_spatter = Spatter.new()
	container.add_child(_spatter)
	_sprites = SpriteField.new(SPRITE_CAPACITY)
	_sprites.z_index = 5
	container.add_child(_sprites)
	_glow = ParticleField.new()
	_glow.additive = true
	_glow.z_index = 6
	container.add_child(_glow)
	_arcs = ArcField.new()
	_arcs.z_index = 6
	container.add_child(_arcs)
	_fire = FireFx.attach(container)
	_lights.clear()
	_light_tweens.clear()
	for i in LIGHT_POOL_SIZE:
		var light := LightKit.create_point_light(Palette.WARNING, 64.0, 0.0, false, false)
		light.enabled = false
		container.add_child(light)
		_lights.append(light)
		_light_tweens.append(null)
	container.tree_exiting.connect(_on_container_exiting.bind(container), CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	RigDebris.clear_pool()


func _on_container_exiting(container: Node2D) -> void:
	if container != _container:
		return
	_container = null
	_glow = null
	_soft = null
	_sprites = null
	_marks = null
	_spatter = null
	_numbers = null
	_fire = null
	_arcs = null
	_lights.clear()
	_light_tweens.clear()
	reset_time()
	_clear_frozen()


func _process(delta: float) -> void:
	var now := GameClock.msec()
	if _slowmo_until_msec > 0 and now >= _slowmo_until_msec:
		reset_time()
	if not _frozen.is_empty():
		_release_frozen(now)
		_present_frozen(delta)


# ---------------------------------------------------------------------------
# 時間與鏡頭
# ---------------------------------------------------------------------------

## 全域頓幀：凍結玩家、敵人、載具與子彈，粒子與介面照常動。重疊取最長者；單次與 1 秒內累計都有上限；暫停中不作用。
func hitstop(seconds: float) -> void:
	if seconds <= 0.0 or get_tree().paused:
		return
	var granted := minf(minf(seconds, HITSTOP_MAX), hitstop_budget_left())
	if granted <= 0.0:
		return
	var now := GameClock.msec()
	_hitstop_log.append(Vector2(now, granted))
	var nodes: Array = []
	for group in [&"player", &"enemies", &"vehicles"]:
		nodes.append_array(get_tree().get_nodes_in_group(group))
	if ProjectilePool.container() != null:
		nodes.append(ProjectilePool.container())
	freeze.call_deferred(nodes, granted)  # 常在物理回呼（命中）裡觸發，停用碰撞節點要延後


## 這一秒內還能用的全域頓幀秒數。
func hitstop_budget_left() -> float:
	var now := GameClock.msec()
	var used := 0.0
	for i in range(_hitstop_log.size() - 1, -1, -1):
		if float(now) - _hitstop_log[i].x > HITSTOP_WINDOW * 1000.0:
			_hitstop_log.remove_at(i)
		else:
			used += _hitstop_log[i].y
	return maxf(0.0, HITSTOP_WINDOW_BUDGET - used)


## 慢動作：只有白名單情境、且過了冷卻才會播；回傳是否真的播放。
func slowmo(reason: String, scale: float, seconds: float) -> bool:
	var now := GameClock.msec()
	if not SLOWMO_WHITELIST.has(reason) or seconds <= 0.0 or now < _slowmo_ready_msec or get_tree().paused:
		return false
	_slowmo_until_msec = now + int(seconds * 1000.0)  # seconds 是實際時間
	_slowmo_ready_msec = now + int(SLOWMO_COOLDOWN * 1000.0)
	Engine.time_scale = clampf(scale, 0.1, 1.0)
	return true


func is_slowmo() -> bool:
	return _slowmo_until_msec > 0


## 診斷：目前存活的粒子數（兩層粒子場加總）。
func particle_count() -> int:
	return (_glow.alive_count() if _glow != null else 0) + (_soft.alive_count() if _soft != null else 0) + (_sprites.alive_count() if _sprites != null else 0)


## 有貼圖的特效場與牆上的彈痕（GunFx 使用）；沒有綁定關卡時為 null。
func wall_bore() -> WallBore:
	return _bore if is_instance_valid(_bore) else null


func sprites() -> SpriteField:
	return _sprites


func marks() -> SpriteField:
	return _marks


## 打中敵人噴出來的血和油（Spatter）；沒有綁定關卡時為 null。
func spatter() -> Spatter:
	return _spatter if is_instance_valid(_spatter) else null


## 診斷：目前被凍結的節點數。
func frozen_count() -> int:
	return _frozen.size()


## Only the local stop owned here, not an independently disabled actor.
func is_frozen(node: Node) -> bool:
	if not is_instance_valid(node) or not _frozen.has(node):
		return false
	return node.process_mode == Node.PROCESS_MODE_DISABLED and _frozen[node][1] != Node.PROCESS_MODE_DISABLED


## 立刻解除所有頓幀，被凍結的節點恢復（測試與切換場景時用；一般戰鬥讓頓幀自己到期）。
func thaw_all() -> void:
	_clear_frozen()


func reset_time() -> void:
	_slowmo_until_msec = 0
	Engine.time_scale = 1.0


## 局部頓幀：只凍結指定的節點（攻擊方與被打方），其他敵人、粒子與介面照常動。重疊時取較長者，不相加。
func freeze(nodes: Array, seconds: float) -> void:
	if seconds <= 0.0 or get_tree().paused:
		return
	var until := GameClock.msec() + int(seconds * 1000.0)
	for target: Variant in nodes:
		if target == null or not is_instance_valid(target):
			continue
		var node: Node = target
		var entry: Variant = _frozen.get(node)
		if entry == null:
			_frozen[node] = [until, node.process_mode]
			var held := PackedInt64Array()
			_retain_collision_space(node, held)
			_freeze_collision_owners[node] = held
			node.process_mode = Node.PROCESS_MODE_DISABLED
		else:
			entry[0] = maxi(int(entry[0]), until)


func _release_frozen(now: int) -> void:
	for key: Variant in _frozen.keys():
		var entry: Array = _frozen[key]
		if is_instance_valid(key):
			if now < int(entry[0]):
				continue
			(key as Node).process_mode = entry[1]
			if entry.size() > 2 and key is Node2D:
				_draw_at(key as Node2D, Vector2.ZERO)
		_release_collision_space(key)
		_frozen.erase(key)


func _retain_collision_space(node: Node, into: PackedInt64Array) -> void:
	if node is CollisionObject2D:
		var collision := node as CollisionObject2D
		var id := collision.get_instance_id()
		var existing: Variant = _collision_space_holds.get(id)
		if existing != null:
			existing[2] = int(existing[2]) + 1
			into.append(id)
		elif collision.can_process():
			_collision_space_holds[id] = [weakref(collision), collision.disable_mode, 1]
			into.append(id)
			collision.disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	for child in node.get_children():
		_retain_collision_space(child, into)


func _release_collision_space(owner: Variant) -> void:
	var held: PackedInt64Array = _freeze_collision_owners.get(owner, PackedInt64Array())
	for id in held:
		var entry: Array = _collision_space_holds[id]
		entry[2] = int(entry[2]) - 1
		if int(entry[2]) > 0:
			continue
		var collision := (entry[0] as WeakRef).get_ref() as CollisionObject2D
		if is_instance_valid(collision):
			collision.disable_mode = int(entry[1])
		_collision_space_holds.erase(id)
	_freeze_collision_owners.erase(owner)


## 只挪動畫出來的位置，節點與判定留在原地；下一次節點自己移動時引擎會蓋回來。
func _draw_at(node: Node2D, offset: Vector2) -> void:
	RenderingServer.canvas_item_set_transform(node.get_canvas_item(), Transform2D(node.transform.x, node.transform.y, node.transform.origin + offset))


## 凍結中的節點每影格在原位附近微抖、越來越小（地上左右、空中上下）；會自己演的（present_frozen 回傳真）交給它，判定位置就不會動。
func _present_frozen(delta: float) -> void:
	var side := 1.0 if Engine.get_process_frames() % 2 == 0 else -1.0
	for key: Variant in _frozen.keys():
		if not is_instance_valid(key):
			continue
		var node := key as Node2D
		if node == null or node is Camera2D:
			continue
		if node.has_method(&"present_frozen") and node.call(&"present_frozen", delta):
			continue
		var entry: Array = _frozen[key]
		if entry.size() < 3:
			entry.append(0.0)
		entry[2] += delta
		var size := side * FREEZE_JITTER * maxf(0.0, 1.0 - float(entry[2]) / FREEZE_JITTER_TIME)
		var body := node as CharacterBody2D
		var airborne := body != null and body.motion_mode == CharacterBody2D.MOTION_MODE_GROUNDED and not body.is_on_floor()
		_draw_at(node, Vector2(0.0, size) if airborne else Vector2(size, 0.0))


func _clear_frozen() -> void:
	_release_frozen(1 << 60)


## 鏡頭震動的底層：峰值像素與秒數。其他程式一律走 Feel。
func shake(px: float, duration: float, direction := Vector2.ZERO, origin := Vector2.INF) -> void:
	if px > 0.0 and duration > 0.0:
		EventBus.screen_shake.emit(px, duration, direction, origin)


## 方向性鏡頭後座（射擊時往反方向微推）。
## 鏡頭後座：畫面震動調到 0 時仍保留約一半。
func kick(direction: Vector2, amount: float) -> void:
	if amount > 0.0:
		EventBus.camera_kick.emit(direction.normalized() * amount * (0.5 + 0.5 * Settings.get_feel_scale("shake")))


# ---------------------------------------------------------------------------
# 粒子（VFX 2.0）：兩層粒子場（疊加發光層、一般混合層）、電弧；全部固定容量，零節點生成。
# 高階特效（sparks / embers / smoke / fire / shards / flare / shock / arc / lightning）可以單獨呼叫，也由 burst、impact、explosion 與敵人專屬特效組合使用。
# ---------------------------------------------------------------------------

## 粒子數量：基準倍率乘上設定的粒子強度；設定為 0 時完全不產生，其他情況至少 1 顆。
func particles(amount: int) -> int:
	var scale := Settings.get_feel_scale("particles")
	return 0 if scale <= 0.0 or amount <= 0 else maxi(1, roundi(float(amount) * PARTICLE_SCALE * scale))


## 火花：沿速度拉長的亮線，頭是近乎白熱的亮色、尾巴漸成顏色再淡出；有阻力與重力。dir＝主要方向（ZERO＝四面八方），spread＝散開角度（弧度）。
func sparks(position: Vector2, color: Color, amount := 10, speed := 220.0, life := 0.4, dir := Vector2.ZERO, spread := TAU, gravity := 520.0) -> void:
	amount = particles(amount)
	if amount <= 0:
		return
	if _glow == null:
		return
	var base := dir.angle() if dir != Vector2.ZERO else 0.0
	var half := spread * 0.5 if dir != Vector2.ZERO else PI
	for i in clampi(amount, 1, 80):
		var angle := base + randf_range(-half, half)
		var v := Vector2.RIGHT.rotated(angle) * speed * randf_range(0.3, 1.0)
		var l := life * randf_range(0.55, 1.2)
		var hot := Color(minf(2.0, color.r * 1.3 + 0.35), minf(2.0, color.g * 1.3 + 0.3), minf(2.0, color.b * 1.3 + 0.25), 1.0)
		_glow.emit_ex(position, v, l, VfxAtlas.Cell.STREAK, randf_range(2.2, 4.2), 1.0, hot, Color(color.r * 1.4, color.g * 1.4, color.b * 1.4, 0.0),
				gravity, 2.2, 0.0, 0.0, 0.045 + randf() * 0.02)


## 餘燼：小亮點，慢慢往上飄並閃爍，顏色由亮橘漸成暗紅。
func embers(position: Vector2, color: Color, amount := 8, speed := 70.0, life := 1.0, spread := 18.0) -> void:
	amount = particles(amount)
	if amount <= 0:
		return
	if _glow == null:
		return
	for i in clampi(amount, 1, 60):
		var v := Vector2(randf_range(-speed, speed) * 0.6, randf_range(-speed, -speed * 0.2))
		var l := life * randf_range(0.6, 1.3)
		_glow.emit_ex(position + Vector2(randf_range(-spread, spread), randf_range(-spread, spread * 0.5)), v, l, VfxAtlas.Cell.EMBER,
				randf_range(4.0, 8.0), 1.5, Color(color.r * 2.0, color.g * 1.6, color.b * 1.2, 1.0), Color(color.r * 0.9, color.g * 0.25, color.b * 0.1, 0.0),
				-14.0, 0.9, 0.0, 0.0, 0.0, 0.6)


## 煙：柔邊的一團團，由深灰漸漸變大、變淡，緩緩上升。tint＝煙的基本色（預設暗灰藍）。
func smoke(position: Vector2, amount := 6, spread := 14.0, life := 1.1, size := 18.0, tint := Color(0.2, 0.22, 0.28, 0.55)) -> void:
	amount = maxi(1, roundi(float(amount) * PARTICLE_SCALE))
	if _soft == null:
		return
	for i in clampi(amount, 1, 40):
		var v := Vector2(randf_range(-18.0, 18.0), randf_range(-46.0, -14.0))
		_soft.emit_ex(position + Vector2(randf_range(-spread, spread), randf_range(-spread * 0.4, spread * 0.4)), v, life * randf_range(0.7, 1.3),
				VfxAtlas.Cell.PUFF_A if randf() < 0.5 else VfxAtlas.Cell.PUFF_B, size * 0.5, size * randf_range(1.6, 2.4),
				tint, Color(tint.r * 0.7, tint.g * 0.7, tint.b * 0.75, 0.0), -10.0, 1.1, randf() * TAU, randf_range(-0.8, 0.8))


## 火球：發光的團塊向外膨脹，顏色由近白的亮黃漸成橘、深紅再消失；（再疊上 smoke 就是爆炸的雲）。
func fire(position: Vector2, radius: float, color: Color, amount := 8, life := 0.55) -> void:
	amount = maxi(1, roundi(float(amount) * PARTICLE_SCALE))
	if _glow == null:
		return
	for i in clampi(amount, 1, 30):
		var dir := Vector2.RIGHT.rotated(randf() * TAU)
		var v := dir * radius * randf_range(0.8, 3.2)
		var l := life * randf_range(0.65, 1.2)
		_glow.emit_ex(position + dir * radius * randf() * 0.3, v, l, VfxAtlas.Cell.PUFF_A if randf() < 0.5 else VfxAtlas.Cell.PUFF_B,
				radius * 0.8, radius * randf_range(1.5, 2.3),
				Color(minf(1.9, color.r * 1.2 + 0.6), minf(1.7, color.g * 1.2 + 0.4), minf(1.5, color.b * 1.2 + 0.2), 0.55),
				Color(color.r * 0.7, color.g * 0.2, color.b * 0.1, 0.0), -30.0, 3.0, randf() * TAU, randf_range(-2.0, 2.0))


## 碎片：不規則的金屬碎塊，帶重力與自轉，落下時漸漸變暗。
func shards(position: Vector2, color: Color, amount := 6, speed := 200.0, life := 0.9, size := 7.0) -> void:
	amount = maxi(1, roundi(float(amount) * PARTICLE_SCALE))
	if _soft == null:
		return
	for i in clampi(amount, 1, 30):
		var v := Vector2.RIGHT.rotated(randf() * TAU) * speed * randf_range(0.3, 1.0) + Vector2(0, -speed * 0.3)
		var c := Color(color.r * 0.55 + 0.1, color.g * 0.55 + 0.1, color.b * 0.55 + 0.12, 1.0)
		_soft.emit_ex(position, v, life * randf_range(0.7, 1.3), VfxAtlas.Cell.SHARD, size * randf_range(0.6, 1.3), size * 0.5, c,
				Color(c.r * 0.35, c.g * 0.35, c.b * 0.35, 0.0), 620.0, 0.9, randf() * TAU, randf_range(-14.0, 14.0))


## 機器漏油：幾滴深色的油往下掉，不發光。
func oil(position: Vector2, amount := 4, push := Vector2.ZERO) -> void:
	if _soft == null:
		return
	for i in clampi(particles(amount), 1, 12):
		var size := randf_range(1.6, 3.0)
		_soft.emit_ex(position, push * randf_range(0.4, 1.0) + Vector2(randf_range(-22.0, 22.0), randf_range(-50.0, 10.0)), randf_range(0.35, 0.6),
				VfxAtlas.Cell.PUFF_A, size, size * 0.8, OIL_COLOR, Color(OIL_COLOR, 0.0), 560.0, 0.4, randf() * TAU, 0.0)


## 布料脫落：少量暗色碎布沿角色面向外散開，不使用發光層或整件身體碎片。
func cloth_tear(position: Vector2, facing: int) -> void:
	if _soft == null or _container == null or not position.is_finite():
		return
	var amount := particles(6)
	if amount <= 0:
		return
	var direction := -1.0 if facing < 0 else 1.0
	for i in mini(amount, 3):
		var side := direction * (1.0 if i != 1 else -1.0)
		var velocity := Vector2(side * randf_range(24.0, 52.0), randf_range(-62.0, -28.0))
		var life := randf_range(0.32, 0.48)
		_soft.emit_ex(position, velocity, life, VfxAtlas.Cell.SHARD, randf_range(2.6, 4.2), 1.0,
				CLOTH_TEAR_COLOR, Color(CLOTH_TEAR_COLOR.r, CLOTH_TEAR_COLOR.g, CLOTH_TEAR_COLOR.b, 0.0), 110.0, 2.8,
				randf() * TAU, randf_range(-4.5, 4.5))


## 碰撞的閃光：一瞬間迸開的尖芒加一圈光暈（槍口、擊殺、鎖定）。
func flare(position: Vector2, color: Color, size := 40.0, life := 0.14) -> void:
	size *= FLARE_SCALE
	if _glow == null:
		return
	# 霰彈五顆同時打在一個人身上只亮一個，疊起來會整片白。
	var now := Engine.get_physics_frames()
	if now - _flare_frame <= 2 and position.distance_to(_flare_at) < FLARE_MERGE:
		return
	_flare_frame = now
	_flare_at = position
	var flash := Settings.flash_scale()
	_glow.emit_ex(position, Vector2.ZERO, life, VfxAtlas.Cell.FLARE, size * 0.6, size, Color(minf(1.5, color.r * 1.2 + 0.25), minf(1.5, color.g * 1.2 + 0.22), minf(1.5, color.b * 1.2 + 0.18), 0.85 * flash),
			Color(color.r, color.g, color.b, 0.0), 0.0, 0.0, randf() * TAU)
	_glow.emit_ex(position, Vector2.ZERO, life * 1.4, VfxAtlas.Cell.GLOW, size * 0.6, size * 1.3, Color(color.r, color.g, color.b, 0.45 * flash),
			Color(color.r, color.g, color.b, 0.0), 0.0, 0.0)


## 被推開的空氣：幾縷淡淡的水氣往四周散，沒有圓圈（NE-580）。strength 是濃淡（0.02～0.04）。
func shock(position: Vector2, radius := 60.0, strength := 0.04, color := Palette.WARNING, time := 0.5) -> void:
	if _sprites == null:
		return
	var tint := SpriteField.premultiplied(DUST_COLOR.lerp(color, 0.35), clampf(strength * 9.0, 0.1, 0.32))
	var turn := randf() * TAU
	for i in particles(SHOCK_PUFFS):
		var out := Vector2.from_angle(turn + TAU * i / SHOCK_PUFFS * 2.0 + randf_range(-0.3, 0.3))
		_sprites.emit(&"smoke", position + out * radius * 0.25, out * radius / maxf(0.1, time) * 1.3, time * randf_range(0.8, 1.2), radius * 0.2, radius * 0.55, tint, Color(0.0, 0.0, 0.0, 0.0),
				out.angle(), randf_range(-1.0, 1.0), 0.0, 3.0, 0.0, INF, randf() < 0.5, 0.6)


## 電弧：從一點到另一點的閃電（可帶分支）。
func arc(from: Vector2, to: Vector2, color := Palette.CYAN, life := 0.18, width := 1.6, jag := 0.14, branches := 1) -> void:
	if _arcs != null:
		_arcs.emit_arc(from, to, color, life, width, jag, branches)


## 電弧簇：從一點向四周打出 count 道短閃電（敵人被電、機械爆炸）。
func lightning(position: Vector2, color := Palette.CYAN, count := 5, reach := 36.0, life := 0.2) -> void:
	count = maxi(1, roundi(float(count) * PARTICLE_SCALE))
	for i in count:
		var angle := randf() * TAU
		arc(position, position + Vector2.RIGHT.rotated(angle) * reach * randf_range(0.5, 1.2), color, life * randf_range(0.7, 1.2), 1.4, 0.2, 1)


## 命中火花：沿 normal 方向噴出的錐形火花（HDR 發光），加一個小星芒與光暈。
func impact(position: Vector2, normal: Vector2, color: Color, amount := 6) -> void:
	if _glow == null:
		return
	var base := normal.normalized() if normal.length_squared() > 0.0001 else Vector2.UP
	sparks(position, color, amount + 2, 300.0, 0.3, base, 1.5, 420.0)
	flare(position, color, 12.0 + float(amount), 0.07)


## 全方向爆散（擊殺、受傷、裝甲剝落）：火花、一圈光暈，量大時加星芒。
func burst(position: Vector2, color: Color, amount := 8, speed := 120.0, lifetime := 0.35) -> void:
	if _glow == null:
		return
	sparks(position, color, amount, speed * 1.4, lifetime * 1.2)
	_glow.emit_ex(position, Vector2.ZERO, lifetime * 0.5, VfxAtlas.Cell.GLOW, 6.0, 12.0 + float(amount) * 1.1, Color(color.r * 1.3, color.g * 1.3, color.b * 1.3, 0.3),
			Color(color.r, color.g, color.b, 0.0), 0.0, 0.0)
	if amount >= 12:
		flare(position, color, 20.0 + float(amount), 0.1)


## 彈殼拋出（往射擊反方向上方）；look 是開槍的樣子（GunFx.look_for），圖集遺失時退回小碎片。
func casing(position: Vector2, facing: int, look := {}) -> void:
	EventBus.world_noise.emit(position, 1.0)  # 每一發子彈都會拋彈殼：當作一聲槍響（NE-240，附近的人會縮一下）
	if _soft == null or GunFx.eject(look, position, facing, floor_y_below(position, 120.0)):
		return
	var velocity := Vector2(-facing * randf_range(40.0, 80.0), randf_range(-140.0, -90.0))
	_soft.emit_ex(position, velocity, 0.55, VfxAtlas.Cell.SHARD, 4.5, 4.5, Color("e8c060"), Color(0.9, 0.7, 0.3, 0.0), 600.0, 0.5, randf() * TAU, randf_range(-18.0, 18.0))


## 揚塵（起跳、落地、衝刺、急停）：柔邊的灰塵團，往兩側擴散。
func dust(position: Vector2, amount := 5, spread_x := 50.0) -> void:
	if _sprites == null:
		return
	# 貼著地面往兩側滑開的薄塵：扁、淡、很快散掉，不會在腳邊浮成一顆球，也不會垂到地板正面（BG-141）。
	var shade := GunFx.ambient_shade()
	var first := SpriteField.premultiplied(DUST_COLOR * shade, 0.2)
	for i in particles(mini(amount, 6)):
		var side := 1.0 if i % 2 == 0 else -1.0
		var velocity := Vector2(side * spread_x * randf_range(0.5, 1.5), randf_range(-5.0, 0.0))
		var size := randf_range(9.0, 14.0)
		_sprites.emit(&"smoke", position + Vector2(side * randf_range(1.0, 6.0), ShadowPaint.LIP), velocity, randf_range(0.35, 0.65), size, size * randf_range(1.9, 2.6),
				first, Color(0.0, 0.0, 0.0, 0.0), 0.0, 0.0, 0.0, 3.6, 0.0, INF, randf() < 0.5, 0.26, Callable(), -1, true)


## 把一個短生命週期的節點（例如脫落的裝甲片）放進世界特效層。沒有綁定關卡時直接釋放。
func add_world_node(node: Node2D) -> bool:
	if _container == null:
		node.queue_free()
		return false
	_place_world_node.call_deferred(node, _container.get_instance_id())
	return true


## 排隊到真正放進場景之間關卡可能已經收掉：沒有地方放就釋放，不留下沒人管的節點，也把佔用的名額還回去。
func _place_world_node(node: Variant, container_id: int) -> void:
	if not is_instance_valid(node):
		return
	var container := instance_from_id(container_id) as Node2D
	if container != null and not container.is_queued_for_deletion():
		container.add_child(node)
		return
	if node is RigDebris:
		(node as RigDebris).cancel()
	node.queue_free()


## 雨滴落地的小水花。
func splash(position: Vector2) -> void:
	if _glow == null:
		return
	for i in 2:
		var velocity := Vector2(randf_range(-40.0, 40.0), randf_range(-70.0, -35.0))
		_glow.emit_ex(position, velocity, randf_range(0.14, 0.24), VfxAtlas.Cell.STREAK, 3.0, 1.0, Color(0.8, 0.9, 1.3, 0.55), Color(0.7, 0.8, 1.0, 0.0), 500.0, 1.0, 0.0, 0.0, 0.05)


## 緩慢上升的蒸汽。
func steam(position: Vector2) -> void:
	if _soft == null:
		return
	var velocity := Vector2(randf_range(-6.0, 6.0), randf_range(-38.0, -22.0))
	_soft.emit_ex(position, velocity, randf_range(1.2, 2.0), VfxAtlas.Cell.PUFF_B, randf_range(8.0, 12.0), randf_range(22.0, 34.0),
			Color(0.78, 0.82, 0.92, 0.2), Color(0.75, 0.78, 0.9, 0.0), -6.0, 0.4, randf() * TAU, randf_range(-0.4, 0.4))


## 排氣孔噴發：比一般蒸汽更猛、更高、更大團。
func steam_jet(position: Vector2) -> void:
	if _soft == null:
		return
	var velocity := Vector2(randf_range(-16.0, 16.0), randf_range(-78.0, -50.0))
	_soft.emit_ex(position, velocity, randf_range(0.9, 1.5), VfxAtlas.Cell.PUFF_B, randf_range(8.0, 12.0), randf_range(26.0, 40.0),
			Color(0.82, 0.86, 0.95, 0.26), Color(0.75, 0.78, 0.9, 0.0), -10.0, 0.5, randf() * TAU, randf_range(-0.5, 0.5))


# ---------------------------------------------------------------------------
# 光源與爆炸
# ---------------------------------------------------------------------------

## 短暫閃光（槍口、爆炸、終結技）。光源池循環使用，不會無限增加。
func flash_light(position: Vector2, color: Color, radius: float, energy: float, duration: float, hold := 0.0) -> void:
	if _lights.is_empty():
		return
	var scale := maxf(0.05, radius * 2.0 / LightKit.TEXTURE_SIZE)
	var index := _lit_near(position, color, radius, scale)
	if index < 0:
		index = _next_light
		_next_light = (_next_light + 1) % _lights.size()
	var light := _lights[index]
	if not is_instance_valid(light):
		return
	var previous := _light_tweens[index]
	if previous != null and previous.is_valid():
		previous.kill()
	light.global_position = position
	light.color = color
	light.texture_scale = scale
	# 貼近玩家的閃光不能把白色頭髮照成一團白（NE-213）。
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var near := player != null and player.global_position.distance_to(position) < radius * 0.6
	energy = LightKit.capped_flash_energy(energy, near)
	if near:
		energy = clampf(LightKit.NEAR_CHARACTER_FLASH_CAP - _lit_around(position, radius, index), minf(energy, 0.2), energy)
	light.energy = energy
	light.enabled = true
	var tween := light.create_tween()
	if hold > 0.0:
		tween.tween_interval(hold)
	tween.tween_property(light, "energy", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(light.set.bind("enabled", false))
	_light_tweens[index] = tween


## 同一處還亮著的同一種閃光（-1＝沒有）：散彈一次打中五顆只用一盞。引擎每個物件最多吃 16 盞燈，
## 多出來的會把遠處的路燈擠掉，背景就黑一下。
func _lit_near(position: Vector2, color: Color, radius: float, scale: float) -> int:
	for i in _lights.size():
		var light := _lights[i]
		if is_instance_valid(light) and light.enabled and light.color.is_equal_approx(color) and is_equal_approx(light.texture_scale, scale) \
				and light.global_position.distance_to(position) < radius * 0.5:
			return i
	return -1


## 附近其他還亮著的閃光加起來多亮：命中、擊倒、倒下三盞同時亮在主角身上時，總和不超過一盞的上限。
func _lit_around(position: Vector2, radius: float, except: int) -> float:
	var sum := 0.0
	for i in _lights.size():
		var light := _lights[i]
		if i != except and is_instance_valid(light) and light.enabled and light.global_position.distance_to(position) < radius:
			sum += light.energy
	return sum


## 命中與擊殺的短暫點光：命中是小而冷的白青光，擊殺更大更暖。
func _on_hit_confirmed(world_position: Vector2, killed: bool) -> void:
	if killed:
		flash_light(world_position, Palette.WARNING, 80.0, 1.1, 0.2)
	else:
		flash_light(world_position, Palette.CYAN.lerp(Palette.WHITE, 0.5), 48.0, 0.9, 0.1)


## 範圍爆炸（延後一影格生效，避免在物理回呼中查詢空間）。damage = 0 時只有視覺。burning 為 false 是重物砸在地上：同樣的範圍與傷害，只有推開的塵土、碎塊與悶響，沒有火。
func explosion(position: Vector2, radius: float, damage: int, team: Combat.Team, source_id: StringName, color := Palette.WARNING, burning := true) -> void:
	EventBus.world_noise.emit(position, clampf(radius / 30.0, 1.5, 3.0))
	if _container == null:
		return
	# 附近會搖的擺設被震得往外擺（BG-64）。
	get_tree().call_group(SwayKick.GROUP, &"blast", position, radius)
	get_tree().call_group(PropImpact.GROUP, &"blast", position, radius)
	var blast := Explosion.new()
	blast.radius = radius
	blast.damage = damage
	blast.team = team
	blast.source_id = source_id
	blast.color = color
	blast.position = position
	_container.add_child.call_deferred(blast)
	if not _explosion_visual(position, radius, color, burning):
		return  # keep both damage teams, but emit their visual/audio/flash only once
	if not burning:
		Feel.shake_strength(clampf(radius / 6.0, 2.0, 8.0), 0.25)
		Sfx.play(&"melee_maul_hit_heavy", -2.0, 0.1)
		return
	# 爆炸照亮四周：整個環境光被帶亮（爆炸越大越亮），再加一盞以爆炸為中心的暖光照近處的地面與角色；
	# 兩者都跟火球一樣久，火球還亮著的時候四周不會先暗掉。
	flash_light(position, color.lerp(Palette.DANGER, BLAST_LIGHT_WARMTH), radius * BLAST_LIGHT_REACH, BLAST_LIGHT_ENERGY * Settings.flash_scale(), BLAST_FIRE_TIME * 0.6, BLAST_FIRE_TIME * 0.5)
	EventBus.ambient_flash_requested.emit(color.lerp(Palette.WHITE, 0.3), clampf(0.08 + radius / 260.0, 0.12, 0.32), BLAST_FIRE_TIME)
	Feel.shake_strength(clampf(radius / 6.0, 2.0, 8.0), 0.25)
	Sfx.play(&"explosion_small" if radius < SMALL_EXPLOSION_RADIUS else &"explosion", -2.0, 0.1)
	Music.duck(-3.5 if radius < SMALL_EXPLOSION_RADIUS else -6.0, 0.35)


## 爆炸的視覺：一兩格白黃色的閃光，接著是翻滾的濃煙、縫裡透出暗橘色的火，火先熄、煙往上散；
## 地面的塵土往兩側推開，碎塊飛出去落地，落點冒一點煙。在空中炸開時另有幾段很淡的氣浪，沒有圓圈。
func _explosion_visual(position: Vector2, radius: float, color: Color, burning := true) -> bool:
	if _glow == null:
		return false
	# 同一處同時間的第二次爆炸（玩家陣營與敵人陣營各炸一次）只畫一次。
	var now := GameClock.msec()
	if now - _last_blast_msec < 60 and position.distance_to(_last_blast_position) < 4.0:
		return false
	_last_blast_msec = now
	_last_blast_position = position
	var r := maxf(8.0, radius)
	var floor_y := _floor_below(position, r * BLAST_GROUND_REACH)
	var grounded := not is_nan(floor_y)
	if not burning:
		SlamFx.land(position, r)
		return true
	fireball(position, r, color, floor_y if grounded else INF)
	if grounded:
		# 地面反光：一道壓扁的暖光貼在地上，跟火一起退。
		var reach := r * 2.6
		_glow.emit_ex(Vector2(position.x + reach * 0.5, floor_y), Vector2(1.0, 0.0), BLAST_FIRE_TIME, VfxAtlas.Cell.GLOW, r * 0.2, r * 0.1,
				Color(color.r, color.g * 0.7, color.b * 0.4, 0.4 * Settings.flash_scale()), Color(color.r, color.g * 0.5, color.b * 0.3, 0.0), 0.0, 0.0, 0.0, 0.0, reach, 0.0, 0.3)
		_blast_ground(Vector2(position.x, floor_y), r)
	sparks(position, color, 9, r * 7.0, 0.35, Vector2.UP if grounded else Vector2.ZERO, PI * 0.9)
	embers(position, color, 5, r * 1.0, 0.9, r * 0.4)
	GunFx.chips(BLAST_DEBRIS, particles(6), position, Vector2.UP, color, r * 0.9)  # 碎片跑得比火快，從火球外緣飛出去
	if not grounded and LightQuality.tier() != LightQuality.Tier.LOW:  # 貼地的爆炸由推開的塵土交代
		shock(position, r * 1.9, 0.022, DUST_COLOR, 0.16)
	return true


## 火球：翻滾的火，火先熄，煙留下來。floor_y＝腳下的地面（INF＝在空中）：只往上半邊炸開，火與煙都不會蓋到地面以下。
## 冷色的爆炸（被打回去的、電能的）用同一組圖的冷色版，看得出是誰的。
func fireball(position: Vector2, radius: float, color: Color, floor_y := INF) -> void:
	if _sprites == null:
		return
	var grounded := floor_y < INF
	var warm := color.h <= 0.2 or color.h >= 0.92
	var centre := position + Vector2(0.0, -radius * 0.1) if grounded else position
	if not warm or not _fire.burst(centre, radius, floor_y):
		_smoky_fireball(centre, radius, warm, floor_y)
	var heat := BLAST_HEAT if warm else Color(color.r * 0.5, color.g * 0.7, color.b)
	_glow.emit_ex(centre, Vector2.ZERO, BLAST_HEAT_TIME, VfxAtlas.Cell.GLOW, radius * 1.3, radius * 1.7, Color(heat, 0.6 * Settings.flash_scale()), Color(heat, 0.0))
	# 起爆的一兩格：中間燒得白黃，邊緣還看得到火的形狀。
	var core := Color(1.5, 1.2, 0.7) if warm else Color(0.8, 1.2, 1.5)
	_glow.emit_ex(centre, Vector2.ZERO, BLAST_CORE_TIME, VfxAtlas.Cell.GLOW, radius * 0.8, radius * 1.0, Color(core, 0.95 * Settings.flash_scale()), Color(heat, 0.3 * Settings.flash_scale()))


## 地上留一片油火，越燒越小；at 是地面上的點。只是畫面，不傷人。
func burn_ground(at: Vector2, half: float, seconds: float, delay := 0.0) -> void:
	if _fire != null:
		_fire.pool(at, half, seconds, delay)


## 一口就噴完的火：碰到牆停在牆前，貼著地的不會穿過地面（FireFx.gust）。
func gust(from: Vector2, direction: Vector2, reach: float, spread: float, count: int, size: float) -> void:
	if _fire == null or _container == null:
		return
	_floor_query.from = from
	_floor_query.to = from + direction * reach
	var hit := _container.get_world_2d().direct_space_state.intersect_ray(_floor_query)
	_fire.gust(from, direction, reach, spread, count, size, from.distance_to(hit["position"]) if not hit.is_empty() else INF, floor_y_below(from, 60.0))


## 身上帶電：短電弧沿著手腳竄，強度 1 → 0 越來越稀疏。每個物理格呼叫一次，停止呼叫就沒了。沒有骨架就在 bounds 裡竄。
func shock_body(bounds: Rect2, strength: float, rig: CharacterRig = null) -> void:
	if randf() > strength * SHOCK_RATE:
		return
	var a := bounds.position + bounds.size * Vector2(randf(), randf())
	var b := bounds.position + bounds.size * Vector2(randf(), randf())
	var limb: Array = FirePuffs.LIMBS[randi_range(1, FirePuffs.LIMBS.size() - 1)]
	if is_instance_valid(rig) and rig.is_valid() and rig.has_bone(limb[0]) and rig.has_bone(limb[1]):
		var side := (randf_range(-1.5, 1.5)) * float(limb[2])
		a = rig.bone(limb[0]).global_position + Vector2(side, 0.0)
		b = rig.bone(limb[1]).global_position - Vector2(side, 0.0)
	arc(a, b, SHOCK_COLOR, 0.07)


## 裝油的東西炸開後，正下方的地面留一片油火；底下沒有地面就沒有。
func spill_fire(position: Vector2, radius: float) -> void:
	var floor_y := _floor_below(position, radius)
	if not is_nan(floor_y):
		burn_ground(Vector2(position.x, floor_y), radius * 0.45, 2.2)


## 火球的另一種畫法：柔邊的煙團疊同形狀的火。冷色的爆炸，和火的畫法沒有自己的火球時用。
func _smoky_fireball(centre: Vector2, radius: float, warm: bool, floor_y: float) -> void:
	var grounded := floor_y < INF
	var low := LightQuality.tier() == LightQuality.Tier.LOW
	var lumps := (3 if low else 5) if radius < SMALL_EXPLOSION_RADIUS else (4 if low else 7)
	var arc_from := PI if grounded else 0.0
	var arc_span := PI if grounded else TAU
	var soot := SpriteField.premultiplied(BLAST_SMOKE * maxf(0.7, GunFx.ambient_shade()), 0.94)
	var burning := SpriteField.premultiplied(Color.WHITE, 1.0, 1.2)
	var gone := Color(0.0, 0.0, 0.0, 0.0)
	var fires: Array[Array] = []
	for i in lumps:
		var dir := Vector2.RIGHT.rotated(arc_from + arc_span * (float(i) + randf_range(0.15, 0.85)) / float(lumps))
		if grounded and i == lumps / 2:
			dir = Vector2.ZERO  # 正中間這一團留在原地貼著地面燒，其他的往外散開後底下才不會空一塊
		var at := centre + dir * radius * randf_range(0.08, 0.34)
		var velocity := dir * radius * randf_range(1.1, 2.3) + Vector2(0.0, -radius * 0.35 if dir.y < 0.0 and grounded else 0.0)
		var life := BLAST_SMOKE_TIME * randf_range(0.7, 1.12)
		var from := radius * randf_range(0.6, 0.85)
		var to := radius * randf_range(1.1, 1.5)
		var turn := randf_range(-0.5, 0.5)
		var spin := randf_range(-0.5, 0.5)
		var variant := randi() % 64
		var mirrored := i % 2 == 1
		if mirrored:
			turn += PI  # 上下翻再轉半圈＝左右相反；火在下、煙在上不變
		_sprites.emit(&"blast_smoke", at, velocity, life, from, to, soot, gone, turn, spin, -20.0, 4.2, 0.3, floor_y, mirrored, 1.0, Callable(), variant, grounded)
		fires.append([at, velocity, life * BLAST_BURN, from, lerpf(from, to, 1.0 - pow(1.0 - BLAST_BURN, 2.0)), turn, spin, variant, mirrored])
	for f in fires:  # 火疊在所有的煙上面，火球才是一整團在燒
		_sprites.emit(&"blast_fire" if warm else &"blast_fire_cold", f[0], f[1], f[2], f[3], f[4], burning, gone, f[5], f[6], -20.0, 4.2, 0.3, floor_y, f[8], 1.0, Callable(), f[7], grounded)


## 爆炸推開的地面塵土，與碎塊落地後冒的幾縷煙。
func _blast_ground(at: Vector2, radius: float) -> void:
	var shade := GunFx.ambient_shade()
	var first := SpriteField.premultiplied(DUST_COLOR * maxf(BLAST_DUST_SHADE, shade), 0.62)  # 被火光照亮，再暗的地方也看得到
	for i in particles(12):
		var side := 1.0 if i % 2 == 0 else -1.0
		var size := radius * randf_range(0.35, 0.55)
		_sprites.emit(&"smoke", at + Vector2(side * radius * randf_range(0.1, 0.5), 0.0), Vector2(side * radius * randf_range(3.0, 7.0), randf_range(-8.0, 0.0)),
				randf_range(0.55, 1.0), size, size * randf_range(2.0, 2.8), first, Color(0.0, 0.0, 0.0, 0.0), 0.0, 0.0, 0.0, 4.2, 0.1, INF, randf() < 0.5, 0.3, Callable(), -1, true)
	if LightQuality.tier() == LightQuality.Tier.LOW:
		return
	for i in 3:
		_sprites.emit(&"wisp", at + Vector2(radius * randf_range(-1.1, 1.1), -1.0), Vector2(randf_range(-3.0, 3.0), randf_range(-20.0, -12.0)), randf_range(1.0, 1.4), 7.0, randf_range(16.0, 24.0),
				SpriteField.premultiplied(DUST_COLOR * shade * 0.7, 0.4), Color(0.0, 0.0, 0.0, 0.0), randf_range(-1.9, -1.2), randf_range(-0.3, 0.3), -5.0, 0.8)


## position 正下方 reach 像素內的地面高度；沒有地面回傳 INF（會落地的特效用）。
func floor_y_below(position: Vector2, reach: float) -> float:
	var y := _floor_below(position, reach)
	return INF if is_nan(y) else y


## position 正下方 reach 像素內的地面高度（世界座標）；沒有地面回傳 NAN。
func _floor_below(position: Vector2, reach: float) -> float:
	if _container == null or not _container.is_inside_tree():
		return NAN
	_floor_query.from = position + Vector2(0.0, -2.0)
	_floor_query.to = position + Vector2(0.0, reach)
	var hit := _container.get_world_2d().direct_space_state.intersect_ray(_floor_query)
	return (hit["position"] as Vector2).y if not hit.is_empty() else NAN
