shader_type canvas_item;
render_mode unshaded;
// 貨櫃照著燈亮（BG-166）：貨櫃整塊擋光，引擎的光照不到它自己，所以在這裡算。
// 靠燈的那一側亮、另一側融進牆裡；槍燈照過來也看得到。沒有燈就只剩 dark_level。

const float RIM = 1.5;   // 朝著燈的那條邊多寬（世界像素）
uniform vec2 box_at;
uniform vec2 box_size;
uniform float dark_level = 0.35;
uniform float gain = 1.0;
uniform float most = 2.2;
// 燈：xy 位置、z 照多遠、w 亮度。
uniform vec4 lamp_0;
uniform vec4 lamp_1;
uniform vec3 tint_0 : source_color = vec3(1.0);
uniform vec3 tint_1 : source_color = vec3(1.0);
// 槍燈：同上，再加方向（弧度）與半張角。
uniform vec4 gun;
uniform vec2 gun_aim;
uniform vec3 gun_tint : source_color = vec3(1.0);
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float falloff(vec4 lamp) {
	return lamp.w * pow(max(0.0, 1.0 - distance(at, lamp.xy) / max(lamp.z, 1.0)), 1.5);
}

// 朝著燈的左右兩側與頂端那條稜角多吃一點光。
float rim(vec2 lamp) {
	vec2 low = at - box_at;
	vec2 high = box_at + box_size - at;
	float side = lamp.x < box_at.x + box_size.x * 0.5 ? low.x : high.x;
	float edge = 1.0 - smoothstep(0.0, RIM, side);
	return lamp.y < box_at.y ? max(edge, 1.0 - smoothstep(0.0, RIM, low.y)) : edge;
}

void fragment() {
	vec3 light = tint_0 * falloff(lamp_0) * (1.0 + rim(lamp_0.xy)) + tint_1 * falloff(lamp_1) * (1.0 + rim(lamp_1.xy));
	vec2 away = at - gun.xy;
	float across = abs(mod(atan(away.y, away.x) - gun_aim.x + PI, TAU) - PI);
	light += gun_tint * falloff(gun) * (1.0 - smoothstep(gun_aim.y * 0.5, max(gun_aim.y, 0.01), across));
	COLOR.rgb *= min(vec3(dark_level) + light * gain, vec3(most));
}
