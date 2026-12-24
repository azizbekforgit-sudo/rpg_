extends RefCounted
## Таблица столкновений core/layers.gd: каждая пара.


func test_pairs(t: Object) -> void:
	var L := {city = Layers.CITY, flying = Layers.FLYING, people = Layers.PEOPLE, cars = Layers.CARS, props = Layers.PROPS, player = Layers.PLAYER}
	var want := {
		car = [Layers.CAR_MASK, ["city", "flying", "cars", "props"]],
		player = [Layers.PLAYER_MASK, ["city", "people", "cars", "props"]],
		flying = [Layers.FLYING_MASK, ["city", "flying", "cars", "props"]],
		camera = [Layers.CAMERA_MASK, ["city"]],
		wheel = [Layers.WHEEL_MASK, ["city"]],
		sight = [Layers.SIGHT_MASK, ["city"]],
		solid = [Layers.SOLID_MASK, ["city", "cars", "props"]],
	}
	for who: String in want:
		for layer: String in L:
			t.near(float(Layers.hits(want[who][0], L[layer])), float(layer in want[who][1]), 0, "%s и %s" % [who, layer])


## слои не пересекаются: у каждого свой бит
func test_bits(t: Object) -> void:
	var all := 0
	for bit: int in [Layers.CITY, Layers.FLYING, Layers.PEOPLE, Layers.CARS, Layers.PROPS, Layers.PLAYER]:
		t.near(all & bit, 0, 0, "бит %d свободен" % bit)
		all |= bit
