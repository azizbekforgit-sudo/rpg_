shader_type spatial;
// Одна деталь Roblox: цвет приходит из MultiMesh (уже линейный), рисунок материала считается сам.
// kind: 0 пластик, 1 дерево, 2 ткань, 3 камень, 4 асфальт, 5 земля, 6 трава, 7 металл, 8 неон (порядок City.KINDS)
uniform float rough = 0.8;
uniform float metal = 0.0;
uniform float glow = 0.0;
uniform float grain = 0.0;      // сила пятен
uniform float grain_size = 1.0; // размер пятен, м
uniform float mute = 0.0;       // приглушить в тёплый серо-оливковый
uniform float kind = 0.0;
uniform float fine = 1.0;       // рисунок и рельеф: 0 выключен (качество 1 и телефон)
uniform bool bricks = true;     // красный камень это кирпич (у новых зданий свои панели, там выключено)
uniform bool merged = false;    // общий материал: вид + шероховатость, пятна, их размер и приглушение в INSTANCE_CUSTOM
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D bump_tex : hint_normal, repeat_enable, filter_linear_mipmap;
varying flat vec4 look;
varying flat vec4 plate;  // вид, ширина и длина грани в метрах, 1 = ровная грань коробки
varying flat vec3 axis_u;
varying flat vec3 axis_v;
varying vec2 face;        // метры от угла грани
varying vec3 wpos;
varying vec3 wnorm;

const float BUMP_SIZE[9] = float[9](1.2, 0.5, 0.25, 0.7, 0.45, 1.3, 0.9, 1.5, 1.0); // м
const float BUMP_FORCE[9] = float[9](0.06, 0.15, 0.2, 0.14, 0.35, 0.7, 0.6, 0.05, 0.0);

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// шов плитки: xy наклон к шву, z сила шва. Вдали, где плитка меньше пикселей, швы гаснут
vec3 seam(vec2 p, vec2 cell, float gap, vec2 w) {
	vec2 t = fract(p / cell) * cell;
	vec2 d = min(t, cell - t);
	vec2 m = 1.0 - smoothstep(vec2(gap), vec2(gap) + w * 1.5, d);
	m *= clamp(gap * 3.0 / w, vec2(0.0), vec2(1.0)) * (1.0 - smoothstep(vec2(0.12), vec2(0.45), w / cell));
	return vec3(sign(t - cell * 0.5) * m, max(m.x, m.y));
}

void vertex() {
	vec3 s = max(vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)), vec3(0.00001));
	wnorm = normalize(mat3(MODEL_MATRIX) * (NORMAL / (s * s)));
	look = merged ? INSTANCE_CUSTOM : vec4(rough, grain, grain_size, mute);
	float sort = kind;
	if (merged) {
		sort = floor(look.x);
		look.x = (look.x - sort) / 0.9;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 at = VERTEX * s;
	vec3 a = abs(NORMAL);
	vec3 u = MODEL_MATRIX[0].xyz / s.x;
	vec3 v = MODEL_MATRIX[1].xyz / s.y;
	vec2 p = at.xy;
	vec2 q = s.xy;
	if (a.y > max(a.x, a.z) * 1.05) {
		v = MODEL_MATRIX[2].xyz / s.z;
		p = at.xz;
		q = s.xz;
	} else if (a.x > a.z * 1.05) {
		u = MODEL_MATRIX[2].xyz / s.z;
		p = at.zy;
		q = s.zy;
	}
	// v: вверх по стене, а на лежачей грани вдоль длинной стороны
	bool turn = abs(u.y) + abs(v.y) < 0.2 ? q.x > q.y : abs(u.y) > abs(v.y);
	axis_u = turn ? v : u;
	axis_v = turn ? u : v;
	p = turn ? p.yx : p;
	q = turn ? q.yx : q;
	face = p + q * 0.5;
	plate = vec4(sort, q, max(a.x, max(a.y, a.z)) > 0.999 ? 1.0 : 0.0);
	NORMAL = normalize(NORMAL / s);
}

void fragment() {
	vec3 up = normalize(wnorm);
	vec3 a = abs(up);
	vec2 uv = a.y > a.x && a.y > a.z ? wpos.xz : (a.x > a.z ? wpos.zy : wpos.xy);
	float n = texture(noise_tex, uv / look.z).r - 0.5;
	vec3 base = mix(COLOR.rgb, vec3(dot(COLOR.rgb, vec3(0.3, 0.6, 0.1))) * vec3(1.25, 1.02, 0.65), look.w);
	base *= 1.0 + n * look.y;
	float r = look.x;
	vec3 normal = up;
	int sort = clamp(int(plate.x + 0.5), 0, 8);
	// газон, нарисованный у друга плиткой: ровная зелёная грань у земли это трава, какой бы ни был материал
	if (sort != 6 && sort != 8 && plate.w > 0.5 && up.y > 0.9 && wpos.y < 0.6 && min(plate.y, plate.z) > 0.8
			&& COLOR.g > COLOR.r * 1.09 && COLOR.g > COLOR.b * 1.35 && COLOR.r > COLOR.g * 0.2) {
		sort = 6;
		r = 1.0;
		base = mix(base, vec3(dot(base, vec3(0.3, 0.6, 0.1))) * vec3(1.25, 1.02, 0.65), 0.4);
	}
	if (fine > 0.0 && sort < 8) {
		vec2 w = fwidth(face) + vec2(0.0001);
		float near = fine * (1.0 - smoothstep(30.0, 110.0, length(VERTEX)));
		vec2 bump = texture(bump_tex, uv / BUMP_SIZE[sort]).xy * 2.0 - 1.0;
		float mid = texture(noise_tex, uv / 23.0).r;
		float wide = texture(noise_tex, uv / 61.0 + vec2(0.31)).r;
		vec2 grain_uv = vec2(face.x / 0.35, face.y / 6.0) + axis_u.xz * 3.0;
		float streak = texture(noise_tex, grain_uv).r - 0.5;
		vec2 tilt = bump * BUMP_FORCE[sort];
		bool flat_top = up.y > 0.7;
		bool box = plate.w > 0.5;
		if (sort == 4) { // асфальт: старые и новые места, трещины
			base *= 1.0 + (wide - 0.5) * 0.3 * fine;
			r = clamp(r + (mid - 0.5) * 0.25, 0.6, 1.0);
			float crack = (1.0 - smoothstep(0.003, 0.014, abs(mid - 0.5))) * smoothstep(0.52, 0.66, wide);
			base *= 1.0 - (flat_top ? crack * 0.55 * near : 0.0);
		} else if (sort == 5) { // голая земля
			base *= 1.0 + (mid - 0.5) * 0.35 * fine;
		} else if (sort == 6) { // газон: пятна гуще и суше
			base = mix(base, base * vec3(1.18, 1.0, 0.62), smoothstep(0.5, 0.8, mid) * 0.6 * fine);
			base *= 1.0 + (wide - 0.5) * 0.35 * fine;
		} else if (sort == 1) { // дерево: волокна вдоль доски
			base *= 1.0 + streak * 0.5 * near;
			tilt.x += streak * 0.25;
		} else if (sort == 7) { // крыши домов: рёбра профнастила по скату
			if (up.y > 0.2 && up.y < 0.985 && min(plate.y, plate.z) > 1.2) {
				float rib = 1.0 - smoothstep(0.08, 0.3, w.x / 0.3);
				tilt.x += sin(face.x * 6.28318 / 0.3) * 0.45 * rib;
			}
			r = clamp(r + (mid - 0.5) * 0.2, 0.15, 1.0);
		} else if (sort == 3 && flat_top && box) {
			bool red = COLOR.r > COLOR.g * 2.2;
			bool yellow = COLOR.b < COLOR.g * 0.45;
			if (min(plate.y, plate.z) > 200.0) { // подложка города: пустырь, а не плитка
				base *= 1.0 + (mid - 0.5) * 0.35 * fine;
				tilt = bump * 0.6;
			} else if (plate.y < 0.45 && plate.z > 1.5) { // бордюр: камни по метру
				vec3 g = seam(vec2(0.5, face.y), vec2(1.0), 0.008, w);
				base *= 1.0 - g.z * 0.4 * near;
				tilt.y += g.y * 0.5;
			} else if (red) { // велодорожка: зернистая
				tilt = bump * 0.4;
			} else if (min(plate.y, plate.z) > 0.45) { // плитка: у жёлтой полосы мельче
				vec2 cell = yellow ? vec2(0.3) : vec2(0.5);
				vec3 g = seam(face, cell, 0.006, w);
				float tone = hash(floor(face / cell) + floor(plate.yz * 7.0)) - 0.5;
				float seen = 1.0 - smoothstep(0.2, 0.6, max(w.x, w.y) / cell.x);
				base *= 1.0 + tone * 0.16 * seen * near;
				base *= 1.0 - g.z * 0.38 * near;
				tilt += g.xy * 0.45;
				r = clamp(r - 0.12 + tone * 0.15, 0.3, 1.0);
			}
		} else if ((sort == 3 || sort == 0) && a.y < 0.3) { // стены
			float house = texture(noise_tex, wpos.xz / 700.0).r; // соседние дома чуть теплее или холоднее
			if (min(plate.y, plate.z) > 0.8) {
				base *= mix(vec3(1.05, 1.0, 0.93), vec3(0.93, 0.98, 1.05), smoothstep(0.3, 0.7, house));
			}
			if (bricks && sort == 3 && box && COLOR.r > COLOR.g * 1.9 && min(plate.y, plate.z) > 0.4) { // кирпич
				vec2 b = face;
				b.x += step(1.0, mod(floor(face.y / 0.085), 2.0)) * 0.13;
				vec2 cell = vec2(0.26, 0.085);
				vec3 g = seam(b, cell, 0.006, w);
				base *= 1.0 + (hash(floor(b / cell)) - 0.5) * 0.25 * near * (1.0 - smoothstep(0.2, 0.6, w.y / cell.y));
				base = mix(base, vec3(0.42, 0.38, 0.34), g.z * 0.55 * near);
				tilt += g.xy * 0.5;
			} else if (sort == 3 && plate.y > 0.8) { // штукатурка: потёки и грязный низ
				base *= 1.0 - max(streak, 0.0) * 0.28 * fine;
				base *= 1.0 - (1.0 - smoothstep(0.2, 1.6, wpos.y)) * 0.16 * fine;
			}
		}
		vec3 u = axis_u - up * dot(axis_u, up);
		vec3 v = axis_v - up * dot(axis_v, up);
		normal = normalize(up + (u * tilt.x + v * tilt.y) * near);
	}
	ALBEDO = base;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	ROUGHNESS = r;
	METALLIC = metal;
	EMISSION = COLOR.rgb * glow;
}
