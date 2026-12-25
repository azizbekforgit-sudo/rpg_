extends RefCounted
## Пьяного мутит от лихачества, а не от обычной езды. Числа рывков сняты с Gentra стендом: м/с² и секунды.

const P := preload("res://scripts/game/passengers.gd")

class FakeCar extends Car:
	pass


## сколько раз замутило, если рывок push держать sec секунд
func _sick(push: float, sec: float) -> int:
	var crew: Node = P.new()
	var game := Game.new()
	crew.game = game # say() спрашивает hud
	var ride: RefCounted = P.Ride.new()
	var car := FakeCar.new()
	ride.car = car
	ride.sick_rest = 0.0
	var count := [0]
	crew.upset.connect(func(_id: int) -> void: count[0] += 1)
	for i in int(sec * 60):
		car.linear_velocity += Vector3(push / 60.0, 0, 0)
		crew._shake(ride, 1.0 / 60.0)
	car.free()
	crew.free()
	game.free()
	return count[0]


func test_sick(t: Object) -> void:
	t.ok(_sick(6.4, 3.0) == 0, "полный тормоз S с 70 км/ч")
	t.ok(_sick(8.4, 3.0) == 0, "пробел с 70 км/ч и поворот на 50")
	t.ok(_sick(12.0, 1.5) == 1, "руль до упора на 60 км/ч")
