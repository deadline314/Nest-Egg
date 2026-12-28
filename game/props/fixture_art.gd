class_name FixtureArt
## 關卡固定物件（門、梯子、提示牌、開關箱、可擊碎牆、閘門）的賽璐璐貼圖。
## 貼圖由 tools/assets/cel_fixtures.py 產生，每個世界像素 TEXELS_PER_PIXEL 個貼圖像素。
## 物件本身多半是自發光（狀態燈、提示符號），貼圖要受環境光與燈光影響，所以做成墊在物件後面的子節點。
## 貼圖讀不到時記錄一次路徑並回傳 null，呼叫端退回原本的簡單畫法，不會讓關卡壞掉。

const FOLDER := "res://art/environment/fixtures/"
## 改用本機生成、和場景擺設同一種畫法的固定物件（BG-87）：id 對應到生成的圖（清單 assets_src/pipeline/breakable_parts.json）。
## 木箱的三個狀態原本是程式畫的平塗造型，放在手繪的場景木箱旁邊像兩種遊戲的東西。
const GENERATED := {
	&"breakable_crate": "res://art/environment/scene_props/breakable_parts/breakable_parts__crate.png",
	&"breakable_crate_damaged": "res://art/environment/scene_props/breakable_parts/breakable_parts__crate_damaged.png",
	&"breakable_crate_broken": "res://art/environment/scene_props/breakable_parts/breakable_parts__crate_broken.png",
}
const TEXELS_PER_PIXEL := 8.0
const BREAKABLE_BODIES := {
	BreakableData.Look.CRATE: &"breakable_crate",
	BreakableData.Look.BARREL: &"breakable_barrel",
	BreakableData.Look.GLASS: &"breakable_glass",
}
const MECHANISM_PARTS := {
	MechanismData.Kind.LIFT: [&"lift_deck", &"lift_rail", &"lift_stop"],
	MechanismData.Kind.POWER_SWITCH: [&"power_switch_on", &"power_switch_off"],
	MechanismData.Kind.GATE: [&"gate_rail", &"gate_rail_plain", &"gate_sill", &"gate_sill_plain", &"gate_latch_bar", &"gate_latch_bracket", &"gate_latch_keeper"],
}
## 鎖住的門：橫閂、托架，劇情還沒到時的封條。
const DOOR_PARTS: Array[StringName] = [&"door_bar", &"door_bar_bracket"]
const RUBBLE_LIFETIME := 0.65

static var _cache: Dictionary = {}


static func texture(id: StringName) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var path := path_of(id)
	var loaded := RigLibrary.optional_texture(path) if ResourceLoader.exists(path, "Texture2D") else null
	if loaded == null:
		push_error("[FixtureArt] 找不到固定物件貼圖，改用簡單畫法：%s" % path)
	_cache[id] = loaded
	return loaded


## 貼圖的路徑：生成的固定物件在自己的資料夾，其餘在 FOLDER。
static func path_of(id: StringName) -> String:
	return GENERATED.get(id, FOLDER + String(id) + ".png")


## 建立墊在 owner 後面的貼圖節點，左上角在 top_left（owner 的本地座標），大小是 world_size（世界像素）。
## tiled＝false 把整張貼圖放進這個大小；true 依貼圖原本的密度平鋪（牆、梯子、捲門）。貼圖讀不到回傳 null。
static func attach(owner: Node2D, id: StringName, top_left: Vector2, world_size: Vector2, tiled := false) -> Sprite2D:
	var loaded := texture(id)
	if loaded == null:
		return null
	var sprite := Sprite2D.new()
	sprite.name = "Art_" + String(id)
	sprite.texture = loaded
	sprite.centered = false
	sprite.show_behind_parent = true
	sprite.position = top_left
	owner.add_child(sprite)
	resize(sprite, world_size, tiled)
	return sprite


## 改變貼圖節點的大小（閘門開關時高度會變）。
static func resize(sprite: Sprite2D, world_size: Vector2, tiled: bool) -> void:
	if tiled:
		sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		sprite.region_enabled = true
		sprite.region_rect = Rect2(Vector2.ZERO, world_size * TEXELS_PER_PIXEL)
		sprite.scale = Vector2.ONE / TEXELS_PER_PIXEL
	else:
		var size := sprite.texture.get_size()
		sprite.scale = Vector2(world_size.x / maxf(1.0, size.x), world_size.y / maxf(1.0, size.y))


## 把幾張同樣大小的圖輪流接成一長條（導軌、門檻），畫在 canvas 自己的 _draw 裡；最後一張裁到剛好的長度。
## 圖照寬邊（直的看寬、橫的看高）等比例縮放，所以不用管貼圖的密度。mirrored＝左右翻面。貼圖讀不到回傳 false，由呼叫端畫簡單的。
static func draw_run(canvas: CanvasItem, ids: Array[StringName], rect: Rect2, vertical: bool, mirrored := false) -> bool:
	var done := 0.0
	var index := 0
	var length := rect.size.y if vertical else rect.size.x
	while done < length - 0.01:
		var tile := texture(ids[index % ids.size()])
		if tile == null:
			return false
		var texel := tile.get_width() / rect.size.x if vertical else tile.get_height() / rect.size.y
		var step := minf((tile.get_height() if vertical else tile.get_width()) / texel, length - done)
		var at := rect.position + (Vector2(0.0, done) if vertical else Vector2(done, 0.0))
		var size := Vector2(rect.size.x, step) if vertical else Vector2(step, rect.size.y)
		canvas.draw_texture_rect_region(tile, Rect2(at, Vector2(-size.x, size.y) if mirrored else size), Rect2(Vector2.ZERO, size * texel))
		done += step
		index += 1
	return true


## 把一根桿子畫成任意長度：兩端照原樣，只拉中間。cap 是一端保留的長度（世界像素）。
static func draw_bar(canvas: CanvasItem, id: StringName, rect: Rect2, cap: float) -> bool:
	var bar := texture(id)
	if bar == null:
		return false
	var tex := bar.get_size()
	var end := cap * tex.y / rect.size.y
	for piece: Array in [[0.0, cap, 0.0, end], [cap, rect.size.x - cap, end, tex.x - end], [rect.size.x - cap, rect.size.x, tex.x - end, tex.x]]:
		canvas.draw_texture_rect_region(bar, Rect2(rect.position.x + piece[0], rect.position.y, piece[1] - piece[0], rect.size.y),
			Rect2(piece[2], 0.0, piece[3] - piece[2], tex.y))
	return true


static func breakable_body(look: BreakableData.Look) -> StringName:
	return BREAKABLE_BODIES.get(look, &"")


static func throwable_body(look: ThrowableData.Look) -> StringName:
	match look:
		ThrowableData.Look.CRATE: return &"breakable_crate"
		ThrowableData.Look.BARREL: return &"breakable_barrel"
		ThrowableData.Look.PIPE: return &"throwable_pipe"
		ThrowableData.Look.CHUNK: return &"throwable_chunk"
	return &""


static func body_parts(id: StringName) -> Array[StringName]:
	return [id, StringName(String(id) + "_damaged"), StringName(String(id) + "_broken")] if id != &"" else []


## Audit metadata never loads a whole texture into the cache just to check a path.
static func missing_parts(ids: Array) -> PackedStringArray:
	var missing := PackedStringArray()
	for id: StringName in ids:
		var path := path_of(id)
		if not ResourceLoader.exists(path, "Texture2D"):
			missing.append(path)
	return missing


static func damage(sprite: Sprite2D, id: StringName, ratio: float, world_size: Vector2) -> void:
	if sprite == null or id == &"":
		return
	var wanted := StringName(String(id) + "_damaged") if ratio < 0.7 else id
	var loaded := texture(wanted)
	if loaded != null:
		sprite.texture = loaded
		resize(sprite, world_size, false)


## Presentation only: sibling debris dies with the level, has no collision or rewards.
## Never called by checkpoint restoration.
static func rubble(owner: Node2D, id: StringName, body_size: Vector2, lifetime := RUBBLE_LIFETIME) -> Sprite2D:
	if id == &"" or not owner.is_inside_tree():
		return null
	var loaded := texture(StringName(String(id) + "_broken"))
	if loaded == null:
		return null
	var sprite := Sprite2D.new()
	sprite.name = "FixtureRubble"
	sprite.texture = loaded
	sprite.centered = false
	owner.get_parent().add_child(sprite)
	sprite.global_position = owner.global_position
	sprite.z_index = owner.z_index
	var size := Vector2(body_size.x, minf(body_size.y * 0.35, 12.0))
	resize(sprite, size, false)
	sprite.position += Vector2(-size.x * 0.5, -size.y)
	var tween := sprite.create_tween()
	tween.tween_interval(lifetime * 0.55)
	tween.tween_property(sprite, "modulate:a", 0.0, lifetime * 0.45)
	tween.tween_callback(sprite.queue_free)
	return sprite


## 測試用：清掉快取，下次重新讀檔。
static func clear_cache() -> void:
	_cache.clear()
