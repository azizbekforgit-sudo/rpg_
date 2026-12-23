class_name CrimeDirector
extends RefCounted
## Преступники (server/Services/CrimeDirector.luau): карманник и угонщик. Игрок один.

const PLAYERS_PER := 3
const PAUSE := [180.0, 360.0]
const SEE_DIST := 60.0 ## кто-то должен это увидеть
const SPAWN_SAFE := 15.0
const NEWBIE := 120.0 ## с в игре
const VICTIM_DIST := 30.0
const GRAB_DIST := 1.5
const FOLLOW := [5.0, 8.0]
const FOLLOW_LIMIT := 30.0
const CHASE_TIME := 60.0
const GONE_AFTER := 25.0

var enabled := true
var brain: Object
var jobs := {} ## criminal id -> дело
var outlaws := {} ## кто схватил и убегает: полиция гонится
var _next := 0.0


func _init(mind: Object) -> void:
	brain = mind
	_next = brain.now() + _between(PAUSE)
	brain.bus.raw.connect(on_stimulus)


func _between(range_: Array) -> float:
	return range_[0] + (range_[1] - range_[0]) * brain.random()


## у этой точки есть зритель, игрок не новичок и это не спавн
func _allowed(pos: Vector3) -> bool:
	if Game.SPAWN.distance_to(pos) < SPAWN_SAFE or not brain.player:
		return false
	return brain.player.global_position.distance_to(pos) <= SEE_DIST and brain.now() >= NEWBIE


func _victim_for(pos: Vector3) -> Variant:
	var best: Variant = null
	var bd := VICTIM_DIST
	for n: Variant in brain.people.list():
		var d: float = n.pos.distance_to(pos)
		if d <= bd and n.stat not in ["criminal", "cop", "guard", "medic"] and n.state in ["Walk", "Job"] and _allowed(n.pos):
			best = n
			bd = d
	return best


func _release(id: int) -> void:
	if jobs.erase(id):
		brain.direct(id, false)
		outlaws.erase(id)


func _begin() -> bool:
	if not brain.player or brain.now() < NEWBIE:
		return false
	var victim: Variant = _victim_for(brain.player.global_position)
	if victim == null:
		return false
	var id: int = _spawn_criminal(victim.pos)
	if not id:
		return false
	brain.direct(id, true)
	jobs[id] = {victim = victim.id, from = brain.now(), follow = _between(FOLLOW), stage = "follow", move_at = 0.0, rewarded = false}
	return true


## из-за угла: узел тротуара рядом, не на глазах вплотную
func _spawn_criminal(pos: Vector3) -> int:
	var models: Array = brain.people.service_models("criminal")
	if models.is_empty():
		return 0
	for i in 10:
		var a: float = brain.random() * TAU
		var r: float = 15.0 + 10.0 * brain.random()
		var node := FootGraph.nearest(pos + Vector3(cos(a), 0, sin(a)) * r)
		if node and brain.player.global_position.distance_to(FootGraph.pos[node]) > 20.0:
			return brain.people.spawn(models.pick_random(), FootGraph.pos[node], {role = "criminal", ejected = true})
	return 0


func _step_job(id: int, job: Dictionary) -> void:
	var n: Variant = brain.people.get_npc(id)
	if n == null or n.state == "Down":
		_release(id)
		return
	var t: float = brain.now()
	if job.stage == "escape":
		if t - job.at >= GONE_AFTER and brain.unseen(n):
			_release(id)
			brain.despawn(n)
		elif t - job.at >= CHASE_TIME:
			_release(id)
		return
	# ударили или напугали до кражи: передумал
	var victim: Variant = brain.people.get_npc(job.victim)
	if n.state != "Walk" or t - job.from > FOLLOW_LIMIT or victim == null or victim.state == "Down":
		_release(id)
		return
	if victim.pos.distance_to(n.pos) <= GRAB_DIST and t - job.from >= job.follow:
		outlaws[id] = true
		job.grabbed = t
		job.stage = "escape"
		job.at = t
		# кража: та же обида, что за угон; жертва гонится или зовёт по характеру
		brain.bus.emit("carjack", victim.pos, {source = {kind = "npc", id = id}, victim = {kind = "npc", id = job.victim}})
		brain.force(n, "Flee", {pos = victim.pos})
	elif t >= job.move_at:
		job.move_at = t + 0.5
		var path: Array = brain.route(n, victim.pos)
		brain.move(n, path if not path.is_empty() else [victim.pos], 7.0 * U.STUD)


## игрок остановил убегающего кулаками: награда один раз за преступника
func on_stimulus(s: Dictionary) -> void:
	if s.kind != "hit" or s.victim.get("kind") != "npc" or s.source.get("kind") != "player":
		return
	var job: Dictionary = jobs.get(s.victim.id, {})
	if job.get("stage") == "escape" and not job.rewarded and brain.now() - job.grabbed <= CHASE_TIME:
		job.rewarded = true
		brain.good_citizen()


func step() -> void:
	if not enabled:
		return
	for id: int in jobs.keys():
		_step_job(id, jobs[id])
	if brain.now() >= _next and jobs.size() < ceili(1.0 / PLAYERS_PER) and _begin():
		_next = brain.now() + _between(PAUSE)
