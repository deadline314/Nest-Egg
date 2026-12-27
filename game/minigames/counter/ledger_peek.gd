class_name LedgerPeek
extends CounterScreen
## 回到當舖翻帳本（NE-614）：前面幾章的那幾行已經寫好了；fill 時由凜補一行，最後一格「付錢的人」按住才寫。

## 一行佔兩格；超過這麼多行就把書往上推。
const ROW := 31.4
const ROWS_IN_VIEW := 4

var heading := ""
var payer := ""
var lines := PackedStringArray()
var payers := PackedStringArray()
## 從第幾行開始是凜的字。
var hers := 99
## 翻開以後在旁邊說的話，說過的跳過；說完就闔上。
var talks: Array[StringName] = []
var fill := false


func _build_counter() -> void:
	_build_shop()
	_book.heading = heading
	_book.payer = payer
	_book.lines = lines
	_book.payers = payers
	_book.hers = hers
	_book.old = lines.size() - int(fill)
	_book.paid = 0.0 if fill else 1.0
	_book_up = maxf(0.0, lines.size() - ROWS_IN_VIEW) * ROW
	_strip.position.x = VIEW.x


func _run() -> void:
	_hold_player(true)
	_shade.modulate.a = 1.0
	Sfx.play(&"foley_paper", -8.0)
	await _bend(1.0)
	await _raise(_book_up)
	var fresh := talks.filter(func(scene: StringName) -> bool: return not Story.was_seen(scene))
	if not fresh.is_empty():
		await _raise(_book_up + TALK_RAISE * 0.4)
		for scene: StringName in fresh:
			await Story.play_and_wait(scene, false)
		await _raise(_book_up)
	if fill:
		await _write_line()
		await _fill_payer()
		_choice = &"filled"
	if fill or fresh.is_empty():
		await _browse()
	await _bend(0.0)
	_leave()


## 筆停在空著的那一格，按住才往下寫，放開就停。
func _fill_payer() -> void:
	await _set_pen()
	_legend.template = RecorderLoop.text(_spec, "fill")
	var letters := payers[-1].length()
	var from := _book.tip
	while _book.paid < 1.0:
		if _held_down() and not _blocked():
			_book.paid = minf(1.0, _book.paid + get_process_delta_time() / (LETTER_SECONDS * 2.4 * letters))
			_heel = from.x + LETTER_WIDE
			_follow_pen(_book.paid, letters)
		await get_tree().process_frame
	_legend.template = ""
	await _lift_pen()
	while _held_down():   # 寫完的那一下不算闔上
		await get_tree().process_frame
	_clicked = false
