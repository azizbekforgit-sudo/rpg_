extends Node3D
## Кто катается (план 11, пункт 29): взрослые на велосипедах, дети на самокатах и скейтах, «Можно прокатиться?».
## Пока человек едет, это своя фигура на Bike, а не житель: его не ударить и не ограбить. Слез, упал или его
## стащили: становится обычным жителем (people). Тексты: assets/data/kid_talk.json {child: 30, hero: 6}.

const Words := preload("res://scripts/game/words.gd")
const Hud := preload("res://scripts/game/hud.gd")
const Sounds := preload("res://scripts/game/sounds.gd")
const Colors := preload("res://scripts/world/bike_colors.gd")

# ===== что можно крутить =====
const FILE := "res://assets/data/kid_talk.json"
const MOST := {pc = {adult = 5, child = 4}, phone = {adult = 2, child = 2}}
const SPAWN_EVERY := 1.0 ## с
const SPAWN_NEAR := 35.0 ## м
const SPAWN_FAR := 80.0
const SEEN_FROM := 70.0 ## дальше можно появиться и в кадре
const GONE := 120.0 ## м: дальше убираем
const WIDE := 1.5 ## м: по связям уже не ездят
const ADULT_KMH := [12.0, 16.0]
const CHILD_KMH := [8.0, 12.0]
const KID_HOURS := [8.0, 21.0]
const KID_ZONES := ["culture", "school", "yard", "gov"] ## парк, школа, дворы, площадь
const KID_SIZE := [0.75, 0.85]
const PITCH := [1.15, 1.25]
## ноги на педалях, в осях велосипеда: (y вверх, z назад), м
const FIGURE := PersonMesh.TALL / PersonMesh.BASE_HEIGHT * U.STUD ## м в единице фигуры, по нему её сажают на сиденье
const CRANK := Vector2(0.293, 0.09) ## узел Crank модели
const PEDAL := Vector2(-0.15, 0.07) ## правая педаль от него при угле 0; левая напротив
const THIGH := 0.95 ## единицы PersonMesh.RIG: бедро, голень, высота стопы
const SHIN := 0.73
const SOLE := 0.32
const STOP_NEAR := 4.0 ## м: ребёнок тормозит перед игроком
const HALT := 6.0 ## с: столько ждёт, пока герой попросит
const GOAL := [90.0, 260.0] ## м: так далеко едут к цели
const TRIES := 3 ## столько целей пробуем на одном месте; ни к одной не проехать: велосипедист тут не появляется
const NOT_BY_BIKE := ["stop", "station"] ## туда на велосипеде не едут
const RING_ZONES := ["culture", "gov"] ## парк и площадь: дети катаются по кругу
const RING := 40.0 ## м: круг не меньше
const PARKED := 6 ## столько оставленных велосипедов рядом, лишние убираем не на глазах
const STUCK := 3.0 ## с стоит: слезает и ведёт велосипед
const LEAD := 5.0 ## м ведёт в обход
const LEAD_SPEED := 1.2 ## м/с
const GIVE_UP := 10.0 ## с пешком и не обошёл: дальше не едет
const LEAD_TRIES := 3 ## столько обходов подряд на одном месте
const SEEN_TIME := 5.0 ## с: застрял на глазах, бросает велосипед и идёт к цели пешком
const ASIDE := 0.7 ## м: приехал и отводит велосипед с дорожки
const ASK_NEAR := 3.0
const HOP_TIME := 1.3 ## с до машины: ребёнок отскакивает
const HOP := 4.0 ## м/с вбок
const WATCH := 60.0 ## с: отдал и ждёт
const BACK_NEAR := 4.0 ## м: вернул самокат
## номера фраз ребёнка в kid_talk.json: от и до
const SAYS := {give = [1, 12], careful = [13, 18], no = [19, 24], happy = [25, 30]}
const ADULT_ROLES := ["student", "athlete", "buyer", "official", "builder", "tourist", "postman"]
const KID_ROLES := ["student", "athlete", "musician"]
# ==============================


class Rider extends RefCounted:
	var bike: Bike
	var root: Node3D
	var skeleton: Skeleton3D
	var child := false
	var model := 0
	var size := 1.0 ## доля взрослого роста
	var voice := "m3"
	var pitch := 1.0
	var node := 0 ## откуда едет
	var next := 0 ## куда
	var kmh := 12.0
	var stuck := 0.0
	var crossing := false ## дождался и переезжает: на дороге не останавливается
	var stage := "" ## "": едет; ask: герой просит; answer: ребёнок отвечает
	var wait := 0.0
	var answer := "" ## give, careful, no; бросается один раз
	var refused := false
	var way: Array = [] ## узлы впереди до цели
	var halted := 0.0 ## с стоит перед героем
	var plan: Array = [] ## дела из NpcLife.plan: к первому едет, остальные пешком
	var ring: Array = [] ## круг по дорожкам: узлы, последний тот, с которого начал
	var ending := "" ## "": едет; park: приехал, отводит велосипед; lost: дальше не проехать
	var end_time := 0.0
	var aside := 0.0 ## м: уже отвёл
	var afoot := false ## ведёт велосипед
	var lead := 0.0 ## м: ещё вести
	var lead_time := 0.0
	var leads := 0 ## обходов подряд
	var turn := 1.0 ## в какую сторону обходит
	var pace := 0.0 ## м/с пешком
	var phase := 0.0


var game: Game
var data := {}
var _riders: Array[Rider] = []
var _waiting: Array = [] ## отдали и ждут: {id, bike, until, voice, pitch, happy}
var _left: Array[Bike] = [] ## брошенные велики: убираем вдали
var _spawn_left := 0.0
var _rng := RandomNumberGenerator.new()


func start() -> void:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	data = got if got is Dictionary else {}


## поза ездока: углы суставов в градусах. t = bike.stride (педали, толчок ногой), size: м в единице фигуры (её рост)
static func rider_pose(kind: String, t: float, size := FIGURE) -> Dictionary:
	var s := sin(t)
	match kind:
		"bike":
			var pose := {Waist = Vector3(-30, 0, 0), Neck = Vector3(22, 0, 0), LeftShoulder = Vector3(68, 0, 6), RightShoulder = Vector3(68, 0, -6),
				LeftElbow = Vector3(16, 0, 0), RightElbow = Vector3(16, 0, 0)}
			for side: Array in [["Right", 1.0], ["Left", -1.0]]:
				var leg := _leg(t, side[1], size)
				pose[side[0] + "Hip"] = Vector3(leg.x, 0, 0)
				pose[side[0] + "Knee"] = Vector3(leg.y, 0, 0)
				pose[side[0] + "Ankle"] = Vector3(-leg.x - leg.y, 0, 0) # стопа горизонтальна
			return pose
		"moped":
			return {Waist = Vector3(-8, 0, 0), Neck = Vector3(6, 0, 0), LeftHip = Vector3(80, 0, -6), RightHip = Vector3(80, 0, 6),
				LeftKnee = Vector3(-76, 0, 0), RightKnee = Vector3(-76, 0, 0), LeftShoulder = Vector3(52, 0, 10), RightShoulder = Vector3(52, 0, -10),
				LeftElbow = Vector3(22, 0, 0), RightElbow = Vector3(22, 0, 0)}
	# стоя на доске: правая нога толкается назад и возвращается
	var back := maxf(0.0, -s)
	var push := Vector3(maxf(0.0, s) * 22 - back * 32, 0, 0)
	var bend := Vector3(-12 - maxf(0.0, cos(t)) * 34, 0, 0)
	if kind == "kick":
		return {Waist = Vector3(-14, 0, 0), Neck = Vector3(8, 0, 0), LeftHip = Vector3(8, 0, 0), LeftKnee = Vector3(-14, 0, 0), RightHip = push, RightKnee = bend,
			LeftShoulder = Vector3(50, 0, 10), RightShoulder = Vector3(50, 0, -10), LeftElbow = Vector3(24, 0, 0), RightElbow = Vector3(24, 0, 0)}
	return {Waist = Vector3(-8, 0, 0), LeftHip = Vector3(18, 0, -6), LeftKnee = Vector3(-30, 0, 0), RightHip = push if push.x != 0.0 else Vector3(-4, 0, 6),
		RightKnee = bend, LeftShoulder = Vector3(10, 0, -45), RightShoulder = Vector3(10, 0, 45), LeftElbow = Vector3(20, 0, 0), RightElbow = Vector3(20, 0, 0)}


## (бедро, колено) в градусах, чтобы стопа стояла на педали. side 1 правая, -1 левая. Колено всегда вперёд
static func _leg(t: float, side: float, size: float) -> Vector2:
	var pedal := CRANK + (PEDAL * side).rotated(-t) # та же мат. ось X, что у Crank: rotation.x = -stride
	# таз: фигура стоит на 1.5 FIGURE ниже точки сиденья (как player.sit)
	var seat: Array = Bike.SEAT.bike
	var hip := Vector2(seat[0] - 2.2 * FIGURE + 2.0 * size, seat[1])
	var down := hip.x - (pedal.x + SOLE * size)
	var ahead := hip.y - pedal.y
	var a := THIGH * size
	var b := SHIN * size
	var d := Vector2(down, ahead).length()
	var soft := (a + b) * 0.92
	var far := (a + b) * 0.998
	if d > soft: # не достаёт: нога почти прямая, без рывка
		d = soft + (far - soft) * (1.0 - exp(-(d - soft) / (far - soft)))
	d = maxf(d, absf(a - b) + 0.01)
	var bend := acos(clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0))
	var knee := PI - acos(clampf((a * a + b * b - d * d) / (2.0 * a * b), -1.0, 1.0))
	return Vector2(rad_to_deg(atan2(ahead, down) + bend), -rad_to_deg(knee))


# ---------- кадр ----------

func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready:
		return
	var people := game.sys("people")
	var focus: Node3D = game.focus()
	if people == null or focus == null:
		return
	FootGraph.ensure()
	for r: Rider in _riders.duplicate():
		_step(r, dt, people, focus)
	_step_waiting(people)
	_spawn_left -= dt
	if _spawn_left <= 0.0:
		_spawn_left = SPAWN_EVERY
		_clean(focus.global_position)
		_spawn(people, focus)


## фигура на сиденье, каждый кадр
func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var k := PersonMesh.TALL / PersonMesh.BASE_HEIGHT * U.STUD
	for r: Rider in _riders:
		if not is_instance_valid(r.bike):
			continue
		if r.afoot:
			_show_afoot(r, cam, _dt)
			continue
		var at := r.bike.seat.get_global_transform_interpolated()
		var basis := at.basis.orthonormalized()
		r.root.global_transform = Transform3D(basis, at.origin - basis.y * 1.5 * k)
		r.root.visible = cam == null or cam.global_position.distance_to(at.origin) <= GONE
		if not r.root.visible:
			continue
		var sk := r.skeleton
		var frame := rider_pose(r.bike.kind, r.bike.stride, sk.scale.y)
		for b in sk.get_bone_count():
			var a: Vector3 = frame.get(sk.get_bone_name(b), Vector3.ZERO)
			sk.set_bone_pose_rotation(b, Quaternion(Basis.from_euler(a * PI / 180.0, EULER_ORDER_XYZ)))


## идёт слева от велосипеда, руки на руле
func _show_afoot(r: Rider, cam: Camera3D, dt: float) -> void:
	var at := r.bike.get_global_transform_interpolated()
	var right := at.basis.x.normalized()
	r.root.global_transform = Transform3D(Basis(Vector3.UP, r.bike.rotation.y), at.origin - right * 0.55)
	r.root.visible = cam == null or cam.global_position.distance_to(at.origin) <= GONE
	if not r.root.visible:
		return
	var speed := r.pace / U.STUD
	r.phase = fmod(r.phase + TAU * speed / Pose.cycle_length(speed) * dt, TAU)
	Pose.apply(r.skeleton, "Walk", speed, r.phase, Time.get_ticks_msec() / 1000.0)
	for side: Array in [["LeftShoulder", 6.0], ["RightShoulder", -18.0]]:
		r.skeleton.set_bone_pose_rotation(r.skeleton.find_bone(side[0]), Quaternion.from_euler(Vector3(deg_to_rad(42.0), 0, deg_to_rad(side[1]))))


## сел обратно
func _remount(r: Rider) -> void:
	r.afoot = false
	r.pace = 0.0
	r.stuck = 0.0
	r.lead_time = 0.0
	r.skeleton.set_bone_pose_position(0, r.skeleton.get_bone_rest(0).origin)


func _step(r: Rider, dt: float, people: Node, focus: Node3D) -> void:
	if not is_instance_valid(r.bike):
		_drop(r)
		return
	if r.bike.rider != r.root: # кто-то снял ездока не через сигналы
		_to_resident(r, r.bike.global_position - r.bike.global_basis.x * 0.9, "Walk")
		return
	var hop: Vector3 = people.rushed(r.bike.global_position, HOP_TIME) if r.child else Vector3.ZERO
	if hop != Vector3.ZERO: # на ребёнка едут: отскакивает вместе с самокатом заранее
		if not r.bike.test_move(r.bike.global_transform, hop * HOP * dt):
			r.bike.global_position += hop * HOP * dt
		r.bike.control(0.0, 0.0)
		return
	if r.child:
		r.bike.lying = false # машина отталкивает, но ребёнка не роняет
	var at := r.bike.global_position
	var away := Vector2(at.x - focus.global_position.x, at.z - focus.global_position.z).length()
	if away > GONE:
		r.bike.queue_free()
		_drop(r)
		return
	var on_foot: bool = focus.has_method("seated") and not focus.seated()
	if r.stage != "":
		_halt(r, dt)
		_talk(r, dt, people, focus)
		return
	if away > STOP_NEAR * 2.0:
		r.halted = 0.0
	if r.child and not r.refused and on_foot and away < STOP_NEAR and r.halted < HALT: # не спросили: едет дальше
		r.halted += dt
		_halt(r, dt)
		return
	if r.ending != "":
		_end(r, dt, people)
	elif r.afoot:
		_lead(r, dt, people)
	else:
		_drive(r, dt, people, focus if on_foot else null)


func _halt(r: Rider, dt: float) -> void:
	r.bike.control(0.0, 0.0)
	r.pace = 0.0
	r.bike.speed = move_toward(r.bike.speed, 0.0, 5.0 * dt)
	r.stuck = 0.0


func _drive(r: Rider, dt: float, people: Node, walker: Node3D) -> void:
	var bike := r.bike
	var to := FootGraph.pos[r.next] - bike.global_position
	to.y = 0.0
	var fwd := -bike.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var err := angle_difference(atan2(-fwd.x, -fwd.z), atan2(-to.x, -to.z))
	if to.length() < 2.0 or (to.length() < 3.5 and absf(err) > 1.5):
		_reach(r, people)
		return
	var link := FootGraph.link_between(r.node, r.next)
	if not r.crossing and FootGraph.is_crossing(link):
		if not _may_cross(r, link, people):
			_halt(r, dt) # stuck не копится: ждёт, а не объезжает
			return
		r.crossing = true
	var steer := clampf(-err * 1.8, -1.0, 1.0)
	# люди впереди: объезжаем, вплотную тормозим
	var close := false
	var ahead_of: Array = people.near(bike.global_position, 3.0).filter(func(n) -> bool: return n.seat < 0).map(func(n) -> Vector3: return n.pos)
	if walker:
		ahead_of.append(walker.global_position)
	var side := Vector3(-fwd.z, 0, fwd.x)
	for p: Vector3 in ahead_of:
		var d := p - bike.global_position
		d.y = 0.0
		var ahead := d.dot(fwd)
		var lateral := d.dot(side)
		if ahead > 0.0 and ahead < 3.0 and absf(lateral) < 0.9:
			steer = clampf(steer + (-0.8 if lateral > 0.0 else 0.8), -1.0, 1.0)
			close = close or ahead < 1.3
	var want := r.kmh * (0.5 if absf(err) > 1.2 else 1.0)
	bike.control(0.0 if close else want / Bike.CFG[bike.kind].top, steer)
	if close:
		bike.speed = move_toward(bike.speed, 0.0, 6.0 * dt)
	# встал: слезает и ведёт в обход, назад не едет
	r.stuck = r.stuck + dt if absf(bike.speed) < 0.3 else 0.0
	if r.stuck > STUCK:
		r.leads += 1
		if r.leads > LEAD_TRIES:
			r.ending = "lost"
			return
		r.afoot = true
		r.lead = LEAD
		r.lead_time = 0.0
		return
	if absf(bike.speed) < 0.6 and absf(err) > 1.2:
		bike.rotate_y(clampf(err, -2.0 * dt, 2.0 * dt))


## доехал до узла next: следующий из пути; путь кончился: новый круг или приехал
func _reach(r: Rider, people: Node) -> void:
	r.leads = 0
	if r.way.is_empty() and not r.ring.is_empty() and people.hour() >= KID_HOURS[0] and people.hour() < KID_HOURS[1]:
		r.way = r.ring.duplicate()
	if r.way.is_empty() and (not r.plan.is_empty() or not r.ring.is_empty()): # поздно: катанию конец, домой
		r.ending = "park"
		return
	var next: int = r.way.pop_front() if not r.way.is_empty() else _onward(r.next, r.node, r.child)
	if next == 0:
		r.ending = "lost"
		return
	r.node = r.next
	r.next = next
	r.crossing = false


## ведёт велосипед: прямо к узлу, а если там занято, сбоку. Назад не поворачивает
func _lead(r: Rider, dt: float, people: Node) -> void:
	var bike := r.bike
	bike.control(0.0, 0.0)
	bike.speed = 0.0
	r.pace = 0.0
	r.lead_time += dt
	var to := FootGraph.pos[r.next] - bike.global_position
	to.y = 0.0
	if to.length() < 1.2:
		_remount(r)
		_reach(r, people)
		return
	if r.lead <= 0.0:
		_remount(r)
		return
	if r.lead_time > GIVE_UP:
		_remount(r)
		r.ending = "lost"
		return
	var near: Array = people.near(bike.global_position, 2.5).filter(func(n: Variant) -> bool: return n.seat < 0)
	for turn: float in [0.0, 45.0 * r.turn, 90.0 * r.turn, -45.0 * r.turn, -90.0 * r.turn]:
		var go := to.normalized().rotated(Vector3.UP, deg_to_rad(turn))
		var spot := bike.global_position + go * 0.8
		if bike.test_move(bike.global_transform, go * 0.7) or near.any(func(n: Variant) -> bool: return n.pos.distance_to(spot) < 0.7):
			continue
		if turn != 0.0:
			r.turn = signf(turn)
		r.pace = LEAD_SPEED
		r.lead -= LEAD_SPEED * dt
		bike.global_position += go * LEAD_SPEED * dt
		bike.rotation.y = rotate_toward(bike.rotation.y, atan2(-go.x, -go.z), 2.5 * dt)
		return


## приехал: отводит велосипед с дорожки, оставляет и дальше идёт пешком: в дверь или на лавку.
## Застрял: пропадает не на глазах, а на глазах тоже идёт пешком
func _end(r: Rider, dt: float, people: Node) -> void:
	var bike := r.bike
	_halt(r, dt)
	if absf(bike.speed) > 0.2:
		return
	r.end_time += dt
	if r.ending == "lost":
		if not people.watched(bike.global_position):
			bike.queue_free()
			_drop(r)
		elif r.end_time > SEEN_TIME:
			_step_off(r)
		return
	var right := bike.global_basis.x.normalized()
	if r.aside < ASIDE and not bike.test_move(bike.global_transform, right * 0.3):
		r.afoot = true
		r.pace = 0.6
		r.aside += r.pace * dt
		bike.global_position += right * r.pace * dt
		return
	_step_off(r)


func _step_off(r: Rider) -> void:
	var bike := r.bike
	bike.dismount()
	bike.speed = 0.0
	_to_resident(r, bike.global_position - bike.global_basis.x.normalized() * 0.55, "Walk")


## у перехода: по светофору успеть проехать на свой зелёный, без светофора пропустить машину
func _may_cross(r: Rider, link: int, people: Node) -> bool:
	var signals := game.sys("signals")
	var light: Array = FootGraph.light_of.get(link, [])
	if signals and not light.is_empty():
		return signals.walk_left(light[0], light[1]) >= FootGraph.cross_width(link, r.node, r.next) / (r.kmh / 3.6) + 1.0
	return people._walk_allowed("", r.bike.global_position)


## дела и путь к первому из них от узла at: {plan, way: узлы после at}; {} если целиком не проехать
func _trip(at: int, model: int, child: bool, hour: float) -> Dictionary:
	var entry := PersonMesh.data(model)
	var plan := NpcLife.plan("student" if child else entry.role, entry.stat, FootGraph.pos[at], hour, _rng, {least = GOAL[0], most = GOAL[1]})
	if plan.is_empty() or plan[0].goal.kind in NOT_BY_BIKE:
		return {}
	var way := FootGraph.path(at, FootGraph.nearest(plan[0].goal.pos)).slice(1)
	return {plan = plan, way = way} if _rideable(at, way, child) else {}


## круг по дорожкам через узел at: узлы после at, последний сам at; [] если круга нет
func _ring(at: int) -> Array:
	var sides := FootGraph.neighbors(at).duplicate()
	sides.shuffle()
	for a: int in sides.slice(0, TRIES):
		if not _rideable(at, [a], true):
			continue
		var way := FootGraph.path(a, at, FootGraph.link_between(at, a))
		if way.size() < 3 or not _rideable(at, way, true):
			continue
		var length := 0.0
		for i in range(1, way.size()):
			length += FootGraph.pos[way[i - 1]].distance_to(FootGraph.pos[way[i]])
		if length >= RING:
			return way
	return []


## по всем узлам way можно проехать: не узко, у детей без переходов
static func _rideable(at: int, way: Array, child: bool) -> bool:
	var last := at
	for i: int in way:
		if FootGraph.width[i] < WIDE or (child and FootGraph.is_crossing(FootGraph.link_between(last, i))):
			return false
		last = i
	return not way.is_empty()


## следующий узел: широкие связи, не назад и без переходов через дорогу; 0: некуда
static func _onward(at: int, from: int, child: bool) -> int:
	var fit := FootGraph.neighbors(at).filter(func(i: int) -> bool:
		return i != from and FootGraph.width[i] >= WIDE and not FootGraph.is_crossing(FootGraph.link_between(at, i)))
	if not fit.is_empty():
		return fit.pick_random()
	if not child: # взрослый переходит, если иначе только назад
		var cross := FootGraph.neighbors(at).filter(func(i: int) -> bool: return i != from and FootGraph.width[i] >= WIDE)
		if not cross.is_empty():
			return cross.pick_random()
	return 0


# ---------- появление ----------

func _spawn(people: Node, focus: Node3D) -> void:
	var most: Dictionary = MOST.get(Game.quality, MOST.pc)
	var adults := _riders.filter(func(r: Rider) -> bool: return not r.child).size()
	var kids := _riders.size() - adults
	var hour: float = people.hour()
	var daytime: bool = hour >= KID_HOURS[0] and hour < KID_HOURS[1]
	var child: bool = daytime and kids < most.child and (adults >= most.adult or randf() < 0.5)
	if not child and adults >= most.adult:
		return
	var view := {pos = focus.global_position}
	var cam := get_viewport().get_camera_3d()
	if cam:
		view.look = -cam.global_basis.z
	for attempt in 10:
		var angle := randf() * TAU
		var far := randf_range(SPAWN_NEAR, SPAWN_FAR)
		var id := FootGraph.nearest(focus.global_position + Vector3(cos(angle) * far, 0, sin(angle) * far))
		if not id or FootGraph.width[id] < WIDE:
			continue
		var pos := FootGraph.pos[id]
		var d: float = pos.distance_to(focus.global_position)
		if d < SPAWN_NEAR or (d < SEEN_FROM and people.sees(view, pos)):
			continue
		if child and NpcZones.zone_at(pos) not in KID_ZONES:
			continue
		if _riders.any(func(r: Rider) -> bool: return r.bike.global_position.distance_to(pos) < 8.0):
			continue
		var model := _model(KID_ROLES if child else ADULT_ROLES)
		if model == 0 or not NpcLife.ensure():
			return
		var ring := _ring(id) if child and NpcZones.zone_at(pos) in RING_ZONES else []
		var trip := {}
		for i in TRIES:
			if ring.is_empty() and trip.is_empty():
				trip = _trip(id, model, child, hour)
		var way: Array = ring if not ring.is_empty() else trip.get("way", [])
		if way.is_empty(): # поиск пути дорогой: другое место через секунду
			return
		var r := add(child, id, way[0], model)
		if r:
			r.way = way.slice(1)
			r.ring = ring
			r.plan = trip.get("plan", [])
		return


## посадить нового ездока в узле node лицом к next
func add(child: bool, node: int, next: int, model := 0) -> Rider:
	var r := Rider.new()
	r.child = child
	r.model = model if model else _model(KID_ROLES if child else ADULT_ROLES)
	if r.model == 0:
		return null
	r.node = node
	r.next = next
	var female := Sounds.sex(r.model) == "f"
	r.voice = "f1" if female else "m3"
	r.pitch = randf_range(PITCH[0], PITCH[1])
	var speeds: Array = CHILD_KMH if child else ADULT_KMH
	r.kmh = randf_range(speeds[0], speeds[1])
	var kind: String = ["kick", "skate"].pick_random() if child else "bike"
	var number := randi() % 1000
	var color := Colors.of(kind, number)
	r.bike = Bike.create(kind, color)
	r.bike.set_meta("color", color)
	Colors.decorate(r.bike, number)
	add_child(r.bike)
	var to := FootGraph.pos[next] - FootGraph.pos[node]
	r.bike.global_position = FootGraph.pos[node]
	r.bike.rotation.y = atan2(-to.x, -to.z)
	r.bike.reset_physics_interpolation()
	r.root = Node3D.new()
	r.root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	r.skeleton = PersonMesh.build(r.model)
	if child:
		r.size = randf_range(KID_SIZE[0], KID_SIZE[1])
		r.skeleton.scale *= r.size
		r.bike.set_meta("child", true)
	r.root.add_child(r.skeleton)
	add_child(r.root)
	r.bike.mount(r.root)
	r.bike.thrown.connect(_on_thrown.bind(r))
	r.bike.pulled.connect(_on_pulled.bind(r))
	_riders.append(r)
	return r


static func _model(roles: Array) -> int:
	PersonMesh.data(1)
	var fit := range(1, PersonMesh.people.size() + 1).filter(func(i: int) -> bool:
		var d := PersonMesh.data(i)
		return d.role in roles and d.stat != "old")
	return 0 if fit.is_empty() else fit.pick_random()


## убрать фигуру; велик остаётся в мире
func _drop(r: Rider) -> void:
	_riders.erase(r)
	r.root.queue_free()
	if is_instance_valid(r.bike):
		if r.bike.thrown.is_connected(_on_thrown):
			r.bike.thrown.disconnect(_on_thrown)
		if r.bike.pulled.is_connected(_on_pulled):
			r.bike.pulled.disconnect(_on_pulled)


## фигура становится жителем в точке at; номер жителя или 0
func _to_resident(r: Rider, at: Vector3, state: String) -> int:
	_drop(r)
	if is_instance_valid(r.bike):
		r.bike.remove_meta("child")
		_left.append(r.bike)
	var people := game.sys("people")
	var id: int = people.spawn(r.model, at, {ejected = true, yaw = r.bike.rotation.y if is_instance_valid(r.bike) else 0.0,
		role = "child" if r.child else PersonMesh.data(r.model).role, safe = r.child, scale = r.size})
	var brain := game.sys("brain")
	if id and brain and not r.plan.is_empty(): # дальше к той же цели пешком
		brain.set_plan(people.get_npc(id), r.plan)
	if id and state != "Walk":
		people.set_state(id, state)
	return id


## упал. Ребёнка сбить нельзя: он остаётся на ногах и на доске
func _on_thrown(_who: Node, _power: float, r: Rider) -> void:
	if r.child:
		r.bike.lying = false
		r.bike.speed = 0.0
		r.bike.mount(r.root)
		return
	_to_resident(r, r.bike.global_position + r.bike.global_basis.x * 0.6, "Fall")


## игрок стащил взрослого (enter.gd)
func _on_pulled(_who: Node, at: Vector3, r: Rider) -> void:
	var bike := r.bike
	bike.set_meta("victim", _to_resident(r, at, "Walk"))


# ---------- «Можно прокатиться?» ----------

## для enter.gd: подсказка у ребёнка
func ask(pos: Vector3) -> Dictionary:
	var focus: Node3D = game.focus() if game else null
	if focus == null or not focus.has_method("seated") or focus.seated():
		return {}
	var best := {}
	for r: Rider in _riders:
		if not r.child or r.refused or r.stage != "" or not is_instance_valid(r.bike):
			continue
		var d := pos.distance_to(r.bike.global_position)
		if d <= ASK_NEAR and (best.is_empty() or d < best.dist):
			best = {dist = d, at = r.bike.global_position, call = _start_ask.bind(r), text = "%s: %s" % [Words.t("Попросить прокатиться"), Words.t(Bike.NAMES[r.bike.kind])]}
	return best


func _start_ask(r: Rider) -> void:
	var lines: Array = data.get("hero", [])
	r.stage = "ask"
	r.wait = 0.4
	if not lines.is_empty():
		var n := randi_range(1, lines.size())
		r.wait += _say("player", "player_%d" % n, lines[n - 1], game.focus().global_position, 1.0)
	if r.answer == "": # один из десяти не даёт, один из пяти сначала боится за самокат
		var roll := randi() % 10
		r.answer = "no" if roll == 0 else ("careful" if roll <= 2 else "give")


func _talk(r: Rider, dt: float, people: Node, focus: Node3D) -> void:
	r.wait -= dt
	if r.wait > 0.0:
		return
	if r.stage == "ask":
		r.stage = "answer"
		r.wait = _child_says(r.answer, r.voice, r.pitch, r.bike.global_position)
		return
	r.stage = ""
	if r.answer == "no":
		r.refused = true
		return
	_give(r, people, focus)


## слез, отошёл на шаг и машет
func _give(r: Rider, people: Node, focus: Node3D) -> void:
	var bike := r.bike
	var right := bike.global_basis.x
	var at := bike.global_position + right * 0.6
	r.bike.dismount()
	bike.speed = 0.0
	var id := _to_resident(r, at, "Walk")
	_left.erase(bike) # пока он ждёт, самокат не убираем
	if id == 0:
		_left.append(bike)
		return
	var n: Variant = people.get_npc(id)
	n.keep = true
	var brain := game.sys("brain")
	if brain:
		brain.hold(id)
	people.face(id, focus.global_position)
	people.play(id, "wave")
	_waiting.append({id = id, bike = bike, until = people.now() + WATCH, voice = r.voice, pitch = r.pitch, happy = false, taken = false})


func _step_waiting(people: Node) -> void:
	for w: Dictionary in _waiting.duplicate():
		var n: Variant = people.get_npc(w.id)
		var there := is_instance_valid(w.bike)
		if there and w.bike.rider != null:
			w.taken = true
		elif there and n != null and w.taken and not w.happy and absf(w.bike.speed) < 1.0 and w.bike.global_position.distance_to(n.pos) <= BACK_NEAR:
			w.happy = true
			w.bike.remove_meta("mine")
			people.face(w.id, w.bike.global_position)
			people.play(w.id, "wave")
			_child_says("happy", w.voice, w.pitch, n.pos)
		if n == null or people.now() >= w.until:
			_waiting.erase(w)
			if there:
				_left.append(w.bike)
			if n != null: # уходит гулять дальше
				n.keep = false
				n.anim = ""
				var brain := game.sys("brain")
				if brain:
					brain.release(w.id)


## брошенные велики вдали убираем; «свой» оставляем
func _clean(from: Vector3) -> void:
	for i in range(_left.size() - 1, -1, -1):
		var b: Variant = _left[i]
		if not is_instance_valid(b) or b.has_meta("mine") or b.has_meta("keep"):
			_left.remove_at(i)
		elif b.rider == null and b.global_position.distance_to(from) > GONE:
			b.queue_free()
			_left.remove_at(i)
	var people := game.sys("people")
	for b: Bike in _left.duplicate(): # старые первыми
		if _left.size() <= PARKED:
			break
		if b.rider == null and b.global_position.distance_to(from) > SPAWN_NEAR and not people.watched(b.global_position):
			b.queue_free()
			_left.erase(b)


# ---------- голос и подпись ----------

## нечётные номера писались для мальчика, чётные для девочки
func _child_says(what: String, voice: String, pitch: float, pos: Vector3) -> float:
	var lines: Array = data.get("child", [])
	var span: Array = SAYS[what]
	var parity := 0 if voice == "f1" else 1
	var fit := range(span[0], span[1] + 1).filter(func(i: int) -> bool: return i % 2 == parity and i <= lines.size())
	if fit.is_empty():
		return 0.0
	var n: int = fit.pick_random()
	var other := "m3" if voice == "f1" else "f1"
	var file := "%s_%d" % [voice, n]
	if not ResourceLoader.exists("res://assets/sounds/kid/%s.ogg" % file):
		file = "%s_%d" % [other, n]
	return _say(Words.t("Девочка" if voice == "f1" else "Мальчик"), file, lines[n - 1], pos, pitch)


## line: [uz, ru]; возвращает, сколько секунд звучит
func _say(who: String, file: String, line: Array, pos: Vector3, pitch: float) -> float:
	var text: String = line[0] if Words.uz else line[1]
	var sec := Hud.say_time(text)
	var hud := game.sys("hud")
	if hud:
		hud.say(who, text, sec)
	var sounds := game.sys("sounds")
	if sounds:
		sounds.play("kid/" + file, pos + Vector3.UP * 1.2, 0.9, &"Voice", pitch)
	return sec
