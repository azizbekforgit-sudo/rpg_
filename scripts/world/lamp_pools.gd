class_name LampPools
extends Streamed
## Мягкие пятна света под фонарями (все фонари вокруг камеры одним MultiMesh на клетку).

var lamps: Node ## Lamps: отдаёт chunks
var _material := ShaderMaterial.new()
var _quad := PlaneMesh.new()
var _strength := 0.0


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
	super(dt)


func build(big: Vector2i, _detailed: bool) -> Array:
	var spots: Array[Vector3] = []
	for key: String in _cells[big]:
		for l: PackedFloat64Array in lamps.chunks[key]:
			for head: Vector3 in LampMesh.HEADS[int(l[1])]:
				var off := Basis(Vector3.UP, float(l[5])) * head
				spots.append(Vector3(l[2] + off.x, l[3] + 0.12, l[4] + off.z))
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
	return [[mi], []]
