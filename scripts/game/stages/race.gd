extends RefCounted
## Этап race: ворота по кругу, laps кругов, трое соперников с резинкой. На at_part круга гонки Лола глохнет:
## остановись рядом (help) или финишируй первым (win). Полиция только для вида, звёзд нет.

const Words := preload("res://scripts/game/words.gd")
const Logic := preload("res://scripts/game/drive_logic.gd")
const Escape := preload("res://scripts/game/stages/escape.gd")
const Drive := preload("res://scripts/game/stages/drive_to.gd")
const Props := preload("res://scripts/world/film_street.gd")
const GATE_NEAR := 24.0 ## studs от середины ворот
const GATE_WIDE := 50.0 ## studs вбок: проехал линию ворот по дороге или обочине, объезжая соперника, тоже засчитано
const STEP := 32.0 ## studs между точками, по которым едут соперники
const EDGE := 9.0 ## studs от середины дороги: дальше соперник при объезде не выезжает (бордюр в 12,5)
const KERB := 1.3 ## м от края дороги до середины стоящей машины
const TOP := 133.0 ## studs/с: соперник не едет быстрее 135 км/ч
const LEAD_FREE := 210.0 ## studs (59 м): пока впереди не больше, соперник не сбавляет
const COLORS := {lola_car = Color8(230, 60, 140), temur_car = Color8(40, 120, 230), jasmina_car = Color8(250, 170, 40)}

var _ctx: Object
var _pilot: Node
var _path: PackedVector2Array = [] ## кольцо от линии старта, studs
var _s: PackedFloat32Array = [] ## пройденная длина до точки
var _len := 0.0
var _gates := 0 ## ворот на круге
var _passed := 0 ## ворот прошёл игрок
var _rivals := {} ## машина -> {who, pace, s, done, stalled}
var _count := 0.0
var _last_count := 99
var _go := false
var _over := false
var _event := false
var _near := 0.0
var _helped := false ## остановился у Лолы
var _behind := 0.0 ## studs до линии ворот в прошлый раз: меньше нуля - ещё не доехал
var _gate: Node3D
var _since := 0.0


# ---------- кольцо ----------

## точка кольца на длине s: [Vector2, направление]
func _point(s: float) -> Array:
	s = fposmod(s, _len)
	var i := _s.bsearch(s, false) - 1
	i = clampi(i, 0, _path.size() - 1)
	var a := _path[i]
	var b := _path[(i + 1) % _path.size()]
	var dir := (b - a).normalized()
	return [a + dir * (s - _s[i]), dir]


func _place(s: float, side: float) -> Dictionary:
	var p := _point(s)
	var right := Vector2(-p[1].y, p[1].x)
	var at: Vector2 = p[0] + right * side
	return {pos = Vector3(at.x, _ctx.places.get_place(_ctx.stage.place).pos.y, at.y), yaw = atan2(-p[1].x, -p[1].y)}


## длина s ближайшей точки кольца к pos: от from - 40 до from + ahead
func _project(pos: Vector3, from: float, ahead := 160.0) -> float:
	var best := from
	var near := INF
	var s := from - 40.0
	while s < from + ahead:
		var d: float = (_point(s)[0] as Vector2).distance_to(Vector2(pos.x, pos.z))
		if d < near - 0.01:
			near = d
			best = s
		s += 6.0
	return best


func _setup(ctx: Object) -> void:
	_ctx = ctx
	var start: Dictionary = ctx.places.get_place(ctx.stage.place)
	var line := Vector2(start.pos.x, start.pos.z)
	var ring: Array = ctx.stage.loop.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))
	var after := 0 # между какими точками кольца линия старта
	var near := INF
	for i in ring.size():
		var on := Geometry2D.get_closest_point_to_segment(line, ring[i], ring[(i + 1) % ring.size()])
		if on.distance_to(line) < near:
			near = on.distance_to(line)
			after = i
	_path = [line]
	for i in ring.size():
		var p: Vector2 = ring[(after + 1 + i) % ring.size()]
		if p.distance_to(line) > 1.0:
			_path.append(p)
	_s = []
	_len = 0.0
	for i in _path.size():
		_s.append(_len)
		_len += _path[i].distance_to(_path[(i + 1) % _path.size()])
	_gates = maxi(3, roundi(_len / ctx.stage.gates_every))


func prepare(ctx: Object) -> void:
	_setup(ctx)
	var zero: Dictionary = ctx.places.get_place(ctx.stage.place)
	var grid: Dictionary = ctx.stage.grid
	for name_: String in grid:
		var at: Dictionary = ctx.places.offset(zero, grid[name_][0], grid[name_][1])
		if name_ == "taxi":
			ctx.cars.ready_taxi(ctx, at)
		else:
			var car: Object = ctx.cars.put(name_, at)
			if car:
				ctx.cars.set_health(name_, 100000.0) # соперник не разбивается: это гонка, не засада
		ctx.cars.hold(name_, true)
	for r: Dictionary in ctx.stage.rivals:
		var car: Object = ctx.cars.get_car(r.car)
		if car:
			ctx.crew.seat(r.who, car, true)


func run(ctx: Object) -> void:
	prepare(ctx)
	Drive.go(ctx)
	var camera: Node = ctx.game.sys("camera")
	if camera:
		camera.snap()
	_pilot = Escape.make_pilot(ctx)
	ctx.story.add_child(_pilot)
	for r: Dictionary in ctx.stage.rivals:
		_rivals[r.car] = {who = r.who, pace = r.pace, s = -float(ctx.stage.grid[r.car][1]), done = false, stalled = false}
	var traffic: Node = ctx.game.sys("traffic")
	if traffic:
		var mid := Vector2.ZERO
		for p in _path:
			mid += p / _path.size()
		traffic.quiet(Vector3(mid.x, 0, mid.y) * U.STUD, (_len * 0.3 + 60.0) * U.STUD, 600.0)
	_count = float(ctx.stage.start_count) + 1.0
	if ctx.try_n == 1: # сначала игрок читает подсказку, потом отсчёт
		_count += preload("res://scripts/game/hud.gd").CARD_TIME
	ctx.goal(ctx.text("goal"))
	_gate = _arch()
	ctx.story.add_child(_gate)
	_move_gate()


## следующие ворота: две стойки и перекладина в шашечку
func _arch() -> Node3D:
	var root := Node3D.new()
	var d := Props.Draw.new()
	for s: float in [-1.0, 1.0]:
		d.box(Vector3(s * 5.6, 2.4, 0), Vector3(0.35, 4.8, 0.35), Color8(250, 190, 40))
	for i in 14:
		for k in 2:
			d.box(Vector3((i - 6.5) * 0.83, 4.6 + k * 0.4, 0), Vector3(0.83, 0.4, 0.2), Color.WHITE if (i + k) % 2 else Color8(30, 30, 34))
	var mi := MeshInstance3D.new()
	mi.mesh = d.st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.2, 0.08)
	mi.material_override = mat
	root.add_child(mi)
	return root


func _gate_s(n: int) -> float:
	return (n + 1) * _len / _gates


func _move_gate() -> void:
	var at := _place(_gate_s(_passed), 0.0)
	_gate.global_position = at.pos * U.STUD
	_gate.rotation.y = at.yaw
	_behind = 0.0


func _start() -> void:
	_go = true
	_ctx.cars.hold("taxi", false)
	for name_: String in _rivals:
		_ctx.cars.hold(name_, false)
		var side: float = _ctx.stage.grid[name_][0]
		var lane := side * 0.8
		var ring := []
		var n := int(_len / STEP)
		for i in n:
			ring.append(_place(i * _len / n, lane).pos)
		_pilot.track(name_, _ctx.stage.base * _rivals[name_].pace, [], ring, Vector2(-EDGE - lane, EDGE - lane))
		_ctx.cars.launch(name_, 5.0)


## сколько прошёл игрок: ворота считаются, между ними по дороге
func _mine(taxi: Object) -> float:
	var from: float = _gate_s(_passed - 1)
	return clampf(_project(taxi.global_position / U.STUD, from, _len / _gates + 40.0), from - 60.0, _gate_s(_passed))


func step(dt: float) -> void:
	if _over:
		return
	var hud: Node = _ctx.game.sys("hud")
	if not _go:
		_count -= dt
		var n := ceili(_count)
		if n != _last_count:
			_last_count = n
			if hud and n <= int(_ctx.stage.start_count):
				hud.title(str(n) if n > 0 else "ВПЕРЁД!", 0.95)
		if _count <= 0.0:
			_start()
		return
	_since += dt
	if _since < 0.1:
		return
	var passed := _since
	_since = 0.0
	var taxi: Object = _ctx.cars.get_car("taxi")
	if taxi == null or _ctx.cars.health("taxi") <= 0:
		_over = true
		_ctx.fail("car_destroyed")
		return
	if not _ctx.cars.player_in_taxi():
		_ctx.goal(Words.t("Вернись в машину"), taxi.global_position)
		return
	var pos: Vector3 = taxi.global_position / U.STUD
	var gate: Dictionary = _place(_gate_s(_passed), 0.0)
	var total: int = _gates * int(_ctx.stage.laps)
	var off := Vector2(pos.x - gate.pos.x, pos.z - gate.pos.z)
	var along := off.dot(Vector2(-sin(gate.yaw), -cos(gate.yaw)))
	var through := crossed(off.length(), along, _behind)
	_behind = along
	if through:
		_passed += 1
		if _passed >= total:
			_over = true
			_ctx.done(_ctx.stage.win)
			return
		_move_gate()
	var mine := _mine(taxi)
	var place := 1
	for name_: String in _rivals:
		var r: Dictionary = _rivals[name_]
		var car: Object = _ctx.cars.get_car(name_)
		if car == null or r.stalled:
			continue
		r.s = maxf(r.s, _project(car.global_position / U.STUD, r.s))
		if r.s >= _len * _ctx.stage.laps: # соперник финишировал первым
			_over = true
			_ctx.fail("race_lost")
			return
		if r.s > mine:
			place += 1
		_pilot.tune(name_, minf(TOP, _ctx.stage.base * r.pace * band(r.s - mine, _ctx.stage.rubber_band, mine / (_len * _ctx.stage.laps))), 0.0, false)
	if not _event and mine >= _len * _ctx.stage.laps * _ctx.stage.event.at_part:
		_stall(mine)
	var lap: int = mini(int(_ctx.stage.laps), _passed / _gates + 1)
	var text := Words.f("Круг %d из %d · место %d", [lap, _ctx.stage.laps, place])
	var marker: Vector3 = gate.pos * U.STUD
	if _event and _rivals.lola_car.stalled:
		var lola: Object = _ctx.cars.get_car("lola_car")
		if lola:
			text += " · " + Words.of(_ctx.stage.event, "hint")
			# within из сюжета между кузовами, а не между серединами
			var away: float = lola.global_position.distance_to(taxi.global_position) / U.STUD
			var rule: Dictionary = _ctx.stage.results[0]
			_near = _near + passed if away < rule.within + 14.0 and taxi.linear_velocity.length() / U.STUD < rule.slower_than else 0.0
			if _near > 1.2: # именно остановился, а не ткнулся рядом в столб
				_over = true
				_helped = true
				_ctx.done(_ctx.stage.help)
				return
	_ctx.goal(text, marker)


## ворота пройдены: рядом с серединой или пересёк их линию вперёд не дальше GATE_WIDE вбок. Всё в studs
static func crossed(away: float, along: float, was: float) -> bool:
	return away < GATE_NEAR or was < 0.0 and along >= 0.0 and away < GATE_WIDE


## резинка: отстал от игрока - быстрее, ушёл вперёд дальше LEAD_FREE - чуть медленнее. ahead: на сколько впереди, studs.
## share: доля пути игрока; к финишу (0,8-0,9) прибавка отставшим пропадает, иначе догоняют на последних метрах
static func band(ahead: float, rule: Dictionary, share := 0.0) -> float:
	if ahead < 0.0:
		var boost := lerpf(rule.behind, 1.0, clampf((share - 0.8) / 0.1, 0.0, 1.0))
		return lerpf(1.0, boost, clampf(-ahead / 120.0, 0.0, 1.0))
	return lerpf(1.0, rule.ahead, clampf((ahead - LEAD_FREE) / 120.0, 0.0, 1.0))


## у правого края ближайшей дороги, носом по кольцу; {} если ближе всего поперечная улица (перекрёсток)
func _kerb(s: float) -> Dictionary:
	var p := _point(s)
	var graph: Object = _pilot.graph
	if graph == null:
		return {}
	var at := Vector3(p[0].x, 0, p[0].y)
	var near: Dictionary = graph.nearest_link(at)
	if near.is_empty() or near.dist > 20.0:
		return {}
	var l: Dictionary = graph.links[near.link]
	var a: Vector3 = graph.nodes[l.a].pos
	var b: Vector3 = graph.nodes[l.b].pos
	if absf(Vector2(b.x - a.x, b.z - a.z).normalized().dot(p[1])) < 0.7:
		return {}
	var mid := a.lerp(b, near.t)
	var half: float = ((l.fwd + l.back) * l.w + l.median) / 2.0
	var side := maxf(0.0, half - KERB / U.STUD)
	var place := _place(s, 0.0)
	place.pos.x = mid.x - p[1].y * side
	place.pos.z = mid.z + p[1].x * side
	return place


## машина Лолы глохнет впереди игрока и встаёт у правого края, полиция за ней
func _stall(mine: float) -> void:
	_event = true
	var r: Dictionary = _rivals.lola_car
	r.stalled = true
	var s: float = r.s
	var far := s < mine + 70.0 or s > mine + 260.0 # не там, где нужно: переставляем вперёд, лучше не на виду
	if far:
		s = mine + 130.0
	var at := _kerb(s)
	while (at.is_empty() or far and _pilot.seen(at.pos)) and s < mine + 230.0:
		s += 20.0
		at = _kerb(s)
	var side: float = _ctx.stage.grid.lola_car[0]
	_pilot.stop("lola_car")
	_ctx.cars.move("lola_car", at if not at.is_empty() else _place(s, side))
	_ctx.crew.seat("lola", _ctx.cars.get_car("lola_car"), true)
	_ctx.cars.burn("lola_car", "smoke")
	var back := _kerb(s - 30.0)
	var police: Object = _ctx.cars.put("police_1", back if not back.is_empty() else _place(s - 30.0, side))
	if police:
		police.extras.set_siren(true)
	_ctx.say(_ctx.stage.event.lines)


## куда ехать роботу-игроку
func bot() -> Array:
	if not _go:
		return []
	var gate: Dictionary = _place(_gate_s(_passed), 0.0)
	return ["drive", gate.pos * U.STUD, false, 118.0]


func map_marks() -> Array:
	var out := []
	for name_: String in _rivals:
		var car: Object = _ctx.cars.get_car(name_)
		if car:
			out.append({text = "•", pos = car.global_position, color = COLORS.get(name_, Color.WHITE)})
	return out


func cleanup() -> void:
	if _pilot:
		_pilot.clear()
		_pilot.queue_free()
		_pilot = null
	if _gate:
		_gate.queue_free()
	_ctx.cars.hold("taxi", false)
	if not _helped: # помогает Лоле: патруль на месте, от него и уезжают
		_ctx.cars.remove("police_1")
	var hud: Node = _ctx.game.sys("hud")
	if hud:
		hud.goal("")
