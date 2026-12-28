extends BuildTask
## Покраска дома, у которого уже есть крыша: выбрать цвет, провести валиком каждый кусок стены. Цвет остаётся навсегда.

const EACH := 3.0 ## с на кусок стены
const ARM := {RightShoulder = Vector3(80, 0, 0), RightElbow = Vector3(25, 0, 0), LeftShoulder = Vector3(66, 0, 0), LeftElbow = Vector3(45, 0, 0)}
const THINK := 25.0 ## с на выбор, потом первый цвет
## куски вокруг окна: [x, y, ширина, высота], низ куска в y
const COATS := [[0.0, 0.05, 2.8, 0.78], [-1.12, 0.83, 0.55, 1.5], [1.12, 0.83, 0.55, 1.5], [0.0, 2.36, 2.8, 0.5]]

var color := -1
var total := 8
var done := 0

var _from := 0
var _t := 0.0
var _think := THINK
var _coat: Node3D
var _mat: StandardMaterial3D
var _rolling := false
var _early := false ## крыши нет ни у одного дома: кончить на первом шаге


func begin() -> void:
	site = find_site()
	where = site.to_paint()
	if where < 0:
		where = 0
		_early = true
		return
	var spots: int = site.data.points.paint.size()
	total = clampi(int(data.get("n", 8)), 1, spots)
	_from = clampi(int(data.get("from", 0)), 0, spots - total)
	steps(2)
	step_to(1, "paint_ask", 240.0)
	walk_zone(_place(0))
	work.choose_line("paint_ask", ["paint_1", "paint_2", "paint_3"], _picked)


func _picked(i: int) -> void:
	if color >= 0 or over:
		return
	color = clampi(i, 0, BuildSite.COLORS.size() - 1)
	work.choose_off()
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = BuildSite.COLORS[color]
	_mat.roughness = 0.9
	work.say(mate(), "paint_go")
	take("roller")
	_next()


## где стоять у куска k
func _place(k: int) -> Vector3:
	var p: Array = site.data.points.paint[_from + k]
	return at([p[0], 0.1, p[2] + 1.0])


func _next() -> void:
	_t = 0.0
	step_to(2, "roll", 120.0)
	walk_zone(_place(done))
	work.goal("roll", done, total)
	var p: Array = site.data.points.paint[_from + done]
	_coat = own(Node3D.new()) as Node3D
	_coat.global_transform = site.xf(where) * Transform3D(Basis.IDENTITY, Vector3(p[0], p[1], p[2] + 0.02))
	for c: Array in COATS:
		var one := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(c[2], c[3], 0.02)
		box.material = _mat
		one.mesh = box
		one.position = Vector3(c[0], c[1] + c[3] / 2.0, 0)
		_coat.add_child(one)
	_grow(0.0)


## краска ложится снизу вверх
func _grow(k: float) -> void:
	for i in COATS.size():
		var c: Array = COATS[i]
		var h := clampf((k * 2.9 - c[1]) / c[3], 0.0, 1.0)
		var one := _coat.get_child(i) as Node3D
		one.visible = h > 0.01
		one.scale.y = maxf(h, 0.01)
		one.position.y = c[1] + c[3] * h / 2.0


func ask(pos: Vector3) -> Dictionary:
	return prompt(pos, _place(done), "roll", nothing, REACH, true) if color >= 0 and done < total else {}


func go(dt: float) -> void:
	if _early:
		fail("paint_later")
		return
	if color < 0:
		_think -= dt
		if _think <= 0.0:
			_picked(0)
		return
	var h := hands()
	if not carrying(): # сел в машину и вылез: валик снова в руках
		_rolling = false
		if not game.sys("player").seated():
			take("roller")
		return
	var on := beside(_place(done)) and holding()
	if on != _rolling:
		_rolling = on
		h.arms(ARM if on else h.CARRY, 25.0 if on else 0.0)
	if not on:
		return
	_t += dt
	ring(_t / EACH)
	_grow(_t / EACH)
	if _t < EACH:
		return
	done += 1
	part = float(done) / total
	sound("land", _place(done - 1), 0.3)
	if done * 2 >= total and (done - 1) * 2 < total:
		work.say(mate(), "paint_half")
	if done >= total:
		site.set_color(where, color)
		site.add(where)
		finish()
		return
	_next()


func bot(action: String) -> void:
	if color < 0 and not _early:
		_picked(1)
	super(action)
