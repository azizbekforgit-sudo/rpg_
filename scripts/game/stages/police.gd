extends RefCounted
## Этап police: уйти от полиции за 45-70 с. Машины ведёт pilot.gd, звёзды считает wanted.gd.
## До first_star_off рация ведёт игрока, спрятаться нельзя. Потом полиция знает только место, где видела его:
## не видит hidden_for секунд, и гаснет звезда, потом следующая. После EASE_FROM полиция выдыхается.
## Волны: press секунд давят, rest секунд передышка, потом новая машина спереди или сбоку.

const Escape := preload("res://scripts/game/stages/escape.gd")
const Drive := preload("res://scripts/game/stages/drive_to.gd")
const SIGHT := 75.0 ## м
const EASE_FROM := 45.0 ## с: дальше едут медленно и видят на SIGHT_LATE, чтобы этап не затянулся
const SIGHT_LATE := 40.0 ## м
const SPEED := 112.0 ## studs/с
const REST := 62.0
const BUST_DIST := 9.0 ## м
const BUST_TIME := 5.0
const FAR := 170.0 ## м: дальше и не видно: эту машину переставим, пока идут волны (до reinforce_until)
const NEAR_EVERY := 3.0 ## с между поисками отставшей
const LEAVE := 50.0 ## studs/с: уезжают спокойно
const LEAVE_FAR := 300.0 ## м
const MOVE_GAP := 8.0 ## с: одну и ту же машину не чаще

var _ctx: Object
var _pilot: Node
var _since := 0.0
var _elapsed := 0.0
var _caught := 0.0
var _over := false
var _wave := -1
var _say_at := 0
var _names: Array = []
var _look_at := 0.0
var _won := false ## звёзды погасли: патрули уезжают, а не пропадают
var _moved := {} ## машина -> когда переставили


func prepare(ctx: Object) -> void:
	var taxi: Object = Drive.splice(ctx)
	if taxi == null:
		return
	var pilot := Escape.make_pilot(ctx)
	var i := 0
	for behind: float in ctx.stage.behind:
		i += 1
		_put(ctx, pilot, "police_%d" % i, Escape.ahead_of(ctx, pilot, taxi, -behind / U.STUD))
		ctx.cars.hold("police_%d" % i, true)
	pilot.free()


static func _put(ctx: Object, _pilot_: Node, name_: String, place: Dictionary) -> void:
	var car: Object = ctx.cars.put(name_, place)
	if car:
		ctx.cars.set_health(name_, ctx.stage.health)
		if "extras" in car and car.extras:
			car.extras.set_siren(true)


func run(ctx: Object) -> void:
	_ctx = ctx
	if ctx.cars.get_car("taxi") == null or ctx.cars.get_car("police_1") == null:
		prepare(ctx)
	Drive.go(ctx)
	_pilot = Escape.make_pilot(ctx)
	ctx.story.add_child(_pilot)
	var wanted: Node = ctx.game.sys("wanted")
	var taxi: Object = ctx.cars.get_car("taxi")
	var at: Vector3 = taxi.global_position if taxi else Vector3.ZERO
	if wanted:
		wanted.story({stars = int(ctx.stage.stars), first = ctx.stage.first_star_off, hidden_for = ctx.stage.hidden_for, cars = 0}, at)
	for i in ctx.stage.behind.size():
		var name_ := "police_%d" % (i + 1)
		_names.append(name_)
		ctx.cars.hold(name_, false)
		_pilot.police(name_, SPEED, at / U.STUD, true)
		ctx.cars.launch(name_, 45.0)
	ctx.say(ctx.stage.lines)


## кого ищут: такси, а если игрок вышел, его самого
func _hunted(taxi: Object) -> CollisionObject3D:
	var player: Node = _ctx.game.sys("player")
	return taxi if player == null or _ctx.cars.player_in_taxi() else player


func _sees(car: Object, who: CollisionObject3D) -> bool:
	var from: Vector3 = car.global_position + Vector3.UP * 1.2
	var to: Vector3 = who.global_position + Vector3.UP * 0.9
	if from.distance_to(to) > (SIGHT if _elapsed < EASE_FROM else SIGHT_LATE):
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.SIGHT_MASK)
	q.exclude = [(car as CollisionObject3D).get_rid(), who.get_rid()]
	return who.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## новая машина спереди или сбоку: берём ту, что отстала или разбита
func _reinforce(taxi: Object) -> void:
	var name_ := ""
	for n: String in _names:
		var car: Object = _ctx.cars.get_car(n)
		if car == null or _ctx.cars.broken(n) or (car.global_position.distance_to(taxi.global_position) > 90.0 and not _pilot.seen(car.global_position / U.STUD)):
			name_ = n
			break
	if name_ == "":
		if _names.size() >= int(_ctx.stage.most):
			return
		name_ = "police_%d" % (_names.size() + 1)
		_names.append(name_)
	_relocate(name_, taxi)


## ставит машину спереди или сзади такси там, где игрок не видит
func _relocate(name_: String, taxi: Object) -> void:
	for studs: float in [420.0, -420.0]:
		var place := Escape.ahead_of(_ctx, _pilot, taxi, studs)
		var far: float = (place.pos * U.STUD).distance_to(taxi.global_position)
		if far > 60.0 and not _pilot.seen(place.pos):
			place.yaw += PI if studs > 0 else 0.0
			_put(_ctx, _pilot, name_, place)
			_ctx.cars.launch(name_, 40.0) # новая машина стоит замороженной, пока не толкнёшь
			_pilot.police(name_, SPEED, taxi.global_position / U.STUD, false)
			_moved[name_] = _elapsed
			return


## одна отставшая дальше FAR, которую игрок не видит, возвращается в погоню
func _bring_back(taxi: Object) -> void:
	for n: String in _names:
		var car: Object = _ctx.cars.get_car(n)
		if car == null or _ctx.cars.broken(n) or _elapsed - _moved.get(n, -MOVE_GAP) < MOVE_GAP:
			continue
		if car.global_position.distance_to(taxi.global_position) > FAR and not _pilot.seen(car.global_position / U.STUD):
			_relocate(n, taxi)
			return


func step(dt: float) -> void:
	_since += dt
	if _since < 0.2 or _over:
		return
	var passed := _since
	_elapsed += passed
	_since = 0.0
	var player: Node = _ctx.game.sys("player")
	if player and player.hp <= 0:
		return # смерть сбрасывает звёзды, но это провал, а не отрыв
	var taxi: Object = _ctx.cars.get_car("taxi")
	if taxi == null or _ctx.cars.health("taxi") <= 0:
		_over = true
		_ctx.fail("car_destroyed")
		return
	var wanted: Node = _ctx.game.sys("wanted")
	if wanted == null or wanted.stars == 0:
		_over = true
		_won = true
		_ctx.say(_ctx.stage.lines_end)
		_ctx.done()
		return
	var cycle: float = _ctx.stage.press + _ctx.stage.rest
	var wave := int(_elapsed / cycle)
	var pressing: bool = fmod(_elapsed, cycle) < _ctx.stage.press
	if wave != _wave:
		if _wave >= 0 and _elapsed < _ctx.stage.reinforce_until:
			_reinforce(taxi)
		_wave = wave
	if _elapsed < _ctx.stage.reinforce_until and _elapsed >= _look_at:
		_look_at = _elapsed + NEAR_EVERY
		_bring_back(taxi)
	var who := _hunted(taxi)
	var by_seen := false
	var close := false
	for n: String in _names:
		var car: Object = _ctx.cars.get_car(n)
		if car and not _ctx.cars.broken(n) and _sees(car, who):
			by_seen = true
			close = close or car.global_position.distance_to(who.global_position) < BUST_DIST
	var left: float = _ctx.stage.first_star_off - _elapsed
	if by_seen or left > 0.0: # сначала место игрока передаёт рация
		wanted.seen(who.global_position)
	var spot: Variant = wanted.last_seen()
	for n: String in _names:
		_pilot.police(n, SPEED if pressing and _elapsed < EASE_FROM else REST, (spot if spot != null else who.global_position) / U.STUD, by_seen)
	var pace: float = (who.linear_velocity if who is RigidBody3D else who.velocity).length()
	_caught = _caught + passed if _elapsed > 20.0 and close and pace < 1.6 else 0.0
	if _caught >= BUST_TIME:
		_over = true
		var hud: Node = _ctx.game.sys("hud")
		if hud:
			hud.busted()
		_ctx.fail("busted")
		return
	# рация и герой говорят репликами по ходу
	var talk: Array = _ctx.stage.get("talk", [])
	if _say_at < talk.size() and _elapsed >= talk[_say_at][0]:
		_ctx.say([talk[_say_at][1]])
		_say_at += 1
	_ctx.goal(_ctx.text("goal") if left > 0 else (_ctx.text("goal_seen") if by_seen else _ctx.text("goal_hidden")), _yard(taxi))
	Escape.bars(_ctx, [])


## ближайший двор: туда ведёт метка
func _yard(taxi: Object) -> Variant:
	var best: Variant = null
	for name_: String in _ctx.stage.yards:
		var at: Vector3 = _ctx.places.get_place(name_).pos * U.STUD
		if best == null or at.distance_to(taxi.global_position) < best.distance_to(taxi.global_position):
			best = at
	return best


func map_marks() -> Array:
	var out := []
	for name_: String in _ctx.stage.yards:
		out.append({text = "Д", pos = _ctx.places.get_place(name_).pos * U.STUD, color = Color(0.45, 0.86, 0.5)})
	for n: String in _names:
		var car: Object = _ctx.cars.get_car(n)
		if car and not _ctx.cars.broken(n):
			out.append({text = "П", pos = car.global_position, color = Color(0.35, 0.59, 1.0)})
	return out


func cleanup() -> void:
	Escape.no_bars(_ctx)
	if _won and _pilot:
		_see_off()
	elif _pilot:
		_pilot.clear()
		_pilot.queue_free()
		for n: String in _names:
			_ctx.cars.remove(n)
	_pilot = null
	var wanted: Node = _ctx.game.sys("wanted")
	if wanted:
		wanted.story({}, Vector3.ZERO)


## мигалки гаснут, патрули едут прочь от игрока и пропадают, когда их не видно
func _see_off() -> void:
	var from: Vector3 = _ctx.game.focus().global_position
	for n: String in _names:
		var car: Object = _ctx.cars.get_car(n)
		if car == null:
			continue
		car.extras.set_siren(false)
		var away: Vector3 = car.global_position - from
		away = Vector3(away.x, 0, away.z).normalized() if away.length() > 2.0 else car.global_basis.z
		_pilot.police(n, LEAVE, (car.global_position + away * LEAVE_FAR) / U.STUD, false)
	_pilot.reparent(_ctx.cars) # уберут машины главы, уйдёт и он
	_fade(_ctx.story, _ctx.cars, _pilot, _names)


static func _fade(story: Variant, cars: Variant, pilot: Variant, names: Array) -> void:
	if not is_instance_valid(pilot) or not is_instance_valid(story):
		return
	var left := []
	if is_instance_valid(cars) and story.game.focus():
		var me: Vector3 = story.game.focus().global_position
		for n: String in names:
			var car: Object = cars.get_car(n)
			if car == null:
				continue
			var far: float = car.global_position.distance_to(me)
			if far > FAR or far > 40.0 and not pilot.seen(car.global_position / U.STUD):
				pilot.drop(n)
				cars.remove(n)
			else:
				left.append(n)
	if left.is_empty() or not story.is_inside_tree():
		pilot.clear()
		pilot.queue_free()
		return
	story.get_tree().create_timer(1.0).timeout.connect(_fade.bind(story, cars, pilot, left))
