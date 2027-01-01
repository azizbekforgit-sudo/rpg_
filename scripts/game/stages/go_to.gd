extends RefCounted
## Начало главы или миссии (go_to): кружок на дороге и тот, кто просит помочь, рядом.
## Игрок въезжает в кружок на своей машине и останавливается: миссия началась, выходить не надо. Пешком: E у кружка.
## Пройденная сама не начинается: только по E.
## Глава 1 у нового игрока: пустое жёлтое такси у хокимията, «Начать сюжет»; оно и станет его машиной.

const Words := preload("res://scripts/game/words.gd")
const NEAR := 5.0 ## м: пешком E отсюда
const RING := 5.5 ## м от середины кружка до машины
const SLOW := 1.5 ## м/с: остановился
const HOLD := 0.4 ## с стоит, чтобы проезд мимо не считался
const AWAY := 14.0 ## м: выехал из кружка, можно начинать снова
const WAVE := 4.0
const ICONS := ["story", "osh", "race", "fire", "birthday"] ## рисунки миссий в map_icons.gd
const COLOR := Color("ffc42e")
const SEEN := 150.0 ## м: отсюда виден кружок на дороге
const DONE := Color(0.55, 0.57, 0.62) ## пройденная, можно повторить

var story: Node
var _data := {}
var _crew: Object
var _cars: Object
var _who := ""
var _at := Vector3.ZERO ## м: человек или такси
var _ring := Vector3.ZERO ## м: кружок
var _circle: MeshInstance3D ## он же на асфальте, виден, пока миссия не началась
var _wave := 0.0
var _still := 0.0
var _armed := false ## игрок был снаружи кружка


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
	_ring = _at
	_who = first.get("who", "")
	if _who != "": # человек на тротуаре, кружок на дороге рядом
		var lane: float = story.lane_of(first.place)
		_ring = places.offset(zero, lane, 0).pos * U.STUD
		_at = places.offset(zero, lane + 6.3 + 9.0, 0).pos * U.STUD
		_crew = story._part("crew", _data)
		if _crew:
			_crew.put(_who, _at / U.STUD, zero.pos)
		if not story.passed(_data.id) and story is Node:
			_circle = preload("res://scripts/game/hud.gd")._make_beam()
			_circle.scale = Vector3(RING / 3.0, 0.3, RING / 3.0) # столб hud.gd: радиус 3 м, высота 4 м
			_circle.visible = true
			_circle.visibility_range_end = SEEN
			story.add_child(_circle)
			_circle.position = _ring + Vector3.UP * 0.6
	elif story.own_car() == null and not story.passed(_data.id): # новый игрок: его будущее такси
		_cars = story._part("story_cars", _data)
		if _cars:
			var taxi: Object = _cars.put("taxi", zero)
			if taxi:
				taxi.set_meta("story_locked", true) # сесть можно только кнопкой «Начать сюжет»


## началась миссия: такси главы 1 отдаём ей, остальное убираем
func unstand() -> void:
	if _circle:
		_circle.queue_free()
		_circle = null
	if _cars:
		var taxi: Object = _cars.get_car("taxi")
		if taxi and story.own_car() == null:
			_cars.release("taxi")
			story.own = taxi
	for part: Object in [_crew, _cars]:
		if part:
			part.clear()
			if part is Node:
				(part as Node).queue_free()
	_crew = null
	_cars = null


func spot() -> Vector3:
	return _ring


## рисунок миссии: поле mark в данных, пока там цифра, то по имени миссии
func mark() -> Dictionary:
	var icon := str(_data.get("mark", ""))
	if icon not in ICONS:
		icon = _data.id if _data.id in ICONS else "story"
	return {icon = icon, id = _data.id, name = story.title_of(_data), done = story.passed(_data.id), pos = _ring, color = DONE if story.passed(_data.id) else COLOR}


func ask(pos: Vector3) -> Dictionary:
	var d := INF
	for at: Vector3 in [_at, _ring]:
		if absf(pos.y - at.y) < 3.0:
			d = minf(d, Vector2(pos.x - at.x, pos.z - at.z).length())
	if d > NEAR or story.excusing():
		return {}
	var first_car: Object = _cars.get_car("taxi") if _cars else null
	var enter: Node = story.game.sys("enter") if story.game else null
	if first_car and enter and enter.has_method("board") and not story.passed(_data.id): # новый игрок: садится анимацией, глава начинается за рулём
		return {dist = d * 0.1, text = Words.t("сесть в такси"), call = enter.board.bind(first_car, story.begin.bind(_data.id))}
	var who: Dictionary = _data.get("cast", {}).get(_who, {})
	# расстояние честное: своя машина ближе кружка, значит E сажает в неё.
	# Кроме запертого такси нового игрока: своей машины нет, а багажник не должен перебивать «Начать сюжет»
	return {dist = d * 0.1 if _cars else d, text = prompt_text(story.passed(_data.id), str(who.get("uz" if Words.uz and who.has("uz") else "name", ""))), call = story.begin.bind(_data.id)}


static func prompt_text(done: bool, who := "") -> String:
	if who == "":
		return Words.t("начать сюжет заново" if done else "Начать сюжет")
	return Words.f("помочь ещё раз (%s)" if done else "помочь (%s)", [who])


func step(dt: float) -> void:
	_wave -= dt
	if _crew and _wave <= 0:
		_wave = WAVE
		_crew.play(_who, "wave")
	if story.game == null or story.busy():
		return
	var car: Object = story.driven()
	var me: Vector3 = story.game.focus().global_position
	var away := Vector2(me.x - _ring.x, me.z - _ring.z).length()
	_armed = _armed or away > AWAY
	_still = _still + dt if car and _armed and away < RING and not story.passed(_data.id) and car.linear_velocity.length() < SLOW else 0.0
	if _still > HOLD:
		_still = 0.0
		story.begin(_data.id)


func run(ctx: Object) -> void:
	ctx.done()


## после главы 1 всё как в последнем кадре: такси у бордюра, Карим и игрок лицом друг к другу. После миссии всё остаётся, где было
func finish(game: Game, run_: Dictionary) -> void:
	var places: Object = run_.get("places")
	if places == null or run_.get("crew") == null or not run_.crew._cast.has("karim"):
		return
	var zero: Dictionary = places.get_place("library")
	if zero.is_empty():
		return
	if run_.get("cars"):
		run_.cars.put("taxi", places.offset(zero, 6.5, 0))
	run_.crew.put("karim", places.offset(zero, 17.2, 0).pos, places.offset(zero, 6.5, 0).pos)
	var player := game.sys("player")
	if player:
		var at: Dictionary = places.offset(zero, 13.1, 0, -PI / 2) # лицом к тротуару, к Кариму
		player.teleport(at.pos * U.STUD + Vector3(0, 3 * U.STUD, 0), at.yaw)
