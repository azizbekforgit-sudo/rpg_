extends Node3D
## Аварии: кто в кого попал и с какой силой. Скорость и здоровье меняет сама машина: hit, settle, hurt.
## Старое: CarFeel (predict, onReport), DamageService, Crash.client. Правила в crash_rules.gd.

const R := preload("res://scripts/cars/crash_rules.gd")
const Hero := preload("res://scripts/people/player.gd")
const Words := preload("res://scripts/game/words.gd")
const S := U.STUD
const HARD := 9.0 ## studs/с: слабее машины просто упираются
const RAM := 20.0 ## studs/с (20 км/ч): быстрее этого удар по патрульной уже таран
const PAIR_WAIT := 0.5 ## с: столько та же пара машин (и машина со стеной) второй раз не считается
const HURT_FROM := 40.0 ## км/ч: с такого удара больно и водителю
const HURT_PER_KMH := 0.33 ## здоровья за км/ч сверх того: 100 км/ч это 20 из 100
const HURT_MOST := 35.0 ## больше этого за один удар водитель не теряет
const HURT_WAIT := 1.0 ## с: столько после удара водителю снова не больно (серия касаний об один столб это один удар)
const POST_HARM := 0.25 ## здоровья машины за км/ч о столб в POST_KG кг
const POST_KG := 150.0
const POST_PLAYER := 0.33 ## доля этого урона, если за рулём игрок
const SCARE := 30.0 ## км/ч: слабее этого удара поток вокруг не пугается
const KEEP := 10.0 ## с: раз в столько забываем старые удары
const FEEL_FULL := 85.0 ## studs/с: удар, от которого искры, звук и тряска полные

var game: Game
var _clock := 0.0
var _samples := {} ## id машины -> [[t, скорость studs/с]]
var _pair := {} ## "a:b" -> время
var _puffs := {} ## вид облачка -> готовая сетка: новый материал на каждый удар дёргал картинку
var _forget_at := 0.0
var _hero_at := 0.0 ## раньше этого водителю снова не больно
var _wall_at := {} ## id -> раньше этого стену не считаем


func _init() -> void:
	process_physics_priority = -10 # до машин: запись скорости после них стирала толчок пружин, и кузов нырял


# ===== чистые функции =====

## сколько скорости изменилось рывком за 0.12 с (вместе с направлением), вид сверху
static func jolt(samples: Array, now: float) -> Vector3:
	var best := Vector3.ZERO
	for i in samples.size():
		if now - samples[i][0] > 0.6:
			continue
		for j in range(i + 1, samples.size()):
			if samples[j][0] - samples[i][0] > 0.12:
				break
			var d: Vector3 = samples[j][1] - samples[i][1]
			d.y = 0
			if d.length() > best.length():
				best = d
	return best


## сколько здоровья из 100 теряет герой за рулём от удара, изменившего скорость на kmh
static func driver_harm(kmh: float) -> float:
	return clampf((kmh - HURT_FROM) * HURT_PER_KMH, 0.0, HURT_MOST)


# ===== кадр =====

## кузов через ahead секунд. v в studs/с
static func _body(car: Car, v: Vector3, ahead := 0.0) -> Dictionary:
	return R.body(car.global_position / S + v * ahead, -car.global_basis.z, car.half.x / S, car.half.z / S, v, Car.MASS[car.kind])


## was: скорость до удара, after: строка из R.resolve. Всё в studs/с
func _push(car: Car, was: Vector3, after: Dictionary) -> void:
	car.hit((after.vel - was) * S, car.to_global(after.at * S), after.aim)
	_wall_at[car.get_instance_id()] = _clock + PAIR_WAIT # это уже посчитано


func _physics_process(dt: float) -> void:
	_clock += dt
	if _clock >= _forget_at:
		_forget_at = _clock + KEEP
		_forget()
	var cars := game.sys("cars") if game else null
	if cars == null:
		return
	var registry := game.sys("registry")
	for car: Car in cars.all.duplicate(): # удар может добавить в список машину потока
		if not is_instance_valid(car) or car.freeze:
			continue
		var id := car.get_instance_id()
		var v := car.linear_velocity / S
		if car.moved: # скорость или место сменили нарочно: это не удар о стену
			car.moved = false
			_samples.erase(id)
		if registry and _hit_cars(car, v, registry, dt):
			continue
		var samples: Array = _samples.get_or_add(id, [])
		samples.append([_clock, v - car.physics.drifted / S]) # дуга заноса меняет скорость нарочно: это не удар
		while _clock - samples[0][0] > 0.8:
			samples.pop_front()
		if _clock >= _wall_at.get(id, 0.0):
			var push := jolt(samples, _clock)
			if push.length() > HARD + 5.0: # 5 = запас на тормоз
				_wall_at[id] = _clock + PAIR_WAIT
				car.settle(push.length() * S)
				var at := _wall_point(car, v, push)
				crash(car, null, R.zone_at(at, car.half.x / S, car.half.z / S), push.length(), at)
				samples.clear()
		if v.length() > 5.0:
			_hit_props(car)
		if (car.driver == "player" or car.sunk > 0.0) and car.wade(Hero.water_at(car.global_position), dt) and car.driver == "player":
			var hud := game.sys("hud")
			if hud:
				hud.toast(Words.t("Мотор залило водой. Выбирайся на берег"), 4.0)


## номера убранных машин больше не придут: без уборки списки росли бы всю игру
func _forget() -> void:
	for list: Dictionary in [_pair, _wall_at]:
		for key: Variant in list.keys():
			if _clock - list[key] > KEEP:
				list.erase(key)
	for id: int in _samples.keys():
		if not is_instance_id_valid(id):
			_samples.erase(id)


## куда пришёлся удар о стену, в осях машины (studs): касания физики, нет их: луч, нет и его: край кузова
func _wall_point(car: Car, v: Vector3, push: Vector3) -> Vector3:
	var from := -push.normalized()
	var sum := Vector3.ZERO
	var weight := 0.0
	for t: Array in car.touched:
		if absf((t[2] as Vector3).dot(from)) > 0.5:
			var w: float = t[3] + 0.001
			sum += t[1] * w
			weight += w
	if weight > 0.0:
		return sum / weight / S
	var q := PhysicsRayQueryParameters3D.create(car.global_position, car.global_position + from * (car.half.z + 1.0))
	q.collision_mask = Layers.CITY | Layers.PROPS
	var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		return car.to_local(hit.position) / S
	var b := _body(car, v)
	return R.local(b, R.side_point(b, push))


func _hit_props(car: Car) -> void:
	var props := game.sys("props")
	if props == null or not props.has_method("hit"):
		return
	var v := car.linear_velocity
	var rest: float = props.hit(car, v, Car.MASS[car.kind])
	if rest >= 0.0:
		var flat := Vector3(v.x, 0, v.z)
		car.hit(flat.normalized() * rest - flat, car.global_position)
	# сбил столб или дерево: урон по скорости и весу сбитого
	if rest >= 0.0 and not props.struck.is_empty():
		var lost := (Vector2(v.x, v.z).length() - rest) / S
		var kg := 0.0
		for one: Dictionary in props.struck:
			kg += one.kg
		var harm: float = v.length() * 3.6 * POST_HARM * minf(kg / POST_KG, 2.0) / Car.MASS[car.kind]
		if car.driver == "player":
			harm *= POST_PLAYER
		if kg < POST_KG * 0.5 and lost <= HARD: # урна, знак: без искр
			if not car.only_player:
				car.hurt(harm)
		else:
			lost = maxf(lost, HARD)
			var at := car.to_local(props.struck[0].pos) / S
			at = Vector3(clampf(at.x, -car.half.x / S, car.half.x / S), 0.0, clampf(at.z, -car.half.z / S, car.half.z / S))
			crash(car, null, R.zone_at(at, car.half.x / S, car.half.z / S), lost, at, harm)
	props.struck.clear()


## удар считаем в том шаге, где кузова коснутся. Столкновение пары не отключаем: сквозь друг друга не проходят
func _hit_cars(car: Car, v: Vector3, registry: Node, dt: float) -> bool:
	for e: Dictionary in registry.all():
		var other: Car = e.car
		if other == null or other == car:
			continue
		var theirs: Vector3 = e.vel / S
		var meet := (v - theirs).length() # важно сближение: стоящую игрока тоже бьют
		if meet < HARD or other.global_position.distance_to(car.global_position) > car.half.z + other.half.z + 2.0 + meet * S * 0.1:
			continue
		var key := "%d:%d" % [mini(car.get_instance_id(), other.get_instance_id()), maxi(car.get_instance_id(), other.get_instance_id())]
		if _clock - _pair.get(key, -INF) < PAIR_WAIT or absf(other.global_position.y - car.global_position.y) > 3.0:
			continue
		var a := {}
		var b := {}
		var when := -1.0
		for k in 5: # четверть шага, в которой коснутся
			a = _body(car, v, dt * k / 4.0)
			b = _body(other, theirs, dt * k / 4.0)
			if R.touching(a, b, 0.3):
				when = dt * k / 4.0
				break
		if when < 0.0:
			continue
		var r := R.resolve(a, b)
		# по той, кому досталось сильнее: грузовик от малолитражки почти не тормозит, но удар был
		if r.is_empty():
			continue
		if maxf(r[0].dv, r[1].dv) < HARD:
			var traffic := game.sys("traffic") # лёгкий толчок: копия потока не становится настоящей, но замечает
			if not e.real and car.driver == "player" and traffic:
				traffic.light_bump(e.id)
			continue
		if not e.real: # машина потока от удара становится настоящей
			other = registry.make_real(e.id)
			if other == null:
				continue
		_ram(car, v, other, theirs)
		_ram(other, theirs, car, v)
		_pair[key] = _clock
		# доезжают до касания, и только потом скорости меняются: иначе между машинами щель
		car.slide(Vector3(v.x, 0, v.z) * when * S)
		if not other.freeze:
			other.slide(Vector3(theirs.x, 0, theirs.z) * when * S)
		_push(car, v, r[0])
		_push(other, theirs, r[1])
		# высота: посередине между центрами, иначе искры у порога
		var lift := clampf((other.global_position.y - car.global_position.y) / S / 2.0, -1.0, 1.0)
		if r[0].dv >= HARD:
			crash(car, other, r[0].zone, r[0].dv, Vector3(r[0].at.x, lift, r[0].at.z))
		if r[1].dv >= HARD:
			crash(other, car, r[1].zone, r[1].dv, Vector3(r[1].at.x, -lift, r[1].at.z))
		return true
	return false


## игрок сам въехал в патрульную машину с водителем: розыск. Скорости до удара, studs/с
func _ram(mine: Car, v: Vector3, other: Car, theirs: Vector3) -> void:
	if mine.driver != "player" or other.kind != "police" or other.driver in ["", "player"]:
		return
	var to := (other.global_position - mine.global_position).normalized()
	var push := v.dot(to)
	var wanted := game.sys("wanted")
	if wanted and push > RAM and push > -theirs.dot(to): # виноват тот, кто ехал навстречу быстрее
		wanted.ram(other.global_position)


# ===== урон =====

## удар по машине: dv в studs/с, at: точка касания в осях машины (studs). Кузов не мнётся, меняется только здоровье.
## Сигнал car.crashed несёт dv в м/с. harm: готовый урон машине, -1: по силе удара
func crash(car: Car, other: Object, zone: String, dv: float, at: Vector3, harm := -1.0) -> void:
	car.crashed.emit(car, other, zone, dv * S)
	if not car.only_player or (other is Car and (other as Car).driver == "player"):
		if harm < 0.0:
			var kmh := dv * S * 3.6 + car.ram
			harm = R.player_damage(kmh) if car.driver == "player" else R.damage(kmh)
		car.hurt(harm)
	var over := dv * S * 3.6 - HURT_FROM
	var hero := game.sys("player") if car.driver == "player" else null
	if hero and over > 0.0 and _clock >= _hero_at:
		_hero_at = _clock + HURT_WAIT
		hero.hurt(driver_harm(dv * S * 3.6), car)
	var traffic := game.sys("traffic")
	if traffic and dv * S * 3.6 > SCARE:
		traffic.panic_near(car.global_position) # поток пугается удара рядом
	_feel(car, at, dv)


# ===== чувство удара =====

func _puff(color: Color, amount: int, life: float, size: float, speed: float, gravity: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	var key := "%s %s" % [color.to_html(), size]
	if not _puffs.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = size * S / 2.0
		mesh.height = size * S
		mesh.radial_segments = 6
		mesh.rings = 3
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material = m
		_puffs[key] = mesh
	p.mesh = _puffs[key]
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = speed * S * 0.5
	p.initial_velocity_max = speed * S
	p.gravity = Vector3(0, -gravity * S, 0)
	return p


## искры, пыль, тряска; звук играет car_extras.gd по сигналу crashed
func _feel(car: Car, spot: Vector3, dv: float) -> void:
	var at := car.to_global(spot * S)
	var force := clampf(dv / FEEL_FULL, 0.1, 1.0)
	var bursts := [[Color8(255, 190, 80), int(30 * force), 34.0, 0.18, 0.4, 60.0], [Color8(150, 140, 125), int(10 * force), 7.0, 1.6, 0.9, -2.0]]
	for b: Array in bursts:
		var p := _puff(b[0], maxi(1, b[1]), b[4], b[3], b[2], b[5])
		p.one_shot = true
		p.explosiveness = 1.0
		add_child(p)
		p.global_position = at
		p.emitting = true
		p.finished.connect(p.queue_free)
	var enter := game.sys("enter")
	var camera := game.sys("camera")
	if enter and camera and enter.car_of_player() == car:
		camera.shake(clampf(0.1 + 0.6 * force, 0.1, 0.7))
