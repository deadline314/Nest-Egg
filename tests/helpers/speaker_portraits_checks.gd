extends RefCounted
## 對話的頭像（ST-95）：凜在左、別人在右而且翻過來；講話的人亮；右邊最多兩個人；同一個人換臉不移動；文字不壓到臉。

## 戴面罩、不是人的：看不到嘴。
const NO_MOUTH: PackedStringArray = ["reclaimer", "warden", "system"]


static func run(suite: TestSuite) -> void:
	var motion := Settings.get_reduce_ui_motion()
	Settings.set_reduce_ui_motion(true)
	var faces := SpeakerPortraits.new()
	suite.runner.add_child(faces)
	faces.set_box(Rect2(0, 0, 560, 52), 52.0)
	var art := {}
	for id: String in ["rin", "old_k", "ali", "egret"]:
		art[id] = RigLibrary.optional_texture(str(Story.speaker(id).get("portrait", "")))
	faces.set_cast(["old_k", "rin"] as Array[String])
	faces.show_speaker("old_k", art["old_k"])
	suite.check(faces.is_right("old_k") and faces.insets().x > 52.0 and faces.insets().y > 52.0, "he speaks first and still sits on the right, and her place is kept free so the words do not jump when she answers")
	faces.show_speaker("rin", art["rin"])
	suite.check(faces.face("rin").position.x == 0.0 and not faces.face("rin").flip_h and faces.face("old_k").flip_h and faces.face("old_k").get_rect().end.x == 560.0,
			"Rin is on the left facing right, he is on the right facing her")
	suite.check(faces.face("rin").modulate == Color.WHITE and faces.face("old_k").modulate == SpeakerPortraits.QUIET, "the one who speaks is lit, the other is dimmed")

	Settings.set_reduce_ui_motion(false)
	var at := faces.face("old_k").position
	faces.show_speaker("old_k", art["ali"])
	suite.check(faces.face("old_k").position == at and faces.face("old_k").texture == art["ali"] and faces.face("old_k").get_child_count() == 1, "a new face fades in where the old one was")
	await suite.motion(SpeakerPortraits.FADE + 0.15)
	suite.check(faces.face("old_k").get_child_count() == 0 and faces.face("old_k").modulate.is_equal_approx(Color.WHITE), "the old face is gone after the fade")
	Settings.set_reduce_ui_motion(true)

	faces.show_speaker("ali", art["ali"])
	faces.show_speaker("egret", art["egret"])
	suite.check(faces.face("old_k") == null and faces.is_right("ali") and faces.is_right("egret") and faces.face("rin") != null, "the third one on the right takes the place of whoever was silent longest")
	faces.show_speaker("note", null)
	suite.check(faces.face("note") == null and faces.face("egret").modulate == SpeakerPortraits.QUIET, "a voice without a face leaves everybody dimmed")
	faces.set_cast(["old_k", "ali"] as Array[String])
	faces.show_speaker("ali", art["ali"])
	faces.show_speaker("old_k", art["old_k"])
	suite.check(not faces.is_right("old_k") and faces.is_right("ali"), "without Rin the first to speak sits on the left")
	suite.check(SpeakerPortraits.cast_of([{"speaker": "rin"}, {"options": [{"steps": [{"speaker": "ali"}]}]}, {"speaker": "rin"}]) == (["rin", "ali"] as Array[String]), "people who only speak after a choice count too")
	faces.queue_free()

	var box := CutsceneDialogue.new()
	suite.runner.add_child(box)
	box.layout_safe_rect(Rect2(0, 0, 640, 360))
	box.set_cast(["rin", "old_k"] as Array[String])
	for id: String in ["rin", "old_k"]:
		box.show_line(Story.speaker(id), "The speaker reads the route and the next line checks the relay on the far side of the harbour.", "normal", {"speaker": id})
	await suite.frames(3)
	var left := box._portraits.face("rin").get_global_rect()
	var right := box._portraits.face("old_k").get_global_rect()
	suite.check(box._text.get_global_rect().position.x >= left.end.x and box._text.get_global_rect().end.x <= right.position.x and box._name.get_global_rect().end.x <= right.position.x
			and box._name.get_global_rect().get_center().x > box._text.get_global_rect().get_center().x and not box._continue.get_global_rect().intersects(right),
			"words, name and the continue mark stay between the two faces, and the name is next to the speaker")
	await _check_mouths(suite, box)
	box.queue_free()
	await suite.frames(1)
	Settings.set_reduce_ui_motion(motion)


## 說話時只有開口的人下巴會動，說完就閉上；減少動態時不動（NE-696）。
static func _check_mouths(suite: TestSuite, box: CutsceneDialogue) -> void:
	for file in DirAccess.get_files_at("res://art/portraits"):
		if file.ends_with(".png") and not NO_MOUTH.has(file.get_basename()):
			suite.check(SpeakerPortraits.mouths().has(file.get_basename()), "%s moves its mouth (add it to %s)" % [file, SpeakerPortraits.MOUTHS_PATH])
	for id: String in SpeakerPortraits.mouths():
		suite.check(id == "_" or RigLibrary.optional_texture("res://art/portraits/%s.png" % id) != null, "the mouth data belongs to a portrait (%s)" % id)
	var heads := RigLibrary.load_json(CharacterRig.HEAD_MOUTHS)
	for skin: String in heads.keys() + ["old_k_robe", "old_k/wet", "egret/transport"]:
		if skin == "_":
			continue
		var rig := CharacterRig.new()
		suite.runner.add_child(rig)
		rig.setup(skin)
		rig.open_mouth(1.0)
		var shape: Variant = rig._jaw_part.get_instance_shader_parameter(&"jaw_shape") if rig._jaw_part != null else null
		suite.check(shape is Vector4 and (shape as Vector4).z > 1.0, "%s can open the mouth on the stage" % skin)
		rig.queue_free()
	for moving: bool in [true, false]:
		Settings.set_reduce_ui_motion(not moving)
		box.show_line(Story.speaker("rin"), "剛剛在屋頂上跳到一半就沒電了，我差點掉下去。", "normal", {"speaker": "rin"})
		var widest := 0.0
		var other := 0.0
		for i in 900:
			await suite.frames(1)
			widest = maxf(widest, _open_of(box, "rin"))
			other = maxf(other, _open_of(box, "old_k"))
			if box.is_complete():
				break
		await suite.motion(0.3)
		suite.check((widest > 0.005) == moving and other == 0.0 and _open_of(box, "rin") == 0.0,
				"her jaw moves while she talks and shuts after, his stays still (moving %s, widest %.4f, other %.4f, after %.4f)" % [moving, widest, other, _open_of(box, "rin")])
	Settings.set_reduce_ui_motion(false)
	box.show_line(Story.speaker("rin"), "剛剛在屋頂上跳到一半就沒電了，我差點掉下去。", "normal", {"speaker": "rin"})
	await suite.motion(0.3)
	box.complete()
	await suite.motion(0.3)
	suite.check(_open_of(box, "rin") == 0.0, "hurrying the line shuts her mouth")


static func _open_of(box: CutsceneDialogue, who: String) -> float:
	var open: Variant = (box._portraits.face(who).material as ShaderMaterial).get_shader_parameter(&"open")
	return float(open) if open != null else 0.0
