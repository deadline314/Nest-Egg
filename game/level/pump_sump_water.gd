extends "res://game/level/environment/flood_water.gd"
## 泵室集水槽的水（PumpSump）：葉輪推起來的水包、抽水時的漩渦、倒灌回來的浪。池邊不會高過地面，畫法沿用淹水街道的水。

const BULGE := 74.0        ## 葉輪前面那一包水的半寬
const LIP := 64.0          ## 離池邊多近開始壓平

var middle := 0.0
var brim := 0.0
var pit := Vector2.ZERO    ## 池子上緣的左右；bank 是兩邊斜坡各有多寬
var bank := 0.0
var heave := 0.0           ## 葉輪前面抬高（負的是往下吸）多少
var rough := 0.0           ## 水面多亂


func surface_at(x: float) -> float:
	var churn := (swell + rough * 3.0) * (0.35 if _calm else 1.0)
	var y := line_y + (sin(x * 0.045 + _time * 1.5) * 0.9 + sin(x * 0.11 - _time * 2.3) * 0.5 + sin(x * 0.23 + _time * 9.0) * 0.45 * rough) * churn
	y -= heave * exp(-pow((x - middle) / BULGE, 2.0)) + crest_at(x)
	if y < brim:   # 高過地面的部分只留在池子中間，靠近池邊壓回地面
		y = brim - (brim - y) * smoothstep(0.0, LIP, minf(x - view.x, view.y - x))
	return minf(y, floor_y - 1.0)


func floor_at(x: float) -> float:
	var into := minf(x - pit.x, pit.y - x)
	return floor_y if into >= bank else lerpf(brim, floor_y, maxf(0.0, into) / bank)
