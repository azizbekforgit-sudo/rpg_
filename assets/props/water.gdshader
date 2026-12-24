shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;
// Вода бассейна у Фархода: сквозь неё видно дно, у бортиков пена. Струя памятника: бегущие полосы. Цвет из MultiMesh.
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D bump_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float waves = 0.3;    // сила ряби
uniform float murk = 5.0;     // мутность: больше = дно видно хуже
uniform float foam_deep = 0.07; // м: где воды меньше, там пена
varying flat float pool;      // 1 = гладь бассейна, 0 = струя
varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	vec3 s = max(vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)), vec3(0.00001));
	wnorm = normalize(mat3(MODEL_MATRIX) * (NORMAL / (s * s)));
	pool = s.y < 0.09 ? 1.0 : 0.0; // струя собрана из толстых деталей
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(NORMAL / s);
}

void fragment() {
	vec2 one = texture(bump_tex, wpos.xz / 2.7 + vec2(TIME * 0.035, TIME * 0.02)).xy * 2.0 - 1.0;
	vec2 two = texture(bump_tex, wpos.xz / 1.1 - vec2(TIME * 0.03, -TIME * 0.05)).xy * 2.0 - 1.0;
	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float thick = max(0.0, VERTEX.z - behind.z / behind.w); // м воды вдоль взгляда
	vec3 sight = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	float down = thick * max(sight.y, 0.02); // та же вода по вертикали
	float foam = pool * (1.0 - smoothstep(0.0, foam_deep, down + (one.x + two.y) * 0.02));
	float run = sin((wpos.x + wpos.z) * 4.0 + wpos.y * 7.0 + TIME * 9.0); // струя: от Фархода вниз по дуге
	vec3 up = normalize(wnorm + vec3(one.x + two.x, 0.0, one.y + two.y) * waves * pool * 0.5);
	vec3 water = COLOR.rgb * mix(1.0 + run * 0.12, 0.8, pool);
	ALBEDO = mix(water, vec3(0.88, 0.94, 0.95), foam * 0.8);
	ALPHA = mix(clamp(0.72 + run * 0.2, 0.0, 1.0), clamp(1.0 - exp(-thick * murk), 0.35, 0.94), pool);
	ALPHA = max(ALPHA, foam * 0.9);
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ROUGHNESS = mix(0.07, 0.6, foam);
	SPECULAR = 0.6;
}
