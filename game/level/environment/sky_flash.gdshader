shader_type canvas_item;
render_mode blend_add, unshaded;
// 遠閃（BG-102）：天空裡一塊雲層被閃電從裡面照亮。疊在天空上（加亮），只在閃電期間顯示。
// 有照片天空時用天空本身的貼圖：雲越亮的地方亮得越多，看得出雲的形狀；程式天空時是一團柔和的光。
// 亮的範圍以畫面座標決定（center、radius），所以和天空的視差無關。

uniform vec3 flash_color : source_color = vec3(0.72, 0.8, 1.0);
uniform float level = 0.0;
uniform vec2 center = vec2(0.5, 0.12);
uniform vec2 radius = vec2(0.34, 0.26);
uniform float use_texture = 1.0;

void fragment() {
	vec4 sky = texture(TEXTURE, UV);
	vec2 d = (SCREEN_UV - center) / radius;
	float mask = exp(-dot(d, d) * 1.8);
	float cloud = mix(0.6, clamp(dot(sky.rgb, vec3(0.2126, 0.7152, 0.0722)) * 2.2 + 0.2, 0.2, 1.4), use_texture);
	COLOR = vec4(flash_color * (level * mask * cloud * sky.a), 1.0);
}
