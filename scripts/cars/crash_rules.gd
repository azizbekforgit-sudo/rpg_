class_name CrashRules
## Чистые правила аварии: Impact (удар без мячика) и урон здоровью. Вмятин нет.
## Всё в studs, вид сверху. Кузов: {pos, look, hw, hl, vel: Vector3, mass: 1.0 = Gentra}.

const BOUNCE := 0.08
const MAX_SPIN := 2.5
const MAX_UP := 8.0
const GLANCE := 0.5
const SCRAPE := 0.15
const RUB := 0.2
const CORNER := 1.5
const ROLLBACK := 2.5

## урон по удару в км/ч (30: 7, 60: 20, 100: 38), слабее DAMAGE_FROM урона нет
const DAMAGE_FROM := 15.0
const DAMAGE_PER_KMH := 0.45
## машина под игроком крепче втрое (60: 6, 100: 12). У потока, милиции и врагов числа выше
const PLAYER_FROM := 20.0
const PLAYER_PER_KMH := 0.15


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
	return {vel = Vector3(vel.x, minf(vel.y, MAX_UP), vel.z), spin = spin, aim = aim, dv = change.length(), zone = zone(b, point), at = local(b, point)}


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


# ===== урон =====

## сколько здоровья из 100 отнимает удар, изменивший скорость на kmh
static func damage(kmh: float) -> float:
	return maxf(0.0, kmh - DAMAGE_FROM) * DAMAGE_PER_KMH


## то же для машины, за рулём которой игрок
static func player_damage(kmh: float) -> float:
	return maxf(0.0, kmh - PLAYER_FROM) * PLAYER_PER_KMH
