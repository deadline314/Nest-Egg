shader_type canvas_item;
// 有螢幕的擺設本體：打壞的那一台，圖上畫著的亮畫面也要暗下來。其他和 prop_blend.gdshader 一樣。
#include "res://game/level/environment/screen_fx.gdshaderinc"
#define SCREENS_ARE_GLASS
#include "res://game/level/environment/prop_blend.gdshaderinc"

varying vec3 sprite_tint;
varying float across; // 世界像素的水平位置（prop_blend）

void vertex() {
	sprite_tint = COLOR.rgb;
	across = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x;
}

void fragment() {
	int screen = screen_at(UV);
	if (screen >= 0) {
		// 畫面自己的亮度由發光層給；本體這層壓低，槍燈照過來才不會一片全白。
		COLOR.rgb *= 0.45 / max(0.45, max(max(COLOR.r, COLOR.g), COLOR.b));
	}
	COLOR.rgb *= mix(0.16, 1.0, screen_level(UV, screen, TIME));
	PROP_BLEND(UV, sprite_tint, across) // 裂紋最後才畫，熄掉的螢幕上也看得到
}
