shader_type spatial;
// Дерево: COLOR = затенение (листва) или цвет коры, UV2.x: 0 кора, 1 листва, 2 дальняя модель.
// INSTANCE_CUSTOM.rgb = оттенок листвы, .a = столбец атласа для дальней модели.
render_mode cull_disabled;
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wind = 0.04; // м, верх качается
uniform float cut = 0.0; // м по земле от камеры: > 0 прячем деревья дальше, < 0 ближе; 0 все (trees.gd)
varying vec3 tint;
varying flat float sort;
void vertex() {
	sort = UV2.x;
	tint = sort > 0.5 ? INSTANCE_CUSTOM.rgb : vec3(1.0);
	if (sort > 1.5) {
		UV = vec2((UV.x * 0.97 + 0.015 + INSTANCE_CUSTOM.a) * 0.25, 0.505 + UV.y * 0.49);
	}
	vec3 at = MODEL_MATRIX[3].xyz;
	float phase = TIME * 1.6 + at.x * 0.35 + at.z * 0.27;
	float high = clamp(VERTEX.y / 8.0, 0.0, 1.0) * step(0.5, sort) * step(sort, 1.5);
	VERTEX.x += (sin(phase + VERTEX.y) + 0.35 * sin(phase * 4.3 + VERTEX.x * 3.0)) * wind * high;
	VERTEX.z += cos(phase * 0.8 + VERTEX.x) * wind * high;
	if (cut != 0.0) {
		float away = distance(at.xz, CAMERA_POSITION_WORLD.xz);
		if (cut > 0.0 ? away > cut : away <= -cut) { VERTEX = vec3(0.0); } // все вершины в одной точке: не рисуется
	}
}
void fragment() {
	vec3 base = COLOR.rgb;
	if (UV.x >= 0.0) {
		if (sort < 1.5 && abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW)) < 0.2) { discard; } // карточка ребром: иначе торчит «игла»
		vec4 t = texture(leaves, UV);
		vec2 px = UV * vec2(2048.0, 1024.0);
		float mip = 0.5 * log2(max(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px))), 1.0));
		ALPHA = clamp(t.a * (1.0 + clamp(mip, 0.0, 6.0) * 0.22), 0.0, 1.0); // вдали крона не редеет
		ALPHA_SCISSOR_THRESHOLD = 0.42;
		base = t.rgb * COLOR.rgb;
	}
	if (!FRONT_FACING) { NORMAL = -NORMAL; } // нормаль объёма кроны, а не карточки
	ALBEDO = base * tint;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
}
