shader_type canvas_item;
render_mode unshaded, blend_mix;
// 一層雨（BG-103）：每一滴是 MultiMesh 的一個實例，位置全部在這裡算（CPU 每影格只改幾個 uniform）。
// 實例的 INSTANCE_CUSTOM = (種子 x, 種子 y, 速度倍率, 長度倍率)；寬度與亮度倍率由種子雜湊（約 ±25%）。
// 雨滴落到該欄最上面的地表（或屋頂、棚頂）就停下；有漣漪的層（最近的一層）落地後短暫變成一圈扁橢圓。

uniform vec2 view_origin;       // 雨的循環範圍左上角（世界座標）
uniform vec2 tile;              // 雨的循環範圍大小（比畫面大一點）
uniform float clock;            // 這一層的時間（秒，暫停時不走）
uniform float drift;            // 這一層的風累積飄移（已乘上這一層的傾斜比例）
uniform vec2 direction = vec2(0.0, 1.0); // 雨絲方向（已正規化）
uniform float speed = 600.0;
uniform float length_px = 10.0;
uniform float width_px = 1.0;
uniform float alpha = 0.2;
uniform vec4 rain_color : source_color = vec4(0.62, 0.72, 0.95, 1.0);
uniform float head_boost = 0.0; // 近層雨滴前端稍亮（像一顆水珠拖著尾巴）
uniform sampler2D surfaces : filter_nearest, repeat_disable;
uniform float column_width = 16.0;
uniform int columns = 0;
uniform vec2 player_position = vec2(-1.0e6);
uniform float player_dim = 1.0;  // 主角附近的亮度倍率（近層 0.6）
uniform float player_radius = 48.0;
uniform float ripple_time = 0.0; // 0 = 這一層不畫漣漪
uniform float ripple_radius = 5.0;
uniform float ripple_alpha = 0.22;
// 會動的擋雨面與水面（BG-104）：(左, 右, 頂邊 y, 種類)，種類 0＝擋雨（棚子、傘，雨停在頂上、不畫漣漪），1＝水面（畫漣漪）。
uniform vec4 stops[16];
uniform int stop_count = 0;
// 場景光（BG-105）：燈下、光錐裡的雨絲亮一點、帶一點燈的顏色。(x, y, 半徑, 亮度)。
uniform vec4 lights[12];
uniform vec4 light_colors[12];
uniform int light_count = 0;
uniform float lamp_lift = 0.5;
// 過場舞台上演員的臉（BG-107）：(x, y, 半徑, 0)。在演員前面的近層，雨絲畫到臉上時淡掉，不從臉上劃過。
uniform vec4 faces[6];
uniform int face_count = 0;

varying vec2 v_uv;
varying float v_alpha;
varying float v_ripple;  // < 0 是雨絲；0～1 是漣漪擴散的進度
varying vec3 v_tint;
varying vec2 v_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float surface_at(float x) {
	if (columns <= 0) {
		return 1.0e9;
	}
	int column = clamp(int(floor(x / column_width)), 0, columns - 1);
	return texelFetch(surfaces, ivec2(column, 0), 0).r;
}

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float drop_speed = speed * seed.z;
	float drop_length = length_px * seed.w;
	float width_mul = 0.75 + 0.5 * hash(seed.xy * 17.0);
	float bright = 0.8 + 0.35 * hash(seed.yx * 29.0 + 3.1);
	vec2 start = seed.xy * tile;
	vec2 shift = vec2(drift, clock) * drop_speed;
	vec2 head = view_origin + mod(start + shift - view_origin, tile);
	float surface = surface_at(head.x);
	bool sheltered = false;
	for (int i = 0; i < 16; i++) {
		if (i >= stop_count) {
			break;
		}
		vec4 stop = stops[i];
		if (head.x >= stop.x && head.x <= stop.y && stop.z < surface) {
			surface = stop.z;
			sheltered = stop.w < 0.5;
		}
	}
	float near = mix(player_dim, 1.0, smoothstep(player_radius * 0.5, player_radius, distance(head, player_position)));
	v_uv = UV;
	v_ripple = -1.0;
	// 光錐：燈的下方、往下張開；離燈越近越亮。
	float lit = 0.0;
	vec3 lamp_tint = vec3(0.0);
	for (int i = 0; i < 12; i++) {
		if (i >= light_count) {
			break;
		}
		vec4 l = lights[i];
		vec2 to = head - l.xy;
		float dist = length(to);
		if (to.y > -6.0 && dist < l.z && abs(to.x) < to.y * 0.75 + 10.0) {
			float w = (1.0 - dist / l.z);
			w = w * w * min(l.w, 1.5);
			lit += w;
			lamp_tint += light_colors[i].rgb * w;
		}
	}
	vec3 lamp_color = lit > 0.001 ? lamp_tint / lit : rain_color.rgb;
	lit = min(lit, 1.0);
	v_tint = mix(rain_color.rgb, lamp_color, 0.45 * lit);
	// 比一個邏輯像素細的雨絲：畫成一像素寬但變淡，不會閃爍。
	float width = width_px * width_mul;
	v_alpha = alpha * bright * near * min(1.0, width / 0.75) * clamp(sqrt(seed.w), 0.8, 1.15) * (1.0 + lamp_lift * lit);
	if (head.y > surface) {
		float age = (head.y - surface) / drop_speed;
		if (ripple_time > 0.0 && age < ripple_time && !sheltered) {
			float t = age / ripple_time;
			float radius = 1.5 + ripple_radius * t;
			v_ripple = t;
			v_alpha = ripple_alpha * near;
			VERTEX = vec2(head.x, surface) + (UV - 0.5) * vec2(radius * 2.0, radius * 0.6);
		} else {
			VERTEX = vec2(-1.0e7);
		}
	} else {
		vec2 side = vec2(direction.y, -direction.x) * max(width, 0.75) * 0.5;
		vec2 tail = head - direction * drop_length;
		VERTEX = mix(tail, head, UV.y) + side * (UV.x * 2.0 - 1.0);
	}
	v_pos = VERTEX;
}

void fragment() {
	if (v_ripple < 0.0) {
		float edge = 1.0 - abs(v_uv.x * 2.0 - 1.0);
		float along = mix(0.2, 1.0, v_uv.y);
		float head = 1.0 + head_boost * smoothstep(0.75, 1.0, v_uv.y);
		float clear = 1.0;
		for (int i = 0; i < 6; i++) {
			if (i >= face_count) {
				break;
			}
			clear = min(clear, smoothstep(faces[i].z * 0.8, faces[i].z, distance(v_pos, faces[i].xy)));
		}
		COLOR = vec4(v_tint * head, v_alpha * smoothstep(0.0, 0.7, edge) * along * clear);
	} else {
		float d = length((v_uv - 0.5) * 2.0);
		float ring = 1.0 - smoothstep(0.0, 0.22, abs(d - mix(0.35, 0.95, v_ripple)));
		COLOR = vec4(rain_color.rgb, v_alpha * ring * (1.0 - v_ripple));
	}
}
