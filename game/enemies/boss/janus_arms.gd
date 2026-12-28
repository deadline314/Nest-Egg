class_name JanusArms
extends RefCounted
## 守門人門架兩側的夾臂（NE-640，待看 25）：樑從頂梁兩頭的束環伸出來，吊臂三節往下伸，滑座夾在最下面一節，夾臂三節往裡伸。
## 每一節至少留 KEEP 在上一節裡，算出來的位置不會分開；平常收著、夾臂往上折。
## 一律用機器自己的座標（面向右、原點在他腳下）。side：-1 後面、1 前面；誰在左邊右邊由 JanusGantry 換算。

## 吊臂離中線多遠：收著、伸出去；收起來時每往裡夾一點就跟著往回拉。
const STOWED_X := 46.0
const OPEN_X := 72.0
const PULL_IN := 10.0
## 滑座的高度：收著時。
const STOWED_Y := -72.0
## 夾塊的面離中線多遠：張開、夾到底（後面到椅背，前面到他的膝蓋）。
const OPEN_FACE := 38.0
const SHUT_FACE: Array[float] = [23.5, 8.0]
## 樑的中線、吊臂外管的上緣。
const BEAM_Y := -109.1
const HANG_TOP := -101.0
## 每一節多長、夾塊從最後一節的頭再凸出去多少。
const HANG: Array[float] = [28.0, 27.0]
const ARM: Array[float] = [26.0, 25.0]
const PAD := 9.35
## 一節最多伸到只剩這麼長留在上一節裡。
const KEEP := 4.0
const HOSE := Color("b2582a")

const NAMES := {
	-1: [&"rear_beam", &"rear_hang_outer", &"rear_hang_mid", &"rear_hang_inner", &"rear_arm_block", &"rear_arm_outer", &"rear_arm_mid", &"rear_arm_inner", &"rear_arm_axle"],
	1: [&"front_beam", &"front_hang_outer", &"front_hang_mid", &"front_hang_inner", &"front_arm_block", &"front_arm_outer", &"front_arm_mid", &"front_arm_inner", &"front_arm_axle"]}
enum {BEAM, HANG_OUTER, HANG_MID, HANG_INNER, BLOCK, ARM_OUTER, ARM_MID, ARM_INNER, AXLE}


## 一側現在的樣子。
class Clamp:
	var x := STOWED_X
	var y := STOWED_Y
	var face := 0.0
	## 往上折多少：1＝整支貼著吊臂。
	var fold := 1.0
	## 油管被打斷了，兩截垂著。
	var cut := false


## 面向右時的後、前。
var rear := Clamp.new()
var front := Clamp.new()


func side(which: int) -> Clamp:
	return rear if which < 0 else front


## out：伸出來多少（0 收著、1 伸好）；y：滑座的高度；closed：往裡夾了多少（1＝夾到底，可以超過）；near：這一側多像前面（0 後、1 前）。
func pose(which: int, out: float, y: float, closed: float, near: float) -> void:
	var arm := side(which)
	arm.fold = 1.0 - out
	arm.x = lerpf(STOWED_X, OPEN_X, out) - PULL_IN * closed
	arm.y = lerpf(STOWED_Y, y, out)
	arm.face = lerpf(OPEN_FACE, lerpf(SHUT_FACE[0], SHUT_FACE[1], near), closed)


## 把一側每一節的位置寫進 at；frame 是上半截現在的位置。
func place(which: int, frame: Transform2D, at: Dictionary[StringName, Transform2D]) -> void:
	var arm := side(which)
	var names: Array = NAMES[which]
	var inward := Vector2(-which, 1.0)
	at[names[BEAM]] = frame * Transform2D(Vector2(which, 0.0), Vector2.DOWN, Vector2(which * arm.x, BEAM_Y))
	at[names[HANG_OUTER]] = frame * Transform2D(0.0, Vector2(which * arm.x, HANG_TOP))
	var drop := clampf(arm.y + 5.0 - HANG_TOP - HANG[0], 0.0, (HANG[1] - KEEP) * 2.0)
	var low := HANG_TOP + HANG[0] + drop
	at[names[HANG_MID]] = frame * Transform2D(0.0, Vector2(which * arm.x, low - drop * 0.5))
	at[names[HANG_INNER]] = frame * Transform2D(0.0, Vector2(which * arm.x, low))
	var axle := frame * Transform2D(0.0, Vector2(which * arm.x, low - 5.0))
	at[names[BLOCK]] = axle
	at[names[AXLE]] = axle
	var along := axle * Transform2D(0.0, inward, 0.0, Vector2.ZERO) * Transform2D(-PI * 0.5 * arm.fold, Vector2.ZERO)
	var out := reach(which)
	at[names[ARM_OUTER]] = along
	at[names[ARM_MID]] = along * Transform2D(0.0, Vector2(ARM[0] + out * 0.5, 0.0))
	at[names[ARM_INNER]] = along * Transform2D(0.0, Vector2(ARM[0] + out, 0.0))


## 夾臂後兩節一共伸出去多長。
func reach(which: int) -> float:
	var arm := side(which)
	return clampf(arm.x - arm.face - PAD - ARM[0], 0.0, (ARM[1] - KEEP) * 2.0) * (1.0 - arm.fold)


## 油管中間那一點，沿著夾臂看：打得到的就是這裡。
func hose_point(which: int) -> Vector2:
	return Vector2((ARM[0] + reach(which) + 2.0) * 0.5, -10.0)


## 橘色油管從軸拉到夾塊；被打斷就變成兩截垂著的。along 是夾臂外節的位置。
func draw_hose(canvas: CanvasItem, which: int, along: Transform2D, tint: Color, sway: float) -> void:
	var tip := ARM[0] + reach(which) + 2.0
	canvas.draw_set_transform_matrix(along)
	if side(which).cut:
		JanusGantry.tube(canvas, Vector2(0.0, -5.0), Vector2(6.0, -13.0), Vector2(11.0 + sway, -4.0), Vector2(9.0 + sway * 2.0, 9.0), HOSE * tint)
		JanusGantry.tube(canvas, Vector2(tip, -6.4), Vector2(tip - 5.0, -11.0), Vector2(tip - 8.0 + sway, -3.0), Vector2(tip - 6.0 + sway * 2.0, 7.0), HOSE * tint)
	else:
		var rise := -8.5 - 3.0 * (1.0 - minf(1.0, reach(which) / 44.0))
		JanusGantry.tube(canvas, Vector2(0.0, -5.0), Vector2(tip * 0.25, rise), Vector2(tip * 0.7, rise - 1.0), Vector2(tip, -6.4), HOSE * tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
