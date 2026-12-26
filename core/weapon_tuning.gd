class_name WeaponTuning
extends RefCounted
## 把改裝套用到武器：回傳「改裝後的武器」副本（原資料不動）。副本記得自己的原始資料（base_of）。
## 沒有任何改裝時直接回傳原物件，不複製。

const META_BASE := &"tuning_base"
const META_PARTS := &"tuning_visual_parts"
const META_TRAITS := &"tuning_traits"


## 零件能改的數字（PartLevelData.stats）。比例是 0.1＝多一成。
const STATS: Array[StringName] = [&"damage", &"fire_rate", &"pellets", &"magazine", &"reload", &"spread", &"range", &"wear"]
## 零件給的本事（也寫在 PartLevelData.stats），用到的地方自己問 trait_of：
## air_push 空中開槍把自己往後推多快、air_kicks 落地前幾次、air_brake 往下開槍先止住掉落、ground_push 站著被推多快、dump_push 連放時站著每一發被推多快、back_blast 推開背後的人；
## quick_draw 換到這把不用等上一把、dash_reload 滑步不中斷換彈、shell_reload 換彈中斷時已經裝進去的算數、charge_walk 蓄力時走路不變慢。
const TRAITS: Array[StringName] = [&"air_push", &"air_kicks", &"air_brake", &"ground_push", &"dump_push", &"back_blast", &"quick_draw", &"dash_reload", &"shell_reload", &"charge_walk"]
const MAX_DAMAGE := 0.35  # 彈丸數也算在裡面
const MAX_FIRE_RATE := 0.2


## upgrades：該武器已有的 WeaponUpgradeData；parts：裝著的零件現在這一級的樣子。
static func apply(base: WeaponData, upgrades: Array[WeaponUpgradeData], parts: Array[PartLevelData] = []) -> WeaponData:
	if base == null:
		return null
	var effective: Array[WeaponUpgradeData] = []
	for upgrade in upgrades:
		if upgrade != null and upgrade.applies_to(base):
			effective.append(upgrade)
	if effective.is_empty() and parts.is_empty():
		return base
	var tuned := base.duplicate() as WeaponData
	tuned.set_meta(META_BASE, base)
	var visual_parts := 0
	for upgrade in effective:
		if upgrade.effect >= WeaponUpgradeData.Effect.MAGAZINE and upgrade.effect <= WeaponUpgradeData.Effect.RELOAD:
			visual_parts |= 1 << int(upgrade.effect)
		match upgrade.effect:
			WeaponUpgradeData.Effect.MAGAZINE:
				tuned.magazine_size = maxi(base.magazine_size + 1, roundi(base.magazine_size * (1.0 + upgrade.amount)))
			WeaponUpgradeData.Effect.SPREAD:
				tuned.spread_degrees = base.spread_degrees * (1.0 - upgrade.amount)
				tuned.random_spread_degrees = base.random_spread_degrees * (1.0 - upgrade.amount)
			WeaponUpgradeData.Effect.RELOAD:
				tuned.reload_time = maxf(0.2, base.reload_time * (1.0 - upgrade.amount))
	tuned.set_meta(META_PARTS, visual_parts)
	if not parts.is_empty():
		_add_parts(tuned, parts)
	return tuned


## 所有零件先加總、再套一次，所以順序不影響結果。子彈與重招另外複製，原本的資料不動。
static func _add_parts(tuned: WeaponData, parts: Array[PartLevelData]) -> void:
	var sum: Dictionary[StringName, float] = {}
	for stat: StringName in STATS + TRAITS:
		sum[stat] = 0.0
	var status: HitStatusData = null
	var gunfire := &""
	for level in parts:
		for stat in level.stats:
			sum[stat] += level.stats[stat]
		status = level.status if level.status != null else status
		gunfire = level.gunfire if level.gunfire != &"" else gunfire
		tuned.charged = level.charged if level.charged != null else tuned.charged
		if not level.melee_profile.is_empty():
			tuned.melee_profile = level.melee_profile
	if tuned.has_magazine():
		tuned.magazine_size = maxi(tuned.ammo_per_shot, tuned.magazine_size + roundi(sum[&"magazine"]))
	tuned.reload_time = maxf(0.2, tuned.reload_time * (1.0 + sum[&"reload"]))
	tuned.fire_interval /= maxf(0.1, 1.0 + minf(MAX_FIRE_RATE, sum[&"fire_rate"]))
	tuned.set_meta(META_TRAITS, sum)
	_change_shot(tuned, sum.duplicate(), status, gunfire)
	if tuned.charged != null:
		tuned.charged = tuned.charged.duplicate() as ChargedShotData
		tuned.charged.shot = tuned.charged.shot.duplicate() as WeaponData
		if sum[&"charge_walk"] > 0.0:
			tuned.charged.move_scale = 1.0
		var heavy: Dictionary[StringName, float] = sum.duplicate()
		heavy[&"pellets"] = 0.0  # 重招自己決定打幾顆
		_change_shot(tuned.charged.shot, heavy, status, gunfire if tuned.charged.dump else &"")  # 連放打的是平常的子彈，槍口的樣子照零件


static func _change_shot(weapon: WeaponData, sum: Dictionary[StringName, float], status: HitStatusData, gunfire: StringName) -> void:
	weapon.spread_degrees *= maxf(0.0, 1.0 + sum[&"spread"])
	weapon.random_spread_degrees *= maxf(0.0, 1.0 + sum[&"spread"])
	if weapon.projectile == null:
		return
	var shot := weapon.projectile.duplicate() as ProjectileSpec
	var most := weapon.projectile.damage * weapon.pellets * (1.0 + MAX_DAMAGE)
	shot.damage = clampi(roundi(shot.damage * (1.0 + sum[&"damage"])), 1, maxi(1, floori(shot.damage * (1.0 + MAX_DAMAGE))))
	weapon.pellets = clampi(weapon.pellets + roundi(sum[&"pellets"]), 1, maxi(1, floori(most / shot.damage)))
	shot.wear += roundi(sum[&"wear"])
	shot.lifetime *= maxf(0.1, 1.0 + sum[&"range"])
	shot.status = status if status != null else shot.status
	shot.gunfire = gunfire if gunfire != &"" else shot.gunfire
	weapon.projectile = shot


## 改裝後武器的原始資料；沒被改裝過的武器就是它自己。
static func base_of(weapon: WeaponData) -> WeaponData:
	if weapon != null and weapon.has_meta(META_BASE):
		return weapon.get_meta(META_BASE) as WeaponData
	return weapon



## 近戰的傷害要乘多少；和槍用同一個上限。
static func melee_damage(weapon: WeaponData) -> float:
	return 1.0 + minf(MAX_DAMAGE, trait_of(weapon, &"damage"))


## 裝著的零件給的本事；沒有就是 0。
static func trait_of(weapon: WeaponData, key: StringName) -> float:
	return weapon.get_meta(META_TRAITS, {}).get(key, 0.0) if weapon != null else 0.0


static func visual_parts(weapon: WeaponData) -> int:
	return int(weapon.get_meta(META_PARTS, 0)) if weapon != null else 0
