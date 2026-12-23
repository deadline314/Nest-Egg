shader_type canvas_item;
// 不會動的擺設：只有融入場景的共用處理（BG-124）。會搖、會轉、會呼吸的各有自己的著色器，引用同一段。
#include "res://game/level/environment/prop_blend.gdshaderinc"

varying vec3 sprite_tint;
varying float across; // 世界像素的水平位置，髒污的邊緣才不會每件一樣

void vertex() {
	sprite_tint = COLOR.rgb;
	across = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x;
}

void fragment() {
	PROP_BLEND(UV, sprite_tint, across)
}
