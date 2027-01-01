extends Node3D
## Поток: запись в TrafficCore + замороженная копия машины. Старое: TrafficService, Traffic.client.
## Снаружи метры, внутри ядра studs.

const ON_LANE := 3.5 ## studs: человек на проезжей части, его объезжают с запасом метр, а не впритирку
const HONK_FAR := 15.0 ## м: гудок слышит машина впереди не дальше
const SIREN_FAR := 40.0 ## м: сирене уступают не дальше
const SIDE_NEAR := 3.0 ## м вбок: ещё наш путь
const Core := preload("res://scripts/cars/traffic_core.gd")
const G := preload("res://scripts/cars/road_graph.gd")
const Night := preload("res://scripts/world/night.gd")
const Quality := preload("res://scripts/world/quality.gd")
const S := U.STUD
const M := Core.M ## studs в метре по старой мерке
## сколько машин потока держать вокруг игрока, [меньше, больше]: какая улица, такое и число
const YARD_CARS := [0, 1] ## двор, очень узкий проезд
const NARROW_CARS := [1, 2] ## жилая улица
const ROAD_CARS := [9, 11] ## обычная улица
const AVENUE_CARS := [20, 24] ## проспект
const WIDE_NEED := 2.6 / 0.28 ## studs: полоса у́же этой без грузовиков и фургонов
const WIDE := ["truck", "van", "furgoncha"]
const YARD_WIDTH := 2.8 / 0.28 ## studs: полоса у́же этой уже дворовый проезд
const NARROW_MOST := 3 ## на узких улицах машин разом в радиусе NARROW_NEAR
const AVENUE_WEIGHT := 3.0 ## во столько раз чаще машина появляется на проспекте, чем во дворе рядом
const MISSION_SHARE := 0.6 ## в миссии и при розыске остаётся такая доля
const ROAD_WAIT := 3.0 ## с: столько едем по новой улице, прежде чем сменить число
const YARD := 14.0 * M ## дальше от дороги считаем двором
const NARROW_NEAR := 150.0 * M ## м по карте вокруг новой машины
const EDGE := 8.0 ## град: запас за краем кадра
const GONE := 260.0 * M ## дальше этого убираем и в кадре: машина уже точка
const SPAWN_MIN := 90.0 * M ## появляются в этом кольце, можно и в кадре: проступают за FADE
const SPAWN_MAX := 140.0 * M
const FADE := 0.8 ## с
const AT_ONCE := 2 ## новых машин за раз (раз в 0,5 с)
const TRIES := 14 ## сколько мест пробуем; первые две трети только впереди игрока
const GAP := 25.0 * M
const FAR := 200.0 * M
const UNSEEN_DIST := 60.0 * M
const UNSEEN_TIME := 2.0
const MIN_AGE := 8.0
const FAST := 60.0 / 3.6 * M
const RAM := 15.0 / 3.6 * M
const AHEAD := 0.35 ## с: за сколько до удара машина потока становится настоящей
# ===== задетая машина возвращается в поток: что можно крутить =====
const CALM_ROLL := 1.0 ## с после удара: ещё катится, потом водитель тормозит
const CALM_DOWN := 2.0 ## с без ударов: водитель пришёл в себя и едет дальше
const HOME_SPEED := 15.0 / 3.6 ## м/с: так подъезжает к своей полосе
const HOME_AHEAD := 9.0 ## м: на столько впереди целится на полосе
const HOME_STUCK := 1.2 ## с на месте: сдаёт назад
const HOME_BACK := 1.3 ## с заднего хода
const HOME_ROOM := 2.5 ## м до бампера впереди: ближе стоит и ждёт
const HOME_LONG := 10.0 ## с вдали и вне кадра: такую просто убираем
const HOME_LAST := 20.0 ## с после удара: всё ещё не в потоке и не в кадре, убираем
const HOME_AROUND := 3.5 ## м вбок: так объезжает того, кто встал на пути
# ===== злой водитель (driver_mood.gd) =====
const HIT_AGAIN := 1.5 ## с: ближе этого тот же самый удар
const HIT_MEMORY := 60.0 ## с: три удара за это время, и водитель удирает
const FLEE := 2.5 ## во столько раз быстрее возвращается на полосу, когда удирает
const WAIT_HONK := [4.0, 8.0] ## с: стоит позади из-за аварии; гудит не чаще
const CUT_SPEED := 30.0 / 3.6 ## м/с
const CUT_GAP := 4.0 ## м перед носом
const CUT_WAIT := 20.0
const ALARM_WAIT := 4.0 ## с: длинный гудок перед лобовой не чаще
const MINE_HONK := 2.0 ## с: столько стоит из-за игрока, потом короткий гудок
const PASS_NEAR := 8.0 ## м: объезжает игрока и поравнялся, пора ругаться
const PASS_SIDE := 6.0 ## м вдоль дороги: ещё поравнялся
const TALK_EACH := 20.0 ## с: один и тот же водитель не чаще
const TALK_ALL := 4.0 ## с: все вместе не чаще
const BUMP_WAIT := 4.0 ## с: на лёгкие толчки водители отзываются не чаще
# ===== авария на дороге =====
const CRASH_TALK := 12.0 ## м: проезжает так близко и может высказаться
const CRASH_SAY := 0.2 ## такая доля водителей
const CRASH_SAME := 15.0 ## м: ближе это та же авария
const WINK_FAR := 60.0 ## м: дальше поворотник не виден
const WINK_BEAT := 0.35 ## с: горит, столько же не горит
const AMBER := Color8(255, 150, 20)
const Mood := preload("res://scripts/cars/driver_mood.gd")
const Colors := preload("res://scripts/cars/car_colors.gd")
const Mopeds := preload("res://scripts/cars/mopeds.gd")
# ====================================
const WALK_NEED := 5.0
const COMING_SLOW := 0.5 ## м/с: медленнее считаем, что стоит
const COMING_SIDE := 0.5 ## м: запас сбоку от кузова
const EMPTY_DIST := 60.0 * M
const EMPTY_TIME := 60.0
const EMPTY_MAX := 10
const ROUTE_LIMIT := 180.0
const LEAD_NEAR := 25.0 ## м впереди такси: здесь появляется машина, за которой просят ехать
const LEAD_FAR := 70.0
const LEAD_LIMIT := 400.0 ## с: столько она едет к своей цели, потом обычная
const DRIVER_IN := 70.0 ## м
const DRIVER_OUT := 80.0
const POOL := 2 ## копий одного вида про запас
const LEAN_PITCH := 0.0007 ## клевок копий: рад на 1 studs/с²
const LEAN_ROLL := 0.008 ## крен копий: рад на 1 м/с² вбок
const WEIGHTS := {sedan = 17, city = 14, coupe = 11, van = 9, truck = 6, taxi = 12, hill_suv = 10, pickup = 9, tiny_car = 12,
	oila_sedani = 20, xetchbek = 10, yumaloq_sedan = 8, universal = 8, eski_sedan = 8, kichik_xetchbek = 7, krossover = 7,
	quticha = 6, elektro = 5, miniven = 5, furgoncha = 5, oila_jipi = 4, biznes_sedan = 3, kupe_krossover = 2, sport_sedan = 2}

var game: Game
var enabled := true
var core := Core.new()
var mopeds: Node3D ## скутеры в потоке (mopeds.gd)
var _views := {} ## id -> Car
var _pool := {} ## вид -> Array[Car]
var _born := {}
var _unseen := {}
var _service := {} ## id -> {target, since, arrived (время или -1)}
var _promoted := {} ## Car -> сколько пустует
var _shaken := {} ## Car -> {id, calm, stuck, back, since, around, side, flee, mood}: задели, водитель ещё не вернулся в поток
var _hits := {} ## id -> когда игрок его бил
var _honked := {} ## id -> когда гудел из-за затора
var _talked := {} ## id -> когда ругался, объезжая игрока
var _gaped := {} ## id -> место аварии, мимо которой уже проехал
var _blink := {} ## id -> [сторона, когда начал, горит ли]
var _talk_at := -INF
var _talker: Car
var _cut_at := -INF
var _bump_at := -INF
var _obs: Array = [] ## помехи этого физического кадра; список не менять
var _obs_frame := -1
var _quiet: Array = [] ## {pos, r, until}
var _spots := {} ## Vector2i -> Array связей
var _clock := 0.0
var _move := 0.0
var _slow := 0.0
var _since := 0.0 ## с прошлого шага ядра
var _people_at := 0.0
var _people: Array = []
var _viewer := {}
const HELI_OVER := 3.5 ## м: ниже вертолёт мешает машинам
var _last_focus := Vector3.INF
var _night := false
var _road := [] ## сколько машин держать на этой улице
var _road_new := []
var _road_time := 0.0
var _fade := {} ## id -> [сколько проступает, с, части модели]
var _lean := {} ## id -> Vector3(клевок, крен, поворот колёс)


func start() -> void:
	core.rnd.randomize()
	mopeds = Mopeds.new()
	mopeds.traffic = self
	add_child(mopeds)
	core.can_vanish = func(c: Core.Rec) -> bool: return not _seen(c.pos)
	var city_roads := main_part() # на отрезанных кусках машины крутятся на месте
	for id in range(1, G.links.size()):
		var l: Dictionary = G.links[id]
		if l.spawn > 0 and l.len > 30 and city_roads.has(id) and not Core.dead_end(id, 1) and not Core.dead_end(id, -1):
			var mid: Vector3 = (G.nodes[l.a].pos + G.nodes[l.b].pos) * 0.5
			_spots.get_or_add(_cell(mid), []).append(id)
	var city: City = game.sys("city")
	if city and not game.is_ready: # модель вида собирается долго: все виды готовим на экране загрузки
		for kind: String in Car.KINDS:
			city.warm.append(_prepare.bind(kind))
	if not game.is_ready:
		await game.started
	set_physics_process(true)


func _prepare(kind: String) -> void:
	var car := Car.create(kind)
	if WEIGHTS.has(kind) or kind in ["police", "fire"]:
		_pool.get_or_add(kind, []).append(car)
	else:
		car.free()


## самый большой связный кусок дорог: id связи -> true
static func main_part() -> Dictionary:
	var seen := {}
	var best := {}
	for first in range(1, G.links.size()):
		if seen.has(first) or G.walled.has(first):
			continue
		seen[first] = true
		var part := {first: true}
		var open := [first]
		while not open.is_empty():
			var l: Dictionary = G.links[open.pop_back()]
			for node: int in [l.a, l.b]:
				for id: int in G.nodes[node].links:
					if not seen.has(id) and not G.walled.has(id):
						seen[id] = true
						part[id] = true
						open.append(id)
		if part.size() > best.size():
			best = part
	return best


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / 128.0), floori(at.z / 128.0))


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


# ===== что спрашивают другие =====

## записи копий для registry.gd; остальным спрашивать registry
func copies() -> Array:
	var out := []
	for c: Core.Rec in core.cars.values():
		var car := _view(c)
		out.append({id = c.id, real = false, car = car, pos = car.global_position, vel = c.look * c.speed * S,
			look = c.look, half = car.half, driver = car.driver, kind = c.model})
	return out


func _changed() -> void:
	var registry := game.sys("registry")
	if registry:
		registry.changed()


func nearest(pos: Vector3, r: float) -> int:
	var best := -1
	for c: Core.Rec in core.cars.values():
		var d := _flat(c.pos * S - pos)
		if d <= r:
			best = c.id
			r = d
	return best


func get_car(id: int) -> Dictionary:
	var c: Core.Rec = core.cars.get(id)
	if c == null:
		return {}
	return {pos = c.pos * S, look = c.look, speed = c.speed * S, model = c.model, arrived = _service.has(id) and _service[id].arrived >= 0.0}


## служебная машина едет к месту с сиреной; -1: не вышло
func dispatch(kind: String, pos: Vector3) -> int:
	if not enabled:
		return -1
	var model := kind if kind in ["police", "fire"] else "van"
	var target := pos / S
	var spots: Array = []
	var reach := ceili(110.0 * M / 128.0)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			for id: int in _spots.get(_cell(target) + Vector2i(dx, dz), []):
				var l: Dictionary = G.links[id]
				var d := _flat((G.nodes[l.a].pos + G.nodes[l.b].pos) * 0.5 - target)
				if d >= 60.0 * M and d <= 110.0 * M:
					spots.append(id)
	if not _viewer.is_empty(): # из-за угла, а не посреди кадра; иначе хоть откуда-нибудь
		var hidden := spots.filter(func(id: int) -> bool: return not _seen((G.nodes[G.links[id].a].pos + G.nodes[G.links[id].b].pos) * 0.5))
		if not hidden.is_empty():
			spots = hidden
	var c: Core.Rec = core.send(model, target, spots)
	if c == null:
		return -1
	_service[c.id] = {target = target, since = _clock, arrived = -1.0}
	_born[c.id] = _clock
	return c.id


## заказ «за той машиной» (passengers.gd): обычная машина без сирены впереди pos едет к goal. Не исчезнет, пока её не отпустит dismiss; -1: места нет
func lead(pos: Vector3, look: Vector3, goal: Vector3) -> int:
	if not enabled:
		return -1
	var at := pos / S
	var spots := []
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			for id: int in _spots.get(_cell(at) + Vector2i(dx, dz), []):
				for dir: int in [1, -1]:
					if G.lane_count(id, dir) < 1:
						continue
					for t: float in [0.15, 0.5, 0.85]:
						var p: Array = G.lane_point(id, dir, t)
						var away: Vector3 = p[0] - at
						var d := _flat(away) * S
						if d >= LEAD_NEAR and d <= LEAD_FAR and away.dot(look) > _flat(away) * 0.7 and not _car_near(p[0]):
							spots.append([(p[1] as Vector3).dot(look) - d / 100.0, id, dir, t]) # лучше ближняя и едет туда же
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for spot: Array in spots.slice(0, 6):
		var c := core.add(spot[1], spot[2], G.links[spot[1]].len * spot[3], "sedan")
		if c == null:
			continue
		if not core.route(c, goal / S):
			core.remove(c.id)
			continue
		_service[c.id] = {target = goal / S, since = _clock, arrived = -1.0, limit = LEAD_LIMIT}
		_born[c.id] = _clock
		_changed()
		return c.id
	return -1


func retarget(id: int, pos: Vector3) -> bool:
	var c: Core.Rec = core.cars.get(id)
	if c == null or not _service.has(id) or not core.route(c, pos / S):
		return false
	_service[id].target = pos / S
	_service[id].arrived = -1.0
	c.hold = false
	return true


## служебная встаёт прямо здесь: цель рядом. Дальше её отпустит retarget или dismiss
func halt(id: int) -> void:
	var c: Core.Rec = core.cars.get(id)
	if c and _service.has(id):
		_service[id].arrived = _clock
		c.hold = true


## снять с вызова (звёзды погасли, экипаж вернулся): дальше едет как обычная
func dismiss(id: int) -> void:
	var c: Core.Rec = core.cars.get(id)
	if c == null or not _service.erase(id):
		return
	c.siren = false
	c.hold = false
	var car: Car = _views.get(id)
	if car:
		car.extras.set_siren(false)


func remove(id: int) -> void:
	core.remove(id)
	_born.erase(id)
	_unseen.erase(id)
	_service.erase(id)
	_lean.erase(id)
	_honked.erase(id)
	_talked.erase(id)
	_gaped.erase(id)
	_changed()
	_shown_fully(id)
	var car: Car = _views.get(id)
	if car:
		_wink(id, car, 0)
		_views.erase(id)
		_drop_driver(car)
		car.extras.set_siren(false)
		remove_child(car)
		car.repair() # могла вернуться в поток помятой
		var free: Array = _pool.get_or_add(car.kind, [])
		if free.size() < POOL:
			free.append(car)
		else:
			car.queue_free()


## копии вне дерева сами не освободятся
func _exit_tree() -> void:
	for free: Array in _pool.values():
		for car: Car in free:
			car.free()
	_pool.clear()


## угонщик-житель: водителя выкинули, машина уезжает на газу
func steal(id: int) -> bool:
	var c: Core.Rec = core.cars.get(id)
	if c == null or _service.has(id):
		return false
	c.panic = 30.0
	return true


## выстрел, удар, взрыв рядом: все давят на газ
func panic_near(pos: Vector3) -> void:
	for c: Core.Rec in core.cars.values():
		if _flat(c.pos - pos / S) < 150.0:
			c.panic = 10.0


## игрок посигналил: ближняя попутная впереди прижимается и прибавляет
func honked(car: Car) -> void:
	var c := _front(car, HONK_FAR)
	if c:
		core.hurry(c)


## сирена у игрока: все попутные впереди прижимаются и сбавляют
func _part_ways(car: Car) -> void:
	for c: Core.Rec in core.cars.values():
		if _ahead(car, c) < SIREN_FAR:
			core.give_way(c)


func _front(car: Car, far: float) -> Core.Rec:
	var best: Core.Rec = null
	for c: Core.Rec in core.cars.values():
		var d := _ahead(car, c)
		if d < far:
			far = d
			best = c
	return best


## м от носа машины до попутной копии впереди в своей или соседней полосе; INF: не такая
func _ahead(car: Car, c: Core.Rec) -> float:
	var look := -car.global_basis.z
	var d := c.pos * S - car.global_position
	var along := d.dot(look)
	if along <= 0.0 or c.look.dot(look) < 0.5 or absf(d.dot(car.global_basis.x)) > SIDE_NEAR + along * 0.1:
		return INF
	return maxf(0.0, along - car.half.z - Core.LEN * S / 2.0)


## глава: в этом месте поток не появляется seconds секунд; 0 снимает
func quiet(pos: Vector3, radius: float, seconds: float) -> void:
	_quiet = _quiet.filter(func(q: Dictionary) -> bool: return _flat(q.pos - pos / S) >= 1.0)
	if seconds > 0.0:
		_quiet.append({pos = pos / S, r = radius / S, until = _clock + seconds})


## этап сюжета кончился: поток снова везде (зовёт story.gd)
func quiet_off() -> void:
	_quiet.clear()


func is_quiet(at: Vector3) -> bool:
	return _quiet.any(func(q: Dictionary) -> bool: return _clock < q.until and _flat(at - q.pos) < q.r)


## цвет светофора сейчас: "green" | "yellow" | "red"; phase "NS" | "EW"
func light(phase: String) -> String:
	return Core.light(phase, _clock)


## можно ли жителю начать переход: по фазе или если 4 секунды никто не подъедет
func walk_allowed(phase: String, pos := Vector3.INF) -> bool:
	if phase != "":
		return Core.walk(_clock) >= WALK_NEED
	for c: Core.Rec in core.cars.values():
		var vel := c.look * c.speed
		var v2 := vel.x * vel.x + vel.z * vel.z
		if v2 <= 1.0:
			continue
		var d := pos / S - c.pos
		var k := clampf((d.x * vel.x + d.z * vel.z) / v2, 0.0, 4.0)
		if _flat(d - vel * k) < 10.0:
			return false
	return true


## проедет ли машина (поток, игрок, любая настоящая) через отрезок a–b (метры, мир) раньше чем через secs секунд.
## Стоящие не считаются. Зовёт people.gd перед переходом вне зебры
func coming(a: Vector3, b: Vector3, secs: float) -> bool:
	var registry := game.sys("registry")
	if registry == null:
		return false
	var from := Vector2(a.x, a.z)
	var to := Vector2(b.x, b.z)
	for e: Dictionary in registry.all():
		var vel := Vector2(e.vel.x, e.vel.z)
		if vel.length() < COMING_SLOW:
			continue
		var at := Vector2(e.pos.x, e.pos.z)
		var way := vel.normalized()
		# путь кузова за это время: от заднего бампера сейчас до переднего потом
		var near := Geometry2D.get_closest_points_between_segments(from, to, at - way * e.half.z, at + vel * secs + way * e.half.z)
		if near[0].distance_to(near[1]) < e.half.x + COMING_SIDE:
			return true
	return false


# ===== копии и настоящие машины =====

func _view(c: Core.Rec) -> Car:
	var car: Car = _views.get(c.id)
	if car:
		return car
	var free: Array = _pool.get(c.model, [])
	car = free.pop_back() if not free.is_empty() else Car.create(c.model)
	car.freeze = true
	car.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	car.collision_layer = 0
	car.collision_mask = 0
	car.driver = "traffic"
	car.transform = Transform3D(Basis.looking_at(c.look), c.pos * S + Vector3(0, car.height, 0))
	# служебные и заказанные сюжетом своего цвета; из запаса могла прийти крашеной
	var colour: Variant = null if _service.has(c.id) else Colors.pick(c.model, c.id, car.position, _views.values())
	if colour != car.tint:
		car.paint(colour)
	add_child(car)
	car.reset_physics_interpolation()
	car.extras.set_lights(false)
	car.extras.set_siren(c.siren, true)
	_views[c.id] = car
	_fade[c.id] = [0.0, car.model.find_children("*", "GeometryInstance3D", true, false)]
	_fade_in(c.id, 0.0)
	return car


## новая машина проступает плавно, а не выскакивает. На телефоне движок прозрачность не рисует: видна сразу
func _fade_in(id: int, dt: float) -> void:
	var f: Array = _fade[id]
	f[0] += dt
	var clear := clampf(1.0 - f[0] / FADE, 0.0, 1.0)
	for part: Variant in f[1]:
		if is_instance_valid(part):
			(part as GeometryInstance3D).transparency = clear
	if clear <= 0.0:
		_fade.erase(id)


func _shown_fully(id: int) -> void:
	if _fade.has(id):
		_fade_in(id, FADE)


func _drop_driver(car: Car) -> void:
	var people := game.sys("people")
	if people and car.driver.is_valid_int():
		people.despawn(int(car.driver))
	car.driver = "traffic"


func _seat_driver(car: Car) -> void:
	var people := game.sys("people")
	if people and not car.driver.is_valid_int():
		var was := car.driver
		if people.seat(0, car) == 0:
			car.driver = was


## настоящая машина на том же месте, того же цвета, с тем же водителем и скоростью
func promote(id: int) -> Car:
	var c: Core.Rec = core.cars.get(id)
	var cars := game.sys("cars")
	if c == null or cars == null:
		return null
	var car := _view(c)
	_shown_fully(id)
	_seat_driver(car)
	if car.driver == "traffic":
		car.driver = ""
	_wink(id, car, 0)
	_views.erase(id)
	remove(id)
	remove_child(car)
	cars.add_child(car)
	cars.all.append(car)
	car.collision_layer = Layers.CARS
	car.collision_mask = Layers.CAR_MASK
	car.freeze = false
	if car.extras.lights:
		car.extras.set_lights(true) # настоящая освещает дорогу
	car.launch(c.speed * S * 3.6)
	car.coast = 2.0
	car.reset_physics_interpolation()
	_promoted[car] = 0.0
	var registry := game.sys("registry")
	if registry:
		registry.became(id, car)
	_shaken[car] = {id = id, calm = 0.0, stuck = 0.0, back = 0.0, since = 0.0, around = 0.0, side = 0.0, flee = false, mood = null}
	if not car.crashed.is_connected(_on_crashed):
		car.crashed.connect(_on_crashed)
	return car


func _on_crashed(car: Car, other: Object, _zone: String, dv: float) -> void:
	if not _shaken.has(car):
		return
	var h: Dictionary = _shaken[car]
	h.calm = 0.0
	h.since = 0.0
	var focus := game.focus()
	if other is Car and (other as Car).driver == "player" and car.driver.is_valid_int() and focus and car.global_position.distance_to(focus.global_position) < Mood.NEAR:
		_hit_by_player(car, h, dv * 3.6)


func _hit_by_player(car: Car, h: Dictionary, kmh: float) -> void:
	var list: Array = _hits.get_or_add(h.id, [])
	if not list.is_empty() and _clock - list[-1] < HIT_AGAIN:
		return
	list.assign(list.filter(func(t: float) -> bool: return _clock - t < HIT_MEMORY))
	list.append(_clock)
	if list.size() < 3:
		h.mood = Mood.new(kmh, list.size() > 1)
		return
	# третий раз: не до разговоров, уезжает и жалуется в 102
	list.clear()
	h.mood = null
	h.flee = true
	h.calm = CALM_DOWN
	Mood.honk(game.sys("sounds"), car, h.id, "long")
	var wanted := game.sys("wanted")
	if wanted:
		wanted.call_service("102", car.global_position, wanted.PLAYER)


## лёгкий толчок игрока (слабее настоящего удара): водитель гудит и ругается, машина остаётся в потоке.
## Зовёт crash.gd
func light_bump(id: int) -> void:
	var car: Car = _views.get(id)
	if car == null or not car.driver.is_valid_int() or _clock - _bump_at < BUMP_WAIT:
		return
	_bump_at = _clock
	Mood.honk(game.sys("sounds"), car, id, "short")
	Mood.speak(game.sys("people"), int(car.driver), "crash_shout", "argue")


## рядом уже кричит другой водитель
func _shouting_near(car: Car) -> bool:
	for other: Car in _shaken:
		var mood: Variant = _shaken[other].mood
		if other != car and is_instance_valid(other) and mood != null and mood.talking > 0.0 and other.global_position.distance_to(car.global_position) < Mood.APART:
			return true
	# и тот, кто ругался, проезжая мимо игрока, ещё не договорил
	var people := game.sys("people")
	return people != null and is_instance_valid(_talker) and _talker != car and _talker.driver.is_valid_int() \
		and people.talking_left(int(_talker.driver)) > 0.0 and _talker.global_position.distance_to(car.global_position) < Mood.APART


## лобовая, разъехаться негде: длинный гудок
func _alarm() -> void:
	for c: Core.Rec in core.cars.values():
		if c.alarm and _views.has(c.id) and _clock - _honked.get(c.id, -INF) >= ALARM_WAIT:
			_honked[c.id] = _clock
			Mood.honk(game.sys("sounds"), _views[c.id], c.id, "long")


## гудки без удара: стоит позади из-за аварии или игрок подрезал
func _grumble(mine: Car) -> void:
	var people := game.sys("people")
	var fast := mine != null and mine.linear_velocity.length() > CUT_SPEED
	for c: Core.Rec in core.cars.values():
		var car: Car = _views.get(c.id)
		if car == null or not car.driver.is_valid_int():
			continue
		if c.block.get("mine", false):
			_grumble_at_me(c, car)
		var reason := ""
		if fast and _clock - _cut_at >= CUT_WAIT and c.speed * S > 3.0 and c.acc < -Core.COMFORT * 0.5:
			var d := mine.global_position - car.global_position
			var gap := d.dot(c.look) - car.half.z - mine.half.z
			if gap > -1.0 and gap < CUT_GAP and absf(d.dot(car.global_basis.x)) < car.half.x + mine.half.x:
				reason = "cut_off"
				_cut_at = _clock
		if reason == "" and c.stopped > WAIT_HONK[0] and c.reason != "Light" and c.state in ["Blocked", "Follow"] and _clock - _honked.get(c.id, -INF) >= WAIT_HONK[1] and _by_crash(car):
			reason = "honk_wait"
			_honked[c.id] = _clock
		if reason != "":
			_talk_at = _clock
			_talker = car
			Mood.honk(game.sys("sounds"), car, c.id, "short")
			Mood.speak(people, int(car.driver), reason, "argue")


## игрок перекрыл полосу: постоял и гудит, а объезжая, водитель говорит, что думает
func _grumble_at_me(c: Core.Rec, car: Car) -> void:
	var to: Vector3 = c.block.pos * S - car.global_position
	var far := _flat(to)
	if c.state == "Blocked" and c.stopped > MINE_HONK and far < Mood.NEAR and _clock - _honked.get(c.id, -INF) >= WAIT_HONK[1]:
		_honked[c.id] = _clock
		Mood.honk(game.sys("sounds"), car, c.id, "short")
	if c.speed < 1.0 or far > PASS_NEAR or absf(to.dot(c.look)) > PASS_SIDE:
		return
	if _clock - _talk_at < TALK_ALL or _clock - _talked.get(c.id, -INF) < TALK_EACH or _shouting_near(car):
		return
	_talk_at = _clock
	_talked[c.id] = _clock
	_talker = car
	Mood.speak(game.sys("people"), int(car.driver), "honk_wait", "argue")


## места аварий: разбитые машины и те, что стоят после удара. Поток рядом сбавляет
func _find_crashes() -> void:
	core.crashes = []
	var registry := game.sys("registry")
	if registry == null:
		return
	for e: Dictionary in registry.all():
		if not e.real or e.driver == "player" or _flat(e.vel) > 1.0:
			continue
		var hit: bool = _shaken.has(e.car) and _shaken[e.car].since < HOME_LAST
		if hit or e.car.health <= 0.0:
			core.crashes.append(e.pos / S)


## проезжает мимо аварии: один из пяти водителей говорит, что думает. Каждый решает один раз на аварию
func _gape() -> void:
	if core.crashes.is_empty():
		return
	var people := game.sys("people")
	for c: Core.Rec in core.cars.values():
		var car: Car = _views.get(c.id)
		if people == null or car == null or not car.driver.is_valid_int() or c.speed < 1.0 or c.block.get("mine", false):
			continue
		for at: Vector3 in core.crashes:
			if _flat(at - c.pos) * S > CRASH_TALK or _flat(at - _gaped.get(c.id, Vector3.INF)) * S < CRASH_SAME:
				continue
			_gaped[c.id] = at
			if randf() < CRASH_SAY and _clock - _talk_at >= TALK_ALL and not _shouting_near(car) and people.speak(int(car.driver), "see_crash"):
				_talk_at = _clock
				_talker = car
			break


## поворотник копии: side -1 влево, 1 вправо, 0 погасить. У кузова без отдельных ламп ничего не мигает
func _wink(id: int, car: Car, side: int) -> void:
	var b: Array = _blink.get(id, [])
	if b.is_empty() and side == 0:
		return
	if b.is_empty() or b[0] != side:
		if not b.is_empty() and b[2]:
			_lamp(car, b[0], false)
		if side == 0:
			_blink.erase(id)
			return
		b = [side, _clock, false]
		_blink[id] = b
	var on := fmod(_clock - b[1], WINK_BEAT * 2.0) < WINK_BEAT
	if on != b[2]:
		b[2] = on
		_lamp(car, side, on)


func _lamp(car: Car, side: int, on: bool) -> void:
	for mi: Node in car.model.get_children():
		if not mi is MeshInstance3D or not (mi.name.ends_with("SigL") or mi.name.ends_with("SigR")):
			continue
		var part := mi as MeshInstance3D
		if (part.position.x + part.mesh.get_aabb().get_center().x) * side > 0.0:
			for i in part.mesh.get_surface_count():
				part.set_surface_override_material(i, CarExtras._shine(AMBER) if on else null)


func _by_crash(car: Car) -> bool:
	return _shaken.keys().any(func(o: Variant) -> bool:
		return is_instance_valid(o) and _shaken[o].since < HOME_LAST and (o as Car).global_position.distance_to(car.global_position) < 25.0)


## водители задетых машин: сначала тормозят, потом сами возвращаются на полосу и снова едут в потоке
func _lead_home(dt: float) -> void:
	var cars := game.sys("cars")
	var enter := game.sys("enter")
	for car: Variant in _shaken.keys():
		if not is_instance_valid(car) or not cars.all.has(car) or not car.driver.is_valid_int():
			_shaken.erase(car) # убрали, угнали или водителя высадили
			continue
		var h: Dictionary = _shaken[car]
		if car.health <= 0.0 or car.global_basis.y.y < 0.5: # разбита или на боку: стоит, пока игрок рядом
			car.control(0.0, 0.0, true)
			continue
		if enter and enter._car == car: # её угоняют
			h.calm = 0.0
		h.calm += dt
		h.since += dt
		h.around = maxf(0.0, h.around - dt)
		if h.mood != null and (enter == null or enter._car != car):
			car.control(0.0, 0.0, true)
			var focus := game.focus()
			if focus:
				h.mood.step(dt, car, int(car.driver), game.sys("people"), game.sys("sounds"), focus.global_position, _shouting_near(car))
			if h.mood.done:
				h.mood = null
				h.calm = CALM_DOWN
		elif h.since > HOME_LAST and enabled and not _seen(car.global_position / S) and not (enter and enter._car == car):
			_shaken.erase(car) # так и не выбралась, а никто не видит: вместо неё появится новая
			_promoted.erase(car)
			_drop_driver(car)
			cars.remove(car)
		elif h.calm < CALM_DOWN or not enabled:
			car.control(0.0, 0.0, h.calm > CALM_ROLL)
		elif not _give_back(car, h.id):
			_drive_home(car, h, dt)
		elif h.flee:
			core.cars[h.id].panic = 20.0


## та же машина с тем же водителем и номером снова копия потока
func _give_back(car: Car, id: int) -> bool:
	if car.physics.grounded() < 3:
		return false
	var look := -car.global_basis.z
	var c := core.join(id, car.global_position / S, Vector3(look.x, 0, look.z).normalized(), car.kind)
	if c == null:
		return false
	c.speed = maxf(0.0, car.speed / S)
	var at := car.global_transform
	car.control(0.0, 0.0, false)
	car.halt()
	game.sys("cars").release(car)
	add_child(car)
	car.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	car.collision_mask = 0
	car.global_transform = at
	car.reset_physics_interpolation()
	_shaken.erase(car)
	_promoted.erase(car)
	_views[id] = car
	_born[id] = _clock
	var registry := game.sys("registry")
	if registry:
		registry.returned(id)
	return true


## поперёк или в стороне от полосы: доезжает до неё сам, упёрся: сдаёт назад
func _drive_home(car: Car, h: Dictionary, dt: float) -> void:
	var goal: Variant = _home_point(car)
	if goal == null:
		car.control(0.0, 0.0, true)
		return
	var to := car.to_local(goal)
	if h.around > 0.0:
		to.x += h.side * HOME_AROUND
	var turn := clampf(atan2(to.x, -to.z) * 1.6, -1.0, 1.0)
	var back: bool = h.back > 0.0
	h.back = maxf(0.0, h.back - dt)
	if _home_blocked(car, back):
		car.control(0.0, 0.0, true)
		h.stuck += dt * 0.4 # ждёт терпеливее, чем когда упёрся в стену
	else:
		var want := -HOME_SPEED * 0.6 if back else HOME_SPEED * (FLEE if h.flee else 1.0)
		car.control(clampf((want - car.speed) * 0.4, -0.6, 0.6), -turn if back else turn, false)
		h.stuck = h.stuck + dt if absf(car.speed) < 0.5 else 0.0
	if h.stuck > HOME_STUCK:
		h.stuck = 0.0
		h.back = 0.0 if back else HOME_BACK
		if not back: # упёрся: сдаст назад и объедет с той стороны, где игрока нет
			var focus := game.focus()
			h.side = -1.0 if focus and car.to_local(focus.global_position).x > 0.0 else 1.0
			h.around = HOME_BACK + 3.0


## точка впереди на своей полосе; null: дорог рядом нет
func _home_point(car: Car) -> Variant:
	var at := car.global_position / S
	var found: Dictionary = G.nearest_link(at)
	if found.is_empty():
		return null
	var dir := 0
	var best := -INF
	for d: int in [1, -1]:
		if G.lane_count(found.link, d) > 0:
			var fit: float = (G.lane_point(found.link, d, 0.0)[1] as Vector3).dot(-car.global_basis.z)
			if fit > best:
				best = fit
				dir = d
	var t: float = found.t if dir > 0 else 1.0 - found.t
	var lane: Array = G.lane_point(found.link, dir * G.lane_count(found.link, dir), t + HOME_AHEAD / S / G.links[found.link].len)
	return Vector3(lane[0].x * S, car.global_position.y, lane[0].z * S)


## у бампера машина или человек
func _home_blocked(car: Car, back: bool) -> bool:
	var way := 1.0 if back else -1.0
	var registry := game.sys("registry")
	var things := []
	if registry:
		for e: Dictionary in registry.near(car.global_position, 12.0):
			if e.car != car:
				things.append([car.to_local(e.pos), minf(e.half.x, e.half.z)])
	var people := game.sys("people")
	if people:
		for n: Variant in people.near(car.global_position, 6.0):
			if n.ride == null:
				things.append([car.to_local(n.pos), 0.3])
	var player := game.sys("player") as Node3D
	var enter := game.sys("enter")
	if player and (not player.seated() or enter and enter.bike_of_player()):
		things.append([car.to_local(player.global_position), 0.3])
	return things.any(func(o: Array) -> bool:
		var ahead: float = o[0].z * way - car.half.z - o[1]
		return ahead > -o[1] - 0.5 and ahead < HOME_ROOM and absf(o[0].x) < car.half.x + o[1])


func _clean_promoted(dt: float) -> void:
	var cars := game.sys("cars")
	var empty: Array = []
	for car: Variant in _promoted.keys():
		if not is_instance_valid(car) or not cars.all.has(car):
			_promoted.erase(car)
			continue
		if car.driver == "player" or _flat(car.global_position / S - _viewer.pos) < EMPTY_DIST:
			_promoted[car] = 0.0
			continue
		_promoted[car] += dt
		empty.append(car)
	empty.sort_custom(func(a: Car, b: Car) -> bool: return _promoted[a] > _promoted[b])
	for i in empty.size():
		var car: Car = empty[i]
		if (_promoted[car] > (HOME_LONG if _shaken.has(car) else EMPTY_TIME) or i < empty.size() - EMPTY_MAX) and not _seen(car.global_position / S):
			_promoted.erase(car)
			_drop_driver(car)
			cars.remove(car)


# ===== появление и уборка =====

func _pick_link(at: Vector3, a: float, b: float) -> int:
	var list := []
	var total := 0.0
	var reach := ceili(b / 128.0) + 1
	var cell := _cell(at)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			for id: int in _spots.get(cell + Vector2i(dx, dz), []):
				var l: Dictionary = G.links[id]
				var d := _flat((G.nodes[l.a].pos + G.nodes[l.b].pos) * 0.5 - at)
				if d + l.len / 2.0 >= a and d - l.len / 2.0 <= b: # середина может быть и вне кольца: точку на улице проверит _try_spawn
					list.append(id)
					total += _spawn_weight(id)
	var x := randf() * total
	for id: int in list:
		x -= _spawn_weight(id)
		if x <= 0.0:
			return id
	return 0


static func _spawn_weight(id: int) -> float:
	return G.links[id].spawn * (AVENUE_WEIGHT if Core.avenue(id) else 1.0)


static func pick_model(x: float, narrow: bool) -> String:
	var total := 0.0
	for w: int in WEIGHTS.values():
		total += w
	x *= total
	for model: String in WEIGHTS:
		x -= WEIGHTS[model]
		if x <= 0.0:
			return "sedan" if narrow and model in WIDE else model
	return "sedan"


## попадает ли место в кадр (с запасом за край и на длину машины), стены не считаем
func _in_view(p: Vector3) -> bool:
	var d: Vector3 = p * S - _viewer.eye
	d.y = 0.0
	if d.length() < 6.0:
		return true
	var look := Vector3(_viewer.look.x, 0, _viewer.look.z)
	if look.length() < 0.2: # камера смотрит почти отвесно
		return d.length() < 60.0
	return look.angle_to(d) < _viewer.half + atan(2.5 / d.length())


## видно игроку: в кадре и не целиком за домом. Пять лучей к углам кузова: ствол дерева машину не прячет
func _seen(p: Vector3) -> bool:
	if _viewer.is_empty() or not _in_view(p):
		return false
	var from: Vector3 = _viewer.eye
	var to := p * S
	var right := (to - from).cross(Vector3.UP).normalized()
	for at: Vector3 in [to + Vector3.UP, to + right * 2.4 + Vector3.UP * 1.6, to - right * 2.4 + Vector3.UP * 1.6, to + right * 2.4 + Vector3.UP * 0.4, to - right * 2.4 + Vector3.UP * 0.4]:
		var q := PhysicsRayQueryParameters3D.create(from, at, Layers.SIGHT_MASK)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return true
	return false


## сколько машин подходит улице под игроком
static func cars_for(link: int, dist: float) -> Array:
	if link <= 0 or dist > YARD + G.links[link].w * maxi(G.links[link].fwd, G.links[link].back):
		return YARD_CARS
	if Core.avenue(link):
		return AVENUE_CARS
	if not Core.narrow(link):
		return ROAD_CARS
	return NARROW_CARS if G.links[link].w >= YARD_WIDTH else YARD_CARS


## миссия или погоня: дорогу не забиваем
func _mission() -> bool:
	var story := game.sys("story")
	var wanted := game.sys("wanted")
	return (story != null and story.busy()) or (wanted != null and wanted.stars > 0)


func _want_cars() -> int:
	if _road.is_empty():
		return 0
	# между меньшим и большим выбирает место: на одной и той же улице число не скачет
	var n: int = _road[0] + posmod(hash(_cell(_viewer.pos)), _road[1] - _road[0] + 1)
	if _mission():
		n = floori(n * MISSION_SHARE)
	return mini(n, int(Quality.value("traffic")))


## перекрёсток с двором не должен менять число туда-сюда: новая улица считается через ROAD_WAIT
func _read_road(dt: float) -> void:
	var found: Dictionary = G.nearest_link(_viewer.pos)
	var now := cars_for(found.get("link", 0), found.get("dist", INF))
	if now != _road_new:
		_road_new = now
		_road_time = 0.0
	_road_time += dt
	if _road.is_empty() or _road_time >= ROAD_WAIT:
		_road = now


func _narrow_taken(p: Vector3) -> bool:
	var count := 0
	for c: Core.Rec in core.cars.values():
		if Core.narrow(c.lane.link) and _flat(c.pos - p) < NARROW_NEAR:
			count += 1
	return count >= NARROW_MOST


## куда игрок движется, а если стоит, то куда смотрит
func _forward() -> Vector3:
	var way: Vector3 = _viewer.vel if _flat(_viewer.vel) > 2.0 * M else _viewer.look
	return Vector3(way.x, 0, way.z).normalized()


## true: поставила одну
func _try_spawn() -> bool:
	var ordinary := core.cars.size() - _service.size()
	if ordinary >= _want_cars():
		return false
	var forward := _forward()
	for i in TRIES:
		var id := _pick_link(_viewer.pos, SPAWN_MIN, SPAWN_MAX)
		if id == 0:
			return false
		var l: Dictionary = G.links[id]
		var dir := 1 if randf() < 0.5 else -1 # едет по своим делам, а не к игроку
		if G.lane_count(id, dir) < 1:
			dir = -dir
		var s: float = randf() * l.len
		var p: Vector3 = G.lane_point(id, dir, s / l.len)[0]
		var away: Vector3 = p - _viewer.pos
		var d := _flat(away)
		if d < SPAWN_MIN or d > SPAWN_MAX or (i < TRIES * 2 / 3 and away.dot(forward) < d * 0.5):
			continue
		if core.shut.has(id) or is_quiet(p) or nearest(p * S, GAP * S) >= 0 or (Core.narrow(id) and _narrow_taken(p)) or _car_near(p):
			continue
		var c := core.add(id, dir, s, pick_model(randf(), int(l.flags) % 2 == 1 or l.w < WIDE_NEED), randi_range(1, maxi(G.lane_count(id, dir), 1)))
		if c:
			c.speed = Core.SPEEDS[l.speed] * 0.7
			_born[c.id] = _clock
			return true
	return false


## стоит ли там настоящая машина (брошенная, полиция, сюжет)
func _car_near(p: Vector3) -> bool:
	var registry := game.sys("registry")
	return registry != null and registry.near(p * S, 8.0).any(func(e: Dictionary) -> bool: return e.real)


func _remove_old(dt: float) -> void:
	for id: int in core.cars.keys():
		var c: Core.Rec = core.cars[id]
		if _service.has(id):
			var call_: Dictionary = _service[id]
			if call_.arrived < 0.0 and core.answer(c, call_.target):
				call_.arrived = _clock
				c.hold = true
			if (_clock - call_.arrived < 90.0) if call_.arrived >= 0.0 else (_clock - call_.since < call_.get("limit", ROUTE_LIMIT)):
				continue
			dismiss(id)
		var d := _flat(c.pos - _viewer.pos)
		var visible_ := _seen(c.pos)
		_unseen[id] = 0.0 if visible_ else _unseen.get(id, 0.0) + dt
		var old: bool = _clock - _born.get(id, _clock) >= MIN_AGE
		var extra := _mission() and core.cars.size() - _service.size() > _want_cars()
		if d > GONE or (not visible_ and (d > FAR or (old and d > UNSEEN_DIST and _unseen[id] >= UNSEEN_TIME) or is_quiet(c.pos) or (extra and d > UNSEEN_DIST))):
			remove(id)
	# машина могла уйти из затора внутри core.step: убираем её копию
	for id: int in _views.keys():
		if not core.cars.has(id):
			remove(id)


# ===== кадр =====

func _look_around(dt: float) -> bool:
	var focus := game.focus()
	if focus == null:
		return false
	var at := focus.global_position / S
	if focus is Heli: # улица под вертолётом, а не воздух
		at = (focus as Heli).under() / S
	var camera := get_viewport().get_camera_3d()
	var vel := (at - _last_focus) / dt if _last_focus != Vector3.INF and dt > 0 else Vector3.ZERO
	_last_focus = at
	var size := get_viewport().get_visible_rect().size
	var half := PI / 3.0
	if camera: # половина ширины кадра
		half = atan(tan(deg_to_rad(camera.fov) / 2.0) * size.x / maxf(size.y, 1.0)) + deg_to_rad(EDGE)
	_viewer = {pos = at, vel = vel, look = -camera.global_basis.z if camera else Vector3.FORWARD,
		eye = camera.global_position if camera else focus.global_position + Vector3.UP * 1.5, half = half}
	return true


## один список на физический кадр: его берут и машины, и скутеры (mopeds.gd копирует перед добавками)
func _obstacles() -> Array:
	var frame := Engine.get_physics_frames()
	if frame != _obs_frame:
		_obs_frame = frame
		_obs = _collect_obstacles()
	return _obs


func _collect_obstacles() -> Array:
	var out := []
	var enter := game.sys("enter")
	var registry := game.sys("registry")
	if enter == null or enter.car_of_player() == null and enter.bike_of_player() == null and enter.heli_of_player() == null:
		out.append({pos = _viewer.pos, r = ON_LANE if FootGraph.on_road(_viewer.pos * S) else 1.5, mine = true})
	# помеха игрока помечена mine: за неё водители ругаются
	var my_car: Car = enter.car_of_player() if enter else null
	var my_bike: Bike = enter.bike_of_player() if enter else null
	if registry:
		for e: Dictionary in registry.all():
			if e.real: # копии видят друг друга внутри ядра
				for part: float in [-0.6, 0.0, 0.6]: # кузов тремя кругами: одним большим мимо не проехать
					out.append({pos = (e.pos - e.look * e.half.z * part) / S, r = 3.4, vel = e.vel / S, mine = my_car != null and e.car == my_car})
	var people := game.sys("people")
	if people and _clock - _people_at >= 0.2:
		_people_at = _clock
		_people = []
		for n: Variant in people.near(_viewer.pos * S, 450.0 * S):
			if n.ride == null:
				_people.append({pos = n.pos / S, r = ON_LANE if FootGraph.on_road(n.pos) else 1.2})
	out.append_array(_people)
	var life := game.sys("life")
	if life and life.has_method("blocks"): # баран, хлеб и мяч уличного случая
		for b: Dictionary in life.blocks():
			out.append({pos = b.pos / S, r = b.r / S})
	for h: Heli in get_tree().get_nodes_in_group(Heli.GROUP): # сел на дорогу: стоят и объезжают; пролетает: не замечают
		if h.height_above < HELI_OVER and h.under().y < 1.5:
			for z: float in [-1.5, 1.5, 5.5]:
				out.append({pos = h.to_global(Vector3(0, 0, z)) / S, r = 1.6 / S, vel = h.velocity / S})
	# велик и скутер с ездоком: объезжаем с запасом в метр. Скутеры потока тоже здесь
	for b: Bike in get_tree().get_nodes_in_group(Bike.GROUP):
		if b.has_meta("child"): # перед ребёнком ждут, как перед пешеходом
			out.append({pos = b.global_position / S, r = 1.6 / S, bike = true})
		elif b.rider != null:
			out.append({pos = b.global_position / S, r = 1.3 / S, vel = -b.global_basis.z * b.speed / S, bike = true, mine = b == my_bike})
	return out


## кого таранит машина игрока: за AHEAD с кузова наложатся, а сближаются быстрее 15 км/ч.
## Проехал рядом, даже впритирку, или она успевает прижаться: машина остаётся в потоке
func rammed(pos: Vector3, look: Vector3, vel: Vector3) -> Array:
	var out := []
	for c: Core.Rec in core.cars.values():
		var d := c.pos - pos
		var dist := _flat(d)
		var their := Core.velocity(c)
		var v := vel - their
		if dist > 0.1 and dist < 120.0 and (v.x * d.x + v.z * d.z) / dist > RAM:
			for step in 8:
				var ahead := AHEAD * step / 7.0
				if Core.overlaps(pos + vel * ahead, look, c.pos + their * ahead, c.look):
					out.append(c.id)
					break
	return out


func _physics_process(dt: float) -> void:
	if not game.is_ready or not _look_around(dt):
		return
	_clock += dt
	if core.signals == null and game.sys("signals"):
		core.use_signals(game.sys("signals"))
	_move += dt
	_slow += dt
	_since += dt
	var enter := game.sys("enter")
	var mine: Car = enter.car_of_player() if enter else null
	if mine:
		for id: int in rammed(mine.global_position / S, -mine.global_basis.z, mine.linear_velocity / S):
			promote(id)
	if not _shaken.is_empty():
		_lead_home(dt)
	if mine and mine.extras.siren:
		_part_ways(mine)
	if _move >= 0.05:
		core.step(minf(_move, 0.2), _clock, _obstacles())
		_alarm()
		_move = 0.0
		_since = 0.0
	if _slow >= 0.5:
		var night := game.sys("night")
		_night = night != null and Night.dark(night.hour) > 0.5
		if enabled:
			_read_road(_slow)
			_remove_old(_slow)
			for _i in AT_ONCE:
				if not _try_spawn():
					break
		else:
			for id: int in core.cars.keys():
				remove(id)
		if game.sys("cars"):
			_clean_promoted(_slow)
		_grumble(mine)
		_find_crashes()
		_gape()
		_headlights()
		_slow = 0.0
	if enabled:
		mopeds.step(dt)
	else:
		mopeds.clear()
	_show(dt)


func _show(dt: float) -> void:
	var k := 1.0 - exp(-dt * 12.0)
	for c: Core.Rec in core.cars.values():
		var car := _view(c)
		c.extra = maxf(0.0, car.half.z / S - Core.LEN / 2.0)
		var target := (c.pos + c.look * c.speed * minf(_since, 0.2)) * S + Vector3(0, car.height, 0)
		var from := car.global_position
		var at := target if from.distance_to(target) > 40.0 * S else from.lerp(target, k)
		var yaw := lerp_angle(car.global_rotation.y, atan2(-c.look.x, -c.look.z), k)
		# клюёт носом, кренится в повороте, крутит передние колёса
		var rate := angle_difference(car.global_rotation.y, yaw) / dt
		var ms := c.speed * S
		var lean: Vector3 = _lean.get(c.id, Vector3.ZERO)
		lean = lean.lerp(Vector3(clampf(c.acc * LEAN_PITCH, -0.025, 0.025), clampf(-rate * ms * LEAN_ROLL, -0.025, 0.025),
			clampf(-atan(2.6 * rate / maxf(ms, 2.0)), -0.6, 0.6)), 1.0 - exp(-dt * 6.0))
		_lean[c.id] = lean
		if _fade.has(c.id):
			_fade_in(c.id, dt)
		car.follow(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean.x) * Basis(Vector3.BACK, lean.y), at), c.look * c.speed * S)
		car.handbrake = c.speed < 1.0 or c.state in ["Light", "Yield"]
		var d := _flat(at - _viewer.pos * S)
		car.collision_layer = Layers.CARS
		if d < DRIVER_IN:
			_seat_driver(car)
		elif d > DRIVER_OUT:
			_drop_driver(car)
		_wink(c.id, car, c.wink if d < WINK_FAR else 0)
		if d < 60.0:
			for tag: String in car.wheels:
				var w: Dictionary = car.wheels[tag]
				w.spin = fposmod(w.get("spin", 0.0) - ms * dt / w.radius, TAU)
				# колесо остаётся на дороге, когда кузов кренится
				car.set_wheel(tag, w.base.z * lean.x - w.base.x * lean.y, lean.z if tag[0] == "F" else 0.0, w.spin)


## ночью фары горят у всех копий, дорогу освещают четыре ближние
func _headlights() -> void:
	var list := _views.values()
	list.sort_custom(func(a: Car, b: Car) -> bool:
		return a.global_position.distance_squared_to(_viewer.pos * S) < b.global_position.distance_squared_to(_viewer.pos * S))
	for i in list.size():
		list[i].extras.set_lights(_night, i >= 4)
