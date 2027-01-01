class_name City
extends Node3D
## Весь Навои из assets/map: куски 64 м грузятся вокруг target в фоне, дальние выгружаются.
## Координаты мира = координаты Roblox / 3.571, оси те же (X восток, Z юг, Y вверх).

signal ready_around ## всё рядом с target загружено, можно убирать экран загрузки

const DIR := "res://assets/map/"
const DDIR := "res://assets/districts/" ## новые районы, формат тот же; их куски здесь зовутся "d:x_z"
const D := "d:"
## матовые классы рисуются одним материалом: в разы меньше вызовов отрисовки
const MERGE := ["plastic", "wood", "fabric", "stone", "asphalt", "ground", "grass"]
const KINDS := ["plastic", "wood", "fabric", "stone", "asphalt", "ground", "grass", "metal", "neon"] ## номер вида в part.gdshader
## что отделяется от стекла и неона при чтении куска: номер вместо класса
enum { SHARED = -1, LAKE = -2, WINDOW = -3 }
## дали (lod) окон в высоких домах (tools/port/own_houses.py): вблизи каждое окно само, вдали ряд окон одной коробкой, рисует window.gdshader
enum { ROW = 3, PANE = 4 }
const PANE_FAR := 180.0 ## м до середины куска: дальше окна рядами
const PANE_FAR_PHONE := 75.0 ## 30 м до окна и полкуска
const PANE_LAP := 25.0 ## м, где видно и то и другое: у окон и рядов одного куска середины чуть разные
const LAKES := [Color8(63, 139, 190), Color8(60, 119, 128)] ## цвета воды на карте
const SHORE := "res://assets/map/shore" ## .png и .json: расстояние до берега (tools/port/cover.py)
const POST_WIDE := 0.4 ## м: тоньше этого и прямо стоит: столб, а не стена (props.gd)
const POST_TALL := 13.0 ## м
const LAMP_GROUND := 0.42 ## м: пятно под плафоном районов кладём чуть выше тротуара
const LAMP_SEEN := 220.0 ## м
const WINDOW_NIGHT := 2.2 ## яркость окон ночью
const WINDOWS_ON := 0.8 ## доля горящих ночью из светлых окон карты
const WINDOWS_ON_DARK := 0.22 ## и из тёмных
const LAKE_WAVES := 0.35 ## сила ряби
const LOOK := { # класс: шероховатость, металл, свечение, сила пятен, размер пятен (м)
	"plastic": [0.75, 0.0, 0.0, 0.05, 3.0], "neon": [0.6, 0.0, 0.25, 0.0, 1.0], "wood": [0.85, 0.0, 0.0, 0.35, 0.7],
	"metal": [0.4, 0.6, 0.0, 0.08, 1.5], "grass": [1.0, 0.0, 0.0, 0.55, 1.6], "fabric": [1.0, 0.0, 0.0, 0.15, 0.4],
	"asphalt": [0.95, 0.0, 0.0, 0.3, 1.2], "ground": [1.0, 0.0, 0.0, 0.4, 2.0], "glass": [0.08, 0.1, 0.0, 0.0, 1.0],
	"stone": [0.9, 0.0, 0.0, 0.18, 1.4],
}

@export var target: Node3D
@export var far := 450.0 ## м: крупное (дома, дороги)
@export var mid := 150.0 ## м: среднее (окна, кроны, столбы)
@export var near := 55.0 ## м: мелочь
@export var solid := 90.0 ## м: столкновения
@export var per_frame := 3 ## кусков за кадр
@export var dfar := 400.0 ## м: районы, дома и земля (на телефоне game.gd ставит вдвое меньше)
@export var dmid := 200.0 ## м: в районах деревья и окна (lod 1)
@export var dnear := 90.0 ## м: в районах мелочь (lod 2): дальше дом остаётся из стен и окон
@export var dout := 100.0 ## м: выгрузка районов дальше загрузки

const FRAME := 2000 ## мкс за кадр на приём кусков и столько же на столкновения. Больше: рывки при езде
const FRAME_LOADING := 12000 ## то же, пока стоит экран загрузки
const BATCH := 48 ## форм в одном теле: столкновения куска строятся такими порциями
const URGENT := 12.0 ## м: здесь столкновения нужны сразу, сколько бы ни стоили
const STEP := 4.0 ## м: через столько пройденного пути заново смотрим, что грузить

var signs: Signs
## пятна и конусы под плафонами новых районов; ставит night.gd
var pools: LampPools:
	set(value):
		pools = value
		for n: String in _live:
			_light(n)
var _blocks: Blocks
var is_prop := Callable() ## (точка, м) -> bool: деталь предмета, а не дома. Ставит props.gd
var chunk := 64.0
var classes: Array = []
var chunks := {} ## имя -> true
var _dclasses: Array = [] ## классы районов: номера в их кусках свои
var warm: Array[Callable] = [] ## чужая подготовка (модели машин...): на экране загрузки по одной за кадр, без неё загрузка не кончится
## имя -> {node, groups: [{mi, rows, wide}], solid: PackedFloat32Array, gone: {начало строки: true}, next, bodies: [[город, предметы]], slots, shapes}
## rows: копия буфера MultiMesh, читать его из видеокарты долго. next: с какой строки solid строить дальше
var _live := {}
var _corners := {} ## имя -> угол куска на плоскости: разбор имени при каждом переборе стоил дорого
var _want: Array = [] ## [м, имя] ещё не загруженные куски, ближние первыми
var _raw: Array = [] ## [м, имя] куски, где столкновения ещё не достроены
var _planned := Vector2.INF ## где был target, когда считали _want и _raw
var _busy := {} ## имя -> номер задачи
var _done: Array = []
var _lock := Mutex.new()
var _meshes: Array[Mesh] = []
var _mats: Array[Material] = []
var _told := false
var worst := {accept = 0.0, solid = 0.0, frame = 0.0} ## мс, самый долгий кусок работы (для замера)
var _shared: ShaderMaterial
var _lake := ShaderMaterial.new()
var _window := ShaderMaterial.new()
var _shores: Array = [] ## [Rect2 в метрах, Vector4 для шейдера]; после _ready только чтение (его читают потоки)
var dark := 0.0 ## 0 день, 1 ночь
var _level := 0 ## уровень качества, под который настроены материалы
var noise_tex: NoiseTexture2D
var bump_tex: NoiseTexture2D ## нормаль из шума: рельеф материалов и рябь


func _ready() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "index.json"))
	chunk = info.chunk
	classes = info.classes
	chunks = info.chunks
	Hide.open()
	if FileAccess.file_exists(DDIR + "index.json"):
		var more: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DDIR + "index.json"))
		_dclasses = more.classes
		for n: String in more.chunks:
			chunks[D + n] = true
	for n: String in chunks:
		var c := _corner(n)
		_corners[n] = Vector2(c.x, c.z)
	_meshes = [_block(), _cylinder(), _ball(), _wedge()]
	var noise := NoiseTexture2D.new()
	noise.seamless = true
	noise.width = 256
	noise.height = 256
	noise.noise = FastNoiseLite.new()
	noise.noise.frequency = 0.05
	noise_tex = noise
	bump_tex = NoiseTexture2D.new()
	bump_tex.seamless = true
	bump_tex.as_normal_map = true
	bump_tex.bump_strength = 6.0
	bump_tex.width = 256
	bump_tex.height = 256
	bump_tex.noise = FastNoiseLite.new()
	bump_tex.noise.frequency = 0.06
	_open_water()
	_window.shader = preload("res://shaders/window.gdshader")
	_window.set_shader_parameter("power", WINDOW_NIGHT)
	_window.set_shader_parameter("often", WINDOWS_ON)
	_window.set_shader_parameter("seldom", WINDOWS_ON_DARK)
	for c: String in classes:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/part_glass.gdshader") if c == "glass" else preload("res://shaders/part.gdshader")
		var v: Array = LOOK[c]
		for i in 5:
			m.set_shader_parameter(["rough", "metal", "glow", "grain", "grain_size"][i], v[i])
		m.set_shader_parameter("noise_tex", noise)
		if c != "glass":
			m.set_shader_parameter("bump_tex", bump_tex)
			m.set_shader_parameter("kind", float(KINDS.find(c)))
			m.set_shader_parameter("bricks", false) # этими материалами красят новые здания (room_build.gd)
		if c == "grass":
			m.set_shader_parameter("mute", 0.4) # трава тёплая, не кислотная
		_mats.append(m)
	var shared := ShaderMaterial.new()
	shared.shader = preload("res://shaders/part.gdshader")
	shared.set_shader_parameter("merged", true)
	shared.set_shader_parameter("noise_tex", noise)
	shared.set_shader_parameter("bump_tex", bump_tex)
	_shared = shared
	_accept("big", _read("big"))
	if chunks.has(D + "big"):
		_accept(D + "big", _read(D + "big"))
	var streets := Streets.new() # проезжая часть, бордюры, тротуары (tools/port/build_streets.py)
	streets.name = "Streets"
	streets.city = self
	add_child(streets)
	_blocks = Blocks.new() # типовые дома с подъездами (tools/port/blocks.py)
	_blocks.name = "Blocks"
	_blocks.city = self
	add_child(_blocks)
	var trees := Trees.new() # старые деревья из карты убраны, ставим новые модели
	trees.name = "Trees"
	trees.city = self
	add_child(trees)
	var meadow := Meadow.new() # рельеф, трава и листья рядом с камерой
	meadow.name = "Meadow"
	meadow.city = self
	add_child(meadow)
	var details := Details.new() # кондиционеры, балконы, люки, провода
	details.name = "Details"
	details.city = self
	add_child(details)
	var air := Air.new() # пыль, листья, пар, брызги
	air.name = "Air"
	air.city = self
	add_child(air)
	var lamps := Lamps.new()
	lamps.name = "Lamps"
	lamps.city = self
	add_child(lamps)
	signs = Signs.new()
	add_child(signs)


func _exit_tree() -> void:
	for t: int in _busy.values():
		WorkerThreadPool.wait_for_task_completion(t)
	for n: String in _live.keys():
		_drop(n)


## рисунок материалов по уровню качества
func _apply_quality() -> void:
	if _level == Quality.level:
		return
	_level = Quality.level
	var fine := Quality.value("fine")
	_shared.set_shader_parameter("fine", fine)
	for i in _mats.size():
		if classes[i] != "glass":
			(_mats[i] as ShaderMaterial).set_shader_parameter("fine", fine)


func _open_water() -> void:
	_lake.shader = preload("res://shaders/lake.gdshader")
	_lake.set_shader_parameter("bump_tex", bump_tex)
	_lake.set_shader_parameter("noise_tex", noise_tex)
	_lake.set_shader_parameter("waves", LAKE_WAVES)
	if not (ResourceLoader.exists(SHORE + ".png") and FileAccess.file_exists(SHORE + ".json")):
		return
	_lake.set_shader_parameter("shore_tex", load(SHORE + ".png"))
	for s: Array in JSON.parse_string(FileAccess.get_file_as_string(SHORE + ".json")):
		_shores.append([Rect2(s[0], s[1], s[2] - s[0], s[3] - s[1]), Vector4(s[4], s[5], s[6], 0)])


## 0 днём, 1 ночью: окна домов (night.gd)
func set_night(k: float) -> void:
	dark = k
	_window.set_shader_parameter("night", k)
	HouseKit.material().set_shader_parameter("night", k)


func _process(_dt: float) -> void:
	_apply_quality()
	if target == null:
		return
	var at := target.global_position
	var budget := FRAME if _told else FRAME_LOADING
	if not warm.is_empty():
		var work: Callable = warm.pop_front()
		if work.is_valid():
			work.call()
	var began := Time.get_ticks_usec()
	_lock.lock()
	var got := _done.slice(0, per_frame)
	_done = _done.slice(per_frame)
	_lock.unlock()
	for i in got.size():
		var g: Array = got[i]
		if i > 0 and Time.get_ticks_usec() - began > budget: # остальные в следующий кадр
			_lock.lock()
			_done = got.slice(i) + _done
			_lock.unlock()
			break
		WorkerThreadPool.wait_for_task_completion(_busy[g[0]])
		_busy.erase(g[0])
		var t := Time.get_ticks_usec()
		_accept(g[0], g[1])
		worst.accept = maxf(worst.accept, (Time.get_ticks_usec() - t) / 1000.0)
		_want_solid(g[0], at) # весь план заново не считаем: при езде это было почти каждый кадр
	if _planned.distance_to(Vector2(at.x, at.z)) > STEP:
		_plan(at)
	_queue()
	var from := Time.get_ticks_usec()
	_build_solid(at, from + budget)
	worst.solid = maxf(worst.solid, (Time.get_ticks_usec() - from) / 1000.0)
	worst.frame = maxf(worst.frame, (Time.get_ticks_usec() - began) / 1000.0)
	if not _told and _want.is_empty() and _busy.is_empty() and _raw.is_empty() and warm.is_empty() and _planned != Vector2.INF and _blocks.idle():
		_told = true
		ready_around.emit()


## ближние куски в потоки. В игре куски районов читаются по одному: очередь не забивает кадр и память
func _queue() -> void:
	var district := _told and _busy.keys().any(func(n: String) -> bool: return n.begins_with(D))
	var i := 0
	while _busy.size() < 8 and i < _want.size():
		var n: String = _want[i][1]
		if _told and n.begins_with(D): # на экране загрузки все сразу
			if district:
				i += 1
				continue
			district = true
		_want.remove_at(i)
		_busy[n] = WorkerThreadPool.add_task(_load.bind(n))


## что грузить, что убрать и где не хватает столкновений. Не каждый кадр, а через STEP метров или после нового куска
func _plan(at: Vector3) -> void:
	_planned = Vector2(at.x, at.z)
	_want = []
	_raw = []
	var r := ceili(maxf(far, dfar) / chunk)
	var cx := floori(at.x / chunk)
	var cz := floori(at.z / chunk)
	for x in range(cx - r, cx + r + 1):
		for z in range(cz - r, cz + r + 1):
			var key := "%d_%d" % [x, z]
			for n: String in [key, D + key]:
				if chunks.has(n) and not _live.has(n) and not _busy.has(n):
					var d := _dist(n, at)
					if d < (dfar if n.begins_with(D) else far):
						_want.append([d, n])
	_want.sort()
	for n: String in _live.keys():
		if n.ends_with("big"):
			continue
		var d := _dist(n, at)
		if d > (dfar + dout if n.begins_with(D) else far + chunk):
			_drop(n)
		elif d > solid + STEP * 2.0: # запас, чтобы на границе не строить и не ломать по кругу
			_free_body(_live[n])
		elif d < solid + STEP and _live[n].next < _live[n].solid.size():
			_raw.append([d, n])
	_raw.sort()


## новый кусок рядом: в очередь на столкновения, ближние первыми
func _want_solid(n: String, at: Vector3) -> void:
	var d := _dist(n, at)
	if d < solid + STEP and _live[n].next < _live[n].solid.size():
		_raw.append([d, n])
		_raw.sort()


## столкновения порциями до времени until (мкс); рядом с target сразу целиком
func _build_solid(at: Vector3, until: int) -> void:
	while not _raw.is_empty():
		var n: String = _raw[0][1]
		if not _live.has(n) or _live[n].next >= _live[n].solid.size():
			_raw.pop_front()
			continue
		if Time.get_ticks_usec() >= until and _dist(n, at) > URGENT:
			return
		_solid_part(n, BATCH)


## [кусков в памяти, из них районных] для счётчика (perf.gd)
func loaded() -> Array:
	return [_live.size(), _live.keys().filter(func(n: String) -> bool: return n.begins_with(D)).size()]


## Мгновенный перенос (сюжет, больница): вызвать, поставить target, ждать ready_around
func jump() -> void:
	_told = false
	_planned = Vector2.INF


func _dist(n: String, at: Vector3) -> float:
	if n.ends_with("big"):
		return 0.0
	var a: Vector2 = _corners[n]
	var q := Vector2(at.x, at.z)
	return q.distance_to(q.clamp(a, a + Vector2.ONE * chunk))


## угол куска в мире; у общего ноль
func _corner(n: String) -> Vector3:
	if n.ends_with("big"):
		return Vector3.ZERO
	var p := n.trim_prefix(D).split("_")
	return Vector3(p[0].to_int() * chunk, 0, p[1].to_int() * chunk)


func _load(n: String) -> void:
	var data := _read(n)
	_lock.lock()
	_done.append([n, data])
	_lock.unlock()


func _read(n: String) -> Dictionary:
	var district := n.begins_with(D)
	var f := FileAccess.open((DDIR if district else DIR) + n.trim_prefix(D) + ".nvm", FileAccess.READ)
	if f == null:
		return {groups = [], solid = PackedFloat32Array()}
	f.get_32()
	var count := f.get_32()
	var solids := f.get_32()
	var groups: Array = []
	for i in count:
		var g := [f.get_32(), f.get_32(), f.get_32(), f.get_32()]
		g.append(f.get_buffer(g[3] * 64).to_float32_array())
		groups.append(g)
	var corner := _corner(n)
	var solid_rows := f.get_buffer(solids * 64).to_float32_array()
	if district:
		for g: Array in groups:
			g[1] = maxi(0, classes.find(_dclasses[g[1]]))
	var area := Rect2(corner.x, corner.z, chunk, chunk).grow(chunk / 2)
	var boxes := not district and (n == "big" or Hide.touches(area))
	if boxes or n.ends_with("big") or Hide.touches_posts(area) or Hide.touches_lights(area):
		for g: Array in groups:
			g[4] = Hide.cut(g[4], corner, false, n == "big", boxes)
			g[3] = (g[4] as PackedFloat32Array).size() / 16
		groups = groups.filter(func(g: Array) -> bool: return g[3] > 0)
		solid_rows = Hide.cut(solid_rows, corner, true, n == "big", boxes)
	var heads := PackedVector3Array()
	if district and not n.ends_with("big"):
		for g: Array in groups:
			if classes[g[1]] == "neon":
				heads.append_array(lamp_heads(g[4], corner))
	return {groups = merge(split(groups, classes, corner, _shores), classes), solid = solid_rows, heads = heads}


## плафоны фонарей среди неона районов: плоская тёплая пластина около 0,3 x 0,1 x 0,9 м выше 4,5 м. Снятая (нулевая) не в счёт
static func lamp_heads(rows: PackedFloat32Array, corner: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for o in range(0, rows.size(), 16):
		if rows[o + 7] < 4.5 or rows[o + 12] < 0.8 or rows[o + 14] > 0.85:
			continue
		var wide := Vector3(rows[o], rows[o + 4], rows[o + 8]).length()
		var thin := Vector3(rows[o + 1], rows[o + 5], rows[o + 9]).length()
		var long := Vector3(rows[o + 2], rows[o + 6], rows[o + 10]).length()
		if wide > 0.24 and wide < 0.46 and thin < 0.15 and long > 0.65 and long < 1.2:
			out.append(corner + Vector3(rows[o + 3], rows[o + 7], rows[o + 11]))
	return out


## головы горящих фонарей районов рядом с точкой (night.gd ставит там настоящий свет)
func heads_near(at: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var cx := floori(at.x / chunk)
	var cz := floori(at.z / chunk)
	for x in range(cx - 1, cx + 2):
		for z in range(cz - 1, cz + 2):
			var n := "%s%d_%d" % [D, x, z]
			if _live.has(n):
				out.append_array(_live[n].heads)
	return out


## пятна и конусы куска заново: после загрузки и когда фонарь сбили или вернули
func _light(n: String) -> void:
	var c: Dictionary = _live[n]
	for node: Node in c.lit:
		node.queue_free()
	c.lit = []
	if pools == null or c.heads.is_empty():
		return
	var spots: Array[Vector3] = []
	var cones: Array[Transform3D] = []
	for p: Vector3 in c.heads:
		var high := p.y - LAMP_GROUND
		spots.append(Vector3(p.x, LAMP_GROUND, p.z))
		cones.append(Transform3D(Basis.from_scale(Vector3(high * LampPools.CONE_WIDE, high, high * LampPools.CONE_WIDE)), Vector3(p.x, p.y - high / 2, p.z)))
	c.lit = pools.make(spots, cones)
	for mi: MultiMeshInstance3D in c.lit:
		mi.visibility_range_end = LAMP_SEEN


## какие плафоны куска ещё на месте
func _recount(n: String) -> void:
	if not n.begins_with(D) or not _live.has(n):
		return
	var c: Dictionary = _live[n]
	var heads := PackedVector3Array()
	var neon := classes.find("neon")
	for g: Dictionary in c.groups:
		if (g.mi as MultiMeshInstance3D).material_override == _mats[neon]:
			heads.append_array(lamp_heads(g.rows, c.node.position))
	if heads != c.heads:
		c.heads = heads
		_light(n)


## из стекла и неона карты отделить воду (LAKE) и окна домов (WINDOW); у них по 20 чисел, как после merge.
## shores: [прямоугольник, место в карте берегов], corner: угол куска
static func split(groups: Array, class_names: Array, corner: Vector3, shores: Array) -> Array:
	var out: Array = []
	for g: Array in groups:
		var title: String = class_names[g[1]]
		if int(g[0]) != 0 and title != "glass" or not title in ["glass", "neon", "plastic"] \
				or title == "plastic" and corner != Vector3.ZERO: # вода из пластика есть только в общем куске
			out.append(g)
			continue
		var source: PackedFloat32Array = g[4]
		var rest := PackedFloat32Array()
		var lake := PackedFloat32Array()
		var window := PackedFloat32Array()
		for i in int(g[3]):
			var row := source.slice(i * 16, i * 16 + 16)
			match _what(row, title):
				LAKE:
					var place := _shore(row[3] + corner.x, row[11] + corner.z, shores)
					lake.append_array(row)
					lake.append_array(PackedFloat32Array([place.x, place.y, place.z, 0.0]))
				WINDOW:
					window.append_array(row)
					window.append_array(PackedFloat32Array([1.0 if title == "neon" else 0.0, 1.0 if g[2] == ROW else 0.0, 0.0, 0.0]))
				_:
					rest.append_array(row)
		if not rest.is_empty():
			out.append([g[0], g[1], g[2], rest.size() / 16, rest])
		if not lake.is_empty():
			out.append([g[0], LAKE, g[2], lake.size() / 20, lake])
		if not window.is_empty():
			out.append([g[0], WINDOW, g[2], window.size() / 20, window])
	return out


## вода, окно или обычная деталь (0). row: 12 чисел положения и цвет
static func _what(row: PackedFloat32Array, title: String) -> int:
	var high := absf(row[4]) + absf(row[5]) + absf(row[6]) # высота детали в мире
	if title != "neon" and high < 0.2:
		for c: Color in LAKES:
			var l := c.srgb_to_linear()
			if absf(row[12] - l.r) + absf(row[13] - l.g) + absf(row[14] - l.b) < 0.06:
				return LAKE
	if title == "glass" and row[15] > 0.99:
		return WINDOW
	if title == "neon" and high > 0.9 and high < 2.0 and row[12] > 0.9 and row[13] > 0.6 and row[14] > 0.25 and row[14] < 0.55:
		var wide := Vector3(row[0], row[4], row[8]).length() * Vector3(row[1], row[5], row[9]).length() * Vector3(row[2], row[6], row[10]).length()
		return WINDOW if wide > 0.03 and wide < 0.6 else 0 # стёкла 1,4 на 1,4 м, а не плафоны и вывески
	return 0


## место воды в карте берегов; самый тесный прямоугольник, иначе нули
static func _shore(x: float, z: float, shores: Array) -> Vector4:
	var best := Vector4.ZERO
	var area := INF
	for s: Array in shores:
		var box: Rect2 = s[0]
		if box.get_area() < area and box.has_point(Vector2(x, z)):
			area = box.get_area()
			best = s[1]
	return best


## группы [форма, класс, даль, штук, буфер] матовых классов склеиваются в одну с классом -1;
## у каждой детали после 16 чисел ещё 4: вид + 0,9 шероховатости, пятна, их размер, приглушение травы
static func merge(groups: Array, class_names: Array) -> Array:
	var out: Array = []
	var joined := {} ## [форма, даль] -> [штук, буфер]
	for g: Array in groups:
		var title: String = class_names[g[1]] if g[1] >= 0 else ""
		if not title in MERGE:
			out.append(g)
			continue
		var v: Array = LOOK[title]
		var extra := PackedFloat32Array([KINDS.find(title) + v[0] * 0.9, v[3], v[4], 0.4 if title == "grass" else 0.0])
		var key := [g[0], g[2]]
		if not joined.has(key):
			joined[key] = [0, PackedFloat32Array()]
		var buffer: PackedFloat32Array = joined[key][1]
		var source: PackedFloat32Array = g[4]
		for i in int(g[3]):
			buffer.append_array(source.slice(i * 16, i * 16 + 16))
			buffer.append_array(extra)
		joined[key] = [joined[key][0] + g[3], buffer]
	for key: Array in joined:
		out.append([key[0], -1, key[1], joined[key][0], joined[key][1]])
	return out


## яркость свечения класса (night.gd)
func set_glow(title: String, value: float) -> void:
	var i := classes.find(title)
	if i >= 0 and i < _mats.size():
		_mats[i].set_shader_parameter("glow", value)


## убрать с карты детали предмета (props.gd): mine(точка) говорит, его ли деталь. Возвращает, что вернуть.
## look_only: только найти видимые детали, город не меняется
func take(at: Vector3, reach: float, mine: Callable, look_only := false) -> Array:
	var out: Array = []
	for n: String in _live:
		if n.ends_with("big") or _dist(n, at) > reach:
			continue
		var c: Dictionary = _live[n]
		var origin: Vector3 = c.node.position
		for g: Dictionary in c.groups:
			var rows: PackedFloat32Array = g.rows
			var changed := false
			for o in range(0, rows.size(), g.wide):
				var p := origin + Vector3(rows[o + 3], rows[o + 7], rows[o + 11])
				if absf(p.x - at.x) > reach or absf(p.z - at.z) > reach:
					continue
				var b := Basis(Vector3(rows[o], rows[o + 4], rows[o + 8]), Vector3(rows[o + 1], rows[o + 5], rows[o + 9]), Vector3(rows[o + 2], rows[o + 6], rows[o + 10]))
				if b.x == Vector3.ZERO or not _loose_part(b, p, at.y, reach) or not mine.call(p): # нулевая: уже снята
					continue
				var height := absf(b.x.y) + absf(b.y.y) + absf(b.z.y)
				var material: Material = g.mi.material_override
				out.append({chunk = n, node = c.node, group = g, row = o, basis = b, mesh = (g.mi as MultiMeshInstance3D).multimesh.mesh, xform = Transform3D(b, p),
					low = p.y - height / 2, color = Color(rows[o + 12], rows[o + 13], rows[o + 14], rows[o + 15]),
					glass = _mats.find(material) >= 0 and classes[_mats.find(material)] == "glass"})
				if not look_only:
					_write_basis(rows, o, Basis.from_scale(Vector3.ZERO))
					changed = true
			if changed:
				g.rows = rows
				(g.mi as MultiMeshInstance3D).multimesh.buffer = rows
				_recount(n)
		if look_only:
			continue
		var removed: Array = []
		var s: PackedFloat32Array = c.solid
		for o in range(0, s.size(), 16):
			var p := origin + Vector3(s[o + 3], s[o + 7], s[o + 11])
			if absf(p.x - at.x) > reach or absf(p.z - at.z) > reach or c.gone.has(o):
				continue
			var b := Basis(Vector3(s[o], s[o + 4], s[o + 8]) * s[o + 12], Vector3(s[o + 1], s[o + 5], s[o + 9]) * s[o + 13], Vector3(s[o + 2], s[o + 6], s[o + 10]) * s[o + 14])
			if _loose_part(b, p, at.y, reach) and mine.call(p):
				removed.append(o)
				_set_gone(c, o, true)
		if not removed.is_empty():
			out.append({chunk = n, node = c.node, solid = removed})
	return out


static func _write_basis(rows: PackedFloat32Array, o: int, b: Basis) -> void:
	for i in 3:
		rows[o + i * 4] = b.x[i]
		rows[o + i * 4 + 1] = b.y[i]
		rows[o + i * 4 + 2] = b.z[i]


## выключить или вернуть одну форму столкновения, не перестраивая кусок
func _set_gone(c: Dictionary, o: int, on: bool) -> void:
	if on:
		c.gone[o] = true
	else:
		c.gone.erase(o)
	if o >= c.next: # ещё не построена: _solid_part посмотрит в gone
		return
	var slot: int = c.slots[o / 16]
	PhysicsServer3D.body_set_shape_disabled(c.bodies[o / 16 / BATCH][slot % 2], slot / 2, on)


## стойка: тонкая и стоит прямо. Фонари новых районов выше 26 studs, но это не стена дома
static func _is_post(b: Basis) -> bool:
	var size := b.x.abs() + b.y.abs() + b.z.abs()
	return maxf(size.x, size.z) <= POST_WIDE and size.y <= POST_TALL


## не земля, не стена дома и не плитка под колёсами
func _loose_part(b: Basis, p: Vector3, ground: float, reach: float) -> bool:
	var size := Vector3(b.x.length(), b.y.length(), b.z.length())
	var height := absf(b.x.y) + absf(b.y.y) + absf(b.z.y)
	return (maxf(size.x, maxf(size.y, size.z)) <= 26.0 * U.STUD or _is_post(b)) and minf(size.x, size.z) <= reach * 2 and not (height < 0.35 * U.STUD and p.y < ground)


func give_back(taken: Array) -> void:
	var changed: Array = []
	for d: Dictionary in taken:
		if not _live.has(d.chunk) or _live[d.chunk].node != d.node:
			continue # кусок перезагружен и уже целый
		if d.has("solid"):
			for o: int in d.solid:
				_set_gone(_live[d.chunk], o, false)
			continue
		var rows: PackedFloat32Array = d.group.rows
		_write_basis(rows, d.row, d.basis)
		d.group.rows = rows
		if not changed.any(func(g: Dictionary) -> bool: return is_same(g, d.group)):
			changed.append(d.group)
	for g: Dictionary in changed:
		(g.mi as MultiMeshInstance3D).multimesh.buffer = g.rows
	for d: Dictionary in taken:
		if d.has("group"):
			_recount(d.chunk)


func _accept(n: String, data: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "c" + n.replace(":", "_")
	node.position = _corner(n)
	var common := n.ends_with("big")
	var reach_mid := dmid if n.begins_with(D) else mid
	var reach_near := dnear if n.begins_with(D) else near
	var panes := PANE_FAR_PHONE if Game.quality == "phone" else PANE_FAR
	var kept: Array = []
	for g: Array in data.groups:
		if g[3] == 0: # всё из группы сняли новые дома: пустую не рисуем
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = g[1] < 0
		mm.mesh = _meshes[g[0]]
		mm.instance_count = g[3]
		mm.buffer = g[4]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _mats[g[1]] if g[1] >= 0 else {SHARED: _shared, LAKE: _lake, WINDOW: _window}[g[1]]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if g[2] >= 2 or g[1] == LAKE or g[1] == WINDOW or (g[2] == 1 and Game.quality == "phone") or (g[1] >= 0 and classes[g[1]] == "glass") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if g[2] == ROW:
			mi.visibility_range_begin = 0.0 if common else panes - PANE_LAP
		elif g[2] == PANE:
			mi.visibility_range_end = 0.0 if common else panes
		elif not common and g[2] > 0:
			mi.visibility_range_end = (reach_mid if g[2] == 1 else reach_near) + chunk * 0.7
		node.add_child(mi)
		if not common: # из общего куска предметы не вынимают
			kept.append({mi = mi, rows = g[4], wide = 20 if g[1] < 0 else 16})
	add_child(node)
	_live[n] = {node = node, groups = kept, solid = data.solid, gone = {}, next = 0, bodies = [], slots = PackedInt32Array(), shapes = [],
		heads = data.get("heads", PackedVector3Array()), lit = []}
	_light(n)
	if common: # одним телом: порции на весь город мешали бы лучам друг друга
		_solid_part(n, data.solid.size() / 16)


## следующие count форм куска одним телом (и вторым для предметов)
func _solid_part(n: String, count: int) -> void:
	var c: Dictionary = _live[n]
	var s: PackedFloat32Array = c.solid
	var body := _new_body(c, Layers.CITY)
	var props := RID() # урны, скамейки, светофоры: отдельным телом, только если они в куске есть
	var end := mini(c.next + count * 16, s.size())
	var slots: PackedInt32Array = c.slots
	for o in range(c.next, end, 16):
		var size := Vector3(s[o + 12], s[o + 13], s[o + 14]).max(Vector3.ONE * 0.02)
		var t := Transform3D(Vector3(s[o], s[o + 4], s[o + 8]), Vector3(s[o + 1], s[o + 5], s[o + 9]), Vector3(s[o + 2], s[o + 6], s[o + 10]), Vector3(s[o + 3], s[o + 7], s[o + 11]))
		var shape: RID
		match int(s[o + 15]):
			1: # цилиндр Roblox лежит вдоль X
				shape = PhysicsServer3D.cylinder_shape_create()
				PhysicsServer3D.shape_set_data(shape, {radius = size.y / 2, height = size.x})
				t.basis = t.basis * Basis(Vector3.BACK, PI / 2)
			2:
				shape = PhysicsServer3D.sphere_shape_create()
				PhysicsServer3D.shape_set_data(shape, size.x / 2)
			3:
				shape = PhysicsServer3D.convex_polygon_shape_create()
				var pts := PackedVector3Array()
				for q: Vector3 in WEDGE:
					pts.append(q * size)
				PhysicsServer3D.shape_set_data(shape, pts)
			_:
				shape = PhysicsServer3D.box_shape_create()
				PhysicsServer3D.shape_set_data(shape, size / 2)
		PhysicsServer3D.shape_set_margin(shape, minf(0.02, minf(size.x, minf(size.y, size.z)) * 0.2))
		if _is_prop(t, size, c.node.position):
			if not props.is_valid():
				props = _new_body(c, Layers.PROPS)
			slots.append(PhysicsServer3D.body_get_shape_count(props) * 2 + 1)
			PhysicsServer3D.body_add_shape(props, shape, t, c.gone.has(o))
		else:
			slots.append(PhysicsServer3D.body_get_shape_count(body) * 2)
			PhysicsServer3D.body_add_shape(body, shape, t, c.gone.has(o))
		c.shapes.append(shape)
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	if props.is_valid():
		PhysicsServer3D.body_set_space(props, get_world_3d().space)
	c.bodies.append([body, props])
	c.slots = slots
	c.next = end


## неподвижное тело куска; в мир его ставят, когда добавлены все формы
func _new_body(c: Dictionary, layer: int) -> RID:
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(body, layer)
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, c.node.global_transform)
	PhysicsServer3D.body_attach_object_instance_id(body, get_instance_id())
	return body


## плоское (плитка, бордюр, пол) всегда город: по нему едут колёса
func _is_prop(t: Transform3D, size: Vector3, origin: Vector3) -> bool:
	var b := t.basis
	if not is_prop.is_valid() or (maxf(size.x, maxf(size.y, size.z)) > 26.0 * U.STUD and not _is_post(b * Basis.from_scale(size))):
		return false
	var box := Vector3(absf(b.x.x) * size.x + absf(b.y.x) * size.y + absf(b.z.x) * size.z,
		absf(b.x.y) * size.x + absf(b.y.y) * size.y + absf(b.z.y) * size.z, absf(b.x.z) * size.x + absf(b.y.z) * size.y + absf(b.z.z) * size.z)
	return box.y >= 0.5 * minf(box.x, box.z) and is_prop.call(origin + t.origin)


func _free_body(c: Dictionary) -> void:
	for pair: Array in c.bodies:
		for body: RID in pair:
			if body.is_valid():
				PhysicsServer3D.free_rid(body)
	for s: RID in c.shapes:
		PhysicsServer3D.free_rid(s)
	c.bodies = []
	c.slots = PackedInt32Array()
	c.shapes = []
	c.next = 0


func _drop(n: String) -> void:
	_free_body(_live[n])
	for node: Node in _live[n].lit:
		node.queue_free()
	_live[n].node.queue_free()
	_live.erase(n)


# ===== формы размером 1 =====
const WEDGE := [Vector3(-.5, -.5, -.5), Vector3(.5, -.5, -.5), Vector3(.5, -.5, .5), Vector3(-.5, -.5, .5), Vector3(-.5, .5, .5), Vector3(.5, .5, .5)]


func _block() -> Mesh:
	return BoxMesh.new()


func _ball() -> Mesh:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 10
	m.rings = 5
	return m


func _cylinder() -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.5
	m.bottom_radius = 0.5
	m.height = 1.0
	m.radial_segments = 12
	m.rings = 0
	var st := SurfaceTool.new()
	st.append_from(m, 0, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO))
	return st.commit()


## клин Roblox: полная стенка сзади (+Z), скат смотрит вперёд и вверх
func _wedge() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in [[0, 3, 2, 1], [3, 4, 5, 2], [0, 1, 5, 4], [0, 4, 3], [1, 2, 5]]:
		var a: Vector3 = WEDGE[face[0]]
		for i in range(1, face.size() - 1):
			var b: Vector3 = WEDGE[face[i]]
			var c: Vector3 = WEDGE[face[i + 1]]
			var nrm := (c - a).cross(b - a).normalized()
			var out := nrm.dot(a + b + c - Vector3(0, -.5, .5)) > 0
			for v: Vector3 in ([a, b, c] if out else [a, c, b]):
				st.set_normal(nrm if out else -nrm)
				st.add_vertex(v)
	return st.commit()
