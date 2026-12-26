// 說話時下巴往下、嘴張開（NE-696）：嘴縫以下整塊下巴往下移、脖子把位移吸收掉，露出來的地方是嘴裡。閉嘴時和原圖一樣。
// 頭像（ui/portrait_talk.gdshader）和過場裡站著的人（character_light.gdshader）共用；座標用什麼單位都可以，全部一致就好。

uniform vec4 mouth_inside : source_color = vec4(0.29, 0.12, 0.15, 1.0);

// p 現在這個像素；corner 嘴角、front 嘴唇外緣；bow 嘴縫中間比直線低多少（往上拱是負的）；chin 下巴最低點；
// neck 下巴以下多長的範圍把位移吸收掉；stretch 嘴縫以下多長的範圍內從「跟著嘴唇」變成「跟著下巴」；
// drape 1＝鬍子垂在嘴前面：嘴唇外側只拉長、不斷開；open 現在張多開；edge 一個螢幕像素多大。
// at 改畫原圖的哪裡；hole 有多少是嘴裡；cut 有多少要變透明。
void jaw_drop(vec2 p, vec2 corner, vec2 front, float bow, float chin, float neck, float stretch, float drape, float open, float edge,
		out vec2 at, out float hole, out float cut) {
	float side = sign(front.x - corner.x);
	float along = (p.x - corner.x) / (front.x - corner.x);      // 0＝嘴角、1＝唇緣
	float t = clamp(along, 0.0, 1.0);
	float seam = mix(corner.y, front.y, t) + bow * 4.0 * t * (1.0 - t);
	float below = p.y - seam;
	float gap = open * smoothstep(-2.2, 1.0, along);            // 這一欄的下巴往下多少
	float parted = gap * sqrt(t) * (1.0 - drape * smoothstep(1.0, 1.1, along));   // 嘴縫分開多少：嘴角是 0，後面的皮膚只被拉長、不裂開
	float drop = mix(parted, gap, smoothstep(0.0, stretch, below)) * (1.0 - smoothstep(chin, chin + neck, p.y)) * step(0.0, below);
	at = p + vec2(side * drop * 0.35, -drop);                   // 張嘴時下唇往後收一點
	hole = smoothstep(-edge, 0.0, seam - at.y) * step(0.0, below) * step(edge * 0.25, parted);
	at.y = mix(at.y, seam, step(at.y, seam) * step(0.0, below));
	// 兩片嘴唇中間往內凹，不是一刀切平；下唇往後收了多少，開口的前緣就跟著收多少
	float v = clamp(below / max(parted, edge * 0.001), 0.0, 1.0);
	float rim = parted * v * (2.4 * (1.0 - v) + 0.5);
	cut = (1.0 - drape) * hole * smoothstep(-edge, edge, (p.x - front.x) * side + rim);
}
