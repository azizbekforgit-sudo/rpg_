extends Node
## Погоня за машиной игрока вне миссий. Патрульную отдаёт wanted.gd (take), ведёт её тот же водитель, что в миссиях (pilot.gd).
## Две звезды: одна подрезает, вторая сзади. Три: спереди, сбоку и сзади. Четыре и пять: ещё таран и машина поперёк дороги.
## Для pilot.gd этот узел играет роль story_cars.gd: get_car, broken, move, launch, driver_of.

const Pilot := preload("res://scripts/game/pilot.gd")
const Enter := preload("res://scripts/cars/enter.gd")
const S := U.STUD
# ===== что можно крутить =====
const THINK := 0.15 ## с
const SIGHT := 75.0 ## м
const TOP := [33.0, 33.0, 36.0, 40.0, 42.0] ## м/с по звёздам: быстрее не гонятся
const SEARCH := 17.0 ## м/с: не видят, едут к последнему месту и ищут
const LEAVE := 14.0 ## м/с: звёзды погасли, уезжают
const ROLES := 3.0 ## с: на столько раздают места
const GAP := 7.5 ## м между серединами машин на ходу
const GAP_SLOW := 5.3 ## м: зажимают
const SIDE := 3.3 ## м: столько сбоку
const SLOW := 15.0 / 3.6 ## м/с: игрок почти стоит, сжимают
const STAND := 8.0 / 3.6 ## м/с: стоит, машины встают вплотную
const BRAKE := 0.72 ## передняя едет с такой долей скорости игрока
const RAM_FROM := 50.0 / 3.6 ## м/с: таранят с этой скорости
const RAM_TIME := 3.5 ## с таранит
const RAM_REST := 4.5 ## с едет сзади
const RAM_MORE := 8.0 ## м/с быстрее игрока
const KEEP := 45.0 ## studs: вторая держится позади
const BLOCK_AHEAD := 155.0 ## м: ближе 150 её появление видно
const BLOCK_EVERY := 12.0 ## с
const BLOCK_FROM := 30.0 / 3.6 ## м/с
const FOOT_STOP := 18.0 ## м: игрок пеший, дальше пойдёт экипаж
const CREW_IN := 6.0 ## м: экипаж успел сесть
const CREW_WAIT := 0.8 ## с: машина стоит, потом выходят
const TOO_FAR := 220.0 ## м: отстала, вместо неё приедет другая
const FAR_HIDDEN := 130.0 ## м: то же, если её не видно
const LOOK_ROUND := [30.0, 60.0] ## м: ищут вокруг последнего места
# =============================

var game: Game
var wanted: Node
var pilot: Node
var list := {} ## имя -> {car, driver, wait, mode, role, crew, still, spot, last, side}. mode: go, hold, block, leave
var _n := 0
var _tick := 0.0
var _clock := 0.0
var _roles_at := 0.0
var _block_at := 0.0


func start() -> void:
	pilot = Pilot.new()
	pilot.game = game
	pilot.cars = self
	pilot.graph = Pilot.load_graph()
	add_child(pilot)
	var enter := game.sys("enter")
	if enter:
		enter.stolen.connect(func(car: Car, _victim: int) -> void: _release(_name_of(car)))


# ===== что спрашивает pilot.gd =====

func get_car(name_: String) -> Object:
	if name_ == "taxi":
		return wanted._driving()
	var r: Dictionary = list.get(name_, {})
	return r.car if not r.is_empty() and is_instance_valid(r.car) else null


func broken(name_: String) -> bool:
	var car := get_car(name_) as Car
	return car == null or car.health <= 0.0


func move(name_: String, place: Dictionary) -> void:
	var car := get_car(name_) as Car
	if car:
		car.place(Transform3D(Basis(Vector3.UP, place.yaw), place.pos * S + Vector3(0, car.height, 0)))
		car.wake()


func launch(name_: String, kmh: float) -> void:
	var car := get_car(name_) as Car
	if car:
		car.launch(kmh)


func driver_of(name_: String) -> String:
	return list[name_].driver if list.has(name_) else "story"


# ===== что спрашивает wanted.gd =====

## сколько машин гонится
func size() -> int:
	return list.values().filter(func(r: Dictionary) -> bool: return r.mode != "leave").size()


func owns(car: Object) -> bool:
	var name_ := _name_of(car)
	return name_ != "" and list[name_].mode != "leave"


func places() -> Array:
	var out := []
	for name_: String in list:
		var car := get_car(name_) as Car
		if car and list[name_].mode != "leave":
			out.append(car.global_position)
	return out


## машина потока id становится настоящей и гонится
func take(id: int) -> bool:
	var registry := game.sys("registry")
	var car: Car = registry.make_real(id) if registry else null
	if car == null or car.driver == "player" or car.health <= 0.0 or _name_of(car) != "":
		return false
	wanted.uniform(id) # при переходе поток мог посадить прохожего
	_n += 1
	# три шага водитель «чужой»: за это время traffic.gd перестаёт вести её обратно в поток
	list["police_%d" % _n] = {car = car, driver = car.driver if car.driver != "" else "story", wait = 3, mode = "go", role = "", crew = [],
		still = 0.0, spot = null, last = Vector3.INF, side = 1.0}
	car.driver = "story"
	car.extras.set_siren(true)
	_roles_at = 0.0
	return true


## звёзд нет: сирены гаснут, машины уезжают и пропадают, когда их не видно
func leave() -> void:
	for name_: String in list:
		var r: Dictionary = list[name_]
		r.mode = "leave"
		r.spot = null
		r.crew = []
		if is_instance_valid(r.car):
			r.car.extras.set_siren(false)


# ===== хозяйство =====

func _name_of(car: Object) -> String:
	for name_: String in list:
		if is_same(list[name_].car, car):
			return name_
	return ""


## больше не наша: угнали, разбили, убрали
func _release(name_: String) -> void:
	if name_ == "":
		return
	var car := get_car(name_) as Car
	pilot.drop(name_)
	list.erase(name_)
	if car:
		car.extras.set_siren(false)


func _remove(name_: String) -> void:
	var r: Dictionary = list[name_]
	var car := get_car(name_) as Car
	pilot.drop(name_)
	list.erase(name_)
	if r.driver.is_valid_int():
		game.sys("people").despawn(int(r.driver))
	if car:
		game.sys("cars").remove(car)


## разбита: водитель вылезает, дальше он пеший
func _wrecked(name_: String) -> void:
	var r: Dictionary = list[name_]
	var car: Car = r.car
	_release(name_)
	car.control(0.0, 0.0, true)
	car.driver = ""
	if not r.driver.is_valid_int():
		return
	var id := int(r.driver)
	var people := game.sys("people")
	people.unseat(id, _doors(car)[0])
	if wanted.stars > 0 and wanted._chasers() < wanted.MAX_CHASERS and people.get_npc(id) != null:
		wanted._assign(id, {type = "police", player = true, npc = -1, pos = game.focus().global_position})


func _hidden(car: Car) -> bool:
	return not pilot.seen(car.global_position / S)


## места у машины, где встаёт экипаж: с той стороны, где нет машины игрока
func _doors(car: Car) -> Array:
	var ground := car.global_position - Vector3.UP * car.height
	var out: Array = wanted._doors({pos = ground, look = -car.global_basis.z})
	var mine: Car = wanted._driving()
	if mine and Enter.hull_distance(mine.global_transform, mine.half, out[0]) < 0.6:
		out = out.map(func(at: Vector3) -> Vector3: return ground * 2.0 - at)
	return out


# ===== кадр =====

func _physics_process(dt: float) -> void:
	if list.is_empty() or not game.is_ready:
		return
	_clock += dt
	var cars := game.sys("cars")
	for name_: String in list.keys():
		var r: Dictionary = list[name_]
		if not is_instance_valid(r.car) or not cars.all.has(r.car):
			_remove(name_)
			continue
		var car: Car = r.car
		if car.driver == "player":
			_release(name_)
		elif car.health <= 0.0:
			_wrecked(name_)
		elif r.wait > 0:
			r.wait -= 1
			if r.wait == 0:
				car.driver = r.driver
		elif r.mode in ["hold", "block"]:
			car.driver = r.driver
			car.control(0.0, 0.0, true)
	_tick += dt
	if _tick >= THINK:
		_think(_tick)
		_tick = 0.0


func _think(dt: float) -> void:
	var focus := game.focus()
	if focus == null:
		return
	var here := focus.global_position
	var names: Array = list.keys().filter(func(k: String) -> bool: return list[k].wait == 0)
	var seen := false
	for name_: String in names.duplicate():
		var r: Dictionary = list[name_]
		var far: float = r.car.global_position.distance_to(here)
		if r.mode == "leave":
			names.erase(name_)
			_go_away(name_, r, here, far)
		elif far > TOO_FAR and (r.mode != "block" or _hidden(r.car)) or far > FAR_HIDDEN and r.mode != "block" and _hidden(r.car):
			names.erase(name_)
			_remove(name_)
		elif wanted._sees(r.car.global_position, SIGHT):
			seen = true
	if names.is_empty() or wanted.stars == 0:
		return
	if seen:
		wanted.seen(here)
	var mine: Car = wanted._driving()
	if not seen:
		for name_: String in names:
			_search(name_, list[name_])
	elif mine == null:
		for name_: String in names:
			_to_foot(name_, list[name_], here, dt)
	else:
		_box_in(names, mine, dt)


## едет прочь; с глаз долой: убираем
func _go_away(name_: String, r: Dictionary, here: Vector3, far: float) -> void:
	var car: Car = r.car
	if far > 170.0 or far > 40.0 and _hidden(car):
		_remove(name_)
		return
	if r.spot == null:
		var away := Vector3(car.global_position.x - here.x, 0, car.global_position.z - here.z)
		r.spot = car.global_position + (away.normalized() if away.length() > 2.0 else -car.global_basis.z) * 300.0
	pilot.police(name_, LEAVE / S, r.spot / S, false)
	pilot.slot(name_, null)
	pilot.tune(name_, LEAVE / S)


func _drive(name_: String, r: Dictionary, speed: float, spot: Vector3, sees: bool, place: Variant = null, keep := 0.0) -> void:
	_resume(r)
	pilot.police(name_, speed / S, spot / S, sees)
	pilot.tune(name_, speed / S, keep)
	pilot.slot(name_, place)


## встаёт на ручник; постояла: выходит экипаж
func _hold(name_: String, r: Dictionary, dt: float) -> void:
	r.mode = "hold"
	pilot.drop(name_)
	r.still = r.still + dt if r.car.linear_velocity.length() < 1.5 else 0.0
	if r.still < CREW_WAIT or not r.crew.is_empty() or wanted._chasers() >= wanted.MAX_CHASERS:
		return
	for at: Vector3 in _doors(r.car):
		var id: int = wanted._spawn_service("police", at)
		if id >= 0:
			r.crew.append(id)
			wanted._assign(id, {type = "police", player = true, npc = -1, pos = game.focus().global_position})


## снова едет: кто у машины, сел, остальные бегут сами
func _resume(r: Dictionary) -> void:
	r.mode = "go"
	r.still = 0.0
	for id: int in r.crew:
		var d: Dictionary = wanted._npc(id)
		if not d.is_empty() and d.state == "Duty" and d.pos.distance_to(r.car.global_position) < CREW_IN:
			game.sys("people").despawn(id)
	r.crew = []


## не видят: к последнему месту, потом ищут вокруг
func _search(name_: String, r: Dictionary) -> void:
	if r.mode == "block":
		_block_over(r)
	if wanted.last_seen() == null:
		return
	var last: Vector3 = wanted.last_seen()
	if r.spot == null or last.distance_to(r.last) > wanted.CAR_MOVED:
		r.last = last
		r.spot = last
	elif r.car.global_position.distance_to(r.spot) < 14.0:
		wanted._on_spot()
		r.spot = last + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(LOOK_ROUND[0], LOOK_ROUND[1])
	_drive(name_, r, SEARCH, r.spot, false)


## игрок вышел из машины: подъезжают, встают, дальше пешком
func _to_foot(name_: String, r: Dictionary, here: Vector3, dt: float) -> void:
	var far: float = r.car.global_position.distance_to(here)
	if far < (FOOT_STOP * 2.0 if r.mode == "hold" else FOOT_STOP):
		_hold(name_, r, dt)
	else:
		_drive(name_, r, SEARCH if far > 50.0 else 9.0, here, true)


# ===== коробочка =====

## where: x вправо, y вперёд от середины машины игрока, м
static func where(mine: Car, pos: Vector3) -> Vector2:
	var fwd := -mine.global_basis.z
	fwd = Vector3(fwd.x, 0, fwd.z).normalized()
	var d := pos - mine.global_position
	return Vector2(d.dot(fwd.cross(Vector3.UP)), d.dot(fwd))


## кто где едет. at: имя -> место у машины игрока. Чистая функция
static func roles(at: Dictionary, stars: int) -> Dictionary:
	var names := at.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return at[a].length() < at[b].length())
	var out := {}
	if names.is_empty():
		return out
	if stars <= 2 or names.size() == 1:
		for i in names.size():
			out[names[i]] = "cut" if i == 0 else "tail"
		return out
	var near := names.slice(0, 3 if stars == 3 else 4)
	var first: String = near.reduce(func(a: String, b: String) -> String: return b if at[b].y > at[a].y else a)
	out[first] = "front"
	near.erase(first)
	var second: String = near.reduce(func(a: String, b: String) -> String: return b if absf(at[b].y) < absf(at[a].y) else a)
	out[second] = "side" if near.size() > 1 else ("ram" if stars >= 4 else "tail")
	near.erase(second)
	for i in near.size():
		out[near[i]] = "ram" if stars >= 4 and i == 0 else "tail"
	for name_: String in names:
		if not out.has(name_):
			out[name_] = "tail"
	return out


func _box_in(names: Array, mine: Car, dt: float) -> void:
	var pace := Vector2(mine.linear_velocity.x, mine.linear_velocity.z).length()
	var at := {}
	for name_: String in names:
		if list[name_].mode == "block":
			var gone := where(mine, list[name_].car.global_position)
			if gone.y > -8.0 and gone.length() < TOO_FAR and pace > STAND:
				continue
			_block_over(list[name_])
		at[name_] = where(mine, list[name_].car.global_position)
	if _clock >= _roles_at:
		_roles_at = _clock + ROLES
		var got := roles(at, wanted.stars)
		for name_: String in got:
			list[name_].role = got[name_]
			list[name_].side = 1.0 if at[name_].x >= 0.0 else -1.0
	if wanted.stars >= 4 and pace > BLOCK_FROM and _clock >= _block_at:
		_block_at = _clock + (BLOCK_EVERY if _set_block(at, mine) else 2.0)
	for name_: String in at:
		if list[name_].mode != "block":
			_take_place(name_, list[name_], at[name_], mine, pace, dt)


func _take_place(name_: String, r: Dictionary, at: Vector2, mine: Car, pace: float, dt: float) -> void:
	var car: Car = r.car
	var more := maxf(0.0, mine.half.z - 2.2) # за длинным грузовиком места дальше
	var gap := (GAP_SLOW if pace < SLOW else GAP) + more
	var here := mine.global_position
	var top: float = TOP[wanted.stars - 1]
	# игрок встал, а машина уже вплотную: стоит, пока не вырвется
	if pace < (SLOW if r.mode == "hold" else STAND) and at.length() < gap + (0.7 if r.mode == "hold" else 0.5):
		_hold(name_, r, dt)
		return
	if pace >= SLOW:
		if r.role in ["cut", ""]:
			_drive(name_, r, top, here, true)
			return
		if r.role == "ram" and pace > RAM_FROM and at.y < 0.0 and fmod(_clock, RAM_TIME + RAM_REST) < RAM_TIME:
			_drive(name_, r, minf(top, pace + RAM_MORE), here, true, Vector2(0.8 * r.side, maxf(-1.5, at.y + 4.0)))
			return
		if r.role in ["tail", "ram"] and wanted.stars <= 2:
			_drive(name_, r, top, here, true, null, KEEP)
			return
	var want := -gap ## где ехать вдоль дороги
	var side := 0.0
	match r.role:
		"front", "cut":
			want = gap
			side = SIDE * r.side if at.y < gap * 0.7 else 0.0 # сначала обходит сбоку, потом встаёт перед носом
		"side":
			want = 0.5
			side = (SIDE + maxf(0.0, mine.half.x - 0.9)) * r.side
	var speed := pace + clampf((want - at.y) * 0.8, -8.0, 12.0)
	if r.role == "front" and at.y > gap * 0.7 and absf(at.x) < 1.8:
		speed = minf(speed, pace * BRAKE)
	var ahead := clampf(car.linear_velocity.length() * 0.5, 4.0, 12.0) # цель всегда впереди носа, иначе развернётся
	_drive(name_, r, clampf(speed, 0.0, top), here, true, Vector2(side, maxf(want, at.y) + ahead))


## дальняя и невидимая встаёт поперёк дороги впереди по ходу игрока. true: встала
func _set_block(at: Dictionary, mine: Car) -> bool:
	if list.values().any(func(r: Dictionary) -> bool: return r.mode == "block"):
		return false
	var best := ""
	for name_: String in at:
		if at[name_].length() > 50.0 and _hidden(list[name_].car) and (best == "" or at[name_].length() > at[best].length()):
			best = name_
	if best == "":
		return false
	var look := Vector3(mine.linear_velocity.x, 0, mine.linear_velocity.z).normalized()
	var place: Dictionary = pilot.on_road((mine.global_position + look * BLOCK_AHEAD) / S, look)
	if place.is_empty():
		return false
	var off: Vector3 = place.pos * S - mine.global_position
	var along := Vector3(-sin(place.yaw), 0, -cos(place.yaw))
	# дорога впереди та же, а не соседняя: прямая и без поворота
	if absf(along.dot(look)) < 0.85 or absf(off.dot(look.cross(Vector3.UP))) > 12.0 or off.length() < BLOCK_AHEAD * 0.8 \
			or pilot.seen(place.pos) or not pilot.vacant(place.pos, list[best].car):
		return false
	_resume(list[best])
	pilot.drop(best)
	move(best, {pos = place.pos, yaw = place.yaw + PI / 2.0})
	list[best].mode = "block"
	return true


func _block_over(r: Dictionary) -> void:
	r.mode = "go"
	r.role = "tail"
