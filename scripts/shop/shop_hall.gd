class_name ShopHall
extends Node3D
## Зал магазина: куски зала, кассы, лампы и товары. Строится, когда герой подошёл, по кусочку за кадр, и убирается вдали.
## Висит на shop.room, поэтому всё здесь в осях магазина.

# ===== что можно крутить =====
const LOAD := 90.0 ## м до входа: модели начинают читаться с диска в фоне
const NEAR := 45.0 ## м: строим
const FAR := 70.0 ## м: убираем
const BUDGET := 2500 ## мкс работы за кадр: последний шаг может выйти за край, а предел 4 мс
const FULL := 9.0 ## м до товара: подробная модель
const FULL_PHONE := 4.0
const SHOW := 35.0 ## м: дальше товар не рисуем
const KEEP := 1.0 ## м запаса, чтобы вид не дёргался на границе
const LAMPS := 8 ## больше восьми ламп на одну сетку движок не берёт, а куски зала длинные
const LAMPS_PHONE := 4
const LAMP_POWER := 0.9
const LAMP_FADE := 2.5 ## как быстро лампа разгорается и гаснет, раз в секунду
# ==============================
const FILES := ["inside.glb", "goods.glb", "goods_low.glb"]

var shop: Shop
var ready_now := false ## всё построено
var worst := 0.0 ## мс, самая долгая работа за кадр (замер)

var _todo: Array[Callable] = []
var _working := false
var _asked := false
var _held: Array[Resource] = []
var _lamps: Array[OmniLight3D] = []
var _goods: Array = [] ## [{node, group, full}]
var _turn := 0
var _sort_left := 0.0
var _lit := {} ## лампа -> горит


func _process(dt: float) -> void:
	if shop == null or shop.game == null:
		return
	var focus := shop.game.focus()
	if focus == null:
		return
	var dist := focus.global_position.distance_to(shop.at(shop.data.entrance.at))
	if dist < LOAD and not _asked:
		_asked = true
		shop.stock.prepare()
		for f: String in FILES:
			ResourceLoader.load_threaded_request(Shop.DIR + f)
	if dist < NEAR and not _working and _asked and _loaded():
		_plan()
	elif dist > FAR and _working:
		_clear()
	if not _working:
		return
	var began := Time.get_ticks_usec()
	while not _todo.is_empty() and Time.get_ticks_usec() - began < BUDGET:
		(_todo.pop_front() as Callable).call()
	if _todo.is_empty() and not ready_now:
		ready_now = true
		shop.hall_built.emit()
	var camera := get_viewport().get_camera_3d()
	if camera:
		var eye := shop.xf.affine_inverse() * camera.global_position
		_pick_goods(eye)
		_pick_lamps(eye, dt)
	worst = maxf(worst, (Time.get_ticks_usec() - began) / 1000.0)


func _loaded() -> bool:
	if not shop.stock.ready_now():
		return false
	for f: String in FILES:
		if ResourceLoader.load_threaded_get_status(Shop.DIR + f) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	for f: String in FILES: # держим, пока не развернём
		if ResourceLoader.load_threaded_get_status(Shop.DIR + f) == ResourceLoader.THREAD_LOAD_LOADED:
			_held.append(ResourceLoader.load_threaded_get(Shop.DIR + f))
	return true


## список дел: сначала то, что видно от двери
func _plan() -> void:
	_working = true
	for f: String in FILES: # развернуть прочитанное: по файлу за шаг
		_todo.append(shop._file.bind(f))
	var door := Vector3(shop.data.entrance.at[0], shop.floor_y, shop.data.entrance.at[1])
	_todo.append(func() -> void:
		var pieces: Dictionary = shop.hall_meshes()
		var names := pieces.keys()
		names.sort_custom(func(a: String, b: String) -> bool: return _cell_of(a).distance_squared_to(door) < _cell_of(b).distance_squared_to(door))
		var steps: Array[Callable] = []
		for n: String in names:
			steps.append(_put.bind(pieces[n], Vector3.ZERO, n))
		steps.append_array(_todo)
		_todo = steps
		_held.clear())
	for l: Dictionary in shop.data.lanes:
		_todo.append(func() -> void: _put(shop.part("lane%d" % int(l.id)), Vector3(l.at[0], shop.floor_y, l.at[1]), "Lane%d" % int(l.id)))
	for s: Dictionary in shop.data.selfpay:
		_todo.append(func() -> void: _put(shop.part("selfpay"), Vector3(s.at[0], s.at[1], s.at[2]), "SelfPay"))
	_todo.append(_hang_lamps)
	var groups := shop.stock.groups.duplicate()
	groups.sort_custom(func(a: ShopStock.Group, b: ShopStock.Group) -> bool: return a.box.get_center().distance_squared_to(door) < b.box.get_center().distance_squared_to(door))
	for g: ShopStock.Group in groups:
		_todo.append(_put_goods.bind(g))


## середина куска hall_X_Z: сетка кусков по 9 м, начало у левого заднего угла
static func _cell_of(title: String) -> Vector3:
	var p := title.split("_")
	return Vector3(-13.5 + p[1].to_int() * 9.0, 0.45, -13.5 + p[2].to_int() * 9.0) if p.size() == 3 else Vector3.ZERO


func _put(look: Mesh, pos: Vector3, title: String) -> void:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = look
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # солнце сюда попадает только через стекло, тень даёт здание
	add_child(node, true)


func _put_goods(g: ShopStock.Group) -> void:
	var node := MultiMeshInstance3D.new()
	node.multimesh = shop.stock.build(g, shop.low_mesh(g.id))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false # покажет _pick_goods
	add_child(node)
	_goods.append({node = node, group = g, full = false})


## какой вид у товара: по расстоянию от камеры до ближнего края группы. За кадр проверяем четверть групп
func _pick_goods(eye: Vector3) -> void:
	if _goods.is_empty():
		return
	var close := FULL_PHONE if Quality.weak() else FULL
	for i in ceili(_goods.size() / 4.0):
		_turn = (_turn + 1) % _goods.size()
		var one: Dictionary = _goods[_turn]
		var g: ShopStock.Group = one.group
		var dist := eye.distance_to(eye.clamp(g.box.position, g.box.end))
		var node: MultiMeshInstance3D = one.node
		node.visible = dist < SHOW + (KEEP if node.visible else 0.0)
		var full: bool = dist < close + (KEEP if one.full else 0.0)
		if full != one.full:
			one.full = full
			g.multi.mesh = shop.mesh(g.id) if full else shop.low_mesh(g.id)


func _hang_lamps() -> void:
	for l: Array in shop.data.lights:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(l[0], l[1], l[2])
		lamp.omni_range = 11.0
		lamp.omni_attenuation = 0.7
		lamp.light_energy = 0.0
		lamp.light_color = Color(1, 0.97, 0.9)
		lamp.shadow_enabled = false
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)
	_sort_left = 0.0


## горят ближние к камере; смена ламп плавная. Гаснущая ещё занимает место, поэтому новая ждёт, пока она погаснет
func _pick_lamps(eye: Vector3, dt: float) -> void:
	if _lamps.is_empty():
		return
	_sort_left -= dt
	if _sort_left <= 0.0:
		_sort_left = 0.4
		var order := _lamps.duplicate()
		# горящая считается на метр ближе, чтобы две лампы не менялись местами туда и обратно
		order.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool: return a.position.distance_to(eye) - (1.0 if _lit.has(a) else 0.0) < b.position.distance_to(eye) - (1.0 if _lit.has(b) else 0.0))
		_lit = {}
		for lamp: OmniLight3D in order.slice(0, _most()):
			_lit[lamp] = true
	var on := 0
	for lamp in _lamps:
		if lamp.visible and not _lit.has(lamp):
			lamp.light_energy = move_toward(lamp.light_energy, 0.0, LAMP_FADE * dt)
			lamp.visible = lamp.light_energy > 0.0
		if lamp.visible:
			on += 1
	for lamp in _lamps:
		if not _lit.has(lamp):
			continue
		if not lamp.visible:
			if on >= _most():
				continue
			lamp.visible = true
			on += 1
		lamp.light_energy = move_toward(lamp.light_energy, LAMP_POWER, LAMP_FADE * dt)


static func _most() -> int:
	return LAMPS_PHONE if Quality.weak() else LAMPS


func _clear() -> void:
	_working = false
	ready_now = false
	_todo.clear()
	_lamps.clear()
	_lit.clear()
	_goods.clear()
	for node in get_children():
		node.queue_free()
	shop.stock.drop()
	shop.hall_gone.emit()
