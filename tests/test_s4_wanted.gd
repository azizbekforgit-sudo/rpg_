extends RefCounted
## Розыск: эталон снят из старого WantedService (tools/team/luau.mjs).

const W := preload("res://scripts/game/wanted.gd")


func test_add_and_stars(t: Object) -> void:
	var r: Dictionary = W.new_record()
	t.ok(W.add_record(r, "hit", "a", 0, null) and not W.add_record(r, "hit", "a", 1, null), "один crimeId один раз")
	W.add_record(r, "carjack", "b", 2, null)
	t.near(r.points, 30, 0, "очки")
	t.near(W.stars_for(r.points), 1, 0, "звезда")
	W.add_record(r, "hitCop", "", 3, null)
	W.add_record(r, "downCop", "", 4, null)
	t.near(r.points, 190, 0, "очки полиции")
	t.near(W.stars_for(r.points), 3, 0, "три звезды")
	t.ok(not W.add_record(r, "nothing", "", 4, null), "чужое преступление")
	for p: Array in [[0, 0], [19, 0], [20, 1], [59, 1], [60, 2], [139, 2], [140, 3], [260, 4], [420, 5], [1000, 5]]:
		t.near(W.stars_for(p[0]), p[1], 0, "звёзды за %d" % p[0])


func test_decay(t: Object) -> void:
	var r: Dictionary = W.new_record()
	r.points = 190
	r.unseen_from = 4.0
	for step: Array in [[13, 190, 4], [14, 60, 14], [24, 20, 24], [33, 20, 24], [34, 0, 34], [90, 0, 34]]:
		W.decay(r, step[0])
		t.near(r.points, step[1], 0, "очки на %d" % step[0])
		t.near(r.unseen_from, step[2], 0, "отсчёт на %d" % step[0])


## пока экипаж едет, звезда не гаснет
func test_decay_waits_police(t: Object) -> void:
	var r: Dictionary = W.new_record()
	r.points = 20
	r.hunt_from = 25.0
	W.decay(r, 34)
	t.near(r.points, 20, 0, "полиция ещё едет")
	W.decay(r, 35)
	t.near(r.points, 0, 0, "10 с искали и не нашли")


func test_story_decay(t: Object) -> void:
	var r: Dictionary = W.new_record()
	r.points = 140
	r.story = {first = 90.0, hide = 10.0, off_at = 0.0}
	# [сейчас, когда видели, очки]: до 90-й секунды ничего, дальше звезда за каждые 10 с без полиции
	for step: Array in [[80, 5, 140], [90, 85, 140], [95, 85, 60], [104, 85, 60], [105, 85, 20], [112, 110, 20], [120, 110, 0]]:
		r.unseen_from = step[1]
		W.decay(r, step[0])
		t.near(r.points, step[2], 0, "глава: очки на %d" % step[0])
