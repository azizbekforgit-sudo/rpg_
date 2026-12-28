shader_type spatial;
// Один материал на все типовые дома (scripts/world/house_kit.gd).
// COLOR: цвет вершины (линейный), a: растяжение секции (0 нет, 0.15 галерейный дом, 0.5 mid, 1 mirror).
// UV: метры по грани; UV2: номер материала и номер окна. INSTANCE_CUSTOM: цвет стен и случайное число.
uniform float night = 0.0; // 0 день, 1 ночь: City.set_night
uniform float hour = 16.6; // час суток: night.gd

varying flat float mat;
varying flat float slot;
varying flat float side;   // растяжение: 0 нет, 1 mid, -1 mirror
varying flat vec4 house;
varying flat float level;  // высота экземпляра: этажи внутри подъезда разные
varying flat float rnd;    // своё число у секции: балконы, рамы, решётки
varying flat vec3 paint;   // цвет стен этого дома (sRGB)
varying flat int number;   // номер подъезда (целая часть INSTANCE_CUSTOM.a), у домов с одним входом 1

const int DIGITS[10] = int[10](63, 6, 91, 79, 102, 109, 125, 7, 127, 111); // семь отрезков

const float SEC = 17.4;
const float BOUNDS[7] = float[7](-8.7, -5.5, -2.3, 0.3, 2.9, 6.1, 8.7);
// песочный, сливочный, розоватый, серый, голубоватый, жёлтый
const vec3 TINTS[6] = vec3[6](vec3(0.84, 0.76, 0.62), vec3(0.89, 0.86, 0.76), vec3(0.82, 0.66, 0.58),
		vec3(0.72, 0.73, 0.72), vec3(0.65, 0.74, 0.78), vec3(0.88, 0.77, 0.49));

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float pick(float n, float salt) {
	return hash(vec2(n * 1.37 + salt, rnd * 917.0 + salt));
}

vec3 lin(vec3 c) {
	return pow(c, vec3(2.2));
}

// оконная рама: белый пластик, коричневое дерево, голубая краска
vec3 frame_tone(float n) {
	float c = pick(n, 29.0);
	return lin(c < 0.6 ? vec3(0.9, 0.9, 0.88) : (c < 0.85 ? vec3(0.42, 0.27, 0.17) : vec3(0.36, 0.56, 0.66)));
}

// доля горящих квартирных окон по часам: вечером много, после полуночи единицы, утром часть
float awake() {
	float h = hour;
	if (h < 2.0) {
		return mix(0.18, 0.04, h / 2.0);
	}
	if (h < 5.0) {
		return 0.04;
	}
	if (h < 12.0) {
		return mix(0.04, 0.3, smoothstep(5.0, 6.5, h));
	}
	if (h < 21.5) {
		return mix(0.3, 0.6, smoothstep(17.0, 19.5, h));
	}
	return mix(0.6, 0.18, smoothstep(21.5, 24.0, h));
}

// окно лестницы: лампа с датчиком движения, горит секунд восемь, когда кто-то прошёл
float stair_lamp(float n) {
	float tick = floor(TIME / 8.0 + pick(n, 53.0));
	return step(hash(vec2(tick + n, rnd * 613.0)), 0.1 + awake());
}

// тёплая линия под карнизом: с сумерек до часу ночи
float led() {
	return night * (hour > 12.0 || hour < 1.0 ? 1.0 : 0.0);
}

void vertex() {
	mat = floor(UV2.x + 0.5);
	bool tinted = mat >= 32.0; // стена P5 (HouseKit.TINTED)
	if (tinted) {
		mat -= 32.0;
	}
	slot = floor(UV2.y + 0.5);
	house = vec4(INSTANCE_CUSTOM.rgb, fract(INSTANCE_CUSTOM.a));
	number = clamp(int(INSTANCE_CUSTOM.a), 1, 9);
	rnd = fract(house.a + hash(floor(MODEL_MATRIX[3].xz)));
	paint = tinted ? mix(house.rgb, TINTS[int(fract(house.a * 13.7 + 0.31) * 6.0)], 0.55) : house.rgb;
	level = MODEL_MATRIX[3].y;
	side = COLOR.a > 0.75 ? -1.0 : (COLOR.a > 0.25 ? 1.0 : 0.0);
	// балконы: 60 % белое стекло, 25 % открыты, 15 % старое дерево
	float b = pick(slot, 3.0);
	bool open = b > 0.6 && b < 0.85;
	bool hide = (open && (mat == 3.0 || mat == 5.0)) || (!open && mat == 4.0)
			|| (mat == 6.0 && pick(slot, 11.0) > 0.25) || (mat == 7.0 && pick(slot, 23.0) > 0.1)
			|| (mat == 14.0 && pick(floor(MODEL_MATRIX[3].x) + floor(MODEL_MATRIX[3].z), 5.0) > 0.34)
			|| (mat == 15.0 && pick(1.0, 41.0) > 0.34)
			|| (mat == 18.0 && pick(slot, 37.0) < 0.25) // у четверти окон решётки сняли
			|| (mat == 19.0 && pick(slot, 47.0) > 0.2) // лоджии и белые рамы кое-где
			// ближе 20 м дверь рисует и открывает blocks.gd
			|| (mat == 16.0 && distance(CAMERA_POSITION_WORLD, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz) < 20.0);
	if (COLOR.a > 0.1 && COLOR.a < 0.25) { // галерея, башня и окна остаются у своей стены, тянется середина
		float deep = length(MODEL_MATRIX[2].xyz);
		VERTEX.z = sign(VERTEX.z) * (6.0 * deep - 6.0 + abs(VERTEX.z)) / deep;
	}
	if (hide) {
		VERTEX = vec3(0.0);
	} else if (side != 0.0) { // тянем всё, кроме лестничного пролёта
		float s = length(MODEL_MATRIX[0].xyz);
		float a = side > 0.0 ? -2.3 : -0.3;
		float k = (SEC * s - 2.6) / (SEC - 2.6);
		float x = VERTEX.x;
		float left = -SEC * 0.5 * s;
		float start = left + (a + SEC * 0.5) * k;
		float moved = x < a ? left + (x + SEC * 0.5) * k : (x < a + 2.6 ? start + x - a : start + 2.6 + (x - a - 2.6) * k);
		VERTEX.x = moved / s;
	}
}

// пятно 1 внутри прямоугольника, края сглажены по размеру пикселя
float rect(vec2 p, vec2 half_size, vec2 w) {
	vec2 m = 1.0 - smoothstep(half_size - w, half_size + w, abs(p));
	return m.x * m.y;
}

void fragment() {
	vec3 wall = lin(paint);
	vec3 base = COLOR.rgb;
	float rough = 0.85;
	float metal = 0.0;
	vec3 glow = vec3(0.0);
	vec2 w = fwidth(UV) + vec2(0.0001);
	float lit_share = 1.0; // от awake()
	float glass = 0.0;
	bool stairwell = false;
	float glass_slot = slot;
	if (mat == 0.0) { // панельная стена: швы между панелями
		base = wall * COLOR.rgb;
		float fv = mod(UV.y - 0.9 + 1.4, 2.8) - 1.4;
		float seam = 1.0 - smoothstep(0.012, 0.012 + w.y, abs(fv));
		float mx = UV.x * (side == 0.0 ? 1.0 : side);
		float du = 100.0;
		if (side == 0.0) {
			du = abs(mod(mx, 3.0) - 1.5);
		} else {
			for (int i = 1; i < 6; i++) {
				du = min(du, abs(mx - BOUNDS[i]));
			}
		}
		seam = max(seam, 1.0 - smoothstep(0.012, 0.012 + w.x, du));
		base *= 1.0 - seam * 0.22 * (1.0 - smoothstep(0.05, 0.25, w.y));
		base *= 1.0 - 0.08 * hash(floor(vec2(mx / 2.9, UV.y / 2.8)) + house.a);
	} else if (mat == 2.0) {
		glass = 1.0;
	} else if (mat == 3.0) {
		base = pick(slot, 3.0) >= 0.85 ? lin(vec3(0.45, 0.3, 0.19)) : frame_tone(slot);
		rough = 0.6;
	} else if (mat == 5.0) {
		glass = 1.0;
		glass_slot = slot + 512.0;
		lit_share = 0.65;
	} else if (mat == 8.0) { // дальний фасад целиком рисунком
		float code = slot;
		bool end_wall = code >= 200.0;
		bool back = code >= 100.0 && !end_wall;
		float floors = mod(code, 100.0);
		float roof = 0.9 + 2.8 * floors;
		base = wall;
		if (UV.y < 0.9) {
			base = lin(vec3(0.54, 0.51, 0.47));
		} else if (UV.y > roof) {
			base = wall * 0.86;
			if (UV.y < roof + 0.2) { // та же линия, что у ближних моделей
				base = mix(base, COLOR.rgb * vec3(1.0, 0.43, 0.09), led());
				glow = lin(vec3(1.0, 0.69, 0.33)) * led() * 2.0;
			}
		} else if (!end_wall) {
			float f = floor((UV.y - 0.9) / 2.8);
			float fv = UV.y - 0.9 - f * 2.8;
			float mx = UV.x * (side == 0.0 ? 1.0 : side);
			int bay = 0;
			for (int i = 1; i < 6; i++) {
				if (mx >= BOUNDS[i]) {
					bay = i;
				}
			}
			float c = (BOUNDS[bay] + BOUNDS[bay + 1]) * 0.5;
			bool stair = bay == 2 && !back;
			vec2 p = vec2(mx - c, fv - (stair ? 2.3 : 1.55));
			vec2 half_size = stair ? vec2(0.65, 0.5) : vec2(0.75, 0.75);
			float there = stair && f > floors - 1.5 ? 0.0 : 1.0;
			float frame = rect(p, half_size + 0.06, w) * there;
			float pane = rect(p, half_size - 0.05, w) * (1.0 - rect(p, vec2(0.035, 2.0), w)) * there;
			base = mix(base, frame_tone(f * 16.0 + float(bay) + (back ? 8.0 : 0.0)), frame);
			glass = pane;
			stairwell = stair;
			glass_slot = f * 16.0 + float(bay) + (back ? 8.0 : 0.0);
		}
	} else if (mat == 9.0) { // рубероид со швами через метр
		float seam = 1.0 - smoothstep(0.02, 0.02 + w.x, abs(fract(UV.x) - 0.5));
		base = lin(vec3(0.24, 0.24, 0.25)) * (1.0 - seam * 0.35 * (1.0 - smoothstep(0.05, 0.3, w.x)));
		base *= 0.85 + 0.3 * hash(floor(UV * 0.7));
		rough = 0.95;
	} else if (mat == 10.0) { // подъезд: низ голубой до 1,45 м, верх белый
		float h = mod(UV.y + 0.001, 2.8);
		base = h < 1.45 ? lin(vec3(0.17, 0.56, 0.72)) : lin(vec3(0.86, 0.86, 0.83));
		base *= 0.92 + 0.08 * hash(floor(UV * 3.0));
		glow = base * 0.1;
	} else if (mat == 11.0) { // низ балкона
		float c = pick(mod(slot, 16.0), 7.0);
		base = c < 0.4 ? lin(vec3(0.5, 0.71, 0.66)) : (c < 0.8 ? lin(vec3(0.9, 0.89, 0.85)) : wall * 0.92);
	} else if (mat == 12.0) {
		glow = base * 0.1;
	} else if (mat == 13.0) { // двери квартир: железная, коричневая, старое дерево
		float c = pick(slot + floor(level * 1.7), 31.0);
		base = c < 0.45 ? lin(vec3(0.15, 0.15, 0.17)) : (c < 0.75 ? lin(vec3(0.36, 0.2, 0.13)) : lin(vec3(0.55, 0.4, 0.25)));
		if (c >= 0.75) {
			base *= 0.85 + 0.3 * hash(vec2(floor(UV.x * 18.0), 1.0));
		}
		rough = c < 0.45 ? 0.45 : 0.7;
		glow = base * 0.1;
	} else if (mat == 14.0) {
		glow = base * 0.1;
	} else if (mat == 17.0) {
		base = frame_tone(slot);
		rough = 0.6;
	} else if (mat == 18.0) { // решётки: чёрные, белые, ржавые, голубые
		float c = pick(slot, 43.0);
		base = lin(c < 0.5 ? vec3(0.18, 0.18, 0.2) : (c < 0.7 ? vec3(0.84, 0.84, 0.82) : (c < 0.88 ? vec3(0.45, 0.24, 0.16) : vec3(0.2, 0.42, 0.62))));
	} else if (mat == 19.0) {
		rough = 0.4;
	} else if (mat >= 20.0 && mat <= 22.0) { // D8: кремовая плитка; у Восхода (серый цвет стен) белые стены и бирюза
		bool white = max(paint.r, max(paint.g, paint.b)) - min(paint.r, min(paint.g, paint.b)) < 0.08;
		if (mat == 20.0) {
			vec2 t = abs(fract(UV / 0.6) - 0.5);
			float joint = smoothstep(0.47, 0.5, max(t.x, t.y)) * (1.0 - smoothstep(0.03, 0.15, w.x + w.y));
			base = wall * (1.0 - 0.15 * joint);
		} else if (mat == 21.0) {
			base = white ? lin(vec3(0.16, 0.62, 0.62)) * (0.6 + COLOR.r * 3.0) : base;
		} else {
			base = white ? wall : base;
		}
	} else if (mat == 23.0) { // панели с галькой, швы через 3 м
		base *= 0.82 + 0.36 * mix(hash(floor(UV * 14.0)), 0.5, smoothstep(0.03, 0.15, w.x + w.y));
		float du = abs(mod(UV.x, 3.0) - 1.5);
		base *= 1.0 - 0.2 * (1.0 - smoothstep(0.012, 0.012 + w.x, 1.5 - du)) * (1.0 - smoothstep(0.05, 0.25, w.x));
	} else if (mat == 24.0) { // волнистый лист
		base *= mix(0.78 + 0.3 * abs(sin(UV.x * 3.14159 / 0.16)), 0.97, smoothstep(0.02, 0.08, w.x));
		rough = 0.55;
	} else if (mat == 25.0) { // карниз: днём светлый короб, вечером светится
		base = mix(lin(vec3(0.8, 0.78, 0.72)), base, led());
		glow = base * led() * 2.0;
	} else if (mat == 26.0) {
		glass = 1.0;
		stairwell = true;
	} else if (mat == 28.0) { // новостройки: гладкая светлая стена
		base = mix(wall, vec3(0.8), 0.35) * COLOR.rgb;
		rough = 0.75;
	} else if (mat == 29.0) { // табличка подъезда: белая цифра на синем
		vec2 p = (UV - vec2(0.5)) * vec2(0.44, 0.34); // метры от середины таблички
		int bits = DIGITS[number];
		float ink = 0.0;
		vec2 at[7] = vec2[7](vec2(0.0, 0.11), vec2(0.055, 0.055), vec2(0.055, -0.055), vec2(0.0, -0.11),
				vec2(-0.055, -0.055), vec2(-0.055, 0.055), vec2(0.0, 0.0));
		for (int i = 0; i < 7; i++) {
			if ((bits & (1 << i)) != 0) {
				bool flat_bar = i == 0 || i == 3 || i == 6;
				ink = max(ink, rect(p - at[i], flat_bar ? vec2(0.07, 0.018) : vec2(0.018, 0.07), fwidth(p)));
			}
		}
		base = mix(base, lin(vec3(0.95)), ink);
		glow = base * night * 0.6;
	} else if (mat == 30.0) { // лампа над дверью горит всю ночь
		glow = base * night * 4.0;
	} else if (mat == 27.0) { // щели и решётки башни: светятся изнутри
		glow = lin(vec3(1.0, 0.8, 0.55)) * night * stair_lamp(slot) * (0.15 + 0.5 * step(0.5, base.r));
	}
	if (glass > 0.0) {
		vec3 tone = lin(vec3(0.19, 0.29, 0.41)) * (0.75 + 0.5 * pick(glass_slot, 13.0));
		base = mix(base, tone, glass);
		rough = mix(rough, 0.08, glass);
		metal = 0.35 * glass;
		float on = step(1.0 - awake() * lit_share, pick(glass_slot, 17.0));
		if (stairwell) {
			on = stair_lamp(glass_slot) * 0.6;
		}
		on *= night * glass;
		vec3 tint = mix(vec3(1.0, 0.72, 0.38), vec3(0.85, 0.9, 1.0), step(0.8, pick(glass_slot, 19.0)));
		glow += lin(tint) * on * 1.4;
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = glow;
}
