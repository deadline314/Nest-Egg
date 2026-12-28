class_name NpcHandRest
extends Resource
## 場景人物的一隻手一直擱在哪裡、手上拿著什麼（NE-568）：撐傘、抱外套、手擱在膝上。
## 座標是相對腳底的像素，不隨面向左右翻；拿東西的人要搭配 NpcData.bystander（不會轉身）。

const HANDS: Array[StringName] = [&"front", &"back"]
## 沒有指定掌心位置（用手骨的位置去對）。
const NO_CONTACT := Vector2(-1, -1)

@export var hand: StringName = &"front"
## 手照動作自由活動、東西跟著掌心走（發出去的傳單，NE-619）；這時 at 與 contact 不用，angle 是東西相對手的方向，人可以轉身。
@export var follows_hand := false
## 手要在的位置。
@export var at := Vector2.ZERO
## 手的方向（弧度）。
@export var angle := 0.0
## 用手部貼圖上的哪一點去對 at（貼圖像素）。
@export var contact := NO_CONTACT
## 用哪一種握法合著（character.json 的 grip_shapes；空白＝平常的手）。寫了就不用 contact。
@export var shape: StringName = &""
## 手上的東西（空白＝空手）、用貼圖的哪一塊、握在哪一點（該塊的像素）、縮放。
@export var texture: Texture2D
@export var region := Rect2()
@export var grip := Vector2.ZERO
@export var texture_scale := 1.0


## 交給 CutsceneActor.set_hand_target 的指令：手直接在定位上，沒有伸過去的過程。
func reach_step() -> Dictionary:
	var step := {"hand": String(hand), "space": "actor", "to": [at.x, at.y], "angle": angle, "time": 0.0}
	if shape != &"":
		step.merge({"grip": true, "shape": String(shape)})
	elif contact != NO_CONTACT:
		step["contact"] = [contact.x, contact.y]
	return step


func validate(owner_id: StringName) -> PackedStringArray:
	var problems := PackedStringArray()
	if not HANDS.has(hand):
		problems.append("人物 %s 的手只能是 front 或 back（現在是「%s」）" % [owner_id, hand])
	if not at.is_finite() or not is_finite(angle):
		problems.append("人物 %s 的 %s 手位置不是有效數字" % [owner_id, hand])
	if follows_hand and texture == null:
		problems.append("人物 %s 的 %s 手設了 follows_hand，但沒有指定手上的東西" % [owner_id, hand])
	if texture != null and texture_scale <= 0.0:
		problems.append("人物 %s 的 %s 手上的東西縮放必須大於 0" % [owner_id, hand])
	return problems
