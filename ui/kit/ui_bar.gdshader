shader_type canvas_item;
#include "res://ui/kit/ui_glow.gdshaderinc"
// 選取列（UiSelector）：流動的漸層底，慢慢掃過一道光；剛選到時邊緣有短暫的色彩錯位與鎖定框角。
// 同一個著色器也畫字前面的「簾子」：cover_from 右邊蓋住，往右退時字就像被掃描線刷出來。

/** 這塊矩形的大小與外圍留白（設計像素）。 */
uniform vec2 extent = vec2(100.0, 20.0);
uniform float margin = 12.0;
/** 0 = 剛選到，1 = 已經鎖定。 */
uniform float lock_in : hint_range(0.0, 1.0) = 1.0;
uniform float chroma = 0.0;
uniform float brackets = 0.0;
/** 慢慢走過的那道光；「減少閃爍」時是 0。 */
uniform float sheen = 0.05;
/** 小於 0 是底；0～1 是簾子的左緣。 */
uniform float cover_from = -1.0;

float box(vec2 p, vec2 size) {
	return step(0.0, p.x) * step(0.0, p.y) * step(p.x, size.x) * step(p.y, size.y);
}

void fragment() {
	vec2 inner = extent - margin * 2.0;
	vec2 p = UV * extent - margin;
	vec3 fill = glow(SCREEN_UV, TIME);
	float period = max(2.0, floor(1.0 / SCREEN_PIXEL_SIZE.y / 270.0));
	fill *= 1.0 - 0.10 * step(period * 0.5, mod(FRAGCOORD.y, period));
	if (cover_from >= 0.0) {
		float edge = cover_from * (inner.x + 6.0);
		float line = smoothstep(5.0, 0.0, abs(p.x - edge));
		COLOR = vec4(mix(fill, spark.rgb, line), box(p, inner) * max(step(edge, p.x), line) * COLOR.a);
	} else {
		float free = 1.0 - lock_in;
		float body = box(p, inner);
		// 一道很淡的光慢慢從左走到右，走完停一下再來。
		float at = mod(TIME * 90.0, inner.x * 2.0 + 160.0) - 40.0;
		fill += spark.rgb * sheen * exp(-pow((p.x - at + p.y * 0.5) / 16.0, 2.0));
		fill = mix(fill, spark.rgb, 0.08 * free * free);
		float shift = chroma * free;
		float left = box(p + vec2(shift, 0.0), inner) * (1.0 - body);
		float right = box(p - vec2(shift, 0.0), inner) * (1.0 - body);
		// 外圍一圈很窄的光，不畫框。
		vec2 away = max(max(-p, p - inner), vec2(0.0));
		float halo = 0.30 * exp(-length(away) / 3.0) * (1.0 - body);
		vec4 result = vec4(fill, max(body, halo));
		result = mix(result, vec4(glow_a.rgb * 1.5, 0.9), left * step(0.5, shift));
		result = mix(result, vec4(spark.rgb, 0.9), right * step(0.5, shift));
		// 鎖定：四個角從外面收進來，到位後只留左邊一小段。
		if (brackets > 0.0) {
			float d = 2.0 + 8.0 * free;
			vec2 outer = abs(p - inner * 0.5) - (inner * 0.5 + d);
			float corner = step(abs(max(outer.x, outer.y)), 0.75) * step(-9.0, outer.x) * step(-7.0, outer.y);
			result = mix(result, vec4(spark.rgb, 1.0), corner * smoothstep(0.0, 0.35, free));
			result = mix(result, vec4(spark.rgb, 1.0), body * step(p.x, 3.0));
		}
		COLOR = vec4(result.rgb, result.a * COLOR.a);
	}
}
