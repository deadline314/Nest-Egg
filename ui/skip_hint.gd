class_name SkipHint
extends Node
## 右上角的「跳過」：出現一下就淡掉，按任何鍵才再出現；藏著的時候直接按跳過鍵一樣有效。頭目登場、換階段與進場短片共用。

const SHOWN := 2.0
const FADE := 0.35

var _left := SHOWN + FADE


static func make() -> Label:
	var label := UiKit.label(UiKit.cinematic_skip_hint(Story.language), UiKit.FS_BODY, UiStyle.color(&"muted"), HORIZONTAL_ALIGNMENT_RIGHT)
	KeyLegend.attach_key(label, &"ui_cancel", true)
	label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	label.offset_left = -110
	label.offset_right = -10
	label.offset_top = 6
	label.add_child(SkipHint.new())
	return label


func _input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		_left = SHOWN + FADE


func _process(delta: float) -> void:
	_left = maxf(0.0, _left - delta)
	(get_parent() as Label).modulate.a = clampf(_left / FADE, 0.0, 1.0)
