class_name CrashRules
## Чистые правила аварии: Impact (удар без мячика), Dents (что мнётся), DamageService (журнал).
## Удар в журнале: {zone, depth, seed, at, out, near}. at: точка касания в осях машины (studs, перёд -Z),
## out: куда смотрит кузов в этом месте, near: {соседняя зона: сколько до неё}.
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
const STEAM_FRONT := 0.8 ## мятый нос на среднем уровне парит
## три уровня после аварии: 1 лёгкий (только вид), 2 средний, 3 тяжёлый. Меряем глубиной вмятин
const MIDDLE_FROM := 0.9 ## один удар около 37 км/ч
const HEAVY_FROM := 1.7 ## один удар около 75 км/ч
const SMALL_SHARE := 0.35 ## сколько добавляют остальные вмятины к самой глубокой
## speed, accel: доли от целой; pull: увод (град, при 60 км/ч и ниже); calm: какая доля сцепления пропадает на миг удара
const LEVELS := [
	{speed = 1.0, accel = 1.0, pull = 0.0, calm = 0.0},
	{speed = 1.0, accel = 1.0, pull = 0.0, calm = 0.0},
	{speed = 0.92, accel = 0.85, pull = 0.5, calm = 0.25},
	{speed = 0.5, accel = 0.6, pull = 1.8, calm = 0.45},
]
const JOIN := 1.5 ## удар ближе этого к прежнему углубляет старую вмятину
const MAX_HITS := 10
const DENT_BASE := 1.2 ## радиус вмятины: DENT_BASE + DENT_GROW * глубина
const DENT_GROW := 1.6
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
	return zone(b, side_point(b, push))


static func side_point(b: Dictionary, push: Vector3) -> Vector3:
	var dir := -_flat(push).normalized()
	var x := absf(dir.dot(right_of(b)))
	var z := absf(dir.dot(b.look))
	var reach := minf(b.hw / maxf(x, 1e-6), b.hl / maxf(z, 1e-6))
	return b.pos + dir * reach


## точка мира в осях машины: x вправо, перёд -Z
static func local(b: Dictionary, point: Vector3) -> Vector3:
	var d: Vector3 = point - b.pos
	return Vector3(d.dot(right_of(b)), d.y, -d.dot(b.look))


static func zone_at(at: Vector3, hw: float, hl: float) -> String:
	return zone({pos = Vector3.ZERO, look = Vector3.FORWARD, hw = hw, hl = hl}, at)


## ближайшее место на стенке: [точка, куда смотрит кузов]; у угла взгляд по диагонали
static func on_skin(at: Vector3, hw: float, hl: float) -> Array:
	var p := Vector3(clampf(at.x, -hw, hw), at.y, clampf(at.z, -hl, hl))
	var x := hw - absf(p.x)
	var z := hl - absf(p.z)
	var out := Vector3(signf(p.x) * maxf(0.0, 1.0 - x / CORNER), 0, signf(p.z) * maxf(0.0, 1.0 - z / CORNER))
	if x < z:
		p.x = hw if p.x > 0 else -hw
		out.x = signf(p.x)
	else:
		p.z = hl if p.z > 0 else -hl
		out.z = signf(p.z)
	return [p, out.normalized()]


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
	return {vel = Vector3(vel.x, minf(vel.y, MAX_UP), vel.z), spin = spin, dv = change.length(), zone = zone(b, point), at = local(b, point)}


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


static func _level_of(d: float) -> int:
	return 0 if d <= 0.0 else (1 if d < MIDDLE_FROM else (2 if d < HEAVY_FROM else 3))


## насколько серьёзен один удар
static func hit_level(dv: float) -> int:
	return _level_of(depth(dv))


## уровень машины по всему журналу: 0 целая
static func level(hits: Array) -> int:
	var top := 0.0
	var sum := 0.0
	for h: Dictionary in hits:
		top = maxf(top, h.depth)
		sum += h.depth
	return _level_of(top + (sum - top) * SMALL_SHARE)


## увод в радианах, + вправо: тянет в битую сторону; тяжёлую битую ровно в лоб тоже немного ведёт
static func pull(hits: Array, at_level: int, hw: float, hl: float) -> float:
	var lean := 0.0
	for h: Dictionary in hits:
		lean += h.depth * (spot(h, hw, hl)[0] as Vector3).x / hw
	if at_level >= 3 and absf(lean) < 0.5:
		lean = -0.5 if lean < 0.0 else 0.5
	return deg_to_rad(LEVELS[at_level].pull) * clampf(lean, -1.0, 1.0)


## радиус вмятины глубиной d
static func radius(d: float) -> float:
	return DENT_BASE + DENT_GROW * d


## сколько от точки на стенке до соседних зон
static func neighbours(at: Vector3, at_zone: String, hw: float, hl: float) -> Dictionary:
	var out := {}
	var i := RING.find(at_zone)
	for name_: String in [RING[(i + 1) % 8], RING[(i + 7) % 8]]:
		var d: Vector2 = DIR[name_]
		var x := maxf(0.0, hw - CORNER - at.x * d.x) if d.x != 0 else maxf(0.0, absf(at.x) - hw + CORNER)
		var z := maxf(0.0, hl - CORNER - at.z * d.y) if d.y != 0 else maxf(0.0, absf(at.z) - hl + CORNER)
		out[name_] = Vector2(x, z).length()
	return out


## удар в точку at: вмятина ровно там; рядом с прежней углубляет её
static func apply_at(list: Array, at: Vector3, hw: float, hl: float, dv: float, rnd: int) -> bool:
	var d := depth(dv)
	if d == 0:
		return false
	var skin := on_skin(at, hw, hl)
	var hit := {}
	for h: Dictionary in list:
		if h.has("at") and (h.at as Vector3).distance_to(skin[0]) < JOIN:
			hit = h
			break
	if hit.is_empty():
		hit = {depth = d, seed = rnd, at = skin[0]}
		list.append(hit)
	else:
		hit.at = (hit.at as Vector3).lerp(skin[0], d / (hit.depth + d))
		hit.depth = merge(hit.depth, d)
	skin = on_skin(hit.at, hw, hl)
	hit.at = skin[0]
	hit.out = skin[1]
	hit.zone = zone_at(hit.at, hw, hl)
	hit.near = neighbours(hit.at, hit.zone, hw, hl)
	if list.size() > MAX_HITS: # самую мелкую забываем
		var least := 0
		for i in list.size():
			if list[i].depth < list[least].depth:
				least = i
		list.remove_at(least)
	return true


## [точка, куда смотрит стенка] удара; у записи без точки середина зоны
static func spot(h: Dictionary, hw: float, hl: float) -> Array:
	return [h.at, h.out] if h.has("at") else anchor(h.zone, hw, hl)


## насколько промято место point (в осях машины, высота не важна)
static func depth_near(hits: Array, point: Vector3, hw: float, hl: float) -> float:
	var best := 0.0
	for h: Dictionary in hits:
		var at: Vector3 = spot(h, hw, hl)[0]
		var far := Vector2(at.x - point.x, at.z - point.z).length()
		best = maxf(best, h.depth * (1.0 - far / radius(h.depth)))
	return best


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
	var exact := hit.has("at")
	var a := spot(hit, hw, hl)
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
		var out := Vector3(d.x, 0, d.y)
		if d.x != 0 and d.y != 0:
			out = Vector3(d.x, 0, 0) if i % 2 == 0 else Vector3(0, 0, d.y)
		var along := Vector3(-out.z, 0, out.x)
		var wall_half := hl if out.x != 0 else hw
		var centre: float = (a[0] as Vector3).dot(along)
		var spread: float = 0.4 + 0.5 * hit.depth if exact else 0.6 + hit.depth
		var u := clampf(centre + (random.next() * 2 - 1) * spread, -wall_half + long, wall_half - long)
		var limit := maxf(0.0, height / 2 - high)
		var y := clampf((random.next() * 2 - 1) * height * 0.3, -limit, limit)
		# порядок вызовов random как в старом: сначала stick, потом shade
		var stick := 0.09 if crease else 0.03 + 0.04 * random.next()
		var shade := 0.42 if crease else 0.62 + random.next() * 0.18
		var pos: Vector3 = out * (hw if out.x != 0 else hl) + along * u + Vector3(0, y, 0)
		if exact: # скол лежит на дне вмятины, а не висит над ней
			pos -= (a[1] as Vector3) * press(Vector2(pos.x - a[0].x, pos.z - a[0].z).length(), hit.depth, 0.5)
		list.append({pos = pos,
			out = out, width = width, height = tall, roll = roll, stick = stick, shade = shade})
	return list


static func depth_of(hits: Array, at_zone: String) -> float:
	var best := 0.0
	for h: Dictionary in hits:
		if h.zone == at_zone:
			best = maxf(best, h.depth)
		elif h.has("near") and h.near.has(at_zone): # сосед мнётся, только если он в радиусе удара
			best = maxf(best, h.depth * (1.0 - h.near[at_zone] / radius(h.depth)))
	return best


## дверь: side "L"|"R", row "F"|"B"; {push, angle (град), state} или {}
static func door(hits: Array, door_side: String, row: String) -> Dictionary:
	var middle := depth_of(hits, door_side)
	var corner := depth_of(hits, row + door_side)
	return door_bend(maxf(middle if row == "F" else middle * 0.6, corner * 0.5))


## дверь, промятая на d
static func door_bend(d: float) -> Dictionary:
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
	var wide := radius(d)
	if distance >= wide:
		return 0.0
	var k := 1 - pow(distance / wide, 2)
	return d * k * k * (1 + (noise * 2 - 1) * 0.18)
