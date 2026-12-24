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
	t.near(Quality.auto(2, 40.0, 0.0, false), 1, 0, "ПК: ниже 45 FPS")
	t.near(Quality.auto(2, 60.0, 90.0, false), 2, 0, "ПК: сама не поднимает")


func test_decor(t: Object) -> void:
	t.near(float(Quality.decor_on(1, 1.0)), 1, 0, "уровень 3: все частицы")
	t.near(float(Quality.decor_on(0, 0.5) and not Quality.decor_on(1, 0.5)), 1, 0, "уровень 2: через одну")
	t.near(float(Quality.decor_on(0, 0.0)), 0, 0, "уровень 1: без частиц")
