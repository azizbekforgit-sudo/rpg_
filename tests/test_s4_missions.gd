extends RefCounted
## Миссии после главы 1: данные целы, условия реплик, плов, резинка гонки, следующий этап.

const Scene_ := preload("res://scripts/game/stages/scene.gd")
const Cargo := preload("res://scripts/game/cargo.gd")
const Race := preload("res://scripts/game/stages/race.gd")
const Clock := preload("res://scripts/game/clock.gd")
const Places := preload("res://scripts/game/places.gd")
const Story := preload("res://scripts/game/story.gd")


func test_data(t: Object) -> void:
	var list: Array = ["birthday", "osh", "race", "fire"].map(func(id: String) -> Dictionary:
		return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/missions/%s.json" % id)))
	t.ok(list.map(func(m: Dictionary) -> String: return m.id) == ["birthday", "osh", "race", "fire"], "четыре миссии")
	var places: RefCounted = Places.new()
	var before := "chapter_one"
	for m: Dictionary in list:
		var ids: Array = m.stages.map(func(s: Dictionary) -> String: return s.id)
		t.ok(int(m.reward) == 250000 and m.after == before, m.id + ": награда и открывает её " + before)
		before = m.id
		for s: Dictionary in m.stages:
			t.ok(ResourceLoader.exists("res://scripts/game/stages/%s.gd" % s.type), "%s: этап %s" % [m.id, s.type])
			t.ok(not s.has("next") or s.next in ids or s.next == "done", "%s: после %s идёт %s" % [m.id, s.id, s.get("next")])
			t.ok(not s.has("place") or s.get("here", false) or not places.get_place(s.place).is_empty(), "%s: место %s" % [m.id, s.get("place")])
			for id: String in Scene_.lines_of(s, {}):
				t.ok(m.lines.has(id), "%s: реплика %s" % [m.id, id])
		for id: String in m.lines:
			t.ok(ResourceLoader.exists("res://assets/story/voice/%s_%s.mp3" % [m.id, id]), "голос %s_%s" % [m.id, id])
			t.ok(m.lines[id].who == "player" or m.cast.has(m.lines[id].who), "кто говорит " + id)


func test_scene_length(t: Object) -> void:
	t.ok(Scene_.fits([3.0, 3.0, 3.0], 7.0) == 2 and Scene_.fits([9.0, 1.0], 7.0) == 1 and Scene_.fits([], 7.0) == 0, "сценка до 10 с")


func test_rules(t: Object) -> void:
	t.ok(Scene_.holds("right_3", {right = 3}) and not Scene_.holds("right_0", {right = 3}), "три верных")
	t.ok(Scene_.holds("right_0", {}) and Scene_.holds("right_1_2", {right = 1}), "ноль и один")
	t.ok(Scene_.holds("late", {on_time = false}) and not Scene_.holds("on_time", {on_time = false}), "опоздал")
	t.ok(Scene_.holds("cargo_over_85", {cargo = 86.0}) and Scene_.holds("cargo_under_85", {cargo = 85.0}), "плов")
	var rule := {spill_when = {sideways = 60.0, braking = 109.0}, spill_per_second = 16.0}
	t.near(Cargo.spill(rule, 59.0, 0.0), 0.0, 0.001, "мягкий поворот")
	t.near(Cargo.spill(rule, -120.0, 0.0), 16.0, 0.001, "двойной порог")
	var osh: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/missions/osh.json"))
	var cargo: Dictionary = osh.stages.filter(func(x: Dictionary) -> bool: return x.has("cargo"))[0].cargo
	t.ok(Cargo.spill(cargo, 29.0, 24.0) == 0.0 and Cargo.spill(cargo, 59.0, 0.0) > 5.0 and Cargo.spill(cargo, 0.0, 30.0) > 0.0, "плов: спокойно не льётся, резко льётся")
	var band := {ahead = 0.76, behind = 1.16}
	t.near(Race.band(-500.0, band), 1.16, 0.001, "отстал: быстрее")
	t.near(Race.band(500.0, band), 0.76, 0.001, "впереди: медленнее")
	t.ok(Race.crossed(20.0, -20.0, -25.0) and Race.crossed(30.0, 2.0, -5.0), "ворота: рядом с серединой и по краю дороги")
	t.ok(not Race.crossed(30.0, -4.0, -8.0) and not Race.crossed(30.0, -2.0, 3.0) and not Race.crossed(70.0, 2.0, -5.0), "ворота: не доехал, задом, другая улица")
	t.ok(Clock.text(61.2) == "1:02" and Clock.text(-5.0) == "0:00", "часы")


func test_next_and_open(t: Object) -> void:
	var story: Node = Story.new()
	t.ok(story.opened({id = "x"}) and not story.opened({id = "y", after = "chapter_one"}), "миссии закрыты до главы 1")
	story.free()
