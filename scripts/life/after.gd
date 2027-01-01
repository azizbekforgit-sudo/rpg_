extends Node3D
## Город помнит: последствия случаев (блок later). Заводит его cases.gd, список лежит в летописи (due).
## greet_on_road, yard_knows, discount, radio_mention; cold считается по летописи сам.

const Chronicle := preload("res://scripts/life/chronicle.gd")
const Hud := preload("res://scripts/game/hud.gd")
const Words := preload("res://scripts/game/words.gd")
const Talk := preload("res://scripts/people/npc_talk.gd")
const DOES := ["greet_on_road", "yard_knows", "discount", "radio_mention"]
# ===== что можно крутить =====
const EVERY := 1.0 ## с между проверками
const MOST := 60 ## последствий в памяти
const GREET := [8.0, 40.0] ## м до машины знакомого
const GREET_AHEAD := 0.35 ## косинус: машина на глазах
const WAVE := 4.0 ## с машет
const WAVE_STEP := 0.25
const YARD := 120.0 ## м от места случая: здесь игрока знают
const HELLO := 7.0 ## м до жителя
const HELLO_GAP := 12.0 ## с между приветствиями
const SLOW := 3.0 ## м/с: из машины здороваются только с тем, кто едет шагом
const CHEAPER := 0.8 ## цена для знакомого
const COLD := 3 ## проехал мимо столько раз подряд
# ==============================
const HELLOS := [["Assalomu alaykum, Aziz aka!", "Ассалому алейкум, Азиз-ака!"], ["Aziz aka, yaxshimisiz? Rahmat sizga!", "Азиз-ака, как вы? Спасибо вам!"],
	["Aziz, kel, choy ichamiz!", "Азиз, заходи, чаю попьём!"], ["O'zimizning Aziz-ku! Salom!", "Это же наш Азиз! Салом!"]]
const DRY := [["Ha.", "Да."], ["Vaqtim yo'q.", "Некогда мне."], ["Kerak paytda o'tib ketgan edingiz-ku.", "Когда надо было, вы мимо проехали."], ["Boshqadan so'rang.", "Спросите у другого."]]

var game: Game
var life: Node ## cases.gd
var chronicle: Chronicle

var _next := 0.0
var _hello_at := -INF
var _greeted := {} ## номер жителя -> когда
var _waving := {} ## {id, left}: водитель машет
var _voice := AudioStreamPlayer3D.new()


func _init(life_: Node) -> void:
	life = life_
	game = life.game
	chronicle = life.chronicle
	_voice.max_distance = 45.0
	_voice.unit_size = 9.0
	add_child(_voice)


## случай что-то записал в летопись: какие последствия это заводит
func plan(book: Dictionary, fact: String, good: bool, who: Dictionary, pos: Vector3) -> void:
	for l: Variant in book.get("later", []):
		if not l is Dictionary or l.get("do") not in DOES:
			continue
		var need := str(l.get("if", "")) # без "if": после любого доброго дела
		if need != fact and not (need == "" and good):
			continue
		var key := str(l.get("who", who.key))
		var known: bool = key == who.key
		chronicle.due = chronicle.due.filter(func(d: Dictionary) -> bool: return d.do != l.do or d.get("case") != book.id or l.do == "yard_knows" and _spot(d).distance_to(pos) > YARD)
		chronicle.due.append({do = l.do, case = book.id, line = str(l.get("line", "")), who = key, model = int(who.model) if known else life.model_in(book.id, key),
			at = chronicle.clock + float(l.get("after_min", 0.0)) * 60.0, pos = [pos.x, pos.z], cases = l.get("cases", [])})
	while chronicle.due.size() > MOST:
		chronicle.due.pop_front()


static func _spot(d: Dictionary) -> Vector3:
	var p: Variant = d.get("pos")
	return Vector3(p[0], 0, p[1]) if p is Array and p.size() == 2 else Vector3.INF


## последствия do, чьё время пришло
func ripe(what: String) -> Array:
	return chronicle.due.filter(func(d: Dictionary) -> bool: return d.do == what and chronicle.clock >= d.at)


func done(d: Dictionary) -> void:
	chronicle.due.erase(d)
	chronicle.store()


# ---------- цена и холод ----------

func price(sum: int, case_: String) -> int:
	var friend := ripe("discount").any(func(d: Dictionary) -> bool: return d.get("case") == case_ or d.get("cases") is Array and case_ in d.cases)
	return maxi(1000, roundi(sum * CHEAPER / 1000.0) * 1000) if friend and sum > 1000 else sum


## знакомый продавец приходит сам: модель человека who или 0
func friend(case_: String, who: String) -> int:
	for d: Dictionary in ripe("discount"):
		if d.get("case") == case_ and d.get("who") == who:
			return int(d.get("model", 0))
	return 0


## что он говорит при новой встрече; "" ничего особенного
func friend_line(case_: String, who: String) -> String:
	for d: Dictionary in ripe("discount"):
		if d.get("case") == case_ and d.get("who") == who and not _line(d).is_empty():
			return str(d.line)
	return ""


## реплику говорит тот, кому она подходит: слова ребёнка только ребёнок, взрослого только взрослый
func _child_line(d: Dictionary) -> bool:
	return str(life.books.get(d.get("case"), {}).get("cast", {}).get(d.get("who"), {}).get("look", "")) in ["boy", "girl"]


func cold_at(pos: Vector3) -> bool:
	return chronicle.passed_row(Chronicle.district(pos)) >= COLD


# ---------- ход ----------

func step(dt: float) -> void:
	_wave(dt)
	_next -= dt
	if _next > 0.0 or game.focus() == null or life.busy():
		return
	_next = EVERY
	_road()
	_yard()
	_radio()


func _line(d: Dictionary) -> Dictionary:
	var l: Variant = life.books.get(d.get("case"), {}).get("lines", {}).get(d.get("line"))
	return l if l is Dictionary else {}


func _tell(n: int, uz: String, ru: String) -> void:
	game.sys("people").spoke.emit(n, {uz = uz, ru = ru, file = "", n = 0, reason = "life", voice = "", sec = Hud.say_time(Talk.clean(uz if Words.uz else ru))})


## готовый голос строки случая; нет файла: null
static func voice(case_: String, line: String) -> AudioStream:
	var path := "res://assets/sounds/life/%s_%s.ogg" % [case_, line]
	return load(path) if ResourceLoader.exists(path) else null


## тот же человек за рулём встречной или попутной машины: сигналит, машет и говорит
func _road() -> void:
	var enter := game.sys("enter")
	var mine: Car = enter.car_of_player() if enter else null
	var registry := game.sys("registry")
	if mine == null or registry == null or not _waving.is_empty():
		return
	for d: Dictionary in ripe("greet_on_road"):
		var l := _line(d)
		if l.is_empty() or int(d.get("model", 0)) == 0:
			done(d) # файл случая сменился: здороваться нечем
			return
		var fit: Array = registry.near(mine.global_position, GREET[1]).filter(func(e: Dictionary) -> bool: return meets(mine.global_position, -mine.global_basis.z, e))
		if fit.is_empty():
			return
		var own: Array = life.books[d.case].get("cars", {}).values().map(func(c: Dictionary) -> String: return life.kind_of(str(c.get("model", ""))))
		var same := fit.filter(func(e: Dictionary) -> bool: return e.kind in own)
		var e: Dictionary = (fit if same.is_empty() else same)[0]
		var car: Car = e.car
		var people := game.sys("people")
		people.despawn(int(car.driver))
		car.driver = "traffic"
		var n: int = people.seat(int(d.model), car) # дальше за ним, как за любым водителем, следит traffic.gd
		if n == 0:
			return
		var sounds := game.sys("sounds")
		if sounds:
			sounds.honk(car.global_position, car.kind, e.id, "double")
		_tell(n, str(l.get("uz", "")), str(l.get("ru", "")))
		_voice.stream = voice(d.case, d.line)
		if _voice.stream:
			_voice.bus = &"Voice" if AudioServer.get_bus_index(&"Voice") >= 0 else &"Master"
			_voice.global_position = car.global_position + Vector3.UP
			_voice.play()
		_waving = {id = n, left = WAVE}
		done(d)
		return


## машина потока с водителем, на глазах и не вплотную; скорая, милиция и автобус не подходят
func meets(from: Vector3, look: Vector3, e: Dictionary) -> bool:
	var to: Vector3 = e.pos - from
	return not e.real and str(e.driver).is_valid_int() and e.kind in life.MODELS.values() and to.length() >= GREET[0] and to.length() <= GREET[1] \
		and to.normalized().dot(look) > GREET_AHEAD


func _wave(dt: float) -> void:
	if _waving.is_empty():
		return
	_waving.left -= dt
	var n: Variant = game.sys("people").get_npc(_waving.id)
	if n == null or n.seat < 0 or _waving.left <= 0.0:
		if n != null and n.seat >= 0:
			n.anim = "car_drive"
		_waving = {}
		return
	n.anim = "car_wave_1" if fmod(_waving.left, WAVE_STEP * 2.0) < WAVE_STEP else "car_wave_2"


## двор, где помог: жители здороваются первыми и по имени
func _yard() -> void:
	if chronicle.clock - _hello_at < HELLO_GAP:
		return
	var me := game.focus()
	if me is Car and (me as Car).linear_velocity.length() > SLOW or cold_at(me.global_position):
		return
	var here := Vector3(me.global_position.x, 0, me.global_position.z)
	var fit := ripe("yard_knows").filter(func(d: Dictionary) -> bool: return _spot(d).distance_to(here) <= YARD)
	if fit.is_empty():
		return
	var people := game.sys("people")
	var brain := game.sys("brain")
	for n: Variant in people.near(me.global_position, HELLO):
		if n.seat >= 0 or n.story or n.hp <= 0 or n.state not in ["Walk", "Job"] or _greeted.has(n.id) or n.role in ["police", "guard", "criminal"] or brain and brain.is_held(n):
			continue
		var kid: bool = n.role == "child"
		var own := fit.filter(func(d: Dictionary) -> bool: return not _line(d).is_empty() and _child_line(d) == kid)
		_greeted[n.id] = chronicle.clock
		_hello_at = chronicle.clock
		var l := {} if own.is_empty() else _line(own.pick_random())
		var said: Array = (HELLOS.slice(0, 2) if kid else HELLOS).pick_random() if l.is_empty() or _greeted.size() % 2 == 0 else [str(l.get("uz", "")), str(l.get("ru", ""))]
		if not people.moving(n.id):
			people.face(n.id, me.global_position)
			people.play(n.id, "wave")
		_tell(n.id, said[0], said[1])
		return


## ведущая один раз говорит о поступке: после песни, что идёт сейчас
func _radio() -> void:
	var radio := game.sys("radio")
	if radio == null or not radio.has_method("mention"):
		return
	for d: Dictionary in ripe("radio_mention"):
		var l := _line(d)
		if l.is_empty():
			done(d)
			return
		radio.mention(Talk.clean(str(l.get("uz" if Words.uz else "ru", ""))), voice(d.case, d.line), done.bind(d))
		return


## в районе, где игрок трижды проехал мимо, на «привет» отвечают сухо
func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("talk") or game == null or not game.is_ready:
		return
	var brain := game.sys("brain")
	var n: Variant = brain.talk_target() if brain else null
	if n == null or n.role == "child" or brain.is_held(n) or not cold_at(n.pos):
		return
	get_viewport().set_input_as_handled()
	var dry: Array = DRY.pick_random()
	_tell(n.id, dry[0], dry[1])
