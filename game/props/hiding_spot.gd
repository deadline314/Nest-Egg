class_name HidingSpot
extends Node2D
## 可躲藏的位置：掛著塑膠條門簾的凹室。玩家蹲在簾子後面（腳在凹室範圍內、蹲著）時，還沒進入戰鬥的敵人看不到他，
## 從面前走過去也一樣；已經在戰鬥或被警報引來的敵人照常看得到。站起來、走出去或開槍打到人就不再藏得住。
## 簾子畫在角色前面：人走過時條簾會晃，蹲在裡面時簾子變得比較密，看得出「藏好了」。
## 原點在凹室最左那一格的地面上（關卡把生成物放在格子中央，這裡往左挪半格）。不存進檢查點，沒有狀態要還原。

const GROUP := &"hiding_spots"
## 腳要在凹室裡面多深才算藏好（像素，左右各留這麼多）。
const EDGE_MARGIN := 4.0
## 蹲著的人身後的腳和身前的腳各伸出多遠；蹲在凹室邊上時慢慢挪進來，腳才不會露在簾子外。
const BACK_REACH := 26.0
const FRONT_REACH := 15.0
const TUCK_SPEED := 45.0
## 腳底離地面多近才算蹲在地上。
const FLOOR_BAND := 4.0
const ART := "res://art/props/drawn_fixtures/"
## 十條塑膠條在圖上的分界（圖寬的幾分之幾）。
const STRIP_EDGES: Array[float] = [0.052, 0.154, 0.25, 0.345, 0.428, 0.49, 0.578, 0.669, 0.763, 0.853, 0.948]
## 條簾晃動：人穿過時依速度給一個擺幅，之後慢慢停下（像素、每秒衰減、擺動頻率）。
const SWAY_MAX := 3.0
const SWAY_DECAY := 2.5
const SWAY_RATE := 9.0
## 平常有一點穿堂風：下緣慢慢擺幾像素。子彈穿過、爆炸震到時給多大的擺幅，爆炸的影響範圍是半徑的幾倍。
const DRAFT_PIXELS := 0.7
const DRAFT_RATE := 1.1
const SHOT_SWAY := 2.4
const BLAST_REACH := 3.0
const PROMPT_MARGIN := 40.0
const CURTAIN_SOUND := &"brush_plastic"
const ENTER_DB := -8.0
const EXIT_DB := -12.0

## 沒有人躲的時候簾子比較透，藏好了比較密。
const STRIP_TINT := Color(0.86, 1.0, 1.1, 0.6)
const STRIP_HIDDEN := Color(0.76, 0.88, 0.97, 0.92)
## 藏好時蓋在凹室上的陰影：簾子後面的人變暗，一眼看得出「藏住了」。
const HIDDEN_SHADE := Color(0.02, 0.03, 0.05, 0.45)

static var _spots: Array[HidingSpot] = []

var data: HidingSpotData
var cell := Vector2i.ZERO
var width := 32.0
var height := 48.0

var _half_tile := 8.0
var _sway := 0.0
var _sway_time := 0.0
var _time := 0.0
var _on_screen := false
var _hidden := false
var _curtain: _Curtain
var _alcove: Texture2D
var _strips: Texture2D
var _prompt: WorldPrompt
var _player_ref := PlayerRef.new()


## 目標（玩家）是不是正蹲在任何一處簾子後面。敵人判斷看不看得到玩家時用（只對還沒進入戰鬥的敵人有效）。
static func conceals(target: Node2D) -> bool:
	var player := target as Player
	if player == null or not player.is_crouching or _spots.is_empty():
		return false
	for spot in _spots:
		if spot.contains_feet(player.global_position):
			return true
	return false


func configure(p_data: HidingSpotData, p_cell: Vector2i, tile_size: int) -> void:
	data = p_data
	cell = p_cell
	width = float(data.width_tiles * tile_size)
	height = float(data.height_tiles * tile_size)
	_half_tile = tile_size * 0.5


func _ready() -> void:
	if data == null:
		push_error("[HidingSpot] 未指定 HidingSpotData（格 %s），已移除。" % cell)
		queue_free()
		return
	add_to_group(GROUP)
	position.x -= _half_tile
	_alcove = LitTextures.load_texture(ART + "alcove.png", Vector2i(384, 384))
	_strips = LitTextures.load_texture(ART + "strips.png", Vector2i(384, 384))
	_curtain = _Curtain.new()
	_curtain.host = self
	add_child(_curtain)
	add_to_group(SwayKick.GROUP)  # 爆炸對整個群組呼叫 blast
	SwayKick.listen(self, Rect2(0.0, -height, width, height))
	var notifier := VisibleOnScreenNotifier2D.new()
	notifier.rect = Rect2(0.0, -height, width, height)
	notifier.screen_entered.connect(func() -> void: _on_screen = true)
	notifier.screen_exited.connect(func() -> void: _on_screen = false)
	add_child(notifier)
	var hint := data.hint_for(Story.language)
	if not hint.is_empty():
		_prompt = WorldPrompt.new()
		_prompt.text = hint
		_prompt.once = data.hint
		_prompt.reach_check = _prompt_in_reach
		_prompt.position = Vector2(width * 0.5, -height)
		_prompt.offset = Vector2(0.0, -14.0)
		add_child(_prompt)


func _enter_tree() -> void:
	if not _spots.has(self):
		_spots.append(self)


func _exit_tree() -> void:
	_spots.erase(self)


## 腳底（世界座標）是不是在凹室裡、貼著地面。
func contains_feet(feet: Vector2) -> bool:
	var at := feet - global_position
	return at.x >= EDGE_MARGIN and at.x <= width - EDGE_MARGIN and absf(at.y) <= FLOOR_BAND


## 子彈或刀穿過簾子：條簾往那一邊甩一下，窸窣一聲。
func grazed(_at: Vector2, along: Vector2, _blade := false) -> void:
	_swing(SHOT_SWAY if along.x >= 0.0 else -SHOT_SWAY)


func blast(world_position: Vector2, radius: float) -> void:
	var away := global_position.x + width * 0.5 - world_position.x
	if absf(away) < radius * BLAST_REACH and absf(global_position.y - world_position.y) < radius * BLAST_REACH:
		_swing(SWAY_MAX if away >= 0.0 else -SWAY_MAX)


func _swing(amount: float) -> void:
	if absf(_sway) < 0.5:
		Sfx.play(CURTAIN_SOUND, EXIT_DB, 0.08)
	if not Settings.get_reduce_ui_motion():
		_sway = amount
		_sway_time = 0.0


func is_hiding_player() -> bool:
	return _hidden


func _prompt_in_reach() -> bool:
	var player := _player_ref.get_player(get_tree())
	if player == null or _hidden:
		return false
	var at := player.global_position - global_position
	return at.x > -PROMPT_MARGIN and at.x < width + PROMPT_MARGIN and absf(at.y) <= FLOOR_BAND + 2.0


func _physics_process(delta: float) -> void:
	var player := _player_ref.get_player(get_tree())
	var hidden := player != null and player.is_crouching and contains_feet(player.global_position)
	var changed := hidden != _hidden
	if changed:
		# BG-134：鑽進、鑽出條簾各一聲塑膠條摩擦，進去比出來大一點。
		Sfx.play(CURTAIN_SOUND, ENTER_DB if hidden else EXIT_DB, 0.08)
	_hidden = hidden
	if hidden and is_zero_approx(player.velocity.x):
		var left := BACK_REACH if player.facing > 0 else FRONT_REACH
		var right := FRONT_REACH if player.facing > 0 else BACK_REACH
		var inside := clampf(player.global_position.x, global_position.x + left, global_position.x + width - right)
		player.global_position.x = move_toward(player.global_position.x, inside, TUCK_SPEED * delta)
	# 人穿過簾子時條簾跟著晃；「減少介面動態」時不晃。
	if player != null and not Settings.get_reduce_ui_motion():
		var at := player.global_position - global_position
		if at.x > -4.0 and at.x < width + 4.0 and absf(at.y) <= height and absf(player.velocity.x) > 20.0:
			_sway = clampf(maxf(absf(_sway), absf(player.velocity.x) / 60.0) * signf(player.velocity.x), -SWAY_MAX, SWAY_MAX)
	if not is_zero_approx(_sway):
		_sway_time += delta
		_sway = move_toward(_sway, 0.0, SWAY_DECAY * delta)
	_time += delta
	if changed or (_on_screen and not Settings.get_reduce_ui_motion()):
		_curtain.queue_redraw()


## 某一條簾在底部偏移多少（像素）：越靠近中間擺得越大，相鄰兩條不同步。
func strip_offset(index: int) -> float:
	if Settings.get_reduce_ui_motion():
		return 0.0
	return _sway * sin(_sway_time * SWAY_RATE + float(index) * 0.9) + DRAFT_PIXELS * sin(_time * DRAFT_RATE + float(index) * 0.55)


# ---------------------------------------------------------------------------
# 外觀（手繪）：凹室與門框在角色後面，一條一條的舊塑膠簾在角色前面。
# ---------------------------------------------------------------------------

func _draw() -> void:
	if data != null:
		draw_texture_rect(_alcove, Rect2(0.0, -height, width, height), false)


class _Curtain:
	extends Node2D

	var host: HidingSpot

	func _init() -> void:
		z_as_relative = false
		z_index = WorldLayers.ABOVE_CHARACTERS

	func _draw() -> void:
		if host == null or host.data == null:
			return
		if host._hidden:
			var clear := Color(HidingSpot.HIDDEN_SHADE, 0.0)
			draw_polygon(PackedVector2Array([Vector2(4.0, 3.0 - host.height), Vector2(host.width - 4.0, 3.0 - host.height), Vector2(host.width - 4.0, -1.0), Vector2(4.0, -1.0)]),
					PackedColorArray([HidingSpot.HIDDEN_SHADE, HidingSpot.HIDDEN_SHADE, clear, clear]))
		# 每條上端夾在橫桿上不動，下端跟著晃。
		var tint := PackedColorArray([HidingSpot.STRIP_HIDDEN if host._hidden else HidingSpot.STRIP_TINT])
		for i in HidingSpot.STRIP_EDGES.size() - 1:
			var left := HidingSpot.STRIP_EDGES[i]
			var right := HidingSpot.STRIP_EDGES[i + 1]
			var drift := host.strip_offset(i)
			draw_polygon(PackedVector2Array([Vector2(left * host.width, -host.height), Vector2(right * host.width, -host.height),
					Vector2(right * host.width + drift, 0.0), Vector2(left * host.width + drift, 0.0)]), tint,
					PackedVector2Array([Vector2(left, 0.0), Vector2(right, 0.0), Vector2(right, 1.0), Vector2(left, 1.0)]), host._strips)
