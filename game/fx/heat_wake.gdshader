shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 刀劃過留下的熱（NE-597）：貼著刀尖最厚、往後收尖；熱度分三層各切一刀，邊緣俐落。冷下來時從尾端與內側開始碎掉。
// UV.x 0 最早～1 刀現在的位置，UV.y 0 刀尖那一側～1 內側；COLOR.a 是冷了多少（0～1），COLOR.r 是弧長（256 像素＝1）。

const vec3 CORE = vec3(1.45, 1.2, 0.85);
const vec3 HOT = vec3(0.95, 0.3, 0.07);
const vec3 EMBER = vec3(0.26, 0.03, 0.015);

varying flat vec4 state;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	state = COLOR;
}

void fragment() {
	float cool = state.a;
	float thick = pow(UV.x, 0.75);
	float depth = UV.y / max(thick, 0.001);
	// 紋理順著刀走的方向拉長：沿弧疏、往內密。
	float grain = noise(vec2(UV.x * state.r * 22.0 - cool * 2.0, UV.y * 7.0));
	float value = (1.0 - depth) * mix(0.55, 1.0, UV.x) - cool * mix(1.25, 0.72, UV.x) - grain * mix(0.22, 0.6, smoothstep(0.0, 0.6, cool));
	float soft = fwidth(value) * 0.6 + 0.002;
	float ember = smoothstep(-soft, soft, value);
	float hot = smoothstep(0.2 - soft, 0.2 + soft, value);
	float core = smoothstep(0.52 - soft, 0.52 + soft, value);
	vec3 color = mix(mix(EMBER, HOT, hot), CORE, core);
	float cover = ember * mix(0.4, mix(0.72, 0.95, core), hot);
	COLOR = vec4(color * cover, cover);
}
