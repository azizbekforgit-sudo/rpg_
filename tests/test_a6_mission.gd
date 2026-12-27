extends RefCounted
## Водители миссий и начало миссии: чистая логика. Живая проверка: tools/mission_start.gd и tools/mission_drivers.gd.

const Pilot := preload("res://scripts/game/pilot.gd")
const SceneStage := preload("res://scripts/game/stages/scene.gd")
const Story := preload("res://scripts/game/story.gd")


func test_along(t: Object) -> void:
	var line := [Vector3(10, 0, 0), Vector3(10, 0, 10)]
	t.ok(Pilot.along(Vector3.ZERO, line, 4.0).is_equal_approx(Vector3(4, 0, 0)), "точка впереди на прямой")
	t.ok(Pilot.along(Vector3.ZERO, line, 15.0).is_equal_approx(Vector3(10, 0, 5)), "точка впереди за углом")
	t.ok(Pilot.along(Vector3.ZERO, line, 99.0).is_equal_approx(Vector3(10, 0, 10)), "дальше конца маршрута не уходит")


func test_scene_whole(t: Object) -> void:
	t.ok(SceneStage.fits([4.0, 4.0, 5.0, 4.0, 4.0], SceneStage.LIMIT - SceneStage.CLOSE) == 5, "все реплики начала миссии в кадре")


func test_no_invite(t: Object) -> void:
	var story := Story.new()
	t.ok(story.invite() == "", "без миссии рядом предложения нет")
	story.accept()
	t.ok(not story.busy(), "E без предложения ничего не начинает")
	story.free()
