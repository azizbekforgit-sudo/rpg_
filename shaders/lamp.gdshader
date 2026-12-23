shader_type spatial;
// Фонарь: сталь цветом вершин, UV.x = 1 это стекло плафона. glow ставит night.gd.
uniform float glow = 0.25;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = mix(0.45, 0.3, UV.x);
	METALLIC = mix(0.6, 0.0, UV.x);
	EMISSION = COLOR.rgb * UV.x * glow;
}
