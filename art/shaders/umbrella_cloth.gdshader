shader_type canvas_item;
// 傘布：濕了的布在兩根傘骨之間往下垂，被雨打到的那一片抖一下；傘骨的位置不動。torn 是壞掉那半邊的碎布，會跟著擺。
uniform vec2 texture_px = vec2(622.0, 479.0);
uniform float clock = 0.0;
uniform float sag = 0.0;      // 垂多少（貼圖像素）
uniform float rain = 0.0;     // 被雨打得多兇（貼圖像素）
uniform float shake = 0.0;    // 傘剛動過，布還在晃（貼圖像素）
uniform float torn = 0.0;
const vec2 TOP = vec2(309.7, 22.0);
const vec2 HALF = vec2(303.0, 176.0);
const float RIBS[6] = {-1.0, -0.7, -0.24, 0.24, 0.69, 1.0};

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void fragment() {
	vec2 at = UV * texture_px - TOP;
	float down = clamp(at.y / HALF.y, 0.0, 1.0);
	float wide = HALF.x * pow(max(1.0 - (1.0 - down) * (1.0 - down), 0.0001), 0.65);
	float across = clamp(at.x / wide, -1.0, 1.0);
	int panel = 0;
	for (int i = 1; i < 5; i++) {
		if (across > RIBS[i]) {
			panel = i;
		}
	}
	float between = sin(PI * clamp((across - RIBS[panel]) / (RIBS[panel + 1] - RIBS[panel]), 0.0, 1.0));
	// 每一片輪流被打到：打到那一下最大，很快停下來。
	float beat = clock * 2.3 + float(panel) * 0.37;
	float hit = fract(beat);
	float tap = hash(floor(beat) + float(panel) * 17.0) * exp(-hit * 6.0) * sin(hit * 34.0);
	float swing = sin(clock * 21.0 + across * 5.0 - down * 4.0);
	vec2 moved = vec2(0.0, between * down * (sag * down + rain * tap + shake * swing));
	if (torn > 0.0) {
		float loose = smoothstep(0.3, 0.6, at.x / HALF.x) * smoothstep(0.1, 1.6, at.y / HALF.y) * torn;
		moved = mix(moved, vec2(sin(clock * 2.1 - at.y * 0.012 + at.x * 0.008) * (5.0 + shake * 5.0), rain * tap), loose);
	}
	COLOR = texture(TEXTURE, UV - moved / texture_px) * tint;
}
