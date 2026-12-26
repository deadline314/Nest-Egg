shader_type canvas_item;
// 站在屋頂上的凜（NE-674）：身體在暗處，朝天光的輪廓有一道亮邊；探照燈掃到時整個人亮一下。
uniform vec3 dark : source_color = vec3(0.5, 0.55, 0.6);
uniform vec3 lit : source_color = vec3(0.96, 0.91, 0.75);
uniform vec3 lamp : source_color = vec3(0.86, 0.93, 0.92);
uniform float day = 1.0;
uniform float spot = 0.0;
uniform float edge = 2.0; // 亮邊幾個貼圖像素

#define ALPHA(x, y) smoothstep(0.2, 0.8, texture(TEXTURE, UV + TEXTURE_PIXEL_SIZE * vec2(x, y)).a)

varying vec4 shade_in; // 節點的 modulate；fragment 的 COLOR 已經乘過貼圖，不能再乘一次

void vertex() {
	shade_in = COLOR;
}

void fragment() {
	vec4 paint = texture(TEXTURE, UV);
	float top = 1.0 - ALPHA(0.0, -edge);
	float sides = max(1.0 - ALPHA(-edge * 0.8, -edge * 0.5), 1.0 - ALPHA(edge * 0.8, -edge * 0.5));
	float rim = max(top, sides * 0.4);
	vec3 color = paint.rgb * dark * mix(0.62, 1.0, day);
	color = mix(color, paint.rgb * lamp, spot * 0.55);
	color = mix(color, lit, rim * 0.7 * day);
	color = mix(color, lamp, rim * 0.5 * spot);
	COLOR = vec4(color, paint.a) * shade_in;
}
