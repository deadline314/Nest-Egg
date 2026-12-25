shader_type canvas_item;
#include "res://ui/kit/ui_glow.gdshaderinc"
// 選到哪一項的那條細線（UiSelector）：流動的漸層，外圍一圈很窄的光，慢慢掃過一道亮。

/** 這塊矩形的大小與外圍留白（設計像素）。 */
uniform vec2 extent = vec2(100.0, 20.0);
uniform float margin = 12.0;
/** 慢慢走過的那道光；「減少閃爍」時是 0。 */
uniform float sheen = 0.05;

void fragment() {
	vec2 inner = extent - margin * 2.0;
	vec2 p = UV * extent - margin;
	vec2 away = max(max(-p, p - inner), vec2(0.0));
	float body = 1.0 - step(0.001, away.x + away.y);
	vec3 fill = glow(SCREEN_UV, TIME);
	float at = mod(TIME * 90.0, inner.x * 2.0 + 160.0) - 40.0;
	fill += spark.rgb * sheen * exp(-pow((p.x - at + p.y * 0.5) / 16.0, 2.0));
	float halo = 0.30 * exp(-length(away) / 3.0) * (1.0 - body);
	COLOR = vec4(fill, max(body, halo) * COLOR.a);
}
