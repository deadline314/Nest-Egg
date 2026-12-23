class_name StepsWatch
extends Node
## 看著場上每一個 NPC：身體往前移超過一步，兩隻腳卻沒有換過前後，就是在地上滑（NE-587）。
## 用法：放進樹裡跑完要看的那一段，再讀 slides（每個滑過的人一行）與 walked（各走了多遠）。

const FEET := [&"foot_front", &"foot_back"]
const THIGH := &"leg_front_upper"
const TELEPORT := 12.0  ## 一格移這麼多是被放到別處，不是走過去
const ONE_STEP := 1.35  ## 腿長的倍數；最大的一步大約是腿長，多的是起步那一腳

var slides := PackedStringArray()
var walked := {}
var _seen := {}


func _process(_delta: float) -> void:
	for node in get_tree().get_nodes_in_group(NpcActor.GROUP):
		var npc := node as NpcActor
		if npc == null or npc._actor == null or npc._actor.rig == null or not npc._actor.rig.has_bone(FEET[0]) or not npc._actor.rig.has_bone(THIGH):
			continue
		var rig := npc._actor.rig
		var id := npc.get_instance_id()
		var at := npc._actor.global_position.x
		var ahead := signf(rig.bone(FEET[0]).global_position.x - rig.bone(FEET[1]).global_position.x)
		var was: Dictionary = _seen.get(id, {"at": at, "ahead": ahead, "far": 0.0})
		var moved := absf(at - float(was["at"]))
		var far := float(was["far"]) + moved
		if moved > TELEPORT or ahead != float(was["ahead"]) or not npc.is_visible_in_tree():
			far = 0.0
		if moved <= TELEPORT:
			walked[npc.data.id] = float(walked.get(npc.data.id, 0.0)) + moved
		var step := absf(rig.bone(THIGH).global_position.y - rig.bone(FEET[0]).global_position.y) * ONE_STEP
		if far > maxf(step, 12.0):
			slides.append("%s 在 x=%.0f 滑了 %.0f px 沒有換腳（姿勢 %s）" % [npc.data.id, at, far, npc._actor.pose])
			far = 0.0
		_seen[id] = {"at": at, "ahead": ahead, "far": far}
