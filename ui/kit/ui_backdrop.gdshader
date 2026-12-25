shader_type canvas_item;
#include "res://ui/kit/ui_glow.gdshaderinc"
// 有動態的選單底：遊戲畫面模糊壓暗，上面一層很淡的紅紫光，偶爾一條雜訊帶掃過。
// 模糊讀 9 次縮圖；motion 0 時全部靜止。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float blur_lod = 2.0;
uniform float blur_reach = 7.0;
uniform float dim = 0.92;
uniform float line_dark = 0.16;
uniform float haze = 0.0;
uniform float band = 0.0;
uniform float band_every = 9.0;
uniform float motion = 1.0;
void fragment() {
	float time = TIME * motion;
	vec2 reach = SCREEN_PIXEL_SIZE * blur_reach;
	vec3 scene = vec3(0.0);
	for (int i = 0; i < 9; i++) {
		vec2 at = vec2(float(i % 3 - 1), float(i / 3 - 1));
		scene += min(textureLod(screen_tex, SCREEN_UV + at * reach, blur_lod).rgb, vec3(1.2)) * (1.0 - 0.3 * dot(at, at) * 0.5);
	}
	scene /= 6.6;
	scene = mix(vec3(dot(scene, vec3(0.299, 0.587, 0.114))), scene, 0.35);
	vec3 color = mix(scene, COLOR.rgb, dim);

	// 兩團很慢的光，一紅一紫，在畫面的對角。
	vec2 uv = SCREEN_UV;
	vec2 aspect = vec2(1.78, 1.0);
	vec2 drift = vec2(sin(time * 0.11), cos(time * 0.13)) * 0.12;
	color += glow_a.rgb * haze * 0.20 * smoothstep(1.1, 0.0, distance(uv * aspect, (vec2(0.02, 0.05) + drift) * aspect));
	color += glow_c.rgb * haze * 0.26 * smoothstep(1.2, 0.0, distance(uv * aspect, (vec2(1.0, 1.0) - drift) * aspect));

	// 雜訊帶：每隔一段時間由上往下掃一次。
	float sweep = fract(time / band_every) * band_every / 1.6;
	float near = smoothstep(0.022, 0.0, abs(uv.y - sweep)) * band * motion;
	float noise = hash21(floor(FRAGCOORD.xy / 3.0) + floor(mod(time, 60.0) * 24.0));
	color += glow_b.rgb * near * noise * noise * 0.12;

	float period = max(2.0, floor(1.0 / SCREEN_PIXEL_SIZE.y / 270.0));
	COLOR.rgb = color * (1.0 - line_dark * step(period * 0.5, mod(FRAGCOORD.y, period)));
}
