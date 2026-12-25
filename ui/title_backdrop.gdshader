shader_type canvas_item;
// 標題畫面的底圖（NE-674）：海面輕輕晃、濕地上的反光慢慢明滅、幾盞燈很輕地閃。座標都是底圖的 0～1。
const int LAMPS = 4;
uniform vec2 art_size = vec2(2752.0, 1536.0);
uniform float clock = 0.0;
// 海面（左、上、右、下）與濕地的上緣。
uniform vec4 sea = vec4(0.0);
uniform float ground = 1.0;
// 每盞燈：中心 x、y（底圖像素）、照到多遠、現在的亮度（1＝平常）。
uniform vec4 lamps[LAMPS];

// 節點的調色（modulate）只在頂點階段拿得到，fragment 改寫 COLOR 之後要自己乘回去。
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 uv = UV;
	float in_sea = smoothstep(sea.y, sea.y + 0.012, uv.y) * smoothstep(sea.w, sea.w - 0.008, uv.y) * smoothstep(sea.z, sea.z - 0.01, uv.x);
	float near = clamp((uv.y - sea.y) / max(sea.w - sea.y, 0.001), 0.0, 1.0);
	uv.x += in_sea * mix(0.0006, 0.0022, near) * (sin(uv.y * 620.0 - clock * 1.5) + 0.6 * sin(uv.y * 1130.0 + clock * 2.3));
	vec3 lit = texture(TEXTURE, uv).rgb;
	float bright = dot(lit, vec3(0.3, 0.59, 0.11));
	float wet = smoothstep(ground, ground + 0.03, uv.y) * smoothstep(0.01, 0.12, bright);
	float glint = sin(uv.x * 150.0 + 2.0 * sin(uv.y * 60.0 + clock * 0.5) + clock * 0.4) * sin(uv.y * 210.0 - clock * 0.9);
	lit *= 1.0 + wet * 0.14 * glint;
	for (int i = 0; i < LAMPS; i++) {
		lit *= mix(lamps[i].w, 1.0, smoothstep(0.0, 1.0, distance(uv * art_size, lamps[i].xy) / max(lamps[i].z, 1.0)));
	}
	COLOR = vec4(lit, 1.0) * tint;
}
