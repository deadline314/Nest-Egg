shader_type canvas_item;
#include "res://game/level/environment/prop_blend.gdshaderinc"
// 轉動（BG-124「場景部件要活」）：貼圖裡一圈範圍（通風扇的扇葉）有一道跟著葉片數轉圈的明暗，
// 只改亮度、不搬像素，扇葉前面的護網與外框不會跟著轉；軸心與外圈不動。「減少動態」時 motion = 0 停住。
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0); // UV：圓框外接矩形的 x, y, 寬, 高
uniform float blades = 7.0;    // 葉片數：一圈有幾道明暗
uniform float speed = 0.6;     // 每秒幾圈
uniform float depth = 0.22;    // 明暗的幅度
uniform float motion = 1.0;
uniform float phase = 0.0;

varying vec3 sprite_tint;
varying float across; // 世界像素的水平位置（prop_blend）

void vertex() {
	sprite_tint = COLOR.rgb;
	across = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x;
}

void fragment() {
	PROP_BLEND(UV, sprite_tint, across)
	vec2 centre = region.xy + region.zw * 0.5;
	vec2 offset = (UV - centre) / TEXTURE_PIXEL_SIZE;
	float r = length(offset) / (region.z * 0.5 / TEXTURE_PIXEL_SIZE.x);
	float ring = smoothstep(0.16, 0.26, r) * (1.0 - smoothstep(0.86, 0.96, r));
	float sweep = cos(blades * (atan(offset.y, offset.x) - TIME * motion * speed * 6.2831) + phase);
	COLOR.rgb *= 1.0 + depth * sweep * ring;
}
