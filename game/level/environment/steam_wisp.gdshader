shader_type canvas_item;
render_mode unshaded;
// 一縷熱氣（SteamWisp）：UV.x 0～1 橫向、UV.y 0（頂）～1（底，起點）。
// 捲動的雜訊往上走，左右擺動越往上越大，寬度往上變寬、透明度往上變淡；根部最濃（剛離開湯面），四邊都淡出，沒有硬邊；一碗湯（power 0.85 以下）很早就開始變淡，滾著的大鍋（1.2）濃到比較高才散。
// 兩層：亮的芯（暗處看得到）加一圈較寬、偏灰藍的淡邊（天亮的淺色霧前靠它看得到；實際的熱氣在亮天空前也是邊緣比較明顯）。
// 不讀畫面（過場舞台讀不到它後面的畫面），兩種背景都靠這兩層。不受環境光壓暗，亮度由 core_color 壓在燈之下。
uniform sampler2D noise : repeat_enable, filter_linear;
uniform float motion = 1.0;
uniform float strength = 0.58;
uniform float fringe = 0.4;
uniform vec3 core_color = vec3(0.7, 0.73, 0.8);
uniform vec3 edge_color = vec3(0.36, 0.4, 0.5);
instance uniform float seed = 0.0; // 這一縷的起伏（不能用位置算：杯子被拿著走的時候會一直跳）
instance uniform float power = 1.0; // 這件擺設的濃度（1＝一碗湯）

void vertex() {
	// 掛著它的道具轉了多少就轉回來：杯子傾斜時熱氣還是往正上方。
	vec2 axis = MODEL_MATRIX[0].xy;
	float mirror = sign(MODEL_MATRIX[0].x * MODEL_MATRIX[1].y - MODEL_MATRIX[0].y * MODEL_MATRIX[1].x);
	float turn = atan(axis.y * mirror, axis.x * mirror);
	VERTEX = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn))) * VERTEX;
	VERTEX.x *= mirror;
}

void fragment() {
	float t = TIME * motion * (0.82 + 0.36 * fract(seed * 0.37)) + seed; // 每一縷快慢也不同，並排的兩碗不會同步擺
	float rise = 1.0 - UV.y;
	// 四邊形比熱氣本身寬：熱氣只佔中間，往上擺動時才有地方擺。
	float sway = (sin(rise * 3.2 - t * 1.0) * 0.15 + sin(rise * 7.5 + t * 1.6) * 0.06) * rise;
	float x = UV.x - 0.5 - sway;
	float half_width = mix(0.1, 0.23, rise);
	float n1 = texture(noise, vec2(x * 1.4 + seed, UV.y * 0.42 + t * 0.2)).r;
	float n2 = texture(noise, vec2(x * 2.6 - seed, UV.y * 0.8 + t * 0.34)).r;
	float n = n1 * 0.6 + n2 * 0.55;
	float wisp = smoothstep(0.3, 0.74, n + (1.0 - rise) * 0.1);
	float ends = smoothstep(0.0, 0.05, rise) * (1.0 - smoothstep(mix(0.05, 0.3, clamp((power - 0.85) / 0.35, 0.0, 1.0)), 0.95, rise)) * smoothstep(0.0, 0.08, UV.x) * (1.0 - smoothstep(0.92, 1.0, UV.x));
	float core_body = 1.0 - smoothstep(half_width * 0.35, half_width, abs(x));
	float edge_body = 1.0 - smoothstep(half_width * 0.6, half_width * 1.5, abs(x));
	float core_a = min(core_body * wisp * ends * strength * power, 0.9);
	float edge_a = min(edge_body * smoothstep(0.28, 0.68, n) * ends * fringe * power, 0.7);
	float out_a = core_a + edge_a * (1.0 - core_a);
	vec3 rgb = (core_color * core_a + edge_color * edge_a * (1.0 - core_a)) / max(out_a, 0.0001);
	COLOR = vec4(rgb, out_a) * COLOR;
}
