extends RefCounted
## План 19, задача 1. Ролики перед миссиями: файл есть, начинается, кончается сам и отпускает игру. Ролик играет по-настоящему, без окна.

const Story := preload("res://scripts/game/story.gd")
const Video := preload("res://scripts/game/stages/video.gd")
const SceneStage := preload("res://scripts/game/stages/scene.gd")
const State := preload("res://scripts/core/state.gd")
const FILMS := ["birthday", "osh", "race", "fire"]
const WAIT := 20.0 ## с: дольше ролик не открывается и не кончается


class FakeStory extends Node:
	var opened := 0
	var closed := 0
	func opened_show(_stage: Dictionary) -> void:
		opened += 1
	func closed_show(_stage: Dictionary) -> void:
		closed += 1


class FakeCtx extends RefCounted:
	var story: Node
	var game: Game
	var data := {}
	var stage := {}
	var crew: Object
	var cars: Object
	var finished := 0
	func done(_next := "") -> void:
		finished += 1


class FakeHud extends Node:
	var titles: Array = []
	func title(text: String, _sec: float) -> void:
		titles.append(text)
	func hush() -> void:
		pass
	func clear() -> void:
		pass
	func visible_all(_on: bool) -> void:
		pass


class Empty extends RefCounted:
	func run(_ctx: Object) -> void:
		pass


func _data(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % (id if id == "chapter_one" else "missions/" + id)))


func _stage(data: Dictionary, id: String) -> Dictionary:
	return data.stages.filter(func(s: Dictionary) -> bool: return s.id == id)[0]


func test_files(t: Object) -> void:
	for id: String in FILMS:
		var data := _data(id)
		var stage := _stage(data, "start")
		var ctx := FakeCtx.new()
		ctx.data = data
		ctx.stage = stage
		var scene: RefCounted = SceneStage.new()
		scene._ctx = ctx
		t.ok(scene._film_name() == id + "_start", id + ": сценка нашла свой ролик")
		t.ok(data.stages[0].next == "start" and stage.next == {birthday = "flowers", osh = "drive", race = "race", fire = "drive"}[id], id + ": ролик первый, за ним езда")
		t.ok(data.cars.taxi.model == ("FireEngine" if id == "fire" else "Taxi"), id + ": машина после ролика")
	t.ok(Video.film_of("osh", {film = "end"}) == "" and Video.film_of("osh", {}) == "", "нет файла или не просят: сценка")


## название миссии поверх ролика не показываем; без ролика показываем
func test_no_title(t: Object) -> void:
	for id: String in FILMS:
		var game := Game.new()
		var hud := FakeHud.new()
		game._systems = {hud = hud}
		var story: Node = Story.new()
		story.game = game
		var modules := {}
		for type: String in Story.ORDER_TYPES:
			modules[type] = Empty
		var data := _data(id)
		data.erase("props") # лоткам нужен город
		story.init(data, modules)
		story._open(data, "start")
		t.ok(hud.titles.is_empty(), id + ": с роликом названия нет " + str(hud.titles))
		story.abort()
		story._open(data, _stage(data, "start").next)
		t.ok(hud.titles.size() == 1, id + ": без ролика название есть")
		story.abort()
		story.free()
		hud.free()
		game.free()


func test_films_play(t: Object) -> void:
	for id: String in FILMS:
		var data := _data(id)
		await _show(t, id, data, _stage(data, "start"), id + "_start")
	var chapter := _data("chapter_one")
	await _show(t, "глава 1 с 37 с", chapter, _stage(chapter, "film_ambush"), "")


## до конца не ждём: увидели начало и кнопку, перематываем к последним 2 с и ждём, что ролик отпустит игру сам
func _show(t: Object, what: String, data: Dictionary, stage: Dictionary, film: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var game := Game.new()
	var state: Node = State.new()
	state.game = game
	tree.root.add_child(state)
	game._systems = {state = state}
	var ctx := FakeCtx.new()
	ctx.game = game
	ctx.data = data
	ctx.stage = stage
	ctx.story = FakeStory.new()
	tree.root.add_child(ctx.story)
	var video: RefCounted = Video.new()
	video.run(ctx, film)
	t.ok(tree.paused and state.mode() == "SHOW", what + ": мир на паузе")
	var from: float = video._part.from
	var to: float = video._part.to
	if film != "":
		t.ok(to > 20.0 and to < 32.0, "%s: длина ролика %.1f с" % [what, to])
	await _until(tree, video, ctx, func() -> bool: return video._state.seen and video._time > Video.SKIP_AFTER + 0.1)
	t.ok(video._state.phase == "video" and video._state.seen, "%s: играет (%s)" % [what, str(video._state)])
	t.ok(ctx.finished == 0 and video._skip.visible and not video._cover.visible, what + ": картинка открыта, «Пропустить» видно")
	t.ok(video._video.stream_position >= from - 0.25, "%s: место %.1f с" % [what, video._video.stream_position])
	video._video.stream_position = to - 2.0
	await _until(tree, video, ctx, func() -> bool: return ctx.finished > 0)
	t.ok(ctx.finished == 1 and ctx.story.closed == 1 and video._state.phase == "video", what + ": кончился сам")
	video.cleanup()
	t.ok(not tree.paused and state.playing(), what + ": игра отпущена")
	tree.paused = false
	ctx.story.free()
	state.free()
	game.free()


func _until(tree: SceneTree, video: RefCounted, ctx: FakeCtx, ready: Callable) -> void:
	var began := Time.get_ticks_usec()
	var last := began
	while not ready.call() and ctx.finished == 0 and last - began < WAIT * 1e6:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		video.step((now - last) / 1e6)
		last = now
