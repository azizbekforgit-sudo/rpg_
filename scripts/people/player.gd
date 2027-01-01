extends CharacterBody3D
## Игрок: таксист, герой ролика. Ходьба, бег, прыжок, здоровье. Числа Humanoid старой игры.

signal died
signal landed_hit(target)
signal stepped(speed: float) ## стопа коснулась земли, м/с
signal jumped
signal landed(power: float) ## 0..1
signal phone_closed ## телефон убрала сама игра: бег, удар, оружие, урон

const Hud := preload("res://scripts/game/hud.gd")
const Riders := preload("res://scripts/people/riders.gd")
const DeathPoses := preload("res://scripts/people/death_poses.gd")
const MODEL := 133 ## герой ролика (tools/plan4_people.py)
const RADIUS := 0.31
const HEIGHT := 1.6
const WALK := 16.0 * U.STUD ## 4.48 м/с
const SPRINT := 1.6
const JUMP_HEIGHT := 1.1 ## м: сильный прыжок человека (в Roblox было 2)
const STEP := 0.35
# ===== плавность: что можно крутить =====
const START := 45.0 ## м/с²: разгон (шаг набирается за 0,1 с)
const STOP := 30.0 ## м/с²: остановка
const LED := 120.0 ## м/с²: пока игрока ведёт enter.gd, он рассчитан на это число
const TURN := 14.0 ## рад/с, не быстрее
const TURN_SOFT := 14.0 ## чем меньше, тем мягче корпус доворачивает
const BLEND := 0.2 ## с: переход между позами
const PACE_SOFT := 12.0 ## как быстро ширина шага следует за скоростью
const LEAN_SOFT := 9.0 ## как быстро тело наклоняется
const LAND_DIP := 0.4 ## присед при посадке, доля позы Cower
const LAND_TIME := 0.3 ## с
# ========================================
# ===== смерть: настоящие секунды, замедление их не растягивает =====
const DEAD_TIME := 3.7 ## от удара до чёрного экрана
const BLACK_FROM := 2.9 ## с: начинает темнеть
const SLOW := 0.35 ## во столько раз медленнее мир
const SLOW_TIME := 1.2 ## с
const HORN_AT := 0.4 ## с: лёг на гудок
const LIMP := 0.3 ## доля тормоза: машина с мёртвым водителем катится и встаёт
const THROW_MOST := 2.5 ## м: дальше машина не отбрасывает
const THROW_PER := 0.2 ## м за каждый м/с удара
const THROW_TIME := 0.5 ## с (в замедлении дольше)
const THROW_UP := 0.35 ## м: подлетает
const KNOCK := 0.5 ## м: от удара кулаком
const LIE := 0.8 ## м: столько места надо лежащему за спиной
const AFLOAT := -0.15 ## м: тело на воде
# ===================================================================
const FALL_SAFE := 4.0 ## м: с такой высоты без урона
const FALL_DEADLY := 12.0 ## м: с такой урон равен всему здоровью
const FALL_WATER := 0.35 ## доля урона при падении в воду
const WADE := 1.5 ## м/с: шаг в воде
const WADE_DEEP := 1.05 ## м: вода по грудь
const SLOPE := 2.5 ## м от берега, за столько дно уходит на всю глубину
const SHORE_REACH := 12.0 ## м: столько карта берегов мерит от края (REACH в tools/port/cover.py)
const ARRIVE := 5.0 ## с: дольше землю на новом месте не ждём
const DARK_RATE := 1.5 ## затемнение: доля в секунду
# ===== телефон в левой руке =====
const PHONE_POCKET := 0.25 ## с: рука идёт в карман
const PHONE_UP := 0.45 ## с: телефон перед грудью
const PHONE_AWAY := 1.5 ## убирает во столько раз быстрее: 0,3 с
const POCKET_ARM := {LeftShoulder = Vector3(-12, 0, -5), LeftElbow = Vector3(40, 0, 0)}
const CHEST_ARM := {LeftShoulder = Vector3(24, -28, 2), LeftElbow = Vector3(98, 0, 0), LeftWrist = Vector3(6, 0, 0), Neck = Vector3(-24, 6, 0)}

var game: Game
var active := true ## false: видео, меню, посадка. Меняет только core/state.gd
var hp := FightModel.HP
var gun_pace := 1.0 ## с тяжёлым оружием шаг медленнее (weapons.gd)
var vest := 0.0 ## запас жилета из оружейного магазина: тратится раньше здоровья
var person: Skeleton3D
var yaw := 0.0
var wish := Vector3.ZERO ## куда просит ввод, мир, длина 0..1: нужна и тогда, когда ноги стоят (уклон)

var _shape: CollisionShape3D
var _phase := 0.0
var _clock := 0.0
var _last_hurt := -INF
var _kind := "" ## какая поза идёт: смена запускает смешивание
var _from: Array = []
var _from_pos := Vector3.ZERO
var _blend := BLEND
var _pace := 0.0 ## скорость для ширины шага, studs/с
var _was_vel := Vector3.ZERO
var _airborne := false
var _peak := 0.0 ## самая высокая точка полёта, м
static var _shore: Image ## карта воды, читается один раз
static var _lakes: Array = [] ## [Rect2, масштаб, сдвиг]
var dark := false ## затемнить экран (арест)
var _deep := 0.0 ## 0..1: насколько зашёл в воду
var _arrive := 0.0 ## с: ждём, пока построится земля на новом месте
var _then := Callable()
var _dip := 0.0 ## сила посадки
var _dip_at := -INF
var _show := "" ## поза, заданная снаружи
var _show_opts := {}
var _car: Node3D
var _seat: Variant
var _dead := 0.0
var _why := "hurt" ## почему упал: ключ FAIL_TEXT в hud.gd
var _slow_was := 0.0 ## скорость мира до замедления; 0: мы его не замедляли
var _way := Vector3.ZERO ## куда отбросило, м
var _fall := {} ## падение: DeathPoses.pick; пусто: ещё не падал
var _fall_t := 0.0 ## с от начала падения (или с удара о руль), игровые
var _turn_by := 0.0 ## рад: доворот спиной туда, куда падает
var _rest := false ## лёг: тело больше не двигаем
var _thud := false ## звук падения или гудок уже был
var _killer: PhysicsBody3D ## чем сбило: проезжает мимо и не толкает лежащего
var _off_car: Node3D ## с чего только что слез
var _off_at := -1 ## кадр
var _fade: ColorRect
var _ride_kind := "" ## на чём сидит: bike, moped, kick, skate
var _ride_t := 0.0
var _ride_at := -10 ## кадр последнего ride_pose
var _phone_on := false ## просили достать
var _phone_held := false ## модель сейчас в руке
var _phone_t := 0.0


func _ready() -> void:
	collision_layer = Layers.PLAYER
	collision_mask = Layers.PLAYER_MASK
	_shape = CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = RADIUS
	c.height = HEIGHT
	_shape.shape = c
	_shape.position.y = HEIGHT / 2
	add_child(_shape)
	person = PersonMesh.build(MODEL)
	add_child(person)
	floor_snap_length = STEP
	if game:
		teleport(game.spawn_point(), game.spawn_yaw())
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)


func teleport(pos: Vector3, to_yaw := 0.0) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_was_vel = Vector3.ZERO
	_airborne = false
	yaw = to_yaw
	rotation = Vector3(0, yaw, 0)
	reset_physics_interpolation()


## перенос в темноте: больница, участок. then: когда земля готова и экран светлеет
func take_to(pos: Vector3, to_yaw: float, then: Callable) -> void:
	if _car:
		stand(pos)
	stop_pose()
	teleport(pos, to_yaw)
	var camera: Node = game.sys("camera")
	if camera:
		camera.set("_foot_yaw", to_yaw) # смотрит туда же, куда герой
	_fade.color.a = 1.0
	_then = then
	_arrive = ARRIVE
	var city: City = game.sys("city")
	if city == null:
		_landed()
		return
	city.jump()
	if not city.ready_around.is_connected(_landed):
		city.ready_around.connect(_landed, CONNECT_ONE_SHOT)


func _landed() -> void:
	if _arrive <= 0.0:
		return
	_arrive = 0.0
	dark = false
	_then.call()


## ближайшая больница: {pos, yaw}; спиной к двери. {}: данных нет
static func clinic(from: Vector3) -> Dictionary:
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/npc_goals.json"))
	var out := {}
	var best := INF
	for g: Variant in (list if list is Array else []):
		if g.get("kind") != "clinic" or g.get("tag") != "doctor":
			continue
		var at := Vector3(g.x, g.y + 0.1, g.z)
		if at.distance_to(from) < best:
			best = at.distance_to(from)
			out = {pos = at, yaw = atan2(float(g.at[0]) - at.x, float(g.at[1]) - at.z)}
	return out


## seat: Node3D (его место и поворот это верх сиденья) или Transform3D / Vector3 внутри машины
func sit(car: Node3D, seat: Variant = null) -> void:
	_car = car
	_seat = seat
	velocity = Vector3.ZERO
	_shape.disabled = true
	if _show == "":
		show_pose("car_drive")


func stand(pos: Vector3) -> void:
	var y := global_rotation.y
	_off_car = _car
	_off_at = Engine.get_physics_frames()
	_car = null
	_seat = null
	_shape.disabled = false
	stop_pose()
	teleport(pos, y)


func seated() -> bool:
	return _car != null


## в воде: без бега, прыжка, драки и оружия
func wading() -> bool:
	return _deep > 0.25


## на двухколёсном: enter.gd зовёт каждый кадр, t = bike.stride
func ride_pose(kind: String, t: float) -> void:
	_ride_kind = kind
	_ride_t = t
	_ride_at = Engine.get_physics_frames()


## достать или убрать телефон. За рулём руки не трогаем
func phone(on: bool) -> void:
	_phone_on = on and _dead <= 0


func phone_open() -> bool:
	return _phone_on


## игра сама убирает телефон: экран телефона узнаёт по phone_closed
func drop_phone() -> void:
	if _phone_on:
		_phone_on = false
		phone_closed.emit()


func show_pose(pose: String, opts := {}) -> void:
	_show = pose
	_show_opts = opts


func stop_pose() -> void:
	_show = ""
	_show_opts = {}


func hurt(dmg: float, from_who: Variant = null) -> void:
	if _dead > 0 or not dmg > 0:
		return
	if vest > 0.0:
		var taken := minf(vest, dmg)
		vest -= taken
		dmg -= taken
		if game and game.sys("save"):
			game.sys("save").store("vest", vest)
	hp = maxf(0.0, hp - dmg)
	_last_hurt = _clock
	drop_phone()
	if hp <= 0:
		_why = _reason(from_who)
		_dead = DEAD_TIME
		_way = _thrown(from_who)
		_killer = from_who as PhysicsBody3D if from_who is PhysicsBody3D and from_who != _car else null
		if _killer:
			add_collision_exception_with(_killer)
		_fall = {}
		_fall_t = 0.0
		_thud = false
		_rest = false
		velocity = Vector3.ZERO
		_slow_on()
		if game and _car is Car and game.sys("enter"): # иначе enter.gd сразу высадит: умирает за рулём
			game.sys("enter").set_physics_process(false)
		if game and game.sys("state"):
			game.sys("state").hold("dead", "DEAD")
		died.emit() # штраф за больницу берёт economy по этому сигналу


## от чего упал: по этому ключу hud берёт слова, а words.gd совет
func _reason(from: Variant) -> String:
	var got := "hurt"
	if from is Dictionary and from.get("kind", "") == "npc":
		got = "knocked_out"
	elif from is String:
		got = from
	elif from is Node3D:
		if from == _car:
			got = "crashed"
		elif from != _off_car or _off_at != Engine.get_physics_frames(): # иначе выпрыгнул на ходу или упал с велика
			got = "hit_by_car"
	return got if Hud.FAIL_TEXT.has(got) else "hurt"


## куда и на сколько метров отбросило последним ударом
func _thrown(from: Variant) -> Vector3:
	var v := Vector3.ZERO
	if from is Node3D:
		var push: Variant = from.get("linear_velocity")
		v = push if push is Vector3 and push.length() > 1.0 else velocity
		v.y = 0.0
		return v.normalized() * minf(v.length() * THROW_PER, THROW_MOST)
	if from is Dictionary and from.get("kind", "") == "npc" and game and game.sys("people"):
		var n: Variant = game.sys("people").get_npc(int(from.get("id", 0)))
		if n != null:
			v = global_position - n.pos
			v.y = 0.0
	return v.normalized() * KNOCK


## сколько настоящих секунд герой уже мёртв; -1: жив. Читают камера и экран
func downed() -> float:
	return DEAD_TIME - _dead if _dead > 0.0 else -1.0


## замедление своё: если сюжет уже замедлил мир, не трогаем
func _slow_on() -> void:
	if game == null or Engine.time_scale < 1.0:
		return
	_slow_was = Engine.time_scale
	Engine.time_scale = _slow_was * SLOW
	get_tree().create_timer(SLOW_TIME, true, false, true).timeout.connect(_slow_off) # идёт и на паузе


func _slow_off() -> void:
	if _slow_was > 0.0 and Engine.time_scale < _slow_was:
		Engine.time_scale = _slow_was
	_slow_was = 0.0


func _exit_tree() -> void:
	_slow_off()


func heal(n: float) -> void:
	hp = FightModel.heal(hp, n)


func _physics_process(dt: float) -> void:
	_clock += dt
	if game and not game.is_ready:
		return
	if _arrive > 0.0: # на новом месте ещё нет земли
		_arrive -= dt
		if _arrive <= 0.0:
			_arrive = 0.001
			_landed()
		_animate(dt)
		return
	if _dead <= 0.0:
		_fade.color.a = move_toward(_fade.color.a, 1.0 if dark else 0.0, DARK_RATE * dt)
	if _car:
		_ride()
	elif _dead <= 0:
		_move(dt)
	if _dead > 0:
		_die(dt)
	else:
		hp = FightModel.regen(hp, _last_hurt, _clock, dt)
	_animate(dt)


func _ride() -> void:
	if not is_instance_valid(_car):
		stand(global_position)
		return
	_deep = 0.0
	person.position.y = -_car.sunk if _car is Car else 0.0
	var at: Transform3D
	if _seat is Node3D and is_instance_valid(_seat):
		at = (_seat as Node3D).global_transform
	elif _seat is Transform3D:
		at = _car.global_transform * (_seat as Transform3D)
	else:
		at = _car.global_transform * Transform3D(Basis.IDENTITY, _seat if _seat is Vector3 else Vector3.ZERO)
	var b := at.basis.orthonormalized()
	# корень Roblox на 1.5k выше сиденья и на 3k выше ступней
	var k := PersonMesh.TALL / PersonMesh.BASE_HEIGHT * U.STUD
	global_transform = Transform3D(b, at.origin - b.y * 1.5 * k)
	yaw = b.get_euler().y


func _move(dt: float) -> void:
	var dir := Vector3.ZERO
	var jump := false
	var speed := WALK * gun_pace
	var wet := water_at(global_position) if is_on_floor() else 0.0
	_deep = move_toward(_deep, wet, dt * 1.5)
	person.position.y = -WADE_DEEP * _deep
	var state := game.sys("state") if game else null
	var combat := game.sys("combat") if game else null
	var locked: bool = active and combat != null and combat.locked() # приём: тело двигает только combat.slide
	if not locked and (active or (state and state.playing())): # садится, вылезает, упал: нажатие помним, в ролике нет
		Keys.note("jump")
	if active:
		var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var cam := get_viewport().get_camera_3d()
		var fwd := Vector3.FORWARD
		if cam:
			var f := -cam.global_basis.z
			f.y = 0
			if f.length() > 0.01:
				fwd = f.normalized()
		var right := fwd.cross(Vector3.UP)
		dir = (right * v.x - fwd * v.y).limit_length(1.0)
		if wading():
			speed = WADE
		else:
			jump = not locked and is_on_floor() and Keys.take("jump")
		if Input.is_action_pressed("sprint") and not wading():
			speed *= SPRINT
			if dir.length() > 0.1:
				drop_phone()
	wish = dir
	if locked:
		dir = Vector3.ZERO
		if is_on_floor(): # в прыжке скорость гаснет сама, иначе он падает отвесно
			velocity.x = 0.0
			velocity.z = 0.0
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(dir * speed, (LED if not active else (START if dir.length() > 0.1 else STOP)) * dt)
	velocity.x = flat.x
	velocity.z = flat.z
	if dir.length() > 0.1:
		var left := angle_difference(yaw, atan2(-dir.x, -dir.z))
		yaw = wrapf(yaw + clampf(left * (1.0 - exp(-TURN_SOFT * dt)), -TURN * dt, TURN * dt), -PI, PI)
	rotation = Vector3(0, yaw, 0)
	var on_floor := is_on_floor()
	if on_floor and jump:
		velocity.y = sqrt(2.0 * U.GRAVITY * JUMP_HEIGHT)
		on_floor = false
		jumped.emit()
	# половина тяжести до шага и половина после: высота прыжка не зависит от частоты кадров
	if not on_floor:
		velocity.y -= U.GRAVITY * dt / 2
	if on_floor:
		_step_up(flat * dt)
	var fall := -velocity.y
	_peak = maxf(_peak, global_position.y) if _airborne else global_position.y
	move_and_slide()
	if is_on_floor():
		if _airborne and fall > 3.0:
			_dip = clampf(fall / 20.0, 0.0, 1.0)
			_dip_at = _clock
			landed.emit(_dip)
		if _airborne and active:
			# по скорости и по высоте разом: телепорт обнуляет скорость, застрявший не копит урон
			var high := minf(fall * fall / (2.0 * U.GRAVITY), _peak - global_position.y)
			if high > FALL_SAFE:
				hurt(fall_damage(high, water_at(global_position) > 0.0), "fell")
		_airborne = false
	else:
		_airborne = true
	if not is_on_floor():
		velocity.y -= U.GRAVITY * dt / 2
	if global_position.y < -30: # провалился: вернуть на площадь
		teleport(game.spawn_point() if game else Vector3.UP)


static func fall_damage(high: float, water: bool) -> float:
	var dmg := clampf((high - FALL_SAFE) / (FALL_DEADLY - FALL_SAFE), 0.0, 1.0) * FightModel.HP
	return dmg * FALL_WATER if water else dmg


## save.gd: стоит ли в воде
func _in_water() -> bool:
	return water_at(global_position) > 0.0


## глубина воды под точкой: 0 суша, 1 по грудь. В карте берегов (tools/port/cover.py) всё, что не вода, равно нулю
static func water_at(pos: Vector3) -> float:
	if _shore == null:
		if not (ResourceLoader.exists(City.SHORE + ".png") and FileAccess.file_exists(City.SHORE + ".json")):
			return 0.0
		_shore = (load(City.SHORE + ".png") as Texture2D).get_image()
		if _shore.is_compressed():
			_shore.decompress()
		for s: Array in JSON.parse_string(FileAccess.get_file_as_string(City.SHORE + ".json")):
			_lakes.append([Rect2(s[0], s[1], s[2] - s[0], s[3] - s[1]), float(s[4]), Vector2(s[5], s[6])])
	var at := Vector2(pos.x, pos.z)
	for s: Array in _lakes:
		if not s[0].has_point(at):
			continue
		var uv: Vector2 = at * s[1] + s[2]
		var px := Vector2i((uv * Vector2(_shore.get_size())).floor()).clamp(Vector2i.ZERO, _shore.get_size() - Vector2i.ONE)
		var far := _shore.get_pixelv(px).r
		if far > 0.0:
			return clampf(far * SHORE_REACH / SLOPE, 0.0, 1.0)
	return 0.0


## бордюры и ступеньки до STEP без остановки
func _step_up(motion: Vector3) -> void:
	if motion.length() < 0.001:
		return
	var from := global_transform
	if not test_move(from, motion):
		return
	var up := Vector3.UP * STEP
	if test_move(from, up):
		return
	var ahead := motion.normalized() * maxf(motion.length(), 0.1)
	var raised := from.translated(up)
	if test_move(raised, ahead):
		return
	var col := KinematicCollision3D.new()
	if test_move(raised.translated(ahead), -up, col):
		var y := raised.origin.y + col.get_travel().y
		if y > from.origin.y + 0.01:
			global_position = Vector3(from.origin.x + ahead.x, y, from.origin.z + ahead.z)


func _die(dt: float) -> void:
	var was := downed()
	_dead -= dt / SLOW if _slow_was > 0.0 and Engine.time_scale < _slow_was else dt
	_fade.color.a = clampf((DEAD_TIME - _dead - BLACK_FROM) / (DEAD_TIME - BLACK_FROM), 0, 1)
	if was < Hud.WASTED_AT and DEAD_TIME - _dead >= Hud.WASTED_AT and game and game.sys("sounds"):
		game.sys("sounds").screen("fail") # низкий удар вместе со словом
	if _dead > 0:
		_drop(dt)
		return
	_dead = 0.0
	_slow_off()
	if is_instance_valid(_killer):
		remove_collision_exception_with(_killer)
	_killer = null
	hp = FightModel.HP
	var enter: Node = game.sys("enter") if game else null
	if enter:
		enter.set_physics_process(true)
		if _car is Car:
			enter.eject()
	if game and game.sys("camera"):
		game.sys("camera").snap()
	var story: Node = game.sys("story") if game else null
	if story and story.has_method("player_down") and story.busy():
		if _car:
			stand(global_position)
		game.sys("state").release("dead")
		story.player_down() # во время главы решает сюжет
		return
	if game == null:
		return
	var economy: Node = game.sys("economy")
	var home: Vector3 = economy.home_spot() if economy else Vector3.INF
	var place := clinic(global_position)
	if home != Vector3.INF:
		place = {pos = home, yaw = 0.0}
	elif place.is_empty():
		place = {pos = game.spawn_point(), yaw = game.spawn_yaw()}
	take_to(place.pos, place.yaw, func() -> void:
		game.sys("state").release("dead")
		ReturnCar.bring(game, place.pos, place.yaw)
		var hud := game.sys("hud")
		if hud:
			hud.fail_tip(_why) # причина уже была на экране смерти, остался совет
		if economy:
			economy.hospital())


## тело после смерти: за рулём лежит на руле, пешком отлетает, падает и больше не двигается
func _drop(dt: float) -> void:
	var combat := game.sys("combat") if game else null
	if combat and combat.clips:
		combat.clips.clear() # последний удар ставит свой клип поверх нашего
	var sounds := game.sys("sounds") if game else null
	_fall_t += dt
	if _car:
		if _car is Car and _car.driver == "player":
			_car.control(-LIMP if _car.speed > 1.5 else 0.0, 0.0, false) # катится сама и встаёт
			if not _thud and downed() > HORN_AT:
				_thud = true
				if sounds:
					sounds.honk(_car.global_position, _car.kind, 0, "long")
		return
	if _fall.is_empty():
		_start_fall()
	if not _thud and DeathPoses.lies(_fall, _fall_t):
		_thud = true
		if sounds:
			sounds.play("fall", global_position, 1.0, &"People", 0.8)
	var was := clampf((_fall_t - dt) / THROW_TIME, 0.0, 1.0)
	var k := clampf(_fall_t / THROW_TIME, 0.0, 1.0)
	yaw += _turn_by * (smoothstep(0.0, 1.0, k) - smoothstep(0.0, 1.0, was))
	rotation = Vector3(0, yaw, 0)
	if _fall.clip == "": # в воде всплывает и лежит
		person.position.y = lerpf(person.position.y, AFLOAT, 1.0 - exp(-3.0 * dt))
	else:
		person.position.y = THROW_UP * _way.length() / THROW_MOST * sin(PI * k) if _way.length() > KNOCK + 0.01 else 0.0
	if _rest:
		return
	if k > was and _way != Vector3.ZERO:
		move_and_collide(_way * ((1.0 - k) * (k - 1.0) - (1.0 - was) * (was - 1.0)))
	velocity.y -= U.GRAVITY * dt
	if move_and_collide(Vector3(0, velocity.y * dt, 0)):
		velocity = Vector3.ZERO
		_rest = k >= 1.0


## спиной туда, куда отбросило. У стены пролетает меньше, а ложится вдоль неё
func _start_fall() -> void:
	_fall_t = 0.0 # из вертолёта или с велика его сначала ставят на землю
	var to := _way.normalized() if _way.length() > 0.01 else global_basis.z
	var up := global_transform.translated(Vector3.UP * STEP)
	var col := KinematicCollision3D.new()
	if test_move(up, to * (_way.length() + LIE), col):
		_way = to * maxf(0.0, col.get_travel().length() - LIE)
		if _way == Vector3.ZERO:
			for turn: float in [PI / 2, -PI / 2, PI]:
				if not test_move(up, to.rotated(Vector3.UP, turn) * LIE):
					to = to.rotated(Vector3.UP, turn)
					break
	_turn_by = angle_difference(yaw, atan2(to.x, to.z))
	var back := absf(_turn_by) > PI / 2
	if back and _turn_by > 0.0: # клип крутит в другую сторону: вместе выходит падение лицом вперёд
		_turn_by -= TAU
	_fall = DeathPoses.pick(_why, _way.length() > KNOCK, back)
	if wading():
		_fall = {clip = ""}


func _animate(dt: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length() / U.STUD # studs/с
	if _car:
		speed = 0
	_pace = lerpf(_pace, speed, 1.0 - exp(-PACE_SOFT * dt))
	var was := _phase
	_phase += speed * dt / Pose.cycle_length(_pace) * TAU
	if speed > 1.0 and is_on_floor() and _dead <= 0 and Pose.contact(was, _phase):
		stepped.emit(speed * U.STUD)
	speed = _pace
	var custom := {}
	var lift := 0.0
	var kind := "go" ## стоит, идёт, бежит: одна поза, переходит сама
	var state := "Walk"
	var anim := ""
	if _dead > 0:
		kind = "dead_car" if _car else "dead"
		speed = 0
		if _car:
			var sit := CarPoses.get_pose(_show, _show_opts.get("car", ""))
			custom = DeathPoses.wheel(sit if not sit.is_empty() else CarPoses.get_pose("car_drive"), _fall_t)
	elif _car and Engine.get_physics_frames() - _ride_at <= 2 and _show in ["", "car_drive"]:
		kind = "ride_" + _ride_kind
		speed = 0
		custom = Riders.rider_pose(_ride_kind, _ride_t, person.scale.y)
	elif _show != "":
		kind = _show
		speed = 0
		custom = CarPoses.get_pose(_show, _show_opts.get("car", ""), _show_opts.get("steer", 0.0))
		if custom.is_empty():
			if _show in ["HandsUp", "Cower", "Down", "Stagger", "Dodge", "Fight", "Argue", "Talk", "Report", "Job"]:
				state = _show
			else:
				anim = _show
	elif not is_on_floor() and not _car and absf(velocity.y) > 1.0:
		# прыжок и падение: в старой игре это делал сам Roblox
		kind = "jump" if velocity.y > 0 else "fall"
		custom = jump_pose(kind)
	if kind != _kind:
		_snapshot()
		_kind = kind
		_blend = 0.0
	if custom.is_empty():
		Pose.apply(person, state, speed, _phase, _clock, anim)
		if kind == "dead" and not _fall.is_empty():
			ClipPlayer.apply(person, DeathPoses.body(_fall, _fall_t))
	else:
		for b in person.get_bone_count():
			var a: Vector3 = custom.get(person.get_bone_name(b), Vector3.ZERO)
			person.set_bone_pose_rotation(b, Quaternion(Basis.from_euler(a * PI / 180.0, EULER_ORDER_XYZ)))
		person.set_bone_pose_position(0, person.get_bone_rest(0).origin + Vector3(0, lift, 0))
	if _blend < BLEND and not _from.is_empty():
		_blend += dt
		var k := smoothstep(0.0, BLEND, _blend)
		for b in person.get_bone_count():
			person.set_bone_pose_rotation(b, (_from[b] as Quaternion).slerp(person.get_bone_pose_rotation(b), k))
		person.set_bone_pose_position(0, _from_pos.lerp(person.get_bone_pose_position(0), k))
	_land(kind)
	_lean(dt, kind)
	_phone_arm(dt)


## поверх любой позы: левая рука в карман, потом телефон перед грудью, взгляд вниз, палец двигается
func _phone_arm(dt: float) -> void:
	var held := _phone_on and not _car and _dead <= 0
	if held != _phone_held:
		_phone_held = held
		PhoneModel.hold(person, held, game)
	if _car:
		_phone_t = 0.0
	else:
		_phone_t = move_toward(_phone_t, PHONE_UP if held else 0.0, dt * (1.0 if held else PHONE_AWAY))
	if _phone_t <= 0.0:
		return
	var down := smoothstep(0.0, PHONE_POCKET, _phone_t)
	var up := smoothstep(PHONE_POCKET, PHONE_UP, _phone_t)
	for joint: String in CHEST_ARM:
		var b := person.find_bone(joint)
		if b < 0:
			continue
		var q := person.get_bone_pose_rotation(b)
		if POCKET_ARM.has(joint):
			q = q.slerp(_turn(POCKET_ARM[joint]), down)
		var chest: Vector3 = CHEST_ARM[joint]
		if joint == "LeftWrist": # большой палец листает
			chest.z += sin(_clock * 9.0) * 5.0 * maxf(0.0, sin(_clock * 1.3))
		person.set_bone_pose_rotation(b, q.slerp(_turn(chest), up))


static func _turn(degrees: Vector3) -> Quaternion:
	return Quaternion(Basis.from_euler(degrees * PI / 180.0, EULER_ORDER_XYZ))


## посадка: ноги пружинят в сторону готовой позы Cower и обратно
func _land(kind: String) -> void:
	var t := (_clock - _dip_at) / LAND_TIME
	if t >= 1.0 or kind != "go":
		return
	var k := LAND_DIP * _dip * sin(PI * sqrt(clampf(t, 0.0, 1.0))) # вниз быстро, вверх мягко
	var got := Pose.compute("Cower", 0.0, 0.0, 0.0)
	for joint: String in ["LeftHip", "RightHip", "LeftKnee", "RightKnee", "LeftAnkle", "RightAnkle", "Waist"]:
		var b := person.find_bone(joint)
		var q := Quaternion(Basis.from_euler((got[0][joint] as Vector3) * PI / 180.0, EULER_ORDER_XYZ))
		person.set_bone_pose_rotation(b, person.get_bone_pose_rotation(b).slerp(q, k))
	person.set_bone_pose_position(0, person.get_bone_pose_position(0) + Vector3(0, got[1] * k, 0))


func _lean(dt: float, kind: String) -> void:
	var flat := Vector3(velocity.x, 0, velocity.z)
	var want := Vector3.ZERO
	if kind == "go" and not _car:
		want = Pose.lean(Basis(Vector3.UP, -yaw) * (flat - _was_vel) / maxf(dt, 0.001))
	_was_vel = flat
	person.rotation = person.rotation.lerp(want, 1.0 - exp(-LEAN_SOFT * dt))


func _snapshot() -> void:
	_from.clear()
	for b in person.get_bone_count():
		_from.append(person.get_bone_pose_rotation(b))
	_from_pos = person.get_bone_pose_position(0)


static func jump_pose(kind: String) -> Dictionary:
	if kind == "jump":
		return {LeftShoulder = Vector3(30, 0, -110), RightShoulder = Vector3(30, 0, 110), LeftElbow = Vector3(25, 0, 0), RightElbow = Vector3(25, 0, 0),
			LeftHip = Vector3(55, 0, 0), RightHip = Vector3(35, 0, 0), LeftKnee = Vector3(-90, 0, 0), RightKnee = Vector3(-65, 0, 0)}
	return {LeftShoulder = Vector3(15, 0, -75), RightShoulder = Vector3(15, 0, 75), LeftElbow = Vector3(20, 0, 0), RightElbow = Vector3(20, 0, 0),
		LeftHip = Vector3(30, 0, -5), RightHip = Vector3(8, 0, 5), LeftKnee = Vector3(-45, 0, 0), RightKnee = Vector3(-20, 0, 0)}
