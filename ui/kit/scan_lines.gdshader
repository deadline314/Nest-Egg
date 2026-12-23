shader_type canvas_item;
#include "res://ui/kit/ui_glow.gdshaderinc"
// 舊螢幕的掃描線與「一格一格刷出來」（NE-592）。只算自己畫的像素，不讀畫面。
// 線距以實際畫面像素計（1080p 一條 4 像素），720p 到 4K 看起來一樣粗。

/** 暗的那一半壓多深。 */
uniform float dark : hint_range(0.0, 1.0) = 0.16;
/** 蓋在選單整面上的版本：只畫線，不畫自己的底。 */
uniform bool overlay = false;
/** 刷出來的進度（1 = 全部）。extent 是這一塊的大小，cell 是一格的邊長（設計像素）。 */
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform vec2 extent = vec2(1.0);
uniform float cell = 6.0;

/** 1 = 字的顏色改成流動的漸層（標題）。 */
uniform float gradient : hint_range(0.0, 1.0) = 0.0;

varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	if (gradient > 0.0) {
		COLOR.rgb = mix(COLOR.rgb, title_glow(SCREEN_UV, TIME), gradient);
	}
	float period = max(2.0, floor(1.0 / SCREEN_PIXEL_SIZE.y / 270.0));
	float line = step(period * 0.5, mod(FRAGCOORD.y, period));
	if (overlay) {
		COLOR = vec4(0.0, 0.0, 0.0, COLOR.a * dark * line);
	} else {
		COLOR.rgb *= 1.0 - dark * line;
	}
	if (reveal < 1.0) {
		vec2 grid = max(vec2(1.0), ceil(extent / cell));
		vec2 at = floor(clamp(local, vec2(0.0), extent) / cell);
		COLOR.a *= step(at.y * grid.x + at.x, reveal * grid.x * grid.y);
	}
}
