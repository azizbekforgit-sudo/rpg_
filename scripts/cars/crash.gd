extends Node3D
## Аварии: удар по массе без отскока, предметы, вмятины, дым, ремонт.
## Старое: CarFeel (predict, onReport), DamageService, Crash.client. Правила в crash_rules.gd.

const R := preload("res://scripts/cars/crash_rules.gd")
const S := U.STUD
const HARD := 9.0 ## studs/с: слабее машины просто упираются
const PAIR_WAIT := 0.5
const CALM := 0.8 ## с: за сколько возвращается сцепление
const SPIN := 1.6 ## рад/с: быстрее после удара машину не крутит
const TILT := 0.8 ## рад/с: сильнее после удара не кренит и не опрокидывает
const HOP := 1.5 ## м/с: выше после удара не подпрыгнет
const STEADY := 0.7 ## с: столько после удара держим эти пределы
const STORY_LEVEL := 2 ## в миссии машина едет не хуже среднего уровня, иначе погоню не закончить
const COAST := 1.5 ## с: толкнутая стоящая катится, потом ручник
const DENTED := 6 ## настоящих вмятин не больше, чем на стольких машинах
const DOOR_PUSH := 0.35 ## дверь мнётся сама, поэтому целиком вдавливается только на эту долю
const POST_DENT := 1.0 ## сила вмятины от сбитого столба, скамейки, знака (0: не мнёт)

var game: Game
var _clock := 0.0
var _tasks: Array[int] = [] ## фоновые расчёты вмятин: каждый надо дождаться
var _samples := {} ## id машины -> [[t, скорость studs/с]]
var _pair := {} ## "a:b" -> время
var _wall_at := {} ## id -> раньше этого стену не считаем
var _steady := {} ## id -> до какого времени держим пределы SPIN, TILT, HOP
var _shown := {} ## id -> {nodes, lids, gen}
var _dented: Array = [] ## id машин с продавленной сеткой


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


static func health_loss(dv: float) -> float:
	return R.depth(dv) * 20.0 # в старом коде здоровья нет: сделано так


func _exit_tree() -> void:
	for t: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	_tasks.clear()


# ===== кадр =====

## кузов через ahead секунд. v в studs/с
static func _body(car: Car, v: Vector3, ahead := 0.0) -> Dictionary:
	return R.body(car.global_position / S + v * ahead, -car.global_basis.z, car.half.x / S, car.half.z / S, v, Car.MASS[car.kind])


func _throw(car: Car, v: Vector3, spin: float, dv: float) -> void:
	if car.freeze:
		car.freeze = false
	if car.driver == "":
		car.coast = COAST
	car.linear_velocity = v * S
	car.angular_velocity.y = clampf(spin, -SPIN, SPIN)
	_settle(car, dv)
	_samples.erase(car.get_instance_id()) # это уже посчитано
	_wall_at[car.get_instance_id()] = _clock + 0.3


## сцепление слабеет по силе удара, вращение и прыжок ограничены
func _settle(car: Car, dv: float) -> void:
	car.physics.calm(CALM, R.LEVELS[R.hit_level(dv)].calm)
	_steady[car.get_instance_id()] = _clock + STEADY


func _keep_steady(car: Car) -> void:
	var id := car.get_instance_id()
	if not _steady.has(id):
		return
	if _clock > _steady[id]:
		_steady.erase(id)
		return
	var w := car.angular_velocity
	car.angular_velocity = Vector3(clampf(w.x, -TILT, TILT), clampf(w.y, -SPIN, SPIN), clampf(w.z, -TILT, TILT))
	car.linear_velocity.y = minf(car.linear_velocity.y, HOP)


func _physics_process(dt: float) -> void:
	_clock += dt
	while not _tasks.is_empty() and WorkerThreadPool.is_task_completed(_tasks[0]):
		WorkerThreadPool.wait_for_task_completion(_tasks.pop_front())
	var cars := game.sys("cars") if game else null
	if cars == null:
		return
	for car: Car in cars.all:
		if car.freeze or not is_instance_valid(car):
			continue
		var id := car.get_instance_id()
		var v := car.linear_velocity / S
		_keep_steady(car)
		if v.length() > HARD and _hit_cars(car, v, cars.all, dt):
			continue
		var samples: Array = _samples.get_or_add(id, [])
		samples.append([_clock, v])
		while _clock - samples[0][0] > 0.8:
			samples.pop_front()
		if _clock >= _wall_at.get(id, 0.0):
			var push := jolt(samples, _clock)
			if push.length() > HARD + 5.0: # 5 = запас на тормоз
				_wall_at[id] = _clock + 0.4
				_settle(car, push.length())
				var at := _wall_point(car, v, push)
				crash(car, null, R.zone_at(at, car.half.x / S, car.half.z / S), push.length(), at)
				samples.clear()
		if car.driver != "" and v.length() > 10.0:
			_hit_props(car)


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
	q.exclude = [car.get_rid()]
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
		var flat := Vector3(v.x, 0, v.z).normalized() * rest
		car.linear_velocity = Vector3(flat.x, v.y, flat.z)
		_samples.erase(car.get_instance_id()) # это не удар о стену
	# сбитое оставляет след: сколько скорости ушло бы на то, чтобы его сломать
	for p: Dictionary in props.struck:
		var dv := minf(sqrt(p.hold / Car.MASS[car.kind]) * 10.0 / PropStrength.KMH, v.length() / S) * POST_DENT
		var at: Vector3 = R.on_skin(car.to_local(p.pos) / S, car.half.x / S, car.half.z / S)[0]
		at.y = 0.0
		if dv > R.THRESHOLD: # урна и конус следа не оставляют
			crash(car, null, R.zone_at(at, car.half.x / S, car.half.z / S), dv, at)
	props.struck.clear()


## удар считаем в том шаге, где кузова коснутся. Столкновение пары не отключаем: сквозь друг друга не проходят
func _hit_cars(car: Car, v: Vector3, all: Array, dt: float) -> bool:
	for other: Car in all:
		if other == car or other.global_position.distance_to(car.global_position) > car.half.z + other.half.z + 2.0 + v.length() * S * 0.1:
			continue
		var key := "%d:%d" % [mini(car.get_instance_id(), other.get_instance_id()), maxi(car.get_instance_id(), other.get_instance_id())]
		if _clock - _pair.get(key, -INF) < PAIR_WAIT or absf(other.global_position.y - car.global_position.y) > 3.0:
			continue
		var theirs := Vector3.ZERO if other.freeze else other.linear_velocity / S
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
		if r.is_empty() or r[0].dv < HARD:
			continue
		_pair[key] = _clock
		# доезжают до касания, и только потом скорости меняются: иначе между мятыми машинами щель
		car.global_position += Vector3(v.x, 0, v.z) * when * S
		if not other.freeze:
			other.global_position += Vector3(theirs.x, 0, theirs.z) * when * S
		_throw(car, r[0].vel, r[0].spin, r[0].dv)
		_throw(other, r[1].vel, r[1].spin, r[1].dv)
		# высота: посередине между центрами, иначе джип мнёт седану порог
		var lift := clampf((other.global_position.y - car.global_position.y) / S / 2.0, -1.0, 1.0)
		crash(car, other, r[0].zone, r[0].dv, Vector3(r[0].at.x, lift, r[0].at.z))
		if r[1].dv >= HARD:
			crash(other, car, r[1].zone, r[1].dv, Vector3(r[1].at.x, -lift, r[1].at.z))
		return true
	return false


# ===== урон =====

## удар по машине: dv в studs/с, at: точка касания в осях машины (studs), без неё середина зоны.
## Сигнал car.crashed несёт dv в м/с
func crash(car: Car, other: Object, zone: String, dv: float, at := Vector3.INF) -> void:
	car.crashed.emit(car, other, zone, dv * S)
	var traffic := game.sys("traffic")
	if traffic:
		traffic.panic_near(car.global_position) # поток пугается удара рядом
	var hw := car.half.x / S
	var hl := car.half.z / S
	if not at.is_finite():
		at = R.anchor(zone, hw, hl)[0]
	if not R.apply_at(car.hits, at, hw, hl, dv, randi_range(1, 100000)):
		return
	car.health = maxf(0.0, car.health - health_loss(dv))
	if car.repaired.get_connections().is_empty():
		car.repaired.connect(clear.bind(car))
	_draw(car)
	_feel(car, at, R.depth(dv))


## ремонт: всё как было
func clear(car: Car) -> void:
	var id := car.get_instance_id()
	_undo(car)
	_dented.erase(id)
	car.physics.pull = 0.0
	car.physics.hurt(1.0)
	car.physics.calm(0.0, 0.0)
	_steady.erase(id)
	car.extras.broken = []
	for tag: String in car.wheels:
		car.wheels[tag].camber = 0.0
	car.set_wheels_dirty()


## keep: сетки не трогать, новая вмятина сама их сменит (иначе машина на миг целая)
func _undo(car: Car, keep := false) -> void:
	var entry: Dictionary = _shown.get(car.get_instance_id(), {})
	if entry.is_empty():
		return
	for n: Node in entry.nodes:
		if is_instance_valid(n):
			n.queue_free()
	for part: MeshInstance3D in entry.lids:
		part.transform = entry.lids[part]
	for side_: String in car.doors:
		car.bent.erase(side_)
		car.doors[side_].pivot.visible = true
		car.doors[side_].pivot.transform = car.door_transform(side_, car.doors[side_].amount)
	if not keep:
		for part: String in entry.meshes:
			_swap(car.model.get_node_or_null(part) as MeshInstance3D, entry.meshes[part])
	_shown.erase(car.get_instance_id())


## сменить сетку, а краску и горящие фары оставить
static func _swap(part: MeshInstance3D, mesh: Mesh) -> void:
	if part == null or part.mesh == mesh:
		return
	var paints := []
	for i in part.get_surface_override_material_count():
		paints.append(part.get_surface_override_material(i))
	part.mesh = mesh
	for i in mini(paints.size(), part.get_surface_override_material_count()):
		part.set_surface_override_material(i, paints[i])


func _box(car: Car, size: Vector3, at: Transform3D, color: Color, nodes: Array) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size * S
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	mesh.material = m
	mi.mesh = mesh
	mi.transform = Transform3D(at.basis, at.origin * S)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 80.0
	car.add_child(mi)
	nodes.append(mi)


static func _paint(car: Car) -> Color:
	var body := car.model.get_node_or_null("Body") as MeshInstance3D
	if body:
		for i in body.mesh.get_surface_count():
			if body.mesh.surface_get_name(i) == "Paint":
				return (body.get_active_material(i) as BaseMaterial3D).albedo_color
	return Color8(120, 120, 125)


static func _facing(out: Vector3, roll: float) -> Basis:
	return Basis.looking_at(out) * Basis(Vector3.BACK, roll)


func _draw(car: Car) -> void:
	var id := car.get_instance_id()
	var before: Dictionary = _shown.get(id, {}).get("meshes", {})
	_undo(car, true)
	var entry := {nodes = [], lids = {}, meshes = before}
	_shown[id] = entry
	var nodes: Array = entry.nodes
	var hits: Array = car.hits
	var hw := car.half.x / S
	var hl := car.half.z / S
	var height := R.CORNER * 1.8
	for c in car.get_children():
		if c is CollisionShape3D and c.name == &"Chassis":
			height = (c.shape as BoxShape3D).size.y / S
	var paint := _paint(car)
	# сколы и складки
	for hit: Dictionary in hits:
		for w: Dictionary in R.patches(hit, hw, hl, height):
			var centre: Vector3 = w.pos + w.out * (w.stick - 0.05)
			_box(car, Vector3(w.width, w.height, 0.1), Transform3D(_facing(w.out, deg_to_rad(w.roll)), centre),
				Color(paint.r * w.shade, paint.g * w.shade, paint.b * w.shade), nodes)
	_bend_lids(car, entry)
	_bend_doors(car)
	_break_glass(car, nodes)
	# фары
	car.extras.broken = []
	for lamp: String in ["L", "R"]:
		if R.depth_near(hits, Vector3(hw * (0.64 if lamp == "R" else -0.64), 0, -hl), hw, hl) >= 0.5:
			car.extras.broken.append(lamp)
			_box(car, Vector3(1, 0.45, 0.12), Transform3D(Basis(), Vector3(hw * 2 * (0.32 if lamp == "R" else -0.32), 0.1, -hl - 0.08)), Color8(25, 25, 28), nodes)
	var frame := R.frame(hits)
	var level := R.level(hits)
	var story := game.sys("story")
	var ride := mini(level, STORY_LEVEL) if story and story.busy() else level
	car.physics.pull = R.pull(hits, ride, hw, hl)
	for tag: String in car.wheels: # лёгкий удар колёса не гнёт
		car.wheels[tag].camber = frame.camber.get(tag, 0.0) if level >= 2 else 0.0
	car.set_wheels_dirty()
	if absf(frame.skew) > 1.0: # перекос: накладка крыши съезжает набок
		_box(car, Vector3(hw * 1.2, 0.06, 2), Transform3D(Basis(Vector3.BACK, deg_to_rad(frame.skew * 2)), Vector3(0, height / 2 + 0.05, 0)), paint, nodes)
	car.physics.hurt(R.LEVELS[ride].speed, R.LEVELS[ride].accel)
	if level == 3 or (level == 2 and R.front(hits) > R.STEAM_FRONT): # тяжёлый: тёмный дым; средний с мятым носом: пар
		var smoke := _puff(Color(0.9, 0.9, 0.9, 0.5) if level < 3 else Color(0.35, 0.35, 0.35, 0.7), 12, 2.5, 0.5, 1.5, -0.6)
		smoke.position = Vector3(0, height / 2, -hl * 0.72) * S
		car.add_child(smoke)
		nodes.append(smoke)
	_dent(car, entry)


func _bend_lids(car: Car, entry: Dictionary) -> void:
	for n: Node in car.model.get_children():
		var part := n as MeshInstance3D
		if part == null:
			continue
		var name_ := String(part.name)
		var finish := "F" if name_.ends_with("Hood") else ("B" if name_.ends_with("Trunk") or name_.ends_with("Hatch") or name_.ends_with("Tailgate") else "")
		if finish == "":
			continue
		var open := R.lid(car.hits, finish)
		if open <= 0.0:
			continue
		entry.lids[part] = part.transform
		var box := part.mesh.get_aabb()
		# капот держится у стекла (задний край), багажник у крыши (передний)
		var hinge := Vector3(box.get_center().x, box.end.y, box.end.z if finish == "F" else box.position.z)
		var angle := deg_to_rad(open) if finish == "F" else -deg_to_rad(open)
		var c := R.corner(car.hits, finish)
		var twist := Basis(Vector3.UP, deg_to_rad(c.x * 4.0)) * Basis(Vector3.BACK, -deg_to_rad(c.x * 5.0))
		var shift := Vector3(-c.x * 0.25, -c.y, 0) * S
		part.transform = Transform3D(Basis(), hinge + shift) * Transform3D(twist * Basis(Vector3.RIGHT, angle), Vector3.ZERO) * Transform3D(Basis(), -hinge)


func _bend_doors(car: Car) -> void:
	for side_: String in car.doors:
		var lr := "L" if side_.ends_with("L") else "R"
		var inward := -1.0 if lr == "R" else 1.0
		var at: Vector3 = car.doors[side_].at
		# глубина в ближайшем к удару месте двери: дальняя дверь целая
		var deep := 0.0
		for h: Dictionary in car.hits:
			var p: Vector3 = R.spot(h, car.half.x / S, car.half.z / S)[0]
			var reach: float = car.doors[side_].size.z / S / 2.0
			var z := clampf(p.z, at.z / S - reach, at.z / S + reach)
			deep = maxf(deep, R.depth_near([h], Vector3(-inward * car.half.x / S, 0, z), car.half.x / S, car.half.z / S))
		var d := R.door_bend(deep)
		if d.is_empty():
			continue
		d.push *= DOOR_PUSH
		var move := Transform3D(Basis(Vector3.UP, inward * deg_to_rad(d.angle)), Vector3(inward * d.push * S, 0, 0))
		if d.state == "hang":
			move = Transform3D(Basis(Vector3.BACK, inward * deg_to_rad(12)) * Basis(Vector3.RIGHT, deg_to_rad(6)), Vector3(inward * d.push * S, -0.35 * S, 0))
		car.bent[side_] = Transform3D(Basis(), at) * move * Transform3D(Basis(), -at)
		car.doors[side_].pivot.transform = car.door_transform(side_, car.doors[side_].amount)
		car.doors[side_].pivot.visible = d.state != "off"


## белые нитки трещин: бок на стёклах дверей, перёд и зад на наклонных стёклах кабины
func _break_glass(car: Car, nodes: Array) -> void:
	var cabin: Array = Car.parts(car.kind).cabin
	for hit: Dictionary in car.hits:
		if R.glass(hit.depth) == "":
			continue
		var spot := R.spot(hit, car.half.x / S, car.half.z / S)
		var out: Vector3 = spot[1]
		var at := Vector3.ZERO
		var look := out
		if absf(out.x) >= absf(out.z):
			var door_side := ""
			for side_: String in car.doors: # стекло той двери, что ближе к удару
				if side_.ends_with("R" if out.x > 0 else "L") and (door_side == "" or absf(car.doors[side_].at.z / S - spot[0].z) < absf(car.doors[door_side].at.z / S - spot[0].z)):
					door_side = side_
			if door_side == "" or absf(car.doors[door_side].at.z / S - spot[0].z) > car.doors[door_side].size.z / S / 2.0 + R.radius(hit.depth):
				continue
			look = Vector3(signf(out.x), 0, 0)
			var box_at: Vector3 = car.doors[door_side].at / S
			at = Vector3(look.x * (car.half.x / S + 0.02), box_at.y + car.doors[door_side].size.y / S * 0.25, box_at.z)
		elif not cabin.is_empty():
			var c := Car.vec(cabin[0].pos)
			var size := Car.vec(cabin[0].size)
			at = Vector3(clampf(spot[0].x, -size.x * 0.35, size.x * 0.35), c.y, c.z + signf(out.z) * size.z * 0.5)
			look = Vector3(0, 0.8, signf(out.z) * 0.6).normalized()
		else:
			continue
		var random := R.Rng.new(hit.seed + 17)
		for i in (12 if R.glass(hit.depth) == "gone" else 6):
			var turn := Basis.looking_at(look) * Basis(Vector3.BACK, random.next() * TAU)
			_box(car, Vector3(0.4 + random.next() * 0.7, 0.03, 0.03), Transform3D(turn, at + look * 0.1), Color8(225, 235, 240), nodes)


# ===== настоящая вмятина =====

## вершины у удара вдавлены внутрь: кузов, двери, капот, багажник. Крупные грани сначала дробим, расчёт в фоне
func _dent(car: Car, entry: Dictionary) -> void:
	var id := car.get_instance_id()
	_dented = _dented.filter(func(i: int) -> bool: return instance_from_id(i) != null) # убранные машины места не занимают
	if not _dented.has(id):
		if _dented.size() >= DENTED:
			return
		_dented.append(id)
	var hits: Array = car.hits.duplicate(true)
	var hw := car.half.x / S
	var hl := car.half.z / S
	var work := [] ## [имя детали, сетка, поверхности]
	for n: Node in car.model.get_children():
		var part := n as MeshInstance3D
		if part == null or part.mesh == null or String(part.name).begins_with("Wheel") or part.name == &"Steering":
			continue
		var name_ := String(part.name)
		var source: Mesh = entry.meshes.get(name_, part.mesh)
		var box := source.get_aabb()
		if not hits.any(func(h: Dictionary) -> bool: return box.grow(R.radius(h.depth) * S).has_point((R.spot(h, hw, hl)[0] as Vector3) * S)):
			continue
		entry.meshes[name_] = source
		var surfaces := []
		for i in source.get_surface_count():
			surfaces.append(source.surface_get_arrays(i))
		work.append([name_, source, surfaces])
	var gen := Time.get_ticks_usec()
	entry.gen = gen
	var done := func(made: Array) -> void:
		var now: Dictionary = _shown.get(id, {})
		var owner_ := instance_from_id(id) as Car # саму машину в лямбду не берём: её могут убрать
		# пока считали, машину починили, убрали или ударили ещё раз
		if now.get("gen") != gen or owner_ == null:
			return
		for k in made.size():
			var source: Mesh = work[k][1]
			var mesh := ArrayMesh.new()
			for i in made[k].size():
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[k][i])
				mesh.surface_set_material(i, source.surface_get_material(i))
				mesh.surface_set_name(i, source.surface_get_name(i))
			_swap(owner_.model.get_node_or_null(work[k][0]) as MeshInstance3D, mesh)
	_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var made := []
		for w: Array in work:
			made.append(w[2].map(func(arrays: Array) -> Array: return pressed(arrays, hits, hw, hl)))
		done.call_deferred(made)))


## копия массивов поверхности с вмятинами. hits как в журнале, hw и hl в studs
static func pressed(arrays: Array, hits: Array, hw: float, hl: float) -> Array:
	var verts: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var normals: PackedVector3Array = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	var colours: PackedColorArray = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var spots := []
	for h: Dictionary in hits:
		var a := R.spot(h, hw, hl)
		spots.append([(a[0] as Vector3) * S, a[1], h.depth, h.seed, R.radius(h.depth) * S])
	# дробим грани у удара: у коробочного кузова вершины только по углам
	var edge := 0.9 * S
	for pass_ in 4:
		var out := PackedInt32Array()
		var mids := {}
		var split := false
		for t in range(0, index.size(), 3):
			var tri := [index[t], index[t + 1], index[t + 2]]
			var longest := 0
			var length := 0.0
			for k in 3:
				var d := verts[tri[k]].distance_to(verts[tri[(k + 1) % 3]])
				if d > length:
					length = d
					longest = k
			var near := false
			if length > edge:
				var centre: Vector3 = (verts[tri[0]] + verts[tri[1]] + verts[tri[2]]) / 3.0
				for s: Array in spots:
					near = near or centre.distance_to(s[0]) < s[4] + length
			if not near:
				out.append_array(PackedInt32Array(tri))
				continue
			var i: int = tri[longest]
			var j: int = tri[(longest + 1) % 3]
			var o: int = tri[(longest + 2) % 3]
			var key := Vector2i(mini(i, j), maxi(i, j))
			if not mids.has(key):
				mids[key] = verts.size()
				verts.append((verts[i] + verts[j]) / 2.0)
				normals.append((normals[i] + normals[j]).normalized())
				colours.append(colours[i].lerp(colours[j], 0.5))
			var m: int = mids[key]
			out.append_array(PackedInt32Array([i, m, o, m, j, o]))
			split = true
		index = out
		if not split:
			break
	var moved := {}
	for v in verts.size():
		var rel := verts[v]
		var shift := Vector3.ZERO
		for s: Array in spots:
			var dist := rel.distance_to(s[0]) / S
			# шум по месту, а не по вершине: соседние материалы расходиться не должны
			var noise := fposmod(sin(rel.x * 12.9898 + rel.y * 78.233 + rel.z * 37.719 + s[3] % 97) * 43758.5453, 1.0)
			shift -= (s[1] as Vector3) * R.press(dist, s[2], noise) * S
		verts[v] = rel + shift
		if shift != Vector3.ZERO:
			moved[v] = Vector3.ZERO
	# новые нормали у вмятины: без них на ней нет ни света, ни тени
	for t in range(0, index.size(), 3):
		if moved.has(index[t]) or moved.has(index[t + 1]) or moved.has(index[t + 2]):
			var face := (verts[index[t + 1]] - verts[index[t]]).cross(verts[index[t + 2]] - verts[index[t]])
			for k in 3:
				var v := index[t + k]
				if moved.has(v):
					moved[v] += face if face.dot(normals[v]) >= 0.0 else -face
	for v: int in moved:
		if (moved[v] as Vector3).length_squared() > 1e-12:
			normals[v] = (moved[v] as Vector3).normalized()
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = verts
	made[Mesh.ARRAY_NORMAL] = normals
	made[Mesh.ARRAY_COLOR] = colours
	made[Mesh.ARRAY_INDEX] = index
	return made


# ===== чувство удара =====

func _puff(color: Color, amount: int, life: float, size: float, speed: float, gravity: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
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
	p.mesh = mesh
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = speed * S * 0.5
	p.initial_velocity_max = speed * S
	p.gravity = Vector3(0, -gravity * S, 0)
	return p


## искры, пыль, стекло, глухой звук, тряска
func _feel(car: Car, spot: Vector3, depth_: float) -> void:
	var at := car.to_global(spot * S)
	var force := clampf(depth_ / 2.0, 0.1, 1.0)
	var bursts := [[Color8(255, 190, 80), int(30 * force), 34.0, 0.18, 0.4, 60.0], [Color8(150, 140, 125), int(10 * force), 7.0, 1.6, 0.9, -2.0]]
	if depth_ >= 0.5:
		bursts.append([Color8(200, 230, 240), int(25 * force), 16.0, 0.16, 0.8, 90.0])
	for b: Array in bursts:
		var p := _puff(b[0], maxi(1, b[1]), b[4], b[3], b[2], b[5])
		p.one_shot = true
		p.explosiveness = 1.0
		add_child(p)
		p.global_position = at
		p.emitting = true
		p.finished.connect(p.queue_free)
	car.extras.thud(0.4 + force, 0.55)
	var enter := game.sys("enter")
	var camera := game.sys("camera")
	if enter and camera and enter.car_of_player() == car:
		camera.shake(clampf(0.1 + 0.6 * force, 0.1, 0.7))
