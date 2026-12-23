class_name RestorationRecord
extends HBoxContainer
## 死亡畫面的復原紀錄（ST-77）：累計次數，和一格寫著是誰付的紙條。
## 第四章翻過原帳以後紙條是塗黑的（和原帳那一列一樣）；第五章看過椅子以後寫著老K的名字。畫面不解釋。

const MASKED := "masked"
const NAMED := "named"
const KINDS: Array[String] = [MASKED, NAMED]
## 登記錨人的講者 id：名字與譯名沿用角色資料。
const ANCHOR_SPEAKER := "old_k"
const COUNT_DELAY := 0.35
const COPY := {
	"total": ["累計", "累計", "Total"],
	"times": ["%d 次", "%d 回", "%d"],
	"anchor": ["錨人", "錨人", "Anchor"],
}

var _count: Label


func _init(kind: String, total: int) -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override(&"separation", 8)
	add_child(UiKit.label(_text("total"), UiKit.FS_BODY, UiStyle.color(&"muted")))
	_count = UiKit.heavy(UiKit.label(_text("times") % total, UiKit.FS_TITLE, UiStyle.color(&"ink"))) as Label
	add_child(_count)
	var gap := Control.new()
	gap.custom_minimum_size.x = 12.0
	add_child(gap)
	add_child(UiKit.label(_text("anchor"), UiKit.FS_BODY, UiStyle.color(&"muted")))
	add_child(Slip.new(kind == NAMED))
	for child: Control in get_children():
		child.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if total > 1:
		ready.connect(_count_up.bind(total))


static func _text(key: String) -> String:
	return COPY[key][maxi(0, StoryLocale.LANGUAGES.find(Story.language))]


## 次數停在上一次，過一下才加一。
func _count_up(total: int) -> void:
	if Settings.get_reduce_ui_motion():
		return
	_count.text = _text("times") % (total - 1)
	var tween := create_tween()
	tween.tween_interval(COUNT_DELAY)
	tween.tween_callback(func() -> void: _count.text = _text("times") % total)


## 從帳頁撕下來的一小條紙：名字寫在上面，或整個被麥克筆塗掉。
class Slip extends MarginContainer:
	const PAPER := Color("c9bda2")
	const WRITING := Color("2a2622")
	const MARKER := Color("0b0a0c")

	var _named := false

	func _init(named: bool) -> void:
		_named = named
		add_theme_constant_override(&"margin_left", 10)
		add_theme_constant_override(&"margin_right", 10)
		add_theme_constant_override(&"margin_top", 1)
		add_theme_constant_override(&"margin_bottom", 1)
		var name_label := UiKit.label(str(Story.speaker(ANCHOR_SPEAKER).get("name", "")), UiKit.FS_BODY, WRITING)
		# 塗黑時不放名字：放大、朗讀或拆檔都不該先看到是誰；只留寬度。
		if not named:
			name_label.text = ""
			custom_minimum_size.x = UiKit.scaled_size(UiKit.FS_BODY) * 4.5
		add_child(name_label)
		resized.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_colored_polygon(PackedVector2Array([Vector2(1, 0.5), Vector2(w * 0.4, 0), Vector2(w - 0.5, 1), Vector2(w - 1.5, h * 0.4),
				Vector2(w, h - 0.5), Vector2(w * 0.6, h), Vector2(0, h - 1), Vector2(1, h * 0.6)]), PAPER)
		if _named:
			return
		# 兩筆重疊、左右不齊，邊上露出一點紙。
		draw_colored_polygon(PackedVector2Array([Vector2(4, h * 0.17), Vector2(w - 5, h * 0.12), Vector2(w - 4, h * 0.56),
				Vector2(5, h * 0.62)]), MARKER)
		draw_colored_polygon(PackedVector2Array([Vector2(3, h * 0.46), Vector2(w - 7, h * 0.4), Vector2(w - 6, h * 0.86),
				Vector2(4, h * 0.9)]), MARKER)
