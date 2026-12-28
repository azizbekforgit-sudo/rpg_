class_name BuildPorters
extends Node
## Рабочие носят груз по доске: штабель у машины <-> кузов. Ведём их сами по точкам, мозг в это время их держит.
## Вокруг машины ходят по углам (detour.gd). На доске и в кузове один человек, остальные ждут внизу.

# ===== что можно крутить =====
const EMPTY := 3.0 ## м/с налегке
const LOADED := 2.4 ## м/с с ношей
const TAKE := 0.45 ## с: взять или положить
const LIMIT := 40.0 ## с: дольше не ждём, остаток переносится разом
const ARMS := {LeftShoulder = Vector3(52, 0, 0), RightShoulder = Vector3(52, 0, 0), LeftElbow = Vector3(38, 0, 0), RightElbow = Vector3(38, 0, 0)}
## что в руках вместо тяжёлого груза: вещь и размер. Поддон кирпича или пачку арматуры человек один не унесёт
const HAND := {load_brick = ["stack", 1.0], load_rebar = ["pipes", 1.0], load_slab = ["load_slab", 0.4], load_window = ["load_window", 0.6],
	load_trash = ["load_trash", 0.55], load_scaf = ["load_scaf", 0.6]}
# ==============================

var site: BuildSite
var ramp: TruckRamp
var where := 0
var loading := false ## из штабеля в кузов
var limit := LIMIT ## 0: без предела
var wait_hero := false ## герой носит по той же доске

var _items: Array = [] ## [{bed, pile, what, state: 0 лежит, 1 в руках, 2 на месте}], по порядку
var _men: Array = [] ## [{id, k, steps, pause, item, load}]
var _drop := Vector3.ZERO ## где стоять у штабеля
var _extra: Array = [] ## штабель и доска: обходить
var _side := 1.0 ## с какой стороны доски ждать
var _busy := 0 ## кто сейчас на доске или в кузове
var _t := 0.0


func _init() -> void:
	process_priority = 10 # руки кладём после того, как npc_view поставил позу


## items: [{bed: вещь в кузове, pile: она же в штабеле, what: имя модели}]
func begin(ids: Array, items: Array, drop: Vector3, pile_box := {}) -> void:
	_items = items
	_drop = drop
	_extra = [ramp.board_box()]
	if not pile_box.is_empty():
		_extra.append(pile_box)
	for i: Dictionary in _items:
		i.state = 0
		i.bed.visible = not loading
		i.pile.visible = loading
	_side = -1.0 if ramp.truck.to_local(drop).x > 0.2 else 1.0
	if not _free(_gate(0)):
		_side = -_side
	for k in ids.size():
		_men.append({id = int(ids[k]), k = k, steps = [], pause = 0.0, item = -1, load = null, turn = 0.0})
		_round(_men[-1])


func done() -> bool:
	return _items.all(func(i: Dictionary) -> bool: return i.state == 2)


## всё на месте, и с доски все сошли
func finished() -> bool:
	return done() and _busy == 0


## сколько уже перенесли
func moved() -> int:
	return _items.filter(func(i: Dictionary) -> bool: return i.state == 2).size()


## кончить: недонесённое снова там, где лежало, люди на земле
func stop() -> void:
	for m: Dictionary in _men:
		_empty_hands(m)
		if m.item >= 0 and _items[m.item].state == 1:
			_items[m.item].state = 0
			_lie(_items[m.item])
		var people := _people()
		var n: Variant = people.get_npc(m.id) if people else null
		if n != null:
			people.play(m.id, "")
			if _busy == m.id: # доски и пола кузова сейчас не станет
				people.place(m.id, ramp.foot(), n.yaw)
	_men.clear()
	_busy = 0


func _exit_tree() -> void:
	if not _men.is_empty():
		stop()


# ---------- круг одного рабочего ----------

func _people() -> Node:
	return site.game.sys("people") if site and site.game else null


## место ожидания у низа доски: сбоку, чтобы идущему вниз не мешать
func _gate(k: int) -> Vector3:
	return ramp.beside(_side * (0.9 + 0.7 * k), ramp.foot_z() + 0.5)


func side() -> float:
	return _side


func _free(p: Vector3) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = p + Vector3.UP * 0.9
	q.collision_mask = Layers.SOLID_MASK
	return ramp.truck.get_world_3d().direct_space_state.intersect_point(q, 1).is_empty()


func _round(m: Dictionary) -> void:
	m.item = -1
	for i in _items.size():
		if _items[i].state == 0 and not _men.any(func(o: Dictionary) -> bool: return o.item == i):
			m.item = i
			break
	if m.item < 0: # носить больше нечего: в сторону от доски
		m.steps = [["way", _gate(m.k)]]
		return
	var up: Array = [ramp.foot()] + _stand(_items[m.item].bed)
	var down := up.duplicate()
	down.reverse()
	down.remove_at(0)
	if loading:
		m.steps = [["way", _drop], ["take", _items[m.item].pile], ["way", _gate(m.k)], ["lock"], ["line", up], ["put", _items[m.item].bed], ["line", down], ["free"]]
	else:
		m.steps = [["way", _gate(m.k)], ["lock"], ["line", up], ["take", _items[m.item].bed], ["line", down], ["free"], ["way", _drop], ["put", _items[m.item].pile]]


## откуда достать вещь в кузове: за её задним краем. Вещь у самого края: прямо с доски
func _stand(bed: MeshInstance3D) -> Array:
	var back := (bed.transform * bed.mesh.get_aabb()).end.z + 0.35
	if back > TruckRamp.EDGE - 0.1:
		return [ramp.on_board(back)]
	return [ramp.top(), ramp.inside(clampf(bed.position.x, -0.3, 0.3), back)]


## путь по земле: сначала вокруг всего, что стоит, и обязательно вокруг машины
func way(from: Vector3, to: Vector3) -> Array:
	var car := BuildDetour.car_box(ramp.truck)
	var points := site.way(where, from, to, _extra)
	return points if BuildDetour.clear(BuildDetour.push_out(from, [car]), points, car) else BuildDetour.path(from, to, [car])


## зовёт задача каждый шаг
func tick(dt: float) -> void:
	if ramp == null or not ramp.up:
		return
	_t += dt
	var people := _people()
	if people == null:
		return
	for m: Dictionary in _men.duplicate():
		var n: Variant = people.get_npc(m.id)
		if n == null: # человека убрали: вещь понесёт другой
			_lose(m)
			continue
		_step(m, n, people, dt)
	if not done() and (limit > 0.0 and _t > limit or _men.is_empty()):
		print("[build] носильщики не успели за %.0f с: перенесли %d из %d, остальное разом" % [_t, moved(), _items.size()])
		for m: Dictionary in _men:
			_empty_hands(m)
			m.item = -1
			m.pause = 0.0
			people.play(m.id, "")
			m.steps = [["line", _way_down(people.get_npc(m.id).pos)], ["free"]] if _busy == m.id else []
		for i: Dictionary in _items:
			i.state = 2
			_lie(i)


## из кузова на землю
func _way_down(from: Vector3) -> Array:
	return [ramp.top(), ramp.foot()] if ramp.truck.to_local(from).z < TruckRamp.EDGE else [ramp.foot()]


func _lose(m: Dictionary) -> void:
	_empty_hands(m)
	if m.item >= 0 and _items[m.item].state == 1:
		_items[m.item].state = 0
		_lie(_items[m.item])
	if _busy == m.id:
		_busy = 0
	_men.erase(m)
	for o: Dictionary in _men: # кто уже отдыхал, снова за дело
		if o.item < 0:
			_round(o)


## вещь видна там, где она сейчас
func _lie(i: Dictionary) -> void:
	i.bed.visible = i.state == (2 if loading else 0)
	i.pile.visible = i.state == (0 if loading else 2)


func _step(m: Dictionary, n: Variant, people: Node, dt: float) -> void:
	if m.steps.is_empty():
		if m.item >= 0:
			_round(m)
		return
	var s: Array = m.steps[0]
	match s[0]:
		"way":
			m.steps[0] = ["line", way(n.pos, s[1])]
		"lock":
			if _busy != 0 or wait_hero and ramp.hero_on():
				people.face(m.id, ramp.foot())
				return
			_busy = m.id
			m.steps.pop_front()
		"free":
			_busy = 0
			m.steps.pop_front()
		"line":
			_walk(m, n, people, dt)
		"take", "put":
			if m.pause == 0.0:
				people.face(m.id, (s[1] as Node3D).global_position)
				if s[0] == "take":
					people.play(m.id, "arrange")
			m.pause += dt
			if m.pause < TAKE:
				return
			m.pause = 0.0
			people.play(m.id, "")
			m.steps.pop_front()
			var item: Dictionary = _items[m.item]
			item.state = 1 if s[0] == "take" else 2
			_lie(item)
			if s[0] == "take":
				_fill_hands(m, item.what)
			else:
				_empty_hands(m)
			var sounds: Node = site.game.sys("sounds")
			if sounds:
				sounds.play("land", n.pos, 0.35 if s[0] == "take" else 0.55)
	if _busy == m.id: # на доске пол ищем каждый кадр, иначе ноги отстают от подъёма
		var got: Object = people.view.shown(m.id) if people.get("view") else null
		if got:
			got.ray_left = 0.0


func _walk(m: Dictionary, n: Variant, people: Node, dt: float) -> void:
	var points: Array = m.steps[0][1]
	var left: float = (LOADED if m.load != null else EMPTY) * dt
	var at: Vector3 = n.pos
	var yaw: float = n.yaw
	while left > 0.0 and not points.is_empty():
		var d: Vector3 = points[0] - at
		if _busy != m.id: # по земле высоту держит npc_view
			d.y = 0.0
		if Vector2(d.x, d.z).length() > 0.02:
			yaw = atan2(-d.x, -d.z)
		if d.length() <= left:
			left -= d.length()
			at += d
			points.pop_front()
		else:
			at += d.normalized() * left
			left = 0.0
	people.place(m.id, at, yaw)
	if points.is_empty():
		m.steps.pop_front()


# ---------- ноша ----------

func _fill_hands(m: Dictionary, what: String) -> void:
	var look: Array = HAND.get(what, [what, 1.0])
	var one := site.prop(look[0])
	one.scale = Vector3.ONE * float(look[1])
	var box := one.mesh.get_aabb() if one.mesh else AABB()
	if box.size.z > box.size.x: # длинное несут поперёк
		one.rotation.y = PI / 2.0
	var deep := minf(box.size.x, box.size.z) * float(look[1])
	one.position = Vector3(0, 0.9, -0.3 - deep / 2.0)
	m.load = Node3D.new()
	m.load.top_level = true
	m.load.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.load.add_child(one)
	add_child(m.load)


func _empty_hands(m: Dictionary) -> void:
	if is_instance_valid(m.load):
		m.load.queue_free()
	m.load = null


## вещь и руки едут за нарисованной фигурой
func _process(_dt: float) -> void:
	var people := _people()
	for m: Dictionary in _men:
		if m.load == null or people == null:
			continue
		var n: Variant = people.get_npc(m.id)
		if n == null:
			continue
		var got: Object = people.view.shown(m.id) if people.get("view") else null
		if got == null:
			m.load.global_transform = Transform3D(Basis(Vector3.UP, n.yaw), n.pos)
			continue
		m.load.global_transform = Transform3D(Basis(Vector3.UP, got.root.global_rotation.y), got.root.global_position)
		m.load.visible = got.root.visible
		var sk: Skeleton3D = got.skeleton
		for joint: String in ARMS:
			var b := sk.find_bone(joint)
			if b >= 0:
				sk.set_bone_pose_rotation(b, Quaternion(Basis.from_euler((ARMS[joint] as Vector3) * PI / 180.0, EULER_ORDER_XYZ)))
