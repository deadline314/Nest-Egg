class_name SupplyDrops
extends RefCounted
## 擊敗敵人後要不要掉補給、掉哪一種（NE-578）：看主角當下缺什麼，數值在 data/economy/drops.json。
## 缺得最急的優先，一個敵人最多一份；什麼都不缺就不掉。沒掉到急需的東西時，下一次的機率逐次提高。

const PATH := "res://data/economy/drops.json"
const HEALTH := &"health"
const AMMO := &"ammo"
## 資料缺漏或寫錯時用的值。
const DEFAULTS := {
	"health": {"below": 0.7, "weight": 1.0}, "ammo": {"below": 0.5, "weight": 0.9},
	"items": {"med_injector": 0.15, "shield_cell": 0.12},
	"need_chance": 0.7, "enemy_share": 0.5, "streak_step": 0.2, "finisher_bonus": 0.2, "max_chance": 0.95, "ammo_refill": 0.34,
	"difficulty": {"assist": 1.3, "standard": 1.0, "hardcore": 0.75},
}
## 還沒撿的掉落補給都在這一組；同一種還在地上就不再掉。
const GROUP := &"supply_drops"

static var _config: Dictionary = {}
static var _streak := 0


static func config() -> Dictionary:
	if _config.is_empty():
		var json := JSON.new()
		var parsed := json.parse(FileAccess.get_file_as_string(PATH)) == OK
		if not parsed or not json.data is Dictionary:
			push_error("[SupplyDrops] 讀不到 %s（第 %d 行：%s），全部改用預設值。" % [PATH, json.get_error_line(), json.get_error_message()])
		_config = checked(json.data if parsed and json.data is Dictionary else {})
	return _config


## 每一格都是 0 到 2 之間的數字；不是就記錄位置並用預設值。
static func checked(raw: Dictionary, defaults: Dictionary = DEFAULTS, where := PATH) -> Dictionary:
	var result := {}
	for key: String in defaults:
		var value: Variant = raw.get(key)
		if defaults[key] is Dictionary:
			result[key] = checked(value if value is Dictionary else {}, defaults[key], "%s/%s" % [where, key])
		elif (value is float or value is int) and float(value) >= 0.0 and float(value) <= 2.0:
			result[key] = float(value)
		else:
			push_error("[SupplyDrops] %s/%s 要是 0 到 2 之間的數字，現在是 %s，改用 %s。" % [where, key, value, defaults[key]])
			result[key] = defaults[key]
	return result


## 主角現在缺什麼：種類 → 有多急（0 到 1）。
static func needs(player: Player) -> Dictionary:
	var result := {}
	if player == null or player.is_dead():
		return result
	var rules := config()
	var short := _shortage(player.health.ratio(), rules["health"])
	if short > 0.0:
		result[HEALTH] = short
	short = _shortage(player.loadout.ammo_ratio(player.loadout.ammo_slot()), rules["ammo"])
	if short > 0.0:
		result[AMMO] = short
	for id: String in rules["items"]:
		if ConsumableBag.find(StringName(id)) != null and player.consumables.count(StringName(id)) == 0:
			result[StringName(id)] = rules["items"][id]
	return result


static func _shortage(ratio: float, rule: Dictionary) -> float:
	return clampf(1.0 - ratio / maxf(0.01, rule["below"]), 0.0, 1.0) * float(rule["weight"])


## 這個敵人掉哪一種補給；空字串＝不掉。on_ground：地上還沒撿的種類。roll 是 0 到 1 的亂數。
static func choose(wanted: Dictionary, enemy_chance: float, finisher: bool, difficulty: StringName, on_ground: Array, roll: float) -> StringName:
	var kind := &""
	for id: StringName in wanted:
		if not on_ground.has(id) and (kind == &"" or wanted[id] > wanted[kind]):
			kind = id
	if kind == &"":
		return kind
	var rules := config()
	var need: float = wanted[kind]
	var chance: float = need * (rules["need_chance"] + rules["streak_step"] * _streak) + enemy_chance * rules["enemy_share"]
	if finisher:
		chance += rules["finisher_bonus"]
	if roll < minf(rules["max_chance"], chance * float(rules["difficulty"].get(String(difficulty), 1.0))):
		_streak = 0
		return kind
	_streak += 1
	return &""


static func make(kind: StringName) -> Pickup:
	match kind:
		HEALTH:
			return HealthPickup.new()
		AMMO:
			return AmmoPickup.new()
	var item := ConsumableBag.find(kind)
	if item == null:
		push_error("[SupplyDrops] 沒有這種補給：%s" % kind)
		return null
	var pickup := ConsumablePickup.new()
	pickup.configure(item)
	return pickup
