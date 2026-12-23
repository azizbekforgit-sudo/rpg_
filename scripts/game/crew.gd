extends Node
## Люди главы (who = ключ из cast): жители под управлением сюжета. Старое: server/Story/Crew.
## Мозг (кто кого бьёт) у S3: game.sys("brain") с hold, release, attack, force; без него стоят.

const Logic := preload("res://scripts/game/crew_logic.gd")
const NpcStats := preload("res://scripts/people/npc_stats.gd")
const TWIN := 60.0 ## м: рядом двойника нет
const STAT := "tough"

var game: Game
var members := {} ## who -> {id, car, seat}

var _cast := {}
var _after := {}


func init(chapter: Dictionary) -> void:
	_cast = chapter.get("cast", {})


func npc_id(who: String) -> int:
	var people := game.sys("people")
	if people == null or not members.has(who) or people.get_npc(members[who].id) == null:
		return 0
	return members[who].id


## pos и look в studs; opts {health, punch}. Без health ударить нельзя
func put(who: String, pos: Vector3, look: Variant = null, opts := {}) -> int:
	remove(who)
	var people := game.sys("people")
	if people == null:
		return 0
	PersonMesh.data(1)
	var model := Logic.model_id(PersonMesh.people, _cast.get(who, {}).get("look", ""))
	if model == 0:
		push_warning("[crew] нет модели для " + who)
		return 0
	var at := pos * U.STUD
	for other: Variant in people.near(at, TWIN): # прохожий с той же внешностью не нужен
		if other.model == model and not other.story:
			people.despawn(other.id)
	var spawn := {keep = true, story = true, safe = not opts.has("health"), stat = STAT, wear = Logic.wear(_cast, who)}
	if opts.has("health"): # health это настоящие очки: урон умножается на weakness
		spawn.hp = opts.health * NpcStats.LIST[STAT].weakness
	var id: int = people.spawn(model, at, spawn)
	if id == 0:
		return 0
	members[who] = {id = id, car = null, seat = -1}
	var brain := game.sys("brain")
	if brain:
		brain.hold(id, {punch = opts.get("punch", 1.0)})
	if look != null:
		people.face(id, look * U.STUD)
	return id


## driver: за руль; иначе заднее правое сиденье
func seat(who: String, car: Object, driver := false) -> void:
	var index: int = car.driver_seat()
	if not driver:
		var best := -INF
		for i in car.seats.size():
			var at: Vector3 = car.seats[i].pos
			if not car.seats[i].driver and at.z * 10.0 + at.x > best:
				best = at.z * 10.0 + at.x
				index = i
	var id := npc_id(who)
	if id == 0:
		id = put(who, car.seat_position(index) / U.STUD)
	if id == 0:
		return
	members[who].car = car
	members[who].seat = index
	_sync()


func seated(who: String) -> bool:
	return members.has(who) and members[who].car != null


func play(who: String, anim: String) -> void:
	var id := npc_id(who)
	if id:
		game.sys("people").play(id, anim)


func remove(who: String) -> void:
	if not members.has(who):
		return
	var id: int = members[who].id
	members.erase(who)
	var brain := game.sys("brain")
	if brain:
		brain.release(id)
	var people := game.sys("people")
	if people:
		people.despawn(id)


## сделать при общей уборке главы; ключ не даёт копить одно и то же
func on_clear(key: String, fn: Callable) -> void:
	_after[key] = fn


func clear() -> void:
	for who: String in members.keys():
		remove(who)
	var after := _after
	_after = {}
	for fn: Callable in after.values():
		fn.call()


func _sync() -> void:
	var people := game.sys("people")
	for who: String in members:
		var m: Dictionary = members[who]
		if m.car == null:
			continue
		if not is_instance_valid(m.car): # машину убрали
			m.car = null
			continue
		var car: Node3D = m.car
		var id: int = m.id
		people.place(id, car.seat_position(m.seat) - Vector3(0, U.STUD, 0), car.global_rotation.y)
		people.play(id, "sit")


func _physics_process(_dt: float) -> void:
	_sync()
