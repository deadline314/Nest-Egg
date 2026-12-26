shader_type canvas_item;
render_mode unshaded;
// 站在水裡的一組人（CanvasGroup 用）：水面跟著身體繞一道弧、輕輕起伏，水面以下的部分晃動、變暗、很快看不見。

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float line = 0.5;                    // 水面在畫面的哪裡（0～1）
uniform float middle = 0.5;                  // 身體中間在畫面的哪裡（0～1）
uniform float half_width = 0.05;             // 身體在水面那一圈的半寬（0～1）
uniform float bowl = 0.01;                   // 身體前面的水面比兩側低多少（0～1）
uniform float depth = 0.05;                  // 往下多深就看不見（0～1）
uniform float clock = 0.0;
uniform vec3 murk : source_color = vec3(0.30, 0.44, 0.60);

void fragment() {
	float across = (SCREEN_UV.x - middle) / half_width;
	float surface = line + bowl * sqrt(max(0.0, 1.0 - across * across)) + 0.0014 * sin(across * 6.9 + clock * 3.1) + 0.001 * sin(across * 15.7 - clock * 4.3);
	float under = SCREEN_UV.y - surface;
	float below = smoothstep(0.0, 0.0016, under);
	float sway = below * (0.0022 * sin(SCREEN_UV.y * 420.0 - clock * 5.0) + 0.0016 * sin(SCREEN_UV.y * 210.0 + clock * 3.3));
	vec4 c = textureLod(screen_texture, SCREEN_UV + vec2(sway, 0.0), 0.0);
	c.rgb = c.a > 0.0001 ? c.rgb / c.a : vec3(0.0);
	c.rgb *= mix(vec3(1.0), murk, below);
	c.a *= mix(1.0, 0.62 * smoothstep(depth, 0.0, under), below);
	COLOR = c * COLOR;
}
