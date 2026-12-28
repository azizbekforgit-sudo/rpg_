extends RefCounted
## Режиссёр живого города: когда случаю не место, как далеко он появляется, и память через сохранение.

const Cases := preload("res://scripts/life/cases.gd")
const After := preload("res://scripts/life/after.gd")
const Chronicle := preload("res://scripts/life/chronicle.gd")
const Save := preload("res://scripts/game/save.gd")
const FILE := "user://test_life_save.json"


class Story extends Node:
	var on := false
	func busy() -> bool:
		return on


class Wanted extends Node:
	var stars := 0


class Jobs extends Node:
	var job := {}


class Taxi extends Node:
	var state := "off"


class Player extends Node3D:
	var hp := 100.0


## игра без города: только системы, которые спрашивает режиссёр
func _game() -> Game:
	var g := Game.new()
	g._systems = {story = Story.new(), wanted = Wanted.new(), jobs = Jobs.new(), taxi = Taxi.new(), player = Player.new()}
	g.is_ready = true
	return g


func _free(g: Game, life: Node) -> void:
	life.after.free()
	life.free()
	for n: Node in g._systems.values():
		n.free()
	g.free()


func test_not_now(t: Object) -> void:
	var g := _game()
	var life := Cases.new()
	life.game = g
	life.chronicle = Chronicle.new()
	life.after = After.new(life)
	life.after._next = 1e9 # последствиям нужен город, здесь они молчат
	life._wait = 30.0
	t.ok(not life.busy(), "свободный игрок: случаям можно")
	life._physics_process(1.0)
	t.near(life._wait, 29.0, 0.001, "ждём следующий случай")
	var why := {
		"миссия": func(on: bool) -> void: g.sys("story").on = on,
		"погоня": func(on: bool) -> void: g.sys("wanted").stars = 1 if on else 0,
		"курьер": func(on: bool) -> void: g.sys("jobs").job = {kind = "pizza"} if on else {},
		"заказ такси": func(on: bool) -> void: g.sys("taxi").state = "ride" if on else "off",
		"игрок упал": func(on: bool) -> void: g.sys("player").hp = 0.0 if on else 100.0,
	}
	for name_: String in why:
		why[name_].call(true)
		life._wait = 0.5
		life._physics_process(1.0)
		t.ok(life.busy() and life.runs.is_empty(), name_ + ": случай не ставится")
		t.near(life._wait, 0.5, 0.0, name_ + ": ожидание стоит")
		why[name_].call(false)
		t.ok(not life.busy(), name_ + " кончилась: снова можно")
	_free(g, life)


func test_far(t: Object) -> void:
	var me := Vector3(100, 0, 100)
	t.ok(not Cases.hidden(me, me + Vector3(0, 0, 59.0)), "59 м: на глазах")
	t.ok(not Cases.hidden(me, me + Vector3(30, 60, 30)), "высота не считается")
	t.ok(Cases.hidden(me, me + Vector3(0, 0, 61.0)), "61 м: можно")
	t.ok(Cases.RING[0] >= 80.0 and Cases.RING[1] <= 200.0, "кольцо 80-200 м")


func test_when(t: Object) -> void:
	var day := {"when": {"hours": [7, 22]}}
	var night := {"when": {"hours": [20, 4]}}
	t.ok(Cases.fits(day, 12.0, INF, INF) and not Cases.fits(day, 23.0, INF, INF), "дневной")
	t.ok(Cases.fits(night, 1.0, INF, INF) and Cases.fits(night, 21.0, INF, INF) and not Cases.fits(night, 12.0, INF, INF), "через полночь")
	t.ok(not Cases.fits(day, 12.0, 599.0, INF) and Cases.fits(day, 12.0, 601.0, INF), "тот же не раньше 10 минут")
	t.ok(not Cases.fits(day, 12.0, INF, 1799.0) and Cases.fits(day, 12.0, INF, 1801.0), "в том же районе не раньше 30")


## записали, сохранили на диск, прочитали новой летописью: то же самое
func test_memory(t: Object) -> void:
	var save := Save.new()
	save.data = Save.default_profile()
	var one := Chronicle.new(save)
	one.clock = 77.5
	one.add("broken_car", "helped", "0:1", {key = "driver", model = 12, name = "Botir aka"}, true)
	one.add("broken_car", "passed_by", "2:-1", {}, false)
	one.due.append({do = "greet_on_road", at = 1277.5, who = "driver"})
	one.store()
	t.ok(Save.write_file(FILE, save.data), "сохранение записано")
	var other := Save.new()
	other.load_from(FILE)
	var two := Chronicle.new(other)
	t.near(two.clock, 77.5, 0.001, "часы")
	t.near(two.rows.size(), 2, 0, "записи")
	t.ok(two.has("broken_car", "helped") and two.rows[0].good and two.rows[0].who.name == "Botir aka" and two.rows[0].where == "0:1", "первая запись цела")
	t.near(two.passed_row("2:-1"), 1, 0, "проехал мимо один раз")
	t.near(two.due.size(), 1, 0, "последствие ждёт")
	for i in 250:
		two.add("x%d" % i, "helped", "0:0", {}, true)
	t.ok(two.rows.size() == Chronicle.MOST and two.rows[-1].what == "x249", "только последние 200")
	two.read({rows = [{what = 1}, "мусор"], clock = "нет"})
	t.ok(two.rows.is_empty() and two.clock == 0.0, "битое сохранение не роняет игру")
	DirAccess.remove_absolute(FILE)
	save.free()
	other.free()
