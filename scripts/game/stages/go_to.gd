extends RefCounted
## Этап meet (go_to): профессор и такси ждут у start вне главы; E «поговорить» начинает главу.
## Старое: Stages/go_to; конец главы: StoryService.complete.

const PROF := Vector2(14, 0) ## от нуля start
const TAXI := Vector2(5.5, 10)
const NEAR := 10.0
const WAVE := 4.0

var story: Node
var _crew: Object
var _cars: Object
var _at := Vector3.ZERO ## профессор, studs
var _wave := 0.0


func stand(owner_: Node) -> void:
	story = owner_
	var places: Object = story._part("places")
	var zero: Dictionary = places.get_place(story.data.stages[0].place) if places else {}
	if zero.is_empty():
		push_warning("[story] нет места start")
		return
	_at = places.offset(zero, PROF.x, PROF.y).pos
	_crew = story._part("crew")
	if _crew:
		_crew.put("aziz", _at, zero.pos)
	_cars = story._part("story_cars")
	if _cars:
		var taxi: Object = _cars.put("taxi", places.offset(zero, TAXI.x, TAXI.y))
		if taxi:
			taxi.set_meta("story_locked", true) # такси профессора ничьё


func unstand() -> void:
	for part: Object in [_crew, _cars]:
		if part:
			part.clear()
			if part is Node:
				(part as Node).queue_free()
	_crew = null
	_cars = null


func ask(pos: Vector3) -> Dictionary:
	var d := Vector2(pos.x / U.STUD - _at.x, pos.z / U.STUD - _at.z).length()
	if d > NEAR:
		return {}
	var economy: Node = story.game.sys("economy")
	var done: bool = economy != null and economy.chapter_done(story.data.id)
	return {dist = d * U.STUD, text = prompt_text(done), call = story.begin}


## после пройденной главы профессор предлагает повтор (старый NpcView)
static func prompt_text(done: bool) -> String:
	return "E — %s (Профессор Азиз)" % ("пройти ещё раз" if done else "поговорить")


func step(dt: float) -> void:
	_wave -= dt
	if _crew and _wave <= 0:
		_wave = WAVE
		_crew.play("aziz", "wave")


func run(ctx: Object) -> void:
	ctx.done()


## после главы: такси и Карим у библиотеки, игрок рядом
func finish(game: Game, run_: Dictionary) -> void:
	var places: Object = run_.get("places")
	var zero: Dictionary = places.get_place("library") if places else {}
	if zero.is_empty():
		return
	if run_.get("cars"):
		run_.cars.put("taxi", places.offset(zero, 6, 0))
	if run_.get("crew"):
		run_.crew.put("karim", places.offset(zero, 17, 0).pos, places.offset(zero, 6, 0).pos)
	var player := game.sys("player")
	if player:
		var at: Dictionary = places.offset(zero, 13, 0)
		player.teleport(at.pos * U.STUD + Vector3(0, 3 * U.STUD, 0), at.yaw)
