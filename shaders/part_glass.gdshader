shader_type spatial;
render_mode depth_draw_opaque, cull_back;
// Одна деталь Roblox: цвет приходит из MultiMesh (уже линейный), рисунок материала считается по миру.
uniform float rough = 0.8;
uniform float metal = 0.0;
uniform float glow = 0.0;
uniform float grain = 0.0;      // сила пятен
uniform float grain_size = 1.0; // размер пятен, м
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	wnorm = normalize(mat3(MODEL_MATRIX) * (NORMAL / (s * s)));
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(NORMAL / (s * s) * s);
}
void fragment() {
	vec3 a = abs(wnorm);
	vec2 uv = a.y > a.x && a.y > a.z ? wpos.xz : (a.x > a.z ? wpos.zy : wpos.xy);
	float n = texture(noise_tex, uv / grain_size).r - 0.5;
	ALBEDO = COLOR.rgb * (1.0 + n * grain);
	NORMAL = normalize((VIEW_MATRIX * vec4(wnorm, 0.0)).xyz);
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = COLOR.rgb * glow;
	ALPHA = COLOR.a;
}
