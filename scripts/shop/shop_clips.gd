class_name ShopClips
extends Node
## Движения магазина из assets/korzinka/anim.json: ложатся поверх шага героя (физика) и жителя (кадр).
## Чужие файлы не трогает: работает после них по приоритету. Углы как в pose.gd: градусы, порядок XYZ.
##   play(sk, "take_mid")   клип плавно входит, в конце плавно выходит. Поверх старого клипа: переход без щелчка
##   reach(sk, точка)       правая рука тянется точно к точке мира, пока идёт клип с событием grab
##   grip(sk, тележка)      обе руки на ручке тележки
##   hold(sk, узел)         вещь прилетает в правую ладонь и остаётся в ней; let_go(sk) отдаёт её
## ended приходит, когда клип кончился сам или его сорвали (упал, дерётся, побежал). При play и stop не приходит.

signal event(sk: Skeleton3D, clip: String, what: String)
signal ended(sk: Skeleton3D, clip: String)

const FILE := "res://assets/korzinka/anim.json"
const FADE := 0.12 ## с: вход и выход
const FLY := 0.12 ## с: вещь с полки в ладонь
const HERO_RUN := 5.5 ## м/с: быстрее уже бег
const NPC_RUN := 2.6
const BUSY := ["Down", "Fall", "Stagger", "Dodge", "Fight", "Cower", "HandsUp"]
const LEGS := ["LeftHip", "RightHip", "LeftKnee", "RightKnee", "LeftAnkle", "RightAnkle"]
## чего нет в anim.json: нести вещь перед собой в одной и в двух руках (конец take_mid и он же в зеркале)
const OWN := {
	hold_one = {RightShoulder = [11, 45, -19.9], RightElbow = [76.1, 0, 0]},
	hold_two = {RightShoulder = [11, 45, -19.9], RightElbow = [76.1, 0, 0], LeftShoulder = [11, -45, 19.9], LeftElbow = [76.1, 0, 0]},
}
# рука PersonMesh.RIG в единицах скелета: плечо от пояса, локоть от плеча, ладонь от локтя
const SHOULDER := Vector3(1.0, 1.1, 0)
const ELBOW := Vector3(0.5, -0.35, 0)
const HAND := 1.05
const HANDLE := [Vector3(-0.25, 1.155, 0.56), Vector3(0.25, 1.155, 0.56)] ## м: ручка тележки, левая и правая


class Play extends RefCounted:
	var sk: Skeleton3D
	var who := -1 ## 0 герой, >0 житель, -1 сам по себе
	var clip := ""
	var t := 0.0
	var speed := 1.0
	var fade := 1.0
	var old := {} ## сустав -> поворот, из которого выходим
	var old_y: Variant = null
	var last := {} ## что поставлено в прошлый раз
	var last_y: Variant = null
	var point: Variant = null
	var cart: Node3D
	var item: Node3D
	var item_from := Transform3D.IDENTITY
	var item_t := 0.0


var shop: Node
var clips := {} ## имя -> {len, loop, upper, events, keys: [[t, {сустав: поворот}, y]], tall}
var _on := {} ## номер скелета -> Play


func _init() -> void:
	process_priority = 100
	process_physics_priority = 100
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if all is Dictionary:
		for n: String in all.clips:
			_add(n, all.clips[n])
	for n: String in OWN:
		_add(n, {len = 1.0, loop = true, upper = true, events = {}, keys = [[0.0, OWN[n]], [1.0, OWN[n]]]})


func _add(n: String, raw: Dictionary) -> void:
	var c := {len = float(raw.len), loop = raw.loop, upper = raw.upper, events = raw.events, keys = [], tall = false}
	for k: Array in raw.keys:
		var turns := {}
		for joint: String in k[1]:
			if joint == "y":
				c.tall = true
			elif not (c.upper and joint in LEGS):
				var a: Array = k[1][joint]
				turns[joint] = Quaternion(Basis.from_euler(Vector3(a[0], a[1], a[2]) * PI / 180.0, EULER_ORDER_XYZ))
		c.keys.append([float(k[0]), turns, float(k[1].get("y", 0.0))])
	clips[n] = c


# ===== что снаружи =====

func play(sk: Skeleton3D, clip: String, speed := 1.0) -> void:
	if sk == null or not clips.has(clip):
		push_warning("[ShopClips] нет движения " + clip)
		return
	var p := _of(sk)
	if p.clip == clip and clips[clip].loop:
		p.speed = speed
		return
	_leave(p)
	p.clip = clip
	p.speed = maxf(0.01, speed)
	p.t = 0.0


func stop(sk: Skeleton3D) -> void:
	var p := _find(sk)
	if p and p.clip != "":
		_leave(p)


## что играет сейчас; "": ничего
func playing(sk: Skeleton3D) -> String:
	var p := _find(sk)
	return p.clip if p else ""


func length(clip: String) -> float:
	return clips[clip].len if clips.has(clip) else 0.0


## точка мира для правой руки. Звать после play: новый клип её забывает
func reach(sk: Skeleton3D, point: Variant) -> void:
	_of(sk).point = point


## руки на ручке этой тележки; null: отпустил
func grip(sk: Skeleton3D, cart: Node3D) -> void:
	var p := _find(sk) if cart == null else _of(sk)
	if p:
		p.cart = cart


func hold(sk: Skeleton3D, node: Node3D) -> void:
	var p := _of(sk)
	p.item = node
	p.item_from = node.global_transform
	p.item_t = 0.0
	if p.who > 0: # жителя двигают в кадре, а не в физике
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func held(sk: Skeleton3D) -> Node3D:
	var p := _find(sk)
	return p.item if p and is_instance_valid(p.item) else null


## вещь больше не едет за рукой, дальше её двигает тот, кто забрал
func let_go(sk: Skeleton3D) -> Node3D:
	var node := held(sk)
	if node:
		_find(sk).item = null
	return node


## ладонь в мире: вещь стоит прямо, серединой у пальцев
static func palm(sk: Skeleton3D, left: bool, node: Node3D) -> Transform3D:
	var wrist := sk.find_bone("LeftWrist" if left else "RightWrist")
	var at := sk.global_transform * (sk.get_bone_global_pose(wrist) * Vector3(0, -0.4, 0))
	var turn := Basis(Vector3.UP, sk.global_basis.get_euler().y)
	var middle := Vector3(0, 0.08, 0)
	if node is MeshInstance3D and node.mesh:
		middle = node.mesh.get_aabb().get_center()
	return Transform3D(turn, at - turn * middle)


# ===== кадр =====

func _find(sk: Skeleton3D) -> Play:
	return _on.get(sk.get_instance_id()) if is_instance_valid(sk) else null


func _of(sk: Skeleton3D) -> Play:
	var p := _find(sk)
	if p == null:
		p = Play.new()
		p.sk = sk
		p.who = _who(sk)
		_on[sk.get_instance_id()] = p
	return p


func _sys(n: String) -> Node:
	return shop.game.sys(n) if shop and shop.game else null


## чей это скелет
func _who(sk: Skeleton3D) -> int:
	var player := _sys("player")
	if player and player.person == sk:
		return 0
	var people := _sys("people")
	if people and people.view:
		for n: Variant in people.all():
			var seen: Variant = people.view.shown(n.id)
			if seen and seen.skeleton == sk:
				return n.id
	return -1


## старая поза остаётся тем, из чего выходим
func _leave(p: Play) -> void:
	p.old = p.last.duplicate()
	p.old_y = p.last_y
	p.fade = 0.0
	p.clip = ""
	p.point = null


func _physics_process(dt: float) -> void:
	_all(dt, true)


func _process(dt: float) -> void:
	_all(dt, false)


func _all(dt: float, physics: bool) -> void:
	for key: int in _on.keys():
		var p: Play = _on.get(key)
		if p and (p.who == 0) == physics:
			_step(key, p, dt)


## "" можно; "gone" скелет уже не его; "busy" не до покупок
func _state(p: Play) -> String:
	if not is_instance_valid(p.sk) or not p.sk.is_inside_tree():
		return "gone"
	var run: bool = p.clip != "" and not clips[p.clip].upper
	if p.who == 0:
		var player := _sys("player")
		var combat := _sys("combat")
		if player == null:
			return "gone"
		if player.hp <= 0 or player.seated() or player._show != "" or (combat and (combat.busy() or (combat.weapons and combat.weapons.armed))):
			return "busy"
		return "busy" if run and Vector2(player.velocity.x, player.velocity.z).length() > HERO_RUN else ""
	if p.who > 0:
		var people := _sys("people")
		var n: Variant = people.get_npc(p.who) if people else null
		var seen: Variant = people.view.shown(p.who) if n else null
		if seen == null or seen.skeleton != p.sk:
			return "gone" # вид вернулся в запас, скелет скоро отдадут другому
		if n.seat >= 0 or n.state in BUSY:
			return "busy"
		return "busy" if run and n.at < n.path.size() and n.speed > NPC_RUN else ""
	return ""


func _step(key: int, p: Play, dt: float) -> void:
	var state := _state(p)
	if state != "":
		var broken := p.clip
		var sk := p.sk
		_on.erase(key)
		if is_instance_valid(p.item): # вещь в руке остаётся: её судьбу решает тот, кто слушает ended
			if state == "busy":
				p.clip = ""
				p.old = {}
				p.old_y = null
				p.last = {}
				p.last_y = null
				_on[key] = p
				p.item.global_transform = palm(p.sk, false, p.item)
			else:
				p.item.queue_free()
		if broken != "" and is_instance_valid(sk):
			ended.emit(sk, broken)
		return
	var fire: Array = []
	var over := ""
	if p.clip != "":
		var c: Dictionary = clips[p.clip]
		var was := p.t
		p.t += dt * p.speed
		fire = events_between(c, was, p.t)
		if c.loop:
			p.t = fmod(p.t, c.len)
		elif p.t >= c.len:
			p.t = c.len
			over = p.clip
	p.fade = minf(1.0, p.fade + dt / FADE)
	_pose(p)
	_carry(p, dt)
	var clip := p.clip
	if over != "": # дальше выходим из последней позы, если никто не начнёт новую
		_leave(p)
	for what: String in fire:
		event.emit(p.sk, clip, what)
	if over != "" and p.clip == "":
		ended.emit(p.sk, over)
	if p.clip == "" and p.fade >= 1.0 and p.cart == null and p.item == null:
		_on.erase(key)


## какие события клипа прошли между двумя моментами. now может уйти за конец круга
static func events_between(c: Dictionary, was: float, now: float) -> Array:
	var out: Array = []
	for what: String in c.events:
		var at := float(c.events[what])
		if at > was and at <= now or c.loop and at + float(c.len) > was and at + float(c.len) <= now:
			out.append(what)
	return out


## [сустав -> поворот, таз]
static func sample(c: Dictionary, t: float) -> Array:
	var a: Array = c.keys[0]
	var b: Array = c.keys[-1]
	for i in c.keys.size() - 1:
		if t >= c.keys[i][0] and t <= c.keys[i + 1][0]:
			a = c.keys[i]
			b = c.keys[i + 1]
			break
	var k := smoothstep(0.0, 1.0, (t - a[0]) / maxf(b[0] - a[0], 0.001))
	var out := {}
	for joint: String in a[1]:
		out[joint] = (a[1][joint] as Quaternion).slerp(b[1].get(joint, Quaternion.IDENTITY), k)
	for joint: String in b[1]:
		if not out.has(joint):
			out[joint] = Quaternion.IDENTITY.slerp(b[1][joint], k)
	return [out, lerpf(a[2], b[2], k)]


func _pose(p: Play) -> void:
	var sk := p.sk
	var want := {}
	var y: Variant = null
	if p.clip != "":
		var got := sample(clips[p.clip], p.t)
		want = got[0]
		if clips[p.clip].tall:
			y = got[1]
	var k := smoothstep(0.0, 1.0, p.fade)
	p.last = {}
	for joint: String in p.old: # сустав, которого нет в новом клипе, возвращается к шагу
		if not want.has(joint) and k < 1.0:
			var b := sk.find_bone(joint)
			var q := (p.old[joint] as Quaternion).slerp(sk.get_bone_pose_rotation(b), k)
			sk.set_bone_pose_rotation(b, q)
			p.last[joint] = q
	for joint: String in want:
		var b := sk.find_bone(joint)
		if b < 0:
			continue
		var from: Quaternion = p.old.get(joint, sk.get_bone_pose_rotation(b))
		var q := from.slerp(want[joint], k)
		sk.set_bone_pose_rotation(b, q)
		p.last[joint] = q
	var rest := sk.get_bone_rest(0).origin
	p.last_y = null
	if y != null or (p.old_y != null and k < 1.0):
		var base := sk.get_bone_pose_position(0).y - rest.y
		var from_y: float = p.old_y if p.old_y != null else base
		var at := lerpf(from_y, y if y != null else base, k)
		sk.set_bone_pose_position(0, rest + Vector3(0, at, 0))
		p.last_y = at
	if is_instance_valid(p.cart) and p.clip == "push_cart":
		for side in 2:
			_arm(p, side == 0, p.cart.global_transform * (HANDLE[side] as Vector3), k)
	elif p.point != null and p.clip != "" and clips[p.clip].events.has("grab"):
		var grab := float(clips[p.clip].events.grab)
		_arm(p, false, p.point, smoothstep(0.0, grab * 0.8, p.t) * (1.0 - smoothstep(grab + 0.05, grab + 0.35, p.t)))


## плечо и локоть ставят ладонь ровно в точку мира (дальше вытянутой руки: в её сторону)
func _arm(p: Play, left: bool, point: Vector3, weight: float) -> void:
	if weight <= 0.0:
		return
	var sk := p.sk
	var side := -1.0 if left else 1.0
	var shoulder := "LeftShoulder" if left else "RightShoulder"
	var elbow := "LeftElbow" if left else "RightElbow"
	var chest := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Waist"))
	var to := chest.affine_inverse() * point - Vector3(SHOULDER.x * side, SHOULDER.y, 0)
	var s := sk.find_bone(shoulder)
	var e := sk.find_bone(elbow)
	var got := solve(to, side, sk.get_bone_pose_rotation(s))
	var turn := sk.get_bone_pose_rotation(s).slerp(got[0], weight)
	var bend := sk.get_bone_pose_rotation(e).slerp(got[1], weight)
	sk.set_bone_pose_rotation(s, turn)
	sk.set_bone_pose_rotation(e, bend)
	p.last[shoulder] = turn
	p.last[elbow] = bend


## to: точка от плеча в осях груди. [поворот плеча, поворот локтя]
static func solve(to: Vector3, side: float, now: Quaternion) -> Array:
	# |ладонь|² = локоть² + ладонь² + 2 * 0.35 * HAND * cos(сгиб)
	var fixed := ELBOW.length_squared() + HAND * HAND
	var swing := 2.0 * absf(ELBOW.y) * HAND
	var bend := acos(clampf((to.length_squared() - fixed) / swing, -1.0, 1.0))
	var hand := now * Vector3(ELBOW.x * side, ELBOW.y - HAND * cos(bend), -HAND * sin(bend))
	var turn := now
	if to.length() > 0.01 and hand.normalized().dot(to.normalized()) > -0.99:
		turn = (Quaternion(hand.normalized(), to.normalized()) * now).normalized()
	return [turn, Quaternion(Vector3.RIGHT, bend)]


func _carry(p: Play, dt: float) -> void:
	if p.item == null:
		return
	if not is_instance_valid(p.item):
		p.item = null
		return
	p.item_t += dt
	var goal := palm(p.sk, false, p.item)
	p.item.global_transform = p.item_from.interpolate_with(goal, smoothstep(0.0, FLY, p.item_t))
