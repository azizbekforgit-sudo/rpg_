extends Node3D
## Место работы на земле: жёлтый круг со столбом света (идти пешком), синий прямоугольник со стрелкой (ставить машину).
## Что рисовать, лежит в work.task.ground_zone. Встал правильно: прямоугольник зелёный.

# ===== что можно крутить =====
const YELLOW := Color(1.0, 0.78, 0.12)
const BLUE := Color(0.2, 0.55, 1.0)
const GREEN := Color(0.25, 0.9, 0.4)
const LIFT := 0.06 ## м над полом
const BEAM := 9.0 ## м: высота столба
const EDGE := 0.16 ## м: толщина линии
# ==============================

var work: Work
var _shown := {} ## что сейчас нарисовано
var _mat: StandardMaterial3D
var _beam_mat: ShaderMaterial
var _flat: MeshInstance3D
var _beam: MeshInstance3D


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.vertex_color_use_as_albedo = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flat = _node()
	_beam = _node()
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;\nvoid fragment(){ ALBEDO = vec3(1.0, 0.78, 0.12); ALPHA = clamp(UV.y * 2.0, 0.0, 1.0) * 0.32; }"
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = shader


func _node() -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.visible = false
	add_child(out)
	return out


func _process(_dt: float) -> void:
	var z: Dictionary = work.task.ground_zone if work and work.task else {}
	if z.is_empty():
		_flat.visible = false
		_beam.visible = false
		_shown = {}
		return
	var same: bool = _shown.get("kind") == z.kind and _shown.get("size") == z.get("size") and _shown.get("r") == z.get("r") and _shown.get("any") == z.get("any_side")
	if not same:
		_shown = {kind = z.kind, size = z.get("size"), r = z.get("r"), any = z.get("any_side")}
		_flat.mesh = circle(z.r) if z.kind == "walk" else box(z.size, z.any_side)
		_flat.material_override = _mat
		_beam.mesh = _tube(z.r * 0.8) if z.kind == "walk" else null
		_beam.material_override = _beam_mat
	_flat.visible = true
	_beam.visible = z.kind == "walk"
	_flat.global_transform = Transform3D(Basis(Vector3.UP, z.get("yaw", 0.0)), z.pos + Vector3.UP * LIFT)
	_beam.global_position = z.pos + Vector3.UP * BEAM / 2.0
	var color: Color = YELLOW if z.kind == "walk" else (GREEN if z.done else BLUE)
	if work.blink > 0.0 and fmod(work.blink, 0.5) > 0.25:
		color = Color.WHITE
	_mat.albedo_color = color


static func _tube(r: float) -> Mesh:
	var out := CylinderMesh.new()
	out.top_radius = r
	out.bottom_radius = r
	out.height = BEAM
	out.cap_top = false
	out.cap_bottom = false
	return out


static func _quad(st: SurfaceTool, p: Array, alpha: float) -> void:
	st.set_color(Color(1, 1, 1, alpha))
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.add_vertex(Vector3(p[i].x, 0, p[i].y))


static func circle(r: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 40:
		var a := Vector2.from_angle(TAU * i / 40.0)
		var b := Vector2.from_angle(TAU * (i + 1) / 40.0)
		_quad(st, [a * (r - EDGE), a * r, b * r, b * (r - EDGE)], 0.95)
		_quad(st, [Vector2.ZERO, a * (r - EDGE), b * (r - EDGE), Vector2.ZERO], 0.28)
	return st.commit()


## вперёд это -z; any: стрелки в обе стороны
static func box(size: Vector2, any: bool) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size / 2.0
	_quad(st, [-h, Vector2(h.x, -h.y), h, Vector2(-h.x, h.y)], 0.25)
	for s: float in [-1.0, 1.0]:
		_quad(st, [Vector2(s * h.x, -h.y), Vector2(s * (h.x - EDGE), -h.y), Vector2(s * (h.x - EDGE), h.y), Vector2(s * h.x, h.y)], 0.95)
		_quad(st, [Vector2(-h.x, s * h.y), Vector2(h.x, s * h.y), Vector2(h.x, s * (h.y - EDGE)), Vector2(-h.x, s * (h.y - EDGE))], 0.95)
	for way: float in ([1.0, -1.0] if any else [1.0]):
		var tip := Vector2(0, -h.y * 0.75) * way
		var low := Vector2(0, -h.y * 0.35) * way
		var side := Vector2(size.x * 0.28, 0)
		_quad(st, [tip, low + side, low - side, tip], 0.9)
		_quad(st, [low + side * 0.4, low - side * 0.4, -side * 0.4, side * 0.4], 0.9)
	return st.commit()
