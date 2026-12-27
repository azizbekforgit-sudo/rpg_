class_name SignalLamps
extends Node3D
## Лампы светофоров самой карты (задача 60): поверх трёх секций своя лампа, цвет по фазе traffic.
## Свои столбы S2 там, где моделей нет.

const SHOW := 110.0 ## м
const HEAD := 5.0 ## м от столба до дальней головки (15 studs)
const OFF := [Color(0.22, 0.05, 0.04), Color(0.2, 0.16, 0.04), Color(0.04, 0.16, 0.08)]
const ON := [Color(1.0, 0.18, 0.12), Color(1.0, 0.72, 0.1), Color(0.15, 1.0, 0.45)]
const SHINE := 1.5 ## во столько раз ярче белого горящая лампа: вокруг неё появляется ореол
const ORDER := {red = 0, yellow = 1, green = 2}
const ENDING := 3.0 ## с: столько зелёный мигает перед жёлтым
const HALF := 0.25 ## с горит, столько же нет

var game ## берём у props
var _shown := {} ## id -> {node, phase, lamps: [[узел, цвет, одна в головке]], at}
static var _paint: Array = [] ## [цвет][горит] -> материал, общий со столбами signal_posts.gd
var _wait := 0.0


func _ready() -> void:
	game = get_parent().game
	paint()


static func paint() -> Array:
	if not _paint.is_empty():
		return _paint
	for i in 3:
		var pair: Array = []
		for c: Color in [OFF[i], ON[i]]:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = c * SHINE if c == ON[i] else c
			pair.append(m)
		_paint.append(pair)
	return _paint


## с до жёлтого, если зелёный уже мигает; 0: горит ровно (рано, не зелёный или служба без way_left)
static func ending(signals: Node, link: int, dir: int) -> float:
	var left: float = signals.way_left(link, dir) if signals and signals.has_method("way_left") else 0.0
	return left if left < ENDING else 0.0


## горит ли мигающая лампа, когда до жёлтого left секунд
static func lit(left: float) -> bool:
	return int(left / HALF) % 2 == 0


## через сколько секунд она переключится: тогда и красить снова, иначе мигает неровно
static func toggle_in(left: float) -> float:
	return fmod(left, HALF) + 0.005


## 0 красная, 1 жёлтая, 2 зелёная: по краске секции карты
static func section(colour: Color) -> int:
	if colour.g > colour.r * 1.5:
		return 2
	return 0 if colour.r > colour.g * 1.8 else 1


## фаза по тому, куда смотрит лампа: вдоль z машины едут по NS
static func phase_of(normal: Vector3) -> String:
	return "NS" if absf(normal.z) >= absf(normal.x) else "EW"


func _physics_process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 0.25
	var props: Node = game.sys("props")
	var traffic: Node = game.sys("traffic")
	if traffic == null:
		return
	var at: Vector3 = game.focus().global_position
	for rec: Dictionary in props.near(at, SHOW):
		if rec.kind == "traffic_light" and not _shown.has(rec.id):
			_build(rec, props)
			break # по одному за тик
	for id: int in _shown.keys():
		var s: Dictionary = _shown[id]
		if at.distance_to(s.at) > SHOW + 60.0:
			s.node.queue_free()
			_shown.erase(id)
			continue
		s.node.visible = not props._down.has(id) # сбитый уехал вместе с лампами
		var signals: Node = game.sys("signals")
		for lamp: Array in s.lamps:
			var on := true
			var way: Dictionary = lamp[2]
			var state: String = signals.way_light(way.link, way.dir) if signals and not way.is_empty() and signals.has_method("way_light") else ""
			var now := 0
			if state == "off": # столб сбит или выключен: мигает жёлтый
				now = 1 if Time.get_ticks_msec() / 500 % 2 == 0 else -1
			elif state != "":
				now = ORDER[state]
				var left := ending(signals, way.link, way.dir) if state == "green" else 0.0
				if left > 0.0:
					on = lit(left)
					_wait = minf(_wait, toggle_in(left))
			else:
				now = ORDER[traffic.light(s.phase)]
			var single: bool = lamp[3]
			var colour: int = maxi(now, 0) if single else lamp[1]
			(lamp[0] as MeshInstance3D).material_override = _paint[colour][1 if colour == now and on else 0]


func _build(rec: Dictionary, props: Node) -> void:
	var city: City = game.sys("city")
	var here := Vector2(rec.pos.x, rec.pos.z)
	var others: Array = props.near(rec.pos, HEAD * 2.0).filter(func(p: Dictionary) -> bool: return p.kind == "traffic_light")
	# только узнать, где секции: город не меняется. Берём шире столба: вторая головка на штанге
	var taken: Array = city.take(rec.pos, HEAD, func(p: Vector3) -> bool:
		var flat := Vector2(p.x, p.z)
		var mine := flat.distance_to(here)
		return mine <= HEAD and others.all(func(o: Dictionary) -> bool: return flat.distance_to(Vector2(o.pos.x, o.pos.z)) >= mine - 0.01), true)
	if taken.is_empty():
		return # кусок города ещё не загружен
	var node := Node3D.new()
	add_child(node)
	var lamps: Array = []
	var phase := "NS"
	for d: Dictionary in taken:
		var xform: Transform3D = d.xform
		var size := Vector3(xform.basis.x.length(), xform.basis.y.length(), xform.basis.z.length())
		var thin := size.min_axis_index()
		if size[thin] > 0.06 or size[size.max_axis_index()] > 0.3:
			continue # не секция
		var grow := Vector3.ONE * 1.03
		grow[thin] = 1.6 # накрываем секцию с обеих сторон
		var mi := MeshInstance3D.new()
		mi.mesh = d.mesh
		mi.transform = Transform3D(xform.basis * Basis.from_scale(grow), xform.origin)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = SHOW
		node.add_child(mi)
		phase = phase_of(xform.basis[thin])
		var posts: Node = game.sys("signal_posts")
		var way: Dictionary = posts.way_at(xform.origin, xform.basis[thin]) if posts else {}
		lamps.append([mi, section((d.color as Color).linear_to_srgb()), way])
	for lamp: Array in lamps: # одна секция в головке (старые столбы карты): меняет цвет сама
		var at: Vector3 = (lamp[0] as Node3D).position
		lamp.append(not lamps.any(func(o: Array) -> bool: return o != lamp and at.distance_to((o[0] as Node3D).position) < 1.0))
	_shown[rec.id] = {node = node, phase = phase, lamps = lamps, at = rec.pos}
