shader_type canvas_item;
// 走道與架子照著燈亮（BG-166）：鋼的顏色比牆淺很多，弱光一到整條就跟著亮，看起來像一條介面線。
// 這裡把環境光與弱光壓低、強光照原樣，燈下與槍燈照到的那一段才亮，其餘融進牆裡。

uniform float unlit : hint_range(0.05, 1.0) = 0.45;   // 環境光剩幾成
uniform float weak : hint_range(0.0, 1.0) = 0.3;      // 弱光剩幾成
uniform float strong = 0.55;                          // 光多強才照原樣亮

void fragment() {
	COLOR.rgb *= unlit;
}

void light() {
	vec3 lit = LIGHT_COLOR.rgb * LIGHT_ENERGY;
	// 貼著畫面照的輪廓光（高度接近 0）碰不到平的面；燈與槍燈的高度夠，不受影響。
	lit *= clamp(LIGHT_DIRECTION.z * 1.4, 0.0, 1.0);
	float level = max(lit.r, max(lit.g, lit.b)) * LIGHT_COLOR.a;
	LIGHT = vec4(COLOR.rgb / unlit * lit * mix(weak, 1.0, smoothstep(0.0, strong, level)), LIGHT_COLOR.a);
}
