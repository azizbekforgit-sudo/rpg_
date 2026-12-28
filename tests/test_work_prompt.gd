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


func test_first(t: Object) -> void:
	var car := {text = "Сесть за руль"}
	t.ok(Enter.first(car, {}) == car, "без задачи остаётся машина")
	t.ok(Enter.first(car, {text = "а"}).text == "а" and Enter.first({}, {text = "а"}).text == "а", "задача не главнее машины")
	t.ok(Enter.first(car, {text = "а", wait = true}) == car, "«подвинь машину» не пускает сесть в неё")
	t.ok(Enter.first({}, {text = "а", wait = true}).text == "а", "строка ожидания пропала")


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
