shader_type canvas_item;
// 標題畫面的人（NE-674）：一整張人像，照權重圖扭動，沒有分件所以沒有接縫。
// 權重圖：紅＝跟著頭轉多少，綠＝跟著呼吸往上多少，藍＝第三個動作（凜的馬尾、老K的手）往旁邊多少。
uniform sampler2D weights : filter_linear, repeat_disable;
uniform vec2 art_size = vec2(256.0);
uniform vec2 neck = vec2(128.0);
uniform float turn = 0.0;
uniform float rise = 0.0;
uniform float sway = 0.0;

// 節點的調色（modulate）只在頂點階段拿得到，fragment 改寫 COLOR 之後要自己乘回去。
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec3 weight = texture(weights, UV).rgb;
	vec2 at = UV * art_size + vec2(-sway * weight.b, rise * weight.g) - neck;
	float angle = turn * weight.r;
	at = neck + vec2(at.x * cos(angle) + at.y * sin(angle), at.y * cos(angle) - at.x * sin(angle));
	COLOR = texture(TEXTURE, at / art_size) * tint;
}
