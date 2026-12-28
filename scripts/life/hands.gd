extends Node3D
## Руки героя и вещи людей: нести перед собой, пиала у рта, вещь едет за жителем, музыка у музыканта.
## Дочерний узел things.gd. Позу кладёт поверх шага игрока: player.gd работает раньше (приоритет физики).

# ===== что можно крутить =====
const CARRY := {LeftShoulder = Vector3(52, 0, 0), RightShoulder = Vector3(52, 0, 0), LeftElbow = Vector3(38, 0, 0), RightElbow = Vector3(38, 0, 0)}
const SIP := {RightShoulder = Vector3(42, 0, 6), RightElbow = Vector3(108, 0, 0)}
const SOFT := 9.0 ## как быстро рука встаёт в позу
const FRONT := Vector3(0, 0.95, -0.46) ## м: вещь перед животом
const PALM := Vector3(0, -0.4, -0.5) ## от запястья, в stud: у ладони
# ==============================

var game: Game
var held: Node3D ## что несёт герой
var _pose := {}
var _k := 0.0
var _last := {} ## поза, из которой рука возвращается
var _sway := 0.0
var _t := 0.0
var _follow: Array = [] ## [{node, id, offset}]


func _init() -> void:
	process_physics_priority = 10


## взять вещь двумя руками. Узел уже может стоять в мире
func carry(node: Node3D) -> void:
	drop()
	var player := game.sys("player")
	if player == null or node == null:
		return
	if node.get_parent():
		node.get_parent().remove_child(node)
	player.add_child(node)
	node.position = FRONT
	node.rotation = Vector3.ZERO
	node.reset_physics_interpolation()
	held = node
	arms(CARRY)


## пиала, лепёшка, самса в правой руке у рта
func bite(node: Node3D) -> void:
	drop()
	var player := game.sys("player")
	if player == null or node == null:
		return
	var person: Skeleton3D = player.person
	var hand := person.get_node_or_null("LifeHand") as BoneAttachment3D
	if hand == null:
		hand = BoneAttachment3D.new()
		hand.name = "LifeHand"
		hand.bone_name = "RightWrist"
		person.add_child(hand)
	hand.add_child(node)
	node.position = PALM
	node.scale = Vector3.ONE / person.scale.x # кости в stud, вещь в метрах
	held = node
	arms(SIP, 14.0)


func arms(pose: Dictionary, sway := 0.0) -> void:
	_pose = pose
	_sway = sway
	if not pose.is_empty():
		_last = pose


## отдать вещь: узел без родителя (или null). Забравший решает, куда её
func give() -> Node3D:
	var node := held if is_instance_valid(held) else null
	held = null
	arms({})
	if node and node.get_parent():
		node.get_parent().remove_child(node)
	return node


func drop() -> void:
	var node := give()
	if node:
		node.queue_free()


## вещь едет за жителем: мешок у мальчика, поднос у пекаря. offset: [вправо, вперёд, вверх] м
func follow(node: Node3D, id: int, offset: Vector3) -> void:
	unfollow(node)
	_follow.append({node = node, id = id, offset = offset})


func unfollow(node: Node3D) -> void:
	_follow = _follow.filter(func(f: Dictionary) -> bool: return is_instance_valid(f.node) and f.node != node)


func _physics_process(dt: float) -> void:
	_t += dt
	var people := game.sys("people") if game else null
	for i in range(_follow.size() - 1, -1, -1):
		var f: Dictionary = _follow[i]
		var npc: Variant = people.get_npc(f.id) if people else null
		if not is_instance_valid(f.node) or npc == null:
			_follow.remove_at(i)
			continue
		var turn := Basis(Vector3.UP, npc.yaw)
		f.node.global_transform = Transform3D(turn, npc.pos + turn * Vector3(f.offset.x, f.offset.z, -f.offset.y))
	var player := game.sys("player") if game else null
	if player == null:
		return
	_k = move_toward(_k, 0.0 if _pose.is_empty() else 1.0, dt * SOFT / 2.0)
	if _k <= 0.0 or player.hp <= 0:
		return
	var sk: Skeleton3D = player.person
	for joint: String in _last:
		var b := sk.find_bone(joint)
		var a: Vector3 = _last[joint]
		if joint == "RightElbow":
			a.x += sin(_t * 3.0) * _sway
		var q := Quaternion(Basis.from_euler(a * PI / 180.0, EULER_ORDER_XYZ))
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b).slerp(q, _k))
