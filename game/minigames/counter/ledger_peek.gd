class_name LedgerPeek
extends CounterScreen
## 回到當舖翻帳本（NE-614）：這一章的那一行老K已經寫好了，只看不寫。

var heading := ""
var payer := ""
var lines := PackedStringArray()


func _build_counter() -> void:
	_build_shop()
	_book.heading = heading
	_book.payer = payer
	_book.lines = lines
	_book.old = lines.size()
	_strip.position.x = VIEW.x


func _run() -> void:
	_hold_player(true)
	_shade.modulate.a = 1.0
	Sfx.play(&"foley_paper", -8.0)
	await _bend(1.0)
	await _browse()
	await _bend(0.0)
	_leave()
