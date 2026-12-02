shader_type canvas_item;
// 一縷熱氣（SteamWisp）：UV.x 0～1 橫向、UV.y 0（頂）～1（底，起點）。
// 捲動的雜訊往上走，左右擺動越往上越大，寬度往上變寬、透明度往上變淡；兩端淡入淡出，沒有硬邊。
// 兩層：亮的芯（暗處看得到）加一圈較寬、偏灰藍的淡邊（天亮的淺色霧前靠它看得到；實際的熱氣在亮天空前也是邊緣比較明顯）。
// 不讀畫面（過場舞台讀不到它後面的畫面），兩種背景都靠這兩層。
uniform sampler2D noise : repeat_enable, filter_linear;
uniform float motion = 1.0;
uniform float strength = 0.6;
uniform float fringe = 0.52;
varying float seed;

void vertex() {
	vec2 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	seed = fract(origin.x * 0.0173 + origin.y * 0.0071) * 6.2831;
}

void fragment() {
	float t = TIME * motion + seed;
	float rise = 1.0 - UV.y;
	// 四邊形比熱氣本身寬：熱氣只佔中間，往上擺動時才有地方擺。
	float sway = (sin(rise * 3.2 - t * 1.0) * 0.17 + sin(rise * 7.5 + t * 1.6) * 0.06) * rise;
	float x = UV.x - 0.5 - sway;
	float half_width = mix(0.07, 0.2, rise);
	float n1 = texture(noise, vec2(x * 1.4 + seed, UV.y * 0.8 + t * 0.32)).r;
	float n2 = texture(noise, vec2(x * 2.6 - seed, UV.y * 1.6 + t * 0.55)).r;
	float wisp = smoothstep(0.42, 0.78, n1 * 0.6 + n2 * 0.55);
	float ends = smoothstep(0.0, 0.14, rise) * (1.0 - smoothstep(0.5, 1.0, rise));
	float core_body = 1.0 - smoothstep(half_width * 0.35, half_width, abs(x));
	float edge_body = 1.0 - smoothstep(half_width * 0.6, half_width * 1.7, abs(x));
	float core_a = core_body * wisp * ends * strength;
	float edge_a = edge_body * smoothstep(0.3, 0.7, n1 * 0.6 + n2 * 0.55) * ends * fringe;
	vec3 core_col = vec3(0.93, 0.95, 0.99);
	vec3 edge_col = vec3(0.42, 0.46, 0.55);
	float out_a = core_a + edge_a * (1.0 - core_a);
	vec3 rgb = (core_col * core_a + edge_col * edge_a * (1.0 - core_a)) / max(out_a, 0.0001);
	COLOR = vec4(rgb, out_a * COLOR.a);
}
