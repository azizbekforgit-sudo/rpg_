shader_type spatial;
// Дерево. COLOR = цвет коры или цвет породы с тенью внутри кроны. UV2.x: 0 кора, 1 листва, 2 дальняя модель.
// UV2.y у коры: 1 = побелка ниже метра; у листвы номер картинки: 0 дуб, 1 ясень, 2 осина.
// INSTANCE_CUSTOM.rgb = оттенок листвы, .a = столбец атласа для дальней модели.
render_mode cull_disabled;
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable; // атлас только дальней модели
// эти четыре ставит TreeModel._pictures() прямо в шейдер
uniform sampler2D leaf_oak : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_ash : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_aspen : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wind = 0.04; // м, верх качается
uniform float cut = 0.0; // м по земле от камеры: > 0 прячем деревья дальше, < 0 ближе; 0 все (trees.gd)
const float BRIGHT = 1.4; // множитель картинки листьев под солнце игры: цвет породы как на docs/plan19/pics/3
const float SHADE = 0.6; // доля солнца в тени и против солнца: вместе с рассеянным светом листва не темнее 70 % своего цвета
varying vec3 tint;
varying flat float sort;
varying flat float pick;
varying float high;
void vertex() {
	sort = UV2.x;
	pick = UV2.y;
	high = VERTEX.y;
	tint = vec3(1.0);
	if (sort > 1.5) {
		tint = INSTANCE_CUSTOM.r > 1.5 ? vec3(1.0) : INSTANCE_CUSTOM.rgb; // «золотая осень» из trees.gd: цвет теперь задаёт порода
		UV = vec2((UV.x * 0.97 + 0.015 + INSTANCE_CUSTOM.a) * 0.25, 0.505 + UV.y * 0.49);
	} else if (sort > 0.5) {
		tint = clamp(INSTANCE_CUSTOM.rgb, 0.94, 1.06);
	}
	vec3 at = MODEL_MATRIX[3].xyz;
	float phase = TIME * 1.6 + at.x * 0.35 + at.z * 0.27;
	float sway = clamp(VERTEX.y / 8.0, 0.0, 1.0) * step(0.5, sort) * step(sort, 1.5);
	VERTEX.x += (sin(phase + VERTEX.y) + 0.35 * sin(phase * 4.3 + VERTEX.x * 3.0)) * wind * sway;
	VERTEX.z += cos(phase * 0.8 + VERTEX.x) * wind * sway;
	if (cut != 0.0) {
		float away = distance(at.xz, CAMERA_POSITION_WORLD.xz);
		if (cut > 0.0 ? away > cut : away <= -cut) { VERTEX = vec3(0.0); } // все вершины в одной точке: не рисуется
	}
}
void fragment() {
	vec3 base = COLOR.rgb;
	if (sort > 1.5) {
		vec4 t = texture(leaves, UV);
		vec2 px = UV * vec2(2048.0, 1024.0);
		float mip = 0.5 * log2(max(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px))), 1.0));
		ALPHA = clamp(t.a * (1.0 + clamp(mip, 0.0, 6.0) * 0.22), 0.0, 1.0); // вдали крона не редеет
		ALPHA_SCISSOR_THRESHOLD = 0.42;
		base = t.rgb * COLOR.rgb;
	} else if (sort > 0.5) {
		vec4 t = pick < 0.5 ? texture(leaf_oak, UV) : (pick < 1.5 ? texture(leaf_ash, UV) : texture(leaf_aspen, UV));
		ALPHA = t.a;
		ALPHA_SCISSOR_THRESHOLD = 0.42;
		base = t.rgb * COLOR.rgb * BRIGHT;
	} else {
		base = pick > 0.5 && high < 1.0 ? vec3(0.78) : COLOR.rgb * texture(bark, UV).rgb * 3.0;
	}
	if (!FRONT_FACING) { NORMAL = -NORMAL; } // нормаль объёма кроны, а не карточки
	ALBEDO = base * tint;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
}
void light() {
	float lit = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (sort > 0.5 && LIGHT_IS_DIRECTIONAL) { lit = mix(SHADE, 1.0, lit); } // ночью солнце само слабеет, листва темнеет вместе с ним
	DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI;
}
