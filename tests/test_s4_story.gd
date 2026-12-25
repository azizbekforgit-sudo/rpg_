extends RefCounted
## Ядро главы (порядок, провал, повтор, награда) и ход раздела видео.

const Story := preload("res://scripts/game/story.gd")
const Video := preload("res://scripts/game/stages/video.gd")

class Fake extends RefCounted:
	static var last: RefCounted
	static var log_: Array = []
	func prepare(ctx: RefCounted) -> void:
		log_.append("prepare " + ctx.stage.id)
	func run(ctx: RefCounted) -> void:
		last = ctx
		log_.append("run %s %d" % [ctx.stage.id, ctx.try_n])
	func cleanup() -> void:
		log_.append("cleanup")


class FakeEconomy extends Node:
	var paid: Array = []
	func chapter(_id: String, reward: int) -> int:
		paid.append(reward)
		return reward
	func chapter_done(_id: String) -> bool:
		return not paid.is_empty()


func _make(game: Game) -> Node:
	var chapter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/chapter_one.json"))
	var modules := {}
	for type: String in Story.ORDER_TYPES:
		modules[type] = Fake
	var story: Node = Story.new()
	story.game = game
	story.init(chapter, modules)
	return story


func test_whole_chapter(t: Object) -> void:
	var game := Game.new()
	var economy := FakeEconomy.new()
	game._systems = {economy = economy}
	var story := _make(game)
	Fake.log_.clear()
	t.ok(not story.busy() and story.begin() and story.busy() and not story.begin(), "начать можно один раз")
	story.step(0.1)
	var seen: Array = []
	for i in 40:
		if not story.busy():
			break
		seen.append(story.stage_id)
		Fake.last.done()
		story.step(0.1)
	var want := []
	for s: Dictionary in story.data.stages.slice(1):
		want.append(s.id)
	t.ok(seen == want, "порядок этапов: " + str(seen))
	t.ok(economy.paid == [500000], "награда один раз")
	# игровые этапы после видео расставлены при начале видео, второй раз не расставляются
	t.ok(Fake.log_.count("prepare drive") == 1 and Fake.log_.find("prepare drive") > Fake.log_.find("run film_intro 1"), "расстановка во время видео")
	story.free()
	economy.free()
	game.free()


func test_fail_repeats_only_stage(t: Object) -> void:
	var game := Game.new()
	var story := _make(game)
	Fake.log_.clear()
	story.begin()
	story.step(0.1)
	while story.stage_id != "drive":
		Fake.last.done()
		story.step(0.1)
	var old: RefCounted = Fake.last
	old.fail("car_destroyed")
	story.step(0.1)
	old.done() # поздний ответ прошлой попытки ничего не делает
	story.step(1.0)
	t.ok(Fake.log_.back() == "cleanup", "ещё ждёт повтора")
	story.step(2.6)
	t.ok(story.stage_id == "drive" and Fake.log_.back() == "run drive 2", "повтор того же этапа: " + str(Fake.log_.back()))
	t.ok(Fake.log_.count("run film_intro 1") == 1, "видео заново не показывали")
	t.ok(Fake.log_[Fake.log_.size() - 2] == "prepare drive", "перед повтором расставили")
	story.player_down()
	story.step(0.1)
	story.step(3.6)
	t.ok(Fake.log_.back() == "run drive 3", "вырубили: тоже повтор этапа")
	story.abort()
	t.ok(not story.busy(), "выход из главы")
	story.free()
	game.free()


func test_video_logic(t: Object) -> void:
	var s: Dictionary = Video.new_state(37, 53, true, 0)
	t.ok(not Video.advance(s, 0.1, true, 0, false) and s.phase == "video", "загрузилось")
	t.ok(not Video.advance(s, 1, true, 0, false) and not s.seen, "перемотка ещё не дошла")
	t.ok(not Video.advance(s, 2, true, 37.5, false) and s.seen, "дошла")
	t.ok(Video.advance(s, 17, true, 52.9, false), "конец раздела")
	s = Video.new_state(37, 53, false, 0)
	t.ok(not Video.advance(s, 15.9, false, 0, false) and Video.advance(s, 16, false, 0, false), "без файла: по длине раздела")
	s = Video.new_state(0, 37, true, 0)
	Video.advance(s, 8, false, 0, false)
	t.ok(s.phase == "text", "не открылось за 8 с")
	t.near(Video.line_at([1.0, 8.9, 12.7], 0.5), 0, 0, "рано")
	t.near(Video.line_at([1.0, 8.9, 12.7], 9.0), 2, 0, "вторая реплика")


func test_replay_prompt(t: Object) -> void:
	var go_to := load("res://scripts/game/stages/go_to.gd")
	t.ok(go_to.prompt_text(false) == "E — Начать сюжет", "первый раз")
	t.ok(go_to.prompt_text(true) == "E — начать сюжет заново", "повтор")
	t.ok(go_to.prompt_text(false, "Лола") == "E — помочь (Лола)", "миссия")
