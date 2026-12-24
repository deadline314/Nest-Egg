// 擺設融入場景的共用處理（BG-124）：所有擺設的材質都走這一段，不一張一張修圖。
// 1 外框：圖上畫死的白邊、青紫邊換成裡面的顏色再壓暗，每件外框一樣粗，和角色的深色描線一致。
// 2 髒污：站在地上的擺設，底部幾個像素往上漸漸變髒變潮，不是一刀切在地上。
// 3 顏色：特別鮮豔的往這一區的空氣色收一點。
// 只多讀四到五次自己的貼圖，不讀整張畫面。最低畫質把 rim 設成 0：只剩髒污與顏色，不多讀貼圖。
uniform float density = 8.0;        // 一個世界像素有幾個貼圖像素
uniform float rim = 0.0;            // 外框寬（世界像素）；0＝不處理外框
instance uniform float stand_px = 0.0; // 站在地上的擺設：圖有多高（世界像素）；0＝掛著的，沒有髒污。同一種可能有的站有的掛，所以每件各一個
// 打在這件東西上留下的六個痕跡（PropImpact）：xy 是位置（UV），z 是大小（世界像素），0＝沒有；w 是哪一種（見 prop_marks）。
instance uniform vec4 mark_a = vec4(0.0);
instance uniform vec4 mark_b = vec4(0.0);
instance uniform vec4 mark_c = vec4(0.0);
instance uniform vec4 mark_d = vec4(0.0);
instance uniform vec4 mark_e = vec4(0.0);
instance uniform vec4 mark_f = vec4(0.0);
instance uniform float unlit = 0.0; // 1＝燈打壞了：畫成亮著的地方壓暗
uniform vec4 glass = vec4(0.0);     // 哪一塊是玻璃（UV：x, y, 寬, 高）；寬 0＝沒有玻璃
uniform float foot = 1.0;           // 腳底在圖上的 V
uniform vec3 air : source_color = vec3(0.5, 0.55, 0.62); // 這一區空氣的顏色
uniform float settle = 0.0;         // 鮮豔的顏色往空氣色收多少

// 圖往裡面的方向（左、右、上、下四點的透明度）；細線兩邊都是空的時候長度接近 0。
vec2 prop_inward(vec4 sides) {
	return vec2(sides.y - sides.x, sides.w - sides.z);
}

vec3 prop_blend(vec4 color, vec4 sides, vec4 inner, vec2 uv, vec3 tint, float across) {
	vec3 rgb = color.rgb;
	rgb *= 1.0 - 0.94 * unlit * smoothstep(0.45, 0.88, dot(rgb / max(tint, vec3(0.01)), vec3(0.2126, 0.7152, 0.0722))); // 整層染暗的擺設也要看圖原本多亮
	float edge = 1.0 - min(min(sides.x, sides.y), min(sides.z, sides.w));
	if (edge > 0.05) {
		float sure = smoothstep(0.2, 0.7, length(prop_inward(sides))); // 細線找不到裡面，保留原色
		vec3 body = mix(rgb, min(rgb, inner.rgb * tint), sure * inner.a);
		rgb = mix(rgb, body * 0.62, edge);
	}
	float light = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	float vivid = max(max(rgb.r, rgb.g), rgb.b) - min(min(rgb.r, rgb.g), rgb.b);
	rgb = mix(rgb, air / max(dot(air, vec3(0.2126, 0.7152, 0.0722)), 0.01) * light, settle * smoothstep(0.12, 0.6, vivid));
	if (stand_px > 0.0) {
		float above = (foot - uv.y) * stand_px + 1.6 * sin(across * 0.55) + 1.1 * sin(across * 1.37 + 1.0);
		float grime = 1.0 - smoothstep(0.0, 9.0, above);
		rgb = mix(rgb, rgb * vec3(0.36, 0.35, 0.36), grime * 0.75);
	}
	return rgb;
}

const vec3 MARK_DARK = vec3(0.012, 0.012, 0.015);

float mark_noise(vec2 at) {
	vec2 cell = floor(at);
	vec2 f = fract(at);
	f = f * f * (3.0 - 2.0 * f);
	vec4 n = fract(sin(vec4(dot(cell, vec2(12.9898, 78.233)), dot(cell + vec2(1.0, 0.0), vec2(12.9898, 78.233)),
			dot(cell + vec2(0.0, 1.0), vec2(12.9898, 78.233)), dot(cell + vec2(1.0), vec2(12.9898, 78.233)))) * 43758.5453);
	return mix(mix(n.x, n.y, f.x), mix(n.z, n.w, f.x), f.y);
}

// 一條折來折去、越遠越細的縫：along 沿著縫、aside 離縫多遠、reach 多長、wide 起點多粗。
float mark_split(float along, float aside, float reach, float wide, float seed) {
	float bend = (mark_noise(vec2(along * 0.9, seed)) - 0.5) * 0.9 * smoothstep(0.0, 1.2, along);
	float thick = wide * (1.0 - along / reach);
	return step(0.0, along) * step(along, reach) * (1.0 - smoothstep(thick * 0.5, thick + 0.1, abs(aside - bend)));
}

// 木頭的裂痕：大致沿著木紋直走，偶爾跳到旁邊一條纖維，越遠越細。
float wood_crack(float along, float aside, float reach, float wide, float seed) {
	float jump = mark_noise(vec2(along * 0.8, seed)) * 3.0;
	float path = (floor(jump) + smoothstep(0.55, 1.0, fract(jump)) - 1.0) * 0.2 * smoothstep(0.3, 0.9, along);
	float thick = wide * (1.0 - along / reach) * 0.45;
	return step(0.0, along) * step(along, reach) * (1.0 - smoothstep(thick, thick + 0.1, abs(aside - path)));
}

// 斷掉的木纖維從 side 那一頭往洞裡伸多遠（離中心幾個世界像素）：一根一根長短不一，越往尖端越細。
float wood_torn(vec2 at, float side, float half_long, float seed) {
	float row = (at.y + 0.12 * mark_noise(vec2(at.x * 1.3, seed * 17.0))) * 1.9 + seed * 9.0 + side * 0.37;
	float uneven = fract(sin(floor(row) * 12.9898 + side * 4.1 + seed * 7.0) * 43758.5453);
	return half_long * (1.12 - 0.75 * uneven * (1.0 - abs(fract(row) - 0.5) * 2.0));
}

// 木板打穿（NE-662）：兩頭斷成尖刺、上下順著木紋裂開；板子有厚度，裡面看得到後面那片板子，裂痕只沿著木紋走。grain 是木紋的方向。
vec3 prop_wood(vec3 rgb, vec2 from, float size, float seed, float grain) {
	float turn = grain + (fract(seed * 13.7) - 0.5) * 0.08;
	vec2 at = vec2(from.x * cos(turn) + from.y * sin(turn), from.y * cos(turn) - from.x * sin(turn));
	float half_long = size * (0.42 + 0.14 * seed);
	float tall = size * 0.25;
	float side = fract(seed * 7.3) > 0.5 ? 1.0 : -1.0;
	float light = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 raw = vec3(0.40, 0.25, 0.12) * (0.7 + 0.55 * mark_noise(vec2(at.x * 0.9, at.y * 7.0 + seed * 40.0))) * clamp(0.35 + light * 12.0, 0.35, 1.0); // 暗的木頭斷面也暗
	float far = abs(at.x);
	float end = wood_torn(at, at.x > 0.0 ? 1.0 : 2.0, half_long, seed);
	float lip = tall * (1.0 - 0.12 * sign(at.y) * side) * (1.0 - 0.25 * (at.x * at.x) / (half_long * half_long)) + (mark_noise(vec2(at.x * 0.9, seed * 31.0 + 3.0 * sign(at.y))) - 0.5) * 0.34;
	float hole = 1.0 - smoothstep(-0.05, 0.05, max(far - end, abs(at.y) - lip));
	// 兩頭順著木紋掀掉的皮，越往外越尖。
	float row = at.y * 1.7 + seed * 20.0 + 0.3 * mark_noise(vec2(at.x * 0.8, seed * 3.0));
	float strip = fract(sin(floor(row) * 78.233 + sign(at.x) * 3.0 + seed) * 43758.5453);
	float out_by = (far - half_long * 0.8) / (size * (0.18 + 0.62 * strip * strip));
	float peel = (1.0 - smoothstep(0.88 - out_by, 1.12 - out_by, abs(fract(row) - 0.5) * 2.0)) * (1.0 - smoothstep(tall * 1.1, tall * 1.35, abs(at.y))) * step(half_long * 0.5, far) * step(out_by, 1.0);
	rgb = mix(rgb, raw * (0.5 + 0.4 * strip), peel * 0.92);
	for (int i = 0; i < 3; i++) {
		float way = i == 0 ? 1.0 : (i == 1 ? -1.0 : side);
		float reach = size * (i == 0 ? 0.9 + 0.9 * seed : (i == 1 ? 1.7 - 0.8 * seed : 0.7));
		float along = at.x * way - half_long * 0.85;
		float aside = at.y - side * size * (i == 0 ? 0.03 : (i == 1 ? -0.075 : 0.22));
		float wide = i == 2 ? 0.24 : 0.34;
		float key = seed * (13.0 + 18.0 * float(i));
		rgb = mix(rgb, rgb * 1.5 + 0.008, wood_crack(along, aside - 0.2, reach, 0.2, key) * 0.7);
		rgb = mix(rgb, rgb * 0.12, wood_crack(along, aside, reach, wide, key));
	}
	// 洞裡：上緣的影子蓋下來，深處是後面那片板子；下緣看得到板子朝上的那一面。
	float down = clamp((at.y + lip) / (2.0 * lip + 0.01), 0.0, 1.0);
	vec3 inside = vec3(0.075, 0.047, 0.028) * (0.6 + 0.7 * mark_noise(vec2(at.x * 0.7, at.y * 4.0 + 9.0)));
	inside = mix(inside, MARK_DARK * 0.5, 1.0 - smoothstep(0.03, 0.1, abs(at.x * 0.55 + at.y * 0.12 + 0.3 * side)));
	inside *= smoothstep(0.25, 1.0, down) * 0.95 + 0.05;
	float board = 0.3 + 0.22 * mark_noise(vec2(at.x * 1.4, seed * 5.0));
	float ledge = smoothstep(-board - 0.05, -board + 0.05, at.y - lip);
	float spikes = smoothstep(-0.42, -0.3, far - end) * smoothstep(0.2, 0.45, down);
	inside = mix(inside, raw * mix(0.6, 1.0, ledge), max(ledge, spikes));
	inside = mix(inside, raw * 0.12, (1.0 - smoothstep(0.0, 0.09, abs(at.y - lip + board))) * 0.8);
	return mix(rgb, inside, hole);
}

// 打中的地方，照材質。洞本身都只有子彈那麼大（一個世界像素左右），看得出材質的是旁邊的裂痕、掉漆、毛邊；沒有整圈的亮邊。
// from 是離中心幾個世界像素，size 是裂痕或掉漆有多大。
vec3 prop_hole(vec3 rgb, vec2 from, float size, int kind, float seed, float grain) {
	float turn = (fract(seed * 13.7) - 0.5) * 2.4;
	vec2 at = vec2(from.x * cos(turn) + from.y * sin(turn), from.y * cos(turn) - from.x * sin(turn));
	vec2 rough = at * 1.9 + seed * 71.0;
	float jag = mark_noise(rough) - 0.5;
	float side = fract(seed * 7.3) < 0.5 ? -1.0 : 1.0;
	float light = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	if (kind == 1) {
		return prop_wood(rgb, from, size, seed, grain);
	}
	if (kind == 2) { // 鐵：往裡面凹的小點，旁邊掉一塊漆露出灰的底
		float far = length(from);
		float edge = far + (mark_noise(rough * 0.9) - 0.5) * 1.1 - size * 0.58; // 掉漆的邊：小於 0 是露出來的鐵
		float bare = 1.0 - smoothstep(0.0, 0.07, edge);
		rgb = mix(rgb, vec3(0.92, 0.96, 1.0) * (light > 0.045 ? light * 0.4 : light * 2.0 + 0.012), bare); // 淺色的漆底下比較暗，深色的漆底下比較亮
		rgb *= 1.0 - 0.5 * bare * smoothstep(-0.2, -0.1, edge) * step(from.y, 0.0); // 上緣的漆有厚度，壓一條細的影子
		float bowl = 1.0 - smoothstep(0.7, 1.1, far);
		rgb *= 1.0 + bowl * (from.y > 0.0 ? 0.45 : 0.7) * dot(from / max(far, 0.2), vec2(0.35, 0.94));
		return mix(rgb, MARK_DARK, 0.92 * (1.0 - smoothstep(0.42, 0.72, far + jag * 0.3)));
	}
	if (kind == 3) { // 布：小破洞，順著布紋扯開一道短口，掛著兩三根線，周圍有一點皺
		float far = length(at);
		float fold = smoothstep(0.35, 1.0, sin(atan(at.y, at.x) * 3.0 + seed * 40.0 + jag));
		rgb *= 1.0 - 0.28 * fold * smoothstep(0.4, 1.0, far) * (1.0 - smoothstep(1.0, size * 2.8, far));
		float thread = max(mark_split(at.x * side, at.y - 0.3, 1.7, 0.1, seed * 21.0), mark_split(-at.y, at.x + 0.25, 1.4, 0.1, seed * 43.0));
		rgb = mix(rgb, rgb * 0.45, thread);
		float open = length(at * vec2(1.25 - 0.45 * seed, 0.8 + 0.45 * seed)) + jag * 0.75 - size * 0.42;
		open = min(open, abs(at.y + jag * 0.3) - 0.3 * (1.0 - at.x * side / (size * 1.5)) + step(at.x * side, 0.0) * 9.0);
		return mix(rgb, rgb * 0.1, 1.0 - smoothstep(0.0, 0.2, open));
	}
	if (kind == 4) { // 紙箱：撕開的一道口，一側的紙皮往外翻，露出裡層；翻起來的那片在下面留一點陰影
		float along = at.x / size;
		float open = abs(at.y + jag * 0.45) - 0.4 * (1.0 - along * along);
		float high = (1.15 + 0.5 * seed) * max(1.0 - abs(along - 0.25 * side) * 1.25, 0.0);
		float up = at.y * side + jag * 0.5;
		float near = step(0.0, up) * smoothstep(0.0, 0.25, high); // 兩頭收掉，不然會拖出一條長線
		float flap = near * (1.0 - smoothstep(high - 0.1, high + 0.1, up));
		float under = near * (1.0 - smoothstep(high + 0.1, high + 0.55, up));
		rgb *= 1.0 - 0.45 * under;
		rgb = mix(rgb, vec3(0.25, 0.165, 0.095) * (0.8 + 0.35 * step(0.5, fract(at.x * 1.6 + seed))), flap * 0.9);
		rgb = mix(rgb, rgb * 0.45, mark_split(abs(at.x) - size * 0.8, at.y, size * 0.6, 0.16, seed * 23.0));
		return mix(rgb, MARK_DARK + rgb * 0.05, 1.0 - smoothstep(-0.05, 0.15, open));
	}
	if (kind == 5) { // 石頭、水泥：崩掉一小片，斷面比較亮，上緣有陰影，再幾條短裂
		float far = length(from * vec2(0.9, 1.1));
		float spall = 1.0 - smoothstep(0.0, 0.25, far + (mark_noise(rough * 0.7) - 0.5) * 2.2 - size * 0.75);
		rgb = mix(rgb, rgb * (1.28 + 0.5 * clamp(from.y / size, -1.0, 1.0)) + 0.008, spall);
		rgb = mix(rgb, rgb * 0.35, max(mark_split(at.x, at.y, size * 1.5, 0.22, seed * 11.0), mark_split(-at.y * side, at.x, size * 1.2, 0.2, seed * 29.0)));
		return mix(rgb, MARK_DARK, 0.85 * (1.0 - smoothstep(0.4, 0.75, far + jag * 0.5)));
	}
	if (kind == 6) { // 紙：小洞，一邊裂開一小道，裂口邊的紙翹起來
		float tear = mark_split(at.x * side, at.y, size * 1.3, 0.22, seed * 17.0);
		float edge = mark_split(at.x * side - 0.2, at.y - 0.42, size, 0.34, seed * 17.0);
		rgb = mix(rgb, rgb * 0.62, edge * 0.8);
		return mix(rgb, rgb * 0.08, max(tear, 1.0 - smoothstep(0.45, 0.7, length(at) + jag * 0.5)));
	}
	// 沙包：小洞，沙子從下面漏出一道
	float run = (1.0 - smoothstep(0.25, 0.55 + 0.05 * from.y, abs(from.x + jag * 0.5))) * step(0.0, from.y) * (1.0 - smoothstep(size * 2.5, size * 4.5, from.y));
	rgb = mix(rgb, vec3(0.30, 0.23, 0.13) * (0.4 + 1.6 * light), run * 0.75);
	return mix(rgb, MARK_DARK, 1.0 - smoothstep(0.5, 0.8, length(from) + jag * 0.5));
}

// 刀砍的：一道斜的長口，中間深、兩頭淺，下緣露出一點材質本身的顏色。
vec3 prop_cut(vec3 rgb, vec2 from, float size, int kind, float seed) {
	float turn = mix(-1.0, -0.45, seed);
	vec2 at = vec2(from.x * cos(turn) + from.y * sin(turn), from.y * cos(turn) - from.x * sin(turn));
	float reach = 5.0 + size;
	float thick = (kind == 2 ? 0.2 : 0.34) * (1.0 - pow(min(abs(at.x) / reach, 1.0), 2.0));
	float aside = at.y + (mark_noise(vec2(at.x * 0.7, seed * 40.0)) - 0.5) * (kind == 2 ? 0.15 : 0.5);
	float light = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 raw = kind == 1 || kind == 4 ? vec3(0.34, 0.2, 0.1) * (0.35 + 1.6 * light) : mix(rgb, vec3(0.12) * (0.4 + 2.2 * light), 0.7);
	float inside = step(abs(at.x), reach);
	rgb = mix(rgb, raw, inside * 0.8 * (1.0 - smoothstep(thick * 0.8, thick * 1.6 + 0.08, abs(aside - thick))));
	return mix(rgb, MARK_DARK + rgb * 0.08, inside * (1.0 - smoothstep(thick * 0.6, thick + 0.08, abs(aside))));
}

// 玻璃的裂紋：中間一個小洞，幾條長短不一的裂痕往外、旁邊幾段斷掉的弧。
vec3 prop_crack(vec3 rgb, vec2 from, vec4 mark) {
	float dist = length(from);
	if (dist > mark.z) {
		return rgb;
	}
	float seed = mark.x * 37.0 + mark.y * 91.0;
	float line = 0.0;
	for (int i = 0; i < 7; i++) {
		float n = float(i);
		float angle = (n + 0.6 * sin(seed * (n + 1.0))) * 0.898 + seed;
		vec2 dir = vec2(cos(angle), sin(angle));
		float along = dot(from, dir);
		float reach = mark.z * (0.5 + 0.5 * abs(sin(seed + n * 2.4)));
		// 裂痕是一段一段折的，不是彎的；越往外越細。
		float bend = abs(fract(along * 0.21 + n * 0.37 + seed) - 0.5) + 0.5 * abs(fract(along * 0.53 + n * 0.71) - 0.5);
		float off = abs(dot(from, vec2(-dir.y, dir.x)) + 1.1 * (bend - 0.37));
		line = max(line, (1.0 - smoothstep(0.03, 0.2 - 0.1 * clamp(along / mark.z, 0.0, 1.0), off)) * step(0.0, along) * (1.0 - smoothstep(reach * 0.7, reach, along)));
	}
	float turn = atan(from.y, from.x);
	float ring = abs(dist - mark.z * (0.4 + 0.07 * sin(turn * 5.0 + seed)));
	line = max(line, 0.7 * (1.0 - smoothstep(0.03, 0.15, ring)) * step(0.15, sin(turn * 2.0 + seed)));
	rgb = mix(rgb, rgb * 1.4 + vec3(0.2, 0.23, 0.25), line * 0.75);
	return mix(rgb, vec3(0.018, 0.02, 0.026), 1.0 - smoothstep(0.45, 0.65, dist + 0.12 * sin(turn * 5.0 + seed)));
}

bool prop_is_glass(vec2 uv) {
#ifdef SCREENS_ARE_GLASS
	return screen_at(uv) >= 0;
#else
	return glass.z > 0.0 && uv.x >= glass.x && uv.x <= glass.x + glass.z && uv.y >= glass.y && uv.y <= glass.y + glass.w;
#endif
}

// 玻璃上斜斜的一道反光：位置跟著畫面，不跟著玻璃，所以走過去的時候光會滑過去，站著不動就不動。
vec3 prop_sheen(vec3 rgb, vec2 screen) {
	float band = fract(screen.x * 1.6 - screen.y * 0.55);
	float lit = smoothstep(0.03, 0.1, max(max(rgb.r, rgb.g), rgb.b)); // 黑色的框不反光，螢幕的圓角才不會變方
	return rgb + vec3(0.05, 0.06, 0.07) * lit * (smoothstep(0.30, 0.36, band) * (1.0 - smoothstep(0.46, 0.5, band)) + 0.6 * smoothstep(0.53, 0.55, band) * (1.0 - smoothstep(0.57, 0.59, band)));
}

// w：0 玻璃的裂紋、1 木頭、2 鐵、3 布、4 紙箱、5 石頭、6 紙、7 沙包；加 10 是刀砍的（PropImpact.SCARS）；小數是木紋轉了幾圈（−0.25～0.25，0＝橫的）。
vec3 prop_marks(vec3 rgb, vec2 uv, vec2 to_world) {
	vec4 marks[6] = {mark_a, mark_b, mark_c, mark_d, mark_e, mark_f};
	float there = smoothstep(0.004, 0.012, dot(rgb, vec3(0.2126, 0.7152, 0.0722))); // 畫成黑色的縫是空的，翻起來的皮不會浮在上面
	for (int i = 0; i < 6; i++) {
		vec4 mark = marks[i];
		vec2 from = (uv - mark.xy) / to_world;
		if (mark.z <= 0.0 || dot(from, from) > 260.0) {
			continue;
		}
		int kind = int(mark.w + 0.5);
		float seed = fract(mark.x * 37.31 + mark.y * 91.17);
		if (kind == 0) {
			rgb = prop_is_glass(uv) ? prop_crack(rgb, from, mark) : rgb;
		} else if (kind >= 10) {
			rgb = mix(rgb, prop_cut(rgb, from, mark.z, kind - 10, seed), there);
		} else {
			rgb = mix(rgb, prop_hole(rgb, from, mark.z, kind, seed, (mark.w - float(kind)) * 6.2832), there);
		}
	}
	return rgb;
}

// 在 fragment() 裡用。內建的 TEXTURE 不能當參數傳進函式（無畫面模式會報錯），所以取樣寫在巨集裡。
#define PROP_BLEND(at, tint, across) \
	vec4 blend_sides = vec4(1.0); \
	vec4 blend_inner = COLOR; \
	if (rim > 0.0) { \
		vec2 blend_step = TEXTURE_PIXEL_SIZE * density * rim; \
		blend_sides = vec4(texture(TEXTURE, at - vec2(blend_step.x, 0.0)).a, texture(TEXTURE, at + vec2(blend_step.x, 0.0)).a, \
				texture(TEXTURE, at - vec2(0.0, blend_step.y)).a, texture(TEXTURE, at + vec2(0.0, blend_step.y)).a); \
		if (min(min(blend_sides.x, blend_sides.y), min(blend_sides.z, blend_sides.w)) < 0.95) { \
			vec2 blend_dir = prop_inward(blend_sides); \
			blend_inner = texture(TEXTURE, at + blend_dir / max(length(blend_dir), 0.001) * blend_step * 2.0); \
		} \
	} \
	COLOR.rgb = prop_blend(COLOR, blend_sides, blend_inner, at, tint, across); \
	if (prop_is_glass(at)) { \
		COLOR.rgb = prop_sheen(COLOR.rgb, SCREEN_UV); \
	} \
	if (mark_a.z > 0.0) { \
		COLOR.rgb = prop_marks(COLOR.rgb, at, TEXTURE_PIXEL_SIZE * density); \
	}
