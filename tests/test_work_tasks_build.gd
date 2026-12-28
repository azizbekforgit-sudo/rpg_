extends RefCounted

func test_build(t: Object) -> void:
	await preload("res://tests/work_real_tasks.gd").new().run(t, "build")
