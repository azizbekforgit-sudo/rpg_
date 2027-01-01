extends RefCounted
## Значки карты: круг цветом вида, тёмная обводка, тёмный рисунок внутри. Один набор для мини-карты (minimap.gd) и большой карты (bigmap.gd).
## Рисует кодом, картинок нет. Цвета общие со всем экраном: ui_colors.gd.
## Системы отдают map_marks(): {icon, pos, color, name}. Старое поле text понимаем, пока все не перешли.

const INK := UiColors.INK
const DONE := Color(0.62, 0.65, 0.70)
const MINE := Color("e9edf0") ## свой транспорт и просто места
## цвет говорит, что за дело, рисунок: какое именно. "w:": места работы (work.gd)
const COLORS := {
	"goal": UiColors.GOAL, "story": UiColors.GOAL, "osh": UiColors.GOAL, "race": UiColors.GOAL, "fire": UiColors.GOAL, "birthday": UiColors.GOAL,
	"courier": UiColors.GOAL, "garden": UiColors.GOAL, "yard": UiColors.GOAL, "w:build": UiColors.GOAL, "w:fire": UiColors.GOAL,
	"case": UiColors.CASE, "fare": UiColors.FARE, "own": UiColors.OWN,
	"shop": UiColors.SHOP, "cafe": UiColors.SHOP, "market": UiColors.SHOP,
	"repair": UiColors.SERVICE, "showroom": UiColors.SERVICE,
	"police": UiColors.POLICE, "w:police": UiColors.POLICE,
	"taxi": MINE, "ride": MINE, "heli": MINE, "w:car": MINE, "w:mine": MINE, "station": MINE, "hokim": MINE, "place": MINE,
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


## shut: место сейчас закрыто для игрока, значок серый
static func draw(on: Control, c: Vector2, r: float, m: Dictionary) -> void:
	var color: Color = DONE if m.done or m.get("shut", false) else (COLORS[m.icon] if (m.icon as String).begins_with("w:") and COLORS.has(m.icon) else m.color)
	var edge := maxf(1.5, r * 0.16)
	if m.icon == "place" or m.icon == "" and m.text in ["", "•"]: # просто точка
		var dot := r if m.icon == "" else r * 0.5
		on.draw_circle(c, dot + edge, INK, true, -1.0, true)
		on.draw_circle(c, dot, color, true, -1.0, true)
		return
	on.draw_circle(c, r + edge, INK, true, -1.0, true)
	on.draw_circle(c, r, color, true, -1.0, true)
	if m.icon == "":
		var font := ThemeDB.fallback_font
		var fs := int(r * 1.2)
		on.draw_string(font, c + Vector2(-r, fs * 0.36), m.text, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, INK)
	else:
		_glyph(on, c, r * 0.6, (m.icon as String).trim_prefix("w:"), INK, color)
	if m.done: # галочка
		var k := c + Vector2(0.72, 0.72) * r
		on.draw_circle(k, r * 0.46, UiColors.SHOP, true, -1.0, true)
		on.draw_polyline(PackedVector2Array([k + Vector2(-0.24, 0.0) * r, k + Vector2(-0.05, 0.2) * r, k + Vector2(0.26, -0.18) * r]), INK, maxf(1.5, r * 0.13), true)


static func _poly(on: Control, c: Vector2, s: float, xy: Array, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		pts.append(c + Vector2(xy[i], xy[i + 1]) * s)
	on.draw_colored_polygon(pts, color)


static func _rect(on: Control, c: Vector2, s: float, x: float, y: float, w: float, h: float, color: Color) -> void:
	on.draw_rect(Rect2(c + Vector2(x, y) * s, Vector2(w, h) * s), color)


static func _line(on: Control, c: Vector2, s: float, x1: float, y1: float, x2: float, y2: float, color: Color, thick := 0.2) -> void:
	on.draw_line(c + Vector2(x1, y1) * s, c + Vector2(x2, y2) * s, color, maxf(1.2, thick * s), true)


## верхняя половина круга
static func _half(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 13:
		pts.append(c + Vector2.from_angle(PI + i * PI / 12.0) * r)
	return pts


## машина сбоку
static func _car(on: Control, c: Vector2, s: float, y: float, color: Color, back: Color) -> void:
	_rect(on, c, s, -1.0, y, 2.0, 0.5, color)
	_poly(on, c, s, [-0.62, y, -0.4, y - 0.42, 0.35, y - 0.42, 0.62, y], color)
	for x: float in [-0.52, 0.52]:
		on.draw_circle(c + Vector2(x, y + 0.52) * s, s * 0.3, back)
		on.draw_circle(c + Vector2(x, y + 0.52) * s, s * 0.2, color)


## рисунок в круге: c середина, s половина размера, y вниз; color чем рисуем, back цвет круга под рисунком
static func _glyph(on: Control, c: Vector2, s: float, icon: String, color: Color, back: Color) -> void:
	match icon:
		"story": # шашечки такси
			for i: int in range(0, 9, 2):
				_rect(on, c, s, -0.81 + (i % 3) * 0.54, -0.81 + (i / 3) * 0.54, 0.54, 0.54, color)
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
					_rect(on, c, s, -0.7 + (i % 3) * 0.533, -0.9 + (i / 3) * 0.525, 0.533, 0.525, back)
		"fire":
			_poly(on, c, s, [0.0, -1.1, 0.5, -0.35, 0.78, 0.25, 0.46, 0.9, -0.46, 0.9, -0.78, 0.25, -0.42, -0.25], color)
			on.draw_circle(c + Vector2(0, 0.42) * s, s * 0.3, back)
		"birthday": # торт со свечой
			_rect(on, c, s, -0.9, 0.2, 1.8, 0.65, color)
			_rect(on, c, s, -0.58, -0.25, 1.16, 0.4, color)
			_line(on, c, s, 0.0, -0.3, 0.0, -0.68, color, 0.16)
			on.draw_circle(c + Vector2(0, -0.86) * s, s * 0.17, color)
		"case": # «!»
			_poly(on, c, s, [-0.24, -1.05, 0.24, -1.05, 0.15, 0.3, -0.15, 0.3], color)
			on.draw_circle(c + Vector2(0, 0.76) * s, s * 0.23, color)
		"own": # флажок: своя точка
			_line(on, c, s, -0.5, -0.9, -0.5, 1.0, color, 0.22)
			_poly(on, c, s, [-0.45, -0.95, 0.85, -0.42, -0.45, 0.12], color)
		"shop": # тележка
			_line(on, c, s, -1.05, -0.75, -0.7, -0.75, color, 0.18)
			_line(on, c, s, -0.7, -0.75, -0.38, 0.42, color, 0.18)
			_line(on, c, s, -0.38, 0.42, 0.72, 0.42, color, 0.18)
			_poly(on, c, s, [-0.62, -0.48, 0.98, -0.48, 0.76, 0.18, -0.44, 0.18], color)
			for x: float in [-0.24, 0.58]:
				on.draw_circle(c + Vector2(x, 0.76) * s, s * 0.17, color)
		"cafe": # чашка
			_poly(on, c, s, [-0.85, -0.5, 0.5, -0.5, 0.5, 0.25, 0.2, 0.6, -0.55, 0.6, -0.85, 0.25], color)
			on.draw_arc(c + Vector2(0.52, -0.12) * s, s * 0.32, -PI / 2, PI / 2, 12, color, maxf(1.2, s * 0.18), true)
		"build": # каска
			on.draw_colored_polygon(_half(c + Vector2(0, 0.3) * s, s * 0.8), color)
			_rect(on, c, s, -1.05, 0.36, 2.1, 0.24, color)
			_line(on, c, s, 0.0, -0.45, 0.0, 0.2, back, 0.14)
		"market": # прилавок под навесом
			_poly(on, c, s, [-0.7, -0.85, 0.7, -0.85, 1.0, -0.2, -1.0, -0.2], color)
			for x: float in [-0.3, 0.3]:
				_line(on, c, s, x * 0.75, -0.85, x * 1.1, -0.2, back, 0.14)
			_line(on, c, s, -0.78, -0.2, -0.78, 0.85, color, 0.15)
			_line(on, c, s, 0.78, -0.2, 0.78, 0.85, color, 0.15)
			_rect(on, c, s, -0.85, 0.25, 1.7, 0.32, color)
		"repair": # гаечный ключ
			_line(on, c, s, -0.7, 0.75, 0.3, -0.25, color, 0.34)
			on.draw_arc(c + Vector2(0.5, -0.45) * s, s * 0.38, -PI / 4 + 0.75, -PI / 4 + TAU - 0.75, 18, color, maxf(1.5, s * 0.27), true)
		"showroom":
			_car(on, c, s, -0.05, color, back)
		"courier": # коробка с лентой
			_rect(on, c, s, -0.8, -0.65, 1.6, 1.45, color)
			_rect(on, c, s, -0.16, -0.65, 0.32, 0.65, back)
			_line(on, c, s, -0.8, -0.3, 0.8, -0.3, back, 0.1)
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
			_rect(on, c, s, -0.46, -0.5, 0.92, 0.48, back)
			for x: float in [-0.36, 0.36]:
				on.draw_circle(c + Vector2(x, 0.3) * s, s * 0.13, back)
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
		"car", "mine":
			_car(on, c, s, -0.05, color, back)
		"taxi": # машина с фонарём на крыше
			_car(on, c, s, 0.05, color, back)
			_rect(on, c, s, -0.26, -0.68, 0.48, 0.24, color)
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
