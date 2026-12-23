shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 手繪的火（NE-601）：貼圖存的是熱度（0 火外、1 火心），每一層在自己的門檻上切一刀，所以邊緣永遠是俐落的，門檻往上推就從尖端開始燒散。
// COLOR.rgb 是這一層的顏色，COLOR.a 的整數部分減 1 是十分之幾的不透明度，小數是門檻。
// 熱度不能走 TEXTURE：HDR 2D 會把它當顏色轉換。

uniform sampler2D heat : filter_linear, repeat_disable;

varying flat vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float value = texture(heat, UV).r;
	float cut = fract(tint.a);
	float soft = fwidth(value) * 0.6 + 0.002;
	float cover = smoothstep(cut - soft, cut + soft, value) * floor(tint.a) * 0.1;
	COLOR = vec4(tint.rgb * cover, cover);
}
