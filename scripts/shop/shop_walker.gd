class_name ShopWalker
extends RefCounted
## Один человек в магазине: идёт по точкам, уступает дорогу, держит позу. От него покупатель (shop_buyer.gd) и работник (shop_staff.gd).
## Ходит сам people.gd, здесь только куда и как быстро.

const NEAR := 0.2 ## м: дошёл
const ASIDE := 0.25 ## м: на столько расходятся со встречным, дальше уже полка
const AHEAD := 1.1 ## м: человек впереди, пора притормозить
const CART_AHEAD := 0.9 ## м: с тележкой ещё дальше
const BESIDE := 0.45 ## м вбок: он на моём пути
const PATIENCE := 3.0 ## с: столько уступает, потом обходит
const GRACE := 2.0
const SCARY := ["Flee", "Fight", "Cower", "HandsUp"]

var folk: Node
var id := 0
var cart: Node3D = null
var pushing := false ## тележка едет впереди, её ручка у рук
var points: Array = []
var speed := 1.4
var walk_t := 0.0 ## с в этом пути
var limit := 0.0 ## с: за столько должен дойти
var held := false ## стоит и уступает
var _wait := 0.0
var _go_until := -INF ## уступал слишком долго: до этого времени идёт
var _pose := ""


func npc() -> Variant:
	return folk.people.get_npc(id) if id > 0 else null


## скелет на экране или null
func skeleton() -> Skeleton3D:
	var seen: Variant = folk.people.view.shown(id) if folk.people.view else null
	return seen.skeleton if seen else null


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func at(pos: Vector3, near := NEAR) -> bool:
	var n: Variant = npc()
	return n != null and flat(n.base, pos) <= near


# ---------- ходьба ----------

func go(way: Array, pace := 0.0) -> void:
	points = way.duplicate()
	walk_t = 0.0
	limit = 0.0
	var n: Variant = npc()
	if n == null or points.is_empty():
		return
	speed = pace if pace > 0.0 else folk.pace(n, cart != null)
	var from: Vector3 = n.base
	for p: Vector3 in points:
		limit += flat(from, p)
		from = p
	limit = limit / maxf(speed, 0.1) * 2.0 + 8.0
	folk.people.move_to(id, points, speed)


func goal() -> Vector3:
	var n: Variant = npc()
	return points[-1] if not points.is_empty() else (n.base if n else Vector3.ZERO)


## шаг пути: true, когда дошёл или вышло время
func arrived(dt: float) -> bool:
	if points.is_empty():
		return true
	var n: Variant = npc()
	if at(points[-1]):
		points = []
		folk.people.stop(id)
		return true
	walk_t += dt
	if walk_t > limit:
		points = []
		return true
	if not folk.people.moving(id): # путь сорвали разговор или испуг: дальше от этого места
		var left: Vector3 = points[-1]
		var way: Array = folk.route(n.base, left)
		folk.people.move_to(id, way, speed)
	_yield(n, dt)
	return false


## уступить: идущему впереди и тому, кто пересекает путь. Встречные расходятся вправо сами (people._avoid)
func _yield(n: Variant, dt: float) -> void:
	var fwd := Vector3(-sin(n.yaw), 0, -cos(n.yaw))
	var reach := AHEAD + (CART_AHEAD if pushing else 0.0)
	held = false
	var hero := false
	if folk.clock >= _go_until:
		for o: Variant in folk.around(n, reach):
			var d := Vector3(o.pos.x - n.pos.x, 0, o.pos.z - n.pos.z)
			var along := d.dot(fwd)
			if along <= 0.1 or absf(d.dot(Vector3(-fwd.z, 0, fwd.x))) > BESIDE:
				continue
			var his := Vector3(-sin(o.yaw), 0, -cos(o.yaw))
			if o.id < 0:
				held = true
				hero = true
			elif o.moved > 0.05 and (his.dot(fwd) > 0.3 or (his.dot(fwd) > -0.6 and o.id < id)):
				held = true
	if held:
		var was := _wait
		_wait += dt
		if hero and was < 1.2 and _wait >= 1.2:
			folk.talk.say(id, "s_excuse")
		if _wait >= PATIENCE:
			_wait = 0.0
			_go_until = folk.clock + GRACE
			held = false
	else:
		_wait = 0.0
	n.speed = 0.0 if held else speed
	if held:
		n.progress_at = folk.people.now() # стоит нарочно, а не застрял


func halt() -> void:
	points = []
	folk.people.stop(id)


## лицом в сторону dir (мир)
func turn(dir: Vector3) -> void:
	var n: Variant = npc()
	if n and dir.length() > 0.01:
		folk.people.face(id, n.pos + dir.normalized())


# ---------- поза ----------

## поза по кругу: зовут каждый шаг, скелет мог появиться только что
func pose(name_: String) -> void:
	var clips: Node = folk.clips()
	var sk := skeleton()
	if clips == null or sk == null:
		return
	if name_ == "":
		if _pose != "" and clips.playing(sk) == _pose:
			clips.stop(sk)
	elif clips.playing(sk) != name_:
		clips.play(sk, name_)
	_pose = name_


## ладони на ручке тележки; null: отпустил
func hands(on: Node3D) -> void:
	var clips: Node = folk.clips()
	var sk := skeleton()
	if clips and sk and clips.has_method("grip"):
		clips.grip(sk, on)


## движение один раз
func act(name_: String, point: Variant = null) -> void:
	var clips: Node = folk.clips()
	var sk := skeleton()
	if clips == null or sk == null:
		return
	clips.play(sk, name_)
	if point != null and clips.has_method("reach"):
		clips.reach(sk, point)


func still() -> void:
	var clips: Node = folk.clips()
	var sk := skeleton()
	if clips and sk:
		clips.stop(sk)
	hands(null)
