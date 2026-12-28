class_name SchoolGuard
extends Node
## Охранник у стола в вестибюле ближайшей единой школы (SchoolStd). Один на весь город: появляется рядом с героем, вдали уходит.

const SHOW := 45.0 ## м до поста
const HIDE := 60.0
const LOOK := 6.0 ## м: поворачивается к герою
const POST := Vector3(-3.5, SchoolStd.LOW, 5.2) ## сбоку от стола, в осях школы
const EVERY := 0.4

var game: Game
var npc := 0
var _school := {}
var _left := 0.0


static func post(school: Dictionary) -> Vector3:
	return SchoolStd.point(school, POST)


func _process(dt: float) -> void:
	_left -= dt
	if _left > 0.0:
		return
	_left = EVERY
	if game == null or not game.is_ready or game.focus() == null or game.sys("people") == null:
		return
	var people: Node = game.sys("people")
	var brain: Node = game.sys("brain")
	var me := game.focus().global_position
	if npc != 0 and (people.get_npc(npc) == null or me.distance_to(post(_school)) > HIDE):
		if brain:
			brain.release(npc)
		people.despawn(npc)
		npc = 0
	if npc == 0:
		for s: Dictionary in SchoolStd.all():
			if me.distance_to(post(s)) < SHOW:
				_school = s
				var models: Array = people.service_models("guard")
				npc = people.spawn(models[0] if not models.is_empty() else 0, post(s), {keep = true, story = true, safe = true})
				if npc != 0 and brain:
					brain.hold(npc)
				break
	if npc == 0:
		return
	var n: Variant = people.get_npc(npc)
	if n.hp > 0 and n.pos.distance_to(post(_school)) > 1.0: # толкнули
		people.place(npc, post(_school), n.yaw)
	people.face(npc, me if me.distance_to(n.pos) < LOOK else SchoolStd.point(_school, Vector3(0, 0, 20)))
