shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 攻擊預警的發光部分（NE-580）：雷射瞄準在灰塵與雨裡的光、打在牆上的光點、槍口充能、鏡頭反光。全部敵人共用一個材質，一次畫完。
// 每一塊用 UV.x 的範圍分種類（TelegraphFx 寫入）：0～8000 光束（x＝離槍口的像素，y＝-1～1）、
// 10000 附近是光點、20000 附近是反光（都減掉基準後是 -1～1 的局部座標）。COLOR.rgb 是顏色，COLOR.a 是鎖定的程度 0～1。
// 30000 起是電弧、40000 起是地面、50000 起是火焰：減掉基準後 x＝離起點的像素；COLOR.a 的整數部分是全長（像素），小數是強度。
// 60000 附近是刀光、70000 附近是震波、80000 附近是能量護罩：減掉基準再除以 1000 是 -1～1 的局部座標（放大才不會損失精度）。

const float DOT = 10000.0;
const float GLINT = 20000.0;
const float ARC = 30000.0;
const float GROUND = 40000.0;
const float FLAME = 50000.0;
const float SLASH = 60000.0;
const float RING = 70000.0;
const float SHELL = 80000.0;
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
	} else if (UV.x < 25000.0) {
		// 面罩、鏡頭或刀刃反出來的一道光：橫向長、直向短，中心最亮；不是正十字。
		vec2 p = vec2(UV.x - GLINT, UV.y);
		float r = length(p);
		float edge = smoothstep(1.0, 0.4, r);
		float streak = exp(-abs(p.y) * 26.0) * exp(-abs(p.x) * 2.6);
		float cross_streak = exp(-abs(p.x + p.y * 0.35) * 30.0) * exp(-abs(p.y) * 6.5) * 0.5;
		float body = exp(-r * r * 60.0);
		light = (color * (streak + cross_streak + body * 0.7) + vec3(1.0, 0.95, 0.9) * (body * 0.7 + streak * 0.35) * flash) * lock * edge;
		cover = clamp(body * lock, 0.0, 1.0);
	} else if (UV.x > 58000.0) {
		vec2 p = vec2(UV.x, UV.y);
		if (UV.x < 65000.0) {
			// 刀光：揮過去的刃留下的殘影。刀鋒那一側最亮，往後拖成一絲一絲的亮線；COLOR.a 整數是掃過的角度、小數是還剩多少。
			p.x = (p.x - SLASH) / 1000.0;
			float sweep = radians(max(1.0, floor(tint.a)));
			float left = fract(tint.a);
			float r = length(p);
			float behind = atan(p.y, p.x);
			behind = behind < -0.06 ? behind + TAU : behind;
			float u = behind / sweep;
			float tail = smoothstep(1.0, 0.0, u) * step(-0.05, u) * smoothstep(-0.05, 0.02, u);
			float outer = 0.93 - 0.1 * u * u;
			float inner = mix(0.42, 0.84, clamp(u, 0.0, 1.0));
			float band = smoothstep(outer + 0.03, outer, r) * smoothstep(inner, mix(inner, outer, 0.7), r);
			float strand = detail > 0.5 ? 0.35 + 0.9 * noise(vec2(r * 34.0, behind * 1.3 + 3.0)) : 0.8;
			float edge = exp(-pow((r - outer + 0.02) * 34.0, 2.0)) * tail;
			float smear = band * tail * tail * strand;
			light = (mix(vec3(0.8, 0.86, 0.92), color, 0.55) * smear * 0.6 + mix(vec3(1.0), color, 0.35) * edge * 1.1 * mix(0.6, 1.0, flash)) * left;
			cover = clamp((smear * 0.25 + edge * 0.4) * left, 0.0, 1.0);
		} else if (UV.x < 75000.0) {
			// 震波：空氣被推開的一圈，厚薄不一、斷斷續續，外緣帶一點灰塵；COLOR.a 是還剩多少。
			p.x = (p.x - RING) / 1000.0;
			float r = length(p);
			vec2 around = p / max(r, 0.001);
			float ragged = noise(around * 4.0 + 7.0);
			float line = 0.86 + (ragged - 0.5) * 0.06;
			float front = smoothstep(line + 0.05, line, r) * smoothstep(line - 0.16 - 0.12 * ragged, line, r);
			float grit = detail > 0.5 ? noise(p * 16.0 + around * TIME * 2.0) : 0.6;
			light = (color * front * front * 0.75 * (0.3 + 0.9 * ragged) + vec3(0.5, 0.48, 0.46) * front * grit * 0.3) * lock;
			cover = clamp(front * (0.1 + 0.3 * grit) * lock, 0.0, 1.0);
		} else {
			// 能量護罩：貼著身體的一層薄膜，正面幾乎看不到，邊緣才亮，表面有電流慢慢爬過。
			p.x = (p.x - SHELL) / 1000.0;
			float r = length(p);
			float crawl = noise(vec2(p.x * 5.0 + TIME * 0.7, p.y * 7.0 - TIME * 1.3));
			// 邊緣厚薄不一、會波動，有些地方幾乎斷開，不是一顆完整的蛋。
			float lit = smoothstep(0.25, 0.75, noise(vec2(p.x * 2.2 - TIME * 0.5, p.y * 2.6 + TIME * 0.9)));
			float rim = 0.9 + (crawl - 0.5) * 0.12;
			float film = smoothstep(rim - 0.3, rim, r) * smoothstep(rim + 0.08, rim, r) * (0.12 + 0.88 * lit);
			float vein = smoothstep(0.09, 0.0, abs(crawl - 0.5)) * smoothstep(1.0, 0.8, r) * (0.1 + 0.9 * r * r) * (0.3 + 0.7 * lit);
			light = color * (film * film * (0.45 + 0.5 * crawl) + vein * 0.4 * detail) * lock;
			cover = clamp((film * 0.12 + vein * 0.1) * lock, 0.0, 1.0);
		}
	} else {
		float total = max(1.0, floor(tint.a));
		float amount = fract(tint.a);
		if (UV.x < 35000.0) {
			// 電弧：每秒換 18 次路徑，兩端釘住；越強分岔越多。
			float x = UV.x - ARC;
			float u = clamp(x / total, 0.0, 1.0);
			float ends = min(x, total - x);
			float pin = min(1.0, ends / min(14.0, total * 0.35));
			float taper = smoothstep(0.0, min(5.0, total * 0.3), ends);
			float beat = floor(TIME * 18.0);
			vec4 glow = vec4(0.0);
			for (int i = 0; i < 3; i++) {
				float fi = float(i);
				if (fi > 0.5 && (detail < 0.5 || amount < 0.25 * fi)) {
					break;
				}
				float seed = beat * 1.37 + fi * 11.3 + total;
				float path = (noise(vec2(x * 0.09, seed)) - 0.5) * 1.1 + (noise(vec2(x * 0.33, seed + 3.0)) - 0.5) * 0.5;
				float d = abs(UV.y - path * pin * (0.75 + 0.25 * fi)) * 13.0;
				float gap = fi < 0.5 ? 1.0 : smoothstep(0.45, 0.6, noise(vec2(x * 0.05, seed + 8.0)));
				glow.a += exp(-d * d * 3.2 / (0.15 + 0.85 * taper)) * taper * gap * (fi < 0.5 ? 1.0 : 0.55);
				glow.r += exp(-d * d * 0.18) * taper * gap * (fi < 0.5 ? 0.3 : 0.14);
			}
			light = (color * (glow.a * 1.1 + glow.r) + vec3(0.9, 0.97, 1.0) * glow.a * 0.55 * flash) * (0.25 + 0.95 * amount);
			cover = clamp(glow.a * 0.5 * amount, 0.0, 1.0);
		} else if (UV.x < 45000.0) {
			// 地面：打擊會落到的範圍先震起來。灰塵從裂縫噴起、碎石一跳一跳，兩端噴得最高，範圍一眼看得到。y＝0 在地面、1 在頂。
			float x = UV.x - GROUND;
			float edge_near = min(x, total - x);
			float inside = smoothstep(0.0, 2.0, edge_near);
			float rim = exp(-pow((edge_near - 5.0) * 0.24, 2.0));
			float y = UV.y;
			float jump = TIME * mix(1.6, 4.5, amount);
			// 噴口：地面上幾處裂縫，灰塵從那裡往上湧，中間低。
			float vent = noise(vec2(x * 0.17, 4.0));
			float curl = noise(vec2(x * 0.11 + y * 0.8, y * 1.7 - jump));
			if (detail > 0.5) {
				curl = curl * 0.62 + noise(vec2(x * 0.36 - y, y * 4.2 - jump * 1.7)) * 0.38;
			}
			float height = mix(0.2, 0.52, amount) * (0.35 + 1.25 * vent) + 0.5 * rim * mix(0.45, 1.0, amount);
			float cloud = smoothstep(0.0, 0.5, height * (0.35 + 1.3 * curl) - y) * step(0.0, y) * smoothstep(0.98, 0.6, y) * smoothstep(0.0, 4.0, edge_near);
			// 碎石：小塊一跳一跳，越接近落下跳得越高越密。
			vec2 cell = vec2(floor(x / 6.0), floor(TIME * 4.0 + hash(vec2(floor(x / 6.0), 2.0)) * 4.0));
			float up = fract(TIME * 4.0 + hash(vec2(cell.x, 2.0)) * 4.0);
			float stone_y = 4.0 * up * (1.0 - up) * hash(cell) * mix(0.2, 0.8, amount);
			vec2 at = vec2(fract(x / 6.0) - 0.3 - 0.4 * hash(cell + 2.0), (y - stone_y - 0.04) * 2.7);
			float size = 0.07 + 0.09 * hash(cell + 7.0);
			float stone = smoothstep(size + 0.04, size - 0.02, abs(at.x) * 0.8 + abs(at.y + at.x * 0.4)) * step(hash(cell + 4.0), mix(0.25, 0.8, amount)) * inside;
			// 裂縫透出來的光：斷斷續續貼著地面，兩端最亮；不是一條連續的線。
			float crack = pow(noise(vec2(x * 0.23, 1.0)) * 0.75 + rim * 0.3, 2.2) * (0.6 + 0.8 * noise(vec2(x * 1.1, 5.0 + TIME * 3.0)));
			float skin = exp(-pow((y - 0.02) * mix(26.0, 15.0, crack), 2.0)) * inside * crack;
			vec3 dust = mix(vec3(0.42, 0.38, 0.34), vec3(0.8, 0.7, 0.58), curl) * (0.75 + 0.5 * smoothstep(0.0, 0.8, y));
			dust += color * 0.4 * exp(-y * 5.0) * amount;
			float haze = cloud * mix(0.52, 0.85, amount) * (1.0 - 0.35 * y);
			light = dust * haze * mix(0.8, 1.15, amount);
			light = mix(light, mix(vec3(0.16, 0.14, 0.13), vec3(0.72, 0.62, 0.5), step(0.0, at.y)), stone * 0.9);
			light += color * skin * mix(1.0, 2.6, amount);
			cover = clamp(max(haze, stone * 0.9) + skin * 0.2, 0.0, 1.0);
		} else {
			// 火焰：噴口窄、中段最寬，邊緣被亂流撕成一條條火舌；裡面黃白、外面橘紅、末端帶煙。短的時候是一小簇往前舔的火苗。
			float x = UV.x - FLAME;
			float u = clamp(x / total, 0.0, 1.0);
			float y = abs(UV.y);
			float small = smoothstep(60.0, 22.0, total);
			float flow = TIME * mix(210.0, 70.0, small);
			float sway = (noise(vec2((x - flow) * 0.06, 2.0)) - 0.5) * u * mix(0.35, 0.8, small);
			y = abs(UV.y + sway);
			float n = noise(vec2((x - flow) * mix(0.075, 0.2, small), UV.y * 2.4));
			if (detail > 0.5) {
				n = n * 0.55 + noise(vec2((x - flow * 1.35) * mix(0.2, 0.42, small), UV.y * 5.0 + 3.0)) * 0.45;
			}
			float jet = mix(0.1, 0.74, smoothstep(0.0, 0.55, u)) * (1.0 - smoothstep(0.62, 1.0, u));
			float lick = 0.62 * smoothstep(0.0, 0.16, u) * pow(1.0 - u, 0.9);
			float shape = mix(jet, lick, small);
			float torn = shape + (n - 0.5) * mix(0.2, 1.15, u) - y;
			float body = smoothstep(0.0, 0.2, torn);
			float heat = clamp(torn * 1.9 + (n - 0.45) * 0.9 - u * 0.35 + 0.12, 0.0, 1.0);
			vec3 fire = mix(vec3(0.42, 0.045, 0.01), vec3(1.1, 0.33, 0.04), smoothstep(0.05, 0.42, heat));
			fire = mix(fire, vec3(1.5, 1.05, 0.5), smoothstep(0.5, 0.9, heat));
			// 剛離開噴口的一小段燒得最乾淨，帶一點藍。
			fire = mix(fire, vec3(0.35, 0.5, 1.1), smoothstep(0.12, 0.0, u) * 0.55);
			float smoke = smoothstep(0.55, 1.0, u) * smoothstep(-0.3, 0.1, torn) * (1.0 - body) * (1.0 - small);
			light = fire * body * mix(0.55, 1.0, amount) * mix(0.75, 1.0, flash) + vec3(0.07, 0.06, 0.055) * smoke * 0.5;
			cover = clamp(body * mix(0.8, 0.4, heat) + smoke * 0.4, 0.0, 1.0);
		}
	}
	COLOR = vec4(light, cover);
}
