class_name HealthComponent
extends Node
## 生命值元件：受傷、治療、無敵時間與死亡判定。
## 與外觀、操控完全解耦，玩家／敵人／載具共用。

signal health_changed(current: int, maximum: int)
signal damaged(info: DamageInfo)
signal healed(amount: int)
signal died(info: DamageInfo)

var max_health: int = 3
## 每次受傷後自動給予的無敵秒數。
var invulnerability_time: float = 0.0
var current: int = 0
var is_dead: bool = false
## 受傷最多扣到這個值（0＝可以死亡）。劇情頭目在門檻前停住用（例如血量 25% 的選擇、制伏前不會被打死）；
## 已經低於它時不再往下扣，但仍算命中（受擊回饋照常）。
var floor_health: int = 0

var _invulnerable_left: float = 0.0
## 不顯示在外觀上的保護（登場演出，NE-577）。
var _guarded_left: float = 0.0


func setup(p_max_health: int, p_invulnerability_time: float) -> void:
	max_health = maxi(1, p_max_health)
	invulnerability_time = maxf(0.0, p_invulnerability_time)
	current = max_health
	is_dead = false


func _ready() -> void:
	if current <= 0 and not is_dead:
		current = max_health


func _physics_process(delta: float) -> void:
	if _invulnerable_left > 0.0:
		_invulnerable_left = maxf(0.0, _invulnerable_left - delta)
	_guarded_left = maxf(0.0, _guarded_left - delta)


func is_invulnerable() -> bool:
	return _invulnerable_left > 0.0 or _guarded_left > 0.0


## 要讓玩家看得出來的無敵還剩幾秒：受傷後的算，演出的保護不算。
func shown_invulnerability_left() -> float:
	return _invulnerable_left


func shows_invulnerability() -> bool:
	return _invulnerable_left > 0.0


func grant_invulnerability(seconds: float, shown := true) -> void:
	if shown:
		_invulnerable_left = maxf(_invulnerable_left, seconds)
	else:
		_guarded_left = maxf(_guarded_left, seconds)


func can_take_damage(info: DamageInfo = null) -> bool:
	if is_dead:
		return false
	if info != null and info.ignore_invulnerability:
		return true
	return not is_invulnerable()


## 成功造成傷害時回傳 true。
func take_damage(info: DamageInfo) -> bool:
	if info == null or info.amount <= 0 or not can_take_damage(info):
		return false
	current = maxi(mini(maxi(0, floor_health), current), current - info.amount)
	if invulnerability_time > 0.0:
		grant_invulnerability(invulnerability_time)
	damaged.emit(info)
	health_changed.emit(current, max_health)
	if current == 0:
		is_dead = true
		died.emit(info)
	return true


## 直接擊殺（例如載具掉落深淵）。
func kill(info: DamageInfo) -> void:
	if is_dead:
		return
	current = 0
	is_dead = true
	health_changed.emit(current, max_health)
	died.emit(info)


func preview_heal(amount: int) -> int:
	return clampi(amount, 0, maxi(0, max_health - current)) if not is_dead else 0


## 回傳實際回復量。
func heal(amount: int) -> int:
	if is_dead or amount <= 0:
		return 0
	var before := current
	current = mini(max_health, current + amount)
	var gained := current - before
	publish_heal(gained)
	return gained


## 正式寫入批次可先安裝生命值，再與其他同步結果一起通知。
func publish_heal(gained: int) -> void:
	if gained > 0:
		healed.emit(gained)
		health_changed.emit(current, max_health)


func is_full() -> bool:
	return current >= max_health


## 危險血量（剩三分之一以下，至少 1 點）：血條的心跳閃爍與玩家的低血量提示音共用這個門檻。
static func is_low(p_current: int, p_maximum: int) -> bool:
	return p_current > 0 and p_maximum > 0 and p_current <= maxi(1, ceili(p_maximum / 3.0))


func ratio() -> float:
	return float(current) / float(max_health)
