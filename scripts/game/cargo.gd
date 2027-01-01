extends RefCounted
## Груз в такси (казан с пловом): проливается на резких поворотах и торможении, собаки кусают, когда едешь медленно.
## Числа из data.cargo: spill_when {sideways, braking} studs/с², spill_per_second при двойном пороге.

const Props := preload("res://scripts/game/mission_props.gd")
const Escape := preload("res://scripts/game/stages/escape.gd")
const Words := preload("res://scripts/game/words.gd")
const SMOOTH := 0.2 ## с

var _ctx: Object
var _rule := {}
var _left := 100.0
var _was := Vector3.ZERO
var _push := Vector2.ZERO ## вбок, торможение; studs/с², сглажено
var _time := 0.0
var _slow := 0.0
var _bite := 0.0
var _said := {}
var _dogs: Array = []
var _unhit := Callable()
var _prop: Node3D
var _over := false
var _ease := 0 ## с каждой попыткой легче: меньше собак, слабее укус, плов устойчивее
var lost := {} ## реплика -> сколько потеряно: видно роботу и отладке


## сколько процентов в секунду прольётся
static func spill(rule: Dictionary, sideways: float, braking: float) -> float:
	var k := maxf(absf(sideways) / rule.spill_when.sideways, braking / rule.spill_when.braking)
	return clampf(k - 1.0, 0.0, 1.5) * rule.spill_per_second


func run(ctx: Object) -> void:
	_ctx = ctx
	_rule = ctx.stage.cargo
	_left = _rule.full
	_ease = clampi(ctx.try_n - 1, 0, 2)
	var taxi: Object = ctx.cars.get_car("taxi")
	if taxi:
		_was = taxi.linear_velocity
		_prop = Props.build("kazan")
		_prop.scale = Vector3.ONE * 0.55
		taxi.add_child(_prop)
		var seat: Vector3 = taxi.seats[taxi.seats.size() - 1].pos
		_prop.position = Vector3(0, seat.y - 0.1, seat.z)
	_unhit = ctx.cars.on_hit(func(name_: String, _amount: float) -> void:
		if name_ == "taxi" and _time > 1.0:
			lost.crash = lost.get("crash", 0) + 1
			_lose(_rule.crash, "on_spill"))
	_bars()


func _lose(amount: float, lines: String) -> void:
	if amount <= 0.0 or _over:
		return
	_left = maxf(0.0, _left - amount)
	lost[lines] = lost.get(lines, 0.0) + amount
	if not _said.has(lines) and (lines == "on_bite" or _left < 97.0):
		_said[lines] = true
		_ctx.say(_ctx.stage.get(lines, []))
	if _left < _rule.fail_below:
		_over = true
		_ctx.fail("cargo_lost")


func _bars() -> void:
	var hud: Node = _ctx.game.sys("hud")
	if hud:
		hud.bars([{name = "%s %d %%" % [Words.of(_rule, "bar"), ceili(_left)], k = _left / _rule.full, own = _left >= 70.0}])


func step(dt: float) -> void:
	var taxi: Object = _ctx.cars.get_car("taxi")
	if taxi == null or dt <= 0.0:
		return
	_time += dt
	var v: Vector3 = taxi.linear_velocity
	var a: Vector3 = taxi.global_basis.inverse() * (v - _was) / dt / U.STUD
	_was = v
	if _time < 1.5: # машину только что поставили
		return
	var brake: float = a.z if taxi.speed > 0.5 else 0.0
	_push = _push.lerp(Vector2(a.x, maxf(0.0, brake)), 1.0 - exp(-dt / SMOOTH))
	_lose(spill(_rule, _push.x, _push.y) * (1.0 - 0.2 * _ease) * dt, "on_spill")
	_step_dogs(taxi, dt)
	_bars()


func _step_dogs(taxi: Object, dt: float) -> void:
	var rule: Dictionary = _rule.dogs
	var speed: float = taxi.linear_velocity.length() / U.STUD
	var target: Dictionary = _ctx.places.get_place(_ctx.stage.place)
	var near_end: bool = not target.is_empty() and (target.pos * U.STUD).distance_to(taxi.global_position) < 30.0
	_slow = _slow + dt if speed < rule.taxi_slower_than and not near_end and _time > 8.0 else 0.0
	if _slow > 1.5 and _dogs.is_empty():
		for i in maxi(1, int(rule.count) - _ease):
			var dog := Props.build("dog")
			_ctx.story.add_child(dog)
			var at: Vector3 = taxi.global_position + taxi.global_basis * Vector3((i - 1) * 3.0 + 5.0, 0, 13.0 + i)
			dog.global_position = Vector3(at.x, taxi.global_position.y - taxi.height, at.z)
			_dogs.append(dog)
	var close := false
	for i in range(_dogs.size() - 1, -1, -1):
		var dog: Node3D = _dogs[i]
		var goal: Vector3 = taxi.global_position + taxi.global_basis * Vector3((1.7 if i % 2 else -1.7), 0, 0.8 * i)
		var way := Vector3(goal.x - dog.global_position.x, 0, goal.z - dog.global_position.z)
		if way.length() > 45.0 or near_end:
			dog.queue_free()
			_dogs.remove_at(i)
			continue
		var run_: float = minf(rule.speed * U.STUD * dt, way.length())
		if way.length() > 0.05:
			dog.global_position += way.normalized() * run_
			var face: Vector3 = way if way.length() > 1.0 else taxi.global_position - dog.global_position
			dog.rotation.y = atan2(-face.x, -face.z)
		dog.global_position.y = lerpf(dog.global_position.y, taxi.global_position.y - taxi.height, 0.2)
		Props.wag(dog, _time * 16.0 + i, 0.8 if way.length() > 0.5 else 0.2)
		close = close or way.length() < 1.5
	_bite -= dt
	if close and speed < rule.taxi_slower_than and _bite <= 0.0:
		_bite = rule.every
		_lose(rule.bite * (1.0 - 0.25 * _ease), "on_bite")


func arrived() -> void:
	_ctx.story.facts.cargo = _left
	# надбавка: за всё, что выше половины
	_ctx.story.bonus += roundi((_left - _rule.fail_below) / (_rule.full - _rule.fail_below) * _ctx.data.bonus.cargo)


func cleanup() -> void:
	Escape.no_bars(_ctx)
	if _unhit.is_valid():
		_unhit.call()
	for dog: Node3D in _dogs:
		dog.queue_free()
	_dogs = []
	if is_instance_valid(_prop):
		_prop.queue_free()
