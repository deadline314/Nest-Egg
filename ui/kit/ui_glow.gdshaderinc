// 選單共用的流動漸層：顏色與流速來自 data/ui/ui_style.json（UiStyle.apply_glow）。
// 用畫面座標算，所以選取列、標題與分隔線是同一片光，彼此接得起來。
uniform vec4 glow_a : source_color = vec4(1.0);
uniform vec4 glow_b : source_color = vec4(1.0);
uniform vec4 glow_c : source_color = vec4(1.0);
uniform vec4 spark : source_color = vec4(1.0);
uniform float flow = 0.05;
uniform float lift = 0.0;

vec3 glow(vec2 uv, float time) {
	float g = 0.5 - 0.5 * cos(6.2832 * (uv.x * 0.95 + uv.y * 0.3 - time * flow + 0.02));
	return mix(mix(glow_a.rgb, glow_b.rgb, clamp(g * 2.0, 0.0, 1.0)), glow_c.rgb, clamp(g * 2.0 - 1.0, 0.0, 1.0));
}

// 深色底上的大字：同一片光提亮，仍是飽和的紅紫，不摻成粉白。
vec3 title_glow(vec2 uv, float time) {
	vec3 color = glow(uv, time);
	return mix(color / max(max(color.r, color.g), max(color.b, 0.001)), vec3(1.0), lift);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
