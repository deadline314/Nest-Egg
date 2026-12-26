shader_type canvas_item;
render_mode unshaded;
// 頭像說話（NE-696）：做法在 jaw_drop.gdshaderinc。座標是貼圖的 UV；每張臉的位置在 data/ui/portrait_mouths.json。
#include "res://art/shaders/jaw_drop.gdshaderinc"

uniform vec2 front;
uniform vec2 corner;
uniform float bow = 0.0;
uniform float chin = 1.0;
uniform float neck = 0.05;
uniform float stretch = 0.055;
uniform float drape = 0.0;
uniform float open = 0.0;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 at;
	float hole;
	float cut;
	jaw_drop(UV, corner, front, bow, chin, neck, stretch, drape, open, fwidth(UV.y), at, hole, cut);
	vec4 face = textureGrad(TEXTURE, at, dFdx(UV), dFdy(UV));
	face.rgb = mix(face.rgb, mouth_inside.rgb, hole);
	face.a *= 1.0 - cut;
	COLOR = face * tint;
}
