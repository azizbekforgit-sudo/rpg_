extends RefCounted
## Громкость и pitch мотора как в CarSounds, мигалка как Extras.flashAt, петли крышек.


func test_sound(t: Object) -> void:
	var idle: Dictionary = CarExtras.sound(0.0, 0.0, 90.0, true, false)
	t.near(idle.engine, 0.25, 0.001, "холостой громкость")
	t.near(idle.pitch, 0.7, 0.001, "холостой pitch")
	var top: Dictionary = CarExtras.sound(200.0, 0.0, 90.0, true, false)
	t.near(top.engine, 0.6, 0.001, "предел громкости")
	t.near(top.pitch, 1.8, 0.001, "предел pitch")
	t.near(CarExtras.sound(45.0, 0.0, 90.0, true, true).pitch, 0.9375, 0.001, "тяжёлая ниже")
	t.near(CarExtras.sound(45.0, 18.0, 90.0, true, false).skid, 0.25, 0.001, "визг от сноса")
	t.near(CarExtras.sound(45.0, 80.0, 90.0, true, false).skid, 0.5, 0.001, "визг не громче 0.5")
	t.ok(CarExtras.sound(45.0, 30.0, 90.0, false, false).engine == 0.0, "без водителя тихо")


func test_flash(t: Object) -> void:
	t.ok([CarExtras.flash_at(0.0), CarExtras.flash_at(0.1), CarExtras.flash_at(0.31), CarExtras.flash_at(0.4)] == [1, 0, 2, 0], "две вспышки")


func test_parts(t: Object) -> void:
	for kind: String in CarExtras.LIDS:
		var car := Car.create(kind)
		var part: String = CarExtras.LIDS[kind].part + ("L" if kind == "fire" else "")
		t.ok(car.model.has_node(part), "крышка есть в модели: " + kind)
		car.free()
