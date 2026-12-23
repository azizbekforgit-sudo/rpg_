shader_type spatial;
render_mode blend_mix, cull_back;
// Вода у памятника Фарходу: рябь в бассейне и бегущие полосы в струе. Цвет детали из MultiMesh.
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float ripple = sin(wpos.x * 2.3 + TIME * 1.7) * sin(wpos.z * 1.9 - TIME * 1.3);
	float run = sin((wpos.x + wpos.z) * 4.0 + wpos.y * 7.0 + TIME * 9.0); // струя: от Фархода вниз по дуге
	float tall = step(0.6, wpos.y); // выше бортика это струя
	ALBEDO = COLOR.rgb * (1.0 + mix(ripple * 0.18, run * 0.12, tall));
	ALPHA = clamp(max(COLOR.a, 0.6) + mix(ripple * 0.08, run * 0.25, tall), 0.0, 1.0);
	ROUGHNESS = 0.12;
	EMISSION = COLOR.rgb * 0.05;
}
