class_name CorpseRest
extends RefCounted
## 倒下的身體停穩之後不再算姿勢（NE-581）：躺著不動的那段時間，骨架每一格都算出一樣的結果。
## 移動與地面仍照常檢查，所以腳下的地面不見、平台動起來或被推動時會馬上醒來。

const STILL := 0.0005  # 一格裡轉得最多的骨頭不到這麼多弧度，就算沒動
const TICKS := 3  # 連續這麼多格沒動才停

var _still := 0
var _at := Vector2.INF


## 每個物理步在移動之後呼叫；回傳 true 時這一格不用算姿勢。
func resting(body: CharacterBody2D) -> bool:
	if not body.is_on_floor() or body.global_position != _at:
		_still = 0
		_at = body.global_position
	return _still >= TICKS


## 算完姿勢之後呼叫。
func watch(rig: CharacterRig) -> void:
	_still = _still + 1 if rig.pose_change() < STILL else 0
