extends "res://game/level/environment/flood_water.gd"
## 從一扇門衝出來的水（FilmFlood）：門口最高，往兩邊漫開、越遠越淺，最前面一道浪頭，最後退到只剩淺淺一層，一直留在地上。畫法全部沿用淹水街道的水。

const FAR_LEFT := 128.0
const FAR_RIGHT := 896.0
const SPREAD := 2.1       ## 幾秒漫到六成遠
const HEAD := 34.0        ## 門口的水牆多高
const HEAD_FALLS := 1.5
const SHEET := 9.0        ## 漫過貨道的那一層多深
const SHEET_GONE := Vector2(3.6, 7.4)
const BORE := 17.0        ## 最前面那道浪頭
const BORE_FALLS := 2.6
const LEFT := 3.2         ## 退完還留多深
const LEFT_EDGE := 60.0   ## 留下的那一層從邊緣多遠開始變薄
const SEEP := 1.9         ## 衝開前幾秒開始滲水

var since := -INF
var middle := 0.0
var half := 0.0


func reach(right: bool) -> float:
	return 8.0 + (FAR_RIGHT if right else FAR_LEFT) * (1.0 - exp(-maxf(since, 0.0) / SPREAD))


func depth_at(x: float) -> float:
	var out := absf(x - middle)
	if since < 0.0:
		var wet := smoothstep(-SEEP, 0.0, since)
		return 3.2 * wet * clampf((70.0 * wet - out) / 24.0, 0.0, 1.0)
	var front := reach(x > middle)
	var behind := front - maxf(0.0, out - half)
	if behind <= 0.0:
		return 0.0
	var head := HEAD * exp(-since / HEAD_FALLS) * minf(1.0, since / 0.14) * pow(behind / front, 1.6)
	var sheet := SHEET * (1.0 - smoothstep(SHEET_GONE.x, SHEET_GONE.y, since)) * minf(1.0, behind / 26.0)
	var bore := BORE * exp(-since / BORE_FALLS) * smoothstep(0.0, 13.0, behind) * exp(-behind / 46.0) * minf(1.0, since / 0.4)
	return maxf(head + sheet + bore, LEFT * minf(1.0, behind / LEFT_EDGE) * minf(1.0, since / 0.3))


func surface_at(x: float) -> float:
	var depth := depth_at(x)
	# 越深越亂：門口的水是翻滾的，漫開之後只剩小波。
	var rough := clampf(depth / 9.0, 0.0, 2.6) * (0.35 if _calm else 1.0)
	return line_y - depth + (sin(x * 0.05 + _time * 3.1) * 1.2 + sin(x * 0.13 - _time * 7.7) * 0.9 + sin(x * 0.31 + _time * 11.3) * 0.5) * rough


func advance(delta: float, pixels_to_uv: float) -> void:
	var strong := exp(-since / BORE_FALLS)
	crest_x = middle + half + reach(true) - 12.0 if since > 0.0 and strong > 0.12 else INF
	crest_power = strong
	super.advance(delta, pixels_to_uv)


## 乾的地方什麼都不畫；淺的地方看得到的水面也窄。
func _shape() -> void:
	super._shape()
	for i in _body.size() / 2:
		var depth := depth_at(_body[i * 2].x)
		var y := _body[i * 2].y + above
		if depth < 0.4:
			_body[i * 2].y = floor_y
			_body[i * 2 + 1].y = floor_y
		_far[i * 2].y = y - surface * clampf(depth / 9.0, 0.0, 1.0)
		_far[i * 2 + 1].y = y + (1.0 if depth >= 0.4 else 0.0)
