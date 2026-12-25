shader_type canvas_item;
render_mode unshaded;
// 開場動畫的圖層（ST-89）：小範圍推動、水面晃動、蒸汽飄動、往下掉的放射模糊。沒設的效果不作用。

const int NUDGES = 6;
uniform vec4 nudge_at[NUDGES];      // 中心 xy、半徑 xy（貼圖像素）
uniform vec2 nudge_by[NUDGES];      // 往哪裡推（貼圖像素）
uniform int nudge_count = 0;
uniform float clock = 0.0;
uniform vec2 water = vec2(0.0);     // 水面從哪一列開始、到哪一列晃到最大（貼圖像素；0＝沒有水）
uniform vec2 water_sides = vec2(0.0);   // 水只在這兩欄之間（0＝整個寬度）
uniform float water_sway = 5.0;
uniform vec4 steam = vec4(0.0);     // 蒸汽的中心與半徑（貼圖像素）
uniform float blur = 0.0;           // 放射模糊：離中心多遠就拉多長
uniform bool plain = false;         // 低階畫質：模糊只取一兩點
uniform float soft = 0.0;           // 失焦：糊掉的半徑（貼圖像素）
uniform vec2 blur_centre = vec2(0.5);
uniform vec3 tint = vec3(1.0);
uniform float stripes = 0.0;        // 1＝當倒影用：碎成橫條，越遠越淡
uniform vec4 lit = vec4(0.0);       // 被燈照到的地方：中心與半徑（貼圖像素），越靠近中心越接近 lit_color
uniform vec3 lit_color = vec3(1.0);
uniform vec3 sweep = vec3(0.0);     // 一道橫的光掃過：在哪一列、半寬、多亮
uniform vec3 sweep_color = vec3(1.0);

varying vec4 ink;                    // 節點自己的顏色；fragment 的 COLOR 已經乘過貼圖，不能再乘一次

void vertex() { ink = COLOR; }

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 at = UV * size;
	vec2 from = at;
	for (int i = 0; i < nudge_count; i++) {
		vec2 off = (at - nudge_at[i].xy) / nudge_at[i].zw;
		from -= nudge_by[i] * smoothstep(1.0, 0.0, dot(off, off));
	}
	if (steam.z > 0.0) {
		vec2 off = (at - steam.xy) / steam.zw;
		float inside = smoothstep(1.0, 0.0, dot(off, off));
		if (inside > 0.0) {
			from.x += (noise(vec2(at.x * 0.02, at.y * 0.025 + clock * 1.1)) - 0.5) * 26.0 * inside;
			from.y += (noise(vec2(at.x * 0.03 + 7.0, at.y * 0.02 + clock * 0.8)) - 0.5) * 18.0 * inside;
		}
	}
	float shine = 1.0;
	if (water.y != 0.0) {
		float deep = smoothstep(water.x, water.y, at.y);
		if (water_sides.y > 0.0) deep *= smoothstep(water_sides.x, water_sides.x + 50.0, at.x) * smoothstep(water_sides.y, water_sides.y - 50.0, at.x);
		if (deep > 0.0) {
			float wave = noise(vec2(at.x * 0.006 + clock * 0.35, at.y * 0.11 - clock * 0.9)) + 0.5 * noise(vec2(at.x * 0.021 - clock * 0.5, at.y * 0.23 + clock * 0.7)) - 0.75;
			from.x += wave * water_sway * 4.0 * deep;
			from.y += wave * water_sway * 0.6 * deep;
			shine += wave * 0.55 * deep;
		}
	}
	vec4 c = texture(TEXTURE, from / size);
	if (plain && (blur > 0.001 || soft > 0.0)) {
		vec2 pull = (blur_centre - from / size) * blur;
		float smaller = log2(max(max(soft * 0.8, length(pull * size) * 0.12), 1.0));
		c = 0.5 * (textureLod(TEXTURE, from / size, smaller) + textureLod(TEXTURE, from / size + pull * 0.5, smaller));
	}
	if (blur > 0.001 && !plain) {
		vec2 step_uv = (blur_centre - from / size) * blur / 7.0;
		for (int i = 1; i < 8; i++) {
			c += texture(TEXTURE, from / size + step_uv * float(i));
		}
		c /= 8.0;
	}
	if (soft > 0.0 && !plain) {
		// 讀縮小版的貼圖，取八個點就夠平滑。
		float smaller = max(log2(soft * 0.8), 0.0);
		c = textureLod(TEXTURE, from / size, smaller);
		for (int i = 0; i < 7; i++) {
			float turn = float(i) * 2.39996;
			c += textureLod(TEXTURE, (from + vec2(cos(turn), sin(turn)) * soft * sqrt((float(i) + 0.5) / 7.0)) / size, smaller);
		}
		c /= 8.0;
	}
	vec3 light = tint;
	if (lit.z > 0.0) {
		vec2 off = (at - lit.xy) / lit.zw;
		light = mix(tint, lit_color, smoothstep(1.0, 0.0, dot(off, off)));
	}
	if (sweep.z > 0.0) light = mix(light, sweep_color, sweep.z * smoothstep(sweep.y, sweep.y * 0.35, abs(at.y + at.x * 0.22 - sweep.x)));
	c.rgb *= light * shine;
	if (stripes > 0.0) {
		float cut = noise(vec2(at.x * 0.03 + clock * 0.3, at.y * 0.16 + clock * 1.3)) + 0.4 * noise(vec2(at.x * 0.09, at.y * 0.4 - clock));
		c.a *= mix(1.0, smoothstep(0.45, 0.85, cut), stripes);
	}
	COLOR = c * ink;
}
