shader_type spatial;
// Непрозрачное окно дома. INSTANCE_CUSTOM.x = 1: светлое окно карты, оно горит чаще. Вечером у каждого окна свой тон.
// INSTANCE_CUSTOM.y = 1: ряд окон высокого дома вдали одной коробкой (City.ROW), COLOR тогда цвет стены между ними.
uniform float night = 0.0;      // 0 день, 1 ночь: ставит night.gd через City.set_night
uniform float power = 2.2;      // яркость горящего окна ночью
uniform float power_day = 0.3;
uniform float often = 0.8;      // доля горящих из светлых окон ночью
uniform float seldom = 0.22;    // доля горящих из тёмных окон ночью
varying flat vec4 pick;         // три случайных числа окна, 1 = стоит вертикально
varying flat float bright;
varying flat float row;         // сколько окон в ряду, 0 = обычное окно
varying flat vec3 spot;
varying vec2 pane;              // 0..1 по стеклу, y вверх
varying vec3 wnorm;

const float PITCH = 1.8;        // м между окнами ряда
const float WIDE = 0.375;       // половина окна в долях шага

float random(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	vec3 s = max(vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)), vec3(0.00001));
	wnorm = normalize(mat3(MODEL_MATRIX) * (NORMAL / (s * s)));
	vec3 o = floor(MODEL_MATRIX[3].xyz * 4.0 + vec3(0.5));
	pick = vec4(random(o), random(o + vec3(17.0)), random(o + vec3(59.0)), abs(wnorm.y) < 0.5 ? 1.0 : 0.0);
	bright = INSTANCE_CUSTOM.x;
	row = INSTANCE_CUSTOM.y > 0.5 ? max(1.0, floor(s.x / PITCH + 0.5)) : 0.0;
	spot = o;
	vec3 a = abs(NORMAL);
	vec3 u = MODEL_MATRIX[0].xyz / s.x;
	vec3 v = MODEL_MATRIX[1].xyz / s.y;
	vec2 p = VERTEX.xy;
	if (a.y > max(a.x, a.z)) {
		v = MODEL_MATRIX[2].xyz / s.z;
		p = VERTEX.xz;
	} else if (a.x > a.z) {
		u = MODEL_MATRIX[2].xyz / s.z;
		p = VERTEX.zy;
	}
	if (abs(u.y) > abs(v.y)) {
		p = p.yx;
		v = u;
	}
	p.y *= v.y < 0.0 ? -1.0 : 1.0;
	pane = p + vec2(0.5);
	NORMAL = normalize(NORMAL / s);
}

void fragment() {
	vec4 dice = pick;
	vec2 at = pane;
	float glass = 1.0;
	if (row > 0.5) {
		float n = pane.x * row;
		float w = fwidth(n);
		vec3 o = spot + vec3(floor(clamp(n, 0.0, row - 0.01)) * 7.0, 0.0, 0.0);
		dice = vec4(random(o), random(o + vec3(17.0)), random(o + vec3(59.0)), pick.w);
		at.x = (fract(n) - 0.5) * 0.5 / WIDE + 0.5;
		glass = 1.0 - smoothstep(WIDE - w, WIDE + w, abs(fract(n) - 0.5));
		glass = mix(glass, WIDE * 2.0, smoothstep(0.3, 0.8, w)); // окно меньше пикселя: ровный тон
	}
	float share = bright > 0.5 ? mix(0.35, often, night) : seldom * night;
	float on = step(dice.x, share) * dice.w;
	// шторы: у каждого окна раздвинуты по-своему
	float open = 0.22 + dice.y * 0.3;
	float curtain = smoothstep(open - 0.03, open + 0.03, abs(at.x - 0.5)) * step(0.35, dice.z) * dice.w;
	vec3 dark = bright > 0.5 ? vec3(0.03, 0.045, 0.08) : (row > 0.5 ? vec3(0.027, 0.054, 0.107) : COLOR.rgb);
	vec3 warm = mix(vec3(1.0, 0.6, 0.27), vec3(1.0, 0.8, 0.52), dice.y);
	vec3 tone = dice.z > 0.9 ? vec3(0.62, 0.8, 1.0) : warm; // у десятой части холодная лампа
	ALBEDO = mix(COLOR.rgb, mix(dark, vec3(0.3, 0.28, 0.25), curtain * 0.3) * (1.0 - on * 0.5), glass);
	EMISSION = tone * on * mix(power_day, power, night) * (0.6 + 0.4 * dice.z) * mix(0.7, 1.0, pane.y) * (1.0 - curtain * 0.35) * glass;
	vec3 bend = wnorm + (pick.xyz - vec3(0.5)) * 0.035; // стёкла стоят не идеально ровно, отражения разные
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(bend), 0.0)).xyz);
	ROUGHNESS = mix(0.85, mix(0.07, 0.5, curtain * 0.4), glass);
	SPECULAR = mix(0.3, 0.8, glass);
}
