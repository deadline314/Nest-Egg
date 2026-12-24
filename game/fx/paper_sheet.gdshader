shader_type canvas_item;
// 會彎的紙（NE-651）：同一批網格一次畫完，每張自己彎、翻、拍動；面朝哪裡就吃哪邊的光。
// INSTANCE_CUSTOM：左右翻、前後翻（弧度）、彎多少（整張紙轉過的弧度）、斜著捲多少。
// 顏色：r＝第幾種 + 8 × 破法（1 左半、2 右半、3 破洞）+ 32 × 會傷人或剛撞上牆 + 破在哪裡的小數；g＝拍動多大；b＝拍到哪裡（0～1）；a＝淡出。
// 一格網格放了兩份、前後順序相反，依紙往哪邊翻挑一份：近的一側後畫，捲起來才不會穿幫。

uniform sampler2D sheets : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 size = vec2(17.0, 11.6875);  // PaperSheets.CELL

varying vec3 facing;
// 會傷人的紙在暗處多亮幾倍（只加在環境光上，照到燈的地方不會更亮）：看得到才躲得掉。
const float SEEN = 2.4;

varying flat float ambient;
varying flat vec4 kind;  // 第幾種、破法、破在哪、淡出

vec3 bent(vec2 at, vec4 pose, float flap, float beat) {
	float s = at.x + pose.w * at.y;
	float k = abs(pose.z) < 0.02 ? 0.02 : pose.z;
	vec3 p = vec3(size.x * (sin(k * s) / k - pose.w * at.y), size.y * at.y, size.x * (1.0 - cos(k * s)) / k);
	p.z += flap * size.x * 0.17 * (0.62 - at.x) * sin(at.x * 7.0 + at.y * 1.6 + beat);  // 波從前緣跑到後緣，越後面越大
	p.xz = vec2(p.x * cos(pose.x) + p.z * sin(pose.x), p.z * cos(pose.x) - p.x * sin(pose.x));
	p.yz = vec2(p.y * cos(pose.y) - p.z * sin(pose.y), p.z * cos(pose.y) + p.y * sin(pose.y));
	return p;
}

void vertex() {
	vec4 pose = INSTANCE_CUSTOM;
	float reversed = step(1.5, UV.x);
	vec2 at = vec2(UV.x - 2.0 * reversed, UV.y) - 0.5;
	float beat = COLOR.b * TAU;
	vec3 p = bent(at, pose, COLOR.g, beat);
	vec3 along = bent(at + vec2(0.01, 0.0), pose, COLOR.g, beat) - p;
	vec3 down = bent(at + vec2(0.0, 0.01), pose, COLOR.g, beat) - p;
	facing = cross(along, down);
	facing.xy = mat2(normalize(MODEL_MATRIX[0].xy), normalize(MODEL_MATRIX[1].xy)) * facing.xy;
	float slope = sin(pose.x) * cos(pose.y);
	VERTEX = reversed == step(0.0, slope) ? p.xy * (1.0 + p.z * 0.012) : vec2(0.0);
	ambient = COLOR.r > 31.5 ? SEEN : 1.0;
	kind = vec4(mod(floor(COLOR.r), 8.0), mod(floor(COLOR.r / 8.0), 4.0), fract(COLOR.r), COLOR.a);
	UV = at + 0.5;
	COLOR = vec4(1.0);
}

float rough(vec2 at) {
	return sin(at.x * 41.0 + at.y * 17.0) * 0.5 + sin(at.y * 63.0 - at.x * 23.0) * 0.3 + sin(at.y * 131.0) * 0.2;
}

void fragment() {
	vec3 n = normalize(facing);
	float back = step(n.z, 0.0);
	n *= 1.0 - 2.0 * back;
	vec4 paper = texture(sheets, vec2(kind.x + clamp(UV.x, 0.01, 0.99), back + clamp(UV.y, 0.01, 0.99)) / vec2(5.0, 2.0));
	float torn = 1.0;
	if (kind.y > 2.5) {
		torn = length((UV - vec2(kind.z, 0.5)) * size) - 2.0 - rough(UV) * 0.7;
	} else if (kind.y > 0.5) {
		torn = (UV.x - kind.z) * size.x + rough(UV * 0.8) * 1.3;
		torn *= kind.y > 1.5 ? 1.0 : -1.0;
	}
	paper.a *= smoothstep(0.0, 0.25, torn);
	paper.rgb *= mix(0.4, 1.0, smoothstep(0.15, 0.7, torn)) * mix(0.7, 1.0, n.z);  // 破口露出暗的纖維；側過去的面少一點天光
	COLOR = vec4(paper.rgb * ambient, paper.a * kind.w);
	NORMAL = normalize(n + vec3(0.0, 0.0, 0.45));  // 紙會透光：背著燈的面暗下去，但不會全黑
}

void light() {
	LIGHT = vec4(COLOR.rgb / ambient * LIGHT_COLOR.rgb * LIGHT_ENERGY * max(0.0, dot(NORMAL, LIGHT_DIRECTION)), LIGHT_COLOR.a);
}
