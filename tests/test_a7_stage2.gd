extends RefCounted
## Этап 2 плана PLAN-BUGS.md: мотор, мышь, выбор по E, гудок, фары.

const Core := preload("res://scripts/cars/traffic_core.gd")
const Menu := preload("res://scripts/game/menu.gd")
const Extras := preload("res://scripts/cars/car_extras.gd")


func test_engine(t: Object) -> void:
	var car := Car.create("taxi")
	car.driver = "player"
	t.near(car.engine(), 1.0, 0.001, "целая")
	car.hurt(1000.0)
	t.near(car.health, 0.0, 0.001, "разбита")
	t.near(car.engine(), Car.LIMP, 0.001, "разбитая под игроком ползёт")
	car.driver = "story"
	t.near(car.engine(), 0.0, 0.001, "у врага погони мотор глохнет")
	car.repair()
	t.near(car.engine(), 1.0, 0.001, "починили")
	car.free()


func test_mouse(t: Object) -> void:
	t.near(Menu.mouse_now(1.0), 1.0, 0.001, "ползунок не трогал: мышь стала быстрее")
	t.near(Menu.mouse_now(2.15), 1.0, 0.001, "настроил сам: скорость та же")


func test_aside(t: Object) -> void:
	var look := Vector3(0, -0.3, -1)
	var car := {dist = 2.5, at = Vector3(0, 0, -2.5)}
	var chair := {dist = 1.5, at = Vector3(0, 0, 1.5)}
	t.ok(Keys.rank(car, Vector3.ZERO, look) < Keys.rank(chair, Vector3.ZERO, look), "то, на что смотрю, важнее того, что за спиной")
	t.near(Keys.rank({dist = 0.0}, Vector3.ZERO, look), 0.0, 0.001, "без места: как раньше")
	t.near(Keys.rank(chair, Vector3.ZERO, Vector3.ZERO), 1.5, 0.001, "без камеры: как раньше")


func _road() -> int:
	for i in range(1, Core.G.links.size()):
		if Core.G.lane_count(i, 1) == 1 and Core.G.links[i].len > 260.0 and Core.G.links[i].w > Core.BODY:
			return i
	return 0


func test_horn(t: Object) -> void:
	var link := _road()
	t.ok(link > 0, "есть длинная улица")
	if link == 0:
		return
	var core := Core.new()
	var c: Core.Rec = core.add(link, 1, 20.0)
	for i in 40:
		core.step(0.05, 0.0)
	var was := c.speed
	core.hurry(c)
	for i in 30:
		core.step(0.05, 0.0)
	t.ok(c.shift > 1.5, "после гудка взяла правее: %.1f" % c.shift)
	t.ok(c.speed > was * 1.1, "и прибавила: %.1f -> %.1f" % [was, c.speed])
	for i in 100:
		core.step(0.05, 0.0)
	t.ok(absf(c.shift) < 0.6, "потом вернулась в полосу: %.1f" % c.shift)


func test_lamps(t: Object) -> void:
	t.ok(Extras._shine(Color.RED) == Extras._shine(Color.RED), "материал один на все машины")
	var car := Car.create("sedan")
	car.extras.car = car
	car.extras.set_lights(true, true)
	t.ok(car.extras.lights and car.extras._beams.is_empty(), "дальняя светится без лучей")
	car.extras.set_lights(true)
	t.ok(car.extras._beams.size() == 2 and car.extras._beams[0].visible, "ближняя освещает дорогу")
	car.extras.set_lights(true, true)
	t.ok(not car.extras._beams[0].visible, "отъехала: лучи погасли")
	car.free()
