extends "res://tests/work_fake_task.gd"
## Поддельная задача для test_work_prompt.gd и test_work_police_rule.gd: у точки (3, 0, 0) подсказка

var wait := false

func begin() -> void:
	super()
	steps(4)
	step_to(2, "go", 60.0)
	walk_zone(Vector3(3, 0, 0))

func ask(pos: Vector3) -> Dictionary:
	var d := pos.distance_to(Vector3(3, 0, 0))
	return {dist = d, at = Vector3(3, 0, 0), text = "Размотать рукав", call = func() -> void: ended += 100, wait = wait} if d < 2.0 else {}
