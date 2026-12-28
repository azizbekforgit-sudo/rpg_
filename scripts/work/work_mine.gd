extends Node
## Своя машина ждёт: последняя машина, которую вёл герой, стоит там, где он её оставил, и переживает выход из игры.
## Не считаются служебная, машины задач и сюжета и своё такси (его хранит story.gd). Мета "mine".

const SPAWN_NEAR := 45.0 ## м: ближе земля города уже твёрдая

var work: Work
var game: Game
var mine: Car
var kept := {} ## {kind, pos, yaw, color}: из сохранения, машина ещё не поставлена

var _since := 0.0


func restore() -> void:
	var save := game.sys("save")
	var got: Variant = save.take("my_car") if save else null
	kept = got if got is Dictionary and Car.INFO.has(str(got.get("kind", ""))) and got.get("pos") is Array and got.pos.size() == 3 else {}


func fits(car: Car) -> bool:
	var story := game.sys("story")
	return car.driver == "player" and not car.has_meta("work_car") and not car.has_meta("work_task_car") and not car.has_meta("story_locked") \
		and not car.has_meta("story_car") and not (story and (story.own_car() == car or story.busy()))


## м или null
func at() -> Variant:
	if is_instance_valid(mine):
		return mine.global_position if mine.is_inside_tree() and mine.driver != "player" else null
	return null if kept.is_empty() else Vector3(kept.pos[0], kept.pos[1], kept.pos[2])


func _physics_process(dt: float) -> void:
	if game != null and game.is_ready:
		tick(dt)


func tick(dt: float) -> void:
	var enter := game.sys("enter")
	var now: Car = enter.car_of_player() if enter else null
	if now != null and now != mine and fits(now):
		take(now)
	if mine != null and (not is_instance_valid(mine) or mine.is_queued_for_deletion()):
		mine = null
		_store()
	_since += dt
	if _since < 1.0:
		return
	_since = 0.0
	if mine == null and not kept.is_empty():
		_put()
	if mine != null and mine.global_position.y > -15.0:
		_store()


func take(car: Car) -> void:
	var traffic := game.sys("traffic")
	if is_instance_valid(mine):
		mine.remove_meta("mine")
		if traffic: # прежняя снова обычная брошенная: поток уберёт её, когда никто не видит
			traffic._promoted[mine] = 0.0
	mine = car
	kept = {}
	mine.set_meta("mine", true)
	if traffic:
		traffic._promoted.erase(car)
	var cars := game.sys("cars")
	if cars: # не уезжает «домой» на стоянку
		cars._homes.erase(car)


func _put() -> void:
	var to: Vector3 = at()
	var me := game.focus()
	var cars := game.sys("cars")
	if me == null or cars == null or me.global_position.distance_to(to) > SPAWN_NEAR or cars.nearest(to, 3.0) != null:
		return
	var color := str(kept.get("color", ""))
	var car: Car = cars.spawn(kept.kind, work.ground(to), float(kept.get("yaw", 0.0)), {color = Color.html(color)} if color != "" and Color.html_is_valid(color) else {})
	take(car)


func _store() -> void:
	var save := game.sys("save")
	if save == null:
		return
	if mine == null:
		save.store("my_car", {})
		return
	var p := mine.global_position
	save.store("my_car", {kind = mine.kind, pos = [p.x, p.y - mine.height, p.z], yaw = mine.global_rotation.y,
		color = (mine.tint as Color).to_html(false) if mine.tint is Color else ""})
