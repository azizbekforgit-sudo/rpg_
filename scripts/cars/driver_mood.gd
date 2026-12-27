extends RefCounted
## Водитель после удара игрока: тормозит, гудит, кричит, снова гудит и уезжает (PLAN.md, пункт 14).
## Один объект на один удар, ведёт traffic.gd

const NEAR := 40.0 ## м: дальше игрока водитель не выступает
const WEAK := 12.0 ## км/ч: слабее один гудок и одна фраза (удары слабее 9 км/ч crash.gd не считает)
const SECOND := 25.0 ## км/ч: вторая фраза
const THIRD := 45.0 ## км/ч: третья
const PHRASE := 2.0 ## с: столько звучит фраза, если people не говорит точнее
const GAP := 0.6 ## с: пауза после фразы
const MOST := 12.0 ## с: дольше разговор не тянется
const LAST_SHOUT := 7.0 ## с: позже новую крикливую фразу не начинаем, чтобы успеть остыть
const APART := 15.0 ## м: ближе два водителя разом не кричат

var done := false
var talking := 0.0 ## с: ещё звучит фраза
var _t := 0.0
var _age := 0.0
var _plan: Array = [] ## [время, "short" | "double" | "long" | "shout" | "end" | "stop"]


## kmh: сила удара; angry: уже били, сразу крик и на фразу больше
func _init(kmh: float, angry := false) -> void:
	_plan = plan(kmh, angry)
	if angry:
		_t = _plan[0][0]


static func plan(kmh: float, angry: bool) -> Array:
	if kmh < WEAK and not angry:
		return [[0.8, "short"], [1.6, "shout"], [4.2, "stop"]]
	var shouts := 1 + int(kmh >= SECOND) + int(kmh >= THIRD)
	if angry:
		shouts = mini(shouts + 1, 3)
	var out: Array = [] if angry else [[0.8, "double"]]
	var at := 1.6
	for i in shouts:
		out.append([at, "shout"])
		at += GAP
	out.append_array([[at, "long"], [at + 1.4, "double"], [at + 2.2, "end"], [at + 2.3, "stop"]])
	return out


## шаг разговора; quiet: рядом кричит другой водитель, свою фразу придержать
func step(dt: float, car: Car, id: int, people: Node, sounds: Node, player: Vector3, quiet: bool) -> void:
	talking = maxf(0.0, talking - dt)
	_age += dt
	if _age > MOST or car.global_position.distance_to(player) > NEAR:
		_finish(id, people)
		return
	if talking > 0.0: # пока звучит фраза, дальше не идём
		return
	if quiet and not _plan.is_empty() and _plan[0][1] == "shout" and _plan[0][0] <= _t + dt:
		return
	_t += dt
	while talking <= 0.0 and not _plan.is_empty() and _plan[0][0] <= _t:
		var what: String = _plan.pop_front()[1]
		match what:
			"short", "double", "long":
				honk(sounds, car, id, what)
			"shout":
				if _age > LAST_SHOUT:
					continue
				if people:
					people.look_at_point(id, player)
				speak(people, id, "crash_shout", "argue")
				talking = _phrase(people, id)
			"end":
				speak(people, id, "crash_end", "bump")
				talking = _phrase(people, id)
			"stop":
				_finish(id, people)


static func _phrase(people: Node, id: int) -> float:
	var left: float = people.talking_left(id) if people and people.has_method("talking_left") else 0.0
	return left if left > 0.0 else PHRASE


func _finish(id: int, people: Node) -> void:
	done = true
	talking = 0.0
	_plan.clear()
	if people:
		people.look_at_point(id, null)


## style: "short" | "double" | "long"; свой тон у каждой машины даёт sounds.honk (A4)
static func honk(sounds: Node, car: Car, id: int, style: String) -> void:
	if sounds and sounds.has_method("honk"):
		sounds.honk(car.global_position, car.kind, id, style)


## новые фразы говорит people.speak (A2); пока его нет, старая реплика
static func speak(people: Node, id: int, reason: String, old: String) -> void:
	if people == null:
		return
	if people.has_method("speak"):
		people.speak(id, reason)
	else:
		people.say(id, old)
