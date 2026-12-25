extends RefCounted
## Скорость (задача 11): склейка матовых классов не теряет деталей.

func test_merge(t: Object) -> void:
	var classes := ["plastic", "neon", "wood"]
	var one := PackedFloat32Array()
	one.resize(16)
	var two := PackedFloat32Array()
	two.resize(32)
	var out := City.merge([[0, 0, 1, 1, one], [0, 1, 1, 1, one], [0, 2, 1, 2, two]], classes)
	t.near(out.size(), 2, 0, "неон отдельно, пластик с деревом вместе")
	var joined: Array = out.filter(func(g: Array) -> bool: return g[1] == -1)[0]
	t.near(joined[3], 3, 0, "деталей")
	t.near((joined[4] as PackedFloat32Array).size(), 60, 0, "по 20 чисел на деталь")

func test_auto_quality(t: Object) -> void:
	t.near(Quality.auto(3, 20.0, 0.0), 2, 0, "мало FPS: ниже")
	t.near(Quality.auto(1, 20.0, 0.0), 1, 0, "ниже первого нет")
	t.near(Quality.auto(2, 55.0, 30.0), 2, 0, "рано поднимать")
	t.near(Quality.auto(2, 55.0, 60.0), 3, 0, "через минуту выше")


## секунды лага и гладкой игры на ПК: [уровень, толпа] после
func _play(q: Quality, fps: float, seconds: float) -> Array:
	for i in roundi(seconds / Quality.WINDOW):
		q._step_pc(fps, Quality.WINDOW)
	return [Quality.level, Quality.crowded]


func test_auto_pc(t: Object) -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var was := Quality.level
	var q := Quality.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(q)
	Quality.level = 2
	t.ok(_play(q, 40, 10) == [1, true] and Quality.value("people") == 30 and Quality.value("grass") == 0.0, "лаг: без травы, люди на месте")
	t.ok(_play(q, 60, 50) == [1, true], "рано возвращать")
	t.ok(_play(q, 60, 10) == [2, false], "через минуту гладкой игры вернулась")
	t.ok(_play(q, 60, 600) == [2, false], "до красивой сама не идёт")
	t.ok(_play(q, 40, 20) == [1, false] and Quality.value("people") == 12 and Quality.value("traffic") == 8, "долгий лаг: и людей меньше")
	t.ok(_play(q, 60, 120) == [2, false], "вернулись люди, потом картинка")
	# слабый ПК: на обычной медленно, на низкой быстро. Не прыгает туда и обратно
	q.choose(0)
	Quality.level = 2
	var changes := 0
	for i in 360: # час
		var before := Quality.level
		q._step_pc(40.0 if Quality.level == 2 else 60.0, Quality.WINDOW)
		changes += int(before != Quality.level)
	print("      слабый ПК за час: смен качества ", changes)
	t.ok(changes <= 14, "качество прыгает: %d смен за час" % changes)
	q.choose(1)
	t.ok(not Quality.crowded, "низкую выбрал игрок: людей тоже меньше")
	q.free()
	Quality.crowded = false
	Quality.level = was


func test_decor(t: Object) -> void:
	t.near(float(Quality.decor_on(1, 1.0)), 1, 0, "уровень 3: все частицы")
	t.near(float(Quality.decor_on(0, 0.5) and not Quality.decor_on(1, 0.5)), 1, 0, "уровень 2: через одну")
	t.near(float(Quality.decor_on(0, 0.0)), 0, 0, "уровень 1: без частиц")
