extends RefCounted
## Этап fight: трое шарфов и Тень; Тень вступает последним или когда его ударили.
## Бьёт всегда один, остальные ходят вокруг и ждут: очередь держит мозг (npc_brain.take_slot).

const CrewLogic := preload("res://scripts/game/crew_logic.gd")
const SPOTS := {soya = Vector2(-5, 5), scarf_1 = Vector2(-8, 9), scarf_2 = Vector2(10, 4), scarf_3 = Vector2(-11, -2)} ## в осях места
const PLAYER := Vector2(-8, 18)
const TAXI := Vector3(3, 30, 38) ## x, z, поворот
const RED := Vector3(2, 0, 24)
const CLEAR := 40.0 ## studs: прохожие отходят
const TICK := 0.25
const QUIET := 80.0

var _ctx: Object
var _zero := {}
var _since := 0.0
var _calm := 0.0
var _fallen := {}
var _health := {} ## who -> сколько было здоровья: стало меньше, значит ударили
var _last := Vector3.ZERO ## где упал последний, studs
var _won := false
var _waits := {} ## who -> true: в журнал драк уже записан


static func zero_of(ctx: Object) -> Dictionary:
	var zero: Dictionary = ctx.places.get_place("crash")
	return zero if not zero.is_empty() else ctx.places.get_place("drop")


func _quiet(on: bool) -> void:
	var traffic: Node = _ctx.game.sys("traffic")
	if traffic:
		traffic.quiet(_zero.pos * U.STUD, QUIET * U.STUD, 600.0 if on else 0.0)


func _hush() -> void:
	_quiet(true)
	# игрок может выйти ещё во время ролика, когда уборки этапа нет
	if _ctx.crew:
		var traffic: Node = _ctx.game.sys("traffic")
		var at: Vector3 = _zero.pos * U.STUD
		_ctx.crew.on_clear("quiet", func() -> void:
			if traffic:
				traffic.quiet(at, QUIET * U.STUD, 0.0))


func _put_enemies() -> void:
	var face: Vector3 = _ctx.places.offset(_zero, PLAYER.x, PLAYER.y).pos
	for e: Dictionary in _ctx.stage.enemies:
		var who: String = e.who
		if SPOTS.has(who) and _ctx.crew:
			_ctx.crew.put(who, _ctx.places.offset(_zero, SPOTS[who].x, SPOTS[who].y).pos, face,
				{health = e.health, punch = CrewLogic.punch(who, _ctx.try_n)})


func prepare(ctx: Object) -> void:
	_ctx = ctx
	_zero = zero_of(ctx)
	_hush()
	if ctx.cars:
		# такси ставим заново: прежнее убирается, и игрок оказывается пешком
		ctx.cars.put("taxi", ctx.places.offset(_zero, TAXI.x, TAXI.y, deg_to_rad(TAXI.z)))
		if ctx.cars.put("red", ctx.places.offset(_zero, RED.x, RED.y, deg_to_rad(RED.z))):
			ctx.cars.wreck("red")
			ctx.cars.burn("red", "fire") # как в ролике: на колёсах и горит
	var player: Node = ctx.game.sys("player")
	if player:
		var from: Vector3 = ctx.places.offset(_zero, PLAYER.x, PLAYER.y).pos
		var to: Vector3 = ctx.places.offset(_zero, SPOTS.soya.x, SPOTS.soya.y).pos
		player.teleport((from + Vector3(0, 3, 0)) * U.STUD, atan2(from.x - to.x, from.z - to.z))
	_put_enemies()


func run(ctx: Object) -> void:
	_ctx = ctx
	_zero = zero_of(ctx)
	_last = _zero.pos
	_hush()
	for e: Dictionary in ctx.stage.enemies:
		if ctx.crew and not ctx.crew.npc_id(e.who):
			_put_enemies()
			break
	ctx.goal(ctx.text("goal"), _zero.pos * U.STUD)
	ctx.say(ctx.stage.lines)


func step(dt: float) -> void:
	_since += dt
	if _since < TICK or _won or _ctx.crew == null:
		return
	_since = 0.0
	var people: Node = _ctx.game.sys("people")
	var brain: Node = _ctx.game.sys("brain")
	var player: Node3D = _ctx.game.sys("player")
	var others := 0
	for e: Dictionary in _ctx.stage.enemies:
		if _fallen.has(e.who):
			continue
		var id: int = _ctx.crew.npc_id(e.who)
		var npc: Variant = people.get_npc(id) if id else null
		if npc == null or npc.state == "Down":
			_fallen[e.who] = true
			if npc:
				_last = npc.pos / U.STUD
		elif not e.get("last", false):
			others += 1
	var left := 0
	var target: Variant = null ## ближайший из тех, кто дерётся: туда ведёт стрелка
	for e: Dictionary in _ctx.stage.enemies:
		if _fallen.has(e.who):
			continue
		left += 1
		var id: int = _ctx.crew.npc_id(e.who)
		var npc: Variant = people.get_npc(id)
		_health[e.who] = maxf(_health.get(e.who, 0.0), npc.hp)
		if not e.get("last", false) or others == 0 or npc.hp < _health[e.who]:
			if brain:
				brain.attack(id)
			if player and (target == null or player.global_position.distance_to(npc.pos) < player.global_position.distance_to(target)):
				target = npc.pos
		elif player: # ждёт своей очереди и смотрит на игрока
			people.face(id, player.global_position)
			if brain and not _waits.has(e.who):
				_waits[e.who] = true
				NpcStates.fight_log(brain, npc, "ждёт очереди last: ещё %d на ногах" % others)
	if left == 0:
		_won = true
		_ctx.places.set_place("page", {pos = _last, yaw = 0.0})
		_ctx.done()
		return
	if target != null:
		_ctx.goal(_ctx.text("goal"), target)
	_calm -= TICK
	if _calm <= 0 and brain:
		_calm = 2.0
		for n: Variant in people.near(_zero.pos * U.STUD, CLEAR * U.STUD):
			if not n.story and n.state != "Flee" and n.state != "Down":
				brain.force(n.id, "Flee", {pos = _zero.pos * U.STUD})


func cleanup() -> void:
	_quiet(false)
	# победили: лежат, пока не подберут страницу; иначе убираем
	if not _won and _ctx.crew:
		for e: Dictionary in _ctx.stage.enemies:
			_ctx.crew.remove(e.who)
