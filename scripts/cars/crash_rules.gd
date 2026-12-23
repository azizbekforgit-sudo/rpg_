class_name CrashRules
## Чистые правила аварии: Impact (удар без мячика), Dents (что мнётся), DamageService (журнал).
## Всё в studs, вид сверху. Кузов: {pos, look, hw, hl, vel: Vector3, mass: 1.0 = Gentra}.

const BOUNCE := 0.08
const MAX_SPIN := 2.5
const MAX_UP := 8.0
const GLANCE := 0.5
const SCRAPE := 0.15
const RUB := 0.2
const CORNER := 1.5
const ROLLBACK := 2.5

const THRESHOLD := 9.0 ## dv меньше: следов нет
const MAX_DEPTH := 2.2
const SPILL := 0.35
const STEAM_FRONT := 2.0
const WOUNDED := 0.85
const RING := ["F", "FR", "R", "BR", "B", "BL", "L", "FL"]
const DIR := {F = Vector2(0, -1), FR = Vector2(1, -1), R = Vector2(1, 0), BR = Vector2(1, 1),
	B = Vector2(0, 1), BL = Vector2(-1, 1), L = Vector2(-1, 0), FL = Vector2(-1, -1)}


static func body(pos: Vector3, look: Vector3, hw: float, hl: float, vel: Vector3, mass: float) -> Dictionary:
	var flat := Vector3(look.x, 0, look.z)
	return {pos = pos, look = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD, hw = hw, hl = hl, vel = vel, mass = mass}


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


static func right_of(b: Dictionary) -> Vector3:
	return Vector3(-b.look.z, 0, b.look.x)


# ===== Impact =====

## зона по стенкам кузова: удар в переднюю дверь это R, а не FR
static func zone(b: Dictionary, point: Vector3) -> String:
	var d: Vector3 = point - b.pos
	var x := d.dot(right_of(b))
	var z := d.dot(b.look)
	var side: float = b.hw - absf(x)
	var finish: float = b.hl - absf(z)
	var lr := "R" if x > 0 else "L"
	var fb := "F" if z > 0 else "B"
	if side < CORNER and finish < CORNER:
		return fb + lr
	return lr if side < finish else fb


static func _inside(b: Dictionary, p: Vector3, skin: float) -> bool:
	var d: Vector3 = p - b.pos
	return absf(d.dot(right_of(b))) <= b.hw + skin and absf(d.dot(b.look)) <= b.hl + skin


static func _edge(b: Dictionary) -> Array:
	var r: Vector3 = right_of(b) * b.hw
	var f: Vector3 = b.look * b.hl
	var c := [b.pos + r + f, b.pos - r + f, b.pos - r - f, b.pos + r - f]
	var out := []
	for i in 4:
		for n in 12:
			out.append((c[i] as Vector3).lerp(c[(i + 1) % 4], n / 12.0))
	return out


static func _reach(b: Dictionary, axis: Vector3) -> float:
	return b.hl * absf(axis.dot(b.look)) + b.hw * absf(axis.dot(right_of(b)))


## пересекаются ли кузова сверху
static func touching(a: Dictionary, b: Dictionary, margin: float) -> bool:
	var d := _flat(b.pos - a.pos)
	for axis: Vector3 in [a.look, right_of(a), b.look, right_of(b)]:
		if absf(d.dot(axis)) > _reach(a, axis) + _reach(b, axis) + margin:
			return false
	return true


## с какой стороны пришла помеха: push = на сколько изменилась скорость
static func side(b: Dictionary, push: Vector3) -> String:
	var dir := -_flat(push).normalized()
	var x := absf(dir.dot(right_of(b)))
	var z := absf(dir.dot(b.look))
	var reach := minf(b.hw / maxf(x, 1e-6), b.hl / maxf(z, 1e-6))
	return zone(b, b.pos + dir * reach)


## [точка касания, нормаль от a к b]
static func contact(a: Dictionary, b: Dictionary) -> Array:
	var d := _flat(b.pos - a.pos)
	var best := INF
	var normal: Vector3 = a.look
	for axis: Vector3 in [a.look, right_of(a), b.look, right_of(b)]:
		var along := d.dot(axis)
		var overlap := _reach(a, axis) + _reach(b, axis) - absf(along)
		if overlap < best:
			best = overlap
			normal = -axis if along < 0 else axis
	var sum := Vector3.ZERO
	var n := 0
	for pair: Array in [[a, b], [b, a]]:
		for p: Vector3 in _edge(pair[0]):
			if _inside(pair[1], p, 0.3):
				sum += p
				n += 1
	if n > 0:
		return [sum / n, normal]
	var x := clampf(d.dot(right_of(a)), -a.hw, a.hw)
	var z := clampf(d.dot(a.look), -a.hl, a.hl)
	return [a.pos + right_of(a) * x + a.look * z, normal]


## aim: 1 лоб, 0 вдоль борта
static func _after(b: Dictionary, change: Vector3, point: Vector3, aim: float) -> Dictionary:
	var r: Vector3 = point - b.pos
	var inertia: float = (pow(2 * b.hw, 2) + pow(2 * b.hl, 2)) / 12.0
	var spin := clampf(aim * (r.z * change.x - r.x * change.z) / inertia, -MAX_SPIN, MAX_SPIN)
	var vel: Vector3 = b.vel + change
	return {vel = Vector3(vel.x, minf(vel.y, MAX_UP), vel.z), spin = spin, dv = change.length(), zone = zone(b, point)}


## [изменение скорости или null, aim]
static func _exchange(relative: Vector3, normal: Vector3, bounce: float) -> Array:
	var closing := relative.dot(normal)
	if closing <= 0:
		return [null, 0.0]
	var along := relative - normal * closing
	var change := -normal * closing * (1 + bounce)
	var speed := along.length()
	if speed > 0.01:
		var lost := speed * SCRAPE if closing < GLANCE * relative.length() else minf(speed, RUB * closing)
		change -= along / speed * lost
	return [change, pow(closing / relative.length(), 2)]


## две машины: [a, b]; []: не сближаются
static func resolve(a: Dictionary, b: Dictionary) -> Array:
	var c := contact(a, b)
	var e := _exchange(_flat(a.vel - b.vel), c[1], BOUNCE)
	if e[0] == null:
		return []
	var total: float = a.mass + b.mass
	return [_after(a, e[0] * (b.mass / total), c[0], e[1]), _after(b, -e[0] * (a.mass / total), c[0], e[1])]


## стена или дерево; normal из машины в стену; {}: не сближается
static func wall(a: Dictionary, point: Vector3, normal: Vector3) -> Dictionary:
	var n := _flat(normal).normalized()
	var closing := _flat(a.vel).dot(n)
	var e := _exchange(_flat(a.vel), n, minf(BOUNCE, ROLLBACK / maxf(closing, 1e-3)))
	return _after(a, e[0], point, e[1]) if e[0] != null else {}


# ===== DamageService =====

static func depth(dv: float) -> float:
	if not dv > THRESHOLD:
		return 0.0
	return 0.12 + 2.0 * pow(clampf((dv - THRESHOLD) / 90.0, 0, 1), 0.8)


static func merge(old: float, new: float) -> float:
	return minf(MAX_DEPTH, maxf(old, new) + SPILL * minf(old, new))


## list: [{zone, depth, seed}]; главная зона получает всю глубину, две соседние 35 %
static func apply(list: Array, at_zone: String, dv: float, rnd: int) -> bool:
	var i := RING.find(at_zone)
	var d := depth(dv)
	if i < 0 or d == 0:
		return false
	var puts := [[at_zone, d, rnd], [RING[(i + 1) % 8], d * SPILL, rnd + 1], [RING[(i + 7) % 8], d * SPILL, rnd + 2]]
	for p: Array in puts:
		var found := false
		for h: Dictionary in list:
			if h.zone == p[0]:
				h.depth = merge(h.depth, p[1])
				found = true
				break
		if not found:
			list.append({zone = p[0], depth = p[1], seed = p[2]})
	return true


static func front(list: Array) -> float:
	var sum := 0.0
	for h: Dictionary in list:
		if h.zone in ["F", "FL", "FR"]:
			sum += h.depth
	return sum


# ===== Dents =====

## одно зерно даёт одну и ту же вмятину
class Rng:
	var x := 1
	func _init(rnd: int) -> void:
		x = (rnd % 2147483646) + 1
	func next() -> float:
		x = (x * 48271) % 2147483647
		return x / 2147483647.0


## [точка на стенке кузова, куда смотрит стенка]
static func anchor(at_zone: String, hw: float, hl: float) -> Array:
	var d: Vector2 = DIR.get(at_zone, DIR.F)
	return [Vector3(d.x * hw, 0, d.y * hl), Vector3(d.x, 0, d.y).normalized()]


## тёмные сколы и складки на стенке
static func patches(hit: Dictionary, hw: float, hl: float, height: float) -> Array:
	var a := anchor(hit.zone, hw, hl)
	var d: Vector2 = DIR.get(hit.zone, DIR.F)
	var random := Rng.new(hit.seed)
	var list := []
	var scrapes := clampi(3 + int(floorf(hit.depth)), 3, 5)
	var total := scrapes + (3 if hit.depth >= 1 else 2)
	for i in range(1, total + 1):
		var crease := i > scrapes
		var width: float = 0.9 + random.next() * (0.5 + hit.depth * 0.5) if crease else 0.9 + random.next() * 0.5 * (1 + hit.depth)
		var tall := 0.09 if crease else 0.5 + random.next() * 0.55
		var roll := (random.next() * 2 - 1) * (35.0 if crease else 18.0)
		var c := absf(cos(deg_to_rad(roll)))
		var s := absf(sin(deg_to_rad(roll)))
		var long := (width * c + tall * s) / 2
		var high := (width * s + tall * c) / 2
		var out: Vector3 = a[1]
		if d.x != 0 and d.y != 0:
			out = Vector3(d.x, 0, 0) if i % 2 == 0 else Vector3(0, 0, d.y)
		var along := Vector3(-out.z, 0, out.x)
		var wall_half := hl if out.x != 0 else hw
		var centre: float = (a[0] as Vector3).dot(along)
		var spread: float = 0.6 + hit.depth
		var u := clampf(centre + (random.next() * 2 - 1) * spread, -wall_half + long, wall_half - long)
		var limit := maxf(0.0, height / 2 - high)
		var y := clampf((random.next() * 2 - 1) * height * 0.3, -limit, limit)
		# порядок вызовов random как в старом: сначала stick, потом shade
		var stick := 0.09 if crease else 0.03 + 0.04 * random.next()
		var shade := 0.42 if crease else 0.62 + random.next() * 0.18
		list.append({pos = out * (hw if out.x != 0 else hl) + along * u + Vector3(0, y, 0),
			out = out, width = width, height = tall, roll = roll, stick = stick, shade = shade})
	return list


static func depth_of(hits: Array, at_zone: String) -> float:
	for h: Dictionary in hits:
		if h.zone == at_zone:
			return h.depth
	return 0.0


## дверь: side "L"|"R", row "F"|"B"; {push, angle (град), state} или {}
static func door(hits: Array, door_side: String, row: String) -> Dictionary:
	var middle := depth_of(hits, door_side)
	var corner := depth_of(hits, row + door_side)
	var d := maxf(middle if row == "F" else middle * 0.6, corner * 0.5)
	if d < 0.35:
		return {}
	return {push = minf(0.6, d * 0.5), angle = 4 + 10 * clampf((d - 0.35) / 1.5, 0, 1),
		state = "off" if d >= 2.0 else ("hang" if d >= 1.6 else "bent")}


## капот ("F") и багажник ("B"): на сколько градусов приоткрыт
static func lid(hits: Array, finish: String) -> float:
	var d := maxf(depth_of(hits, finish), maxf(depth_of(hits, finish + "L") * 0.8, depth_of(hits, finish + "R") * 0.8))
	return 0.0 if d < 0.6 else 8 + 17 * clampf((d - 0.6) / 1.4, 0, 1)


## удар в угол уводит капот или багажник вбок: [насколько вбок, насколько просел]
static func corner(hits: Array, finish: String) -> Vector2:
	var left := depth_of(hits, finish + "L")
	var right := depth_of(hits, finish + "R")
	return Vector2(clampf(right - left, -2, 2), minf(0.2, maxf(left, right) * 0.1))


static func glass(d: float) -> String:
	return "gone" if d >= 1.3 else ("crack" if d >= 0.5 else "")


static func lamp_out(hits: Array, lamp: String) -> bool:
	return maxf(depth_of(hits, "F"), depth_of(hits, "F" + lamp)) >= 0.7


## {skew (град), camber {тег: рад}, pull (рад, + вправо)}
static func frame(hits: Array) -> Dictionary:
	var lean := 0.0
	var pull := 0.0
	var camber := {}
	for h: Dictionary in hits:
		if not DIR.has(h.zone):
			continue
		var d: Vector2 = DIR[h.zone]
		lean += d.x * h.depth
		if d.y == -1:
			pull += d.x * h.depth
		if d.x != 0 and d.y != 0 and h.depth >= 1:
			var tag := ("F" if d.y == -1 else "R") + ("R" if d.x > 0 else "L")
			camber[tag] = deg_to_rad(6 + 6 * clampf((h.depth - 1) / 1.2, 0, 1)) * d.x
	return {skew = clampf(lean, -3, 3), camber = camber, pull = deg_to_rad(clampf(pull, -2, 2) * 1.5)}


## на сколько сдвинуть вершину внутрь (studs); noise 0..1
static func press(distance: float, d: float, noise: float) -> float:
	var radius := 1.2 + 1.6 * d
	if distance >= radius:
		return 0.0
	var k := 1 - pow(distance / radius, 2)
	return d * k * k * (1 + (noise * 2 - 1) * 0.18)
