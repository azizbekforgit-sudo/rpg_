shader_type spatial;
// Озеро, пруды и фонтаны карты: непрозрачная вода (полосы карты лежат внахлёст, прозрачность дала бы пятна).
// INSTANCE_CUSTOM.xyz: место в карте берегов assets/map/shore.png (масштаб, сдвиг u, сдвиг v), 0 = берега нет.
uniform sampler2D shore_tex : repeat_disable, filter_linear;
uniform sampler2D bump_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float waves = 0.35;     // сила ряби
uniform float speed = 0.6;
uniform float reach = 12.0;     // м: столько от берега в карте берегов, дальше глубоко
uniform float foam_width = 0.9; // м
uniform vec3 shallow : source_color = vec3(0.36, 0.62, 0.6);
uniform vec3 deep : source_color = vec3(0.07, 0.26, 0.4);
varying flat vec4 place;
varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	vec3 s = max(vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)), vec3(0.00001));
	wnorm = normalize(mat3(MODEL_MATRIX) * (NORMAL / (s * s)));
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = INSTANCE_CUSTOM;
	NORMAL = normalize(NORMAL / s);
}

void fragment() {
	float t = TIME * speed;
	vec2 one = texture(bump_tex, wpos.xz / 5.3 + vec2(t * 0.05, t * 0.031)).xy * 2.0 - 1.0;
	vec2 two = texture(bump_tex, wpos.xz / 1.9 - vec2(t * 0.043, -t * 0.071)).xy * 2.0 - 1.0;
	float ragged = texture(noise_tex, wpos.xz / 6.0 + vec2(t * 0.02)).r - 0.5;
	float far = smoothstep(40.0, 320.0, length(VERTEX));
	float shore = 1.0;
	if (place.x > 0.0) {
		shore = textureLod(shore_tex, wpos.xz * place.x + place.yz, 0.0).r;
	}
	float d = shore * reach + ragged * 1.1;
	float foam = place.x > 0.0 ? 1.0 - smoothstep(foam_width * 0.35, foam_width, d) : 0.0;
	float wash = sin(d * 3.2 + t * 2.2) * 0.5 + 0.5; // волны набегают на берег
	foam = max(foam, place.x > 0.0 ? smoothstep(0.86, 1.0, wash) * (1.0 - smoothstep(1.0, 3.6, d)) * 0.55 : 0.0);
	foam *= 1.0 - far * 0.6;
	vec2 tilt = (one * 0.6 + two * 0.4) * waves * mix(1.0, 0.25, far) * (1.0 - foam * 0.7);
	vec3 up = normalize(wnorm + (wnorm.y > 0.5 ? vec3(tilt.x, 0.0, tilt.y) : vec3(0.0)));
	vec3 water = mix(shallow, deep, smoothstep(0.02, 0.75, shore));
	ALBEDO = mix(mix(water, COLOR.rgb, 0.2), vec3(0.86, 0.92, 0.93), foam * 0.85);
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ROUGHNESS = mix(0.06 + far * 0.12, 0.8, foam);
	SPECULAR = 0.6;
}
