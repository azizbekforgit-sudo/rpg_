extends Node3D
signal stepped(pos: Vector3, speed: float) ## стопа жителя коснулась земли, м/с
## Показ жителей (client/NpcView.client.luau): модели, плавное движение, позы, реплики, тело вблизи.

const TURN := TAU ## не быстрее 360°/с
const TURN_SOFT := 9.0 ## чем меньше, тем мягче корпус доворачивает
const MOVE_SOFT := 15.0 ## как быстро модель догоняет своё место
const PACE_SOFT := 8.0 ## как быстро ширина шага следует за скоростью
const LEAN_SOFT := 7.0 ## как быстро тело наклоняется
const SHADOW_DIST := 35.0
const SLOW_FROM := 60.0 ## дальше поза 10 раз/с
const HIDE_FROM := 150.0 ## не меньше people.LOST: иначе дальний пропадает в кадре
const BODY_DIST := 3.0 ## тело включаем чуть раньше, чем до него 2 м
const BUBBLE_TIME := 3.5
const STEPS := "Step_F"
const LYING := ["Down", "Fall"]
const SIT_TALL := PersonMesh.TALL ## studs: выше этого в машине не сидят, рост для салона уменьшаем
const SIT_LEAST := 0.7 ## меньше этой доли фигуру не сжимаем
const ROOF := 0.2 ## studs: толщина крыши, до неё голова не достаёт
const PELVIS := 2.2 ## таз над ступнями в единицах фигуры
const POOL_MAX := 24 ## скрытых видов в запасе, остальные освобождаем

var people: Node
var _shown := {} ## id -> Shown
var _pool := {} ## модель -> [Shown]
var _sort_left := 0.0


class Shown extends RefCounted:
	var root: Node3D
	var skeleton: Skeleton3D
	var mesh: MeshInstance3D
	var body: AnimatableBody3D
	var shape: CollisionShape3D
	var bubble: Label3D
	var clips: ClipPlayer
	var model := 0
	var wear := ""
	var phase := 0.0
	var pace := 0.0 ## скорость для ширины шага, studs/с
	var vel := Vector3.ZERO
	var head := 0.0
	var yaw := 0.0
	var ground := INF
	var ray_left := 0.0
	var pose_left := 0.0
	var bubble_left := 0.0
	var hidden := false
	var guard := false ## держит блок
	var floored := false ## играет падение
	var down_until := 0.0 ## сбит, но не нокаутирован
	var rise := "GetUp_Fast" ## каким клипом встанет
	var ease_at := 0.0 ## когда начать переход из подъёма в стойку
	var hands_until := 0.0 ## держит руки «сдаюсь»
	var car_pose := "" ## сидит в машине: поза поставлена один раз
	var car: Node3D ## в какой машине сидит
	var seat_at := Vector3.ZERO ## где ступни внутри машины, м
	var size := Vector3.ONE ## масштаб роста от PersonMesh
	var item := "" ## что в руках (NpcItems)
	var things: Array = [] ## узлы этой вещи


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # двигаем в _process сами
	people.said.connect(_on_said)
	people.despawned.connect(_release)


## для combat.gd: клипы и блок жителя; null, если его не видно
func shown(id: int) -> Shown:
	return _shown.get(id)


func _create(model: int, wear := "") -> Shown:
	var free: Array = _pool.get("%d%s" % [model, wear], [])
	if not free.is_empty():
		var old: Shown = free.pop_back()
		old.root.visible = true
		return old
	var s := Shown.new()
	s.model = model
	s.wear = wear
	s.root = Node3D.new()
	add_child(s.root)
	s.skeleton = PersonMesh.build(model, wear)
	s.size = s.skeleton.scale
	s.root.add_child(s.skeleton)
	s.mesh = s.skeleton.get_child(0) as MeshInstance3D
	s.clips = ClipPlayer.new(s.skeleton)
	s.body = AnimatableBody3D.new()
	s.body.sync_to_physics = false
	s.body.collision_layer = Layers.PEOPLE
	s.body.collision_mask = 0
	s.shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.52
	s.shape.shape = capsule
	s.shape.position.y = 0.76
	s.shape.disabled = true
	s.body.add_child(s.shape)
	s.root.add_child(s.body)
	s.bubble = Label3D.new()
	s.bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.bubble.pixel_size = 0.004
	s.bubble.font_size = 48
	s.bubble.outline_size = 16
	s.bubble.width = 600
	s.bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.bubble.position.y = 2.15
	s.bubble.visibility_range_end = 25.0
	s.bubble.visible = false
	s.root.add_child(s.bubble)
	s.phase = randf() * TAU # чтобы не шагали в ногу
	return s


func _release(id: int) -> void:
	var s: Shown = _shown.get(id)
	if not s:
		return
	_shown.erase(id)
	_stand_up(s)
	s.root.visible = false
	s.shape.disabled = true
	s.bubble.visible = false
	s.clips.clear()
	_carry(s, "", 0)
	s.guard = false
	s.floored = false
	s.ease_at = 0.0
	s.hands_until = 0.0
	s.hidden = false
	var spare := 0
	for list: Array in _pool.values():
		spare += list.size()
	if spare >= POOL_MAX: # иначе за долгую игру накопятся виды всех 92 моделей
		s.root.queue_free()
		return
	_pool.get_or_add("%d%s" % [s.model, s.wear], []).append(s)


func _on_said(id: int, reason: String, n: int) -> void:
	var s: Shown = _shown.get(id)
	var npc = people.get_npc(id)
	if not s or not npc:
		return
	var menu: Node = people.game.sys("menu")
	var russian: bool = menu != null and "settings" in menu and menu.settings.get("lang", "uz") == "ru"
	var text := NpcLines.line(reason, npc.role, n, russian)
	if text != "":
		s.bubble.text = text
		s.bubble.visible = true
		s.bubble_left = BUBBLE_TIME


## сколько ближних показывать, решает качество (30 или 12), остальные скрыты
func _limit(from: Vector3) -> void:
	var list: Array = people.all().filter(func(n) -> bool: return n.seat < 0) # водители прохожих не вытесняют
	list.sort_custom(func(a, b) -> bool: return a.pos.distance_squared_to(from) < b.pos.distance_squared_to(from))
	var most := int(Quality.value("people"))
	for i in list.size():
		var s: Shown = _shown.get(list[i].id)
		if s:
			s.hidden = i >= most


## пол города сделан через PhysicsServer3D и телом не является (это Node3D); комнаты это StaticBody3D.
## Машины и игрок: тела, но не статичные
static func _floor(collider: Object) -> bool:
	return collider is StaticBody3D or not collider is PhysicsBody3D


func _ground(npc: Variant) -> float:
	if npc.bench != null: # сидит на лавке: высоту знает people.sit_down
		return npc.pos.y
	var at: Vector3 = npc.pos
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.7, at + Vector3.DOWN * 0.9, Layers.CITY)
	var got := space.intersect_ray(q)
	# только пол и тротуар: на крышу машины и на игрока не залезаем
	if not got.is_empty() and _floor(got.collider) and absf(got.position.y - at.y) <= 0.6:
		npc.pos.y = got.position.y
		npc.base.y = got.position.y
		return got.position.y
	# пола рядом нет (провалился или завис): все поверхности от +3 до -3 м, берём ближнюю к человеку
	var best := INF
	var from := at + Vector3.UP * 3.0
	var bottom := at + Vector3.DOWN * 3.0
	for i in 8:
		q = PhysicsRayQueryParameters3D.create(from, bottom, Layers.CITY)
		got = space.intersect_ray(q)
		if got.is_empty():
			break
		var hit: Vector3 = got.position
		if _floor(got.collider) and absf(hit.y - at.y) < absf(best - at.y):
			# над полом 1,7 м свободно, иначе встанет под стол или внутрь крыши
			var up := PhysicsRayQueryParameters3D.create(hit + Vector3.UP * 1.7, hit + Vector3.UP * 0.05, Layers.CITY)
			if space.intersect_ray(up).is_empty():
				best = hit.y
		from = hit + Vector3.DOWN * 0.05
		if from.y <= bottom.y:
			break
	if best == INF:
		return at.y
	npc.pos.y = best
	npc.base.y = best
	return best


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var from := cam.global_position
	var focus: Node3D = people.game.focus()
	var now: float = people.now()
	_sort_left -= dt
	if _sort_left <= 0:
		_sort_left = 0.5
		_limit(from)
	var new_left := 1 # не больше одного нового за кадр: сборка сетки стоит 7-15 мс
	for npc in people.all():
		var s: Shown = _shown.get(npc.id)
		if not s:
			if new_left == 0:
				continue
			new_left -= 1
			s = _create(npc.model, npc.wear)
			# вид берётся из запаса: рост ставим каждый раз
			s.size = Vector3.ONE * (float(PersonMesh.data(npc.model).height) / PersonMesh.BASE_HEIGHT * PersonMesh.STUD * PersonMesh.SIZE * npc.scale)
			s.skeleton.scale = s.size
			_shown[npc.id] = s
			s.root.position = npc.pos
			s.yaw = npc.yaw
			s.pace = 0.0
			s.vel = Vector3.ZERO
			s.skeleton.rotation = Vector3.ZERO
			s.ground = INF
			s.ray_left = 0.0
			s.pose_left = 0.0
		var far := from.distance_to(npc.pos)
		var visible_now := not s.hidden and far <= HIDE_FROM
		s.root.visible = visible_now
		if not visible_now:
			s.shape.disabled = true
			continue
		s.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if far <= SHADOW_DIST else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_carry(s, NpcItems.shown(npc, npc.shown_anim(now)), npc.id)
		if npc.seat >= 0:
			_sit_in_car(s, npc)
			continue
		_stand_up(s)
		s.ray_left -= dt
		if s.ray_left <= 0 or s.ground == INF:
			s.ray_left = 0.3
			s.ground = _ground(npc)
		var want := Vector3(npc.pos.x, s.ground, npc.pos.z)
		var was := s.root.position
		if was.distance_to(want) > 3.0:
			s.root.position = want
			was = want
		else:
			s.root.position = was.lerp(want, 1.0 - exp(-MOVE_SOFT * dt))
		s.yaw += clampf(angle_difference(s.yaw, npc.yaw) * (1.0 - exp(-TURN_SOFT * dt)), -TURN * dt, TURN * dt)
		s.root.rotation.y = s.yaw
		s.shape.disabled = npc.state in LYING or not focus or focus.global_position.distance_to(s.root.position) > BODY_DIST
		if s.bubble.visible:
			s.bubble_left -= dt
			s.bubble.visible = s.bubble_left > 0
		# шаг считаем по пути, который модель прошла на экране: стопы не скользят
		var vel := (s.root.position - was) * Vector3(1, 0, 1) / maxf(dt, 0.001)
		var walked := vel.length() / U.STUD
		s.pace = lerpf(s.pace, walked, 1.0 - exp(-PACE_SOFT * dt))
		var smooth_vel := s.vel.lerp(vel, 1.0 - exp(-PACE_SOFT * dt))
		var push := (smooth_vel - s.vel) / maxf(dt, 0.001) if npc.state not in LYING else Vector3.ZERO
		s.vel = smooth_vel
		s.skeleton.rotation = s.skeleton.rotation.lerp(Pose.lean(Basis(Vector3.UP, -s.yaw) * push), 1.0 - exp(-LEAN_SOFT * dt))
		var before := s.phase
		s.phase += walked * dt / Pose.cycle_length(s.pace) * TAU
		if walked > 1.0 and far < SHADOW_DIST and npc.state not in LYING and Pose.contact(before, s.phase):
			stepped.emit(s.root.position, walked * U.STUD)
		var speed := s.pace
		s.pose_left -= dt
		if far > SLOW_FROM and s.pose_left > 0:
			continue
		var step := dt if far <= SLOW_FROM else 0.1
		s.pose_left = 0.1
		_animate(s, npc, speed, step, now)


## сменить вещь в руках
func _carry(s: Shown, item: String, tint: int) -> void:
	if s.item == item:
		return
	s.item = item
	NpcItems.drop(s.things)
	s.things = NpcItems.put(s.skeleton, item, s.model, tint)


func _animate(s: Shown, npc: Variant, speed: float, dt: float, now: float) -> void:
	var sk := s.skeleton
	var anim: String = npc.shown_anim(now)
	if anim == "" and npc.state == "Talk" and people.talking_left(npc.id) <= 0.0: # машет руками тот, кто говорит
		anim = "listen"
	var got := Pose.compute(npc.state, speed, s.phase, now + npc.id * 1.37, anim) # у каждого свой такт
	var frame: Dictionary = got[0]
	if s.item != "":
		NpcItems.hold(frame, s.item, s.model)
	var blend := 1.0 - exp(-14.0 * dt)
	var head := 0.0
	if npc.look != null:
		var d: Vector3 = npc.look - npc.pos
		if Vector2(d.x, d.z).length() > 0.1 * U.STUD:
			head = rad_to_deg(angle_difference(npc.yaw, atan2(-d.x, -d.z)))
	s.head += (head - s.head) * (1.0 - exp(-6.0 * dt))
	for b in sk.get_bone_count():
		var name := sk.get_bone_name(b)
		var a: Vector3 = frame.get(name, Vector3.ZERO)
		var q := Quaternion(Basis.from_euler(a * PI / 180.0, EULER_ORDER_XYZ))
		if name == "Neck":
			q = Quaternion(Vector3.UP, deg_to_rad(s.head)) * q
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(q, blend))
		var rest := sk.get_bone_rest(b).origin
		var at := rest + Vector3(0, got[1], 0) if name == "Root" else rest
		sk.set_bone_pose_position(b, sk.get_bone_pose_position(b).lerp(at, blend))
	_fight(s, npc, speed)


## в машине: каждый кадр там же, где нарисован кузов, и с его наклоном. Поза и место внутри считаются один раз
func _sit_in_car(s: Shown, npc: Variant) -> void:
	s.shape.disabled = true
	s.bubble.visible = false
	if not is_instance_valid(npc.ride):
		return
	var car: Node3D = npc.ride
	if s.car_pose != npc.anim or s.car != car:
		_fit_in_car(s, npc)
	var at := car.get_global_transform_interpolated() if car.is_inside_tree() else car.transform
	s.root.global_transform = Transform3D(at.basis.orthonormalized(), at * s.seat_at)
	s.yaw = npc.yaw


## рост под салон: высокий и в шапке раньше торчал сквозь крышу
func _fit_in_car(s: Shown, npc: Variant) -> void:
	var car: Node3D = npc.ride
	s.car = car
	s.car_pose = npc.anim
	var enter: Node = people.game.sys("enter")
	var fit: Array = [0.85, 0.35, 0.0]
	var seat: Vector3 = car.seats[npc.seat].pos
	var pelvis := seat + Vector3.UP * 0.47 * U.STUD
	if enter:
		fit = enter.sit_fit(car)
		pelvis = enter.seat_top(car, npc.seat) + Vector3.UP * (PELVIS * fit[0] - 1.5) * PersonMesh.TALL / PersonMesh.BASE_HEIGHT * U.STUD
	var size := minf(s.size.y / U.STUD, SIT_TALL / PersonMesh.BASE_HEIGHT) * float(fit[0])
	var roof := -INF
	for cab: Dictionary in Car.parts(car.kind).cabin:
		roof = maxf(roof, cab.pos[1] + cab.size[1] * 0.5)
	if roof - seat.y / U.STUD > 3.0: # у открытой машины крыши нет
		var room := roof - ROOF - pelvis.y / U.STUD
		size = clampf(room / (s.mesh.mesh.get_aabb().end.y - PELVIS), SIT_LEAST, size)
	s.seat_at = pelvis - Vector3.UP * PELVIS * size * U.STUD
	s.skeleton.rotation = Vector3.ZERO
	s.pace = 0.0
	s.vel = Vector3.ZERO
	s.skeleton.scale = Vector3.ONE * size * U.STUD
	var frame := CarPoses.get_pose(npc.anim, "Gentra" if npc.ride.kind == "gentra" else "")
	for b in s.skeleton.get_bone_count():
		var a: Vector3 = frame.get(s.skeleton.get_bone_name(b), Vector3.ZERO)
		s.skeleton.set_bone_pose_rotation(b, Quaternion(Basis.from_euler(a * PI / 180.0, EULER_ORDER_XYZ)))
		s.skeleton.set_bone_pose_position(b, s.skeleton.get_bone_rest(b).origin)


func _stand_up(s: Shown) -> void:
	if s.car_pose != "":
		s.car_pose = ""
		s.car = null
		s.root.rotation = Vector3(0, s.yaw, 0) # наклон кузова с собой не берёт
		s.skeleton.scale = s.size
		s.ground = INF


## что случилось в драке с этим жителем (fx из combat_rules)
func fx(id: int, data: Dictionary) -> void:
	var s: Shown = _shown.get(id)
	if not s:
		return
	if data.what != "block":
		s.ease_at = 0.0
	match data.what:
		"swing", "show":
			s.clips.play(data.clip, 2, data.at, 0.08, data.get("speed", 1.0))
			s.hands_until = data.at + NpcStates.SCARED if data.clip == "Scared_Hands" else 0.0
		"block":
			s.guard = data.on
		"dodge":
			s.clips.play("Dodge_" + data.dir, 2, data.at, 0.08)
		"react":
			var clip := ReactClip.pick(data, data.get("back", false))
			if clip != "":
				s.hands_until = 0.0
				s.clips.play(clip, 2, data.at, 0.14 if data.react == "fall" or data.react == "down" else 0.09)
				if data.react == "fall" or data.react == "down":
					s.floored = true
					s.down_until = data.at + FightModel.DOWN_TIME
					s.rise = data.get("rise", "GetUp_Fast") + ("_Spin" if clip == "Fall_Spin" else "")


## стойка и блок под ударом; клипы пишутся поверх позы
func _fight(s: Shown, npc: Variant, speed: float) -> void:
	if npc.state != "Fight" and not s.guard and not s.floored and s.hands_until == 0 and not s.clips.busy():
		return # мирный житель
	var t := ClipPlayer.now()
	if s.floored and npc.state not in LYING and t >= s.down_until:
		s.floored = false
		s.clips.play(s.rise, 2, -1.0, 0.0) # первая поза подъёма та же, что последняя падения
		s.ease_at = t + Clips.get_clip(s.rise).len - 0.05
	if s.ease_at > 0 and t >= s.ease_at:
		s.ease_at = 0.0
		s.clips.stop(2, 0.2)
	if s.hands_until > 0 and t >= s.hands_until:
		s.hands_until = 0.0
		s.clips.stop(2, 0.2) # клип по кругу сам не кончится
	var want := ""
	if npc.state == "Fight" and speed < 14:
		want = "Block" if s.guard else ("Stance" if speed < 1.5 else STEPS)
	elif s.guard and npc.state not in LYING:
		want = "Block"
	if want != "":
		s.clips.play(want, 1, -1.0, 0.15)
	else:
		s.clips.stop(1, 0.2)
	s.clips.step()
