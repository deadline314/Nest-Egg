shader_type canvas_item;
#include "res://ui/kit/ui_glow.gdshaderinc"
// 螢幕通電（UiFx.power_on）：先一條亮線從中間拉開，再由上往下把內容掃出來。蓋在最上面，掃過的地方完全透明。

uniform float done : hint_range(0.0, 1.0) = 0.0;
uniform float line_y = 0.5;
uniform vec4 dark : source_color = vec4(0.0, 0.0, 0.0, 1.0);

void fragment() {
	const float STRIKE = 0.3;
	float px = SCREEN_PIXEL_SIZE.y;
	float strike = clamp(done / STRIKE, 0.0, 1.0);
	float open = clamp((done - STRIKE) / (1.0 - STRIKE), 0.0, 1.0);
	float edge = mix(-0.02, 1.04, open);
	vec3 light = mix(glow(UV, TIME), spark.rgb, 0.55);
	float covered = step(edge, UV.y);
	vec4 color = vec4(dark.rgb, covered);
	// 亮線
	float reach = smoothstep(strike * 0.55, strike * 0.55 - 0.12, abs(UV.x - 0.5));
	float line = exp(-abs(UV.y - line_y) / (px * 3.0)) * reach * (1.0 - open) * covered;
	color = mix(color, vec4(light * 1.4, 1.0), line);
	// 掃描的邊，後面拖一小段餘光
	float trail = exp(-max(edge - UV.y, 0.0) / 0.05) * step(UV.y, edge) * step(0.001, open) * (1.0 - open * 0.6);
	color = mix(color, vec4(light, 1.0), max(trail * 0.35, smoothstep(px * 4.0, 0.0, abs(UV.y - edge)) * step(0.001, open)));
	COLOR = color;
}
