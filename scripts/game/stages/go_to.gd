extends RefCounted
## Начало главы или миссии (go_to): кто-то или что-то ждёт игрока вне главы, E начинает.
## Глава 1: пустое жёлтое такси у хокимията, «Начать сюжет». Миссия: человек, который просит помочь.

const NEAR := 3.4 ## м
const WAVE := 4.0
const COLOR := Color(0.75, 0.51, 1.0)

var story: Node
var _data := {}
var _crew: Object
var _cars: Object
var _who := ""
var _at := Vector3.ZERO ## м
var _wave := 0.0


func stand(owner_: Node, chapter := {}) -> void:
	story = owner_
	_data = chapter if not chapter.is_empty() else story.data
	var first: Dictionary = _data.stages[0]
	var places: Object = story._part("places", _data)
	var zero: Dictionary = places.get_place(first.place) if places else {}
	if zero.is_empty():
		push_warning("[story] нет места " + str(first.place))
		return
	_at = zero.pos * U.STUD
	_who = first.get("who", "")
	if _who != "": # человек на тротуаре, его машина рядом
		_at = places.offset(zero, story.lane_of(first.place) + 6.3 + 9.0, 0).pos * U.STUD
		_cars = story._part("story_cars", _data)
		if _cars:
			var car: Object = _cars.put("taxi", places.offset(zero, story.lane_of(first.place), 0))
			if car:
				car.set_meta("story_locked", true)
	if _who != "":
		_crew = story._part("crew", _data)
		if _crew:
			_crew.put(_who, _at / U.STUD, zero.pos)
	else:
		_cars = story._part("story_cars", _data)
		if _cars:
			var taxi: Object = _cars.put("taxi", zero)
			if taxi:
				taxi.set_meta("story_locked", true) # сесть можно только кнопкой «Начать сюжет»


func unstand() -> void:
	for part: Object in [_crew, _cars]:
		if part:
			part.clear()
			if part is Node:
				(part as Node).queue_free()
	_crew = null
	_cars = null


func mark() -> Dictionary:
	return {text = _data.get("mark", "1"), pos = _at, color = COLOR}


func ask(pos: Vector3) -> Dictionary:
	var d := Vector2(pos.x - _at.x, pos.z - _at.z).length()
	if d > NEAR or absf(pos.y - _at.y) > 3.0:
		return {}
	var name_: String = _data.get("cast", {}).get(_who, {}).get("name", "")
	# кнопка сюжета важнее соседних: сесть в стоящую рядом машину, поговорить с прохожим
	return {dist = d * 0.1, text = prompt_text(story.passed(_data.id), name_), call = story.begin.bind(_data.id)}


static func prompt_text(done: bool, who := "") -> String:
	if who == "":
		return "E — начать сюжет заново" if done else "E — Начать сюжет"
	return "E — %s (%s)" % ["помочь ещё раз" if done else "помочь", who]


func step(dt: float) -> void:
	_wave -= dt
	if _crew and _wave <= 0:
		_wave = WAVE
		_crew.play(_who, "wave")


func run(ctx: Object) -> void:
	ctx.done()


## после главы 1: такси и Карим у библиотеки, игрок рядом. После миссии всё остаётся, где было
func finish(game: Game, run_: Dictionary) -> void:
	var places: Object = run_.get("places")
	if places == null or run_.get("crew") == null or not run_.crew._cast.has("karim"):
		return
	var zero: Dictionary = places.get_place("library")
	if zero.is_empty():
		return
	if run_.get("cars"):
		run_.cars.put("taxi", places.offset(zero, 6, 0))
	run_.crew.put("karim", places.offset(zero, 17, 0).pos, places.offset(zero, 6, 0).pos)
	var player := game.sys("player")
	if player:
		var at: Dictionary = places.offset(zero, 13, 0)
		player.teleport(at.pos * U.STUD + Vector3(0, 3 * U.STUD, 0), at.yaw)
