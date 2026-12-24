class_name FireFx
extends Node2D
## 全遊戲的火共用這一個介面（NE-601）：擁有者掛一個（attach），在自己的物理格裡呼叫 jet／flare／cling，停止呼叫火就自己熄。
## 怎麼算、怎麼畫由 data/feel/fire.json 的 style 決定；加一種畫法＝繼承這個類別、在 STYLES 加一行。
## 擁有者被頓幀凍結時火也停住。油桶爆開的火、地上的油火不屬於任何人，由 Fx 掛的那一個負責（Fx.burn_ground）。

const SETTINGS_PATH := "res://data/feel/fire.json"
const STYLES: Dictionary[StringName, String] = {
	&"puffs": "res://game/fx/fire/fire_puffs.gd",
	&"tongues": "res://game/fx/fire/fire_tongues.gd",
}
const DEFAULT_STYLE := &"puffs"
## 火光多久變一次、手繪的火多久換一張。
const FRAME_TIME := 0.055
## 噴滿時的長度：短的火按比例縮小。
const FULL_REACH := 78.0

enum Stop { NONE, BODY, WALL }

## 現在用哪一種；空的＝還沒讀設定檔。截圖與測試可以直接指定。
static var style := &""

var _time := 0.0
var _from := Vector2.ZERO
var _dir := Vector2.RIGHT
var _reach := 0.0
var _stop := INF
var _stop_kind := Stop.NONE
var _wall := INF
var _aim := 0.0
var _fed := false
var _cling := 0.0
var _cling_bounds := Rect2()
var _cling_drift := Vector2.ZERO
var _cling_rig: CharacterRig
var _small: TelegraphFx


static func attach(parent: Node) -> FireFx:
	var fx := (load(STYLES[current_style()]) as GDScript).new() as FireFx
	parent.add_child(fx)
	return fx


static func current_style() -> StringName:
	if not STYLES.has(style):
		var wanted: Variant = RigLibrary.load_json(SETTINGS_PATH).get("style", "")
		style = StringName(str(wanted))
		if not STYLES.has(style):
			push_error("[FireFx] %s 的 style「%s」不認得，可用的是 %s；改用 %s" % [SETTINGS_PATH, wanted, STYLES.keys(), DEFAULT_STYLE])
			style = DEFAULT_STYLE
	return style


func _init() -> void:
	name = "FireFx"
	top_level = true
	z_as_relative = false
	light_mask = 0


## 持續噴出的火：每個物理格呼叫一次。reach 是長度；stop 是前方多遠碰到東西（沿著 direction），kind 是碰到什麼；
## wall 是牆有多遠，人擋在牆前面時兩個都給，繞過人的火才不會穿進牆裡。
## aim 是火還在往外伸時最後會到多遠：火要飛才會到，照著它噴，看得到的火才跟得上 reach。
func jet(from: Vector2, direction: Vector2, reach: float, stop := INF, kind := Stop.NONE, wall := INF, aim := 0.0) -> void:
	_from = from
	_dir = direction.normalized()
	_reach = reach
	_stop = stop if kind != Stop.NONE else INF  # 火還沒長到那裡也先記著：上一次噴出去的火不會穿過去
	_stop_kind = kind if stop < reach else Stop.NONE
	_wall = wall
	_aim = maxf(reach, aim)
	_fed = true
	set_physics_process(true)


## 小火苗（漏油的破口、引信、散熱口）：每個物理格呼叫一次，half 是最寬處的半高。同一格可以有好幾處。
func flare(from: Vector2, to: Vector2, amount: float, half := 4.0) -> void:
	if _small == null:
		_small = TelegraphFx.attach(self)
	_small.flame(from, to, amount, half)


## 身上沾到的小火苗：每個物理格呼叫，bounds 是身體現在的範圍（世界座標），strength 1 → 0 越燒越小；速度讓火往反方向斜。
## rig 有給的話，火苗沿著手腳長。
func cling(bounds: Rect2, velocity: Vector2, strength: float, rig: CharacterRig = null) -> void:
	_cling_bounds = bounds
	_cling_drift = velocity
	_cling = strength
	_cling_rig = rig
	set_physics_process(true)


## 地上的一片油火：at 是地面上的中心，half 是半寬，燒 seconds 秒，越燒越小；delay 秒後才燒起來。只是畫面，不傷人。
func pool(_at: Vector2, _half: float, _seconds: float, _delay := 0.0) -> void:
	pass


## 一口就噴完的火（龍息口）：spread 是往兩側散開的弧度，stop 是前方多遠有牆。這種畫法沒有做就回傳 false。
func gust(_from: Vector2, _direction: Vector2, _reach: float, _spread: float, _count: int, _size: float, _stop := INF, _floor_y := INF) -> bool:
	return false


## 炸開的一團火與煙。這種畫法沒有做就回傳 false，由呼叫端改用原本的。
func burst(_at: Vector2, _radius: float, _floor_y := INF) -> bool:
	return false


func is_burning() -> bool:
	return _fed


## 看得到的火噴到多遠（從噴口算起，像素）。
func tip() -> float:
	return 0.0
