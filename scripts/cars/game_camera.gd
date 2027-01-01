extends Node3D
## Камера игры: пешком за спиной, в машине 3-е и 1-е лицо (V), взгляд назад (C). Старое: CarCamera.
## Наружу: mode, shake(k), look_at_point(pos, sec), take(node), give_back().

const S := U.STUD
const FOOT_DIST := 4.5 ## м
const INSIDE_DIST := 2.2 ## м: в подъезде (blocks.gd)
const GALLERY_DIST := 3.0 ## м: на открытой галерее дома
const BIKE_DIST := 3.2 ## м: на велике и скутере ближе
const FIGHT_DIST := 6.2 ## м: в драке дальше, чтобы были видны герой и враги
const IDLE := 3.0 ## с без мыши: камера сама встаёт за спину или за машину (тачпад)
const BEHIND_SPEED := 1.6 ## рад/с: как быстро заходит за спину
const BEHIND_PITCH := -0.2 ## наклон, к которому возвращается
const FIGHT_KEEP := 0.6 ## рад: враг дальше от середины кадра, камера доворачивает к нему
const CLOSE := 1.2 ## м: ближе камера оказалась бы в голове, человека прячем
const FOOT_HEIGHT := 1.4
const MOVED := 15.0 ## м за кадр: героя перенесли, камера сразу за спиной
const FOOT_DOWN := -0.6 ## рад: пешком вниз
const FOOT_UP := 1.05 ## рад, 60°: пешком вверх, чтобы видеть крыши домов
const FOV := 70.0
const FOV_FIRST := 78.0
const BLEND := 0.35 ## переход между видами, с
const BLEND_ENTER := 0.5 ## сел или вышел
const BACK_SPEED := 9.0 ## как быстро поворачивается взгляд назад
const FOV_SPEED := 6.0 ## как быстро меняется угол обзора
const BUMP_SPEED := 9.0 ## как быстро камера догоняет машину по высоте: меньше, тем мягче на кочках
const BUMP_MAX := 0.5 ## м: сильнее от машины по высоте не отстаёт
const SHAKE_TIME := 0.25 ## с
const PHONE_BACK := 0.4 ## с: за рулём с телефоном вид встаёт за машину
const PHONE_MUTE := 0.1 ## с после телефона: накопленное движение мыши пропускаем
const FIR_WAIT := 2.0 ## с: поиск ёлки обходит всю игру, чаще не ищем
const HELI_DIST := 11.0 ## м: за хвостом
const HELI_FAR := 14.0 ## м: на полном ходу
const HELI_UP := 2.8 ## м: цель чуть выше кабины
const HELI_TILT := -17.5 ## градусы: на 11 м это 3,5 м выше цели
const HELI_LOOK := [-70.0, 40.0] ## градусы: вниз видно землю под собой
# ===== смерть героя =====
const DEAD_BACK := 2.0 ## м: камера медленно отъезжает
const DEAD_LIFT := 0.7 ## м: смотрит выше, тело остаётся под надписью
const DEAD_PITCH := -0.52 ## рад: и поднимается
const DEAD_ROLL := 5.0 ## градусы
const DEAD_EASE := 2.5 ## с: за столько отъедет
const GREY := 0.1 ## столько цвета остаётся
const GREY_TIME := 0.8 ## с
const GENTRA_EYE := Vector3(-1.43, 2.36, 0.31) ## studs, CarConfig.EyePoint

var game: Game
var _snap_left := 0.0
var mode := "foot" ## "foot" | "car" | "first" | "taken"
var first_person := false
var camera: Camera3D
var fov_add := 0.0 ## град: короткий наезд от сильного удара, ставит feel.gd
var _angle := FOV ## обзор без наезда. Читать его из camera.fov нельзя: наезд копился бы каждый кадр
var _yaw := 0.0 ## поворот мышью вокруг машины или головы
var _pitch := 0.0
var _foot_yaw := 0.0
var _foot_pitch := -0.2
var _foot_at := Vector3.INF ## где герой был в прошлом кадре
var _idle := 10.0
var _heading := Vector3.ZERO
var _faded: Node3D ## кого спрятали из-за близкой камеры
var _fir: Node3D
var _fir_at := -INF ## когда искали ёлку
var _dist := 0.0
var _last_vel := Vector3.ZERO
var _shake_left := 0.0
var _shake_k := 0.0
var _blend := 1.0
var _blend_time := BLEND
var _from := Transform3D() ## откуда переход, в осях машины или игрока
var _back := 0.0 ## 0 вперёд, 1 назад
var _high := INF ## сглаженная высота машины
var _fast := 0.0 ## сглаженная speed_t
var _clock := 0.0
var _car: Car
var _heli: Heli
var _taker: Node
var _look := Vector3.ZERO
var _look_left := 0.0
var _hidden: Skeleton3D
var _phone_t := -1.0 ## -1 за рулём телефон не открыт; 0..1 ход возврата вида за машину
var _phone_from := Vector2.ZERO ## откуда возвращаемся: yaw, pitch
var _mute := 0.0
var _dead := 0.0 ## 0..1: насколько отъехали от мёртвого героя
var _tint := 1.0 ## цвет кадра, который поставили мы
var _tint_was := -1.0 ## какой был; -1: не трогали


func start() -> void:
	process_priority = 100 # после игрока и физики
	camera = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.far = 1500.0
	camera.fov = FOV
	add_child(camera)
	camera.make_current()
	# в режиме PLAY мышь захвачена, меню и ролики её отпускают (решает state.gd)
	game.sys("state").grab_mouse(not game.testing and not OS.has_feature("mobile"))


# ===== что снаружи =====

## тряска: k в studs (удар кулаком 0.08..0.4, авария 0.4)
func shake(k := 0.4) -> void:
	# слабый толчок не обрывает сильный
	_shake_k = maxf(k, _shake_k * _shake_left / SHAKE_TIME)
	_shake_left = SHAKE_TIME


## повернуться к точке и держать sec секунд
func look_at_point(pos: Vector3, sec: float) -> void:
	_look = pos
	_look_left = sec


## камеру забирает другой (ролик, сцена): мы её не трогаем до give_back
func take(node: Node) -> void:
	_taker = node
	mode = "taken"
	if node is Camera3D:
		node.make_current()


func give_back() -> void:
	_taker = null
	mode = "foot"
	camera.make_current()


## сразу за машину, без плавного перелёта: место сменилось под роликом
func snap() -> void:
	_snap_left = 0.4


func toggle() -> void:
	if _car == null and _heli == null:
		return
	first_person = not first_person
	_yaw = 0.0
	_pitch = 0.0
	_start_blend(BLEND)


# ===== чистые функции =====

## дистанция к желаемой: ближе сразу, дальше плавно
static func ease_dist(dist: float, allowed: float, dt: float) -> float:
	return allowed if allowed < dist else dist + (allowed - dist) * (1.0 - exp(-4.0 * dt))


const MOUSE := 2.15 ## мышь: во столько раз быстрее пальца при той же настройке

## сдвиг вида мышью или пальцем: [yaw, pitch]
static func turn(yaw: float, pitch: float, delta: Vector2, sens: float, low := deg_to_rad(-35), high := deg_to_rad(40)) -> Array:
	return [yaw - delta.x * 0.005 * sens, clampf(pitch - delta.y * 0.004 * sens, low, high)]


## насколько довернуть камеру пешком к курсу героя. Идёт на камеру: синус около нуля, она не крутится
static func behind(yaw: float, hero: float, dt: float) -> float:
	return yaw + sin(angle_difference(yaw, hero)) * BEHIND_SPEED * dt


## 0..1 от скорости, studs/с: расширяет обзор и отодвигает камеру
static func speed_t(speed: float) -> float:
	return clampf(speed / 160.0, 0.0, 1.0)


# ===== ввод =====

func _sensitivity() -> float:
	var save := game.sys("save")
	if save and save.has_method("take"):
		var st: Variant = save.take("settings")
		if st is Dictionary:
			return float(st.get("sensitivity", 1.0))
	return 1.0


## игрок в машине, на велике или скутере с открытым телефоном
func _phone_drive() -> bool:
	var phone := game.sys("phone")
	if phone == null or not phone.opened():
		return false
	var enter := game.sys("enter")
	return _car != null or _heli != null or enter != null and enter.bike_of_player() != null


func _rotate(delta: Vector2) -> void:
	if _phone_drive(): # мышь, палец и стик заняты телефоном и вид не крутят
		return
	if _car:
		var r := turn(_yaw, _pitch, delta, _sensitivity())
		_yaw = r[0]
		_pitch = r[1]
	elif _heli:
		var base := 0.0 if first_person else HELI_TILT
		var r := turn(_yaw, _pitch, delta, _sensitivity(), deg_to_rad(HELI_LOOK[0] - base), deg_to_rad(HELI_LOOK[1] - base))
		_yaw = r[0]
		_pitch = r[1]
	else:
		var r := turn(_foot_yaw, _foot_pitch, delta, _sensitivity(), FOOT_DOWN, FOOT_UP)
		_foot_yaw = r[0]
		_foot_pitch = r[1]
	_idle = 0.0


func _unhandled_input(e: InputEvent) -> void:
	if mode == "taken" or not game.sys("state").mode() in ["PLAY", "ARREST", "DEAD"]:
		return
	if e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		if _mute <= 0.0:
			_rotate(e.relative * MOUSE)
	elif e is InputEventScreenDrag and e.position.x > get_viewport().get_visible_rect().size.x * 0.5:
		_rotate(e.relative)
	elif e.is_action_pressed("camera"):
		toggle()


# ===== кадр =====

func _start_blend(time: float) -> void:
	_blend = 0.0
	_blend_time = time
	_from = _anchor().affine_inverse() * camera.global_transform


## к чему привязан переход: на ходу начало едет вместе с машиной, а не остаётся на дороге
func _anchor() -> Transform3D:
	if is_instance_valid(_car):
		return _car.get_global_transform_interpolated()
	if is_instance_valid(_heli):
		return _heli.get_global_transform_interpolated()
	var player := game.sys("player") as Node3D
	return Transform3D(Basis(), player.get_global_transform_interpolated().origin) if player else Transform3D()


func _fov(want: float, dt: float) -> void:
	_angle = want if _snap_left > 0.0 else lerpf(_angle, want, 1.0 - exp(-FOV_SPEED * dt))
	camera.fov = _angle + fov_add


## пока герой мёртв, цвет уходит в серый. Только у мира: надписи остаются цветными
func _grey(down: float) -> void:
	var look := game.sys("look") if game else null
	var env: Environment = look.env if look else null
	if env == null or down < 0.0 and _tint_was < 0.0:
		return
	if _tint_was < 0.0 or not is_equal_approx(env.adjustment_saturation, _tint): # сменил night.gd: серый считаем от нового
		_tint_was = env.adjustment_saturation
	if down < 0.0:
		env.adjustment_saturation = _tint_was
		_tint_was = -1.0
		return
	env.adjustment_saturation = _tint_was * lerpf(1.0, GREY, clampf(down / GREY_TIME, 0.0, 1.0))
	_tint = env.adjustment_saturation


func _process(dt: float) -> void:
	var hero := game.sys("player") if game else null
	var down: float = hero.downed() if hero else -1.0
	_grey(down)
	if down >= 0.0 and _dead == 0.0 and first_person and _car:
		_start_blend(BLEND_ENTER) # смерть видно снаружи
	_dead = smoothstep(0.0, DEAD_EASE, maxf(down, 0.001)) if down >= 0.0 else 0.0
	if game == null or not game.is_ready or mode == "taken":
		return
	var player := game.sys("player") as Node3D
	if player == null:
		return
	var enter := game.sys("enter")
	var car: Car = enter.car_of_player() if enter else null
	var heli: Heli = enter.heli_of_player() if enter else null
	if car != _car or heli != _heli:
		_fade(null) # прячем только пешком, в машине этим занят enter
		_car = car
		_heli = heli
		_phone_t = -1.0
		_high = INF
		_back = 0.0
		_start_blend(BLEND_ENTER) # сел или вышел: переход без скачка
		if car:
			_fast = 0.0
			_last_vel = car.linear_velocity
			_heading = Vector3.ZERO
			_dist = car.half.z * 2.0
			_yaw = 0.0
			_pitch = 0.0
		elif heli:
			_show_head()
			_fast = 0.0
			_heading = Vector3.ZERO
			_dist = HELI_DIST
			_yaw = 0.0
			_pitch = 0.0
		else:
			_show_head()
			_foot_yaw = atan2(camera.global_basis.z.x, camera.global_basis.z.z)
	_mute = maxf(0.0, _mute - dt)
	if _phone_drive():
		if _phone_t < 0.0:
			_phone_t = 0.0
			_phone_from = Vector2(wrapf(_yaw, -PI, PI), _pitch) if _car or _heli else Vector2(_foot_yaw, _foot_pitch)
		_phone_t = minf(1.0, _phone_t + dt / PHONE_BACK)
	elif _phone_t >= 0.0:
		_phone_t = -1.0
		_mute = PHONE_MUTE
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.2:
		_rotate(stick * 600.0 * dt)
	_idle += dt
	if _car:
		_in_car(player, dt)
	elif _heli:
		_in_heli(player, dt)
	else:
		_on_foot(player, dt)
	_after(dt)


func _on_foot(player: Node3D, dt: float) -> void:
	mode = "foot"
	_fov(FOV, dt)
	var enter := game.sys("enter")
	var bike: Bike = enter.bike_of_player() if enter else null
	var base: Node3D = bike if bike else player
	var target := base.get_global_transform_interpolated().origin + Vector3.UP * FOOT_HEIGHT
	if _foot_at.distance_to(target) > MOVED: # начало игры, больница, загрузка
		_foot_yaw = player.rotation.y
		_foot_pitch = BEHIND_PITCH
		_dist = FOOT_DIST
		_idle = 0.0
	_foot_at = target
	if _look_left > 0.0:
		var to := _look - target
		_foot_yaw = lerp_angle(_foot_yaw, atan2(-to.x, -to.z), 1.0 - exp(-6.0 * dt))
	var fighting := _follow(player, dt)
	target.y += DEAD_LIFT * _dead
	if bike and _phone_t >= 0.0 and _look_left <= 0.0: # с телефоном вид сам держится за великом
		var ahead := -bike.get_global_transform_interpolated().basis.z
		var behind_yaw := atan2(-ahead.x, -ahead.z)
		var k := smoothstep(0.0, 1.0, _phone_t)
		_foot_yaw = lerp_angle(_phone_from.x, behind_yaw, k) if _phone_t < 1.0 else lerp_angle(_foot_yaw, behind_yaw, 1.0 - exp(-6.0 * dt))
		_foot_pitch = lerpf(_phone_from.y, BEHIND_PITCH, k)
	var dir := Basis.from_euler(Vector3(lerpf(_foot_pitch, minf(_foot_pitch, DEAD_PITCH), _dead), _foot_yaw, 0)) * Vector3.BACK
	if is_instance_valid(_fir):
		dir = under_fir(target, dir, _fir.global_position)
		target = under_target(target, _fir.global_position)
	var want := BIKE_DIST if bike else (FIGHT_DIST if fighting else FOOT_DIST)
	var city := game.sys("city") as Node
	var blocks := city.get_node_or_null("Blocks") as Blocks if city else null
	if blocks and blocks.inside(player.global_position):
		want = INSIDE_DIST
	elif blocks and blocks.on_gallery(player.global_position):
		want = GALLERY_DIST
	want += DEAD_BACK * _dead
	_dist = ease_dist(_dist, _free(target, dir, want, player, bike), dt)
	camera.look_at_from_position(target + dir * maxf(_dist, 0.05), target)
	_fade(player.get("person") if _dist < CLOSE else null)


## без мыши камера сама: в драке держит врага в кадре, на ходу заходит за спину. true: идёт драка
func _follow(player: Node3D, dt: float) -> bool:
	var combat := game.sys("combat")
	var fighting: bool = combat != null and combat.fighting()
	if _idle < IDLE or _look_left > 0.0:
		return fighting
	if fighting:
		var enemy: Variant = combat.enemy_pos()
		if enemy != null:
			var to: Vector3 = enemy - player.global_position
			var off := angle_difference(_foot_yaw, atan2(-to.x, -to.z))
			if absf(off) > FIGHT_KEEP:
				_foot_yaw += (off - signf(off) * FIGHT_KEEP) * (1.0 - exp(-4.0 * dt))
	elif Vector2(player.velocity.x, player.velocity.z).length() > 1.0:
		_foot_yaw = behind(_foot_yaw, player.yaw, dt)
		_foot_pitch = lerpf(_foot_pitch, BEHIND_PITCH, 1.0 - exp(-1.5 * dt))
	return fighting


func _fade(person: Node3D) -> void:
	if person == _faded:
		return
	if is_instance_valid(_faded):
		_faded.visible = true
	_faded = person
	if person:
		person.visible = false


## цель под кроной: павильон с подарками в основании ёлки, пол там выше земли
static func under_crown(target: Vector3, base: Vector3) -> bool:
	return target.y - base.y < 2.6 and Vector2(target.x - base.x, target.z - base.z).length() < 6.2


const UNDER := 1.45 ## высота камеры под кроной, нижние ветки с 1,65


## под кроной целимся ниже веток и смотрим ровно или снизу
static func under_target(target: Vector3, base: Vector3) -> Vector3:
	if not under_crown(target, base):
		return target
	return Vector3(target.x, minf(target.y, base.y + UNDER), target.z)


static func under_fir(target: Vector3, dir: Vector3, base: Vector3) -> Vector3:
	if not under_crown(target, base) or dir.y <= 0.0:
		return dir
	return Vector3(dir.x, 0, dir.z).normalized()


## докуда можно отъехать, не заходя в крону большой ёлки (конус: низ 1.65 м радиус 5.9, верх 19.6 м радиус 0.9).
## У ёлки столкновение только у ствола (rooms.gd), поэтому отдельно
static func fir_free(target: Vector3, dir: Vector3, want: float, base: Vector3) -> float:
	if under_crown(target, base):
		return want # уже внутри: дальше держат только стены
	var d := 0.0
	while d < want:
		var at := target + dir * minf(d + 0.2, want) - base
		if at.y > 1.65 and at.y < 19.6:
			var radius := lerpf(5.9, 0.9, clampf((at.y - 2.0) / 16.0, 0.0, 1.0))
			if Vector2(at.x, at.z).length() < radius + 0.3:
				return d
		d += 0.2
	return want


## сколько можно отъехать от target по dir, не заходя в стены
func _free(target: Vector3, dir: Vector3, want: float, player: Node3D, car: CollisionObject3D) -> float:
	var shape := SphereShape3D.new()
	shape.radius = 0.6 * S
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), target)
	q.motion = dir * want
	q.collision_mask = Layers.CAMERA_MASK
	var skip: Array[RID] = []
	if player is CollisionObject3D:
		skip.append(player.get_rid())
	if car:
		skip.append(car.get_rid())
	q.exclude = skip
	var out: float = want * get_world_3d().direct_space_state.cast_motion(q)[0]
	if not is_instance_valid(_fir) and _clock - _fir_at >= FIR_WAIT:
		_fir_at = _clock
		_fir = get_tree().root.find_child("Fir", true, false) as Node3D
	if is_instance_valid(_fir) and _fir.global_position.distance_to(target) < 30.0:
		out = fir_free(target, dir, out, _fir.global_position)
	return out


func _in_car(player: Node3D, dt: float) -> void:
	var car := _car
	var xf := car.get_global_transform_interpolated()
	var velocity := car.linear_velocity
	var speed := velocity.length() / S
	# удар сильнее 30 studs/с за кадр: короткая тряска
	if (velocity - _last_vel).length() / S > 30.0:
		shake(0.4)
	_last_vel = velocity
	var forward := -xf.basis.z
	var back := Input.is_action_pressed("look_back") # на заднем ходу сама не разворачивается: при парковке кружило голову
	# без мыши взгляд сам возвращается вперёд
	if _idle > IDLE and speed > 5.0:
		var k := exp(-3.0 * dt)
		_yaw *= k
		_pitch *= k
	if _phone_t >= 0.0: # с телефоном вперёд сразу и на любой скорости, в обоих видах
		var left := 1.0 - smoothstep(0.0, 1.0, _phone_t)
		_yaw = _phone_from.x * left
		_pitch = _phone_from.y * left
	var flat := Vector3(forward.x, 0, forward.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	_back = lerpf(_back, 1.0 if back else 0.0, 1.0 - exp(-BACK_SPEED * dt))
	var turned := _yaw + PI * _back
	if first_person and _dead == 0.0:
		mode = "first"
		_yaw = clampf(_yaw, deg_to_rad(-130), deg_to_rad(130))
		# крен и тангаж берём на 60 %, чтобы не укачивало
		var level := Basis.looking_at(flat)
		var rot := level.slerp(xf.basis.orthonormalized(), 0.6)
		var part: Dictionary = Car.parts(car.kind)
		var eye: Vector3 = (Car.vec(part.eye) if part.has("eye") else GENTRA_EYE) * S
		camera.global_transform = Transform3D(rot * Basis(Vector3.UP, turned) * Basis(Vector3.RIGHT, _pitch), xf * eye)
		_fov(FOV_FIRST, dt)
		_hide_head(player)
		return
	mode = "car"
	_show_head()
	if _heading == Vector3.ZERO:
		_heading = flat
	if _snap_left > 0.0:
		_heading = flat
	var next := _heading.lerp(flat, 1.0 - exp(-5.0 * dt))
	_heading = next.normalized() if next.length() > 0.01 else flat
	_fast = lerpf(_fast, speed_t(speed), 1.0 - exp(-5.0 * dt))
	var t := _fast
	# кочки и подвеска трясут кузов, а не камеру
	if _high == INF or _snap_left > 0.0:
		_high = xf.origin.y
	_high = clampf(lerpf(_high, xf.origin.y, 1.0 - exp(-BUMP_SPEED * dt)), xf.origin.y - BUMP_MAX, xf.origin.y + BUMP_MAX)
	var target := Vector3(xf.origin.x, _high + 1.3 + DEAD_LIFT * _dead, xf.origin.z)
	var low := 4.0 if car.kind == "gentra" else 10.0
	var look := Basis.looking_at(_heading)
	look = Basis(Vector3.UP, turned) * look * Basis(Vector3.RIGHT, _pitch - deg_to_rad(low + 14.0 * _dead))
	var away := look.z # камера смотрит по -Z, стоит сзади по +Z
	var want: float = Car.INFO[car.kind].cam + 1.2 * t + DEAD_BACK * _dead
	_dist = ease_dist(_dist, _free(target, away, want, player, car), dt)
	camera.look_at_from_position(target + away * maxf(_dist, 0.05), target)
	_fov(FOV + 12.0 * t, dt)


## вертолёт: снаружи за хвостом или глазами пилота
func _in_heli(player: Node3D, dt: float) -> void:
	var xf := _heli.get_global_transform_interpolated()
	if _idle > IDLE: # без мыши взгляд сам возвращается вперёд
		var k := exp(-3.0 * dt)
		_yaw = wrapf(_yaw, -PI, PI) * k
		_pitch *= k
	if _phone_t >= 0.0:
		var left := 1.0 - smoothstep(0.0, 1.0, _phone_t)
		_yaw = _phone_from.x * left
		_pitch = _phone_from.y * left
	_back = lerpf(_back, 1.0 if Input.is_action_pressed("look_back") else 0.0, 1.0 - exp(-BACK_SPEED * dt))
	_heli.cabin = first_person
	var flat := -xf.basis.z # тело вертолёта всегда стоит ровно
	if first_person:
		mode = "first"
		_yaw = clampf(_yaw, deg_to_rad(-130), deg_to_rad(130))
		var eye := _heli.eye.get_global_transform_interpolated()
		var level := xf.basis.orthonormalized()
		var rot := level.slerp((_heli.eye.get_parent_node_3d() as Node3D).get_global_transform_interpolated().basis.orthonormalized(), 0.6)
		camera.global_transform = Transform3D(rot * Basis(Vector3.UP, _yaw + PI * _back) * Basis(Vector3.RIGHT, _pitch), eye.origin)
		_fov(FOV_FIRST, dt)
		_fade(player.get("person"))
		return
	mode = "car"
	_fade(null)
	if _heading == Vector3.ZERO or _snap_left > 0.0:
		_heading = flat
	var next := _heading.lerp(flat, 1.0 - exp(-4.0 * dt))
	_heading = next.normalized() if next.length() > 0.01 else flat
	_fast = lerpf(_fast, clampf(_heli.speed / Heli.TOP, 0.0, 1.0), 1.0 - exp(-3.0 * dt))
	var target := xf.origin + Vector3.UP * HELI_UP
	var look := Basis(Vector3.UP, _yaw + PI * _back) * Basis.looking_at(_heading) * Basis(Vector3.RIGHT, _pitch + deg_to_rad(HELI_TILT))
	_dist = ease_dist(_dist, _free(target, look.z, lerpf(HELI_DIST, HELI_FAR, _fast), player, _heli), dt)
	camera.look_at_from_position(target + look.z * maxf(_dist, 0.05), target)
	_fov(FOV + 12.0 * _fast, dt)


func _after(dt: float) -> void:
	_clock += dt
	_look_left = maxf(0.0, _look_left - dt)
	if _snap_left > 0.0:
		_snap_left -= dt
		_blend = 1.0
	if _blend < 1.0:
		_blend = minf(1.0, _blend + dt / _blend_time)
		camera.global_transform = (_anchor() * _from).interpolate_with(camera.global_transform, smoothstep(0.0, 1.0, _blend))
	if _shake_left > 0.0:
		_shake_left -= dt
		# размах гаснет; дрожь по времени, а не случайная в каждом кадре: одинакова при 30 и 120 FPS
		var k := maxf(_shake_left, 0.0) / SHAKE_TIME * _shake_k * S * 0.25
		camera.global_position += camera.global_basis * Vector3(sin(_clock * 83.0) + sin(_clock * 127.0), sin(_clock * 97.0 + 1.0) + sin(_clock * 139.0), 0) * k
	if _dead > 0.0:
		camera.rotate_object_local(Vector3.BACK, deg_to_rad(DEAD_ROLL) * _dead)


func _hide_head(player: Node3D) -> void:
	var sk: Skeleton3D = player.get("person")
	if sk and _hidden == null:
		_hidden = sk
		sk.set_bone_pose_scale(sk.find_bone("Neck"), Vector3.ONE * 0.001)


func _show_head() -> void:
	if _hidden:
		_hidden.set_bone_pose_scale(_hidden.find_bone("Neck"), Vector3.ONE)
		_hidden = null
