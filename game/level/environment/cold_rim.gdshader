shader_type canvas_item;
render_mode unshaded, blend_add;
// 搬動中的大東西在暗處留一道冷光（NE-638）：外框、稜線，加一點底色，沒有燈照到也認得出形狀。
uniform vec3 cold : source_color = vec3(0.46, 0.66, 0.86);
uniform vec2 pixels = vec2(185.0, 81.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	vec4 left = texture(TEXTURE, UV - vec2(1.6 / pixels.x, 0.0));
	vec2 inside = min(UV, 1.0 - UV) * pixels;
	float rim = 1.0 - smoothstep(0.7, 1.7, min(inside.x, inside.y));
	rim *= UV.y < 0.5 ? 1.0 : 0.6;
	float ridge = smoothstep(0.015, 0.09, dot(art.rgb - left.rgb, vec3(0.3, 0.6, 0.1)));
	COLOR = vec4(art.rgb * 0.3 + cold * (rim * 0.42 + ridge * 0.14), art.a * strength);
}
