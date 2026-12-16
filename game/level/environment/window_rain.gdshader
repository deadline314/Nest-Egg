shader_type canvas_item;
// 窗玻璃上的雨（BG-108）：一張蓋在玻璃範圍上的四邊形，畫四樣東西（由下而上疊）：
//   閃電照亮的窗外天空（只有從室內往外看的窗）、窗外斜斜落下的雨絲（同上）、貼在玻璃上的水珠、往下流的水痕。
// 圖樣用世界座標算，所以每一扇窗都不一樣、跟著窗移動；時鐘由天氣傳進來（暫停時停住、修前修後可以固定在同一刻）。
// 每扇窗自己的值用實例參數（擺設會被染色，頂點顏色不可靠）：玻璃大小、從室內往外看、有沒有玻璃。
// 貼圖是窗戶擺設本身畫好的玻璃（過場舞台上畫的窗是白色）：從室內往外看時，窗外的東西只畫在灰、灰藍的玻璃上，
// 窗台上的盆栽這類有顏色的東西留在前面；閃電把畫上的天空照亮，而不是蓋一層白。

uniform float rain = 0.0;
uniform float wind = 0.0;
uniform float clock = 0.0;
// 減少動態時變慢（1＝正常）。
uniform float motion = 1.0;
uniform float flash = 0.0;
uniform vec3 rain_color : source_color = vec3(0.72, 0.80, 0.90);
uniform vec3 flash_color : source_color = vec3(0.80, 0.86, 1.0);
uniform float streak_alpha = 0.3;
uniform float drop_alpha = 0.42;
uniform float trail_alpha = 0.36;
uniform float flash_alpha = 0.55;
// 貼圖是畫好的窗（關卡的窗戶擺設）；過場舞台上的窗沒有貼圖，整片當玻璃。
uniform bool reads_glass = true;

varying vec2 world;
// 玻璃的大小（像素，節點座標）。
instance uniform vec2 glass_size = vec2(32.0, 32.0);
// 從室內往外看（1）或從外面看（0）。
instance uniform float inside = 1.0;
// 有玻璃（1）；通風窗的葉片之間沒有玻璃（0）：只有窗外的雨與閃電。
instance uniform float has_glass = 1.0;
varying vec2 local;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec4 over(vec4 below, vec3 color, float alpha) {
	float a = alpha + below.a * (1.0 - alpha);
	vec3 rgb = (color * alpha + below.rgb * below.a * (1.0 - alpha)) / max(a, 1e-5);
	return vec4(rgb, a);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	local = VERTEX / max(glass_size, vec2(1.0));
}

void fragment() {
	float wet = clamp(rain, 0.0, 1.0);
	vec4 painted = texture(TEXTURE, UV);
	// 玻璃與窗框（灰、灰藍）＝1；藍色比紅、綠少的東西（盆栽、木頭、窗簾）＝0。從外面看的窗不分，水都在最前面。
	// 窗框亮面（接近白、不偏藍）也是窗前的東西，不畫窗外的雨；通風窗葉片之間亮藍的天空不算。
	float frame = smoothstep(0.82, 0.9, max(painted.r, max(painted.g, painted.b))) * (1.0 - smoothstep(0.08, 0.16, painted.b - painted.r));
	float glass = reads_glass ? mix(1.0, smoothstep(-0.04, 0.0, painted.b - max(painted.r, painted.g)) * (1.0 - frame) * painted.a, inside) : 1.0;
	// 閃電：把畫上的窗外照亮（亮的天空更亮、暗的窗框仍是暗的），上面亮一點，不超過 0.92 以免泛光。
	float lit = clamp(flash, 0.0, 1.0);
	vec4 acc = vec4(min(painted.rgb * (1.0 + 1.4 * lit) + flash_color * 0.12 * lit, vec3(0.92)), 0.0);
	acc.a = lit * flash_alpha * inside * glass * (1.15 - 0.35 * local.y);
	if (wet > 0.0) {
		// 窗外的雨絲：細、淡、跟風斜。
		vec2 p = world;
		p.x -= p.y * wind * 0.8;
		float column = floor(p.x / 3.0);
		float shown = step(hash(vec2(column, 3.1)), 0.25 + wet * 0.6);
		float speed = 170.0 + hash(vec2(column, 5.7)) * 90.0;
		float f = fract((p.y - clock * motion * speed) / 26.0 + hash(vec2(column, 9.2)));
		float across = 1.0 - smoothstep(0.06, 0.2, abs(fract(p.x / 3.0) - 0.5));
		float streak = shown * across * step(f, 0.32) * (f / 0.32);
		acc = over(acc, rain_color, streak * streak_alpha * inside * glass);
		// 水珠：5 像素一格，一部分格子有一顆，慢慢出現、一陣子後被流下的水帶走。
		vec2 cell = floor(world / 5.0);
		float has_drop = step(hash(cell), wet * 0.55);
		float life = fract(clock * motion * 0.07 + hash(cell + 11.3));
		float alive = smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.85, 0.9, life));
		vec2 center = (cell + 0.25 + 0.5 * vec2(hash(cell + 1.3), hash(cell + 2.7))) * 5.0;
		float radius = 0.7 + 1.1 * hash(cell + 4.1);
		vec2 d = world - center;
		float body = 1.0 - smoothstep(radius - 0.4, radius + 0.35, length(d));
		float glint = 1.0 - smoothstep(0.0, radius * 0.55, length(d + vec2(radius * 0.35)));
		float drop = has_drop * alive * body;
		acc = over(acc, mix(rain_color * 0.55, vec3(1.0), glint), drop * drop_alpha * (0.6 + 0.4 * glint) * glass * has_glass);
		// 水痕：7 像素一欄，一部分欄有一道往下流的水，頭最亮、後面拖一段漸淡，左右微微彎。
		float lane = floor(world.x / 7.0);
		float runs = step(hash(vec2(lane, 17.0)), wet * 0.4);
		float wobble = sin(world.y * 0.15 + hash(vec2(lane, 2.0)) * 6.28) * 1.1;
		float x = (lane + 0.3 + 0.4 * hash(vec2(lane, 8.0))) * 7.0 + wobble;
		float line = 1.0 - smoothstep(0.35, 0.9, abs(world.x - x));
		float v = 18.0 + hash(vec2(lane, 4.0)) * 26.0;
		float behind = fract((clock * motion * v - world.y) / 110.0 + hash(vec2(lane, 6.0)));
		float trail = runs * line * (1.0 - smoothstep(0.0, 0.45, behind)) * step(0.0, behind);
		acc = over(acc, mix(rain_color, vec3(1.0), 0.35), trail * trail_alpha * glass * has_glass);
	}
	// 玻璃邊緣淡出，不留一條硬邊。
	float edge = smoothstep(0.0, 0.03, local.x) * smoothstep(0.0, 0.03, 1.0 - local.x) * smoothstep(0.0, 0.03, local.y) * smoothstep(0.0, 0.03, 1.0 - local.y);
	COLOR = vec4(acc.rgb, acc.a * edge);
}
