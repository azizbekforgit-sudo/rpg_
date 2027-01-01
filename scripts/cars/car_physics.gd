class_name CarPhysics
extends RefCounted
## Езда на 4 лучах: перенос VehiclePhysics + Suspension + Handling.
## Чистые функции считают в studs, как раньше. Метры и ньютоны только на входе и выходе.

const G := 196.2 ## studs/с²
const RAYS: Array[float] = [0.0, 0.6, -0.6] ## где лучи вдоль колеса, в радиусах
const WALL := 0.9
const TYRE := 0.04
const STOP_FROM := 0.75
const STOP_STIFF := 4.0
const PARK := 0.8
const PARK_BRAKE := 45.0
const MAX_UP := 60.0
const STABLE := 1.12
const PEAK := deg_to_rad(8.0)
const FALL := deg_to_rad(12.0)
const SLID := 0.85
const LOAD_POWER := 0.8
const DIVE := 3.0
const ROLL := 4.0
const LEAN_TIME := 0.08 ## с: за сколько кузов подхватывает клевок и крен
# ===== тормоза: что можно крутить =====
const HAND_BRAKE := 30.0 ## studs/с²: пробел, все четыре колеса. С 60 км/ч стоп за 2 с (больше: резче)
const FOOT_BRAKE := 1.0 ## педаль S игрока: доля тормоза машины. С 60 км/ч стоп примерно за 10 м
# ===== машина игрока (план 17): лёгкий руль и настоящий стоп. Чужие машины едут по-старому =====
const STOP_NOW := 125.0 ## studs/с²: пробел у игрока. С 60 км/ч стоп за 4-5 м
const EASY_GRIP := 1.55 ## во столько раз цепче шины: поворот круче и без сноса наружу
const EASY_WHEEL := 7.0 ## градусов: на столько больше поворачиваются колёса
const EASY_QUICK := 2.2 ## во столько раз быстрее слушается руля
const EASY_STRAIGHT := 9.0 ## 1/с: отпустил руль, машина сразу едет прямо
# ===== руль: что можно крутить =====
const TURN_GRIP := 0.95 ## какую долю сцепления просит полный руль: больше 1 передок сносит наружу
const QUICK := 1.8 ## во сколько раз быстрее руль на месте, чем на QUICK_TO
const QUICK_TO := 100.0 ## studs/с, около 100 км/ч
const STRAIGHT := 3.0 ## 1/с: без руля так быстро гаснет случайный поворот кузова
# ===== занос (пробел + руль, Shift), план 25: что можно крутить =====
const DRIFT_FOLLOW := 2.2 ## 1/с: путь доворачивается к носу. Больше: круче дуга (при угле 40° это 88° в секунду)
const DRIFT_ANGLE := deg_to_rad(40.0) ## на столько нос уходит внутрь поворота при полном руле
const DRIFT_LOW := deg_to_rad(15.0) ## такой угол остаётся, если в заносе поставить руль прямо
const DRIFT_LOSS := 0.06 ## доля скорости, которая теряется за секунду с полным газом
const DRIFT_LAZY := 0.2 ## то же без газа
const DRIFT_BACK := 0.4 ## с: отпустил пробел, за столько путь сходится с носом
const DRIFT_PULL := 38.0 ## м/с²: сильнее вбок не тянет, поэтому на 100 км/ч и быстрее дуга шире
const DRIFT_HOLD := 6.0 ## 1/с: как быстро кузов доворачивается до своего угла
const DRIFT_TURN := 14.0 ## рад/с²: резче этого не доворачивает
const DRIFT_RATE := 2.6 ## рад/с: быстрее этого в заносе не крутит
const DRIFT_FROM := 25.0 ## studs/с, около 25 км/ч: медленнее вместо заноса разворот на месте
const DRIFT_STEER := 0.25 ## руль отклонён сильнее: это поворот, а не случайность
const DRIFT_DONE := deg_to_rad(4.0) ## угол меньше: выход закончен
const PIVOT_RATE := 2.6 ## рад/с: разворот на месте вокруг передка, 180° за 1,3 с
const PIVOT_STOP := 20.0 ## м/с²: с такой силой передок при этом встаёт
const DRIFT := 0.72 ## доля сцепления задних колёс, пока машина в заносе не стоит на трёх колёсах
# ===== полёт с трамплина: что можно крутить =====
const AIR_G := 12.0 ## м/с²: тяжесть в полёте. На земле остаётся обычная
const AIR_RISE := 2.0 ## м/с вверх: с такой скоростью оторвалась, значит трамплин. Слабее: кочка или бордюр
const AIR_WAIT := 0.1 ## с: и без трамплина столько в воздухе уже полёт (съехала с моста)
const AIR_CALM := 4.0 ## 1/с: так быстро в полёте гаснет вращение
const AIR_LEVEL := 20.0 ## рад/с²: с такой силой в полёте выравнивается, чтобы не воткнуться носом
const AIR_NOSE := 0.35 ## наибольший наклон носа по траектории: 1 = 45°
# ===== улучшения: прибавка за каждую из 3 ступеней =====
const UPGRADES := ["engine", "brakes", "tyres"]
const MOST := 3 ## ступеней
const UP_PULL := 0.16 ## мотор: разгон
const UP_TOP := 0.04 ## мотор: наибольшая скорость
const UP_STOP := 0.15 ## тормоза: пробел и S
const UP_GRIP := 0.12 ## шины: сцепление, быстрее в повороте
# ====================================

## Handling.luau: maxSpeed, maxReverse, accel, brake, gripFront, gripRear, drive, steerMax, mass
const TABLE := {
	gentra = [140, 32, 26, 46, 62, 58, "F", 34, 1.0], sedan = [135, 28, 26, 44, 58, 56, "F", 32, 1.0],
	city = [125, 25, 25, 44, 58, 56, "F", 36, 0.8], van = [115, 25, 20, 38, 50, 48, "F", 33, 1.3],
	beach = [150, 28, 32, 46, 60, 54, "R", 34, 1.0], coupe = [175, 30, 40, 52, 66, 60, "R", 34, 0.95],
	supercar = [205, 35, 50, 56, 74, 70, "4", 32, 1.0], police = [170, 32, 38, 52, 66, 62, "4", 35, 1.1],
	monster = [115, 30, 32, 42, 52, 50, "4", 30, 2.2], truck = [90, 16, 14, 32, 42, 42, "R", 30, 3.5],
	fire = [120, 18, 20, 36, 44, 42, "R", 28, 4.0], taxi = [140, 30, 28, 48, 62, 60, "F", 35, 1.05],
	hill_suv = [120, 26, 23, 44, 52, 50, "4", 33, 1.45], pickup = [112, 25, 24, 42, 54, 44, "R", 34, 1.4],
	tiny_car = [85, 20, 26, 44, 56, 54, "F", 40, 0.6],
	biznes_sedan = [145, 28, 27, 44, 58, 56, "R", 29, 1.2], elektro = [145, 28, 36, 44, 54, 52, "R", 31, 1.4],
	eski_sedan = [105, 24, 20, 38, 50, 48, "R", 32, 0.9], furgoncha = [105, 24, 19, 38, 50, 48, "F", 33, 1.25],
	kichik_xetchbek = [115, 24, 28, 44, 58, 56, "F", 39, 0.85], krossover = [125, 26, 24, 44, 54, 52, "F", 33, 1.2],
	kupe_krossover = [150, 28, 30, 48, 62, 60, "4", 33, 1.3], miniven = [115, 25, 20, 33, 50, 48, "F", 33, 1.35],
	oila_jipi = [120, 26, 19, 42, 56, 54, "4", 32, 1.7], oila_sedani = [135, 28, 26, 44, 58, 56, "F", 32, 1.0],
	quticha = [85, 20, 20, 44, 56, 54, "F", 42, 0.7], sport_sedan = [175, 30, 40, 52, 68, 58, "R", 34, 1.15],
	universal = [135, 28, 25, 44, 60, 58, "F", 32, 1.1], xetchbek = [130, 27, 28, 44, 60, 58, "F", 36, 0.95],
	yumaloq_sedan = [130, 26, 25, 40, 56, 54, "F", 33, 0.95],
}
## подвеска по видам: x0, rest, zc, zr
const SOFT := {
	coupe = [0.65, 1.5, 0.38, 0.60], supercar = [0.65, 1.5, 0.38, 0.60], van = [1.1, 2.5, 0.30, 0.50],
	truck = [0.9, 2.0, 0.40, 0.60], fire = [0.9, 2.0, 0.40, 0.60], monster = [1.6, 3.6, 0.25, 0.40],
	hill_suv = [1.1, 2.5, 0.30, 0.50], pickup = [1.1, 2.5, 0.30, 0.50],
}

## кто ведёт машину в этом шаге: колёса; занос целиком; занос вбок, а колёса только вдоль (газ и тормоз)
enum {LED_NO, LED_ALL, LED_SIDE}

static var _cfg := {}

var car: Car
var cfg: Dictionary
var up := {} ## "engine" | "brakes" | "tyres" -> ступень 0..3
var _share := 1.0 ## доля разгона по здоровью
var _easy := {} ## числа машины под игроком, считаются один раз
var steer := 0.0
var shown := 0.0
var calm_left := 0.0
var calm_all := 0.0
var calm_amount := 0.0 ## какая доля сцепления пропала в миг удара
var comp := {FL = 0.0, FR = 0.0, RL = 0.0, RR = 0.0}
var hit := {} ## тег -> {normal} колёс на земле
var spin := 0.0
var air := 0.0 ## с: столько передние колёса в воздухе
var _ramp := false ## в воздух бросил трамплин
var tossed := false ## подбросили нарочно (прыжок монстра, сюжет): летит с обычной тяжестью
var drifted := Vector3.ZERO ## м/с: сколько скорости за всё время сменил занос. По ней crash.gd не путает дугу с ударом
var _side := 0.0 ## занос: 1 вправо, -1 влево, 0 нет
var _back := 0.0 ## с: до конца выхода из заноса
var _led := LED_NO
var _along := 0.0 ## сглаженные ускорения для клевка и крена
var _across := 0.0
var _road := {}
var _wheelbase := 0.0 ## studs
var _track := 0.0


static func config(kind: String) -> Dictionary:
	if not _cfg.has(kind):
		var t: Array = TABLE[kind]
		var soft: Array = SOFT.get(Car.BASE.get(kind, kind), [1.0, 2.2, 0.30, 0.50])
		var slow := kind in ["truck", "fire"]
		_cfg[kind] = {
			mass = t[8], gripFront = float(t[4]), gripRear = float(t[5]), slip = 0.25, maxSpeed = float(t[0]), maxReverse = float(t[1]), accel = float(t[2]), accelTop = t[2] * 0.2,
			drive = t[6], brake = float(t[3]), hand = HAND_BRAKE / pow(maxf(t[8], 1.0), 0.36), brakeBias = 0.55, coast = 5.0,
			steerMax = float(t[7]), steerMin = 8.0 if slow else 7.0, steerFade = 120.0, steerSpeed = 3.5 if slow else 4.5,
			x0 = soft[0], rest = soft[1], zc = soft[2], zr = soft[3], antiRoll = 0.2 if Car.BASE.get(kind, kind) == "hill_suv" else 0.35,
		}
	return _cfg[kind]


# ===== чистые функции =====

## доля ошибки, гасимая за dt: одинакова при любом FPS
static func share(slip: float, dt: float) -> float:
	return 1.0 - pow(1.0 - slip, dt * 60.0)


static func oppose(v: float, a: float, k: float, dt: float) -> float:
	return clampf(-v / dt * k, -a, a)


static func steer_target(c: Dictionary, input: float, forward: float, wheelbase := 0.0) -> float:
	var v := absf(forward)
	var fade := clampf(v / c.steerFade, 0.0, 1.0)
	var angle := deg_to_rad(c.steerMax + (c.steerMin - c.steerMax) * fade)
	if wheelbase > 0.0 and v > 1.0:
		angle = minf(angle, atan(TURN_GRIP * c.gripFront * wheelbase / (v * v)))
	return input * angle


## скорость руля, 1/с: на малой скорости быстро, на большой спокойно
static func steer_rate(c: Dictionary, forward: float) -> float:
	return c.steerSpeed * lerpf(QUICK, 1.0, clampf(absf(forward) / QUICK_TO, 0.0, 1.0))


static func spring(stiff: float, x: float, rest: float) -> float:
	var from := rest * STOP_FROM
	var over := maxf(0.0, x - from)
	return stiff * (x + (STOP_STIFF - 1.0) * over * over / (2.0 * (rest - from)))


static func spring_force(c: Dictionary, stiff: float, damp: float, x: float, other: float, up_speed: float) -> float:
	var zeta: float = c.zc if up_speed < 0.0 else c.zr
	return maxf(0.0, spring(stiff, x, c.rest) - up_speed * damp * zeta + (x - other) * stiff * c.antiRoll)


## ускорения колеса [вдоль, поперёк]. input: throttle, handbrake, park, drift, boost, foot (доля тормоза)
static func wheel_accel(c: Dictionary, front: bool, input: Dictionary, forward: float, long_v: float,
		lat_v: float, dt: float, hold := 1.0, calm := 1.0) -> Array:
	var park: bool = input.get("park", false)
	var hand: bool = input.get("handbrake", false)
	var drift: bool = input.get("drift", false)
	var throttle: float = input.get("throttle", 0.0)
	var boost: float = input.get("boost", 0.0)
	var k := share(PARK if park else c.slip, dt)
	var grip: float
	if front:
		grip = c.gripFront
	else:
		grip = c.gripRear * (DRIFT if drift else STABLE)
	grip *= hold
	if hand and input.get("easy", false):
		grip = maxf(grip, c.hand * 1.1) # иначе тормоз упирается в сцепление шин
	var driven: bool = c.drive == "4" or (c.drive == "F") == front
	var per_wheel := 1.0 if c.drive == "4" else 2.0
	var brake: float = c.brake * input.get("foot", 1.0) * 2.0 * (c.brakeBias if front else 1.0 - c.brakeBias)
	var top: float = c.maxSpeed * (1.25 if boost > 0.0 else 1.0)

	var long_a := 0.0
	var pulling := false
	if park:
		long_a = oppose(long_v, maxf(c.brake, PARK_BRAKE), k, dt)
	elif hand:
		long_a = oppose(long_v, c.hand, k, dt)
	elif throttle > 0.0:
		if forward < -1.0:
			long_a = oppose(long_v, brake, k, dt)
		elif driven and forward < top:
			var t := clampf(forward / top, 0.0, 1.0)
			long_a = per_wheel * throttle * (c.accel + (c.accelTop - c.accel) * t + boost)
			pulling = true
	elif throttle < 0.0:
		if forward > 1.0:
			long_a = oppose(long_v, brake * -throttle, k, dt)
		elif driven and forward > -c.maxReverse:
			long_a = per_wheel * throttle * c.accel
			pulling = true
	else:
		long_a = oppose(long_v, c.coast, k, dt)

	var side := grip * calm
	if not park:
		var angle := atan2(absf(lat_v), maxf(absf(long_v), 8.0))
		side *= 1.0 - (1.0 - SLID) * clampf((angle - PEAK) / FALL, 0.0, 1.0)
	var lat_a := oppose(lat_v, side, k, dt)
	if pulling:
		long_a *= calm
	if pulling and not drift:
		var room := maxf(sqrt(maxf(0.0, grip * grip - lat_a * lat_a)), 0.35 * grip)
		long_a = clampf(long_a, -room, room)
	var total := sqrt(lat_a * lat_a + long_a * long_a)
	if total > grip:
		lat_a *= grip / total
		long_a *= grip / total
	return [long_a, lat_a]


static func load_hold(load_: float) -> float:
	return pow(clampf(load_, 0.3, 1.6), LOAD_POWER)


## сцепление после удара: возвращается плавно, без щелчка в конце
static func calm_share(left: float, all: float, amount := 0.7) -> float:
	return 1.0 - amount * smoothstep(0.0, 1.0, left / all) if left > 0.0 and all > 0.0 else 1.0


static func lean_arm(c: Dictionary, half_base: float, accel: float, degrees: float, gravity: float, stiffen: float) -> float:
	return gravity * half_base * half_base * deg_to_rad(degrees) * stiffen / (c.x0 * accel)


## сжатие колеса по лучам (dists в порядке RAYS, -1 = мимо): [сжатие, номер луча или -1]
static func reach(dists: Array, radius: float, rest: float, last: float) -> Array:
	var bottom := rest + radius - last
	var best := -1
	var under := INF
	for i in dists.size():
		var at: float = RAYS[i]
		var d: float = dists[i]
		if d < 0.0 or (at != 0.0 and bottom - d > WALL * radius):
			continue
		var below := d - radius * sqrt(1.0 - at * at)
		if below < under:
			under = below
			best = i
	var x := 0.0
	if best >= 0:
		x = clampf(rest - under, 0.0, rest)
		if x == 0.0 and rest - under < 0.0:
			best = -1
	return [x, best]


static func tyre(last: float, now: float, drift: float, dt: float) -> float:
	var from := last + drift
	return from + (now - from) * (1.0 - exp(-dt / TYRE))


# ===== машина =====

func _init(owner: Car) -> void:
	car = owner
	cfg = config(owner.kind)
	_wheelbase = absf(owner.wheels.RL.base.z - owner.wheels.FL.base.z) / U.STUD
	_track = absf(owner.wheels.FR.base.x - owner.wheels.FL.base.x) / 2.0 / U.STUD


## доля разгона: 1 у целой, 0 мотор заглох (тормоза работают). Решает Car.engine()
func power(share_: float) -> void:
	if share_ == _share:
		return
	_share = share_
	_tune()


## ступень улучшения 0..3
func set_upgrade(name_: String, level: int) -> void:
	if not name_ in UPGRADES:
		push_warning("[car] нет улучшения " + name_)
		return
	up[name_] = clampi(level, 0, MOST)
	_tune()


## числа этой машины: заводские, улучшения, здоровье мотора
func _tune() -> void:
	_easy = {}
	cfg = upgraded(config(car.kind), up)
	if _share < 1.0:
		cfg = cfg.duplicate()
		cfg.accel *= _share
		cfg.accelTop *= _share


## те же числа для машины под игроком
func _for_player() -> Dictionary:
	if _easy.is_empty():
		_easy = cfg.duplicate()
		_easy.gripFront *= EASY_GRIP
		_easy.gripRear *= EASY_GRIP
		_easy.steerMax += EASY_WHEEL
		_easy.steerSpeed *= EASY_QUICK
		_easy.hand *= STOP_NOW / HAND_BRAKE
	return _easy


static func upgraded(c: Dictionary, levels: Dictionary) -> Dictionary:
	if levels.values().all(func(n: int) -> bool: return n == 0):
		return c
	var out := c.duplicate()
	var engine: int = levels.get("engine", 0)
	var brakes: int = levels.get("brakes", 0)
	var tyres: int = levels.get("tyres", 0)
	out.accel *= 1.0 + UP_PULL * engine
	out.accelTop *= 1.0 + UP_PULL * engine
	out.maxSpeed *= 1.0 + UP_TOP * engine
	out.brake *= 1.0 + UP_STOP * brakes
	out.hand *= 1.0 + UP_STOP * brakes
	out.gripFront *= 1.0 + UP_GRIP * tyres
	out.gripRear *= 1.0 + UP_GRIP * tyres
	return out


## машину переставили: старая высота дороги под колёсами больше не верна
func forget() -> void:
	_road.clear()
	hit.clear()
	calm_left = 0.0
	_along = 0.0
	_across = 0.0
	steer = 0.0
	_side = 0.0
	_back = 0.0
	for tag: String in comp:
		comp[tag] = 0.0


func calm(seconds: float, amount: float) -> void:
	calm_left = seconds
	calm_amount = amount
	calm_all = seconds


func grounded() -> int:
	return hit.size()


## куда смотрит дорога под колёсами
func road_normal() -> Vector3:
	var sum := Vector3.ZERO
	for tag: String in hit:
		sum += hit[tag].normal
	return sum.normalized() if sum.length() > 0.1 else Vector3.UP


## угол между носом и движением, рад: влево больше нуля. Медленнее 2 м/с: 0
func slip_angle() -> float:
	var v := car.linear_velocity
	return angle_difference(atan2(-v.x, -v.z), car.global_rotation.y) if Vector2(v.x, v.z).length() > 2.0 else 0.0


## занос, выход из него или разворот на месте
func drifting() -> bool:
	return _side != 0.0


## на сколько кузов ниже обычного над дорогой, м
func sunk() -> float:
	var sum := 0.0
	for tag: String in hit:
		sum += comp[tag] - cfg.x0
	return sum / hit.size() * U.STUD if not hit.is_empty() else 0.0


## на сколько колесо смещено по высоте от исходного места, м
func lift(tag: String) -> float:
	return ((comp[tag] if hit.has(tag) else 0.0) - cfg.x0) * U.STUD


func _velocity_at(point: Vector3) -> Vector3:
	var com := car.global_transform * car.center_of_mass
	return car.linear_velocity + car.angular_velocity.cross(point - com)


func _mount(tag: String) -> Vector3:
	return car.global_transform * (car.wheels[tag].base + Vector3(0, (cfg.rest - cfg.x0) * U.STUD, 0))


## round: три луча на колесо, иначе один (чужие машины на экране)
func cast(dt: float, exclude: Array[RID], round_wheel := true) -> void:
	var space := car.get_world_3d().direct_space_state
	var up := car.global_basis.y
	var ahead := -car.global_basis.z
	var velocity := car.linear_velocity
	for tag: String in comp:
		var radius: float = car.wheels[tag].radius
		var length: float = cfg.rest * U.STUD + radius
		var origin := _mount(tag)
		var hits: Array = []
		var dists: Array = []
		for i in (3 if round_wheel else 1):
			var from := origin + ahead * (RAYS[i] * radius)
			var q := PhysicsRayQueryParameters3D.create(from, from - up * length)
			q.exclude = exclude
			q.collision_mask = Layers.WHEEL_MASK
			var h := space.intersect_ray(q)
			hits.append(h)
			dists.append(from.distance_to(h.position) / U.STUD if h else -1.0)
		var r := reach(dists, radius / U.STUD, cfg.rest, comp[tag])
		var x: float = r[0]
		var best: int = r[1]
		if best < 0 or up.y < 0.5:
			_road.erase(tag)
			hit.erase(tag)
			comp[tag] = x
			continue
		# шина: сглаживаем высоту опоры в мире, на уклоне она едет вместе с машиной
		var now: float = origin.y / U.STUD - up.y * (cfg.rest - x)
		var n: Vector3 = hits[best].normal
		var drift := -(velocity.x * n.x + velocity.z * n.z) / n.y * dt / U.STUD if n.y > 0.5 else 0.0
		var road: float = tyre(_road[tag], now, drift, dt) if _road.has(tag) else now
		_road[tag] = road
		comp[tag] = clampf(cfg.rest - (origin.y / U.STUD - road) / up.y, 0.0, cfg.rest)
		hit[tag] = {normal = n}


func step(input: Dictionary, dt: float, exclude: Array[RID]) -> void:
	dt = minf(dt, 1.0 / 30.0)
	var easy: bool = input.get("easy", false)
	var c := _for_player() if easy else cfg
	var up := car.global_basis.y
	var look := -car.global_basis.z
	var mass := car.mass
	var stiff: float = mass * G / (4.0 * c.x0)
	var damp: float = 2.0 * sqrt(stiff * mass / 4.0)
	var forward := car.linear_velocity.dot(look) / U.STUD
	if car.linear_velocity.y > MAX_UP * U.STUD:
		car.linear_velocity.y = MAX_UP * U.STUD

	var target := steer_target(c, input.get("steer", 0.0), forward, _wheelbase)
	steer += (target - steer) * (1.0 - exp(-steer_rate(c, forward) * dt))

	# руль отпущен: неровность или лёгкий толчок не разворачивает машину.
	# Только до импульсов: запись скорости стирает импульсы этого шага
	if input.get("steer", 0.0) == 0.0 and grounded() >= 3 and calm_left <= 0.0 and not input.get("drift", false):
		car.angular_velocity.y *= exp(-(EASY_STRAIGHT if easy else STRAIGHT) * dt)

	var pull := _drift(input, forward, dt)
	drifted += pull * dt

	cast(dt, exclude, true)
	_fly(dt)
	var com := car.global_transform * car.center_of_mass
	var soft := calm_share(calm_left, calm_all, calm_amount)
	calm_left = maxf(0.0, calm_left - dt)
	var along := 0.0
	var across := 0.0
	var on_ground := 0
	var lowest := 0.0 # studs: высота центра масс над дорогой
	for tag: String in comp:
		if not hit.has(tag):
			continue
		var origin := _mount(tag)
		var other: String = tag[0] + ("R" if tag[1] == "L" else "L")
		var force := spring_force(c, stiff, damp, comp[tag], comp[other], _velocity_at(origin).dot(up) / U.STUD)
		var normal: Vector3 = hit[tag].normal
		# пружина толкает по нормали дороги, а не по «верху» кузова, как в Roblox: кузов клюёт носом,
		# и горизонтальная доля пружины съедала четверть разгона (замер: 82 вместо 102 studs/с за 6 с)
		car.apply_impulse(normal * force * U.STUD * dt, origin - car.global_position)
		var ahead := look - normal * look.dot(normal)
		if ahead.length() < 0.1:
			continue
		ahead = ahead.normalized()
		var front: bool = tag[0] == "F"
		if front:
			ahead = ahead.rotated(normal.normalized(), -steer)
		var right := ahead.cross(normal)
		var v := _velocity_at(origin) / U.STUD
		var hold := load_hold(force / (mass * G / 4.0))
		var a := [0.0, 0.0]
		if _led != LED_ALL:
			a = wheel_accel(c, front, input, forward, v.dot(ahead), v.dot(right) if _led == LED_NO else 0.0, dt, hold, soft)
		along += a[0] / 4.0
		across += a[1] / 4.0
		on_ground += 1
		var contact: Vector3 = origin - up * (c.rest * U.STUD + car.wheels[tag].radius - comp[tag] * U.STUD)
		var height := (com - contact).dot(up)
		var shove: Vector3 = (right * a[1] + ahead * a[0]) * U.STUD * mass / 4.0
		if _led != LED_NO: # боковую силу даёт занос: по колёсам поровну, поэтому кузов кренится как от шин
			shove += pull * mass / grounded()
			along += pull.dot(look) / U.STUD / grounded()
			across += pull.dot(car.global_basis.x) / U.STUD / grounded()
		car.apply_impulse(shove * dt, contact + up * height * 0.75 - car.global_position)
		lowest = height / U.STUD

	# клевок и крен: добавляем момент до нужного наклона
	var k := 1.0 - exp(-dt / LEAN_TIME)
	_along = lerpf(_along, clampf(along, -c.brake, c.brake), k)
	_across = lerpf(_across, clampf(across, -c.gripFront, c.gripFront) if _led != LED_NO else across, k)
	if on_ground >= 3:
		var arm := lowest * 0.25
		var pitch := lean_arm(c, _wheelbase / 2.0, c.brake, DIVE, G, 1.0) - arm
		var roll := lean_arm(c, _track, c.gripFront, ROLL, G, 1.0 + 2.0 * c.antiRoll) - arm
		var push := look * (_along * maxf(0.0, pitch)) + car.global_basis.x * (_across * maxf(0.0, roll))
		car.apply_torque_impulse((-up).cross(push) * mass * dt * U.STUD * U.STUD)


## угол носа к движению, который просит руль: в сторону заноса до DRIFT_ANGLE, прямо DRIFT_LOW. Влево больше нуля
static func drift_goal(side: float, input_steer: float) -> float:
	return -side * lerpf(DRIFT_LOW, DRIFT_ANGLE, clampf(input_steer * side, 0.0, 1.0))


## занос как в Most Wanted: нос уходит внутрь поворота, путь доворачивается за носом, скорость почти не теряется.
## Отпустил пробел: за DRIFT_BACK путь сходится с носом. Возвращает, как занос меняет скорость (м/с²);
## шины в это время вбок не тянут, иначе они съедали треть скорости, а путь почти не поворачивали
func _drift(input: Dictionary, forward: float, dt: float) -> Vector3:
	_led = LED_NO
	var turn: float = input.get("steer", 0.0)
	var on: bool = input.get("drift", false)
	if on:
		if absf(turn) > DRIFT_STEER: # переложил руль: занос идёт в другую сторону
			_side = signf(turn)
		_back = DRIFT_BACK
	else:
		_back -= dt
		if _back < -DRIFT_BACK:
			_side = 0.0
	if _side == 0.0 or grounded() < 3:
		return Vector3.ZERO
	var road := road_normal()
	var v := car.linear_velocity.slide(road)
	var speed := v.length()
	var gas: float = input.get("throttle", 0.0)
	if speed < DRIFT_FROM * U.STUD:
		if on:
			return _pivot(v, turn, gas, dt)
		_side = 0.0 # медленно шины справятся сами
		return Vector3.ZERO
	if forward < 0.0: # уже едет задом: нос за движением не догнать
		return Vector3.ZERO
	var nose := slip_angle()
	var most := DRIFT_PULL / speed
	var rate := 0.0 # рад/с: как быстро поворачивает путь
	if on:
		_led = LED_SIDE if gas < 0.0 else LED_ALL
		rate = clampf(nose * DRIFT_FOLLOW, -most, most)
		var want := clampf(rate + (drift_goal(_side, turn) - nose) * DRIFT_HOLD, -DRIFT_RATE, DRIFT_RATE)
		car.angular_velocity.y = move_toward(car.angular_velocity.y, want, DRIFT_TURN * dt)
	else:
		if _back <= 0.0 and absf(nose) < DRIFT_DONE:
			_side = 0.0
			return Vector3.ZERO
		_led = LED_SIDE
		rate = clampf(nose / maxf(_back, dt), -most, most)
		if turn != 0.0: # руль ещё держат: дальше обычный поворот. Прямо: вращение уже гасит EASY_STRAIGHT
			car.angular_velocity.y = move_toward(car.angular_velocity.y, -forward * tan(steer) / _wheelbase, DRIFT_TURN * dt)
	var lost := 0.0
	if on and input.get("boost", 0.0) <= 0.0:
		lost = lerpf(DRIFT_LAZY, DRIFT_LOSS, clampf(gas, 0.0, 1.0))
	return (v.rotated(road, rate * dt) * (1.0 - lost * dt) - v) / dt


## медленно: передок встаёт, зад обходит вокруг него. Без газа только пока машина катится
func _pivot(v: Vector3, turn: float, gas: float, dt: float) -> Vector3:
	_led = LED_ALL
	var from_nose: Vector3 = car.global_basis.z * absf(car.wheels.FL.base.z) # от передней оси к середине машины
	var rolls := (v - (Vector3.UP * car.angular_velocity.y).cross(from_nose)).length() > 1.0
	var want := -turn * PIVOT_RATE if gas > 0.0 and _share > 0.0 or rolls else 0.0
	car.angular_velocity.y = move_toward(car.angular_velocity.y, want, DRIFT_TURN * dt)
	var goal := (Vector3.UP * car.angular_velocity.y).cross(from_nose)
	return (goal - v).limit_length(PIVOT_STOP * dt) / dt


## полёт: тяжесть игры большая ради езды и прыжка, с ней с трамплина падаешь камнем.
## Полёт начинается, когда сошли передние колёса: иначе тяжесть успевает уронить нос с края
func _fly(dt: float) -> void:
	if hit.has("FL") or hit.has("FR"):
		if air > 0.0: # приземлилась
			tossed = false
		air = 0.0
		return
	var rise := car.linear_velocity.y
	if air == 0.0:
		_ramp = rise > AIR_RISE
	air += dt
	if tossed or car.global_basis.y.y < 0.5:
		return
	var clear := car.get_contact_count() == 0 and grounded() == 0
	if not (_ramp and (clear or rise > 0.0)) and not (clear and air > AIR_WAIT):
		return
	# нос идёт по траектории, крена нет
	var v := car.linear_velocity
	var level := Vector3(v.x, 0.0, v.z)
	var up := Vector3.UP
	if level.length() > 1.0:
		up = (Vector3.UP - level.normalized() * clampf(v.y / level.length(), -AIR_NOSE, AIR_NOSE)).normalized()
	car.angular_velocity = car.angular_velocity * exp(-AIR_CALM * dt) + car.global_basis.y.cross(up) * AIR_LEVEL * dt
	car.apply_central_impulse(Vector3.UP * (U.GRAVITY - AIR_G) * car.mass * dt)


## колёса и руль: сжатие, поворот, вращение. input_steer -1..1
func animate(input_steer: float, dt: float) -> void:
	var forward := 0.0 if car.freeze else car.linear_velocity.dot(-car.global_basis.z) / U.STUD
	var target := steer_target(cfg, input_steer, forward, _wheelbase)
	shown += (target - shown) * (1.0 - exp(-10.0 * dt))
	for tag: String in car.wheels:
		var w: Dictionary = car.wheels[tag]
		var front: bool = tag[0] == "F"
		var like: String = tag if comp.has(tag) else "R" + tag[1]
		w.spin = fmod(w.get("spin", 0.0) - forward * U.STUD * dt / w.radius, TAU)
		car.set_wheel(tag, lift(like) if not car.freeze else 0.0, shown if front else 0.0, w.spin)
	car.set_steering(shown)
