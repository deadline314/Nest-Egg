// part_sway.gdshader 與 part_sway_emissive.gdshader 共用的位移。
uniform vec4 parts[4];          // UV：x, y, 寬, 高；寬是 0 的不用
uniform float amplitude = 1.2;  // 下緣的位移（世界像素）
uniform float world_width = 64.0; // 這件擺設在世界裡多寬（把像素換成 UV）
uniform float speed = 1.5;
uniform float motion = 1.0;     // 減少動態 0：不吹風（被碰到的位移由 SwayKick 自己停）
instance uniform float kick = 0.0;

vec2 part_sway_uv(vec2 uv, float time) {
	for (int i = 0; i < 4; i++) {
		vec4 r = parts[i];
		if (r.z <= 0.0 || uv.x < r.x || uv.x > r.x + r.z || uv.y < r.y || uv.y > r.y + r.w) {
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
