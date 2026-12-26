shader_type canvas_item;
// 主選單的城市與天光（NE-674）。masks：r＝受多少天光、g＝第幾扇窗（編號 × 6）、b＝裂縫裡面。
uniform sampler2D masks : filter_linear, repeat_disable;
uniform sampler2D window_ids : filter_nearest, repeat_disable;
uniform float day : hint_range(0.0, 1.2) = 1.0; // 天光現在多亮
uniform float drift = 0.0; // 雲影走到哪
uniform float clouds : hint_range(0.0, 1.0) = 1.0; // 雲影多明顯；減少動態時是 0
uniform float windows[32];

float lump(float x) {
	float i = floor(x);
	float f = x - i;
	float a = fract(sin(i * 91.7) * 4375.5);
	float b = fract(sin((i + 1.0) * 91.7) * 4375.5);
	return mix(a, b, f * f * (3.0 - 2.0 * f));
}

varying vec4 shade_in; // 節點的 modulate；fragment 的 COLOR 已經乘過貼圖，不能再乘一次

void vertex() {
	shade_in = COLOR;
}

void fragment() {
	vec3 paint = texture(TEXTURE, UV).rgb;
	vec4 mask = texture(masks, UV);
	int id = int(texture(window_ids, UV).g * 255.0 / 6.0 + 0.5);
	// 雲影由上往下滑過去；底下的霧已經散開，看不太出來
	float shade = lump(UV.y * 2.6 - drift + UV.x * 1.4);
	float light = day * (1.0 - clouds * 0.24 * smoothstep(0.45, 0.95, shade) * (1.0 - UV.y * 0.7));
	vec3 dusk = paint * vec3(0.17, 0.25, 0.28);
	vec3 lit = mix(dusk, paint, clamp(light, 0.0, 1.0));
	paint = mix(paint, lit, mask.r) * mix(0.62, 1.0, clamp(day, 0.0, 1.0)); // 照不到光的樓也一起暗
	if (id > 0) {
		float on = windows[id - 1];
		// 關燈：補成旁邊牆面的顏色，只留一點窗框
		vec3 wall = min(texture(TEXTURE, UV + vec2(0.0125, 0.0)).rgb, texture(TEXTURE, UV - vec2(0.0125, 0.0)).rgb);
		paint = mix(mix(wall, paint * vec3(0.16, 0.22, 0.24), 0.45), paint, on);
	}
	COLOR = vec4(paint, 1.0) * shade_in;
}
