class_name TrafficCore
extends RefCounted
## Ядро трафика (порт RoadGraphTraffic): полоса, дистанция, перекрёсток, светофор, помеха, паника.
## Без физики и узлов. Всё в studs. obstacles = [{pos, r, vel?, mine?}]: vel только у машин, mine у помехи игрока.
## signals: служба светофоров (signals.gd). Без неё (тесты) старый общий цикл по узлам дорог.

const G := preload("res://scripts/cars/road_graph.gd")
const M := 1.0 / 0.28
const LEN := 16.0
const SPEEDS := [20.0 / 3.6 * M, 40.0 / 3.6 * M, 60.0 / 3.6 * M]
const ACCEL := 14.0
const BRAKE := 40.0
const COMFORT := 24.0 ## обычное торможение: начинают заранее, BRAKE только на крайний случай
const JERK := 70.0 ## studs/с³: как быстро нарастает разгон и торможение
const WALL_COST := 600.0 ## studs к цене пути по связи со стеной
const NARROW_CHANCE := 0.02 ## во сколько раз реже сворачивают с дороги в узкую улицу
const BODY := 7.0 ## studs: ширина кузова с зазором, на полосе у́же прижимаемся к краю
const SIDE_RIGHT := 2.5 ## насколько можно прижаться вправо, объезжая помеху
const SIDE_SLOPE := 0.35 ## сдвиг вбок на 1 studs пути
const SIDE_SPEED := 25.0 / 3.6 * M ## скорость объезда
const SIDE_RATE := 1.2 * M ## вбок не быстрее, studs/с
const SIDE_ACC := 2.0 * M ## разгон вбок: сдвиг плавно начинается и плавно кончается
const SIDE_WAIT := 1.5 ## с: чаще сторону не меняет
const SIDE_BACK := 30.0 ## studs: столько проедет, пока возвращается в полосу
const NOSE := 0.14 ## рад (8°): больше нос вбок не поворачивает
const STAND := 16.0 ## studs: за столько встаёт перед помехой. Ближе вбок уже не вывернуть
const MEET := 4.0 ## с до встречи со встречным: раньше не реагирует
const MEET_STOP := 1.5 ## с: разъехаться негде и осталось меньше, тормозит совсем
const MEET_EASY := 0.9 ## доля своей скорости, пока обходит встречного
const MEET_TIGHT := 0.6 ## то же, если разъедутся впритирку
const MEET_SPARE := 0.6 * M ## зазор между кузовами, меньше которого впритирку
const MEET_RATE := 2.2 * M ## вбок от встречного не быстрее, studs/с
const MEET_ACC := 4.0 * M ## разгон вбок от встречного
const MEET_EDGE := 1.5 ## studs: встречный правее середины нашей полосы на столько: прижиматься к нему нельзя, обходим слева
const BODIES := 6.9 ## studs между серединами кузовов: ближе заденут бортами
const PASS_SLOW := 10.0 / 3.6 * M ## кто едет быстрее, того не объезжаем, а едем за ним
const LET_PASS := 20.0 / 3.6 * M ## скорость, когда навстречу по нашей полосе кто-то объезжает помеху
const LANE_WAIT := 2.0 ## с: не объехать, пробует соседнюю попутную полосу
const IMPATIENT := 6.0 ## с: потом хватает окна без запаса, встречные притормозят
const TURN_WAIT := 15.0 ## с: и только потом разворот
const HELD_WAIT := 4.0 ## с: столько простояла служебная на месте, и поток её объезжает
const PARK_WAIT := 6.0 ## с: столько машина потока стоит у помехи, и сама стала помехой
const PARK_NEAR := 500.0 ## studs: дальше стоящих не смотрим
const WINK := 0.6 ## с: мигает поворотником, прежде чем уйти вбок
const WINK_FROM := 3.0 ## studs: сдвиг меньше этого без поворотника
const SHUT_LONG := 30.0 ## studs вдоль дороги: полосы закрыты одной аварией
const CRASH_SEE := 25.0 * M ## у аварии ближе этого сбавляют
const CRASH_WIDE := 12.0 * M
const CRASH_SPEED := 30.0 / 3.6 * M
const WAIT_PERSON := 2.0 ## с: перед стоящим человеком ждём, потом объезжаем
const STUCK := 5.0 ## с: столько стоит у закрытого пути, потом сигналит
const HOPELESS := 25.0 ## с: стоит у помехи и не выбралась; вне кадра такую убираем
const TURN_BACK := 6.0 ## studs: насколько дуга разворота выносит вперёд
const END_ROOM := 11.0 ## studs: в тупике полоса кончается раньше, чтобы разворот не уходил за асфальт
const JOIN_LOOK := 0.85 ## косинус: круче к полосе в поток не возвращается, сначала выровняется
const JOIN_SIDE := 5.0 ## studs: дальше от середины полосы тоже
const GIVE := 3.0 ## с: столько после гудка едет прижавшись
const HURRY := 1.3 ## во столько раз быстрее после гудка
const BACK_UP := 6.0 ## studs/с: сдаёт назад, если встала вплотную
const TURN_SPEED := 22.0 / 3.6 * M
const MIN_GAP := 8.0 ## просвет между бамперами: MIN_GAP + скорость × HEADWAY
const HEADWAY := 1.0
const LOOK := 160.0 ## на сколько вперёд строить маршрут
const CYCLE := [[18.0, "NS"], [3.0, "NSy"], [18.0, "EW"], [3.0, "EWy"], [8.0, "ped"]]
const PERIOD := 50.0
const LINE_ROOM := 1.0 * M ## без светофора: бампер встаёт за столько до поперечной дороги
const ZEBRA_DEEP := 4.0 * M ## зебра вдоль движения
const ZEBRA_STOP := 1.0 * M ## бампером за столько до зебры
const ZEBRA_NEAR := 1.5 * M ## пешеход ближе этого уже переходит
const ZEBRA_WAIT := 8.0 ## с: дольше не ждём
const SQUEEZE := 8.0 / 3.6 * M ## скорость, когда протискивается мимо того, в кого упёрся
const BLIND := 200.0 * M ## тупик без ответвлений ближе этого: туда почти не сворачивают

static var _blind := {} ## связь * 2 + (dir > 0) -> ведёт ли в близкий тупик


class Turn:
	var p0: Vector3
	var p1: Vector3
	var p2: Vector3
	var len := 0.1
	var slow := true ## прямо сквозь место без перекрёстка скорость не сбрасываем


class Lane:
	var link := 0
	var dir := 1
	var i := 1
	func _init(l: int, d: int, n: int) -> void:
		link = l
		dir = d
		i = n


class Step:
	var lane: Lane
	var turn: Turn
	var straight := true
	var side := 0
	var granted := false


class Rec:
	var id := 0
	var model := "sedan"
	var lane: Lane
	var s := 0.0 ## вдоль полосы; < 0 = ещё на повороте
	var turn: Turn
	var turn_end := 0.0 ## где на полосе кончается дуга: 0 после перекрёстка, дальше при смене полосы и развороте
	var jam := false ## путь закрыт: стоит у помехи или в хвосте за такой
	var from := 0 ## с какой полосы въехал
	var ahead: Array[Step] = []
	var speed := 0.0
	var acc := 0.0
	var shift := 0.0 ## сдвиг вправо от середины полосы
	var side := 0.0 ## к какому сдвигу едет
	var slide := 0.0 ## скорость вбок, studs/с
	var nose := 0.0 ## рад: насколько нос повёрнут в сторону сдвига
	var keep := 0.0 ## с: ещё держит выбранную сторону
	var side_wait := 0.0 ## с: ещё нельзя менять сторону
	var dodge := false ## обходит встречного или возвращается после него: сдвиг быстрее, скорость держит
	var brake := 0.0 ## с: ещё стоит перед встречным, с которым не разъехаться
	var alarm := false ## в этот шаг впереди лобовой удар: traffic.gd сигналит
	var wink := 0 ## поворотник: -1 влево, 1 вправо
	var wink_t := 0.0 ## с: ещё мигает, вбок пока рано
	var block := {} ## помеха на пути: {pos, r, car, mine, waited, id}; id: машина потока, иначе 0. Задняя машина берёт её у передней
	var backed := 0.0 ## сколько уже сдала назад
	var state := "Cruise" ## Cruise Follow Light Yield Blocked Panic Gone
	var reason := ""
	var stopped := 0.0
	var yielding := 0.0 ## сколько стоит НЕ из-за красного
	var pass_id := 0 ## мимо кого разрешено протиснуться
	var foe := 0 ## в кого упёрся
	var behind := 0 ## за кем стоит вплотную
	var light_at := -1000.0 ## когда в голове очереди был красный
	var blocked := 0.0
	var panic := 0.0
	var siren := false
	var give := 0.0 ## с: ещё прижимается вправо, уступает
	var rush := false ## уступает гудку: прибавляет. Иначе сирене: сбавляет
	var hold := false
	var horn := false
	var held := {} ## занятые перекрёстки
	var plan: Array = [] ## Lane: маршрут к вызову
	var extra := 0.0 ## насколько кузов длиннее LEN спереди: грузовик и фургон встают раньше
	var zwait := 0.0 ## сколько уже стоит у зебры
	var cap := INF ## своя наибольшая скорость, studs/с (скутер)
	var calm := false ## не разворачивается из затора и сам не исчезает (скутер)
	var pos: Vector3
	var look: Vector3


var rnd := RandomNumberGenerator.new()
var random: Callable = func() -> float: return rnd.randf()
var can_vanish: Callable = func(_c: Rec) -> bool: return true ## застрявшую можно убрать (не в кадре)
var cars := {} ## id -> Rec
var next_id := 0
var gone := 0
var _keys := {} ## ключ полосы -> Array[Rec]
var _held := {} ## перекрёсток -> {id: {from, lane, angle, straight, heading}}
var _coming := {}
var _spans := {}
var _cluster := {} ## узел -> общий перекрёсток
var signals: Object = null ## way_light и way_stop; ставить через use_signals
var zebras: Array = [] ## без светофора: {pos, axis, half} в studs
var _lane_zebras := {} ## ключ полосы -> [[s на полосе, зебра]]
var shut := {} ## связь -> где на ней авария закрыла все полосы: туда не сворачивают
var crashes: Array = [] ## места аварий, studs: рядом сбавляют. Ставит traffic.gd
var _parked := {} ## id -> true: стоит не из-за света и очереди, её объезжают (на весь шаг)
var _parked_obs: Array = [] ## они же помехами, с полем id
# на время шага одной машины
var _all: Array = [] ## все помехи, кроме неё самой
var _aside: Array[Rec] = [] ## кто сейчас на встречной, объезжает (на весь шаг)
var _oncoming: Array = [] ## помехи, которые едут навстречу
var _hit := {} ## что нашёл последний _obstacle_gap
var _lead: Array = [INF, 0.0, null]
var _racing := false ## объезжаемый разогнался рядом с нами


# ---- светофоры: общий цикл ----
static func phase_now(t: float) -> Array:
	var x := fposmod(t, PERIOD)
	for c: Array in CYCLE:
		if x < c[0]:
			return [c[1], c[0] - x]
		x -= c[0]
	return ["ped", 0.0]


static func light(phase: String, t: float) -> String:
	var now: String = phase_now(t)[0]
	if now == phase:
		return "green"
	return "yellow" if now == phase + "y" else "red"


## сколько секунд ещё идти пешеходам, 0 = нельзя
static func walk(t: float) -> float:
	var p := phase_now(t)
	return p[1] if p[0] == "ped" else 0.0


func _init() -> void:
	# перекрёстки, соединённые короткими перемычками, занимаются как один
	var parent := {}
	var find := func(i: int) -> int:
		while parent.has(i) and parent[i] != i:
			i = parent[i]
		return i
	for n in range(1, G.nodes.size()):
		var links: Array = G.nodes[n].links
		var junction := links.size() != 2
		if not junction:
			var a: Dictionary = G.links[links[0]]
			var b: Dictionary = G.links[links[1]]
			junction = a.fwd + a.back != b.fwd + b.back
		if junction:
			parent[n] = n
	for id in range(1, G.links.size()):
		var l: Dictionary = G.links[id]
		if l.len < 45.0 and parent.has(l.a) and parent.has(l.b):
			var a: int = find.call(l.a)
			var b: int = find.call(l.b)
			if a != b:
				parent[a] = b
	for n: int in parent:
		_cluster[n] = find.call(n)


static func _key(l: Lane) -> int:
	return l.link * 32 + l.i * 2 + (1 if l.dir > 0 else 0)


static func _ends(l: Lane) -> Array:
	var link: Dictionary = G.links[l.link]
	return [link.a, link.b] if l.dir > 0 else [link.b, link.a]


## по полосе в эту сторону уехать некуда: выходов нет и назад дороги нет (односторонний тупик)
static func dead_end(link: int, dir: int) -> bool:
	if G.lane_count(link, dir) < 1 or G.lane_count(link, -dir) > 0:
		return false
	var l: Dictionary = G.links[link]
	return G.open_exits(l.b if dir > 0 else l.a, link).is_empty()


## дорога по связи в эту сторону без ответвлений кончается тупиком ближе BLIND
static func blind_end(link: int, dir: int) -> bool:
	var key := link * 2 + (1 if dir > 0 else 0)
	if _blind.has(key):
		return _blind[key]
	var id := link
	var node: int = G.links[link].b if dir > 0 else G.links[link].a
	var gone_: float = G.links[link].len
	var found := false
	while gone_ < BLIND:
		var links: Array = G.nodes[node].links
		if links.size() != 2:
			found = links.size() < 2
			break
		id = links[1] if links[0] == id else links[0]
		var l: Dictionary = G.links[id]
		node = l.b if l.a == node else l.a
		gone_ += maxf(l.len, 0.1)
	_blind[key] = found
	return found


## отступ стоп-линии от узла
static func _setback(node: int, link: int) -> float:
	var n: Dictionary = G.nodes[node]
	if G.open_exits(node, link).is_empty(): # тупик: здесь только разворот
		return minf(END_ROOM, G.links[link].len * 0.45)
	if n.links.size() < 3:
		return 0.0
	var half := 0.0
	for id: int in n.links:
		if id != link:
			var l: Dictionary = G.links[id]
			half = maxf(half, (l.fwd + l.back) * l.w / 2.0 + l.median / 2.0)
	return minf(half + 3.0, G.links[link].len * 0.45)


func use_signals(service: Object) -> void:
	signals = service
	_spans.clear()
	_lane_zebras.clear()
	zebras = []
	var list: Variant = service.get("zebras")
	for z: Array in (list if list else []): # [x, z, yaw, ширина, номер перекрёстка]; со светофором не наши
		if int(z[4]) == 0:
			zebras.append({pos = Vector3(z[0], 0.0, z[1]) * M, axis = Vector3(-sin(z[2]), 0.0, -cos(z[2])), half = z[3] * M / 2.0})


## [начало, длина] полосы без перекрёстков
func _span(l: Lane) -> Array:
	var k := l.link * 2 + (1 if l.dir > 0 else 0)
	var v: Array = _spans.get(k, [])
	if v.is_empty():
		var e := _ends(l)
		var full: float = G.links[l.link].len
		var a := _setback(e[0], l.link)
		var b := _setback(e[1], l.link)
		if signals: # в конце полосы стоит середина машины: бампер за линией
			var line: float = signals.way_stop(l.link, l.dir) * M
			if line > 0.0:
				b = minf(line + LEN / 2.0, full - 1.0)
				a = minf(a, maxf(0.0, full - b - 1.0))
			elif G.nodes[e[1]].links.size() >= 3:
				b = minf(b - 3.0 + LINE_ROOM + LEN / 2.0, full * 0.45)
		v = [a, maxf(1.0, full - a - b)]
		_spans[k] = v
	return v


func _lane_pos(l: Lane, s: float) -> Array:
	var link: Dictionary = G.links[l.link]
	var p: Array = G.lane_point(l.link, l.i * l.dir, (_span(l)[0] + s) / link.len)
	if link.w < BODY and link.fwd > 0 and link.back > 0: # встречные должны разойтись
		p[0] += _right(p[1]) * ((BODY - link.w) / 2.0)
	return p


static func _right(look_: Vector3) -> Vector3:
	return Vector3(-look_.z, 0, look_.x)


## двор или узкая улица; проспект; остальное обычная дорога
static func narrow(id: int) -> bool:
	var l: Dictionary = G.links[id]
	return maxi(l.fwd, l.back) < 2 and l.speed == 0


static func avenue(id: int) -> bool:
	var l: Dictionary = G.links[id]
	return maxi(l.fwd, l.back) >= 2


func _busy_narrow(id: int) -> bool:
	return cars.values().any(func(o: Rec) -> bool: return o.lane.link == id)


static func _bezier(t: Turn, u: float) -> Array:
	var v := 1.0 - u
	var p := t.p0 * (v * v) + t.p1 * (2.0 * v * u) + t.p2 * (u * u)
	var d := (t.p1 - t.p0) * (2.0 * v) + (t.p2 - t.p1) * (2.0 * u)
	return [p, d.normalized() if d.length() > 1e-3 else (t.p2 - t.p0).normalized()]


func _make_turn(a: Lane, b: Lane) -> Turn:
	var from := _lane_pos(a, _span(a)[1])
	var to := _lane_pos(b, 0.0)
	var t := Turn.new()
	t.p0 = from[0]
	t.p2 = to[0]
	var u0: Vector3 = from[1]
	var u2: Vector3 = to[1]
	var cross := u0.x * u2.z - u0.z * u2.x
	t.p1 = (t.p0 + t.p2) * 0.5
	if u0.dot(u2) < -0.9:
		t.p1 += u0 * 14.0 # разворот
	elif absf(cross) > 0.2:
		var d := t.p2 - t.p0
		var k := (d.x * u2.z - d.z * u2.x) / cross
		if k > 0.0 and k < 140.0: # от дальней стоп-линии угол поворота тоже дальше
			t.p1 = t.p0 + u0 * k
	var length := 0.0
	var last := t.p0
	for i in range(1, 9):
		var p: Vector3 = _bezier(t, i / 8.0)[0]
		length += p.distance_to(last)
		last = p
	t.len = maxf(length, 0.1)
	t.slow = G.nodes[_ends(a)[1]].links.size() >= 3 or u0.dot(u2) < 0.95
	return t


## куда дальше после полосы l
func _choose(l: Lane, forced: Lane) -> Step:
	var to: int = _ends(l)[1]
	var u: Vector3 = G.lane_point(l.link, l.i * l.dir, 1.0)[1]
	var exits: Array = G.open_exits(to, l.link)
	if forced and G.walled.has(forced.link): # маршрут ведёт к цели у стены
		exits = G.exits(to, l.link).filter(func(e: Dictionary) -> bool: return not G.walled.has(e.link) or e.link == forced.link)
	if exits.is_empty():
		exits = [{link = l.link, dir = -l.dir}]
	var opts := []
	var total := 0.0
	for e: Dictionary in exits:
		var v: Vector3 = G.lane_point(e.link, e.dir, 0.0)[1]
		var cross := u.x * v.z - u.z * v.x # > 0 направо
		var side := 0 if u.dot(v) > 0.7 else (1 if cross > 0 else -1)
		var w := 60.0 if side == 0 else (25.0 if side == 1 else 15.0)
		var link: Dictionary = G.links[e.link]
		if link.w < 6.0:
			w *= 0.1 # узко: объезжать стороной
		if (int(link.flags) >> 4) & 1 == 1:
			w *= 0.02 # на полосе дом или разделитель: только если другого пути нет
		if narrow(e.link) and not narrow(l.link): # поток держится больших дорог
			w *= NARROW_CHANCE * (0.01 if _busy_narrow(e.link) else 1.0)
		if shut.has(e.link): # там авария поперёк всей улицы
			w *= 0.001
		if blind_end(e.link, e.dir): # хвост из тупика запирает перекрёсток
			w *= 0.001
		if forced and forced.link == e.link and forced.dir == e.dir:
			opts = [[e, side, 1.0]]
			total = 1.0
			break
		opts.append([e, side, w])
		total += w
	var pick: Array = opts[-1]
	var x: float = random.call() * total
	for o: Array in opts:
		x -= o[2]
		if x <= 0.0:
			pick = o
			break
	var exit: Dictionary = pick[0]
	var side_: int = pick[1]
	var n: int = G.lane_count(exit.link, exit.dir)
	var i := n if side_ == 1 else (1 if side_ == -1 else mini(l.i, n))
	var st := Step.new()
	st.lane = Lane.new(exit.link, exit.dir, i)
	st.turn = _make_turn(l, st.lane)
	st.straight = side_ == 0
	st.side = side_
	return st


func _extend(c: Rec) -> void:
	var total := 0.0
	for st in c.ahead:
		total += _span(st.lane)[1]
	while total < LOOK or c.ahead.size() < 2:
		var last: Lane = c.ahead[-1].lane if not c.ahead.is_empty() else c.lane
		var forced: Lane = null
		for k in c.plan.size() - 1:
			if c.plan[k].link == last.link and c.plan[k].dir == last.dir:
				forced = c.plan[k + 1]
				break
		var st := _choose(last, forced)
		c.ahead.append(st)
		total += _span(st.lane)[1]


func _register(c: Rec) -> void:
	_keys.get_or_add(_key(c.lane), []).append(c)


func _unregister(c: Rec) -> void:
	if _keys.has(_key(c.lane)):
		_keys[_key(c.lane)].erase(c)


## едет по дуге: перекрёсток, смена полосы, разворот
static func _turning(c: Rec) -> bool:
	return c.turn != null and c.s < c.turn_end


func _place(c: Rec) -> void:
	var p: Array = _bezier(c.turn, clampf(1.0 + (c.s - c.turn_end) / c.turn.len, 0.0, 1.0)) if _turning(c) else _lane_pos(c.lane, c.s)
	c.pos = p[0] + _right(p[1]) * c.shift
	c.look = _face(p[1], c.nose)


## направление с носом, повёрнутым вправо на nose рад
static func _face(look: Vector3, nose: float) -> Vector3:
	return (look * cos(nose) + _right(look) * sin(nose)).normalized()


## настоящая скорость: вдоль полосы и вбок. c.look показывает только, куда смотрит нос
static func velocity(c: Rec) -> Vector3:
	var way := _face(c.look, -c.nose)
	return way * c.speed + _right(way) * c.slide


static func _side_rate(c: Rec) -> float:
	return MEET_RATE if c.dodge else SIDE_RATE


## [сдвиг, скорость вбок] через dt, если проедет move: без рывка в начале и в конце
static func _drift(c: Rec, move: float, dt: float) -> Array:
	var acc := MEET_ACC if c.dodge else SIDE_ACC
	var top := minf(_side_rate(c), move / dt * SIDE_SLOPE)
	var left := c.side - c.shift
	var want := signf(left) * minf(top, minf(sqrt(1.3 * acc * absf(left)), absf(left) * 2.5))
	var slide := clampf(move_toward(c.slide, want, acc * dt), -top, top)
	if absf(left) <= absf(slide) * dt + 0.02 and slide * left >= 0.0:
		return [c.side, 0.0]
	return [c.shift + slide * dt, slide]


## null, если на этом месте уже кто-то есть
func add(link: int, dir: int, s: float, model := "sedan", lane := 1) -> Rec:
	var n: int = G.lane_count(link, dir)
	if n < 1:
		return null
	var l := Lane.new(link, dir, clampi(lane, 1, n))
	s = clampf(s, 0.0, _span(l)[1])
	var p := _lane_pos(l, s)
	for o: Rec in cars.values():
		if o.pos.distance_to(p[0]) < LEN + MIN_GAP:
			return null
	next_id += 1
	var c := Rec.new()
	c.id = next_id
	c.model = model
	c.lane = l
	c.s = s
	c.pos = p[0]
	c.look = p[1]
	cars[c.id] = c
	_register(c)
	_extend(c)
	return c


## машина с дороги возвращается в поток там, где стоит: на ближнюю полосу своего направления.
## null: стоит поперёк, далеко от полосы, на перекрёстке или вплотную к другой
func join(id: int, pos: Vector3, look: Vector3, model: String) -> Rec:
	var found: Dictionary = G.nearest_link(pos)
	if found.is_empty() or cars.has(id):
		return null
	var best: Lane = null
	var shift := 0.0
	for dir: int in [1, -1]:
		for i in range(1, G.lane_count(found.link, dir) + 1):
			var l := Lane.new(found.link, dir, i)
			var p := _lane_pos(l, 0.0)
			var side: float = (pos - p[0]).dot(_right(p[1]))
			if (p[1] as Vector3).dot(look) > JOIN_LOOK and absf(side) < JOIN_SIDE and (best == null or absf(side) < absf(shift)):
				best = l
				shift = side
	if best == null:
		return null
	var from := _lane_pos(best, 0.0)
	var s: float = (pos - from[0]).dot(from[1])
	if s < 0.0 or s > _span(best)[1]:
		return null
	for o: Rec in cars.values():
		if overlaps(pos, look, o.pos, o.look):
			return null
	var c := Rec.new()
	c.id = id
	c.model = model
	c.lane = best
	c.s = s
	c.shift = shift
	c.side = shift
	cars[id] = c
	_register(c)
	_extend(c)
	_place(c)
	return c


func _release(c: Rec, cluster: int) -> void:
	c.held.erase(cluster)
	if _held.has(cluster):
		_held[cluster].erase(c.id)


func remove(id: int) -> void:
	var c: Rec = cars.get(id)
	if c == null:
		return
	for cl: int in c.held.keys():
		_release(c, cl)
	for st in c.ahead:
		if st.granted:
			_coming[_key(st.lane)] -= 1
	_unregister(c)
	cars.erase(id)


## кто впереди по маршруту: [просвет между бамперами, скорость, кто]
func _leader(c: Rec) -> Array:
	var best := INF
	var bv := 0.0
	var br: Rec = null
	var mine := _key(c.lane)
	var len_: float = _span(c.lane)[1]
	for o: Rec in _keys.get(mine, []):
		if o != c and not _parked.has(o.id) and (o.s > c.s or (o.s == c.s and o.id < c.id)):
			if c.shift < -3.0 and o.shift - c.shift > BODIES: # мы уже сбоку от неё, на встречной
				continue
			var gap := o.s - c.s - LEN
			if gap < best:
				best = gap
				bv = o.speed
				br = o
	# передний свернул не туда, куда я, но ещё не ушёл с моего места
	for o: Rec in cars.values():
		if o != c and o.s < LEN and o.turn and not _parked.has(o.id):
			var gap := INF
			if o.from == mine:
				gap = len_ - c.s + o.turn.len + o.s - LEN
			elif c.s < 0.0 and o.from == c.from and (o.s > c.s or (o.s == c.s and o.id < c.id)):
				gap = o.s - c.s - LEN
			if gap < best:
				best = gap
				bv = o.speed
				br = o
	if best < INF:
		return [best, bv, br]
	var d := len_ - c.s
	for st in c.ahead:
		if d > LOOK:
			break
		d += st.turn.len
		for o: Rec in _keys.get(_key(st.lane), []):
			if o != c and not _parked.has(o.id) and d + o.s - LEN < best:
				best = d + o.s - LEN
				bv = o.speed
				br = o
		if best < INF:
			break
		d += _span(st.lane)[1]
	return [best, bv, br]


func _zebras_on(l: Lane) -> Array:
	var k := _key(l)
	if not _lane_zebras.has(k):
		var from := _lane_pos(l, 0.0)
		var start: float = _span(l)[0]
		var full: float = G.links[l.link].len
		var out := []
		for z: Dictionary in zebras:
			var d: Vector3 = z.pos - from[0]
			var s: float = d.dot(from[1])
			if s >= -start and s <= full - start and absf(d.dot(_right(from[1]))) < z.half and absf((z.axis as Vector3).dot(from[1])) > 0.9:
				out.append([s, z])
		_lane_zebras[k] = out
	return _lane_zebras[k]


## сколько можно проехать до места остановки у зебры, где переходят с нашей половины; INF: ехать
func _zebra_gap(c: Rec, obstacles: Array) -> float:
	var st := c.ahead[0]
	var best := INF
	# [полоса, сколько до её начала]
	for part: Array in [[c.lane, -c.s], [st.lane, _span(c.lane)[1] - c.s + st.turn.len]]:
		var l: Lane = part[0]
		for spot: Array in _zebras_on(l):
			var gap: float = part[1] + spot[0] - ZEBRA_DEEP / 2.0 - ZEBRA_STOP - LEN / 2.0 - c.extra
			if gap > -1.0 and gap < best and gap < LOOK and _crossing(l, spot[1], obstacles):
				best = gap
	return maxf(0.0, best) if best < INF else INF


func _crossing(l: Lane, z: Dictionary, obstacles: Array) -> bool:
	var u: Vector3 = _lane_pos(l, 0.0)[1]
	var right := _right(u)
	var two_way: bool = G.links[l.link].fwd > 0 and G.links[l.link].back > 0
	return obstacles.any(func(o: Dictionary) -> bool:
		if o.has("vel"): # это машина
			return false
		var d: Vector3 = o.pos - z.pos
		var across := d.dot(right)
		return absf(d.dot(u)) <= ZEBRA_DEEP / 2.0 + ZEBRA_NEAR and absf(across) <= z.half + ZEBRA_NEAR and (not two_way or across > -M))


func _path_ahead(c: Rec, d: float) -> Array:
	var s := c.s + d
	var len_: float = _span(c.lane)[1]
	if s <= len_:
		if c.turn and s < c.turn_end:
			return _bezier(c.turn, clampf(1.0 + (s - c.turn_end) / c.turn.len, 0.0, 1.0))
		return _lane_pos(c.lane, s)
	s -= len_
	for st in c.ahead:
		if s <= st.turn.len:
			return _bezier(st.turn, s / st.turn.len)
		s -= st.turn.len
		var l: float = _span(st.lane)[1]
		if s <= l:
			return _lane_pos(st.lane, s)
		s -= l
	var last: Lane = c.ahead[-1].lane
	return _lane_pos(last, _span(last)[1])


## докуда смотрит: помеху, у которой встала очередь, видно и стоя
static func _reach(c: Rec) -> float:
	var reach := c.speed * 1.5 + 6.0 * M
	if not c.block.is_empty():
		reach = maxf(reach, minf((c.block.pos - c.pos as Vector3).length() + 2.0 * M, 30.0 * M))
	return reach


## помехи рядом с машиной; едущие навстречу отдельно, в _oncoming. Заодно следит, на месте ли помеха c.block
func _sort_obstacles(c: Rec, obstacles: Array) -> Array:
	_oncoming = []
	var out := []
	var reach := _reach(c) + LEN * 2.0
	var found := 64.0 # помеха могла сдвинуться: ищем не дальше 8 studs
	var at := Vector3.INF
	for o: Dictionary in obstacles:
		var dx: float = o.pos.x - c.pos.x
		var dz: float = o.pos.z - c.pos.z
		if o.has("vel") and o.vel.x * c.look.x + o.vel.z * c.look.z < -M:
			if dx * c.look.x + dz * c.look.z > -LEN * 2.0:
				_oncoming.append(o)
			continue
		var r: float = reach + o.r
		if dx * dx + dz * dz >= r * r:
			continue
		out.append(o)
		if not c.block.is_empty():
			var far := Vector2(o.pos.x - c.block.pos.x, o.pos.z - c.block.pos.z).length_squared()
			if far < found:
				found = far
				at = o.pos
	if not c.block.is_empty():
		if at == Vector3.INF or (at - c.pos).dot(c.look) < -LEN:
			c.block = {}
		else:
			c.block.pos = at
	return out


## сколько до помехи, если ехать к сдвигу side; INF: не мешает. Саму помеху кладёт в _hit.
## margin: запас вбок, когда выбираем объезд; в пути запас не нужен, иначе встал бы на полдороге
func _obstacle_gap(c: Rec, obstacles: Array, side: float, margin := 0.0) -> float:
	_hit = {}
	var reach := _reach(c)
	# сначала отсеять далёкие, точки маршрута считать только ради близких
	var close := []
	for o: Dictionary in obstacles:
		var dx: float = o.pos.x - c.pos.x
		var dz: float = o.pos.z - c.pos.z
		var r: float = reach + LEN + o.r + 4.0
		if dx * dx + dz * dz < r * r:
			close.append(o)
	if close.is_empty():
		return INF
	var d := LEN / 2.0
	while d <= reach + LEN / 2.0:
		var at := _path_ahead(c, d)
		# сюда придёт нос, а середина машины отстаёт: вбок она успеет уйти меньше
		var p: Vector3 = at[0] + _right(at[1]) * move_toward(c.shift, side, (d - 5.0) * SIDE_SLOPE)
		var best := INF
		for o: Dictionary in close:
			var dx: float = o.pos.x - p.x
			var dz: float = o.pos.z - p.z
			var r: float = o.r + 3.2 + margin
			if dx * dx + dz * dz < r * r:
				var gap: float = maxf(0.0, d + dx * at[1].x + dz * at[1].z - LEN / 2.0 - o.r - 2.0)
				if gap < best:
					best = gap
					_hit = o
		if best < INF:
			return best
		d += 4.0
	return INF


## новая цель сдвига; false: сторону только что меняли
static func _aim(c: Rec, side: float) -> bool:
	if is_equal_approx(side, c.side):
		return true
	if c.side_wait > 0.0:
		return false
	c.side = side
	c.side_wait = SIDE_WAIT
	return true


## объезд: наименьший сдвиг, при котором помеха c.block не мешает; NAN: объехать нельзя.
## Влево только в окно между машинами
func _way_round(c: Rec, obstacles: Array) -> float:
	if c.s < 0.0 or _turning(c):
		return NAN
	var link: Dictionary = G.links[c.lane.link]
	var left_lane: bool = c.lane.i > 1 or G.lane_count(c.lane.link, -c.lane.dir) > 0
	var room: float = maxf(link.w, 7.8) if left_lane else 1.5 # на узкой полосе кузову и помехе надо 7,6
	for side: float in [0.0, 1.3, SIDE_RIGHT, -2.0, -4.0, -6.5, -room]:
		if -side > room or _obstacle_gap(c, obstacles, side, 1.0) < INF:
			continue
		if side >= 0.0 or _free_side(c, side):
			return side
	return NAN


## где кончается ряд стоящих машин на нашей полосе, который начинается в block: объезжать придётся весь
func _jam_end(c: Rec, block: float) -> float:
	var right := _right(c.look)
	var list := []
	for o: Dictionary in _all:
		if o.has("vel") and absf(o.vel.dot(c.look)) < PASS_SLOW:
			var d: Vector3 = o.pos - c.pos
			var ahead := d.dot(c.look)
			if ahead > block and absf(d.dot(right) + c.shift) < o.r + 3.3:
				list.append(ahead)
	list.sort()
	for ahead: float in list:
		if ahead - block > LEN * 2.5: # между ними можно вернуться в полосу
			break
		block = ahead
	return block


## стоит на красный за машиной, которая тоже ждёт свет: это очередь, а не помеха
func _at_line(c: Rec) -> bool:
	if signals == null or not c.block.get("car", false) or c.siren or not _light(c.lane) in ["red", "yellow"]:
		return false
	return c.s + _jam_end(c, (c.block.pos - c.pos as Vector3).dot(c.look)) + LEN * 1.5 > _span(c.lane)[1]


## успеваем ли объехать слева: встречная доедет до нас позже, чем мы вернёмся, а за помехой есть куда встать
func _free_side(c: Rec, side: float) -> bool:
	var right := _right(c.look)
	var far := LEN * 2.0 # от нас до места, где помеха уже позади на корпус
	var block := 0.0
	if not c.block.is_empty():
		block = (c.block.pos - c.pos as Vector3).dot(c.look)
		far = _jam_end(c, block) + (LEN if c.block.car else c.block.r) + LEN
	if side < -3.0:
		var front: Rec = _lead[2]
		if front and front.shift > -3.0 and _lead[0] < far and (front.speed < SIDE_SPEED * 0.8 or _lead[0] + LEN < block):
			return false # передний сам ещё ждёт перед помехой или стоит сразу за ней
		if signals and c.s + far > _span(c.lane)[1] and _light(c.lane) in ["red", "yellow"]:
			return false # помеха у самой стоп-линии, а свет не наш: встали бы на встречной
	far += SIDE_BACK
	var time := far / SIDE_SPEED + maxf(0.0, SIDE_SPEED - c.speed) / ACCEL / 2.0 + (1.5 if c.blocked < IMPATIENT else 0.0)
	for o: Rec in cars.values():
		if o == c:
			continue
		var d := o.pos - c.pos
		var ahead := d.dot(c.look)
		if ahead < -LEN * 1.5:
			continue
		var across := absf(d.dot(right) + c.shift - side)
		if o.look.dot(c.look) < -0.3:
			var until := far + LEN / 2.0
			if o.speed > 1.0:
				until += maxf(o.speed, 5.0 * M) * time
			if ahead < until and across < 6.8 + clampf((ahead - 60.0) * 0.05, 0.0, 3.0): # вдали улица может чуть повернуть
				return false
		elif ahead < 110.0 and across < 6.8 and not (ahead > 0.0 and _key(o.lane) == _key(c.lane)): # передний из нашей же очереди объезжает первым
			return false
	for o: Dictionary in _oncoming: # встречная машина игрока
		var d: Vector3 = o.pos - c.pos
		var ahead := d.dot(c.look)
		if ahead > 0.0 and ahead < far + LEN / 2.0 - o.vel.dot(c.look) * time and absf(d.dot(right) + c.shift - side) < 6.8:
			return false
	return true


## своя полоса рядом ещё занята помехой: возвращаться рано
func _lane_busy(c: Rec, obstacles: Array) -> bool:
	var right := _right(c.look)
	_racing = false
	for o: Dictionary in obstacles:
		var d: Vector3 = o.pos - c.pos
		var ahead := d.dot(c.look)
		if ahead > -LEN and ahead < LEN * 1.5 and absf(d.dot(right) + c.shift) < o.r + 3.3:
			_racing = o.has("vel") and o.vel.dot(c.look) > PASS_SLOW
			return true
	if c.shift < -3.0:
		for o: Rec in _keys.get(_key(c.lane), []):
			if o != c and absf(o.s - c.s) < LEN + 2.0 and absf(o.shift) < 4.0:
				_racing = o.speed > PASS_SLOW and o.s > c.s
				return true
	return _obstacle_gap(c, obstacles, 0.0, 1.0) < INF


## насколько прижаться к своему краю перед встречным: в крайней полосе ещё до метра, если она широкая
static func _press(c: Rec) -> float:
	if c.lane.i < G.lane_count(c.lane.link, c.lane.dir):
		return SIDE_RIGHT
	return clampf(G.links[c.lane.link].w / 2.0 - 3.3, SIDE_RIGHT, SIDE_RIGHT + M)


## навстречу по нашей полосе едет машина (_oncoming). 0: не мешает, 1: обходим на ходу, 2: впритирку, сбавить, 3: встать.
## Вправо к краю, а если он сам едет по этому краю, то влево, когда там пусто. Сторону держим до разъезда
func _avoid(c: Rec, obstacles: Array) -> int:
	if _oncoming.is_empty() or c.s < 0.0 or _turning(c):
		return 0
	var time := INF
	var their := 0.0 # где он будет при встрече: сдвиг от середины нашей полосы
	for o: Dictionary in _oncoming:
		var ahead: float = (o.pos - c.pos as Vector3).dot(c.look)
		if ahead < -LEN * 0.7: # кузова уже разошлись
			continue
		var t: float = maxf(0.0, ahead - LEN / 2.0 - o.r) / (c.speed - o.vel.dot(c.look))
		if t > MEET:
			continue
		var p := _path_ahead(c, c.speed * t + LEN / 2.0)
		if o.vel.dot(p[1]) > -M * 0.5: # наша дорога туда уже не ведёт
			continue
		var side: float = (o.pos + o.vel * t - p[0] as Vector3).dot(_right(p[1]))
		if c.dodge and absf(side) < 6.0 * M:
			c.keep = 0.1 # ещё не разъехались
		if ahead > 0.0 and t < time and absf(side - (0.0 if c.dodge else c.side)) < BODIES:
			time = t
			their = side
	if time == INF:
		return 0
	if not c.dodge or c.side == 0.0: # ещё не выбрал сторону или уже возвращался
		var to := _press(c) if their < MEET_EDGE else their - BODIES - MEET_SPARE
		var free := _obstacle_gap(c, obstacles, to) == INF if their < MEET_EDGE else _free_left(c, obstacles, to, time)
		if free and _aim(c, to):
			c.dodge = true
			c.keep = 0.1
	if time < MEET_STOP and absf(their - c.side) < BODIES:
		c.brake = 1.0
		c.alarm = true
	if c.brake > 0.0:
		return 3
	# где будем сами при встрече: полсекунды уходит на разгон вбок
	var at := move_toward(c.shift, c.side, _side_rate(c) * maxf(0.0, time - 0.5))
	return 2 if absf(their - at) < BODIES + MEET_SPARE else 1


## слева есть полоса, и до встречи через time с и возврата на ней никого не будет
func _free_left(c: Rec, obstacles: Array, side: float, time: float) -> bool:
	var link: Dictionary = G.links[c.lane.link]
	if c.lane.i == 1 and (G.lane_count(c.lane.link, -c.lane.dir) < 1 or link.median > 0.0) or -side > maxf(link.w, 7.8):
		return false
	if _obstacle_gap(c, obstacles, side) < INF:
		return false
	var right := _right(c.look)
	var busy := func(pos: Vector3, along: float) -> bool: # along: его скорость по нашему ходу
		var d := pos - c.pos
		var ahead := d.dot(c.look)
		if absf(d.dot(right) + c.shift - side) > 6.8:
			return false
		return ahead > -LEN * 1.5 - maxf(0.0, along - c.speed) * 2.0 and ahead < LEN * 1.5 + maxf(0.0, c.speed - along) * (time + 2.0)
	for o: Rec in cars.values():
		if o != c and busy.call(o.pos, o.speed * o.look.dot(c.look)):
			return false
	return not _oncoming.any(func(o: Dictionary) -> bool: return busy.call(o.pos, o.vel.dot(c.look)))


## навстречу по нашей полосе объезжают помеху: [плавно до, не быстрее]
func _let_pass(c: Rec) -> Array:
	var easy := INF
	var most := INF
	for o: Rec in _aside:
		if o == c or o.look.dot(c.look) > -0.5:
			continue
		var d := o.pos - c.pos
		var ahead := d.dot(c.look)
		if ahead < 0.0 or ahead > 300.0 or absf(d.dot(_right(c.look)) + c.shift) > 6.8 + ahead * 0.03:
			continue
		easy = LET_PASS
		if not o.block.is_empty(): # оставляем ему место вернуться
			var room: float = (o.block.pos - c.pos as Vector3).dot(c.look) - LEN * 2.0 - SIDE_BACK
			if room > 0.0:
				most = minf(most, sqrt(2.0 * COMFORT * room))
	return [easy, most]


static func _compatible(a: Dictionary, b: Dictionary) -> bool:
	if a.from == b.from:
		# с одного подъезда: правая полоса не должна уходить левее левой
		return a.lane == b.lane or (a.lane - b.lane) * (a.angle - b.angle) > 0
	return a.straight and b.straight and (a.heading as Vector3).dot(b.heading) < -0.9


## успевает ли встать перед линией обычным торможением
static func _can_stop(c: Rec, room: float) -> bool:
	return c.speed < 1.0 or c.speed * c.speed / (2.0 * COMFORT) + 1.0 <= room


## свет в конце полосы. Короткая полоса перед перекрёстком тоже слушает: иначе машины едут на красный
func _light(l: Lane) -> String:
	return signals.way_light(l.link, l.dir)


## разрешение было, а свет сменился: пока не въехал и успевает встать, отбираем
func _revoke(c: Rec) -> void:
	var st := c.ahead[0]
	var len_: float = _span(c.lane)[1]
	if not st.granted or c.siren or c.s >= len_:
		return
	var now: String = _light(c.lane)
	if (now != "red" and now != "yellow") or not _can_stop(c, len_ - c.extra - c.s):
		return
	var e := _ends(c.lane)
	var cluster: int = _cluster.get(e[1], 0)
	if cluster != 0 and c.held.has(cluster):
		if _cluster.get(e[0], 0) == cluster:
			return # уже внутри большого перекрёстка: доезжает
		_release(c, cluster)
	st.granted = false
	_coming[_key(st.lane)] -= 1


## следующий подъезд совсем близко за поворотом и там не зелёный: тормозить заранее
func _next_line(c: Rec, d: float) -> float:
	var st := c.ahead[0]
	var room: float = d + st.turn.len + _span(st.lane)[1] - c.extra
	var now: String = _light(st.lane)
	if (now != "red" and now != "yellow") or c.siren:
		return INF
	return sqrt(2.0 * COMFORT * maxf(0.0, room - 0.5))


## можно ли въехать из конца полосы на следующую: "" да, иначе почему нет
func _may_enter(c: Rec, t: float) -> String:
	var st := c.ahead[0]
	var e := _ends(c.lane)
	var cluster: int = _cluster.get(e[1], 0)
	var inside: bool = cluster != 0 and _cluster.get(e[0], 0) == cluster and c.held.has(cluster)
	if not inside and not c.siren and signals:
		var now: String = _light(c.lane)
		var room: float = _span(c.lane)[1] - c.extra - c.s
		if now == "red" or (now == "yellow" and _can_stop(c, room)):
			return "Light"
		if now == "off" and (room > 2.0 or c.stopped < 1.0): # столб сбит: встал на секунду
			return "Yield"
	elif not inside and not c.siren:
		var phase: String = G.phase_at(c.lane.link, c.lane.dir)
		if phase != "" and light(phase, t) != "green":
			# на жёлтый проезжает тот, кто уже не успеет остановиться
			var can: bool = c.speed * c.speed / (2.0 * BRAKE) <= _span(c.lane)[1] - c.s + 1.0
			if light(phase, t) == "red" or can:
				return "Light"
	if cluster == 0 or c.held.has(cluster):
		return ""
	# не выезжать на перекрёсток, если за ним некуда встать
	var k := _key(st.lane)
	var tail := INF
	for o: Rec in _keys.get(k, []):
		if o != c:
			tail = minf(tail, o.s)
	var next_len: float = _span(st.lane)[1]
	var far: int = _ends(st.lane)[1]
	var need: float = (_coming.get(k, 0) + 1) * (LEN + 2.0)
	if c.yielding < 12.0 and _cluster.get(far, 0) != cluster and tail < minf(need, next_len) - LEN / 2.0:
		return "Yield"
	var look: Vector3 = _lane_pos(c.lane, 0.0)[1]
	var out: Vector3 = _lane_pos(st.lane, 0.0)[1]
	var mine := {
		from = _key(Lane.new(c.lane.link, c.lane.dir, 0)),
		lane = c.lane.i,
		angle = atan2(look.x * out.z - look.z * out.x, look.dot(out)), # > 0 направо
		straight = st.straight,
		heading = look,
	}
	for o: Rec in cars.values():
		if o != c and o.yielding > c.yielding + 8.0 and o.yielding < 16.0 and o.reason == "Yield":
			if _cluster.get(_ends(o.lane)[1], 0) == cluster:
				return "Yield"
	var h: Dictionary = _held.get_or_add(cluster, {})
	for id: int in h:
		var holder: Rec = cars.get(id)
		if id != c.id and not _compatible(mine, h[id]) and not (c.yielding > 14.0 and holder and holder.yielding > 10.0):
			return "Yield"
	h[c.id] = mine
	c.held[cluster] = true
	return ""


## наложатся ли кузова (коробки 15 × 6.6)
static func overlaps(pa: Vector3, la: Vector3, pb: Vector3, lb: Vector3) -> bool:
	var d := pb - pa
	if d.x * d.x + d.z * d.z > 290.0:
		return false
	for x: Vector3 in [la, lb, Vector3(-la.z, 0, la.x), Vector3(-lb.z, 0, lb.x)]:
		var ha := 7.5 * absf(la.x * x.x + la.z * x.z) + 3.3 * absf(la.x * x.z - la.z * x.x)
		var hb := 7.5 * absf(lb.x * x.x + lb.z * x.z) + 3.3 * absf(lb.x * x.z - lb.z * x.x)
		if absf(d.x * x.x + d.z * x.z) > ha + hb:
			return false
	return true


## кто помешает проехать move вперёд (наезда не бывает по построению)
func _hit_after(c: Rec, move: float, dt: float) -> Rec:
	var near := []
	for o: Rec in cars.values():
		var dx := o.pos.x - c.pos.x
		var dz := o.pos.z - c.pos.z
		if o.id == c.pass_id or o.pass_id == c.id: # один протискивается мимо другого
			continue
		if o != c and dx * dx + dz * dz < pow(18.0 + move, 2):
			near.append(o)
	if near.is_empty():
		return null
	var at := _path_ahead(c, move)
	var p: Vector3 = at[0] + _right(at[1]) * _drift(c, move, dt)[0]
	var look := _face(at[1], c.nose)
	for o: Rec in near:
		if overlaps(p, look, o.pos, o.look):
			return o
	return null


func step(dt: float, t: float, obstacles: Array = []) -> void:
	var ids := cars.keys()
	ids.sort()
	_aside.assign(cars.values().filter(func(c: Rec) -> bool: return c.shift < -3.0))
	_find_parked(t)
	if not shut.is_empty():
		var all := obstacles + _parked_obs
		for link: int in shut.keys():
			if not _closed(link, shut[link], all):
				shut.erase(link) # аварию убрали
	for id: int in ids:
		var c: Rec = cars.get(id)
		if c:
			_step_car(c, dt, t, obstacles)


## машины потока, которые сами стали помехой: служебная на вызове и та, что давно не может объехать
func _find_parked(t: float) -> void:
	_parked.clear()
	_parked_obs.clear()
	for c: Rec in cars.values():
		if c.speed >= 1.0 or t - c.light_at < 0.3 or not (c.hold and c.stopped > HELD_WAIT or c.state == "Blocked" and c.blocked > PARK_WAIT):
			continue
		_parked[c.id] = true
		for part: float in [-0.6, 0.0, 0.6]: # тремя кругами, как настоящие в traffic.gd
			_parked_obs.append({pos = c.pos - c.look * (LEN / 2.0 + c.extra) * part, r = 3.4, vel = Vector3.ZERO, id = c.id})


## стоящие машины закрыли у места at все полосы улицы
static func _closed(link: int, at: Vector3, obstacles: Array) -> bool:
	var near := obstacles.filter(func(o: Dictionary) -> bool:
		return o.has("vel") and o.vel.length_squared() < M * M and Vector2(o.pos.x - at.x, o.pos.z - at.z).length() < 100.0)
	for dir: int in [1, -1]:
		for i in range(1, G.lane_count(link, dir) + 1):
			var p: Array = G.lane_point(link, i * dir, 0.0)
			var right := _right(p[1])
			if not near.any(func(o: Dictionary) -> bool:
				return absf((o.pos - at as Vector3).dot(p[1])) < SHUT_LONG and absf((o.pos - p[0] as Vector3).dot(right)) < o.r + 3.3):
				return false
	return true


## стоит и не может объехать: если закрыты все полосы, на эту улицу больше не сворачивают
func _shut_street(c: Rec) -> void:
	var first := c # та, что стоит у самой аварии, а не хвост за ней
	for _i in 20:
		var ahead: Rec = cars.get(first.block.get("id", 0))
		if ahead == null or ahead.block.is_empty():
			break
		first = ahead
	var link := first.lane.link
	if shut.has(link) or not _closed(link, first.block.pos, _all):
		return
	shut[link] = first.block.pos
	for o: Rec in cars.values(): # кто собирался сюда, выбирает другую дорогу
		if not o.plan.is_empty():
			continue
		for i in o.ahead.size():
			if o.ahead[i].lane.link == link and not o.ahead[i].granted and (i > 0 or _span(o.lane)[1] - o.s > LEN * 4.0):
				o.ahead.resize(i)
				_extend(o)
				break


## перед сдвигом вбок мигает WINK с. true: уже можно
static func _winked(c: Rec, by: float) -> bool:
	if absf(by) < WINK_FROM:
		return true
	if c.wink != int(signf(by)):
		c.wink = int(signf(by))
		c.wink_t = WINK
	return c.wink_t <= 0.0


## сзади посигналили: берёт правее и прибавляет, помеху объезжает не дожидаясь. На красный не едет
func hurry(c: Rec) -> void:
	if c.give > 0.0:
		return
	c.give = GIVE
	c.rush = true
	if c.state == "Blocked":
		c.blocked = maxf(c.blocked, WAIT_PERSON + 0.1)


## сзади сирена: прижимается и сбавляет, пока она рядом
func give_way(c: Rec) -> void:
	c.give = 1.0
	c.rush = false


func _step_car(c: Rec, dt: float, t: float, obstacles: Array) -> void:
	_extend(c)
	c.side_wait = maxf(0.0, c.side_wait - dt)
	c.keep = maxf(0.0, c.keep - dt)
	c.brake = maxf(0.0, c.brake - dt)
	c.wink_t = maxf(0.0, c.wink_t - dt)
	c.alarm = false
	if not _parked.is_empty():
		obstacles = obstacles + _parked_obs.filter(func(o: Dictionary) -> bool:
			return o.id != c.id and absf(o.pos.x - c.pos.x) < PARK_NEAR and absf(o.pos.z - c.pos.z) < PARK_NEAR)
	_all = obstacles
	var near := _sort_obstacles(c, obstacles)
	var link: Dictionary = G.links[c.lane.link]
	var want: float = SPEEDS[link.speed] if link.speed < SPEEDS.size() else SPEEDS[1]
	if c.panic > 0.0:
		c.panic -= dt
		want *= 1.5
	elif c.siren:
		want *= 1.4
	if c.give > 0.0:
		c.give -= dt
		want *= HURRY if c.rush else 0.45
		if c.s >= 0.0 and not _turning(c) and c.side == 0.0 and _obstacle_gap(c, near, SIDE_RIGHT) == INF and _aim(c, SIDE_RIGHT):
			c.dodge = false
	want = minf(want, c.cap)
	var easy := INF ## до этой скорости сбавляет только плавно
	var own := want
	if not c.siren:
		for at: Vector3 in crashes:
			var to := at - c.pos
			var along := to.dot(c.look)
			if along > -LEN and along < CRASH_SEE and absf(to.dot(_right(c.look))) < CRASH_WIDE:
				easy = CRASH_SPEED
				break
	if c.pass_id:
		var other: Rec = cars.get(c.pass_id)
		if other == null or other.pos.distance_to(c.pos) > 17.0:
			c.pass_id = 0
		else:
			want = minf(want, SQUEEZE)
	var state := "Panic" if c.panic > 0.0 else "Cruise"
	var reason := ""
	if c.hold:
		want = 0.0
		reason = "Blocked"
	var len_: float = _span(c.lane)[1]
	var st := c.ahead[0]
	if (c.s < 0.0 or _turning(c)) and (c.turn == null or c.turn.slow):
		want = minf(want, TURN_SPEED)
	elif st.side != 0: # к повороту сбрасывает плавно
		want = minf(want, sqrt(TURN_SPEED * TURN_SPEED + 2.0 * COMFORT * maxf(0.0, len_ - c.s - 4.0)))

	var limit := INF # сколько ещё можно проехать
	var lead := _leader(c)
	_lead = lead
	var ahead: Rec = lead[2]
	# передний ушёл вбок или вперёд: его помеха теперь наша, объезд ищем сразу, не подъезжая вплотную
	if ahead and c.block.is_empty() and not ahead.block.is_empty() and (ahead.shift < c.shift - BODY or lead[0] > LEN):
		c.block = ahead.block.duplicate()
		near = _sort_obstacles(c, obstacles)
	var gap: float = lead[0]
	c.behind = (lead[2] as Rec).id if gap < 10.0 and lead[2] else 0
	if gap < INF:
		# за той, что стоит у помехи, место оставляет: её, может быть, придётся объезжать
		var room := STAND + 2.0 if ahead.hold or ahead.state == "Blocked" else MIN_GAP
		var v := maxf(0.0, lead[1] + (gap - room - c.speed * HEADWAY) * 0.8)
		if v < want:
			want = v
			state = "Follow"
			reason = ""
			# очередь за светофором: красный впереди виден всей колонне
			var front: Rec = lead[2]
			if front and t - front.light_at < 0.3:
				c.light_at = front.light_at
				reason = "Light"
		limit = maxf(0.0, gap - 2.0)

	# въезд на следующую полосу
	if signals:
		_revoke(c)
	var d := len_ - c.s
	var blind := dead_end(c.lane.link, c.lane.dir)
	if blind: # не разворачивается против движения: доезжает до конца и уходит, когда не видно
		want = minf(want, sqrt(2.0 * COMFORT * maxf(0.0, d - 0.5)))
		limit = minf(limit, maxf(0.0, d))
		if d < 2.0 and can_vanish.call(c):
			c.state = "Gone"
			remove(c.id)
			gone += 1
			return
	elif d - c.extra <= c.speed * c.speed / (2.0 * COMFORT) + 12.0 and not st.granted:
		d = maxf(0.0, d - c.extra) # столько до линии бампером
		var why := _may_enter(c, t)
		if why == "Light":
			c.light_at = t
		if why == "":
			st.granted = true
			_coming[_key(st.lane)] = _coming.get(_key(st.lane), 0) + 1
		else:
			var v := sqrt(2.0 * COMFORT * maxf(0.0, d - 0.5))
			if v < want:
				want = v
				state = why
				reason = why
			limit = minf(limit, maxf(0.0, d))
	if signals and not blind:
		var v := _next_line(c, maxf(0.0, len_ - c.s))
		if v < want:
			want = v
			if v < 1.0: # ждёт свет перед самым поворотом: это не затор
				reason = "Light"
				c.light_at = t

	var og := INF
	var meet := _avoid(c, near)
	if meet == 3:
		want = 0.0
		state = "Yield"
		reason = "Yield"
	elif meet > 0:
		easy = minf(easy, own * (MEET_EASY if meet == 1 else MEET_TIGHT))
	if not near.is_empty() or c.side != 0.0:
		og = _obstacle_gap(c, near, c.side)
		if og < INF:
			var car := _hit.has("vel")
			if car and _hit.vel.dot(c.look) > PASS_SLOW: # едет впереди: мы просто за ним
				c.block = {}
			else:
				c.block = {pos = _hit.pos, r = _hit.r, car = car, mine = _hit.get("mine", false), id = _hit.get("id", 0), waited = c.blocked > WAIT_PERSON or c.block.get("waited", false)}
				# машину объезжаем сразу, перед человеком сначала ждём
				if (car or c.block.waited) and c.side_wait <= 0.0:
					var round_ := _way_round(c, near)
					if not is_nan(round_):
						if _winked(c, round_ - c.shift):
							_aim(c, round_)
							c.dodge = false
							og = _obstacle_gap(c, near, c.side)
					elif c.side < 0.0 and absf(c.shift) < 1.0: # окно закрылось, а мы ещё не выехали
						_aim(c, 0.0)
		elif c.side != 0.0 and c.give <= 0.0:
			if _lane_busy(c, near):
				c.keep = maxf(c.keep, 0.2)
				if _racing: # не гонимся рядом по встречной: отстаём и возвращаемся
					easy = minf(easy, PASS_SLOW)
			elif c.keep <= 0.0:
				if c.dodge: # разъехались: сразу назад, без паузы
					c.side = 0.0
				elif _aim(c, 0.0) and c.shift < -WINK_FROM:
					c.wink = 1 # возвращается: мигает вправо
		if minf(c.side, c.shift) < -3.0 and not c.dodge:
			easy = minf(easy, SIDE_SPEED)
		var left := absf(c.side - c.shift)
		if left > 0.3 and not near.is_empty(): # сдвиг должен кончиться раньше, чем доедем до помехи
			var room := _obstacle_gap(c, near, c.shift)
			if room < INF:
				var rate := _side_rate(c)
				easy = minf(easy, maxf(rate / SIDE_SLOPE, rate * room / (left + 1.2)))
		if og < INF:
			var v := sqrt(2.0 * COMFORT * maxf(0.0, og - (STAND if c.shift > -3.0 else 0.0)))
			if v < want:
				want = v
				state = "Blocked"
				reason = "Blocked"
				if _at_line(c):
					state = "Light"
					reason = "Light"
					c.light_at = t
			limit = minf(limit, og)
	if not _aside.is_empty():
		var pass_ := _let_pass(c)
		easy = minf(easy, pass_[0])
		if pass_[1] < want:
			want = pass_[1]
			state = "Yield"
			reason = "Yield"

	# зебра без светофора: встать и пропустить
	if not zebras.is_empty() and not c.siren:
		var zg := _zebra_gap(c, obstacles)
		if zg == INF:
			c.zwait = 0.0
		elif c.zwait < ZEBRA_WAIT and zg >= c.speed * c.speed / (2.0 * BRAKE) - 1.0:
			var v := sqrt(2.0 * COMFORT * zg)
			if v < want:
				want = v
				state = "Yield"
				reason = "Zebra"
			limit = minf(limit, zg)
			if c.speed < 1.0:
				c.zwait += dt

	# разгон и торможение нарастают плавно; наехать всё равно нельзя: дальше стоит limit
	var hard := want <= easy
	want = minf(want, easy)
	c.acc = move_toward(c.acc, clampf((want - c.speed) / 0.15, -BRAKE if hard else -COMFORT, ACCEL), JERK * (3.0 if want < c.speed and hard else 1.0) * dt)
	var was := c.speed
	c.speed = maxf(0.0, c.speed + c.acc * dt)
	if (want - was) * (want - c.speed) < 0.0:
		c.speed = want
		c.acc = 0.0
	var move := minf(c.speed * dt, limit)
	if move > 0.0:
		var o := _hit_after(c, move, dt)
		c.foe = o.id if o else 0
		if o:
			# упёрлись друг в друга и оба давно стоят: один протискивается
			if c.yielding > 4.0 and o.yielding > 4.0 and o.pass_id == 0 and (o.behind == c.id or (o.foe == c.id and c.id < o.id)):
				c.pass_id = o.id
			move = 0.0
			state = "Yield"
			reason = "Yield"
			if t - o.light_at < 0.3:
				c.light_at = o.light_at
				reason = "Light"
	if move < c.speed * dt:
		c.speed = move / dt
		c.acc = 0.0
	c.s += move
	var drift := _drift(c, move, dt)
	c.shift = drift[0]
	c.slide = drift[1]
	if c.side == 0.0 and absf(c.shift) < 0.3:
		c.dodge = false # снова в полосе
	if move > 0.0: # стоя нос не крутит
		c.nose = lerpf(c.nose, clampf(atan2(c.slide, maxf(c.speed, 1.0)), -NOSE, NOSE), 1.0 - exp(-dt * 6.0))
	# встала вплотную к помехе: плавно сдаёт назад, чтобы хватило места объехать
	if state == "Blocked" and not c.hold and c.speed < 1.0 and c.blocked > WAIT_PERSON + 1.0 and og < STAND - 1.0 and c.s > LEN and c.backed < 22.0 and _free_behind(c, near):
		var back := BACK_UP * clampf((STAND - og) / 6.0, 0.0, 1.0) * clampf(c.blocked - WAIT_PERSON - 1.0, 0.0, 1.0) * dt
		c.s -= back
		c.backed += back
	elif state != "Blocked":
		c.backed = 0.0

	c.stopped = c.stopped + dt if c.speed < 1.0 else 0.0
	c.yielding = c.yielding + dt if c.speed < 1.0 and reason != "Light" else 0.0
	# путь закрыт, объехать в окно не выходит: соседняя попутная полоса, а через TURN_WAIT разворот.
	# Хвост такой пробки разворачивается с конца: у последнего сзади свободно
	var tail: Rec = cars.get(c.block.get("id", 0)) # стоим за машиной потока, которая тоже не может объехать
	c.jam = state == "Blocked" and (c.blocked > TURN_WAIT or c.stopped > TURN_WAIT and tail != null and tail.jam) or state == "Follow" and c.stopped > TURN_WAIT and reason != "Light" and ahead != null and ahead.jam
	if not c.hold and not c.calm and c.s >= 0.0:
		var moved := state == "Blocked" and c.blocked > LANE_WAIT and c.side == 0.0 and c.wink_t <= 0.0 and not _turning(c) and _change_lane(c, near)
		if c.jam and not moved:
			if state == "Blocked" and c.block.get("car", false):
				_shut_street(c)
			_turn_back(c, obstacles)
	if state == "Blocked":
		c.blocked += dt
		c.horn = c.blocked > STUCK
	else:
		c.blocked = 0.0
		c.horn = false
	if c.wink_t <= 0.0 and absf(c.side - c.shift) < 0.5 and state != "Blocked": # у помехи мигает, пока ждёт окна
		c.wink = 0
	c.state = state
	c.reason = reason
	# безнадёжный затор: машина уходит (Gone), служба ставит новую в другом месте
	if c.stopped > (HOPELESS if reason == "Blocked" else 18.0) and reason != "Light" and not c.hold and not c.calm and not c.siren and can_vanish.call(c):
		c.state = "Gone"
		remove(c.id)
		gone += 1
		return

	# переход на следующую полосу
	while true:
		var l: float = _span(c.lane)[1]
		var nx := c.ahead[0]
		if c.s < l or not nx.granted:
			c.s = minf(c.s, l)
			break
		_unregister(c)
		c.from = _key(c.lane)
		c.ahead.pop_front()
		c.s = c.s - l - nx.turn.len
		c.turn = nx.turn
		c.turn_end = 0.0
		c.lane = nx.lane
		_register(c)
		_coming[_key(c.lane)] -= 1
		_extend(c)
	# освободить перекрёстки, которые уже позади
	if c.s > LEN * 0.8:
		var e := _ends(c.lane)
		for cl: int in c.held.keys():
			if _cluster.get(e[1], 0) != cl or (_cluster.get(e[0], 0) != cl and not c.ahead[0].granted and len_ - c.s > 30.0):
				_release(c, cl)
	_place(c)


func _free_behind(c: Rec, obstacles: Array) -> bool:
	var at := c.pos - c.look * (LEN + 3.0)
	for o: Rec in cars.values():
		if o != c and (o.pos - c.pos).dot(c.look) < 0.0 and overlaps(c.pos - c.look * 4.0, c.look, o.pos, o.look):
			return false
	return not obstacles.any(func(o: Dictionary) -> bool: return at.distance_to(Vector3(o.pos.x, at.y, o.pos.z)) < LEN * 0.6 + o.r)


## true: перестраивается
func _change_lane(c: Rec, obstacles: Array) -> bool:
	var n: int = G.lane_count(c.lane.link, c.lane.dir)
	for i: int in [c.lane.i - 1, c.lane.i + 1]:
		if i < 1 or i > n:
			continue
		var other := Lane.new(c.lane.link, c.lane.dir, i)
		if c.s + LEN * 2.0 > _span(other)[1] or _keys.get(_key(other), []).any(func(o: Rec) -> bool:
			var gap := o.s - c.s
			return absf(gap) < LEN + MIN_GAP or (gap < 0.0 and -gap < LEN + MIN_GAP + maxf(0.0, o.speed - c.speed) * 2.0)):
			continue
		# та же машина, записанная на другую полосу со сдвигом: вбок уйдёт так же плавно, как при объезде
		var at := _lane_pos(other, c.s)
		var mine := c.lane
		var was := c.shift
		var shift: float = (c.pos - at[0] as Vector3).dot(_right(at[1]))
		c.lane = other
		c.shift = shift
		var free := _obstacle_gap(c, obstacles, 0.0, 1.0) == INF # и там занято?
		c.lane = mine
		c.shift = was
		if not free:
			continue
		if not _winked(c, -shift):
			return false
		_move_to(c, other)
		c.shift = shift
		c.side_wait = SIDE_WAIT
		return true
	return false


## в этом месте нет помехи
static func _clear(at: Vector3, obstacles: Array) -> bool:
	return not obstacles.any(func(o: Dictionary) -> bool: return Vector2(o.pos.x - at.x, o.pos.z - at.z).length() < o.r + LEN * 0.6)


## записать машину на другую полосу и забыть старый маршрут
func _move_to(c: Rec, other: Lane) -> void:
	_unregister(c)
	for a in c.ahead:
		if a.granted:
			_coming[_key(a.lane)] -= 1
	c.lane = other
	_register(c)
	c.ahead.clear()
	_extend(c)
	c.shift = 0.0
	c.side = 0.0
	c.slide = 0.0
	c.keep = 0.0
	c.dodge = false
	c.blocked = 0.0
	c.backed = 0.0
	c.stopped = 0.0
	c.jam = false


## развернуться на встречную полосу этой же улицы, если там пусто
func _turn_back(c: Rec, obstacles: Array) -> bool:
	if G.lane_count(c.lane.link, -c.lane.dir) < 1:
		return false
	var other := Lane.new(c.lane.link, -c.lane.dir, 1)
	var span := _span(other)
	var to_s: float = G.links[c.lane.link].len - _span(c.lane)[0] - c.s - span[0] + TURN_BACK
	if to_s < 0.0 or to_s > span[1] - 2.0:
		return false
	for o: Rec in _keys.get(_key(other), []):
		var gap: float = to_s - o.s
		if absf(gap) < LEN + MIN_GAP or (gap > 0.0 and gap < LEN + MIN_GAP + o.speed * 2.5): # встречная не успеет притормозить
			return false
	var to := _lane_pos(other, to_s)
	if not _clear(to[0], obstacles):
		return false
	var t := Turn.new()
	t.p0 = c.pos
	t.p2 = to[0]
	t.p1 = (t.p0 + t.p2) * 0.5 + c.look * TURN_BACK
	var last := t.p0
	t.len = 0.0
	for i in range(1, 9):
		var p: Vector3 = _bezier(t, i / 8.0)[0]
		t.len += p.distance_to(last)
		last = p
	t.len = maxf(t.len, 0.1)
	for cl: int in c.held.keys():
		_release(c, cl)
	c.plan = [] # маршрут к вызову answer() построит заново
	c.from = -c.id # с дугами других машин не путать
	_move_to(c, other)
	c.block = {}
	c.nose = 0.0
	c.turn = t
	c.turn_end = to_s
	c.s = to_s - t.len
	return true


# ===== вызов служебной машины =====

## точка дороги, ближайшая к цели: сюда и подъезжают, если цель стоит в стороне
static func road_point(target: Vector3) -> Vector3:
	var found: Dictionary = G.nearest_link(target)
	if found.is_empty():
		return target
	var l: Dictionary = G.links[found.link]
	return (G.nodes[l.a].pos as Vector3).lerp(G.nodes[l.b].pos, found.t)


static func plan_length(c: Rec) -> float:
	var sum := 0.0
	for l: Lane in c.plan:
		sum += G.links[l.link].len
	return sum


## машина с сиреной на одной из связей spots; из шести возможных берём с самым коротким путём
func send(model: String, target: Vector3, spots: Array) -> Rec:
	var best: Rec = null
	var best_len := INF
	var found := 0
	var list := spots.duplicate()
	for _i in 30:
		if list.is_empty() or found >= 6:
			break
		var id: int = list.pop_at(int(random.call() * list.size()))
		var dir := 1 if G.lane_count(id, 1) > 0 else -1
		if G.lane_count(id, -dir) > 0 and random.call() < 0.5:
			dir = -dir
		var c := add(id, dir, G.links[id].len * 0.5, model)
		if c == null:
			continue
		c.siren = true
		if route(c, target) and plan_length(c) < best_len:
			if best:
				remove(best.id)
			best = c
			best_len = plan_length(c)
			found += 1
		else:
			if not c.plan.is_empty():
				found += 1
			remove(c.id)
	return best


## true: приехала. Проехала мимо (ушла с пути): строим путь заново
func answer(c: Rec, target: Vector3) -> bool:
	var stop := road_point(target)
	if Vector2(c.pos.x - target.x, c.pos.z - target.z).length() < 45.0 or Vector2(c.pos.x - stop.x, c.pos.z - stop.z).length() < 25.0:
		return true
	if not c.plan.any(func(l: Lane) -> bool: return l.link == c.lane.link):
		route(c, target)
	return false


## кратчайший путь по связям до точки: машина поедет к вызову
func route(c: Rec, target: Vector3) -> bool:
	var goal: Dictionary = G.nearest_link(target)
	if goal.is_empty():
		return false
	var k := func(l: Lane) -> int: return l.link * 2 + (1 if l.dir > 0 else 0)
	var start := Lane.new(c.lane.link, c.lane.dir, 1)
	var open := [{l = start, f = 0.0, d = 0.0}]
	var from := {}
	var cost := {k.call(start): 0.0}
	for _n in 6000:
		if open.is_empty():
			break
		var bi := 0
		for i in range(1, open.size()):
			if open[i].f < open[bi].f:
				bi = i
		var cur: Dictionary = open.pop_at(bi)
		if cur.l.link == goal.link:
			var plan := [cur.l]
			var p: Lane = from.get(k.call(cur.l))
			while p:
				plan.push_front(p)
				p = from.get(k.call(p))
			c.plan = plan
			# уже выданный въезд не трогаем, остальное перестроить
			c.ahead.resize(1 if not c.ahead.is_empty() and c.ahead[0].granted else 0)
			_extend(c)
			return true
		var to: int = _ends(cur.l)[1]
		for e: Dictionary in G.exits(to, cur.l.link):
			var l := Lane.new(e.link, e.dir, 1)
			var d: float = cur.d + G.links[e.link].len + (WALL_COST if G.walled.has(e.link) or shut.has(e.link) else 0.0)
			if not cost.has(k.call(l)) or d < cost[k.call(l)]:
				cost[k.call(l)] = d
				from[k.call(l)] = cur.l
				open.append({l = l, d = d, f = d + (G.nodes[_ends(l)[1]].pos as Vector3).distance_to(target)})
	return false
