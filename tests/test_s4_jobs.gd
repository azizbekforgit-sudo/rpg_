extends RefCounted
## Курьер: числа из старого Courier (tools/team/luau.mjs) и полный заказ.

const J := preload("res://scripts/game/jobs.gd")

class FakePlayer extends Node3D:
	var hp := 100.0
	var active := true
	func seated() -> bool:
		return false

class FakeEconomy extends Node:
	var paid := 0
	func add(n: int, _why: String) -> bool:
		paid += n
		return true


func test_numbers(t: Object) -> void:
	for row: Array in [[14, 8000, 45], [600, 12000, 69], [1234, 16000, 94], [2500, 23000, 145], [4000, 32000, 205], [20000, 80000, 845]]:
		t.near(J.reward(row[0]), row[1], 0, "оплата %d" % row[0])
		t.near(J.time_limit(row[0]), row[2], 0, "срок %d" % row[0])
	t.ok(J.too_fast(1000, 42, 16) and not J.too_fast(1000, 44, 16), "слишком быстро")
	t.ok(not J.jumped(44, 0.2, 16) and J.jumped(45, 0.2, 16), "скачок")


func test_full_order(t: Object) -> void:
	var game := Game.new()
	var player := FakePlayer.new()
	var economy := FakeEconomy.new()
	game._systems = {player = player, economy = economy}
	game._focus = player
	var jobs: Node = J.new()
	jobs.game = game
	jobs._doors = [{id = "a", pos = Vector3(0, 1, 0), name = "А"}, {id = "b", pos = Vector3(700, 1, 0), name = "Б"}]
	player.position = Vector3.ZERO
	t.ok(jobs.accept(jobs._doors[0], 0.0), "взял заказ")
	t.ok(not jobs.accept(jobs._doors[0], 0.0), "второй нельзя")
	t.ok(jobs.map_marks().size() == 1, "метка К")
	# идём пешком 700 studs по 16 в секунду
	var x := 0.0
	while not jobs.job.is_empty() and x < 800:
		x += 16.0 * 0.2
		player.position = Vector3(x * U.STUD, 0, 0)
		jobs._clock += 0.2
		jobs.step(0.2)
	t.ok(jobs.job.is_empty(), "заказ закрыт")
	t.near(economy.paid, J.reward(700), 0, "заплатили")
	t.ok(not jobs.accept(jobs._doors[0], 0.0), "перерыв 10 с")
	jobs._clock += 11
	player.position = Vector3.ZERO
	jobs.accept(jobs._doors[0], 0.0)
	player.position = Vector3(699 * U.STUD, 0, 0)
	jobs.step(0.2)
	t.ok(jobs.job.is_empty() and economy.paid == J.reward(700), "телепорт не оплачивается")
	for n: Node in [jobs, player, economy, game]:
		n.free()
