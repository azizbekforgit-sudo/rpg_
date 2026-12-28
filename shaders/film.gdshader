shader_type spatial;
// Дома улицы из ролика (film_street.gd): цвет вершины sRGB. Прозрачность 0.5 = окно или плафон, ночью горит.
uniform float night = 0.0; // night.gd
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = base;
	ROUGHNESS = 0.9;
	EMISSION = base * vec3(1.0, 0.7, 0.42) * step(COLOR.a, 0.75) * night * 1.5;
}
