class_name Minimap
extends Control
## Мини-карта как в GTA: прямоугольник, вверху то, куда смотрит машина или камера. Зовёт hud.gd _paint_map.
## Земля, дома и дороги лежат готовыми сетками по клеткам (map_shapes.gd): каждый кадр лист только сдвигается и поворачивается.
## Линия, значки и стрелка рисуются сверху. Числа даны для высоты карты 150, на телефоне карта меньше и всё сжимается.

const TALL := 150.0 ## px: высота, для которой даны размеры
const SMALLEST := 0.8 ## значки и линия на телефоне не мельче этой доли
const CORNER := 9.0
const PLAYER_AT := 0.68 ## доля высоты: впереди видно больше, чем сзади
const WALK := 1.6 ## px на метр пешком
const STAND := 1.0 ## за рулём, машина стоит
const FAST := 0.6 ## за рулём на FAST_KMH и быстрее
const FAST_KMH := 100.0
const CASE_SEE := 150.0 ## м
const BUILD_SEE := 200.0 ## м: на телефоне дома только ближе
const SPARE := 60.0 ## м: запас вокруг видного, чтобы не собирать список клеток каждый кадр
const MARKS_EVERY := 0.1 ## с
const AT_GOAL := 2.0 ## м: значок стоит на самой цели
const WHO := ["fare", "case", "courier"] ## у этих на цели остаётся значок, у остальных круг
const OWN_CARS := ["w:car", "w:mine"]
const SHAPES := ["lawn", "walk", "water", "bld"]
const Icons := preload("res://scripts/game/map_icons.gd")
const SHADER := "shader_type canvas_item;
render_mode unshaded;
uniform vec2 axis_x;
uniform vec2 axis_y;
uniform vec2 shift;
uniform vec2 middle;
uniform float corner;
varying vec2 spot;
void vertex() { spot = axis_x * VERTEX.x + axis_y * VERTEX.y + shift - middle; }
void fragment() {
	vec2 d = abs(spot) - middle + corner;
	float away = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - corner;
	COLOR.a *= clamp(0.5 - away, 0.0, 1.0);
}"

var _hud: Node
var _game: Game
var _ground := Node2D.new() ## метры
var _over := Control.new() ## пиксели
var _paper := ShaderMaterial.new() ## скругляет углы сеток
var _land := StyleBoxFlat.new()
var _frame := StyleBoxFlat.new()
var _called := false
var _last := 0 ## мс
var _zoom := 0.0 ## px на метр при высоте TALL
var _me := Vector2.ZERO
var _sheet := Transform2D.IDENTITY ## метры -> пиксели карты
var _roads := {} ## road, main -> {клетка: {rect, arrays}}
var _roads_task := -1
var _meshes := {} ## [слой, клетка] -> ArrayMesh
var _seen: Array[ArrayMesh] = []
var _seen_at := Vector2.INF
var _seen_far := 0.0
var _seen_ready := [false, false]
var _marks: Array = []
var _marks_age := INF


static func paint(on: Control, rect: Rect2, hud: Node, game: Game) -> void:
	var map := on.get_node_or_null("Minimap") as Minimap
	if map == null:
		map = Minimap.new()
		map.name = "Minimap"
		on.add_child(map)
		on.draw.connect(map._after)
	map._show(rect, hud, game)


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	show_behind_parent = true # остальной экран рисуется поверх карты
	var shader := Shader.new()
	shader.code = SHADER
	_paper.shader = shader
	_ground.material = _paper
	_ground.draw.connect(_paint_ground)
	_over.mouse_filter = MOUSE_FILTER_IGNORE
	_over.draw.connect(_paint_over)
	_land.bg_color = UiColors.LAND
	_frame.draw_center = false
	_frame.border_color = Color(UiColors.INK, 0.78)
	add_child(_ground)
	add_child(_over)


func _exit_tree() -> void:
	if _roads_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_roads_task)
		_roads_task = -1
	MapShapes.finish()


func _draw() -> void:
	draw_style_box(_land, Rect2(Vector2.ZERO, size))


## hud дорисовал кадр и карту не позвал: прячемся
func _after() -> void:
	visible = _called
	_called = false


func _show(rect: Rect2, hud: Node, game: Game) -> void:
	var focus := game.focus()
	var cam := on_camera()
	if focus == null or not focus.is_inside_tree() or cam == null:
		return
	_called = true
	visible = true
	_hud = hud
	_game = game
	if position != rect.position or size != rect.size:
		position = rect.position
		size = rect.size
		_over.size = rect.size
		_land.set_corner_radius_all(roundi(CORNER * _unit()))
		_frame.set_corner_radius_all(roundi(CORNER * _unit()))
		_frame.set_border_width_all(2)
		_paper.set_shader_parameter("middle", rect.size / 2.0)
		_paper.set_shader_parameter("corner", CORNER * _unit())
		queue_redraw()
	var now := Time.get_ticks_msec()
	var dt := minf((now - _last) / 1000.0, 0.25)
	_last = now
	_me = Vector2(focus.global_position.x, focus.global_position.z)

	var driving: bool = hud._driving()
	var kmh: Variant = hud.get("_kmh")
	var want := lerpf(STAND, FAST, clampf((kmh if kmh != null else 0.0) / FAST_KMH, 0.0, 1.0)) if driving else WALK
	_zoom = want if _zoom == 0.0 else lerpf(_zoom, want, 1.0 - exp(-2.0 * dt))
	var look := -(focus if driving and focus != game.sys("player") else cam).global_basis.z
	var scale_px := _zoom * size.y / TALL
	_sheet = Transform2D(-atan2(look.x, -look.z), Vector2(scale_px, scale_px), 0.0, Vector2.ZERO)
	_sheet.origin = _middle() - _sheet * _me

	_take_roads()
	_look_around(Vector2(size.x / 2.0, size.y * PLAYER_AT).length() / scale_px)
	_marks_age += dt
	if _marks_age >= MARKS_EVERY:
		_marks_age = 0.0
		_marks = _collect()
	_over.queue_redraw()


func on_camera() -> Camera3D:
	return get_viewport().get_camera_3d() if is_inside_tree() else null


## где на карте стоит игрок
func _middle() -> Vector2:
	return Vector2(size.x / 2.0, size.y * PLAYER_AT)


func _unit() -> float:
	return maxf(size.y / TALL, SMALLEST)


# ---------- лист: земля, дома, дороги ----------

func _take_roads() -> void:
	if _roads_task >= 0 and WorkerThreadPool.is_task_completed(_roads_task):
		WorkerThreadPool.wait_for_task_completion(_roads_task)
		_roads_task = -1
	elif _roads_task < 0 and _roads.is_empty() and not _hud._grid.is_empty():
		_roads_task = WorkerThreadPool.add_task(_cut_roads.bind(_hud._grid, _roads))


## другой поток: дороги из hud._grid в сетки по клеткам. Дороги после загрузки не меняются, в _roads никто не смотрит, пока задача идёт
static func _cut_roads(grid: Dictionary, into: Dictionary) -> void:
	var packs := {"road": {}, "main": {}}
	var ends := {"road": {}, "main": {}} # конец куска -> [направление, ширина, есть ли излом]
	var seen := {}
	for list: Array in grid.values():
		for seg: Array in list:
			var a: Vector2 = seg[0]
			var b: Vector2 = seg[1]
			if a == b or seen.has([a, b]): # длинная дорога лежит в нескольких клетках
				continue
			seen[[a, b]] = true
			var layer := "main" if seg[3] else "road"
			var color := UiColors.ROAD_MAIN if seg[3] else UiColors.ROAD
			var clear := Color(color, 0.0)
			var wide := maxf(seg[2], 9.0 if seg[3] else 4.0)
			var along := a.direction_to(b)
			var side := Vector2(-along.y, along.x)
			var near := side * wide / 2.0
			var far := side * (wide / 2.0 + MapShapes.EDGE)
			var pack := _pack(packs[layer], (a + b) / 2.0)
			var a1 := pack.add(a - near, color)
			var b1 := pack.add(b - near, color)
			var b2 := pack.add(b + near, color)
			var a2 := pack.add(a + near, color)
			pack.quad(a1, b1, b2, a2)
			pack.quad(a1, b1, pack.add(b - far, clear), pack.add(a - far, clear))
			pack.quad(a2, b2, pack.add(b + far, clear), pack.add(a + far, clear))
			for p: Vector2 in [a, b]:
				if not ends[layer].has(p):
					ends[layer][p] = [along, wide, false]
				else:
					var e: Array = ends[layer][p]
					e[1] = maxf(e[1], wide)
					e[2] = e[2] or absf(along.cross(e[0])) > 0.08
	for layer: String in ends:
		for p: Vector2 in ends[layer]:
			var e: Array = ends[layer][p]
			if e[2]: # на изломе между кусками щель
				var ring := PackedVector2Array()
				for i in 10:
					ring.append(p + Vector2.from_angle(i * TAU / 10.0) * e[1] / 2.0)
				_pack(packs[layer], p).polygon(ring, UiColors.ROAD_MAIN if layer == "main" else UiColors.ROAD)
	for layer: String in packs:
		for cell: Vector2i in packs[layer]:
			packs[layer][cell] = packs[layer][cell].done()
	into.merge(packs)


static func _pack(list: Dictionary, at: Vector2) -> MapShapes.Pack:
	var cell := Vector2i((at / 256.0).floor())
	if not list.has(cell):
		list[cell] = MapShapes.Pack.new()
	return list[cell]


## какие клетки лежат под картой; заново, только когда игрок подъехал к краю запаса
func _look_around(far: float) -> void:
	var have := [MapShapes.ready(), _roads_task < 0 and not _roads.is_empty()]
	if have == _seen_ready and _me.distance_to(_seen_at) + far <= _seen_far:
		return
	_seen_ready = have
	_seen_at = _me
	_seen_far = far + SPARE
	_seen = []
	var phone := Game.quality == "phone"
	if have[0]:
		for layer: String in SHAPES:
			if not (phone and layer in ["lawn", "walk"]):
				_add_seen(layer, MapShapes.packs(layer), minf(_seen_far, BUILD_SEE) if phone and layer == "bld" else _seen_far)
	if have[1]:
		for layer: String in ["road", "main"]: # проспекты поверх улиц
			_add_seen(layer, _roads[layer], _seen_far)
	_ground.queue_redraw()


func _add_seen(layer: String, packs: Dictionary, far: float) -> void:
	for cell in MapShapes.near(packs, _me, far):
		var key := [layer, cell]
		if not _meshes.has(key):
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, packs[cell].arrays)
			_meshes[key] = mesh
		_seen.append(_meshes[key])


func _paint_ground() -> void:
	for mesh in _seen:
		_ground.draw_mesh(mesh, null)


# ---------- поверх: линия, значки, стрелка ----------

## только то, что нужно сейчас: дело, случаи рядом, свои машины, милиция в погоне
func _collect() -> Array:
	var out := []
	var goal: Variant = _hud._where()
	for m: Dictionary in _hud._map_marks():
		if m.icon == "goal": # цель рисуется кругом
			continue
		if m.icon == "case":
			m.stick = true
			if m.pos.distance_to(_me) < CASE_SEE or _on_goal(m, goal):
				out.append(m)
		elif _on_goal(m, goal):
			if m.icon in WHO:
				m.stick = true
				out.append(m)
		elif m.stick or m.icon in ["fare", "police"] or m.icon in OWN_CARS:
			out.append(m)
	var taxi := _game.sys("taxi")
	if taxi and not taxi.offer.is_empty(): # заказ предложен: где человек
		var stop: Vector3 = taxi.offer.from.stop
		out.append(Icons.make("fare", Vector2(stop.x, stop.z), 9.0, {stick = true}))
	var story := _game.sys("story")
	var enter := _game.sys("enter")
	var own: Object = story.own_car() if story else null
	if own and not (enter and enter.car_of_player() == own):
		out.append(Icons.make("taxi", Vector2(own.global_position.x, own.global_position.z), 9.0))
	var ride: Node3D = _hud.my_ride.parked() if _hud.my_ride else null
	if ride:
		out.append(Icons.make("ride", Vector2(ride.global_position.x, ride.global_position.z), 9.0))
	return out


static func _on_goal(m: Dictionary, goal: Variant) -> bool:
	return goal != null and m.pos.distance_to(Vector2(goal.x, goal.z)) < AT_GOAL


## точка за рамкой: прижать к краю по прямой от игрока
static func hold(p: Vector2, from: Vector2, box: Rect2) -> Vector2:
	if box.has_point(p):
		return p
	var d := p - from
	var t := 1.0
	if d.x != 0.0:
		t = minf(t, ((box.end.x if d.x > 0.0 else box.position.x) - from.x) / d.x)
	if d.y != 0.0:
		t = minf(t, ((box.end.y if d.y > 0.0 else box.position.y) - from.y) / d.y)
	return from + d * t


func _paint_over() -> void:
	if _hud == null:
		return
	# лист двигается здесь же, чтобы дороги и линия не расходились на кадр
	_ground.transform = _sheet
	_paper.set_shader_parameter("axis_x", _sheet.x)
	_paper.set_shader_parameter("axis_y", _sheet.y)
	_paper.set_shader_parameter("shift", _sheet.origin)
	var u := _unit()
	var mid := _middle()
	var all := Rect2(Vector2.ZERO, size)
	_paint_shade()
	var color: Color = _hud.goal_color()
	_paint_way(all.grow(8.0), color, u)

	var north := hold(mid + Vector2(0, -9999).rotated(_sheet.get_rotation()), mid, all.grow(-10.0 * u))
	_over.draw_circle(north, 7.0 * u, Color(UiColors.INK, 0.78), true, -1.0, true)
	var font := ThemeDB.fallback_font
	var letter := int(10 * u)
	_over.draw_string(font, north + Vector2(-7.0 * u, letter * 0.36), "N", HORIZONTAL_ALIGNMENT_CENTER, 14.0 * u, letter, Color.WHITE)

	var goal: Variant = _hud._where()
	var person := false # на самой цели стоит значок человека
	for m: Dictionary in _marks:
		person = person or m.icon in WHO and _on_goal(m, goal)
		var r := 9.0 * u
		var p: Vector2 = _sheet * (m.pos as Vector2)
		var box := all.grow(-r - 3.0)
		if not box.has_point(p):
			if not m.stick:
				if all.grow(r).has_point(p):
					_hud.draw_mark(_over, p, r, m)
				continue
			p = hold(p, mid, box)
		_hud.draw_mark(_over, p, r, m)
	if _hud.way != null and not _hud.own_goal(): # своя точка ждёт конца дела
		_dot(Vector2(_hud.way.x, _hud.way.z), UiColors.OWN, mid, all, u)
	if goal != null and not person:
		_dot(Vector2(goal.x, goal.z), color, mid, all, u)

	var arrow := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -11), Vector2(7.5, 9), Vector2(0, 5), Vector2(-7.5, 9), Vector2(0, -11)]:
		arrow.append(mid + p * u)
	_over.draw_polyline(arrow, UiColors.INK, 4.0 * u, true)
	_over.draw_colored_polygon(arrow.slice(0, 4), Color.WHITE)
	_over.draw_style_box(_frame, all)


func _dot(at: Vector2, color: Color, mid: Vector2, all: Rect2, u: float) -> void:
	var p := hold(_sheet * at, mid, all.grow(-10.0 * u))
	_over.draw_circle(p, 8.0 * u, UiColors.INK, true, -1.0, true)
	_over.draw_circle(p, 6.0 * u, color, true, -1.0, true)


## темнее к верхнему краю; углы срезаны по скруглению
func _paint_shade() -> void:
	var r := CORNER * _unit()
	var low := size.y * 0.4
	var points := PackedVector2Array([Vector2(0, low)])
	for i in 5:
		points.append(Vector2(r, r) + Vector2.from_angle(PI + i * PI / 8.0) * r)
	for i in 5:
		points.append(Vector2(size.x - r, r) + Vector2.from_angle(-PI / 2.0 + i * PI / 8.0) * r)
	points.append(Vector2(size.x, low))
	var colors := PackedColorArray()
	for p in points:
		colors.append(Color(0, 0, 0, 0.28 * (1.0 - p.y / low)))
	_over.draw_polygon(points, colors)


## линия пути: сначала тёмная обводка целиком, потом цвет. Дальние куски не рисуем
func _paint_way(near: Rect2, color: Color, u: float) -> void:
	var path: PackedVector2Array = _hud._guide.path
	if _hud._guide.direct or path.size() < 2:
		return
	var runs: Array[PackedVector2Array] = []
	var run := PackedVector2Array([_sheet * path[0]])
	for i in range(1, path.size()):
		var p := _sheet * path[i]
		if near.intersects(Rect2(run[run.size() - 1], Vector2.ZERO).expand(p).grow(1.0)):
			run.append(p)
			continue
		if run.size() > 1:
			runs.append(run)
		run = PackedVector2Array([p])
	if run.size() > 1:
		runs.append(run)
	for pass_: Array in [[7.5 * u, UiColors.INK], [4.5 * u, color]]:
		for line in runs:
			_over.draw_polyline(line, pass_[1], pass_[0], true)
			for end: Vector2 in [line[0], line[line.size() - 1]]:
				_over.draw_circle(end, pass_[0] / 2.0, pass_[1], true, -1.0, true)
