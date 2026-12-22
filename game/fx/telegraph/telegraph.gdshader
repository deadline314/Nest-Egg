shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 攻擊預警的發光部分（NE-580）：雷射瞄準在灰塵與雨裡的光、打在牆上的光點、槍口充能、鏡頭反光。全部敵人共用一個材質，一次畫完。
// 每一塊用 UV.x 的範圍分種類（TelegraphFx 寫入）：0～8000 光束（x＝離槍口的像素，y＝-1～1）、
// 10000 附近是光點、20000 附近是反光（都減掉基準後是 -1～1 的局部座標）。COLOR.rgb 是顏色，COLOR.a 是鎖定的程度 0～1。

const float DOT = 10000.0;
const float GLINT = 20000.0;
// 光束那一塊的半高（像素），和 TelegraphFx.BEAM_HALF 一致。
const float BEAM_HALF = 6.0;

uniform float detail : hint_range(0.0, 1.0) = 1.0;  // 低畫質 0：不算灰塵，只留光束本身
uniform float flash : hint_range(0.0, 1.0) = 1.0;  // 減少閃爍時調低最亮的部分

varying flat vec4 tint;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec3 color = tint.rgb;
	float lock = tint.a;
	vec3 light = vec3(0.0);
	float cover = 0.0;
	if (UV.x < 9000.0) {
		float y = abs(UV.y) * BEAM_HALF;
		float drift = TIME * 9.0;
		float dust = 0.62;
		float motes = 0.0;
		if (detail > 0.5) {
			// 看得見的光束其實是被照亮的灰塵：一團濃一團淡，慢慢飄。
			dust = noise(vec2((UV.x - drift) * 0.045, UV.y * 0.7)) * 0.65 + noise(vec2((UV.x + drift * 0.6) * 0.16, UV.y * 1.6 + 7.0)) * 0.35;
			vec2 cell = vec2((UV.x - drift * 1.4) / 7.0, UV.y * 1.5 + 3.0);
			float seed = hash(floor(cell));
			vec2 at = fract(cell) - vec2(0.3 + 0.4 * hash(floor(cell) + 9.1), 0.5);
			motes = step(0.83, seed) * exp(-dot(at * vec2(7.0, 4.0), at * vec2(7.0, 4.0)) * 5.0) * exp(-y * y * 0.12);
		}
		// 追著瞄的時候斷斷續續；鎖定以後整條亮起來、變粗、不再斷。
		float broken = mix(smoothstep(0.34, 0.66, dust), 1.0, smoothstep(0.0, 0.5, lock));
		// 開火前的最後一刻：光束收成極細的一條，亮度集中到兩端，和剛鎖定時分得開。
		float last = smoothstep(0.84, 1.0, lock);
		float width = mix(0.5, 0.72, lock) * mix(1.0, 0.42, last);
		float core = exp(-pow(y / width, 2.0));
		float haze = exp(-y * y * 0.32) * mix(0.1, 0.2, lock) * (1.0 - 0.6 * last) * mix(0.4, 1.0, dust);
		float away = 1.0 - 0.45 * smoothstep(0.0, 420.0, UV.x);
		light = color * (core * broken * mix(0.62, 1.15, lock) + haze + motes * mix(0.8, 1.3, lock)) * away;
		light += vec3(1.0, 0.92, 0.86) * core * lock * lock * 0.45 * flash * away;
		cover = clamp((core * broken * mix(0.35, 0.8, lock) + haze * 0.3) * away, 0.0, 1.0);
	} else if (UV.x < 15000.0) {
		// 雷射打在表面上：中間一點白，周圍是粗糙表面散開的碎亮。
		vec2 p = vec2(UV.x - DOT, UV.y);
		float r = length(p);
		float speckle = detail > 0.5 ? 0.45 + 0.9 * noise(p * 5.0 + floor(TIME * 14.0) * 1.7) : 0.8;
		float edge = smoothstep(1.0, 0.55, r);
		light = color * (exp(-r * r * 12.0) * 1.3 + exp(-r * r * 2.6) * 0.3 * speckle) * mix(0.75, 1.15, lock) * edge;
		light += vec3(1.0, 0.93, 0.88) * exp(-r * r * 34.0) * (0.4 + 0.6 * lock) * mix(0.5, 1.0, flash);
		cover = clamp(exp(-r * r * 9.0) * 0.8 * edge, 0.0, 1.0);
	} else {
		// 面罩、鏡頭或刀刃反出來的一道光：橫向長、直向短，中心最亮；不是正十字。
		vec2 p = vec2(UV.x - GLINT, UV.y);
		float r = length(p);
		float edge = smoothstep(1.0, 0.4, r);
		float streak = exp(-abs(p.y) * 26.0) * exp(-abs(p.x) * 2.6);
		float cross_streak = exp(-abs(p.x + p.y * 0.35) * 30.0) * exp(-abs(p.y) * 6.5) * 0.5;
		float body = exp(-r * r * 60.0);
		light = (color * (streak + cross_streak + body * 0.7) + vec3(1.0, 0.95, 0.9) * (body * 0.7 + streak * 0.35) * flash) * lock * edge;
		cover = clamp(body * lock, 0.0, 1.0);
	}
	COLOR = vec4(light, cover);
}
