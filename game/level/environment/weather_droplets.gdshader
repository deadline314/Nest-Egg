shader_type canvas_item;
render_mode unshaded, blend_mix;
// 天氣自己的水滴（BG-104）：落地水花的小水珠與一圈扁圈、角色肩頭的小水花、棚緣滴下的水滴。
// 每一顆是 MultiMesh 的一個實例，CPU 只在產生時寫一次實例資料，之後的軌跡全部在這裡算。
// INSTANCE_CUSTOM = (起點 x, 起點 y, 開始時間, 種類與大小)；種類與大小 > 0 是水珠（像素大小），< 0 是扁圈（-半徑）。
// COLOR（實例顏色）= (初速 x, 初速 y, 壽命, 亮度)。開始時間在未來的先不顯示（滴水落地的圈）。

uniform float clock;
uniform float gravity = 900.0;
uniform vec4 water_color : source_color = vec4(0.7, 0.82, 1.0, 1.0);

varying vec2 v_uv;
varying float v_alpha;
varying float v_ring;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec4 motion = COLOR;
	float age = clock - seed.z;
	float life = motion.z;
	v_uv = UV;
	v_ring = 0.0;
	v_alpha = 0.0;
	if (age < 0.0 || age > life || life <= 0.0) {
		VERTEX = vec2(-1.0e7);
	} else {
		float t = age / life;
		if (seed.w < 0.0) {
			float radius = -seed.w * mix(0.35, 1.0, t);
			v_ring = 1.0;
			v_alpha = motion.w * (1.0 - t);
			VERTEX = vec2(seed.x, seed.y) + (UV - 0.5) * vec2(radius * 2.0, radius * 0.6);
		} else {
			vec2 velocity = motion.xy + vec2(0.0, gravity * age);
			vec2 at = vec2(seed.x, seed.y) + motion.xy * age + vec2(0.0, 0.5 * gravity * age * age);
			// 水珠沿速度方向拉成短短一截，越快越長（看起來在動）。
			float speed = length(velocity);
			vec2 along = speed > 1.0 ? velocity / speed : vec2(0.0, 1.0);
			vec2 side = vec2(along.y, -along.x);
			float stretch = seed.w + min(speed * 0.012, 5.0);
			// 剛產生的水珠淡入一點點：棚緣剛滴下的水不會整排同時亮起來。
			v_alpha = motion.w * (1.0 - t * t) * smoothstep(0.0, 0.05, age);
			VERTEX = at + along * (UV.y - 0.5) * stretch + side * (UV.x - 0.5) * seed.w;
			// 往上彈的水珠（水花、肩頭）落回起點的高度就沒了，不會穿過走道或身體往下掉。
			if (motion.y < 0.0 && at.y > seed.y + 0.5) {
				VERTEX = vec2(-1.0e7);
			}
		}
	}
}

void fragment() {
	if (v_ring > 0.5) {
		float d = length((v_uv - 0.5) * 2.0);
		float ring = 1.0 - smoothstep(0.0, 0.25, abs(d - 0.8));
		COLOR = vec4(water_color.rgb, v_alpha * ring);
	} else {
		float d = length((v_uv - 0.5) * 2.0);
		COLOR = vec4(water_color.rgb, v_alpha * (1.0 - smoothstep(0.5, 1.0, d)));
	}
}
