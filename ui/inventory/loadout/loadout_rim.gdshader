shader_type canvas_item;
// 選單大圖的邊光（NE-639）：朝 side 那一側的輪廓內緣偏紅、反側偏紫。只看圖自己的輪廓，拆開的切口不會亮。
uniform vec4 lit : source_color = vec4(1.0);
uniform vec4 shaded : source_color = vec4(1.0);
uniform vec2 side = vec2(0.0, -4.0); // 貼圖像素
uniform float strength : hint_range(0.0, 1.0) = 0.0;

// 圖的邊緣是一格一格的硬邊，放大到 4K 會看到階梯；取四點平均再收緊，邊就是平的。
// 寫成巨集：把 TEXTURE 傳進函式，編譯時會一直報錯。
#define ALPHA(at, x, y) texture(TEXTURE, (at) + TEXTURE_PIXEL_SIZE * vec2(x, y)).a
#define COVER(at) smoothstep(0.25, 0.75, 0.25 * (ALPHA(at, 1.5, 0.5) + ALPHA(at, -0.5, 1.5) + ALPHA(at, -1.5, -0.5) + ALPHA(at, 0.5, -1.5)))

void fragment() {
	vec2 step_uv = side * TEXTURE_PIXEL_SIZE;
	float near = 1.0 - COVER(UV + step_uv);
	float far = 1.0 - COVER(UV - step_uv);
	COLOR.rgb = mix(COLOR.rgb, lit.rgb, near * strength);
	COLOR.rgb = mix(COLOR.rgb, shaded.rgb, far * strength * 0.7);
	COLOR.a *= COVER(UV);
}
