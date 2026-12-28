shader_type canvas_item;
render_mode unshaded, blend_add;
// 低低的太陽從左上方照過來（NE-708）：朝太陽那一側的外緣一道亮邊，往右很快暗下去；不在光裡的那一側什麼都不加。
uniform vec3 sun : source_color = vec3(1.0, 0.62, 0.34);
uniform float width = 5.0;
// 整片天空的亮：背光的那一面也看得到漆面和玻璃。
uniform vec3 sky = vec3(0.55, 0.5, 0.36);

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float open_side = 1.0 - texture(TEXTURE, UV - vec2(width, 0.0) * TEXTURE_PIXEL_SIZE).a;
	float open_top = 1.0 - texture(TEXTURE, UV - vec2(0.0, width) * TEXTURE_PIXEL_SIZE).a;
	float wash = smoothstep(0.62, 0.0, UV.x);
	float lum = dot(art.rgb, vec3(0.3, 0.6, 0.1));
	COLOR = vec4(sun * (max(open_side, open_top * 0.7) * 0.6 + wash * (0.05 + lum * 0.55)) + art.rgb * sky, art.a);
}
