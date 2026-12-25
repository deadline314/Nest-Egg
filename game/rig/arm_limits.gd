class_name ArmLimits
extends RefCounted
## 伸手的限制（NE-598）：手肘不高過下巴，前臂不橫過臉。只算位置，不碰骨頭；HumanoidAnimator.place_hand 用它修正手腕。
## 單位是骨架像素；頭骨的原點在下巴後面，臉在它的前上方。

const FACE := Vector2(1.2, -5.0)   ## 臉的中心（相對頭骨，跟著頭轉）
const FACE_RADIUS := 4.5
const CLEAR := 0.1                 ## 比這個還少就當成沒有碰到
const STEPS := 12
const MOVED := 0.75                ## 手腕被移開超過這個距離，就不算碰到目標


## 兩段骨頭夠得到 wrist 時手肘的位置（和 HumanoidAnimator._reach_arm 同一個彎向）。
static func elbow_of(shoulder: Vector2, wrist: Vector2, upper: float, lower: float) -> Vector2:
	var to := wrist - shoulder
	var distance := clampf(to.length(), absf(upper - lower) + 0.01, upper + lower - 0.01)
	var bend := acos(clampf((upper * upper + distance * distance - lower * lower) / (2.0 * upper * distance), -1.0, 1.0))
	return shoulder + Vector2.from_angle(to.angle() + bend) * upper


## 肩膀往 ahead 送 slide 之後，手肘在原本肩膀前面多遠（NE-695）。
static func elbow_ahead(shoulder: Vector2, ahead: Vector2, slide: float, wrist: Vector2, upper: float, lower: float) -> float:
	return (elbow_of(shoulder + ahead * slide, wrist, upper, lower) - shoulder).dot(ahead)


## 肩膀最多往 ahead 送多遠，手肘還不會折得比 fold（弧度）更緊；手在臉旁邊時肩膀不能再靠過去。
static func slide_room(shoulder: Vector2, ahead: Vector2, wrist: Vector2, upper: float, lower: float, fold: float) -> float:
	var to := wrist - shoulder
	var along := to.dot(ahead)
	var closest := upper * upper + lower * lower - 2.0 * upper * lower * cos(fold)
	return maxf(0.0, along - sqrt(maxf(0.0, closest - (to - ahead * along).length_squared())))


## 手肘高過下巴多少（沿身體的上方向，躺著也對；負的是在下巴以下）。
static func elbow_over(elbow: Vector2, head: Vector2, up: Vector2) -> float:
	return (elbow - head).dot(up)


## 前臂壓進臉多深（0＝沒有碰到）。
static func face_overlap(elbow: Vector2, wrist: Vector2, head: Vector2, head_angle: float) -> float:
	var face := head + FACE.rotated(head_angle)
	return maxf(0.0, FACE_RADIUS - Geometry2D.get_closest_point_to_segment(face, elbow, wrist).distance_to(face))


## 離 wrist 最近、手臂又合理的手腕位置；本來就合理時原封不動。
static func clear_wrist(shoulder: Vector2, wrist: Vector2, upper: float, lower: float, head: Vector2, head_angle: float, up: Vector2) -> Vector2:
	var face := head + FACE.rotated(head_angle)
	var at := wrist
	for i in STEPS:
		var elbow := elbow_of(shoulder, at, upper, lower)
		var over := elbow_over(elbow, head, up)
		var nearest := Geometry2D.get_closest_point_to_segment(face, elbow, at)
		var deep := FACE_RADIUS - nearest.distance_to(face)
		if over <= CLEAR and deep <= CLEAR:
			break
		if over > CLEAR:
			at -= up * over
		if deep > CLEAR:
			var out := (nearest - face).normalized() if not nearest.is_equal_approx(face) else Vector2.RIGHT.rotated(head_angle)
			at += out * deep / maxf(0.35, inverse_lerp(0.0, lower, nearest.distance_to(elbow)))
		var span := at - shoulder
		at = shoulder + span.normalized() * clampf(span.length(), absf(upper - lower) + 0.02, upper + lower - 0.02)
	return at
