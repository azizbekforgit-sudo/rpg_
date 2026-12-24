shader_type spatial;
render_mode cull_disabled;
// Трава, цветы, кусты и опавшие листья (meadow.gd). Цвет: вершина на оттенок экземпляра.
// UV.x: насколько вершину качает ветер, UV.y = 1: своя нормаль (куст), 0: светится как газон под ним.
uniform float reach = 44.0;  // м: дальше растений нет, к краю они плавно уменьшаются
uniform float wind = 0.06;   // м, размах верхушки
varying float own;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float odd = fract(at.x * 7.13 + at.z * 3.71);
	float d = distance(at, CAMERA_POSITION_WORLD) + odd * 6.0;
	VERTEX *= 1.0 - smoothstep(reach * 0.6, reach, d);
	float phase = TIME * 1.7 + at.x * 0.35 + at.z * 0.27; // та же волна, что у деревьев
	float gust = sin(phase) + 0.4 * sin(phase * 2.7 + odd * 6.0);
	VERTEX.x += gust * wind * UV.x;
	VERTEX.z += cos(phase * 0.8) * wind * 0.6 * UV.x;
	own = UV.y;
}

void fragment() {
	vec3 lawn = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	NORMAL = own > 0.5 ? NORMAL : lawn;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
