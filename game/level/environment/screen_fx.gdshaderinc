// 螢幕（電視、看板）：打壞的那一台變暗，被打到或訊號不良時花掉一下。本體（screen.gdshader）與發光層（glow_scan.gdshader）共用。
// 一件擺設最多八台螢幕；沒有寫螢幕範圍的，整張發光層照舊只有掃描線。
uniform vec4 screens[8];                    // 每一台的範圍，UV：x, y, 寬, 高
uniform int screen_count = 0;
instance uniform int dead_screens = 0;      // 打壞的，第幾台就是第幾個位元
instance uniform vec2 glitch = vec2(-1.0, 0.0); // 第幾台、多花（0～1；負的＝整台黑掉）

int screen_at(vec2 uv) {
	for (int i = 0; i < screen_count; i++) {
		vec4 r = screens[i];
		if (uv.x >= r.x && uv.x <= r.x + r.z && uv.y >= r.y && uv.y <= r.y + r.w) {
			return i;
		}
	}
	return -1;
}

float screen_hash(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

// 花掉的時候畫面一條一條左右錯開。
vec2 screen_tear(vec2 uv, int screen, float time) {
	if (screen < 0 || screen != int(glitch.x) || glitch.y <= 0.0) {
		return uv;
	}
	vec4 r = screens[screen];
	float row = floor((uv.y - r.y) / r.w * 9.0);
	float roll = screen_hash(vec2(row, floor(time * 18.0)));
	uv.x += step(0.5, roll) * (roll - 0.75) * 1.2 * r.z * glitch.y;
	uv.y = r.y + mod(uv.y - r.y + 0.25 * r.w * glitch.y * step(0.8, screen_hash(vec2(3.0, floor(time * 9.0)))), r.w);
	uv.x = clamp(uv.x, r.x, r.x + r.z);
	return uv;
}

// 雜訊與熄滅：乘在顏色上，不會比原本的畫面亮。
float screen_level(vec2 uv, int screen, float time) {
	if (screen < 0) {
		return 1.0;
	}
	if ((dead_screens >> screen & 1) == 1) {
		return 0.0;
	}
	if (screen != int(glitch.x) || glitch.y == 0.0) {
		return 1.0;
	}
	if (glitch.y < 0.0) {
		return 0.0;
	}
	vec4 r = screens[screen];
	vec2 cell = floor((uv - r.xy) / r.zw * vec2(26.0, 18.0));
	return mix(1.0, 0.25 + 0.75 * screen_hash(cell + floor(time * 20.0)), glitch.y);
}
