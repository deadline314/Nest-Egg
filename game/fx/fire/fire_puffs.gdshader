shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// 翻滾火團（NE-601）：同一批火團畫好幾層，一層一個門檻，邊緣永遠是俐落的。貼圖的紅是熱度、綠是煙。
// 爆炸的火團只在 lump 那一層畫：一團一團疊上去，每團裡側亮、外側暗，才看得出裡外，不會連成一整片。
// INSTANCE_CUSTOM：第幾張、第幾種（6 以上＝爆炸的火團）、燒掉幾成（0～1）、只剩煙是 1、還在燒的是火有多暗（0～0.9）。
// 熱度不能走 TEXTURE：HDR 2D 會把它當顏色轉換。

uniform sampler2D sheet : filter_linear, repeat_disable;
uniform vec3 tone;
uniform float cut = 0.12;
uniform float age_cut = 0.3;   // 快燒完時門檻推高，從邊緣開始散掉
uniform float opacity = 1.0;
uniform bool smoke = false;
uniform bool lump = false;

const vec3 LUMP_TONE[4] = {vec3(0.05, 0.009, 0.008), vec3(0.5, 0.1, 0.03), vec3(0.95, 0.34, 0.075), vec3(1.0, 0.66, 0.24)};
const float LUMP_CUT[4] = {0.13, 0.24, 0.44, 0.76};

varying flat vec4 puff;
varying float outward;  // 裡側 0、外側 1：火團是朝外飛的方向擺的

void vertex() {
	puff = INSTANCE_CUSTOM;
	outward = UV.x;
	UV = (vec2(puff.x, mod(puff.y, 6.0)) + UV) / vec2(16.0, 6.0);
	if (!smoke && (puff.w > 0.95 || lump != (puff.y > 5.5))) {
		VERTEX = vec2(0.0);  // 只剩煙的團不畫火
	}
}

float step_at(float value, float edge, float soft) {
	return smoothstep(edge - soft, edge + soft, value);
}

void fragment() {
	vec2 heat = texture(sheet, UV).rg;
	bool only_smoke = puff.w > 0.95;
	float value = smoke ? (only_smoke ? max(heat.g, heat.r * 0.8) : heat.g) : heat.r;  // 火熄了，原本燒著的地方也是煙，才不會中空
	float fade = age_cut * smoothstep(0.7, 1.0, puff.z);
	if (lump) {
		float cover = step_at(value, LUMP_CUT[0] + age_cut * smoothstep(0.3, 1.0, puff.z), fwidth(value) * 0.6 + 0.003);
		float hot = value * (1.15 - 0.5 * outward - 0.32 * puff.w - 0.2 * puff.z);
		float soft = fwidth(hot) * 0.6 + 0.003;
		vec3 color = LUMP_TONE[0];
		for (int k = 1; k < 4; k++) {
			color = mix(color, LUMP_TONE[k], step_at(hot, LUMP_CUT[k], soft));
		}
		COLOR = vec4(color * cover, cover);
	} else {
		// 火越燒越暗：亮的那幾層門檻高，先縮掉。煙不縮，靠最後變淡散掉，才不會剩下一圈一圈的細線。
		float edge = smoke ? cut : cut * (1.0 + 0.55 * puff.z + puff.w) + fade;
		float cover = step_at(value, edge, fwidth(value) * 0.6 + 0.003) * opacity;
		if (smoke && only_smoke) {
			cover *= 1.0 - smoothstep(0.35, 1.0, puff.z);
		}
		COLOR = vec4(tone * cover, cover);
	}
}
