shader_type canvas_item;
// 用鉛筆塗過寫過字的紙（NE-614 第四章）：筆芯只碰得到凸起來的地方，寫字壓出來的凹痕留白。
// letters：字的形狀（紅色是深淺）；marks：哪裡塗過、塗了多深。
uniform sampler2D letters : filter_linear_mipmap, repeat_disable;
uniform sampler2D marks : filter_linear, repeat_disable;
uniform vec2 size = vec2(160.0, 200.0);
uniform vec4 lead : source_color = vec4(0.125, 0.124, 0.122, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 at = UV * size;
	float groove = texture(letters, UV).r;
	// 還沒塗的時候，斜著看也只有一點點凹下去的影子。
	float rim = texture(letters, UV - vec2(0.5, 0.6) / size).r - texture(letters, UV + vec2(0.5, 0.6) / size).r;
	float tooth = noise(at * 1.9) * 0.65 + noise(at * 4.1 + 17.0) * 0.35;
	float laid = texture(marks, UV).r;
	float grey = smoothstep(tooth * 0.42, tooth * 0.42 + 0.45, laid) * (0.74 + 0.18 * laid);
	grey *= 1.0 - smoothstep(0.1, 0.55, groove); // 字留著紙的顏色
	float dent = clamp(rim, 0.0, 1.0) * 0.1;
	COLOR = vec4(lead.rgb, clamp(grey + dent, 0.0, 0.92));
}
