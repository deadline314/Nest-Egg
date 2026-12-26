@abstract
class_name Pickup
extends Area2D
## 道具基底：玩家（或玩家駕駛的載具）碰到即觸發 _apply()；回傳 false 代表不需要（例如滿血），道具保留。
## 子類別覆寫：_apply(player)、_draw_icon()、hint_text()

const NOTICE_COPY := {
	"zh": {"picked": "取得 %s", "count": "（%d/%d）", "full": "%s帶滿了，最多 %s", "separator": "："},
	"ja": {"picked": "%sを手に入れた", "count": "（%d/%d）", "full": "%sはもう持てない（最大%s）", "separator": "："},
	"en": {"picked": "Picked up %s", "count": " (%d/%d)", "full": "You can't carry another %s (max %s)", "separator": ": "},
}

const BOB_SPEED := 3.0
const BOB_HEIGHT := 2.0
## 玩家停留在道具上時（例如原本滿血後受傷）重新嘗試拾取的間隔。
const RETRY_INTERVAL := 0.3
## 撿不起來的原因剛寫出來的這幾秒算公告：有人講話、旁邊有別的提示時也看得到；之後和一般說明一樣排隊。
const REFUSED_SECONDS := 2.2

## 拾取物偶爾閃一下星芒：週期與閃爍秒數（每個拾取物的起始時間錯開）。
const GLINT_PERIOD := 2.8
const GLINT_TIME := 0.16
## 輪廓微光（NE-391）：玩家在這個距離內才變亮並脈動，平常低調，遠處看到的是物品本身。
const NOTICE_RADIUS := 56.0
const OUTLINE_REST := 0.72
const OUTLINE_NEAR := 1.0
const OUTLINE_PULSE := 0.18
const OUTLINE_FADE_SPEED := 5.0
## 東西小，靠底下一小片柔光讓人注意到；走近時亮一點。
const POOL_SIZE := Vector2(22.0, 6.0)
const POOL_REST := 0.18
const POOL_NEAR := 0.4
## 掉在暗處時東西本身也要看得到：不受場景光的底圖疊這麼多。
const BODY_LIFT := 0.4
## 撿起時小圖收進手裡的時間。
const TAKE_TIME := 0.16

## 沒人靠近、也沒在閃的時候只剩很慢的上下浮動：這麼久重畫一次，每次移動不到 0.2 像素（NE-581）。
const REST_REDRAW := 0.045
const DRAW_REACH := 24.0

var _redraw_in := 0.0
var _time := 0.0
var _retry_left := RETRY_INTERVAL
var _glint_offset := randf() * GLINT_PERIOD
var _collection_finished := false
var _emission: _Emission
var _world_sprite: Dictionary = {}
var _placed := false
var _near := 0.0
var _player_ref := PlayerRef.new()
var _prompt: WorldPrompt

## 從敵人身上彈出來的掉落物（NE-578）：飛一小段落到撿得到的地面，玩家走近時自己靠過去。
## 每一個的時間與高度不同，才不會排成一列飛出去。
const TOSS_TIME := Vector2(0.34, 0.6)
const TOSS_HEIGHT := Vector2(12.0, 38.0)
const TOSS_DROP := 320.0
## 落點比玩家最後站穩的地方低這麼多，就當作撿不到，改落在玩家那邊。
const TOSS_TOO_LOW := 160.0
const MAGNET_RADIUS := 44.0
const MAGNET_ACCEL := 900.0
var _tossed := false
var _toss_dx := 0.0
var _toss_time := 0.0
var _toss_duration := randf_range(TOSS_TIME.x, TOSS_TIME.y)
var _toss_height := randf_range(TOSS_HEIGHT.x, TOSS_HEIGHT.y)
var _toss_from := Vector2.ZERO
var _toss_to := Vector2.ZERO
var _magnet_speed := 0.0
## 不管多遠都飛向主角。
var _homing := false


## 把 pickup 從 from 往旁邊 dx 拋出來，落點進場後才算。
static func toss(parent: Node, pickup: Pickup, from: Vector2, dx: float) -> void:
	pickup.position = from
	pickup._tossed = true
	pickup._toss_dx = dx
	add_deferred(parent, pickup)


## 存檔用的位置：還在空中時記落點。
func rest_position() -> Vector2:
	return position + _toss_to - global_position if _tossed else position


## 延後交付不綁在可能先離場的父節點；已交給別人的物件不再接管。
static func add_deferred(parent: Node, child: Node) -> void:
	if not is_instance_valid(child) or child.get_parent() != null:
		return
	if not is_instance_valid(parent) or parent.is_queued_for_deletion() or not parent.is_inside_tree():
		child.free()
		return
	_attach_deferred.call_deferred(weakref(parent), weakref(child))


static func _attach_deferred(parent_ref: WeakRef, child_ref: WeakRef) -> void:
	var child := child_ref.get_ref() as Node
	if child == null or child.get_parent() != null or child.is_queued_for_deletion():
		return
	var parent := parent_ref.get_ref() as Node
	if parent == null or parent.is_queued_for_deletion() or not parent.is_inside_tree():
		child.free()
		return
	parent.add_child(child)


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.PLAYER
	monitorable = false
	var shape := CircleShape2D.new()
	shape.radius = 9.0
	var shape_node := CollisionShape2D.new()
	shape_node.shape = shape
	shape_node.position = Vector2(0, -8)
	add_child(shape_node)
	body_entered.connect(_on_body_entered)
	var hint := hint_text()
	if not hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = hint
		_prompt.detail = hint_detail()
		# 拾取物的說明：和其他世界文字同一套大小（NE-493）；不排隊，但讓位給正在講話的氣泡（PromptLayout）。
		_prompt.text_kind = &"pickup"
		_prompt.radius = 56.0
		_prompt.offset = Vector2(0, -26)
		add_child(_prompt)
	if _tossed:
		_toss_from = global_position
		_toss_to = _landing_spot()
	_emission = _Emission.new()
	_emission.name = "Emission"
	_emission.pickup = self
	LightKit.mark_emissive(_emission)
	add_child(_emission)


## 先試拋出的方向，再試另一邊與正下方：中間不能有牆，底下要有地面，不能是尖刺、水或坑。
func _landing_spot() -> Vector2:
	var space := get_world_2d().direct_space_state
	var node := get_parent()
	while node != null and not node is Level:
		node = node.get_parent()
	var level := node as Level
	var player := _player_ref.get_player(get_tree())
	var safe := player.last_safe_position() if player != null else Vector2.INF
	for dx: float in [_toss_dx, -_toss_dx, _toss_dx * 0.4, -_toss_dx * 0.4, 0.0]:
		var side := _toss_from + Vector2(dx, 0.0)
		if dx != 0.0 and not space.intersect_ray(PhysicsRayQueryParameters2D.create(_toss_from, side + Vector2(signf(dx) * 6.0, 0.0), Layers.WORLD)).is_empty():
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(side, side + Vector2(0.0, TOSS_DROP), Layers.SOLID))
		if hit.is_empty() or HazardZones.blocks(hit["position"] - Vector2(0.0, 4.0)) or (level != null and not level.is_item_spot(hit["position"])):
			continue
		if safe.is_finite() and (hit["position"] as Vector2).y > safe.y + TOSS_TOO_LOW:
			continue
		return hit["position"]
	return safe if safe.is_finite() else _toss_from


func _fly(delta: float) -> void:
	if _toss_time < _toss_duration:
		_toss_time = minf(_toss_duration, _toss_time + delta)
		var along := _toss_time / _toss_duration
		global_position = _toss_from.lerp(_toss_to, along) - Vector2(0.0, sin(along * PI) * _toss_height)
		return
	var player := _player_ref.get_player(get_tree())
	var drawn := player != null and not player.is_dead() and _wanted(player) and (_homing or player.global_position.distance_to(global_position) < MAGNET_RADIUS)
	_magnet_speed = _magnet_speed + MAGNET_ACCEL * delta if drawn else 0.0
	global_position = global_position.move_toward(player.global_position if drawn else _toss_to, (_magnet_speed if drawn else 120.0) * delta)


func _landed() -> bool:
	return not _tossed or _toss_time >= _toss_duration


## 玩家現在用得到才會自己靠過去；用不到就留在地上。
func _wanted(_player: Player) -> bool:
	return true


func hint_text() -> String:
	return ""


## 說明下面那一行（武器的特殊攻擊）；大部分東西沒有。
func hint_detail() -> String:
	return ""


static func _pickup_text(key: String) -> String:
	return NOTICE_COPY.get(Story.language, NOTICE_COPY[StoryLocale.SOURCE_LANGUAGE])[key]


static func _describe(title: String, description: String) -> String:
	if description.is_empty():
		return title
	return title + _pickup_text("separator") + description


## 撿不起來：原因直接寫在東西旁邊，不另外跳橫幅（NE-591）。
func _refuse(reason: String) -> void:
	if _prompt == null:
		return
	_prompt.text = reason
	_prompt.detail = ""
	_prompt.voice = TextTraffic.Voice.ANNOUNCE
	_prompt.reject()
	UiCue.fire(&"ui_notify", self)
	get_tree().create_timer(REFUSED_SECONDS, false).timeout.connect(_quiet_prompt)


func _quiet_prompt() -> void:
	_prompt.voice = TextTraffic.Voice.INTERACTION


## 離開之後換回平常的說明。
func _restore_hint() -> void:
	if _prompt != null:
		_prompt.text = hint_text()
		_prompt.detail = hint_detail()


## 拾取特效的顏色與種類（PickupFx.KINDS）；子類別依道具覆寫。
func _fx_color() -> Color:
	return Palette.CYAN


func _fx_kind() -> StringName:
	return &"item"


## 回傳 false 代表玩家目前不需要（道具保留）。
@abstract func _apply(player: Player) -> bool


@abstract func _draw_icon() -> void


## Procedural missing-art warnings stay emissive while their panel/body remains reflective.
func _draw_fallback_emission(_canvas: Node2D) -> void:
	pass


## 畫場景小圖（art/items/world/<key>.png，24×24，腳底對齊，另有自發光層）；沒有這張圖回傳 false，呼叫端改用程式繪製。
func _draw_world_sprite(key: String) -> bool:
	var sprite := ItemIcons.world(key)
	_world_sprite = sprite
	_placed = sprite.get("placed", false)
	if sprite.is_empty():
		return false
	draw_set_transform_matrix(_icon_transform())
	draw_texture_rect(sprite["base"], Rect2(Vector2(-ItemIcons.WORLD_SIZE.x * 0.5, -ItemIcons.WORLD_SIZE.y * 0.5 - 4.0), ItemIcons.WORLD_SIZE), false)
	return true


func _process(delta: float) -> void:
	_time += delta
	_retry_left -= delta
	if _tossed:
		_fly(delta)
	if _retry_left <= 0.0 and monitoring:
		_retry_left = RETRY_INTERVAL
		for body in get_overlapping_bodies():
			_on_body_entered(body)
	var player := _player_ref.get_player(get_tree())
	var close := player != null and player.global_position.distance_squared_to(global_position) <= NOTICE_RADIUS * NOTICE_RADIUS
	_near = move_toward(_near, 1.0 if close else 0.0, OUTLINE_FADE_SPEED * delta)
	_redraw_in -= delta
	var lively := _near > 0.0 or fmod(_time + _glint_offset, GLINT_PERIOD) <= GLINT_TIME
	if (lively or _redraw_in <= 0.0) and RenderLoad.in_view(self, DRAW_REACH):
		_redraw_in = 0.0 if lively else REST_REDRAW
		queue_redraw()
		if _emission != null:
			_emission.queue_redraw()


## 輪廓微光目前的不透明度：平常低調，玩家靠近時變亮並緩慢脈動（「減少閃光」時不脈動）。
func outline_strength() -> float:
	var level := lerpf(OUTLINE_REST, OUTLINE_NEAR, _near)
	if _near > 0.0 and not Settings.get_reduce_flashes():
		level *= 1.0 - OUTLINE_PULSE * _near * (0.5 + 0.5 * sin(_time * 5.0))
	return level


## 照這張小圖的倍率縮小，底邊留在原來的高度。
func _icon_transform() -> Transform2D:
	var k: float = _world_sprite.get("scale", 1.0)
	return Transform2D(0.0, Vector2(k, k), 0.0, _hover() + Vector2(0.0, 8.0 * (1.0 - k)))


## 撿起的東西收進她手裡，不是原地消失。
func _take_into_hand() -> void:
	var player := _player_ref.get_player(get_tree())
	if _world_sprite.is_empty() or player == null:
		return
	var icon := Sprite2D.new()
	icon.texture = _world_sprite["base"]
	var k: float = _world_sprite["scale"] * ItemIcons.WORLD_SIZE.x / icon.texture.get_width()
	icon.scale = Vector2(k, k)
	icon.z_index = z_index
	get_parent().add_child(icon)
	icon.global_position = to_global(_icon_transform() * Vector2(0.0, -4.0))
	var from := icon.global_position
	var tween := icon.create_tween().set_parallel()
	tween.tween_method(func(t: float) -> void:
		if is_instance_valid(player):
			icon.global_position = from.lerp(player.global_position + Vector2(0.0, -26.0), t * t), 0.0, 1.0, TAKE_TIME)
	tween.tween_property(icon, "scale", icon.scale * 0.5, TAKE_TIME)
	tween.chain().tween_callback(icon.queue_free)


## 小圖目前的位置：一般拾取物上下浮動；擺在地上的東西（ItemIcons.world 的 placed）底邊貼著地面不動。
func _hover() -> Vector2:
	return Vector2(0, -8 + (0.0 if _placed else (sin(_time * BOB_SPEED) - 1.0) * BOB_HEIGHT * 0.5))


## 圖上發光印刷的亮度：擺在地上的東西沒有輪廓可以提醒，改成玩家靠近時印刷慢慢變亮。
func _print_glow() -> Color:
	if not _placed:
		return LightKit.glow(Color(1, 1, 1, 0.25), 1.1 + 0.1 * sin(_time * 5.0))
	return LightKit.glow(Color(1, 1, 1, lerpf(0.4, 1.0, _near)), outline_strength() * 1.7)


func _draw() -> void:
	draw_set_transform(_hover())
	_draw_icon()
	draw_set_transform(Vector2.ZERO)


func _on_body_entered(body: Node2D) -> void:
	var player := resolve_player(body)
	if player == null or player.is_dead():
		return
	if _collection_finished or is_queued_for_deletion():
		return
	if _apply(player):
		complete_collection()


## The durable owner can complete a previously refused collection on retry.
func complete_collection() -> void:
	if _collection_finished or is_queued_for_deletion():
		return
	_collection_finished = true
	_take_into_hand()
	PickupFx.collect(global_position + Vector2(0, -8), _fx_color(), _fx_kind())
	Sfx.play(&"pickup", -6.0)
	set_deferred(&"monitoring", false)
	_consume()


## 這樣東西屬於哪一類（PickupKind）：拾取紀錄的圖示與撿起來的聲音看它。
func kind() -> StringName:
	return &""


## 撿起後的處理（預設移除）。需要保留節點的道具（例如要存進檢查點）可以覆寫。
func _consume() -> void:
	queue_free()


## 碰到的可能是玩家本人，或玩家正在駕駛的載具。
static func resolve_player(body: Node) -> Player:
	if body is Player:
		return body as Player
	if body is Vehicle:
		return (body as Vehicle).driver
	return null


## Emission leaves out the reflective item body, except a faint lift for loot lying in the dark.
class _Emission:
	extends Node2D
	var pickup: Pickup

	func _draw() -> void:
		var sprite := pickup._world_sprite
		if not pickup._placed and pickup._landed():
			var pool := pickup._fx_color()
			pool.a = lerpf(POOL_REST, POOL_NEAR, pickup._near)
			draw_texture_rect(LightKit.soft_texture(), Rect2(Vector2(0.0, -1.0) - POOL_SIZE * 0.5, POOL_SIZE), false, pool)
		if sprite.is_empty():
			draw_set_transform(pickup._hover())
		else:
			draw_set_transform_matrix(pickup._icon_transform())
		if not sprite.is_empty():
			var base: Texture2D = sprite["base"]
			var size := ItemIcons.WORLD_SIZE
			var origin := Vector2(-size.x * 0.5, -size.y * 0.5 - 4.0)
			var outline: Texture2D = sprite.get("outline")
			if outline != null:
				var inner := ItemIcons.WORLD_SIZE * float(ItemIcons.WORLD_OUTLINE_SCALE)
				var pad := (Vector2(outline.get_size()) - inner) * 0.5 * size / inner
				# 顏色帶一點物品自己的色調，不是每件都同一圈淺藍白。
				var tint := Color(0.62, 0.85, 0.88).lerp(pickup._fx_color().lightened(0.4), 0.25)
				draw_texture_rect(outline, Rect2(origin - pad, size + pad * 2.0), false, Color(tint, pickup.outline_strength()))
			if not pickup._placed:
				draw_texture_rect(base, Rect2(origin, size), false, Color(1.0, 1.0, 1.0, BODY_LIFT))
			var glow: Texture2D = sprite["glow"]
			if glow != null:
				draw_texture_rect(glow, Rect2(origin, size), false, pickup._print_glow())
		else:
			pickup._draw_fallback_emission(self)
		_draw_glint()

	## 圖示上偶爾閃過的四芒星，提醒這裡有東西可以撿（很短、很小，不干擾閱讀）。
	func _draw_glint() -> void:
		var phase := fmod(pickup._time + pickup._glint_offset, GLINT_PERIOD)
		if phase > GLINT_TIME:
			return
		var t := phase / GLINT_TIME
		var strength := sin(t * PI)
		var color := Color(Fx.hdr(Palette.WHITE, 2.0), strength)
		var center := Vector2(4.8, -4.6) if pickup._placed else Vector2(3.0, -4.0)  # 擺在地上的東西閃在紙角
		var reach := 2.0 + 3.5 * strength
		draw_line(center - Vector2(reach, 0.0), center + Vector2(reach, 0.0), color, 1.0)
		draw_line(center - Vector2(0.0, reach), center + Vector2(0.0, reach), color, 1.0)
