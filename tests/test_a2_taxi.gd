extends RefCounted
## Такси: плата, оценка, серия, рейтинг и виды заказов.

const Taxi := preload("res://scripts/game/taxi.gd")
const Eco := preload("res://scripts/game/economy.gd")


class FakeStory extends Node:
	var car: Car
	func driven() -> Object:
		return car
	func own_car() -> Object:
		return car


## на разбитой заказов не предлагаем: взятый сорвался бы в ту же секунду
func test_wreck(t: Object) -> void:
	var game := Game.new()
	var story := FakeStory.new()
	story.car = Car.new()
	game._systems["story"] = story
	var taxi: Node = Taxi.new()
	taxi.game = game
	taxi.state = "line"
	t.ok(taxi._can_offer(), "целая на линии: заказы идут")
	story.car.health = 0.0
	t.ok(not taxi._can_offer(), "разбитая: заказов нет")
	taxi.free()
	story.car.free()
	story.free()
	game.free()


func test_money(t: Object) -> void:
	t.near(Taxi.fare(1000.0), 35000, 0, "1 км")
	t.near(Taxi.pay(1000.0, "simple", 5, 0), 46000, 0, "5 звёзд: сверху 30 %")
	t.near(Taxi.pay(1000.0, "simple", 3, 0), 35000, 0, "3 звезды: без чаевых")
	t.near(Taxi.pay(1000.0, "simple", 3, 9), 70000, 0, "серия не больше x2")


func test_stars(t: Object) -> void:
	t.near(Taxi.stars(0, false, 0), 5, 0, "чисто")
	t.near(Taxi.stars(1, true, 0), 3, 0, "удар и опоздание")
	t.near(Taxi.stars(0, false, 1), 3, 0, "сбил человека")
	t.near(Taxi.stars(9, true, 3), 1, 0, "меньше одной не бывает")
	t.near(Taxi.stars(1, false, 0, "drunk"), 3, 0, "пьяному удар вдвойне")


func test_kinds(t: Object) -> void:
	for roll: float in [0.0, 0.5, 1.0]:
		t.ok(Taxi.pick_kind(1, roll, true) == "simple", "рейтинг 1: только обычные")
		t.ok(Taxi.pick_kind(10, roll, false) != "follow", "нет слежки, нет и заказа")
	t.ok(Taxi.pick_kind(10, 1.0, true) == "follow", "рейтинг 10: есть все")


func test_level(t: Object) -> void:
	t.ok(Eco.level_of(0) == 1 and Eco.level_of(9) == 1 and Eco.level_of(10) == 2 and Eco.level_of(9999) == 10, "уровни")
	t.near(Eco.add_points(11, -3), 10, 0, "взятый уровень не теряется")
