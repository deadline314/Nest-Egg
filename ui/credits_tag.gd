class_name CreditsTag
extends Control
## 信用點讀數（NE-511）：外文小標「CREDITS」、金色晶片圖示與等寬數字餘額；增加時數字滾動、閃白，減少時閃危險色。

const SIZE := Vector2(110, 16)
const COUNT_TIME := 0.45
const FLASH_TIME := 0.25
const DEFAULT_HELP := "撿拾或擊敗敵人取得信用點，用來改裝武器。"
const HELP: Dictionary[String, String] = {
	"ja": "拾うか敵を倒してクレジットを獲得し、武器を改造できます。",
	"en": "Collect or earn credits from enemies to upgrade weapons.",
}


var _value := 0
var _shown := 0.0
var _flash := 0.0
var _flash_color := Color.WHITE


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = DEFAULT_HELP
	set_process(false)


func _ready() -> void:
	Settings.display_changed.connect(_sync_display)


func _get_tooltip(_at_position: Vector2) -> String:
	if tooltip_text != DEFAULT_HELP:
		return tooltip_text
	return StoryLocale.optional_text(HELP, Story.language, DEFAULT_HELP)


func value() -> int:
	return _value


## delta 為這次的變化量（0 代表只是設定初值）。
func set_credits(value: int, delta: int) -> void:
	_value = value
	if delta <= 0:
		_shown = float(value)
	if delta != 0:
		_flash = 1.0
		_flash_color = Color.WHITE if delta > 0 else Palette.DANGER
	_sync_display()


func _sync_display() -> void:
	var reduced_motion := Settings.get_reduce_ui_motion()
	if reduced_motion:
		_shown = float(_value)
	if reduced_motion or Settings.get_reduce_flashes():
		_flash = 0.0
	set_process(_flash > 0.0 or _shown < float(_value))
	queue_redraw()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta / FLASH_TIME)
	if _shown < float(_value):
		if roundi(_shown) != roundi(minf(float(_value), _shown + maxf(1.0, float(_value) - _shown) * delta / COUNT_TIME * 2.0)):
			UiCue.fire(&"ui_value_tick", self)
		_shown = minf(float(_value), _shown + maxf(1.0, float(_value) - _shown) * delta / COUNT_TIME * 2.0)
	if _flash <= 0.0 and is_equal_approx(_shown, float(_value)):
		_shown = float(_value)
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var font := UiKit.special_font(&"readout")
	var text := "%d" % roundi(_shown)
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY).x
	var gold := UiStyle.color(&"objective")
	var color := UiStyle.color(&"ink").lerp(_flash_color, _flash)
	draw_string(font, Vector2(SIZE.x - text_width, 12), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FS_BODY, color)
	# 晶片圖示：右下切角的小方塊，中間一個點（金色＝價值）。
	var origin := Vector2(SIZE.x - text_width - 15.0, 2.0)
	var chip := PackedVector2Array([origin, origin + Vector2(10, 0), origin + Vector2(10, 7), origin + Vector2(7, 10), origin + Vector2(0, 10)])
	draw_colored_polygon(chip, Color(gold, 0.22))
	chip.append(origin)
	draw_polyline(chip, gold, 1.0)
	draw_rect(Rect2(origin + Vector2(4, 4), Vector2(2, 2)), gold)
	# 外文小標：儀表的刻字，拿掉也讀得懂。
	var kicker_font := Typography.font(&"label")
	var kicker_size := UiKit.role_size(&"label")
	var kicker_w := kicker_font.get_string_size("CREDITS", HORIZONTAL_ALIGNMENT_LEFT, -1, kicker_size).x
	draw_string(kicker_font, Vector2(origin.x - 5.0 - kicker_w, 11), "CREDITS", HORIZONTAL_ALIGNMENT_LEFT, -1, kicker_size, UiStyle.color(&"muted"))
