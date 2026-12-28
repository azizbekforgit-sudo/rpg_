extends RefCounted
## Тапчаны и скамейки всегда: сесть, встать, старики, чай, нарды (план 20, задача 9). Мир из test_a3_cases.gd.

const World := preload("res://tests/test_a3_cases.gd")


class Objects extends Node3D:
	var rows: Array = []


func _run(game: Game, sec: float) -> void:
	for i in int(sec * 20.0):
		game._systems.things._physics_process(0.05)


func test_seats_and_tea(t: Object) -> void:
	var game: Game = await World.new()._world()
	var things: Node = game._systems.things
	var player: Node3D = game._systems.player
	var objects := Objects.new()
	game.get_meta("root").add_child(objects)
	game._systems.objects = objects
	game.is_ready = true
	var turn := Basis(Vector3.UP, 0.7)
	var lucky := range(20).filter(func(i: int) -> bool: return things.lucky(i, 0.4))[0] as int
	for i in 20: # тапчаны в ряд по 200 м, счастливый в нуле
		objects.rows.append({n = "tapchan", xform = Transform3D(turn, Vector3((i - lucky) * 200.0, 0, 0)), node = objects, down = false})
	objects.rows.append({n = "skameyka", xform = Transform3D(turn, Vector3(0, 0, 500)), node = objects, down = false})
	game._systems.people._clock = 0.0
	for i in 2000:
		if absf(game._systems.people.hour() - 12.0) < 0.5:
			break
		game._systems.people._clock += 5.0
	t.ok(absf(game._systems.people.hour() - 12.0) < 0.5, "полдень: %s" % game._systems.people.hour())

	player.global_position = Vector3(0, 0, 500) + turn * Vector3(0.4, 0, -1.0)
	var a: Dictionary = things.ask(player.global_position)
	t.ok(not a.is_empty(), "у скамейки подсказка")
	a.call.call()
	_run(game, 0.5)
	t.ok(things.sitting() and player.seated(), "сел на скамейку")
	t.ok(things._panel.rows.is_empty(), "без стариков меню нет")
	things.ask(player.global_position).call.call()
	t.ok(not things.sitting() and not player.seated(), "встал")
	t.ok((player.global_position - Vector3(0, 0, 500)).dot(turn * Vector3(0, 0, -1)) > 0.5, "встал перед скамейкой")

	player.global_position = Vector3(0, 0, 50)
	_run(game, 1.0)
	t.ok(things._group.get("ids", []).size() == 2 and things._group.nodes.size() == 2, "двое стариков, чай и нарды на столе")
	player.global_position = turn * Vector3(0, 0, -1.2)
	a = things.ask(player.global_position)
	t.ok(not a.is_empty(), "у тапчана подсказка")
	a.call.call()
	_run(game, 0.2)
	t.ok(things._panel.rows.size() == 2, "меню: чай и нарды")
	player.hp = 40.0
	things._panel.picked = 0
	_run(game, 4.0)
	t.ok(player.hp > 60.0, "чай лечит: %s" % player.hp)
	things._panel.picked = 0
	_run(game, 0.2)
	t.ok(things.hands.held == null, "вторую пиалу сразу не дают")
	things._panel.picked = 1
	_run(game, 0.2)
	t.ok(things._game_ != null, "нарды начались")
	for i in 600:
		if things._game_ == null:
			break
		if things._game_.key != "":
			things.ask(player.global_position).call.call()
		_run(game, 0.05)
	t.ok(things._game_ == null and things._panel.rows.size() == 2, "нарды доиграны, меню вернулось")
	player.stand(Vector3(0, 0, -3)) # подняли без нас
	_run(game, 0.1)
	t.ok(not things.sitting() and things._panel.title == "", "место освободилось, окно закрыто")
	things.block(Vector3.ZERO)
	t.ok(things._group.is_empty() and game._systems.people.count() == 0, "случай занял тапчан: старики ушли")
	t.ok(things.ask(turn * Vector3(0, 0, -1.2)).is_empty(), "и сесть мимо случая нельзя")
	things.unblock(Vector3.ZERO)
	objects.rows[lucky].down = true
	t.ok(things.ask(turn * Vector3(0, 0, -1.2)).is_empty(), "на сбитый тапчан не сесть")
	World.new()._close(game)
