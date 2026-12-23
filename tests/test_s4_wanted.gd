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
	for step: Array in [[63, 190, 4], [64, 60, 64], [104, 20, 104], [144, 0, 124], [204, 0, 124]]:
		W.decay(r, step[0])
		t.near(r.points, step[1], 0, "очки на %d" % step[0])
		t.near(r.unseen_from, step[2], 0, "отсчёт на %d" % step[0])


func test_story_decay(t: Object) -> void:
	var r: Dictionary = W.new_record()
	r.points = 140
	r.story = {every = 45.0, hide = 7.0, off_at = 45.0}
	for step: Array in [[5, 0, 140, 45], [45, 44, 60, 90], [90, 89, 20, 135], [135, 134, 0, 180]]:
		r.unseen_from = step[1]
		W.decay(r, step[0])
		t.near(r.points, step[2], 0, "глава: очки на %d" % step[0])
		t.near(r.story.off_at, step[3], 0, "глава: следующая на %d" % step[0])
	r.points = 140
	r.unseen_from = 100.0
	W.decay(r, 107)
	t.near(r.points, 0, 0, "спрятался 7 с")
