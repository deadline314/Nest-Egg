// part_sway.gdshader（受光）、part_sway_emissive.gdshader（自發光）、part_sway_add.gdshader（加法）共用的位移與閃爍。
uniform vec4 parts[16];         // 會擺的範圍，UV：x, y, 寬, 高
uniform int part_count = 0;
uniform vec4 flickers[8];       // 會閃的霓虹，UV：x, y, 寬, 高
uniform int flicker_count = 0;
uniform float amplitude = 1.2;  // 下緣的位移（世界像素）
uniform float world_width = 64.0; // 這張圖在世界裡多寬（把像素換成 UV）
uniform float speed = 1.5;
uniform float motion = 1.0;     // 減少動態 0：不吹風、不閃（被碰到的位移由 SwayKick 自己停）
instance uniform float kick = 0.0;

vec2 part_sway_uv(vec2 uv, float time) {
	for (int i = 0; i < part_count; i++) {
		vec4 r = parts[i];
		if (uv.x < r.x || uv.x > r.x + r.z || uv.y < r.y || uv.y > r.y + r.w) {
			continue;
		}
		vec2 local = (uv - r.xy) / r.zw;
		float edge = smoothstep(0.0, 0.2, local.x) * (1.0 - smoothstep(0.8, 1.0, local.x)) * (1.0 - smoothstep(0.9, 1.0, local.y));
		// 寬的布（雨棚垂邊）沿著寬度有波，不會整片一起平移；窄的（燈泡、抹布）幾乎是一整塊。
		float wave = time * motion * speed + float(i) * 1.7 + local.x * r.z * world_width * 0.16;
		float push = amplitude * motion * (sin(wave) * 0.7 + sin(wave * 2.3 + 1.0) * 0.3) + kick;
		uv.x -= push * local.y * sqrt(local.y) * edge / max(world_width, 1.0);
		return uv;
	}
	return uv;
}

// 霓虹：平常幾乎不動（微微的電流起伏），偶爾一小段接觸不良、快速暗幾下；每一塊自己的時間，不會一起閃。
float part_flicker(vec2 uv, float time) {
	for (int i = 0; i < flicker_count; i++) {
		vec4 r = flickers[i];
		vec2 local = (uv - r.xy) / r.zw;
		if (local.x < 0.0 || local.x > 1.0 || local.y < 0.0 || local.y > 1.0) {
			continue;
		}
		float s = float(i) * 5.37 + 1.0;
		float inside = smoothstep(0.0, 0.08, local.x) * (1.0 - smoothstep(0.92, 1.0, local.x)) * smoothstep(0.0, 0.08, local.y) * (1.0 - smoothstep(0.92, 1.0, local.y));
		float burst = step(0.78, fract(sin(floor(time * 0.4 + s) * 91.7 + s) * 4375.3));
		float dip = burst * step(0.55, fract(sin(floor(time * 6.0) * 12.9 + s * 37.0) * 43758.5)) * 0.4;
		return 1.0 - motion * inside * (dip + 0.05 * (0.5 + 0.5 * sin(time * 2.1 + s)));
	}
	return 1.0;
}
