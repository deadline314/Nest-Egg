shader_type canvas_item;
#include "res://ui/kit/ui_glow.gdshaderinc"
// 物品圖：很慢地上下浮，隔一陣子一道光斜斜掃過；剛換上時由上往下掃出來。

uniform float bob = 0.0;
uniform float sheen_every = 4.5;
uniform float reveal : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	VERTEX.y += sin(TIME * 1.6) * bob;
}

void fragment() {
	float at = fract(TIME / sheen_every) * sheen_every / 0.9;
	float band = exp(-pow((UV.x + UV.y * 0.35 - at * 1.5 + 0.1) / 0.06, 2.0)) * step(0.001, bob);
	float edge = smoothstep(0.05, 0.0, abs(UV.y - reveal * 1.05)) * step(reveal, 0.999);
	COLOR.rgb += mix(glow_b.rgb, spark.rgb, 0.5) * (band * 0.55 + edge * 1.2);
	COLOR.a *= step(UV.y, reveal * 1.05);
}
