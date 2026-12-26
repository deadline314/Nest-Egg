shader_type canvas_item;
render_mode blend_add;
// 巡邏艇的探照燈（NE-674）：UV.x 是橫向（0～1）、UV.y 是離燈多遠。
uniform float power = 0.0;

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float soft = pow(max(0.0, 1.0 - across * across), 1.6);
	float far = mix(1.0, 0.25, smoothstep(0.0, 1.0, UV.y));
	COLOR = vec4(vec3(0.72, 0.82, 0.8) * soft * far * power * 0.2, 1.0);
}
