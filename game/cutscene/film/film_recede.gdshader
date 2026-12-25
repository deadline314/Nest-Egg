shader_type canvas_item;
render_mode unshaded;
// 從車尾看出去往後退的街（ST-99 第二部）：把一張有透視的街當成兩面牆和一條路，照深度往消失點推，走完一段再從頭接。

uniform vec2 vanish = vec2(341.0, 314.0);   // 消失點（貼圖像素）
uniform float travel = 0.0;                 // 開了多遠（深度的單位是 1／貼圖像素）
uniform float smear = 0.0002;               // 一格裡動多少，近的地方才會糊
uniform vec3 tint = vec3(1.0);

const float NEAREST = 0.00440;              // 圖裡用得到的最近的地方
const float SPAN = 0.0048;                  // 一段街有多深
const int TAPS = 4;

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 from = UV * size - vanish;
	// 離消失點多遠：牆看左右，路看下面，天空看上面。
	float seen = max(max(abs(from.x), from.y / 0.46), max(-from.y / 3.0, 1.0));
	vec3 moving = vec3(0.0);
	for (int i = 0; i < TAPS; i++) {
		float along = fract((1.0 / seen - travel - smear * float(i) - NEAREST) / SPAN);
		vec2 first = vanish + from / (seen * (NEAREST + along * SPAN));
		vec2 again = vanish + from / (seen * (NEAREST + (along - 1.0) * SPAN));
		vec3 c = texture(TEXTURE, clamp(first / size, vec2(0.002), vec2(0.998))).rgb;
		moving += mix(c, texture(TEXTURE, clamp(again / size, vec2(0.002), vec2(0.998))).rgb, smoothstep(0.86, 1.0, along));
	}
	// 很遠的樓看不出在動。
	COLOR = vec4(mix(texture(TEXTURE, UV).rgb, moving / float(TAPS), smoothstep(26.0, 62.0, seen)) * tint, 1.0);
}
