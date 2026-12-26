shader_type canvas_item;
// 低頭看桌面時，後面的店裡糊掉、暗一點；人和雨照常在動。
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 reach = SCREEN_PIXEL_SIZE * 9.0 * amount;
	vec3 scene = vec3(0.0);
	float total = 0.0;
	for (int i = 0; i < 9; i++) {
		vec2 at = vec2(float(i % 3 - 1), float(i / 3 - 1));
		float weight = 1.0 - 0.25 * dot(at, at) * 0.5;
		scene += min(textureLod(screen_tex, SCREEN_UV + at * reach, 2.6 * amount).rgb, vec3(1.0)) * weight;
		total += weight;
	}
	COLOR = vec4(scene / total * mix(1.0, 0.62, amount), 1.0);
}
