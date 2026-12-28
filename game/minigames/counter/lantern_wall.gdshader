shader_type canvas_item;
// 燈籠近看背後的磚牆（NE-614 第五章）：紙透出來的光把牆照暖，火焰從底下漏出來，把鐵框的影子放大投在旁邊的牆上。
// 鐵框邊緣銼過的缺口漏光，就是影子下緣一道一道的亮線；轉多少、晃多少、清不清楚由 lantern_counter.gd 給。
uniform sampler2D wall : filter_linear_mipmap, repeat_disable;
uniform vec2 size = vec2(640.0, 480.0);     // 牆的圖鋪多大
uniform float above = 0.0;                  // 上面再接多高（倒過來接，磚縫對得起來）
uniform vec2 lamp = vec2(196.0, 170.0);
uniform vec2 rim = vec2(446.0, 96.0);      // 影子那一圈的中心
uniform vec2 reach = vec2(176.0, 82.0);    // 那一圈多寬、垂多低
uniform float turn = 0.0;
uniform float soft = 0.0;                  // 0 停穩了，1 糊成一片
uniform float flame = 1.0;
uniform float groups = 8.0;
uniform float marks = 5.0;
uniform float gap = 0.088;                 // 兩道之間（弧度）
uniform vec3 warm : source_color = vec3(1.0, 0.7, 0.36);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 at = vec2(UV.x * size.x, UV.y * (size.y + above) - above);
	vec3 brick = texture(wall, abs(at) / size).rgb;
	float away = length((at - lamp) * vec2(1.0, 0.82));
	float paper = exp(-away / 120.0) * 1.5 + exp(-away / 330.0) * 0.42;

	// 鐵框影子的下緣：前面那半圈垂下來的弧線。
	float dx = (at.x - rim.x) / reach.x;
	float inside = 1.0 - smoothstep(0.93, 1.02, abs(dx));
	float theta = asin(clamp(dx, -0.999, 0.999));
	float edge = rim.y + reach.y * sqrt(max(0.0, 1.0 - dx * dx));
	float blur = mix(1.3, 13.0, soft);

	// 每組五道，深淺不一：手銼的。
	float slice = 6.2831853 / groups;
	float around = theta - turn + slice * 0.5;
	float group = mod(floor(around / slice), groups);
	float a = mod(around, slice) - slice * 0.5;
	float half_marks = (marks - 1.0) * 0.5;
	float mark = clamp(floor(a / gap + half_marks + 0.5), 0.0, marks - 1.0);
	float lean = (hash(vec2(group, mark)) - 0.5) * 0.018;
	float below = clamp((edge - at.y) / 20.0, 0.0, 1.0);
	float off = abs(a - (mark - half_marks) * gap - lean * (1.0 - 2.0 * below)) * reach.x * cos(theta);
	float wide = mix(2.3, 6.5, soft) * (1.0 - 0.45 * below);
	float deep = 15.0 + 7.0 * hash(vec2(mark, group + 3.0));
	float cut = (1.0 - smoothstep(wide * mix(0.55, 0.1, soft), wide + blur * 0.3, off)) * (1.0 - smoothstep(deep - blur, deep + blur, edge - at.y)) * mix(1.0, 0.34, soft);

	float under = smoothstep(-blur, blur, at.y - edge);                       // 鐵框底下：直接照到的光
	float band = smoothstep(-46.0 - blur * 1.5, -46.0 + blur * 1.5, at.y - edge); // 鐵框本身：影子
	float spill = exp(-max(0.0, at.y - edge) / 95.0) * (1.0 - smoothstep(0.86, 1.5, abs(dx)));   // 往兩邊慢慢暗下去
	float direct = max(under, cut * band) * spill;
	float shadow = band * (1.0 - under) * (1.0 - cut) * inside;

	vec3 light = vec3(0.24, 0.27, 0.36) + warm * flame * (paper * (1.0 - 0.72 * shadow) + direct * 1.75);
	COLOR = vec4(brick * light, COLOR.a);
}
