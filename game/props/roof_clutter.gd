class_name RoofClutter
extends Node2D
## 雨棚上會響的東西（NE-663）：接漏水的空罐，站著走過去會踢倒；壓在破洞上的鐵皮，踩在上面一動就響。
## 誰聽得到由跟蹤的那一段（CollectorRound）判斷。資料：{"cans": [[x, y]], "sheets": [[左, 右, y]]}。

## 罐子倒了：雨再大也聽得到。
signal clattered(at: Vector2)

const SHEET_ART := "res://art/minigames/collector_round/tin.png"
## 踩上去以後拱起來的地方被壓平多少。
const SHEET_PRESSED := 0.72
const STEP_SECONDS := 0.3
const KICK_REACH := 8.0
const KICK_HEIGHT := 10.0
const KICK_SPEED := 10.0
const ROLL := 13.0

var player: Player
## 她正踩在哪一片鐵皮上（沒有就是空的）。
var underfoot: Sprite2D
var _cans: Array[WatchdogCan] = []
var _sheets: Array[Sprite2D] = []
var _step := 0.0


func configure(spec: Dictionary, p_player: Player) -> void:
	player = p_player
	for at: Array in spec.get("cans", []):
		var can := WatchdogCan.new()
		can.position = Vector2(float(at[0]), float(at[1]))
		_cans.append(can)
		add_child(can)
	if not ResourceLoader.exists(SHEET_ART):
		push_error("[RoofClutter] 缺少圖片 %s" % SHEET_ART)
		return
	var picture := load(SHEET_ART) as Texture2D
	for span: Array in spec.get("sheets", []):
		var sheet := Sprite2D.new()
		sheet.texture = picture
		sheet.scale = Vector2.ONE * (float(span[1]) - float(span[0])) / picture.get_width()
		sheet.offset.y = -picture.get_height() * 0.5   # 以貼著雨棚的底邊為準，壓下去時不會離地
		sheet.position = Vector2((float(span[0]) + float(span[1])) * 0.5, float(span[2]) + 1.5)
		sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sheet.z_index = WorldLayers.CHARACTERS_BOTTOM - 1
		_sheets.append(sheet)
		add_child(sheet)


## 鐵皮上有人在動。
func booming() -> bool:
	return underfoot != null and player.velocity.length() > 4.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var feet := player.global_position
	for can in _cans:
		if can.state == WatchdogCan.State.STANDING and not player.is_crouching and absf(player.velocity.x) > KICK_SPEED \
				and absf(feet.x - can.global_position.x) < KICK_REACH and absf(feet.y - can.global_position.y) < KICK_HEIGHT:
			_kick(can, signf(player.velocity.x))
	var on: Sprite2D = null
	if player.is_on_floor():
		for sheet in _sheets:
			if absf(feet.y - sheet.global_position.y) < 4.0 and absf(feet.x - sheet.global_position.x) < sheet.texture.get_width() * sheet.scale.x * 0.5:
				on = sheet
	_step -= delta
	if on != null and (on != underfoot or booming() and _step <= 0.0):
		Sfx.play(&"land_metal", -7.0 if on != underfoot else -12.0, 0.08, 0, 0.7)
		_step = STEP_SECONDS
	underfoot = on
	for sheet in _sheets:
		var lean := clampf((feet.x - sheet.global_position.x) / 28.0, -1.0, 1.0) if sheet == on else 0.0
		var blend := 1.0 - exp(-18.0 * delta)
		sheet.scale.y = lerpf(sheet.scale.y, sheet.scale.x * (SHEET_PRESSED if sheet == on else 1.0), blend)
		sheet.rotation = lerp_angle(sheet.rotation, lean * 0.03, blend)


func _kick(can: WatchdogCan, side: float) -> void:
	can.tip(side)
	can.create_tween().tween_property(can, "position:x", can.position.x + side * ROLL, WatchdogCan.FALL_TIME + WatchdogCan.ROCK_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	Sfx.play(&"can_tip", -3.0, 0.08)
	EventBus.world_noise.emit(can.global_position, 0.7)
	clattered.emit(can.global_position)
