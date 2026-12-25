class_name LightQuality
extends RefCounted
## 光影品質三檔（高／中／低）：光源預算、陰影、後製顆粒、體積光、法線貼圖。
## 玩家在設定選單選擇，存在設定檔；各系統用這裡的查詢函式，不直接判斷檔位。

enum Tier { LOW, MEDIUM, HIGH }

const DEFAULT_TIER := Tier.HIGH
const NAMES: Dictionary[int, String] = {Tier.LOW: "低", Tier.MEDIUM: "中", Tier.HIGH: "高"}
## 設定選單與 tooltip 用的一句說明。
const DESCRIPTIONS: Dictionary[int, String] = {
	Tier.LOW: "降低場景解析度，只保留基本光源和腳下的影子。最順暢。",
	Tier.MEDIUM: "場景解析度略低，光源和影子減半。",
	Tier.HIGH: "使用全部光影效果。",
}
const SETTINGS: Dictionary[int, Dictionary] = {
	Tier.LOW: {"render_lines": 540, "max_lights": 8, "shadow_lights": 1, "shadow_filter": Light2D.SHADOW_FILTER_NONE, "post_effects": 0.0, "smooth_glow": false, "volumetrics": false, "shaft_detail": 0.0, "normal_maps": false, "wall_shadow_lights": 0, "film_grade": false},
	Tier.MEDIUM: {"render_lines": 810, "max_lights": 14, "shadow_lights": 2, "shadow_filter": Light2D.SHADOW_FILTER_PCF5, "post_effects": 0.0, "smooth_glow": true, "volumetrics": true, "shaft_detail": 0.5, "normal_maps": true, "wall_shadow_lights": 2, "film_grade": true},
	Tier.HIGH: {"render_lines": 0, "max_lights": 24, "shadow_lights": 4, "shadow_filter": Light2D.SHADOW_FILTER_PCF5, "post_effects": 1.0, "smooth_glow": true, "volumetrics": true, "shaft_detail": 1.0, "normal_maps": true, "wall_shadow_lights": 4, "film_grade": true},
}


static func tier() -> int:
	return Settings.get_light_quality()


## 關卡畫面最多畫幾條線（0＝和視窗一樣）；固定線數，視窗再大成本也一樣。介面與說明文字永遠是原解析度（RenderScale）。
static func render_lines() -> int:
	return SETTINGS[tier()]["render_lines"]


static func max_lights() -> int:
	return SETTINGS[tier()]["max_lights"]


static func shadow_lights() -> int:
	return SETTINGS[tier()]["shadow_lights"]


static func shadow_filter() -> Light2D.ShadowFilter:
	return SETTINGS[tier()]["shadow_filter"]


## 後製顆粒的倍率（0 = 關閉）。
static func post_effects() -> float:
	return SETTINGS[tier()]["post_effects"]


## 泛光放大時多取樣幾次讓光暈更圓滑；低檔的畫面本來就要再放大一次，看不出差別（NE-581 逐點比對），省約 4%。
static func smooth_glow() -> bool:
	return SETTINGS[tier()]["smooth_glow"]


static func volumetrics() -> bool:
	return SETTINGS[tier()]["volumetrics"]


## 光錐（LightShaft）的細緻度：1 = 有變化的那一格就重畫，0.5 = 每秒最多重畫 30 次，0 = 不畫。
## 光錐是體積光裡最貴的一項（BG-16 實測：關掉省約 20% 每影格時間）。
static func shaft_detail() -> float:
	return SETTINGS[tier()]["shaft_detail"]


## 最多幾盞燈讓角色在背牆上投影（WallShadows）；0＝關閉，只留腳下的接觸陰影。
static func wall_shadow_lights() -> int:
	return SETTINGS[tier()]["wall_shadow_lights"]


static func normal_maps() -> bool:
	return SETTINGS[tier()]["normal_maps"]


## 動畫（Film）要不要完整的調色、顆粒和模糊；低檔只壓暗四角，模糊改取一兩點。
static func film_grade() -> bool:
	return SETTINGS[tier()]["film_grade"]
