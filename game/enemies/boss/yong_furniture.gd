class_name YongFurniture
extends Node
## 帳房裡搬得動的家具（NE-607）：阿勇舉過頭砸出去，砸到哪就留在哪，可以再搬。
## 直接搬關卡原本擺的那一件（PropNode），燈光與貼圖都跟著走。

const FLIGHT := 0.55
const ARC := 26.0
const DAMAGE := 2
const SOURCE := &"yong_furniture"
## 砸爛的樣子：banker_desk 用 desk，teller_cage 用 cage。
const BROKEN := "res://art/props/yong/%s_broken.png"

var prop: PropNode
## 底邊中點（世界座標）與歪斜。
var foot := Vector2.ZERO
var tilt := 0.0
var held := false
## 壓垮了，搬不起來。
var wrecked := false

var _boss: PatternBoss
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _flight := -1.0
var _struck := false


func setup(boss: PatternBoss, p_prop: PropNode) -> void:
	_boss = boss
	prop = p_prop
	foot = prop.to_global(prop.data.size * Vector2(0.5, 1.0))


func is_resting() -> bool:
	return not held and not wrecked and _flight < 0.0


func size() -> Vector2:
	return prop.data.size


func rect() -> Rect2:
	return Rect2(foot - size() * Vector2(0.5, 1.0), size())


## 抬起來：amount 0＝還在地上、1＝舉過頭。
func lift(amount: float, hands: Vector2, shake: float) -> void:
	held = true
	var ease_up := amount * amount * (3.0 - 2.0 * amount)
	_place(Vector2(lerpf(foot.x, hands.x, ease_up), lerpf(_boss.global_position.y, hands.y, ease_up)), shake)


func throw_to(x: float) -> void:
	held = false
	_struck = false
	_from = _bottom()
	_to = Vector2(x, _boss.global_position.y)
	_flight = 0.0


## 掉下來（他撐不住，或被打斷）。
func drop(x: float) -> void:
	held = false
	_flight = -1.0
	_land(Vector2(x, _boss.global_position.y))


## 壓在他身上垮掉：換成砸爛的樣子，不能再搬。
func wreck(x: float) -> void:
	wrecked = true
	drop(x)
	Fx.shards(foot - Vector2(0, size().y * 0.5), Color(0.32, 0.18, 0.12), 8, 170.0, 1.0, 7.0)
	_place(foot, 0.0)
	prop.show_broken(BROKEN % String(prop.data.id).get_slice("__", 1).get_slice("_", 1))


func _physics_process(delta: float) -> void:
	if _flight < 0.0:
		return
	_flight += delta
	var u := clampf(_flight / FLIGHT, 0.0, 1.0)
	var at := _from.lerp(_to, u)
	at.y = lerpf(_from.y, _to.y, u * u) - sin(u * PI) * ARC
	_place(at, signf(_to.x - _from.x) * u * 0.5)
	if not _struck and is_instance_valid(_boss):
		var result := _boss._strike_player(at - Vector2(0, size().y * 0.5), size() * 0.7, DAMAGE, SOURCE, 200.0)
		_struck = result != &"whiff"
	if u >= 1.0:
		_flight = -1.0
		_land(_to)


func _land(at: Vector2) -> void:
	foot = at
	_place(at, 0.05 if at.x > _from.x else -0.05)
	Fx.dust(at, 9, 70.0)
	Fx.shards(at - Vector2(0, 10), Color(0.32, 0.18, 0.12), 5, 130.0, 0.8, 5.0)
	Feel.shake_strength(5.0, 0.25, Vector2.DOWN, at)
	Sfx.play(&"yong_furniture_land", 0.0, 0.04, 1)


## 現在底邊中點在哪裡。
func _bottom() -> Vector2:
	return prop.to_global(size() * Vector2(0.5, 1.0))


func _place(bottom: Vector2, angle: float) -> void:
	tilt = angle
	prop.rotation = angle
	prop.global_position = bottom - (size() * Vector2(0.5, 1.0)).rotated(angle)
