extends RefCounted
## Подсказка задачи главнее «сесть в машину» и разговора; строка «2 из 4»; место и машина в прямоугольнике.

const Engine_ := preload("res://tests/test_work_engine.gd")
const Enter := preload("res://scripts/cars/enter.gd")


## машина вплотную: её подсказка есть всегда
class ByCar extends Enter:
	func ask_car(pos: Vector3) -> Dictionary:
		return {dist = 0.1, at = pos + Vector3.UP, text = "Сесть за руль", call = func() -> void: pass}


func _task_world() -> Array:
	var e := Engine_.new()
	var game: Game = await e._world()
	game._systems.work.jobs.build.tasks[0].script = "res://tests/work_prompt_task.gd"
	game._systems.work.begin_shift("build", false)
	game._systems.work.give("t1")
	return [e, game]


## ряды E: шаг дела, дверь рядом, своя машина, чужая, курьер, угон, строка ожидания
func test_rows(t: Object) -> void:
	var near := {dist = 0.1}
	var far := {dist = 4.0}
	var k := func(system: String, a: Dictionary) -> float: return Keys.order(Enter.row_of(system, a, false), a, Vector3.ZERO, Vector3.ZERO)
	var own := Keys.order(2, near, Vector3.ZERO, Vector3.ZERO)
	var other := Keys.order(3, near, Vector3.ZERO, Vector3.ZERO)
	t.ok(k.call("work", {dist = 4.0, task = true}) < own and k.call("life", far) < own, "дело не главнее машины")
	t.ok(k.call("rooms", {dist = 1.5}) < own and own < k.call("rooms", far), "дверь рядом главнее машины, дальняя нет")
	t.ok(other < k.call("jobs", near) and k.call("jobs", near) < Keys.order(5, near, Vector3.ZERO, Vector3.ZERO), "заказ курьера между чужой машиной и угоном")
	t.ok(k.call("work", {dist = 0.0, task = true, wait = true}) > other, "«подвинь машину» не пускает сесть в неё")


func test_task_over_car(t: Object) -> void:
	var l := await _task_world()
	var game: Game = l[1]
	var work: Work = game._systems.work
	t.ok(work.task != null, "задача не началась")
	var enter: Node = ByCar.new()
	enter.game = game
	game._systems.enter = enter
	var player: Node3D = game._systems.player
	player.active = true
	player.global_position = Vector3(4.5, 0, 0) # машина ближе точки задачи
	enter._prompts(player)
	t.ok(enter._best.get("text") == "Размотать рукав" and enter._best.get("task") == true, "вместо задачи: " + str(enter._best.get("text")))
	work.refuse()
	enter._prompts(player)
	t.ok(enter._best.get("text") == "Сесть за руль", "без задачи нет подсказки машины")
	game._systems.erase("enter")
	enter.free()
	l[0]._close(game)


func test_steps(t: Object) -> void:
	var l := await _task_world()
	var game: Game = l[1]
	var work: Work = game._systems.work
	t.ok(work.task.steps_of == 4 and work.task.step_no == 2 and work.task.stage_name == "go", "шаг не записан")
	t.ok(work.ui.text().contains("2") and work.ui.text().contains("4") and work.ui.text().contains("·"), "строка шага: " + work.ui.text())
	var player: Node3D = game._systems.player
	player.global_position = Vector3(3.5, 0, 0)
	t.ok(work.task.in_circle(), "стоит в круге, а не засчитано")
	player.global_position = Vector3(6, 0, 0)
	t.ok(not work.task.in_circle(), "засчитано издали")
	work.task.step_to(3, "go")
	t.ok(work.task.ground_zone.is_empty(), "прошлый круг остался")
	l[0]._close(game)


func test_fits(t: Object) -> void:
	var z := {pos = Vector3(10, 0, 10), yaw = 0.5, size = Vector2(3, 8), any_side = false}
	var at := func(turn: float, off: Vector3) -> Transform3D:
		return Transform3D(Basis(Vector3.UP, 0.5 + deg_to_rad(turn)), Vector3(10, 0.5, 10) + Basis(Vector3.UP, 0.5) * off)
	t.ok(WorkTask.fits(at.call(0.0, Vector3.ZERO), z) and WorkTask.fits(at.call(24.0, Vector3(0.5, 0, 1)), z), "стоит правильно, а не засчитано")
	t.ok(not WorkTask.fits(at.call(27.0, Vector3.ZERO), z) and not WorkTask.fits(at.call(180.0, Vector3.ZERO), z), "криво или задом, а засчитано")
	t.ok(not WorkTask.fits(at.call(0.0, Vector3(1.6, 0, 0)), z) and not WorkTask.fits(at.call(0.0, Vector3(0, 0, 3)), z), "стоит мимо, а засчитано")
	z.any_side = true
	t.ok(WorkTask.fits(at.call(180.0, Vector3.ZERO), z) and not WorkTask.fits(at.call(90.0, Vector3.ZERO), z), "any_side: задом можно, боком нельзя")


## «Застрял? Держи R»: машина с водителем не остаётся замороженной
func test_back_to_road(t: Object) -> void:
	var e := Engine_.new()
	var game: Game = await e._world()
	var enter: Node = Enter.new()
	enter.game = game
	var car: Car = game._systems.cars.spawn("sedan", Vector3(3, 0.5, 0), 0.0, {color = Color.RED})
	enter._car = car
	enter._to_road()
	t.ok(car.global_position.distance_to(Vector3(3, 0.5, 0)) > 0.5, "машину не перенесло: проверка пустая")
	t.ok(not car.freeze, "машина на дороге, но заморожена: ехать нельзя")
	enter.free()
	e._close(game)


## к главной точке не подойти: другой вариант той же задачи, плохой запомнен; плохи все: играем как есть
func test_bad_variant(t: Object) -> void:
	var l := await _task_world()
	var work: Work = l[1]._systems.work
	var seen := []
	for i in 2:
		seen.append(work.task.data.id)
		work.bad_variant(work.task, Vector3.ZERO)
		t.ok(work.task != null and work.task.id == "t1" and work.task.data.id not in seen, "после плохого варианта: %s, было %s" % [work.task.data.id if work.task else "нет", seen])
	t.ok(work._is_bad("t1", seen[0]) and work._is_bad("t1", seen[1]), "плохой вариант не запомнен")
	var last: WorkTask = work.task
	work.bad_variant(last, Vector3.ZERO)
	t.ok(work.task == last and not work._is_bad("t1", seen[0]), "все варианты плохи: задача пропала")
	l[0]._close(l[1])
