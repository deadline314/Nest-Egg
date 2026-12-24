shader_type canvas_item;
render_mode unshaded;
// 整組人的倒影（CanvasGroup 用）：左右晃、碎成橫條、離水線越遠越淡。

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float line = 0.5;      // 水線在畫面的哪裡（0～1）
uniform float depth = 0.12;    // 倒影多長（0～1）
uniform float clock = 0.0;
uniform vec3 tint : source_color = vec3(0.6, 0.7, 0.85);

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float away = (SCREEN_UV.y - line) / depth;
	float wave = noise(vec2(SCREEN_UV.x * 9.0 + clock * 0.5, SCREEN_UV.y * 130.0 - clock * 1.4)) - 0.5;
	vec4 c = textureLod(screen_texture, SCREEN_UV + vec2(wave * (0.002 + 0.012 * max(away, 0.0)), 0.0), 0.0);
	c.rgb = c.a > 0.0001 ? c.rgb / c.a : vec3(0.0);
	float cut = noise(vec2(SCREEN_UV.x * 45.0 + clock * 0.4, SCREEN_UV.y * 170.0 + clock * 1.6));
	c.a *= smoothstep(0.25, 0.6, cut + 0.35 * (1.0 - away)) * clamp(1.0 - away, 0.0, 1.0) * step(0.0, away) * 0.75;
	COLOR = vec4(c.rgb * tint, c.a) * COLOR;
}
