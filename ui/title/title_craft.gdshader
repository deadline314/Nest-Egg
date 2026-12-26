shader_type canvas_item;
// 天上的船（NE-674）：飛進裂縫的巡邏艇要被左邊那片樓擋住，照裂縫的遮罩把它藏在樓後面。
uniform sampler2D masks : filter_linear, repeat_disable;
uniform vec2 view = vec2(640.0, 360.0);
uniform float behind = 0.0; // 1＝裂縫中線以左只在裂縫裡看得到
uniform float middle = 333.0;
uniform float day = 1.0;
varying vec2 at;
varying vec4 shade_in;

void vertex() {
	shade_in = COLOR;
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 paint = texture(TEXTURE, UV) * shade_in;
	float seen = max(texture(masks, at / view).b, step(middle, at.x));
	paint.a *= mix(1.0, seen, behind);
	paint.rgb *= mix(0.8, 1.0, day);
	COLOR = paint;
}
