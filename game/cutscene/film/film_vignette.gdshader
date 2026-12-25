shader_type canvas_item;
render_mode unshaded;
// 低階畫質的動畫只壓暗四角，不讀整個畫面（調色和顆粒在 film_grade）。

void fragment() {
	COLOR = vec4(vec3(0.0), 0.42 * smoothstep(0.30, 0.80, length((UV - vec2(0.5)) * vec2(1.0, 0.82))));
}
