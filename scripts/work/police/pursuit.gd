extends PoliceTask
## Погоня: машина ждёт, трогается, когда герой рядом, и ходит по кольцу широких дорог (data.loop, tools/work/police/loops.py).
## Поймал: беглец медленнее 8 км/ч 2,5 с, а герой ближе 10 м. Заглох третий раз: тоже победа.

const Rail := preload("res://scripts/work/police/rail.gd")
# ===== что можно крутить =====
const WAKE := [50.0, 95.0] ## м: трогается
const LAPS := 4
const TOP := 0.85 ## доля предела полицейской машины
const TURN := 0.6
const SLACK := 120.0 ## м: оторвался, сбавляет
const SLACK_TOP := 0.7
const WAY_OFF := 230.0 ## м: совсем далеко, почти ждёт
const WAY_OFF_TOP := 0.42
const CLOSE := 25.0 ## м: рывок
const BURST := 1.05
const BURST_FOR := 3.0
const BURST_REST := 9.0
const TIME := 240.0 ## с
const SLOW := 8.0 / 3.6 ## м/с
const HOLD := 2.5 ## с
const HOLD_NEAR := 10.0 ## м
const JAMMED := 2.0 ## с на месте
const BACK := 1.5 ## с назад
const STALLS := 3 ## застрял столько раз: заглох
const PERSON := 0.15 ## минус за сбитого
const BUMP := 0.05 ## минус за чужую машину
const LEAST := 0.4
const DEFAULT_TOP := 40.0 ## м/с, если служебной нет
# ==============================

var car: Car
var driver := 0
var rail: PoliceRail
var slow := 0.0
var stuck := 0.0
var stalls := 0
var _back := 0.0
var _clock := 0.0
var _burst := 0.0
var _rest := 0.0
var _wake := 75.0
var _bumped := 0.0
var _arrow: MeshInstance3D


func begin() -> void:
	setup()
	steps(4)
	gentle = false
	phase = "go"
	var top := (work.car().max_speed if work.car() else DEFAULT_TOP)
	var path := Rail.through(data.loop, true, LAPS)
	var cars := game.sys("cars")
	if path.size() < 10 or cars == null:
		fail("car_lost")
		return
	car = own_car(cars.spawn(str(data.kind), path[0], 0.0, {color = Color.html(data.color)}))
	car.set_meta("story_locked", true)
	rail = Rail.new()
	rail.setup(game, car, path, top * BURST, top * TURN)
	rail.place(6.0)
	car.halt()
	driver = actor(str(data.look), car.global_position)
	if driver:
		game.sys("people").ride(driver, car, car.driver_seat())
		car.driver = str(driver)
		arrest.watch(driver)
	_wake = randf_range(WAKE[0], WAKE[1])
	rail.power = 17.0
	var people := game.sys("people")
	if people:
		people.stimulus.connect(_on_stimulus)
	if work.car():
		work.car().crashed.connect(_on_crash)
	_point_at_car()
	guide(1, "g_pursuit", car, 420.0)


## красная стрелка над машиной беглеца: видна сквозь дома, едет вместе с ней
func _point_at_car() -> void:
	_arrow = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.75
	cone.bottom_radius = 0.0
	cone.height = 1.5
	cone.radial_segments = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.22, 0.15)
	mat.no_depth_test = true
	cone.material = mat
	_arrow.mesh = cone
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.position = Vector3(0, car.half.y + 2.0, 0)
	car.add_child(_arrow)


func act(dt: float) -> void:
	_bumped -= dt
	if car == null or not is_instance_valid(car):
		return
	match phase:
		"go":
			if near(car.global_position, _wake):
				phase = "chase"
				part = 0.2
				work.radio("chase_go")
				guide(2, "g_chase", car, TIME + 30.0)
				work.clock(TIME)
				car.extras.horn()
		"chase":
			_chase(dt)
		"out":
			if driver == 0 or npc(driver) == null:
				_on_taken()
			elif arrest.state(driver) == "free":
				guide(cuff_at, "g_cuff", npc(driver).pos, 150.0)


func _chase(dt: float) -> void:
	if hiding: # часы на экране стоят: и эти тоже
		return
	_clock += dt
	if _clock > TIME or rail.left() < 5.0:
		fail("escaped")
		return
	if car.health < 60.0: # сгоревшая машина задачу не ломает
		car.repair()
	var far := flat(hero(), car.global_position)
	var real := rail.moving()
	if far < HOLD_NEAR and real < SLOW and _clock > 3.0:
		slow += dt
		if slow >= HOLD:
			_stop("chase_got")
			return
	else:
		slow = 0.0
	if _back > 0.0: # сдаёт назад
		_back -= dt
		if car.freeze:
			car.wake()
		var dir := car.global_basis.z
		car.assist((dir * 4.0 - car.linear_velocity).limit_length(3.0) * 4.0, 0.0)
		car.control(-0.6, 0.0, false)
		if _back <= 0.0:
			rail.sync()
			rail.speed = 0.0
			rail.side = 0.0
			stuck = 0.0
		return
	rail.step(dt, wish(far, dt))
	stuck = stuck + dt if real < 1.2 and rail.speed > 0.5 or real < 0.6 else 0.0
	if stuck > JAMMED and slow <= 0.0:
		stuck = 0.0
		stalls += 1
		if stalls >= STALLS:
			_stop("chase_stall")
			return
		_back = BACK


## сколько хочет ехать, м/с: far метров до героя
func wish(far: float, dt: float) -> float:
	var top := (work.car().max_speed if work.car() else DEFAULT_TOP)
	_burst -= dt
	_rest -= dt
	if far < CLOSE and _rest <= 0.0:
		_burst = BURST_FOR
		_rest = BURST_REST
	if _burst > 0.0:
		return top * BURST
	if far > WAY_OFF:
		return top * WAY_OFF_TOP
	return top * (SLACK_TOP if far > SLACK else TOP)


func _stop(line: String) -> void:
	phase = "out"
	part = 0.6
	work.clock(0.0)
	if is_instance_valid(_arrow):
		_arrow.queue_free()
	car.halt()
	car.driver = ""
	work.radio(line)
	var people := game.sys("people")
	if driver and npc(driver) != null:
		var at := car.to_global(Vector3(-car.half.x - 0.7, -car.height, car.seats[car.driver_seat()].pos.z))
		car.door("L", true)
		people.unseat(driver, work.ground(at))
		npc(driver).keep = true
		surrender(driver)
		guide(cuff_at, "g_cuff", npc(driver).pos, 150.0)


func _on_cuffed(_id: int) -> void:
	backup()


## сбил человека: минус. Свой ход беглеца не в счёт
func _on_stimulus(kind: String, _pos: Vector3, info: Dictionary) -> void:
	if kind == "carHit" and info.get("source", {}).get("kind", "") == "player" and phase == "chase":
		price = maxf(LEAST, price - PERSON)


func _on_crash(_mine: Car, other: Object, _zone: String, dv: float) -> void:
	if other is Car and other != car and dv > 2.0 and _bumped <= 0.0 and phase == "chase":
		_bumped = 2.0
		price = maxf(LEAST, price - BUMP)


func lost_car() -> void:
	if phase in ["go", "chase"]:
		fail("car_lost")


func bot_goal() -> Variant:
	return car.global_position if phase in ["go", "chase"] and is_instance_valid(car) else super()


func win() -> void:
	if phase == "chase":
		_stop("chase_got")
