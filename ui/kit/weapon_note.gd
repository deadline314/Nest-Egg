class_name WeaponNote
extends VBoxContainer
## 武器的說明（NE-694）：上面一行是特點；下面一行是特殊攻擊，前面畫攻擊鍵，字小一號、暗一階。沒有特殊攻擊就只有上面那一行。
## 鍵跟著鍵盤、手把和改鍵換。世界裡撿到的武器用 WorldPrompt.detail 畫，同一種樣子。

const ACTION := &"shoot"
## WorldPrompt 的寫法：這個佔位符會畫成按鍵。
const KEY := "{shoot} "
const GAP := 5

var _trait := UiKit.label("")
var _row := HBoxContainer.new()
var _special := UiKit.caption("")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 2)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override(&"separation", GAP)
	for text: Label in [_trait, _special]:
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_special.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_special.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_row.add_child(_special)
	add_child(_trait)
	add_child(_row)
	show_text("", "")


func _ready() -> void:
	InputBindings.bindings_changed.connect(_renew_key)
	_renew_key()


func show_weapon(weapon: WeaponData) -> void:
	show_text(weapon.description_for(Story.language), weapon.special_for(Story.language))


func show_text(text: String, special: String) -> void:
	_trait.text = text
	_special.text = special
	_trait.visible = not text.is_empty()
	_row.visible = not special.is_empty()
	visible = _trait.visible or _row.visible


## 兩行各寫什麼（測試與朗讀用）：沒有的那一行是空的。
func lines() -> PackedStringArray:
	return PackedStringArray([_trait.text, "" if _special.text.is_empty() else "%s %s" % [Keycap.text_of(_row.get_child(0)), _special.text]])


## 只能寫純文字的地方（滑鼠停在武器欄）用的特殊攻擊那一行。
static func keyed(weapon: WeaponData) -> String:
	var special := weapon.special_for(Story.language)
	return "" if special.is_empty() else InputBindings.format(KEY) + special


func _renew_key() -> void:
	if _row.get_child_count() > 1:
		var old := _row.get_child(0)
		_row.remove_child(old)
		old.queue_free()
	var cap := Keycap.node(InputBindings.primary_label(ACTION))
	_row.add_child(cap)
	_row.move_child(cap, 0)
