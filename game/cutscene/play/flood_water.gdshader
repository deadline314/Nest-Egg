shader_type canvas_item;
render_mode unshaded;
// 淹水街道的水身（ST-83）：UV.x＝舞台 x，UV.y＝水線往下幾個舞台像素。
// 越靠近水線越看得到腿；水線上面的燈倒映在水裡，越深越糊、越暗。

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float pixels_to_uv = 0.00278;
uniform float clock = 0.0;
uniform vec3 deep : source_color = vec3(0.035, 0.07, 0.095);
uniform vec3 shallow : source_color = vec3(0.09, 0.16, 0.2);

void fragment() {
	float below = UV.y;
	float ripple = sin(below * 0.55 - clock * 2.6 + UV.x * 0.05) + sin(below * 0.21 + clock * 1.7 - UV.x * 0.09);
	vec2 bend = vec2(ripple * (0.4 + below * 0.05) * pixels_to_uv, 0.0);
	vec3 legs = textureLod(screen, SCREEN_UV + bend, 0.0).rgb;
	vec2 up = SCREEN_UV + bend * 1.8 - vec2(0.0, below * 2.0 * pixels_to_uv);
	vec3 lights = textureLod(screen, up, 0.0).rgb * step(0.0, up.y);
	vec3 water = mix(shallow, deep, smoothstep(0.0, 60.0, below));
	float clear = exp(-below / 16.0) * 0.55;
	vec3 color = mix(water, legs * vec3(0.55, 0.75, 0.85), clear);
	color += lights * vec3(0.8, 0.9, 1.0) * 0.4 * exp(-below / 55.0);
	COLOR = vec4(color, 1.0);
}
