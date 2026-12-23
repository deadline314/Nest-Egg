shader_type canvas_item;
#include "res://game/level/environment/prop_blend.gdshaderinc"
// 呼吸（NE-462「場景部件要活」）：貼圖裡一塊範圍（例如睡著的貓的背）以底邊為基準緩慢上下起伏。
// 只在範圍裡縮放取樣位置、四周柔和過渡，不動範圍外的像素；「減少動態」時 motion = 0 停住。
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0); // UV：x, y, 寬, 高
uniform float amount = 0.04;   // 吸氣時頂邊升高多少（範圍高度的比例）
uniform float period = 3.6;    // 一次呼吸幾秒
uniform float motion = 1.0;
uniform float phase = 0.0;

// 片段的 COLOR 已經乘過原位置的貼圖：換了取樣位置要用頂點帶過來的顏色，否則貼圖會乘兩次、整件變暗。
varying vec4 sprite_tint;
varying float across; // 世界像素的水平位置（prop_blend）

void vertex() {
	sprite_tint = COLOR;
	across = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x;
}

void fragment() {
	vec2 uv = UV;
	float bottom = region.y + region.w;
	float inside_x = smoothstep(region.x, region.x + region.z * 0.2, uv.x) * (1.0 - smoothstep(region.x + region.z * 0.8, region.x + region.z, uv.x));
	// 範圍上方留四分之一的高度漸漸收到不動：背升起來有地方去，再上面的東西（紙箱的蓋子）不會被一起拉彎。
	float inside_y = smoothstep(region.y - region.w * 0.25, region.y - region.w * 0.02, uv.y) * step(uv.y, bottom);
	// 吸氣快、吐氣慢：sin 的正半週壓短一點。
	float b = sin(TIME * motion * 6.2831 / period + phase);
	b = (b > 0.0 ? b : b * 0.6) * 0.5 + 0.5;
	float s = amount * b * inside_x * inside_y;
	uv.y = bottom - (bottom - uv.y) / (1.0 + s);
	COLOR = texture(TEXTURE, uv) * sprite_tint;
	PROP_BLEND(uv, sprite_tint.rgb, across)
}
