class_name PayerLedger
extends Node
## 帳本從第一章到現在的每一行（NE-614），和第五章凜補上「付錢的人」的那一行。
## 每一行都看玩家真的做過的事，沒做的不會出現；老K說完備份的事以後，當舖櫃台的帳本才能補。文字在 data/owned_things/ch5_payer.json。

const PATH := "res://data/owned_things/ch5_payer.json"
const CHAPTER := &"ch5_paymaster"
const FILLED := &"ch5_payer_filled"
const SINCE := &"ch5_backup_trade_explained"
const WAGES := &"ch5_gray_first_wage_paid"
const TALK := &"ch5_t_ledger_fill"

var _spec: Dictionary
var _level: Level
var _screen: LedgerPeek


static func attach(level: Level) -> void:
	if level.data.chapter != CHAPTER:
		return
	var spec := RecorderLoop.spec_at(PATH)
	if spec.is_empty() or String(level.data.id) != spec["book"]["level"]:
		return
	var ledger := PayerLedger.new()
	ledger.name = "PayerLedger"
	ledger._spec = spec
	ledger._level = level
	level.add_child(ledger)


static func scene_ids() -> PackedStringArray:
	return PackedStringArray([TALK])


static func flags() -> PackedStringArray:
	return PackedStringArray([FILLED])


## 前面四章，一章一行；一件都沒碰過就用第二章早上顧櫃台記的那幾行。
static func older_lines() -> PackedStringArray:
	var kept := {RecorderLoop.PATH: RecorderLoop.ledger_key(), SlipLoop.PATH: SlipLoop.choice(), LunchboxLoop.PATH: LunchboxLoop.ledger_key(), WardListLoop.PATH: WardListLoop.ledger_key()}
	var lines := PackedStringArray()
	for path: String in kept:
		var spec := RecorderLoop.spec_at(path)
		if not spec.is_empty() and spec["ledger"].get(kept[path]) is Dictionary:
			lines.append(RecorderLoop.local(spec["ledger"][kept[path]]).format({"amount": int(spec.get("pawn_credits", spec.get("sell_credits", 0)))}))
	return lines if not lines.is_empty() else SlipCounter.morning_lines(RecorderLoop.spec_at(SlipLoop.PATH))


## 翻開時的樣子：前面四章的行、第五章寫過的行；latest 是這一章的那一行（可空白）。
static func fill_in(peek: LedgerPeek, latest := "") -> void:
	var ledger: Dictionary = RecorderLoop.spec_at(PATH)["ledger"]
	peek.heading = RecorderLoop.local(ledger["today"])
	peek.payer = RecorderLoop.local(ledger["payer"])
	peek.lines = older_lines()
	peek.hers = peek.lines.size()
	peek.payers.resize(peek.lines.size())
	if LanternLoop.ledger_key() != "":
		peek.lines.append(RecorderLoop.local(RecorderLoop.spec_at(LanternLoop.PATH)["ledger"][LanternLoop.ledger_key()]))
		peek.payers.append("")
	for entry: Array in [["back", FILLED], ["wages", WAGES]]:
		if GameState.has_flag(entry[1]) or peek.fill and entry[0] == "back":
			peek.lines.append(RecorderLoop.local(ledger[entry[0]]))
			peek.payers.append(RecorderLoop.local(ledger[entry[0] + "_payer"]))
	if latest != "":
		peek.lines.append(latest)
		peek.payers.append("")


func _ready() -> void:
	var stand: Array = _spec["book"]["stand"]
	var spot := LampSearch.Spot.new()
	spot.is_ready = can_open
	spot.use = open
	spot.text = RecorderLoop.text.bind(_spec, "book")
	spot.position = Vector2((float(stand[0]) + float(stand[1])) * 0.5, _level.player.global_position.y)
	_level.add_child(spot)


func can_open() -> bool:
	var player := _level.player
	var stand: Array = _spec["book"]["stand"]
	return GameState.has_flag(SINCE) and not GameState.has_flag(FILLED) and not is_instance_valid(_screen) \
			and player.state == Player.State.NORMAL and player.is_on_floor() and not player.is_dead() \
			and player.global_position.x >= float(stand[0]) and player.global_position.x <= float(stand[1])


func open() -> LedgerPeek:
	if not is_instance_valid(_screen):
		_screen = LedgerPeek.new()
		_screen.fill = true
		fill_in(_screen)
		_screen.talks = [TALK]
		_screen.configure(_spec, _level.player)
		_screen.decided.connect(_on_written)
		add_child(_screen)
	return _screen


func _on_written(which: StringName) -> void:
	if which == &"filled":
		GameState.set_flag(FILLED, true)
		GameState.request_story_save()
