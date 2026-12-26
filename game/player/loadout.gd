class_name Loadout
extends RefCounted
## 玩家武器欄：第 1 欄為主武器（備彈無限），其餘最多 3 把撿到的武器。
## 每把武器各自保留「彈匣」與「備彈」；彈匣打空要換彈，彈匣與備彈都打光的武器會自動切回主武器。
## 滾輪循環切換、數字鍵直選；可序列化成 Dictionary 存到檢查點，重生時還原。

signal changed
## 手上的武器換成另一把（滾輪、數字鍵、撿到、彈盡自動切回），讀檔還原不算；換槍音效用。
signal weapon_switched
signal reload_started
signal reload_finished
signal reload_cancelled

## 一發一發裝的彈倉：換彈進度的哪一段在推子彈。前面把槍放低，後面拉護木、抬槍。
const SHELL_FROM := 0.12
const SHELL_TO := 0.86

const PRIMARY := 0
## 武器欄的格數來自主角的手感資料（PlayerTuning.weapon_slots），讀不到時用 DEFAULT_SLOTS。
const TUNING_PATH := "res://data/player/player_tuning.tres"
const DEFAULT_SLOTS := 6
static var _slot_limit := 0
const FALLBACK_PRIMARY := "res://data/weapons/pistol.tres"
## 快照格式版本（舊版只有總彈量 "ammo"）。
const SNAPSHOT_VERSION := 2

var active_slot := PRIMARY

## 改裝後的實際武器（讀數值用）；沒有改裝時與 _bases 是同一個物件。
var _weapons: Array[WeaponData] = []
## 原始武器資料（存檔、比對 id 用）。
var _bases: Array[WeaponData] = []
var _mag: Array[int] = []
## -1 代表無限備彈。
var _reserve: Array[int] = []
var _reload_left := 0.0
var _reload_total := 0.0


## 武器欄的格數（只讀一次資料）。
static func slot_limit() -> int:
	if _slot_limit <= 0:
		var tuning := load(TUNING_PATH) as PlayerTuning if ResourceLoader.exists(TUNING_PATH) else null
		if tuning == null:
			push_error("[Loadout] 讀不到 %s，武器欄改用預設 %d 格" % [TUNING_PATH, DEFAULT_SLOTS])
		_slot_limit = clampi(tuning.weapon_slots, 1, 9) if tuning != null else DEFAULT_SLOTS
	return _slot_limit


func reset(primary: WeaponData) -> void:
	_weapons.clear()
	_bases.clear()
	_mag.clear()
	_reserve.clear()
	_cancel_reload()
	if primary != null:
		_append(primary)
	active_slot = PRIMARY
	changed.emit()


func slot_count() -> int:
	return _weapons.size()


func weapon_in(slot: int) -> WeaponData:
	return _weapons[slot] if slot >= 0 and slot < _weapons.size() else null


func mag_in(slot: int) -> int:
	return _mag[slot] if slot >= 0 and slot < _mag.size() else 0


## -1 代表無限。
func reserve_in(slot: int) -> int:
	return _reserve[slot] if slot >= 0 and slot < _reserve.size() else 0


func active_weapon() -> WeaponData:
	return weapon_in(active_slot)


func find_slot(weapon_id: StringName) -> int:
	for i in _weapons.size():
		if _weapons[i] != null and _weapons[i].id == weapon_id:
			return i
	return -1


## 撿到武器：已有同款則補滿備彈；有空位就加入；滿了就取代目前手上的非主武器。
## 撿到後自動切換過去（switch 為 false 時手上那把不動；手上那把被換掉時照樣切換）。回傳放入的欄位。
func equip(weapon: WeaponData, switch := true) -> int:
	if weapon == null:
		return -1
	var slot := find_slot(weapon.id)
	if slot >= 0:
		_reserve[slot] = maxi(_reserve[slot], weapon.max_reserve)
		if not weapon.has_magazine():
			_mag[slot] = 0
	elif _weapons.size() < slot_limit():
		_append(weapon)
		slot = _weapons.size() - 1
	else:
		slot = active_slot if active_slot != PRIMARY else _weapons.size() - 1
		_bases[slot] = weapon
		_weapons[slot] = _effective(weapon)
		_mag[slot] = _weapons[slot].magazine_size
		_reserve[slot] = weapon.max_reserve
	if not switch and slot != active_slot:
		changed.emit()
		return slot
	_cancel_reload()
	var switched := slot != active_slot
	active_slot = slot
	changed.emit()
	if switched:
		weapon_switched.emit()
	return slot


## 循環切換到下一把（direction = 1）或上一把（-1）還有彈藥的武器。換武器會中斷換彈。
func cycle(direction: int) -> void:
	var count := _weapons.size()
	if count <= 1:
		return
	for step in range(1, count):
		var slot := posmod(active_slot + step * signi(direction), count)
		if _is_usable(slot):
			_switch_to(slot)
			return


func select(slot: int) -> void:
	if can_select(slot):
		_switch_to(slot)


## 這一欄可以換成手上武器嗎（有武器、有彈藥、而且不是目前這一把）。
func can_select(slot: int) -> bool:
	return slot != active_slot and _is_usable(slot)


## 改裝、零件或配置變動後重新計算每把武器的實際數值。換零件不會多出子彈：彈匣變大不補，變小時放不下的退回備彈。
func retune() -> void:
	for i in _weapons.size():
		var after := _effective(_bases[i])
		_weapons[i] = after
		if after.has_magazine() and _mag[i] > after.magazine_size:
			if not _reserve_is_infinite(i):
				_reserve[i] += _mag[i] - after.magazine_size
			_mag[i] = after.magazine_size
	changed.emit()


# ---------------------------------------------------------------------------
# 射擊與換彈
# ---------------------------------------------------------------------------

## 射擊前呼叫。換彈中或彈匣不足回傳 false；彈匣空了會自動開始換彈。
## rounds 大於 0 時改用這個發數（重彈），平常用武器自己的。
func consume_ammo(rounds := 0) -> bool:
	var weapon := active_weapon()
	if can_break_reload(rounds):
		cancel_reload()  # 裝到一半就開槍：已經裝進去的算數
	if weapon == null or is_reloading():
		return false
	if not weapon.has_magazine():
		return true
	var cost := rounds if rounds > 0 else maxi(1, weapon.ammo_per_shot)
	if _mag[active_slot] < cost:
		if not start_reload() and _reserve[active_slot] == 0:
			select(PRIMARY)
		return false
	_mag[active_slot] -= cost
	if _mag[active_slot] < maxi(1, weapon.ammo_per_shot):
		if _reserve[active_slot] == 0:
			# 彈匣與備彈都打光：切回主武器。
			if active_slot != PRIMARY:
				active_slot = PRIMARY
		else:
			_begin_reload(weapon)
	changed.emit()
	return true


## 手動換彈。沒有彈匣、彈匣已滿、沒有備彈或正在換彈時回傳 false。
func start_reload() -> bool:
	var weapon := active_weapon()
	if weapon == null or not weapon.has_magazine() or is_reloading():
		return false
	if _mag[active_slot] >= weapon.magazine_size or _reserve[active_slot] == 0:
		return false
	_begin_reload(weapon)
	changed.emit()
	return true


## 每個物理影格呼叫，推進換彈計時。換彈完成回傳 true。
func tick(delta: float) -> bool:
	if not is_reloading():
		return false
	_reload_left -= delta
	if _reload_left > 0.0:
		return false
	_finish_reload()
	return true


func is_reloading() -> bool:
	return _reload_total > 0.0


## 換彈進度 0~1（沒在換彈時為 0）。
func reload_progress() -> float:
	return clampf(1.0 - _reload_left / _reload_total, 0.0, 1.0) if is_reloading() else 0.0


## 依備彈上限的比例回補備彈（目前武器備彈無限時，回補第一把有限備彈的武器）。終結技獎勵。
func refill_ratio(ratio: float) -> void:
	if _reserve_is_infinite(active_slot):
		for i in _weapons.size():
			if not _reserve_is_infinite(i):
				refill_slot(i, ratio)
				return
	else:
		refill_slot(active_slot, ratio)


## 補某一欄的備彈，回傳實際補了幾發。
func refill_slot(slot: int, ratio: float) -> int:
	if ratio <= 0.0 or slot < 0 or _reserve_is_infinite(slot):
		return 0
	var before := _reserve[slot]
	_reserve[slot] = maxi(before, mini(_weapons[slot].max_reserve, before + ceili(_weapons[slot].max_reserve * ratio)))
	if _reserve[slot] != before:
		changed.emit()
	return _reserve[slot] - before


## 該補彈藥的那一欄：手上的武器；手上的不吃備彈就是身上最缺的那一把，都不吃備彈是 -1。
func ammo_slot() -> int:
	if not _reserve_is_infinite(active_slot):
		return active_slot
	var lowest := -1
	for i in _weapons.size():
		if not _reserve_is_infinite(i) and (lowest < 0 or ammo_ratio(i) < ammo_ratio(lowest)):
			lowest = i
	return lowest


## 那一欄的備彈剩幾成；不吃備彈的武器永遠是滿的。
func ammo_ratio(slot: int) -> float:
	if slot < 0 or _reserve_is_infinite(slot) or _weapons[slot].max_reserve <= 0:
		return 1.0
	return float(_reserve[slot]) / _weapons[slot].max_reserve


## 全部武器的彈匣與備彈補滿（電話亭整備）。換彈中就取消這次換彈（彈匣已經是滿的）。
func refill_all() -> void:
	for i in _weapons.size():
		var weapon := _weapons[i]
		if weapon.has_magazine():
			_mag[i] = weapon.magazine_size
		if not _reserve_is_infinite(i):
			_reserve[i] = maxi(_reserve[i], weapon.max_reserve)
	_cancel_reload()
	changed.emit()


## 直接設定某一欄的彈匣與備彈（實驗室與測試用，例如做出「彈匣空了、備彈也沒了」的空槍）；備彈 -1 代表無限。
func set_ammo(slot: int, mag: int, reserve: int) -> void:
	if slot < 0 or slot >= _weapons.size():
		return
	_cancel_reload()
	_mag[slot] = clampi(mag, 0, maxi(0, _weapons[slot].magazine_size))
	_reserve[slot] = reserve
	changed.emit()


# ---------------------------------------------------------------------------
# 存檔
# ---------------------------------------------------------------------------

## 在一份裝備快照裡加上一把武器（NE-433：撿到的武器寫進檢查點）。快照的其他欄位（例如消耗品）原樣保留；
## 已經有這把就原樣回傳；加入的規則與實際撿起時相同（有空位就加、滿了取代最後一把非主武器），手上拿的仍是原本那把。
static func snapshot_with(snapshot: Dictionary, weapon: WeaponData, default_primary: WeaponData) -> Dictionary:
	var result := snapshot.duplicate(true)
	if weapon == null:
		return result
	var temp := Loadout.new()
	temp.restore(snapshot, default_primary)
	if temp.find_slot(weapon.id) >= 0:
		return result
	var holding := temp.active_slot
	temp.active_slot = PRIMARY
	temp.equip(weapon)
	temp.active_slot = holding if holding < temp.slot_count() else PRIMARY
	result.merge(temp.snapshot(), true)
	return result


func snapshot() -> Dictionary:
	var paths: Array[String] = []
	for weapon in _bases:
		paths.append(weapon.resource_path if weapon != null else "")
	return {"version": SNAPSHOT_VERSION, "weapons": paths, "mag": _mag.duplicate(), "reserve": _reserve.duplicate(), "active": active_slot}


## 從快照還原；資料不完整或資源遺失時略過該武器並保證主武器存在。
## 相容舊版快照（只有總彈量）：總彈量先填彈匣，剩下的當備彈。
func restore(data: Dictionary, default_primary: WeaponData) -> void:
	reset(default_primary)
	var paths: Variant = data.get("weapons", [])
	if typeof(paths) != TYPE_ARRAY:
		if default_primary != null:
			return
		paths = []
	var mags: Array = _int_array(data.get("mag", []))
	var reserves: Array = _int_array(data.get("reserve", []))
	var legacy: Array = _int_array(data.get("ammo", [])) if not data.has("mag") else []
	_weapons.clear()
	_bases.clear()
	_mag.clear()
	_reserve.clear()
	for i in mini(slot_limit(), (paths as Array).size()):
		var path := str(paths[i])
		var weapon: WeaponData = load(path) as WeaponData if not path.is_empty() and ResourceLoader.exists(path) else null
		if weapon == null:
			continue
		_append(weapon)
		var slot := _weapons.size() - 1
		if i < legacy.size():
			_apply_legacy_ammo(slot, int(legacy[i]))
		else:
			if i < mags.size():
				_mag[slot] = clampi(int(mags[i]), 0, _weapons[slot].magazine_size)
			if i < reserves.size():
				# 換小彈匣退回來的子彈會讓備彈暫時多出不到一個彈匣。
				_reserve[slot] = -1 if weapon.has_infinite_reserve() else clampi(int(reserves[i]), 0, weapon.max_reserve + _weapons[slot].magazine_size)
	if _weapons.is_empty() and default_primary == null:
		default_primary = load(FALLBACK_PRIMARY) as WeaponData if ResourceLoader.exists(FALLBACK_PRIMARY) else null
		var recovery := "先空著手（讀不到 %s）" % FALLBACK_PRIMARY if default_primary == null else "改用 %s" % FALLBACK_PRIMARY
		push_warning("[Loadout] player_tuning.default_weapon 缺漏，loadout.weapons 無有效武器；%s" % recovery)
	if default_primary != null and find_slot(default_primary.id) < 0:
		var primary := _effective(default_primary)
		_bases.insert(0, default_primary)
		_weapons.insert(0, primary)
		_mag.insert(0, primary.magazine_size)
		_reserve.insert(0, default_primary.max_reserve)
	var wanted := int(data.get("active", PRIMARY))
	active_slot = wanted if _is_usable(wanted) else PRIMARY
	changed.emit()


# ---------------------------------------------------------------------------

func _append(weapon: WeaponData) -> void:
	var effective := _effective(weapon)
	_bases.append(weapon)
	_weapons.append(effective)
	_mag.append(effective.magazine_size)
	_reserve.append(weapon.max_reserve)


static func _effective(base: WeaponData) -> WeaponData:
	return Progression.tuned(base)


func _switch_to(slot: int) -> void:
	_load(_shells_in())
	_cancel_reload()
	active_slot = slot
	changed.emit()
	weapon_switched.emit()


func _begin_reload(weapon: WeaponData) -> void:
	_reload_total = maxf(0.01, weapon.reload_time)
	_reload_left = _reload_total
	reload_started.emit()


## 最多裝進 rounds 發：不超過彈匣、不超過備彈。
func _load(rounds: int) -> void:
	var take := mini(rounds, active_weapon().magazine_size - _mag[active_slot]) if rounds > 0 else 0
	if not _reserve_is_infinite(active_slot):
		take = mini(take, _reserve[active_slot])
		_reserve[active_slot] -= take
	_mag[active_slot] += take


## 正在換彈，但已經裝進去的夠開一槍（零件的 shell_reload）。
func can_break_reload(rounds := 0) -> bool:
	return is_reloading() and _shells_in() >= maxi(rounds, maxi(1, active_weapon().ammo_per_shot))


## 一發一發裝的話推到第幾發，小數是這一發推到哪裡。
func shells_pushed() -> float:
	if not is_reloading():
		return 0.0
	return clampf((reload_progress() - SHELL_FROM) / (SHELL_TO - SHELL_FROM), 0.0, 1.0) * shells_to_load()


func shells_to_load() -> int:
	var room := active_weapon().magazine_size - _mag[active_slot]
	return room if _reserve_is_infinite(active_slot) else mini(room, _reserve[active_slot])


## 推一發佔幾秒。
func shell_time() -> float:
	return _reload_total * (SHELL_TO - SHELL_FROM) / maxi(1, shells_to_load())


## 這次換彈到現在已經裝進去幾發；整匣換的槍是 0。
func _shells_in() -> int:
	var weapon := active_weapon()
	if not is_reloading() or WeaponTuning.trait_of(weapon, &"shell_reload") <= 0.0:
		return 0
	return floori(shells_pushed())


func _finish_reload() -> void:
	var weapon := active_weapon()
	_cancel_reload()
	if weapon == null or not weapon.has_magazine():
		return
	_load(weapon.magazine_size)
	reload_finished.emit()
	changed.emit()


## 玩家主動取消換彈（衝刺、近戰）：回傳是否真的取消了一次換彈；不會觸發完成。
func cancel_reload() -> bool:
	if not is_reloading():
		return false
	_load(_shells_in())
	_cancel_reload()
	reload_cancelled.emit()
	changed.emit()
	return true


## 彈匣空了、備彈也沒有（或沒在換彈時）扣扳機算空槍；傳回是否為空槍。
func is_dry() -> bool:
	var weapon := active_weapon()
	if weapon == null or not weapon.has_magazine() or is_reloading():
		return false
	return _mag[active_slot] < maxi(1, weapon.ammo_per_shot)


func _cancel_reload() -> void:
	_reload_left = 0.0
	_reload_total = 0.0


func _apply_legacy_ammo(slot: int, total: int) -> void:
	var weapon := _weapons[slot]
	if total < 0 or weapon.has_infinite_reserve():
		return
	_mag[slot] = mini(total, weapon.magazine_size)
	_reserve[slot] = clampi(total - _mag[slot], 0, weapon.max_reserve)


func _reserve_is_infinite(slot: int) -> bool:
	return _reserve[slot] < 0


func _is_usable(slot: int) -> bool:
	if slot < 0 or slot >= _weapons.size() or _weapons[slot] == null:
		return false
	return not _weapons[slot].has_magazine() or _mag[slot] > 0 or _reserve[slot] != 0


static func _int_array(value: Variant) -> Array:
	return value if typeof(value) == TYPE_ARRAY else []
