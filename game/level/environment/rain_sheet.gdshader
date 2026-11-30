shader_type canvas_item;
render_mode unshaded, blend_mix;
// 雨幕（BG-103）：遠方也在下雨。畫在背景樓群之前、立面之後的一層很淡的斜紋，跟著風傾斜、慢慢往下流。
// 一張蓋住畫面的方塊，紋理全部在這裡算；只在地面線以上（地面以下是剖面，不下雨）。

uniform vec2 origin;          // 這個方塊左上角的世界座標
uniform vec2 size = vec2(640.0, 360.0);
uniform float clock;
uniform float slant = 0.1;    // 水平位移／垂直位移
uniform float alpha = 0.05;
uniform float ground_y = 1.0e9;
uniform vec4 rain_color : source_color = vec4(0.62, 0.72, 0.95, 1.0);

varying vec2 v_world;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	v_world = origin + VERTEX * size;  // 方塊是 1×1 的貼圖放大成畫面大小
}

void fragment() {
	// 斜座標：沿雨的方向走時 x 不變，所以同一條雨絲畫成一條斜線。
	float x = v_world.x - v_world.y * slant;
	float column = floor(x / 3.0);
	float speed = 90.0 + 60.0 * hash(column);
	float offset = hash(column + 17.0) * 400.0;
	float period = 70.0 + 50.0 * hash(column + 31.0);
	float along = fract((v_world.y - clock * speed + offset) / period);
	float streak = smoothstep(0.0, 0.08, along) * (1.0 - smoothstep(0.12, 0.3, along));
	float keep = step(0.55, hash(column + 53.0));  // 不是每一欄都有雨絲
	float thin = 1.0 - abs(fract(x / 3.0) * 2.0 - 1.0);
	float below_ground = 1.0 - smoothstep(ground_y - 40.0, ground_y, v_world.y);
	COLOR = vec4(rain_color.rgb, alpha * streak * keep * smoothstep(0.2, 0.9, thin) * below_ground);
}
