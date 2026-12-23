shader_type spatial;
// Дерево: цвет вершин, UV.x = листва. INSTANCE_CUSTOM.rgb = оттенок листвы.
uniform float wind = 0.04; // м, верх качается
varying vec3 tint;
void vertex() {
	tint = mix(vec3(1.0), INSTANCE_CUSTOM.rgb, UV.x);
	vec3 at = MODEL_MATRIX[3].xyz;
	float phase = TIME * 1.6 + at.x * 0.35 + at.z * 0.27;
	float high = clamp(VERTEX.y / 8.0, 0.0, 1.0) * UV.x;
	VERTEX.x += sin(phase + VERTEX.y) * wind * high;
	VERTEX.z += cos(phase * 0.8 + VERTEX.x) * wind * high;
}
void fragment() {
	ALBEDO = COLOR.rgb * tint;
	ROUGHNESS = 0.95;
}
