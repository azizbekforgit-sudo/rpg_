class_name ShopStock
extends Node3D
## Сколько чего на полках. Места всех 22 тысяч штук считаются один раз в фоне; рисует их ShopHall через MultiMesh:
## одна сетка на пару «отдел + товар», вблизи подробная, дальше простая.
## Участок (run) отдаёт штуки в своём порядке: сначала спереди и сверху, от середины к краям. put_back идёт тем же порядком назад.

const NONE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO) ## взятая штука: нулевой размер
const REFILL := 120.0 ## с: пустой участок наполняется сам, если никто не смотрит
const REFILL_FAR := 6.0 ## м до героя

class Group:
	var id := "" ## товар
	var rows := PackedFloat32Array() ## все места, 12 чисел на штуку, оси магазина. После расчёта не меняется
	var runs := PackedInt32Array()
	var box := AABB()
	var multi: MultiMesh ## пока зал собран

class Run:
	var group: Group
	var order := PackedInt32Array() ## номера мест в group.rows по порядку выдачи
	var taken := 0
	var empty_at := 0.0

var shop: Shop
var groups: Array[Group] = []
var _runs: Array[Run] = []
var _task := -1
var _clock := 0.0
var _wait := 0.0


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## начать расчёт в фоне
func prepare() -> void:
	if _runs.is_empty() and _task < 0:
		_task = WorkerThreadPool.add_task(_count.bind(Game.quality == "phone"))


func ready_now() -> bool:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	return _task < 0 and not _runs.is_empty()


## расчёт нужен прямо сейчас: дождаться или сделать
func _need() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _runs.is_empty():
		_count(Game.quality == "phone")


## в фоне: читает только shop.data, пишет поля, которые до конца расчёта никто не трогает
func _count(phone: bool) -> void:
	var by := {}
	var made: Array[Run] = []
	var list: Array[Group] = []
	var rng := RandomNumberGenerator.new()
	for i in shop.data.runs.size():
		var r: Dictionary = shop.data.runs[i]
		var key: String = r.p + "|" + r.zone
		if not by.has(key):
			var fresh := Group.new()
			fresh.id = r.p
			by[key] = fresh
			list.append(fresh)
		var g: Group = by[key]
		g.runs.append(i)
		var run := Run.new()
		run.group = g
		var b := Basis(Vector3.UP, deg_to_rad(r.yaw))
		var lie := Basis(Vector3.RIGHT, -PI / 2) if r.lay > 0 else Basis.IDENTITY
		var from := Vector3(r.at[0], r.at[1], r.at[2])
		var loose: bool = r.jitter > 0
		var hi := int(r.hi)
		var deep := int(r.deep)
		var rows: Array[PackedInt32Array] = [] ## [слой * deep + ряд] -> номера мест
		rng.seed = hash(str(r.at))
		for u in hi:
			for k in deep:
				var line := PackedInt32Array()
				for n in int(r.n) - (u if loose else 0):
					var half := u * 0.5 if loose else 0.0
					var p := from + b * Vector3((n + half) * r.step, u * r.up, -k * r.back)
					var turn := b
					if loose:
						p += Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * r.jitter
						turn = b * Basis(Vector3.UP, rng.randf_range(-2, 2))
					# телефон: один ряд в глубину, верхние слои через одну штуку
					if phone and (k > 0 or u > 0 and (n + u) % 2 == 1):
						continue
					line.append(g.rows.size() / 12)
					Streamed.put(g.rows, Transform3D(turn * lie, p))
				rows.append(line)
		if loose: # россыпь: пока цел верхний слой, нижний не трогаем
			for u in range(hi - 1, -1, -1):
				for k in deep:
					run.order.append_array(_from_middle(rows[u * deep + k]))
		else:
			for k in deep:
				for u in range(hi - 1, -1, -1):
					run.order.append_array(_from_middle(rows[u * deep + k]))
		made.append(run)
	for g in list:
		var low := Vector3(INF, INF, INF)
		var high := -low
		for o in range(0, g.rows.size(), 12):
			var p := Vector3(g.rows[o + 3], g.rows[o + 7], g.rows[o + 11])
			low = low.min(p)
			high = high.max(p)
		g.box = AABB(low, high - low).grow(0.4)
	groups = list
	_runs = made


## середина, правее, левее, ещё правее...
static func _from_middle(line: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var middle := line.size() / 2
	for i in range(0, line.size() + 1):
		if middle + i < line.size():
			out.append(line[middle + i])
		if i > 0 and middle - i >= 0:
			out.append(line[middle - i])
	return out


static func _place(rows: PackedFloat32Array, i: int) -> Transform3D:
	var o := i * 12
	return Transform3D(Basis(Vector3(rows[o], rows[o + 4], rows[o + 8]), Vector3(rows[o + 1], rows[o + 5], rows[o + 9]), Vector3(rows[o + 2], rows[o + 6], rows[o + 10])),
		Vector3(rows[o + 3], rows[o + 7], rows[o + 11]))


func _run(run: int) -> Run:
	_need()
	return _runs[run] if run >= 0 and run < _runs.size() else null


func full(run: int) -> int:
	var r := _run(run)
	return r.order.size() if r else 0


func left(run: int) -> int:
	var r := _run(run)
	return r.order.size() - r.taken if r else 0


## {id, from: место в мире, run} или {}, если пусто
func take(run: int) -> Dictionary:
	var r := _run(run)
	if r == null or r.taken >= r.order.size():
		return {}
	var i := r.order[r.taken]
	r.taken += 1
	if r.taken == r.order.size():
		r.empty_at = _clock
	if r.group.multi:
		r.group.multi.set_instance_transform(i, NONE)
	return {id = r.group.id, from = shop.xf * _place(r.group.rows, i), run = run}


func put_back(run: int) -> void:
	var r := _run(run)
	if r == null or r.taken == 0:
		return
	r.taken -= 1
	if r.group.multi:
		var i := r.order[r.taken]
		r.group.multi.set_instance_transform(i, _place(r.group.rows, i))


func fill(run: int) -> void:
	for i in full(run) - left(run):
		put_back(run)


func empty_runs() -> Array:
	_need()
	var out: Array = []
	for i in _runs.size():
		if _runs[i].taken > 0 and _runs[i].taken >= _runs[i].order.size():
			out.append(i)
	return out


## место штуки, которую отдаст take (мир); участок пуст: место последней
func next(run: int) -> Transform3D:
	var r := _run(run)
	if r == null or r.order.is_empty():
		return shop.xf
	return shop.xf * _place(r.group.rows, r.order[mini(r.taken, r.order.size() - 1)])


## MultiMesh группы со всеми штуками, кроме взятых. Зовёт ShopHall
func build(g: Group, look: Mesh) -> MultiMesh:
	var rows := g.rows.duplicate()
	for n in g.runs:
		var r := _runs[n]
		for t in r.taken:
			var o := r.order[t] * 12
			for k in 12:
				rows[o + k] = 0.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = look
	mm.instance_count = rows.size() / 12
	mm.buffer = rows
	mm.custom_aabb = g.box
	g.multi = mm
	return mm


## зал убрали: к следующему приходу полки полные
func drop() -> void:
	for g in groups:
		g.multi = null
	for r in _runs:
		r.taken = 0


func _process(dt: float) -> void:
	_clock += dt
	_wait -= dt
	if _wait > 0.0 or shop.game == null or not shop.built():
		return
	_wait = 5.0
	var focus := shop.game.focus()
	var camera := get_viewport().get_camera_3d()
	for run: int in empty_runs():
		if _clock - _runs[run].empty_at < REFILL:
			continue
		var at := next(run).origin
		if focus and focus.global_position.distance_to(at) < REFILL_FAR or camera and camera.is_position_in_frustum(at):
			continue
		fill(run)
