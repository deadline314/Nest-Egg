shader_type canvas_item;
// 角色專用的受光（NE-213）：每一盞光對角色的貢獻有柔和上限，而且不跟著補光倍率放大。
// 為什麼：環境很暗時，角色零件的 modulate 會乘上補光倍率（最高 4 倍）讓角色看得見；預設的受光公式是「零件顏色 × 光」，
// 光也被同一個倍率放大，白色頭髮在燈下就變成 HDR 的數倍亮度，被泛光暈成一大團白。
// 這裡把光的貢獻除回補光倍率（補光只用在環境光），再把單盞光的亮度用 tanh 壓在 light_cap 以內（亮度小的時候幾乎不變）。
#include "res://art/shaders/character_light_response.gdshaderinc"

// 區域擺動（NE-257）：頭髮、衣襬烤在整張零件圖裡的角色，不重切零件，讓圖上的一個區域繞著根部跟彈簧彎。
// sway_x = 根部與末端（貼圖像素），sway_x_shape = (區域半寬, 目前角度)。半寬為 0 時完全不動，走引擎原本的取樣。
// 角度很小（上限約 0.3 弧度），所以用「輸出像素往回找來源像素」的近似；四邊各加 SWAY_PAD 像素，彎出去的部分才不會被零件圖的邊界切掉。
instance uniform vec4 sway_a = vec4(0.0);
instance uniform vec2 sway_a_shape = vec2(0.0);
instance uniform vec4 sway_b = vec4(0.0);
instance uniform vec2 sway_b_shape = vec2(0.0);
// Sprite quads need a border; weighted meshes retain their authored topology and UVs.
instance uniform float sway_padding = 24.0;
// 每個區域是否只彎根部到末端這一段（1＝超過末端逐漸回到不動；0＝末端之後整片跟著轉，衣襬、頭髮用）。
instance uniform vec2 sway_bounds = vec2(0.0);
// 這一片朝外或朝內轉開時，側面看到的長度（1＝原樣）：以接點為準左右縮短，只改畫面，骨頭與零件的變換不動（NE-627）。
instance uniform float turned_width = 1.0;
// 中彈的地方（NE-658，HitScar 設定）：dent＝貼圖上的位置與往身體裡的方向（像素）。dent_shape.x 是範圍，0＝沒有。
// y 正＝布料：破口半徑，z 是現在凹多少（0～1）；y 負＝護甲：順著方向一道這麼寬的刮痕。
instance uniform vec4 dent = vec4(0.0);
instance uniform vec3 dent_shape = vec3(0.0);
// 受傷無敵的提亮（NE-596）：越暗的地方放大越多倍，最亮的地方維持原樣（分母就是上限），才不會過曝；用乘的才留得住對比，不會灰成一片。0＝不提亮。
uniform float safe_lift = 0.0;
// 命中的那一下（NE-595）：只提亮朝著命中那一側的邊緣，不是整個人塗白。xy＝命中從哪一側來（世界方向），z＝多強；0＝沒有。
uniform vec3 hit_rim = vec3(0.0);
const float RIM_FROM = 0.45;
const float RIM_FULL = 0.85;
// 朝光那一側的窄亮邊（BG-158）：衣服和背後的牆同樣灰、同樣暗的敵人，靠它看得出肩膀和手臂。rgb＝顏色（已除掉環境光），a＝多強；0＝沒有。
// 用零件圖的輪廓算，不用法線貼圖，光影品質「低」也一樣；edge_from＝光從哪來（畫面方向），edge_width＝多寬（世界像素）。
uniform vec4 edge_light = vec4(0.0);
uniform vec2 edge_from = vec2(-0.5, -0.87);
uniform float edge_width = 0.45;
// 哪些零件有亮邊：0＝沒有；1＝朝光的整條邊（頭、上臂）；2＝只有長邊（前臂、手），接在上一節底下的切口不算邊。
instance uniform float edge_part = 0.0;
varying vec2 edge_world;
varying flat vec4 part_axes;
varying vec4 sway_tint;
varying vec2 normal_surface_position;

vec2 sway_source(vec2 p, vec4 seg, vec2 shape, float bounded) {
	if (shape.x <= 0.0) {
		return p;
	}
	vec2 axis = seg.zw - seg.xy;
	float len = max(length(axis), 1.0);
	vec2 dir = axis / len;
	vec2 rel = p - seg.xy;
	float along = dot(rel, dir) / len;
	float weight = smoothstep(0.0, 1.0, along) * (1.0 - smoothstep(shape.x * 0.6, shape.x, abs(dot(rel, vec2(-dir.y, dir.x)))));
	weight *= 1.0 - bounded * smoothstep(1.0, 1.2, along);
	float angle = -shape.y * weight;
	float c = cos(angle);
	float s = sin(angle);
	return seg.xy + vec2(rel.x * c - rel.y * s, rel.x * s + rel.y * c);
}

void vertex() {
	sway_tint = COLOR;
	if (sway_a_shape.x > 0.0 || sway_b_shape.x > 0.0) {
		vec2 corner = step(0.5, UV) * 2.0 - 1.0;
		VERTEX += corner * sway_padding;
		UV += corner * sway_padding * TEXTURE_PIXEL_SIZE;
	}
	normal_surface_position = VERTEX;
	VERTEX.x *= turned_width;
	edge_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	part_axes = vec4(normalize(MODEL_MATRIX[0].xy), normalize(MODEL_MATRIX[1].xy));
}

void fragment() {
	vec2 sampled_normal_uv = UV;
	// NORMAL_MAP is a compile-time shader output: initialize every fragment, including regions with no sway.
	NORMAL_MAP = texture(NORMAL_TEXTURE, UV).rgb;
	if (sway_a_shape.x > 0.0 || sway_b_shape.x > 0.0) {
		vec2 uv = sway_source(sway_source(UV / TEXTURE_PIXEL_SIZE, sway_a, sway_a_shape, sway_bounds.x), sway_b, sway_b_shape, sway_bounds.y) * TEXTURE_PIXEL_SIZE;
		float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
		COLOR = texture(TEXTURE, uv) * sway_tint * vec4(1.0, 1.0, 1.0, inside);
		NORMAL_MAP = texture(NORMAL_TEXTURE, uv).rgb;
		sampled_normal_uv = uv;
	}
	if (dent_shape.x > 0.0) {
		vec2 away = sampled_normal_uv / TEXTURE_PIXEL_SIZE - dent.xy;
		float near = dent_shape.z * exp(-dot(away, away) / (dent_shape.x * dent_shape.x));
		// 往身體裡推：這一點改畫它外側的東西，輪廓就凹進去；凹的地方照不到光。
		sampled_normal_uv -= dent.zw * near * TEXTURE_PIXEL_SIZE;
		COLOR = texture(TEXTURE, sampled_normal_uv) * sway_tint;
		NORMAL_MAP = texture(NORMAL_TEXTURE, sampled_normal_uv).rgb;
		away = sampled_normal_uv / TEXTURE_PIXEL_SIZE - dent.xy;
		if (dent_shape.y < 0.0) {
			vec2 way = normalize(dent.zw + vec2(0.0001, 0.0));
			float along = dot(away, way) / dent_shape.x;
			// 兩頭細中間粗；上緣是翻起來的亮邊，下面是刮掉漆的暗溝。
			float across = dot(away, vec2(-way.y, way.x)) / (-dent_shape.y * max(1.0 - along * along, 0.001)) + 0.45 * sin(along * 11.0 + dent.y) + 0.25 * sin(along * 23.0);
			if (abs(along) < 1.0 && abs(across) < 1.0) {
				COLOR.rgb = across < -0.2 ? COLOR.rgb * 1.5 + 0.1 * COLOR.a : COLOR.rgb * 0.25;
			}
		} else {
			float turn = atan(away.y, away.x);
			float edge = dent_shape.y * (0.8 + 0.25 * sin(turn * 3.0 + dent.x) + 0.15 * sin(turn * 7.0 + dent.y));
			float out_by = length(away) / max(edge, 0.001);
			COLOR.rgb *= (1.0 - 0.5 * max(near, 0.0)) * (out_by < 1.0 ? 0.1 : mix(1.35, 1.0, smoothstep(1.0, 1.5, out_by)));
		}
	}
	float lift = safe_lift;
	if (hit_rim.z > 0.0) {
		vec2 facing = NORMAL_MAP.xy * vec2(2.0, -2.0) - vec2(1.0, -1.0);
		lift += hit_rim.z * smoothstep(RIM_FROM, RIM_FULL, dot(part_axes.xy * facing.x + part_axes.zw * facing.y, hit_rim.xy));
	}
	COLOR.rgb *= max(1.0, (1.0 + lift) / (1.0 + lift * max(COLOR.r, max(COLOR.g, COLOR.b)) / max(fill, 0.0001)));
	if (edge_light.a > 0.0 && edge_part > 0.0) {
		// 往光那一側走 edge_width 個世界像素，那裡已經不在零件上，這一點就是朝光的邊。
		float pixels = edge_width / max(length(dFdx(edge_world)), 0.0001);
		vec2 toward = edge_part > 1.5 ? edge_from - part_axes.zw * dot(edge_from, part_axes.zw) : edge_from;
		vec2 beyond = sampled_normal_uv + (dFdx(sampled_normal_uv) * toward.x + dFdy(sampled_normal_uv) * toward.y) * pixels;
		float covered = texture(TEXTURE, beyond).a * step(0.0, beyond.x) * step(beyond.x, 1.0) * step(0.0, beyond.y) * step(beyond.y, 1.0);
		COLOR.rgb += edge_light.rgb * edge_light.a * (1.0 - covered);
	}
	NORMAL_MAP = character_mesh_normal(NORMAL_MAP, normal_surface_position, sampled_normal_uv);
}

void light() {
	LIGHT = character_light_response(COLOR.rgb, NORMAL, LIGHT_DIRECTION, LIGHT_COLOR, LIGHT_ENERGY);
}
