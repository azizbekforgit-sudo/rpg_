extends RefCounted
## Картинка как в роликах (план 20, задача 10): дымка, пятна на земле, ступени графики.

const Spots := preload("res://scripts/world/spots.gd")


func test_haze(t: Object) -> void:
	t.ok(WorldLook.HAZE.b > WorldLook.HAZE.r, "дымка вдали голубая")
	t.ok(WorldLook.HORIZON.r > WorldLook.HORIZON.b, "горизонт тёплый")


func test_spot(t: Object) -> void:
	var at := Transform3D(Basis(Vector3.UP, 1.0), Vector3(10, 0.8, 5))
	var spot: Transform3D = Spots.under_car(at, Vector3(0.9, 0.5, 2.2), 0.8)
	t.near(spot.origin.y, 0.03, 0.001, "пятно лежит на дороге")
	t.ok(spot.basis.z.length() > 2.2 and spot.basis.x.length() > 0.9, "пятно шире кузова")
	t.near(Spots.fade(10.0, 80.0), 1.0, 0.0, "рядом полное")
	t.near(Spots.fade(80.0, 80.0), 0.0, 0.0, "на краю пропало")


## телефон: ни теней от солнца, ни свечения, на любом уровне; на ПК обычная с ними
func test_steps(t: Object) -> void:
	var was := Quality.level
	for phone: bool in [true, false]:
		var q := Quality.new()
		q.sun = DirectionalLight3D.new()
		q.env = Environment.new()
		q.phone = phone
		for level in [1, 2, 3]:
			Quality.level = level
			q.light(false)
			t.ok(q.sun.shadow_enabled == (level > 1 and not phone), "тени: телефон %s, уровень %d" % [phone, level])
			t.ok(q.env.glow_enabled == (level > 1 and not phone), "свечение: телефон %s, уровень %d" % [phone, level])
		q.sun.free()
		q.free()
	Quality.level = was
