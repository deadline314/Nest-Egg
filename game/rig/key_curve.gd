class_name KeyCurve
extends RefCounted
## 關鍵點之間速度連續的內插（NE-488）：三次 Hermite，切線用 Catmull-Rom（前後兩點的斜率）。
## 端點與標記為「停」的關鍵點切線為 0（預備的頂點、收招的終點會停住），其餘關鍵點直接穿過去不減速。
## 全部標記為停時就等於每段各自 smoothstep（舊寫法）。
## times 要遞增；values 與 times 一樣長；stops 可以比較短（沒寫到的不停）。


static func sample(times: PackedFloat64Array, values: PackedFloat64Array, stops: PackedByteArray, t: float) -> float:
	var last := times.size() - 1
	if last < 0:
		return 0.0
	if last == 0 or t <= times[0]:
		return values[0]
	if t >= times[last]:
		return values[last]
	var i := 0
	while i < last - 1 and t > times[i + 1]:
		i += 1
	var span := maxf(0.0001, times[i + 1] - times[i])
	var s := (t - times[i]) / span
	var m0 := _slope(times, values, stops, i) * span
	var m1 := _slope(times, values, stops, i + 1) * span
	var s2 := s * s
	var s3 := s2 * s
	return (2.0 * s3 - 3.0 * s2 + 1.0) * values[i] + (s3 - 2.0 * s2 + s) * m0 \
			+ (-2.0 * s3 + 3.0 * s2) * values[i + 1] + (s3 - s2) * m1


static func _slope(times: PackedFloat64Array, values: PackedFloat64Array, stops: PackedByteArray, i: int) -> float:
	if i <= 0 or i >= times.size() - 1 or (i < stops.size() and stops[i] != 0):
		return 0.0
	return (values[i + 1] - values[i - 1]) / maxf(0.0001, times[i + 1] - times[i - 1])
