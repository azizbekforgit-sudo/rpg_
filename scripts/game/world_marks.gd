class_name WorldMarks
extends Node3D
## Метки в мире (план 23): столб света, ромб и кольцо у цели, знак «!» над человеком, которому нужна помощь.
## Цель даёт hud.gd через show_goal, случаи берём сами из life.signs(). Без теней и без света на мир.

const PILLAR := 12.0 ## м: высота столба вблизи
const PILLAR_R := 0.18 ## м
const PILLAR_PX := 6.0 ## столб на экране не тоньше (для высоты 720)
const PILLAR_MAX := 3.0 ## во столько раз он вырастает вдали
const DIAMOND := 1.2 ## м: высота ромба
const DIAMOND_PX := 28.0 ## ромб на экране не меньше, как на образце
const BOB := 0.15 ## м
const RING_FOOT := 2.5 ## м: зона остановки пешком
const RING_CAR := 4.0
const LIFT := 0.06 ## кольцо над полом
const NEAR := 9.0 ## м: ближе остаётся только кольцо
const FADE := 4.0 ## м: за столько метров столб и ромб проявляются
const SIGN := 0.5 ## м: круг «!»
const SIGN_PX := 12.0 ## на 60 м полметра это 4 px, знака не видно
const SIGN_HIGH := 2.4 ## м над человеком
const SIGN_SEE := 60.0
const SIGN_LOW := 2.7 ## life.signs() отдаёт точку на этой высоте над человеком (case_run.gd sign_at)

## COLOR.r: 1 цвет дела, 0 тёмный край. UV.x: 1 гаснет вблизи
const SHADER := "shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform vec4 tint : source_color;
uniform vec4 ink : source_color;
uniform float fade = 1.0;
void fragment(){ ALBEDO = mix(ink.rgb, tint.rgb, COLOR.r); ALPHA = COLOR.a * mix(1.0, fade, UV.x); }"

var _game: Game
var _goal: Variant = null
var _floor_y := 0.0
var _floor_wait := 0.0
var _time := 0.0
var _mat: ShaderMaterial
var _sign_mat: ShaderMaterial
var _pillar: MeshInstance3D
var _diamond: MeshInstance3D
var _ring: MeshInstance3D
var _sign_mesh: ArrayMesh
var _signs: Array[MeshInstance3D] = []


func _ready() -> void:
	var node := get_parent()
	while node and not node is Game:
		node = node.get_parent()
	_game = node as Game
	var shader := Shader.new()
	shader.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mat.set_shader_parameter("ink", UiColors.INK)
	_sign_mat = _mat.duplicate()
	_sign_mat.set_shader_parameter("tint", UiColors.CASE)
	_pillar = _node(_pillar_mesh(), _mat)
	_diamond = _node(_diamond_mesh(), _mat)
	_ring = _node(_ring_mesh(), _mat)
	_sign_mesh = _case_mesh()


## pos: Vector3 в метрах или null (убрать). Звать можно каждый кадр
func show_goal(pos: Variant, color: Color) -> void:
	if pos == null:
		_goal = null
		return
	if _goal == null or (_goal as Vector3).distance_to(pos) > 0.5:
		_floor_y = (pos as Vector3).y
		_floor_wait = 0.0
	_goal = pos
	if _mat:
		_mat.set_shader_parameter("tint", color)


## верх ромба в мире: над ним hud пишет расстояние. null: ромба сейчас нет
func label_at() -> Variant:
	if _goal == null or _diamond == null or not _diamond.visible:
		return null
	return _diamond.global_position + _diamond.global_basis.y * DIAMOND / 2.0


func _process(dt: float) -> void:
	if _game == null:
		return
	_time += dt
	var cam := get_viewport().get_camera_3d()
	var me := _game.focus()
	var seen := cam != null and me != null and me.is_inside_tree()
	_goal_step(dt, cam, me, seen)
	_sign_step(cam, me, seen)


## метров в мире на один пиксель экрана высотой 720, на расстоянии d от камеры
static func metres_per_px(d: float, fov: float) -> float:
	return d * 2.0 * tan(deg_to_rad(fov) / 2.0) / 720.0


func _goal_step(dt: float, cam: Camera3D, me: Node3D, seen: bool) -> void:
	var on := seen and _goal != null
	_ring.visible = on
	_pillar.visible = on
	_diamond.visible = on
	if not on:
		return
	var pos: Vector3 = _goal
	var away := Vector2(me.global_position.x - pos.x, me.global_position.z - pos.z).length()
	_floor_wait -= dt
	if _floor_wait <= 0.0: # дальний город ещё не загружен, поэтому ищем пол повторно
		_floor_wait = 0.5
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.0, pos + Vector3.DOWN * 8.0, Layers.CITY)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			_floor_y = hit.position.y
	var base := Vector3(pos.x, _floor_y + LIFT, pos.z)
	var radius := RING_CAR if _riding() else RING_FOOT
	_ring.global_transform = Transform3D(Basis.from_scale(Vector3(radius, 1.0, radius)), base)
	var fade := clampf((away - NEAR) / FADE, 0.0, 1.0)
	_mat.set_shader_parameter("fade", fade)
	_pillar.visible = fade > 0.0
	_diamond.visible = fade > 0.0
	var px := metres_per_px(cam.global_position.distance_to(base), cam.fov)
	var k := maxf(1.0, DIAMOND_PX * px / DIAMOND)
	var high := PILLAR * minf(k, PILLAR_MAX)
	var thick := maxf(PILLAR_R, PILLAR_PX * px / 2.0)
	_pillar.global_transform = Transform3D(Basis.from_scale(Vector3(thick, high, thick)), base)
	var up := high + (DIAMOND * 0.75 + sin(_time * 2.5) * BOB) * k
	_diamond.global_transform = Transform3D(cam.global_basis.orthonormalized().scaled_local(Vector3.ONE * k), base + Vector3.UP * up)


func _riding() -> bool:
	var enter := _game.sys("enter")
	if enter == null:
		return false
	return enter.car_of_player() != null or enter.heli_of_player() != null or enter.bike_of_player() != null


func _sign_step(cam: Camera3D, me: Node3D, seen: bool) -> void:
	var life := _game.sys("life")
	var used := 0
	if seen and life:
		for s: Dictionary in life.signs():
			var at: Vector3 = (s.pos as Vector3) + Vector3.UP * (SIGN_HIGH - SIGN_LOW)
			if Vector2(me.global_position.x - at.x, me.global_position.z - at.z).length() > SIGN_SEE:
				continue
			if used == _signs.size():
				_signs.append(_node(_sign_mesh, _sign_mat))
			var k := maxf(1.0, SIGN_PX * metres_per_px(cam.global_position.distance_to(at), cam.fov) / SIGN)
			_signs[used].global_transform = Transform3D(cam.global_basis.orthonormalized().scaled_local(Vector3.ONE * k), at)
			_signs[used].visible = true
			used += 1
	for i in range(used, _signs.size()):
		_signs[i].visible = false


func _node(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.material_override = mat
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.visible = false
	add_child(out)
	return out


# ---------- сетки ----------

static func _vertex(st: SurfaceTool, at: Vector3, shade: float, alpha: float, fades: float) -> void:
	st.set_color(Color(shade, shade, shade, alpha))
	st.set_uv(Vector2(fades, 0.0))
	st.add_vertex(at)


static func _fan(st: SurfaceTool, points: Array, shade: float, fades: float) -> void:
	for i in range(1, points.size() - 1):
		for p: Vector3 in [points[0], points[i], points[i + 1]]:
			_vertex(st, p, shade, 1.0, fades)


static func _circle(r: float, y: float, z: float, n := 24) -> Array:
	return range(n).map(func(i: int) -> Vector3: return Vector3(cos(TAU * i / n) * r, y + sin(TAU * i / n) * r, z))


## труба радиуса 1 и высоты 1: снизу ярче, кверху гаснет
static func _pillar_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a := Vector3(cos(TAU * i / 8), 0.0, sin(TAU * i / 8))
		var b := Vector3(cos(TAU * (i + 1) / 8), 0.0, sin(TAU * (i + 1) / 8))
		for p: Vector3 in [a, b, b + Vector3.UP, a, b + Vector3.UP, a + Vector3.UP]:
			_vertex(st, p, 1.0, 0.75 * (1.0 - p.y), 1.0)
	return st.commit()


## тёмный край, поверх него цвет: порядок треугольников и есть порядок рисования
static func _diamond_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := DIAMOND / 2.0
	var w := h * 0.68
	for layer: Array in [[1.0, 0.0, 0.0], [0.8, 1.0, 0.001]]:
		var k: float = layer[0]
		var z: float = layer[2]
		_fan(st, [Vector3(0, h * k, z), Vector3(w * k, 0, z), Vector3(0, -h * k, z), Vector3(-w * k, 0, z)], layer[1], 1.0)
	return st.commit()


## кольцо радиуса 1 на земле
static func _ring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var a := Vector3(cos(TAU * i / 48), 0.0, sin(TAU * i / 48))
		var b := Vector3(cos(TAU * (i + 1) / 48), 0.0, sin(TAU * (i + 1) / 48))
		for p: Vector3 in [a, b, b * 0.88, a, b * 0.88, a * 0.88]:
			_vertex(st, p, 1.0, 0.9, 0.0)
	return st.commit()


static func _case_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := SIGN / 2.0
	_fan(st, _circle(r, 0.0, 0.0), 0.0, 0.0)
	_fan(st, _circle(r * 0.84, 0.0, 0.001), 1.0, 0.0)
	_fan(st, [Vector3(-r * 0.15, r * 0.55, 0.002), Vector3(r * 0.15, r * 0.55, 0.002), Vector3(r * 0.09, -r * 0.14, 0.002), Vector3(-r * 0.09, -r * 0.14, 0.002)], 0.0, 0.0)
	_fan(st, _circle(r * 0.14, -r * 0.42, 0.002, 10), 0.0, 0.0)
	return st.commit()
