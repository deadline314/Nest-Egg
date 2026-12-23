shader_type canvas_item;
#include "res://ui/kit/ui_glow.gdshaderinc"
// 有動態的選單底：遊戲畫面模糊壓暗，上面一層很淡的紅紫光，電路走線上有光點慢慢走，偶爾一條雜訊帶掃過。
// 模糊讀 9 次縮圖、走線讀 1 次貼圖，沒有迴圈以外的運算；motion 0 時全部靜止。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
/** UiFx.circuit() 畫的走線：r 有沒有線，g 走到這條線的哪裡，b 這條線的相位。 */
uniform sampler2D circuit : filter_nearest, repeat_disable;
uniform vec4 trace_color : source_color = vec4(1.0);
uniform float blur_lod = 2.0;
uniform float blur_reach = 7.0;
uniform float dim = 0.92;
uniform float line_dark = 0.16;
uniform float haze = 0.0;
uniform float trace = 0.0;
uniform float band = 0.0;
uniform float band_every = 9.0;
uniform float motion = 1.0;
/** 確認時從這裡（畫面 0～1）沿走線送出去的一圈脈衝；age 0～1，1 表示沒有。 */
uniform vec2 pulse_at = vec2(0.5);
uniform float pulse_age = 1.0;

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
	uv.x += near * (noise - 0.5) * 0.02;

	// 走線與光點。
	vec4 wire = texture(circuit, uv);
	float head = time * 0.16 + wire.b * 7.0;
	float turn = floor(head - wire.g);
	float lit = step(0.45, hash21(vec2(turn, floor(wire.b * 255.0))));
	float comet = exp(-fract(head - wire.g) * 11.0) * lit * motion;
	float ring = abs(distance(uv * aspect, pulse_at * aspect) - pulse_age * 1.7);
	float pulse = smoothstep(0.16, 0.0, ring) * (1.0 - pulse_age);
	color += wire.r * trace * (trace_color.rgb * (0.05 + 0.55 * comet) + spark.rgb * (0.35 * comet * comet + 0.9 * pulse));
	color += mix(glow_b.rgb, trace_color.rgb, 0.35) * near * noise * noise * 0.12;

	float period = max(2.0, floor(1.0 / SCREEN_PIXEL_SIZE.y / 270.0));
	COLOR.rgb = color * (1.0 - line_dark * step(period * 0.5, mod(FRAGCOORD.y, period)));
}
