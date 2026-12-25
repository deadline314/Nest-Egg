shader_type canvas_item;
render_mode unshaded;
// 水順著一階一階的樓梯往下流（ST-99）：每一階的立面掛著往下掉的水，階緣一條亮邊，打到下一階起白沫。

const int STEPS = 9;
uniform float edge[STEPS];          // 每一階的邊在哪一列（由上往下）
uniform float centre = 957.0;
uniform float wide = 200.0;         // 最上面那一階的半寬
uniform float spread = 0.519;       // 每往下一個像素，半寬多多少
uniform float clock = 0.0;
uniform vec3 cold : source_color = vec3(0.42, 0.60, 0.78);
uniform vec3 warm : source_color = vec3(1.0, 0.80, 0.50);
uniform float warm_until = 700.0;   // 上面的燈照到哪一列

varying vec2 at;

void vertex() { at = VERTEX; }

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	int k = 0;
	for (int i = 0; i < STEPS - 1; i++) {
		if (at.y >= edge[i]) k = i;
	}
	float tall = edge[k + 1] - edge[k];
	float down = (at.y - edge[k]) / tall;
	float across = (at.x - centre) / (wide + (edge[k] - edge[0]) * spread);
	float which = float(k) * 13.7;
	// 水不是整片：有幾股比較厚，位置慢慢晃。
	float strand = noise(vec2(across * 7.0 + which, clock * 0.35));
	float thread = noise(vec2(across * 34.0 + which, down * 0.55 - clock * 2.4 - strand));
	float fine = noise(vec2(across * 150.0 + which, down * 0.9 - clock * 5.0));
	float thick = smoothstep(0.30, 0.75, strand);
	float alpha = 0.10 * thick * smoothstep(0.30, 0.60, thread) + 0.34 * smoothstep(0.66, 0.80, fine) * smoothstep(0.42, 0.62, thread) * (0.35 + 0.65 * thick);
	alpha *= 0.55 + 0.45 * smoothstep(0.25, 0.9, down);
	float lip = smoothstep(0.09, 0.03, down) * smoothstep(0.25, 0.55, noise(vec2(across * 24.0 + which, clock * 1.6)) + strand * 0.3);
	float boil = noise(vec2(across * 38.0 + which, clock * 7.0)) * 0.6 + noise(vec2(across * 90.0, clock * 11.0 + which)) * 0.4;
	float foam = smoothstep(1.0 - 0.20 * boil - 0.10 * strand, 1.0, down) * smoothstep(0.35, 0.6, boil + (strand - 0.5) * 0.6);
	alpha = max(alpha, max(lip * 0.60, foam * 0.42));
	alpha *= smoothstep(1.0, 0.95, abs(across));
	float lamp = smoothstep(warm_until, edge[0], at.y);
	COLOR = vec4(mix(cold, warm, lamp * 0.45) * (0.55 + 0.45 * lamp), alpha * (0.75 + 0.25 * lamp)) * COLOR;
}
