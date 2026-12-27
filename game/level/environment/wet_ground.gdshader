shader_type canvas_item;
render_mode unshaded, blend_add;
// 濕地面（BG-105）：每一欄最上面的走道頂面以下一小條（band 像素）：
//   1. 頂面一條細的淡色反光線，被燈照到的地方更亮
//   2. 燈與霓虹在它正下方的濕地上拉成直向的同色倒影，被漣漪打成幾段並輕微晃動（中畫質不打碎、低畫質沒有）
//   3. 高畫質：把走道上方的畫面壓扁倒映在這一條裡（角色腳下淡淡的倒影），往下淡出
// 加亮混合，亮度上限低於燈本身的一半。屋頂下（室內）、擋雨面下是乾的；水面（會升降）照當下的高度算。
// 一張蓋住畫面上所有濕地面（上下只到最高與最低的那一條）的方塊，沒有濕地的像素在第一個判斷就結束。

uniform vec2 origin;
uniform vec2 size = vec2(640.0, 360.0);
uniform float clock;
uniform float wetness = 0.85;
uniform float band = 14.0;
uniform float sheen = 0.06;
uniform float streak_strength = 0.45;
uniform float break_up = 1.0;   // 倒影被漣漪打碎的程度（中畫質 0）
uniform float wobble = 1.0;     // 倒影輕微晃動（減少動態 0）
uniform float reflect_strength = 0.0;  // 高畫質的倒映（0＝不畫）
uniform float squash = 1.0;     // 倒映的比例：1＝等比；大於 1 時這一條映出上方 band × squash 的畫面
uniform float pixels_per_unit = 2.0;
uniform vec4 rain_color : source_color = vec4(0.62, 0.72, 0.95, 1.0);
uniform sampler2D surfaces : filter_nearest, repeat_disable;  // r＝每一欄的頂面，< -1 表示有屋頂（室內），不濕；g＝沒有燈時的反光剩幾成（架子上比地面少，BG-166）
uniform float column_width = 16.0;
uniform int columns = 0;
uniform vec4 stops[16];
uniform int stop_count = 0;
uniform vec4 lights[12];        // x、y、半徑、亮度
uniform vec4 light_colors[12];  // rgb＝顏色，a＝發光體的寬度（像素，0＝一般的燈）
uniform int light_count = 0;
// 中、低畫質不倒映：定義 NO_REFLECTION 之後不讀畫面，引擎才不會為了這一層整張複製（WetGround 換著色器版本）。
#ifndef NO_REFLECTION
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
#endif

varying vec2 v_world;

void vertex() {
	v_world = origin + VERTEX * size;
}

// x 這一點的濕地面高度；乾的（屋頂下、擋雨面下）回傳 -1e9。水面高於地面時以水面為準。
float wet_surface(float x) {
	float s = 1.0e9;
	if (columns > 0) {
		s = texelFetch(surfaces, ivec2(clamp(int(floor(x / column_width)), 0, columns - 1), 0), 0).r;
	}
	bool wet = s > -1.0;
	for (int i = 0; i < 16; i++) {
		if (i >= stop_count) {
			break;
		}
		vec4 stop = stops[i];
		if (x >= stop.x && x <= stop.y) {
			if (stop.w > 0.5 && stop.z < s) {
				s = stop.z;
				wet = true;
			} else if (stop.w < 0.5 && stop.z < s) {
				wet = false;
			}
		}
	}
	return wet ? s : -1.0e9;
}

// 濕的一段到了乾的地方或高低差就淡出（EDGE 像素），不在欄的邊上一刀切：先粗找最近的邊，再二分逼近到半像素，淡出才是連續的。
const float EDGE = 24.0;
bool edge_within(float x, float s, float d) {
	return abs(wet_surface(x - d) - s) > 1.5 || abs(wet_surface(x + d) - s) > 1.5;
}
float edge_fade(float x, float s) {
	float hi = EDGE;
	bool found = false;
	for (int k = 1; k <= 4; k++) {
		hi = EDGE * float(k) / 4.0;
		if (edge_within(x, s, hi)) {
			found = true;
			break;
		}
	}
	if (!found) {
		return 1.0;
	}
	float lo = hi - EDGE / 4.0;
	for (int j = 0; j < 4; j++) {
		float mid = (lo + hi) * 0.5;
		if (edge_within(x, s, mid)) {
			hi = mid;
		} else {
			lo = mid;
		}
	}
	return smoothstep(0.0, EDGE, (lo + hi) * 0.5);
}

void fragment() {
	vec3 light_sum = vec3(0.0);
	float x = v_world.x;
	float s = wet_surface(x);
	bool wet = s > -1.0e8;
	float d = v_world.y - s;
	if (!wet || d < 0.0 || d > band) {
		COLOR = vec4(0.0);
	} else {
		float fade = 1.0 - d / band;
		fade *= fade;
		float ripple = sin(v_world.y * 1.9 - clock * 5.0 + sin(x * 0.27 + clock * 0.7) * 2.0);
		// 1. 頂面反光線。
		float rim = 1.0 - smoothstep(0.6, 1.9, d);
		float plain = columns > 0 ? texelFetch(surfaces, ivec2(clamp(int(floor(x / column_width)), 0, columns - 1), 0), 0).g : 1.0;
		light_sum += rain_color.rgb * sheen * rim * plain;
		// 2. 燈與霓虹的倒影。
		for (int i = 0; i < 12; i++) {
			if (i >= light_count) {
				break;
			}
			vec4 l = lights[i];
			float height = s - l.y;
			if (height < -4.0 || height > l.z * 1.6) {
				continue;
			}
			float near_floor = 1.0 - clamp(height / (l.z * 1.6), 0.0, 1.0);
			// 面光源（招牌、燈箱）的倒影和它一樣寬（略窄一點，邊緣淡出）；一般的燈是一條細光。
			float half_width = max(1.2 + l.z * 0.005, light_colors[i].a * 0.42);
			float dx = x - l.x + wobble * sin(v_world.y * 0.8 + clock * 2.3 + float(i)) * 0.9;
			float across = 1.0 - smoothstep(half_width * 0.25, half_width, abs(dx));
			float pieces = mix(1.0, smoothstep(-0.2, 0.4, ripple + sin(v_world.y * 0.45 + float(i) * 1.7)), break_up * 0.7);
			light_sum += light_colors[i].rgb * min(l.w, 1.5) * across * fade * pieces * near_floor * streak_strength;
			// 燈照到的地方，頂面反光線更亮。
			light_sum += light_colors[i].rgb * min(l.w, 1.5) * rim * near_floor * sheen * 2.0 * (1.0 - smoothstep(0.0, l.z * 0.6, abs(x - l.x)));
		}
#ifndef NO_REFLECTION
		// 3. 倒映（高畫質）。
		if (reflect_strength > 0.0) {
			float back = d * (1.0 + squash) * pixels_per_unit;  // 這一點到它映出的那一點的距離（畫面像素）
			vec2 uv = SCREEN_UV + vec2(wobble * break_up * ripple * 0.6 * SCREEN_PIXEL_SIZE.x, -back * SCREEN_PIXEL_SIZE.y);
			vec3 mirrored = texture(screen_tex, uv).rgb;
			float grey = dot(mirrored, vec3(0.2126, 0.7152, 0.0722));
			light_sum += mix(vec3(grey), mirrored, 0.7) * reflect_strength * fade * plain;
		}
#endif
		COLOR = vec4(light_sum * wetness * edge_fade(x, s), 1.0);
	}
}
