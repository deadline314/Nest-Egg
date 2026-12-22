shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 攻擊預警的發光部分（NE-580）：雷射在灰塵與雨裡零星的光、落在表面與人身上的紅點、槍口充能、面罩變亮。全部敵人共用一個材質，一次畫完。
// 每一塊用 UV.x 的範圍分種類（TelegraphFx 寫入）：0～8000 光束（x＝離槍口的像素，y＝-1～1）、
// 10000 附近是槍口充能、17000 附近是雷射落點、20000 附近是反光（都減掉基準後是 -1～1 的局部座標）。COLOR.rgb 是顏色，COLOR.a 是鎖定的程度 0～1；
// 光束的 COLOR.a 加 2 表示會傷人的高能光束。
// 30000 起是電弧、40000 起是地面、50000 起是火焰：減掉基準後 x＝離起點的像素；COLOR.a 的整數部分是全長（像素），小數是強度。
// 60000 附近是刀光、70000 附近是震波、80000 附近是能量護罩：減掉基準再除以 1000 是 -1～1 的局部座標（放大才不會損失精度）。

const float DOT = 10000.0;
const float SPOT = 17000.0;
const float GLINT = 20000.0;
const float ARC = 30000.0;
const float GROUND = 40000.0;
const float FLAME = 50000.0;
const float SLASH = 60000.0;
const float RING = 70000.0;
const float SHELL = 80000.0;
const float CONE = 90000.0;
const float POOL = 95000.0;
// 光束那一塊的半高（像素），和 TelegraphFx.BEAM_HALF 一致。
const float BEAM_HALF = 6.0;

uniform float detail : hint_range(0.0, 1.0) = 1.0;  // 低畫質 0：不算灰塵，只留光束本身
uniform float flash : hint_range(0.0, 1.0) = 1.0;  // 減少閃爍時調低最亮的部分
uniform float shade : hint_range(0.0, 1.0) = 1.0;  // 塵土與碎石自己不發光：暗的地方跟著暗

varying flat vec4 tint;
varying vec2 world;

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
	world = VERTEX;
}

void fragment() {
	vec3 color = tint.rgb;
	float lock = tint.a;
	vec3 light = vec3(0.0);
	float cover = 0.0;
	if (UV.x < 9000.0) {
		float y = abs(UV.y) * BEAM_HALF;
		float away = 1.0 - 0.45 * smoothstep(0.0, 420.0, UV.x);
		if (lock > 1.5) {
			// 機關的高能光束：碰到就受傷，整條都要看得見。lock 減掉 2 才是強度。
			lock -= 2.0;
			float dust = detail > 0.5 ? noise(vec2((UV.x - TIME * 9.0) * 0.045, UV.y * 0.7)) : 0.6;
			float width = mix(0.5, 0.72, lock);
			float core = exp(-pow(y / width, 2.0)) * mix(smoothstep(0.34, 0.66, dust), 1.0, smoothstep(0.0, 0.5, lock));
			float haze = exp(-y * y * 0.32) * mix(0.1, 0.2, lock) * mix(0.4, 1.0, dust);
			light = (color * (core * mix(0.62, 1.15, lock) + haze) + vec3(1.0, 0.92, 0.86) * core * lock * lock * 0.45 * flash) * away;
			cover = clamp((core * mix(0.35, 0.8, lock) + haze * 0.3) * away, 0.0, 1.0);
		} else {
			// 瞄準雷射在乾淨的空氣裡看不見：只有飄過的灰塵、煙和雨滴穿過它的那一刻亮一下，鎖定以後也不會連成一條線。
			float signed_y = UV.y * BEAM_HALF;
			float id = floor(UV.x / 5.0);
			float t = TIME * 1.4 + hash(vec2(id, 3.0)) * 10.0;
			float seed = hash(vec2(id, floor(t)));
			vec2 at = vec2((fract(UV.x / 5.0) - 0.3 - 0.4 * hash(vec2(id, 5.0))) * 5.0, signed_y - (hash(vec2(id, floor(t) + 7.0)) - 0.5) * 1.4);
			float lit = step(1.0 - mix(0.05, 0.1, lock), seed) * sin(PI * fract(t)) * exp(-dot(at, at) * 3.4) * mix(0.6, 0.95, lock);
			if (detail > 0.5) {
				// 一小團煙飄過光路。
				float smoke = noise(vec2((UV.x - TIME * 8.0) * 0.024, 2.0)) * 0.65 + noise(vec2((UV.x + TIME * 5.0) * 0.1, 9.0)) * 0.35;
				lit += exp(-y * y * 3.2) * smoothstep(0.64, 0.9, smoke) * mix(0.16, 0.24, lock);
				// 雨滴由上往下穿過去。
				float lane = floor(UV.x / 13.0);
				float fall = TIME * 4.0 + hash(vec2(lane, 11.0)) * 20.0;
				vec2 drop = vec2((fract(UV.x / 13.0) - 0.2 - 0.6 * hash(vec2(lane, floor(fall)))) * 13.0, signed_y - mix(-5.0, 5.0, fract(fall)));
				lit += step(0.8, hash(vec2(lane, floor(fall) + 2.0))) * exp(-drop.x * drop.x * 5.0 - drop.y * drop.y * 0.6 - y * y * 0.3) * 0.9;
			}
			light = color * (lit + exp(-y * y * 0.8) * 0.025) * away;
			cover = clamp(lit * 0.4 * away, 0.0, 1.0);
		}
	} else if (UV.x < 15000.0) {
		// 槍口充能：光往裡面聚，越接近開火中間越白；周圍的亮點被吸進去。
		vec2 p = vec2(UV.x - DOT, UV.y);
		float r = length(p);
		float edge = smoothstep(1.0, 0.55, r);
		light = color * (exp(-r * r * 14.0) * 1.2 + exp(-r * r * 3.0) * 0.18) * mix(0.75, 1.15, lock) * edge;
		if (detail > 0.5) {
			float turn = (atan(p.y, p.x) / TAU + 0.5) * 9.0;
			float ray = floor(turn);
			float inward = fract(TIME * 2.4 + hash(vec2(ray, 1.0)));
			float grain = exp(-pow((r - 0.95 * (1.0 - inward)) * 11.0, 2.0) - pow((fract(turn) - 0.5) * r * 9.0, 2.0));
			light += color * grain * inward * lock * 0.9 * edge;
		}
		light += vec3(1.0, 0.93, 0.88) * exp(-r * r * 34.0) * (0.3 + 0.7 * lock * lock) * mix(0.5, 1.0, flash);
		cover = clamp(exp(-r * r * 9.0) * 0.8 * edge, 0.0, 1.0);
	} else if (UV.x < 19000.0) {
		// 雷射落在表面或人身上：中間一小點，周圍是粗糙表面散開的碎亮。這一塊由程式壓扁、貼著表面。
		vec2 p = vec2(UV.x - SPOT, UV.y);
		float r = length(p);
		float speckle = detail > 0.5 ? 0.25 + 1.3 * noise(p * 6.0 + floor(TIME * 14.0) * 1.7) : 0.8;
		float edge = smoothstep(1.0, 0.6, r);
		light = color * (exp(-r * r * 20.0) * 1.5 + exp(-r * r * 3.2) * 0.4 * speckle) * mix(0.8, 1.25, lock) * edge;
		light += vec3(1.0, 0.9, 0.84) * exp(-r * r * 60.0) * (0.35 + 0.65 * lock) * mix(0.5, 1.0, flash);
		cover = clamp(exp(-r * r * 14.0) * 0.8 * edge, 0.0, 1.0);
	} else if (UV.x < 25000.0) {
		// 面罩、鏡頭或刀刃本身亮起來：一小片橢圓的亮面，不拉光芒，輪廓看得清楚。
		vec2 p = vec2(UV.x - GLINT, UV.y);
		float edge = smoothstep(1.0, 0.6, length(p));
		float body = exp(-p.x * p.x * 7.0 - p.y * p.y * 34.0);
		float core = exp(-p.x * p.x * 26.0 - p.y * p.y * 150.0);
		light = (color * body * 0.95 + vec3(1.0, 0.95, 0.9) * core * 0.75 * flash) * lock * edge;
		cover = clamp(body * 0.55 * lock * edge, 0.0, 1.0);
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
		} else if (UV.x > 94000.0) {
			// 燈光照到的那一塊：貼著表面的亮塊，中間亮、往外淡掉。
			p.x = (p.x - POOL) / 1000.0;
			float r = length(p);
			light = color * exp(-r * r * 3.4) * smoothstep(1.0, 0.7, r) * mix(0.55, 0.95, lock);
			cover = 0.0;
		} else if (UV.x > 88000.0) {
			// 搜尋的光錐：中間亮、兩側淡到看不見，沒有邊線；光裡看得到慢慢飄的灰。u 沿著光走 0～1，q 是橫向 -1～1。
			float u = max((UV.x - CONE) / 1000.0, 0.001);
			float q = abs(UV.y) / u;
			float beam = smoothstep(1.0, 0.45, q) * smoothstep(0.0, 0.05, u) * (1.0 - 0.6 * u);
			float dust = 1.0;
			if (detail > 0.5) {
				vec2 at = world * 0.034 + vec2(TIME * 0.12, -TIME * 0.05);
				dust = 0.62 + 0.8 * (noise(at) * 0.6 + noise(at * 2.7 + vec2(-TIME * 0.2, 4.0)) * 0.4);
			}
			light = color * beam * dust * mix(0.24, 0.42, lock);
			cover = beam * mix(0.03, 0.08, lock);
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
				float path = (noise(vec2(x * 0.09, seed)) - 0.5) * 1.1 + (noise(vec2(x * 0.33, seed + 3.0)) - 0.5) * 0.5 + (noise(vec2(x * 1.1, seed + 5.0)) - 0.5) * 0.2;
				// 長的（落雷）另外有大的轉折，不會從天上直直一條下來。
				path += (noise(vec2(x * 0.026, seed + 21.0)) - 0.5) * 1.3 * smoothstep(110.0, 220.0, total);
				path = clamp(path, -0.85, 0.85);
				float d = abs(UV.y - path * pin * (0.75 + 0.25 * fi)) * 13.0;
				float gap = fi < 0.5 ? 1.0 : smoothstep(0.45, 0.6, noise(vec2(x * 0.05, seed + 8.0)));
				// 每一段粗細亮暗都不同：電流擠過去的地方才白熱，其他只剩一絲，看起來才不是一條發光的管子。
				float surge = 0.25 + 1.1 * smoothstep(0.3, 0.75, noise(vec2(x * 0.14 + 3.0, seed + 12.0)));
				glow.a += exp(-d * d * mix(9.0, 3.6, surge * 0.75) / (0.15 + 0.85 * taper)) * taper * gap * surge * (fi < 0.5 ? 1.0 : 0.4);
				glow.r += exp(-d * d * 0.22) * taper * gap * surge * (fi < 0.5 ? 0.2 : 0.07);
			}
			light = (color * (glow.a * 1.1 + glow.r) + vec3(0.9, 0.97, 1.0) * glow.a * 0.55 * flash) * (0.25 + 0.95 * amount);
			cover = clamp(glow.a * 0.5 * amount, 0.0, 1.0);
		} else if (UV.x < 45000.0) {
			// 地面：打擊會落到的範圍先震起來。碎石一跳一跳，薄薄一層灰貼著地面翻滾；兩端的碎石最密、裂縫最亮，範圍一眼看得到。y＝0 在地面、1 在頂。
			float x = UV.x - GROUND;
			float edge_near = min(x, total - x);
			float inside = smoothstep(0.0, 2.0, edge_near);
			float rim = exp(-pow((edge_near - 4.0) * 0.26, 2.0));
			float y = UV.y;
			float roll = TIME * mix(1.2, 3.2, amount);
			// 灰的形狀跟著世界位置走：並排的兩塊不會長得一樣，招式移動時灰留在原地。
			float drift = world.x + (noise(vec2(world.x * 0.2, y * 2.0 - roll)) - 0.5) * 9.0 * (0.3 + y);
			float puff = noise(vec2(drift * 0.12, y * 0.9 - roll * 0.5)) * 0.46 + noise(vec2(drift * 0.34 + y * 1.6, y * 2.6 - roll)) * 0.32;
			puff += detail > 0.5 ? noise(vec2(drift * 0.9 - y * 2.0, y * 5.0 - roll * 1.9)) * 0.22 : 0.11;
			float cloud = smoothstep(0.1, 0.34, puff * mix(0.75, 1.1, amount) - y * 0.95) * step(0.0, y) * smoothstep(0.0, 7.0, edge_near);
			// 碎石：小塊一跳一跳，越接近落下跳得越高越密。
			vec2 cell = vec2(floor(world.x / 6.0), floor(TIME * 4.0 + hash(vec2(floor(world.x / 6.0), 2.0)) * 4.0));
			float up = fract(TIME * 4.0 + hash(vec2(cell.x, 2.0)) * 4.0);
			float stone_y = 4.0 * up * (1.0 - up) * hash(cell) * mix(0.2, 0.8, amount);
			vec2 at = vec2(fract(world.x / 6.0) - 0.3 - 0.4 * hash(cell + 2.0), (y - stone_y - 0.04) * 1.67);
			float size = 0.07 + 0.09 * hash(cell + 7.0);
			float stone = smoothstep(size + 0.04, size - 0.02, abs(at.x) * 0.8 + abs(at.y + at.x * 0.4)) * step(hash(cell + 4.0), mix(0.3, 0.75, amount) + rim * 0.4) * inside;
			// 裂縫透出來的光：斷斷續續貼著地面，兩端最亮；不是一條連續的線。
			float crack = pow(noise(vec2(world.x * 0.23, 1.0)) * 0.75 + rim * 0.3, 2.2) * (0.6 + 0.8 * noise(vec2(world.x * 1.1, 5.0 + TIME * 3.0)));
			float skin = exp(-pow((y - 0.02) * mix(26.0, 15.0, crack), 2.0)) * inside * crack;
			vec3 dust = mix(vec3(0.16, 0.15, 0.145), vec3(0.46, 0.42, 0.38), smoothstep(0.35, 0.75, puff)) * shade * 0.85;
			dust += color * 0.5 * exp(-y * 6.0) * amount * (0.4 + 0.6 * rim);
			float haze = cloud * mix(0.3, 0.55, amount) * (1.0 - 0.5 * y);
			light = dust * haze;
			light = mix(light, mix(vec3(0.16, 0.14, 0.13), vec3(0.72, 0.62, 0.5), step(0.0, at.y)) * shade, stone * 0.9);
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
