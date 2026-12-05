shader_type canvas_item;
render_mode unshaded;
// 窗光的生命：一部分窗戶區塊緩慢閃爍（像電壓不穩、有人開關燈），紅色的點是屋頂信標、會規律明滅。
// 用在建築立面與遠中景的自發光層；全部由著色器處理，沒有每影格腳本、沒有額外節點。
// 以世界座標切格決定哪些區塊會閃，所以同一扇窗永遠同一組節奏，換畫面也不會跳。
uniform float cell = 16.0;          // 閃爍區塊的大小（邏輯像素）
uniform float flicker_share = 0.22; // 會閃的區塊比例
uniform float depth = 0.6;          // 閃爍時最暗降到多少（0 = 不閃）
uniform float beacon_rate = 1.1;    // 信標每秒明滅次數
// 有主光的區段（BG-69）：窗光往主光色靠，只留 accent_share 比例的窗戶維持原本的顏色當點綴。預設 0 = 不改色。
uniform vec3 key_tint = vec3(1.0);
uniform float key_mix = 0.0;
uniform float accent_share = 0.12;

varying vec2 world_pos;
// 一整張圖是同一個房間時，畫的人把頂點的不透明度設成 2 + 種子（0~1）：整間一起閃，不照格子切（BG-124）。種子 0 = 不閃（燈真的照到街上的店面）。
varying flat float room;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	room = -1.0;
	if (COLOR.a > 1.5) {
		room = COLOR.a - 2.0;
		COLOR.a = 1.0;
	}
}

void fragment() {
	float h = room < 0.0 ? hash(floor(world_pos / cell)) : room;
	float flicker = step(1.0 - flicker_share, h);
	// 整間房的窗很大，閃得慢、淺一點（像屋裡開著電視），不搶前面的人。
	float speed = room < 0.0 ? 1.2 + h * 5.0 : 1.5;
	float wave = 0.5 + 0.5 * sin(TIME * speed + h * 40.0) * sin(TIME * 0.6 + h * 11.0);
	float level = 1.0 - flicker * depth * (room < 0.0 ? 1.0 : 0.5) * wave;
	// 純紅像素 = 信標
	float beacon = step(0.7, COLOR.r) * (1.0 - step(0.35, COLOR.g)) * (1.0 - step(0.35, COLOR.b));
	float blink = step(0.0, sin(TIME * beacon_rate * 6.2831 + h * 20.0));
	if (key_mix > 0.0 && beacon < 0.5) {
		float accent = step(1.0 - accent_share, hash(floor(world_pos / cell) + vec2(17.0, 3.0)));
		float luma = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
		COLOR.rgb = mix(COLOR.rgb, key_tint * luma * 1.4, key_mix * (1.0 - accent));
	}
	COLOR.rgb *= mix(level, blink, beacon);
	COLOR.a *= mix(1.0, blink, beacon);
}
