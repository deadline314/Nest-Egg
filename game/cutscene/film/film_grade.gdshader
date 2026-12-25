shader_type canvas_item;
render_mode unshaded;
// 整支開場動畫最後蓋上去的一層（ST-89）：暗部偏冷、亮部偏暖，亮的地方往外暈一點，四角壓暗，加底片顆粒。

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float clock = 0.0;
uniform float halation = 0.16;
uniform float grain = 0.035;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }

void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec3 wide = textureLod(screen, SCREEN_UV, 3.0).rgb * 0.6 + textureLod(screen, SCREEN_UV, 5.0).rgb * 0.4;
	float bright = smoothstep(0.10, 0.65, dot(wide, vec3(0.3, 0.6, 0.1)));
	c += wide * vec3(1.0, 0.72, 0.52) * bright * halation;
	float light = dot(c, vec3(0.3, 0.6, 0.1));
	c = mix(c * vec3(0.93, 1.0, 1.07), c * vec3(1.05, 1.0, 0.94), smoothstep(0.02, 0.45, light));
	vec2 off = UV - vec2(0.5);
	c *= 1.0 - 0.42 * smoothstep(0.30, 0.80, length(off * vec2(1.0, 0.82)));
	vec2 speck = floor(UV * vec2(960.0, 540.0));
	float dust = hash(speck + floor(clock * 24.0) * vec2(17.0, 31.0)) - 0.5;
	c += c * dust * grain * 6.0 + dust * grain * 0.12;
	COLOR = vec4(max(c, vec3(0.0)), 1.0);
}
