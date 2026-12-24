shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 翻滾火團（NE-601）：同一批火團畫好幾層，一層一個門檻，邊緣永遠是俐落的。貼圖的紅是熱度、綠是煙。
// INSTANCE_CUSTOM：第幾張、第幾種、燒掉幾成（0～1）、只剩煙是 1、還在燒的是火有多暗（0～0.9）。
// 熱度不能走 TEXTURE：HDR 2D 會把它當顏色轉換。

uniform sampler2D sheet : filter_linear, repeat_disable;
uniform vec3 tone;
uniform float cut = 0.12;
uniform float age_cut = 0.3;   // 快燒完時門檻推高，從邊緣開始散掉
uniform float opacity = 1.0;
uniform bool smoke = false;

varying flat vec4 puff;

void vertex() {
	puff = INSTANCE_CUSTOM;
	UV = (puff.xy + UV) / vec2(16.0, 6.0);
	if (!smoke && puff.w > 0.95) {
		VERTEX = vec2(0.0);  // 只剩煙的團不畫火
	}
}

void fragment() {
	vec2 heat = texture(sheet, UV).rg;
	bool only_smoke = puff.w > 0.95;
	float value = smoke ? (only_smoke ? max(heat.g, heat.r * 0.8) : heat.g) : heat.r;  // 火熄了，原本燒著的地方也是煙，才不會中空
	// 火越燒越暗：亮的那幾層門檻高，先縮掉。煙不縮，靠最後變淡散掉，才不會剩下一圈一圈的細線。
	float edge = smoke ? cut : cut * (1.0 + 0.55 * puff.z + puff.w) + age_cut * smoothstep(0.7, 1.0, puff.z);
	float soft = fwidth(value) * 0.6 + 0.003;
	float cover = smoothstep(edge - soft, edge + soft, value) * opacity;
	if (smoke && only_smoke) {
		cover *= 1.0 - smoothstep(0.35, 1.0, puff.z);
	}
	COLOR = vec4(tone * cover, cover);
}
