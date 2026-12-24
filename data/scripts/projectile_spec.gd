class_name ProjectileSpec
extends Resource
## 子彈規格：玩家武器、敵人與頭目共用。
## source_id 會被敗北圖鑑用來判斷死因，請與 data/codex/defeat_cards.json 的 id 對應。

## Scene scale bounds keep accepted values far inside float32 vector arithmetic.
const MAX_SPEED_MULTIPLIER := 8.0
const MAX_VECTOR_COMPONENT := 1000000.0
const NUMERIC_LIMITS := {
	"speed": 10000.0, "gravity": 10000.0, "lifetime": 30.0, "knockback": 10000.0,
	"explosion_radius": 1024.0, "trail_distance": 40.0, "radius": 128.0,
	"length": 512.0,
}
const INTEGER_LIMITS := {"damage": 10000, "stagger": 1000, "pierce": 512, "guard_pierce": 9,
	"explosion_damage": 10000, "wear": 10}

@export var source_id: StringName = &""

@export_group("Motion")
@export var speed: float = 400.0
@export var gravity: float = 0.0
@export var lifetime: float = 1.0

@export_group("Damage")
@export var damage: int = 1
@export var stagger: int = 1
@export var knockback: float = 40.0
## 可貫穿的目標數量（0 = 命中即消失）。
@export var pierce: int = 0
## 破甲等級（DamageInfo.guard_pierce）：0 打不穿任何格擋，雷射 1 穿巡檢器格柵，軌道砲 2 穿盾與重裝甲（NE-433）。
@export_range(0, 9) var guard_pierce: int = 0
## 打中的部位磨損算幾倍（只影響部位壞得多快，不影響傷害）。
@export var wear: int = 1
@export var passes_walls: bool = false
## 打中的人整個飛出去（NE-593）；空的＝一般擊退。
@export var launch: LaunchData
## 打中的人沾上什麼（燒、電）；空的＝沒有。
@export var status: HitStatusData
## 打中會壞的部位時直接打壞（NE-648）；頭目的部位只算挨了一下。
@export var breaks_parts: bool = false
## 打得穿材質准許的牆（TerrainMaterialData.shot_depth），只穿一道，之後打中第一個東西就停（NE-648）。
@export var pierces_wall: bool = false
@export var explosion_radius: float = 0.0
@export var explosion_damage: int = 0
@export var explode_on_expire: bool = false

@export_group("Visual")
## Shape is decorative; radius remains the shared physical head radius.
@export_enum("round", "rifle", "compact", "pellet", "slug", "energy", "rail", "grenade", "shell", "organic", "wave", "quake", "paper") var visual_style: String = "round"
## 開槍的樣子（data/feel/gunfire.json 的 looks）；留空就依 visual_style 挑。
@export var gunfire: StringName = &""
## 曳光最長幾個世界像素。實際長度是「一次曝光飛過的距離」，所以慢的子彈短、慢動作時縮成一顆彈頭（見 Projectile.EXPOSURE）。
@export_range(0.0, 40.0) var trail_distance: float = 14.0
@export var radius: float = 3.0
@export var length: float = 8.0
@export var color: Color = Color.WHITE
## 火箭類：飛行時每隔一小段冒一縷煙。
@export var smoke_trail: bool = false


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if source_id == &"":
		errors.append("source_id missing")
	errors.append_array(numeric_problems())
	if visual_style not in ["round", "rifle", "compact", "pellet", "slug", "energy", "rail", "grenade", "shell", "organic", "wave", "quake", "paper"]:
		errors.append("visual_style unknown style: " + visual_style)
	if launch != null:
		errors.append_array(launch.validate())
	if status != null:
		errors.append_array(status.validate())
	if gunfire != &"" and not GunFx.look_ids().has(String(gunfire)):
		errors.append("gunfire unknown look: " + String(gunfire))
	return errors


## Numeric checks are shared with direct pool callers; anonymous test/ability specs
## keep their legacy identity behavior while catalog resources require source_id.
func numeric_problems() -> PackedStringArray:
	var errors := PackedStringArray()
	var components := {"r": color.r, "g": color.g, "b": color.b, "a": color.a}
	for field: String in components:
		var value: float = components[field]
		var limit := 1.0 if field == "a" else 8.0
		if not is_finite(value) or value < 0.0 or value > limit:
			errors.append("color/%s outside finite 0–%s" % [field, limit])
	for field: String in NUMERIC_LIMITS:
		var value := float(get(field))
		if not is_finite(value) or value < 0.0 or value > float(NUMERIC_LIMITS[field]):
			errors.append("%s must be finite in 0–%s" % [field, NUMERIC_LIMITS[field]])
	if speed <= 0.0 or lifetime <= 0.0 or radius <= 0.0 or damage < 1:
		errors.append("speed/lifetime/radius/damage must be positive")
	for field: String in INTEGER_LIMITS:
		if int(get(field)) < 0 or int(get(field)) > int(INTEGER_LIMITS[field]):
			errors.append("%s outside 0–%s" % [field, INTEGER_LIMITS[field]])
	return errors


func spawn_problems(origin: Vector2, direction: Vector2, speed_multiplier: float) -> PackedStringArray:
	var errors := numeric_problems()
	for field: String in ["origin", "direction"]:
		var value: Vector2 = origin if field == "origin" else direction
		if not is_finite(value.x) or not is_finite(value.y) or absf(value.x) > MAX_VECTOR_COMPONENT or absf(value.y) > MAX_VECTOR_COMPONENT:
			errors.append("%s components must be finite within +/- %s" % [field, MAX_VECTOR_COMPONENT])
	if not is_finite(speed_multiplier) or speed_multiplier <= 0.0 or speed_multiplier > MAX_SPEED_MULTIPLIER:
		errors.append("speed_multiplier must be finite in (0,%s]" % MAX_SPEED_MULTIPLIER)
	return errors


func source_context() -> String:
	return resource_path if not resource_path.is_empty() else "ProjectileSpec %s" % source_id
