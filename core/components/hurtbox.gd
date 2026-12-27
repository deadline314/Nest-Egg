class_name Hurtbox
extends Area2D
## 受擊框：被動區域，接收攻擊後轉交 HealthComponent。
## 可設定 guard（格擋判定）實作盾牌、玩家格擋與完美反彈等防禦機制。

enum Result { IGNORED, BLOCKED, REFLECTED, DAMAGED }
## guard 回呼的回傳值：不格擋／格擋（攻擊無效）／反彈（子彈改由我方擁有並飛回）／打不到（當作沒碰到，子彈照樣往前飛）。
enum Guard { NONE, BLOCK, REFLECT, MISS }

signal hit_received(info: DamageInfo)
signal hit_blocked(info: DamageInfo)
signal hit_reflected(info: DamageInfo)

var team: Combat.Team = Combat.Team.ENEMY
var health: HealthComponent
## 格擋判定回呼：func(info: DamageInfo) -> Hurtbox.Guard。未設定則不格擋。
var guard: Callable = Callable()
## 反彈子彈時的飛行方向（例如玩家的準星方向）；零向量代表原路彈回。
var reflect_direction: Vector2 = Vector2.ZERO
## 彈回去的子彈從哪一點飛出去（擋下它的武器碰到的地方）；INF＝就在原地。
var reflect_from := Vector2.INF
## 要反彈的子彈先問它（傳入 Projectile）：回傳 true 表示已經接走，不照 reflect_direction 彈。
var catcher := Callable()
## 身體前面有東西擋著（架起來的武器）：func(from: Vector2, motion: Vector2) -> Vector2，子彈這一格會碰到它的點，碰不到是 INF。
## 沒有設定就只在碰到身體時判定。covered 是現在有這個設定的受擊框（只有玩家）。
var cover := Callable():
	set(value):
		cover = value
		covered = self
static var covered: Hurtbox
## 擋下攻擊時由擁有者自己播放格擋回饋（例如玩家的盾：普通格擋、破防各有聲音與火花），子彈就不再另外播一份。
var presents_own_guard_feedback := false
## 傷害倍率（例如頭目露出弱點時 > 1）。部位受擊框（頭、核心）再乘上自己的倍率。
var damage_scale: float = 1.0
## 部位受擊框：掛在整體受擊框（main）底下，共用同一份生命與格擋，部位 id 與倍率各自設定。
## 同一個攻擊命中重疊的部位時，取 parts 排在前面的（較小、較重要的部位），而且只算一次傷害。
var part_id: StringName = &""
## 命中材質（data/feel/materials.json 的 id）；空字串＝用整體受擊框的，再沒有就用 generic。
var hit_material: StringName = &""
var main: Hurtbox
var parts: Array[Hurtbox] = []
## 近戰是否分部位：一般敵人近戰打整體（不吃頭部倍率）；有裝甲與弱點窗口的頭目設為 true，近戰碰到打開的部位就打那個部位。
var parts_take_melee := false
## 紙箱之類擋不住子彈的東西：算打中，子彈照樣飛過去打後面的人。
var lets_bullets_through := false
## 身體現在的外形（NE-599）。有值時長方形只用來粗篩，子彈、刀、爆炸有沒有碰到以它為準；沒有就只看長方形。
var outline: BodyOutline
## 停用時不會被任何攻擊判定到（透過 deferred 切換，物理回呼中呼叫也安全）。
var enabled: bool = true:
	set(value):
		enabled = value
		set_deferred(&"monitorable", value)

var _around: Hurtbox  ## 包住每個姿勢的大框，子彈只碰這個
var _shape: RectangleShape2D
var _shape_node: CollisionShape2D


## 受擊框的中心（世界座標）；Area 本身在腳底，形狀有位移，距離與角度判定用這個。
func center() -> Vector2:
	return _shape_node.global_position if _shape_node != null else global_position


func material_id() -> StringName:
	if hit_material != &"":
		return hit_material
	return main.material_id() if main != null and main != self else &""


func setup(p_team: Combat.Team, p_health: HealthComponent, size: Vector2, offset := Vector2.ZERO) -> void:
	team = p_team
	health = p_health
	collision_layer = Layers.PLAYER_HURTBOX if team == Combat.Team.PLAYER else Layers.ENEMY_HURTBOX | Layers.ENEMY_BULLET_TARGET
	collision_mask = 0
	monitoring = false
	monitorable = true
	_shape = RectangleShape2D.new()
	_shape_node = CollisionShape2D.new()
	_shape_node.shape = _shape
	add_child(_shape_node)
	resize(size, offset)


func resize(size: Vector2, offset: Vector2) -> void:
	if _shape == null:
		return
	_shape.size = size
	_shape_node.position = offset


## 這個受擊框所屬的整體（部位回傳它的 main，整體回傳自己）。
func root() -> Hurtbox:
	return main if main != null else self


## 新增一個部位受擊框（排在前面的優先）：共用生命與格擋，位置與大小自己設，之後用 move_part 跟著動作移動。
func add_part(id: StringName, size: Vector2, offset: Vector2, scale: float) -> Hurtbox:
	var part := Hurtbox.new()
	part.main = self
	part.part_id = id
	part.damage_scale = scale
	add_child(part)
	part.setup(team, health, size, offset)
	part.guard = guard
	parts.append(part)
	if outline != null:
		part.collision_layer = Layers.ENEMY_HURTBOX
	return part


## 改用身體的外形判定。reach 是子彈要開始細算的範圍（受擊框本地座標），要包得住每個姿勢。
func use_outline(shape: BodyOutline, reach: Rect2) -> void:
	outline = shape
	for box: Hurtbox in [self] + parts:
		box.collision_layer = Layers.ENEMY_HURTBOX
	_around = Hurtbox.new()
	_around.name = "BulletReach"
	_around.main = self
	add_child(_around)
	_around.setup(team, health, reach.size, reach.get_center())
	_around.collision_layer = Layers.ENEMY_BULLET_TARGET


## 身體變得比原本長（趴下來爬）時，改變子彈開始細算的範圍。
func set_reach(reach: Rect2) -> void:
	if _around != null:
		_around.resize(reach.size, reach.get_center())


## 長方形的四個角（世界座標）。
func corners() -> PackedVector2Array:
	if _shape_node == null:
		return PackedVector2Array()
	var half := _shape.size * 0.5
	return _shape_node.global_transform * PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])


## 判定形狀中心（受擊框本地座標）。
func shape_offset() -> Vector2:
	return _shape_node.position if _shape_node != null else Vector2.ZERO


func move_part(part: Hurtbox, offset: Vector2, turn := 0.0) -> void:
	if part._shape_node != null:
		part._shape_node.position = offset
		part._shape_node.rotation = turn


## 攻擊命中的位置落在哪個部位：依 parts 順序找第一個包含該點的部位；都沒有才四周放寬 margin 再找一次（補償子彈有大小），還是沒有就是整體。
func resolve_at(point: Vector2, margin := 3.0) -> Hurtbox:
	var owner_box := root()
	for room: float in [0.0, margin]:
		for part in owner_box.parts:
			if part.enabled and part.contains_point(point, room):
				return part
	return owner_box


## 子彈命中用：先看接觸點；接觸點只碰到整體時，沿著子彈的行進方向、只在同一個整體受擊框裡往前找，
## 取路徑上最先碰到的啟用部位（例如藏在身體框裡的外露核心）。is_blocked(from, to) 回傳 true 代表這段路徑先被牆或其他目標擋住，
## 此時維持整體命中。沒有方向（近戰、爆炸）的呼叫者繼續用 resolve_at。
func resolve_along(point: Vector2, direction: Vector2, margin := 3.0, is_blocked := Callable()) -> Hurtbox:
	var owner_box := root()
	var at_point := resolve_at(point, margin)
	if at_point != owner_box or owner_box.parts.is_empty() or direction.length_squared() < 0.000001:
		return at_point
	var span := owner_box._segment_span(point, direction.normalized(), 0.0)
	if span.y <= 0.0:
		return owner_box
	var end := point + direction.normalized() * span.y
	var best := owner_box
	var best_t := INF
	for part in owner_box.parts:
		if not part.enabled:
			continue
		var t := part._segment_span(point, end - point, margin).x
		if t >= 0.0 and t <= 1.0 and t < best_t:
			best = part
			best_t = t
	if best != owner_box and is_blocked.is_valid() and bool(is_blocked.call(point, point.lerp(end, best_t))):
		return owner_box
	return best


## 射線 origin + motion·t 與判定形狀（四周放寬 margin）的交集區間 (t 進入, t 離開)；沒有交集回傳 (-1, -1)。
## 進入點在起點之前時 t 進入為 0。轉到形狀的本地座標計算，翻面、縮放與旋轉都正確。
func _segment_span(origin: Vector2, motion: Vector2, margin: float) -> Vector2:
	const NONE := Vector2(-1.0, -1.0)
	if _shape_node == null or _shape == null:
		return NONE
	var inv := _shape_node.global_transform.affine_inverse()
	var from := inv * origin
	var step := inv.basis_xform(motion)
	var half := _shape.size * 0.5 + Vector2(margin, margin)
	var t_in := 0.0
	var t_out := INF
	for axis in 2:
		var o := from[axis]
		var d := step[axis]
		if absf(d) < 0.000001:
			if absf(o) > half[axis]:
				return NONE
			continue
		var t1 := (-half[axis] - o) / d
		var t2 := (half[axis] - o) / d
		t_in = maxf(t_in, minf(t1, t2))
		t_out = minf(t_out, maxf(t1, t2))
	if t_out < t_in or t_out < 0.0:
		return NONE
	return Vector2(t_in, t_out)


## 受擊範圍內最靠近 point 的一點（世界座標）：近戰命中回饋放在這裡，打頭就在頭、打身體就在身體，不會落在敵人腳底的原點。
func closest_point(point: Vector2) -> Vector2:
	if outline != null:
		var at := outline.closest_point(point)
		if at.is_finite():
			return at
	if _shape_node == null:
		return global_position
	var xf := _shape_node.global_transform
	var local := xf.affine_inverse() * point
	var half := _shape.size * 0.5
	return xf * Vector2(clampf(local.x, -half.x, half.x), clampf(local.y, -half.y, half.y))


## 從 from 沿 direction 射進受擊範圍的第一個點（世界座標）；射線碰不到時退回最近點。子彈選中身體深處的部位時，回饋放在部位上。
func entry_point(from: Vector2, direction: Vector2) -> Vector2:
	if _shape_node == null or direction.length_squared() < 0.000001:
		return closest_point(from)
	var xf := _shape_node.global_transform
	var inv := xf.affine_inverse()
	var o := inv * from
	var d := inv.basis_xform(direction)
	var half := _shape.size * 0.5
	var t_min := 0.0
	var t_max := INF
	for axis in 2:
		if absf(d[axis]) < 0.000001:
			if absf(o[axis]) > half[axis]:
				return closest_point(from)
			continue
		var t1 := (-half[axis] - o[axis]) / d[axis]
		var t2 := (half[axis] - o[axis]) / d[axis]
		t_min = maxf(t_min, minf(t1, t2))
		t_max = minf(t_max, maxf(t1, t2))
	if t_min > t_max:
		return closest_point(from)
	return xf * (o + d * t_min)


func contains_point(point: Vector2, margin := 0.0) -> bool:
	if outline != null:
		return outline.closest_point(point, margin + 0.01).is_finite()
	if _shape_node == null:
		return false
	var local := _shape_node.global_transform.affine_inverse() * point
	return absf(local.x) <= _shape.size.x * 0.5 + margin and absf(local.y) <= _shape.size.y * 0.5 + margin


## Conservative world bounds for a batch of weapon contacts. Empty bounds disable the prefilter.
func contact_bounds() -> Rect2:
	if outline != null:
		return outline.bounds()
	if _shape_node == null or _shape == null:
		return Rect2()
	var transform := _shape_node.global_transform
	var squared_scale := transform.x.length_squared() + transform.y.length_squared()
	var determinant := absf(transform.determinant())
	if not transform.is_finite() or not is_finite(determinant) or determinant <= squared_scale * 0.000001:
		return Rect2()
	var bounds := transform * Rect2(-_shape.size * 0.5, _shape.size)
	if not bounds.position.is_finite() or not bounds.end.is_finite() or not bounds.has_area():
		return Rect2()
	# Leave room for floating-point differences between world bounds and inverse point transforms.
	var magnitude := bounds.position.abs().max(bounds.end.abs())
	var rounding_margin := maxf(magnitude.x, magnitude.y) * (squared_scale / determinant) * 0.000002
	return bounds.grow(maxf(0.001, rounding_margin))


## Actual contact with a world-space triangle; INF means no overlap. No shape queries or allocations.
## Used by weapon silhouettes and their previous-to-current physics sweeps.
func triangle_contact(a: Vector2, b: Vector2, c: Vector2) -> Vector2:
	if _shape_node == null or _shape == null:
		return Vector2.INF
	if not a.is_finite() or not b.is_finite() or not c.is_finite():
		return Vector2.INF
	if outline != null:
		return outline.contact(PackedVector2Array([a, b, c]))
	var xf := _shape_node.global_transform
	var determinant := xf.determinant()
	if not xf.is_finite() or not is_finite(determinant) or determinant == 0.0:
		return Vector2.INF
	var inverse := xf.affine_inverse()
	var la := inverse * a
	var lb := inverse * b
	var lc := inverse * c
	if not inverse.is_finite() or not la.is_finite() or not lb.is_finite() or not lc.is_finite():
		return Vector2.INF
	var half := _shape.size * 0.5
	if not half.is_finite():
		return Vector2.INF
	var low := la.min(lb).min(lc)
	var high := la.max(lb).max(lc)
	if low.x > half.x or high.x < -half.x or low.y > half.y or high.y < -half.y:
		return Vector2.INF
	if absf(la.x) <= half.x and absf(la.y) <= half.y:
		return a
	if absf(lb.x) <= half.x and absf(lb.y) <= half.y:
		return b
	if absf(lc.x) <= half.x and absf(lc.y) <= half.y:
		return c
	if absf((lb - la).cross(lc - la)) > 0.000001:
		for corner in 4:
			var point := Vector2(half.x if corner & 1 else -half.x, half.y if corner & 2 else -half.y)
			var ab := (lb - la).cross(point - la)
			var bc := (lc - lb).cross(point - lb)
			var ca := (la - lc).cross(point - lc)
			if (ab >= 0.0 and bc >= 0.0 and ca >= 0.0) or (ab <= 0.0 and bc <= 0.0 and ca <= 0.0):
				return xf * point
	var span := _segment_span(a, b - a, 0.0)
	if span.x >= 0.0 and span.x <= 1.0:
		return a.lerp(b, span.x)
	span = _segment_span(b, c - b, 0.0)
	if span.x >= 0.0 and span.x <= 1.0:
		return b.lerp(c, span.x)
	span = _segment_span(c, a - c, 0.0)
	return c.lerp(a, span.x) if span.x >= 0.0 and span.x <= 1.0 else Vector2.INF


func can_receive(info: DamageInfo = null) -> bool:
	return enabled and (main == null or main.enabled) and health != null and health.can_take_damage(info)


func receive(info: DamageInfo) -> Result:
	if info == null or info.team == team or not can_receive(info):
		return Result.IGNORED
	if guard.is_valid() and not info.bypass_guard:
		match int(guard.call(info)):
			Guard.BLOCK:
				hit_blocked.emit(info)
				return Result.BLOCKED
			Guard.REFLECT:
				hit_reflected.emit(info)
				return Result.REFLECTED
			Guard.MISS:
				return Result.IGNORED
	var scale := damage_scale * (main.damage_scale if main != null else 1.0)
	info.part = part_id
	info.weak_hit = main != null and damage_scale > 1.0
	if scale != 1.0:
		info.amount = maxi(1, roundi(info.amount * scale))
	if health.take_damage(info):
		hit_received.emit(info)
		return Result.DAMAGED
	return Result.IGNORED
