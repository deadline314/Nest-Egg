class_name ChargedShotData
extends Resource
## 槍的「按住再放開」那一發（NE-593、NE-648）。WeaponData.charged 有填就有這一招；upgrade 有寫的要先買那項技巧。
## 蓄力那一發本身也是一份 WeaponData（子彈、耗彈、後座、槍口、震動、間隔），開火走同一條路。

## 解鎖它的技巧（data/upgrades 的 id，效果是 GUN_TECHNIQUE）；空的＝拿到槍就會。
@export var upgrade: StringName = &""
@export var shot: WeaponData
## 這一招怎麼按、會怎樣，一句（NE-694）；寫法見 WeaponData.special。
@export var special: String = ""
@export var localized_specials: Dictionary[String, String] = {}
## 按住多久才算蓄好（秒）。不能比這把槍的射擊間隔短，不然放開時上一發的間隔還沒過、打不出去。
@export var hold_time: float = 0.56
## 蓄好之後走路的速度倍率。
@export_range(0.0, 1.0) var move_scale: float = 0.55
## 按住本來是連發的槍：要先點一下、馬上再按住才算蓄力，單純按住照舊連發。
@export var after_tap := false
## 要站定：一開始蓄就走不動，離開地面就取消。
@export var braced := false
## 打完之後幾秒內不能再用這一招（電容重新充）；0＝不用等。
@export var recharge: float = 0.0
## 蓄力時手上有沒有換上一顆彈，以及那顆彈的顏色。
@export var loads_round := true
@export var round_tint := Color.WHITE
## 蓄力時越叫越高的聲音（音效名稱），蓄好就停；空的＝不出聲。
@export var whine: StringName = &""
## 連放：放開時把彈匣剩下的依序打完，至少要剩兩發；每發隔幾秒、每多一發散開多幾度。
@export var dump := false
@export var dump_interval: float = 0.12
@export var dump_spread: float = 0.0


func special_for(language: String) -> String:
	return StoryLocale.optional_text(localized_specials, language, special)


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if special.strip_edges().is_empty():
		errors.append("charged/special missing")
	if not is_finite(hold_time) or hold_time < 0.1 or hold_time > 5.0:
		errors.append("charged/hold_time must be finite in 0.1–5")
	if not is_finite(move_scale) or move_scale < 0.0 or move_scale > 1.0:
		errors.append("charged/move_scale outside 0–1")
	if not is_finite(recharge) or recharge < 0.0 or recharge > 60.0:
		errors.append("charged/recharge must be finite in 0–60")
	if not is_finite(dump_interval) or dump_interval < WeaponData.MIN_FIRE_INTERVAL or dump_interval > 1.0:
		errors.append("charged/dump_interval must be finite in %s–1" % WeaponData.MIN_FIRE_INTERVAL)
	if not is_finite(dump_spread) or dump_spread < 0.0 or dump_spread > 45.0:
		errors.append("charged/dump_spread must be finite in 0–45")
	if whine != &"" and not Sfx.has_named(whine):
		errors.append("charged/whine unknown sound: " + String(whine))
	if shot == null:
		errors.append("charged/shot missing")
	elif shot.charged != null or shot.is_melee():
		errors.append("charged/shot must be a plain gun shot")
	else:
		for problem in shot.validate():
			errors.append("charged/shot " + problem)
	return errors
