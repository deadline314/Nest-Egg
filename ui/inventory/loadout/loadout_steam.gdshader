shader_type canvas_item;
// 重鑄淬火時從刀身往上冒的蒸氣（NE-655）：兩層雜訊往上飄，越高越散；左右兩端淡掉，看不到方框。
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float clock = 0.0;

void fragment() {
	float rise = 1.0 - UV.y;
	vec2 at = vec2(UV.x * 1.5, UV.y * 0.42);
	float slow = texture(noise, at * 0.6 + vec2(0.02, 0.10) * clock).r;
	float fine = texture(noise, at * 1.3 + vec2((slow - 0.5) * 0.5, 0.24 * clock)).r;
	float thick = smoothstep(0.34 + rise * 0.22, 1.0, slow * 0.6 + fine * 0.5);
	float edge = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.74, UV.x) * smoothstep(1.0, 0.3, rise) * smoothstep(0.0, 0.14, rise);
	COLOR = vec4(mix(vec3(0.8, 0.78, 0.82), vec3(1.0, 0.66, 0.42), smoothstep(0.35, 0.0, rise) * amount * 0.6), thick * edge * amount * 0.8);
}
