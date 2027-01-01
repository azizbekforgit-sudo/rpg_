class_name LampPools
extends Streamed
## Мягкие пятна света под фонарями и конусы света в воздухе (все фонари вокруг камеры одним MultiMesh на клетку).

const CONE := 0.09 ## яркость конуса: больше 0.2 уже молоко
const CONE_WIDE := 0.8 ## ширина у земли в долях высоты

var lamps: Node ## Lamps: отдаёт chunks
var _material := ShaderMaterial.new()
var _quad := PlaneMesh.new()
var _strength := 0.0
var _cone := CylinderMesh.new()
var _cone_material := ShaderMaterial.new()


func _init() -> void:
	cell = 128.0
	reach = 180.0
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform float strength = 0.0;
void fragment() {
	float d = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0);
	ALBEDO = vec3(1.0, 0.72, 0.38) * d * sqrt(d) * strength;
}
"""
	_material.shader = shader
	_quad.size = Vector2(14, 14)
	_cone.top_radius = 0.03
	_cone.bottom_radius = 0.5
	_cone.height = 1.0
	_cone.radial_segments = 16
	_cone.rings = 0
	_cone.cap_top = false
	_cone.cap_bottom = false
	_cone_material.shader = preload("res://shaders/lamp_cone.gdshader")


func strength(k: float) -> void:
	_strength = k
	visible = k > 0.05
	_material.set_shader_parameter("strength", 0.9 * k)


func _process(dt: float) -> void:
	if lamps == null or _strength <= 0.05:
		return
	if _cells.is_empty():
		for key: String in lamps.chunks:
			var p := key.split("_")
			Trees._push(_cells, Vector2i((Vector2(p[0].to_int(), p[1].to_int()) * 64.0 / cell).floor()), key)
	_cone_material.set_shader_parameter("strength", CONE * _strength * Quality.value("cones"))
	super(dt)


func build(big: Vector2i, _detailed: bool) -> Array:
	var spots: Array[Vector3] = []
	var cones: Array[Transform3D] = []
	for key: String in _cells[big]:
		for l: PackedFloat64Array in lamps.chunks[key]:
			if lamps.hidden.has(int(l[0])): # сбитый: ни пятна, ни конуса
				continue
			for head: Vector3 in LampMesh.HEADS[int(l[1])]:
				var off := Basis(Vector3.UP, float(l[5])) * head
				spots.append(Vector3(l[2] + off.x, l[3] + 0.12, l[4] + off.z))
				cones.append(Transform3D(Basis.from_scale(Vector3(off.y * CONE_WIDE, off.y, off.y * CONE_WIDE)), Vector3(l[2] + off.x, l[3] + off.y / 2, l[4] + off.z)))
	return [make(spots, cones), []]


## пятна и конусы одним куском; ими же светят плафоны новых районов (city.gd)
func make(spots: Array[Vector3], cones: Array[Transform3D]) -> Array:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _quad
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if Game.quality == "phone":
		return [mi]
	var air := MultiMesh.new()
	air.transform_format = MultiMesh.TRANSFORM_3D
	air.mesh = _cone
	air.instance_count = cones.size()
	for i in cones.size():
		air.set_instance_transform(i, cones[i])
	var beams := MultiMeshInstance3D.new()
	beams.multimesh = air
	beams.material_override = _cone_material
	beams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beams)
	return [mi, beams]
