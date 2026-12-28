class_name WorkDress
extends Node
## Форма героя: цвет одежды и головной убор. Своя сетка остаётся целой и возвращается при конце смены.
## Убор: Mesh с именем dress.hat из assets/work/<работа>/parts.glb, в метрах, начало координат на макушке, лицо в -Z.

const CROWN := 1.1 ## единиц фигуры: макушка над суставом шеи
const TOP := ["Root", "Waist", "LeftShoulder", "LeftElbow", "RightShoulder", "RightElbow"]
const LEGS := ["LeftHip", "LeftKnee", "RightHip", "RightKnee"]

var work: Work
var game: Game

var _own: Mesh ## сетка героя до формы
var _hat: BoneAttachment3D

static var _cache := {}


static func mesh_part(skeleton: Skeleton3D) -> MeshInstance3D:
	for c in skeleton.get_children():
		if c is MeshInstance3D:
			return c
	return null


## та же фигура, другие цвета: верх это торс и руки без кистей, низ это ноги без ступней
static func recolor(mesh: Mesh, top: Color, legs: Color) -> ArrayMesh:
	var key := "%d %s %s" % [mesh.get_rid().get_id(), top.to_html(), legs.to_html()]
	if _cache.has(key):
		return _cache[key]
	var paint := {}
	for i in PersonMesh.RIG.size():
		var joint: String = PersonMesh.RIG[i][4]
		if joint in TOP and top.a > 0.0:
			paint[i] = top
		elif joint in LEGS and legs.a > 0.0:
			paint[i] = legs
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var step := bones.size() / maxi(1, colors.size())
		for i in colors.size():
			if paint.has(bones[i * step]):
				colors[i] = paint[bones[i * step]]
		a[Mesh.ARRAY_COLOR] = colors
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, mesh.surface_get_material(s))
	_cache[key] = out
	return out


## убор на голову любой фигуры
static func hat_on(skeleton: Skeleton3D, mesh: Mesh) -> BoneAttachment3D:
	var hand := BoneAttachment3D.new()
	hand.name = "WorkHat"
	hand.bone_name = "Neck"
	skeleton.add_child(hand)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	hand.add_child(node)
	node.position = Vector3(0, CROWN, 0)
	node.scale = Vector3.ONE / skeleton.scale.x # фигура в studs, убор в метрах
	return hand


static func hat_mesh(job: String, name_: String, color: Color) -> Mesh:
	var file := "res://assets/work/%s/parts.glb" % job
	if name_ != "" and ResourceLoader.exists(file):
		var scene := (load(file) as PackedScene).instantiate()
		for n: Node in scene.find_children(name_, "MeshInstance3D", true, false):
			var got := (n as MeshInstance3D).mesh
			scene.free()
			return got
		scene.free()
	var box := CylinderMesh.new() # модели ещё нет: простая шапка
	box.top_radius = 0.16
	box.bottom_radius = 0.19
	box.height = 0.12
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	box.material = mat
	return box


func put(look: Dictionary, job: String) -> void:
	take_off()
	var player := game.sys("player") if game else null
	if player == null or look.is_empty():
		return
	var part := mesh_part(player.person)
	var none := Color(0, 0, 0, 0)
	if part:
		_own = part.mesh
		part.mesh = recolor(_own, Color.html(look.top) if look.has("top") else none, Color.html(look.legs) if look.has("legs") else none)
	if look.has("hat"):
		_hat = hat_on(player.person, hat_mesh(job, str(look.hat), Color.html(look.get("hat_color", look.get("top", "#ffffff")))))


func take_off() -> void:
	var player := game.sys("player") if game else null
	if player and _own:
		var part := mesh_part(player.person)
		if part:
			part.mesh = _own
	_own = null
	if is_instance_valid(_hat):
		_hat.queue_free()
	_hat = null


func dressed() -> bool:
	return _own != null
