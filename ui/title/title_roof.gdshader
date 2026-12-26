shader_type canvas_item;
// 主選單前景的屋頂（NE-674）：受光的邊跟著天光走，天線尖端在風裡晃，探照燈掃到哪、哪裡就亮。
uniform float day = 1.0;
uniform float clock = 0.0;
uniform float wind = 1.0;
uniform vec4 poles[8]; // 每根天線：左、右、頂、底（圖上的比例）
uniform vec3 beam = vec3(0.0, 0.05, 0.0); // 探照燈：中心、半寬（圖上的比例）、亮度

varying vec4 shade_in; // 節點的 modulate；fragment 的 COLOR 已經乘過貼圖，不能再乘一次

void vertex() {
	shade_in = COLOR;
}

void fragment() {
	vec2 at = UV;
	for (int i = 0; i < 8; i++) {
		vec4 pole = poles[i];
		if (at.x > pole.x && at.x < pole.y && at.y > pole.z && at.y < pole.w) {
			float up = (pole.w - at.y) / (pole.w - pole.z);
			float way = sin(clock * (1.3 + float(i) * 0.23) + float(i) * 2.1) + 0.45 * sin(clock * 3.7 + float(i));
			at.x += way * up * up * 0.0011 * wind;
		}
	}
	vec4 paint = texture(TEXTURE, at);
	float bright = max(paint.r, max(paint.g, paint.b));
	float lit = smoothstep(0.05, 0.2, bright);
	vec3 color = mix(paint.rgb, paint.rgb * mix(vec3(0.16, 0.24, 0.27), vec3(1.0), clamp(day, 0.0, 1.0)), lit);
	float spot = beam.z * exp(-pow((UV.x - beam.x) / beam.y, 2.0));
	color += (paint.rgb * 0.9 + vec3(0.02, 0.024, 0.022)) * spot * lit;
	COLOR = vec4(color, paint.a) * shade_in;
}
