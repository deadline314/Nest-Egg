shader_type canvas_item;
// 過場裡往裡推開的門板：門軸在左邊不動，自由邊變窄、變短、變暗。數字和 Portal.swing_quad 一樣。

uniform float open = 0.0;
uniform float narrow = 0.22;
uniform float dark = 0.62;

void vertex() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	VERTEX.x *= mix(1.0, narrow, open);
	VERTEX.y += (UV.y < 0.5 ? 0.09 : -0.045) * size.y * open * UV.x;
	COLOR.rgb *= mix(1.0, dark, open);
}
