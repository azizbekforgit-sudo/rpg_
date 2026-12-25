extends RefCounted
## Сохранённый этап: место читается обратно, чужое и битое не ломает «Продолжить».

const Story := preload("res://scripts/game/story.gd")

class FakeSave extends Node:
	var data := {}
	func take(key: String, default: Variant = null) -> Variant:
		return data.get(key, default)


func test_saved_stage(t: Object) -> void:
	var game := Game.new()
	var save := FakeSave.new()
	var story: Node = Story.new()
	story.game = game
	game._systems = {save = save}
	story.chapters = {one = {id = "one", stages = [{id = "meet", type = "go_to"}, {id = "drive", type = "drive_to"}]}}
	var place := {pos = Vector3(1.5, 2.0, -3.0), yaw = 0.5}
	var raw: Variant = JSON.parse_string(JSON.stringify(Story._pack(place)))
	t.ok(Story._unpack(raw) == place, "место через файл и обратно")
	t.ok(Story._unpack(null).is_empty() and Story._unpack([1, 2, "x", 4]).is_empty(), "битое место")
	t.ok(story.saved_stage().is_empty(), "старое сохранение без этапа")
	save.data.checkpoint = {chapter = "one", stage = "drive", player = raw}
	t.ok(story.saved_stage().get("stage") == "drive", "этап найден")
	save.data.checkpoint = {chapter = "one", stage = "нет такого", player = raw}
	t.ok(story.saved_stage().is_empty(), "этапа больше нет")
	save.data.checkpoint = "мусор"
	t.ok(story.saved_stage().is_empty(), "мусор вместо этапа")
	for n: Node in [story, save, game]:
		n.free()
