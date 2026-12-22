extends "res://tools/cinematic_safe_area_capture.gd"
## ST-21 辦公接待廊的正式過場截圖：全景交代、隔著玻璃的室內鏡頭、凜的反應鏡頭與中段的選擇，各截一張。
## 每段單獨播（先設好該段成立的進度），到指定台詞時截圖。用法：
## godot --path . res://tools/ch3_office_capture.tscn -- --out=<絕對路徑資料夾>

## 場景 → 播之前要成立的旗標。
const PROGRESS := {
	&"ch3_t_c18_box": [],
	&"ch3_t_c19_watch": [&"ch3_petition_receipt_taken"],
	&"ch3_t_c20_trade": [&"ch3_petition_receipt_taken", &"ye_handwriting_seen"],
	&"ch3_t_c20_middle": [&"ch3_petition_receipt_taken", &"ye_handwriting_seen", &"ch3_trade_half_heard"],
	&"ch3_t_c20_rest": [&"ch3_petition_receipt_taken", &"ye_handwriting_seen", &"ch3_trade_half_heard", &"sq7_ye_name_seen"],
}


func _init() -> void:
	level_path = "res://data/levels/ch3_office_hall.tres"
	story_file = "res://data/story/ch3_clearwater.json"
	shot_prefix = "ST-21"
	id_prefix = "ch3_t_"
	shots = {
		&"ch3_t_c18_box": ["取件格裡的回執寫著：月報17的異議，風控接待已收件。", "……老K？"],
		&"ch3_t_c19_watch": ["葉把透明傘掛在桌邊，看了一下自己的手背，補上一行字，才翻開檔案。"],
		&"ch3_t_c20_trade": ["資料由天穹保管，交付人是你。這一點沒有改。", "她不知道是我給的。妳不要跟她講。"],
		&"ch3_t_c20_middle": ["……是他給的。"],
		&"ch3_t_c20_rest": ["她手上寫著要記得誰，講到我就只說是樣本。", "下午送來的。也許還在樓上看房子。"],
	}


func _prepare(id: StringName) -> void:
	for flag: StringName in [&"ch3_petition_receipt_taken", &"ye_handwriting_seen", &"ch3_trade_half_heard", &"sq7_ye_name_seen"]:
		GameState.set_flag(flag, PROGRESS.get(id, []).has(flag))
