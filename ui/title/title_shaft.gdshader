shader_type canvas_item;
render_mode blend_add;
// 裂縫照下來的光柱（NE-674）：只有一點亮，裡面飄著很細的雨和灰塵。UV 是光柱自己的框。
uniform float day = 1.0;
uniform float clock = 0.0;
uniform vec3 tint : source_color = vec3(0.72, 0.86, 0.78);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// 上窄下寬，跟著裂縫往右斜一點
	float middle = mix(0.43, 0.5, UV.y);
	float across = (UV.x - middle) / mix(0.13, 0.42, UV.y);
	float body = exp(-across * across * 2.2) * smoothstep(0.0, 0.1, UV.y) * smoothstep(1.0, 0.82, UV.y);
	float streak = 0.75 + 0.25 * sin(across * 9.0 + sin(clock * 0.21) * 1.5) * sin(across * 4.3 - clock * 0.13);
	float glow = body * streak * 0.035;
	// 灰塵：慢慢飄，走到光的中間才看得到
	float dust = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float size = layer == 0 ? 26.0 : 40.0;
		vec2 p = UV * vec2(size * 0.62, size) + vec2(sin(clock * 0.17 + float(layer)) * 0.8, clock * (0.16 + 0.1 * float(layer)));
		vec2 cell = floor(p);
		float seed = hash(cell + float(layer) * 17.0);
		vec2 off = fract(p) - 0.5 - (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.7;
		float twinkle = 0.5 + 0.5 * sin(clock * (0.6 + seed) + seed * 40.0);
		dust += step(0.86, seed) * smoothstep(0.055, 0.0, length(off)) * twinkle;
	}
	// 雨：細、短、快
	vec2 r = vec2(UV.x * 62.0 + UV.y * 3.0, UV.y * 5.0);
	float column = floor(r.x);
	float speed = 2.6 + hash(vec2(column, 1.0)) * 1.6;
	float fall = fract(r.y - clock * speed + hash(vec2(column, 5.0)) * 9.0);
	float rain = step(0.7, hash(vec2(column, floor(r.y - clock * speed + hash(vec2(column, 5.0)) * 9.0)))) * smoothstep(0.12, 0.0, abs(fract(r.x) - 0.5)) * smoothstep(0.72, 0.9, fall) * smoothstep(1.0, 0.97, fall);
	COLOR = vec4(tint * (glow + body * (dust * 0.32 + rain * 0.13)) * day * COLOR.a, 1.0);
}
