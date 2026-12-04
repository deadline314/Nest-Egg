shader_type canvas_item;
render_mode unshaded, blend_add;
// 加法混合的 part_sway_emissive.gdshader：過場舞台的自發光層疊在圖上用的。
#include "res://game/level/environment/part_sway.gdshaderinc"

// 片段的 COLOR 已經乘過原位置的貼圖：換了取樣位置要用頂點帶過來的顏色，否則貼圖會乘兩次、整件變暗。
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	COLOR = texture(TEXTURE, part_sway_uv(UV, TIME)) * sprite_tint;
	COLOR.rgb *= part_flicker(UV, TIME);
}
