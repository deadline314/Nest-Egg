// 擺設融入場景的共用處理（BG-124）：所有擺設的材質都走這一段，不一張一張修圖。
// 1 外框：圖上畫死的白邊、青紫邊換成裡面的顏色再壓暗，每件外框一樣粗，和角色的深色描線一致。
// 2 髒污：站在地上的擺設，底部幾個像素往上漸漸變髒變潮，不是一刀切在地上。
// 3 顏色：特別鮮豔的往這一區的空氣色收一點。
// 只多讀四到五次自己的貼圖，不讀整張畫面。最低畫質把 rim 設成 0：只剩髒污與顏色，不多讀貼圖。
uniform float density = 8.0;        // 一個世界像素有幾個貼圖像素
uniform float rim = 0.0;            // 外框寬（世界像素）；0＝不處理外框
instance uniform float stand_px = 0.0; // 站在地上的擺設：圖有多高（世界像素）；0＝掛著的，沒有髒污。同一種可能有的站有的掛，所以每件各一個
instance uniform vec3 bite = vec3(0.0); // 打破的洞（PropImpact）：xy 是位置（UV），z 是半徑（世界像素），0＝沒有
uniform float foot = 1.0;           // 腳底在圖上的 V
uniform vec3 air : source_color = vec3(0.5, 0.55, 0.62); // 這一區空氣的顏色
uniform float settle = 0.0;         // 鮮豔的顏色往空氣色收多少

// 圖往裡面的方向（左、右、上、下四點的透明度）；細線兩邊都是空的時候長度接近 0。
vec2 prop_inward(vec4 sides) {
	return vec2(sides.y - sides.x, sides.w - sides.z);
}

vec3 prop_blend(vec4 color, vec4 sides, vec4 inner, vec2 uv, vec3 tint, float across) {
	vec3 rgb = color.rgb;
	float edge = 1.0 - min(min(sides.x, sides.y), min(sides.z, sides.w));
	if (edge > 0.05) {
		float sure = smoothstep(0.2, 0.7, length(prop_inward(sides))); // 細線找不到裡面，保留原色
		vec3 body = mix(rgb, min(rgb, inner.rgb * tint), sure * inner.a);
		rgb = mix(rgb, body * 0.62, edge);
	}
	float light = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
	float vivid = max(max(rgb.r, rgb.g), rgb.b) - min(min(rgb.r, rgb.g), rgb.b);
	rgb = mix(rgb, air / max(dot(air, vec3(0.2126, 0.7152, 0.0722)), 0.01) * light, settle * smoothstep(0.12, 0.6, vivid));
	if (stand_px > 0.0) {
		float above = (foot - uv.y) * stand_px + 1.6 * sin(across * 0.55) + 1.1 * sin(across * 1.37 + 1.0);
		float grime = 1.0 - smoothstep(0.0, 9.0, above);
		rgb = mix(rgb, rgb * vec3(0.36, 0.35, 0.36), grime * 0.75);
	}
	return rgb;
}

// 打破的洞：參差的邊，裡面是暗的，右下緣有一道露出的斷面。from 是離洞中心幾個世界像素。
vec3 prop_bite(vec3 rgb, vec2 from) {
	float angle = atan(from.y, from.x);
	float edge = bite.z * (1.0 + 0.24 * sin(angle * 5.0 + bite.x * 40.0) + 0.16 * sin(angle * 9.0 + bite.y * 60.0));
	float inside = edge - length(from);
	vec3 broken = rgb * 1.5 + 0.05;
	return mix(rgb, mix(broken, vec3(0.018, 0.02, 0.026), smoothstep(0.5, 0.9, inside + 0.5 * step(from.x + from.y, 0.0))), smoothstep(-0.25, 0.25, inside));
}

// 在 fragment() 裡用。內建的 TEXTURE 不能當參數傳進函式（無畫面模式會報錯），所以取樣寫在巨集裡。
#define PROP_BLEND(at, tint, across) \
	vec4 blend_sides = vec4(1.0); \
	vec4 blend_inner = COLOR; \
	if (rim > 0.0) { \
		vec2 blend_step = TEXTURE_PIXEL_SIZE * density * rim; \
		blend_sides = vec4(texture(TEXTURE, at - vec2(blend_step.x, 0.0)).a, texture(TEXTURE, at + vec2(blend_step.x, 0.0)).a, \
				texture(TEXTURE, at - vec2(0.0, blend_step.y)).a, texture(TEXTURE, at + vec2(0.0, blend_step.y)).a); \
		if (min(min(blend_sides.x, blend_sides.y), min(blend_sides.z, blend_sides.w)) < 0.95) { \
			vec2 blend_dir = prop_inward(blend_sides); \
			blend_inner = texture(TEXTURE, at + blend_dir / max(length(blend_dir), 0.001) * blend_step * 2.0); \
		} \
	} \
	COLOR.rgb = prop_blend(COLOR, blend_sides, blend_inner, at, tint, across); \
	if (bite.z > 0.0) { \
		COLOR.rgb = prop_bite(COLOR.rgb, (at - bite.xy) / (TEXTURE_PIXEL_SIZE * density)); \
	}
