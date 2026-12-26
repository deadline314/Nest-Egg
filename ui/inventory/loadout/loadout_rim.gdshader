shader_type canvas_item;
// 選單大圖的邊光（NE-639）：朝 side 那一側的輪廓內緣偏紅、反側偏紫。只看圖自己的輪廓，拆開的切口不會亮。
uniform vec4 lit : source_color = vec4(1.0);
uniform vec4 shaded : source_color = vec4(1.0);
uniform vec2 side = vec2(0.0, -4.0); // 貼圖像素
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float heat : hint_range(0.0, 1.0) = 0.0; // 重鑄時燒紅多少；從中段往兩頭燒
uniform float flash : hint_range(0.0, 1.0) = 0.0; // 敲下去那一下更亮
uniform vec2 heated = vec2(0.0, 1.0); // 圖上從哪到哪會燒（比例）

// 圖的邊緣是一格一格的硬邊，放大到 4K 會看到階梯；取四點平均再收緊，邊就是平的。
// 寫成巨集：把 TEXTURE 傳進函式，編譯時會一直報錯。
#define ALPHA(at, x, y) texture(TEXTURE, (at) + TEXTURE_PIXEL_SIZE * vec2(x, y)).a
#define COVER(at) smoothstep(0.25, 0.75, 0.25 * (ALPHA(at, 1.5, 0.5) + ALPHA(at, -0.5, 1.5) + ALPHA(at, -1.5, -0.5) + ALPHA(at, 0.5, -1.5)))

varying float shown; // 沒選到的部分畫得暗，邊光也跟著暗

void vertex() {
	shown = COLOR.r;
}

void fragment() {
	vec2 step_uv = side * TEXTURE_PIXEL_SIZE;
	float near = 1.0 - COVER(UV + step_uv);
	float far = 1.0 - COVER(UV - step_uv);
	COLOR.rgb = mix(COLOR.rgb, lit.rgb, near * strength * shown);
	COLOR.rgb = mix(COLOR.rgb, shaded.rgb, far * strength * shown * 0.7);
	if (heat > 0.0) {
		float along = (UV.x - heated.x) / max(0.001, heated.y - heated.x);
		float on = smoothstep(0.0, 1.0, heat * 2.2 - abs(along - 0.42) * 1.9) * smoothstep(-0.02, 0.05, along) * smoothstep(1.02, 0.99, along);
		float light = dot(COLOR.rgb, vec3(0.3, 0.6, 0.1));
		// 溫度不均勻：中段最熱、上下緣先涼，原本的刻紋要看得到
		float core = 1.0 - abs(UV.y - 0.5) * 1.7;
		float warm = heat * clamp(0.5 + 0.34 * core + 0.13 * sin(along * 11.0 + 0.7) * sin(along * 27.0) - 0.35 * abs(along - 0.42), 0.0, 1.0) + flash * 0.3;
		vec3 ember = mix(vec3(0.16, 0.008, 0.004), vec3(0.9, 0.15, 0.025), smoothstep(0.15, 0.95, warm));
		ember = mix(ember, vec3(1.0, 0.6, 0.24), smoothstep(0.85, 1.25, warm));
		ember *= mix(0.3, 1.25, smoothstep(0.04, 0.72, light));
		COLOR.rgb = mix(COLOR.rgb, ember, on * 0.95);
	}
	COLOR.a *= COVER(UV);
}
