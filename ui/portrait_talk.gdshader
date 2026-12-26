shader_type canvas_item;
render_mode unshaded;
// 頭像說話（NE-696）：嘴縫以下整塊下巴往下移、脖子把位移吸收掉，露出來的地方是嘴裡。閉嘴時和原圖一樣。
// 座標是貼圖的 UV；每張臉的位置在 data/ui/portrait_mouths.json。

uniform vec2 front;                 // 嘴唇外緣
uniform vec2 corner;                // 嘴角
uniform float bow = 0.0;            // 嘴縫中間比直線低多少（往上拱是負的）
uniform float chin = 1.0;           // 下巴最低點
uniform float neck = 0.05;          // 下巴以下多長的範圍把位移吸收掉
uniform float stretch = 0.055;      // 嘴縫以下多長的範圍內從「跟著嘴唇」變成「跟著下巴」
uniform float open = 0.0;           // 現在張多開（UV）
uniform vec4 inside : source_color = vec4(0.29, 0.12, 0.15, 1.0);

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float side = sign(front.x - corner.x);
	float along = (UV.x - corner.x) / (front.x - corner.x);     // 0＝嘴角、1＝唇緣
	float t = clamp(along, 0.0, 1.0);
	float seam = mix(corner.y, front.y, t) + bow * 4.0 * t * (1.0 - t);
	float below = UV.y - seam;
	float edge = fwidth(UV.y);
	float gap = open * smoothstep(-2.2, 1.0, along);            // 這一欄的下巴往下多少
	float parted = gap * sqrt(t);                               // 嘴縫分開多少：嘴角是 0，後面的皮膚只被拉長、不裂開
	float drop = mix(parted, gap, smoothstep(0.0, stretch, below)) * (1.0 - smoothstep(chin, chin + neck, UV.y)) * step(0.0, below);
	vec2 at = UV + vec2(side * drop * 0.35, -drop);             // 張嘴時下唇往後收一點
	float hole = smoothstep(-edge, 0.0, seam - at.y) * step(0.0, below) * step(edge * 0.25, parted);
	at.y = mix(at.y, seam, step(at.y, seam) * step(0.0, below));
	vec4 face = textureGrad(TEXTURE, at, dFdx(UV), dFdy(UV));
	face.rgb = mix(face.rgb, inside.rgb, hole);
	// 兩片嘴唇中間往內凹，不是一刀切平
	float v = clamp(below / max(parted, 1e-5), 0.0, 1.0);
	float rim = 2.4 * parted * v * (1.0 - v);
	face.a *= 1.0 - hole * smoothstep(-edge, edge, (UV.x - front.x) * side + rim);
	COLOR = face * tint;
}
