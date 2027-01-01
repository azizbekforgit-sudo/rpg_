extends Node3D
## Жители: записи, появление и исчезновение, движение по FootGraph (server/Services/NpcService.luau).
## Без физики: здесь только записи, показывает их npc_view.gd. Единицы: метры и м/с.
## Без мозга (set_brain) жители просто гуляют.

signal said(id: int, reason: String, n: int) ## фраза над головой
signal spoke(id: int, line: Dictionary) ## новая реплика: {uz, ru, file, n, reason, voice, sec}
signal stimulus(kind: String, pos: Vector3, data: Dictionary) ## hit, down, carHit, carRush, bump: для мозга
signal despawned(id: int)

const NpcViewScript := preload("res://scripts/people/npc_view.gd")
const Talk := preload("res://scripts/people/npc_talk.gd")
const Hud := preload("res://scripts/game/hud.gd")
const Words := preload("res://scripts/game/words.gd")
const Chatter := preload("res://scripts/people/npc_chatter.gd")
const DRIVERS := ["crash_shout", "crash_end", "honk_wait", "cut_off", "red_run"] ## водителей слышно поверх болтовни
## нет новых фраз: старый повод из npc_lines.json
const OLD := {small_talk = "talk", crash_shout = "argue", crash_end = "bump", honk_wait = "argue", cut_off = "argue"}
const EARSHOT := 45.0 ## м от игрока: тут говорят не больше двух сразу
const SPOT := 12.0 ## м: одно место
const PAUSE := 2.0 ## с между репликами в одном месте
const S := U.STUD
const WALK := 5.0 * S
const RUN := 15.0 * S
const Road := preload("res://scripts/cars/road_graph.gd")
const Core := preload("res://scripts/cars/traffic_core.gd")
# прохожих вокруг игрока днём по ближайшей дороге
const ON_AVENUE := 18 ## и площадь с парком (STROLL_ZONES)
const ON_ROAD := 11
const IN_PUBLIC := 14 ## базар, магазины, площадь: не меньше
const ON_STREET := 5 ## жилая улица
const ON_YARD := 2 ## двор, проезд, переулок
const STREET_LANE := 2.1 ## м: полоса у́же этой уже проезд
const ROAD_FAR := 25.0 ## м: дальше от дороги это двор
const HOLD := 3.0 ## с: новое число включается не сразу, чтобы на углу не скакало
const BY_ROAD := 20.0 ## м: на большой дороге сначала ищем место у неё
const CAP := 55 ## записей всего, вместе с водителями потока и людьми в заведениях
const SPAWN_MIN := 45.0
const SPAWN_MAX := 95.0
const SPAWN_SEEN := 120.0 ## м: игрок едет, и дальше этого можно появиться в кадре: иначе впереди машины улица пустая
const SPAWN_DRIVE := 140.0 ## м: докуда ставим людей, когда игрок едет
const DRIVE := 8.0 ## м/с: быстрее этого игрок едет
const SPAWN_GAP := 1.0 ## с между появлениями
const SPAWN_FAST := 0.25 ## с: людей меньше половины нормы (загрузка, телепорт). Чаще нельзя: сборка модели стоит кадра
const SPACE := 12.0 ## м: ближе к другому прохожему не появляются
const DOOR_GAP := 25.0 ## с: из одной двери не чаще
const GONE_IN := 180.0 ## с: вошедший (эта модель) рядом снова не появится
const CROWD := 3 ## столько могут стоять вместе, четвёртый обходит или ждёт в стороне
const CROWD_NEAR := 4.0 ## м
const LINE_BACK := 5.0 ## м от перехода: тут ждёт тот, кому у края нет места
const FAR := 110.0
const FPS_LOW := 45.0 ## кадров меньше этого 5 с подряд: людей на пятую часть меньше
const FPS_GOOD := 55.0 ## больше этого 10 с подряд: снова прибавляем
const SHARE_MIN := 0.4
const CROSS_WAIT := 15.0 ## с у перехода без светофора, потом идёт в другую сторону
const LIGHT_WAIT := 100.0 ## с у светофора: самый длинный круг 72 с, дольше значит он не переключается
const WILD_MOST := 2 ## человек сразу на переходе без светофора и зебры
const WILD_SPARE := 2.0 ## с: машина должна быть дальше, чем время перехода и ещё столько
const LOOK := 0.5 ## с смотрит по сторонам перед переходом без светофора
const PACE_MOST := 2.0 ## быстрее этого на переходе не идут
const HURRY := 1.5 ## загорелся красный на дороге: во столько раз быстрее
const EDGE := 0.7 ## м: ждёт в стольких метрах от проезжей части
const ON_ROAD_BY := 0.3 ## м за краем проезжей части: уже на дороге, назад не разворачиваем
const NO_WAIT := ["Flee", "Dodge", "Fight"] ## им не до светофора
const ROW := [0.0, 0.6, -0.6, 1.2, -1.2, 1.8] ## м вдоль дороги: ждут в ряд
const UNSEEN_DIST := 35.0
const UNSEEN_TIME := 3.0 ## лежащие
const LIFE_MIN := 45.0 ## обычного жителя «за спиной» убираем не раньше
const UNSEEN_LONG := 20.0 ## обернулся раньше: люди за спиной на месте
const LOST := 150.0 ## м: дальше этого убираем, куда бы игрок ни смотрел
const NEAR_GOAL := 120.0 ## м до цели: этому даём дойти
const IN_DOORWAY := 1.1 ## м: игрок стоит в проёме
const TWIN := 60.0
const FROM_DOOR := 0.4 ## доля тех, кто выходит из двери
const TO_SEE := 0.25 ## доля тех, чей приход к цели игрок увидит
const SEE_GOAL := [45.0, 170.0] ## м до такой цели
const PAIR := 0.2 ## доля идущих вдвоём
const PAIR_KID := 0.45 ## из них взрослый с ребёнком
const KID_HOURS := [7.0, 21.0]
const KID_SIZE := [0.66, 0.8] ## доля взрослого роста
const NOT_PARENT := ["student", "athlete", "musician", "tourist", "postman", "janitor", "taxi", "builder"]
const SHOULDER := 1.25 ## м между двоими рядом
const CATCH_UP := 1.7 ## отстал: во столько раз быстрее ведущего
const APART := 30.0 ## м: дальше друг уже идёт сам
const FAR_GOAL := [150.0, 550.0] ## м до цели остальных: проходят мимо и уходят
const VIEW_COS := 0.5735764 ## половина обзора камеры с запасом, cos 55°
const SIDE_MAX := 1.0 ## м: дальше от своей дороги не отходят
const SEAT_LIFT := [0.1, 0.35] ## м: на столько сидящий выше земли, если сиденье не нашли, и самое большее
const SEAT_LOW := 0.3 ## м: сиденье такой высоты по росту, ступни на земле
const STROLL_ZONES := ["gov", "culture"] ## площадь и парк
const STROLL := 0.6 ## доля тех, кто там гуляет, а не проходит мимо
const SIDE_SHOP := 0.25 ## м: то же в магазине
const APART_SIDE := 0.75 ## м между серединами тел, когда расходятся
const LOOK_AHEAD := 3.5 ## м: с такого расстояния начинают расходиться
const NEAR_LOOK := 50.0 ## м от игрока: ближе смотрят и на столбы со стенами
const SIDE_FAST := 1.0 ## м/с: шаг в сторону
const SIDE_BACK := 0.5 ## м/с: возврат на свою дорогу
const SIDE_HOLD := 0.7 ## с
const STUCK := 3.0
const CAR_HALF := Vector3(4.2 * S, 1.0, 7.0 * S) ## м: полкузова, если размер машины неизвестен
const BODY_HALF := 0.3 * S ## м: на столько человек шире точки
const SKY := 60.0 ## м: с вертолёта выше людей не ставим
const CARS_NEAR := 130.0 ## м: дальше этого от игрока жителей нет, машины не смотрим
const RUSH_TIME := 1.2 ## предупреждаем за 1,2 с, если машина быстрее RUSH_SPEED
const RUSH_SPEED := 8.0 * S
const PUSH_MIN := 0.3 ## м/с: медленнее машина считается стоящей
const FALL_SPEED := 10.0 / 3.6 ## м/с: до 10 км/ч машина отталкивает, быстрее человек падает
const DOWN_SPEED := 40.0 / 3.6 ## м/с: быстрее 40 км/ч лежит, пока не приедет скорая
const FALL_HURT := 15.0 ## здоровья теряет упавший; от падения не умирает
const PUSH_ASIDE := 3.0 ## м/с: как быстро медленная машина сдвигает вбок
const THROW := 0.13 ## с: на столько секунд хода машины отлетает вперёд
const THROW_MAX := 2.6 ## м: дальше 3 м показ людей переставил бы рывком
const BUMP_DIST := 0.85 ## м: тела не дают подойти ближе 0,59
const BUMP_SPEED := 9.0 * S
const BUMP_STEP := 0.55 ## м: на столько отступает
const MAX_HP := 100.0
const STEP := 0.05 ## шаг расчёта
const WARM_BY := 4 ## сколько внешностей готовить за кадр на экране загрузки
const PRIORITY := {Down = 100, Fall = 95, Stagger = 90, Dodge = 85, HandsUp = 80, Flee = 70, Fight = 60, Cower = 55,
	Duty = 50, Report = 40, Argue = 35, Watch = 30, Talk = 20, Job = 10, Walk = 5}
const KEEP := ["Fight", "Talk", "Down", "Fall"] ## дерётся, говорит, лежит: не убираем


class Npc extends RefCounted:
	var id := 0
	var model := 0
	var role := ""
	var stat := ""
	var pos := Vector3.ZERO
	var yaw := 0.0
	var node := 0
	var state := "Walk"
	var state_since := 0.0
	var hp := 100.0
	var fear_off := 0
	var temp_off := 0
	var needs := {}
	var memory: Array = []
	var group: Variant = null
	var objective: Variant = null
	var life := {} ## куда и зачем идёт: карточка NpcLife, в next следующие дела; {leave}: уходит с улицы
	var lost := 0 ## сколько целей подряд не вышло
	var came := 0 ## узел, с которого пришёл в from: назад к нему не разворачивается
	var mate := 0 ## с кем идёт рядом
	var follows := false ## ведомый: держится сбоку от mate, своего пути нет
	var flank := 1.0 ## с какой стороны от ведущего: 1 справа, -1 слева, 0 сзади
	var flank_at := 0.0
	var pause_until := 0.0 ## остановился посмотреть в телефон, путь цел
	var shut_link := 0 ## переход, у которого не дождался: в следующий раз в обход
	# движение
	var base := Vector3.ZERO ## точка на маршруте без бокового сдвига
	var path: Array = []
	var at := 0 ## следующая точка path
	var speed := 0.0
	var moved := 0.0 ## фактическая скорость за шаг
	var side := 0.0 ## на сколько метров вправо хочет отойти
	var bench: Variant = null ## сидит на лавке: {poi, seat, front, yaw, beside: место спутника}
	var side_until := 0.0
	var off := Vector3.ZERO ## на сколько отошёл от base
	var slow := 1.0 ## доля скорости: впереди кто-то идёт
	var posts: Array = [] ## столбы и лавки рядом
	var posts_at := 0.0
	var wall_at := 0.0
	var look: Variant = null ## куда повёрнута голова (Vector3 или null)
	var last_node := 0
	var from := 0
	var born := 0.0
	var progress := INF
	var progress_at := 0.0
	var unseen := 0.0
	var think := 0.0
	var waiting := false ## стоит перед переходом
	var wait_from := -1.0 ## с какого времени стоит
	var no_cross_until := 0.0 ## до этого времени переходы не выбирает
	var on_link := 0 ## переход, на который уже вышел
	var cross_j := 0 ## его светофор из signals, 0 нет
	var cross_road := "" ## "A" | "B": какую дорогу этого перекрёстка пересекает
	var cross_pace := 1.0 ## темп на этом переходе, выбран при выходе на дорогу
	var wait_link := 0 ## переход, у которого стоит
	var slot := -1 ## место в ряду ждущих
	var keep := false ## человек из заведения
	var story := false ## человек главы
	var safe := false
	var wear := ""
	var scale := 1.0 ## доля обычного роста: дети
	var anim := ""
	var anim_state := ""
	var anim_until := 0.0
	var ride: Node3D = null ## сидит в машине: мозг и шаг его не трогают
	var seat := -1
	var afraid_until := 0.0 ## после испуга настороже (мозг)
	var inside: Variant = null ## заходит в дверь: точка за порогом (Vector3)
	var scare := Vector3.INF ## где была машина, которая сбила: от неё убегает

	func shown_anim(now: float) -> String:
		return anim if anim != "" and anim_state == state and anim_until > now else ""


var game: Game
var enabled := true
var view: Node3D
var _npcs := {} ## id -> Npc
var _next := 0
var _clock := 0.0
var _acc := 0.0
var _brain := Callable()
var _can_cross := Callable() ## (phase) -> bool; пусто: берём у traffic
var _talking: Array = [] ## [{at, pos}]
var _said_at := {}
var _lines: Array = [] ## новые реплики [{id, pos, until}]
var _car_last := {}
var _car_vel := {}
var _car_mark := {}
var _spawn_at := 0.0
var _share := 1.0 ## доля прохожих по кадрам в секунду
var _held := -1 ## принятое число по улицам; -1 ещё не считали
var _pending := -1
var _pending_at := 0.0
var _rng := RandomNumberGenerator.new()
var _eyes: Array = [] ## кто смотрит: viewers последнего шага
var _bumped := {} ## id -> когда толкнули
var _ran := 0.0 ## м/с героя: упёрся в человека и встал, а толчок ещё считаем
var _ajar: Array = [] ## двери, в которые сейчас проходят [{at, until}]
var _door_used := {} ## дверь -> когда в неё вошли или из неё вышли
var _gone_in: Array = [] ## вошедшие [{model, pos, until}]
var _fps_time := 0.0 ## с: сколько подряд кадров мало (меньше нуля: много)


func _ready() -> void:
	_rng.randomize()
	FootGraph.ensure()
	if game:
		view = NpcViewScript.new()
		view.people = self
		add_child(view)


func start() -> void:
	add_child(RoomPeople.new(game, self))
	add_child(Chatter.new(game, self))
	var city: Node = game.sys("city")
	if city and not game.is_ready:
		PersonMesh.data(1)
		var ids := PersonMesh.people.keys()
		for i in range(0, ids.size(), WARM_BY):
			city.warm.append(_warm.bind(ids.slice(i, i + WARM_BY)))


func _warm(ids: Array) -> void:
	for id: String in ids:
		PersonMesh.mesh_of(int(id))


func now() -> float:
	return _clock


func set_brain(fn: Callable) -> void:
	_brain = fn


func count() -> int:
	return _npcs.size()


func get_npc(id: int) -> Npc:
	return _npcs.get(id)


## городские жители, без людей главы: их не грабят, медики и службы к ним не идут
func list() -> Array:
	return _npcs.values().filter(func(n: Npc) -> bool: return not n.story)


func all() -> Array:
	return _npcs.values()


## ближние первыми
func near(pos: Vector3, r: float) -> Array:
	var out := _npcs.values().filter(func(n: Npc) -> bool: return n.pos.distance_to(pos) <= r)
	out.sort_custom(func(a: Npc, b: Npc) -> bool: return a.pos.distance_squared_to(pos) < b.pos.distance_squared_to(pos))
	return out


func service_models(role: String) -> Array:
	PersonMesh.data(1)
	var out := []
	for id in range(1, PersonMesh.people.size() + 1):
		if PersonMesh.people[str(id)].role == role:
			out.append(id)
	return out


## model_id = 0: любой прохожий. 0 в ответ: не вышло
## opts: role, stat, hp, yaw, group, keep, ejected, story, safe, wear, scale
func spawn(model_id: int, pos: Vector3, opts := {}) -> int:
	if not enabled:
		return 0
	if model_id <= 0:
		model_id = NpcZones.pick_model(pos, hour())
	if model_id <= 0:
		return 0
	# высаженный водитель и люди заведений появляются и сверх лимита
	if count() >= CAP and not opts.get("ejected", false) and not opts.get("keep", false) and not opts.get("story", false):
		return 0
	var entry := PersonMesh.data(model_id)
	FootGraph.ensure()
	_next += 1
	var n := Npc.new()
	n.id = _next
	n.model = model_id
	n.role = opts.get("role", entry.role)
	n.stat = opts.get("stat", entry.stat)
	n.pos = pos
	n.base = pos
	n.yaw = opts.get("yaw", randf() * TAU)
	n.node = FootGraph.nearest(pos)
	n.state_since = _clock
	n.born = _clock
	n.hp = opts.get("hp", MAX_HP)
	var off := NpcStats.offsets(n.id)
	n.fear_off = off[0]
	n.temp_off = off[1]
	n.needs = {tired = randf() * 50, hunger = randf() * 50, social = randf() * 50, work = randf() * 50, home = 0.0}
	n.group = opts.get("group")
	n.think = randf() * 0.2
	n.keep = opts.get("keep", false) # работник или гость заведения: убирает только RoomPeople
	n.story = opts.get("story", false)
	n.safe = opts.get("safe", false)
	n.wear = opts.get("wear", "")
	n.scale = opts.get("scale", 1.0)
	_npcs[n.id] = n
	return n.id


func despawn(id: int) -> void:
	var n := get_npc(id)
	if _npcs.erase(id):
		_bumped.erase(id)
		if n.mate:
			_part(n)
		Poi.release_all(id)
		despawned.emit(id)


## один из двоих пропал: ребёнок без взрослого не остаётся, друг заходит в ту же дверь или идёт дальше сам
func _part(n: Npc) -> void:
	var m := get_npc(n.mate)
	n.mate = 0
	if m == null or m.mate != n.id:
		return
	m.mate = 0
	if not m.life.is_empty():
		m.life["with"] = 0
	if not m.follows:
		return
	m.follows = false
	if m.bench != null:
		rise(m)
		play(m.id, "")
	if m.role == "child" or (n.life.get("done", false) and n.life.goal.door and n.pos.distance_to(m.pos) < 6.0):
		despawn(m.id)


func is_story(id: int) -> bool:
	return _npcs.has(id) and _npcs[id].story


## поставить сразу: без маршрута и бокового сдвига
func place(id: int, pos: Vector3, yaw: float) -> void:
	var n := get_npc(id)
	if n:
		n.base = pos
		n.pos = pos
		n.yaw = yaw
		n.side = 0.0
		n.off = Vector3.ZERO
		stop(id)


func set_state(id: int, state: String) -> void:
	var n := get_npc(id)
	if n and n.state != state:
		n.state = state
		n.state_since = _clock


func move_to(id: int, points: Array, speed := WALK) -> void:
	var n := get_npc(id)
	if n and n.seat < 0: # сидящий в машине сам не идёт
		n.anim = ""
		n.pause_until = 0.0
		n.path = points.duplicate()
		_leave_crossing(n)
		n.from = FootGraph.start_node(n.base, FootGraph.nearest(points[0])) if not points.is_empty() else FootGraph.nearest(n.base)
		n.at = 0
		n.speed = clampf(speed, 0.0, RUN * 1.5)
		n.progress = INF
		n.progress_at = _clock


func stop(id: int) -> void:
	var n := get_npc(id)
	if n:
		n.path = []
		n.at = 0
		n.moved = 0.0
		_leave_crossing(n)


func _leave_crossing(n: Npc) -> void:
	n.on_link = 0
	n.wait_link = 0
	n.slot = -1


## постоять и посмотреть в телефон, не теряя дороги
func glance(id: int, time: float) -> void:
	var n := get_npc(id)
	if n and n.at < n.path.size() and n.on_link == 0 and n.wait_link == 0 and not crowded(n):
		n.pause_until = _clock + time
		play(id, "glance")


func moving(id: int) -> bool:
	var n := get_npc(id)
	return n != null and n.at < n.path.size()


static func yaw_to(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


func face(id: int, pos: Vector3) -> void:
	var n := get_npc(id)
	if n:
		if n.bench != null: # сидит: поворачивает голову
			n.look = pos
			return
		var d := Vector3(pos.x - n.pos.x, 0, pos.z - n.pos.z)
		if d.length() > 0.1 * S:
			n.yaw = yaw_to(d)


## сел на лавку; place из Poi.place(). false: место занято
func sit_down(n: Npc, place: Dictionary) -> bool:
	if place.is_empty():
		return false
	var taken := _npcs.values().filter(func(o: Npc) -> bool: return o != n and o.seat < 0).map(func(o: Npc) -> Vector3: return o.pos)
	for v: Dictionary in _eyes: # и герой, если сидит здесь
		taken.append(v.pos)
	if taken.any(func(p: Vector3) -> bool: return Vector2(p.x - place.seat.x, p.z - place.seat.z).length() < 0.4 and absf(p.y - place.seat.y) < 1.5):
		return false
	var ground := n.pos.y
	var lift := SEAT_LIFT[0] as float
	if is_inside_tree(): # сиденья разной высоты
		var at := Vector3(place.seat.x, ground, place.seat.z)
		var got := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.95, at, Layers.CITY | Layers.PROPS))
		if not got.is_empty():
			lift = clampf(got.position.y - ground - SEAT_LOW, 0.0, SEAT_LIFT[1])
	stop(n.id)
	n.bench = place.duplicate()
	n.bench.front.y = ground
	n.base = Vector3(place.seat.x, ground + lift, place.seat.z)
	n.off = Vector3.ZERO
	n.pos = n.base
	n.moved = 0.0
	n.yaw = place.yaw
	n.look = null
	play(n.id, "sit")
	var mate := get_npc(n.mate)
	if mate and mate.follows and Poi.reserve(place.poi, mate.id): # спутник сядет рядом
		n.bench.beside = Poi.place(place.poi, mate.id)
	return true


## встал перед лавкой
func rise(n: Npc) -> void:
	if n.bench == null:
		return
	Poi.release(n.bench.poi, n.id)
	n.base = n.bench.front
	n.off = Vector3.ZERO
	n.pos = n.base
	n.bench = null
	n.look = null


## сколько людей стоит не дальше r от места, без самого n и его спутника; работники и гости заведений не в счёт
func standing(pos: Vector3, r: float, n: Npc = null) -> int:
	return _npcs.values().filter(func(o: Npc) -> bool:
		return o != n and (n == null or o.id != n.mate) and o.seat < 0 and not o.keep and not o.story and o.moved <= 0.1 and o.state != "Down" and o.pos.distance_to(pos) <= r).size()


## встанет здесь и будет четвёртым
func crowded(n: Npc, pos: Variant = null, r := CROWD_NEAR) -> bool:
	return standing(pos if pos != null else n.pos, r, n) + (2 if n.mate else 1) > CROWD


## поза дела из Pose до смены шага или состояния
func play(id: int, anim: String) -> void:
	var n := get_npc(id)
	if n and n.seat < 0:
		n.anim = anim
		n.anim_state = n.state
		n.anim_until = _clock + Pose.ONCE[anim] if Pose.ONCE.has(anim) else INF


## куда повёрнута голова; null: прямо
func look_at_point(id: int, pos: Variant = null) -> void:
	var n := get_npc(id)
	if n:
		n.look = pos


## один говорящий на 12 м, та же фраза не раньше чем через 60 с
func say(id: int, reason: String, index := 1) -> bool:
	var n := get_npc(id)
	if not n:
		return false
	for i in range(_talking.size() - 1, -1, -1):
		if _clock - _talking[i].at > 3:
			_talking.remove_at(i)
		elif _talking[i].pos.distance_to(n.pos) < 12.0:
			return false
	for k in 4: # из четырёх вариантов первый, не звучавший минуту
		var v := posmod(index + k - 1, 4) + 1
		var key := reason + str(v) + n.role
		if _clock - _said_at.get(key, -INF) >= 60:
			_said_at[key] = _clock
			_talking.append({at = _clock, pos = n.pos})
			said.emit(id, reason, v)
			return true
	return false


## новая реплика из npc_talk.json голосом этого человека; n > 0: именно эта
func speak(id: int, reason: String, n := 0) -> bool:
	var npc := get_npc(id)
	if not npc or npc.hp <= 0 or npc.state == "Down":
		return false
	var voice := Talk.voice_of(npc.model, npc.stat, npc.role)
	if Talk.lines(reason, voice).is_empty():
		var old: String = OLD.get(reason, reason)
		return NpcLines.has(old, npc.role) and say(id, old, randi_range(1, 100))
	_lines = _lines.filter(func(l: Dictionary) -> bool: return _clock < l.until + PAUSE)
	if reason not in DRIVERS and not _may_speak(id, npc.pos):
		return false
	var line := Talk.pick(reason, voice, n)
	_lines.append({id = id, pos = npc.pos, until = _clock + line.sec})
	spoke.emit(id, line)
	return true


## сказать готовые слова подписью, без записи голоса
func tell(id: int, uz: String, ru: String) -> bool:
	var npc := get_npc(id)
	if not npc or npc.hp <= 0 or npc.state == "Down":
		return false
	hush(id)
	var sec := Hud.say_time(uz if Words.uz else ru)
	_lines.append({id = id, pos = npc.pos, until = _clock + sec})
	spoke.emit(id, {uz = uz, ru = ru, file = "", n = 0, reason = "life", voice = "", sec = sec})
	return true


## его прошлая реплика больше не мешает новой
func hush(id: int) -> void:
	_lines = _lines.filter(func(l: Dictionary) -> bool: return l.id != id)


func _may_speak(id: int, pos: Vector3) -> bool:
	var focus: Node3D = game.focus() if game else null
	var ear := focus.global_position if focus else pos
	var talking := 0
	for l: Dictionary in _lines:
		if l.id == id or l.pos.distance_to(pos) < SPOT:
			return false
		if _clock < l.until and l.pos.distance_to(ear) < EARSHOT:
			talking += 1
	return talking < 2 or pos.distance_to(ear) >= EARSHOT


## с: сколько ещё звучит его реплика
func talking_left(id: int) -> float:
	for l: Dictionary in _lines:
		if l.id == id and l.until > _clock:
			return l.until - _clock
	return 0.0


## урон умножается на weakness характера; from: {kind: "player"|"npc", id}
func hit(id: int, dmg: float, from := {}, kind := "hit") -> bool:
	var n := get_npc(id)
	if n and n.seat >= 0: # за стеклом не достать
		return false
	if not n or n.safe or not (dmg > 0 and dmg < INF) or n.state == "Down":
		return false
	var stat: Dictionary = NpcStats.LIST.get(n.stat, {})
	n.hp = maxf(0.0, n.hp - dmg * stat.get("weakness", 1.0))
	var victim := {kind = "npc", id = id}
	# драка главы не должна звать свидетелей и полицию
	if not n.story:
		stimulus.emit(kind, n.pos, {source = from, victim = victim, power = dmg})
	if n.hp <= 0:
		stop(id)
		set_state(id, "Down")
		if not n.story:
			stimulus.emit("down", n.pos, {source = from, victim = victim})
	return true


# ---------- машины и толчки ----------

## путь машины за шаг prev → cur против точки p: {hit, dir, aside: от линии машины к человеку, front: человек перед серединой кузова}, или {time: через сколько доедет, line: ближняя точка её пути}, или {}
static func car_path(prev: Vector3, cur: Vector3, p: Vector3, dt: float, half := CAR_HALF) -> Dictionary:
	var move := Vector3(cur.x - prev.x, 0, cur.z - prev.z)
	var length := move.length()
	if length < 0.001 * S or dt <= 0 or absf(p.y - cur.y) > 8.0 * S:
		return {}
	var dir := move / length
	var wide := half.x + BODY_HALF
	# от заднего бампера в начале шага до переднего в конце: быстрая машина не проскочит
	var rel := Vector3(p.x - prev.x, 0, p.z - prev.z)
	var along := clampf(rel.dot(dir), -half.z, length + half.z)
	var ahead := Vector3(p.x - cur.x, 0, p.z - cur.z)
	if (rel - dir * along).length() <= wide:
		return {hit = true, dir = dir, aside = rel - dir * rel.dot(dir), front = ahead.dot(dir) > 0.0}
	var front := ahead.dot(dir) - half.z
	var speed := length / dt
	var aside := ahead - dir * ahead.dot(dir)
	if speed >= RUSH_SPEED and front > 0 and aside.length() <= wide:
		var time := front / speed
		if time <= RUSH_TIME:
			if aside.length() < 0.05: # ровно посередине: прыгать вправо от машины
				aside = Vector3(-dir.z, 0, dir.x) * 0.1
			return {time = time, line = p - aside}
	return {}


## cars: [{key, pos, driver, half?}]
func _traffic(dt: float, viewers: Array, cars: Array) -> void:
	var alive := {}
	for car: Dictionary in cars:
		var key: Variant = car.key
		alive[key] = true
		var had: bool = _car_last.has(key)
		var prev: Vector3 = _car_last.get(key, car.pos)
		_car_last[key] = car.pos
		if not had or car.pos.distance_to(prev) > 100.0 * S: # первый шаг или телепорт
			continue
		var speed := Vector3(car.pos.x - prev.x, 0, car.pos.z - prev.z).length() / dt
		_car_vel[key] = (car.pos - prev) / dt
		var marks: Dictionary = _car_mark.get_or_add(key, {})
		for n: Npc in _npcs.values():
			if n.state == "Down" or n.story or n.seat >= 0:
				continue
			var half: Vector3 = car.get("half", CAR_HALF)
			var got := car_path(prev, car.pos, n.pos, dt, half)
			if got.has("hit"):
				if n.safe or speed < PUSH_MIN:
					continue
				if speed < FALL_SPEED:
					_push_aside(n, got, half, speed, dt)
					if n.state != "Fall" and _clock - marks.get("push%d" % n.id, -INF) >= 3.0: # раз в 3 с возмущается
						marks["push%d" % n.id] = _clock
						stimulus.emit("bump", car.pos, {source = car.get("driver", {}), victim = {kind = "npc", id = n.id}})
				elif _clock - marks.get(n.id, -INF) >= 1.0 and (n.state != "Fall" or speed >= DOWN_SPEED):
					marks[n.id] = _clock
					_run_over(n, got, half, speed, car)
			elif got.has("time") and n.state != "Fall" and _clock - marks.get(-n.id, -INF) >= 1.5:
				marks[-n.id] = _clock
				stimulus.emit("carRush", got.line, {source = car.get("driver", {}), victim = {kind = "npc", id = n.id}, power = got.time})
	for key: Variant in _car_last.keys():
		if not alive.has(key):
			_car_last.erase(key)
			_car_vel.erase(key)
			_car_mark.erase(key)
	for v: Dictionary in viewers:
		if v.get("speed", 0.0) < BUMP_SPEED:
			continue
		for n: Npc in _npcs.values():
			var to := Vector3(n.pos.x - v.pos.x, 0, n.pos.z - v.pos.z)
			if n.state in ["Down", "Fall"] or n.seat >= 0 or absf(n.pos.y - v.pos.y) > 1.0 or to.length() > BUMP_DIST:
				continue
			if v.has("face") and v.face.dot(to.normalized()) < 0.5: # прошёл рядом, а не на него
				continue
			if n.story or _clock - _bumped.get(n.id, -INF) < 1.0:
				continue
			_bumped[n.id] = _clock
			if n.state in ["Walk", "Talk", "Watch", "Argue"] or (n.state == "Job" and n.anim == ""): # сидит или работает: только скажет
				var side := Vector3(-v.get("face", to.normalized()).z, 0, v.get("face", to.normalized()).x)
				_shift(n, (side * (1.0 if side.dot(to) >= 0.0 else -1.0) + to.normalized() * 0.5).normalized() * BUMP_STEP)
			stimulus.emit("bump", v.pos, {source = {kind = "player", id = 1}, victim = {kind = "npc", id = n.id}, power = v.speed})


## машина доедет до этой точки за sec: куда отскочить (вбок от её пути); ZERO: никто не едет
func rushed(pos: Vector3, sec: float) -> Vector3:
	for key: Variant in _car_vel:
		var vel: Vector3 = _car_vel[key]
		var d: Vector3 = pos - _car_last[key]
		var speed := Vector2(vel.x, vel.z).length()
		if speed < RUSH_SPEED or absf(d.y) > 2.0:
			continue
		var dir := Vector3(vel.x, 0, vel.z) / speed
		var along := d.dot(dir)
		var aside := Vector3(d.x, 0, d.z) - dir * along
		if along > 0.0 and along < speed * sec + CAR_HALF.z and aside.length() < CAR_HALF.x + 0.6:
			return aside.normalized() if aside.length() > 0.05 else Vector3(-dir.z, 0, dir.x)
	return Vector3.ZERO


## в какую сторону от машины; ровно посередине: вправо
static func _side_of(got: Dictionary) -> Vector3:
	var aside: Vector3 = got.aside
	return aside.normalized() if aside.length() > 0.05 else Vector3(-got.dir.z, 0, got.dir.x)


## машина ползёт: человека сдвигает с дороги, он остаётся на ногах
func _push_aside(n: Npc, got: Dictionary, half: Vector3, speed: float, dt: float) -> void:
	var left := maxf(0.0, half.x + BODY_HALF + 0.05 - (got.aside as Vector3).length())
	var move := _side_of(got) * minf(left, PUSH_ASIDE * dt)
	if got.front:
		move += got.dir * speed * dt
	_shift(n, move)


## сбила: от 10 км/ч падает и сам встаёт, от 40 лежит до скорой. Одинаково для машин игрока, потока и полиции
func _run_over(n: Npc, got: Dictionary, half: Vector3, speed: float, car: Dictionary) -> void:
	var from: Dictionary = car.get("driver", {})
	var victim := {kind = "npc", id = n.id}
	var hard := speed >= DOWN_SPEED
	n.scare = car.pos
	stop(n.id)
	# отлетает вперёд и с пути колёс
	var left := maxf(0.0, half.x + BODY_HALF + 0.2 - (got.aside as Vector3).length())
	_shift(n, (got.dir * speed * THROW + _side_of(got) * left).limit_length(THROW_MAX))
	n.hp = 0.0 if hard else maxf(10.0, n.hp - FALL_HURT)
	set_state(n.id, "Down" if hard else "Fall")
	if view:
		view.fx(n.id, {"what": "react", "react": "fall", "at": ClipPlayer.now(), "with": "hook" if hard else "kick"})
	stimulus.emit("carHit", n.pos, {source = from, victim = victim, power = speed / S})
	if hard:
		stimulus.emit("down", n.pos, {source = from, victim = victim})
		var wanted: Node = game.sys("wanted") if game else null
		if wanted:
			wanted.call_service("103", n.pos)


## сдвинуть, но не сквозь дом
func _shift(n: Npc, move: Vector3) -> void:
	move.y = 0.0
	if is_inside_tree() and move.length() > 0.001:
		var from := n.pos + Vector3.UP * 0.9
		var q := PhysicsRayQueryParameters3D.create(from, from + move + move.normalized() * 0.4, Layers.CITY)
		var wall := get_world_3d().direct_space_state.intersect_ray(q)
		if not wall.is_empty():
			move = move.normalized() * maxf(0.0, from.distance_to(wall.position) - 0.4)
	n.base += move
	n.pos += move


# ---------- движение ----------

func _walk_allowed(phase: String, pos: Vector3, ahead := 4.0) -> bool:
	if phase != "":
		if _can_cross.is_valid():
			return _can_cross.call(phase)
		var t: Node = game.sys("traffic") if game else null
		return t.walk_allowed(phase) if t and t.has_method("walk_allowed") else true
	# без светофора: 4 секунды никто не подъедет; стоящая машина не мешает
	for key: Variant in _car_vel:
		var vel: Vector3 = _car_vel[key]
		var p: Vector3 = _car_last[key]
		var v2 := vel.x * vel.x + vel.z * vel.z
		if v2 <= S * S:
			continue
		var d := Vector2(pos.x - p.x, pos.z - p.z)
		var k := clampf((d.x * vel.x + d.y * vel.z) / v2, 0.0, ahead)
		if (d - Vector2(vel.x, vel.z) * k).length() < 10.0 * S:
			return false
	return true


func _signals() -> Node:
	var s: Node = game.sys("signals") if game else null
	return s if s and s.has_method("near") and s.has_method("walk_left") else null


## [перекрёсток, фаза], чей светофор слушает переход; []: нет
func _junction(link: int) -> Array:
	return FootGraph.light_of.get(link, []) if _signals() else []


## сколько человек переходит вместе с ним: друг или ребёнок рядом, компания
func _party(n: Npc) -> int:
	if n.group == null:
		return 2 if n.mate else 1
	return _npcs.values().filter(func(o: Npc) -> bool: return o.group == n.group and o.seat < 0 and o.pos.distance_to(n.pos) < 10.0).size()


## на диком переходе ему нет места: там уже двое, или у этого края уже ждут
func _wild_full(n: Npc, link: int) -> bool:
	var sum := _party(n)
	for o: Npc in _npcs.values():
		if o == n or o.id == n.mate or o.follows: # ведомого считаем вместе с ведущим
			continue
		if o.on_link == link:
			sum += 2 if o.mate else 1
		elif n.wait_link != link and o.wait_link == link and o.from == n.from:
			return true
	return sum > WILD_MOST


## ближайшие секунды по проезжей части этого перехода никто не проедет
func _wild_clear(n: Npc, link: int, to: int) -> bool:
	var traffic: Node = game.sys("traffic") if game else null
	if traffic == null or not traffic.has_method("coming"):
		return true
	var begin := FootGraph.pos[n.from]
	var end := FootGraph.pos[to]
	var way := (end - begin).normalized()
	var kerb := FootGraph.to_edge(link, n.from, to)
	var a := begin + way * kerb
	var b := end - way * FootGraph.to_edge(link, to, n.from)
	var far := maxf(0.0, kerb - _along(n, begin, end)) + a.distance_to(b)
	return not traffic.coming(a, b, far / maxf(n.speed, 0.1) + WILD_SPARE)


## здесь не переходит: путь заново, этот переход пока закрыт
func _turn_away(n: Npc, link: int) -> void:
	n.no_cross_until = _clock + 20.0
	n.shut_link = link
	n.path = []
	n.at = 0
	_leave_crossing(n)


## true: стоит у края и ждёт (свет, машины, осматривается)
func _hold(n: Npc, link: int, to: int, dt: float) -> bool:
	var begin := FootGraph.pos[n.from]
	var end := FootGraph.pos[to]
	var light: Array = [] if n.story else _junction(link)
	# есть signals: старые фазы foot_graph машины больше не соблюдают
	var phase := FootGraph.cross_phase(link) if not _signals() or n.story else ""
	# врачи и милиция на вызове и люди главы идут где надо
	var wild: bool = FootGraph.wild.has(link) and not n.story and n.state != "Duty"
	if wild and (FootGraph.barred.has(link) or _wild_full(n, link)):
		n.waiting = true
		_turn_away(n, link)
		return true
	if n.wait_link != link:
		n.wait_link = link
		n.wait_from = _clock
	var free := true
	var look := false
	var quick := 1.0
	if not light.is_empty():
		var j: int = light[0]
		var road: String = light[1]
		var wide := FootGraph.cross_width(link, n.from, to)
		var full: float = _signals().walk_full(j, road)
		if full > 1.5:
			quick = clampf(wide / (maxf(n.speed, 0.1) * (full - 1.5)), 1.0, PACE_MOST)
		var need := wide / (maxf(n.speed, 0.1) * quick) + 0.5
		if full > 1.0: # самые широкие начинают в первую секунду
			need = minf(need, full - 1.0)
		# стоит дальше края: надо успеть ещё и дойти до дороги
		var short := FootGraph.to_edge(link, n.from, to) - EDGE - _along(n, begin, end)
		need += maxf(0.0, short) / (maxf(n.speed, 0.1) * quick)
		free = _signals().walk_left(j, road) >= need
	else:
		free = _walk_allowed(phase, n.base) and (not wild or _wild_clear(n, link, to))
		look = phase == "" and not n.story and _clock - n.wait_from < LOOK
	if free and not look:
		n.on_link = link
		n.cross_j = 0 if light.is_empty() else light[0]
		n.cross_road = "" if light.is_empty() else light[1]
		n.cross_pace = quick
		n.wait_link = 0
		n.slot = -1
		return false
	n.waiting = true
	n.progress = INF
	n.progress_at = _clock
	var way := Vector3(end.x - begin.x, 0, end.z - begin.z).normalized()
	n.yaw = yaw_to(way)
	if _clock - n.wait_from > (LIGHT_WAIT if not light.is_empty() or phase != "" else CROSS_WAIT):
		_turn_away(n, link)
		return true
	if not free:
		if n.slot < 0:
			n.slot = _free_slot(n)
		var side := Vector3(-way.z, 0, way.x)
		var spot: Vector3 = begin + way * maxf(0.0, FootGraph.to_edge(link, n.from, to) - EDGE) + side * ROW[n.slot]
		spot.y = n.base.y
		var move := (spot - n.base).limit_length(n.speed * dt)
		if move.length() > 0.001:
			n.base += move
			n.moved = n.speed
			n.yaw = yaw_to(move.normalized())
	return true


## сколько метров человек прошёл от начала перехода в сторону конца; за спиной у начала меньше нуля
static func _along(n: Npc, begin: Vector3, end: Vector3) -> float:
	var way := Vector2(end.x - begin.x, end.z - begin.z).normalized()
	return way.dot(Vector2(n.base.x - begin.x, n.base.z - begin.z))


## уже на проезжей части (повернул назад не вовремя или сменил путь): идёт до конца без ожидания
func _keep_crossing(n: Npc, link: int, to: int) -> bool:
	if _along(n, FootGraph.pos[n.from], FootGraph.pos[to]) <= FootGraph.to_edge(link, n.from, to) + ON_ROAD_BY:
		return false
	var light: Array = [] if n.story else _junction(link)
	n.on_link = link
	n.cross_j = 0 if light.is_empty() else light[0]
	n.cross_road = "" if light.is_empty() else light[1]
	n.cross_pace = 1.0
	n.wait_link = 0
	n.slot = -1
	return true


## первое свободное место в ряду у этого края; все заняты: последнее
func _free_slot(n: Npc) -> int:
	var taken := {}
	for o: Npc in _npcs.values():
		if o != n and o.slot >= 0 and o.from == n.from and o.wait_link == n.wait_link:
			taken[o.slot] = true
	for i in ROW.size():
		if not taken.has(i):
			return i
	return ROW.size() - 1


func _advance(n: Npc, dt: float) -> void:
	n.moved = 0.0
	n.waiting = false
	if n.at >= n.path.size() or n.state in ["Down", "Fall"]:
		return
	if n.pause_until > 0.0: # засмотрелся в телефон
		if _clock < n.pause_until and n.on_link == 0:
			n.progress = INF
			n.progress_at = _clock
			return
		n.pause_until = 0.0
		if n.anim == "glance":
			n.anim = ""
	var target: Vector3 = n.path[n.at]
	# перед переходом ждём свой свет; начавший переход идёт до конца, назад не бежит
	var to := FootGraph.nearest(target)
	var pace := 1.0
	if n.from and to and n.from != to and n.speed < RUN and n.state not in NO_WAIT:
		var link := FootGraph.link_between(n.from, to)
		if link and FootGraph.is_crossing(link):
			if n.on_link != link and not _keep_crossing(n, link, to):
				if _hold(n, link, to, dt):
					return
			if n.on_link == link and n.cross_j > 0:
				pace = n.cross_pace
				if _signals() and _signals().walk_left(n.cross_j, n.cross_road) <= 0.0:
					pace = maxf(pace, HURRY)
	n.wait_from = -1.0
	if _line_full(n, target, to): # у края уже трое: ждёт, не подходя
		n.waiting = true
		n.progress = INF
		n.progress_at = _clock
		return
	var d := target - n.base
	var flat := Vector3(d.x, 0, d.z)
	var left := flat.length()
	pace *= n.slow
	var step := n.speed * pace * dt
	var dir := flat / left if left > 0.01 * S else Vector3.ZERO
	if left <= step:
		n.base = target
		n.at += 1
		if to and n.from and to != n.from:
			n.came = n.from
		n.node = to if to else n.node
		n.from = to if to else n.from
		n.on_link = 0
		n.progress = INF
		n.progress_at = _clock
	else:
		n.base += d * (step / left)
		if left < n.progress - 0.2 * S:
			n.progress = left
			n.progress_at = _clock
		elif _clock - n.progress_at > STUCK:
			n.path = [] # застрял: мозг или заглушка выберут новый путь
			n.at = 0
			return
	n.moved = n.speed * pace
	if dir != Vector3.ZERO:
		n.yaw = yaw_to(dir)


## следующий узел это край перехода, и там уже ждут трое
func _line_full(n: Npc, target: Vector3, to: int) -> bool:
	if n.at + 1 >= n.path.size() or n.state in NO_WAIT or n.on_link > 0 or n.base.distance_to(target) > LINE_BACK:
		return false
	var link := FootGraph.link_between(to, FootGraph.nearest(n.path[n.at + 1]))
	if not FootGraph.is_crossing(link):
		return false
	var sum := 2 if n.mate else 1
	for o: Npc in _npcs.values():
		if o != n and o.wait_link == link and o.from == to:
			sum += 2 if o.mate else 1
	return sum > CROWD


## обходим встречных, медленных, героя, столбы, деревья и углы стен; кто идёт в затылок, сбавляет.
## Сдвиг off хранится в мире и меняется плавно: на повороте человека не перекидывает на другую сторону
func _avoid(n: Npc, dt: float, far: float) -> void:
	n.slow = 1.0
	if n.moved <= 0.0: # стоит там, где встал
		n.pos = n.base + n.off
		return
	var fwd := Vector3(-sin(n.yaw), 0, -cos(n.yaw))
	var right := Vector3(-fwd.z, 0, fwd.x)
	if n.inside != null: # в дверь идёт по прямой
		n.side = 0.0
	else:
		var want := _dodge(n, fwd, right, far)
		if is_nan(want): # впереди свободно; обход держим ещё немного, чтобы не вилять
			if _clock >= n.side_until:
				n.side = 0.0
		else:
			if absf(want - n.side) > 0.3 and far < NEAR_LOOK and not _room(n.base, right * want):
				var other := clampf(n.off.dot(right) - signf(want) * APART_SIDE, -SIDE_MAX, SIDE_MAX)
				want = other if _room(n.base, right * other) else 0.0
				n.slow = minf(n.slow, 0.6)
			n.side = want
			n.side_until = _clock + SIDE_HOLD
	n.off = n.off.move_toward(right * n.side, (SIDE_FAST if n.side != 0.0 else SIDE_BACK) * dt)
	n.pos = n.base + n.off


## сбоку на этот сдвиг нет стены
func _room(from: Vector3, move: Vector3) -> bool:
	if not is_inside_tree() or move.length() < 0.05:
		return true
	var at := from + Vector3.UP * 0.9
	var q := PhysicsRayQueryParameters3D.create(at, at + move + move.normalized() * 0.3, Layers.CITY)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## на сколько метров вправо (меньше нуля: влево) от своей дороги отойти; NAN: ничего не мешает
func _dodge(n: Npc, fwd: Vector3, right: Vector3, far: float) -> float:
	var cur := n.off.dot(right)
	var close := LOOK_AHEAD
	var got := NAN
	for o: Npc in _npcs.values():
		var dx := o.pos.x - n.pos.x
		var dz := o.pos.z - n.pos.z
		if absf(dx) > LOOK_AHEAD or absf(dz) > LOOK_AHEAD or o == n or o.id == n.mate or o.seat >= 0 or absf(o.pos.y - n.pos.y) > 1.5:
			continue
		var ahead := dx * fwd.x + dz * fwd.z
		var lat := dx * right.x + dz * right.z
		var same := o.moved > 0.1 and cos(o.yaw - n.yaw) > 0.5
		if same and absf(ahead) < 0.5 and absf(lat) < 0.45 and o.id < n.id: # идут в одной точке: второй отстаёт
			n.slow = 0.5
		if ahead <= 0.0 or ahead >= close or absf(lat) >= APART_SIDE:
			continue
		if same and o.moved > n.moved * 0.95: # идёт впереди не медленнее: просто не наступаем на пятки
			if ahead < 0.9:
				n.slow = minf(n.slow, 0.7)
			continue
		close = ahead
		# встречные оба видят друг друга с одной стороны: расходятся без договора
		got = cur + lat + APART_SIDE if lat <= 0.2 else cur + lat - APART_SIDE
	for v: Dictionary in _eyes:
		if v.has("speed"): # герой пешком
			var d: Vector3 = v.pos - n.pos
			var ahead := d.dot(fwd)
			var lat := d.dot(right)
			if ahead > 0.0 and ahead < close and absf(lat) < APART_SIDE and absf(d.y) < 1.5:
				close = ahead
				got = cur + lat + APART_SIDE if lat <= 0.0 else cur + lat - APART_SIDE
	if far < NEAR_LOOK:
		if _clock >= n.posts_at:
			n.posts_at = _clock + 0.6
			n.posts = _posts(n.pos)
		for p: Vector3 in n.posts: # y здесь радиус
			var d := Vector3(p.x - n.pos.x, 0, p.z - n.pos.z)
			var ahead := d.dot(fwd)
			var lat := d.dot(right)
			var wide := p.y + 0.35
			if ahead > -0.2 and ahead < minf(close, 2.5) and absf(lat) < wide:
				close = ahead
				got = cur + lat + wide if lat <= 0.0 else cur + lat - wide
				if absf(got) > SIDE_MAX: # с этой стороны не поместится
					var back := cur + lat - wide if lat <= 0.0 else cur + lat + wide
					got = back if absf(back) < absf(got) else got
		if is_nan(got) and is_inside_tree() and _clock >= n.wall_at:
			n.wall_at = _clock + 0.4
			got = _round_corner(n, fwd, right)
	if is_nan(got):
		return got
	var most := SIDE_MAX
	var shop: Node = game.sys("shop") if game else null
	if shop and shop.has_method("inside") and shop.inside(n.base): # между полками широко не отойти
		most = SIDE_SHOP
	return clampf(got, -most, most)


## столбы, деревья, лавки, лотки рядом: [Vector3(x, радиус, z)]. Из тех же списков, что у машин
func _posts(at: Vector3) -> Array:
	var out := []
	if game == null:
		return out
	var flat := Vector2(at.x, at.z) / S
	for name: String in ["props", "objects"]:
		var src: Node = game.sys(name)
		if src == null:
			continue
		var rows: Array = src._around(flat, 4.0 / S) if name == "props" else src.records(flat, 4.0 / S)
		for r: Dictionary in rows:
			if not is_nan(r.y) and absf(r.y - at.y) > 2.0:
				continue
			var wide := 0.2
			if r.has("half"):
				wide = minf(r.half.x, r.half.y) * S # длинную лавку обходят по короткой стороне
			elif r.kind == "tree":
				wide = maxf(0.2, r.trunk * 0.5 * S)
			elif r.kind == "bush":
				continue
			elif r.kind in ["bench", "bin", "atm"]:
				wide = 0.45
			out.append(Vector3(r.at.x * S, minf(wide, 0.8), r.at.y * S))
	return out


## впереди угол стены: в какую сторону он обходится; NAN: стены нет или обойти нельзя
func _round_corner(n: Npc, fwd: Vector3, right: Vector3) -> float:
	var left := INF
	if n.at < n.path.size():
		left = Vector2(n.path[n.at].x - n.base.x, n.path[n.at].z - n.base.z).length() if n.at == n.path.size() - 1 else INF
	var reach := minf(1.6, left - 0.3) # последняя точка может стоять у самой двери
	if reach < 0.4:
		return NAN
	var space := get_world_3d().direct_space_state
	var free := func(k: float) -> bool:
		var from := n.base + right * k + Vector3.UP * 0.9
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + fwd * reach, Layers.CITY)).is_empty()
	var cur := n.off.dot(right)
	if free.call(cur):
		return n.side if n.side != 0.0 and not free.call(0.0) else NAN
	for k: float in [0.5, -0.5, 1.0, -1.0]:
		if free.call(k) and _room(n.base, right * k):
			return k
	return NAN


## без мозга: идти к случайному соседу, не поворачивая назад без нужды
func walk(n: Npc) -> void:
	if n.state != "Walk" or n.at < n.path.size():
		return
	var here := n.node if n.node else FootGraph.nearest(n.pos)
	if not here:
		return
	n.node = here
	var all := FootGraph.calm_neighbors(here)
	if _clock < n.no_cross_until: # на переходе только что завернули
		var dry := all.filter(func(i: int) -> bool: return not FootGraph.is_crossing(FootGraph.link_between(here, i)))
		all = dry if not dry.is_empty() else all
	var options := all.filter(func(i: int) -> bool: return i != n.last_node)
	if options.is_empty():
		options = all
	if options.is_empty():
		return
	var pick: int = options.pick_random()
	n.last_node = here
	var fast: bool = NpcStats.LIST.get(n.stat, {}).get("flags", {}).has("fast")
	move_to(n.id, [FootGraph.pos[pick]], WALK * 1.3 if fast else WALK)


# ---------- появление и исчезновение ----------

static func sees(v: Dictionary, pos: Vector3, most := FAR) -> bool:
	var d := Vector3(pos.x - v.pos.x, 0, pos.z - v.pos.z)
	if d.length() < 8.0 * S:
		return true
	if d.length() > most:
		return false
	var look: Vector3 = v.get("look", Vector3.ZERO)
	look.y = 0
	if look.length() < 0.1:
		return true # камера неизвестна: считаем, что видит
	return look.normalized().dot(d.normalized()) >= VIEW_COS


func _street() -> int:
	return _npcs.values().reduce(func(sum: int, n: Npc) -> int: return sum + (0 if n.keep or n.story else 1), 0)


func hour() -> float:
	return NpcZones.hour_at(_clock)


## сколько людей подходит месту, без часа суток и кадров
static func street_count(pos: Vector3) -> int:
	var most := ON_YARD
	var got := Road.nearest_link(pos / S)
	if not got.is_empty() and got.dist * S <= ROAD_FAR:
		if Core.avenue(got.link):
			most = ON_AVENUE
		elif not Core.narrow(got.link):
			most = ON_ROAD
		elif Road.links[got.link].w * S >= STREET_LANE - 0.01:
			most = ON_STREET
	var zone := NpcZones.zone_at(pos)
	if zone not in ["yard", "dacha"]:
		most = maxi(most, ON_AVENUE if zone in STROLL_ZONES else IN_PUBLIC)
	return most


func _base_count(viewers: Array) -> int:
	return viewers.reduce(func(sum: int, v: Dictionary) -> int: return sum + street_count(v.pos), 0)


## новое число держим HOLD секунд, прежде чем принять
func _hold_count(viewers: Array) -> void:
	var want := _base_count(viewers)
	if want != _pending:
		_pending = want
		_pending_at = _clock
	if _held < 0 or _clock - _pending_at >= HOLD:
		_held = want


func target_count(viewers: Array) -> int:
	var base := _held if _held >= 0 else _base_count(viewers)
	return mini(int(Quality.value("people")), roundi(base * NpcZones.crowd(hour()) * _share))


## у проспекта и обычной дороги: узел не дальше BY_ROAD от большой дороги
static func _by_road(pos: Vector3) -> bool:
	var got := Road.nearest_link(pos / S)
	return not got.is_empty() and got.dist * S < BY_ROAD and not Core.narrow(got.link)


## кадров не хватает: людей меньше; хватает: прибавляем обратно
func _watch_fps(dt: float) -> void:
	var fps := Engine.get_frames_per_second()
	if fps < FPS_LOW:
		_fps_time = maxf(_fps_time, 0.0) + dt
	elif fps > FPS_GOOD:
		_fps_time = minf(_fps_time, 0.0) - dt
	else:
		_fps_time = 0.0
	if _fps_time >= 5.0:
		_share = maxf(SHARE_MIN, _share - 0.2)
		_fps_time = 0.0
	elif _fps_time <= -10.0:
		_share = minf(1.0, _share + 0.2)
		_fps_time = 0.0


func _spawn_around(viewers: Array) -> void:
	if viewers.is_empty() or _clock < _spawn_at or FootGraph.count() == 0:
		return
	var have := _street()
	var want := target_count(viewers)
	if have >= want:
		return
	_spawn_at = _clock + (SPAWN_FAST if have * 2 < want else SPAWN_GAP)
	var v: Dictionary = viewers.pick_random()
	var big := street_count(v.pos) >= ON_ROAD and _by_road(v.pos)
	if randf() < FROM_DOOR and _spawn_at_door(viewers, v, big):
		return
	for attempt in 12:
		var angle := randf() * TAU
		var r := randf_range(SPAWN_MIN, _spawn_far(v))
		var id := FootGraph.nearest(v.pos + Vector3(cos(angle) * r, 0, sin(angle) * r))
		if not id or FootGraph.is_stub(id):
			continue
		var pos := FootGraph.pos[id]
		if not _may_spawn(viewers, pos) or _near_walker(pos) or (big and attempt < 8 and not _by_road(pos)):
			continue
		var model := NpcZones.pick_model(pos, hour())
		if not model:
			return
		if _twin(model, pos):
			continue
		var n := get_npc(spawn(model, pos))
		if n == null or give_life(n, v.pos):
			return
		if game and NpcLife.suits(n.role, n.stat) and NpcLife.ensure(): # идти некуда: без цели на улицу не выпускаем
			despawn(n.id)
			return
		# без цели (служба, нет данных): первый шаг в сторону игрока, иначе уходят из зоны и пропадают
		var best := 0
		var bd := INF
		for nb: int in FootGraph.neighbors(id):
			var d: float = v.pos.distance_to(FootGraph.pos[nb])
			if d < bd:
				best = nb
				bd = d
		if best:
			move_to(n.id, [FootGraph.pos[best]])
		return


static func _spawn_far(v: Dictionary) -> float:
	return SPAWN_DRIVE if v.get("drive", 0.0) > DRIVE else SPAWN_MAX


## тут появление не заметят: не рядом и не на глазах (за домом можно)
func _may_spawn(viewers: Array, pos: Vector3) -> bool:
	return viewers.all(func(o: Dictionary) -> bool:
		var d: float = o.pos.distance_to(pos)
		var far := _spawn_far(o)
		return d >= SPAWN_MIN and d <= far + 10.0 and (not sees(o, pos, LOST) or (far > SPAWN_MAX and d >= SPAWN_SEEN) or _hidden(o, pos)))


## человека в этой точке от игрока закрывает дом
func _hidden(v: Dictionary, pos: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var q := PhysicsRayQueryParameters3D.create(v.get("eye", v.pos + Vector3.UP * 1.6), pos + Vector3.UP * 1.7, Layers.SIGHT_MASK)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## игрок сейчас видит это место
func watched(pos: Vector3) -> bool:
	return _eyes.any(func(v: Dictionary) -> bool: return sees(v, pos) and not _hidden(v, pos))


## игрок стоит в проёме этой двери
func in_doorway(at: Vector3) -> bool:
	return _eyes.any(func(v: Dictionary) -> bool: return v.pos.distance_to(at) < IN_DOORWAY)


## в эту дверь сейчас проходят: держать открытой sec секунд
func open_door(at: Vector3, sec: float) -> void:
	for d: Dictionary in _ajar:
		if d.at == at:
			d.until = maxf(d.until, _clock + sec)
			return
	_ajar.append({at = at, until = _clock + sec})


## для blocks.gd: открыта ли жителем дверь в точке at
func door_open(at: Vector3) -> bool:
	for d: Dictionary in _ajar:
		if absf(d.at.y - at.y) < 2.5 and Vector2(d.at.x - at.x, d.at.z - at.z).length() < 1.6:
			return true
	return false


## рядом уже есть прохожий: кучей не появляются
func _near_walker(pos: Vector3) -> bool:
	return _npcs.values().any(func(n: Npc) -> bool: return n.seat < 0 and not n.keep and not n.story and n.pos.distance_to(pos) < SPACE)


static func _door_key(at: Vector3) -> Vector3i:
	return Vector3i(at.round())


## вошёл в дверь at насовсем: эта фигура отсюда больше не выйдет
func went_in(n: Npc, at: Vector3) -> void:
	_door_used[_door_key(at)] = _clock
	_gone_in = _gone_in.filter(func(g: Dictionary) -> bool: return g.until > _clock)
	for o: Npc in [n, get_npc(n.mate)]:
		if o:
			_gone_in.append({model = o.model, pos = at, until = _clock + GONE_IN})


## где встать, если к двери look не пройти: у преграды перед ней; look = null: у ближней стены. {at, look}
func wall_spot(from: Vector3, look: Variant) -> Dictionary:
	var out := {at = from, look = look if look != null else from + Vector3.FORWARD}
	if not is_inside_tree():
		return out
	var ways: Array = [Vector3(look.x - from.x, 0, look.z - from.z)] if look != null else range(8).map(func(i: int) -> Vector3: return Vector3(cos(i * PI / 4), 0, sin(i * PI / 4)) * 6.0)
	var near := INF
	for way: Vector3 in ways:
		var dir := way.normalized()
		var free := way.length() if look != null else INF
		for high: float in [0.5, 1.3]:
			var at := from + Vector3.UP * high
			var got := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + way, Layers.CITY))
			if not got.is_empty():
				free = minf(free, Vector2(got.position.x - from.x, got.position.z - from.z).length())
		if free < near:
			near = free
			out = {at = from + dir * maxf(0.0, free - 0.5), look = from + dir * (free + 1.0)}
	return out


func _twin(model: int, pos: Vector3) -> bool:
	if _gone_in.any(func(g: Dictionary) -> bool: return g.model == model and g.until > _clock and g.pos.distance_to(pos) < TWIN):
		return true
	return _npcs.values().any(func(n: Npc) -> bool: return n.model == model and n.pos.distance_to(pos) < TWIN)


## выходит из подъезда, магазина, школы: сначала на тротуар, потом к своей цели
func _spawn_at_door(viewers: Array, v: Dictionary, big: bool) -> bool:
	var tries := 8
	for door: Dictionary in NpcLife.exits(v.pos, SPAWN_MIN, _spawn_far(v), hour()):
		tries -= 1
		if tries < 0:
			return false
		if _clock - _door_used.get(_door_key(door.at), -INF) < DOOR_GAP or _near_walker(door.pos):
			continue
		if not _may_spawn(viewers, door.at) or (big and tries > 3 and not _by_road(door.pos)):
			continue
		var model := NpcZones.pick_model(door.pos, hour())
		if not model:
			return false
		var entry := PersonMesh.data(model)
		if not NpcLife.suits(entry.role, entry.stat) or _twin(model, door.pos):
			continue
		var out: bool = door.at != door.pos and clear_to(door.at, door.pos)
		var back := NpcStates.beyond(door.pos, door.at) if out else Vector3(door.pos)
		var n := get_npc(spawn(model, back))
		if n == null:
			return false
		if not give_life(n, v.pos, door):
			despawn(n.id)
			return false
		_door_used[_door_key(door.at)] = _clock
		if out: # из-за порога на тротуар, спутник следом
			n.yaw = yaw_to(door.pos - door.at)
			open_door(door.at, 2.5)
			var m := get_npc(n.mate)
			if m:
				place(m.id, back, n.yaw)
				m.flank = 0.0
				m.flank_at = _clock + 4.0
			move_to(n.id, [door.at, door.pos])
		else:
			move_to(n.id, [door.pos])
		return true
	return false


## дела новому прохожему: часть приходит на глазах у игрока, остальные проходят мимо. false: идти некуда
func give_life(n: Npc, viewer: Vector3, from := {}) -> bool:
	if game == null or n.keep or n.story or not NpcLife.suits(n.role, n.stat):
		return false
	var see := randf() < TO_SEE
	var span: Array = SEE_GOAL if see else FAR_GOAL
	var opts := {from = from, taken = taken_lives(n.pos), least = span[0], most = span[1]}
	opts["show" if see else "toward"] = viewer
	var pair := randf() < PAIR and _street() < int(Quality.value("people")) and count() < CAP
	opts.kid = pair and randf() < PAIR_KID and n.role not in NOT_PARENT and hour() >= KID_HOURS[0] and hour() < KID_HOURS[1]
	var plan: Array = []
	if from.is_empty() and NpcZones.zone_at(viewer) in STROLL_ZONES and randf() < STROLL: # на площади и в парке гуляют рядом с героем
		var near := opts.duplicate()
		near.merge({only = "park", least = 15.0, most = SEE_GOAL[1], show = viewer}, true)
		plan = NpcLife.plan(n.role, n.stat, n.pos, hour(), _rng, near)
	if plan.is_empty():
		plan = NpcLife.plan(n.role, n.stat, n.pos, hour(), _rng, opts)
	if plan.is_empty() and opts.kid:
		opts.kid = false
		plan = NpcLife.plan(n.role, n.stat, n.pos, hour(), _rng, opts)
	if plan.is_empty():
		return false
	n.life = plan[0]
	n.life.next = plan.slice(1)
	n.life.start = n.pos
	n.life.item = _sun_or_phone(n)
	if pair:
		_add_mate(n, opts.kid)
	return true


## руки пусты: в жару кто-то под зонтом
func _sun_or_phone(n: Npc) -> String:
	if n.life.item == "" and not WorldLook.winter() and hour() >= 11.0 and hour() < 17.0 and n.role in ["pensioner", "buyer", "tourist"] and randf() < 0.2:
		return "umbrella"
	return n.life.item


## второй человек рядом: ребёнок или друг той же роли. Цель у них одна
func _add_mate(n: Npc, kid: bool) -> void:
	var model := 0
	var opts := {yaw = n.yaw}
	if kid:
		model = service_models("student").filter(func(i: int) -> bool: return PersonMesh.data(i).stat != "old").pick_random()
		opts.merge({role = "child", safe = true, scale = randf_range(KID_SIZE[0], KID_SIZE[1])})
	else:
		var same := service_models(n.role).filter(func(i: int) -> bool: return i != n.model and not _twin(i, n.pos))
		model = same.pick_random() if not same.is_empty() else 0
	if model <= 0:
		return
	var m := get_npc(spawn(model, n.pos + Vector3(cos(n.yaw), 0, -sin(n.yaw)) * SHOULDER, opts))
	if m == null:
		return
	m.follows = true
	m.mate = n.id
	n.mate = m.id
	share_life(n)


## у ведомого та же цель и причина, вещи свои: ребёнок с рюкзаком только в школу
func share_life(n: Npc) -> void:
	var m := get_npc(n.mate)
	if m == null or n.life.is_empty():
		return
	n.life["with"] = m.id
	var own: Variant = m.life.get("item") # у друга в руках остаётся своё
	m.life = n.life.duplicate()
	m.life["with"] = n.id
	if own != null:
		m.life.item = own
	if m.role == "child" or m.life.item != "pack":
		m.life.item = ""


## ведомый шагает рядом с ведущим: сбоку, с той стороны, где дальше от дороги и нет стены
func _follow(n: Npc, lead: Npc, dt: float) -> void:
	n.moved = 0.0
	n.waiting = false
	n.side = 0.0
	n.base += n.off # шёл сам: с места не прыгает
	n.off = Vector3.ZERO
	var beside: Dictionary = lead.bench.get("beside", {}) if lead.bench != null else {}
	if n.bench != null:
		if not beside.is_empty():
			if n.shown_anim(_clock) != "sit":
				play(n.id, "sit")
			return
		rise(n)
		play(n.id, "")
	var fwd := Vector3(-sin(lead.yaw), 0, -cos(lead.yaw))
	var right := Vector3(-fwd.z, 0, fwd.x)
	if _clock >= n.flank_at and lead.on_link == 0:
		n.flank_at = _clock + 0.6
		n.flank = _free_flank(n, lead, right)
		if _someone_ahead(n, lead, fwd): # встречный: пропускает, идя следом за ведущим
			n.flank = 0.0
	var target := lead.pos + (right * n.flank * SHOULDER if n.flank != 0.0 else fwd * -SHOULDER)
	if lead.inside != null: # заходят в одну дверь
		target = lead.inside
	elif lead.bench != null:
		target = beside.front if not beside.is_empty() else lead.bench.front + right * SHOULDER
	var d := Vector3(target.x - n.base.x, 0, target.z - n.base.z)
	var left := d.length()
	if left > 0.12:
		var speed := maxf(lead.moved, WALK * 0.7)
		if left > 0.6: # отстал: догоняет, но не скачком
			speed = minf(speed * CATCH_UP, RUN) if left < 6.0 else RUN
		var step := minf(left, speed * dt)
		n.base += d / left * step
		n.moved = step / dt
	n.base.y = (lead.bench.front.y if lead.bench != null else lead.base.y) if left < 4.0 else n.base.y
	n.pos = n.base
	if not beside.is_empty() and left <= 0.15 and not (Poi.reserve(beside.poi, n.id) and sit_down(n, beside)):
		Poi.release(beside.poi, n.id)
		lead.bench.erase("beside")
	n.node = lead.node
	n.from = lead.from
	n.progress_at = _clock
	n.yaw = yaw_to(d / left) if left > 0.6 else lead.yaw


## впереди ведомого, на его полосе, кто-то стоит или идёт
func _someone_ahead(n: Npc, lead: Npc, fwd: Vector3) -> bool:
	var spots := _npcs.values().filter(func(o: Npc) -> bool: return o != n and o != lead and o.seat < 0).map(func(o: Npc) -> Vector3: return o.pos)
	spots.append_array(_eyes.filter(func(v: Dictionary) -> bool: return v.has("speed")).map(func(v: Dictionary) -> Vector3: return v.pos))
	var at := n.pos if n.flank != 0.0 else lead.pos + Vector3(-fwd.z, 0, fwd.x) * SHOULDER
	return spots.any(func(p: Vector3) -> bool:
		var d := p - at
		var ahead := d.dot(fwd)
		return ahead > -0.3 and ahead < 3.0 and absf(d.x * -fwd.z + d.z * fwd.x) < 0.6 and absf(d.y) < 1.5)


func _free_flank(n: Npc, lead: Npc, right: Vector3) -> float:
	var best := 0.0
	var far := -1.0
	for k: float in [n.flank if n.flank != 0.0 else 1.0, -n.flank if n.flank != 0.0 else -1.0]:
		var at := lead.pos + right * k * SHOULDER
		if n.pos.distance_to(lead.pos) < 25.0 and not clear_to(lead.pos, at + right * k * 0.4):
			continue
		var got := Road.nearest_link(at / S)
		var off: float = got.dist * S if not got.is_empty() else 1000.0
		if off > far + 1.0: # с места на место без нужды не перебегает
			best = k
			far = off
	return best


## чем заняты соседи: ту же цель с той же причиной рядом не выдаём
func taken_lives(pos: Vector3) -> Dictionary:
	var out := {}
	for o: Npc in _npcs.values():
		if o.life.has("why") and o.pos.distance_to(pos) < 120.0:
			out[NpcLife.key(o.life)] = true
	return out


## от тротуара до двери по прямой ничего не стоит
func clear_to(from: Vector3, to: Vector3) -> bool:
	if not is_inside_tree():
		return true
	for high: float in [0.5, 1.3]: # забор и стена
		var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * high, to + Vector3.UP * high, Layers.CITY)
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return false
	return true


func _cull(viewers: Array, dt: float) -> void:
	var extra := _street() - target_count(viewers)
	for n: Npc in _npcs.values():
		if n.story or (n.keep and n.state != "Down"):
			continue
		var d := INF
		var seen := false
		for v: Dictionary in viewers:
			d = minf(d, v.pos.distance_to(n.pos))
			seen = seen or sees(v, n.pos, LOST)
		n.unseen = 0.0 if seen else n.unseen + dt
		# лежащего без медика убираем через 60 с, когда никто не видит
		var held: bool = n.state in KEEP and not (n.state == "Down" and _clock - n.state_since > 60)
		# служба на вызове (погоня, медики) исчезает только за FAR
		if n.objective != null and n.state != "Down" and NpcStats.LIST.get(n.stat, {}).get("flags", {}).has("duty"):
			held = true
		var forgotten := d > UNSEEN_DIST and _clock - n.born >= LIFE_MIN and n.unseen >= UNSEEN_LONG
		var surplus := extra > 0 and d > UNSEEN_DIST and n.unseen >= UNSEEN_LONG
		if n.state == "Down":
			surplus = n.unseen >= UNSEEN_TIME
		elif _arriving(n):
			held = true
		if d > LOST or (d > FAR and not seen) or (not held and (forgotten or surplus)):
			despawn(n.id)
			extra -= 1


## до цели осталось немного или уже в дверях: пусть дойдёт
func _arriving(n: Npc) -> bool:
	if n.inside != null:
		return true
	var lead := get_npc(n.mate) if n.follows else null
	var life := lead.life if lead else n.life
	return life.has("goal") and not life.get("done", false) and n.pos.distance_to(life.goal.pos) < NEAR_GOAL


## viewers: [{pos, look?, speed?, eye?, drive?}]; cars: [{key, pos, driver, half?}]
func step(dt: float, viewers: Array, cars := []) -> void:
	_clock += dt
	_eyes = viewers
	_ajar = _ajar.filter(func(d: Dictionary) -> bool: return d.until > _clock)
	for n: Npc in _npcs.values():
		if not _npcs.has(n.id):
			continue
		if n.seat >= 0:
			_ride(n)
			continue
		n.think += dt
		var d := INF
		for v: Dictionary in viewers:
			d = minf(d, v.pos.distance_to(n.pos))
		var alert: bool = PRIORITY.get(n.state, 0) >= PRIORITY.Watch
		var period := 0.2 if alert or d < 25.0 else (0.5 if d < 60.0 else 1.0)
		if n.think >= period:
			var passed := n.think
			n.think = 0.0
			if _brain.is_valid():
				_brain.call(n, passed)
			else:
				walk(n)
		if not _npcs.has(n.id):
			continue
		var lead := get_npc(n.mate) if n.follows else null
		if lead and (lead.seat >= 0 or (n.role != "child" and n.pos.distance_to(lead.pos) > APART)): # разошлись
			lead.mate = 0
			lead.life["with"] = 0
			n.mate = 0
			n.follows = false
			lead = null
		if lead and n.state == "Walk":
			_follow(n, lead, dt)
		else:
			_advance(n, dt)
			_avoid(n, dt, d)
	_traffic(dt, viewers, cars)
	_hold_count(viewers)
	_cull(viewers, dt)
	_spawn_around(viewers)


## посадить жителя за руль или на сиденье (водители потока); возвращает номер, 0 если не вышло
func seat(model_id: int, car: Node3D, index := -1) -> int:
	if index < 0:
		index = car.driver_seat()
	var id := spawn(model_id, car.global_position if car.is_inside_tree() else car.position, {keep = true})
	if id == 0:
		return 0
	ride(id, car, index)
	if car.seats[index].driver:
		car.driver = str(id)
	return id


## готового человека на место index. Один путь для водителей потока и людей главы
func ride(id: int, car: Node3D, index: int) -> void:
	var n := get_npc(id)
	if n == null:
		return
	stop(id)
	n.ride = car
	n.seat = index
	n.anim = "car_drive" if car.seats[index].driver else "car_passenger"
	n.anim_state = n.state
	n.anim_until = INF
	_ride(n)


## занято кем-то кроме самого who
func seat_taken(car: Node3D, index: int, who := 0) -> bool:
	return _npcs.values().any(func(n: Npc) -> bool: return n.id != who and n.seat == index and n.ride == car)


## высадить: тот же человек встаёт в точке at и дальше обычный прохожий
func unseat(id: int, at: Vector3) -> void:
	var n := get_npc(id)
	if n == null or n.seat < 0:
		return
	n.ride = null
	n.seat = -1
	n.anim = ""
	n.keep = false
	n.born = _clock
	place(id, at, n.yaw)
	n.node = FootGraph.nearest(at)


## где человек для расчётов. Рисует его в машине npc_view: каждый кадр и с наклоном кузова
func _ride(n: Npc) -> void:
	if not is_instance_valid(n.ride): # машину убрали
		if n.story: # человека главы убирает только сюжет
			unseat(n.id, n.pos)
		else:
			despawn(n.id)
		return
	var car := n.ride
	var enter: Node = game.sys("enter") if game else null
	var top: Vector3 = enter.seat_top(car, n.seat) if enter else car.seats[n.seat].pos
	var at := car.global_transform if car.is_inside_tree() else car.transform
	n.pos = at * top - at.basis.y.normalized() * 1.5 * PersonMesh.TALL / PersonMesh.BASE_HEIGHT * S
	n.base = n.pos
	n.yaw = at.basis.get_euler().y


func _viewers() -> Array:
	var focus := game.focus()
	if not focus:
		return []
	var v := {pos = focus.global_position}
	if focus is Heli and (focus as Heli).height_above < SKY: # невысоко: люди вокруг места под вертолётом
		v.pos = (focus as Heli).under()
	var cam := get_viewport().get_camera_3d()
	if cam:
		v.look = -cam.global_basis.z
		v.eye = cam.global_position
	if focus is Car:
		v.drive = absf((focus as Car).speed)
	var body := focus as CharacterBody3D
	if body and not (body.has_method("seated") and body.seated()):
		_ran = maxf(Vector2(body.velocity.x, body.velocity.z).length(), _ran - 0.5)
		v.speed = _ran
		if "yaw" in body:
			v.face = Vector3(-sin(body.yaw), 0, -cos(body.yaw))
	return [v]


## все машины рядом: поток, стоящие, полиция, сюжет
func _cars() -> Array:
	var registry: Node = game.sys("registry")
	var focus := game.focus()
	if not registry or not focus:
		return []
	return registry.near(focus.global_position, CARS_NEAR).map(func(e: Dictionary) -> Dictionary:
		return {key = e.id, pos = e.pos, half = e.half, driver = {kind = "player", id = 1} if e.driver == "player" else {}})


func _physics_process(dt: float) -> void:
	if not game or not game.is_ready:
		return
	_watch_fps(dt)
	_acc += dt
	if _acc >= STEP:
		step(minf(_acc, 0.25), _viewers(), _cars())
		_acc = 0.0
