shader_type canvas_item;
render_mode unshaded, blend_disabled;
// 放大後的關卡畫面：不透明、墊在最底下，直接蓋過去，不和底下的畫面混合（少讀一次整張畫面）。
