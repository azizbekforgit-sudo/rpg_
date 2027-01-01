extends Node3D
## Живой город: решает, какой случай, когда и где покажется игроку. Сам случай ведёт case_run.gd.
## Случай это файл assets/data/life/cases/<имя>.json. Проверка одного: запуск игры с --life <имя>.

const Run := preload("res://scripts/life/case_run.gd")
const Chronicle := preload("res://scripts/life/chronicle.gd")
const After := preload("res://scripts/life/after.gd")
const G := preload("res://scripts/cars/road_graph.gd")
const Sounds := preload("res://scripts/game/sounds.gd")
const DIR := "res://assets/data/life/cases"
const BRICKS := ["res://scripts/life/bricks_car.gd", "res://scripts/life/bricks_people.gd"]
const S := U.STUD
# ===== что можно крутить =====
const NEXT_IN := [25.0, 60.0] ## с после прошлого случая
const RETRY := 3.0 ## с: места не нашлось
const RING := [80.0, 200.0] ## м: так далеко впереди появляется
const NOT_CLOSER := 60.0 ## м по прямой: ближе только на глазах
const VIEW := 170.0 ## м: дальше человека в кадре уже не разглядеть
const BEND := 0.5 ## как часто ищем место за поворотом, а не прямо по улице
const LOOKS := 8 ## точек на один случай за раз
const TRIES := 4 ## случаев за раз
const SIDEWALK := 1.0 ## м от края дороги: дворовый случай ближе не ставим
const MOST := 2 ## случаев сразу
const MOST_CAST := 12 ## людей и машин в них
const GONE := 220.0 ## м: игрок уехал
const SAME_CASE := 600.0 ## с до того же случая
const SAME_PLACE := 1800.0 ## с до того же случая в том же районе
const APART := 120.0 ## м между двумя случаями
const CROSS_GAP := 14.0 ## м от перекрёстка
const LIGHT_GAP := 25.0 ## м от светофора
const MARK_GAP := 30.0 ## м от кружка миссии
const SIGN_FAR := 80.0 ## м: с этого расстояния виден значок
const SIGN_NEAR := 4.0 ## м: ближе значок мешает
const FRONT := 0.2 ## за рулём место ищем впереди: косинус угла
const MOVING := 2.0 ## м/с
const MARK := Color("ff9a2e") ## знак «!» на карте
# ==============================
## имена машин в случаях -> модель игры
const MODELS := {nexia = "eski_sedan", damas = "furgoncha", labo = "pickup", matiz = "tiny_car", spark = "kichik_xetchbek", gentra = "gentra",
	cobalt = "oila_sedani", lacetti = "sedan", tico = "quticha", malibu = "biznes_sedan", tracker = "krossover", captiva = "oila_jipi"}
## тип места -> [виды точек npc_poi, зоны ([]: любая), предметы objects]
const PLACES := {
	yard = [["home"], ["yard"], ["tapchan"]],
	bazaar = [["stall"], ["market"], ["meva_rastasi", "ziravorlar"]],
	park = [["bench", "photo"], ["park", "culture"], []],
	square = [["photo", "music"], ["culture", "gov", "park"], []],
	shop_front = [["stall", "atm", "door"], ["shop", "market"], []],
}

var game: Game
var books := {} ## id -> случай
var runs: Array = [] ## идут
var chronicle: Chronicle
var after: After ## последствия
var _ending: Array = [] ## кончились, убирают своих
var _scripts: Array = [] ## файлы кирпичиков
var _wait := 30.0
var _tried := {} ## id -> когда искали место и не нашли
var _mood := ""
var _only := "" ## --life: только этот


func start() -> void:
	chronicle = Chronicle.new(game.sys("save"))
	remind()
	for path: String in BRICKS:
		if ResourceLoader.exists(path):
			var s := load(path) as GDScript
			if s != null and s.can_instantiate():
				_scripts.append(s)
	books = read_books()
	for id: String in books.keys():
		var alien := unknown(books[id])
		if not alien.is_empty():
			push_warning("[life] %s ждёт кирпичиков: %s" % [id, ", ".join(PackedStringArray(alien))])
			books.erase(id)
	var args := OS.get_cmdline_user_args()
	var at := args.find("--life")
	if at >= 0 and at + 1 < args.size():
		_only = args[at + 1]
		_wait = 3.0


func remind() -> void:
	after = After.new(self)
	add_child(after)


static func read_books() -> Dictionary:
	var out := {}
	for f: String in ResourceLoader.list_directory(DIR) if DirAccess.dir_exists_absolute(DIR) else PackedStringArray():
		if not f.ends_with(".json"):
			continue
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join(f)))
		if got is Dictionary and got.get("id") is String and got.get("steps") is Array:
			out[got.id] = got
		else:
			push_warning("[life] не прочитать " + f)
	return out


## do, которых нет ни у двигателя, ни в файлах кирпичиков
func unknown(book: Dictionary) -> Array:
	var does: Array = Run.DOES.duplicate()
	for s: GDScript in _scripts:
		does.append_array(s.get_script_constant_map().get("DOES", []))
	return Run.verbs(book).filter(func(v: String) -> bool: return v not in does)


# ---------- когда ----------

## сейчас случаям не место: миссия, погоня, курьер, заказ такси, меню, игрок упал
func busy() -> bool:
	var wanted := game.sys("wanted")
	var taxi := game.sys("taxi")
	var player := game.sys("player")
	var enter := game.sys("enter")
	if enter != null and enter.has_method("heli_of_player") and enter.heli_of_player() != null: # с воздуха случаев нет
		return true
	return on_duty() or wanted != null and wanted.stars > 0 \
		or taxi != null and taxi.state not in ["off", "line"] or player == null or player.hp <= 0


## миссия, смена или курьер: случай уступает
func on_duty() -> bool:
	var story := game.sys("story")
	var jobs := game.sys("jobs")
	var work := game.sys("work")
	return work != null and work.busy() or story != null and story.busy() or jobs != null and not jobs.job.is_empty()


## можно показать этот случай. since: с после прошлого раза, here: то же в этом районе (INF: не было)
static func fits(book: Dictionary, hour: float, since: float, here: float) -> bool:
	var hours: Variant = book.get("when", {}).get("hours")
	if hours is Array and hours.size() == 2:
		var a := float(hours[0])
		var b := float(hours[1])
		if not (hour >= a and hour < b if a <= b else hour >= a or hour < b): # [20, 4]: через полночь
			return false
	return since >= SAME_CASE and here >= SAME_PLACE


## место не на глазах: в кольце и не ближе NOT_CLOSER
static func hidden(me: Vector3, at: Vector3) -> bool:
	return Vector2(at.x - me.x, at.z - me.z).length() >= NOT_CLOSER


func _cast() -> int:
	return runs.reduce(func(n: int, r: Run) -> int: return n + r.size(), 0)


static func crew_of(book: Dictionary) -> int:
	return book.get("cast", {}).size() + book.get("cars", {}).size()


## случаи, которые сейчас можно, лучшие первыми: другое настроение и давно не было
func choose() -> Array:
	var me := game.focus().global_position
	var hour: float = game.sys("people").hour()
	var now := chronicle.clock
	var here := Chronicle.district(me)
	var room := MOST_CAST - _cast()
	var list := books.values().filter(func(b: Dictionary) -> bool:
		if _only != "":
			return b.id == _only
		return crew_of(b) <= room and not runs.any(func(r: Run) -> bool: return r.id == b.id) \
			and fits(b, hour, now - chronicle.shown.get(b.id, -INF), now - chronicle.here.get(b.id + "|" + here, -INF)))
	list.shuffle()
	var rank := func(b: Dictionary) -> float: return chronicle.shown.get(b.id, -1.0) + (1e9 if b.get("mood", "") == _mood else 0.0) \
			+ 1e10 * (1.0 + _tried[b.id] if _tried.has(b.id) else 0.0) # места не было: пусть попробуют остальные
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.call(a) < rank.call(b))
	return list


# ---------- ход ----------

func _physics_process(dt: float) -> void:
	if game == null or not game.is_ready or chronicle == null or game.focus() == null:
		return
	var state := game.sys("state")
	if state and state.mode() in ["SHOW", "MENU"]:
		return
	chronicle.clock += dt
	after.step(dt)
	var stop := busy()
	for r: Run in runs.duplicate():
		if stop and not r.rides_on():
			r.cancel()
		else:
			r.step(dt)
			if not r.over and r.nearest() > GONE:
				r.cancel()
		if r.over:
			runs.erase(r)
			_ending.append(r)
	for r: Run in _ending.duplicate():
		r.step(dt)
		if r.sweep():
			r.wipe()
			_ending.erase(r)
	_hint()
	if stop or helping(): # помогает одному: нового не зовём
		return
	_wait -= dt
	if _wait <= 0.0 and runs.size() < MOST:
		_wait = randf_range(NEXT_IN[0], NEXT_IN[1]) if _spawn() else RETRY


func _spawn() -> bool:
	var list := choose()
	for i in mini(TRIES, list.size()): # поиск места стоит времени: не все сразу
		var at := find(list[i])
		if not at.is_empty():
			_tried.clear()
			begin(list[i], at.pos, at.yaw)
			return true
		_tried[list[i].id] = chronicle.clock
	return false


func begin(book: Dictionary, pos: Vector3, yaw: float) -> Run:
	var r := Run.new(self, book, pos, yaw)
	r.setup(_scripts)
	runs.append(r)
	chronicle.shown[book.id] = chronicle.clock
	chronicle.here[book.id + "|" + Chronicle.district(pos)] = chronicle.clock
	chronicle.store() # после выхода и входа тот же случай не повторится
	_mood = str(book.get("mood", ""))
	return r


func remember(run: Run, fact: String, good: bool, who: Dictionary) -> void:
	after.plan(run.book, fact, good, who, run.spot)
	chronicle.add(run.id, fact, Chronicle.district(run.spot), who, good)


## модель человека who в идущем случае
func model_in(id: String, who: String) -> int:
	for r: Run in runs + _ending:
		if r.id == id:
			return r.model(who)
	return 0


# ---------- где ----------

## {pos, yaw} для случая или {}
func find(book: Dictionary) -> Dictionary:
	var where: Dictionary = book.get("where", {})
	var type := str(where.get("type", "road_big"))
	var me: Node3D = game.focus()
	var look := _look(me)
	for i in LOOKS:
		var at := {}
		if where.has("near"):
			at = _by_thing(str(where.near), me.global_position, look, false)
		elif PLACES.has(type):
			at = _by_place(type, me.global_position, look)
		else:
			at = road(me.global_position, look, randf_range(RING[0], RING[1]), type, str(where.get("side", "kerb")), BEND)
		if not at.is_empty() and hidden(me.global_position, at.pos) and not seen(at.pos) and _free(at.pos, type) and _fits_in(book, at, type):
			return at
	return {}


## куда едет, а пешком и на месте куда смотрит
func _look(me: Node3D) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	var look := -me.global_basis.z if me is Car or cam == null else -cam.global_basis.z
	look.y = 0.0
	return look.normalized() if look.length() > 0.01 else Vector3.FORWARD


## точку видно на экране: в кадре, не слишком далеко и дом не загораживает
func seen(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return false
	var eye := cam.global_position
	var far := eye.distance_to(at)
	if far > VIEW or not cam.is_position_in_frustum(at + Vector3.UP):
		return false
	var city := game.sys("city") as Node3D
	if city:
		var q := PhysicsRayQueryParameters3D.create(eye, at + Vector3.UP * 1.5, Layers.SIGHT_MASK)
		if not city.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return false
	for i in range(1, int(far / 6.0)): # дальше 90 м стены ещё не твёрдые: спрашиваем контуры домов
		if _in_house(eye.lerp(at + Vector3.UP * 1.5, i * 6.0 / far)):
			return false
	return true


func _in_house(at: Vector3) -> bool:
	var city := game.sys("city") as Node
	var blocks := city.get_node_or_null("Blocks") as Blocks if city else null
	return blocks != null and blocks.inside(at)


## люди и вещи случая не попадут в дом, а дворовые ещё и на проезжую часть
func _fits_in(book: Dictionary, at: Dictionary, type: String) -> bool:
	var turn := Basis(Vector3.UP, at.yaw)
	for s: Dictionary in book.get("steps", []):
		if str(s.get("do", "")) not in ["put_person", "put_car", "put_prop"] or str(s.get("at", "spot")) != "spot":
			continue
		var o: Array = s.get("offset", [0, 0])
		var p: Vector3 = at.pos + turn * Vector3(o[0], 0.5, -o[1])
		if _in_house(p) or not type.begins_with("road") and type != "crossing" and on_road(p):
			return false
	return true


static func on_road(p: Vector3) -> bool:
	var got: Dictionary = G.nearest_link(p / S)
	return not got.is_empty() and got.dist * S < G.links[got.link].w * S / 2.0 + SIDEWALK


func _free(at: Vector3, type: String) -> bool:
	if (runs + _ending).any(func(r: Run) -> bool: return r.spot.distance_to(at) < APART):
		return false
	var story := game.sys("story")
	if story and story.map_marks().any(func(m: Dictionary) -> bool: return Vector2(m.pos.x - at.x, m.pos.z - at.z).length() < MARK_GAP):
		return false
	if type.begins_with("road"):
		var signals := game.sys("signals")
		if signals and not signals.near(at, LIGHT_GAP).is_empty():
			return false
	var registry := game.sys("registry")
	return registry == null or not registry.near(at, 7.0).any(func(e: Dictionary) -> bool: return e.vel.length() < 0.5)


## дорога впереди в metres от from: правая полоса у бордюра, лицом по ходу. bend: как часто сворачиваем. crossing: перед первым же перекрёстком
static func road(from: Vector3, look: Vector3, metres: float, type: String, side := "kerb", bend := 0.0) -> Dictionary:
	var found: Dictionary = G.nearest_link(from / S)
	if found.is_empty():
		return {}
	var link: int = found.link
	var l: Dictionary = G.links[link]
	var dir := 1 if look.dot(G.nodes[l.b].pos - G.nodes[l.a].pos) >= 0.0 else -1
	if G.lane_count(link, dir) == 0:
		dir = -dir
	var left: float = metres / S + (found.t if dir > 0 else 1.0 - found.t) * l.len ## studs от начала этой связи
	for hop in 40:
		if left <= l.len:
			break
		var u: Vector3 = (G.nodes[l.b].pos - G.nodes[l.a].pos) / l.len * dir
		var best := {}
		var straight := 0.3
		var exits: Array = G.open_exits(l.b if dir > 0 else l.a, link)
		if bend > 0.0 and randf() < bend: # место за углом: его не видно из машины
			exits.shuffle()
			exits = exits.slice(0, 1)
			straight = -0.5
		for e: Dictionary in exits:
			var o: Dictionary = G.links[e.link]
			var d: float = u.dot((G.nodes[o.b].pos - G.nodes[o.a].pos) / o.len * int(e.dir))
			if d > straight:
				straight = d
				best = e
		if best.is_empty():
			return {}
		left -= l.len
		link = best.link
		dir = best.dir
		l = G.links[link]
	if left > l.len or l.flags & 16 or G.walled.has(link):
		return {}
	if type == "road_big" and (l.flags & 8 or l.speed < 1) or type == "road_small" and not l.flags & 8:
		return {}
	var gap := CROSS_GAP / S
	if type == "crossing":
		if G.nodes[l.b if dir > 0 else l.a].links.size() < 3 or l.len < gap:
			return {}
		left = l.len - gap * 0.6
	elif left < gap and G.nodes[l.a if dir > 0 else l.b].links.size() > 2 or l.len - left < gap and G.nodes[l.b if dir > 0 else l.a].links.size() > 2:
		return {}
	var lanes := G.lane_count(link, dir)
	if lanes == 0:
		return {}
	var got: Array = G.lane_point(link, dir * (1 if side == "middle" else lanes), left / l.len)
	var u_: Vector3 = got[1]
	return {pos = got[0] * S, yaw = atan2(-u_.x, -u_.z)}


## подходит ли точка: в кольце и, если едем, впереди
func _in_ring(me: Vector3, at: Vector3, look: Vector3) -> bool:
	var to := Vector3(at.x - me.x, 0, at.z - me.z)
	if to.length() < RING[0] or to.length() > RING[1]:
		return false
	var focus: Node3D = game.focus()
	return not (focus is Car and (focus as Car).linear_velocity.length() > MOVING) or to.normalized().dot(look) > FRONT


## у предмета из objects.json. exact false: spot и yaw прямо у него
func _by_thing(name_: String, me: Vector3, look: Vector3, front: bool) -> Dictionary:
	var objects := game.sys("objects")
	if objects == null:
		return {}
	var fit: Array = objects.rows.filter(func(r: Dictionary) -> bool: return r.n == name_ and not r.down and _in_ring(me, r.xform.origin, look))
	if fit.is_empty():
		return {}
	var x: Transform3D = fit.pick_random().xform
	return {pos = x * Vector3(0, 0, -2.5) if front else x.origin, yaw = x.basis.get_euler().y}


func _by_place(type: String, me: Vector3, look: Vector3) -> Dictionary:
	var rule: Array = PLACES[type]
	var fit := []
	for kind: String in rule[0]:
		for p: Dictionary in Poi.find(kind, me, RING[1]):
			if (rule[1].is_empty() or p.zone in rule[1]) and _in_ring(me, p.pos, look):
				fit.append(p)
	if fit.is_empty() or not rule[2].is_empty() and randf() < 0.5:
		var thing := {} if rule[2].is_empty() else _by_thing(rule[2].pick_random(), me, look, true)
		if not thing.is_empty() or fit.is_empty():
			return thing
	var p: Dictionary = fit.pick_random()
	return {pos = p.pos + Basis(Vector3.UP, p.yaw) * Vector3(0, 0, -2.0), yaw = p.yaw}


# ---------- для случая ----------

func kind_of(model: String) -> String:
	if Car.INFO.has(model):
		return model
	return MODELS.get(model.to_lower(), "sedan")


## man_40, woman_20, boy, girl или key из people.json -> {model, scale, child}. used: кого в этом случае уже поставили
func look_of(look: String, used := []) -> Dictionary:
	PersonMesh.data(1)
	for id: String in PersonMesh.people:
		if PersonMesh.people[id].key == look:
			return {model = int(id), scale = 1.0, child = false}
	var child := look in ["boy", "girl"]
	var sex := "f" if look.begins_with("woman") or look == "girl" else "m"
	var age := 20 if child else (int(look.get_slice("_", 1)) if look.contains("_") else 40)
	var fit := []
	for id: String in PersonMesh.people:
		var p: Dictionary = PersonMesh.people[id]
		if Sounds.sex(int(id)) != sex or p.role in ["story", "criminal", "police", "guard", "medic", "fireman"] or p.key in ["Birthday Ben", "qorbobo", "qorqiz", "kelin", "kuyov"]:
			continue
		var years := 65 if p.stat == "old" else (22 if p.role in ["student", "athlete"] else 42)
		if absi(years - age) <= 13:
			fit.append(int(id))
	var fresh := fit.filter(func(i: int) -> bool: return i not in used)
	var model: int = 42 if fit.is_empty() else (fit if fresh.is_empty() else fresh).pick_random()
	return {model = model, scale = 0.72 if child else 1.0, child = child}


func make_prop(model: String) -> Node3D:
	for s: GDScript in _scripts:
		if s.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "make_prop"):
			var node: Node3D = s.make_prop(model)
			if node:
				return node
	var path := "res://assets/props/new/%s.glb" % model
	return (load(path) as PackedScene).instantiate() if ResourceLoader.exists(path) else null


func price(sum: int, case_ := "") -> int:
	return after.price(sum, case_)


# ---------- для экрана и соседей ----------

## игрок согласился помочь и ещё не закончил
func helping() -> bool:
	return runs.any(func(r: Run) -> bool: return r.helping())


## человек из случая едет в машине игрока: заказов не давать, никого не высаживать
func carrying() -> bool:
	return runs.any(func(r: Run) -> bool: return r.carrying())


## игрок занят другим случаем: помогает или уже открыл его окно
func taken_by_other(run: Run) -> bool:
	return runs.any(func(r: Run) -> bool: return r != run and not r.over and (r.helping() or r.window_open()))


## на экране нет чужого окна ответов: второе ждёт
func window_free(run: Run) -> bool:
	var hud := game.sys("hud")
	var talk := game.sys("ride_talk")
	var pick: Variant = hud.get("_pick") if hud else null
	return (not pick is Dictionary or pick.is_empty() or pick.get("owner") == run) and not (talk and talk._shown())


## строка «остановись рядом» ближайшего случая; пусто: нечего сказать
func hint() -> String:
	var best := INF
	var out := ""
	for r: Run in runs:
		if taken_by_other(r):
			continue
		var line := r.hint()
		var far := r.nearest()
		if line != "" and far < best:
			best = far
			out = line
	return out


var _hinted := false ## на телефоне строка стоит вместо цели


## ПК: строка внизу, если enter.gd её не занял. На телефоне строки внизу нет: пишем в цель случая
func _hint() -> void:
	var hud := game.sys("hud")
	if hud == null:
		return
	var line := "" if busy() or helping() else hint()
	if hud._phone():
		if line != "" or _hinted:
			hud.goal(line, "case")
		_hinted = line != ""
	elif line != "" and hud._prompt == "":
		hud.prompt(line)


## вещи случаев на дороге, которые поток объезжает: [{pos, r}] в метрах. Люди и машины случая поток видит сам
func blocks() -> Array:
	var out := []
	for r: Run in runs + _ending:
		if str(r.book.get("kind", "")) == "road":
			for p: Node3D in r.lying():
				out.append({pos = p.global_position, r = 0.6})
	return out


## знаки «!» на карте: кому ещё нужна помощь
func map_marks() -> Array:
	var out := []
	for r: Run in runs:
		if not r.answered and not r.over and not taken_by_other(r):
			out.append({icon = "case", text = "!", pos = r.sign_at(), color = MARK, name = r.both("Нужна помощь", "Yordam kerak")})
	return out


func ask(pos: Vector3) -> Dictionary:
	var best := {}
	for r: Run in runs:
		var a := r.ask(pos)
		if not a.is_empty() and (best.is_empty() or a.get("dist", 0.0) < best.dist):
			best = a
	return best


## значки издалека: [{pos, mood, k: насколько виден 0..1}]
func signs() -> Array:
	var out := []
	for r: Run in runs:
		if r.answered or r.over or taken_by_other(r):
			continue
		var at := r.sign_at()
		var far := r.near_player(at)
		var seen := minf(SIGN_FAR, float(r.book.get("seen_from", SIGN_FAR)))
		if far <= seen and far >= SIGN_NEAR:
			out.append({pos = at, mood = str(r.book.get("mood", "kind")), k = clampf((seen - far) / 12.0, 0.0, 1.0)})
	return out
