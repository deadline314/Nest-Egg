shader_type canvas_item;
render_mode unshaded;
// 腿後面看得到的那段水面（ST-83）：UV.x＝舞台 x，UV.y＝0 牆腳、1 水線。躺平的反光順著水流漂，越靠近水線越清楚。

uniform float clock = 0.0;
uniform float daylight = 1.0;
uniform vec4 water : source_color = vec4(0.13, 0.2, 0.26, 0.96);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float flow = noise(vec2(UV.x * 0.035 - clock * 0.3, UV.y * 4.0)) * 0.6 + noise(vec2(UV.x * 0.09 - clock * 0.5, UV.y * 7.0 + clock * 0.25)) * 0.4;
	float gleam = smoothstep(0.52, 0.8, flow) * (0.3 + 0.7 * UV.y);
	vec3 color = water.rgb * mix(0.72, 1.05, UV.y) * mix(0.55, 1.0, daylight) + vec3(0.11, 0.16, 0.18) * daylight * gleam;
	COLOR = vec4(color, water.a);
}
