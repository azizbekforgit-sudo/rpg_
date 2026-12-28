extends RefCounted
## Один случай на улице: ставит людей и машины и идёт по steps своего файла. Заводит и убирает его cases.gd.
## Свои кирпичики внизу; остальные в bricks_car.gd и bricks_people.gd: DOES, setup(run), start(step), tick(dt), stop(),
## по желанию ask(pos) и always(dt). tick отдаёт "" (ещё идёт), "ok", "fail" или имя ветки.

const Chronicle := preload("res://scripts/life/chronicle.gd")
const Hud := preload("res://scripts/game/hud.gd")
const Words := preload("res://scripts/game/words.gd")
const Talk := preload("res://scripts/people/npc_talk.gd")
const DOES := ["put_person", "put_car", "put_prop", "say", "gesture", "sound", "wait", "walk_to", "choice", "pay", "get",
	"remember", "remove", "goto", "end"]
# ===== что можно крутить =====
const SOLID := 45.0 ## м до игрока: здесь земля уже твёрдая, ставим точно на неё
const GROUND_EVERY := 0.4 ## с между пробами земли
const ASK_FOOT := 5.0 ## м: пешком подсказка E
const ASK_CAR := 18.0 ## м: за рулём окно ответов открывается само
const SEEN := 28.0 ## м: просьбу уже видно и слышно
const THINK := 8.0 ## с: не ответил и уехал
const AWAY := 35.0 ## м: уехал
const SHUT := 45.0 ## м: окно закрывается
const WALK_MOST := 20.0 ## с: дольше никто не идёт
const STAY := 8.0 ## с после конца: люди ещё стоят
const CAR_GONE := 70.0 ## м: машину и вещи случая убираем, когда игрок дальше
const VOICE_REACH := 45.0 ## м
const BLINK := 0.4 ## с: аварийка горит и не горит
const AMBER := Color(1.0, 0.55, 0.05)
# ==============================
## жест из файла -> поза из pose.gd; "stand": просто стоит
const POSES := {scratch_head = "phone", dance = "clap", cry = "photo", bow = "sweep", point = "wave", call = "wave", stir = "sweep",
	push = "pull", cook = "arrange", lie = "heal", repair = "hammer", shrug = "stretch"}
const KNOWN := ["sit", "sweep", "phone", "arrange", "eat", "wave", "knock", "photo", "stretch", "music", "clap", "hammer", "pull", "heal"]

var game: Game
var life: Node ## cases.gd
var id := ""
var book := {} ## файл случая
var data := {} ## общая память кирпичиков
var spot := Vector3.ZERO
var yaw := 0.0
var facts: Array = [] ## что уже записано в летопись
var over := false ## шаги кончились, осталось тихо убрать своих
var asked := false ## игрок увидел просьбу
var answered := false

var _people := {} ## имя -> номер жителя
var _cars := {}
var _props := {}
var _models := {} ## имя -> номер модели: по нему человека узнают потом
var _flat := {} ## имена, ещё не поставленные на твёрдую землю
var _lamps: Array = [] ## [узел аварийки]
var _modules := {} ## do -> кирпичик
var _all: Array = [] ## кирпичики без повторов
var _list: Array = []
var _at := 0
var _now := {} ## текущий шаг
var _begun := false
var _left := 0.0
var _clock := 0.0
var _ground := 0.0
var _over_at := 0.0
var _open := false ## окно ответов на экране
var _seen_at := -1.0
var _voice: AudioStreamPlayer3D


func _init(life_: Node, book_: Dictionary, spot_: Vector3, yaw_: float) -> void:
	life = life_
	game = life.game
	book = book_
	id = str(book.get("id", ""))
	spot = spot_
	yaw = yaw_
	_list = book.get("steps", [])


## собрать кирпичики, нужные этому случаю
func setup(scripts: Array) -> void:
	var used := verbs(book)
	for s: GDScript in scripts:
		var does: Array = s.get_script_constant_map().get("DOES", [])
		if not used.any(func(v: String) -> bool: return v in does and v not in DOES):
			continue
		var m: Object = s.new()
		_all.append(m)
		for v: String in does:
			if v not in DOES:
				_modules[v] = m
		m.setup(self)


## все do случая, с ветками
static func verbs(of: Dictionary) -> Array:
	var out := {}
	for list: Variant in [of.get("steps", [])] + of.get("branches", {}).values():
		for step_: Dictionary in list:
			out[str(step_.get("do", ""))] = true
	return out.keys()


# ---------- что берут кирпичики ----------

func person(who: String) -> int:
	var n: int = _people.get(who, 0)
	var people := game.sys("people")
	return n if n != 0 and people != null and people.get_npc(n) != null else 0


func car(who: String) -> Car:
	var c: Variant = _cars.get(who)
	return c if is_instance_valid(c) else null


func prop(who: String) -> Node3D:
	var p: Variant = _props.get(who)
	return p if is_instance_valid(p) else null


func add_person(who: String, n: int) -> void:
	_people[who] = n


func add_car(who: String, c: Car) -> void:
	_cars[who] = c


func add_prop(who: String, node: Node3D) -> void:
	_props[who] = node


## больше не наш: двигатель его не уберёт
func release(who: String) -> void:
	if _cars.has(who):
		_hazard_off(car(who))
	_people.erase(who)
	_cars.erase(who)
	_props.erase(who)
	_flat.erase(who)


func model(who: String) -> int:
	return int(_models.get(who, 0))


## сколько участников сейчас: люди и машины
func size() -> int:
	return _people.size() + _cars.size()


## машина, за рулём которой игрок
func driven() -> Car:
	var enter := game.sys("enter")
	var c: Car = enter.car_of_player() if enter else null
	return c if c != null and c.driver == "player" else null


func near_player(at: Vector3) -> float:
	var me := game.focus()
	return INF if me == null else Vector2(me.global_position.x - at.x, me.global_position.z - at.z).length()


func flat() -> float:
	return near_player(spot)


## до ближайшего из места, людей и машин: пассажир случая уехал с игроком, и случай не кончился
func nearest() -> float:
	var best := flat()
	var people := game.sys("people")
	for who: String in _people:
		var n: Variant = people.get_npc(_people[who])
		if n != null:
			best = minf(best, near_player(n.pos))
	for who: String in _cars:
		if car(who):
			best = minf(best, near_player(car(who).global_position))
	return best


## offset [вправо, вперёд, вверх] м от at: "spot", "player", имя человека, машины или вещи
func point(at: String, offset: Array = []) -> Vector3:
	var from := spot
	var turn := yaw
	var people := game.sys("people")
	if at == "player":
		var me := game.focus()
		from = me.global_position
		turn = me.global_rotation.y
	elif person(at) != 0:
		var n: Variant = people.get_npc(person(at))
		from = n.pos
		turn = n.yaw
	elif car(at):
		from = car(at).global_position - Vector3(0, car(at).height, 0)
		turn = car(at).global_rotation.y
	elif prop(at):
		from = prop(at).global_position
		turn = prop(at).global_rotation.y
	var right: float = offset[0] if offset.size() > 0 else 0.0
	var ahead: float = offset[1] if offset.size() > 1 else 0.0
	var up: float = offset[2] if offset.size() > 2 else 0.0
	return from + Basis(Vector3.UP, turn) * Vector3(right, up, -ahead)


func place(at: String, offset: Array = []) -> Vector3:
	return point(at, offset)


## строка случая на языке игры; нет такой: словарь экрана
func text(line: String) -> String:
	var l: Variant = book.get("lines", {}).get(line)
	return Talk.clean(str(l.get("uz" if Words.uz else "ru", ""))) if l is Dictionary else Words.t(line)


## реплика над головой и голосом, если он записан; секунды
func say(who: String, line: String) -> float:
	var shown := text(line)
	var sec := Hud.say_time(shown)
	var path := "res://assets/sounds/life/%s_%s.ogg" % [id, line]
	var stream: AudioStream = load(path) if ResourceLoader.exists(path) else null
	if stream:
		sec = maxf(sec, stream.get_length())
	var n := person(who)
	if who == "player":
		var hud := game.sys("hud")
		if hud:
			hud.say("player", shown, sec)
	elif n != 0:
		var l: Dictionary = book.get("lines", {}).get(line, {})
		game.sys("people").spoke.emit(n, {uz = str(l.get("uz", shown)), ru = str(l.get("ru", shown)), file = "", n = 0, reason = "life", voice = "", sec = sec})
	if stream:
		_speak(stream, spot if who == "player" or n == 0 else game.sys("people").get_npc(n).pos)
	return sec


func _speak(stream: AudioStream, at: Vector3) -> void:
	if not is_instance_valid(_voice):
		_voice = AudioStreamPlayer3D.new()
		_voice.max_distance = VOICE_REACH
		_voice.unit_size = VOICE_REACH / 5.0
		if AudioServer.get_bus_index(&"Voice") >= 0:
			_voice.bus = &"Voice"
		life.add_child(_voice)
	_voice.stream = stream
	_voice.global_position = at + Vector3.UP * 1.6
	_voice.play()


func remember(fact: String, good := true, who := "") -> void:
	if who == "" and not book.get("cast", {}).is_empty():
		who = book.cast.keys()[0]
	facts.append(fact)
	var c: Dictionary = book.get("cast", {}).get(who, {})
	life.remember(self, fact, good, {key = who, model = int(_models.get(who, 0)), name = str(c.get("name", ""))})


# ---------- ход ----------

## near:N, far:N, in_car, on_foot, stopped; пусто: сразу
func fits(when: String) -> bool:
	match when.get_slice(":", 0):
		"", "now": return true
		"near": return nearest() <= float(when.get_slice(":", 1))
		"far": return flat() >= float(when.get_slice(":", 1))
		"in_car": return driven() != null
		"on_foot": return driven() == null
		"stopped": return driven() == null or driven().linear_velocity.length() < 1.0
	push_warning("[life] %s: не знаю when «%s»" % [id, when])
	return true


func step(dt: float) -> void:
	_clock += dt
	_settle(dt)
	for lamp: Variant in _lamps:
		if is_instance_valid(lamp):
			lamp.visible = fmod(_clock, BLINK * 2.0) < BLINK
	if over:
		return
	for m: Object in _all:
		if m.has_method("always"):
			m.always(dt)
	for i in 16: # мгновенные шаги идут подряд
		if over:
			return
		if _now.is_empty():
			if _at >= _list.size():
				finish()
				return
			_now = _list[_at]
			_at += 1
			_begun = false
		if not _begun:
			if not fits(str(_now.get("when", ""))):
				return
			_begun = true
			_start(_now)
		var word := _tick(dt)
		if word == "" or over:
			return
		var was := _now
		_now = {}
		if word in ["ok", "fail"]:
			word = str(was.get(word, ""))
		if word != "":
			go(word)


## перейти в ветку; "end": конец
func go(branch: String) -> void:
	_shut()
	_now = {}
	if branch != "end" and book.get("branches", {}).has(branch):
		_list = book.branches[branch]
		_at = 0
		return
	if branch != "end":
		push_warning("[life] %s: нет ветки «%s»" % [id, branch])
	finish()


## шаги кончились: люди ещё стоят, потом расходятся
func finish() -> void:
	if over:
		return
	over = true
	_over_at = _clock
	_now = {}
	_shut()
	for m: Object in _all:
		m.stop()
	_all.clear() # кирпичик держит случай, случай держит кирпичик
	_modules.clear()


## случай сняли: миссия, погоня, заказ или игрок уехал. Просьбу видел и не ответил: проехал мимо
func cancel(left_it: bool) -> void:
	if not over and left_it and asked and not answered:
		_pass_by()
	finish()
	_over_at = -INF


## убирать своих понемногу. true: никого не осталось
func sweep() -> bool:
	if _clock - _over_at < STAY and flat() < CAR_GONE:
		return false
	var people := game.sys("people")
	for who: String in _people.keys():
		if book.get("cast", {}).get(who, {}).get("stay", false) and near_player(point(who)) < CAR_GONE:
			continue
		var n: int = _people[who]
		_people.erase(who)
		let_go(n)
		if people.get_npc(n) != null and near_player(people.get_npc(n).pos) > CAR_GONE:
			people.despawn(n)
	for who: String in _cars.keys():
		var c := car(who)
		if c == null or near_player(c.global_position) > CAR_GONE:
			_drop_car(who)
	for who: String in _props.keys():
		if prop(who) == null or near_player(prop(who).global_position) > CAR_GONE:
			_drop_prop(who)
	return _people.is_empty() and _cars.is_empty() and _props.is_empty()


## убрать всё сразу: игра закрывается или случай ставят заново
func wipe() -> void:
	finish()
	for who: String in _people.keys():
		_drop_person(who)
	for who: String in _cars.keys():
		_drop_car(who)
	for who: String in _props.keys():
		_drop_prop(who)
	if is_instance_valid(_voice):
		_voice.queue_free()


## человек случая становится обычным прохожим
func let_go(n: int) -> void:
	var people := game.sys("people")
	var brain := game.sys("brain")
	if brain:
		brain.release(n)
	var npc: Variant = people.get_npc(n)
	if npc == null:
		return
	if npc.seat >= 0: # сидит в машине случая: выходит рядом
		people.unseat(n, npc.ride.global_position + npc.ride.global_basis.x * 2.0 if is_instance_valid(npc.ride) else npc.pos)
	npc.anim = ""
	npc.story = false
	npc.safe = false
	npc.keep = false


func _drop_person(who: String) -> void:
	var n: int = _people[who]
	_people.erase(who)
	var brain := game.sys("brain")
	if brain:
		brain.release(n)
	game.sys("people").despawn(n)


func _drop_car(who: String) -> void:
	var c := car(who)
	_cars.erase(who)
	_flat.erase(who)
	if c:
		_hazard_off(c)
		game.sys("cars").remove(c)


func _drop_prop(who: String) -> void:
	var p := prop(who)
	_props.erase(who)
	_flat.erase(who)
	if p:
		p.queue_free()


# ---------- земля ----------

## высота земли под точкой; NAN: город здесь ещё не твёрдый
func ground(at: Vector3) -> float:
	var world: World3D = (game.sys("cars") as Node3D).get_world_3d()
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.5, at + Vector3.DOWN * 6.0, Layers.CITY)
	var hit := world.direct_space_state.intersect_ray(q)
	return hit.position.y if hit else NAN


## издалека люди и машины стоят на высоте дороги, вблизи один раз встают на настоящую землю
func _settle(dt: float) -> void:
	_ground -= dt
	if _ground > 0.0 or _flat.is_empty():
		return
	_ground = GROUND_EVERY
	var people := game.sys("people")
	for who: String in _flat.keys():
		var at := point(who)
		if near_player(at) > SOLID:
			continue
		var y := ground(at)
		if is_nan(y):
			continue
		if person(who) != 0:
			var n: Variant = people.get_npc(person(who))
			if n.seat < 0 and not people.moving(n.id):
				people.place(n.id, Vector3(at.x, y, at.z), n.yaw)
		elif car(who):
			var c := car(who)
			c.place(Transform3D(c.global_basis, Vector3(at.x, y + c.height, at.z)))
			c.wake() # сама встанет на колёса и замрёт
		elif prop(who):
			prop(who).global_position.y = y + float(_flat[who])
		_flat.erase(who)


# ---------- свои кирпичики ----------

func _start(s: Dictionary) -> void:
	_left = 0.0
	var who := str(s.get("who", ""))
	match str(s.get("do", "")):
		"put_person": _put_person(who, s)
		"put_car": _put_car(who, s)
		"put_prop": _put_prop(who, s)
		"say":
			var sec := say(who, str(s.get("line", "")))
			_left = 0.0 if s.get("wait") == false else sec + 0.3
			if str(s.get("line", "")).begins_with("ask") and flat() < SEEN:
				_see()
		"gesture":
			gesture(who, str(s.get("gesture", s.get("name", "stand"))))
			_face(who, s)
			_left = float(s.get("sec", 0.0))
		"sound":
			var sounds := game.sys("sounds")
			if sounds:
				sounds.play(str(s.get("name", "")), point(who if who != "" else str(s.get("at", "spot"))), float(s.get("volume", 1.0)))
		"wait": _left = float(s.get("sec", 0.0))
		"walk_to":
			var speed: float = 4.2 if s.get("speed") == "run" else 1.4
			var goal := point(str(s.get("at", "spot")), s.get("offset", []))
			var n := person(who)
			if n != 0:
				goal.y = game.sys("people").get_npc(n).pos.y if goal.distance_to(game.sys("people").get_npc(n).pos) < 30.0 else goal.y
				game.sys("people").move_to(n, [goal], speed)
			_left = 0.0 if s.get("wait") == false else WALK_MOST
		"get": _give(s)
		"remember": remember(str(s.get("fact", "")), s.get("good", true), who)
		"remove": _remove(who, s)
		"choice", "pay", "goto", "end": pass
		_:
			if _modules.has(s.do):
				_modules[s.do].start(s)
			else:
				push_warning("[life] %s: не умею «%s»" % [id, s.get("do", "")])


func _tick(dt: float) -> String:
	var s := _now
	match str(s.get("do", "")):
		"say", "gesture", "wait":
			_left -= dt
			return "ok" if _left <= 0.0 else ""
		"walk_to":
			_left -= dt
			var n := person(str(s.get("who", "")))
			if n != 0 and _left > 0.0 and game.sys("people").moving(n):
				return ""
			if s.get("wait") != false:
				_face(str(s.get("who", "")), s)
			return "ok"
		"choice": return _choice()
		"pay": return "ok" if pay(int(s.get("money", 0))) else "fail"
		"goto":
			go(str(s.get("to", "end"))) # список уже другой: следующий шаг возьмём в этом же кадре
			return "ok"
		"end":
			finish()
			return ""
	if _modules.has(s.get("do")):
		return _modules[s.do].tick(dt)
	return "ok"


func _put_person(who: String, s: Dictionary) -> void:
	var people := game.sys("people")
	var c: Dictionary = book.get("cast", {}).get(who, {})
	if people == null or person(who) != 0:
		return
	var at := point(str(s.get("at", "spot")), s.get("offset", []))
	var look: Dictionary = life.look_of(str(c.get("look", "")), _models.values())
	var friend: int = life.after.friend(id, who)
	if friend != 0:
		look.model = friend
	var opts := {keep = true, story = true, safe = true, scale = float(c.get("scale", look.scale))}
	if look.child:
		opts.role = "child"
	var n: int = people.spawn(look.model, at, opts)
	if n == 0:
		return
	_people[who] = n
	_models[who] = look.model
	var brain := game.sys("brain")
	if brain:
		brain.hold(n, {talk = _again.bind(who)})
	if s.has("in"): # сразу в машину: "in": "car", "seat": "driver" или номер
		var c_in := car(str(s["in"]))
		if c_in:
			var seat: Variant = s.get("seat", "driver")
			people.ride(n, c_in, c_in.driver_seat() if seat is String else int(seat))
			return
	people.place(n, at, yaw + deg_to_rad(float(s.get("yaw", 0.0))))
	if s.has("face") or not s.has("yaw"):
		_face(who, s)
	gesture(who, str(s.get("gesture", "stand")))
	_flat[who] = 0.0


## подошёл и нажал «поговорить»: повторяет свою просьбу
func _again(who: String) -> void:
	for s: Dictionary in book.get("steps", []):
		if s.get("do") == "say" and s.get("who") == who:
			say(who, str(s.get("line", "")))
			return


func gesture(who: String, name_: String) -> void:
	var n := person(who)
	if n == 0:
		return
	var pose: String = POSES.get(name_, name_)
	if pose in KNOWN:
		game.sys("people").play(n, pose)
	else:
		game.sys("people").get_npc(n).anim = ""


func _face(who: String, s: Dictionary) -> void:
	var n := person(who)
	if n == 0 or game.sys("people").get_npc(n).seat >= 0:
		return
	var to := str(s.get("face", "road" if s.get("do") == "put_person" else ""))
	match to:
		"": return
		"road": game.sys("people").face(n, point("spot", [-6.0, 0.0]))
		_: game.sys("people").face(n, point(to))


func _put_car(who: String, s: Dictionary) -> void:
	var cars := game.sys("cars")
	var def: Dictionary = book.get("cars", {}).get(who, {})
	if cars == null or car(who):
		return
	var opts := {}
	if def.get("color") is Array:
		opts.color = Color8(int(def.color[0]), int(def.color[1]), int(def.color[2]))
	var c: Car = cars.spawn(life.kind_of(str(def.get("model", ""))), point(str(s.get("at", "spot")), s.get("offset", [])), yaw + deg_to_rad(float(s.get("yaw", 0.0))), opts)
	c.set_meta("story_locked", true) # не угнать
	c.set_meta("life", id)
	_cars[who] = c
	_flat[who] = 0.0
	var signs: Array = book.get("signs", [])
	var broken: bool = def.get("state") == "broken"
	if broken or def.get("smoke", false):
		if broken and "smoke" in signs or def.get("smoke", false):
			c.ask_smoke(1)
	if def.get("hazard", broken and "hazard_lights" in signs):
		_hazard_on(c)


func _put_prop(who: String, s: Dictionary) -> void:
	if prop(who):
		return
	var def: Variant = book.get("props", {})
	var model := str(s.get("model", def.get(who, {}).get("model", who) if def is Dictionary else who))
	var node: Node3D = life.make_prop(model)
	if node == null:
		push_warning("[life] %s: нет вещи «%s»" % [id, model])
		return
	life.add_child(node)
	node.global_position = point(str(s.get("at", "spot")), s.get("offset", []))
	node.global_rotation.y = yaw + deg_to_rad(float(s.get("yaw", 0.0)))
	_props[who] = node
	if str(s.get("at", "spot")) == "spot":
		var offset: Array = s.get("offset", [])
		_flat[who] = float(offset[2]) if offset.size() > 2 else 0.0


## person: становится прохожим и уходит; "now": true пропадает сразу
func _remove(who: String, s: Dictionary) -> void:
	if _people.has(who):
		if s.get("now", false) or near_player(point(who)) > CAR_GONE:
			_drop_person(who)
		else:
			var n: int = _people[who]
			_people.erase(who)
			_flat.erase(who)
			let_go(n)
	elif _cars.has(who) and (s.get("now", false) or near_player(point(who)) > CAR_GONE):
		_drop_car(who) # иначе уйдёт со всеми, когда игрок отъедет
	elif _props.has(who):
		_drop_prop(who)


## заплатить; знакомый мастер и продавец берут дешевле. false: денег нет
func pay(sum: int) -> bool:
	var economy := game.sys("economy")
	if sum <= 0:
		return true
	if economy == null or not economy.spend(price(sum), "life"):
		return false
	var hud := game.sys("hud")
	if hud and price(sum) < sum:
		hud.toast(Words.t("Знакомому дешевле"), 3.0)
	return true


func price(sum: int) -> int:
	return life.price(sum, id)


func _give(s: Dictionary) -> void:
	var economy := game.sys("economy")
	if economy and int(s.get("money", 0)) > 0:
		economy.add(int(s.money), "life")
	var player := game.sys("player")
	if player and float(s.get("health", 0.0)) > 0.0:
		player.heal(float(s.health))
	if s.has("text"):
		var hud := game.sys("hud")
		if hud:
			hud.toast(text(str(s.text)), 3.0)


# ---------- аварийка ----------

func _hazard_on(c: Car) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = AMBER
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.12, 0.08)
	box.material = mat
	var root := Node3D.new()
	root.name = "Hazard"
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			mi.mesh = box
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(x * (c.half.x - 0.12), 0.05, z * (c.half.z + 0.02))
			root.add_child(mi)
	c.add_child(root)
	_lamps.append(root)


func _hazard_off(c: Car) -> void:
	var root: Node = c.get_node_or_null("Hazard") if c else null
	if root:
		_lamps.erase(root)
		root.queue_free()


# ---------- выбор ----------

func _see() -> void:
	asked = true
	if _seen_at < 0.0:
		_seen_at = _clock


## ответы, которые сейчас можно дать
func options() -> Array:
	return _now.get("options", []).filter(func(o: Dictionary) -> bool: return _can(str(o.get("need", ""))))


func _can(need: String) -> bool:
	if need.begins_with("money:"):
		var economy := game.sys("economy")
		return economy != null and economy.money >= price(int(need.get_slice(":", 1)))
	return need == "" or fits(need)


func _choice() -> String:
	var far := nearest()
	if far <= SEEN:
		_see()
	if _seen_at >= 0.0 and _clock - _seen_at > THINK and far > AWAY:
		return _pass_word()
	if _open and far > SHUT:
		_shut()
	elif not _open and driven() != null and far <= ASK_CAR:
		_show()
	elif _open:
		_show() # пересел или потратил деньги: ответы могли смениться
	return ""


## ответ «проехал мимо»: с пометкой pass, иначе с веткой leave
func pass_option() -> Dictionary:
	var list: Array = _now.get("options", [])
	for o: Dictionary in list:
		if o.get("pass", false):
			return o
	for o: Dictionary in list:
		if o.get("goto") == "leave":
			return o
	return {}


func _pass_word() -> String:
	answered = true
	var o := pass_option()
	if not o.is_empty() and book.get("branches", {}).has(o.get("goto")):
		return str(o.goto)
	remember("passed_by", false)
	return "end"


## случай убирают раньше, чем пройдёт ветка: берём из неё только память
func _pass_by() -> void:
	answered = true
	var done := false
	if _now.get("do") == "choice":
		for s: Dictionary in book.get("branches", {}).get(pass_option().get("goto"), []):
			if s.get("do") == "remember":
				remember(str(s.get("fact", "")), s.get("good", false), str(s.get("who", "")))
				done = true
	if not done:
		remember("passed_by", false)


func _show() -> void:
	_open = true
	var hud := game.sys("hud")
	if hud and hud.has_method("choose"):
		hud.choose(self, text(str(_now.get("text", ""))), options().map(func(o: Dictionary) -> String: return text(str(o.get("text", "")))), pick)


func _shut() -> void:
	if not _open:
		return
	_open = false
	var hud := game.sys("hud")
	if hud and hud.has_method("choose_off"):
		hud.choose_off(self)


## нажали ответ i из показанных
func pick(i: int) -> void:
	var list := options()
	if _now.get("do") != "choice" or i < 0 or i >= list.size():
		return
	answered = true
	var o: Dictionary = list[i]
	_shut()
	if o.has("say"):
		say("player", str(o.say))
	go(str(o.get("goto", "end")))


## подсказка E: {dist, at, text, call}
func ask(pos: Vector3) -> Dictionary:
	if over:
		return {}
	if _begun and _now.get("do") == "choice" and not _open:
		var who := str(_now.get("who", ""))
		var best := {}
		for one: String in ([who] if who != "" else _people.keys() + _cars.keys() + ["spot"]):
			var at := point(one)
			var d := at.distance_to(pos)
			if d < ASK_FOOT and (best.is_empty() or d < best.dist):
				best = {dist = d, at = at, text = text(str(_now.get("text", ""))), call = _show}
		return best
	if _begun and _modules.has(_now.get("do")) and _modules[_now.do].has_method("ask"):
		return _modules[_now.do].ask(pos)
	return {}


## где висит значок: над первым человеком, иначе над местом
func sign_at() -> Vector3:
	var who: String = _people.keys()[0] if not _people.is_empty() else ("spot" if _cars.is_empty() else str(_cars.keys()[0]))
	return point(who) + Vector3.UP * 2.7
