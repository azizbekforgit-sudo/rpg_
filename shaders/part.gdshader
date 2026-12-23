shader_type spatial;
// Одна деталь Roblox: цвет приходит из MultiMesh (уже линейный), рисунок материала считается по миру.
uniform float rough = 0.8;
uniform float metal = 0.0;
uniform float glow = 0.0;
uniform float grain = 0.0;      // сила пятен
uniform float grain_size = 1.0; // размер пятен, м
uniform float mute = 0.0;       // приглушить в тёплый серо-оливковый
uniform bool merged = false;    // общий материал: шероховатость, пятна, их размер и приглушение в INSTANCE_CUSTOM
varying flat vec4 look;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	wnorm = normalize(mat3(MODEL_MATRIX) * (NORMAL / (s * s)));
	look = merged ? INSTANCE_CUSTOM : vec4(rough, grain, grain_size, mute);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(NORMAL / (s * s) * s);
}
void fragment() {
	vec3 a = abs(wnorm);
	vec2 uv = a.y > a.x && a.y > a.z ? wpos.xz : (a.x > a.z ? wpos.zy : wpos.xy);
	float n = texture(noise_tex, uv / look.z).r - 0.5;
	vec3 base = mix(COLOR.rgb, vec3(dot(COLOR.rgb, vec3(0.3, 0.6, 0.1))) * vec3(1.25, 1.02, 0.65), look.w);
	ALBEDO = base * (1.0 + n * look.y);
	NORMAL = normalize((VIEW_MATRIX * vec4(wnorm, 0.0)).xyz);
	ROUGHNESS = look.x;
	METALLIC = metal;
	EMISSION = COLOR.rgb * glow;
}
