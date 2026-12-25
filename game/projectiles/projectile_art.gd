extends RefCounted
## 飛行中的子彈（NE-579）：一次曝光拍到的曳光，頭亮尾淡，中間是白熱的芯；榴彈、砲彈這些夠慢的東西畫成看得清楚的實物。
## 圖集由 art_src/vfx/gunfire/build.py 產生，全部子彈共用一張圖，畫幾百發也能合併。頭的中心就是物理圓心。
const PATH := "res://art/projectiles/tracers.png"
const SIZE := Vector2(512.0, 832.0)
const ROW := 64.0
## 曳光：外觀 → 圖集的第幾列；沒列的用 round。
const TRACERS := {"rifle": 0, "round": 1, "compact": 2, "pellet": 3, "energy": 4, "rail": 5, "shell": 7}
## 凜自己的槍：硬邊、細、只有最前面亮。敵人的子彈照用上面那幾列，要躲的東西不能變細。
const HARD_TRACERS := {"round": 8, "compact": 9, "rifle": 10, "energy": 11}
## 實物：外觀 → 圖集位置、大小（直徑的幾倍）、是否染色。榴彈與砲彈照環境明暗，不發光。
const OBJECTS := {
	"grenade": {"at": Vector2(384.0, 0.0), "size": 1.35, "tinted": false},
	"shell": {"at": Vector2(384.0, 64.0), "size": 1.6, "tinted": false},
	"organic": {"at": Vector2(384.0, 128.0), "size": 3.0, "tinted": true},
}
## 貼著地面跑的震波：本體不畫，裂開的地面與推起來的塵土由 SlamFx 沿路留下。
const GROUND_WAVES: PackedStringArray = ["wave", "quake"]
## 砲彈尾焰：三張輪流，噴口在右邊中間。
const FLAMES := Rect2(0.0, 768.0, 128.0, 64.0)
const OBJECT_CELL := Vector2(96.0, 64.0)
## 一格的半寬等於幾倍半徑（和 build.py 的 1.6 一致）。
const REACH := 1.6
## 尾巴與頭各往內縮一點，貼圖過濾才不會讀到隔壁格。
const INSET := 0.75
## 敵人的子彈墊一層深色的邊：亮背景上看得清楚，也不必靠顏色分辨是誰的。
const HOSTILE_RIM := Color(0.05, 0.02, 0.03, 0.62)
const HOSTILE_RIM_SCALE := 1.5
## 曳光最粗畫到多大（半徑，像素）：判定圓比較大的子彈也只畫細長的一道，頭的中心仍然是判定的圓心。
const SLIM := 1.9
## 重彈（NE-593）：看得出是一整塊鈍頭的金屬，後面拖一小段熱氣，不是一條光。
const SLUG_PATH := "res://art/projectiles/heavy_slug.png"
const SLUG_SIZE := Vector2(12.0, 8.0)
const SLUG_TAIL := 11.0
## 會推進的砲彈，尾焰的顏色。
const EXHAUST := Color(1.0, 0.55, 0.2)
const CORE := Color(1.0, 0.97, 0.9)

static var _texture: Texture2D = _load_texture()
static var _slug: Texture2D = load(SLUG_PATH) as Texture2D if ResourceLoader.exists(SLUG_PATH) else null


## streak 是曳光拖多長（世界像素，見 Projectile.EXPOSURE）。座標以子彈為原點、+X 是飛行方向。
static func paint(canvas: CanvasItem, spec: ProjectileSpec, color: Color, team: Combat.Team, streak: float) -> void:
	if spec.visual_style in GROUND_WAVES or spec.visual_style == "paper":  # 紙由 PaperSheets 畫
		return
	var r := maxf(1.0, spec.radius)
	if _texture == null:
		canvas.draw_circle(Vector2.ZERO, r, LightKit.glow(color, 1.25))
		return
	var object: Variant = OBJECTS.get(spec.visual_style)
	if object != null:
		_paint_object(canvas, object, spec, color, r, streak)
		return
	if spec.visual_style == "slug" and _slug != null:
		_paint_tracer(canvas, float(TRACERS["shell"]) * ROW, 0.0, SLUG_SIZE.y * 0.42, minf(streak, SLUG_TAIL), LightKit.glow(EXHAUST, 1.1))
		canvas.draw_texture_rect(_slug, Rect2(-SLUG_SIZE * 0.5, SLUG_SIZE), false)
		return
	r = minf(r, SLIM)
	if team == Combat.Team.PLAYER and HARD_TRACERS.has(spec.visual_style) and streak < 1.0:
		return  # 剛離開槍口的那一格在火裡，畫出來會疊在槍管上
	var rows: Dictionary = HARD_TRACERS if team == Combat.Team.PLAYER and HARD_TRACERS.has(spec.visual_style) else TRACERS
	var row := float(rows.get(spec.visual_style, TRACERS["round"])) * ROW
	if team == Combat.Team.ENEMY:
		_paint_tracer(canvas, row, 0.0, r * HOSTILE_RIM_SCALE, streak, HOSTILE_RIM)
	_paint_tracer(canvas, row, 0.0, r, streak, LightKit.glow(color, 1.25))
	_paint_tracer(canvas, row, 192.0, r, streak, LightKit.glow(CORE.lerp(color, 0.15), 1.6))


static func _paint_tracer(canvas: CanvasItem, row: float, column: float, r: float, streak: float, color: Color) -> void:
	var half := r * REACH
	if streak > 0.5:
		canvas.draw_texture_rect_region(_texture, Rect2(-half - streak, -half, streak, half * 2.0),
				Rect2(column + INSET, row + INSET, 128.0 - INSET * 2.0, ROW - INSET * 2.0), color)
	canvas.draw_texture_rect_region(_texture, Rect2(-half, -half, half * 2.0, half * 2.0),
			Rect2(column + 128.0 + INSET, row + INSET, ROW - INSET * 2.0, ROW - INSET * 2.0), color)


static func _paint_object(canvas: CanvasItem, object: Dictionary, spec: ProjectileSpec, color: Color, r: float, streak: float) -> void:
	if spec.visual_style == "shell":
		var burn := minf(1.0, streak / (r * 4.0)) * r * 2.6  # 剛離開砲口時火還沒拉長
		var flame := Rect2(FLAMES.position + Vector2(FLAMES.size.x * (Engine.get_process_frames() / 3 % 3), 0.0), FLAMES.size)
		canvas.draw_texture_rect_region(_texture, Rect2(-r - burn * 2.0, -r * 1.15, burn * 2.0, r * 2.3), flame, LightKit.glow(Color.WHITE, 1.1))
	var height := r * 2.0 * float(object["size"]) * 0.72
	var size := Vector2(height * OBJECT_CELL.x / OBJECT_CELL.y, height)
	var shade := lerpf(0.62, 1.0, GunFx.ambient_shade())
	var tint := LightKit.glow(color, 1.1) if bool(object["tinted"]) else Color(shade, shade, shade)
	canvas.draw_texture_rect_region(_texture, Rect2(-size * 0.5, size), Rect2(object["at"], OBJECT_CELL), tint)


static func _load_texture() -> Texture2D:
	var texture := load(PATH) as Texture2D if ResourceLoader.exists(PATH) else null
	if texture != null and texture.get_size() == SIZE:
		return texture
	push_error("[ProjectileArt] 子彈圖集遺失或尺寸不是 %s，先畫成圓點：%s" % [SIZE, PATH])
	return null
