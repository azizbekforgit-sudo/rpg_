extends RefCounted
## Значки карты рисунками: один набор для мини-карты (hud.gd) и большой карты (bigmap.gd). Рисует кодом, картинок нет.
## Системы отдают map_marks(): {icon, pos, color, name}. Старое поле text понимаем, пока все не перешли.

const DARK := Color(0.055, 0.067, 0.086, 0.95)
const DONE := Color(0.62, 0.65, 0.70)
## у каждого вида свой цвет: на карте их отличают раньше, чем рисунок
const COLORS := {
	story = Color("ffc42e"), osh = Color("e8894a"), race = Color("f4f6f8"), fire = Color("ff5a36"), birthday = Color("ff86c0"),
	case = Color("ff9a2e"), shop = Color("9ecc6b"), market = Color("c792ff"), repair = Color("5cc7eb"), showroom = Color("4f9dff"),
	courier = Color("c99a63"), fare = Color("ffe27a"), police = Color("5b8cff"), station = Color("8fe0d0"), hokim = Color("e8d9a8"),
	heli = Color("ff7361"), taxi = Color("ffc42e"), ride = Color("7fe08a"), yard = Color("72dc80"), garden = Color("72dc80"),
	goal = Color("ff4fa1"), place = Color("c3cad6"),
}
const OLD := {"К": "courier", "Т": "fare", "П": "police", "Д": "yard", "С": "garden"}


## метка любой системы -> {icon, text, pos: Vector2 м, color, r, name, done, id, stick, small}
static func take(m: Dictionary, r := 9.0) -> Dictionary:
	var text := str(m.get("text", ""))
	var icon := str(m.get("icon", OLD.get(text, "story" if text.is_valid_int() else "")))
	if icon != "" and not COLORS.has(icon) and not icon.begins_with("w:"):
		icon = ""
	return make(icon, Vector2(m.pos.x, m.pos.z), r, {text = text, color = COLORS.get(icon, m.get("color", Color.WHITE)),
		name = str(m.get("name", "")), done = m.get("done", false), id = str(m.get("id", ""))})


## stick: вне круга мини-карты прижать к краю; small: на общем виде большой карты не показывать
static func make(icon: String, at: Vector2, r: float, more := {}) -> Dictionary:
	var out := {icon = icon, text = "", pos = at, color = COLORS.get(icon, Color.WHITE), r = r, name = "", done = false, id = "", stick = false, small = false}
	out.merge(more, true)
	return out


static func draw(on: Control, c: Vector2, r: float, m: Dictionary) -> void:
	var color: Color = DONE if m.done else m.color
	if m.icon == "place" or m.icon == "" and m.text in ["", "•"]: # просто точка
		var dot := r if m.icon == "" else r * 0.5
		on.draw_circle(c, dot + 1.5, Color(0, 0, 0, 0.6))
		on.draw_circle(c, dot, color)
		return
	if m.icon == "case": # «!» в оранжевом круге
		on.draw_circle(c, r + 1.5, Color(0, 0, 0, 0.6))
		on.draw_circle(c, r, color)
		_poly(on, c, r, [-0.17, -0.66, 0.17, -0.66, 0.09, 0.18, -0.09, 0.18], Color.WHITE)
		on.draw_circle(c + Vector2(0, 0.48) * r, r * 0.14, Color.WHITE)
		return
	on.draw_circle(c, r + 1.0, Color(0, 0, 0, 0.5))
	on.draw_circle(c, r, DARK)
	on.draw_arc(c, r, 0, TAU, 28, color, maxf(1.5, r * 0.14), true)
	if m.icon == "":
		var font := ThemeDB.fallback_font
		var fs := int(r * 1.2)
		on.draw_string(font, c + Vector2(-r, fs * 0.36), m.text, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, color)
	else:
		_glyph(on, c, r * 0.66, m.icon, color)
	if m.done: # галочка
		var k := c + Vector2(0.72, 0.72) * r
		on.draw_circle(k, r * 0.46, Color("3aa655"))
		on.draw_polyline(PackedVector2Array([k + Vector2(-0.24, 0.0) * r, k + Vector2(-0.05, 0.2) * r, k + Vector2(0.26, -0.18) * r]), Color.WHITE, maxf(1.5, r * 0.13), true)


static func _poly(on: Control, c: Vector2, s: float, xy: Array, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		pts.append(c + Vector2(xy[i], xy[i + 1]) * s)
	on.draw_colored_polygon(pts, color)


static func _rect(on: Control, c: Vector2, s: float, x: float, y: float, w: float, h: float, color: Color) -> void:
	on.draw_rect(Rect2(c + Vector2(x, y) * s, Vector2(w, h) * s), color)


static func _line(on: Control, c: Vector2, s: float, x1: float, y1: float, x2: float, y2: float, color: Color, thick := 0.2) -> void:
	on.draw_line(c + Vector2(x1, y1) * s, c + Vector2(x2, y2) * s, color, maxf(1.2, thick * s), true)


## машина сбоку
static func _car(on: Control, c: Vector2, s: float, y: float, color: Color) -> void:
	_rect(on, c, s, -1.0, y, 2.0, 0.5, color)
	_poly(on, c, s, [-0.62, y, -0.4, y - 0.42, 0.35, y - 0.42, 0.62, y], color)
	for x: float in [-0.52, 0.52]:
		on.draw_circle(c + Vector2(x, y + 0.52) * s, s * 0.25, DARK)
		on.draw_circle(c + Vector2(x, y + 0.52) * s, s * 0.17, color)


## рисунок в круге: c середина, s половина размера, y вниз
static func _glyph(on: Control, c: Vector2, s: float, icon: String, color: Color) -> void:
	match icon:
		"story": # шашечки такси
			_rect(on, c, s, -1.0, -0.5, 2.0, 1.0, color)
			for i in 4:
				_rect(on, c, s, -1.0 + i * 0.5, -0.5 if i % 2 == 0 else 0.0, 0.5, 0.5, DARK)
		"osh": # казан и пар
			_poly(on, c, s, [-0.85, 0.0, 0.85, 0.0, 0.72, 0.45, 0.4, 0.78, -0.4, 0.78, -0.72, 0.45], color)
			_line(on, c, s, -1.05, -0.02, 1.05, -0.02, color, 0.22)
			for x: float in [-0.4, 0.0, 0.4]:
				_line(on, c, s, x, -0.3, x + 0.12, -0.8, color, 0.14)
		"race": # клетчатый флаг
			_line(on, c, s, -0.75, -0.95, -0.75, 1.0, color, 0.18)
			_rect(on, c, s, -0.7, -0.9, 1.6, 1.05, color)
			for i in 6:
				if (i % 3 + i / 3) % 2 == 0:
					_rect(on, c, s, -0.7 + (i % 3) * 0.533, -0.9 + (i / 3) * 0.525, 0.533, 0.525, DARK)
		"fire":
			_poly(on, c, s, [0.0, -1.1, 0.5, -0.35, 0.78, 0.25, 0.46, 0.9, -0.46, 0.9, -0.78, 0.25, -0.42, -0.25], color)
			on.draw_circle(c + Vector2(0, 0.42) * s, s * 0.3, Color(1.0, 0.9, 0.5))
		"birthday": # торт со свечой
			_rect(on, c, s, -0.9, 0.2, 1.8, 0.65, color)
			_rect(on, c, s, -0.58, -0.25, 1.16, 0.4, color)
			_line(on, c, s, 0.0, -0.3, 0.0, -0.68, Color.WHITE, 0.16)
			on.draw_circle(c + Vector2(0, -0.86) * s, s * 0.17, Color("ffc42e"))
		"shop": # корзинка
			_poly(on, c, s, [-0.95, -0.1, 0.95, -0.1, 0.62, 0.8, -0.62, 0.8], color)
			on.draw_arc(c + Vector2(0, -0.1) * s, s * 0.6, PI, TAU, 14, color, maxf(1.2, s * 0.17), true)
			for x: float in [-0.3, 0.3]:
				_line(on, c, s, x, 0.1, x * 0.8, 0.6, DARK, 0.14)
		"market": # прилавок под навесом
			_poly(on, c, s, [-0.7, -0.85, 0.7, -0.85, 1.0, -0.2, -1.0, -0.2], color)
			for x: float in [-0.3, 0.3]:
				_line(on, c, s, x * 0.75, -0.85, x * 1.1, -0.2, DARK, 0.14)
			_line(on, c, s, -0.78, -0.2, -0.78, 0.85, color, 0.15)
			_line(on, c, s, 0.78, -0.2, 0.78, 0.85, color, 0.15)
			_rect(on, c, s, -0.85, 0.25, 1.7, 0.32, color)
		"repair": # гаечный ключ
			_line(on, c, s, -0.7, 0.75, 0.3, -0.25, color, 0.34)
			on.draw_arc(c + Vector2(0.5, -0.45) * s, s * 0.38, -PI / 4 + 0.75, -PI / 4 + TAU - 0.75, 18, color, maxf(1.5, s * 0.27), true)
		"showroom": # машина под крышей
			_line(on, c, s, -1.0, -0.45, 0.0, -0.95, color, 0.18)
			_line(on, c, s, 0.0, -0.95, 1.0, -0.45, color, 0.18)
			_car(on, c, s * 0.85, 0.2, color)
		"courier": # коробка с лентой
			_rect(on, c, s, -0.8, -0.65, 1.6, 1.45, color)
			_rect(on, c, s, -0.16, -0.65, 0.32, 0.65, DARK)
			_line(on, c, s, -0.8, -0.3, 0.8, -0.3, DARK, 0.1)
		"fare": # человечек
			on.draw_circle(c + Vector2(0, -0.5) * s, s * 0.38, color)
			_poly(on, c, s, [-0.68, 0.9, -0.62, 0.3, -0.34, 0.02, 0.34, 0.02, 0.62, 0.3, 0.68, 0.9], color)
		"police": # звезда
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * s * (1.05 if i % 2 == 0 else 0.46))
			on.draw_colored_polygon(pts, color)
		"station": # поезд спереди
			_poly(on, c, s, [-0.68, 0.6, -0.68, -0.6, -0.4, -0.92, 0.4, -0.92, 0.68, -0.6, 0.68, 0.6], color)
			_rect(on, c, s, -0.46, -0.5, 0.92, 0.48, DARK)
			for x: float in [-0.36, 0.36]:
				on.draw_circle(c + Vector2(x, 0.3) * s, s * 0.13, DARK)
			_line(on, c, s, -0.5, 0.62, -0.78, 1.0, color, 0.15)
			_line(on, c, s, 0.5, 0.62, 0.78, 1.0, color, 0.15)
		"hokim": # здание с колоннами
			_poly(on, c, s, [0.0, -0.95, 1.0, -0.35, -1.0, -0.35], color)
			for x: float in [-0.72, -0.14, 0.44]:
				_rect(on, c, s, x, -0.22, 0.28, 0.8, color)
			_rect(on, c, s, -1.0, 0.62, 2.0, 0.25, color)
		"heli":
			_line(on, c, s, -1.0, -0.72, 0.8, -0.72, color, 0.16)
			_line(on, c, s, -0.15, -0.7, -0.15, -0.3, color, 0.15)
			on.draw_circle(c + Vector2(-0.2, 0.12) * s, s * 0.5, color)
			_line(on, c, s, 0.1, 0.0, 1.0, -0.12, color, 0.22)
			_line(on, c, s, 1.0, -0.4, 1.0, 0.15, color, 0.15)
			_line(on, c, s, -0.8, 0.82, 0.45, 0.82, color, 0.15)
		"taxi": # машина с фонарём на крыше
			_car(on, c, s, 0.05, color)
			_rect(on, c, s, -0.26, -0.68, 0.48, 0.24, Color.WHITE)
		"ride": # велосипед
			for x: float in [-0.58, 0.58]:
				on.draw_arc(c + Vector2(x, 0.32) * s, s * 0.4, 0, TAU, 18, color, maxf(1.2, s * 0.14), true)
			for l: Array in [[-0.58, 0.32, -0.2, -0.35], [-0.2, -0.35, 0.38, -0.35], [0.38, -0.35, 0.0, 0.32], [0.0, 0.32, -0.58, 0.32], [0.58, 0.32, 0.32, -0.65], [0.32, -0.65, 0.62, -0.65], [-0.36, -0.5, -0.05, -0.5]]:
				_line(on, c, s, l[0], l[1], l[2], l[3], color, 0.14)
		"yard", "garden": # дерево
			_rect(on, c, s, -0.13, 0.2, 0.26, 0.75, color)
			on.draw_circle(c + Vector2(0, -0.25) * s, s * 0.62, color)
		"goal": # мишень
			on.draw_arc(c, s * 0.72, 0, TAU, 24, color, maxf(1.5, s * 0.24), true)
			on.draw_circle(c, s * 0.28, color)
