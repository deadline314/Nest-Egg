shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 衝擊波：往外衝的氣浪，圓周上斷斷續續幾段薄薄的亮邊，不是一個完整的圓（NE-580）。畫在一個正方形上，progress 0→1 由中心擴張到邊緣。
// 不讀畫面：下雨的關卡在濕地面那裡就複製過畫面了，這裡讀到的是沒有人物與火的舊畫面，會把爆炸整團蓋掉（NE-579）。
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 0.2) = 0.03;
uniform float thickness : hint_range(0.01, 0.5) = 0.08;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.5, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float r = mix(0.05, 0.95, 1.0 - pow(1.0 - progress, 2.2));
	float fade = 1.0 - progress;
	// 亮的地方沿著圓周厚薄不一、有幾段完全沒有；前緣短、後面拖著淡霧，兩邊都是軟的。
	float angle = atan(p.y, p.x);
	float uneven = 0.5 + 0.24 * sin(angle * 3.0 + 0.7) + 0.16 * sin(angle * 5.0 + 2.1) + 0.1 * sin(angle * 11.0 + 4.0);
	float gap = d - r - (uneven - 0.5) * thickness * 0.6;
	float edge = (gap > 0.0 ? exp(-pow(gap / (thickness * 0.5), 2.0)) : exp(-pow(gap / (thickness * 0.9), 2.0)) * 1.0) * smoothstep(0.35, 0.95, uneven) * fade * fade;
	edge *= (1.0 - smoothstep(0.9, 1.0, d)) * strength * 24.0;
	COLOR = vec4(tint.rgb * edge, edge * 0.25);
}
