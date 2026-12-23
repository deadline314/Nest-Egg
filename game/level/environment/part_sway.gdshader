shader_type canvas_item;
#include "res://game/level/environment/prop_blend.gdshaderinc"
// 擺設身上一小塊會動的地方（BG-113）：攤車上掛的布、燈泡、雨棚的垂邊。整張圖不動，只有資料框出來的範圍
// 上緣固定、越往下擺越多；範圍的左右與下緣柔和過渡，後面就算是不透明的圖也不會破洞。
// 被角色或爆炸帶動時多擺出去的位移走每實體參數 kick（SwayKick），同一種擺設共用同一份材質。
// part_sway_emissive.gdshader 是不受光照的版本，給自發光層用，兩份的位移必須一致。
#include "res://game/level/environment/part_sway.gdshaderinc"

// 片段的 COLOR 已經乘過原位置的貼圖：換了取樣位置要用頂點帶過來的顏色，否則貼圖會乘兩次、整件變暗。
varying vec4 sprite_tint;
varying float across; // 世界像素的水平位置（prop_blend）

void vertex() {
	sprite_tint = COLOR;
	across = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x;
}

void fragment() {
	vec2 uv = part_sway_uv(UV, TIME);
	COLOR = texture(TEXTURE, uv) * sprite_tint;
	PROP_BLEND(uv, sprite_tint.rgb, across)
	COLOR.rgb *= part_flicker(UV, TIME);
}
