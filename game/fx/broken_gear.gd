class_name BrokenGear
extends Node2D
## 身上的電器被打壞（NE-658）：外殼往前翻開、露出裡面的線，燈滅掉，電沿著身上的邊竄零點幾秒，冒一點煙。
## 外殼就是那件零件圖上的那一塊，掛在零件底下，跟著身體動、護甲掉了就一起掉。只演一次；減少閃光時電只亮一下，燈直接滅。

const HOLE := "res://art/vfx/gear/torn_hole.png"
const HOLE_ROOM := 1.35  ## 洞的圖比外殼大多少（燻黑的一圈）
const STRIKES: Array[float] = [0.0, 0.07, 0.17, 0.31, 0.5]
const SMOKE_EVERY := 0.18
const SMOKE_TIME := 2.4
const OPEN := 1.75  ## 外殼最後翻開多少（弧度）
const DARK := Color(0.72, 0.72, 0.76)
## 外殼的轉軸在洞裡的前下角（中心往外幾成），翻開後還接在身上。
const HINGE := Vector2(0.3, 0.34)
const SMOKE := Color(2.3, 2.3, 2.4)
const LIT := Color(1.5, 1.5, 1.5)

var _enemy: Enemy
var _lid: Sprite2D
var _time := 0.0
var _next_strike := 0
var _next_smoke := 0.35


## 打中的是不是那件電器；沒有電器、已經拆掉（零件不見了）就不是。
static func struck(enemy: Enemy, info: DamageInfo) -> bool:
	if not info.contact_point.is_finite() or info.bone.begins_with("arm_") or info.bone.begins_with("hand_"):
		return false
	var item := HitSurface.gear(enemy.data.rig_skin)
	var host := enemy.rig.contact_surface(StringName(str(item.get("part", "")))) if enemy.rig != null and not item.is_empty() else null
	if host == null:
		return false
	var box := _box(item)
	var away := (info.contact_point - spot(host, item)).abs()
	return away.y <= box.size.y * 0.5 * frame_of(host).get_scale().abs().y + 3.0 and away.x <= 12.0


## 打壞它。沒有電器或零件不見了就什麼都不做，回傳 null。
static func blow(enemy: Enemy, out: Vector2) -> BrokenGear:
	var item := HitSurface.gear(enemy.data.rig_skin)
	var host := enemy.rig.contact_surface(StringName(str(item.get("part", "")))) if enemy.rig != null and not item.is_empty() else null
	if host == null:
		return null
	var gear := BrokenGear.new()
	gear._enemy = enemy
	var box := _box(item)
	var body := host as RigBodyMesh
	gear.transform = (body.frame if body != null else Transform2D.IDENTITY).translated_local(offset_of(host) + box.get_center())
	gear.z_index = body.z_index + 1 if body != null else 0  # 掛在骨頭上時要自己排到那片圖前面
	(body.host if body != null else host).add_child(gear)
	var torn := load(HOLE) as Texture2D if ResourceLoader.exists(HOLE) else null
	if torn == null:
		push_error("[BrokenGear] 找不到破洞的圖：%s，只畫翻開的外殼" % HOLE)
	else:
		var hole := Sprite2D.new()
		hole.texture = torn
		hole.scale = box.size * HOLE_ROOM / torn.get_size()
		hole.material = host.material
		hole.self_modulate = host.self_modulate
		gear.add_child(hole)
	gear._lid = Sprite2D.new()
	gear._lid.texture = host.get("texture") as Texture2D
	gear._lid.region_enabled = true
	gear._lid.region_rect = box
	gear._lid.centered = false
	gear._lid.offset = -box.size
	gear._lid.position = box.size * HINGE
	gear._lid.material = host.material
	gear.add_child(gear._lid)
	GunFx.chips({"size": 1.7, "speed": 120.0, "color": "#4c5058"}, 4, gear.global_position, out, Color.WHITE)
	Fx.sparks(gear.global_position, Color(1.0, 0.78, 0.46), 6, 210.0, 0.28, out, 1.1)
	Sfx.play(&"zap", -7.0, 0.1)
	return gear


## 零件圖的左上角在零件自己座標的哪裡：會彎的網格與一般的圖放在不同欄位。
static func offset_of(host: Node2D) -> Vector2:
	return (host as RigPartMesh).pivot_offset if host is RigPartMesh else (host as Sprite2D).offset


## 零件的座標現在在畫面的哪裡。軀幹是整片跟著幾根骨頭彎的網格，用它主要的那根骨頭算。
static func frame_of(host: Node2D) -> Transform2D:
	var body := host as RigBodyMesh
	return body.host.global_transform * body.frame if body != null else host.global_transform


## 電器中間現在的位置。
static func spot(host: Node2D, item: Dictionary) -> Vector2:
	return frame_of(host) * (offset_of(host) + _box(item).get_center())


static func _box(item: Dictionary) -> Rect2:
	var rect: Array = item.get("rect", [0, 0, 1, 1])
	return Rect2(rect[0], rect[1], rect[2], rect[3])


func _process(delta: float) -> void:
	_time += delta
	# 往前翻開，過頭一點再盪回來。
	_lid.rotation = OPEN * (1.0 - exp(-5.0 * _time) * cos(13.0 * _time))
	_lid.scale = Vector2(1.0, 0.72)
	var calm := Settings.get_reduce_flashes()
	_lid.self_modulate = _lid.self_modulate.lerp(DARK, minf(1.0, delta * 14.0))
	if _next_strike < (1 if calm else STRIKES.size()) and _time >= STRIKES[_next_strike]:
		if not calm:
			_lid.self_modulate = LIT
		var outline := _enemy.hurtbox.outline
		if outline != null:
			ArcCrawl.run(outline.shapes(), global_position, 4 if _next_strike == 0 else 3)
		_next_strike += 1
	if _time >= _next_smoke:
		_next_smoke += SMOKE_EVERY
		_smoke(1.0 - _time / (SMOKE_TIME + 0.4))
	if _time >= SMOKE_TIME:
		set_process(false)


func _smoke(heat: float) -> void:
	if Fx.sprites() == null or LightQuality.tier() == LightQuality.Tier.LOW:
		return
	Fx.sprites().emit(&"smoke", global_position, Vector2(randf_range(-4.0, 4.0), randf_range(-20.0, -13.0)), randf_range(0.7, 1.0), 4.0, randf_range(10.0, 15.0),
			SpriteField.premultiplied(SMOKE * GunFx.ambient_shade(), 0.5 * heat), Color(0.0, 0.0, 0.0, 0.0), randf() * TAU, randf_range(-0.6, 0.6), -4.0, 0.8, 0.1)
