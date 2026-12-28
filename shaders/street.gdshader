shader_type spatial;
// Улицы одной сеткой (tools/port/streets_build.py). CUSTOM0: rgb = цвет (sRGB), a = вид поверхности.
// 0 асфальт 1 плитка 2 газон 3 бордюр 4 краска 5 обочина 6 тактильная 7 старое (остаток) 8 лунка 9 жёлтая краска
render_mode cull_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bump_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float fine = 1.0;
varying vec4 look;
varying vec3 wpos;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() {
	look = CUSTOM0;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
// шов: 1 в шве
float seam(vec2 p, vec2 cell, float gap, vec2 w) {
	vec2 t = fract(p / cell) * cell;
	vec2 d = min(t, cell - t);
	vec2 m = (1.0 - smoothstep(vec2(gap), vec2(gap) + w * 1.5, d)) * (1.0 - smoothstep(vec2(0.15), vec2(0.5), w / cell));
	return max(m.x, m.y);
}
void fragment() {
	int kind = int(look.a * 16.0);
	vec3 base = pow(look.rgb, vec3(2.2));
	vec3 up = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(up, VIEW) < 0.0) { up = -up; }
	vec3 world_up = (INV_VIEW_MATRIX * vec4(up, 0.0)).xyz;
	vec2 q = wpos.xz;
	float n = texture(noise_tex, q / 1.3).r - 0.5;
	float mid = texture(noise_tex, q / 23.0).r;
	float wide = texture(noise_tex, q / 71.0 + vec2(0.31)).r;
	float near = 1.0 - smoothstep(25.0, 90.0, length(VERTEX));
	vec2 w = fwidth(UV) + vec2(0.0001);
	float r = 0.95;
	vec2 bump = fine > 0.0 ? (texture(bump_tex, q / 0.45).xy * 2.0 - 1.0) * 0.3 * near * fine : vec2(0.0); // без рельефа не читаем картинку
	if (kind == 0) { // асфальт: зерно, выцветшие и свежие места, тонкие трещины
		base *= 1.0 + n * 0.22 + (wide - 0.5) * 0.5 + (mid - 0.5) * 0.22;
		float crack = (1.0 - smoothstep(0.002, 0.012, abs(mid - 0.5))) * smoothstep(0.5, 0.62, wide);
		base *= 1.0 - crack * 0.5 * near;
		float joint = 1.0 - smoothstep(0.012, 0.012 + w.x * 1.5, abs(mod(UV.x, 7.0) - 3.5)); // шов поперёк улицы
		base *= 1.0 - joint * 0.35 * near * (1.0 - smoothstep(0.03, 0.12, w.x));
		if (fine > 0.0) { // камешки под ногами
			base *= 1.0 + (texture(noise_tex, q / 0.31).r - 0.5) * 0.35 * (1.0 - smoothstep(8.0, 30.0, length(VERTEX)));
		}
		r = 0.88 + (mid - 0.5) * 0.15;
	} else if (kind == 1) { // плитка 40 на 20 вразбежку, вдоль улицы
		vec2 cell = vec2(0.4, 0.2);
		vec2 p = UV;
		p.x += step(1.0, mod(floor(p.y / cell.y), 2.0)) * 0.2;
		float tone = hash(floor(p / cell)) - 0.5;
		float seen = 1.0 - smoothstep(0.2, 0.6, max(w.x / cell.x, w.y / cell.y));
		base *= 1.0 + tone * 0.2 * seen + (mid - 0.5) * 0.16;
		base *= 1.0 - seam(p, cell, 0.005, w) * 0.4 * near;
		bump *= 0.35;
		r = 0.8;
	} else if (kind == 2) { // газон: зелень с сухими пятнами
		base *= 1.0 + n * 0.5 + (wide - 0.5) * 0.4;
		base = mix(base, vec3(0.20, 0.15, 0.07), smoothstep(0.5, 0.78, mid) * 0.65);
		bump *= 2.2;
		r = 1.0;
	} else if (kind == 3) { // бордюрный камень по метру
		if (world_up.y > 0.5 || true) { base *= 1.0 - (1.0 - smoothstep(0.006, 0.012 + w.x, min(fract(UV.x), 1.0 - fract(UV.x)))) * 0.45 * near; }
		base *= 1.0 + n * 0.1 + (hash(vec2(floor(UV.x), 3.0)) - 0.5) * 0.1;
	} else if (kind == 4 || kind == 9) { // краска стёрта колёсами
		base *= 1.0 - smoothstep(0.1, 0.35, n + (mid - 0.5) * 0.5) * 0.45;
	} else if (kind == 6) { // тактильная: рёбра вдоль
		base *= 1.0 - (0.5 + 0.5 * cos(UV.y * 6.28318 / 0.07)) * 0.3 * (1.0 - smoothstep(0.02, 0.06, w.y));
	} else {
		base *= 1.0 + n * 0.3 + (mid - 0.5) * 0.2;
	}
	ALBEDO = base;
	ROUGHNESS = r;
	NORMAL = normalize(up + (VIEW_MATRIX * vec4(bump.x, 0.0, bump.y, 0.0)).xyz * step(0.5, world_up.y));
}
