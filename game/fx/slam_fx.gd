class_name SlamFx
extends RefCounted
## 重物砸在地上（NE-580）：混凝土被砸裂翹起來、碎塊飛出去落地、塵土貼著地往兩側推；濕的地面多濺起水花，鐵板只有凹痕與火星。
## 液壓錘、打撈臂、頭目落地都走這裡；頭目落地後往兩側跑的地裂用 travel，一段一段裂開。沒有光圈，也不發光。

const RUBBLE := {"color": "#98948c", "speed": 230.0, "size": 4.2}
## 裂開的地面留多久（秒）；跑過去的地裂比較短。
const SCAR_LIFE := 7.0
const TRAVEL_LIFE := 2.2
## 往前跑的地裂每隔幾像素裂一段，塵土比較密。
const TRAVEL_STEP := 22.0
const DUST_STEP := 11.0
## 裂縫圖的底邊往地面以下收幾像素，看不到懸空的邊。
const SINK := 1.6
const FLOOR_REACH := 48.0
## 大錘砸地，裂痕往前再跑幾段、一段隔幾秒。
const RUN_STEPS := 4
const RUN_GAP := 0.045
## 很重的身體落地，震動沿著地面傳多遠（被打到的範圍的幾倍）、每秒幾像素：近的燈先晃，遠的後晃。
const SHUDDER_REACH := 9.0
const SHUDDER_SPEED := 900.0
const CLEAR := Color(0.0, 0.0, 0.0, 0.0)


## at 是砸到的地方，radius 是被打到的範圍（世界像素，半寬）。附近沒有地面就只有塵土。
## ahead：手上的武器砸的，裂痕往那一邊跑（1 右、-1 左）；0＝整個身體落地，旁邊吊著的東西跟著晃（NE-662）。
static func land(at: Vector2, radius: float, ahead := 0.0) -> void:
	var field := Fx.sprites()
	if field == null:
		return
	var floor_y := Fx.floor_y_below(at + Vector2(0.0, -12.0), FLOOR_REACH)
	if not is_finite(floor_y):
		Fx.dust(at, 5, radius * 2.0)
		return
	var ground := Vector2(at.x, floor_y)
	var surface := HitFeedback.surface_at(field.get_tree(), ground + Vector2(0.0, 4.0))
	if surface == &"metal":
		Fx.sparks(ground, Color(1.0, 0.75, 0.4), 9, 260.0, 0.3, Vector2.UP, 2.4)
	else:
		_crack(ground, radius * randf_range(1.5, 1.8), SCAR_LIFE)
		GunFx.chips(RUBBLE, Fx.particles(10), ground + Vector2(0.0, -4.0), Vector2.UP, Color.WHITE)
	_push_dust(ground, radius, Fx.particles(9))
	if ahead == 0.0:
		_shudder(field.get_tree(), ground, radius)
	else:
		for i in RUN_STEPS:
			var far := radius * 1.1 + TRAVEL_STEP * i
			field.get_tree().create_timer(RUN_GAP * (i + 1), false).timeout.connect(travel.bind(ground + Vector2(ahead * (far - TRAVEL_STEP), -6.0), ground + Vector2(ahead * far, -6.0), TRAVEL_STEP * (i + 1), true))
	for node in field.get_tree().get_nodes_in_group(PropImpact.GROUP):
		(node as PropImpact).jolt(ground, radius * 3.0)
	if surface == &"wet":
		for side: float in [-0.8, -0.35, 0.3, 0.85]:
			_splash(ground + Vector2(side * radius, 0.0), radius * randf_range(1.25, 1.55) * (1.25 - 0.4 * absf(side)), side * 0.4)


## 貼著地面往前跑的震波走過 from → to 這一段：broken 是地面真的裂開，否則只有塵土被推起來。flown 是到 to 為止總共跑了多遠。
static func travel(from: Vector2, to: Vector2, flown: float, broken: bool) -> void:
	var before := flown - from.distance_to(to)
	if floori(before / DUST_STEP) == floori(flown / DUST_STEP) or Fx.sprites() == null:
		return
	var floor_y := Fx.floor_y_below(to, FLOOR_REACH)
	if not is_finite(floor_y):
		return
	var ground := Vector2(to.x, floor_y)
	var way := signf(to.x - from.x)
	var tint := _dust_tint(0.7)
	Fx.sprites().emit(&"smoke", ground, Vector2(way * randf_range(26.0, 50.0), randf_range(-10.0, -2.0)), randf_range(0.4, 0.6), 9.0, randf_range(20.0, 27.0), tint, CLEAR,
			0.0, 0.0, 0.0, 3.0, 0.1, INF, randf() < 0.5, 0.8, Callable(), -1, true)
	if floori(before / TRAVEL_STEP) == floori(flown / TRAVEL_STEP):
		return
	var surface := HitFeedback.surface_at(Fx.sprites().get_tree(), ground + Vector2(0.0, 4.0))
	if surface == &"wet":
		_splash(ground, randf_range(15.0, 21.0), way * 0.35)
	if broken and surface != &"metal":
		_crack(ground, randf_range(24.0, 32.0), TRAVEL_LIFE)
		GunFx.chips(RUBBLE, 2, ground + Vector2(0.0, -3.0), Vector2(way * 0.4, -1.0).normalized(), Color.WHITE)


## 震動傳出去：會晃的擺設（吊燈、招牌、鍊子）照距離先後被推一下，越遠越小。
static func _shudder(tree: SceneTree, ground: Vector2, radius: float) -> void:
	var reach := radius * SHUDDER_REACH
	for node in tree.get_nodes_in_group(SwayKick.GROUP):
		var kick := node as SwayKick
		var away := kick.global_position.x - ground.x if kick != null else INF
		if absf(away) < reach and absf(kick.global_position.y - ground.y) < reach:
			tree.create_timer(absf(away) / SHUDDER_SPEED, false).timeout.connect(kick.push.bind((1.0 if away >= 0.0 else -1.0) * (1.0 - absf(away) / reach)))


static func _crack(ground: Vector2, width: float, life: float) -> void:
	var shade := maxf(0.5, GunFx.ambient_shade())
	Fx.marks().emit(&"rupture", ground + Vector2(0.0, SINK), Vector2.ZERO, life * randf_range(0.9, 1.1), width, width,
			SpriteField.premultiplied(Color(shade, shade, shade), 1.0), CLEAR, 0.0, 0.0, 0.0, 0.0, 0.8, INF, false, 1.0, Callable(), -1, true)


static func _push_dust(ground: Vector2, radius: float, amount: int) -> void:
	var tint := _dust_tint(0.6)
	for i in amount:
		var side := 1.0 if i % 2 == 0 else -1.0
		var size := radius * randf_range(0.3, 0.45)
		Fx.sprites().emit(&"smoke", ground + Vector2(side * radius * randf_range(0.1, 0.6), 0.0), Vector2(side * radius * randf_range(2.6, 5.6), randf_range(-9.0, 0.0)),
				randf_range(0.5, 0.95), size, size * randf_range(1.8, 2.5), tint, CLEAR, 0.0, 0.0, 0.0, 4.2, 0.1, INF, randf() < 0.5, 0.36, Callable(), -1, true)


static func _splash(at: Vector2, size: float, lean: float) -> void:
	var shade := maxf(0.85, GunFx.ambient_shade())
	Fx.sprites().emit(&"splash", at, Vector2.ZERO, randf_range(0.36, 0.52), size * 0.45, size, SpriteField.premultiplied(Color(0.86, 0.93, 0.98) * shade, 1.0), CLEAR, lean, 0.0, 0.0, 2.0, 0.2)


static func _dust_tint(opacity: float) -> Color:
	return SpriteField.premultiplied(Fx.DUST_COLOR * maxf(Fx.BLAST_DUST_SHADE, GunFx.ambient_shade()), opacity)
