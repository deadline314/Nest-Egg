shader_type canvas_item;
// 像素打散再重組（UiFx.scramble）：蓋在剛換好的大字上，把畫面切成一格一格從旁邊抓，越來越準，最後就是原本的字。

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
/** 0 = 完全打散，1 = 到位。 */
uniform float settle : hint_range(0.0, 1.0) = 0.0;
/** 一格的邊長與最遠飛多遠（實際像素）。 */
uniform float cell = 6.0;
uniform float reach = 90.0;
uniform float chroma = 0.0;

float hash(vec2 p) {
	p = fract(p * vec2(233.34, 851.73));
	p += dot(p, p + 23.45);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 at = floor(FRAGCOORD.xy / cell);
	float start = hash(at) * 0.55;
	float left = 1.0 - clamp((settle - start) / 0.45, 0.0, 1.0);
	vec2 away = vec2(hash(at + 3.1) - 0.5, (hash(at + 7.7) - 0.5) * 0.5) * 2.0;
	vec2 offset = floor(away * reach * left * left / cell) * cell;
	vec2 split = vec2(chroma * (1.0 - settle), 0.0);
	vec2 uv = SCREEN_UV + offset * SCREEN_PIXEL_SIZE;
	COLOR.r = textureLod(screen_tex, uv + split * SCREEN_PIXEL_SIZE, 0.0).r;
	COLOR.g = textureLod(screen_tex, uv, 0.0).g;
	COLOR.b = textureLod(screen_tex, uv - split * SCREEN_PIXEL_SIZE, 0.0).b;
	COLOR.a = 1.0;
}
