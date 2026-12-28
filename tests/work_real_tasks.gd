extends RefCounted
## Каждый вариант каждой задачи работы проходит бот. Зовут test_work_tasks_<работа>.gd: по работе на запуск, чтобы проверка была короткой.

const Work_ := preload("res://scripts/work/work.gd")
const Engine_ := preload("res://tests/test_work_engine.gd")
const DT := 0.1
const LONG := 600.0 ## с игры на один вариант


func run(t: Object, job: String) -> void:
	var books := Work_.read_jobs()
	t.ok(true, "")
	if not books.has(job):
		print("      ещё нет: ", job)
		return
	for row: Dictionary in books[job].tasks:
		if not ResourceLoader.exists(str(row.get("script", ""))):
			print("      ещё нет: ", job, ":", row.id)
			continue
		for v: Dictionary in row.variants:
			var game := await Engine_.new()._world(true)
			var work: Work = game._systems.work
			work.jobs[job].erase("car")
			work.begin_shift(job, false)
			var over := [false]
			work.task_ended.connect(func(_j: String, _t: String, _ok: bool) -> void: over[0] = true)
			var began := work.give(str(row.id), str(v.id))
			var time := 0.0
			while began and not over[0] and time < LONG:
				time += DT
				game._systems.people._clock += DT
				for n: Variant in game._systems.people.all():
					game._systems.people._advance(n, DT)
				work.tick(DT)
				if work.task:
					work.task.bot(["дошёл", "нажал", "победил"][int(time / DT) % 3])
			t.ok(began and over[0], "%s:%s:%s не кончилась за %d с" % [job, row.id, v.id, LONG])
			Engine_.new()._close(game)
