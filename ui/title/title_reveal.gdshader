shader_type canvas_item;
// 片名由上往下被光照亮；光的前緣不是一條直線。
uniform float shown = 1.0;

varying vec4 shade_in; // 節點的 modulate；fragment 的 COLOR 已經乘過貼圖，不能再乘一次

void vertex() {
	shade_in = COLOR;
}

void fragment() {
	vec4 paint = texture(TEXTURE, UV) * shade_in;
	float edge = shown * 1.35 - 0.2 + 0.05 * sin(UV.x * 21.0) + 0.04 * sin(UV.x * 47.0 + 1.0);
	paint.a *= smoothstep(edge + 0.16, edge - 0.02, UV.y);
	COLOR = paint;
}
