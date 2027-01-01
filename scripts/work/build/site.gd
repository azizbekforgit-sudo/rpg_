class_name BuildSite
extends Node3D
## Три стройплощадки: лагерь прораба, дом, который растёт, рабочие и жители. Создаёт Work, задачи стройки берут всё отсюда.
## Модели и числа: assets/work/build (пишет tools/work/build/build.py). Точки в осях площадки: x от ворот, z от дома, метры.
## Память дома i: work.memo("house0") = {pts: очки, color: номер цвета или -1, wall: сколько кирпичей в стенке}.

const DIR := "res://assets/work/build/"
# ===== что можно крутить =====
const PER_STAGE := 4 ## очков на ступень
const LAST := 12 ## последняя ступень: 9 готовый дом, 10–12 двор
const DONE := 9
const NEAR := 190.0 ## м от площадки: ближе дом подробный, дальше простой
const SOLID := 110.0 ## м: ближе стены настоящие
const KEEP := 40.0 ## м запаса, чтобы не мигало
const CROWD := 65.0 ## м: ближе на площадке есть рабочие
const CROWD_GONE := 95.0
const WORK_HOURS := [6.5, 20.5]
const HERE := 45.0 ## м от середины: герой на этой площадке
const BRICKS := 36 ## кирпичей в одной стенке
const ROW := 6 ## кирпичей в ряду
const JIB_TURN := 0.05 ## рад/с: стрела крана
const CLAP := 5.0 ## с: хлопают новой ступени
const COLORS := [Color("ecd2a0"), Color("9fc4de"), Color("d99a78")] ## песочный, голубой, терракотовый
const RAW := Color("b4684a") ## кирпич до штукатурки
const PLASTER := Color("c9c5bb")
# ==============================
const BUILDERS := [11, 65, 72, 96, 131]
const FOLK := [28, 27, 41, 107]
const JOBS := ["hammer", "sweep", "arrange"]

var work: Work
var game: Game
var data := {}
var forklift: Node3D ## только на главной; едет в задаче haul
var fork: Node3D
var last_haul := -1 ## куда только что привезли груз

var _sites: Array = [] ## {xf, node, camp, house, far, body, stage, shown, solid, drum, bricks, paint, jib, people, clap}
var _meshes := {} ## файл -> {имя: Mesh}
var _mats := {}
var _paints: Array = [] ## материал стен: кирпич, штукатурка, три цвета
var _piles: Array = [] ## привезённое лежит, пока герой рядом
var _offers := 0 ## номер вопроса «Ещё рейс?»
const OFFER_FOR := 12.0 ## с: дольше вопрос не висит
var _left := 0.0
var _dark := -1.0


func _init() -> void:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "place.json")) if FileAccess.file_exists(DIR + "place.json") else null
	data = got if got is Dictionary else {}
	for s: Dictionary in data.get("sites", []):
		_sites.append({xf = Transform3D(Basis(Vector3.UP, deg_to_rad(float(s.yaw))), Vector3(s.x, 0, s.z)), stage = -1, people = [], folk = [], clap = 0.0, busy = false, solid = false, close = false})


func start() -> void:
	if data.is_empty():
		push_error("[build] нет place.json")
		return
	for i in _sites.size():
		_build(i)
	if work:
		work.task_ended.connect(_on_task)


# ---------- где что ----------

func count() -> int:
	return _sites.size()


func xf(i: int) -> Transform3D:
	return _sites[i].xf


## точка площадки: имя из points или [x, z], [x, y, z]
func at(i: int, p: Variant) -> Vector3:
	var a: Array = data.points[p] if p is String else p
	return xf(i) * (Vector3(a[0], a[1], a[2]) if a.size() > 2 else Vector3(a[0], 0.1, a[1]))


## поворот в осях площадки (градусы) -> мир (радианы)
func yaw(i: int, deg: float) -> float:
	return wrapf(xf(i).basis.get_euler().y + deg_to_rad(deg), -PI, PI)


## точка мира -> оси площадки
func local(i: int, pos: Vector3) -> Vector3:
	return xf(i).affine_inverse() * pos


## площадка, на которой стоит точка, или -1
func here(pos: Vector3) -> int:
	for i in _sites.size():
		if xf(i).origin.distance_to(pos) < HERE:
			return i
	return -1


## где работать: там, где герой уже стоит, иначе где сказано в варианте
func pick(want: int) -> int:
	var me := game.focus() if game else null
	var now := here(me.global_position) if me and me.is_inside_tree() else -1
	return now if now >= 0 else clampi(want, 0, _sites.size() - 1)


func solids(part_: String) -> Array:
	return data.get("solids", {}).get(part_, [])


# ---------- память дома ----------

func house(i: int) -> Dictionary:
	var got: Variant = work.memo("house%d" % i) if work else null
	return got if got is Dictionary else {pts = 0, color = -1, wall = 0}


func stage(i: int) -> int:
	return stage_of(int(house(i).pts))


static func stage_of(points: int) -> int:
	return clampi(points / PER_STAGE, 0, LAST)


## сделанная задача: очко дому. Отдаёт, сменилась ли ступень
func add(i: int, n := 1) -> bool:
	var h := house(i).duplicate()
	var was := stage_of(int(h.pts))
	h.pts = mini(int(h.pts) + n, LAST * PER_STAGE)
	_keep(i, h)
	if stage_of(int(h.pts)) == was:
		return false
	_grow(i)
	return true


func _keep(i: int, h: Dictionary) -> void:
	if work:
		work.memo("house%d" % i, h)


func set_color(i: int, color: int) -> void:
	var h := house(i).duplicate()
	h.color = color
	_keep(i, h)
	_repaint(i)


## какому дому нужна покраска: крыша есть, цвет не выбран. -1: никакому
func to_paint() -> int:
	var here_ := pick(0)
	for i: int in [here_] + range(_sites.size()):
		if stage(i) >= 8 and int(house(i).color) < 0:
			return i
	return -1


## Work спрашивает, прежде чем дать задачу
func can(task_id: String) -> bool:
	return task_id != "paint" or to_paint() >= 0


# ---------- модели ----------

func part(n: String) -> Mesh:
	return _file("parts.glb").get(n)


## вещь для задачи: узел с сеткой
func prop(n: String) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.name = n
	out.mesh = part(n)
	return out


func _file(file: String) -> Dictionary:
	if _meshes.has(file):
		return _meshes[file]
	var out := {}
	var scene := load(DIR + file) as PackedScene if ResourceLoader.exists(DIR + file) else null
	if scene:
		var top := scene.instantiate()
		for n: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
			for s in n.mesh.get_surface_count():
				var old := n.mesh.surface_get_material(s)
				n.mesh.surface_set_material(s, material(old.resource_name if old else "store"))
			out[String(n.name)] = n.mesh
		top.free()
	else:
		push_error("[build] не открылся " + file)
	_meshes[file] = out
	return out


func _picture(file: String) -> Texture2D:
	var got := load(DIR + file) as Texture2D if ResourceLoader.exists(DIR + file) else null
	var image := got.get_image() if got else null
	if image == null or image.is_empty():
		return got
	if image.is_compressed():
		image.decompress()
	image.generate_mipmaps() # вдали без них рябит
	return ImageTexture.create_from_image(image)


## store, metal, glow, night (окна и лампы: горят в темноте), paint (стены дома)
func material(n: String) -> StandardMaterial3D:
	if _mats.has(n):
		return _mats[n]
	var m := StandardMaterial3D.new()
	m.resource_name = n
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.85
	if n != "paint":
		if not _mats.has("_atlas"):
			_mats["_atlas"] = _picture("atlas.png")
		m.albedo_texture = _mats["_atlas"]
	match n:
		"metal":
			m.metallic = 0.4
			m.roughness = 0.45
		"glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"night":
			m.albedo_color = Color("4a627e")
			m.emission = Color("ffdf9c")
			m.emission_enabled = true
			m.emission_energy_multiplier = 0.0
	_mats[n] = m
	return m


## стены: 0 кирпич, 1 штукатурка, дальше выбранные цвета
func paint_material(k: int) -> StandardMaterial3D:
	if _paints.is_empty():
		for c: Color in [RAW, PLASTER] + COLORS:
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.albedo_color = c
			m.roughness = 0.95
			if _paints.is_empty():
				m.albedo_color = Color.WHITE.lerp(RAW, 0.85)
				m.albedo_texture = _picture("brick.png")
			_paints.append(m)
	return _paints[clampi(k, 0, _paints.size() - 1)]


func _look(i: int) -> int:
	var s := stage(i)
	return 0 if s < 8 else (1 if s == 8 and int(house(i).color) < 0 else 2 + maxi(0, int(house(i).color)))


# ---------- сборка ----------

func _build(i: int) -> void:
	var s: Dictionary = _sites[i]
	var node := Node3D.new()
	node.name = "Site%d" % i
	node.transform = s.xf
	add_child(node)
	s.node = node
	s.camp = {}
	var outside := _file("outside.glb")
	for n: String in ["camp", "fence", "slabs"] + (["main"] if i == 0 else []):
		s.camp[n] = _show(node, outside.get(n), NEAR if n != "camp" else 0.0)
	_show(node, _file("inside.glb").get("room"), 40.0)
	s.drum = _show(node, part("mixer_drum"), 80.0)
	var m: Array = data.points.mixer
	s.drum.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-35.0)), Vector3(m[0], m[1], m[2]))
	s.house = Node3D.new()
	node.add_child(s.house)
	s.far = _show(node, null)
	s.bricks = MultiMeshInstance3D.new()
	s.bricks.multimesh = MultiMesh.new()
	s.bricks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	s.bricks.multimesh.mesh = part("brick")
	s.bricks.multimesh.instance_count = BRICKS * int(data.points.walls.size())
	s.bricks.visibility_range_end = 90.0
	for k: int in s.bricks.multimesh.instance_count:
		s.bricks.multimesh.set_instance_transform(k, Transform3D(Basis.IDENTITY, brick_at(k)))
	node.add_child(s.bricks)
	show_bricks(i, int(house(i).wall))
	if i == 0:
		_make_forklift(node)
	_dress_house(i)


func _show(parent: Node3D, mesh: Mesh, far := 0.0) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = mesh
	if far > 0.0:
		out.visibility_range_end = far
	parent.add_child(out)
	return out


func _make_forklift(node: Node3D) -> void:
	forklift = Node3D.new()
	forklift.name = "Forklift"
	node.add_child(forklift)
	_show(forklift, part("forklift"), 90.0)
	fork = Node3D.new()
	forklift.add_child(fork)
	_show(fork, part("fork"), 90.0)
	park_forklift()


func park_forklift() -> void:
	if forklift == null:
		return
	var p: Array = data.points.forklift
	forklift.position = Vector3(p[0], p[1], p[2])
	forklift.rotation.y = deg_to_rad(p[3])
	fork.position = Vector3.ZERO


## куски дома для его ступени. Кран, стрела и стены идут отдельными узлами
func _dress_house(i: int) -> void:
	var s: Dictionary = _sites[i]
	var now := stage(i)
	s.stage = now
	for c: Node in s.house.get_children():
		s.house.remove_child(c)
		c.queue_free()
	s.jib = null
	for n: String in data.stages[now]:
		var one := _show(s.house, part(n))
		one.name = n
		if n == "jib":
			var p: Array = data.points.jib
			one.position = Vector3(p[0], p[1], p[2])
			one.rotation.y = 0.6 + i
			s.jib = one
	s.far.mesh = _file("far.glb").get("far%d" % mini(now, DONE))
	(s.camp.slabs as Node3D).visible = now < DONE + 1
	(s.camp.fence as Node3D).visible = now < LAST
	_repaint(i)
	_show_near(i)
	if s.solid:
		_solidify(i, true)


func _repaint(i: int) -> void:
	var s: Dictionary = _sites[i]
	var mat := paint_material(_look(i))
	for one: MeshInstance3D in [s.house.get_node_or_null("walls"), s.far]:
		if one == null or one.mesh == null:
			continue
		for k in one.mesh.get_surface_count():
			var old := one.mesh.surface_get_material(k)
			if old and old.resource_name == "paint":
				one.set_surface_override_material(k, mat)


## вблизи подробный дом, вдали простой. У котлована вида издали нет: он низкий
func _show_near(i: int) -> void:
	var s: Dictionary = _sites[i]
	s.house.visible = s.close
	s.far.visible = not s.close
	s.bricks.visible = s.close


# ---------- стены ----------

func _parts_solid(i: int) -> Array:
	var now := stage(i)
	var out: Array = ["camp"] + data.stages[now]
	if now < LAST:
		out.append("fence")
	if now < DONE + 1:
		out.append("slabs")
	if i == 0:
		out.append("main")
	return out


func _solidify(i: int, on: bool) -> void:
	var s: Dictionary = _sites[i]
	s.solid = on
	if s.has("body") and is_instance_valid(s.body):
		s.body.queue_free()
	if not on:
		return
	var body := StaticBody3D.new()
	body.collision_layer = Layers.CITY
	body.collision_mask = 0
	for n: String in _parts_solid(i):
		for r: Array in solids(n):
			_box(body, r)
	for k: int in int(house(i).wall) / BRICKS: # готовые стенки
		var p: Array = data.points.walls[k]
		_box(body, [p[0], p[1] + 0.6, p[2], 3.0, 1.2, 0.24, 0])
	s.node.add_child(body)
	s.body = body


static func _box(body: StaticBody3D, r: Array) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(r[3], r[4], r[5])
	shape.shape = box
	shape.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(r[6])) * Basis(Vector3.RIGHT, deg_to_rad(r[7] if r.size() > 7 else 0.0)), Vector3(r[0], r[1], r[2]))
	body.add_child(shape)


# ---------- стенка из кирпичей ----------

## место кирпича номер k в осях площадки: стенка за стенкой, ряд за рядом
func brick_at(k: int) -> Vector3:
	var p: Array = data.points.walls[k / BRICKS]
	var n := k % BRICKS
	var row := n / ROW
	return Vector3(p[0] - 1.25 + (n % ROW) * 0.5 + (0.06 if row % 2 else -0.06), p[1] + row * 0.2, p[2])


func bricks_total() -> int:
	return BRICKS * int(data.points.walls.size())


func show_bricks(i: int, n: int) -> void:
	_sites[i].bricks.multimesh.visible_instance_count = clampi(n, 0, bricks_total())


## стенка готова: остаётся навсегда
func keep_bricks(i: int, n: int) -> void:
	var h := house(i).duplicate()
	h.wall = clampi(n, 0, bricks_total())
	_keep(i, h)
	show_bricks(i, int(h.wall))
	if _sites[i].solid:
		_solidify(i, true)


func drum(i: int) -> Node3D:
	return _sites[i].drum


# ---------- новая ступень ----------

func _grow(i: int) -> void:
	if not _sites[i].has("node"):
		return
	_dress_house(i)
	_sites[i].clap = CLAP
	var sounds := game.sys("sounds") if game else null
	var mid := xf(i) * Vector3(4, 1, -12)
	if sounds:
		sounds.play("crash_mid", mid, 0.5)
		sounds.screen("success", 0.7)
	if is_inside_tree():
		_dust(i)
	var hud := game.sys("hud") if game else null
	if hud and work:
		var now := stage(i)
		hud.title(work.text_of("house_done" if now == DONE else "house_up", "build"), 3.0, work.text_of("stage_%d" % now, "build"))


func _dust(i: int) -> void:
	var fx := CPUParticles3D.new()
	fx.one_shot = true
	fx.explosiveness = 0.8
	fx.amount = 30 if Game.quality == "phone" else 80
	fx.lifetime = 2.6
	fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fx.emission_box_extents = Vector3(16, 1.5, 8)
	fx.direction = Vector3.UP
	fx.spread = 60.0
	fx.initial_velocity_min = 1.0
	fx.initial_velocity_max = 3.0
	fx.gravity = Vector3(0, -0.3, 0)
	fx.scale_amount_min = 1.2
	fx.scale_amount_max = 3.0
	var puff := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.78, 0.7, 0.58, 0.28)
	var round_ := GradientTexture2D.new()
	round_.fill = GradientTexture2D.FILL_RADIAL
	round_.fill_from = Vector2(0.5, 0.5)
	round_.fill_to = Vector2(0.5, 0.0)
	round_.gradient = Gradient.new()
	round_.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	mat.albedo_texture = round_
	puff.material = mat
	fx.mesh = puff
	_sites[i].node.add_child(fx)
	fx.position = Vector3(4, 1.5, -12)
	fx.emitting = true
	fx.finished.connect(fx.queue_free)


# ---------- ход ----------

func _physics_process(dt: float) -> void:
	if data.is_empty() or game == null or game.focus() == null or not game.focus().is_inside_tree() or not _sites[0].has("node"):
		return
	for s: Dictionary in _sites:
		if s.jib:
			s.jib.rotation.y += JIB_TURN * dt
	_left -= dt
	if _left > 0.0:
		return
	_left = 0.5
	var me := game.focus().global_position
	for i in _sites.size():
		watch(i, me.distance_to(xf(i).origin), 0.5)
	_sweep_piles(me)
	_night()


## что видно и твёрдо на расстоянии d
func watch(i: int, d: float, dt: float) -> void:
	var s: Dictionary = _sites[i]
	var close: bool = d < NEAR + (KEEP if s.close else 0.0)
	if close != s.close:
		s.close = close
		_show_near(i)
	var solid: bool = d < SOLID + (KEEP if s.solid else 0.0)
	if solid != s.solid:
		_solidify(i, solid)
	_crowd(i, d, dt)


func _night() -> void:
	var night := game.sys("night")
	if night == null:
		return
	var k: float = night.dark(night.hour)
	if absf(k - _dark) < 0.02:
		return
	_dark = k
	material("night").emission_energy_multiplier = k * 1.6


# ---------- люди ----------

func _crowd(i: int, d: float, dt: float) -> void:
	var s: Dictionary = _sites[i]
	var people := game.sys("people") if game else null
	if people == null:
		return
	if d > CROWD_GONE:
		_send_away(s.people)
		_send_away(s.folk)
		return
	s.people = s.people.filter(func(id: int) -> bool: return people.get_npc(id) != null)
	s.folk = s.folk.filter(func(id: int) -> bool: return people.get_npc(id) != null)
	var h: float = people.hour()
	var day: bool = h >= WORK_HOURS[0] and h < WORK_HOURS[1]
	if d < CROWD and s.people.is_empty() and day and stage(i) < LAST:
		var spots: Array = data.points.crew
		for k in 3:
			var at_: Array = spots[(k + i) % spots.size()]
			var id := _worker(BUILDERS[(k + i * 2) % BUILDERS.size()], at(i, at_), yaw(i, 120.0 * k))
			if id != 0:
				people.play(id, JOBS[k % JOBS.size()])
				s.people.append(id)
	if d < CROWD and s.folk.is_empty() and day and stage(i) >= DONE: # дом заселили
		for k in 3:
			var door: Array = data.points.doors[k % 2]
			var id: int = people.spawn(FOLK[(k + i) % FOLK.size()], at(i, [door[0] + 1.6 - k * 0.8, 0.1, door[2] + 0.8 + (k % 2) * 0.9]), {keep = true, safe = true, yaw = yaw(i, 90.0 * k)})
			if id != 0:
				_hold(id)
				people.play(id, ["wave", "phone", "arrange"][k])
				s.folk.append(id)
	if s.clap > 0.0:
		s.clap -= dt
		for k: int in s.people.size():
			people.play(s.people[k], "clap" if s.clap > 0.0 else JOBS[k % JOBS.size()])
	elif not s.busy:
		for k: int in s.people.size(): # вернулся на место: снова за дело
			if not people.moving(s.people[k]) and people.get_npc(s.people[k]).anim == "":
				people.play(s.people[k], JOBS[k % JOBS.size()])
	for id: int in s.people:
		put_hat(id, "helmet")
	if i == 0 and work and work.boss and work.boss.npc != 0 and work.boss.npc_job == "build":
		put_hat(work.boss.npc, "helmet_white")


func _worker(model: int, pos: Vector3, to: float) -> int:
	var id: int = game.sys("people").spawn(model, pos, {keep = true, safe = true, story = true, yaw = to})
	_hold(id)
	return id


func _hold(id: int) -> void:
	var brain := game.sys("brain")
	if brain and id != 0:
		brain.hold(id)


func _send_away(ids: Array) -> void:
	var people := game.sys("people")
	var brain := game.sys("brain")
	for id: int in ids:
		if brain:
			brain.release(id)
		bare(id)
		people.despawn(id)
	ids.clear()


## привезённая бригада идёт на свои места и работает
func hire(i: int, ids: Array) -> void:
	var people := game.sys("people")
	var spots: Array = data.points.crew
	for k in ids.size():
		if people.get_npc(ids[k]) == null:
			continue
		var n: Variant = people.get_npc(ids[k])
		n.story = true
		_hold(ids[k])
		people.move_to(ids[k], [at(i, spots[k % spots.size()])], 1.6)
		_sites[i].people.append(ids[k])


## каска: фигуру жителя показ собирает и убирает сам, поэтому проверяем каждый раз
func put_hat(id: int, hat: String) -> void:
	var people := game.sys("people")
	var view: Object = people.get("view") if people else null
	if view == null or not view.has_method("shown"):
		return
	var got: Object = view.shown(id)
	var sk: Skeleton3D = got.get("skeleton") if got else null
	if sk == null or not is_instance_valid(sk):
		return
	if sk.get_node_or_null("WorkHat") == null and part(hat):
		WorkDress.hat_on(sk, part(hat)).set_meta("build", true)


## фигуры жителей общие: каску снимаем, прежде чем фигуру возьмёт другой
func bare(id: int) -> void:
	var people := game.sys("people")
	var view: Object = people.get("view") if people else null
	var got: Object = view.shown(id) if view and view.has_method("shown") else null
	var sk: Skeleton3D = got.get("skeleton") if got else null
	var hat := sk.get_node_or_null("WorkHat") if sk else null
	if hat and hat.has_meta("build"):
		sk.remove_child(hat)
		hat.queue_free()


## рабочие площадки i, которых можно позвать на помощь. Нет никого: ставим у точки
func workers(i: int, n: int) -> Array:
	var people := game.sys("people")
	var s: Dictionary = _sites[i]
	if people == null:
		return []
	s.people = s.people.filter(func(id: int) -> bool: return people.get_npc(id) != null)
	while s.people.size() < n:
		var spots: Array = data.points.crew
		var id := _worker(BUILDERS[s.people.size() % BUILDERS.size()], at(i, spots[s.people.size() % spots.size()]), 0.0)
		if id == 0:
			break
		s.people.append(id)
	s.busy = true
	return s.people.slice(0, n)


## вернуть рабочих к делу
func back_to_work(i: int) -> void:
	var people := game.sys("people")
	if people == null:
		return
	_sites[i].busy = false
	var spots: Array = data.points.crew
	for k: int in _sites[i].people.size():
		var id: int = _sites[i].people[k]
		var n: Variant = people.get_npc(id)
		if n != null:
			people.move_to(id, way(i, n.pos, at(i, spots[(k + i) % spots.size()])))


# ---------- обход и штабели ----------

## путь пешком по площадке: вокруг машин и всего твёрдого, а не насквозь. extra: ещё препятствия (BuildDetour.box)
func way(i: int, from: Vector3, to: Vector3, extra: Array = []) -> Array:
	var boxes := extra.duplicate()
	for n: String in _parts_solid(i):
		for r: Array in solids(n):
			var b := BuildDetour.thing_box(xf(i), r)
			if not b.is_empty():
				boxes.append(b)
	var cars := game.sys("cars") if game else null
	if cars:
		for car: Car in cars.all:
			if car.is_inside_tree() and car.global_position.distance_to(xf(i).origin) < HERE:
				boxes.append(BuildDetour.car_box(car))
	return BuildDetour.path(from, to, boxes)


## вещь штабеля остаётся на площадке и после задачи
func add_pile(i: int, node: Node3D, place: Transform3D) -> void:
	_sites[i].node.add_child(node)
	node.global_transform = place
	_piles.append(node)


func pile_near(pos: Vector3, r: float) -> bool:
	return _piles.any(func(n: Variant) -> bool: return is_instance_valid(n) and n.visible and (n as Node3D).global_position.distance_to(pos) < r)


func _sweep_piles(me: Vector3) -> void:
	for n: Variant in _piles.duplicate():
		if not is_instance_valid(n):
			_piles.erase(n)
		elif me.distance_to((n as Node3D).global_position) > CROWD_GONE:
			_piles.erase(n)
			n.queue_free()


# ---------- после задачи ----------

func _on_task(job: String, task_id: String, ok: bool) -> void:
	if job == "build" and ok:
		_offer.call_deferred(task_id)


## «Ещё рейс?» Ответ 1–3 или палец: работает и за рулём. Не ответил за 12 с: «нет, спасибо», без штрафа
func _offer(task_id: String) -> void:
	if work == null or work.job != "build" or work.busy():
		return
	var haul := task_id == "haul" and last_haul >= 0
	_offers += 1
	var mine := _offers
	var open := [true] # ответил или уже закрылось
	get_tree().create_timer(OFFER_FOR, false).timeout.connect(func() -> void:
		if open[0] and mine == _offers and work != null and work.job == "build" and not work.busy():
			work.choose_off()
			last_haul = -1)
	work.choose_line("more_haul" if haul else "more", ["yes_back" if haul else "yes_same", "yes_other", "no_more"], func(i: int) -> void:
		open[0] = false
		if i == 0:
			work.give(task_id)
		elif i == 1:
			last_haul = -1
			work.give()
		else:
			last_haul = -1
			work.radio("free"))


## служебный грузовик крепче обычной машины
func dress_car(car: Car) -> void:
	car.toughness = 2.5
