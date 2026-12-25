extends RefCounted
## Гараж в сохранении: старое сохранение, мусор, улучшения; миссии по рейтингу.

const Garage := preload("res://scripts/game/garage.gd")
const Save := preload("res://scripts/game/save.gd")
const Story := preload("res://scripts/game/story.gd")


func test_clean(t: Object) -> void:
	for raw: Variant in [null, "мусор", {}, {list = [{kind = "самолёт"}], now = 5}]:
		var d: Dictionary = Garage.clean(raw)
		t.ok(d.list.size() == 1 and d.list[0].kind == "taxi" and d.now == 0, "старое такси при любом мусоре")
	var good: Dictionary = Garage.clean({now = 1.0, list = [{kind = "taxi"}, {kind = "gentra", color = "b81f24", horn = 2.0, up = {engine = 9, brakes = 1.0}}]})
	t.ok(good.now == 1 and good.list[1].color == "b81f24" and good.list[1].horn == 2, "машина цела")
	t.ok(good.list[1].up == {engine = 3, brakes = 1, tyres = 0}, "ступени не больше трёх")


func test_upgrade_and_file(t: Object) -> void:
	var game := Game.new()
	var save: Node = Save.new()
	save.data = Save.default_profile()
	game._systems = {save = save}
	var garage: Node = Garage.new()
	garage.game = game
	game.testing = true
	garage.start()
	t.ok(garage.add("gentra") == 1 and garage.now == 0, "купленная ждёт в гараже")
	t.ok(garage.upgrade("engine") and garage.level("engine") == 1 and not garage.upgrade("крылья"), "ступень")
	save.data.points = 27
	var file := "user://test_a2_garage.json"
	t.ok(Save.write_file(file, save.data), "записал")
	var back: Dictionary = Save.read_file(file).data
	var d: Dictionary = Garage.clean(back.garage)
	t.ok(d.list.size() == 2 and d.list[0].up.engine == 1 and back.points == 27, "прочитал то же")
	DirAccess.remove_absolute(file)
	for n: Node in [garage, save, game]:
		n.free()


func test_missions_by_level(t: Object) -> void:
	var story: Node = Story.new()
	story.chapters = {one = {id = "one"}, two = {id = "two", level = 2}}
	t.ok(story.opened(story.chapters.one) and not story.opened(story.chapters.two), "рейтинг 1: вторая закрыта")
	t.ok(story.waiting().get("id") == "two", "ждёт рейтинга")
	story.free()
