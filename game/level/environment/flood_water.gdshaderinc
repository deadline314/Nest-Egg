// 淹水街道的水身（ST-83）：UV.x＝舞台 x，UV.y＝水線往下幾個舞台像素（負的是水線上面，只有白沫和水花）。
// 越靠近水線越看得到腿；水線上面的燈倒映在水裡，越深越糊、越暗。
// PLAIN 是低階顯示卡的版本（BG-141）：不讀畫面，直接半透明疊上去，沒有倒影、折射與浪頭。
// 浪頭往右推：前面（右側）的水薄、透光，後面的水厚、暗；白沫堆在頂端，往前面掛下來。

#ifndef PLAIN
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
#endif
uniform float pixels_to_uv = 0.00278;
uniform float clock = 0.0;
uniform vec3 deep : source_color = vec3(0.035, 0.07, 0.095);
uniform vec3 shallow : source_color = vec3(0.09, 0.16, 0.2);
uniform vec3 thin_water : source_color = vec3(0.2, 0.4, 0.44);
uniform vec3 foam_color : source_color = vec3(0.72, 0.83, 0.87);
uniform float sight = 1.0;      // 看得進去多深（1＝街上的泥水）
uniform float daylight = 1.0;   // 白沫自己不發光：停電後跟著暗
uniform float crest_x = 0.0;
uniform float crest = 0.0;      // 浪有多高（0＝沒有浪）
uniform float body_x = 0.0;     // 水裡的人站在哪裡
uniform float burst = 0.0;      // 浪打在人身上：1 剛打到，往 0 退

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

float bell(float x, float width) {
	return exp(-x * x / (width * width));
}

// 白沫有多濃（0～1）：浪頭、浪過去留下的、腿邊的一圈、打在人身上的水花。
float foam_at(float x, float below, float ahead) {
	float beside = x - body_x;
	float ring = bell(beside, 13.0) * step(0.0, below) * exp(-max(below, 0.0) / 2.5);
#ifdef PLAIN
	return ring * 0.4;
#else
	float top = crest * bell(ahead - 2.0, ahead > 2.0 ? 13.0 : 24.0);
	float bubbles = noise(vec2(ahead * 0.42, below * 0.5 - clock * 5.0)) * 0.6 + noise(vec2(ahead * 1.1, below * 1.2 - clock * 8.0)) * 0.4;
	// 浪頭的白沫：頂端一團，前面一縷一縷往下掛
	float hang = noise(vec2(ahead * 0.23, clock * 1.3));
	float cap = top * (4.0 + 5.0 * hang + 15.0 * hang * smoothstep(-4.0, 10.0, ahead));
	float foam = below >= 0.0 ? smoothstep(0.02, 0.3, cap / (below + 3.0) * 0.5 - (1.0 - bubbles) * 0.75) * step(0.05, cap) : 0.0;
	foam = max(foam, smoothstep(0.0, 0.25, top * (2.0 + 5.0 * bubbles) / 7.0 + below / 7.0) * step(below, 0.0) * step(0.2, top) * smoothstep(0.35, 0.5, bubbles));
	// 浪過去以後，後面留幾片散開的沫
	float wake = crest * smoothstep(-110.0, -30.0, ahead) * smoothstep(-8.0, -30.0, ahead);
	foam = max(foam, wake * 0.55 * smoothstep(0.56, 0.72, noise(vec2(x * 0.13, below * 0.5 + clock * 0.4))) * exp(-max(below, 0.0) / 5.0) * step(0.0, below));
	// 人站著的地方：水繞過腿的一圈碎沫；浪打到時往上噴成一片
	foam = max(foam, ring * 0.55 * smoothstep(0.4, 0.65, noise(vec2(beside * 0.4 - clock * 1.5, below * 0.8))));
	float finger = noise(vec2(beside * 0.38, 3.0 + clock * 0.8)) * 0.65 + noise(vec2(beside * 0.95, clock * 1.6)) * 0.35;
	float reach = burst * bell(beside + 5.0, 17.0) * (8.0 + 42.0 * finger);
	float sheet = clamp(1.0 + below / max(reach, 0.01), 0.0, 1.0) * step(0.8, reach) * step(below, 0.0);
	foam = max(foam, smoothstep(0.0, 0.35, sheet - 0.75 * noise(vec2(beside * 0.8, below * 0.55 + clock * 14.0))) * min(1.0, burst * 1.6));
	return foam;
#endif
}

void fragment() {
	float below = UV.y;
	float ahead = UV.x - crest_x;   // 正的是浪的前面
	float foam = below < 40.0 ? foam_at(UV.x, below, ahead) : 0.0;   // 深的地方不會有白沫，不用算
	if (below < 0.0) {
		COLOR = vec4(foam_color * daylight, foam * 0.85);
	} else {
		float clear = exp(-below / (16.0 * sight)) * 0.55 * (1.0 - smoothstep(16.0 * sight, 34.0 * sight, below));
		vec3 color = mix(shallow, deep, smoothstep(0.0, 60.0, below));
#ifndef PLAIN
		float ripple = sin(below * 0.55 - clock * 2.6 + UV.x * 0.05) + sin(below * 0.21 + clock * 1.7 - UV.x * 0.09);
		vec2 bend = vec2(ripple * (0.4 + below * 0.05 / (sight * sight)) * pixels_to_uv, 0.0);
		vec3 legs = textureLod(screen, SCREEN_UV + bend, 0.0).rgb;
		vec2 up = SCREEN_UV + bend * 1.8 - vec2(0.0, below * 2.0 * pixels_to_uv);
		vec3 lights = textureLod(screen, up, 0.0).rgb * step(0.0, up.y);
		color *= 1.0 - 0.55 * crest * bell(ahead + 34.0, 38.0) * exp(-below / 40.0);
		color = mix(color, thin_water * daylight, 0.6 * crest * bell(ahead - 13.0, 15.0) * exp(-below / 15.0));
		color = mix(color, legs * vec3(0.55, 0.75, 0.85), clear);
		color += lights * vec3(0.8, 0.9, 1.0) * 0.4 * exp(-below / 55.0);
#endif
		// 水面收邊的光：一段亮一段沒有，厚薄不一
		float sheen = smoothstep(0.42, 0.75, noise(vec2(UV.x * 0.05 - clock * 0.35, clock * 0.2)));
		color += vec3(0.16, 0.24, 0.27) * daylight * sheen * bell(below - 0.8, 0.8 + sheen * 1.4);
#ifdef PLAIN
		COLOR = vec4(mix(color, foam_color * daylight, foam * 0.85), 1.0 - clear * (1.0 - foam));
#else
		COLOR = vec4(mix(color, foam_color * daylight, foam * 0.85), 1.0);
#endif
	}
}
