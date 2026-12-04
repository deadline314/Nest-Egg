shader_type canvas_item;
render_mode unshaded;
// 自發光版本（不受光照）的 part_sway.gdshader，給擺設的自發光層用（燈泡的光跟著燈泡一起擺）。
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
